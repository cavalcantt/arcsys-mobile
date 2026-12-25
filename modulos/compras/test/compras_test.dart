import 'package:cadastros/cadastros.dart';
import 'package:compras/compras.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  ProviderContainer criar({Cargo cargo = Cargo.comprador}) {
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15))]);
    c.read(usuarioProvider.notifier).entrar(Usuario(nome: 'Teste', cargo: cargo, modulos: const {ModuloId.compras}));
    addTearDown(c.dispose);
    return c;
  }

  /// O lote e a validade que quem recebe leria na embalagem.
  Map<String, LoteRecebido> conferidos(ProviderContainer c, PedidoCompra p) {
    final cad = c.read(cadastrosProvider);
    return {
      for (final l in p.linhas)
        if (cad.item(l.item)?.controle == ControleItem.loteValidade) l.item: (lote: 'L-${l.item}', validade: DateTime(2027, 6, 30)),
    };
  }

  test('cotação escolhe o menor preço por item e calcula a economia', () {
    final c = Cotacao(
      codigo: 'C1',
      data: _d,
      itens: const [(item: 'A', quantidade: 10), (item: 'B', quantidade: 2)],
      propostas: const [
        Proposta(fornecedor: 'F1', prazoDias: 1, precos: {'A': 10, 'B': 50}),
        Proposta(fornecedor: 'F2', prazoDias: 1, precos: {'A': 8, 'B': 60}),
      ],
    );
    expect(c.vencedores(), {'A': 'F2', 'B': 'F1'});
    expect(c.totalVencedor(), 180);
    expect(c.economia(), 10 + 10);
    expect(c.temTresPropostas, isFalse);
  });

  test('pedido acima da alçada só a diretoria aprova', () {
    final c = criar();
    final p = c.read(pedidosProvider.notifier).emitir(fornecedor: 'F001', linhas: const [(item: '1', quantidade: 3, preco: 2800)]);
    expect(c.read(pedidosProvider.notifier).podeAprovar(p), isFalse);
    expect(() => c.read(pedidosProvider.notifier).avancar(p.codigo), throwsStateError);
    final d = criar(cargo: Cargo.diretoria);
    final p2 = d.read(pedidosProvider.notifier).emitir(fornecedor: 'F001', linhas: const [(item: '1', quantidade: 3, preco: 2800)]);
    d.read(pedidosProvider.notifier).avancar(p2.codigo);
    expect(d.read(pedidosProvider).firstWhere((x) => x.codigo == p2.codigo).etapa, EtapaPedido.aprovado);
  });

  test('receber publica o evento para o estoque e o financeiro', () {
    final c = criar();
    final enviado = c.read(pedidosProvider).firstWhere((p) => p.etapa == EtapaPedido.enviado);
    final lotes = conferidos(c, enviado);
    c.read(pedidosProvider.notifier).receber(enviado.codigo, notaFiscal: 'NF 1', lotes: lotes);
    final e = c.read(integracaoProvider).single as RecebimentoCompra;
    expect(e.pedido, enviado.codigo);
    expect(e.total, closeTo(enviado.total, 1e-6));
    expect(c.read(pedidosProvider).firstWhere((p) => p.codigo == enviado.codigo).etapa, EtapaPedido.recebido);
    // o lote e a validade seguem para o estoque como foram lidos
    for (final i in e.itens.where((i) => lotes.containsKey(i.codigo))) {
      expect(i.lote, lotes[i.codigo]!.lote);
      expect(i.validade, lotes[i.codigo]!.validade);
    }
  });

  test('não recebe material controlado sem o lote e a validade da embalagem', () {
    final c = criar();
    final enviado = c.read(pedidosProvider).firstWhere((p) => p.etapa == EtapaPedido.enviado);
    expect(conferidos(c, enviado), isNotEmpty, reason: 'o pedido precisa ter item controlado para o teste valer');
    expect(() => c.read(pedidosProvider.notifier).receber(enviado.codigo, notaFiscal: 'NF 1'), throwsStateError);
    expect(c.read(integracaoProvider), isEmpty);
    expect(c.read(pedidosProvider).firstWhere((p) => p.codigo == enviado.codigo).etapa, EtapaPedido.enviado);
  });

  test('não recebe sem a nota fiscal', () {
    final c = criar();
    final enviado = c.read(pedidosProvider).firstWhere((p) => p.etapa == EtapaPedido.enviado);
    expect(() => c.read(pedidosProvider.notifier).receber(enviado.codigo, notaFiscal: '  ', lotes: conferidos(c, enviado)), throwsStateError);
  });

  test('requisição vira cotação e a cotação fechada vira pedido', () {
    final c = criar();
    final r = c.read(requisicoesProvider.notifier).criar(setor: 'CER', itens: const [(item: '23', quantidade: 40)]);
    final cot = c.read(requisicoesProvider.notifier).cotar(r.codigo);
    expect(cot.propostas, isNotEmpty);
    expect(cot.propostas.every((p) => !p.respondida), isTrue, reason: 'a cotação nasce aguardando as respostas');
    // a resposta do fornecedor chega pelo WhatsApp e é lançada na cotação
    c.read(cotacoesProvider.notifier).registrarResposta(cot.codigo, cot.propostas.first.fornecedor, precos: {'23': 12.5}, prazoDias: 3);
    final pedidos = c.read(cotacoesProvider.notifier).fechar(cot.codigo);
    expect(pedidos, isNotEmpty);
    expect(c.read(requisicoesProvider).firstWhere((x) => x.codigo == r.codigo).situacao, SituacaoRequisicao.atendida);
  });

  test('solicitação guarda a empresa (CNPJ) e a origem, e não perde nada ao mudar de situação', () {
    final c = criar();
    final r = c.read(requisicoesProvider.notifier).criar(setor: 'CER', empresa: 'E03', itens: const [(item: '23', quantidade: 5)]);
    expect(r.origem, OrigemRequisicao.setor);
    c.read(requisicoesProvider.notifier).cotar(r.codigo);
    final depois = c.read(requisicoesProvider).firstWhere((x) => x.codigo == r.codigo);
    expect(depois.empresa, 'E03');
    expect(depois.origem, OrigemRequisicao.setor);
  });

  test('solicitação pode ser aceita ou devolvida com motivo', () {
    final c = criar();
    final r = c.read(requisicoesProvider.notifier).criar(setor: 'CER', itens: const [(item: '23', quantidade: 5)]);
    c.read(requisicoesProvider.notifier).aceitar(r.codigo);
    expect(c.read(requisicoesProvider).firstWhere((x) => x.codigo == r.codigo).situacao, SituacaoRequisicao.aceita);
    expect(() => c.read(requisicoesProvider.notifier).devolver(r.codigo, 'nao'), throwsArgumentError);
    c.read(requisicoesProvider.notifier).devolver(r.codigo, 'Ainda há saldo no depósito da filial.');
    final dev = c.read(requisicoesProvider).firstWhere((x) => x.codigo == r.codigo);
    expect(dev.situacao, SituacaoRequisicao.devolvida);
    expect(dev.motivoDaDevolucao, 'Ainda há saldo no depósito da filial.');
  });

  test('histórico de preço: último, menor, maior e quanto subiu', () {
    PedidoCompra p(String cod, String forn, DateTime d, double preco, {bool cancelado = false}) =>
        PedidoCompra(codigo: cod, fornecedor: forn, linhas: [(item: '23', quantidade: 10, preco: preco)], emissao: d, previsao: d, cancelado: cancelado);
    final h = HistoricoPreco.dosPedidos([
      p('A', 'F001', DateTime(2026, 9), 10),
      p('B', 'F002', DateTime(2026, 11), 12),
      p('C', 'F001', DateTime(2026, 10), 9),
      p('D', 'F003', DateTime(2026, 12), 1, cancelado: true),
    ]).single;
    expect(h.ultimo, 12);
    expect(h.menor, 9);
    expect(h.maior, 12);
    expect(h.variacao, closeTo(12 / 9 - 1, 1e-9));
    expect(h.melhorPorFornecedor, {'F002': 12, 'F001': 9});
  });

  test('desempate em vencedores() usa menor prazoDias', () {
    final c = Cotacao(
      codigo: 'C-EMP',
      data: _d,
      itens: const [(item: 'A', quantidade: 5)],
      propostas: const [
        Proposta(fornecedor: 'LENTO', prazoDias: 7, precos: {'A': 10}),
        Proposta(fornecedor: 'RAPIDO', prazoDias: 2, precos: {'A': 10}),
      ],
    );
    expect(c.vencedores()['A'], 'RAPIDO');
  });

  test('frete entra no total e na alçada da diretoria', () {
    final c = criar(cargo: Cargo.comprador);
    final p = c.read(pedidosProvider.notifier).emitir(
      fornecedor: 'F001',
      linhas: const [(item: '1', quantidade: 1, preco: 4800)],
      frete: 400,
    );
    expect(p.total, 5200);
    expect(c.read(pedidosProvider.notifier).podeAprovar(p), isFalse);
    expect(() => c.read(pedidosProvider.notifier).avancar(p.codigo), throwsStateError);
  });

  test('CotacoesNotifier valida 0 fornecedores, NaN, fechamento duplo e justificativa', () {
    final c = criar();
    final cn = c.read(cotacoesProvider.notifier);
    expect(() => cn.criar(itens: const [(item: '23', quantidade: 5)], fornecedores: const []), throwsArgumentError);

    final cot = cn.criar(itens: const [(item: '1', quantidade: 3)], fornecedores: const ['F001', 'F002']);
    expect(() => cn.registrarResposta(cot.codigo, 'F001', precos: const {'1': double.nan}, prazoDias: 2), throwsArgumentError);
    cn.registrarResposta(cot.codigo, 'F001', precos: const {'1': 2000}, prazoDias: 5);
    cn.registrarResposta(cot.codigo, 'F002', precos: const {'1': 2200}, prazoDias: 2);
    expect(
      () => cn.fechar(cot.codigo),
      throwsArgumentError,
      reason: 'menos de 3 respostas acima do limite exige justificativa',
    );
    cn.fechar(cot.codigo, justificativa: 'Apenas dois fornecedores disponíveis no prazo.');
    expect(() => cn.fechar(cot.codigo), throwsStateError);
  });

  test('recebimento parcial com qtd 0 não exige lote/validade', () {
    final c = criar();
    final enviado = c.read(pedidosProvider).firstWhere((p) => p.etapa == EtapaPedido.enviado);
    final zeros = {for (final l in enviado.linhas) l.item: 0.0};
    expect(() => c.read(pedidosProvider.notifier).receber(enviado.codigo, notaFiscal: 'NF 2', quantidades: zeros), throwsStateError);

    final cad = c.read(cadastrosProvider);
    final controlado = enviado.linhas.firstWhere((l) => cad.item(l.item)?.controle == ControleItem.loteValidade);
    final outro = enviado.linhas.where((l) => l.item != controlado.item).firstOrNull;
    if (outro != null) {
      final parciais = {for (final l in enviado.linhas) l.item: l.item == controlado.item ? 0.0 : l.quantidade};
      final lotesSemControlado = {
        for (final l in enviado.linhas)
          if (l.item != controlado.item && cad.item(l.item)?.controle == ControleItem.loteValidade) l.item: (lote: 'L-OK', validade: DateTime(2027, 8, 1)),
      };
      c.read(pedidosProvider.notifier).receber(enviado.codigo, notaFiscal: 'NF PARCIAL', quantidades: parciais, lotes: lotesSemControlado);
      final e = c.read(integracaoProvider).single as RecebimentoCompra;
      expect(e.itens.any((i) => i.codigo == controlado.item), isFalse);
    }
  });

  test('RequisicoesNotifier: reenviar volta para aguardandoAnalise', () {
    final c = criar();
    final rn = c.read(requisicoesProvider.notifier);
    final r = rn.criar(setor: 'CER', itens: const [(item: '23', quantidade: 3)]);
    rn.devolver(r.codigo, 'Falta justificativa de uso.');
    expect(c.read(requisicoesProvider).firstWhere((x) => x.codigo == r.codigo).situacao, SituacaoRequisicao.devolvida);
    rn.reenviar(r.codigo, motivo: 'Justificativa atualizada pelo setor.', itens: const [(item: '23', quantidade: 4)]);
    expect(c.read(requisicoesProvider).firstWhere((x) => x.codigo == r.codigo).situacao, SituacaoRequisicao.aguardandoAnalise);
    expect(() => rn.reenviar(r.codigo, motivo: 'Tentativa inválida de reenvio.', itens: const [(item: '23', quantidade: 4)]), throwsStateError);
  });
}

final _d = DateTime(2026, 11, 27);
