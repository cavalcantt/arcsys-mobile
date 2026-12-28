import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../dados/providers.dart';
import '../dominio/placa.dart';
import '../widgets/celular_placas.dart';
import '../widgets/placa_widgets.dart';

/// Placas NFC e QR: cada placa física guarda só um link (/i/EST-0001). O que
/// ela abre, o estoque e a prateleira ficam aqui e podem mudar sem regravar.
class PlacasTela extends ConsumerStatefulWidget {
  const PlacasTela({super.key});

  static const passos = [
    PassoAjuda(
      titulo: 'Placas NFC e QR',
      texto: 'Cada placa tem um link próprio, gravado na tag NFC e no QR. O funcionário aproxima o celular e cai direto na operação: entrada, saída, contagem, consulta ou falta.',
    ),
    PassoAjuda(alvo: 'criar', titulo: 'Criar placas', texto: '"Placas para um local" cria a entrada e a saída de um estoque de uma vez. "Nova placa" cria uma só, com qualquer ação.'),
    PassoAjuda(
      alvo: 'lista',
      titulo: 'Gravar e imprimir',
      texto: 'No Chrome do Android, "Gravar tag" escreve o link na tag que você aproximar. Em outros aparelhos, copie o link e grave com um aplicativo como o NFC Tools. "Arte para imprimir" mostra as placas prontas.',
    ),
    PassoAjuda(alvo: 'lista', titulo: 'Mudar sem regravar', texto: 'Trocou a placa de lugar ou de função? Edite aqui. O link na tag continua o mesmo. Placa desativada não abre nada.'),
  ];

  @override
  ConsumerState<PlacasTela> createState() => _PlacasTelaState();
}

class _PlacasTelaState extends ConsumerState<PlacasTela> {
  String _busca = '';
  bool _arte = false;

