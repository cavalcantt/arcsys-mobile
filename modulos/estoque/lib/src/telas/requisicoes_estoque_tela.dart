import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/requisicoes.dart';
import '../dominio/requisicao.dart';
import '../widgets/requisicao_acoes.dart';

/// Fila do almoxarife: os pedidos do balcão e das filiais. Daqui sai a baixa
/// (entrega na hora ou "em caminho") e é aqui que a filial dá a entrada.
class RequisicoesEstoqueTela extends ConsumerStatefulWidget {
  const RequisicoesEstoqueTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Requisições', texto: 'Nada sai do almoxarifado sem requisição. Aqui chegam os pedidos do balcão (tablet), do app e das filiais.'),
    PassoAjuda(
      alvo: 'acoes',
      titulo: 'Pedir e contingência',
      texto: '"Nova transferência": uma filial pede ao central (ou a outra filial). "Retirada pelo almoxarife": quando o crachá ou o tablet falhar, o almoxarife registra e entrega na hora.',
    ),
    PassoAjuda(
      alvo: 'lista',
      titulo: 'Dar baixa e receber',
      texto: 'Aberta: "Dar baixa" tira do estoque pelo lote certo. Retirada fica Entregue; transferência fica Em caminho (fora dos dois estoques). Quando chega, a filial toca em "Receber" e confere: o que faltar fica como divergência.',
    ),
  ];

  @override
  ConsumerState<RequisicoesEstoqueTela> createState() => _RequisicoesEstoqueTelaState();
}

class _RequisicoesEstoqueTelaState extends ConsumerState<RequisicoesEstoqueTela> {
  int _rapido = 0;
  String _busca = '';

  Color _cor(SituacaoRequisicao s) => switch (s) {
    SituacaoRequisicao.aguardandoAprovacao => Cores.alerta,
    SituacaoRequisicao.aberta => Cores.info,
    SituacaoRequisicao.emCaminho => Cores.inclusao,
    SituacaoRequisicao.entregue || SituacaoRequisicao.recebida => Cores.sucesso,
    SituacaoRequisicao.comDivergencia => Cores.alerta,
    SituacaoRequisicao.recusada => Cores.textoSuave,
  };

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final grupo = ref.watch(empresasGrupoProvider);
    final todas = ref.watch(requisicoesEstoqueProvider);
    final q = _busca.trim().toLowerCase();
    final lista = [
      for (final r in todas)
        if (switch (_rapido) {
              0 => r.situacao == SituacaoRequisicao.aberta || r.situacao == SituacaoRequisicao.aguardandoAprovacao,
              1 => r.situacao == SituacaoRequisicao.emCaminho,
              2 => r.situacao.encerrada,
              _ => true,
            } &&
            (q.isEmpty || '${r.codigo} ${r.solicitante} ${resumoItens(cad, r.itens)}'.toLowerCase().contains(q)))
          r,
    ];
    final doBalcao = todas.where((r) => r.situacao == SituacaoRequisicao.aberta && r.canal == CanalPedido.balcao).length;

