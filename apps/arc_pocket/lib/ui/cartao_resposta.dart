// A resposta do ARC: a fala em destaque e, embaixo, os números que a sustentam
// (indicadores, gráfico e lista), sempre com a fonte (período e escopo).
import 'package:flutter/material.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../servidor/cliente_arc.dart';

class CartaoResposta extends StatelessWidget {
  const CartaoResposta({super.key, required this.resposta, this.aoRepetir});

  final RespostaArc resposta;
  final VoidCallback? aoRepetir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final r = resposta;
    return Container(
      decoration: BoxDecoration(color: Cores.superficie, borderRadius: BorderRadius.circular(Raio.g), boxShadow: Sombras.leve),
      padding: const EdgeInsets.all(Espaco.g),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.fala, style: tema.textTheme.bodyLarge?.copyWith(color: Cores.texto, height: 1.45, fontSize: 16)),
          if (r.indicadores.isNotEmpty) ...[
            const SizedBox(height: Espaco.m),
            _Indicadores(r.indicadores),
          ],
          if (r.barras.isNotEmpty) ...[
            const SizedBox(height: Espaco.m),
            _Grafico(titulo: r.tituloGrafico, barras: r.barras),
          ] else if (r.linhas.isNotEmpty) ...[
            const SizedBox(height: Espaco.m),
            _Lista(r.linhas),
          ],
          const SizedBox(height: Espaco.p),
          Row(
            children: [
              if (r.temDetalhes && r.titulo != 'ARC')
                Expanded(
                  child: Text(r.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: tema.textTheme.labelSmall?.copyWith(color: Cores.textoFraco)),
                )
              else
                const Spacer(),
              if (aoRepetir != null)
                IconButton(
                  tooltip: 'Ouvir de novo',
                  visualDensity: VisualDensity.compact,
                  onPressed: aoRepetir,
                  icon: const Icon(Icons.volume_up_rounded, size: 20, color: Cores.textoSuave),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Indicadores extends StatelessWidget {
  const _Indicadores(this.itens);
  final List<Indicador> itens;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Espaco.p,
    runSpacing: Espaco.p,
    children: [
      for (final k in itens)
        Container(
          constraints: const BoxConstraints(minWidth: 120),
          padding: const EdgeInsets.symmetric(horizontal: Espaco.m, vertical: Espaco.p + 2),
          decoration: BoxDecoration(color: _fundo(k.enfase), borderRadius: BorderRadius.circular(Raio.m)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(k.rotulo, style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
              const SizedBox(height: 2),
              Text(k.valor, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _cor(k.enfase))),
            ],
          ),
        ),
    ],
  );

  static Color _fundo(String e) => switch (e) {
    'danger' => Cores.perigoSuave,
    'warn' => Cores.alertaSuave,
    'ok' => Cores.sucessoSuave,
    _ => Cores.fundo,
  };

  static Color _cor(String e) => switch (e) {
    'danger' => Cores.perigo,
    'warn' => Cores.alerta,
    'ok' => Cores.sucesso,
    _ => Cores.texto,
  };
}

class _Grafico extends StatelessWidget {
  const _Grafico({required this.titulo, required this.barras});
  final String? titulo;
  final List<Barra> barras;

  @override
  Widget build(BuildContext context) {
    final maior = barras.fold<double>(0, (m, b) => b.valor.abs() > m ? b.valor.abs() : m);
    final cor = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titulo != null) ...[
          Text(titulo!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Cores.textoSuave)),
          const SizedBox(height: Espaco.p),
        ],
        for (final b in barras)
          Padding(
            padding: const EdgeInsets.only(bottom: Espaco.p),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(b.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Cores.texto))),
                    const SizedBox(width: Espaco.p),
                    Text(b.texto, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Cores.texto)),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Raio.total),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: maior <= 0 ? 0 : b.valor.abs() / maior),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: Cores.fundo, color: cor),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Lista extends StatelessWidget {
  const _Lista(this.linhas);
  final List<Linha> linhas;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
    child: Column(
      children: [
        for (var i = 0; i < linhas.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: Cores.borda),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espaco.m, vertical: Espaco.p + 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(linhas[i].titulo, style: const TextStyle(fontSize: 14, color: Cores.texto))),
                const SizedBox(width: Espaco.m),
                Flexible(child: Text(linhas[i].detalhe, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, color: Cores.textoSuave))),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}
