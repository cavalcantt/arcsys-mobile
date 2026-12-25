import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'casca_celular.dart';
import 'demonstracao_cenas.dart';
import 'identidade_modulo.dart';

const _urlPortalWeb = 'https://arcsys-portal.web.app';
const modulosComPreview = [ModuloId.servicos, ModuloId.frota, ModuloId.patrimonio];

/// Seletor completo de módulos: ativos, preview dos não contratados e atalho do Núcleo (Web).
void mostrarSeletorModulos(
  BuildContext context, {
  required ModuloId atual,
  required List<ModuloId> meus,
  required Set<ModuloId> contratados,
  required bool ehGestor,
}) {
  final disponiveis = [
    for (final m in modulosComPreview)
      if (!contratados.contains(m)) m,
  ];
  mostrarModal<void>(
    context,
    titulo: 'Módulos',
    subtitulo: 'Troque de módulo ou veja como funcionam os módulos opcionais.',
    conteudo: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in meus)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CartaoCelular(
              cor: m == atual ? Color.lerp(Colors.white, m.cor, .08) : null,
              aoTocar: () {
                Navigator.pop(ctx);
                context.go(m == ModuloId.compras && !ehGestor ? '/compras/requisicoes' : inicioNoCelular[m]!);
              },
              child: Row(
                children: [
                  EmblemaModulo(m, tamanho: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.nomePara(TipoOrganizacao.empresa), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                        Text(m.descricao, style: Theme.of(ctx).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (m == atual) Icon(Icons.check_circle_rounded, color: m.cor) else const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
                ],
              ),
            ),
          ),
        if (ehGestor) ...[
          const SizedBox(height: Espaco.p),
          const Text('NO PORTAL WEB', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: Cores.textoSuave)),
          const SizedBox(height: Espaco.p),
          CartaoCelular(
            aoTocar: () {
              Navigator.pop(ctx);
              launchUrl(Uri.parse(_urlPortalWeb), mode: LaunchMode.externalApplication);
            },
            child: Row(
              children: [
                const EmblemaModulo(ModuloId.equipe, tamanho: 40),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Núcleo e Cadastros', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                      Text('Empresas, filiais, equipe, acessos e cadastros completos ficam no computador.', style: Theme.of(ctx).textTheme.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.open_in_new_rounded, size: 19, color: Cores.textoSuave),
              ],
            ),
          ),
        ],
        if (disponiveis.isNotEmpty) ...[
          const SizedBox(height: Espaco.g),
          const Text('DISPONÍVEIS PARA CONTRATAR', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: Cores.textoSuave)),
          const SizedBox(height: Espaco.p),
          for (final m in disponiveis)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CartaoCelular(
                aoTocar: () {
                  Navigator.pop(ctx);
                  abrirPreviewModuloNaoDisponivel(context, m);
                },
                child: Row(
                  children: [
                    Opacity(opacity: .72, child: EmblemaModulo(m, tamanho: 40)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.nomePara(TipoOrganizacao.empresa), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                          const SizedBox(height: 2),
                          Text(m.descricao, style: Theme.of(ctx).textTheme.bodySmall),
                          const SizedBox(height: 6),
                          const Etiqueta('Módulo não disponível', icone: Icons.lock_outline_rounded, cor: Cores.textoSuave),
                        ],
                      ),
                    ),
                    const Icon(Icons.play_circle_outline_rounded, color: Cores.textoSuave),
                  ],
                ),
              ),
            ),
        ],
      ],
    ),
  );
}

/// Modal "Módulo não disponível" com botão "Verificar funcionamento" (apresentação animada).
void abrirPreviewModuloNaoDisponivel(BuildContext context, ModuloId id) {
  mostrarModal<void>(
    context,
    titulo: id.nomePara(TipoOrganizacao.empresa),
    subtitulo: 'Módulo não disponível',
    conteudo: (ctx) => _PreviewModuloConteudo(id: id, aoFechar: () => Navigator.pop(ctx)),
  );
}

class _PreviewModuloConteudo extends StatefulWidget {
  const _PreviewModuloConteudo({required this.id, required this.aoFechar});
  final ModuloId id;
  final VoidCallback aoFechar;

  @override
  State<_PreviewModuloConteudo> createState() => _PreviewModuloConteudoState();
}

