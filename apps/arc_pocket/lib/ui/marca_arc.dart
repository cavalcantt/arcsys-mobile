import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A marca do ARC: um orbe que respira devagar parado e pulsa enquanto ouve ou fala.
class MarcaArc extends StatefulWidget {
  const MarcaArc({super.key, this.tamanho = 40, this.ativo = false});
  final double tamanho;
  final bool ativo;

  @override
  State<MarcaArc> createState() => _MarcaArcState();
}

class _MarcaArcState extends State<MarcaArc> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    final semMovimento = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = semMovimento ? 0.0 : math.sin(_c.value * 2 * math.pi);
        final escala = 1 + (widget.ativo ? 0.08 : 0.025) * t;
        return Transform.scale(
          scale: escala,
          child: Container(
            width: widget.tamanho,
            height: widget.tamanho,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.35, -0.4),
                colors: [Color.lerp(cor, Colors.white, 0.55)!, cor, Color.lerp(cor, Colors.black, 0.35)!],
                stops: const [0, 0.55, 1],
              ),
              boxShadow: [BoxShadow(color: cor.withValues(alpha: widget.ativo ? 0.45 : 0.25), blurRadius: widget.tamanho * (widget.ativo ? 0.6 : 0.35))],
            ),
          ),
        );
      },
    );
  }
}
