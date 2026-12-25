import 'package:flutter/foundation.dart';

import 'motor.dart';

/// Diferença de um item entre o contado e o sistema.
typedef DiferencaContagem = ({String item, double sistema, double contado, double diferenca, double valor});

/// Uma contagem de inventário num local. Quem conta não vê o saldo do sistema
/// (contagem cega); a diferença só aparece no fim.
@immutable
class ContagemInventario {
  const ContagemInventario({required this.codigo, required this.local, required this.inicio, required this.itens, this.contados = const {}, this.finalizada = false, this.responsavel});

  final String codigo;
  final String local;
  final DateTime inicio;

  /// Itens que entram na contagem.
  final List<String> itens;
  final Map<String, double> contados;
  final bool finalizada;
  final String? responsavel;

  double get progresso => itens.isEmpty ? 0 : contados.length / itens.length;

  ContagemInventario contar(String item, double quantidade) {
    if (finalizada) throw StateError('Esta contagem já foi finalizada.');
    if (!quantidade.isFinite || quantidade < 0) throw ArgumentError('Informe uma quantidade contada válida.');
    return _copia(contados: {...contados, item: quantidade});
  }

  ContagemInventario finalizar() => _copia(finalizada: true);

  ContagemInventario _copia({Map<String, double>? contados, bool? finalizada}) =>
      ContagemInventario(codigo: codigo, local: local, inicio: inicio, itens: itens, contados: contados ?? this.contados, finalizada: finalizada ?? this.finalizada, responsavel: responsavel);

  List<DiferencaContagem> diferencas(MotorEstoque m) => [
    for (final i in itens)
      if (contados.containsKey(i))
        (
          item: i,
          sistema: m.saldoItem(i, local: local),
          contado: contados[i]!,
          diferenca: contados[i]! - m.saldoItem(i, local: local),
          valor: (contados[i]! - m.saldoItem(i, local: local)) * m.custoMedio(i),
        ),
  ];

  /// Fração dos itens contados que bateram com o sistema.
  double acuracia(MotorEstoque m) {
    final d = diferencas(m);
    if (d.isEmpty) return 1;
    return d.where((x) => x.diferenca.abs() < 1e-9).length / d.length;
  }
}
