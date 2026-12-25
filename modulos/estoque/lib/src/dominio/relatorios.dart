import 'package:cadastros/cadastros.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'motor.dart';
import 'movimento.dart';
import 'servicos.dart';

/// Os relatórios que o administrador consegue tirar do estoque.
enum TipoRelatorio {
  movimentacoes('Entradas e saídas', 'Tudo que entrou e saiu no período, com responsável e local.'),
  valores('Valores do estoque', 'Quanto vale o que está guardado, por categoria.'),
  consumoSetor('Consumo por setor', 'Quanto cada setor retirou no período, em valor.'),
  criticos('Materiais críticos', 'O que está sem saldo ou abaixo do mínimo, com onde está guardado.'),
  historico('Histórico de movimentações', 'A lista completa, na ordem em que aconteceu.'),
  servicos('Serviços e baixas', 'Os serviços que saíram e se a baixa dos materiais foi registrada.');

  const TipoRelatorio(this.rotulo, this.explicacao);
  final String rotulo;
  final String explicacao;
}

/// Uma linha do relatório, já pronta para a prévia e para a exportação.
typedef LinhaRelatorio = ({String titulo, String detalhe, String valor});

/// O relatório montado: o que mostrar e os totais do período.
typedef Relatorio = ({List<LinhaRelatorio> linhas, String total, String resumo});

/// Monta o relatório pedido com os registros do período. Regra pura: a tela
/// só desenha o que vem daqui, e a exportação usa as mesmas linhas.
Relatorio montarRelatorio(
  TipoRelatorio tipo, {
  required MotorEstoque motor,
  required Cadastros cadastros,
  required List<AlertaEstoque> alertas,
  required List<Atendimento> atendimentos,
  required DateTime de,
  required DateTime ate,
  String? setor,
  String? item,
}) {
  bool noPeriodo(DateTime q) => !q.isBefore(DateTime(de.year, de.month, de.day)) && q.isBefore(DateTime(ate.year, ate.month, ate.day + 1));
  final movimentos = [
    for (final m in motor.movimentos)
      if (noPeriodo(m.quando) && (setor == null || m.setor == setor) && (item == null || m.item == item)) m,
  ];
  String nome(String codigo) => cadastros.item(codigo)?.rotulo ?? codigo;
  String dinheiro(double v) => Formato.moeda(v);

  switch (tipo) {
    case TipoRelatorio.movimentacoes:
      final entradas = movimentos.where((m) => m.tipo == TipoMovimento.entrada).fold(0.0, (s, m) => s + m.quantidade * motor.custoMedio(m.item));
      final saidas = movimentos.where((m) => m.tipo.consome).fold(0.0, (s, m) => s + m.quantidade * motor.custoMedio(m.item));
      return (
        linhas: [
          for (final m in movimentos)
            (
              titulo: nome(m.item),
              detalhe: '${m.tipo.rotulo} · ${cadastros.local(m.destino ?? m.origem ?? '')?.nome ?? m.destino ?? m.origem ?? ''}',
              valor: dinheiro(m.quantidade * motor.custoMedio(m.item)),
            ),
        ],
        total: dinheiro(entradas - saidas),
        resumo: '${Formato.inteiro(movimentos.length)} movimentos: ${dinheiro(entradas)} de entrada e ${dinheiro(saidas)} de saída.',
      );

    case TipoRelatorio.valores:
      final porCategoria = <String, double>{};
      for (final i in cadastros.itens) {
        final v = motor.valorItem(i.codigo);
        if (v > 0) porCategoria[i.categoria.nome] = (porCategoria[i.categoria.nome] ?? 0) + v;
      }
      final ordenado = porCategoria.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return (
        linhas: [for (final e in ordenado) (titulo: e.key, detalhe: 'pelo custo médio', valor: dinheiro(e.value))],
        total: dinheiro(motor.valorTotal),
        resumo: 'O estoque vale ${dinheiro(motor.valorTotal)} em ${ordenado.length} categorias.',
      );

    case TipoRelatorio.consumoSetor:
      final porSetor = <String, double>{};
      for (final m in movimentos.where((m) => m.tipo == TipoMovimento.saida || m.tipo == TipoMovimento.consumoServico)) {
        final s = m.setor ?? 'sem setor';
        porSetor[s] = (porSetor[s] ?? 0) + m.quantidade * motor.custoMedio(m.item);
      }
      final ordenado = porSetor.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final total = ordenado.fold(0.0, (s, e) => s + e.value);
      return (
        linhas: [for (final e in ordenado) (titulo: cadastros.setor(e.key)?.nome ?? e.key, detalhe: 'retirou no período', valor: dinheiro(e.value))],
        total: dinheiro(total),
        resumo: ordenado.isEmpty ? 'Nenhuma saída no período.' : 'Quem mais consumiu foi ${cadastros.setor(ordenado.first.key)?.nome ?? ordenado.first.key}.',
      );

    case TipoRelatorio.criticos:
      final criticos = [
        for (final a in alertas)
          if (a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo) a,
      ];
      return (
        linhas: [
          for (final a in criticos)
            (
              titulo: nome(a.item),
              detalhe: [for (final e in motor.saldoPorLocal(a.item).entries) cadastros.local(e.key)?.nome ?? e.key].join(', '),
              valor: '${Formato.quantidade(motor.disponivelItem(a.item, hoje: ate))} de ${Formato.quantidade(cadastros.item(a.item)?.minimo ?? 0)}',
            ),
        ],
        total: '${criticos.length}',
        resumo: criticos.isEmpty ? 'Nada abaixo do mínimo.' : '${criticos.length} materiais pedem reposição.',
      );

    case TipoRelatorio.historico:
      return (
        linhas: [
          for (final m in movimentos.reversed)
            (
              titulo: nome(m.item),
              detalhe: '${m.tipo.rotulo} · ${m.quando.day.toString().padLeft(2, '0')}/${m.quando.month.toString().padLeft(2, '0')} · ${m.quem}',
              valor: Formato.quantidade(m.quantidade),
            ),
        ],
        total: '${movimentos.length}',
        resumo: '${movimentos.length} movimentos no período.',
      );

    case TipoRelatorio.servicos:
      final noIntervalo = [
        for (final a in atendimentos)
          if (noPeriodo(a.abertura)) a,
      ];
      final semBaixa = noIntervalo.where((a) => !a.kitBaixado).length;
      return (
        linhas: [
          for (final a in noIntervalo)
            (
              titulo: '${a.kit} · ${a.familia}',
              detalhe: '${a.abertura.day.toString().padLeft(2, '0')}/${a.abertura.month.toString().padLeft(2, '0')} · ${a.etapa.rotulo}',
              valor: a.kitBaixado ? 'baixa feita' : 'baixa pendente',
            ),
        ],
        total: '${noIntervalo.length}',
        resumo: semBaixa == 0 ? 'Todos os serviços do período tiveram a baixa registrada.' : '$semBaixa de ${noIntervalo.length} serviços estão sem a baixa dos materiais.',
      );
  }
}
