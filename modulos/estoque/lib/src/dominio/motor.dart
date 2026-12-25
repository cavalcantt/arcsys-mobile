import 'package:cadastros/cadastros.dart';
import 'package:flutter/foundation.dart';

import 'movimento.dart';

/// Quantidade de um item num local e lote.
@immutable
class Saldo {
  const Saldo({required this.item, required this.local, required this.quantidade, this.lote, this.validade, this.entrouEm});
  final String item;
  final String local;
  final String? lote;
  final DateTime? validade;
  final DateTime? entrouEm;
  final double quantidade;

  int? diasParaVencer(DateTime hoje) {
    final v = validade;
    if (v == null) return null;
    return DateTime(v.year, v.month, v.day).difference(DateTime(hoje.year, hoje.month, hoje.day)).inDays;
  }
}

/// Pedaço de uma saída: de qual lote sai e quanto.
typedef Retirada = ({String? lote, DateTime? validade, double quantidade});

/// Saída maior que o saldo: o sistema bloqueia.
class SaldoInsuficiente implements Exception {
  const SaldoInsuficiente(this.item, this.pedido, this.disponivel);
  final String item;
  final double pedido;
  final double disponivel;

  @override
  String toString() => 'Saldo insuficiente de $item: pedido $pedido, disponível $disponivel';
}

enum TipoAlerta {
  semSaldo('Sem saldo'),
  abaixoMinimo('Abaixo do mínimo'),
  vencido('Vencido'),
  vencendo('Vence logo'),
  acimaMaximo('Acima do máximo'),
  parado('Sem giro');

  const TipoAlerta(this.rotulo);
  final String rotulo;
}

@immutable
class AlertaEstoque {
  const AlertaEstoque(this.tipo, this.item, this.explicacao, {this.lote, this.local});
  final TipoAlerta tipo;
  final String item;
  final String explicacao;
  final String? lote;
  final String? local;
}

/// Calcula tudo a partir dos movimentos: saldo por local e lote, custo médio,
/// consumo, cobertura, alertas e sugestão de compra.
class MotorEstoque {
  MotorEstoque(Iterable<Movimento> movimentos, this.cadastros) : movimentos = [...movimentos]..sort((a, b) => a.quando.compareTo(b.quando)) {
    for (final m in this.movimentos) {
      _aplicar(m);
    }
  }

  final List<Movimento> movimentos;
  final Cadastros cadastros;

  final _saldos = <String, Saldo>{};
  final _custoMedio = <String, double>{};
  final _totalPorItem = <String, double>{};

  /// Acrescenta um movimento mais novo que os outros (usado na simulação e
  /// para não recalcular tudo a cada lançamento).
  void registrar(Movimento m) {
    movimentos.add(m);
    _aplicar(m);
  }

  void registrarTodos(Iterable<Movimento> ms) => ms.forEach(registrar);

  static String _chave(String item, String local, String? lote) => '$item|$local|${lote ?? ''}';

  void _somar(String item, String local, String? lote, double q, {DateTime? validade, DateTime? quando}) {
    final k = _chave(item, local, lote);
    final atual = _saldos[k];
    final nova = (atual?.quantidade ?? 0) + q;
    _totalPorItem[item] = (_totalPorItem[item] ?? 0) + q;
    _saldos[k] = Saldo(item: item, local: local, lote: lote, validade: atual?.validade ?? validade, entrouEm: atual?.entrouEm ?? quando, quantidade: nova.abs() < 1e-9 ? 0 : nova);
  }

