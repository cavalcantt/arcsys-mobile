import 'package:flutter/material.dart';

import '../servidor/conversa.dart';
import 'rosto_arc.dart';

/// O rosto do ARC em miniatura, num quadro escuro (cabeçalho, entrada, conversa vazia).
class MarcaArc extends StatelessWidget {
  const MarcaArc({super.key, this.tamanho = 40, this.momento = Momento.parado});
  final double tamanho;
  final Momento momento;

  @override
  Widget build(BuildContext context) => Container(
    width: tamanho,
    height: tamanho,
    decoration: BoxDecoration(color: corFundoRosto, borderRadius: BorderRadius.circular(tamanho * 0.28)),
    alignment: Alignment.center,
    child: FittedBox(
      child: Padding(padding: const EdgeInsets.all(14), child: RostoArc(momento: momento)),
    ),
  );
}
