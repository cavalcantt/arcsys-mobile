// Mapeamento dos dados brutos do Supabase para os modelos do Estoque e Cadastros.
// ignore_for_file: argument_type_not_assignable
import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';

import '../dominio/inventario.dart';
import '../dominio/movimento.dart';
import '../dominio/requisicao.dart';

typedef LinhaBanco = Map<String, dynamic>;

T porNomeBanco<T extends Enum>(List<T> valores, Object? nome, T padrao) => valores.firstWhere((v) => v.name == nome, orElse: () => padrao);
double decimalBanco(Object? v) => v == null ? 0 : (v is num ? v.toDouble() : double.parse('$v'));
DateTime? dataBanco(Object? v) => v == null ? null : DateTime.parse('$v').toLocal();

SituacaoContagem situacaoContagemBanco(Object? v) => switch ('$v') {
  'aguardando_conferencia' || 'aguardandoConferencia' => SituacaoContagem.aguardandoConferencia,
  'em_recontagem' || 'emRecontagem' => SituacaoContagem.emRecontagem,
  'aprovada' => SituacaoContagem.aprovada,
  'cancelada' => SituacaoContagem.cancelada,
  _ => SituacaoContagem.emAndamento,
};

List<ContagemInventario> mapearContagensBanco({
  required List<LinhaBanco> contagens,
  required List<LinhaBanco> itensContagens,
  required String? Function(Object?) siglaLocal,
  required String Function(Object?) nomeQuem,
}) {
  final porContagem = <int, List<LinhaBanco>>{};
  for (final x in itensContagens) {
    final cod = x['cod_contagem'] as int?;
    if (cod != null) porContagem.putIfAbsent(cod, () => []).add(x);
  }
  return [
    for (final c in contagens.reversed)
      () {
        final cod = c['cod_contagem'] as int;
        final linhas = porContagem[cod] ?? const <LinhaBanco>[];
        final itens = <String>[for (final x in linhas) '${x['cod_item']}'];
        final contados = <String, double>{
          for (final x in linhas)
            if (x['quantidade_contada'] != null) '${x['cod_item']}': decimalBanco(x['quantidade_contada']),
        };
        final recontados = <String, double>{
          for (final x in linhas)
            if (x['quantidade_recontada'] != null) '${x['cod_item']}': decimalBanco(x['quantidade_recontada']),
        };
        final saldos = <String, double>{
          for (final x in linhas)
            if (x['saldo_sistema'] != null) '${x['cod_item']}': decimalBanco(x['saldo_sistema']),
        };
        return ContagemInventario(
          codigo: 'INV-${cod.toString().padLeft(3, '0')}',
          local: siglaLocal(c['cod_local']) ?? '${c['cod_local']}',
          inicio: dataBanco(c['data_inicio']) ?? DateTime.now(),
          itens: itens,
          contados: contados,
          recontados: recontados,
          saldosSistema: saldos,
          situacao: situacaoContagemBanco(c['situacao']),
          responsavel: c['cod_funcionario_inicio'] == null ? null : nomeQuem(c['cod_funcionario_inicio']),
          aprovadoPor: c['cod_funcionario_aprovacao'] == null ? null : nomeQuem(c['cod_funcionario_aprovacao']),
        );
      }(),
  ];
}

