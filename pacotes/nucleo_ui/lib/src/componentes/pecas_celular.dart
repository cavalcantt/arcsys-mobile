import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema/tokens.dart';
import 'movimento.dart';

export 'pecas_celular_destaque.dart';

/// Peças do celular no padrão do estoque: cartões brancos bem arredondados,
/// sem borda, sombra larga e suave; números grandes; o que precisa de atenção
/// deslizando para o lado. Os módulos montam o início do celular com elas.

/// Raio e sombra dos cartões do celular.
const raioCartaoCelular = 22.0;
final sombraCartaoCelular = [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: .06), blurRadius: 24, offset: const Offset(0, 8))];

const _dias = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];
const _meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

/// Lista do início do celular: cada bloco entra subindo, um depois do outro.
class ListaCelular extends StatelessWidget {
  const ListaCelular({super.key, required this.filhos});
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      for (final (i, f) in filhos.indexed)
        Entrada(
          atraso: Duration(milliseconds: math.min(i, 8) * 45),
          deslocamento: 14,
          child: f,
        ),
    ],
  );
}

/// "quinta, 11 de dezembro" e a saudação grande com o primeiro nome.
class SaudacaoCelular extends StatelessWidget {
  const SaudacaoCelular({super.key, required this.agora, required this.nome, this.saudacao});
  final DateTime agora;
  final String nome;

  /// Texto no lugar de "Bom dia" (ex.: o nome do módulo).
  final String? saudacao;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final limpo = nome.trim();
    final primeiro = limpo.isEmpty ? '' : limpo.split(RegExp(r'\s+')).first;
    final h = agora.hour;
    final ola = saudacao ?? (h >= 5 && h < 12 ? 'Bom dia' : (h >= 12 && h < 18 ? 'Boa tarde' : 'Boa noite'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${_dias[agora.weekday - 1]}, ${agora.day} de ${_meses[agora.month - 1]}', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: 2),
          Text('$ola${primeiro.isEmpty ? '' : ',\n$primeiro'}', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.08, letterSpacing: -.6, fontSize: 32)),
        ],
      ),
    );
  }
}

/// Cartão branco do celular. Ao tocar, inclina em 3D para o lado do dedo e
/// afunda um pouco, como um botão físico.
class CartaoCelular extends StatefulWidget {
  const CartaoCelular({super.key, required this.child, this.aoTocar, this.padding = const EdgeInsets.all(18), this.cor});
  final Widget child;
  final VoidCallback? aoTocar;
  final EdgeInsets padding;

  /// Fundo (padrão: branco).
  final Color? cor;

  @override
  State<CartaoCelular> createState() => _CartaoCelularState();
}

class _CartaoCelularState extends State<CartaoCelular> {
  Offset? _toque;
  Size _tamanho = Size.zero;

  @override
  Widget build(BuildContext context) {
    final t = _toque;
    var matriz = Matrix4.identity();
    if (t != null && _tamanho.width > 0) {
      final dx = (t.dx / _tamanho.width - .5).clamp(-.5, .5);
      final dy = (t.dy / _tamanho.height - .5).clamp(-.5, .5);
      matriz = Matrix4.identity()
        ..setEntry(3, 2, .0012)
        ..rotateX(-dy * .16)
        ..rotateY(dx * .16)
        ..scaleByDouble(.975, .975, 1, 1);
    }
    final conteudo = DecoratedBox(
      decoration: BoxDecoration(color: widget.cor ?? Colors.white, borderRadius: BorderRadius.circular(raioCartaoCelular), boxShadow: sombraCartaoCelular),
      child: Padding(padding: widget.padding, child: widget.child),
    );
    if (widget.aoTocar == null) return conteudo;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => setState(() {
          _tamanho = context.size ?? Size.zero;
          _toque = d.localPosition;
        }),
        onTapCancel: () => setState(() => _toque = null),
        onTapUp: (_) => setState(() => _toque = null),
        onTap: widget.aoTocar,
        child: TweenAnimationBuilder<Matrix4>(
          tween: Matrix4Tween(end: matriz),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          builder: (_, m, filho) => Transform(transform: m, alignment: Alignment.center, child: filho),
          child: conteudo,
        ),
      ),
    );
  }
}

/// Bolinha com ícone na cor do assunto.
class BolhaCelular extends StatelessWidget {
  const BolhaCelular({super.key, required this.icone, required this.cor, this.tamanho = 44});
  final IconData icone;
  final Color cor;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Container(
    width: tamanho,
    height: tamanho,
    decoration: BoxDecoration(color: cor.withValues(alpha: .10), shape: BoxShape.circle),
    child: Icon(icone, color: cor, size: tamanho * .48),
  );
}

/// Etiqueta arredondada (pílula) com fundo claro da cor.
class ChipCelular extends StatelessWidget {
  const ChipCelular({super.key, required this.texto, required this.cor});
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: cor.withValues(alpha: .10), borderRadius: BorderRadius.circular(999)),
    child: Text(
      texto,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cor),
    ),
  );
}

