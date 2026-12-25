import 'package:flutter/material.dart';

import '../tema/tokens.dart';
import 'movimento.dart';

/// Superfície branca padrão (cartão) com borda sutil, sombra Soft UI e elevação
/// suave ao passar o mouse quando clicável.
class Superficie extends StatelessWidget {
  const Superficie({super.key, required this.child, this.padding = const EdgeInsets.all(Espaco.gg), this.onTap, this.raio = Raio.g});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double raio;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Cores.superficie,
          borderRadius: BorderRadius.circular(raio),
          border: Border.all(color: Cores.borda.withValues(alpha: 0.9)),
          boxShadow: Sombras.leve,
        ),
        child: Padding(padding: padding, child: child),
      );
    }
    return _SuperficieInterativa(onTap: onTap!, padding: padding, raio: raio, child: child);
  }
}

class _SuperficieInterativa extends StatefulWidget {
  const _SuperficieInterativa({required this.onTap, required this.padding, required this.raio, required this.child});
  final VoidCallback onTap;
  final EdgeInsetsGeometry padding;
  final double raio;
  final Widget child;

  @override
  State<_SuperficieInterativa> createState() => _SuperficieInterativaState();
}

class _SuperficieInterativaState extends State<_SuperficieInterativa> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Toque(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: Cores.superficie,
            borderRadius: BorderRadius.circular(widget.raio),
            border: Border.all(color: _hover ? Cores.bordaForte : Cores.borda.withValues(alpha: 0.9)),
            boxShadow: _hover ? Sombras.hover : Sombras.leve,
          ),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
  }
}

/// Número grande do painel com ícone 3D lustroso e resposta espacial opcional.
class CartaoIndicador extends StatelessWidget {
  const CartaoIndicador({super.key, required this.rotulo, required this.valor, required this.icone, this.detalhe, this.variacao, this.variacaoPositiva = true, this.emblema3d, this.cor, this.onTap});

  final String rotulo;
  final String valor;
  final String? detalhe;
  final String? variacao;
  final bool variacaoPositiva;
  final Widget? emblema3d;
  final IconData icone;
  final Color? cor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = cor ?? Theme.of(context).colorScheme.primary;
    final t = Theme.of(context).textTheme;
    final corVar = variacaoPositiva ? Cores.sucesso : Cores.perigo;
    if (MediaQuery.sizeOf(context).width < Quebra.celular) {
      // celular: cartão branco e compacto, como o início do app: bolha do
      // ícone em cima, o rótulo, o número e o detalhe
      return Superficie(
        onTap: onTap,
        padding: const EdgeInsets.all(Espaco.g),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            emblema3d ??
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: c.withValues(alpha: .10), shape: BoxShape.circle),
                  child: Icon(icone, color: c, size: 18),
                ),
            const SizedBox(height: Espaco.m),
            Text(
              valor,
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 21, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            Text(
              rotulo,
              style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: Cores.texto),
            ),
            if (variacao != null)
              Text(
                variacao!,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: corVar),
              ),
            if (detalhe != null) ...[const SizedBox(height: 2), Text(detalhe!, style: t.bodySmall)],
          ],
        ),
      );
    }
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(Raio.g),
      child: Superficie(
        onTap: onTap,
        padding: EdgeInsets.zero,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(Cores.superficie, c, 0.055)!, Cores.superficie], stops: const [0.0, 0.52]),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espaco.g + 2, vertical: Espaco.m + 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                emblema3d ??
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, 0.34)!, c]),
                        borderRadius: BorderRadius.circular(Raio.m),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1),
                        boxShadow: Sombras.flutuante(c),
                      ),
                      child: Icon(icone, color: Colors.white, size: 22),
                    ),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rotulo, style: t.bodySmall),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: Espaco.p,
                        runSpacing: Espaco.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            valor,
                            style: t.headlineSmall?.copyWith(fontSize: 27, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]),
                          ),
                          if (variacao != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                              decoration: BoxDecoration(color: corVar.withValues(alpha: .12), borderRadius: BorderRadius.circular(Raio.total)),
                              child: Text(
                                variacao!,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: corVar),
                              ),
                            ),
                        ],
                      ),
                      if (detalhe != null) ...[const SizedBox(height: 3), Text(detalhe!, style: t.bodySmall)],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return onTap == null ? card : Cartao3DInterativo(intensidade: 0.75, child: card);
  }
}

/// Bloco com título (e uma ação opcional à direita) e o conteúdo embaixo.
class Secao extends StatelessWidget {
  const Secao({super.key, required this.titulo, required this.child, this.subtitulo, this.acao});
  final String titulo;
  final String? subtitulo;
  final Widget? acao;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (_, c) {
              final cabecalho = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: t.titleMedium),
                  if (subtitulo != null) Text(subtitulo!, style: t.bodySmall),
                ],
              );
              if (acao == null) return cabecalho;
              if (c.maxWidth < Quebra.celular) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [cabecalho, const SizedBox(height: Espaco.m), acao!],
                );
              }
              return Row(children: [Expanded(child: cabecalho), const SizedBox(width: Espaco.m), acao!]);
            },
          ),
          const SizedBox(height: Espaco.g),
          child,
        ],
      ),
    );
  }
}

/// Etiqueta de status (ex.: "Infrequente", "Com PEI").
class Etiqueta extends StatelessWidget {
  const Etiqueta(this.texto, {super.key, this.cor, this.icone});
  final String texto;
  final Color? cor;
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    final c = cor ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Color.lerp(Cores.superficie, c, 0.10),
        borderRadius: BorderRadius.circular(Raio.total),
        border: Border.all(color: c.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icone != null) ...[Icon(icone, size: 14, color: c), const SizedBox(width: 4)],
          // texto longo quebra a linha (nunca estoura nem corta)
          Flexible(
            child: Text(
              texto,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aviso de algo que precisa de atenção: cartão claro com um ponto pulsando
/// (sem fundo nem borda colorida).
class Aviso extends StatelessWidget {
  const Aviso({super.key, required this.titulo, required this.texto, this.cor = Cores.alerta, this.icone = Icons.info_outline_rounded, this.acao});
  final String titulo;
  final String texto;
  final Color cor;
  final IconData icone;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Superficie(
      padding: const EdgeInsets.symmetric(horizontal: Espaco.g + 2, vertical: Espaco.g),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: cor.withValues(alpha: .1), borderRadius: BorderRadius.circular(Raio.m)),
                child: Icon(icone, color: cor, size: 20),
              ),
              Positioned(right: -4, top: -4, child: Pulso(cor: cor, tamanho: 8)),
            ],
          ),
          const SizedBox(width: Espaco.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: t.titleMedium?.copyWith(fontSize: 14.5)),
                const SizedBox(height: 2),
                Text(texto, style: t.bodySmall),
              ],
            ),
          ),
          if (acao != null) ...[const SizedBox(width: Espaco.m), acao!],
        ],
      ),
    );
  }
}

/// Quando uma lista não tem nada para mostrar.
class EstadoVazio extends StatelessWidget {
  const EstadoVazio({super.key, required this.titulo, required this.texto, this.icone = Icons.inbox_outlined, this.ilustracao3d});
  final String titulo;
  final String texto;
  final IconData icone;
  final Widget? ilustracao3d;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Espaco.xg),
      child: Column(
        children: [
          ilustracao3d ?? Icon(icone, size: 40, color: Cores.textoFraco),
          const SizedBox(height: Espaco.m),
          Text(titulo, style: t.titleMedium),
          const SizedBox(height: Espaco.xs),
          Text(texto, style: t.bodySmall, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
