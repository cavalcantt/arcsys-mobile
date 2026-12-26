import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/equipe.dart';
import 'banco_nucleo.dart';

const _todos = {ModuloId.almoxarifado, ModuloId.identificacao, ModuloId.compras, ModuloId.patrimonio, ModuloId.servicos, ModuloId.frota, ModuloId.equipe};

/// Equipe da demonstração. Guilherme Cardassi é o usuário padrão enquanto o
/// login de verdade não entra.
const equipeDemo = [
  Profissional(codigo: '1', nome: 'Guilherme Cardassi', cargo: Cargo.diretoria, modulos: _todos, setor: 'ADM'),
  Profissional(codigo: '2', nome: 'Roberto Cardoso', cargo: Cargo.gerente, modulos: _todos, setor: 'ADM'),
  Profissional(codigo: '3', nome: 'Patrícia Gomes', cargo: Cargo.comprador, modulos: {ModuloId.compras, ModuloId.almoxarifado}, setor: 'ADM'),
  Profissional(codigo: '4', nome: 'Juliana Prado', cargo: Cargo.almoxarife, modulos: {ModuloId.almoxarifado, ModuloId.identificacao, ModuloId.patrimonio}, setor: 'PRP'),
  Profissional(codigo: '5', nome: 'Marcos Lima', cargo: Cargo.operacional, modulos: {ModuloId.almoxarifado, ModuloId.identificacao, ModuloId.servicos}, setor: 'OPE'),
  Profissional(codigo: '6', nome: 'Sérgio Almeida', cargo: Cargo.tecnicoManutencao, modulos: {ModuloId.servicos, ModuloId.identificacao, ModuloId.almoxarifado}, setor: 'OPE'),
  Profissional(codigo: '7', nome: 'Antônio Faria', cargo: Cargo.motorista, modulos: {ModuloId.frota}, setor: 'FRT'),
];

final profissionaisProvider = NotifierProvider<ProfissionaisNotifier, List<Profissional>>(ProfissionaisNotifier.new);

class ProfissionaisNotifier extends Notifier<List<Profissional>> {
  @override
  List<Profissional> build() => equipeDemo;

  String proximoCodigo() => '${state.fold(0, (m, p) => (int.tryParse(p.codigo) ?? 0) > m ? int.parse(p.codigo) : m) + 1}';

  void substituir(List<Profissional> lista) => state = lista;

  /// Novo ou alterado. Nome obrigatório; CPF e e-mail, quando informados, válidos e sem repetir.
  void salvar(Profissional p) {
    if (p.nome.trim().length < 3) throw ArgumentError('Informe o nome completo.');
    final cpf = p.cpf?.replaceAll(RegExp(r'\D'), '');
    if (cpf != null && cpf.isNotEmpty) {
      if (!RegrasAcesso.cpfValido(cpf)) throw ArgumentError('CPF inválido.');
      if (state.any((o) => o.codigo != p.codigo && o.cpf?.replaceAll(RegExp(r'\D'), '') == cpf)) throw ArgumentError('Já existe alguém com esse CPF.');
    }
    final email = p.email?.trim().toLowerCase();
    if (email != null && email.isNotEmpty) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) throw ArgumentError('E-mail inválido.');
      if (state.any((o) => o.codigo != p.codigo && o.email?.trim().toLowerCase() == email)) throw ArgumentError('Já existe alguém com esse e-mail.');
    }
    if (p.modulos.isEmpty) throw ArgumentError('Escolha pelo menos um módulo.');
    final limpo = p.copyWith(nome: p.nome.trim(), email: email == null || email.isEmpty ? null : email);
    state = state.any((o) => o.codigo == p.codigo) ? [for (final o in state) o.codigo == p.codigo ? limpo : o] : [...state, limpo];
    if (ref.read(bancoNucleoAtivoProvider)) ref.read(bancoNucleoProvider).salvarProfissional(limpo);
  }

  void alternar(String codigo) {
    state = [for (final o in state) o.codigo == codigo ? o.copyWith(ativo: !o.ativo) : o];
    final alvo = state.where((o) => o.codigo == codigo).firstOrNull;
    if (alvo != null && ref.read(bancoNucleoAtivoProvider)) {
      ref.read(bancoNucleoProvider).alternarProfissional(codigo, alvo.ativo);
    }
  }
}

/// Ajustes do padrão por cargo ("Quem vê o quê").
final regrasCargoProvider = NotifierProvider<RegrasCargoNotifier, RegrasCargo>(RegrasCargoNotifier.new);

class RegrasCargoNotifier extends Notifier<RegrasCargo> {
  @override
  RegrasCargo build() => const {};

  /// Liga ou desliga a tela para o cargo, partindo do que vale hoje.
  void alternar(TelaModulo tela, Cargo cargo) {
    final atual = {
      for (final c in cargosEmpresa)
        if (RegrasAcesso.cargoVe(tela, c, state)) c,
    };
    atual.contains(cargo) ? atual.remove(cargo) : atual.add(cargo);
    state = {...state, tela.caminho: atual};
    if (ref.read(bancoNucleoAtivoProvider)) ref.read(bancoNucleoProvider).salvarRegraTela(tela.caminho, atual);
  }

  /// Volta a tela ao padrão do módulo.
  void restaurar(String caminho) {
    state = {
      for (final e in state.entries)
        if (e.key != caminho) e.key: e.value,
    };
    if (ref.read(bancoNucleoAtivoProvider)) ref.read(bancoNucleoProvider).salvarRegraTela(caminho, null);
  }

  void substituir(RegrasCargo r) => state = r;
}

/// As telas de cada módulo contratado. O app preenche (ele conhece o catálogo).
final telasDoPortalProvider = Provider<List<TelasDoModulo>>((ref) => const []);

/// Cadastro da empresa editado no portal (nulo = os dados de fábrica do app).
/// O app liga: `organizacaoProvider.overrideWith((ref) => ref.watch(empresaEditadaProvider) ?? fabrica)`.
final empresaEditadaProvider = NotifierProvider<EmpresaEditadaNotifier, Organizacao?>(EmpresaEditadaNotifier.new);

class EmpresaEditadaNotifier extends Notifier<Organizacao?> {
  @override
  Organizacao? build() => null;

  void salvar(Organizacao org, {bool gravarNoBanco = true}) {
    state = org;
    if (gravarNoBanco && ref.read(bancoNucleoAtivoProvider)) {
      ref.read(bancoNucleoProvider).salvarDadosEmpresa(org);
    }
  }
}
