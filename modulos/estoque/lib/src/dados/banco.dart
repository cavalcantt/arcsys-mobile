// Os mapas do banco chegam como dynamic: a conversão é feita campo a campo aqui.
// ignore_for_file: argument_type_not_assignable
// Liga o estoque ao banco da plataforma (Supabase), igual à web (src/nucleo/banco.ts).
import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../dominio/requisicao.dart';
import '../dominio/servicos.dart';
import 'banco_estoque_carga.dart';
import 'banco_sessao.dart';
import 'providers.dart';
import 'requisicoes.dart';

export 'banco_sessao.dart' show SessaoBanco, dominioLoginPadrao, normalizarLoginBanco, parsearPerfisBanco;

const _url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://umakcltrliodajataicb.supabase.co');
const _chave = String.fromEnvironment('SUPABASE_CHAVE', defaultValue: 'sb_publishable_N9Q7UhOvFV4inDvnV9mfhw_Fdu7N8pq');

/// Chame no main(), antes do runApp.
Future<void> iniciarSupabase() async {
  await Supabase.initialize(url: _url, publishableKey: _chave);
  await limparSessaoTemporariaSePreciso(_sb);
}

SupabaseClient get _sb => Supabase.instance.client;
typedef Linha = Map<String, dynamic>;

/// Situação da ligação com o banco (a tela de entrada e a casca olham isto).
final bancoAtivoProvider = NotifierProvider<BancoAtivoNotifier, bool>(BancoAtivoNotifier.new);

class BancoAtivoNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void definir(bool v) => state = v;
}

final bancoEstoqueProvider = Provider<BancoEstoque>(BancoEstoque.new);

