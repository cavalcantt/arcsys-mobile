import 'package:flutter/material.dart';

import '../tema/tokens.dart';

/// Rótulo fixo acima do campo (não corta a borda do input e facilita a leitura).
class CampoRotulado extends StatelessWidget {
  const CampoRotulado({super.key, required this.rotulo, required this.child, this.ajuda});

  final String rotulo;
  final Widget child;
  final String? ajuda;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        rotulo,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Cores.texto, height: 1.25),
      ),
      const SizedBox(height: 6),
      child,
      if (ajuda != null && ajuda!.isNotEmpty) ...[
        const SizedBox(height: 5),
        Text(
          ajuda!,
          style: const TextStyle(fontSize: 12, color: Cores.textoSuave, height: 1.3),
        ),
      ],
    ],
  );
}
