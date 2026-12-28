// Os mapas do banco chegam como dynamic: a conversão é feita campo a campo aqui.
// ignore_for_file: argument_type_not_assignable
// Liga o estoque ao banco da plataforma (Supabase), igual à web (arcsys_portal_web/src/nucleo/banco.ts).
//
// Depois do login, lê o banco e preenche os mesmos providers que as telas já
// usam. Cada ação confere as regras na hora e, em seguida, vai para a função do
// banco numa fila; quando a fila esvazia, recarrega. Se o banco recusar, a
// mensagem dele aparece e a tela volta ao que está gravado. Sem login, o app
// segue com a demonstração.
import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../dominio/movimento.dart';
import '../dominio/requisicao.dart';
import '../dominio/servicos.dart';
import 'banco_sessao.dart';
import 'providers.dart';
import 'requisicoes.dart';

export 'banco_sessao.dart' show SessaoBanco, parsearPerfisBanco;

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

T _porNome<T extends Enum>(List<T> valores, Object? nome, T padrao) => valores.firstWhere((v) => v.name == nome, orElse: () => padrao);
double _d(Object? v) => v == null ? 0 : (v is num ? v.toDouble() : double.parse('$v'));
int? _n(String? v) => v == null ? null : int.tryParse(v);
DateTime? _data(Object? v) => v == null ? null : DateTime.parse('$v').toLocal();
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
  Future<void> _fila = Future.value();
  int _pendentes = 0;
  RealtimeChannel? _canal;
  Timer? _espera;

  bool get ativo => ref.read(bancoAtivoProvider);

  // ───────────── Login ─────────────

  /// Entra com usuário interno (ex.: joao.silva) ou e-mail completo e senha.
  Future<SessaoBanco> entrar(String login, String senha, {bool manterConectado = true}) async {
    final limpo = login.trim().toLowerCase();
    final email = limpo.contains('@') ? limpo : '$limpo@cardassi.arcsys';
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
    ref..invalidate(atendimentosProvider)..invalidate(requisicoesEstoqueProvider)..invalidate(configuracaoProvider);
  }

  Future<SessaoBanco> carregarSessao() async {
    final s = await carregarSessaoNoBanco(_sb);
    grupo = s.grupo;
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
      final msg = e is PostgrestException ? e.message : '$e';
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
  List<Map<String, dynamic>> _itens(List<ItemRequisicao> itens) => [for (final i in itens) {'cod_item': int.parse(i.item), 'quantidade': i.quantidade}];
  Map<String, double>? _porItem(Map<String, double>? q) => q == null ? null : {for (final e in q.entries) '${int.parse(e.key)}': e.value};

  // ───────────── Placas (etiquetas QR e NFC) ─────────────

  /// Lista bruta de placas lidas do banco (`nucleo.etiquetas` + uso),
  /// para que `identificacao` sincronize sem dependência circular.
  final etiquetasLidas = <({String codigo, String acao, String local, String? endereco, String? nome, String? categoria, String? familia, String? item, String? nomeDoFiltro, bool ativa, DateTime criadaEm, int leituras, DateTime? ultimaLeitura, String? ultimoLeitor})>[];
  void Function()? aoAtualizarEtiquetas;

  Future<void> salvarEtiqueta({
    required String codigo,
    required String acao,
    required String local,
    String? endereco,
    String? nome,
    String? categoria,
    String? familia,
    String? item,
    bool ativa = true,
  }) async {
    if (!ativo) return;
    final codLocal = _local(local);
    final codCat = categoria == null ? null : _catPorPrefixo[categoria];
    _enfileirar(
      () => _sb.schema('nucleo').rpc('salvar_etiqueta', params: {
        'p_dados': {
          'codigo': codigo,
          'acao': acao,
          'modulo': acao.split('.').first == 'estoque' ? 'almoxarifado' : acao.split('.').first,
          'cod_local': codLocal,
          'endereco': endereco,
          'descricao': nome,
          'cod_categoria': codCat,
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

  /// Lê a placa no banco: registra a leitura e devolve o que ela abre, com o
  /// filtro (categoria, família ou item). O banco já manda a sigla do local,
  /// o prefixo da categoria e o nome do filtro.
  Future<({String acao, String local, String? endereco, String? categoria, String? familia, String? item, String? nomeDoFiltro})> abrirEtiqueta(String codigo, {String meio = 'qr'}) async {
    try {
      final r = (await _sb.schema('nucleo').rpc('abrir_etiqueta_pelo_codigo', params: {'p_codigo': codigo, 'p_meio': meio})) as Linha;
      String? texto(String chave) => r[chave] == null ? null : '${r[chave]}';
      return (
        acao: r['acao'] as String,
        local: texto('local_sigla') ?? texto('cod_local')!,
        endereco: texto('endereco'),
        categoria: texto('categoria_prefixo'),
        familia: texto('cod_familia'),
        item: texto('cod_item'),
        nomeDoFiltro: texto('nome_filtro'),
      );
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

  Future<void>? _recarregando;
  Future<void> recarregar() {
    if (!ativo) return Future.value();
    return _recarregando ??= _carregar().whenComplete(() => _recarregando = null);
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
    ]);
    final [cats, unis, itens, locais, setores, forn, fornCats, filiais, empresas, funcs, cargos, params, motivos, kits, kitsItens, ends, atends, movs, reqs, reqItens, reqLotes, reqHist, etiquetas, etiquetasUso] = l;

    _localPorSigla
      ..clear()
      ..addAll({for (final x in locais) x['sigla'] as String: x['cod_local'] as int});
    _siglaPorLocal
      ..clear()
      ..addAll({for (final x in locais) x['cod_local'] as int: x['sigla'] as String});
    _catPorPrefixo
      ..clear()
      ..addAll({for (final c in cats) c['prefixo'] as String: c['cod_categoria'] as int});
    _nomePorFuncionario
      ..clear()
      ..addAll({for (final x in funcs) x['cod_funcionario'] as int: x['nome'] as String});
    final prefixo = {for (final c in cats) c['cod_categoria'] as int: c['prefixo'] as String};
    final nomeCat = {for (final c in cats) c['cod_categoria'] as int: c['descricao'] as String};
    final descItem = {for (final i in itens) i['cod_item'] as int: i['descricao'] as String};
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
    final cargoNome = {for (final c in cargos) c['cod_cargo'] as int: c['descricao'] as String};
    final filialNome = {for (final f in filiais) f['cod_filial'] as int: f['descricao'] as String};

    // cadastros
    ref.read(cadastrosProvider.notifier).substituir(
      Cadastros(
        categorias: [...categoriaPorCod.values],
        unidades: [for (final u in unis) UnidadeMedida(sigla: u['sigla'], nome: u['descricao'], fracionada: u['fracionada'], ativo: u['ativo'])],
        itens: [
          for (final i in itens)
            ItemCadastro(
              codigo: '${i['cod_item']}',
              descricao: i['descricao'],
              categoria: categoriaPorCod[i['cod_categoria']] ?? semCategoria,
              unidade: siglaUn[i['cod_unidade']] ?? '',
              controle: _porNome(ControleItem.values, i['controle'], ControleItem.quantidade),
              custoReferencia: _d(i['valor_referencia']),
              minimo: _d(i['estoque_minimo']),
              maximo: _d(i['estoque_maximo']),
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
            LocalEstoque(codigo: x['sigla'], nome: x['descricao'], tipo: _porNome(TipoLocal.values, x['tipo'], TipoLocal.almoxarifado), corredores: [...(x['corredores'] as List? ?? const []).cast<String>()], niveis: x['niveis'], ativo: x['ativo'], categorias: {for (final c in (x['categorias'] as List? ?? const [])) ?prefixo[c]}, filial: filialNome[x['cod_filial']]),
        ],
        setores: [for (final s in setores) Setor(codigo: '${s['cod_setor']}', nome: s['descricao'], ativo: s['ativo'])],
      ),
    );

    // grupo
    final pontos = [...filiais]..sort((a, b) => (b['central'] == true ? 1 : 0) - (a['central'] == true ? 1 : 0));
    ref.read(empresasGrupoProvider.notifier).substituir(
      GrupoEmpresas(
        pontosApoio: [for (final f in pontos) f['descricao'] as String],
        empresas: [for (final e in empresas) EmpresaGrupo(codigo: '${e['cod_empresa']}', nome: e['descricao'], cnpj: e['cnpj'], ramo: _porNome(RamoEmpresa.values, e['ramo'], RamoEmpresa.outro), pontoApoio: filialNome[e['cod_filial']] ?? '', ativo: e['ativo'])],
        pessoas: [
          for (final f in funcs.where((f) => f['cod_grupo_empresa'] == grupo))
            PessoaGrupo(codigo: '${f['cod_funcionario']}', nome: f['nome'], empresa: '${f['cod_empresa']}', setor: f['cod_setor'] == null ? null : '${f['cod_setor']}', funcao: cargoNome[f['cod_cargo']], ativo: f['ativo']),
        ],
      ),
    );

    // estoque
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
        KitServico(codigo: '${k['cod_kit']}', nome: k['descricao'], descricao: k['observacao'], precoVenda: _d(k['valor_venda']), linhas: [for (final x in kitsItens.where((x) => x['cod_kit'] == k['cod_kit'])) (item: '${x['cod_item']}', quantidade: _d(x['quantidade']))]),
    ]);
    ref.read(enderecosProvider.notifier).substituir([for (final e in ends) (item: '${e['cod_item']}', local: _sigla(e['cod_local'])!, endereco: e['descricao'] as String)]);
    ref.read(atendimentosProvider.notifier).substituir([
      for (final a in atends.reversed)
        Atendimento(codigo: '${a['cod_atendimento']}', familia: a['descricao'], kit: '${a['cod_kit']}', abertura: _data(a['data_abertura'])!, sala: a['sala'] ?? '', etapa: _porNome(EtapaAtendimento.values, a['etapa'], EtapaAtendimento.aberto), custoBaixado: a['valor_baixado'] == null ? null : _d(a['valor_baixado']), responsavel: a['cod_funcionario_responsavel'] == null ? null : _quem(a['cod_funcionario_responsavel'])),
    ]);
    ref.read(movimentosBancoProvider.notifier).substituir([
      for (final m in movs)
        Movimento(
          id: '${m['cod_movimento']}',
          tipo: _porNome(TipoMovimento.values, m['tipo'], TipoMovimento.ajuste),
          item: '${m['cod_item']}',
          quantidade: _d(m['quantidade']),
          quando: _data(m['data_movimento'])!,
          quem: _quem(m['cod_funcionario']),
          origem: _sigla(m['cod_local_origem']),
          destino: _sigla(m['cod_local_destino']),
          lote: m['lote'],
          validade: _data(m['data_validade']),
          custoUnitario: m['valor_unitario'] == null ? null : _d(m['valor_unitario']),
          documento: m['documento'],
          motivo: m['motivo'],
          setor: m['cod_setor'] == null ? null : '${m['cod_setor']}',
          empresa: m['cod_empresa'] == null ? null : '${m['cod_empresa']}',
        ),
    ]);

    // requisições (as mais novas primeiro)
    ref.read(requisicoesEstoqueProvider.notifier).substituir([
      for (final r in reqs.reversed)
        () {
          final cod = r['cod_requisicao'] as int;
          final its = reqItens.where((x) => x['cod_requisicao'] == cod).toList();
          return RequisicaoEstoque(
            codigo: 'RQ-${cod.toString().padLeft(4, '0')}',
            tipo: _porNome(TipoRequisicao.values, r['tipo'], TipoRequisicao.retirada),
            origem: _sigla(r['cod_local_origem'])!,
            destino: _sigla(r['cod_local_destino']),
            itens: [for (final x in its) (item: '${x['cod_item']}', quantidade: _d(x['quantidade_pedida']))],
            solicitante: _quem(r['cod_funcionario_retirada'] ?? r['cod_funcionario_solicitante']),
            pessoa: r['cod_funcionario_retirada'] == null ? null : '${r['cod_funcionario_retirada']}',
            empresa: r['cod_empresa'] == null ? null : '${r['cod_empresa']}',
            setor: r['cod_setor'] == null ? null : '${r['cod_setor']}',
            criadaEm: _data(r['data_requisicao'])!,
            canal: _porNome(CanalPedido.values, r['canal'], CanalPedido.portal),
            motivo: r['motivo_repeticao'],
            observacao: r['observacao'],
            situacao: _porNome(SituacaoRequisicao.values, r['situacao'], SituacaoRequisicao.aberta),
            atendidos: {for (final x in its.where((x) => x['quantidade_atendida'] != null)) '${x['cod_item']}': _d(x['quantidade_atendida'])},
            enviados: [for (final x in reqLotes.where((x) => x['cod_requisicao'] == cod)) (item: '${x['cod_item']}', lote: x['lote'] as String?, validade: _data(x['data_validade']), quantidade: _d(x['quantidade']))],
            recebidos: {for (final x in its.where((x) => x['quantidade_recebida'] != null)) '${x['cod_item']}': _d(x['quantidade_recebida'])},
            etapas: [for (final x in reqHist.where((x) => x['cod_requisicao'] == cod)) (rotulo: x['descricao'] as String, quem: _quem(x['cod_funcionario']), quando: _data(x['data_historico'])!, texto: x['observacao'] as String?)],
            divergencia: r['motivo_divergencia'] == null ? null : (motivo: r['motivo_divergencia'] as String, observacao: r['observacao_divergencia'] as String?),
            recebidoPor: r['cod_funcionario_recebimento'] == null ? null : _quem(r['cod_funcionario_recebimento']),
            kit: r['cod_kit'] == null ? null : '${r['cod_kit']}',
          );
        }(),
    ]);
    final usoPorEtiqueta = {for (final u in etiquetasUso) u['cod_etiqueta']: u};
    etiquetasLidas
      ..clear()
      ..addAll([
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
              criadaEm: _data(e['data_cadastro']) ?? DateTime.now(),
              leituras: (uso?['leituras'] as num?)?.toInt() ?? 0,
              ultimaLeitura: _data(uso?['ultima_leitura']),
              ultimoLeitor: uso?['ultimo_leitor'] as String?,
            );
          }(),
      ]);
    etiquetasLidas.sort((a, b) {
      final na = int.tryParse(a.codigo);
      final nb = int.tryParse(b.codigo);
      if (na != null && nb != null) return na.compareTo(nb);
      return a.codigo.compareTo(b.codigo);
    });
    aoAtualizarEtiquetas?.call();
    _codigosReais.clear();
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

  /// [contado] é o saldo final do item no local.
  void ajustar({required String item, required String local, required double contado, required String motivo}) => _enfileirar(
    () => _rpc('ajustar', {'p_cod_item': int.parse(item), 'p_cod_local': _local(local), 'p_quantidade_contada': contado < 0 ? 0 : contado, 'p_motivo': motivo.trim()}),
  );

  void descartar({required String item, required String local, required String lote, required String motivo}) =>
      _enfileirar(() => _rpc('descartar', {'p_cod_item': int.parse(item), 'p_cod_local': _local(local), 'p_lote': lote, 'p_motivo': motivo}));

  void baixarKit(String atendimento) => _enfileirar(() => _rpc('baixar_kit_servico', {'p_cod_atendimento': int.parse(atendimento)}));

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