class _PreviewModuloConteudoState extends State<_PreviewModuloConteudo> {
  var _apresentando = false;
  var _pausado = false;
  var _indice = 0;
  Timer? _timer;
  late final _cenas = cenasDoModulo(widget.id);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _iniciarTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _pausado || !_apresentando) return;
      setState(() => _indice = (_indice + 1) % _cenas.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cor = widget.id.cor;
    if (!_apresentando) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                EmblemaModulo(widget.id, tamanho: 68),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: Sombras.leve),
                    child: const Icon(Icons.lock_outline_rounded, size: 16, color: Cores.textoSuave),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espaco.m),
          const Center(child: Etiqueta('Módulo não disponível', icone: Icons.lock_outline_rounded, cor: Cores.textoSuave)),
          const SizedBox(height: Espaco.m),
          Text(
            'Este módulo ainda não faz parte do plano contratado. Entre em contato com o desenvolvedor para liberar o acesso.',
            textAlign: TextAlign.center,
            style: t.bodyMedium?.copyWith(color: Cores.textoSuave),
          ),
          const SizedBox(height: Espaco.p),
          Text(widget.id.descricao, textAlign: TextAlign.center, style: t.bodySmall),
          const SizedBox(height: Espaco.gg),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cor),
            onPressed: () {
              setState(() {
                _apresentando = true;
                _pausado = false;
                _indice = 0;
              });
              _iniciarTimer();
            },
            icon: const Icon(Icons.play_circle_rounded, size: 20),
            label: const Text('Verificar funcionamento', maxLines: 1, softWrap: false),
          ),
          const SizedBox(height: Espaco.p),
          TextButton(onPressed: widget.aoFechar, child: const Text('Fechar', maxLines: 1, softWrap: false)),
        ],
      );
    }

    final cena = _cenas[_indice];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < _cenas.length; i++)
              Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: i < _cenas.length - 1 ? 5 : 0),
                  decoration: BoxDecoration(color: i <= _indice ? cor : Cores.borda, borderRadius: BorderRadius.circular(4)),
                ),
              ),
          ],
        ),
        const SizedBox(height: Espaco.m),
        Row(
          children: [
            Flexible(child: Etiqueta('Demonstração · ${_indice + 1}/${_cenas.length}', icone: Icons.play_circle_outline_rounded, cor: cor)),
            const SizedBox(width: Espaco.p),
            TextButton(onPressed: widget.aoFechar, child: const Text('Fechar', maxLines: 1, softWrap: false)),
          ],
        ),
        const SizedBox(height: Espaco.p),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          child: KeyedSubtree(
            key: ValueKey(_indice),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(cena.titulo, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(cena.frase, style: t.bodySmall?.copyWith(color: Cores.textoSuave)),
                const SizedBox(height: Espaco.g),
                _VisualDaCena(cena: cena, cor: cor),
              ],
            ),
          ),
        ),
        const SizedBox(height: Espaco.g),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filledTonal(
              tooltip: 'Anterior',
              onPressed: () {
                setState(() => _indice = (_indice - 1 + _cenas.length) % _cenas.length);
                _iniciarTimer();
              },
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            FilledButton.tonalIcon(
              onPressed: () => setState(() => _pausado = !_pausado),
              icon: Icon(_pausado ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
              label: Text(_pausado ? 'Continuar' : 'Pausar', maxLines: 1, softWrap: false),
            ),
            IconButton.filled(
              tooltip: 'Próximo',
              style: IconButton.styleFrom(backgroundColor: cor),
              onPressed: () {
                setState(() => _indice = (_indice + 1) % _cenas.length);
                _iniciarTimer();
              },
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

class _VisualDaCena extends StatelessWidget {
  const _VisualDaCena({required this.cena, required this.cor});
  final CenaDemo cena;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return switch (cena) {
      CenaFluxo(:final passos) => Column(
        children: [
          for (final (i, p) in passos.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: cor.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                    child: Icon(p.icone, size: 18, color: cor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${i + 1}. ${p.titulo}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        Text(p.texto, style: t.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      CenaNumeros(:final numeros) => GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.55,
        children: [
          for (final n in numeros)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(n.valor, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: n.cor)),
                  const SizedBox(height: 2),
                  Text(n.rotulo, maxLines: 1, softWrap: false, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
        ],
      ),
      CenaLista(:final linhas) => Column(
        children: [
          for (final l in linhas)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
                child: Row(
                  children: [
                    Icon(l.icone, size: 22, color: l.cor),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text(l.detalhe, style: t.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      CenaRanking(:final linhas) => Column(
        children: [
          for (final l in linhas)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(l.nome, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                      const SizedBox(width: Espaco.p),
                      Text(l.texto, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (linhas.isEmpty || linhas.first.valor <= 0 ? 0.05 : l.valor / linhas.first.valor).clamp(0.05, 1.0),
                      minHeight: 8,
                      color: cor,
                      backgroundColor: Cores.borda,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    };
  }
}
