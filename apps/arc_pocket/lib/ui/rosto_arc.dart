// O rosto do ARC: dois olhos que piscam e olham em volta e uma boca que muda
// com o momento (sorriso parado, atenta ouvindo, onda pensando, mexendo ao falar).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../servidor/conversa.dart';

const corFundoRosto = Color(0xFF070C16);
const corTextoRosto = Color(0xFFF1F5F9);
const corTextoRostoSuave = Color(0xFF9CAFC6);
const _ciano = Color(0xFF39D5E8);
const _verde = Color(0xFF4ADE80);
const _ambar = Color(0xFFFBBF24);

Color corDoMomento(Momento m) => switch (m) {
  Momento.ouvindo => _verde,
  Momento.consultando => _ambar,
  _ => _ciano,
};

enum _Boca { sorriso, atenta, falando, pensando }

class RostoArc extends StatefulWidget {
  const RostoArc({super.key, required this.momento, this.escala = 1});

  final Momento momento;

  /// 1 = tamanho do visor (olhos de 32×42); o rosto todo cresce junto.
  final double escala;

  @override
  State<RostoArc> createState() => _RostoArcState();
}

class _RostoArcState extends State<RostoArc> {
  bool _piscando = false;
  bool _bocaAberta = false;
  Alignment _olhar = Alignment.center;
  final _sorteio = math.Random();
  final _timers = <Timer>[];

  @override
  void initState() {
    super.initState();
    _timers
      ..add(Timer.periodic(const Duration(milliseconds: 3400), (_) {
        if (!mounted || _semMovimento) return;
        setState(() => _piscando = true);
        Future.delayed(const Duration(milliseconds: 140), () {
          if (mounted) setState(() => _piscando = false);
        });
      }))
      ..add(Timer.periodic(const Duration(milliseconds: 6200), (_) {
        if (!mounted || _semMovimento || widget.momento != Momento.parado) return;
        const alvos = [Alignment(-0.6, -0.1), Alignment(0.6, -0.1), Alignment(0, -0.4), Alignment(0.3, 0.2)];
        setState(() => _olhar = alvos[_sorteio.nextInt(alvos.length)]);
        Future.delayed(const Duration(milliseconds: 1300), () {
          if (mounted) setState(() => _olhar = Alignment.center);
        });
      }))
      ..add(Timer.periodic(const Duration(milliseconds: 180), (_) {
        if (!mounted || widget.momento != Momento.falando) return;
        setState(() => _bocaAberta = !_bocaAberta);
      }));
  }

  bool get _semMovimento => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.momento;
    final e = widget.escala;
    final cor = corDoMomento(m);
    final boca = switch (m) {
      Momento.ouvindo => _Boca.atenta,
      Momento.consultando => _Boca.pensando,
      Momento.falando => _bocaAberta ? _Boca.falando : _Boca.atenta,
      Momento.parado => _Boca.sorriso,
    };
    final olhar = m == Momento.consultando ? const Alignment(0.35, -0.25) : _olhar;
    final ouvindo = m == Momento.ouvindo;
    return Semantics(
      label: 'Rosto do ARC',
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment(olhar.x * 0.25, olhar.y * 0.25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Olho(cor: cor, piscando: _piscando && !ouvindo, largura: (ouvindo ? 36 : 32) * e, altura: (ouvindo ? 46 : 42) * e),
                SizedBox(width: 44 * e),
                _Olho(cor: cor, piscando: _piscando && !ouvindo, largura: (ouvindo ? 36 : 32) * e, altura: (ouvindo ? 46 : 42) * e),
              ],
            ),
            SizedBox(height: 24 * e),
            SizedBox(
              width: 54 * e,
              height: 16 * e,
              child: CustomPaint(painter: _BocaPintor(cor: cor, modo: boca, escala: e)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Olho extends StatelessWidget {
  const _Olho({required this.cor, required this.piscando, required this.largura, required this.altura});
  final Color cor;
  final bool piscando;
  final double largura;
  final double altura;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 110),
    width: largura,
    height: piscando ? largura * 0.12 : altura,
    decoration: BoxDecoration(
      color: cor,
      borderRadius: BorderRadius.circular(largura / 2),
      boxShadow: [BoxShadow(color: cor.withValues(alpha: 0.48), blurRadius: largura / 2, spreadRadius: 1)],
    ),
  );
}

class _BocaPintor extends CustomPainter {
  const _BocaPintor({required this.cor, required this.modo, required this.escala});
  final Color cor;
  final _Boca modo;
  final double escala;

  @override
  void paint(Canvas canvas, Size size) {
    final e = escala;
    final traco = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2 * e
      ..strokeCap = StrokeCap.round;
    final centro = Offset(size.width / 2, size.height / 2);
    switch (modo) {
      case _Boca.sorriso:
        canvas.drawPath(
          Path()
            ..moveTo(6 * e, 4 * e)
            ..quadraticBezierTo(size.width / 2, size.height + 2 * e, size.width - 6 * e, 4 * e),
          traco,
        );
      case _Boca.atenta:
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: centro, width: 18 * e, height: 8 * e), Radius.circular(4 * e)), traco);
      case _Boca.falando:
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: centro, width: 22 * e, height: 13 * e), Radius.circular(6 * e)),
          Paint()..color = cor,
        );
      case _Boca.pensando:
        final onda = Path();
        for (var x = 8.0 * e; x <= size.width - 8 * e; x += 2) {
          final y = size.height / 2 + math.sin((x - 8 * e) * 0.25 / e) * 2.5 * e;
          x == 8.0 * e ? onda.moveTo(x, y) : onda.lineTo(x, y);
        }
        canvas.drawPath(onda, traco);
    }
  }

  @override
  bool shouldRepaint(covariant _BocaPintor old) => old.cor != cor || old.modo != modo || old.escala != escala;
}
