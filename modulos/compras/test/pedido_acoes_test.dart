import 'package:compras/compras.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PedidoCompra pedidoBase({EtapaPedido etapa = EtapaPedido.emitido, double preco = 6000}) => PedidoCompra(
    codigo: 'PC-0001',
    fornecedor: '1',
    linhas: [(item: '10', quantidade: 1, preco: preco)],
    emissao: DateTime(2026, 1, 10),
    previsao: DateTime(2026, 1, 15),
    etapa: etapa,
  );

  test('encaminharParaDiretoria marca aguardandoDiretoria em pedido emitido', () {
    final p = pedidoBase().encaminharParaDiretoria();
    expect(p.aguardandoDiretoria, isTrue);
    expect(p.etapa, EtapaPedido.emitido);
  });

  test('cancelar marca cancelado e impede novo avanço', () {
    final p = pedidoBase().cancelar('Fornecedor sem estoque para o prazo');
    expect(p.cancelado, isTrue);
    expect(p.aguardandoDiretoria, isFalse);
    expect(p.motivoCancelamento, 'Fornecedor sem estoque para o prazo');
    expect(() => p.avancar(), throwsStateError);
  });

  test('não permite cancelar pedido já recebido', () {
    final p = pedidoBase(etapa: EtapaPedido.recebido);
    expect(() => p.cancelar('Tentativa após recebimento'), throwsStateError);
  });
}