/// Cartão pequeno da grade de dois: bolha, seta, número e rótulo.
class MiniCelular extends StatelessWidget {
  const MiniCelular({super.key, required this.icone, required this.cor, required this.valor, required this.rotulo, this.aoTocar});
  final IconData icone;
  final Color cor;
  final String valor;
  final String rotulo;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return CartaoCelular(
      aoTocar: aoTocar,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BolhaCelular(icone: icone, cor: cor, tamanho: 36),
              const Spacer(),
              if (aoTocar != null) const Icon(Icons.arrow_outward_rounded, size: 18, color: Cores.textoFraco),
            ],
          ),
          const SizedBox(height: 14),
          Text(valor, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          Text(rotulo, style: t.bodySmall?.copyWith(fontSize: 13)),
        ],
      ),
    );
  }
}

/// Dois mini cartões lado a lado, da mesma altura.
class ParCelular extends StatelessWidget {
  const ParCelular({super.key, required this.a, required this.b});
  final Widget a;
  final Widget b;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      ),
    ),
  );
}

/// Título de bloco ("Precisa de atenção 3") com a seta de ver tudo.
class CabecaCelular extends StatelessWidget {
  const CabecaCelular({super.key, required this.titulo, this.contagem, this.aoVer});
  final String titulo;
  final int? contagem;
  final VoidCallback? aoVer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(titulo, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 18)),
                ),
                if (contagem != null && contagem! > 0) ...[const SizedBox(width: 8), ChipCelular(texto: '$contagem', cor: Cores.perigo)],
              ],
            ),
          ),
          if (aoVer != null) IconButton(tooltip: 'Ver todos', onPressed: aoVer, icon: const Icon(Icons.arrow_forward_rounded, size: 20)),
        ],
      ),
    );
  }
}

/// Cartões que deslizam para o lado, todos com a altura do maior.
class DeslizaCelular extends StatelessWidget {
  const DeslizaCelular({super.key, required this.filhos, this.largura = 236});
  final List<Widget> filhos;
  final double largura;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, f) in filhos.indexed) ...[if (i > 0) const SizedBox(width: 12), SizedBox(width: largura, child: f)],
        ],
      ),
    ),
  );
}

/// Cartão de atenção (para o deslizar): a etiqueta, o nome e a explicação.
class AlertaCelular extends StatelessWidget {
  const AlertaCelular({super.key, required this.etiqueta, required this.cor, required this.titulo, required this.texto, this.aoTocar});
  final String etiqueta;
  final Color cor;
  final String titulo;
  final String texto;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return CartaoCelular(
      aoTocar: aoTocar,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChipCelular(texto: etiqueta, cor: cor),
          const SizedBox(height: 12),
          Text(titulo, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(texto, style: t.bodySmall),
        ],
      ),
    );
  }
}

/// Uma linha das listas do celular: ícone em quadrado arredondado, título,
/// detalhe e o valor à direita.
class LinhaCelular extends StatelessWidget {
  const LinhaCelular({super.key, required this.icone, required this.cor, required this.titulo, required this.detalhe, this.direita, this.aoTocar});
  final IconData icone;
  final Color cor;
  final String titulo;
  final String detalhe;
  final Widget? direita;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: cor.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
              child: Icon(icone, size: 19, color: cor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text(detalhe, style: t.bodySmall),
                ],
              ),
            ),
            if (direita != null) ...[const SizedBox(width: 8), direita!],
          ],
        ),
      ),
    );
  }
}

/// Cartão com várias [LinhaCelular] separadas por linha fina.
class ListaLinhasCelular extends StatelessWidget {
  const ListaLinhasCelular({super.key, required this.linhas, this.vazio});
  final List<Widget> linhas;
  final String? vazio;

  @override
  Widget build(BuildContext context) => CartaoCelular(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: linhas.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(vazio ?? 'Nada por aqui.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Cores.textoSuave)),
          )
        : Column(
            children: [
              for (final (i, l) in linhas.indexed) ...[if (i > 0) const Divider(height: 1, indent: 54), l],
            ],
          ),
  );
}

/// Botão grande de ação do celular (largo, em pílula).
class AcaoCelular extends StatelessWidget {
  const AcaoCelular({super.key, required this.icone, required this.rotulo, required this.aoTocar, this.cheio = true});
  final IconData icone;
  final String rotulo;
  final VoidCallback? aoTocar;
  final bool cheio;

  @override
  Widget build(BuildContext context) {
    final estilo = FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder());
    return cheio
        ? FilledButton.icon(style: estilo, onPressed: aoTocar, icon: Icon(icone, size: 20), label: Text(rotulo))
        : FilledButton.tonalIcon(style: estilo, onPressed: aoTocar, icon: Icon(icone, size: 20), label: Text(rotulo));
  }
}
