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
import '../dominio/perfil.dart';
import '../dominio/requisicao.dart';
import 'ficha_item.dart';
import 'fila_estoquista_filtros.dart';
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

typedef _Tarefa = ({
  String chave,
  GrupoFila grupo,
  double peso,
  IconData icone,
  Color cor,
  String etiqueta,
  String titulo,
  String texto,
  String? localNome,
  String? itemCodigo,
  String? detalheExtra,
  String? botao,
  VoidCallback? acao,
});

/// A fila do estoquista no celular: tudo o que ele precisa fazer agora, do
/// mais urgente para o menos. Cada cartão tem largura total e abre uma modal
/// confortável ao tocar para ver os detalhes e executar a operação.
class FilaEstoquista extends ConsumerStatefulWidget {
  const FilaEstoquista({super.key});

  @override
  ConsumerState<FilaEstoquista> createState() => _FilaEstoquistaState();
}

class _FilaEstoquistaState extends ConsumerState<FilaEstoquista> {
  GrupoFila? _filtro;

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
    final usuario = ref.watch(usuarioProvider);
    final perms = ref.watch(permissoesSistemaProvider);
    final executaDireto = podeExecutarEstoqueDireto(usuario?.cargo);
    final podeAjustar = podeFazer(usuario, PermissaoSistema.ajustarEstoque, perms);
    final cor = Theme.of(context).colorScheme.primary;
    final local = config.localPadrao;
    String nomeLocal(String? c) => cad.local(c ?? '')?.nome ?? c ?? '';

