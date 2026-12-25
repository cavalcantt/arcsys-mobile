import 'package:flutter/material.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

final sombraBarraCelular = [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: .12), blurRadius: 28, offset: const Offset(0, 10))];

class DestinoBarra {
  const DestinoBarra(this.rotulo, this.icone, this.iconeAtivo, {this.caminho, this.badge = 0});
  final String rotulo;
  final IconData icone;
  final IconData iconeAtivo;
  final String? caminho;
  final int badge;
}

class PilulaBarra extends StatelessWidget {
  const PilulaBarra({super.key, required this.destinos, required this.atual, required this.aoTocar});
  final List<DestinoBarra> destinos;
  final int atual;
  final ValueChanged<DestinoBarra> aoTocar;

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    return Container(
      height: 66,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), boxShadow: sombraBarraCelular),
      child: Row(
        children: [
          for (final (i, d) in destinos.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == atual,
                label: d.badge > 0 ? '${d.rotulo}, ${d.badge} pendentes' : d.rotulo,
                child: InkWell(
                  borderRadius: BorderRadius.circular(26),
                  onTap: () => aoTocar(d),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(color: i == atual ? cor.withValues(alpha: .10) : Colors.transparent, borderRadius: BorderRadius.circular(26)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(i == atual ? d.iconeAtivo : d.icone, size: 22, color: i == atual ? cor : Cores.textoSuave),
                            if (d.badge > 0)
                              Positioned(
                                right: -8,
                                top: -4,
                                child: Container(
                                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(color: Cores.perigo, borderRadius: BorderRadius.circular(10)),
                                  alignment: Alignment.center,
                                  child: Text(
                                    d.badge > 9 ? '9+' : '${d.badge}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, height: 1),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              d.rotulo,
                              maxLines: 1,
                              style: TextStyle(fontSize: 11, height: 1.2, fontWeight: i == atual ? FontWeight.w700 : FontWeight.w500, color: i == atual ? cor : Cores.textoSuave),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BotaoFlutuanteCelular extends StatelessWidget {
  const BotaoFlutuanteCelular({super.key, required this.icone, required this.dica, required this.aoTocar, this.rotulo});
  final IconData icone;
  final String dica;
  final VoidCallback aoTocar;
  final String? rotulo;

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: dica,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(cor, Colors.white, .22)!, cor]),
          boxShadow: [BoxShadow(color: cor.withValues(alpha: .35), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: aoTocar,
            child: SizedBox(
              width: 64,
              height: 64,
              child: rotulo == null
                  ? Icon(icone, color: Colors.white, size: 28)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icone, color: Colors.white, size: 24),
                        const SizedBox(height: 1),
                        Text(
                          rotulo!,
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, height: 1),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class SeletorVisaoCelular extends StatelessWidget {
  const SeletorVisaoCelular({super.key, required this.operacao, required this.aoMudar});
  final bool operacao;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    Widget botao(String rotulo, IconData icone, bool ativo, VoidCallback onTap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(Raio.m),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: ativo ? cor.withValues(alpha: .12) : Colors.transparent,
            borderRadius: BorderRadius.circular(Raio.m),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, size: 18, color: ativo ? cor : Cores.textoSuave),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: ativo ? FontWeight.w700 : FontWeight.w500, color: ativo ? cor : Cores.textoSuave),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Superficie(
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          botao('Gestão', Icons.space_dashboard_outlined, !operacao, () => aoMudar(false)),
          const SizedBox(width: 6),
          botao('Operação', Icons.qr_code_scanner_rounded, operacao, () => aoMudar(true)),
        ],
      ),
    );
  }
}
