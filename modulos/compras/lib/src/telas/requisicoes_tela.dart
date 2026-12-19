import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';
import '../widgets/solicitacoes_celular.dart';

/// Solicitações de compra: o que os setores pedem e o que o estoque sugere
/// comprar. (A "requisição" entre almoxarifados é do Estoque, não daqui.)
class RequisicoesTela extends ConsumerStatefulWidget {
  const RequisicoesTela({super.key});

  static const passos = [
    PassoAjuda(
      titulo: 'Solicitações de compra',
      texto: 'O que precisa ser comprado, de onde veio o pedido (setor, app, estoque abaixo do mínimo) e para qual empresa (CNPJ). Daqui a solicitação vai para cotação.',
    ),
    PassoAjuda(
      alvo: 'sugestao',
      titulo: 'Sugestão do estoque',
      texto: 'O estoque calcula o que está abaixo do mínimo e quanto pedir (consumo dos últimos 30 dias e prazo do fornecedor). Um toque gera a requisição com tudo.',
    ),
    PassoAjuda(alvo: 'lista', titulo: 'Cotar ou recusar', texto: '"Cotar" pede preço aos fornecedores de cada item. "Urgente" aparece quando o setor marcou a pressa.'),
  ];

  @override
  ConsumerState<RequisicoesTela> createState() => _RequisicoesTelaState();
}