  Future<void> _gravar(Placa p) async {
    final link = RegrasPlaca.link(ref.read(urlBasePlacasProvider), p.codigo);
    final m = ScaffoldMessenger.of(context);
    m.showSnackBar(const SnackBar(content: Text('Aproxime a tag do celular para gravar...')));
    try {
      await gravarLinkNfc(link);
      m.showSnackBar(SnackBar(content: Text('Tag gravada com $link')));
    } on UnsupportedError catch (e) {
      m.showSnackBar(SnackBar(content: Text('${e.message}')));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text('Não gravou: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    // celular: a versão no padrão do estoque (mesmas regras)
    if (MediaQuery.sizeOf(context).width < Quebra.celular) return const PlacasCelular();
    final placas = ref.watch(placasProvider);
    final acoes = ref.watch(acoesPlacaProvider);
    final cad = ref.watch(cadastrosProvider);
    final base = ref.watch(urlBasePlacasProvider);
    final hoje = ref.watch(hojeProvider);
    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final p in placas)
        if (q.isEmpty || RegrasCadastro.normalizar('${p.codigo} ${p.nome ?? ''} ${cad.local(p.local)?.nome ?? ''} ${RegrasPlaca.acao(p.acao, acoes)?.rotulo ?? ''}').contains(q)) p,
    ];
    final semUso = RegrasPlaca.semUso(placas, hoje);

    return TelaPadrao(
      titulo: 'Placas NFC e QR',
      subtitulo: 'O celular encosta na placa e abre a operação certa',
      passos: PlacasTela.passos,
      filhos: [
        Grade(
          maxColunas: 3,
          larguraMinima: 220,
          filhos: [
            CartaoIndicador(
              rotulo: 'Placas ativas',
              valor: Formato.inteiro(placas.where((p) => p.ativa).length),
              icone: Icons.nfc_rounded,
              detalhe: '${placas.where((p) => !p.ativa).length} desativadas',
            ),
            CartaoIndicador(rotulo: 'Leituras', valor: Formato.inteiro(placas.fold(0, (s, p) => s + p.leituras)), icone: Icons.touch_app_outlined, detalhe: 'Desde a instalação'),
            CartaoIndicador(
              rotulo: 'Sem uso há 30 dias',
              valor: Formato.inteiro(semUso.length),
              icone: Icons.hourglass_empty_rounded,
              cor: semUso.isEmpty ? Cores.sucesso : Cores.alerta,
              detalhe: semUso.isEmpty ? 'Todas em uso' : 'Confira se caíram ou estão no lugar errado',
            ),
          ],
        ),
        if (!nfcDisponivel)
          const DicaSistema(texto: 'Para gravar as tags por aqui, abra esta tela no Chrome de um celular Android. Em outros aparelhos, use "Copiar link" e grave com um aplicativo de NFC.'),
        BarraFiltros(dica: 'Buscar placa, local ou ação', aoBuscar: (v) => setState(() => _busca = v)),
        AlvoAjuda(
          id: 'criar',
          child: BarraAcoesLista(
            contagem: Formato.plural(lista.length, 'placa'),
            acoes: [
              TextButton.icon(
                onPressed: () => setState(() => _arte = !_arte),
                icon: Icon(_arte ? Icons.list_rounded : Icons.print_outlined, size: 18),
                label: Text(_arte ? 'Ver a lista' : 'Arte para imprimir'),
              ),
              OutlinedButton.icon(onPressed: () => abrirPlaca(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Nova placa')),
              FilledButton.icon(onPressed: () => abrirConjunto(context, ref), icon: const Icon(Icons.library_add_outlined, size: 18), label: const Text('Placas para um local')),
            ],
          ),
        ),
        AlvoAjuda(
          id: 'lista',
          child: _arte
              ? Wrap(
                  spacing: Espaco.g,
                  runSpacing: Espaco.g,
                  children: [
                    for (final p in lista)
                      if (p.ativa) ArtePlaca(placa: p),
                  ],
                )
              : ListaCartoes<Placa>(
                  itens: lista,
                  vazio: const EstadoVazio(titulo: 'Nenhuma placa', texto: 'Crie as placas de um local em "Placas para um local".', icone: Icons.nfc_rounded),
                  cartao: (p) {
                    final a = RegrasPlaca.acao(p.acao, acoes);
                    final link = RegrasPlaca.link(base, p.codigo);
                    return CartaoItem(
                      inicio: Opacity(
                        opacity: p.ativa ? 1 : .35,
                        child: QrImageView(data: link, size: 64, padding: EdgeInsets.zero),
                      ),
                      titulo: '${p.codigo} · ${a?.rotulo ?? p.acao}',
                      subtitulo: [
                        cad.local(p.local)?.nome ?? p.local,
                        if (p.endereco != null) 'prateleira ${p.endereco}',
                        if (p.nome != null) p.nome!,
                        p.ultimaLeitura == null
                            ? 'nunca lida'
                            : '${Formato.plural(p.leituras, 'leitura')} · última ${Formato.dataHora(p.ultimaLeitura!)}${p.ultimoLeitor == null ? '' : ' por ${p.ultimoLeitor}'}',
                      ].join(' · '),
                      alerta: !p.ativa ? (texto: 'Desativada', cor: Cores.textoSuave) : (semUso.contains(p) ? (texto: 'Sem uso', cor: Cores.alerta) : null),
                      explicacaoAlerta: p.ativa ? 'Ninguém leu esta placa há mais de 30 dias.' : 'Placa desativada: o link não abre nada.',
                      etiquetas: [Etiqueta(link.replaceFirst(RegExp(r'^https?://'), ''), cor: Cores.textoSuave, icone: Icons.link_rounded)],
                      direita: Wrap(
                        spacing: Espaco.p,
                        runSpacing: Espaco.p,
                        children: [
                          if (nfcDisponivel) FilledButton.tonalIcon(onPressed: () => _gravar(p), icon: const Icon(Icons.nfc_rounded, size: 18), label: const Text('Gravar tag')),
                          IconButton(
                            tooltip: 'Copiar link',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: link));
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Link copiado: $link')));
                            },
                            icon: const Icon(Icons.copy_rounded),
                          ),
                          IconButton(tooltip: 'Testar a placa', onPressed: p.ativa ? () => context.go('/i/${p.codigo}') : null, icon: const Icon(Icons.play_arrow_rounded)),
                          IconButton(
                            tooltip: 'Editar',
                            onPressed: () => abrirPlaca(context, ref, editar: p),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: p.ativa ? 'Desativar' : 'Ativar',
                            onPressed: () => ref.read(placasProvider.notifier).alternar(p.codigo),
                            icon: Icon(p.ativa ? Icons.toggle_on_rounded : Icons.toggle_off_outlined),
                          ),
                          IconButton(
                            tooltip: 'Excluir placa',
                            color: Cores.perigo,
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (d) => AlertDialog(
                                  title: Text('Excluir placa ${p.codigo}?'),
                                  content: const Text('A placa e o histórico de leituras dela serão apagados.'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
                                    FilledButton(
                                      style: FilledButton.styleFrom(backgroundColor: Cores.perigo),
                                      onPressed: () => Navigator.pop(d, true),
                                      child: const Text('Excluir'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) ref.read(placasProvider.notifier).excluir(p.codigo);
                            },
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
