// Liga Compras ao banco da plataforma (Supabase), sem importar outros módulos.
// ignore_for_file: argument_type_not_assignable
import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../dominio/compras.dart';
import 'providers.dart';

typedef _Linha = Map<String, dynamic>;

final bancoComprasAtivoProvider = NotifierProvider<BancoComprasAtivoNotifier, bool>(BancoComprasAtivoNotifier.new);

class BancoComprasAtivoNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void definir(bool v) => state = v;
}

final bancoComprasProvider = Provider<BancoCompras>(BancoCompras.new);

String _cod(String p, int n) => '$p-${n.toString().padLeft(6, '0')}';
double _d(Object? v) => v == null ? 0 : (v is num ? v.toDouble() : double.parse('$v'));
DateTime? _dt(Object? v) => v == null ? null : DateTime.parse('$v').toLocal();
String? _dia(DateTime? d) => d == null ? null : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _itemLinha(_Linha l) => l['cod_item'] == null ? '${l['descricao']}' : '${l['cod_item']}';
Map<String, dynamic> _itemBanco(String item) => RegExp(r'^\d+$').hasMatch(item) ? {'cod_item': int.parse(item)} : {'descricao': item};
int? _num(String? v) => v != null && RegExp(r'^\d+$').hasMatch(v) ? int.parse(v) : null;

class BancoCompras {
  BancoCompras(this.ref);
  final Ref ref;

  SupabaseClient get _sb => Supabase.instance.client;
  int? _grupo;
  final _codigosReais = <String, int>{};
  final _siglaPorLocal = <int, String>{};
  final _localPorSigla = <String, int>{};
  final _nomePorFunc = <int, String>{};
  Future<void> _fila = Future.value();
  int _pendentes = 0;
  RealtimeChannel? _canal;
  Timer? _espera;
  ProviderSubscription<List<EventoIntegracao>>? _escutaIntegracao;

  bool get ativo => ref.read(bancoComprasAtivoProvider);
  int _real(String codigo) => _codigosReais[codigo] ?? int.parse(codigo.replaceAll(RegExp(r'\D'), ''));

  Future<void> iniciar(int grupo) async {
    _grupo = grupo;
    ref.read(bancoComprasAtivoProvider.notifier).definir(true);
    _escutaIntegracao?.close();
    _escutaIntegracao = ref.listen(integracaoProvider, (antes, depois) {
      final inicio = antes?.length ?? 0;
      if (depois.length <= inicio) return;
      for (final e in depois.sublist(inicio)) {
        if (e is SolicitacaoCompra) {
          final r = Requisicao(
            codigo: 'RQ-APP${e.quando.millisecondsSinceEpoch % 10000}',
            setor: e.setor,
            solicitante: e.quem,
            data: e.quando,
            itens: [for (final i in e.itens) (item: i.codigo, quantidade: i.quantidade)],
            urgente: e.urgente,
            justificativa: e.motivo,
            origem: OrigemRequisicao.aplicativo,
          );
          ref.read(requisicoesProvider.notifier).substituir([r, ...ref.read(requisicoesProvider)]);
          criarSolicitacao(r);
        }
      }
    });
    await recarregar();
    _ouvir(grupo);
  }

  Future<void> desligar() async {
    _escutaIntegracao?.close();
    _escutaIntegracao = null;
    await _canal?.unsubscribe();
    _canal = null;
    _espera?.cancel();
    _grupo = null;
    ref.read(bancoComprasAtivoProvider.notifier).definir(false);
    ref..invalidate(cotacoesProvider)..invalidate(pedidosProvider)..invalidate(requisicoesProvider);
  }

  void _enfileirar(Future<void> Function() tarefa) {
    if (!ativo) return;
    _pendentes++;
    _fila = _fila.then((_) => tarefa()).catchError((Object e) {
      final msg = e is PostgrestException ? e.message : '$e';
      ref.read(notificacoesProvider.notifier).avisar(tipo: TipoNotificacao.informacao, titulo: 'Compras: o banco recusou', texto: msg, paraModulo: 'compras');
    }).whenComplete(() {
      _pendentes--;
      if (_pendentes == 0) unawaited(recarregar());
    });
  }

  Future<dynamic> _rpc(String fn, Map<String, dynamic> params) => _sb.schema('compras').rpc(fn, params: params);

