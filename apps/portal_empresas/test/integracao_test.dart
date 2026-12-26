import 'package:cadastros/cadastros.dart';
import 'package:compras/compras.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';
import 'package:portal_empresas/integracoes.dart';

void main() {
  ProviderContainer criar() {
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes]);
    c.read(usuarioProvider.notifier).entrar(const Usuario(nome: 'Patrícia Gomes', cargo: Cargo.comprador, modulos: {ModuloId.compras, ModuloId.almoxarifado}));
    addTearDown(c.dispose);
    return c;
  }

  /// O lote e a validade que quem confere a nota leria na embalagem.
  Map<String, LoteRecebido> conferidos(ProviderContainer c, PedidoCompra p) {
    final cad = c.read(cadastrosProvider);
    return {
      for (final l in p.linhas)
        if (cad.item(l.item)?.controle == ControleItem.loteValidade) l.item: (lote: 'L-${l.item}', validade: DateTime(2027, 6, 30)),
    };
  }

  test('receber o pedido em Compras dá entrada no Estoque com o preço do pedido', () {
    final c = criar();
    final pedido = c.read(pedidosProvider).firstWhere((p) => p.codigo == 'PC-0417');
    final antes = c.read(motorProvider).saldoItem('1');
    final lotes = conferidos(c, pedido);
    c.read(pedidosProvider.notifier).receber(pedido.codigo, notaFiscal: 'NF 777', lotes: lotes);
    final motor = c.read(motorProvider);
    expect(motor.saldoItem('1'), antes + 5);
    expect(motor.movimentos.any((m) => m.documento?.contains('PC-0417') ?? false), isTrue);
    // o lote que chegou é o da embalagem, não um inventado com o número da nota
    for (final item in lotes.keys) {
      final entrada = motor.movimentos.lastWhere((m) => m.item == item && (m.documento?.contains('PC-0417') ?? false));
      expect(entrada.lote, lotes[item]!.lote);
      expect(entrada.validade, lotes[item]!.validade);
      expect(motor.saldoLote(item, 'ALM', lotes[item]!.lote), greaterThan(0));
    }
  });

  test('recebimento de material controlado sem lote não vira saldo no Estoque', () {
    final c = criar();
    final controlado = c.read(cadastrosProvider).itens.firstWhere((i) => i.controle == ControleItem.loteValidade);
    final antes = c.read(motorProvider).saldoItem(controlado.codigo);
    // um evento torto (vindo de fora da tela de receber) não pode virar
    // estoque com validade em branco: o domínio recusa e o saldo não muda
    c.read(integracaoProvider.notifier).publicar(
      RecebimentoCompra(
        quando: DateTime(2026, 11, 27, 16),
        quem: 'Teste',
        pedido: 'PC-TORTO',
        fornecedor: 'F001',
        localDestino: 'ALM',
        notaFiscal: 'NF 999',
        vencimento: DateTime(2026, 12, 27),
        itens: [ItemEvento(codigo: controlado.codigo, quantidade: 10, custoUnitario: 5)],
      ),
    );
    expect(c.read(motorProvider).saldoItem(controlado.codigo), antes);
    expect(c.read(motorProvider).movimentos.any((m) => m.documento?.contains('PC-TORTO') ?? false), isFalse);
  });

  test('o Estoque manda para Compras o que está abaixo do mínimo', () {
    final c = criar();
    final necessidades = c.read(necessidadesCompraProvider);
    expect(necessidades, isNotEmpty);
    final r = c.read(requisicoesProvider.notifier).gerarDasSugestoes(necessidades);
    expect(r?.automatica, isTrue);
  });
}
