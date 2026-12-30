// Funções puras de conversão entre tabelas do schema `nucleo` e modelos do app.
// ignore_for_file: argument_type_not_assignable
import 'package:cadastros/cadastros.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/equipe.dart';

typedef LinhaNucleo = Map<String, dynamic>;

Cargo cargoPorPerfilBanco(String perfil) => Cargo.values.firstWhere((c) => c.name == perfil, orElse: () => Cargo.operacional);

RamoEmpresa ramoPorNomeBanco(Object? nome) => RamoEmpresa.values.firstWhere((r) => r.name == '$nome', orElse: () => RamoEmpresa.outro);

/// Converte regras de telas vindas de `nucleo.telas` para o mapa [RegrasCargo].
RegrasCargo regrasTelasDoBanco(List<LinhaNucleo> linhas) {
  final mapa = <String, Set<Cargo>>{};
  for (final l in linhas) {
    final rota = '${l['rota'] ?? ''}'.trim();
    if (rota.isEmpty) continue;
    final perfis = (l['perfis'] as List? ?? const []).map((p) => cargoPorPerfilBanco('$p')).toSet();
    mapa[rota] = perfis;
  }
  return mapa;
}

/// Converte `nucleo.funcionarios` + `nucleo.cargos` + `nucleo.funcionarios_telas` em [Profissional].
List<Profissional> profissionaisDoBanco({
  required List<LinhaNucleo> funcionarios,
  required List<LinhaNucleo> cargos,
  required List<LinhaNucleo> excecoes,
  required Set<ModuloId> contratados,
}) {
  final perfilCargo = <int, String>{for (final c in cargos) c['cod_cargo'] as int: '${c['perfil']}'};
  final extrasPorFunc = <int, Set<String>>{};
  final ocultasPorFunc = <int, Set<String>>{};
  for (final ex in excecoes) {
    final cod = ex['cod_funcionario'] as int?;
    final rota = '${ex['rota'] ?? ''}'.trim();
    if (cod == null || rota.isEmpty) continue;
    if (ex['liberada'] == true) {
      extrasPorFunc.putIfAbsent(cod, () => <String>{}).add(rota);
    } else {
      ocultasPorFunc.putIfAbsent(cod, () => <String>{}).add(rota);
    }
  }
  return [
    for (final f in funcionarios)
      () {
        final cod = f['cod_funcionario'] as int;
        final perfil = perfilCargo[f['cod_cargo']] ?? 'operacional';
        return Profissional(
          codigo: '$cod',
          nome: '${f['nome'] ?? ''}',
          cargo: cargoPorPerfilBanco(perfil),
          modulos: {...contratados},
          email: f['email'] as String?,
          telefone: f['telefone'] as String?,
          setor: f['cod_setor'] == null ? null : '${f['cod_setor']}',
          ativo: f['ativo'] != false,
          telasExtras: extrasPorFunc[cod] ?? const {},
          telasOcultas: ocultasPorFunc[cod] ?? const {},
        );
      }(),
  ];
}