  Future<List<_Linha>> _tudo(String schema, String tabela, {String colunas = '*', String? ordem}) async {
    final r = <_Linha>[];
    for (var de = 0; ; de += 1000) {
      final q = _sb.schema(schema).from(tabela).select(colunas);
      final p = await (ordem == null ? q.range(de, de + 999) : q.order(ordem).range(de, de + 999));
      r.addAll(p.cast<_Linha>());
      if (p.length < 1000) return r;
    }
  }

  Future<void>? _recarregando;
  bool _recarregarNovamente = false;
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
    final res = await Future.wait([
      _tudo('compras', 'solicitacoes', ordem: 'cod_solicitacao'),
      _tudo('compras', 'solicitacoes_itens', ordem: 'cod_solicitacao_item'),
      _tudo('compras', 'cotacoes', ordem: 'cod_cotacao'),
      _tudo('compras', 'cotacoes_itens', ordem: 'cod_cotacao_item'),
      _tudo('compras', 'cotacoes_solicitacoes'),
      _tudo('compras', 'propostas', ordem: 'cod_proposta'),
      _tudo('compras', 'propostas_precos'),
      _tudo('compras', 'pedidos', ordem: 'cod_pedido'),
      _tudo('compras', 'pedidos_itens', ordem: 'cod_pedido_item'),
      _tudo('compras', 'parametros'),
      _tudo('nucleo', 'funcionarios', colunas: 'cod_funcionario, nome'),
      _tudo('estoque', 'locais', colunas: 'cod_local, sigla'),
    ]);
    final [sols, solItens, cots, cotItens, ligs, props, precos, peds, pedItens, params, funcs, locais] = res;

    _nomePorFunc
      ..clear()
      ..addAll({for (final f in funcs) f['cod_funcionario'] as int: '${f['nome']}'});
    _siglaPorLocal
      ..clear()
      ..addAll({for (final l in locais) l['cod_local'] as int: '${l['sigla']}'});
    _localPorSigla
      ..clear()
      ..addAll({for (final l in locais) '${l['sigla']}': l['cod_local'] as int});
    String quem(Object? c) => c == null ? 'Sistema' : (_nomePorFunc[c as int] ?? 'Funcionário $c');

    if (params.isNotEmpty) {
      final p = params.first;
      RegrasCompra.alcadaDiretoria = _d(p['valor_alcada_diretoria']);
      RegrasCompra.exigeTresCotacoes = _d(p['valor_tres_cotacoes']);
    }

    SituacaoRequisicao sit(Object? s) => switch ('$s') {
      'aguardandoAnalise' => SituacaoRequisicao.aguardandoAnalise,
      'aceita' => SituacaoRequisicao.aceita,
      'devolvida' => SituacaoRequisicao.devolvida,
      'emCotacao' => SituacaoRequisicao.emCotacao,
      'atendida' => SituacaoRequisicao.atendida,
      'recusada' => SituacaoRequisicao.recusada,
      _ => SituacaoRequisicao.aberta,
    };
    OrigemRequisicao orig(Object? o) => OrigemRequisicao.values.firstWhere((v) => v.name == o, orElse: () => OrigemRequisicao.setor);

    ref.read(requisicoesProvider.notifier).substituir([
      for (final s in sols.reversed)
        Requisicao(
          codigo: _cod('SC', s['cod_solicitacao'] as int),
          setor: s['cod_setor'] == null ? 'ADM' : '${s['cod_setor']}',
          solicitante: quem(s['cod_funcionario_solicitante']),
          data: _dt(s['data_solicitacao'])!,
          itens: [for (final i in solItens.where((x) => x['cod_solicitacao'] == s['cod_solicitacao'])) (item: _itemLinha(i), quantidade: _d(i['quantidade']))],
          automatica: s['origem'] == 'estoqueMinimo',
          urgente: s['urgente'] == true,
          situacao: sit(s['situacao']),
          justificativa: s['motivo'] as String?,
          empresa: s['cod_empresa'] == null ? null : '${s['cod_empresa']}',
          motivoDaDevolucao: s['motivo_devolucao'] as String?,
          local: s['cod_local'] == null ? null : _siglaPorLocal[s['cod_local'] as int],
          aceitaAutomaticamente: s['aceita_automaticamente'] == true,
          origem: orig(s['origem']),
        ),
    ]);

