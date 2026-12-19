import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';
import 'cotacao_detalhe.dart';

/// Solicitações de compra no celular: recebe pedidos do estoquista, do setor
/// e do estoque abaixo do mínimo; permite aceitar, devolver com justificativa
/// ou já mandar direto para cotação.
class SolicitacoesCelular extends ConsumerStatefulWidget {
  const SolicitacoesCelular({super.key, this.aoCriarNova});
  final VoidCallback? aoCriarNova;

  @override
  ConsumerState<SolicitacoesCelular> createState() => _SolicitacoesCelularState();
}

class _SolicitacoesCelularState extends ConsumerState<SolicitacoesCelular> {
  int _aba = 0; // 0 pendentes, 1 aceitas, 2 em cotação, 3 todas

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final todas = ref.watch(requisicoesProvider);
    final necessidades = ref.watch(necessidadesCompraProvider);

    final pendentes = todas.where((r) => r.pendenteAnalise).toList();
    final aceitas = todas.where((r) => r.situacao == SituacaoRequisicao.aceita).toList();
    final emCotacao = todas.where((r) => r.situacao == SituacaoRequisicao.emCotacao).toList();
    final lista = switch (_aba) {
      0 => pendentes,
      1 => aceitas,
      2 => emCotacao,
      _ => todas,
    };

    return ListaCelular(
      filhos: [
        Text('Solicitações', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 32)),
        const SizedBox(height: 4),
        Text('Pedidos do estoque e automáticos abaixo do mínimo', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
        const SizedBox(height: 16),
        if (necessidades.isNotEmpty) ...[
          CartaoCelular(
            cor: Color.lerp(Colors.white, Cores.alerta, .08),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const BolhaCelular(icone: Icons.auto_awesome_outlined, cor: Cores.alerta),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('O estoque sugere comprar', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          Text(Formato.plural(necessidades.length, 'item abaixo do mínimo', 'itens abaixo do mínimo'), style: t.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AcaoCelular(
                  icone: Icons.playlist_add_check_rounded,
                  rotulo: 'Gerar solicitação automática',
                  aoTocar: () {
                    final r = ref.read(requisicoesProvider.notifier).gerarDasSugestoes(necessidades);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(r == null ? 'Todos os itens já estão em solicitação ou pedido.' : '${r.codigo} criada com ${Formato.plural(r.itens.length, 'item', 'itens')}.')),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (widget.aoCriarNova != null) ...[
          AcaoCelular(icone: Icons.add_rounded, rotulo: 'Nova solicitação', cheio: false, aoTocar: widget.aoCriarNova),
          const SizedBox(height: 14),
        ],
        SeletorCapsulaFluida<int>(
          valorSelecionado: _aba,
          itens: [
            ItemCapsula(valor: 0, rotulo: 'Pendentes', badge: pendentes.isEmpty ? null : '${pendentes.length}'),
            ItemCapsula(valor: 1, rotulo: 'Aceitas', badge: aceitas.isEmpty ? null : '${aceitas.length}'),
            const ItemCapsula(valor: 2, rotulo: 'Cotando'),
            const ItemCapsula(valor: 3, rotulo: 'Todas'),
          ],
          aoMudar: (v) => setState(() => _aba = v),
        ),
        const SizedBox(height: 16),
        if (lista.isEmpty)
          const CartaoCelular(child: Text('Nenhuma solicitação nesta aba.'))
        else
          for (final r in lista)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _CartaoSolicitacao(
                req: r,
                resumoItens: [for (final i in r.itens) '${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''} ${cad.item(i.item)?.descricao ?? i.item}'].join(' · '),
                aoCotar: () async {
                  final cot = ref.read(requisicoesProvider.notifier).cotar(r.codigo);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${cot.codigo} aberta com ${Formato.plural(cot.propostas.length, 'fornecedor', 'fornecedores')}.')));
                  await abrirDetalheCotacao(context, ref, cot.codigo);
                  if (context.mounted) context.go('/compras');
                },
              ),
            ),
      ],
    );
  }
}

class _CartaoSolicitacao extends ConsumerWidget {
  const _CartaoSolicitacao({required this.req, required this.resumoItens, required this.aoCotar});
  final Requisicao req;
  final String resumoItens;
  final VoidCallback aoCotar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final corSituacao = switch (req.situacao) {
      SituacaoRequisicao.aguardandoAnalise || SituacaoRequisicao.aberta => Cores.info,
      SituacaoRequisicao.aceita || SituacaoRequisicao.atendida => Cores.sucesso,
      SituacaoRequisicao.devolvida => Cores.alerta,
      SituacaoRequisicao.recusada => Cores.perigo,
      SituacaoRequisicao.emCotacao => Theme.of(context).colorScheme.primary,
    };

    return CartaoCelular(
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
                    Text(req.codigo, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text('${req.origem.rotulo} · ${req.solicitante}', style: t.bodySmall),
                  ],
                ),
              ),
              if (req.urgente && req.pendenteAnalise)
                const ChipCelular(texto: 'Urgente', cor: Cores.perigo)
              else
                ChipCelular(texto: req.situacao.rotulo, cor: corSituacao),
            ],
          ),
          const SizedBox(height: 10),
          Text(resumoItens, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          if (req.justificativa != null && req.justificativa!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Motivo: ${req.justificativa}', style: t.bodySmall),
          ],
          if (req.motivoDaDevolucao != null && req.motivoDaDevolucao!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Devolutiva: ${req.motivoDaDevolucao}', style: t.bodySmall?.copyWith(color: Cores.alerta, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 6),
          Text(Formato.dataHora(req.data), style: t.bodySmall?.copyWith(color: Cores.textoFraco)),
          if (req.pendenteAnalise) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                FilledButton.icon(
                  onPressed: aoCotar,
                  icon: const Icon(Icons.request_quote_outlined, size: 17),
                  label: const Text('Cotar'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    ref.read(requisicoesProvider.notifier).aceitar(req.codigo);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${req.codigo} aceita.')));
                  },
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Aceitar'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _devolver(context, ref, req.codigo),
                  icon: const Icon(Icons.reply_rounded, size: 17),
                  label: const Text('Devolver'),
                ),
              ],
            ),
          ] else if (req.situacao == SituacaoRequisicao.aceita) ...[
            const SizedBox(height: 12),
            AcaoCelular(icone: Icons.request_quote_outlined, rotulo: 'Cotar com fornecedores', aoTocar: aoCotar),
          ],
        ],
      ),
    );
  }
}

Future<void> _devolver(BuildContext context, WidgetRef ref, String codigo) {
  final motivo = TextEditingController();
  return abrirFormularioSimples(
    context,
    titulo: 'Devolver $codigo',
    subtitulo: 'Explique o que precisa ajustar. A mensagem vai para o estoquista.',
    textoSalvar: 'Enviar devolutiva',
    sucesso: 'Devolutiva registrada.',
    campos: (_, _) => TextField(
      controller: motivo,
      minLines: 3,
      maxLines: 5,
      decoration: const InputDecoration(labelText: 'Motivo da devolutiva', hintText: 'Ex.: Ainda temos saldo no depósito da filial.'),
    ),
    salvar: () => tentar(() => ref.read(requisicoesProvider.notifier).devolver(codigo, motivo.text)),
  );
}
