import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/relatorios.dart';

/// Relatórios do estoque: escolhe o tipo, o período e os filtros, confere a
/// prévia na tela e só então exporta. Os números saem dos mesmos registros
/// que o painel usa.
class RelatoriosTela extends ConsumerStatefulWidget {
  const RelatoriosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Relatórios', texto: 'Tire do estoque o que precisa prestar contas: movimentações, valores, consumo por setor, críticos e serviços.'),
    PassoAjuda(alvo: 'tipo', titulo: 'O que você quer ver', texto: 'Cada relatório responde uma pergunta. Escolha um e o resto da tela se ajusta.'),
    PassoAjuda(alvo: 'filtros', titulo: 'Período e filtros', texto: 'O período vale para o que tem data. Setor e material afinam a busca quando fazem sentido.'),
    PassoAjuda(alvo: 'previa', titulo: 'Prévia antes de exportar', texto: 'O relatório aparece aqui na tela primeiro. Só depois de conferir é que você exporta.'),
  ];

  @override
  ConsumerState<RelatoriosTela> createState() => _RelatoriosTelaState();
}

class _RelatoriosTelaState extends ConsumerState<RelatoriosTela> {
  TipoRelatorio _tipo = TipoRelatorio.movimentacoes;
  Periodo? _periodo;
  String? _setor;
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final hoje = ref.watch(hojeProvider);
    final periodo = _periodo ?? Periodo.atalhos(hoje)[1];

    final relatorioBruto = montarRelatorio(
      _tipo,
      motor: ref.watch(motorProvider),
      cadastros: cad,
      alertas: ref.watch(alertasProvider),
      atendimentos: ref.watch(atendimentosProvider),
      de: periodo.inicio,
      ate: periodo.fim,
      // o filtro guarda o nome; o relatório compara pelo código
      setor: _setor == null ? null : cad.setores.where((s) => s.nome == _setor).firstOrNull?.codigo,
    );
    final q = RegrasCadastro.normalizar(_busca.trim());
    final linhasFiltradas = q.isEmpty
        ? relatorioBruto.linhas
        : [
            for (final l in relatorioBruto.linhas)
              if (RegrasCadastro.normalizar('${l.titulo} ${l.detalhe}').contains(q)) l,
          ];
    final Relatorio relatorio = (
      resumo: q.isEmpty ? relatorioBruto.resumo : '${relatorioBruto.resumo} · ${Formato.plural(linhasFiltradas.length, 'linha encontrada', 'linhas encontradas')}',
      linhas: linhasFiltradas,
      total: relatorioBruto.total,
    );

    return TelaPadrao(
      titulo: 'Relatórios',
      subtitulo: 'Confira na tela e exporte o que precisar',
      passos: RelatoriosTela.passos,
      filhos: [
        AlvoAjuda(
          id: 'tipo',
          child: Secao(
            titulo: 'O que você quer ver',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final tipo in TipoRelatorio.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Espaco.p),
                    child: OpcaoLista(titulo: tipo.rotulo, subtitulo: tipo.explicacao, marcada: tipo == _tipo, icone: _icone(tipo), onTap: () => setState(() => _tipo = tipo)),
                  ),
              ],
            ),
          ),
        ),
        AlvoAjuda(
          id: 'filtros',
          child: BarraFiltros(
            dica: 'Buscar no relatório',
            aoBuscar: (v) => setState(() => _busca = v),
            periodo: periodo,
            hoje: hoje,
            aoMudarPeriodo: (p) => setState(() => _periodo = p),
            grupos: [
              GrupoFiltro('Setor', [for (final s in cad.setores) s.nome]),
            ],
            selecionados: {
              'Setor': _setor == null ? <String>{} : {_setor!},
            },
            aoMudarSelecionados: (m) => setState(() => _setor = m['Setor']?.firstOrNull),
          ),
        ),
        AlvoAjuda(
          id: 'previa',
          child: Secao(
            titulo: 'Prévia · ${_tipo.rotulo}',
            subtitulo: relatorio.resumo,
            acao: FilledButton.icon(onPressed: relatorio.linhas.isEmpty ? null : () => _exportar(relatorio), icon: const Icon(Icons.ios_share_rounded, size: 18), label: const Text('Exportar')),
            child: relatorio.linhas.isEmpty
                ? const EstadoVazio(titulo: 'Nada no período', texto: 'Mude o período ou o filtro para ver outros registros.', icone: Icons.summarize_outlined)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, l) in relatorio.linhas.take(40).indexed) ...[
                        if (i > 0) const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: Espaco.p + 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l.titulo, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                                    Text(l.detalhe, style: t.bodySmall),
                                  ],
                                ),
                              ),
                              const SizedBox(width: Espaco.m),
                              Text(l.valor, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ],
                      if (relatorio.linhas.length > 40)
                        Padding(
                          padding: const EdgeInsets.only(top: Espaco.p),
                          child: Text('e mais ${relatorio.linhas.length - 40} linhas na exportação.', style: t.bodySmall),
                        ),
                      const Divider(height: Espaco.gg),
                      Row(
                        children: [
                          Expanded(child: Text('Total', style: t.titleMedium)),
                          Text(relatorio.total, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  IconData _icone(TipoRelatorio tipo) => switch (tipo) {
    TipoRelatorio.movimentacoes => Icons.swap_vert_rounded,
    TipoRelatorio.valores => Icons.savings_outlined,
    TipoRelatorio.consumoSetor => Icons.groups_outlined,
    TipoRelatorio.criticos => Icons.priority_high_rounded,
    TipoRelatorio.historico => Icons.history_rounded,
    TipoRelatorio.servicos => Icons.assignment_turned_in_outlined,
  };

  void _exportar(Relatorio r) => mostrarPreviaExportacaoModal(
    context,
    titulo: _tipo.rotulo,
    subtitulo: r.resumo,
    colunas: const ['Item', 'Detalhe', 'Valor'],
    linhas: [
      for (final l in r.linhas) [l.titulo, l.detalhe, l.valor],
    ],
  );
}
