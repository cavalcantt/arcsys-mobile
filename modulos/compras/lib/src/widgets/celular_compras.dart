import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';
import 'cotacao_acoes.dart';
import 'cotacao_auto.dart';
import 'cotacao_detalhe.dart';
import 'receber_pedido.dart';

/// Compras no celular, no mesmo padrão do estoque: saudação, o número em
/// destaque, a grade de dois, o que precisa de atenção deslizando e as listas.
/// As regras são as mesmas da web (mesmos providers e funções).

String _forn(Cadastros cad, String c) => cad.fornecedor(c)?.nomeFantasia ?? c;

/// Início do Compras no celular.
class PainelComprasCelular extends ConsumerWidget {
  const PainelComprasCelular({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cad = ref.watch(cadastrosProvider);
    final hoje = ref.watch(hojeProvider);
    final u = ref.watch(usuarioProvider);
    final perms = ref.watch(permissoesSistemaProvider);
    final ehGestor = podeFazer(u, PermissaoSistema.verBI, perms);
    final veValores = podeFazer(u, PermissaoSistema.verValores, perms);
    final cotacoes = ref.watch(cotacoesProvider);
    final requisicoes = ref.watch(requisicoesProvider);
    final pedidos = ref.watch(pedidosProvider).where((p) => !p.cancelado).toList();
    final pedindo = ref.watch(necessidadesCompraProvider);
    final pendentesSol = requisicoes.where((r) => r.pendenteAnalise).length;
    final abertas = cotacoes.where((c) => !c.fechada).toList();
    final emJogo = abertas.fold(0.0, (s, c) => s + c.totalVencedor());
    final economia = cotacoes.fold(0.0, (s, c) => s + c.economia());
    final esperando = abertas.fold(0, (s, c) => s + c.propostas.where((p) => !p.respondida).length);
    final emitidos = pedidos.where((p) => p.etapa == EtapaPedido.emitido).toList();
    final atrasados = pedidos.where((p) => p.atrasado(hoje)).toList();
    final aCaminho = pedidos.where((p) => p.etapa == EtapaPedido.aprovado || p.etapa == EtapaPedido.enviado).toList();
    final mes = pedidos.where((p) => p.etapa == EtapaPedido.recebido && hoje.difference(p.recebidoEm ?? p.previsao).inDays <= 30).fold(0.0, (s, p) => s + p.total);
    final atencao = <Widget>[
      if (pendentesSol > 0)
        AlertaCelular(
          etiqueta: '$pendentesSol solicitaç${pendentesSol == 1 ? 'ão' : 'ões'}',
          cor: Cores.info,
          titulo: 'Solicitações para analisar',
          texto: 'Aceite, devolva com justificativa ou mande direto para cotação.',
          aoTocar: () => context.go('/compras/requisicoes'),
        ),
      for (final p in atrasados)
        AlertaCelular(
          etiqueta: 'Atrasado ${p.diasAtraso(hoje)} d',
          cor: Cores.perigo,
          titulo: '${p.codigo} · ${_forn(cad, p.fornecedor)}',
          texto: 'A previsão era ${Formato.data(p.previsao)}. Cobre o fornecedor.',
          aoTocar: () => context.go('/compras/pedidos'),
        ),
      for (final p in emitidos)
        AlertaCelular(
          etiqueta: p.aguardandoDiretoria || RegrasCompra.precisaDiretoria(p) ? 'Diretoria aprova' : 'Aprovar',
          cor: Cores.alerta,
          titulo: veValores ? '${p.codigo} · ${Formato.moeda(p.total, casas: 0)}' : p.codigo,
          texto: '${_forn(cad, p.fornecedor)} · ${Formato.plural(p.linhas.length, 'item', 'itens')}',
          aoTocar: () => context.go('/compras/pedidos'),
        ),
      for (final c in abertas.where((c) => c.respondidas < c.propostas.length))
        AlertaCelular(
          etiqueta: (c.propostas.length - c.respondidas) == 1 ? 'Falta 1' : 'Faltam ${c.propostas.length - c.respondidas}',
          cor: Cores.info,
          titulo: c.codigo,
          texto: '${c.respondidas} de ${Formato.plural(c.propostas.length, 'fornecedor', 'fornecedores')} responderam. Cobre pelo WhatsApp.',
          aoTocar: () => abrirDetalheCotacao(context, ref, c.codigo),
        ),
    ];
    return ListaCelular(
      filhos: [
        SaudacaoCelular(agora: hoje, nome: u?.nome ?? ''),
        if (ehGestor && veValores) ...[
          DestaqueCelular(
            rotulo: 'Em negociação',
            valor: emJogo,
            formatar: Formato.moedaCurta,
            emblema: const Emblema3D(assetNome: 'modulo_compras.png', iconeFallback: Icons.shopping_cart_outlined, tamanho: 64, flutuar: false),
            aoTocar: () => context.go('/compras'),
            chips: [
              ChipCelular(texto: '${Formato.moedaCurta(economia)} economizados', cor: Cores.sucesso),
              if (esperando > 0) ChipCelular(texto: '$esperando esperando resposta', cor: Cores.info),
            ],
          ),
          ParCelular(
            a: MiniCelular(icone: Icons.approval_outlined, cor: emitidos.isEmpty ? Cores.sucesso : Cores.alerta, valor: '${emitidos.length}', rotulo: 'Para aprovar', aoTocar: () => context.go('/compras/pedidos')),
            b: MiniCelular(
              icone: Icons.schedule_rounded,
              cor: atrasados.isEmpty ? Cores.sucesso : Cores.perigo,
              valor: '${atrasados.length}',
              rotulo: atrasados.length == 1 ? 'Entrega atrasada' : 'Entregas atrasadas',
              aoTocar: () => context.go('/compras/pedidos'),
            ),
          ),
          ParCelular(
            a: MiniCelular(icone: Icons.local_shipping_outlined, cor: Theme.of(context).colorScheme.primary, valor: Formato.moedaCurta(aCaminho.fold(0.0, (s, p) => s + p.total)), rotulo: 'A caminho', aoTocar: () => context.go('/compras/pedidos')),
            b: MiniCelular(icone: Icons.shopping_bag_outlined, cor: Cores.inclusao, valor: Formato.moedaCurta(mes), rotulo: 'Comprado em 30 dias'),
          ),
        ] else ...[
          ParCelular(
            a: MiniCelular(icone: Icons.playlist_add_outlined, cor: pendentesSol > 0 ? Cores.alerta : Cores.sucesso, valor: '$pendentesSol', rotulo: 'Solicitações pendentes', aoTocar: () => context.go('/compras/requisicoes')),
            b: MiniCelular(icone: Icons.request_quote_outlined, cor: Cores.info, valor: '${abertas.length}', rotulo: 'Cotações abertas', aoTocar: () => context.go('/compras')),
          ),
          ParCelular(
            a: MiniCelular(icone: Icons.mark_chat_unread_outlined, cor: esperando > 0 ? Cores.alerta : Cores.sucesso, valor: '$esperando', rotulo: 'Esperando resposta', aoTocar: () => context.go('/compras')),
            b: MiniCelular(icone: Icons.local_shipping_outlined, cor: Theme.of(context).colorScheme.primary, valor: '${aCaminho.length}', rotulo: 'Pedidos a caminho', aoTocar: () => context.go('/compras/pedidos')),
          ),
        ],
        if (pedindo.isNotEmpty) ...[
          const SizedBox(height: 16),
          AcaoCelular(
            icone: Icons.bolt_rounded,
            rotulo: 'Cotar o que o estoque pede · ${pedindo.length}',
            aoTocar: () async {
              final c = await cotarOqueOEstoquePede(context, ref);
              if (c != null && context.mounted) await abrirDetalheCotacao(context, ref, c.codigo);
            },
          ),
        ],
        CabecaCelular(titulo: 'Precisa de atenção', contagem: atencao.length),
        if (atencao.isEmpty)
          const CartaoCelular(
            child: Row(
              children: [
                BolhaCelular(icone: Icons.check_rounded, cor: Cores.sucesso),
                SizedBox(width: 14),
                Expanded(child: Text('Tudo em dia: nada para aprovar, cobrar ou atrasado.')),
              ],
            ),
          )
        else
          DeslizaCelular(filhos: atencao.take(8).toList()),
        CabecaCelular(titulo: 'Pedidos a caminho', aoVer: () => context.go('/compras/pedidos')),
        ListaLinhasCelular(
          vazio: 'Nenhum pedido a caminho.',
          linhas: [
            for (final p in aCaminho.take(5))
              LinhaCelular(
                icone: Icons.local_shipping_outlined,
                cor: p.atrasado(hoje) ? Cores.perigo : Theme.of(context).colorScheme.primary,
                titulo: '${p.codigo} · ${_forn(cad, p.fornecedor)}',
                detalhe: '${p.etapa.rotulo} · previsão ${Formato.data(p.previsao)}',
                direita: veValores ? Text(Formato.moedaCurta(p.total), style: const TextStyle(fontWeight: FontWeight.w800)) : null,
                aoTocar: () => context.go('/compras/pedidos'),
              ),
          ],
        ),
      ],
    );
  }
}

/// Cotações no celular: o botão de cotar o que o estoque pede e cada cotação
/// num cartão com a barra de quem já respondeu. Tocar abre o detalhe (o
/// mesmo da web: WhatsApp, resposta e mapa comparativo).
class CotacoesCelular extends ConsumerStatefulWidget {
  const CotacoesCelular({super.key});

