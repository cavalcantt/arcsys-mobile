import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import '../dominio/servicos.dart';
import '../widgets/apoio.dart';
import '../widgets/cartao_servico.dart';

/// Atendimentos: cada serviço com o kit do plano. Baixar o kit tira tudo do
/// estoque de uma vez e grava o custo do serviço.
class AtendimentosTela extends ConsumerStatefulWidget {
  const AtendimentosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Atendimentos', texto: 'Cada serviço usa o kit do plano contratado. Ao baixar o kit, todos os itens saem do estoque juntos e o custo do serviço fica gravado.'),
    PassoAjuda(
      alvo: 'filtros',
      titulo: 'Em andamento primeiro',
      texto: 'A etiqueta "Sem baixa" pulsa nos serviços que ainda não tiraram o material do estoque: até a baixa, o saldo do sistema fica maior que o real.',
    ),
    PassoAjuda(
      alvo: 'lista',
      titulo: 'Trilha e baixa do kit',
      texto: 'A linha de pontos mostra todas as etapas de uma vez: aberto, kit separado, em execução e concluído. "Baixar kit inteiro" mostra todos os itens juntos e de qual lote cada um sai, e tira tudo do estoque num toque só. Se faltar algo, nada é baixado e o sistema diz o que falta.',
    ),
  ];

  @override
  ConsumerState<AtendimentosTela> createState() => _AtendimentosTelaState();
}

class _AtendimentosTelaState extends ConsumerState<AtendimentosTela> {
  String _busca = '';
  int _rapido = 0;

  @override
  Widget build(BuildContext context) {
    final todos = ref.watch(atendimentosProvider);
    final kits = ref.watch(kitsProvider);
    final config = ref.watch(configuracaoProvider);
    final motor = ref.watch(motorProvider);
    final cad = ref.watch(cadastrosProvider);
    final verValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final localBase = cad.local(config.localPadrao)?.codigo ?? cad.locaisAtivos.firstOrNull?.codigo ?? config.localPadrao;
    final celular = MediaQuery.sizeOf(context).width < Quebra.celular;
    final q = RegrasCadastro.normalizar(_busca.trim());
    KitServico? kit(String c) => kits.where((k) => k.codigo == c).firstOrNull;

    final lista = [
      for (final a in todos)
        if ((q.isEmpty || RegrasCadastro.normalizar('${a.codigo} ${a.familia} ${kit(a.kit)?.nome}').contains(q)) &&
            switch (_rapido) {
              1 => !a.kitBaixado,
              2 => a.etapa != EtapaAtendimento.concluido,
              3 => a.etapa == EtapaAtendimento.concluido,
              _ => true,
            })
          a,
    ];
    final mes = todos.where((a) => a.kitBaixado && DateTime.now().difference(a.abertura).inDays < 30).toList();
    final custoMedio = mes.isEmpty ? 0.0 : mes.fold(0.0, (s, a) => s + a.custoBaixado!) / mes.length;
    final receita = mes.fold(0.0, (s, a) => s + (kit(a.kit)?.precoVenda ?? 0));
    final custo = mes.fold(0.0, (s, a) => s + a.custoBaixado!);

    if (!config.usaServicos) {
      return TelaPadrao(
        titulo: config.servicos,
        passos: AtendimentosTela.passos,
        filhos: const [EstadoVazio(titulo: 'Baixa por serviço desligada', texto: 'Ligue em Configurações do estoque se a organização consome kits por serviço.', icone: Icons.toggle_off_outlined)],
      );
    }
    return TelaPadrao(
      titulo: config.servicos,
      subtitulo: 'Baixa do ${config.kit.toLowerCase()} de cada ${config.servico.toLowerCase()} e o custo de material',
      passos: AtendimentosTela.passos,
      filhos: [
        Grade(
          maxColunas: 3,
          larguraMinima: 220,
          filhos: [
            CartaoIndicador(rotulo: 'Serviços em 30 dias', valor: Formato.inteiro(mes.length), icone: Icons.assignment_outlined, detalhe: 'Com o kit baixado'),
            if (verValores) ...[
              CartaoIndicador(rotulo: 'Custo médio de material', valor: Formato.moeda(custoMedio, casas: 0), icone: Icons.calculate_outlined, detalhe: 'Por serviço, pelo custo médio'),
              CartaoIndicador(
                rotulo: 'Material sobre o valor',
                valor: receita == 0 ? '-' : Formato.porcento(custo / receita),
                icone: Icons.pie_chart_outline_rounded,
                detalhe: 'Quanto do preço dos planos vai em material',
              ),
            ],
          ],
        ),
        AlvoAjuda(
          id: 'filtros',
          child: BarraFiltros(
            dica: 'Buscar atendimento, solicitante ou plano',
            aoBuscar: (v) => setState(() => _busca = v),
            rapidos: [
              FiltroRapido('Todos', contagem: todos.length),
              FiltroRapido('Sem baixa', contagem: todos.where((a) => !a.kitBaixado).length),
              FiltroRapido('Em andamento', contagem: todos.where((a) => a.etapa != EtapaAtendimento.concluido).length),
              const FiltroRapido('Concluídos'),
            ],
            rapidoAtual: _rapido,
            aoMudarRapido: (v) => setState(() => _rapido = v),
          ),
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<Atendimento>(
            itens: lista,
            porPagina: 20,
            vazio: const EstadoVazio(titulo: 'Nenhum atendimento', texto: 'Mude a busca ou o filtro.'),
            // celular: cartão de rastreio; computador: o cartão de sempre
            cartao: (a) => celular ? CartaoServico(atendimento: a, kit: kit(a.kit)) : _CartaoAtendimento(atendimento: a, kit: kit(a.kit), motor: motor, localBase: localBase, verValores: verValores),
          ),
        ),
      ],
    );
  }
}

