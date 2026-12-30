import 'package:flutter/foundation.dart';

/// Item pedido (código do cadastro e quantidade).
typedef ItemPedido = ({String item, double quantidade});

/// O lote e a validade lidos na embalagem na hora de receber. O sistema não
/// tem como saber nenhum dos dois: quem confere a nota é que lê e digita.
typedef LoteRecebido = ({String lote, DateTime validade});

enum SituacaoRequisicao {
  aberta('Aberta'),
  aguardandoAnalise('Aguardando análise'),
  aceita('Aceita'),
  devolvida('Devolvida'),
  emCotacao('Em cotação'),
  atendida('Virou pedido'),
  recusada('Recusada');

  const SituacaoRequisicao(this.rotulo);
  final String rotulo;
}

/// De onde veio a solicitação de compra (o Compras vê a origem).
enum OrigemRequisicao {
  setor('Pedido do setor'),
  aplicativo('Pedido pelo app'),
  estoqueMinimo('Estoque abaixo do mínimo'),
  ordemServico('Ordem de serviço');

  const OrigemRequisicao(this.rotulo);
  final String rotulo;
}

/// Pedido de material de um setor. Pode vir sozinho do estoque (abaixo do
/// mínimo) ou ser feito por alguém.
@immutable
class Requisicao {
  const Requisicao({
    required this.codigo,
    required this.setor,
    required this.solicitante,
    required this.data,
    required this.itens,
    this.automatica = false,
    this.urgente = false,
    this.situacao = SituacaoRequisicao.aberta,
    this.justificativa,
    this.empresa,
    this.motivoDaDevolucao,
    this.local,
    this.aceitaAutomaticamente = false,
    OrigemRequisicao? origem,
    // parâmetro público (origem:) guardado em campo privado
    // ignore: prefer_initializing_formals
  }) : _origem = origem;

  final String codigo;
  final String setor;
  final String solicitante;
  final DateTime data;
  final List<ItemPedido> itens;

  /// Gerada pelo sistema a partir das sugestões do estoque.
  final bool automatica;
  final bool urgente;
  final SituacaoRequisicao situacao;
  final String? justificativa;

  /// Empresa (CNPJ) do grupo para quem é a compra (código do cadastro).
  final String? empresa;
  final String? motivoDaDevolucao;
  final String? local;
  final bool aceitaAutomaticamente;
  final OrigemRequisicao? _origem;

  OrigemRequisicao get origem => _origem ?? (automatica ? OrigemRequisicao.estoqueMinimo : OrigemRequisicao.setor);
  bool get pendenteAnalise => situacao == SituacaoRequisicao.aguardandoAnalise || situacao == SituacaoRequisicao.aberta;
  bool get prontaParaCotar => situacao == SituacaoRequisicao.aceita || situacao == SituacaoRequisicao.aberta;

  Requisicao comSituacao(SituacaoRequisicao s, {String? motivoDaDevolucao}) => Requisicao(
    codigo: codigo,
    setor: setor,
    solicitante: solicitante,
    data: data,
    itens: itens,
    automatica: automatica,
    urgente: urgente,
    situacao: s,
    justificativa: justificativa,
    empresa: empresa,
    motivoDaDevolucao: motivoDaDevolucao ?? this.motivoDaDevolucao,
    local: local,
    aceitaAutomaticamente: aceitaAutomaticamente,
    origem: _origem,
  );
}

/// Proposta de um fornecedor numa cotação: preço por item e prazo.
@immutable
class Proposta {
  const Proposta({required this.fornecedor, required this.precos, required this.prazoDias, this.frete = 0, this.enviadaEm, this.respondidaEm, this.codigoDeAcesso});
  final String fornecedor;

  /// Quando o pedido de cotação foi mandado (WhatsApp ou e-mail).
  final DateTime? enviadaEm;
  final DateTime? respondidaEm;

  /// Código curto do link público para o fornecedor responder sem login.
  final String? codigoDeAcesso;

  /// O fornecedor já mandou preço de algum item.
  bool get respondida => precos.isNotEmpty;

  Proposta copyWith({Map<String, double>? precos, int? prazoDias, double? frete, DateTime? enviadaEm, DateTime? respondidaEm, String? codigoDeAcesso}) => Proposta(
    fornecedor: fornecedor,
    precos: precos ?? this.precos,
    prazoDias: prazoDias ?? this.prazoDias,
    frete: frete ?? this.frete,
    enviadaEm: enviadaEm ?? this.enviadaEm,
    respondidaEm: respondidaEm ?? this.respondidaEm,
    codigoDeAcesso: codigoDeAcesso ?? this.codigoDeAcesso,
  );

  /// Preço unitário por código do item (sem o item = não cotou).
  final Map<String, double> precos;
  final int prazoDias;
  final double frete;