    ref.read(cotacoesProvider.notifier).substituir([
      for (final c in cots.reversed)
        () {
          final its = cotItens.where((i) => i['cod_cotacao'] == c['cod_cotacao']).toList();
          final mapaItem = {for (final i in its) i['cod_cotacao_item'] as int: _itemLinha(i)};
          return Cotacao(
            codigo: _cod('COT', c['cod_cotacao'] as int),
            data: _dt(c['data_cotacao'])!,
            fechada: c['fechada'] == true,
            prazoResposta: c['data_prazo'] == null ? null : DateTime.parse('${c['data_prazo']}T12:00:00'),
            observacao: c['observacao'] as String?,
            itens: [for (final i in its) (item: _itemLinha(i), quantidade: _d(i['quantidade']))],
            requisicoes: [for (final l in ligs.where((x) => x['cod_cotacao'] == c['cod_cotacao'])) _cod('SC', l['cod_solicitacao'] as int)],
            propostas: [
              for (final p in props.where((x) => x['cod_cotacao'] == c['cod_cotacao']))
                Proposta(
                  fornecedor: '${p['cod_fornecedor']}',
                  prazoDias: (p['prazo_entrega_dias'] as int?) ?? 5,
                  frete: _d(p['valor_frete']),
                  enviadaEm: _dt(p['data_envio']),
                  respondidaEm: _dt(p['data_resposta']),
                  codigoDeAcesso: p['codigo_acesso'] as String?,
                  precos: {for (final pr in precos.where((x) => x['cod_proposta'] == p['cod_proposta'])) ?mapaItem[pr['cod_cotacao_item'] as int]: _d(pr['valor_unitario'])},
                ),
            ],
          );
        }(),
    ]);

    EtapaPedido etapa(Object? s) => switch ('$s') {
      'aprovado' => EtapaPedido.aprovado,
      'enviado' => EtapaPedido.enviado,
      'recebido' => EtapaPedido.recebido,
      _ => EtapaPedido.emitido,
    };