  void _aplicar(Movimento m) {
    switch (m.tipo) {
      case TipoMovimento.entrada:
        final total = saldoItem(m.item);
        final cm = _custoMedio[m.item] ?? 0;
        final c = m.custoUnitario ?? cm;
        final novoTotal = total + m.quantidade;
        _custoMedio[m.item] = novoTotal <= 0 ? c : (total * cm + m.quantidade * c) / novoTotal;
        _somar(m.item, m.destino!, m.lote, m.quantidade, validade: m.validade, quando: m.quando);
      case TipoMovimento.saida || TipoMovimento.consumoServico || TipoMovimento.descarte:
        _somar(m.item, m.origem!, m.lote, -m.quantidade);
      case TipoMovimento.transferencia:
        final origem = _saldos[_chave(m.item, m.origem!, m.lote)];
        _somar(m.item, m.origem!, m.lote, -m.quantidade);
        _somar(m.item, m.destino!, m.lote, m.quantidade, validade: origem?.validade ?? m.validade, quando: origem?.entrouEm ?? m.quando);
      case TipoMovimento.ajuste:
        _somar(m.item, m.destino!, m.lote, m.quantidade, validade: m.validade, quando: m.quando);
    }
  }

  /// Saldos com quantidade (por item, local e lote).
  Iterable<Saldo> get saldos => _saldos.values.where((s) => s.quantidade > 0);

  /// Saldo de um lote específico num local. É por aqui que a contagem e o
  /// descarte conferem a conta: o total do item não serve, porque um lote
  /// pode estar certo e outro errado.
  double saldoLote(String item, String local, String? lote) => _saldos[_chave(item, local, lote)]?.quantidade ?? 0;

  double saldoItem(String item, {String? local}) {
    if (local == null) {
      final t = _totalPorItem[item] ?? 0;
      return t.abs() < 1e-9 ? 0 : t;
    }
    var t = 0.0;
    for (final s in _saldos.values) {
      if (s.item == item && s.local == local) t += s.quantidade;
    }
    return t;
  }

  Map<String, double> saldoPorLocal(String item) {
    final r = <String, double>{};
    for (final s in saldos) {
      if (s.item == item) r[s.local] = (r[s.local] ?? 0) + s.quantidade;
    }
    return r;
  }

  /// O que pode sair agora de um item, somando os locais (ou só [local]): o
  /// que está na prateleira menos o que já venceu. É este o número que vale
  /// para repor, para a cobertura e para o alerta de falta — lote vencido
  /// ocupa espaço, mas não atende ninguém.
  double disponivelItem(String item, {required DateTime hoje, String? local}) {
    var t = 0.0;
    for (final s in saldos) {
      if (s.item != item || (local != null && s.local != local)) continue;
      final d = s.diasParaVencer(hoje);
      if (d != null && d < 0) continue;
      t += s.quantidade;
    }
    return t;
  }

  /// O que está na prateleira e não pode mais sair: lote vencido esperando
  /// descarte. A diferença entre este número e o saldo é onde o estoque
  /// costuma mentir.
  double vencidoItem(String item, {required DateTime hoje}) {
    var t = 0.0;
    for (final s in saldos) {
      if (s.item != item) continue;
      final d = s.diasParaVencer(hoje);
      if (d != null && d < 0) t += s.quantidade;
    }
    return t;
  }

  double custoMedio(String item) => _custoMedio[item] ?? cadastros.item(item)?.custoReferencia ?? 0;

  double valorItem(String item) => saldoItem(item) * custoMedio(item);

  double get valorTotal => cadastros.itens.fold(0, (s, i) => s + valorItem(i.codigo));

  /// Quanto do valor guardado está em lote vencido: dinheiro que já saiu do
  /// caixa e não vai virar serviço nenhum.
  double valorVencido({required DateTime hoje}) => cadastros.itens.fold(0, (s, i) => s + vencidoItem(i.codigo, hoje: hoje) * custoMedio(i.codigo));

  /// Lotes de um item num local, na ordem em que devem sair: primeiro o que
  /// vence antes; sem validade, o que entrou antes.
  List<Saldo> lotesNaOrdemDeSaida(String item, String local, {DateTime? hoje}) {
    final r = [
      for (final s in saldos)
        if (s.item == item && s.local == local && (hoje == null || (s.diasParaVencer(hoje) ?? 1) >= 0)) s,
    ];
    r.sort((a, b) {
      if (a.validade != null && b.validade != null) return a.validade!.compareTo(b.validade!);
      if (a.validade != null) return -1;
      if (b.validade != null) return 1;
      return (a.entrouEm ?? DateTime(2000)).compareTo(b.entrouEm ?? DateTime(2000));
    });
    return r;
  }