  @override
  ConsumerState<CotacoesCelular> createState() => _CotacoesCelularState();
}

class _CotacoesCelularState extends ConsumerState<CotacoesCelular> {
  bool _fechadas = false;

  @override
  Widget build(BuildContext context) {
    final cotacoes = ref.watch(cotacoesProvider);
    final pedindo = ref.watch(necessidadesCompraProvider);
    final cad = ref.watch(cadastrosProvider);
    final lista = cotacoes.where((c) => c.fechada == _fechadas).toList();
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    return ListaCelular(
      filhos: [
        Text('Cotações', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 32)),
        const SizedBox(height: 4),
        Text('Preço com os fornecedores e o menor de cada item', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
        const SizedBox(height: 18),
        if (pedindo.isNotEmpty) ...[
          AcaoCelular(
            icone: Icons.bolt_rounded,
            rotulo: 'Cotar o que o estoque pede · ${pedindo.length}',
            aoTocar: () async {
              final c = await cotarOqueOEstoquePede(context, ref);
              if (c != null && context.mounted) await abrirDetalheCotacao(context, ref, c.codigo);
            },
          ),
          const SizedBox(height: 10),
        ],
        AcaoCelular(
          icone: Icons.add_rounded,
          rotulo: 'Nova cotação',
          cheio: pedindo.isEmpty,
          aoTocar: () => abrirNovaCotacao(context, ref),
        ),
        const SizedBox(height: 16),
        SeletorCapsulaFluida<bool>(
          valorSelecionado: _fechadas,
          itens: [
            ItemCapsula(valor: false, rotulo: 'Abertas', badge: '${cotacoes.where((c) => !c.fechada).length}'),
            ItemCapsula(valor: true, rotulo: 'Fechadas', badge: '${cotacoes.where((c) => c.fechada).length}'),
          ],
          aoMudar: (v) => setState(() => _fechadas = v),
        ),
        const SizedBox(height: 16),
        if (lista.isEmpty) const CartaoCelular(child: Text('Nenhuma cotação aqui.')),
        for (final c in lista)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CartaoCelular(
              aoTocar: () => abrirDetalheCotacao(context, ref, c.codigo),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Caixa3D(tamanho: 40, cor: c.fechada ? Cores.sucesso : Cores.info),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.codigo, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            Text(
                              [for (final i in c.itens.take(2)) cad.item(i.item)?.descricao ?? i.item].join(', ') + (c.itens.length > 2 ? ' e mais ${c.itens.length - 2}' : ''),
                              style: t.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (c.respondidas > 0 && podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider)))
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(Formato.moedaCurta(c.totalVencedor()), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            Text('−${Formato.moedaCurta(c.economia())}', style: t.bodySmall?.copyWith(color: Cores.sucesso, fontWeight: FontWeight.w700)),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: c.propostas.isEmpty ? 0 : c.respondidas / c.propostas.length),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 6, color: c.fechada ? Cores.sucesso : cor, backgroundColor: Cores.fundo),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(c.fechada ? 'Fechada · pedidos gerados' : '${c.respondidas} de ${c.propostas.length} responderam', style: t.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Pedidos no celular: cada pedido com a trilha (emitido → recebido) e o botão
/// da vez (aprovar, marcar como enviado ou receber com a nota).
class PedidosCelular extends ConsumerStatefulWidget {
  const PedidosCelular({super.key});

  @override
  ConsumerState<PedidosCelular> createState() => _PedidosCelularState();
}

class _PedidosCelularState extends ConsumerState<PedidosCelular> {
  bool _recebidos = false;

  @override
  Widget build(BuildContext context) {
    final pedidos = ref.watch(pedidosProvider);
    final cad = ref.watch(cadastrosProvider);
    final hoje = ref.watch(hojeProvider);
    final n = ref.read(pedidosProvider.notifier);
    final t = Theme.of(context).textTheme;
    final lista = pedidos.where((p) => !p.cancelado && (p.etapa == EtapaPedido.recebido) == _recebidos).toList();
    return ListaCelular(
      filhos: [
        Text('Pedidos', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 32)),
        const SizedBox(height: 4),
        Text('Aprovação, envio e recebimento com a nota', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
        const SizedBox(height: 18),
        SeletorCapsulaFluida<bool>(
          valorSelecionado: _recebidos,
          itens: [
            ItemCapsula(valor: false, rotulo: 'Em aberto', badge: '${pedidos.where((p) => !p.cancelado && p.etapa != EtapaPedido.recebido).length}'),
            const ItemCapsula(valor: true, rotulo: 'Recebidos'),
          ],
          aoMudar: (v) => setState(() => _recebidos = v),
        ),
        const SizedBox(height: 16),
        for (final p in lista.take(20))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CartaoCelular(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.codigo, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3)),
                            Text('${_forn(cad, p.fornecedor)} · ${Formato.plural(p.linhas.length, 'item', 'itens')}', style: t.bodySmall),
                          ],
                        ),
                      ),
                      if (p.atrasado(hoje))
                        ChipCelular(texto: 'Atrasado ${p.diasAtraso(hoje)} d', cor: Cores.perigo)
                      else if (p.aguardandoDiretoria || (p.etapa == EtapaPedido.emitido && RegrasCompra.precisaDiretoria(p)))
                        const ChipCelular(texto: 'Aguardando diretoria', cor: Cores.alerta)
                      else
                        ChipCelular(texto: p.etapa.rotulo, cor: p.etapa == EtapaPedido.recebido ? Cores.sucesso : Theme.of(context).colorScheme.primary),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TrilhaPontos(
                    etapas: [for (final e in EtapaPedido.values) e.rotulo],
                    atual: p.etapa.index,
                    concluida: p.etapa == EtapaPedido.recebido,
                    iconeAtual: Icons.local_shipping_outlined,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: Text('Previsão ${Formato.data(p.previsao)}${p.notaFiscal == null ? '' : ' · ${p.notaFiscal}'}', style: t.bodySmall)),
                      if (podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider)))
                        Text(Formato.moeda(p.total, casas: 0), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ],
                  ),
                  if (p.etapa != EtapaPedido.recebido) ...[
                    const SizedBox(height: 12),
                    if (p.etapa == EtapaPedido.enviado && n.podeReceber)
                      AcaoCelular(icone: Icons.move_to_inbox_outlined, rotulo: 'Receber com a nota', aoTocar: () => abrirRecebimento(context, ref, p))
                    else if (p.etapa == EtapaPedido.emitido && !p.aguardandoDiretoria && RegrasCompra.precisaDiretoria(p) && !n.podeAprovar(p) && n.podeOperarCompras)
                      AcaoCelular(
                        icone: Icons.forward_to_inbox_rounded,
                        rotulo: 'Encaminhar para diretoria',
                        cheio: false,
                        aoTocar: () {
                          try {
                            n.encaminharParaDiretoria(p.codigo);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${p.codigo} encaminhado para a diretoria.')));
                          } on StateError catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                          }
                        },
                      )
                    else if ((p.etapa == EtapaPedido.emitido && n.podeAprovar(p)) || (p.etapa == EtapaPedido.aprovado && n.podeOperarCompras))
                      AcaoCelular(
                        icone: p.etapa == EtapaPedido.emitido ? Icons.approval_outlined : Icons.send_rounded,
                        rotulo: p.etapa == EtapaPedido.emitido ? 'Aprovar' : 'Marcar como enviado',
                        cheio: p.etapa == EtapaPedido.emitido,
                        aoTocar: () {
                          try {
                            n.avancar(p.codigo);
                          } on StateError catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                          }
                        },
                      ),
                    if (n.podeOperarCompras) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () {
                            final motivo = TextEditingController();
                            abrirFormularioSimples(
                              context,
                              titulo: 'Cancelar ${p.codigo}',
                              subtitulo: 'Explique o motivo do cancelamento (mínimo 10 caracteres).',
                              textoSalvar: 'Confirmar cancelamento',
                              sucesso: '${p.codigo} cancelado.',
                              campos: (_, _) => TextField(
                                controller: motivo,
                                minLines: 2,
                                maxLines: 4,
                                decoration: const InputDecoration(labelText: 'Motivo'),
                              ),
                              salvar: () => tentar(() => n.cancelar(p.codigo, motivo: motivo.text)),
                            );
                          },
                          icon: const Icon(Icons.cancel_outlined, size: 16, color: Cores.perigo),
                          label: const Text('Cancelar pedido', style: TextStyle(color: Cores.perigo)),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}
