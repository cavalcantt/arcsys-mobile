import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/enderecos.dart';
import '../widgets/apoio.dart';
import '../widgets/mapa_celular.dart';
import '../widgets/mapa_galpao.dart';
import '../widgets/regras_volumes.dart';

/// Mapa do estoque: o galpão de cada local em 3D, com as estantes, os volumes
/// de cada posição e as operações (entrada, baixa, contagem, transferência)
/// feitas direto na posição. Dá para abrir em tela cheia.
class MapaEstoqueTela extends ConsumerStatefulWidget {
  const MapaEstoqueTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Mapa do estoque', texto: 'O galpão de cada local, como ele é. Cada estante é um corredor; cada vão é uma posição (corredor e nível) com o item guardado ali.'),
    PassoAjuda(alvo: 'locais', titulo: 'Escolha o local', texto: 'Aparecem os locais que têm prateleiras. Os corredores e níveis vêm do cadastro de locais.'),
    PassoAjuda(
      alvo: 'mapa',
      titulo: 'Ande pelo galpão',
      texto: 'Arraste para girar, botão direito ou WASD para andar e a roda para aproximar. Os botões levam a câmera a cada corredor; "Precisa de atenção" vai no que está mais vazio; a busca acha o item. O raio-x mostra a situação de cada posição e o tour passa por tudo sozinho.',
    ),
    PassoAjuda(
      alvo: 'mapa',
      titulo: 'Opere pela posição',
      texto: 'Clique numa posição: o cartão mostra a situação e os botões Entrada, Baixa, Contagem e Transferir. A contagem compara com o sistema e lança a diferença como ajuste.',
    ),
    PassoAjuda(
      alvo: 'mapa',
      titulo: 'Como ler a prateleira',
      texto: 'A quantidade de volumes é um padrão, não a quantidade real: 5 tudo certo, 3 diminuindo, 2 atenção, 1 acabando e vazia é que acabou. As faixas de cada um ficam em Regras da prateleira e aparecem no cartão de cada item. A etiqueta da viga tem o número do item e a cor; a bolinha que flutua pede atenção.',
    ),
  ];

  @override
  ConsumerState<MapaEstoqueTela> createState() => _MapaEstoqueTelaState();
}

class _MapaEstoqueTelaState extends ConsumerState<MapaEstoqueTela> {
  String? _local;
  bool _grade = false;

  /// Expandido: o galpão ocupa a área toda do conteúdo, na mesma página
  /// (o menu continua funcionando).
  bool _cheio = false;

