// O celular como "aparelho de teste": mostra o visor de 240×284 ampliado no
// centro, do mesmo jeito que vai ficar no ARC Pocket.
import 'package:flutter/material.dart';

import 'rosto_arc.dart';
import 'visor.dart';

class TelaAparelho extends StatelessWidget {
  const TelaAparelho({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF02040A),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (_, cx) {
          // amplia o visor para caber na tela, sem passar de 2,4× (fica nítido e confortável no celular)
          final escala = (cx.maxWidth - 24) / larguraVisor < (cx.maxHeight - 60) / alturaVisor
              ? (cx.maxWidth - 24) / larguraVisor
              : (cx.maxHeight - 60) / alturaVisor;
          final e = escala.clamp(1.0, 2.4);
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: larguraVisor * e + 10,
                height: alturaVisor * e + 10,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1F2B),
                  borderRadius: BorderRadius.circular(28 * e + 5),
                  boxShadow: const [BoxShadow(color: Color(0x6600AEEF), blurRadius: 40, spreadRadius: -10)],
                ),
                alignment: Alignment.center,
                child: SizedBox(
                  width: larguraVisor * e,
                  height: alturaVisor * e,
                  child: const FittedBox(child: Visor()),
                ),
              ),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'Deslize para os lados para ver os números · puxe de cima para o menu',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: corTextoRostoSuave, fontSize: 11),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
