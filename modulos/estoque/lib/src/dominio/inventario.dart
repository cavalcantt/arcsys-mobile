import 'package:flutter/foundation.dart';

import 'motor.dart';

/// Diferença de um item entre o contado e o sistema.
typedef DiferencaContagem = ({String item, double sistema, double contado, double diferenca, double valor});

/// Etapas da contagem de inventário (espelha `estoque.contagens` da migração 0024).
enum SituacaoContagem {
  emAndamento('Em andamento'),
  aguardandoConferencia('Aguardando conferência'),
  emRecontagem('Em recontagem'),
  aprovada('Aprovada'),
  cancelada('Cancelada');

  const SituacaoContagem(this.rotulo);
  final String rotulo;
}

/// Uma contagem de inventário num local. Quem conta não vê o saldo do sistema
/// (contagem cega); ao concluir, vai para conferência do gestor (ou recontagem).
@immutable
class ContagemInventario {
  const ContagemInventario({
    required this.codigo,
    required this.local,
    required this.inicio,
    required this.itens,
    this.contados = const {},
    this.recontados = const {},
    this.saldosSistema = const {},
    this.situacao = SituacaoContagem.emAndamento,
    bool? finalizada,
    this.responsavel,
    this.aprovadoPor,
  }) : _finalizadaLegado = finalizada;

  final String codigo;
  final String local;
  final DateTime inicio;

  /// Itens que entram na contagem.
  final List<String> itens;
  final Map<String, double> contados;
  final Map<String, double> recontados;

  /// Saldo congelado pelo banco no momento da contagem (quando disponível).
  final Map<String, double> saldosSistema;
  final SituacaoContagem situacao;
  final bool? _finalizadaLegado;
  final String? responsavel;
  final String? aprovadoPor;

  bool get finalizada => _finalizadaLegado ?? (situacao == SituacaoContagem.aprovada || situacao == SituacaoContagem.cancelada);

  bool get aberta => !finalizada;

  double get progresso => itens.isEmpty ? 0 : contados.length / itens.length;

  /// Quantidade efetiva considerada (recontagem prevalece sobre a 1ª contagem).
  double? quantidadeEfetiva(String item) => recontados[item] ?? contados[item];

  ContagemInventario contar(String item, double quantidade) {
    if (finalizada) throw StateError('Esta contagem já foi finalizada.');
    if (!quantidade.isFinite || quantidade < 0) throw ArgumentError('Informe uma quantidade contada válida.');
    if (situacao == SituacaoContagem.emRecontagem) {
      return copyWith(recontados: {...recontados, item: quantidade});
    }
    return copyWith(contados: {...contados, item: quantidade});
  }

  ContagemInventario finalizar() => copyWith(situacao: SituacaoContagem.aprovada, finalizada: true);

  ContagemInventario copyWith({
    Map<String, double>? contados,
    Map<String, double>? recontados,
    Map<String, double>? saldosSistema,
    SituacaoContagem? situacao,
    bool? finalizada,
    String? aprovadoPor,
  }) => ContagemInventario(
    codigo: codigo,
    local: local,
    inicio: inicio,
    itens: itens,
    contados: contados ?? this.contados,
    recontados: recontados ?? this.recontados,
    saldosSistema: saldosSistema ?? this.saldosSistema,
    situacao: situacao ?? this.situacao,
    finalizada: finalizada,
    responsavel: responsavel,
    aprovadoPor: aprovadoPor ?? this.aprovadoPor,
  );

  List<DiferencaContagem> diferencas(MotorEstoque m) => [
    for (final i in itens)
      if (quantidadeEfetiva(i) != null)
        () {
          final sis = saldosSistema[i] ?? m.saldoItem(i, local: local);
          final cont = quantidadeEfetiva(i)!;
          return (item: i, sistema: sis, contado: cont, diferenca: cont - sis, valor: (cont - sis) * m.custoMedio(i));
        }(),
  ];

  /// Fração dos itens contados que bateram com o sistema.
  double acuracia(MotorEstoque m) {
    final d = diferencas(m);
    if (d.isEmpty) return 1;
    return d.where((x) => x.diferenca.abs() < 1e-9).length / d.length;
  }
}