    ref.read(pedidosProvider.notifier).substituir([
      for (final p in peds.reversed)
        PedidoCompra(
          codigo: _cod('PC', p['cod_pedido'] as int),
          fornecedor: '${p['cod_fornecedor']}',
          linhas: [for (final i in pedItens.where((x) => x['cod_pedido'] == p['cod_pedido'])) (item: _itemLinha(i), quantidade: _d(i['quantidade']), preco: _d(i['valor_unitario']))],
          frete: _d(p['valor_frete']),
          emissao: _dt(p['data_emissao'])!,
          previsao: p['data_previsao'] == null ? _dt(p['data_emissao'])! : DateTime.parse('${p['data_previsao']}T12:00:00'),
          etapa: etapa(p['situacao']),
          aguardandoDiretoria: p['situacao'] == 'aguardandoDiretoria',
          cancelado: p['situacao'] == 'cancelado',
          motivoCancelamento: p['motivo_cancelamento'] as String?,
          cotacao: p['cod_cotacao'] == null ? null : _cod('COT', p['cod_cotacao'] as int),
          notaFiscal: p['nota_fiscal'] as String?,
          recebidoEm: _dt(p['data_recebimento']),
          aprovadoPor: p['cod_funcionario_aprovacao'] == null ? null : quem(p['cod_funcionario_aprovacao']),
        ),
    ]);
    _codigosReais.clear();
  }

  void _ouvir(int grupo) {
    unawaited(_canal?.unsubscribe());
    void aoMudar(PostgresChangePayload _) {
      if (_pendentes > 0) return;
      _espera?.cancel();
      _espera = Timer(const Duration(milliseconds: 600), () => unawaited(recarregar()));
    }

    final filtro = PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'cod_grupo_empresa', value: grupo);
    _canal = _sb
        .channel('compras-$grupo')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'compras', table: 'solicitacoes', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'compras', table: 'cotacoes', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'compras', table: 'propostas', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'compras', table: 'pedidos', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'nucleo', table: 'avisos', filter: filtro, callback: aoMudar)
        .subscribe();
  }

  // ───────────── RPCs ─────────────

  void criarSolicitacao(Requisicao r) => _enfileirar(() async {
    final res = await _rpc('criar_solicitacao', {
      'p_dados': {
        'itens': [for (final i in r.itens) {..._itemBanco(i.item), 'quantidade': i.quantidade}],
        'motivo': r.justificativa ?? 'Solicitação pelo aplicativo',
        'urgente': r.urgente,
        'origem': r.origem == OrigemRequisicao.estoqueMinimo ? 'estoquista' : r.origem.name,
        'cod_setor': _num(r.setor),
        'cod_local': r.local == null ? null : _localPorSigla[r.local!],
        'cod_empresa': _num(r.empresa),
      },
    }) as _Linha;
    _codigosReais[r.codigo] = res['cod_solicitacao'] as int;
  });

  void aceitarSolicitacao(String codigo) => _enfileirar(() => _rpc('aceitar_solicitacao', {'p_cod_solicitacao': _real(codigo)}));
  void devolverSolicitacao(String codigo, String motivo) => _enfileirar(() => _rpc('devolver_solicitacao', {'p_cod_solicitacao': _real(codigo), 'p_motivo': motivo}));
  void recusarSolicitacao(String codigo, String motivo) => _enfileirar(() => _rpc('recusar_solicitacao', {'p_cod_solicitacao': _real(codigo), 'p_motivo': motivo}));
  void reenviarSolicitacao(String codigo, {required String motivo, required List<ItemPedido> itens}) => _enfileirar(
    () => _rpc('reenviar_solicitacao', {
      'p_cod_solicitacao': _real(codigo),
      'p_dados': {
        'motivo': motivo,
        'itens': [for (final i in itens) {..._itemBanco(i.item), 'quantidade': i.quantidade}],
      },
    }),
  );

  void criarCotacao(Cotacao c) => _enfileirar(() async {
    final res = await _rpc('criar_cotacao', {
      'p_dados': {
        'itens': [for (final i in c.itens) {..._itemBanco(i.item), 'quantidade': i.quantidade}],
        'fornecedores': [for (final p in c.propostas) int.parse(p.fornecedor)],
        'solicitacoes': [for (final r in c.requisicoes) _real(r)],
        'data_prazo': _dia(c.prazoResposta),
        'observacao': c.observacao,
      },
    }) as _Linha;
    _codigosReais[c.codigo] = res['cod_cotacao'] as int;
  });

  void marcarEnviada(String codigo, String fornecedor, {String meio = 'whatsapp'}) =>
      _enfileirar(() => _rpc('marcar_cotacao_enviada', {'p_cod_cotacao': _real(codigo), 'p_cod_fornecedor': int.parse(fornecedor), 'p_meio': meio}));

  void registrarProposta(String codigo, String fornecedor, {required Map<String, double> precos, required int prazoDias, double frete = 0}) => _enfileirar(() async {
    final codCot = _real(codigo);
    final rows = await _sb.schema('compras').from('cotacoes_itens').select('cod_cotacao_item, cod_item, descricao').eq('cod_cotacao', codCot);
    final codDoItem = {for (final l in rows.cast<_Linha>()) _itemLinha(l): l['cod_cotacao_item'] as int};
    await _rpc('registrar_proposta', {
      'p_cod_cotacao': codCot,
      'p_cod_fornecedor': int.parse(fornecedor),
      'p_dados': {
        'prazo_entrega_dias': prazoDias,
        'valor_frete': frete,
        'precos': [for (final e in precos.entries) {'cod_cotacao_item': codDoItem[e.key], 'valor_unitario': e.value}],
      },
    });
  });

  void incluirFornecedor(String codigo, String fornecedor) => _enfileirar(
    () => _rpc('incluir_fornecedor_cotacao', {'p_cod_cotacao': _real(codigo), 'p_cod_fornecedor': int.parse(fornecedor)}),
  );

  void fecharCotacao(String codigo, {String? justificativa, Map<String, String>? escolhas}) => _enfileirar(() async {
    final res = await _rpc('fechar_cotacao', {'p_cod_cotacao': _real(codigo), 'p_escolhas': escolhas, 'p_justificativa': justificativa});
    if (res is Map && res['pedidos'] is List) {
      for (final p in (res['pedidos'] as List)) {
        if (p is Map && p['cod_pedido'] != null) {
          final cod = p['cod_pedido'] as int;
          _codigosReais[_cod('PC', cod)] = cod;
        }
      }
    }
  });

  void emitirPedido(PedidoCompra p, {int? prazoDias}) => _enfileirar(() async {
    final res = await _rpc('emitir_pedido', {
      'p_dados': {
        'cod_fornecedor': int.parse(p.fornecedor),
        'prazo_dias': prazoDias,
        'valor_frete': p.frete,
        'itens': [for (final l in p.linhas) {..._itemBanco(l.item), 'quantidade': l.quantidade, 'valor_unitario': l.preco}],
      },
    }) as _Linha;
    _codigosReais[p.codigo] = res['cod_pedido'] as int;
  });

  void aprovarPedido(String codigo) => _enfileirar(() => _rpc('aprovar_pedido', {'p_cod_pedido': _real(codigo)}));
  void encaminharParaDiretoria(String codigo) => _enfileirar(() => _rpc('encaminhar_para_diretoria', {'p_cod_pedido': _real(codigo)}));
  void cancelarPedido(String codigo, {required String motivo}) => _enfileirar(() => _rpc('cancelar_pedido', {'p_cod_pedido': _real(codigo), 'p_motivo': motivo}));
  void enviarPedido(String codigo, {String meio = 'whatsapp'}) => _enfileirar(() => _rpc('enviar_pedido', {'p_cod_pedido': _real(codigo), 'p_meio': meio}));

  /// Dispara mensagem automática via Edge Function `enviar-mensagem-compras`
  /// (WhatsApp Cloud API oficial da Meta com limite mensal ou Resend para e-mail).
  Future<({bool ok, String mensagem})> enviarMensagemAutomatica({
    required String canal,
    required String destino,
    required String mensagem,
    String? assunto,
    String tipo = 'cotacao',
    String? codigoCotacao,
    String? codigoPedido,
    String? fornecedor,
  }) async {
    if (!ativo) return (ok: false, mensagem: 'Disponível somente conectado ao banco.');
    try {
      final res = await _sb.functions.invoke(
        'enviar-mensagem-compras',
        body: {
          'canal': canal,
          'destino': destino,
          'assunto': ?assunto,
          'mensagem': mensagem,
          'tipo': tipo,
          if (codigoCotacao != null) 'cod_cotacao': _real(codigoCotacao),
          if (codigoPedido != null) 'cod_pedido': _real(codigoPedido),
          if (fornecedor != null) 'cod_fornecedor': _num(fornecedor),
        },
      );
      final data = res.data;
      if (data is Map && data['erro'] != null) {
        return (ok: false, mensagem: '${data['erro']}');
      }
      return (ok: true, mensagem: canal == 'email' ? 'E-mail enviado automaticamente via Resend.' : 'WhatsApp enviado pela API oficial.');
    } on FunctionException catch (e) {
      final detalhes = e.details;
      final msg = detalhes is Map && detalhes['erro'] != null ? '${detalhes['erro']}' : (e.reasonPhrase ?? 'Falha ao disparar mensagem automática.');
      return (ok: false, mensagem: msg);
    } catch (e) {
      return (ok: false, mensagem: '$e');
    }
  }

  void receberPedido(String codigo, {required String notaFiscal, String? local, Map<String, LoteRecebido> lotes = const {}, Map<String, double>? quantidades}) => _enfileirar(() async {
    final codPed = _real(codigo);
    final rows = await _sb.schema('compras').from('pedidos_itens').select('cod_pedido_item, cod_item, descricao').eq('cod_pedido', codPed);
    await _rpc('receber_pedido', {
      'p_cod_pedido': codPed,
      'p_dados': {
        'nota_fiscal': notaFiscal,
        'cod_local': local == null ? null : _localPorSigla[local],
        'itens': [
          for (final l in rows.cast<_Linha>())
            () {
              final itemCod = _itemLinha(l);
              final lote = lotes[itemCod];
              final qtd = quantidades?[itemCod];
              return {'cod_pedido_item': l['cod_pedido_item'], 'quantidade_recebida': qtd, 'lote': lote?.lote.trim(), 'data_validade': _dia(lote?.validade)};
            }(),
        ],
      },
    });
  });

  int? get grupoAtual => _grupo;
}
