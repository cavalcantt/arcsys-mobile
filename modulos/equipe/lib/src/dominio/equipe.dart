import 'package:flutter/foundation.dart';
import 'package:nucleo/nucleo.dart';

/// Cargos do portal das empresas, na ordem em que aparecem.
const cargosEmpresa = [
  Cargo.diretoria,
  Cargo.gerente,
  Cargo.comprador,
  Cargo.almoxarife,
  Cargo.analistaFinanceiro,
  Cargo.analistaRh,
  Cargo.tecnicoManutencao,
  Cargo.motorista,
  Cargo.operacional,
  Cargo.administrador,
];

/// Uma pessoa da equipe. O cargo dá o acesso padrão; as exceções da pessoa
/// ([telasExtras] e [telasOcultas]) valem por cima dele.
@immutable
class Profissional {
  const Profissional({
    required this.codigo,
    required this.nome,
    required this.cargo,
    required this.modulos,
    this.cpf,
    this.telefone,
    this.email,
    this.setor,
    this.ativo = true,
    this.telasExtras = const {},
    this.telasOcultas = const {},
  });

  /// Número sequencial (1, 2, 3).
  final String codigo;
  final String nome;
  final Cargo cargo;

  /// Módulos que a pessoa abre (dentro dos contratados).
  final Set<ModuloId> modulos;
  final String? cpf;
  final String? telefone;
  final String? email;

  /// Código do setor onde trabalha.
  final String? setor;
  final bool ativo;
  final Set<String> telasExtras;
  final Set<String> telasOcultas;

  Profissional copyWith({
    String? nome,
    Cargo? cargo,
    Set<ModuloId>? modulos,
    String? cpf,
    String? telefone,
    String? email,
    String? setor,
    bool? ativo,
    Set<String>? telasExtras,
    Set<String>? telasOcultas,
  }) => Profissional(
    codigo: codigo,
    nome: nome ?? this.nome,
    cargo: cargo ?? this.cargo,
    modulos: modulos ?? this.modulos,
    cpf: cpf ?? this.cpf,
    telefone: telefone ?? this.telefone,
    email: email ?? this.email,
    setor: setor ?? this.setor,
    ativo: ativo ?? this.ativo,
    telasExtras: telasExtras ?? this.telasExtras,
    telasOcultas: telasOcultas ?? this.telasOcultas,
  );
}

/// Ajustes do padrão de cada cargo: caminho da tela → cargos que a veem.
/// Tela fora do mapa segue o padrão que o módulo definiu.
typedef RegrasCargo = Map<String, Set<Cargo>>;

/// Telas de um módulo, para montar o "quem vê o quê".
typedef TelasDoModulo = ({ModuloId id, String nome, List<TelaModulo> telas});

abstract final class RegrasAcesso {
  /// O cargo vê a tela (com os ajustes feitos em "Quem vê o quê").
  static bool cargoVe(TelaModulo t, Cargo c, RegrasCargo r) => r.containsKey(t.caminho) ? r[t.caminho]!.contains(c) : (t.cargos == null || t.cargos!.contains(c));

  /// A pessoa vê a tela: a exceção dela vale primeiro, depois o cargo.
  static bool pessoaVe(TelaModulo t, Profissional p, RegrasCargo r) {
    if (p.telasOcultas.contains(t.caminho)) return false;
    if (p.telasExtras.contains(t.caminho)) return true;
    return cargoVe(t, p.cargo, r);
  }

  /// O usuário da sessão: o que a pessoa vê de diferente do padrão que o
  /// módulo definiu vira exceção no [Usuario].
  static Usuario usuarioDe(Profissional p, List<TelaModulo> telas, RegrasCargo r) {
    bool padrao(TelaModulo t) => t.cargos == null || t.cargos!.contains(p.cargo);
    return Usuario(
      nome: p.nome,
      cargo: p.cargo,
      modulos: p.modulos,
      telasExtras: {
        for (final t in telas)
          if (pessoaVe(t, p, r) && !padrao(t)) t.caminho,
      },
      telasOcultas: {
        for (final t in telas)
          if (!pessoaVe(t, p, r) && padrao(t)) t.caminho,
      },
    );
  }

  /// CPF com 11 dígitos e os dígitos verificadores certos.
  static bool cpfValido(String cpf) {
    final d = cpf.replaceAll(RegExp(r'\D'), '');
    if (d.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(d)) return false;
    int digito(int n) {
      var soma = 0;
      for (var i = 0; i < n; i++) {
        soma += int.parse(d[i]) * (n + 1 - i);
      }
      final r = (soma * 10) % 11;
      return r == 10 ? 0 : r;
    }

    return digito(9) == int.parse(d[9]) && digito(10) == int.parse(d[10]);
  }
}
