import 'dart:ui';

import 'package:flutter/material.dart';

import '../tema/tokens.dart';

/// Abre a modal padrão da plataforma. Toda modal tem o mesmo tamanho
/// (perto de metade da tela: 56% da largura e 76% da altura, entre 560 e
/// 960 px de largura). No celular vira tela cheia. Entra subindo e com fade.
Future<T?> mostrarModal<T>(
  BuildContext context, {
  required String titulo,
  required Widget Function(BuildContext context) conteudo,
  String? subtitulo,
  List<Widget> Function(BuildContext context)? acoes,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: const Color(0x661B1F36),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, _, _) => _ModalPadrao(titulo: titulo, subtitulo: subtitulo, conteudo: conteudo, acoes: acoes),
    transitionBuilder: (context, a, _, filho) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      final bloco = FadeTransition(
        opacity: c,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(c),
          child: ScaleTransition(scale: Tween(begin: .97, end: 1.0).animate(c), child: filho),
        ),
      );
      if (MediaQuery.sizeOf(context).width < Quebra.celular || a.value <= 0.05) return bloco;
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6 * a.value, sigmaY: 6 * a.value),
        child: bloco,
      );
    },
  );
}

class _ModalPadrao extends StatelessWidget {
  const _ModalPadrao({required this.titulo, required this.subtitulo, required this.conteudo, required this.acoes});
  final String titulo;
  final String? subtitulo;
  final Widget Function(BuildContext) conteudo;
  final List<Widget> Function(BuildContext)? acoes;

  @override
  Widget build(BuildContext context) {
    final tela = MediaQuery.sizeOf(context);
    final celular = tela.width < Quebra.celular;
    final largura = celular ? tela.width : (tela.width * Medidas.modalLargura).clamp(Medidas.modalLarguraMinima, Medidas.modalLarguraMaxima);
    final altura = celular ? tela.height : tela.height * Medidas.modalAltura;
    final t = Theme.of(context).textTheme;
    final botoes = acoes?.call(context) ?? const <Widget>[];
    return Center(
      child: Material(
        color: Cores.superficie,
        shape: celular
            ? null
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Raio.xg),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
              ),
        clipBehavior: Clip.antiAlias,
        elevation: 16,
        shadowColor: const Color(0x3D0F172A),
        child: SizedBox(
          width: largura.toDouble(),
          height: altura,
          child: SafeArea(
            top: celular,
            bottom: celular,
            left: false,
            right: false,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Espaco.xg, Espaco.gg, Espaco.g, Espaco.g),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(titulo, style: t.titleLarge),
                          if (subtitulo != null) ...[const SizedBox(height: Espaco.xs), Text(subtitulo!, style: t.bodyMedium?.copyWith(color: Cores.textoSuave))],
                        ],
                      ),
                    ),
                    IconButton(tooltip: 'Fechar', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close_rounded)),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Espaco.xg, Espaco.gg, Espaco.xg, Espaco.gg), child: conteudo(context)),
              ),
              if (botoes.isNotEmpty) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Espaco.xg, vertical: Espaco.g),
                  // computador: uma linha (o Spacer empurra os botões); celular:
                  // os botões descem de linha em vez de estourar (sem o Spacer)
                  child: celular
                      ? Wrap(
                          alignment: WrapAlignment.end,
                          spacing: Espaco.m,
                          runSpacing: Espaco.p,
                          children: [
                            for (final b in botoes)
                              if (b is! Spacer) b,
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            for (final (i, b) in botoes.indexed) ...[if (i > 0 && b is! Spacer && botoes[i - 1] is! Spacer) const SizedBox(width: Espaco.m), b],
                          ],
                        ),
                ),
              ],
            ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Um passo do assistente de cadastro.
@immutable
class PassoCadastro {
  const PassoCadastro({required this.titulo, required this.construir, this.valido});
  final String titulo;
  final WidgetBuilder construir;

  /// Se devolver falso, o "Próximo" fica desligado.
  final bool Function()? valido;
}

