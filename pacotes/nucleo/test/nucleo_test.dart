import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

TelaModulo _tela(String caminho, Set<Cargo>? cargos) => TelaModulo(
      caminho: caminho,
      titulo: caminho,
      icone: const IconData(0),
      cargos: cargos,
      construir: (_) => const SizedBox(),
    );

void main() {
  group('Usuario', () {
    test('primeiroNome e iniciais lidam com vazio, espaços, 1 e várias palavras', () {
      const vazio = Usuario(nome: '', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado});
      expect(vazio.primeiroNome, '');
      expect(vazio.iniciais, '?');

      const espacos = Usuario(nome: '   ', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado});
      expect(espacos.primeiroNome, '');
      expect(espacos.iniciais, '?');

      const um = Usuario(nome: '  Ana  ', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado});
      expect(um.primeiroNome, 'Ana');
      expect(um.iniciais, 'A');

      const varios = Usuario(nome: '  Guilherme   Cardassi  ', cargo: Cargo.diretoria, modulos: {ModuloId.almoxarifado});
      expect(varios.primeiroNome, 'Guilherme');
      expect(varios.iniciais, 'GC');
    });

    test('podeVer respeita cargo e exceções da pessoa', () {
      final tPainel = _tela('/estoque', {Cargo.diretoria, Cargo.almoxarife});
      final tRestrita = _tela('/compras/painel', {Cargo.diretoria});
      const u = Usuario(
        nome: 'Marcos Lima',
        cargo: Cargo.operacional,
        modulos: {ModuloId.almoxarifado},
        telasExtras: {'/estoque'},
      );
      expect(u.podeVer(tPainel), isTrue);
      expect(u.podeVer(tRestrita), isFalse);
    });
  });

  group('Permissões do sistema', () {
    test('analistaFinanceiro pode ver valores e operacional não', () {
      expect(permissoesPadrao[PermissaoSistema.verValores], contains(Cargo.analistaFinanceiro));
      expect(permissoesPadrao[PermissaoSistema.verValores], isNot(contains(Cargo.operacional)));
      expect(permissoesPadrao[PermissaoSistema.verValores], isNot(contains(Cargo.almoxarife)));

      const fin = Usuario(nome: 'Financeiro', cargo: Cargo.analistaFinanceiro, modulos: {ModuloId.almoxarifado});
      const op = Usuario(nome: 'Operador', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado});
      expect(podeFazer(fin, PermissaoSistema.verValores, permissoesPadrao), isTrue);
      expect(podeFazer(op, PermissaoSistema.verValores, permissoesPadrao), isFalse);
    });
  });
}