  /// Estante nova = corredor novo no local. Já sugere a próxima letra.
  Future<void> _novaEstante(LocalEstoque local) {
    final usadas = local.corredores.map((c) => c.toUpperCase()).toSet();
    var sugestao = 'A';
    for (var c = 'A'.codeUnitAt(0); c <= 'Z'.codeUnitAt(0); c++) {
      if (!usadas.contains(String.fromCharCode(c))) {
        sugestao = String.fromCharCode(c);
        break;
      }
    }
    final nome = TextEditingController(text: sugestao);
    return abrirFormularioSimples(
      context,
      titulo: 'Nova estante em ${local.nome}',
      subtitulo: 'Cada estante é um corredor com ${Formato.plural(local.niveis, 'nível', 'níveis')}. As posições já ficam livres para guardar.',
      textoSalvar: 'Criar estante',
      campos: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nome,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Nome do corredor', hintText: 'E'),
          ),
          const SizedBox(height: Espaco.m),
          const DicaSistema(texto: 'Para mudar a quantidade de níveis ou tirar uma estante, use Editar prateleiras.'),
        ],
      ),
      salvar: () {
        final n = nome.text.trim().toUpperCase();
        if (n.isEmpty) return 'Dê um nome ao corredor.';
        if (usadas.contains(n)) return 'Já existe o corredor $n neste local.';
        return tentar(() {
          ref.read(cadastrosProvider.notifier).salvarLocal(local.copyWith(corredores: [...local.corredores, n]));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Estante $n criada em ${local.nome}.')));
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final enderecos = ref.watch(enderecosProvider);
    final comPrateleira = [
      for (final l in cad.locaisAtivos)
        if (l.temPrateleiras) l,
    ];
    if (comPrateleira.isEmpty) {
      final noCelular = MediaQuery.sizeOf(context).shortestSide < Quebra.celular;
      return TelaPadrao(
        titulo: 'Mapa do estoque',
        passos: MapaEstoqueTela.passos,
        filhos: [
          EstadoVazio(
            titulo: noCelular ? 'Nenhuma prateleira cadastrada' : 'Nenhum local com prateleiras',
            texto: noCelular
                ? 'Cadastre os corredores e níveis dos locais no Portal Web (Estoque › Locais e prateleiras) para visualizar o galpão em 3D aqui.'
                : 'Cadastre os corredores e níveis em Locais e prateleiras.',
            icone: Icons.shelves,
          ),
          Center(
            child: FilledButton(
              onPressed: () => context.go(noCelular ? '/estoque' : '/estoque/locais'),
              child: Text(noCelular ? 'Voltar ao início' : 'Ir para Locais'),
            ),
          ),
        ],
      );
    }
    final local = comPrateleira.firstWhere((l) => l.codigo == _local, orElse: () => comPrateleira.first);
    // celular: o galpão ocupa a tela; os cadastros de prateleira ficam no computador
    if (MediaQuery.sizeOf(context).shortestSide < Quebra.celular) {
      return MapaCelular(locais: comPrateleira, local: local, aoMudarLocal: (v) => setState(() => _local = v));
    }
    if (_cheio && !_grade) {
      return LayoutBuilder(
        builder: (context, c) => Padding(
          padding: const EdgeInsets.all(Espaco.m),
          child: MapaGalpao(local: local, altura: c.hasBoundedHeight ? (c.maxHeight - 110).clamp(420, 4000).toDouble() : 680, telaCheia: true, aoTelaCheia: () => setState(() => _cheio = false)),
        ),
      );
    }
    final ocupadas = enderecos.ocupadosEm(local.codigo).length;

    final fora = <(String, String), double>{};
    for (final s in motor.saldos.where((s) => !(cad.local(s.local)?.temPrateleiras ?? false))) {
      fora[(s.local, s.item)] = (fora[(s.local, s.item)] ?? 0) + s.quantidade;
    }

    return TelaPadrao(
      titulo: 'Mapa do estoque',
      subtitulo: 'O galpão em 3D: veja, procure e opere em cada posição',
      passos: MapaEstoqueTela.passos,
      filhos: [
        AlvoAjuda(
          id: 'locais',
          child: Row(
            children: [
              Expanded(
                child: comPrateleira.length <= 5
                    ? SeletorCapsulaFluida<String>(
                        valorSelecionado: local.codigo,
                        proporcional: true,
                        itens: [
                          for (final l in comPrateleira) ItemCapsula(valor: l.codigo, rotulo: l.nome, icone: l.tipo.icone, badge: '${enderecos.ocupadosEm(l.codigo).length}/${l.enderecos.length}'),
                        ],
                        aoMudar: (v) => setState(() => _local = v),
                      )
                    // muitos locais: lista com busca em vez de abas
                    : DropdownMenu<String>(
                        key: ValueKey('locais${comPrateleira.length}'),
                        initialSelection: local.codigo,
                        enableFilter: true,
                        requestFocusOnTap: true,
                        expandedInsets: EdgeInsets.zero,
                        leadingIcon: const Icon(Icons.warehouse_outlined),
                        label: Text('Local (${comPrateleira.length} com prateleiras)'),
                        dropdownMenuEntries: [
                          for (final l in comPrateleira)
                            DropdownMenuEntry(
                              value: l.codigo,
                              label: l.nome,
                              leadingIcon: Icon(l.tipo.icone, size: 18),
                              trailingIcon: Text('${enderecos.ocupadosEm(l.codigo).length}/${l.enderecos.length}'),
                            ),
                        ],
                        onSelected: (v) => setState(() => _local = v ?? _local),
                      ),
              ),
              const SizedBox(width: Espaco.m),
              OutlinedButton.icon(onPressed: () => abrirLocal(context, ref), icon: const Icon(Icons.add_home_work_outlined, size: 18), label: const Text('Novo local')),
            ],
          ),
        ),
        AlvoAjuda(
          id: 'mapa',
          child: Secao(
            titulo: local.nome,
            acao: Wrap(
              spacing: Espaco.p,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: _grade ? 'Ver em 3D' : 'Ver em grade',
                  onPressed: () => setState(() => _grade = !_grade),
                  icon: Icon(_grade ? Icons.view_in_ar_rounded : Icons.grid_view_rounded, size: 20),
                ),
                OutlinedButton.icon(onPressed: () => abrirRegrasPrateleira(context, ref), icon: const Icon(Icons.rule_rounded, size: 18), label: const Text('Regras da prateleira')),
                OutlinedButton.icon(onPressed: () => _novaEstante(local), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Nova estante')),
                OutlinedButton.icon(
                  onPressed: () => abrirLocal(context, ref, editar: local),
                  icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                  label: const Text('Editar prateleiras'),
                ),
              ],
            ),
            subtitulo:
                '${Formato.plural(local.corredores.length, 'corredor', 'corredores')} · ${Formato.plural(local.niveis, 'nível', 'níveis')} · $ocupadas de ${local.enderecos.length} posições ocupadas',
            child: MapaGalpao(local: local, grade: _grade, aoTelaCheia: () => setState(() => _cheio = true)),
          ),
        ),
        if (fora.isNotEmpty)
          Secao(
            titulo: 'Nos locais sem prateleira',
            subtitulo: 'Salas, pontos de consumo e veículos',
            child: Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                for (final e in fora.entries) Etiqueta('${nomeLocal(cad, e.key.$1)}: ${quantidadeItem(cad, e.key.$2, e.value)}', icone: cad.local(e.key.$1)?.tipo.icone, cor: Cores.textoSuave),
              ],
            ),
          ),
      ],
    );
  }
}