/// Cadastro em passos (wizard) dentro da modal padrão: barra de etapas em cima,
/// o passo atual no meio e Voltar / Próximo / Concluir embaixo.
/// [preenchimentoRapido] liga o botão "Preenchimento rápido", que completa os
/// campos com os valores mais comuns para a pessoa só revisar.
Future<bool?> mostrarCadastroEmPassos(
  BuildContext context, {
  required String titulo,
  required List<PassoCadastro> passos,
  required Future<void> Function() aoConcluir,
  String? subtitulo,
  VoidCallback? preenchimentoRapido,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Cadastro',
    barrierColor: const Color(0x661B1F36),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (context, _, _) => _Assistente(titulo: titulo, subtitulo: subtitulo, passos: passos, aoConcluir: aoConcluir, preenchimentoRapido: preenchimentoRapido),
    transitionBuilder: (context, a, _, filho) {
      final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: c,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(c),
          child: filho,
        ),
      );
    },
  );
}

class _Assistente extends StatefulWidget {
  const _Assistente({required this.titulo, required this.subtitulo, required this.passos, required this.aoConcluir, required this.preenchimentoRapido});
  final String titulo;
  final String? subtitulo;
  final List<PassoCadastro> passos;
  final Future<void> Function() aoConcluir;
  final VoidCallback? preenchimentoRapido;

  @override
  State<_Assistente> createState() => _AssistenteState();
}

class _AssistenteState extends State<_Assistente> {
  int _i = 0;
  bool _salvando = false;

  bool get _ultimo => _i == widget.passos.length - 1;

  @override
  Widget build(BuildContext context) {
    final passo = widget.passos[_i];
    final pode = passo.valido?.call() ?? true;
    return _ModalPadrao(
      titulo: widget.titulo,
      subtitulo: widget.subtitulo,
      conteudo: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Etapas(titulos: [for (final p in widget.passos) p.titulo], atual: _i),
          const SizedBox(height: Espaco.gg),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (filho, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(.03, 0), end: Offset.zero).animate(a),
                child: filho,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(_i),
              child: StatefulBuilder(builder: (context, _) => passo.construir(context)),
            ),
          ),
        ],
      ),
      acoes: (context) => [
        if (widget.preenchimentoRapido != null)
          TextButton.icon(onPressed: () => setState(widget.preenchimentoRapido!), icon: const Icon(Icons.bolt_rounded, size: 18), label: const Text('Preenchimento rápido')),
        const Spacer(),
        if (_i > 0) OutlinedButton(onPressed: () => setState(() => _i--), child: const Text('Voltar')),
        FilledButton(
          onPressed: !pode || _salvando
              ? null
              : () async {
                  if (!_ultimo) return setState(() => _i++);
                  setState(() => _salvando = true);
                  await widget.aoConcluir();
                  if (context.mounted) Navigator.of(context).pop(true);
                },
          child: Text(_ultimo ? (_salvando ? 'Salvando' : 'Concluir') : 'Próximo'),
        ),
      ],
    );
  }
}

class _Etapas extends StatelessWidget {
  const _Etapas({required this.titulos, required this.atual});
  final List<String> titulos;
  final int atual;

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    final t = Theme.of(context).textTheme;
    final compacto = MediaQuery.sizeOf(context).width < Quebra.celular;
    return Row(
      children: [
        for (final (i, titulo) in titulos.indexed) ...[
          if (i > 0)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 2,
                margin: EdgeInsets.symmetric(horizontal: compacto ? Espaco.xs : Espaco.p),
                color: i <= atual ? cor : Cores.borda,
              ),
            ),
          Flexible(
            flex: compacto ? 2 : 0,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: i <= atual ? cor : Cores.fundo),
                  child: i < atual
                      ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                      : Text(
                          '${i + 1}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: i == atual ? Colors.white : Cores.textoSuave),
                        ),
                ),
                const SizedBox(height: Espaco.xs),
                if (!compacto || i == atual)
                  Text(
                    titulo,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: t.bodySmall?.copyWith(color: i == atual ? Cores.texto : Cores.textoSuave, fontWeight: i == atual ? FontWeight.w700 : null),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
