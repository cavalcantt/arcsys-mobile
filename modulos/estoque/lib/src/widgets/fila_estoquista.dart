import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dados/requisicoes.dart';
import '../dominio/configuracao.dart';
import '../dominio/motor.dart';
import '../dominio/requisicao.dart';
import 'formularios.dart';
import 'pedir_compra.dart';
import 'requisicao_acoes.dart';

/// O que já foi contado hoje na contagem rotativa (o resto continua na fila).
final contagemDoDiaProvider = NotifierProvider<ContagemDoDiaNotifier, ({String dia, List<String> feitos})>(ContagemDoDiaNotifier.new);

class ContagemDoDiaNotifier extends Notifier<({String dia, List<String> feitos})> {
  static String _hoje() {
    final h = DateTime.now();
    return '${h.year}-${h.month}-${h.day}';
  }

  @override
  ({String dia, List<String> feitos}) build() => (dia: _hoje(), feitos: const []);

  /// Conta o item (cego), lança a diferença como ajuste e tira da fila de hoje.
  double contar(String item, String local, double contado) {
    final dif = ref.read(acoesEstoqueProvider).conferir(item: item, local: local, contado: contado, motivo: 'Contagem rotativa do dia');
    final hoje = _hoje();
    state = (dia: hoje, feitos: [...(state.dia == hoje ? state.feitos : const <String>[]), item]);
    return dif;
  }
}

enum _Grupo { entregar, enviar, receber, contar, gestor }

typedef _Tarefa = ({String chave, _Grupo grupo, double peso, IconData icone, Color cor, String etiqueta, String titulo, String texto, String? botao, VoidCallback? acao});

/// A fila do estoquista no celular: tudo o que ele precisa fazer agora, do
/// mais urgente para o menos, cada cartão com a ação ali mesmo. As mesmas
/// regras da web: entregar no balcão, separar e enviar, receber contando sem
/// ver o enviado, a contagem rotativa do dia, lotes vencendo e kits sem baixa.
class FilaEstoquista extends ConsumerStatefulWidget {
  const FilaEstoquista({super.key});

  @override
  ConsumerState<FilaEstoquista> createState() => _FilaEstoquistaState();
}

class _FilaEstoquistaState extends ConsumerState<FilaEstoquista> {
  _Grupo? _filtro;

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final alertas = ref.watch(alertasProvider);
    final requisicoes = ref.watch(requisicoesEstoqueProvider);
    final atendimentos = ref.watch(atendimentosProvider);
    final config = ref.watch(configuracaoProvider);
    final contagem = ref.watch(contagemDoDiaProvider);
    final hoje = ref.watch(hojeProvider);
    final cor = Theme.of(context).colorScheme.primary;
    final local = config.localPadrao;
    String nomeLocal(String? c) => cad.local(c ?? '')?.nome ?? c ?? '';

    final tarefas = <_Tarefa>[
      for (final r in requisicoes)
        if (r.situacao == SituacaoRequisicao.aberta && r.tipo == TipoRequisicao.retirada)
          (
            chave: r.codigo,
            grupo: _Grupo.entregar,
            peso: 0,
            icone: Icons.back_hand_outlined,
            cor: Cores.perigo,
            etiqueta: r.canal == CanalPedido.balcao ? 'Esperando no balcão' : 'Para entregar',
            titulo: '${r.solicitante} · ${r.codigo}',
            texto: resumoItens(cad, r.itens) + (r.motivo == null ? '' : ' · pegou de novo: ${r.motivo}'),
            botao: 'Entregar',
            acao: () => abrirBaixaRequisicao(context, ref, r),
          )
        else if (r.situacao == SituacaoRequisicao.aberta)
          (
            chave: r.codigo,
            grupo: _Grupo.enviar,
            peso: 1,
            icone: Icons.local_shipping_outlined,
            cor: cor,
            etiqueta: r.kit == null ? 'Separar e enviar' : 'Kit ${r.kit}',
            titulo: '${nomeLocal(r.destino)} pediu · ${r.codigo}',
            texto: resumoItens(cad, r.itens),
            botao: 'Separar',
            acao: () => abrirBaixaRequisicao(context, ref, r),
          )
        else if (r.situacao == SituacaoRequisicao.emCaminho)
          (
            chave: r.codigo,
            grupo: _Grupo.receber,
            peso: 1,
            icone: Icons.move_to_inbox_outlined,
            cor: Cores.inclusao,
            etiqueta: 'Chegando',
            titulo: '${nomeLocal(r.origem)} → ${nomeLocal(r.destino)} · ${r.codigo}',
            texto: '${resumoItens(cad, r.itens)} · conte sem ver o enviado',
            botao: 'Receber',
            acao: () => abrirRecebimentoRequisicao(context, ref, r),
          )
        else if (r.situacao == SituacaoRequisicao.aguardandoAprovacao)
          (
            chave: r.codigo,
            grupo: _Grupo.gestor,
            peso: 6,
            icone: Icons.hourglass_top_rounded,
            cor: Cores.textoSuave,
            etiqueta: 'Esperando o gestor',
            titulo: '${r.solicitante} · ${r.codigo}',
            texto: '${resumoItens(cad, r.itens)} · item crítico: o gestor aprova antes',
            botao: null,
            acao: null,
          ),
      // contagem rotativa do dia (curva A todo dia, o resto gira)
      for (final c in itensDaContagemDoDia(
        [
          for (final i in cad.itens)
            if (i.ativo && motor.saldoItem(i.codigo, local: local) > 0) (codigo: i.codigo, valor: motor.saldoItem(i.codigo, local: local) * motor.custoMedio(i.codigo)),
        ],
        hoje,
        config.itensContagemDia,
      ))
        if (!contagem.feitos.contains(c))
          (
            chave: 'contar-$c',
            grupo: _Grupo.contar,
            peso: 3,
            icone: Icons.fact_check_outlined,
            cor: Cores.info,
            etiqueta: 'Contagem do dia',
            titulo: cad.item(c)?.rotulo ?? c,
            texto: 'Conte o que tem no ${nomeLocal(local)}. Leva poucos segundos.',
            botao: 'Contar',
            acao: () => _contar(c, local),
          ),
      // lotes que vencem primeiro saem primeiro (FEFO); vencido é separado
      for (final a in alertas.where((x) => x.tipo == TipoAlerta.vencido || x.tipo == TipoAlerta.vencendo).take(4))
        (
          chave: 'val-${a.item}-${a.lote}',
          grupo: _Grupo.contar,
          peso: a.tipo == TipoAlerta.vencido ? 2 : 4,
          icone: Icons.event_busy_outlined,
          cor: a.tipo == TipoAlerta.vencido ? Cores.perigo : Cores.alerta,
          etiqueta: a.tipo == TipoAlerta.vencido ? 'Vencido: separar' : 'Vence logo: usar primeiro',
          titulo: cad.item(a.item)?.rotulo ?? a.item,
          texto: a.explicacao,
          botao: 'Resolver',
          acao: () => context.go('/estoque/validade'),
        ),
      for (final at in atendimentos.where((a) => !a.kitBaixado && a.etapa.index < 3))
        (
          chave: at.codigo,
          grupo: _Grupo.enviar,
          peso: .5,
          icone: Icons.assignment_turned_in_outlined,
          cor: Cores.alerta,
          etiqueta: '${config.kit} sem baixa',
          titulo: '${at.codigo} · ${at.familia}',
          texto: '${config.servico} aberto em ${Formato.dataHora(at.abertura)}: o kit ainda não saiu do estoque.',
          botao: 'Baixar kit',
          acao: () => context.go('/estoque/atendimentos'),
        ),
    ]..sort((a, b) => a.peso.compareTo(b.peso));

