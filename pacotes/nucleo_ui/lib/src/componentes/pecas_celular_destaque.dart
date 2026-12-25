import 'package:flutter/material.dart';

import 'pecas_celular.dart';

/// Número que sobe de zero até o valor quando a tela abre.
class NumeroAnimado extends StatelessWidget {
  const NumeroAnimado({super.key, required this.valor, required this.formatar, this.estilo});
  final double valor;
  final String Function(double) formatar;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: valor),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text(formatar(v), style: estilo),
  );
}

/// O número principal do módulo: rótulo, valor grande (sobe animado), chips
/// e um emblema 3D que flutua de leve no canto.
class DestaqueCelular extends StatelessWidget {
  const DestaqueCelular({super.key, required this.rotulo, required this.valor, required this.formatar, required this.emblema, this.chips = const [], this.aoTocar});
  final String rotulo;
  final double valor;
  final String Function(double) formatar;
  final Widget emblema;
  final List<Widget> chips;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return CartaoCelular(
      aoTocar: aoTocar,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo, style: t.bodySmall?.copyWith(fontSize: 13)),
                const SizedBox(height: 4),
                NumeroAnimado(
                  valor: valor,
                  formatar: formatar,
                  estilo: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.5),
                ),
                if (chips.isNotEmpty) ...[const SizedBox(height: 8), Wrap(spacing: 8, runSpacing: 6, children: chips)],
              ],
            ),
          ),
          Flutuar(child: emblema),
        ],
      ),
    );
  }
}

/// Sobe e desce devagar, sem parar (o emblema 3D do destaque).
class Flutuar extends StatefulWidget {
  const Flutuar({super.key, required this.child, this.altura = 5});
  final Widget child;
  final double altura;

  @override
  State<Flutuar> createState() => _FlutuarState();
}

class _FlutuarState extends State<Flutuar> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void initState() {
    super.initState();
    // nos testes (sem animações) fica parado
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !MediaQuery.disableAnimationsOf(context)) _c.repeat(reverse: true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, filho) {
      final v = Curves.easeInOut.transform(_c.value);
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, .002)
          ..translateByDouble(0, -widget.altura * v, 0, 1)
          ..rotateY((v - .5) * .35),
        child: filho,
      );
    },
    child: widget.child,
  );
}