  double total(List<ItemPedido> itens) => itens.fold(frete, (s, i) => s + (precos[i.item] ?? 0) * i.quantidade);
}

/// Cotação: os mesmos itens pedidos a vários fornecedores (o ideal é 3).
@immutable
class Cotacao {
  const Cotacao({required this.codigo, required this.data, required this.itens, required this.propostas, this.requisicoes = const [], this.fechada = false, this.prazoResposta, this.observacao});

  /// Até quando os fornecedores devem responder.
  final DateTime? prazoResposta;
  final String? observacao;

  final String codigo;
  final DateTime data;
  final List<ItemPedido> itens;
  final List<Proposta> propostas;
  final List<String> requisicoes;
  final bool fechada;

  /// Fornecedor com o menor preço de cada item (empate: menor prazo de entrega).
  Map<String, String> vencedores() => {
    for (final i in itens)
      if (propostas.any((p) => p.precos.containsKey(i.item)))
        i.item: (propostas.where((p) => p.precos.containsKey(i.item)).toList()
              ..sort((a, b) {
                final cmp = a.precos[i.item]!.compareTo(b.precos[i.item]!);
                return cmp != 0 ? cmp : a.prazoDias.compareTo(b.prazoDias);
              }))
            .first
            .fornecedor,
  };

  double menorPreco(String item) => propostas.where((p) => p.precos.containsKey(item)).map((p) => p.precos[item]!).fold(double.infinity, (a, b) => a < b ? a : b);

  double maiorPreco(String item) => propostas.where((p) => p.precos.containsKey(item)).map((p) => p.precos[item]!).fold(0, (a, b) => a > b ? a : b);

  /// Quanto se economiza comprando cada item pelo menor preço, contra a
  /// média das propostas.
  double economia() {
    var e = 0.0;
    for (final i in itens) {
      final ps = [for (final p in propostas) ?p.precos[i.item]];
      if (ps.length < 2) continue;
      final media = ps.reduce((a, b) => a + b) / ps.length;
      e += (media - menorPreco(i.item)) * i.quantidade;
    }
    return e;
  }

  /// Total comprando cada item do vencedor.
  double totalVencedor() => itens.fold(0, (s, i) {
    final m = menorPreco(i.item);
    return s + (m.isFinite ? m * i.quantidade : 0);
  });

  bool get temTresPropostas => propostas.where((p) => p.respondida).length >= 3;

  int get respondidas => propostas.where((p) => p.respondida).length;

  Cotacao comProposta(Proposta nova) => _com(propostas: [for (final p in propostas) p.fornecedor == nova.fornecedor ? nova : p]);

  Cotacao _com({List<Proposta>? propostas, bool? fechada}) => Cotacao(
    codigo: codigo,
    data: data,
    itens: itens,
    propostas: propostas ?? this.propostas,
    requisicoes: requisicoes,
    fechada: fechada ?? this.fechada,
    prazoResposta: prazoResposta,
    observacao: observacao,
  );

  Cotacao fechar() => _com(fechada: true);
}

enum EtapaPedido {
  emitido('Emitido'),
  aprovado('Aprovado'),
  enviado('Enviado ao fornecedor'),
  recebido('Recebido');

  const EtapaPedido(this.rotulo);
  final String rotulo;
}

/// Linha do pedido de compra.
typedef LinhaPedido = ({String item, double quantidade, double preco});

@immutable
class PedidoCompra {
  const PedidoCompra({
    required this.codigo,
    required this.fornecedor,
    required this.linhas,
    required this.emissao,
    required this.previsao,
    this.frete = 0,
    this.etapa = EtapaPedido.emitido,
    this.cotacao,
    this.notaFiscal,
    this.recebidoEm,
    this.aprovadoPor,
    this.aguardandoDiretoria = false,
    this.cancelado = false,
    this.motivoCancelamento,
  });

  final String codigo;
  final String fornecedor;
  final List<LinhaPedido> linhas;
  final double frete;
  final DateTime emissao;
  final DateTime previsao;
  final EtapaPedido etapa;
  final String? cotacao;
  final String? notaFiscal;
  final DateTime? recebidoEm;
  final String? aprovadoPor;
  final bool aguardandoDiretoria;
  final bool cancelado;
  final String? motivoCancelamento;

  double get total => linhas.fold(frete, (s, l) => s + l.quantidade * l.preco);

  bool atrasado(DateTime hoje) => !cancelado && etapa != EtapaPedido.recebido && previsao.isBefore(DateTime(hoje.year, hoje.month, hoje.day));

  int diasAtraso(DateTime hoje) => atrasado(hoje) ? DateTime(hoje.year, hoje.month, hoje.day).difference(previsao).inDays : 0;

