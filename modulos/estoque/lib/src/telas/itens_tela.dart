import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../widgets/apoio.dart';
import '../widgets/cadastro_material.dart';
import '../widgets/ficha_item.dart';
import '../widgets/painel_materiais.dart';

/// Itens e saldos: cada item com o saldo de todos os locais, o mínimo, o
/// custo médio e para quantos dias dá.
class ItensSaldosTela extends ConsumerStatefulWidget {
  const ItensSaldosTela({super.key});

  static const passos = [
    PassoAjuda(
      titulo: 'Materiais e saldos',
      texto: 'Todo material do cadastro com o saldo somado de todos os locais. Toque num item para ver os lotes, onde está, o que entrou e saiu, e para editar o cadastro.',
    ),
    PassoAjuda(
      alvo: 'novo',
      titulo: 'Novo material',
      texto: 'Código (automático ou o seu), descrição, categoria, unidade, controle, mínimo e máximo, onde fica na prateleira e o saldo inicial, tudo num cadastro só.',
    ),
    PassoAjuda(
      alvo: 'filtros',
      titulo: 'Buscar e filtrar',
      texto: 'Busque pelo código ou pela descrição (atalho Ctrl K). Os filtros rápidos separam o que está abaixo do mínimo, vencendo ou sem giro.',
    ),
    PassoAjuda(
      alvo: 'lista',
      titulo: 'Cartão do item',
      texto: 'O número grande é o saldo. A barra fina mostra o saldo em relação ao máximo (só ganha cor quando há alerta). "Dá para X dias" é o saldo dividido pelo consumo médio dos últimos 30 dias. Troque para a grade para comparar colunas ou exportar.',
    ),
  ];

  @override
  ConsumerState<ItensSaldosTela> createState() => _ItensSaldosTelaState();
}

class _ItensSaldosTelaState extends ConsumerState<ItensSaldosTela> {
  String _busca = '';
  int _rapido = 0;
  bool _filtroAplicado = false;
  String _ordem = 'Maior saldo';

  static const _ordens = ['Maior saldo', 'Menor saldo', 'Acaba antes', 'Mais saídas (30 dias)', 'Mais entradas (30 dias)', 'Maior valor', 'Código', 'Descrição'];
  Map<String, Set<String>> _sel = const {};