class _CartaoAtendimento extends ConsumerWidget {
  const _CartaoAtendimento({required this.atendimento, required this.kit, required this.motor, required this.localBase, required this.verValores});
  final Atendimento atendimento;
  final KitServico? kit;
  final MotorEstoque motor;
  final String localBase;
  final bool verValores;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = atendimento;
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    SituacaoEtapa st(int i) => i < a.etapa.index
        ? SituacaoEtapa.concluida
        : i == a.etapa.index
        ? (a.etapa == EtapaAtendimento.concluido ? SituacaoEtapa.concluida : SituacaoEtapa.atual)
        : SituacaoEtapa.pendente;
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
                    Text('${a.codigo} · ${a.familia}', style: t.titleMedium),
                    Text('${kit?.nome ?? a.kit} · ${nomeLocal(cad, a.sala)} · aberto ${Formato.dataHora(a.abertura)}${a.responsavel == null ? '' : ' · ${a.responsavel}'}', style: t.bodySmall),
                  ],
                ),
              ),
              if (!a.kitBaixado)
                const EtiquetaAlerta('Sem baixa', cor: Cores.alerta, explicacao: 'O material ainda não saiu do estoque no sistema.')
              else if (verValores)
                Etiqueta('Material ${Formato.moeda(a.custoBaixado!, casas: 0)}', cor: Cores.inclusao)
              else
                const Etiqueta('Kit baixado', cor: Cores.sucesso),
            ],
          ),
          const SizedBox(height: Espaco.m),
          TrilhaEtapas(
            etapas: [for (final e in EtapaAtendimento.values) EtapaTrilha(titulo: e.rotulo, situacao: st(e.index))],
          ),
          if (a.etapa != EtapaAtendimento.concluido) ...[
            const SizedBox(height: Espaco.m),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                if (a.kitBaixado)
                  OutlinedButton(onPressed: () => ref.read(atendimentosProvider.notifier).avancar(a.codigo), child: const Text('Avançar etapa'))
                else if (kit != null)
                  FilledButton.icon(onPressed: () => _confirmarBaixa(context, ref, a, kit!), icon: const Icon(Icons.assignment_turned_in_outlined, size: 18), label: const Text('Baixar kit')),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _confirmarBaixa(BuildContext context, WidgetRef ref, Atendimento a, KitServico kit) {
    final motor = ref.read(motorProvider);
    final cad = ref.read(cadastrosProvider);
    final hoje = DateTime.now();
    final faltas = kit.faltas(motor, local: localBase, hoje: hoje);
    mostrarModal<void>(
      context,
      titulo: 'Baixar o kit de ${a.codigo}',
      subtitulo: '${kit.nome} · ${a.familia} · sai de ${nomeLocal(cad, localBase)}',
      conteudo: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (faltas.isNotEmpty) ...[
              Aviso(
                titulo: 'Falta material para este kit',
                texto: [for (final f in faltas) '${cad.item(f.item)?.rotulo}: faltam ${Formato.quantidade(f.quantidade)}'].join('\n'),
                cor: Cores.perigo,
                icone: Icons.block_rounded,
              ),
              const SizedBox(height: Espaco.m),
              const DicaSistema(texto: 'Nada será baixado até o item chegar. Peça a compra urgente em Compras ou transfira de outro local.'),
            ] else
              const DicaSistema(texto: 'Confira os itens. Cada um sai do lote que vence primeiro; itens por série saem pelo mais antigo.'),
            const SizedBox(height: Espaco.g),
            for (final l in kit.linhas)
              Padding(
                padding: const EdgeInsets.only(bottom: Espaco.p),
                child: Row(
                  children: [
                    Expanded(child: Text(cad.item(l.item)?.rotulo ?? l.item, style: t.bodyMedium)),
                    Text(_lotes(motor, l, hoje), style: t.bodySmall),
                    const SizedBox(width: Espaco.m),
                    SizedBox(
                      width: 50,
                      child: Text(
                        Formato.quantidade(l.quantidade),
                        textAlign: TextAlign.right,
                        style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (verValores)
                      SizedBox(
                        width: 96,
                        child: Text(Formato.moeda(l.quantidade * motor.custoMedio(l.item)), textAlign: TextAlign.right, style: t.bodySmall),
                      ),
                  ],
                ),
              ),
            if (verValores) ...[
              const Divider(),
              Row(
                children: [
                  Expanded(child: Text('Custo de material do serviço', style: t.titleMedium)),
                  Text(Formato.moeda(kit.custo(motor)), style: t.titleMedium),
                ],
              ),
              Text('Valor do plano ${Formato.moeda(kit.precoVenda, casas: 0)} · material é ${Formato.porcento(1 - kit.margem(motor))} do valor', style: t.bodySmall),
            ],
          ],
        );
      },
      acoes: (ctx) => [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: faltas.isNotEmpty
              ? null
              : () {
                  ref.read(atendimentosProvider.notifier).baixarKit(a.codigo);
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kit de ${a.codigo} baixado: ${kit.linhas.length} itens saíram do estoque.')));
                },
          child: const Text('Confirmar baixa'),
        ),
      ],
    );
  }

  String _lotes(MotorEstoque m, LinhaKit l, DateTime hoje) {
    try {
      final r = m.escolherLotes(l.item, localBase, l.quantidade, hoje: hoje);
      return r.map((x) => x.lote).whereType<String>().join(', ');
    } on SaldoInsuficiente {
      return 'sem saldo';
    }
  }
}