Cadastros mapearCadastrosBanco({
  required List<LinhaBanco> cats,
  required List<LinhaBanco> unis,
  required List<LinhaBanco> itens,
  required List<LinhaBanco> locais,
  required List<LinhaBanco> setores,
  required List<LinhaBanco> forn,
  required List<LinhaBanco> fornCats,
  required Map<int, String> filialNome,
}) {
  final prefixo = {for (final c in cats) c['cod_categoria'] as int: c['prefixo'] as String};
  final categoriaPorCod = {
    for (final c in cats)
      c['cod_categoria'] as int: CategoriaItem(
        codigo: '${c['cod_categoria']}',
        prefixo: c['prefixo'] as String,
        nome: c['descricao'] as String,
        icone: Icons.category_outlined,
        descricao: c['observacao'] as String?,
        ativo: c['ativo'] as bool,
        patrimonial: c['patrimonial'] as bool,
      ),
  };
  const semCategoria = CategoriaItem(prefixo: '?', nome: 'Sem categoria', icone: Icons.category_outlined);
  final siglaUn = {for (final u in unis) u['cod_unidade'] as int: u['sigla'] as String};
  return Cadastros(
    categorias: [...categoriaPorCod.values],
    unidades: [for (final u in unis) UnidadeMedida(sigla: u['sigla'], nome: u['descricao'], fracionada: u['fracionada'], ativo: u['ativo'])],
    itens: [
      for (final i in itens)
        ItemCadastro(
          codigo: '${i['cod_item']}',
          descricao: i['descricao'],
          categoria: categoriaPorCod[i['cod_categoria']] ?? semCategoria,
          unidade: siglaUn[i['cod_unidade']] ?? '',
          controle: porNomeBanco(ControleItem.values, i['controle'], ControleItem.quantidade),
          custoReferencia: decimalBanco(i['valor_referencia']),
          minimo: decimalBanco(i['estoque_minimo']),
          maximo: decimalBanco(i['estoque_maximo']),
          codigoBarras: i['codigo_barras'],
          observacao: i['observacao'],
          referencia: i['referencia'],
          ativo: i['ativo'],
          familia: i['cod_familia'] == null ? null : '${i['cod_familia']}',
        ),
    ],
    fornecedores: [
      for (final f in forn)
        Fornecedor(
          codigo: '${f['cod_fornecedor']}',
          razaoSocial: f['razao_social'],
          nomeFantasia: f['descricao'],
          cnpj: f['cnpj'],
          cidade: f['cidade'] ?? '',
          categorias: {for (final x in fornCats.where((x) => x['cod_fornecedor'] == f['cod_fornecedor'])) ?prefixo[x['cod_categoria']]},
          prazoEntregaDias: f['prazo_entrega_dias'],
          pontualidade: 1,
          contato: f['contato'],
          telefone: f['whatsapp'],
          email: f['email'],
        ),
    ],
    locais: [
      for (final x in locais.where((x) => x['tipo'] != 'transito'))
        LocalEstoque(
          codigo: x['sigla'],
          nome: x['descricao'],
          tipo: porNomeBanco(TipoLocal.values, x['tipo'], TipoLocal.almoxarifado),
          corredores: [...(x['corredores'] as List? ?? const []).cast<String>()],
          niveis: x['niveis'],
          ativo: x['ativo'],
          categorias: {for (final c in (x['categorias'] as List? ?? const [])) ?prefixo[c]},
          filial: filialNome[x['cod_filial']],
        ),
    ],
    setores: [for (final s in setores) Setor(codigo: '${s['cod_setor']}', nome: s['descricao'], ativo: s['ativo'])],
  );
}

GrupoEmpresas mapearGrupoEmpresasBanco({
  required List<LinhaBanco> filiais,
  required List<LinhaBanco> empresas,
  required List<LinhaBanco> funcs,
  required List<LinhaBanco> cargos,
  required int? grupo,
}) {
  final filialNome = {for (final f in filiais) f['cod_filial'] as int: '${f['descricao']}'};
  final cargoNome = {for (final c in cargos) c['cod_cargo'] as int: '${c['descricao']}'};
  final pontos = [...filiais]..sort((a, b) => (b['central'] == true ? 1 : 0) - (a['central'] == true ? 1 : 0));
  return GrupoEmpresas(
    pontosApoio: [
      for (final f in pontos)
        if (f['ativo'] != false) '${f['descricao']}',
    ],
    empresas: [
      for (final e in empresas)
        EmpresaGrupo(
          codigo: '${e['cod_empresa']}',
          nome: '${e['descricao']}',
          razaoSocial: e['razao_social'] as String?,
          cnpj: '${e['cnpj'] ?? ''}',
          ramo: porNomeBanco(RamoEmpresa.values, e['ramo'], RamoEmpresa.outro),
          endereco: e['endereco'] as String?,
          pontoApoio: (pontos.where((f) => f['cod_empresa'] == e['cod_empresa']).firstOrNull?['descricao'] as String?) ?? filialNome[e['cod_filial']] ?? '',
          ativo: e['ativo'] != false,
        ),
    ],
    pessoas: [
      for (final f in funcs.where((f) => f['cod_grupo_empresa'] == grupo))
        PessoaGrupo(
          codigo: '${f['cod_funcionario']}',
          nome: '${f['nome']}',
          empresa: f['cod_empresa'] == null ? '' : '${f['cod_empresa']}',
          setor: f['cod_setor'] == null ? null : '${f['cod_setor']}',
          funcao: cargoNome[f['cod_cargo']],
          ativo: f['ativo'] != false,
        ),
    ],
  );
}