  int _filtroDaUrl(BuildContext context) {
    String? param;
    try {
      param = GoRouterState.of(context).uri.queryParameters['filtro'];
    } catch (_) {
      param = null;
    }
    return switch (param) {
      'repor' => 1,
      'validade' => 2,
      'parados' => 3,
      _ => 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final filtroUrl = _filtroDaUrl(context);
    if (!_filtroAplicado) {
      _rapido = filtroUrl;
      _filtroAplicado = true;
    }
    // celular: busca, quatro filtros e a lista enxuta; a grade e as
    // colunas ficam no computador
    if (MediaQuery.sizeOf(context).shortestSide < Quebra.celular) return PainelMateriais(filtroInicial: filtroUrl);
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final alertas = ref.watch(alertasProvider);
    final porItem = <String, List<AlertaEstoque>>{};
    for (final a in alertas) {
      porItem.putIfAbsent(a.item, () => []).add(a);
    }
    bool tem(String item, Set<TipoAlerta> tipos) => (porItem[item] ?? const []).any((a) => tipos.contains(a.tipo));

    final cats = _sel['Categoria'] ?? const {};
    final itens = [
      for (final i in cad.itens)
        if (RegrasCadastro.corresponde(i, _busca) &&
            (cats.isEmpty || cats.contains(i.categoria.nome)) &&
            switch (_rapido) {
              1 => tem(i.codigo, {TipoAlerta.abaixoMinimo, TipoAlerta.semSaldo}),
              2 => tem(i.codigo, {TipoAlerta.vencendo, TipoAlerta.vencido}),
              3 => tem(i.codigo, {TipoAlerta.parado, TipoAlerta.acimaMaximo}),
              _ => true,
            })
          i,
    ];
    final desde = hoje.subtract(const Duration(days: 30));
    final saiu = <String, double>{};
    final entrou = <String, double>{};
    for (final m in motor.movimentos) {
      if (m.quando.isBefore(desde)) continue;
      if (m.tipo.consome) saiu[m.item] = (saiu[m.item] ?? 0) + m.quantidade;
      if (m.tipo == TipoMovimento.entrada) entrou[m.item] = (entrou[m.item] ?? 0) + m.quantidade;
    }
    int porNumero(double Function(ItemCadastro) f, ItemCadastro a, ItemCadastro b) => f(b).compareTo(f(a));
    itens.sort(
      (a, b) => switch (_ordem) {
        'Menor saldo' => motor.disponivelItem(a.codigo, hoje: hoje).compareTo(motor.disponivelItem(b.codigo, hoje: hoje)),
        'Acaba antes' => (motor.coberturaDias(a.codigo, hoje: hoje) ?? 1e9).compareTo(motor.coberturaDias(b.codigo, hoje: hoje) ?? 1e9),
        'Mais saídas (30 dias)' => porNumero((i) => saiu[i.codigo] ?? 0, a, b),
        'Mais entradas (30 dias)' => porNumero((i) => entrou[i.codigo] ?? 0, a, b),
        'Maior valor' => porNumero((i) => motor.valorItem(i.codigo), a, b),
        'Código' => a.numero.compareTo(b.numero),
        'Descrição' => a.descricao.compareTo(b.descricao),
        _ => porNumero((i) => motor.disponivelItem(i.codigo, hoje: hoje), a, b),
      },
    );

    return TelaPadrao(
      titulo: 'Materiais e saldos',
      subtitulo: [
        Formato.plural(cad.itens.length, 'item', 'itens'),
        '${Formato.moeda(motor.valorTotal, casas: 0)} em estoque',
        if (motor.valorVencido(hoje: hoje) > 0.009) '${Formato.moeda(motor.valorVencido(hoje: hoje), casas: 0)} em lote vencido',
      ].join(' · '),
      passos: ItensSaldosTela.passos,
      filhos: [
        AlvoAjuda(
          id: 'lista',
          child: VisaoDados<ItemCadastro>(
            filtros: (seletor) => AlvoAjuda(
              id: 'filtros',
              child: BarraFiltros(
                dica: 'Buscar por código ou descrição',
                aoBuscar: (v) => setState(() => _busca = v),
                rapidos: [
                  FiltroRapido('Todos', contagem: cad.itens.length),
                  FiltroRapido('Repor', contagem: cad.itens.where((i) => tem(i.codigo, {TipoAlerta.abaixoMinimo, TipoAlerta.semSaldo})).length),
                  FiltroRapido('Validade', contagem: cad.itens.where((i) => tem(i.codigo, {TipoAlerta.vencendo, TipoAlerta.vencido})).length),
                  FiltroRapido('Parados', contagem: cad.itens.where((i) => tem(i.codigo, {TipoAlerta.parado, TipoAlerta.acimaMaximo})).length),
                ],
                rapidoAtual: _rapido,
                aoMudarRapido: (v) => setState(() => _rapido = v),
                grupos: [
                  GrupoFiltro('Categoria', [for (final c in cad.categorias) c.nome]),
                ],
                selecionados: _sel,
                aoMudarSelecionados: (v) => setState(() => _sel = v),
                opcoesOrdenacao: _ordens,
                ordenacaoAtual: _ordem,
                aoMudarOrdenacao: (v) => setState(() => _ordem = v),
                direita: seletor,
              ),
            ),
            acoes: [
              AlvoAjuda(
                id: 'novo',
                child: FilledButton.icon(onPressed: () => abrirCadastroMaterial(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Novo material')),
              ),
            ],
            titulo: 'Itens',
            itens: itens,
            chaveItem: (i) => i.codigo,
            rotuloContagem: 'itens',
            aoTocarItem: (i) => abrirFichaItem(context, ref, i.codigo),
            colunas: [
              ColunaGrade(chave: 'codigo', titulo: 'Código', texto: (i) => i.codigo, largura: 100),
              ColunaGrade(chave: 'descricao', titulo: 'Descrição', texto: (i) => i.descricao, largura: 300),
              ColunaGrade(chave: 'categoria', titulo: 'Categoria', texto: (i) => i.categoria.nome, largura: 180, agrupavel: true),
              ColunaGrade(chave: 'unidade', titulo: 'Un.', texto: (i) => i.unidade, largura: 60),
              ColunaGrade(
                chave: 'saldo',
                titulo: 'Disponível',
                texto: (_) => '',
                numero: (i) => motor.disponivelItem(i.codigo, hoje: hoje),
                largura: 100,
              ),
              ColunaGrade(
                chave: 'vencido',
                titulo: 'Vencido',
                texto: (_) => '',
                numero: (i) => motor.vencidoItem(i.codigo, hoje: hoje),
                largura: 90,
                agregacaoPadrao: TipoAgregacao.soma,
              ),
              ColunaGrade(chave: 'minimo', titulo: 'Mínimo', texto: (_) => '', numero: (i) => i.minimo, largura: 90, agregacaoPadrao: TipoAgregacao.nenhuma),
              ColunaGrade(
                chave: 'custo',
                titulo: 'Custo médio',
                texto: (_) => '',
                numero: (i) => motor.custoMedio(i.codigo),
                formatarNumero: (v) => Formato.moeda(v),
                largura: 120,
                agregacaoPadrao: TipoAgregacao.media,
              ),
              ColunaGrade(chave: 'valor', titulo: 'Valor', texto: (_) => '', numero: (i) => motor.valorItem(i.codigo), formatarNumero: (v) => Formato.moeda(v, casas: 0), largura: 120),
              ColunaGrade(
                chave: 'cobertura',
                titulo: 'Dá para (dias)',
                texto: (_) => '',
                numero: (i) => motor.coberturaDias(i.codigo, hoje: hoje)?.floorToDouble(),
                largura: 120,
                agregacaoPadrao: TipoAgregacao.nenhuma,
              ),
            ],
            construtorCartoes: (context, lista) => ListaCartoes<ItemCadastro>(
              itens: lista,
              porPagina: 12,
              vazio: const EstadoVazio(titulo: 'Nenhum item', texto: 'Mude a busca ou os filtros.'),
              cartao: (i) => _CartaoMaterial(item: i, motor: motor, hoje: hoje, alertas: porItem[i.codigo] ?? const [], cad: cad, saiu: saiu[i.codigo] ?? 0),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cartão do material: limpo, branco, elevação suave. A cor só aparece
/// quando há alerta.
class _CartaoMaterial extends ConsumerWidget {
  const _CartaoMaterial({required this.item, required this.motor, required this.hoje, required this.alertas, required this.cad, required this.saiu});
  final ItemCadastro item;
  final MotorEstoque motor;
  final DateTime hoje;
  final List<AlertaEstoque> alertas;
  final Cadastros cad;
  final double saiu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    // o número grande é o que dá para usar; o vencido vem logo abaixo, do
    // mesmo jeito que no celular
    final saldo = motor.disponivelItem(item.codigo, hoje: hoje);
    final vencido = motor.vencidoItem(item.codigo, hoje: hoje);
    final principal = alertas.isEmpty ? null : alertas.first;
    final porLocal = motor.saldoPorLocal(item.codigo);
    final maximo = item.maximo > 0 ? item.maximo : (item.minimo * 2).clamp(1, double.infinity).toDouble();
    final corBarra = principal == null ? Cores.textoSuave : corAlerta(principal.tipo);
    return Superficie(
      padding: const EdgeInsets.all(Espaco.g),
      onTap: () => abrirFichaItem(context, ref, item.codigo),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ImagemCategoria(item.categoria, tamanho: 52),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.descricao, style: t.titleMedium),
                    const SizedBox(height: 2),
                    // só onde está e o código: o resto abre no detalhe
                    Text(
                      ['Nº ${item.codigo}', if (porLocal.isNotEmpty) nomeLocal(cad, porLocal.keys.first), if (porLocal.length > 1) '+${porLocal.length - 1}', if (!item.ativo) 'inativo'].join(' · '),
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Espaco.m),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (principal != null) ...[EtiquetaAlerta(principal.tipo.rotulo, cor: corAlerta(principal.tipo), explicacao: principal.explicacao), const SizedBox(height: Espaco.p)],
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: Formato.quantidade(saldo),
                          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: ' ${item.unidade}', style: t.bodySmall),
                      ],
                    ),
                  ),
                  Text('mín. ${Formato.quantidade(item.minimo)}', style: t.bodySmall?.copyWith(color: Cores.textoFraco)),
                  if (vencido > 0.009)
                    Text(
                      '+${Formato.quantidade(vencido)} vencido',
                      style: t.bodySmall?.copyWith(color: Cores.perigo, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Espaco.m),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: (saldo / maximo).clamp(0, 1), minHeight: 4, backgroundColor: Cores.fundo, color: corBarra.withValues(alpha: .7)),
          ),
        ],
      ),
    );
  }
}