  PedidoCompra avancar({String? quem, String? notaFiscal, DateTime? quando}) {
    if (cancelado) throw StateError('Pedido cancelado não pode avançar.');
    if (etapa == EtapaPedido.recebido) throw StateError('Este pedido já foi recebido.');
    final prox = EtapaPedido.values[(etapa.index + 1).clamp(0, EtapaPedido.values.length - 1)];
    return PedidoCompra(
      codigo: codigo,
      fornecedor: fornecedor,
      linhas: linhas,
      frete: frete,
      emissao: emissao,
      previsao: previsao,
      etapa: prox,
      cotacao: cotacao,
      notaFiscal: notaFiscal ?? this.notaFiscal,
      recebidoEm: prox == EtapaPedido.recebido ? (quando ?? DateTime.now()) : recebidoEm,
      aprovadoPor: prox == EtapaPedido.aprovado ? quem : aprovadoPor,
      aguardandoDiretoria: prox == EtapaPedido.emitido ? aguardandoDiretoria : false,
      cancelado: cancelado,
      motivoCancelamento: motivoCancelamento,
    );
  }

  PedidoCompra encaminharParaDiretoria() {
    if (cancelado || etapa != EtapaPedido.emitido) throw StateError('Só pedido emitido pode ser encaminhado para a diretoria.');
    return PedidoCompra(
      codigo: codigo,
      fornecedor: fornecedor,
      linhas: linhas,
      frete: frete,
      emissao: emissao,
      previsao: previsao,
      etapa: etapa,
      cotacao: cotacao,
      notaFiscal: notaFiscal,
      recebidoEm: recebidoEm,
      aprovadoPor: aprovadoPor,
      aguardandoDiretoria: true,
      cancelado: cancelado,
      motivoCancelamento: motivoCancelamento,
    );
  }

  PedidoCompra cancelar(String motivo) {
    if (cancelado) throw StateError('Este pedido já foi cancelado.');
    if (etapa == EtapaPedido.recebido) throw StateError('Pedido já recebido não pode ser cancelado.');
    return PedidoCompra(
      codigo: codigo,
      fornecedor: fornecedor,
      linhas: linhas,
      frete: frete,
      emissao: emissao,
      previsao: previsao,
      etapa: etapa,
      cotacao: cotacao,
      notaFiscal: notaFiscal,
      recebidoEm: recebidoEm,
      aprovadoPor: aprovadoPor,
      aguardandoDiretoria: false,
      cancelado: true,
      motivoCancelamento: motivo.trim(),
    );
  }
}

/// Regras de compra da empresa (com login, vêm de compras.parametros).
abstract final class RegrasCompra {
  /// Acima disso, o pedido precisa da aprovação da diretoria.
  static double alcadaDiretoria = 5000.0;

  /// Acima disso, a compra precisa de 3 cotações.
  static double exigeTresCotacoes = 1500.0;

  static bool precisaDiretoria(PedidoCompra p) => p.total > alcadaDiretoria;
}

/// Uma compra de um item: quando, de quem e por quanto.
typedef CompraDoItem = ({DateTime data, String fornecedor, double preco, double quantidade, String pedido});

/// Histórico de preço de um item, montado dos pedidos de compra.
@immutable
class HistoricoPreco {
  const HistoricoPreco({required this.item, required this.compras});
  final String item;

  /// Da mais nova para a mais antiga.
  final List<CompraDoItem> compras;

  double get ultimo => compras.first.preco;
  double get menor => compras.map((c) => c.preco).reduce((a, b) => a < b ? a : b);
  double get maior => compras.map((c) => c.preco).reduce((a, b) => a > b ? a : b);

  /// Variação do último preço contra a compra anterior (0,1 = subiu 10%).
  double? get variacao => compras.length < 2 || compras[1].preco == 0 ? null : compras.first.preco / compras[1].preco - 1;

  /// Menor preço pago a cada fornecedor.
  Map<String, double> get melhorPorFornecedor {
    final m = <String, double>{};
    for (final c in compras) {
      if (!m.containsKey(c.fornecedor) || c.preco < m[c.fornecedor]!) m[c.fornecedor] = c.preco;
    }
    return m;
  }

  /// Junta as linhas de todos os pedidos por item.
  static List<HistoricoPreco> dosPedidos(Iterable<PedidoCompra> pedidos) {
    final porItem = <String, List<CompraDoItem>>{};
    for (final p in pedidos) {
      if (p.cancelado) continue;
      for (final l in p.linhas) {
        porItem.putIfAbsent(l.item, () => []).add((data: p.emissao, fornecedor: p.fornecedor, preco: l.preco, quantidade: l.quantidade, pedido: p.codigo));
      }
    }
    return [
      for (final e in porItem.entries) HistoricoPreco(item: e.key, compras: e.value..sort((a, b) => b.data.compareTo(a.data))),
    ];
  }
}