List<RequisicaoEstoque> mapearRequisicoesBanco({
  required List<LinhaBanco> reqs,
  required List<LinhaBanco> reqItens,
  required List<LinhaBanco> reqLotes,
  required List<LinhaBanco> reqHist,
  required String? Function(Object?) siglaLocal,
  required String Function(Object?) nomeQuem,
}) => [
  for (final r in reqs.reversed)
    () {
      final cod = r['cod_requisicao'] as int;
      final its = reqItens.where((x) => x['cod_requisicao'] == cod).toList();
      return RequisicaoEstoque(
        codigo: 'RQ-${cod.toString().padLeft(4, '0')}',
        tipo: porNomeBanco(TipoRequisicao.values, r['tipo'], TipoRequisicao.retirada),
        origem: siglaLocal(r['cod_local_origem'])!,
        destino: siglaLocal(r['cod_local_destino']),
        itens: [for (final x in its) (item: '${x['cod_item']}', quantidade: decimalBanco(x['quantidade_pedida']))],
        solicitante: nomeQuem(r['cod_funcionario_retirada'] ?? r['cod_funcionario_solicitante']),
        pessoa: r['cod_funcionario_retirada'] == null ? null : '${r['cod_funcionario_retirada']}',
        empresa: r['cod_empresa'] == null ? null : '${r['cod_empresa']}',
        setor: r['cod_setor'] == null ? null : '${r['cod_setor']}',
        criadaEm: dataBanco(r['data_requisicao'])!,
        canal: porNomeBanco(CanalPedido.values, r['canal'], CanalPedido.portal),
        motivo: r['motivo_repeticao'],
        observacao: r['observacao'],
        situacao: porNomeBanco(SituacaoRequisicao.values, r['situacao'], SituacaoRequisicao.aberta),
        atendidos: {for (final x in its.where((x) => x['quantidade_atendida'] != null)) '${x['cod_item']}': decimalBanco(x['quantidade_atendida'])},
        enviados: [
          for (final x in reqLotes.where((x) => x['cod_requisicao'] == cod))
            (item: '${x['cod_item']}', lote: x['lote'] as String?, validade: dataBanco(x['data_validade']), quantidade: decimalBanco(x['quantidade'])),
        ],
        recebidos: {for (final x in its.where((x) => x['quantidade_recebida'] != null)) '${x['cod_item']}': decimalBanco(x['quantidade_recebida'])},
        etapas: [
          for (final x in reqHist.where((x) => x['cod_requisicao'] == cod))
            (rotulo: x['descricao'] as String, quem: nomeQuem(x['cod_funcionario']), quando: dataBanco(x['data_historico'])!, texto: x['observacao'] as String?),
        ],
        divergencia: r['motivo_divergencia'] == null ? null : (motivo: r['motivo_divergencia'] as String, observacao: r['observacao_divergencia'] as String?),
        recebidoPor: r['cod_funcionario_recebimento'] == null ? null : nomeQuem(r['cod_funcionario_recebimento']),
        kit: r['cod_kit'] == null ? null : '${r['cod_kit']}',
      );
    }(),
];

List<Movimento> mapearMovimentosBanco({
  required List<LinhaBanco> movs,
  required String? Function(Object?) siglaLocal,
  required String Function(Object?) nomeQuem,
}) => [
  for (final m in movs)
    Movimento(
      id: '${m['cod_movimento']}',
      tipo: porNomeBanco(TipoMovimento.values, m['tipo'], TipoMovimento.ajuste),
      item: '${m['cod_item']}',
      quantidade: decimalBanco(m['quantidade']),
      quando: dataBanco(m['data_movimento'])!,
      quem: nomeQuem(m['cod_funcionario']),
      origem: siglaLocal(m['cod_local_origem']),
      destino: siglaLocal(m['cod_local_destino']),
      lote: m['lote'],
      validade: dataBanco(m['data_validade']),
      custoUnitario: m['valor_unitario'] == null ? null : decimalBanco(m['valor_unitario']),
      documento: m['documento'],
      motivo: m['motivo'],
      setor: m['cod_setor'] == null ? null : '${m['cod_setor']}',
      empresa: m['cod_empresa'] == null ? null : '${m['cod_empresa']}',
    ),
];
