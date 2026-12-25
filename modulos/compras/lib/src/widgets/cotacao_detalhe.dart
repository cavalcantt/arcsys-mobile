import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';
import 'cotacao_acoes.dart';
import 'enviar_para_todos.dart';

/// Detalhe da cotação: quem respondeu, por quanto, e o mapa que marca o
/// menor preço de cada item. É aqui que se manda o WhatsApp, se lança a
/// resposta e se fecha.
Future<void> abrirDetalheCotacao(BuildContext context, WidgetRef ref, String codigo) => mostrarModal<void>(
  context,
  titulo: codigo,
  subtitulo: 'Fornecedores, respostas e o mapa comparativo',
  conteudo: (ctx) => _Detalhe(codigo: codigo),
);

class _Detalhe extends ConsumerWidget {
  const _Detalhe({required this.codigo});
  final String codigo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final c = ref.watch(cotacoesProvider).where((x) => x.codigo == codigo).firstOrNull;
    if (c == null) return const EstadoVazio(titulo: 'Cotação não encontrada', texto: 'Ela pode ter sido fechada.', icone: Icons.request_quote_outlined);
    final venc = c.vencedores();
    final vencedores = {for (final v in venc.values) v};
    final veValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));

    Future<void> tentarFechar() async {
      String? justificativa;
      if (!c.temTresPropostas && c.totalVencedor() > RegrasCompra.exigeTresCotacoes) {
        final ctrl = TextEditingController();
        final confirmou = await mostrarModal<bool>(
          context,
          titulo: 'Justificativa obrigatória',
          subtitulo: 'Acima de ${Formato.moeda(RegrasCompra.exigeTresCotacoes, casas: 0)} com menos de 3 respostas: explique por que está fechando.',
          conteudo: (_) => TextField(controller: ctrl, minLines: 3, maxLines: 5, decoration: const InputDecoration(labelText: 'Justificativa (mínimo 10 caracteres)', alignLabelWithHint: true)),
          acoes: (ctx) => [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Fechar cotação')),
          ],
        );
        justificativa = ctrl.text.trim();
        ctrl.dispose();
        if (confirmou != true) return;
      }
      try {
        ref.read(cotacoesProvider.notifier).fechar(c.codigo, justificativa: justificativa);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cotação fechada e pedidos gerados para os vencedores.')));
        }
      } catch (e) {
        if (context.mounted) {
          final msg = e is ArgumentError ? '${e.message}' : e is StateError ? e.message : '$e';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EtapasCotacao(cotacao: c),
        const SizedBox(height: Espaco.m),
        Secao(
          titulo: 'O que está sendo cotado',
          subtitulo: '${Formato.plural(c.itens.length, 'item', 'itens')}${c.prazoResposta == null ? '' : ' · responder até ${Formato.data(c.prazoResposta!)}'}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final i in c.itens)
                Padding(
                  padding: const EdgeInsets.only(bottom: Espaco.xs),
                  child: Row(
                    children: [
                      Expanded(child: Text(cad.item(i.item)?.rotulo ?? i.item, style: t.bodyMedium)),
                      Text('${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Espaco.m),
        Secao(
          titulo: 'Fornecedores',
          subtitulo: '${c.respondidas} de ${c.propostas.length} responderam',
          acao: c.fechada ? const Etiqueta('Fechada', cor: Cores.sucesso) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!c.fechada) ...[
                Wrap(
                  spacing: Espaco.p,
                  runSpacing: Espaco.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => abrirEnviarParaTodos(context, ref, c.codigo),
                      icon: const Icon(Icons.send_rounded, size: 17),
                      label: const Text('Enviar para todos'),
                    ),
                    FilledButton.tonal(
                      onPressed: c.respondidas == 0 ? null : tentarFechar,
                      child: const Text('Fechar e gerar pedidos'),
                    ),
                  ],
                ),
                const SizedBox(height: Espaco.m),
              ],
              for (final p in c.propostas)
                _LinhaProposta(
                  cotacao: c,
                  proposta: p,
                  vencedor: vencedores.contains(p.fornecedor),
                  itensVencidos: venc.values.where((v) => v == p.fornecedor).length,
                  veValores: veValores,
                ),
            ],
          ),
        ),
        if (c.respondidas > 0 && veValores) ...[const SizedBox(height: Espaco.m), MapaComparativo(cotacao: c)],
      ],
    );
  }
}