int? _n(String? v) => v == null ? null : int.tryParse(v);
String? _dia(DateTime? d) => d == null ? null : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class BancoEstoque {
  BancoEstoque(this.ref);
  final Ref ref;

  int? grupo;
  final _localPorSigla = <String, int>{};
  final _siglaPorLocal = <int, String>{};
  final _catPorPrefixo = <String, int>{};
  final _nomePorFuncionario = <int, String>{};
  final _codigosReais = <String, int>{};
  final _codigosContagensReais = <String, int>{};
  Future<void> _fila = Future.value();
  int _pendentes = 0;
  RealtimeChannel? _canal;
  Timer? _espera;
  Future<void>? _recarregando;
  bool _recarregarNovamente = false;

  bool get ativo => ref.read(bancoAtivoProvider);

  // ───────────── Login ─────────────

  /// Entra com usuário interno (ex.: joao.silva -> @cardassi.com) ou e-mail completo e senha.
  Future<SessaoBanco> entrar(String login, String senha, {bool manterConectado = true}) async {
    final email = normalizarLoginBanco(login);
    try {
      await _sb.auth.signInWithPassword(email: email, password: senha);
    } on AuthException catch (e) {
      throw StateError(e.message == 'Invalid login credentials' ? 'Usuário ou senha incorretos.' : e.message);
    }
    await salvarPreferenciaLogin(manter: manterConectado, login: login);
    return carregarSessao();
  }

  Future<void> definirNovaSenha(String novaSenha) async {
    if (novaSenha.length < 6) throw StateError('A senha precisa ter pelo menos 6 caracteres.');
    await _sb.auth.updateUser(UserAttributes(password: novaSenha));
    await _sb.schema('nucleo').rpc('concluir_primeiro_acesso');
  }

  Future<SessaoBanco?> retomar() async => _sb.auth.currentSession == null ? null : carregarSessao();

  Future<void> sair() async {
    await _canal?.unsubscribe();
    _canal = null;
    await _sb.auth.signOut();
    ref.read(bancoAtivoProvider.notifier).definir(false);
    ref.read(movimentosBancoProvider.notifier).limpar();
    ref..invalidate(cadastrosProvider)..invalidate(kitsProvider)..invalidate(enderecosProvider);
    ref..invalidate(atendimentosProvider)..invalidate(requisicoesEstoqueProvider)..invalidate(configuracaoProvider)..invalidate(inventariosProvider);
  }

  Future<SessaoBanco> carregarSessao() async {
    final s = await carregarSessaoNoBanco(_sb);
    grupo = s.grupo;
    if (s.segundoFator != null) return s;
    ref.read(bancoAtivoProvider.notifier).definir(true);
    await recarregar();
    _ouvir();
    return s;
  }

  // ───────────── Fila de gravação ─────────────

  void _enfileirar(Future<void> Function() tarefa) {
    if (!ativo) return;
    _pendentes++;
    _fila = _fila.then((_) => tarefa()).catchError((Object e) {
      final msg = e is PostgrestException ? e.message : (e is StateError ? e.message : '$e');
      ref.read(notificacoesProvider.notifier).avisar(tipo: TipoNotificacao.informacao, titulo: 'O banco recusou a operação', texto: msg, paraModulo: 'almoxarifado');
    }).whenComplete(() {
      _pendentes--;
      if (_pendentes == 0) unawaited(recarregar().catchError((_) {}));
    });
  }

  Future<dynamic> _rpc(String funcao, Map<String, dynamic> args) => _sb.schema('estoque').rpc(funcao, params: args);

  int? _local(String? sigla) {
    if (sigla == null) return null;
    final c = _localPorSigla[sigla];
    if (c == null) throw StateError('O local $sigla não está no banco.');
    return c;
  }

  String? _sigla(Object? cod) => cod == null ? null : (_siglaPorLocal[cod as int] ?? '$cod');
  String _quem(Object? cod) => cod == null ? 'Sistema' : (_nomePorFuncionario[cod as int] ?? 'Funcionário $cod');
  int _req(String codigo) => _codigosReais[codigo] ?? int.parse(codigo.replaceAll(RegExp(r'\D'), ''));
  int _contagemCod(String codigo) => _codigosContagensReais[codigo] ?? int.parse(codigo.replaceAll(RegExp(r'\D'), ''));
  List<Map<String, dynamic>> _itens(List<ItemRequisicao> itens) => [for (final i in itens) {'cod_item': int.parse(i.item), 'quantidade': i.quantidade}];
  Map<String, double>? _porItem(Map<String, double>? q) => q == null ? null : {for (final e in q.entries) '${int.parse(e.key)}': e.value};

  // ───────────── Placas (etiquetas QR e NFC) ─────────────

  final etiquetasLidas = <({String codigo, String acao, String local, String? endereco, String? nome, String? categoria, String? familia, String? item, String? nomeDoFiltro, bool ativa, DateTime criadaEm, int leituras, DateTime? ultimaLeitura, String? ultimoLeitor})>[];
  void Function()? aoAtualizarEtiquetas;

  Future<void> salvarEtiqueta({required String codigo, required String acao, required String local, String? endereco, String? nome, String? categoria, String? familia, String? item, bool ativa = true}) async {
    if (!ativo) return;
    _enfileirar(
      () => _sb.schema('nucleo').rpc('salvar_etiqueta', params: {
        'p_dados': {
          'codigo': codigo,
          'acao': acao,
          'modulo': acao.split('.').first == 'estoque' ? 'almoxarifado' : acao.split('.').first,
          'cod_local': _local(local),
          'endereco': endereco,
          'descricao': nome,
          'cod_categoria': categoria == null ? null : _catPorPrefixo[categoria],
          'cod_familia': _n(familia),
          'cod_item': _n(item),
          'ativo': ativa,
        },
      }),
    );
  }

  void excluirEtiqueta(String codigo) {
    if (!ativo) return;
    _enfileirar(() => _sb.schema('nucleo').rpc('excluir_etiqueta', params: {'p_codigo': codigo}));
  }

  Future<({String acao, String local, String? endereco, String? categoria, String? familia, String? item, String? nomeDoFiltro})> abrirEtiqueta(String codigo, {String meio = 'qr'}) async {
    try {
      final r = (await _sb.schema('nucleo').rpc('abrir_etiqueta_pelo_codigo', params: {'p_codigo': codigo, 'p_meio': meio})) as Linha;
      String? texto(String chave) => r[chave] == null ? null : '${r[chave]}';
      return (acao: r['acao'] as String, local: texto('local_sigla') ?? texto('cod_local')!, endereco: texto('endereco'), categoria: texto('categoria_prefixo'), familia: texto('cod_familia'), item: texto('cod_item'), nomeDoFiltro: texto('nome_filtro'));
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
  }

  // ───────────── Carga do banco ─────────────

  Future<List<Linha>> _tudo(String schema, String tabela, {String colunas = '*', String? ordem}) async {
    final r = <Linha>[];
    for (var de = 0; ; de += 1000) {
      final q = _sb.schema(schema).from(tabela).select(colunas);
      final pagina = await (ordem == null ? q.range(de, de + 999) : q.order(ordem).range(de, de + 999));
      r.addAll(pagina.cast<Linha>());
      if (pagina.length < 1000) return r;
    }
  }

  Future<void> recarregar() {
    if (!ativo) return Future.value();
    if (_recarregando != null) {
      _recarregarNovamente = true;
      return _recarregando!;
    }
    _recarregando = _carregar().whenComplete(() {
      _recarregando = null;
      if (_recarregarNovamente) {
        _recarregarNovamente = false;
        unawaited(recarregar());
      }
    });
    return _recarregando!;
  }

  Future<void> _carregar() async {
    final l = await Future.wait([
      _tudo('cadastros', 'categorias'),
      _tudo('cadastros', 'unidades'),
      _tudo('cadastros', 'itens', ordem: 'cod_item'),
      _tudo('estoque', 'locais', ordem: 'cod_local'),
      _tudo('nucleo', 'setores'),
      _tudo('cadastros', 'fornecedores'),
      _tudo('cadastros', 'fornecedores_categorias'),
      _tudo('nucleo', 'filiais', ordem: 'cod_filial'),
      _tudo('nucleo', 'empresas', ordem: 'cod_empresa'),
      _tudo('nucleo', 'funcionarios', colunas: 'cod_funcionario, cod_grupo_empresa, cod_empresa, cod_setor, cod_cargo, nome, ativo', ordem: 'nome'),
      _tudo('nucleo', 'cargos'),
      _tudo('estoque', 'parametros'),
      _tudo('estoque', 'motivos', ordem: 'ordem'),
      _tudo('estoque', 'kits'),
      _tudo('estoque', 'kits_itens'),
      _tudo('estoque', 'enderecos'),
      _tudo('estoque', 'atendimentos', ordem: 'cod_atendimento'),
      _tudo('estoque', 'movimentos_visiveis', ordem: 'cod_movimento'),
      _tudo('estoque', 'requisicoes', ordem: 'cod_requisicao'),
      _tudo('estoque', 'requisicoes_itens'),
      _tudo('estoque', 'requisicoes_lotes', ordem: 'cod_requisicao_lote'),
      _tudo('estoque', 'requisicoes_historico', ordem: 'cod_requisicao_historico'),
      _tudo('nucleo', 'etiquetas', ordem: 'cod_etiqueta'),
      _tudo('nucleo', 'etiquetas_uso'),
      _tudo('estoque', 'contagens', ordem: 'cod_contagem'),
      _tudo('estoque', 'contagens_itens'),
    ]);
    final [cats, unis, itens, locais, setores, forn, fornCats, filiais, empresas, funcs, cargos, params, motivos, kits, kitsItens, ends, atends, movs, reqs, reqItens, reqLotes, reqHist, etiquetas, etiquetasUso, contagens, contagensItens] = l;

    _localPorSigla..clear()..addAll({for (final x in locais) x['sigla'] as String: x['cod_local'] as int});
    _siglaPorLocal..clear()..addAll({for (final x in locais) x['cod_local'] as int: x['sigla'] as String});
    _catPorPrefixo..clear()..addAll({for (final c in cats) c['prefixo'] as String: c['cod_categoria'] as int});
    _nomePorFuncionario..clear()..addAll({for (final x in funcs) x['cod_funcionario'] as int: x['nome'] as String});
    final prefixo = {for (final c in cats) c['cod_categoria'] as int: c['prefixo'] as String};
    final nomeCat = {for (final c in cats) c['cod_categoria'] as int: c['descricao'] as String};
    final descItem = {for (final i in itens) i['cod_item'] as int: i['descricao'] as String};
    final filialNome = {for (final f in filiais) f['cod_filial'] as int: '${f['descricao']}'};

    ref.read(cadastrosProvider.notifier).substituir(mapearCadastrosBanco(cats: cats, unis: unis, itens: itens, locais: locais, setores: setores, forn: forn, fornCats: fornCats, filialNome: filialNome));
    ref.read(empresasGrupoProvider.notifier).substituir(mapearGrupoEmpresasBanco(filiais: filiais, empresas: empresas, funcs: funcs, cargos: cargos, grupo: grupo));

    if (params.isNotEmpty) {
      final p = params.first;
      List<String> motivosDe(String t) => [for (final m in motivos.where((m) => m['tipo'] == t)) m['descricao'] as String];
      ref.read(configuracaoProvider.notifier).substituir(
        ref.read(configuracaoProvider).copyWith(
          usaServicos: p['usa_servicos'],
          servico: p['nome_servico'],
          servicos: p['nome_servicos'],
          kit: p['nome_kit'],
          kits: p['nome_kits'],
          localPadrao: _sigla(p['cod_local_padrao']) ?? 'ALM',
          diasAlertaValidade: p['dias_alerta_validade'],
          diasSemGiro: p['dias_sem_giro'],
          contagemCega: p['contagem_cega'],
          conferirAposSaida: p['conferir_apos_saida'],
          motivosSaida: motivosDe('saida'),
          motivosAjuste: motivosDe('ajuste'),
          motivosDescarte: motivosDe('descarte'),
          diasRepeticao: p['dias_retirada_repetida'],
          motivosRepeticao: motivosDe('retiradaRepetida'),
          motivosDivergencia: motivosDe('divergencia'),
          itensContagemDia: p['itens_contagem_dia'],
          itensCriticos: [for (final i in itens.where((i) => i['critico'] == true)) '${i['cod_item']}'],
        ),
      );
    }
    ref.read(kitsProvider.notifier).substituir([
      for (final k in kits)
        KitServico(codigo: '${k['cod_kit']}', nome: k['descricao'], descricao: k['observacao'], precoVenda: decimalBanco(k['valor_venda']), linhas: [for (final x in kitsItens.where((x) => x['cod_kit'] == k['cod_kit'])) (item: '${x['cod_item']}', quantidade: decimalBanco(x['quantidade']))]),
    ]);
    ref.read(enderecosProvider.notifier).substituir([for (final e in ends) (item: '${e['cod_item']}', local: _sigla(e['cod_local'])!, endereco: e['descricao'] as String)]);
    ref.read(atendimentosProvider.notifier).substituir([
      for (final a in atends.reversed)
        Atendimento(
          codigo: '${a['cod_atendimento']}',
          familia: a['descricao'],
          kit: '${a['cod_kit']}',
          abertura: dataBanco(a['data_abertura'])!,
          sala: a['sala'] ?? '',
          etapa: porNomeBanco(EtapaAtendimento.values, a['etapa'], EtapaAtendimento.aberto),
          custoBaixado: a['valor_baixado'] == null ? null : decimalBanco(a['valor_baixado']),
          custoAvulso: decimalBanco(a['valor_avulso']),
          custoDevolvido: decimalBanco(a['valor_devolvido']),
          responsavel: a['cod_funcionario_responsavel'] == null ? null : _quem(a['cod_funcionario_responsavel']),
        ),
    ]);
    ref.read(movimentosBancoProvider.notifier).substituir(mapearMovimentosBanco(movs: movs, siglaLocal: _sigla, nomeQuem: _quem));
    ref.read(requisicoesEstoqueProvider.notifier).substituir(mapearRequisicoesBanco(reqs: reqs, reqItens: reqItens, reqLotes: reqLotes, reqHist: reqHist, siglaLocal: _sigla, nomeQuem: _quem));
    ref.read(inventariosProvider.notifier).substituir(mapearContagensBanco(contagens: contagens, itensContagens: contagensItens, siglaLocal: _sigla, nomeQuem: _quem));

    final usoPorEtiqueta = {for (final u in etiquetasUso) u['cod_etiqueta']: u};
    etiquetasLidas..clear()..addAll([
      for (final e in etiquetas)
        () {
          final uso = usoPorEtiqueta[e['cod_etiqueta']];
          final codCat = e['cod_categoria'] as int?;
          final codItem = e['cod_item'] as int?;
          final codFam = e['cod_familia'];
          return (
            codigo: '${e['codigo']}',
            acao: '${e['acao']}',
            local: _sigla(e['cod_referencia']) ?? '${e['cod_referencia']}',
            endereco: e['endereco'] as String?,
            nome: e['descricao'] as String?,
            categoria: codCat == null ? null : prefixo[codCat],
            familia: codFam == null ? null : '$codFam',
            item: codItem == null ? null : '$codItem',
            nomeDoFiltro: codItem != null ? descItem[codItem] : (codCat != null ? nomeCat[codCat] : null),
            ativa: e['ativo'] == true,
            criadaEm: dataBanco(e['data_cadastro']) ?? DateTime.now(),
            leituras: (uso?['leituras'] as num?)?.toInt() ?? 0,
            ultimaLeitura: dataBanco(uso?['ultima_leitura']),
            ultimoLeitor: uso?['ultimo_leitor'] as String?,
          );
        }(),
    ]);
    etiquetasLidas.sort((a, b) => (int.tryParse(a.codigo) ?? 0).compareTo(int.tryParse(b.codigo) ?? 0));
    aoAtualizarEtiquetas?.call();
    _codigosReais.clear();
    _codigosContagensReais.clear();
  }

  // ───────────── Tempo real ─────────────

  void _ouvir() {
    unawaited(_canal?.unsubscribe());
    void aoMudar(PostgresChangePayload _) {
      if (_pendentes > 0) return;
      _espera?.cancel();
      _espera = Timer(const Duration(milliseconds: 600), () => unawaited(recarregar()));
    }

    final filtro = PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'cod_grupo_empresa', value: grupo);
    _canal = _sb
        .channel('estoque-$grupo')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'estoque', table: 'movimentos', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'estoque', table: 'requisicoes', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'estoque', table: 'contagens', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'estoque', table: 'atendimentos', filter: filtro, callback: aoMudar)
        .subscribe();
  }

  // ───────────── Ações (chamadas pelas telas depois da regra local) ─────────────

  void entrada({required String item, required String local, required double quantidade, required double custoUnitario, String? lote, DateTime? validade, String? documento}) => _enfileirar(
    () => _rpc('registrar_entrada', {'p_cod_item': int.parse(item), 'p_cod_local': _local(local), 'p_quantidade': quantidade, 'p_valor_unitario': custoUnitario, 'p_lote': lote, 'p_data_validade': _dia(validade), 'p_documento': documento}),
  );

  void saida({required String item, required String local, required double quantidade, String? setor, String? motivo}) =>
      _enfileirar(() => _rpc('registrar_saida', {'p_cod_item': int.parse(item), 'p_cod_local': _local(local), 'p_quantidade': quantidade, 'p_motivo': motivo, 'p_cod_setor': _n(setor)}));

  void transferir({required String item, required String origem, required String destino, required double quantidade}) =>
      _enfileirar(() => _rpc('transferir', {'p_cod_item': int.parse(item), 'p_cod_local_origem': _local(origem), 'p_cod_local_destino': _local(destino), 'p_quantidade': quantidade}));

  void ajustar({required String item, required String local, required double contado, required String motivo}) =>
      _enfileirar(() => _rpc('ajustar', {'p_cod_item': int.parse(item), 'p_cod_local': _local(local), 'p_quantidade_contada': contado < 0 ? 0 : contado, 'p_motivo': motivo.trim()}));

  void descartar({required String item, required String local, required String lote, required String motivo}) =>
      _enfileirar(() => _rpc('descartar', {'p_cod_item': int.parse(item), 'p_cod_local': _local(local), 'p_lote': lote, 'p_motivo': motivo}));

  void baixarKit(String atendimento) => _enfileirar(() => _rpc('baixar_kit_servico', {'p_cod_atendimento': int.parse(atendimento)}));

  void avancarAtendimento(String atendimento, EtapaAtendimento etapa) => _enfileirar(
    () => _sb.schema('estoque').from('atendimentos').update({'etapa': etapa.name}).eq('cod_atendimento', int.parse(atendimento)),
  );

  // ───────────── Inventário (migração 0024) ─────────────

  void iniciarContagem(String codigoLocal, {required String local}) => _enfileirar(() async {
    final cod = await _rpc('iniciar_contagem', {'p_cod_local': _local(local)});
    _codigosContagensReais[codigoLocal] = cod as int;
  });

  void registrarContagem(String codigo, {required String item, required double quantidade}) => _enfileirar(
    () => _rpc('registrar_contagem', {'p_cod_contagem': _contagemCod(codigo), 'p_cod_item': int.parse(item), 'p_quantidade': quantidade}),
  );

  void concluirContagem(String codigo) => _enfileirar(() => _rpc('concluir_contagem', {'p_cod_contagem': _contagemCod(codigo)}));

  void registrarRecontagem(String codigo, {required String item, required double quantidade}) => _enfileirar(
    () => _rpc('registrar_recontagem', {'p_cod_contagem': _contagemCod(codigo), 'p_cod_item': int.parse(item), 'p_quantidade': quantidade}),
  );

  void aprovarContagem(String codigo, {required String justificativa}) => _enfileirar(
    () => _rpc('aprovar_contagem', {'p_cod_contagem': _contagemCod(codigo), 'p_justificativa': justificativa.trim()}),
  );

  void cancelarContagem(String codigo, {required String motivo}) => _enfileirar(
    () => _rpc('cancelar_contagem', {'p_cod_contagem': _contagemCod(codigo), 'p_motivo': motivo.trim()}),
  );

  // ───────────── Solicitação direta para Compras (sem corrida de BancoCompras) ─────────────

  void solicitarCompraDireto({required String item, required double quantidade, String? setor, String? motivo, bool urgente = false}) => _enfileirar(
    () => _sb.schema('compras').rpc('criar_solicitacao', params: {
      'p_itens': [{'cod_item': int.parse(item), 'quantidade': quantidade}],
      'p_cod_setor': _n(setor),
      'p_justificativa': motivo,
      'p_urgente': urgente,
      'p_origem': 'app',
    }),
  );

  // ───────────── Requisições ─────────────

  void pedirRetirada(RequisicaoEstoque r, {required String local, required String pessoa, CanalPedido canal = CanalPedido.balcao, String? motivo}) => _enfileirar(() async {
    final cod = await _rpc('pedir_retirada', {'p_cod_local': _local(local), 'p_itens': _itens(r.itens), 'p_cod_funcionario_retirada': _n(pessoa), 'p_canal': canal.name, 'p_motivo_repeticao': motivo});
    _codigosReais[r.codigo] = cod as int;
  });

  void retiradaPeloAlmoxarife(RequisicaoEstoque r, {required String local, required String empresa, String? pessoa, String? nome}) => _enfileirar(() async {
    final cod = await _rpc('retirada_contingencia', {'p_cod_local': _local(local), 'p_itens': _itens(r.itens), 'p_cod_empresa': _n(empresa), 'p_cod_funcionario_retirada': _n(pessoa), 'p_nome': nome});
    _codigosReais[r.codigo] = cod as int;
  });

  void pedirTransferencia(RequisicaoEstoque r, {required String origem, required String destino, String? observacao, String? kit}) => _enfileirar(() async {
    final cod = await _rpc('pedir_transferencia', {'p_cod_local_origem': _local(origem), 'p_cod_local_destino': _local(destino), 'p_itens': _itens(r.itens), 'p_observacao': observacao, 'p_cod_kit': _n(kit)});
    _codigosReais[r.codigo] = cod as int;
  });

  void atender(String codigo, {Map<String, double>? quantidades, String? levadoPor, String? recebidoPor}) => _enfileirar(
    () => _rpc('atender_requisicao', {'p_cod_requisicao': _req(codigo), 'p_quantidades': _porItem(quantidades), 'p_levado_por': levadoPor, 'p_cod_funcionario_recebimento': _n(recebidoPor)}),
  );

  void receber(String codigo, {Map<String, double>? recebidos, ({String motivo, String? observacao})? divergencia}) => _enfileirar(
    () => _rpc('receber_requisicao', {'p_cod_requisicao': _req(codigo), 'p_recebidos': _porItem(recebidos), 'p_motivo_divergencia': divergencia?.motivo, 'p_observacao': divergencia?.observacao}),
  );

  void aprovar(String codigo) => _enfileirar(() => _rpc('aprovar_requisicao', {'p_cod_requisicao': _req(codigo)}));
  void recusar(String codigo, String motivo) => _enfileirar(() => _rpc('recusar_requisicao', {'p_cod_requisicao': _req(codigo), 'p_motivo': motivo}));

  @visibleForTesting
  int get pendentes => _pendentes;
}
