import 'package:flutter/foundation.dart';

import 'motor.dart';
import 'movimento.dart';
import 'operacoes.dart';

/// Linha do kit: item e quanto ele consome em cada serviço.
typedef LinhaKit = ({String item, double quantidade});

/// O que cada plano ou tipo de serviço consome (ficha técnica). Ao abrir o
/// atendimento, o sistema dá baixa no kit inteiro de uma vez.
@immutable
class KitServico {
  const KitServico({required this.codigo, required this.nome, required this.linhas, required this.precoVenda, this.descricao});
  final String codigo;
  final String nome;
  final String? descricao;
  final List<LinhaKit> linhas;

  /// Preço cobrado da família (ou o valor que o plano cobre).
  final double precoVenda;

  String get rotulo => '$codigo · $nome';

  /// Custo do kit pelo custo médio atual de cada item.
  double custo(MotorEstoque m) => linhas.fold(0, (s, l) => s + l.quantidade * m.custoMedio(l.item));

  double margem(MotorEstoque m) => precoVenda <= 0 ? 0 : (precoVenda - custo(m)) / precoVenda;

  List<LinhaKit> _consolidar() {
    final mapa = <String, double>{};
    for (final l in linhas) {
      mapa[l.item] = (mapa[l.item] ?? 0) + l.quantidade;
    }
    return [for (final e in mapa.entries) (item: e.key, quantidade: e.value)];
  }

  /// Quantos kits dá para montar com o saldo do local, e qual item limita.
  ({int quantidade, String? gargalo}) possiveis(MotorEstoque m, {required String local, required DateTime hoje}) {
    int? menor;
    String? gargalo;
    for (final l in _consolidar()) {
      if (!l.quantidade.isFinite || l.quantidade <= 0) continue;
      final n = (m.disponivel(l.item, local, hoje: hoje) / l.quantidade + 1e-9).floor();
      if (menor == null || n < menor) {
        menor = n;
        gargalo = l.item;
      }
    }
    return (quantidade: menor ?? 0, gargalo: gargalo);
  }

  /// Itens que faltam para um kit (código e quanto falta), somando linhas repetidas.
  List<LinhaKit> faltas(MotorEstoque m, {required String local, required DateTime hoje}) => [
    for (final l in _consolidar())
      if (m.disponivel(l.item, local, hoje: hoje) < l.quantidade - 1e-9) (item: l.item, quantidade: l.quantidade - m.disponivel(l.item, local, hoje: hoje)),
  ];
}

enum EtapaAtendimento {
  aberto('Aberto'),
  kitSeparado('Kit separado'),
  cerimonia('Encaminhado'),
  concluido('Concluído');

  const EtapaAtendimento(this.rotulo);
  final String rotulo;
}

/// Um serviço prestado (atendimento). Os dados da família ficam no sistema de
/// atendimento; aqui só o que o estoque precisa.
@immutable
class Atendimento {
  const Atendimento({
    required this.codigo,
    required this.familia,
    required this.kit,
    required this.abertura,
    required this.sala,
    required this.etapa,
    this.custoBaixado,
    this.custoAvulso = 0,
    this.custoDevolvido = 0,
    this.responsavel,
  });

  final String codigo;
  final String familia;
  final String kit;
  final DateTime abertura;

  /// Local da cerimônia (VE1, VE2 ou CRE).
  final String sala;
  final EtapaAtendimento etapa;

  /// Custo dos materiais baixados. Nulo = kit ainda não foi baixado.
  final double? custoBaixado;
  final double custoAvulso;
  final double custoDevolvido;
  final String? responsavel;

  bool get kitBaixado => custoBaixado != null;

  double get custoTotal => (custoBaixado ?? 0) + custoAvulso - custoDevolvido;

  Atendimento copyWith({EtapaAtendimento? etapa, double? custoBaixado, double? custoAvulso, double? custoDevolvido}) => Atendimento(
    codigo: codigo,
    familia: familia,
    kit: kit,
    abertura: abertura,
    sala: sala,
    etapa: etapa ?? this.etapa,
    custoBaixado: custoBaixado ?? this.custoBaixado,
    custoAvulso: custoAvulso ?? this.custoAvulso,
    custoDevolvido: custoDevolvido ?? this.custoDevolvido,
    responsavel: responsavel,
  );
}

/// Baixa do kit inteiro. Confere tudo antes: se faltar um item, nada é baixado.
List<Movimento> baixarKit({required OperacoesEstoque op, required KitServico kit, required Atendimento atendimento, required String local}) {
  if (atendimento.kitBaixado) throw StateError('O kit deste atendimento já foi baixado.');
  final consolidadas = kit._consolidar();
  final faltando = kit.faltas(op.motor, local: local, hoje: op.agora);
  if (faltando.isNotEmpty) {
    final l = faltando.first;
    final disp = op.motor.disponivel(l.item, local, hoje: op.agora);
    final pedida = consolidadas.firstWhere((c) => c.item == l.item).quantidade;
    throw SaldoInsuficiente(l.item, pedida, disp);
  }
  return [
    for (final l in consolidadas)
      ...op.saida(item: l.item, local: local, quantidade: l.quantidade, tipo: TipoMovimento.consumoServico, documento: atendimento.codigo, motivo: 'Kit ${kit.nome}', setor: 'OPE'),
  ];
}