/// Um fornecedor da cotação: situação, o que respondeu e o que fazer.
class _LinhaProposta extends ConsumerWidget {
  const _LinhaProposta({required this.cotacao, required this.proposta, required this.vencedor, required this.itensVencidos, required this.veValores});
  final Cotacao cotacao;
  final Proposta proposta;
  final bool vencedor;
  final int itensVencidos;
  final bool veValores;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final c = cotacao, p = proposta;
    final f = cad.fornecedor(p.fornecedor);
    final total = p.total(c.itens.where((i) => p.precos.containsKey(i.item)).toList());
    final (selo, cor) = p.respondida
        ? ('Respondeu', Cores.sucesso)
        : p.enviadaEm == null
        ? ('Não enviada', Cores.textoSuave)
        : ('Esperando', Cores.info);

    return Padding(
      padding: const EdgeInsets.only(bottom: Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(f?.nomeFantasia ?? p.fornecedor, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700))),
              const SizedBox(width: Espaco.p),
              if (c.fechada && vencedor)
                const Etiqueta('Vencedor', cor: Cores.sucesso)
              else if (!c.fechada && p.respondida && vencedor)
                Etiqueta(
                  itensVencidos >= c.itens.length ? 'Melhor preço' : 'Vence $itensVencidos de ${c.itens.length}',
                  cor: Cores.sucesso,
                  icone: Icons.workspace_premium_outlined,
                )
              else
                Etiqueta(selo, cor: cor),
            ],
          ),
          Text(
            p.respondida
                ? '${veValores ? '${Formato.moeda(total)} · ' : ''}entrega em ${Formato.plural(p.prazoDias, 'dia')}${veValores && p.frete > 0 ? ' · frete ${Formato.moeda(p.frete)}' : ''}'
                : 'Entrega em ${Formato.plural(p.prazoDias, 'dia')} · sem preço ainda',
            style: t.bodySmall,
          ),
          const SizedBox(height: Espaco.p),
          Wrap(
            spacing: Espaco.p,
            runSpacing: Espaco.p,
            children: [
              if (c.fechada && vencedor) ...[
                // o pedido sai pelo canal do cadastro do fornecedor
                if (f?.temWhatsApp ?? false)
                  FilledButton.icon(
                    onPressed: () => abrirWhatsApp(context, ref, cotacao: c, fornecedor: p.fornecedor, pedido: true),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: const Text('Pedido no WhatsApp'),
                  ),
                if (f?.temEmail ?? false)
                  OutlinedButton.icon(
                    onPressed: () => abrirWhatsApp(context, ref, cotacao: c, fornecedor: p.fornecedor, pedido: true, canal: CanalEnvio.email),
                    icon: const Icon(Icons.mail_outline_rounded, size: 18),
                    label: const Text('Pedido por e-mail'),
                  ),
                if (!(f?.temWhatsApp ?? false) && !(f?.temEmail ?? false))
                  FilledButton.icon(
                    onPressed: () => abrirWhatsApp(context, ref, cotacao: c, fornecedor: p.fornecedor, pedido: true),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text('Mandar pedido'),
                  ),
              ] else if (!c.fechada) ...[
                FilledButton.tonalIcon(
                  onPressed: () => abrirResposta(context, ref, cotacao: c, fornecedor: p.fornecedor),
                  icon: const Icon(Icons.price_check_rounded, size: 18),
                  label: Text(p.respondida ? 'Editar resposta' : 'Lançar resposta'),
                ),
                // WhatsApp e e-mail vêm do cadastro do fornecedor; sem nenhum, pede o número
                if ((f?.temWhatsApp ?? false) || !(f?.temEmail ?? false))
                  OutlinedButton.icon(
                    onPressed: () => abrirWhatsApp(context, ref, cotacao: c, fornecedor: p.fornecedor),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: Text(p.enviadaEm == null ? 'WhatsApp' : 'Cobrar no WhatsApp'),
                  ),
                if (f?.temEmail ?? false)
                  OutlinedButton.icon(
                    onPressed: () => abrirWhatsApp(context, ref, cotacao: c, fornecedor: p.fornecedor, canal: CanalEnvio.email),
                    icon: const Icon(Icons.mail_outline_rounded, size: 18),
                    label: Text(p.enviadaEm == null ? 'E-mail' : 'Cobrar por e-mail'),
                  ),
              ],
            ],
          ),
          const SizedBox(height: Espaco.p),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

