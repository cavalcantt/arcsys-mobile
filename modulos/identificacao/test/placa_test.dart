import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:identificacao/identificacao.dart';
import 'package:nucleo/nucleo.dart';

final _acoes = [
  AcaoPlaca(id: 'estoque.entrada', rotulo: 'Entrada', descricao: '', icone: Icons.south_west, prefixo: 'EST', rota: (l, e, p) => '/estoque/operacao?tipo=entrada&local=$l'),
  AcaoPlaca(id: 'estoque.saida', rotulo: 'Saída', descricao: '', icone: Icons.north_east, prefixo: 'EST', rota: (l, e, p) => '/estoque/operacao?tipo=saida&local=$l'),
];

void main() {
  test('código numérico simples sequencial e link estável', () {
    final hoje = DateTime(2026, 11, 27);
    final ps = [Placa(codigo: 'EST-0007', acao: 'x', local: 'ALM', criadaEm: hoje), Placa(codigo: '2', acao: 'x', local: 'ALM', criadaEm: hoje)];
    expect(RegrasPlaca.proximoCodigo('EST', ps), '8');
    expect(RegrasPlaca.proximoCodigo('VEI', ps), '8');
    expect(RegrasPlaca.proximoCodigo('EST', const []), '1');
    expect(RegrasPlaca.link('https://arcsys-mobile.web.app/', '1'), 'https://arcsys-mobile.web.app/i/1');
    expect(RegrasPlaca.codigoDoLink('https://arcsys-mobile.web.app/i/1'), '1');
    expect(RegrasPlaca.codigoDoLink('https://arcsys-mobile.web.app/i/est-0002?origem=qr#topo'), 'EST-0002');
    expect(RegrasPlaca.codigoDoLink('https://outra.coisa/x'), isNull);
  });

  test('conjunto de placas, leitura contada, semUso, alternar, excluir e limpar nome/endereço', () {
    final hoje = DateTime(2026, 11, 27);
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(hoje), acoesPlacaProvider.overrideWithValue(_acoes)]);
    addTearDown(c.dispose);
    final n = c.read(placasProvider.notifier);
    final novas = n.criarConjunto(local: 'DEP', endereco: 'E-1', acoes: ['estoque.entrada', 'estoque.saida']);
    expect(novas.map((p) => p.codigo), ['8', '9']);
    n.alterar('8', acao: 'estoque.saida', nome: 'Placa Temp');
    expect(c.read(placasProvider).firstWhere((p) => p.codigo == '8').acao, 'estoque.saida');
    expect(c.read(placasProvider).firstWhere((p) => p.codigo == '8').nome, 'Placa Temp');
    n.alterar('8', semEndereco: true, nome: '  ');
    final limpa = c.read(placasProvider).firstWhere((p) => p.codigo == '8');
    expect(limpa.endereco, isNull);
    expect(limpa.nome, isNull);

    expect(() => n.criar(acao: 'nao.existe', local: 'ALM'), throwsArgumentError);
    n.registrarLeitura('8', quem: 'Teste');
    final lida = c.read(placasProvider).firstWhere((p) => p.codigo == '8');
    expect(lida.leituras, 1);
    expect(lida.ultimoLeitor, 'Teste');

    expect(RegrasPlaca.semUso(c.read(placasProvider), hoje).map((p) => p.codigo), containsAll(['EST-0006', 'EST-0007']));
    n.alternar('8');
    expect(c.read(placasProvider).firstWhere((p) => p.codigo == '8').ativa, isFalse);
    n.excluir('8');
    expect(c.read(placasProvider).any((p) => p.codigo == '8'), isFalse);
  });
}
