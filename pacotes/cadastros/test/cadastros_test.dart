import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ProviderContainer criar() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test('o código é número sequencial; a referência antiga não pode repetir', () {
    final c = criar();
    final n = c.read(cadastrosProvider.notifier);
    final a = n.cadastrarItem(descricao: 'urna  teste 1 m', categoria: CatalogoDemo.urnas, unidade: 'un');
    expect(a.codigo, '43');
    expect(a.numero, 43);
    expect(a.descricao, 'Urna teste 1m');
    final b = n.cadastrarItem(referencia: 'ABC-1', descricao: 'Outro item', categoria: CatalogoDemo.urnas, unidade: 'un');
    expect(b.codigo, '44');
    expect(() => n.cadastrarItem(referencia: 'ABC-1', descricao: 'Repetido', categoria: CatalogoDemo.urnas, unidade: 'un'), throwsArgumentError);
    expect(RegrasCadastro.corresponde(c.read(cadastrosProvider).item('4')!, '4'), isTrue);
    expect(RegrasCadastro.corresponde(c.read(cadastrosProvider).item('14')!, '4'), isFalse);
    expect(() => n.cadastrarItem(descricao: 'Mínimo maior', categoria: CatalogoDemo.urnas, unidade: 'un', minimo: 10, maximo: 5), throwsArgumentError);
  });

  test('inativar mantém o item no cadastro', () {
    final c = criar();
    c.read(cadastrosProvider.notifier).alternarItem('1');
    expect(c.read(cadastrosProvider).item('1')!.ativo, isFalse);
  });

  test('categoria nova com prefixo válido e renomear atualiza os itens', () {
    final c = criar();
    final n = c.read(cadastrosProvider.notifier);
    n.salvarCategoria(const CategoriaItem(prefixo: 'mer', nome: 'Merenda', icone: Icons.restaurant_outlined), nova: true);
    expect(c.read(cadastrosProvider).categoria('MER'), isNotNull);
    expect(() => n.salvarCategoria(const CategoriaItem(prefixo: 'X', nome: 'Curto', icone: Icons.abc), nova: true), throwsArgumentError);
    n.salvarCategoria(const CategoriaItem(prefixo: 'URN', nome: 'Caixões', icone: Icons.inventory_rounded));
    expect(c.read(cadastrosProvider).item('1')!.categoria.nome, 'Caixões');
  });

  test('local com prateleiras gera os endereços', () {
    final c = criar();
    c.read(cadastrosProvider.notifier).salvarLocal(const LocalEstoque(codigo: 'esc1', nome: 'Escola 1', tipo: TipoLocal.unidade, corredores: ['A', 'B'], niveis: 3), nova: true);
    final l = c.read(cadastrosProvider).local('ESC1')!;
    expect(l.enderecos, ['A-1', 'A-2', 'A-3', 'B-1', 'B-2', 'B-3']);
  });

  test('validação de item na edição, unidade case-insensitive e preservação de código/observação', () {
    final c = criar();
    final n = c.read(cadastrosProvider.notifier);
    expect(c.read(cadastrosProvider).unidade('UN'), isNotNull);
    expect(c.read(cadastrosProvider).unidade('un'), isNotNull);

    expect(() => n.cadastrarItem(descricao: 'Negativo', categoria: CatalogoDemo.urnas, unidade: 'un', minimo: -1), throwsArgumentError);
    expect(() => n.cadastrarItem(descricao: 'NaN', categoria: CatalogoDemo.urnas, unidade: 'un', minimo: double.nan), throwsArgumentError);

    final criado = n.cadastrarItem(
      descricao: 'Equipamento teste',
      categoria: CatalogoDemo.urnas,
      unidade: 'un',
      minimo: 2,
      maximo: 10,
      observacao: 'Obs original',
    );
    final alterado = criado.copyWith(descricao: 'Equipamento atualizado');
    n.atualizarItem(alterado);
    final lido = c.read(cadastrosProvider).item(criado.codigo)!;
    expect(lido.descricao, 'Equipamento atualizado');
    expect(lido.observacao, 'Obs original');

    expect(() => n.atualizarItem(lido.copyWith(minimo: 20, maximo: 5)), throwsArgumentError);
    expect(() => n.atualizarItem(lido.copyWith(maximo: double.infinity)), throwsArgumentError);
  });

  test('fornecedor: CNPJ duplicado com/sem máscara, prazo negativo e próximo código', () {
    final c = criar();
    final n = c.read(cadastrosProvider.notifier);
    final prox = n.proximoCodigoFornecedor();
    expect(prox.startsWith('F'), isTrue);

    expect(
      () => n.cadastrarFornecedor(Fornecedor(codigo: prox, razaoSocial: 'Fornecedor X', nomeFantasia: 'Forn X', cnpj: '11.222.333/0001-81', cidade: 'Araçatuba', categorias: const {'MAT'}, prazoEntregaDias: -2, pontualidade: 0.9)),
      throwsArgumentError,
    );
    n.cadastrarFornecedor(Fornecedor(codigo: prox, razaoSocial: 'Fornecedor Teste LTDA', nomeFantasia: 'Forn Teste', cnpj: '11.222.333/0001-81', cidade: 'Araçatuba', categorias: const {'MAT'}, prazoEntregaDias: 3, pontualidade: 0.9));
    expect(
      () => n.cadastrarFornecedor(Fornecedor(codigo: n.proximoCodigoFornecedor(), razaoSocial: 'Fornecedor Duplicado', nomeFantasia: 'Forn Dup', cnpj: '11222333000181', cidade: 'Araçatuba', categorias: const {'MAT'}, prazoEntregaDias: 2, pontualidade: 0.9)),
      throwsArgumentError,
    );
  });

  test('RegrasCadastro.cnpjValido e EmpresasGrupoNotifier.salvarPessoa', () {
    expect(RegrasCadastro.cnpjValido('11.222.333/0001-81'), isTrue);
    expect(RegrasCadastro.cnpjValido('11.111.111/1111-11'), isFalse);
    expect(RegrasCadastro.cnpjValido('12.345.678/0001-00'), isFalse);

    final c = criar();
    final n = c.read(empresasGrupoProvider.notifier);
    expect(() => n.salvarPessoa(const PessoaGrupo(codigo: 'P999', nome: 'A', empresa: 'INVALIDA')), throwsArgumentError);
  });
}