/// Mapa comparativo: uma linha por item, uma coluna por fornecedor que
/// respondeu, com o menor preço marcado.
class MapaComparativo extends ConsumerWidget {
  const MapaComparativo({super.key, required this.cotacao});
  final Cotacao cotacao;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final c = cotacao;
    final venc = c.vencedores();
    final props = c.propostas.where((p) => p.respondida).toList();
    final poucas = !c.temTresPropostas && c.totalVencedor() > RegrasCompra.exigeTresCotacoes;
    final econ = c.economia();
    final base = c.totalVencedor() + econ;
    final pct = econ > 0 && base > 0 ? (econ / base * 100).round() : 0;

    return Secao(
      titulo: 'Mapa comparativo',
      subtitulo: 'Menor preço: ${Formato.moeda(c.totalVencedor())} · economia de ${Formato.moeda(econ)}${pct > 0 ? ' ($pct%)' : ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (poucas && !c.fechada) ...[
            Aviso(
              titulo: 'Menos de 3 respostas',
              texto: 'Acima de ${Formato.moeda(RegrasCompra.exigeTresCotacoes, casas: 0)} o ideal são 3 cotações. Cobre quem ainda não respondeu.',
              icone: Icons.info_outline_rounded,
              cor: Cores.alerta,
            ),
            const SizedBox(height: Espaco.m),
          ],
          for (final i in c.itens) ...[
            Text('${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''} · ${cad.item(i.item)?.rotulo ?? i.item}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: Espaco.xs),
            for (final p in props)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(child: Text('${cad.fornecedor(p.fornecedor)?.nomeFantasia ?? p.fornecedor} · ${p.prazoDias}d', style: t.bodySmall)),
                    const SizedBox(width: Espaco.p),
                    if (p.precos[i.item] == null)
                      Text('não tem', style: t.bodySmall?.copyWith(color: Cores.textoFraco))
                    else if (venc[i.item] == p.fornecedor)
                      Etiqueta(Formato.moeda(p.precos[i.item]!), cor: Cores.sucesso, icone: Icons.check_rounded)
                    else
                      Text(Formato.moeda(p.precos[i.item]!), style: t.bodyMedium),
                  ],
                ),
              ),
            const SizedBox(height: Espaco.m),
          ],
        ],
      ),
    );
  }
}

/// Barra visual de 3 etapas: Enviar -> Respostas -> Fechar.
class _EtapasCotacao extends StatelessWidget {
  const _EtapasCotacao({required this.cotacao});
  final Cotacao cotacao;

  @override
  Widget build(BuildContext context) {
    final c = cotacao;
    final enviou = c.propostas.any((p) => p.enviadaEm != null || p.respondida);
    final respondeu = c.respondidas > 0;
    final fechou = c.fechada;
    final etapas = [
      (rotulo: '1. Enviar', feita: enviou, atual: !enviou && !fechou),
      (rotulo: '2. Respostas (${c.respondidas}/${c.propostas.length})', feita: respondeu, atual: enviou && !respondeu && !fechou),
      (rotulo: '3. Fechar', feita: fechou, atual: respondeu && !fechou),
    ];
    final cor = Theme.of(context).colorScheme.primary;
    final t = Theme.of(context).textTheme;
    return Superficie(
      padding: const EdgeInsets.symmetric(horizontal: Espaco.m, vertical: Espaco.m),
      child: Row(
        children: [
          for (final (i, e) in etapas.indexed) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 2,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: etapas[i - 1].feita ? Cores.sucesso : Cores.borda,
                ),
              ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: e.feita ? Cores.sucesso : (e.atual ? cor : Cores.fundo),
                  ),
                  alignment: Alignment.center,
                  child: e.feita
                      ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                      : Text(
                          '${i + 1}',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: e.atual ? Colors.white : Cores.textoSuave),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  e.rotulo,
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(
                    fontSize: 11,
                    fontWeight: e.feita || e.atual ? FontWeight.w700 : FontWeight.w500,
                    color: e.feita ? Cores.sucesso : (e.atual ? cor : Cores.textoSuave),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