    final visiveis = _filtro == null ? tarefas : tarefas.where((t) => t.grupo == _filtro).toList();
    int conta(_Grupo g) => tarefas.where((t) => t.grupo == g).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // atalhos do dia a dia
        Row(
          children: [
            for (final (i, a) in [
              (Icons.south_west_rounded, 'Entrada', Cores.sucesso, () => abrirEntrada(context, ref)),
              (Icons.north_east_rounded, 'Saída', cor, () => abrirSaida(context, ref)),
              (Icons.storefront_outlined, 'Balcão', Cores.alerta, () => abrirRetiradaAlmoxarife(context, ref)),
              (Icons.shopping_cart_outlined, 'Pedir', Cores.info, () => abrirPedidoDeCompra(context, ref)),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: CartaoCelular(
                  aoTocar: a.$4,
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                  child: Column(
                    children: [
                      BolhaCelular(icone: a.$1, cor: a.$3, tamanho: 40),
                      const SizedBox(height: 6),
                      Text(
                        a.$2,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        CabecaCelular(titulo: 'O que fazer agora', contagem: tarefas.where((t) => t.peso < 1).length),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final (g, rotulo) in [(null, 'Tudo'), (_Grupo.entregar, 'Entregar'), (_Grupo.enviar, 'Enviar'), (_Grupo.receber, 'Receber'), (_Grupo.contar, 'Contar')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text('$rotulo ${g == null ? tarefas.length : conta(g)}'), selected: _filtro == g, onSelected: (_) => setState(() => _filtro = g)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (visiveis.isEmpty)
          const CartaoCelular(
            child: Row(
              children: [
                BolhaCelular(icone: Icons.task_alt_rounded, cor: Cores.sucesso),
                SizedBox(width: 14),
                Expanded(child: Text('Tudo em dia: nada esperando, nada chegando e a contagem de hoje feita.')),
              ],
            ),
          ),
        for (final t in visiveis)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CartaoCelular(
              aoTocar: t.acao,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  BolhaCelular(icone: t.icone, cor: t.cor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ChipCelular(texto: t.etiqueta, cor: t.cor),
                        const SizedBox(height: 6),
                        Text(t.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(t.texto, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (t.botao != null) ...[
                    const SizedBox(width: 8),
                    t.peso < 1 ? FilledButton(onPressed: t.acao, child: Text(t.botao!)) : FilledButton.tonal(onPressed: t.acao, child: Text(t.botao!)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Contagem cega de um item: quem conta não vê o saldo.
  Future<void> _contar(String item, String local) async {
    final cad = ref.read(cadastrosProvider);
    final i = cad.item(item);
    var texto = '';
    final v = await mostrarCartaoAcao<String>(
      context,
      construir: (ctx) => ConteudoCartaoAcao(
        ilustracao: const Caixa3D(forma: FormaCaixa3D.pilha, tamanho: 72),
        titulo: 'Contagem do dia',
        texto: '${i?.rotulo ?? item}. Conte o que tem na prateleira e digite: o sistema só compara depois.',
        miolo: TextField(
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => texto = v,
          onSubmitted: (v) => Navigator.pop(ctx, v),
          decoration: InputDecoration(labelText: 'Quanto tem', suffixText: i?.unidade),
        ),
        principal: 'Confirmar contagem',
        aoPrincipal: () => Navigator.pop(ctx, texto),
        secundario: 'Agora não',
      ),
    );
    final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
    if (n == null || !mounted) return;
    final dif = ref.read(contagemDoDiaProvider.notifier).contar(item, local, n);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(dif == 0 ? 'Bateu com o sistema. Obrigado!' : 'Diferença de ${Formato.quantidade(dif)} ${i?.unidade ?? ''}: ajuste lançado e o gestor avisado.')));
  }
}
