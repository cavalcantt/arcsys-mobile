// Os mapas do banco chegam como dynamic: a conversão é feita campo a campo aqui.
// ignore_for_file: argument_type_not_assignable
import 'package:nucleo/nucleo.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Dados da sessão carregados no login (contrato, permissões e exceções reais do banco).
typedef SessaoBanco = ({
  String nome,
  Cargo cargo,
  int grupo,
  Set<ModuloId> contratados,
  Map<PermissaoSistema, Set<Cargo>> permissoes,
  Map<String, Set<Cargo>> regrasTelas,
  Set<String> telasExtras,
  Set<String> telasOcultas,
});

const _siglaBancoParaApp = <String, String>{'equipe': 'equipe', 'ordemServico': 'servicos'};

T _porNome<T extends Enum>(List<T> valores, Object? nome, T padrao) => valores.firstWhere((v) => v.name == nome, orElse: () => padrao);

String _diaIso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Faz login no Supabase Auth (vincular_login) e devolve o perfil, módulos
/// contratados, permissões, regras por tela e exceções individuais.
Future<SessaoBanco> carregarSessaoNoBanco(SupabaseClient sb) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null) throw StateError('Faça login para continuar.');
  await sb.schema('nucleo').rpc('vincular_login');
  final f = await sb.schema('nucleo').from('funcionarios').select('cod_funcionario, cod_grupo_empresa, nome, cargos(perfil)').eq('cod_usuario', uid).eq('ativo', true).order('cod_grupo_empresa').limit(1).maybeSingle();
  if (f == null) {
    final email = sb.auth.currentUser?.email ?? 'este e-mail';
    await sb.auth.signOut();
    throw StateError('$email não está cadastrado como funcionário. Peça ao administrador para cadastrar você com este e-mail.');
  }
  final grp = f['cod_grupo_empresa'] as int;
  final codFunc = f['cod_funcionario'] as int;
  final perfil = (f['cargos'] as Map<String, dynamic>?)?['perfil'] as String? ?? 'operacional';
  final hoje = _diaIso(DateTime.now());
  final extras = await Future.wait([
    sb.schema('nucleo').from('grupos_empresa_modulos').select('data_fim, modulos(sigla)').eq('cod_grupo_empresa', grp),
    sb.schema('nucleo').from('permissoes').select('descricao, perfis').eq('cod_grupo_empresa', grp),
    sb.schema('nucleo').from('telas').select('rota, perfis').eq('cod_grupo_empresa', grp),
    sb.schema('nucleo').from('funcionarios_telas').select('rota, liberada').eq('cod_funcionario', codFunc),
  ]);
  final contratados = <ModuloId>{
    for (final c in (extras[0] as List).cast<Map<String, dynamic>>())
      if (c['data_fim'] == null || '${c['data_fim']}'.compareTo(hoje) >= 0)
        for (final s in ['${(c['modulos'] as Map<String, dynamic>?)?['sigla'] ?? ''}'])
          for (final m in ModuloId.values)
            if (m.name == (_siglaBancoParaApp[s] ?? s)) m,
  };
  final permissoes = {for (final e in permissoesPadrao.entries) e.key: {...e.value}};
  for (final p in (extras[1] as List).cast<Map<String, dynamic>>()) {
    final chave = PermissaoSistema.values.where((v) => v.name == p['descricao']).firstOrNull;
    if (chave != null) permissoes[chave] = {for (final x in (p['perfis'] as List? ?? const [])) _porNome(Cargo.values, x, Cargo.operacional)};
  }
  final regrasTelas = <String, Set<Cargo>>{
    for (final t in (extras[2] as List).cast<Map<String, dynamic>>())
      '${t['rota']}': {for (final x in (t['perfis'] as List? ?? const [])) _porNome(Cargo.values, x, Cargo.operacional)},
  };
  final telasExtras = <String>{}, telasOcultas = <String>{};
  for (final e in (extras[3] as List).cast<Map<String, dynamic>>()) {
    (e['liberada'] == true ? telasExtras : telasOcultas).add('${e['rota']}');
  }
  return (nome: f['nome'] as String, cargo: _porNome(Cargo.values, perfil, Cargo.operacional), grupo: grp, contratados: contratados, permissoes: permissoes, regrasTelas: regrasTelas, telasExtras: telasExtras, telasOcultas: telasOcultas);
}
