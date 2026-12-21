import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/lote_lido.dart';

/// Depois de ler a etiqueta de um lote: diz se a caixa na mão é a certa para
/// sair agora, se outro lote vence antes ou se este não pode ser usado.
class AvisoDoLoteLido extends ConsumerWidget {
  const AvisoDoLoteLido({super.key, required this.item, required this.local, required this.lote});
  final String item;
  final String local;
  final String lote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = conferirLoteLido(ref.watch(motorProvider), item: item, local: local, lote: lote, hoje: ref.watch(hojeProvider));
    return Padding(
      padding: const EdgeInsets.only(top: Espaco.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(r.certo ? Icons.check_circle_rounded : Icons.warning_amber_rounded, size: 18, color: r.certo ? Cores.sucesso : Cores.alerta),
          const SizedBox(width: Espaco.p),
          Expanded(
            child: Text(
              r.texto,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Cores.texto, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
