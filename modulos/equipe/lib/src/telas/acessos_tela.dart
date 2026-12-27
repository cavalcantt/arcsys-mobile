import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/equipe.dart';
import 'acessos_profissional.dart';

/// Quem vê o quê: cada tela de cada módulo por cargo ou com exceções
/// individuais por profissional.
class AcessosTela extends ConsumerStatefulWidget {
  const AcessosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Quem vê o quê', texto: 'Controle o acesso de forma geral por cargo ou de forma individual por profissional.'),
    PassoAjuda(alvo: 'grade', titulo: 'Por cargo', texto: 'Marque ou desmarque para mudar o padrão do cargo. A seta volta a tela para o padrão do módulo.'),
    PassoAjuda(alvo: 'grade', titulo: 'Por profissional', texto: 'Escolha a pessoa para liberar ou bloquear telas só para ela, por cima do cargo.'),
  ];

  @override
  ConsumerState<AcessosTela> createState() => _AcessosTelaState();
}

class _AcessosTelaState extends ConsumerState<AcessosTela> {
  Cargo _cargoSel = Cargo.almoxarife;
  bool _porProfissional = false;
  String? _profissionalCod;

  Widget _seletorModo(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    Widget item(String rotulo, IconData icone, bool ativo, VoidCallback onTap) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(Raio.m),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                color: ativo ? cor.withValues(alpha: .12) : Colors.transparent,
                borderRadius: BorderRadius.circular(Raio.m),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icone, size: 17, color: ativo ? cor : Cores.textoSuave),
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
          item('Por cargo', Icons.badge_outlined, !_porProfissional, () => setState(() => _porProfissional = false)),
          const SizedBox(width: 6),
          item('Por profissional', Icons.person_outline_rounded, _porProfissional, () => setState(() => _porProfissional = true)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grupos = ref.watch(telasDoPortalProvider);
    final regras = ref.watch(regrasCargoProvider);
    final equipe = ref.watch(profissionaisProvider);
    final ativos = equipe.where((p) => p.ativo).toList()..sort((a, b) => a.nome.compareTo(b.nome));
    final prof = ativos.where((p) => p.codigo == _profissionalCod).firstOrNull ?? ativos.firstOrNull;
    final org = ref.watch(organizacaoProvider);
    final t = Theme.of(context).textTheme;
    final ajustadas = regras.length;
    final celular = MediaQuery.sizeOf(context).width < Quebra.celular;

    if (celular) {
      return ListaCelular(
        filhos: [
          Text('Quem vê o quê', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 30)),
          const SizedBox(height: 4),
          Text('Limite o acesso por cargo ou por profissional', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: 16),
          _seletorModo(context),
          const SizedBox(height: Espaco.m),
          if (_porProfissional)
            AcessosPorProfissional(
              profissional: prof,
              ativos: ativos,
              aoEscolher: (cod) => setState(() => _profissionalCod = cod),
              grupos: grupos,
              regras: regras,
            )
          else ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final c in cargosEmpresa) ...[
                    ChoiceChip(
                      label: Text(c.rotulo),
                      selected: _cargoSel == c,
                      onSelected: (_) => setState(() => _cargoSel = c),
                    ),
                    const SizedBox(width: Espaco.p),
                  ],
                ],
              ),
            ),
            const SizedBox(height: Espaco.m),
            if (ajustadas > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: Espaco.m),
                child: DicaSistema(texto: '$ajustadas ${ajustadas == 1 ? 'tela está' : 'telas estão'} fora do padrão do módulo.'),
              ),
            for (final g in grupos)
              Padding(
                padding: const EdgeInsets.only(bottom: Espaco.m),
                child: Secao(
                  titulo: g.id.nomePara(org.tipo),
                  subtitulo: '${g.telas.length} telas · ${equipe.where((p) => p.ativo && p.modulos.contains(g.id)).length} pessoas',
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        for (final (i, tela) in g.telas.indexed) ...[
                          if (i > 0) const Divider(height: 1),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(tela.icone, size: 20, color: Cores.textoSuave),
                            title: Text(tela.titulo, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                            subtitle: regras.containsKey(tela.caminho)
                                ? Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 4,
                                    children: [
                                      const Etiqueta('Personalizada', cor: Cores.alerta),
                                      TextButton(
                                        onPressed: () => ref.read(regrasCargoProvider.notifier).restaurar(tela.caminho),
                                        child: const Text('Restaurar'),
                                      ),
                                    ],
                                  )
                                : null,
                            value: RegrasAcesso.cargoVe(tela, _cargoSel, regras),
                            onChanged: (_) => ref.read(regrasCargoProvider.notifier).alternar(tela, _cargoSel),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      );
    }

    return TelaPadrao(
      titulo: 'Quem vê o quê',
      subtitulo: 'Limite o acesso por cargo ou diretamente por profissional',
      passos: AcessosTela.passos,
      filhos: [
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: _seletorModo(context)),
        if (_porProfissional)
          AcessosPorProfissional(
            profissional: prof,
            ativos: ativos,
            aoEscolher: (cod) => setState(() => _profissionalCod = cod),
            grupos: grupos,
            regras: regras,
          )
        else ...[
          if (ajustadas > 0) DicaSistema(texto: '$ajustadas ${ajustadas == 1 ? 'tela está' : 'telas estão'} fora do padrão do módulo. Use a seta da linha para voltar ao padrão.'),
          AlvoAjuda(
            id: 'grade',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final g in grupos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Espaco.g),
                    child: Secao(
                      titulo: g.id.nomePara(org.tipo),
                      subtitulo: '${g.telas.length} telas · ${equipe.where((p) => p.ativo && p.modulos.contains(g.id)).length} pessoas abrem este módulo',
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Table(
                          defaultColumnWidth: const FixedColumnWidth(104),
                          columnWidths: const {0: FixedColumnWidth(260), 1: FixedColumnWidth(44)},
                          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                          children: [
                            TableRow(
                              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cores.borda))),
                              children: [
                                Padding(padding: const EdgeInsets.all(Espaco.p), child: Text('Tela', style: t.labelLarge)),
                                const SizedBox.shrink(),
                                for (final c in cargosEmpresa)
                                  Padding(
                                    padding: const EdgeInsets.all(Espaco.p),
                                    child: Text(c.rotulo, textAlign: TextAlign.center, style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700)),
                                  ),
                              ],
                            ),
                            for (final tela in g.telas)
                              TableRow(
                                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cores.borda))),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: Espaco.p, vertical: 6),
                                    child: Row(
                                      children: [
                                        Icon(tela.icone, size: 18, color: Cores.textoSuave),
                                        const SizedBox(width: Espaco.p),
                                        Expanded(child: Text(tela.titulo, style: t.bodyMedium)),
                                      ],
                                    ),
                                  ),
                                  regras.containsKey(tela.caminho)
                                      ? IconButton(
                                          tooltip: 'Voltar ao padrão do módulo',
                                          onPressed: () => ref.read(regrasCargoProvider.notifier).restaurar(tela.caminho),
                                          icon: const Icon(Icons.undo_rounded, size: 18),
                                        )
                                      : const SizedBox.shrink(),
                                  for (final c in cargosEmpresa)
                                    Center(
                                      child: Checkbox(value: RegrasAcesso.cargoVe(tela, c, regras), onChanged: (_) => ref.read(regrasCargoProvider.notifier).alternar(tela, c)),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
