import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'modulo.dart';
import 'municipio.dart';
import 'usuario.dart';

/// Município em uso. O app sobrescreve na inicialização (cada cidade tem o seu).
final municipioProvider = Provider<Municipio>((ref) => throw UnimplementedError('defina o municipioProvider no app'));

/// Mesmo provider com o nome novo: a organização (prefeitura ou empresa) em uso.
final organizacaoProvider = municipioProvider;

/// Pessoa logada (nulo = ninguém entrou).
final usuarioProvider = NotifierProvider<UsuarioNotifier, Usuario?>(UsuarioNotifier.new);

class UsuarioNotifier extends Notifier<Usuario?> {
  @override
  Usuario? build() => null;

  void entrar(Usuario usuario) => state = usuario;
  void sair() => state = null;
}

/// "Hoje" da plataforma. Fica num provider para os testes e a demonstração
/// usarem uma data fixa.
final hojeProvider = Provider<DateTime>((ref) => DateTime.now());

/// Permissões operacionais por cargo (espelha nucleo.permissoes no banco).
enum PermissaoSistema { verValores, verBI, aprovar, ajustarEstoque, editarParametros }

const permissoesPadrao = <PermissaoSistema, Set<Cargo>>{
  PermissaoSistema.verValores: {Cargo.diretoria, Cargo.gerente, Cargo.comprador, Cargo.analistaFinanceiro, Cargo.administrador},
  PermissaoSistema.verBI: {Cargo.diretoria, Cargo.gerente, Cargo.administrador},
  PermissaoSistema.aprovar: {Cargo.diretoria, Cargo.gerente, Cargo.administrador},
  PermissaoSistema.ajustarEstoque: {Cargo.diretoria, Cargo.gerente, Cargo.almoxarife, Cargo.administrador},
  PermissaoSistema.editarParametros: {Cargo.diretoria, Cargo.administrador},
};

final permissoesSistemaProvider = NotifierProvider<PermissoesSistemaNotifier, Map<PermissaoSistema, Set<Cargo>>>(PermissoesSistemaNotifier.new);

class PermissoesSistemaNotifier extends Notifier<Map<PermissaoSistema, Set<Cargo>>> {
  @override
  Map<PermissaoSistema, Set<Cargo>> build() => permissoesPadrao;

  void substituir(Map<PermissaoSistema, Set<Cargo>> mapa) => state = mapa;
}

bool podeFazer(Usuario? u, PermissaoSistema p, Map<PermissaoSistema, Set<Cargo>> mapa) =>
    u != null && (mapa[p]?.contains(u.cargo) ?? permissoesPadrao[p]!.contains(u.cargo));

/// Para onde ir depois de entrar (ex.: a placa lida antes do login).
final destinoAposEntrarProvider = NotifierProvider<DestinoNotifier, String?>(DestinoNotifier.new);

class DestinoNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void guardar(String? caminho) => state = caminho;
}
