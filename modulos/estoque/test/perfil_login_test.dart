import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  group('normalizarLoginBanco', () {
    test('completa login sem arroba com @cardassi.com', () {
      expect(normalizarLoginBanco('joao.silva'), 'joao.silva@cardassi.com');
      expect(normalizarLoginBanco('  MARIA.SOUZA  '), 'maria.souza@cardassi.com');
    });

    test('preserva e-mail completo quando já informado', () {
      expect(normalizarLoginBanco('teste@outraempresa.com.br'), 'teste@outraempresa.com.br');
    });
  });

  group('Separação Gestor vs Operador (perfilDoCargo)', () {
    test('somente cargos de gestão entram em PerfilCelular.gestao', () {
      expect(perfilDoCargo(Cargo.diretoria), PerfilCelular.gestao);
      expect(perfilDoCargo(Cargo.gerente), PerfilCelular.gestao);
      expect(perfilDoCargo(Cargo.administrador), PerfilCelular.gestao);
    });

    test('demais cargos e nulo ficam restritos a PerfilCelular.operacao', () {
      for (final c in [Cargo.almoxarife, Cargo.operacional, Cargo.motorista, Cargo.tecnicoManutencao, Cargo.comprador, Cargo.analistaFinanceiro, Cargo.analistaRh, null]) {
        expect(perfilDoCargo(c), PerfilCelular.operacao, reason: 'Cargo $c não pode herdar visão de gestão');
      }
    });

    test('diferencia execução direta de estoque (almoxarife vs operacional)', () {
      expect(podeExecutarEstoqueDireto(Cargo.almoxarife), isTrue);
      expect(podeExecutarEstoqueDireto(Cargo.operacional), isFalse);
      expect(podeExecutarEstoqueDireto(Cargo.analistaRh), isFalse);
    });
  });

  group('Crachá QR/NFC com ID numérico do banco', () {
    test('GrupoEmpresas.pessoa reconhece PES:P001, P001 e 1 para pessoa com codigo 1', () {
      const grupo = GrupoEmpresas(
        pontosApoio: ['Central'],
        empresas: [],
        pessoas: [PessoaGrupo(codigo: '1', nome: 'Ana Paula', empresa: '10')],
      );
      expect(grupo.pessoa('1')?.nome, 'Ana Paula');
      expect(grupo.pessoa('P001')?.nome, 'Ana Paula');
      expect(grupo.pessoa('PES:P001')?.nome, 'Ana Paula');
      expect(grupo.pessoa('001')?.nome, 'Ana Paula');
    });
  });
}