class _RequisicoesTelaState extends ConsumerState<RequisicoesTela> {
  int _rapido = 0;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < Quebra.celular) {
      return SolicitacoesCelular(aoCriarNova: () => _nova(context));
    }
    final cad = ref.watch(cadastrosProvider);
    final todas = ref.watch(requisicoesProvider);
    final necessidades = ref.watch(necessidadesCompraProvider);
    final grupo = ref.watch(empresasGrupoProvider);
    final lista = [
      for (final r in todas)
        if (switch (_rapido) {
          1 => r.pendenteAnalise || r.situacao == SituacaoRequisicao.aceita,
          2 => r.situacao == SituacaoRequisicao.emCotacao,
          3 => r.situacao == SituacaoRequisicao.atendida || r.situacao == SituacaoRequisicao.recusada || r.situacao == SituacaoRequisicao.devolvida,
          _ => true,
        })
          r,
    ];

    return TelaPadrao(
      titulo: 'Solicitações de compra',
      subtitulo: 'Pedidos dos setores e sugestões do estoque',
      passos: RequisicoesTela.passos,
      filhos: [
        if (necessidades.isNotEmpty)
          AlvoAjuda(
            id: 'sugestao',
            child: Secao(
              titulo: 'O estoque sugere comprar',
              subtitulo: Formato.plural(necessidades.length, 'item abaixo do mínimo ou acabando', 'itens abaixo do mínimo ou acabando'),
              acao: FilledButton.tonalIcon(
                onPressed: () {
                  final r = ref.read(requisicoesProvider.notifier).gerarDasSugestoes(necessidades);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(r == null ? 'Todos já estão em requisição ou pedido em aberto.' : '${r.codigo} criada com ${Formato.plural(r.itens.length, 'item', 'itens')}.')),
                  );
                },
                icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                label: const Text('Gerar solicitação'),
              ),
              child: Wrap(
                spacing: Espaco.p,
                runSpacing: Espaco.p,
                children: [
                  for (final n in necessidades)
                    Tooltip(
                      message: n.motivo,
                      child: Etiqueta('${cad.item(n.item)?.rotulo ?? n.item}: ${Formato.quantidade(n.quantidade)} ${cad.item(n.item)?.unidade ?? ''}', cor: n.saldo <= 0 ? Cores.perigo : Cores.alerta),
                    ),
                ],
              ),
            ),
          ),
        BarraFiltros(
          dica: 'Buscar solicitação',
          aoBuscar: (_) {},
          rapidos: const [FiltroRapido('Todas'), FiltroRapido('Abertas'), FiltroRapido('Em cotação'), FiltroRapido('Encerradas')],
          rapidoAtual: _rapido,
          aoMudarRapido: (v) => setState(() => _rapido = v),
        ),
        BarraAcoesLista(
          acoes: [FilledButton.icon(onPressed: () => _nova(context), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Nova solicitação'))],
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<Requisicao>(
            itens: lista,
            vazio: const EstadoVazio(titulo: 'Nenhuma solicitação', texto: 'Mude o filtro.'),
            cartao: (r) => CartaoItem(
              inicio: Icon(r.automatica ? Icons.auto_awesome_outlined : Icons.person_outline_rounded, color: Theme.of(context).colorScheme.primary),
              titulo: '${r.codigo} · ${cad.setor(r.setor)?.nome ?? r.setor}${r.empresa == null ? '' : ' · ${grupo.empresa(r.empresa!)?.nome ?? r.empresa}'}',
              subtitulo: [for (final i in r.itens) '${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''} ${cad.item(i.item)?.rotulo ?? i.item}'].join(' · '),
              alerta: r.urgente && r.situacao == SituacaoRequisicao.aberta ? (texto: 'Urgente', cor: Cores.perigo) : null,
              explicacaoAlerta: r.justificativa,
              etiquetas: [
                Etiqueta(r.situacao.rotulo, cor: r.pendenteAnalise ? Cores.info : r.situacao == SituacaoRequisicao.devolvida ? Cores.alerta : Cores.textoSuave),
                Etiqueta(r.origem.rotulo, cor: Cores.textoSuave),
                Etiqueta('${r.solicitante} · ${Formato.dataHora(r.data)}', cor: Cores.textoSuave),
                if (r.motivoDaDevolucao != null && r.motivoDaDevolucao!.isNotEmpty) Etiqueta('Devolutiva: ${r.motivoDaDevolucao}', cor: Cores.alerta),
              ],
              direita: !r.pendenteAnalise && r.situacao != SituacaoRequisicao.aceita
                  ? null
                  : Wrap(
                      spacing: Espaco.p,
                      runSpacing: Espaco.xs,
                      children: [
                        if (r.pendenteAnalise) ...[
                          TextButton(onPressed: () => _devolver(context, r.codigo), child: const Text('Devolver')),
                          OutlinedButton(onPressed: () => ref.read(requisicoesProvider.notifier).aceitar(r.codigo), child: const Text('Aceitar')),
                        ],
                        FilledButton(
                          onPressed: () {
                            final c = ref.read(requisicoesProvider.notifier).cotar(r.codigo);
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${c.codigo} aberta com ${Formato.plural(c.propostas.length, 'proposta')}.')));
                            context.go('/compras');
                          },
                          child: const Text('Cotar'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  void _devolver(BuildContext context, String codigo) {
    final motivo = TextEditingController();
    abrirFormularioSimples(
      context,
      titulo: 'Devolver $codigo',
      subtitulo: 'Explique o motivo para quem solicitou.',
      textoSalvar: 'Enviar devolutiva',
      sucesso: 'Devolutiva enviada.',
      campos: (_, _) => TextField(
        controller: motivo,
        minLines: 3,
        maxLines: 5,
        decoration: const InputDecoration(labelText: 'Motivo da devolutiva'),
      ),
      salvar: () => tentar(() => ref.read(requisicoesProvider.notifier).devolver(codigo, motivo.text)),
    );
  }

  void _nova(BuildContext context) {
    final cad = ref.read(cadastrosProvider);
    String setor = cad.setores.first.codigo;
    final grupo = ref.read(empresasGrupoProvider);
    String empresa = grupo.ativas.first.codigo;
    ItemCadastro? item;
    final qtd = TextEditingController(text: '1');
    final just = TextEditingController();
    var urgente = false;
    mostrarModal<void>(
      context,
      titulo: 'Nova solicitação de compra',
      subtitulo: 'O setor pede, Compras cota e compra',
      conteudo: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: setor,
              decoration: const InputDecoration(labelText: 'Setor'),
              items: [for (final s in cad.setores) DropdownMenuItem(value: s.codigo, child: Text(s.nome))],
              onChanged: (v) => set(() => setor = v ?? setor),
            ),
            const SizedBox(height: Espaco.g),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: empresa,
              decoration: const InputDecoration(labelText: 'Para qual empresa (CNPJ)'),
              items: [for (final e in grupo.ativas) DropdownMenuItem(value: e.codigo, child: Text('${e.nome} · ${e.cnpj}'))],
              onChanged: (v) => set(() => empresa = v ?? empresa),
            ),
            const SizedBox(height: Espaco.g),
            Autocomplete<ItemCadastro>(
              displayStringForOption: (i) => i.rotulo,
              optionsBuilder: (v) => cad.itens.where((i) => i.ativo && RegrasCadastro.corresponde(i, v.text)).take(12),
              onSelected: (i) => set(() => item = i),
              fieldViewBuilder: (context, c, f, _) => TextField(
                controller: c,
                focusNode: f,
                decoration: const InputDecoration(labelText: 'Item (código ou descrição)', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            const SizedBox(height: Espaco.g),
            TextField(
              controller: qtd,
              decoration: InputDecoration(labelText: 'Quantidade', suffixText: item?.unidade),
            ),
            const SizedBox(height: Espaco.g),
            TextField(
              controller: just,
              decoration: const InputDecoration(labelText: 'Para quê (ajuda Compras a decidir)'),
            ),
            const SizedBox(height: Espaco.p),
            CheckboxListTile(value: urgente, onChanged: (v) => set(() => urgente = v ?? false), title: const Text('Urgente'), contentPadding: EdgeInsets.zero),
          ],
        ),
      ),
      acoes: (ctx) => [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final q = double.tryParse(qtd.text.replaceAll(',', '.'));
            if (item == null || q == null || q <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Escolha o item e a quantidade.')));
              return;
            }
            ref
                .read(requisicoesProvider.notifier)
                .criar(setor: setor, empresa: empresa, itens: [(item: item!.codigo, quantidade: q)], urgente: urgente, justificativa: just.text.trim().isEmpty ? null : just.text.trim());
            Navigator.pop(ctx);
          },
          child: const Text('Enviar'),
        ),
      ],
    );
  }
}
