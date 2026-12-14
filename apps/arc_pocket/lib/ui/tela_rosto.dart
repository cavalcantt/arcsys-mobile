// Tela inicial do ARC: o rosto. Toque no rosto para falar; arraste para cima
// (ou toque em "Ver conversa") para ver os números e o histórico.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../servidor/conversa.dart';
import '../servidor/sessao.dart';
import 'rosto_arc.dart';
import 'tela_conversa.dart';

class TelaRosto extends ConsumerWidget {
  const TelaRosto({super.key});

  void _abrirConversa(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TelaConversa()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(conversaProvider);
    final sessao = ref.watch(sessaoProvider);
    final n = ref.read(conversaProvider.notifier);
    ref.listen(conversaProvider.select((e) => e.aviso), (_, aviso) {
      if (aviso != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
    });

    final ultima = c.falas.isEmpty ? null : c.falas.last;
    final legenda = switch (c.momento) {
      Momento.ouvindo => 'Ouvindo… toque no rosto para enviar',
      Momento.consultando => 'Consultando os dados…',
      Momento.falando => 'Toque para parar',
      Momento.parado when ultima?.resposta != null => ultima!.resposta!.fala,
      Momento.parado when ultima?.erro != null => ultima!.erro!,
      Momento.parado => sessao.primeiroNome.isEmpty ? 'Toque no rosto e pergunte' : 'Oi, ${sessao.primeiroNome}! Toque no rosto e pergunte',
    };
    final temDetalhes = ultima?.resposta?.temDetalhes ?? false;

    return Scaffold(
      backgroundColor: corFundoRosto,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -250) _abrirConversa(context);
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: Row(
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: corDoMomento(c.momento), shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    const Text('ARC', style: TextStyle(color: corTextoRosto, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                    if (sessao.demonstracao) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0x33FBBF24), borderRadius: BorderRadius.circular(999)),
                        child: const Text('demonstração', style: TextStyle(color: Color(0xFFFBBF24), fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                    ],
                    const Spacer(),
                    IconButton(
                      tooltip: c.mudo ? 'Ligar a voz' : 'Silenciar',
                      onPressed: n.alternarMudo,
                      icon: Icon(c.mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: corTextoRostoSuave),
                    ),
                    IconButton(
                      tooltip: 'Digitar',
                      onPressed: () => _abrirConversa(context),
                      icon: const Icon(Icons.keyboard_alt_outlined, color: corTextoRostoSuave),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Semantics(
                  button: true,
                  label: switch (c.momento) {
                    Momento.ouvindo => 'Enviar a fala',
                    Momento.falando => 'Parar a resposta',
                    _ => 'Falar com o ARC',
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque, // a área toda em volta do rosto responde ao toque
                    onTap: c.momento == Momento.consultando ? null : n.alternarMicrofone,
                    child: Center(
                      child: LayoutBuilder(
                        builder: (_, cx) => RostoArc(momento: c.momento, escala: (cx.maxWidth / 240).clamp(1.0, 2.2)),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    legenda,
                    key: ValueKey(legenda),
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: corTextoRosto, fontSize: 17, height: 1.4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (c.momento == Momento.ouvindo)
                TextButton(onPressed: n.cancelarEscuta, child: const Text('Cancelar', style: TextStyle(color: corTextoRostoSuave)))
              else
                TextButton.icon(
                  onPressed: () => _abrirConversa(context),
                  icon: const Icon(Icons.keyboard_arrow_up_rounded, color: corTextoRostoSuave),
                  label: Text(temDetalhes ? 'Ver os números' : 'Ver conversa', style: const TextStyle(color: corTextoRostoSuave)),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