    return TelaPadrao(
      titulo: 'Requisições',
      subtitulo: 'Pedidos do balcão e das filiais: baixa, em caminho e entrada',
      passos: RequisicoesEstoqueTela.passos,
      filhos: [
        if (doBalcao > 0) DicaSistema(texto: '${Formato.plural(doBalcao, 'pessoa espera', 'pessoas esperam')} no balcão. Dê a baixa e entregue o material.'),
        BarraFiltros(
          dica: 'Buscar por número, pessoa ou material',
          aoBuscar: (v) => setState(() => _busca = v),
          rapidos: [
            FiltroRapido('Abertas', contagem: todas.where((r) => r.situacao == SituacaoRequisicao.aberta || r.situacao == SituacaoRequisicao.aguardandoAprovacao).length),
            FiltroRapido('Em caminho', contagem: todas.where((r) => r.situacao == SituacaoRequisicao.emCaminho).length),
            const FiltroRapido('Encerradas'),
            const FiltroRapido('Todas'),
          ],
          rapidoAtual: _rapido,
          aoMudarRapido: (v) => setState(() => _rapido = v),
        ),
        AlvoAjuda(
          id: 'acoes',
          child: BarraAcoesLista(
            acoes: [
              FilledButton.icon(onPressed: () => abrirRetiradaAlmoxarife(context, ref), icon: const Icon(Icons.back_hand_outlined, size: 18), label: const Text('Retirada pelo almoxarife')),
              OutlinedButton.icon(onPressed: () => abrirNovaTransferencia(context, ref), icon: const Icon(Icons.local_shipping_outlined, size: 18), label: const Text('Nova transferência')),
              TextButton.icon(onPressed: () => context.go('/estoque/balcao'), icon: const Icon(Icons.tablet_android_rounded, size: 18), label: const Text('Abrir o balcão')),
            ],
          ),
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<RequisicaoEstoque>(
            itens: lista,
            vazio: const EstadoVazio(titulo: 'Nenhuma requisição aqui', texto: 'Mude o filtro.'),
            cartao: (r) {
              final empresa = r.empresa == null ? null : grupo.empresa(r.empresa!)?.nome;
              final rota = r.tipo == TipoRequisicao.transferencia
                  ? '${cad.local(r.origem)?.nome ?? r.origem} → ${cad.local(r.destino ?? '')?.nome ?? r.destino}'
                  : cad.local(r.origem)?.nome ?? r.origem;
              return CartaoItem(
                inicio: Icon(r.tipo.icone, color: Theme.of(context).colorScheme.primary),
                titulo: '${r.codigo} · ${r.tipo.rotulo} · ${r.solicitante}',
                subtitulo: '${resumoItens(cad, r.itens)}\n$rota${empresa == null ? '' : ' · $empresa'}',
                alerta: r.situacao == SituacaoRequisicao.comDivergencia
                    ? (texto: 'Divergência', cor: Cores.alerta)
                    : (r.motivo != null && !r.situacao.encerrada ? (texto: 'Pegou de novo', cor: Cores.alerta) : null),
                explicacaoAlerta: r.situacao == SituacaoRequisicao.comDivergencia ? r.etapas.last.texto : 'Já tinha retirado este material. Motivo: ${r.motivo ?? ''}',
                etiquetas: [
                  Etiqueta(r.situacao.rotulo, cor: _cor(r.situacao)),
                  if (r.motivo != null) Etiqueta(r.motivo!, icone: Icons.replay_rounded, cor: Cores.alerta),
                  if (r.divergencia != null) Etiqueta(r.divergencia!.motivo, icone: Icons.report_outlined, cor: Cores.perigo),
                  if (r.recebidoPor != null) const Etiqueta('Crachá conferido', icone: Icons.verified_outlined, cor: Cores.sucesso),
                  if (r.kit != null) Etiqueta('Kit ${r.kit}', icone: Icons.widgets_outlined, cor: Cores.inclusao),
                  Etiqueta('${r.canal.rotulo} · ${Formato.dataHora(r.criadaEm)}', cor: Cores.textoSuave),
                ],
                onTap: () => _detalhe(context, cad, r),
                // os botões ficam embaixo: no celular não cabem ao lado do texto
                detalhe: switch (r.situacao) {
                  SituacaoRequisicao.aguardandoAprovacao =>
                    ref.read(requisicoesEstoqueProvider.notifier).podeAprovar
                        ? Wrap(
                            alignment: WrapAlignment.end,
                            spacing: Espaco.p,
                            children: [
                              TextButton(onPressed: () => abrirRecusaRequisicao(context, ref, r), child: const Text('Recusar')),
                              FilledButton.icon(onPressed: () => aprovarRequisicao(context, ref, r), icon: const Icon(Icons.verified_outlined, size: 18), label: const Text('Aprovar')),
                            ],
                          )
                        : Text('Item crítico: espera o gestor aprovar.', style: Theme.of(context).textTheme.bodySmall),
                  SituacaoRequisicao.aberta => Wrap(
                    alignment: WrapAlignment.end,
                    spacing: Espaco.p,
                    children: [
                      TextButton(onPressed: () => abrirRecusaRequisicao(context, ref, r), child: const Text('Recusar')),
                      FilledButton(onPressed: () => abrirBaixaRequisicao(context, ref, r), child: const Text('Dar baixa')),
                    ],
                  ),
                  SituacaoRequisicao.emCaminho => Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(onPressed: () => abrirRecebimentoRequisicao(context, ref, r), child: const Text('Receber')),
                  ),
                  _ => null,
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _detalhe(BuildContext context, Cadastros cad, RequisicaoEstoque r) => mostrarModal<void>(
    context,
    titulo: '${r.codigo} · ${r.tipo.rotulo}',
    subtitulo: r.situacao.rotulo,
    conteudo: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrilhaPontos(
          etapas: r.tipo == TipoRequisicao.retirada ? const ['Pedido', 'Entregue'] : const ['Pedido', 'Em caminho', 'Recebida'],
          atual: switch (r.situacao) {
            SituacaoRequisicao.aguardandoAprovacao || SituacaoRequisicao.aberta || SituacaoRequisicao.recusada => 0,
            SituacaoRequisicao.emCaminho => 1,
            SituacaoRequisicao.entregue => 1,
            _ => 2,
          },
          concluida: r.situacao.encerrada && r.situacao != SituacaoRequisicao.recusada,
        ),
        const SizedBox(height: Espaco.g),
        for (final i in r.itens)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              '${cad.item(i.item)?.rotulo ?? i.item}: pediu ${Formato.quantidade(i.quantidade)}'
              '${r.atendidos.containsKey(i.item) ? ' · saiu ${Formato.quantidade(r.atendidos[i.item]!)}' : ''}'
              '${r.recebidos.containsKey(i.item) ? ' · chegou ${Formato.quantidade(r.recebidos[i.item]!)}' : ''}',
            ),
          ),
        const SizedBox(height: Espaco.g),
        Text('Registro', style: Theme.of(ctx).textTheme.titleSmall),
        const SizedBox(height: Espaco.p),
        for (final e in r.etapas)
          Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('${Formato.dataHora(e.quando)} · ${e.rotulo} · ${e.quem}${e.texto == null ? '' : ' · ${e.texto}'}')),
      ],
    ),
    acoes: (ctx) => [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
  );
}
