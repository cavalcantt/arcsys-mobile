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
    final verValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final p in pedidos)
        if ((q.isEmpty || RegrasCadastro.normalizar('${p.codigo} ${cad.fornecedor(p.fornecedor)?.nomeFantasia} ${p.notaFiscal ?? ''}').contains(q)) &&
            switch (_rapido) {
              1 => !p.cancelado && p.etapa != EtapaPedido.recebido,
              2 => !p.cancelado && p.atrasado(hoje),
              3 => !p.cancelado && p.etapa == EtapaPedido.recebido,
              _ => true,
            })
          p,
    ];
    final abertos = pedidos.where((p) => !p.cancelado && p.etapa != EtapaPedido.recebido).toList();
    final atrasados = pedidos.where((p) => !p.cancelado && p.atrasado(hoje)).length;
    final esperando = pedidos.where((p) => !p.cancelado && p.etapa == EtapaPedido.emitido).length;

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
              valor: verValores ? Formato.moeda(abertos.fold(0.0, (s, p) => s + p.total), casas: 0) : Formato.inteiro(abertos.length),
              icone: Icons.local_shipping_outlined,
              detalhe: Formato.plural(abertos.length, 'pedido'),
            ),
            CartaoIndicador(
              rotulo: 'Atrasados',
              valor: Formato.inteiro(atrasados),
              icone: Icons.schedule_rounded,
              cor: atrasados > 0 ? Cores.perigo : Cores.sucesso,
              detalhe: 'Previsão de entrega vencida',
            ),
            CartaoIndicador(
              rotulo: 'Esperando aprovação',
              valor: Formato.inteiro(esperando),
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
    final verValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final precisaDir = p.etapa == EtapaPedido.emitido && !p.aguardandoDiretoria && RegrasCompra.precisaDiretoria(p) && !n.podeAprovar(p);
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
                  if (verValores) ...[const SizedBox(height: 4), Text(Formato.moeda(p.total), style: t.titleMedium)],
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
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                if (n.podeOperarCompras)
                  TextButton.icon(
                    onPressed: () => _cancelar(context, ref),
                    icon: const Icon(Icons.cancel_outlined, size: 17, color: Cores.perigo),
                    label: const Text('Cancelar', style: TextStyle(color: Cores.perigo)),
                  ),
                if (p.etapa == EtapaPedido.enviado && n.podeReceber)
                  FilledButton.icon(onPressed: () => _receber(context, ref), icon: const Icon(Icons.move_to_inbox_outlined, size: 18), label: const Text('Receber'))
                else if (precisaDir && n.podeOperarCompras)
                  FilledButton.tonalIcon(
                    onPressed: () => _encaminhar(context, ref),
                    icon: const Icon(Icons.forward_to_inbox_rounded, size: 18),
                    label: const Text('Encaminhar para diretoria'),
                  )
                else if ((p.etapa == EtapaPedido.emitido && n.podeAprovar(p)) || (p.etapa == EtapaPedido.aprovado && n.podeOperarCompras))
                  FilledButton(
                    onPressed: () => _avancar(context, ref),
                    child: Text(p.etapa == EtapaPedido.emitido ? 'Aprovar' : 'Marcar como enviado'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _encaminhar(BuildContext context, WidgetRef ref) {
    try {
      ref.read(pedidosProvider.notifier).encaminharParaDiretoria(pedido.codigo);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${pedido.codigo} encaminhado para aprovação da diretoria.')));
    } on StateError catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _cancelar(BuildContext context, WidgetRef ref) {
    final motivo = TextEditingController();
    abrirFormularioSimples(
      context,
      titulo: 'Cancelar ${pedido.codigo}',
      subtitulo: 'Informe o motivo do cancelamento (mínimo 10 caracteres).',
      textoSalvar: 'Confirmar cancelamento',
      sucesso: '${pedido.codigo} cancelado.',
      campos: (_, _) => TextField(
        controller: motivo,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Motivo do cancelamento'),
      ),
      salvar: () => tentar(() => ref.read(pedidosProvider.notifier).cancelar(pedido.codigo, motivo: motivo.text)),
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