    final tarefas = <_Tarefa>[
      if (executaDireto)
        for (final r in requisicoes)
          if (r.situacao == SituacaoRequisicao.aberta && r.tipo == TipoRequisicao.retirada)
            (
              chave: r.codigo,
              grupo: GrupoFila.entregar,
              peso: 0,
              icone: Icons.back_hand_outlined,
              cor: Cores.perigo,
              etiqueta: r.canal == CanalPedido.balcao ? 'Esperando no balcão' : 'Para entregar',
              titulo: '${r.solicitante} · ${r.codigo}',
              texto: resumoItens(cad, r.itens) + (r.motivo == null ? '' : ' · pegou de novo: ${r.motivo}'),
              localNome: nomeLocal(r.origem),
              itemCodigo: r.itens.length == 1 ? r.itens.first.item : null,
              detalheExtra: r.canal == CanalPedido.balcao ? 'Solicitante aguardando no balcão.' : 'Requisição aberta para retirada.',
              botao: 'Entregar',
              acao: () => abrirBaixaRequisicao(context, ref, r),
            )
          else if (r.situacao == SituacaoRequisicao.aberta)
            (
              chave: r.codigo,
              grupo: GrupoFila.enviar,
              peso: 1,
              icone: Icons.local_shipping_outlined,
              cor: cor,
              etiqueta: r.kit == null ? 'Separar e enviar' : 'Kit ${r.kit}',
              titulo: '${nomeLocal(r.destino)} pediu · ${r.codigo}',
              texto: resumoItens(cad, r.itens),
              localNome: '${nomeLocal(r.origem)} → ${nomeLocal(r.destino)}',
              itemCodigo: r.itens.length == 1 ? r.itens.first.item : null,
              detalheExtra: r.motivo,
              botao: 'Separar e enviar',
              acao: () => abrirBaixaRequisicao(context, ref, r),
            )
          else if (r.situacao == SituacaoRequisicao.emCaminho)
            (
              chave: r.codigo,
              grupo: GrupoFila.receber,
              peso: 1,
              icone: Icons.move_to_inbox_outlined,
              cor: Cores.inclusao,
              etiqueta: 'Chegando',
              titulo: '${nomeLocal(r.origem)} → ${nomeLocal(r.destino)} · ${r.codigo}',
              texto: '${resumoItens(cad, r.itens)} · conte sem ver o enviado',
              localNome: nomeLocal(r.destino),
              itemCodigo: r.itens.length == 1 ? r.itens.first.item : null,
              detalheExtra: 'Conferência cega na chegada: conte o físico antes de confirmar.',
              botao: 'Receber',
              acao: () => abrirRecebimentoRequisicao(context, ref, r),
            )
          else if (r.situacao == SituacaoRequisicao.aguardandoAprovacao)
            (
              chave: r.codigo,
              grupo: GrupoFila.gestor,
              peso: 6,
              icone: Icons.hourglass_top_rounded,
              cor: Cores.textoSuave,
              etiqueta: 'Esperando o gestor',
              titulo: '${r.solicitante} · ${r.codigo}',
              texto: '${resumoItens(cad, r.itens)} · item crítico: o gestor aprova antes',
              localNome: nomeLocal(r.origem),
              itemCodigo: r.itens.length == 1 ? r.itens.first.item : null,
              detalheExtra: 'Aguardando liberação de quem aprova requisições.',
              botao: null,
              acao: null,
            ),
      // contagem rotativa do dia: apenas para quem tem permissão de ajustar estoque
      if (podeAjustar)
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
              grupo: GrupoFila.contar,
              peso: 3,
              icone: Icons.fact_check_outlined,
              cor: Cores.info,
              etiqueta: 'Contagem do dia',
              titulo: cad.item(c)?.rotulo ?? c,
              texto: 'Conte o que tem no ${nomeLocal(local)}. Leva poucos segundos.',
              localNome: nomeLocal(local),
              itemCodigo: c,
              detalheExtra: 'Contagem cega: informe exatamente a quantidade encontrada na prateleira.',
              botao: 'Contar agora',
              acao: () => _contar(c, local),
            ),
      // lotes que vencem primeiro saem primeiro (FEFO); vencido é separado
      for (final a in alertas.where((x) => x.tipo == TipoAlerta.vencido || x.tipo == TipoAlerta.vencendo).take(4))
        (
          chave: 'val-${a.item}-${a.lote}',
          grupo: GrupoFila.contar,
          peso: a.tipo == TipoAlerta.vencido ? 2 : 4,
          icone: Icons.event_busy_outlined,
          cor: a.tipo == TipoAlerta.vencido ? Cores.perigo : Cores.alerta,
          etiqueta: a.tipo == TipoAlerta.vencido ? 'Vencido: separar' : 'Vence logo: usar primeiro',
          titulo: cad.item(a.item)?.rotulo ?? a.item,
          texto: a.explicacao,
          localNome: a.local == null ? null : nomeLocal(a.local),
          itemCodigo: a.item,
          detalheExtra: a.lote == null ? null : 'Lote ${a.lote}',
          botao: 'Ver validade e lotes',
          acao: () => context.go('/estoque/validade'),
        ),
      for (final at in atendimentos.where((a) => !a.kitBaixado && a.etapa.index < 3))
        (
          chave: at.codigo,
          grupo: GrupoFila.enviar,
          peso: .5,
          icone: Icons.assignment_turned_in_outlined,
          cor: Cores.alerta,
          etiqueta: '${config.kit} sem baixa',
          titulo: '${at.codigo} · ${at.familia}',
          texto: '${config.servico} aberto em ${Formato.dataHora(at.abertura)}: o kit ainda não saiu do estoque.',
          localNome: null,
          itemCodigo: null,
          detalheExtra: '${config.servico} em aberto aguardando baixa do ${config.kit.toLowerCase()}.',
          botao: 'Baixar kit',
          acao: () => context.go('/estoque/atendimentos'),
        ),
    ]..sort((a, b) => a.peso.compareTo(b.peso));

    final visiveis = _filtro == null ? tarefas : tarefas.where((t) => t.grupo == _filtro).toList();
    int conta(GrupoFila g) => tarefas.where((t) => t.grupo == g).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // atalhos do dia a dia (almoxarife vê entrada/saída/balcão; operacional vê balcão/QR/materiais/pedir)
        Row(
          children: [
            for (final (i, a) in (executaDireto
                    ? [
                        (Icons.south_west_rounded, 'Entrada', Cores.sucesso, () => abrirEntrada(context, ref)),
                        (Icons.north_east_rounded, 'Saída', cor, () => abrirSaida(context, ref)),
                        (Icons.storefront_outlined, 'Balcão', Cores.alerta, () => abrirRetiradaAlmoxarife(context, ref)),
                        (Icons.shopping_cart_outlined, 'Pedir', Cores.info, () => abrirPedidoDeCompra(context, ref)),
                      ]
                    : [
                        (Icons.qr_code_scanner_rounded, 'Placa', cor, () => context.go('/estoque/leitor')),
                        (Icons.tablet_android_rounded, 'Retirar', Cores.alerta, () => context.go('/estoque/balcao')),
                        (Icons.inventory_2_outlined, 'Saldos', Cores.sucesso, () => context.go('/estoque/itens')),
                        (Icons.shopping_cart_outlined, 'Pedir', Cores.info, () => abrirPedidoDeCompra(context, ref)),
                      ])
                .indexed) ...[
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
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  const Flexible(
                    child: Text('O que fazer agora', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  if (tarefas.where((t) => t.peso < 1).isNotEmpty) ...[
                    const SizedBox(width: 8),
                    ChipCelular(texto: '${tarefas.where((t) => t.peso < 1).length}', cor: Cores.perigo),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: () => abrirModalFiltrosFila(
                context,
                atual: _filtro,
                total: tarefas.length,
                contar: conta,
                aoEscolher: (g) => setState(() => _filtro = g),
              ),
              icon: const Icon(Icons.tune_rounded, size: 17),
              label: Text(_filtro == null ? 'Filtrar' : 'Filtrado'),
            ),
          ],
        ),
        if (_filtro != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Flexible(child: ChipCelular(texto: 'Filtro: ${_filtro!.curto}', cor: cor)),
              const SizedBox(width: 6),
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => setState(() => _filtro = null),
                child: const Text('Limpar'),
              ),
            ],
          ),
        ],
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
              aoTocar: () => _abrirModalTarefa(t, cad),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      BolhaCelular(icone: t.icone, cor: t.cor, tamanho: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ChipCelular(texto: t.etiqueta, cor: t.cor),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 20, color: Cores.textoFraco),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(t.titulo, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.25)),
                  const SizedBox(height: 4),
                  Text(t.texto, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35)),
                  if (t.botao != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Toque para ${t.botao!.toLowerCase()}',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.cor),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Abre os detalhes da tarefa em modal confortável e executa a ação escolhida.
  Future<void> _abrirModalTarefa(_Tarefa t, Cadastros cad) async {
    final item = t.itemCodigo == null ? null : cad.item(t.itemCodigo!);
    final escolha = await mostrarCartaoAcao<String>(
      context,
      construir: (ctx) {
        final tt = Theme.of(ctx).textTheme;
        return ConteudoCartaoAcao(
          ilustracao: BolhaCelular(icone: t.icone, cor: t.cor, tamanho: 60),
          titulo: t.titulo,
          texto: t.texto,
          miolo: Container(
            padding: const EdgeInsets.all(Espaco.m),
            decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChipCelular(texto: t.etiqueta, cor: t.cor),
                if (t.localNome != null && t.localNome!.isNotEmpty) ...[
                  const SizedBox(height: Espaco.p),
                  Text('Local: ${t.localNome}', style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: Cores.texto)),
                ],
                if (item != null) ...[
                  const SizedBox(height: Espaco.xs),
                  Text('Nº ${item.codigo} · ${item.categoria.nome}', style: tt.bodySmall),
                ],
                if (t.detalheExtra != null && t.detalheExtra!.isNotEmpty) ...[
                  const SizedBox(height: Espaco.p),
                  Text(t.detalheExtra!, style: tt.bodySmall),
                ],
              ],
            ),
          ),
          principal: t.botao ?? 'Fechar',
          aoPrincipal: () => Navigator.pop(ctx, t.acao != null ? 'acao' : 'fechar'),
          secundario: t.itemCodigo != null ? 'Ver material' : (t.botao != null ? 'Agora não' : null),
          aoSecundario: t.itemCodigo != null ? () => Navigator.pop(ctx, 'material') : null,
        );
      },
    );
    if (!mounted) return;
    if (escolha == 'acao') {
      t.acao?.call();
    } else if (escolha == 'material' && t.itemCodigo != null) {
      await abrirFichaItem(context, ref, t.itemCodigo!);
    }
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
    try {
      final dif = ref.read(contagemDoDiaProvider.notifier).contar(item, local, n);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(dif == 0 ? 'Bateu com o sistema. Obrigado!' : 'Diferença de ${Formato.quantidade(dif)} ${i?.unidade ?? ''}: ajuste lançado e o gestor avisado.')));
    } catch (e) {
      final msg = e is StateError ? e.message : e is ArgumentError ? '${e.message}' : '$e';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }
}