  /// O que pode sair agora (sem os lotes vencidos).
  double disponivel(String item, String local, {required DateTime hoje}) => lotesNaOrdemDeSaida(item, local, hoje: hoje).fold(0.0, (s, l) => s + l.quantidade);

  /// De quais lotes sai a quantidade (o que vence primeiro sai primeiro).
  /// Lote vencido não sai: vai para descarte.
  List<Retirada> escolherLotes(String item, String local, double quantidade, {required DateTime hoje}) {
    if (!quantidade.isFinite || quantidade <= 0) throw ArgumentError('A quantidade precisa ser maior que zero');
    final lotes = lotesNaOrdemDeSaida(item, local, hoje: hoje);
    final disponivel = lotes.fold(0.0, (s, l) => s + l.quantidade);
    if (quantidade > disponivel + 1e-9) throw SaldoInsuficiente(item, quantidade, disponivel);
    final r = <Retirada>[];
    var falta = quantidade;
    for (final l in lotes) {
      if (falta <= 1e-9) break;
      final q = falta < l.quantidade ? falta : l.quantidade;
      r.add((lote: l.lote, validade: l.validade, quantidade: q));
      falta -= q;
    }
    return r;
  }

  /// Quanto sai por dia, em média, nos últimos [dias].
  double consumoMedioDiario(String item, {required DateTime hoje, int dias = 30}) {
    final desde = hoje.subtract(Duration(days: dias));
    var t = 0.0;
    for (final m in movimentos) {
      if (m.item == item && m.tipo.consome && m.tipo != TipoMovimento.descarte && m.quando.isAfter(desde)) t += m.quantidade;
    }
    return t / dias;
  }

  /// Para quantos dias o saldo dá, no ritmo atual. Nulo = item sem consumo.
  double? coberturaDias(String item, {required DateTime hoje}) {
    final c = consumoMedioDiario(item, hoje: hoje);
    if (c <= 0) return null;
    return disponivelItem(item, hoje: hoje) / c;
  }

  /// Quanto pedir: o consumo durante o prazo do fornecedor mais uma semana
  /// de folga, até chegar no máximo. Zero se não precisa.
  double sugestaoCompra(String item, {required DateTime hoje, int? prazoDias}) {
    final cad = cadastros.item(item);
    if (cad == null) return 0;
    final prazo = prazoDias ?? _prazoFornecedor(cad);
    final consumo = consumoMedioDiario(item, hoje: hoje);
    // o que está vencido não repõe nada: contá-lo aqui faria a compra deixar
    // de ser pedida justamente no item que acabou
    final saldo = disponivelItem(item, hoje: hoje);
    final pontoPedido = cad.minimo + consumo * prazo;
    if (saldo > pontoPedido) return 0;
    final alvo = cad.maximo > 0 ? cad.maximo : cad.minimo + consumo * (prazo + 7);
    final q = alvo + consumo * prazo - saldo;
    return q <= 0 ? 0 : q.ceilToDouble();
  }

  int _prazoFornecedor(ItemCadastro i) {
    var menor = 7;
    for (final c in i.fornecedores) {
      final f = cadastros.fornecedor(c);
      if (f != null && f.prazoEntregaDias < menor) menor = f.prazoEntregaDias;
    }
    return menor;
  }

  DateTime? ultimaSaida(String item) {
    for (final m in movimentos.reversed) {
      if (m.item == item && m.tipo.consome) return m.quando;
    }
    return null;
  }

