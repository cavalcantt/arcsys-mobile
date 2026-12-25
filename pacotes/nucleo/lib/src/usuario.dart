import 'package:flutter/foundation.dart';

import 'modulo.dart';

/// Servidor logado. O cargo e os módulos vêm do cadastro da prefeitura,
/// nunca de algo que a própria pessoa edita.
@immutable
class Usuario {
  const Usuario({required this.nome, required this.cargo, required this.modulos, this.unidade, this.turmaId, this.telasExtras = const {}, this.telasOcultas = const {}});

  final String nome;
  final Cargo cargo;

  /// Módulos que esta pessoa pode abrir (dentro dos contratados).
  final Set<ModuloId> modulos;

  /// Escola ou unidade, quando a pessoa trabalha numa só (diretor, coordenador, professor).
  final String? unidade;

  /// Turma principal vinculada ao docente regular, quando aplicável.
  final String? turmaId;

  /// Telas (caminho) que a pessoa vê mesmo o cargo não vendo.
  final Set<String> telasExtras;

  /// Telas (caminho) que a pessoa não vê mesmo o cargo vendo.
  final Set<String> telasOcultas;

  String get primeiroNome {
    final limpo = nome.trim();
    return limpo.isEmpty ? '' : limpo.split(RegExp(r'\s+')).first;
  }

  String get iniciais {
    final limpo = nome.trim();
    if (limpo.isEmpty) return '?';
    final partes = limpo.split(RegExp(r'\s+'));
    if (partes.length == 1) return partes.first.substring(0, 1).toUpperCase();
    return (partes.first[0] + partes.last[0]).toUpperCase();
  }

  bool get ehGestaoRede => cargo == Cargo.prefeito || cargo == Cargo.secretario || cargo == Cargo.equipeSecretaria || cargo == Cargo.administrador;

  bool get ehGestaoUnidade => cargo == Cargo.diretor || cargo == Cargo.coordenador || cargo == Cargo.secretarioEscolar;

  bool get ehProfessorRegular => cargo == Cargo.professor;

  bool get ehEquipeAee => cargo == Cargo.professorAee || cargo == Cargo.profissionalApoio;

  bool get podeVerInclusaoClinica => !ehProfessorRegular && cargo != Cargo.nutricionista;

  bool get podeAprovarPei => ehGestaoRede || cargo == Cargo.diretor || cargo == Cargo.coordenador || cargo == Cargo.professorAee;

  bool get podeAprovarPlanoAula => ehGestaoRede || cargo == Cargo.diretor || cargo == Cargo.coordenador;

  bool get podeRodarMatricula => ehGestaoRede;

  bool podeAbrir(ModuloId id) => modulos.contains(id);

  /// A pessoa vê a tela: a exceção dela vale primeiro, depois o padrão do cargo.
  bool podeVer(TelaModulo tela) {
    if (telasOcultas.contains(tela.caminho)) return false;
    if (telasExtras.contains(tela.caminho)) return true;
    return tela.cargos == null || tela.cargos!.contains(cargo);
  }
}
