import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/equipe.dart';

/// Quem vê o quê: cada tela de cada módulo e os cargos que a veem. Marque ou
/// desmarque para mudar o padrão do cargo; vale na hora para todos daquele
/// cargo (menos quem tem exceção própria, no cadastro da pessoa).
class AcessosTela extends ConsumerStatefulWidget {
  const AcessosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Quem vê o quê', texto: 'Cada linha é uma tela; cada coluna, um cargo. Marcado: o cargo vê a tela no menu e pode abrir.'),
    PassoAjuda(alvo: 'grade', titulo: 'Mudar o padrão', texto: 'Toque na marca para liberar ou esconder. Vale na hora para todo mundo do cargo. A seta volta a tela para o padrão do módulo.'),
    PassoAjuda(alvo: 'grade', titulo: 'Exceção de uma pessoa', texto: 'Para liberar ou esconder só para alguém, abra a pessoa em Profissionais: lá a exceção vale por cima do cargo.'),
  ];

  @override
  ConsumerState<AcessosTela> createState() => _AcessosTelaState();
}

class _AcessosTelaState extends ConsumerState<AcessosTela> {
  Cargo _cargoSel = Cargo.almoxarife;

  @override
  Widget build(BuildContext context) {
    final grupos = ref.watch(telasDoPortalProvider);
    final regras = ref.watch(regrasCargoProvider);
    final equipe = ref.watch(profissionaisProvider);
    final org = ref.watch(organizacaoProvider);
    final t = Theme.of(context).textTheme;
    final ajustadas = regras.length;
    final celular = MediaQuery.sizeOf(context).width < Quebra.celular;

    if (celular) {
      return ListaCelular(
        filhos: [
          Text('Quem vê o quê', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 30)),
          const SizedBox(height: 4),
          Text('Escolha o cargo e ajuste as telas liberadas', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: 16),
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
      );
    }

    return TelaPadrao(
      titulo: 'Quem vê o quê',
      subtitulo: 'O acesso de cada cargo a cada tela',
      passos: AcessosTela.passos,
      filhos: [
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
                            decoration: const BoxDecoration(
                              border: Border(bottom: BorderSide(color: Cores.borda)),
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(Espaco.p),
                                child: Text('Tela', style: t.labelLarge),
                              ),
                              const SizedBox.shrink(),
                              for (final c in cargosEmpresa)
                                Padding(
                                  padding: const EdgeInsets.all(Espaco.p),
                                  child: Text(
                                    c.rotulo,
                                    textAlign: TextAlign.center,
                                    style: t.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                            ],
                          ),
                          for (final tela in g.telas)
                            TableRow(
                              decoration: const BoxDecoration(
                                border: Border(bottom: BorderSide(color: Cores.borda)),
                              ),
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
    );
  }
}
