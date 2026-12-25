import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';
import '../widgets/celular_compras.dart';
import '../widgets/receber_pedido.dart';

/// Pedidos de compra: emitido, aprovado, enviado e recebido. Receber o pedido
/// dá entrada no estoque e lança a conta a pagar, sozinho.
class PedidosTela extends ConsumerStatefulWidget {
  const PedidosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Pedidos de compra', texto: 'Cada pedido passa por emitido, aprovado, enviado ao fornecedor e recebido.'),
    PassoAjuda(alvo: 'lista', titulo: 'Aprovação', texto: 'Pedido acima de R\$ 5.000 só a diretoria aprova. Abaixo disso, o comprador ou o gerente.'),
    PassoAjuda(
      alvo: 'lista',
      titulo: 'Receber',
      texto: 'Ao receber, informe a nota fiscal e, nos materiais controlados, o lote e a validade da embalagem: o estoque recebe a entrada com o preço do pedido e o financeiro recebe a conta a pagar. "Atrasado" aparece quando a previsão de entrega passou.',
    ),
  ];

  @override
  ConsumerState<PedidosTela> createState() => _PedidosTelaState();
}

class _PedidosTelaState extends ConsumerState<PedidosTela> {
  int _rapido = 1;
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    // celular: a versão no padrão do estoque (mesmas regras)
    if (MediaQuery.sizeOf(context).width < Quebra.celular) return const PedidosCelular();
    final cad = ref.watch(cadastrosProvider);
    final pedidos = ref.watch(pedidosProvider);
    final hoje = ref.watch(hojeProvider);
    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final p in pedidos)
        if ((q.isEmpty || RegrasCadastro.normalizar('${p.codigo} ${cad.fornecedor(p.fornecedor)?.nomeFantasia} ${p.notaFiscal ?? ''}').contains(q)) &&
            switch (_rapido) {
              1 => p.etapa != EtapaPedido.recebido,
              2 => p.atrasado(hoje),
              3 => p.etapa == EtapaPedido.recebido,
              _ => true,
            })
          p,
    ];
    final abertos = pedidos.where((p) => p.etapa != EtapaPedido.recebido).toList();

    return TelaPadrao(
      titulo: 'Pedidos de compra',
      subtitulo: 'Aprovação, envio e recebimento com entrada automática no estoque',
      passos: PedidosTela.passos,
      filhos: [
        Grade(
          maxColunas: 3,
          larguraMinima: 220,
          filhos: [
            CartaoIndicador(
              rotulo: 'Em aberto',
              valor: Formato.moeda(abertos.fold(0.0, (s, p) => s + p.total), casas: 0),
              icone: Icons.local_shipping_outlined,
              detalhe: Formato.plural(abertos.length, 'pedido'),
            ),
            CartaoIndicador(
              rotulo: 'Atrasados',
              valor: Formato.inteiro(pedidos.where((p) => p.atrasado(hoje)).length),
              icone: Icons.schedule_rounded,
              cor: pedidos.any((p) => p.atrasado(hoje)) ? Cores.perigo : Cores.sucesso,
              detalhe: 'Previsão de entrega vencida',
            ),
            CartaoIndicador(
              rotulo: 'Esperando aprovação',
              valor: Formato.inteiro(pedidos.where((p) => p.etapa == EtapaPedido.emitido).length),
              icone: Icons.approval_outlined,
              detalhe: 'Acima de ${Formato.moeda(RegrasCompra.alcadaDiretoria, casas: 0)}: diretoria',
            ),
          ],
        ),
        BarraFiltros(
          dica: 'Buscar pedido, fornecedor ou nota',
          aoBuscar: (v) => setState(() => _busca = v),
          rapidos: const [FiltroRapido('Todos'), FiltroRapido('Em aberto'), FiltroRapido('Atrasados'), FiltroRapido('Recebidos')],
          rapidoAtual: _rapido,
          aoMudarRapido: (v) => setState(() => _rapido = v),
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<PedidoCompra>(
            itens: lista,
            porPagina: 15,
            vazio: const EstadoVazio(titulo: 'Nenhum pedido', texto: 'Mude o filtro.'),
            cartao: (p) => _CartaoPedido(pedido: p, cad: cad, hoje: hoje),
          ),
        ),
      ],
    );
  }
}

class _CartaoPedido extends ConsumerWidget {
  const _CartaoPedido({required this.pedido, required this.cad, required this.hoje});
  final PedidoCompra pedido;
  final Cadastros cad;
  final DateTime hoje;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = pedido;
    final t = Theme.of(context).textTheme;
    final n = ref.read(pedidosProvider.notifier);
    SituacaoEtapa st(int i) => i < p.etapa.index || p.etapa == EtapaPedido.recebido ? SituacaoEtapa.concluida : (i == p.etapa.index ? SituacaoEtapa.atual : SituacaoEtapa.pendente);
    return Superficie(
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
                    Text('${p.codigo} · ${cad.fornecedor(p.fornecedor)?.nomeFantasia ?? p.fornecedor}', style: t.titleMedium),
                    Text([for (final l in p.linhas) '${Formato.quantidade(l.quantidade)} ${cad.item(l.item)?.unidade ?? ''} ${cad.item(l.item)?.rotulo ?? l.item}'].join(' · '), style: t.bodySmall),
                    Text(
                      'Emitido ${Formato.data(p.emissao)} · previsão ${Formato.data(p.previsao)}${p.notaFiscal == null ? '' : ' · ${p.notaFiscal}'}${p.aprovadoPor == null ? '' : ' · aprovado por ${p.aprovadoPor}'}',
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (p.atrasado(hoje))
                    EtiquetaAlerta('Atrasado ${Formato.plural(p.diasAtraso(hoje), 'dia')}', cor: Cores.perigo, explicacao: 'A previsão de entrega era ${Formato.data(p.previsao)}. Cobre o fornecedor.'),
                  if (!p.cancelado && p.etapa == EtapaPedido.emitido && (p.aguardandoDiretoria || RegrasCompra.precisaDiretoria(p))) const Etiqueta('Diretoria aprova', cor: Cores.alerta),
                  if (p.cancelado) const Etiqueta('Cancelado', cor: Cores.textoSuave),
                  const SizedBox(height: 4),
                  Text(Formato.moeda(p.total), style: t.titleMedium),
                ],
              ),
            ],
          ),
          const SizedBox(height: Espaco.m),
          TrilhaEtapas(
            etapas: [for (final e in EtapaPedido.values) EtapaTrilha(titulo: e.rotulo, situacao: st(e.index))],
          ),
          if (!p.cancelado && p.etapa != EtapaPedido.recebido) ...[
            const SizedBox(height: Espaco.m),
            Align(
              alignment: Alignment.centerRight,
              child: p.etapa == EtapaPedido.enviado
                  ? FilledButton.icon(onPressed: () => _receber(context, ref), icon: const Icon(Icons.move_to_inbox_outlined, size: 18), label: const Text('Receber'))
                  : FilledButton(
                      onPressed: p.etapa == EtapaPedido.emitido && !n.podeAprovar(p) ? null : () => _avancar(context, ref),
                      child: Text(p.etapa == EtapaPedido.emitido ? 'Aprovar' : 'Marcar como enviado'),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  void _avancar(BuildContext context, WidgetRef ref) {
    try {
      ref.read(pedidosProvider.notifier).avancar(pedido.codigo);
    } on StateError catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _receber(BuildContext context, WidgetRef ref) => abrirRecebimento(context, ref, pedido);
}
