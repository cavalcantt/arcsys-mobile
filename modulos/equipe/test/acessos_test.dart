import 'package:equipe/equipe.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

TelaModulo _tela(String caminho, Set<Cargo>? cargos) => TelaModulo(caminho: caminho, titulo: caminho, icone: const IconData(0), cargos: cargos, construir: (_) => const SizedBox());

void main() {
  final painel = _tela('/estoque', {Cargo.diretoria, Cargo.almoxarife});
  final kits = _tela('/estoque/kits', {Cargo.diretoria});
  final telas = [painel, kits];
  const marcos = Profissional(codigo: '9', nome: 'Marcos Lima', cargo: Cargo.almoxarife, modulos: {ModuloId.almoxarifado});

  test('a exceção da pessoa vale por cima do cargo', () {
    expect(RegrasAcesso.pessoaVe(kits, marcos, const {}), isFalse);
    final comKits = marcos.copyWith(telasExtras: {'/estoque/kits'}, telasOcultas: {'/estoque'});
    expect(RegrasAcesso.pessoaVe(kits, comKits, const {}), isTrue);
    expect(RegrasAcesso.pessoaVe(painel, comKits, const {}), isFalse);

    final u = RegrasAcesso.usuarioDe(comKits, telas, const {});
    expect(u.podeVer(kits), isTrue);
    expect(u.podeVer(painel), isFalse);
  });

  test('mudar o padrão do cargo vale para todos do cargo', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(regrasCargoProvider.notifier).alternar(kits, Cargo.almoxarife);
    final regras = c.read(regrasCargoProvider);
    expect(RegrasAcesso.cargoVe(kits, Cargo.almoxarife, regras), isTrue);
    expect(RegrasAcesso.cargoVe(kits, Cargo.diretoria, regras), isTrue, reason: 'quem já via continua vendo');
    expect(RegrasAcesso.usuarioDe(marcos, telas, regras).podeVer(kits), isTrue);

    c.read(regrasCargoProvider.notifier).restaurar('/estoque/kits');
    expect(RegrasAcesso.usuarioDe(marcos, telas, c.read(regrasCargoProvider)).podeVer(kits), isFalse);
  });

  test('cadastro: Guilherme é o padrão; nome, CPF e módulos são conferidos', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final n = c.read(profissionaisProvider.notifier);
    expect(c.read(profissionaisProvider).first.nome, 'Guilherme Cardassi');
    expect(n.proximoCodigo(), '8');

    expect(() => n.salvar(const Profissional(codigo: '8', nome: 'Al', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado})), throwsArgumentError);
    expect(() => n.salvar(const Profissional(codigo: '8', nome: 'Ana Souza', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado}, cpf: '111.111.111-11')), throwsArgumentError);
    expect(() => n.salvar(const Profissional(codigo: '8', nome: 'Ana Souza', cargo: Cargo.operacional, modulos: {})), throwsArgumentError);
    expect(() => n.salvar(const Profissional(codigo: '8', nome: 'Ana Souza', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado}, email: 'email-invalido')), throwsArgumentError);

    n.salvar(const Profissional(codigo: '8', nome: ' Ana Souza ', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado}, cpf: '529.982.247-25', email: 'ana@empresa.com'));
    expect(c.read(profissionaisProvider).last.nome, 'Ana Souza');
    expect(
      () => n.salvar(const Profissional(codigo: '9', nome: 'Outra Pessoa', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado}, cpf: '52998224725')),
      throwsArgumentError,
      reason: 'CPF repetido',
    );
    expect(
      () => n.salvar(const Profissional(codigo: '9', nome: 'Outra Pessoa', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado}, email: 'ANA@EMPRESA.COM')),
      throwsArgumentError,
      reason: 'E-mail repetido',
    );

    n.alternar('8');
    expect(c.read(profissionaisProvider).last.ativo, isFalse);
  });

  test('cargosEmpresa inclui cargos financeiros, RH, manutenção e motorista', () {
    expect(cargosEmpresa, containsAll([
      Cargo.analistaFinanceiro,
      Cargo.analistaRh,
      Cargo.tecnicoManutencao,
      Cargo.motorista,
    ]));
  });

  test('profissionaisDoBanco e regrasTelasDoBanco convertem linhas do Supabase', () {
    final lista = profissionaisDoBanco(
      funcionarios: const [
        {'cod_funcionario': 10, 'nome': 'Fernanda Rocha', 'cod_cargo': 2, 'cod_setor': 5, 'email': 'fernanda@arcsys.arcsys', 'ativo': true},
      ],
      cargos: const [
        {'cod_cargo': 2, 'perfil': 'comprador'},
      ],
      excecoes: const [
        {'cod_funcionario': 10, 'rota': '/estoque/relatorios', 'liberada': true},
        {'cod_funcionario': 10, 'rota': '/compras/painel', 'liberada': false},
      ],
      contratados: const {ModuloId.almoxarifado, ModuloId.compras, ModuloId.equipe},
    );
    expect(lista.single.codigo, '10');
    expect(lista.single.cargo, Cargo.comprador);
    expect(lista.single.telasExtras, {'/estoque/relatorios'});
    expect(lista.single.telasOcultas, {'/compras/painel'});

    final regras = regrasTelasDoBanco(const [
      {'rota': '/estoque/mapa', 'perfis': ['diretoria', 'almoxarife']},
    ]);
    expect(regras['/estoque/mapa'], {Cargo.diretoria, Cargo.almoxarife});
  });
}