  /// Tudo o que precisa de atenção, do mais grave para o mais leve.
  List<AlertaEstoque> alertas({required DateTime hoje, int diasValidade = 30, int diasSemGiro = 45}) {
    final r = <AlertaEstoque>[];
    for (final i in cadastros.itens.where((i) => i.ativo)) {
      // o alerta de falta olha o que pode sair; o de excesso e o de parado
      // olham o que está na prateleira, porque os dois falam de espaço e
      // dinheiro ocupados
      final fisico = saldoItem(i.codigo);
      final pode = disponivelItem(i.codigo, hoje: hoje);
      final vencido = fisico - pode;
      final sobra = vencido > 1e-9 ? ' ${_n(vencido)} ${i.unidade} já venceram e não contam.' : '';
      if (pode <= 0) {
        r.add(
          AlertaEstoque(
            TipoAlerta.semSaldo,
            i.codigo,
            vencido > 1e-9 ? 'Só resta lote vencido de ${i.descricao.toLowerCase()}: para uso, está zerado.' : 'Não há ${i.descricao.toLowerCase()} em nenhum local.',
          ),
        );
      } else if (pode < i.minimo) {
        final cob = coberturaDias(i.codigo, hoje: hoje);
        r.add(AlertaEstoque(TipoAlerta.abaixoMinimo, i.codigo, 'Saldo ${_n(pode)} ${i.unidade}, mínimo ${_n(i.minimo)}.${cob == null ? '' : ' Dá para ${cob.floor()} dias.'}$sobra'));
      } else if (i.maximo > 0 && fisico > i.maximo * 1.2) {
        r.add(AlertaEstoque(TipoAlerta.acimaMaximo, i.codigo, 'Saldo ${_n(fisico)} ${i.unidade}, máximo ${_n(i.maximo)}: dinheiro parado.'));
      }
      final ult = ultimaSaida(i.codigo);
      if (fisico > 0 && (ult == null || hoje.difference(ult).inDays > diasSemGiro)) {
        r.add(AlertaEstoque(TipoAlerta.parado, i.codigo, 'Nenhuma saída há mais de $diasSemGiro dias.'));
      }
    }
    for (final s in saldos) {
      if (cadastros.item(s.item)?.ativo != true) continue;
      final d = s.diasParaVencer(hoje);
      if (d == null) continue;
      if (d < 0) {
        final dias = -d;
        r.add(AlertaEstoque(TipoAlerta.vencido, s.item, 'Lote ${s.lote} venceu há $dias ${dias == 1 ? 'dia' : 'dias'}. Separe para descarte.', lote: s.lote, local: s.local));
      } else if (d <= diasValidade) {
        r.add(AlertaEstoque(TipoAlerta.vencendo, s.item, 'Lote ${s.lote} vence ${d == 0 ? 'hoje' : 'em $d ${d == 1 ? 'dia' : 'dias'}'} (${_n(s.quantidade)} no ${s.local}).', lote: s.lote, local: s.local));
      }
    }
    r.sort((a, b) => a.tipo.index.compareTo(b.tipo.index));
    return r;
  }

  /// Entradas e saídas de cada dia (do mais antigo para hoje).
  List<({DateTime dia, double entradas, double saidas})> movimentacaoDiaria({required DateTime hoje, int dias = 14}) {
    final inicio = DateTime(hoje.year, hoje.month, hoje.day).subtract(Duration(days: dias - 1));
    final ent = List.filled(dias, 0.0);
    final sai = List.filled(dias, 0.0);
    for (final m in movimentos) {
      final d = DateTime(m.quando.year, m.quando.month, m.quando.day).difference(inicio).inDays;
      if (d < 0 || d >= dias) continue;
      final valor = m.quantidade.abs() * custoMedio(m.item);
      if (m.tipo == TipoMovimento.entrada) ent[d] += valor;
      if (m.tipo.consome) sai[d] += valor;
    }
    return [for (var i = 0; i < dias; i++) (dia: inicio.add(Duration(days: i)), entradas: ent[i], saidas: sai[i])];
  }

  /// Itens que mais saíram no período (em quantidade de movimentos).
  List<({String item, double quantidade})> maisMovimentados({required DateTime hoje, int dias = 30, int limite = 5}) {
    final desde = hoje.subtract(Duration(days: dias));
    final t = <String, double>{};
    for (final m in movimentos) {
      if (m.tipo.consome && m.quando.isAfter(desde)) t[m.item] = (t[m.item] ?? 0) + m.quantidade;
    }
    final r = [for (final e in t.entries) (item: e.key, quantidade: e.value)]..sort((a, b) => (b.quantidade * custoMedio(b.item)).compareTo(a.quantidade * custoMedio(a.item)));
    return r.take(limite).toList();
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.', ',');
}
