import 'package:cadastros/cadastros.dart';
import 'package:estoque/src/dados/banco.dart';
import 'package:estoque/src/dados/providers.dart';
import 'package:estoque/src/dados/requisicoes.dart';
import 'package:estoque/src/dominio/enderecos.dart';
import 'package:estoque/src/dominio/movimento.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  ProviderContainer criar() {
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15))]);
    addTearDown(c.dispose);
    return c;
  }

  test('o mesmo material tem uma posição em cada local', () {
    final c = criar();
    final n = c.read(enderecosProvider.notifier);
    n.definir('7', 'ALM', 'Z-9');
    n.definir('7', 'PRE', 'Z-8');
    final e = c.read(enderecosProvider);
    expect(e.prateleiraDe('7', 'ALM'), 'Z-9');
    expect(e.prateleiraDe('7', 'PRE'), 'Z-8');
    expect(e.doItem('7').length, 2);
    expect(e.melhorPara('7', 'PRE')?.endereco, 'Z-8');
    // liberar a posição de um local não tira o material do outro
    n.tirar('7', local: 'ALM');
    expect(c.read(enderecosProvider).prateleiraDe('7', 'ALM'), isNull);
    expect(c.read(enderecosProvider).prateleiraDe('7', 'PRE'), 'Z-8');
  });

  test('uma posição guarda um material só', () {
    final c = criar();
    final n = c.read(enderecosProvider.notifier);
    n.definir('7', 'ALM', 'Z-9');
    expect(() => n.definir('8', 'ALM', 'Z-9'), throwsArgumentError);
    // repetir o mesmo material na mesma posição é só confirmar o que já está lá
    n.definir('7', 'ALM', 'Z-9');
    expect(c.read(enderecosProvider).itemEm('ALM', 'Z-9'), '7');
    expect(c.read(enderecosProvider).doItemNo('7', 'ALM')?.endereco, 'Z-9');
  });

  test('lançar pelas ações muda o motor (sem dependência circular)', () {
    final c = criar();
    final antes = c.read(motorProvider).saldoItem('23');
    c.read(acoesEstoqueProvider).saida(item: '23', local: 'ALM', quantidade: 2, setor: 'CER');
    expect(c.read(motorProvider).saldoItem('23'), antes - 2);
    expect(c.read(motorProvider).movimentos.last.tipo, TipoMovimento.saida);
  });

  test('baixar o kit de um atendimento aberto grava o custo e publica o consumo', () {
    final c = criar();
    final aberto = c.read(atendimentosProvider).firstWhere((a) => !a.kitBaixado);
    final kit = c.read(kitsProvider.notifier).kit(aberto.kit)!;
    if (kit.faltas(c.read(motorProvider), local: 'ALM', hoje: DateTime(2026, 11, 27, 15)).isNotEmpty) return;
    c.read(atendimentosProvider.notifier).baixarKit(aberto.codigo);
    final depois = c.read(atendimentosProvider).firstWhere((a) => a.codigo == aberto.codigo);
    expect(depois.kitBaixado, isTrue);
    expect(depois.custoBaixado, greaterThan(0));
  });

  test('inventário fecha e lança o ajuste da diferença', () {
    final c = criar();
    final inv = c.read(inventariosProvider.notifier).abrir('PRE');
    final item = inv.itens.first;
    final sistema = c.read(motorProvider).saldoItem(item, local: 'PRE');
    c.read(inventariosProvider.notifier).contar(inv.codigo, item, sistema + 3);
    c.read(inventariosProvider.notifier).finalizar(inv.codigo, justificativa: 'Sobra na contagem');
    expect(c.read(motorProvider).saldoItem(item, local: 'PRE'), closeTo(sistema + 3, 1e-9));
  });

  test('contagem acerta o lote, e não um saldo solto que deixa o total negativo', () {
    final c = criar();
    final motor = c.read(motorProvider);
    // um item com lote e saldo num local só
    final comLote = motor.saldos.firstWhere((s) => s.lote != null && s.quantidade > 2);
    final item = comLote.item;
    final local = comLote.local;
    final antes = motor.saldoItem(item, local: local);

    // a contagem achou 2 a menos do que o sistema
    c.read(acoesEstoqueProvider).ajustarContagem(item: item, local: local, diferenca: -2, justificativa: 'INV-TESTE: conferência');

    final depois = c.read(motorProvider);
    expect(depois.saldoItem(item, local: local), closeTo(antes - 2, 1e-9), reason: 'o total acompanha a contagem');
    // o que o motor deixa sair tem que bater com o total: era aqui que a
    // conta abria, com o lote intacto e um saldo invisível negativo
    expect(depois.disponivel(item, local, hoje: DateTime(2026, 11, 27, 15)), closeTo(depois.saldoItem(item, local: local), 1e-9));
    expect(depois.movimentos.last.lote, isNotNull, reason: 'o ajuste mira o lote');
  });

  test('a contagem não deixa nenhum lote negativo', () {
    final c = criar();
    final motor = c.read(motorProvider);
    final comLote = motor.saldos.firstWhere((s) => s.lote != null && s.quantidade > 0);
    final item = comLote.item;
    final local = comLote.local;
    // conta zero: tira tudo o que existe naquele local
    c.read(acoesEstoqueProvider).ajustarContagem(item: item, local: local, diferenca: -motor.saldoItem(item, local: local), justificativa: 'INV-TESTE: zerou');

    final depois = c.read(motorProvider);
    expect(depois.saldoItem(item, local: local), closeTo(0, 1e-9));
    for (final s in depois.saldos) {
      expect(s.quantidade, greaterThanOrEqualTo(0), reason: '${s.item}|${s.local}|${s.lote}');
    }
  });

  test('banco real ativo com catálogo vazio não quebra motor, alertas nem atendimentos', () {
    final c = criar();
    c.read(bancoAtivoProvider.notifier).definir(true);
    c.read(movimentosBancoProvider.notifier).substituir(const []);
    c.read(cadastrosProvider.notifier).substituir(const Cadastros(categorias: [], unidades: [], itens: [], fornecedores: [], locais: [], setores: []));

    expect(c.read(motorProvider).saldos, isEmpty);
    expect(c.read(alertasProvider), isEmpty);
    expect(c.read(atendimentosProvider), isEmpty);
    expect(c.read(requisicoesEstoqueProvider), isEmpty);
  });
}
