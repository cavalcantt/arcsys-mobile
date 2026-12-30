// Os mapas do banco chegam como dynamic: a conversão é feita campo a campo aqui.
// ignore_for_file: argument_type_not_assignable
import 'package:nucleo/nucleo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _chaveManterConectado = 'arcsys.manter_conectado';
const _chaveUltimoUsuario = 'arcsys.ultimo_usuario';

/// Domínio corporativo padrão quando a pessoa digita apenas o usuário (sem `@`).
const dominioLoginPadrao = 'cardassi.com';

/// Normaliza o login informado: se não tiver `@`, anexa `@dominio`.
String normalizarLoginBanco(String login, {String dominio = dominioLoginPadrao}) {
  final limpo = login.trim().toLowerCase();
  if (limpo.isEmpty) return '';
  return limpo.contains('@') ? limpo : '$limpo@$dominio';
}

Future<bool> lerManterConectado() async {
  try {
    return (await SharedPreferences.getInstance()).getBool(_chaveManterConectado) ?? true;
  } catch (_) {
    return true;
  }
}

Future<String> lerUltimoUsuario() async {
  try {
    return (await SharedPreferences.getInstance()).getString(_chaveUltimoUsuario) ?? '';
  } catch (_) {
    return '';
  }
}

Future<void> salvarPreferenciaLogin({required bool manter, required String login}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chaveManterConectado, manter);
    final limpo = login.trim();
    if (manter && limpo.isNotEmpty) {
      await prefs.setString(_chaveUltimoUsuario, limpo);
    } else if (!manter) {
      await prefs.remove(_chaveUltimoUsuario);
    }
  } catch (_) {}
}

Future<void> limparSessaoTemporariaSePreciso(SupabaseClient sb) async {
  if (!await lerManterConectado() && sb.auth.currentSession != null) {
    await sb.auth.signOut();
  }
}

bool temSessaoSalvaNoBanco() {
  try {
    return Supabase.instance.client.auth.currentSession != null;
  } catch (_) {
    return false;
  }
}

/// Dados da sessão carregados no login (contrato, permissões e exceções reais do banco).
typedef SessaoBanco = ({
  int codFuncionario,
  String nome,
  String nomeGrupo,
  Cargo cargo,
  int grupo,
  bool trocarSenha,
  String? segundoFator,
  String dominioLogin,
  Set<ModuloId> contratados,
  Map<PermissaoSistema, Set<Cargo>> permissoes,
  Map<String, Set<Cargo>> regrasTelas,
  Set<String> telasExtras,
  Set<String> telasOcultas,
});

const _siglaBancoParaApp = <String, String>{'equipe': 'equipe', 'ordemServico': 'servicos'};

T _porNome<T extends Enum>(List<T> valores, Object? nome, T padrao) => valores.firstWhere((v) => v.name == nome, orElse: () => padrao);

String _diaIso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Converte siglas de perfil vindas do banco ignorando desconhecidas (evita escalação de privilégio para operacional).
Set<Cargo> parsearPerfisBanco(List<dynamic>? brutos) {
  final res = <Cargo>{};
  for (final x in brutos ?? const []) {
    final cargo = Cargo.values.where((v) => v.name == x).firstOrNull;
    if (cargo != null) res.add(cargo);
  }
  return res;
}

/// Faz login no Supabase Auth (vincular_login) e devolve o perfil, módulos
/// contratados, permissões, regras por tela e exceções individuais.
Future<SessaoBanco> carregarSessaoNoBanco(SupabaseClient sb) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null) throw StateError('Faça login para continuar.');
  await sb.schema('nucleo').rpc('vincular_login');
  final meta = (await sb.schema('nucleo').rpc('minha_sessao')) as Map<String, dynamic>?;
  final ehArcsys = meta?['eh_arcsys'] == true;
  final trocarSenha = meta?['trocar_senha'] == true;
  final segundoFator = meta?['segundo_fator'] as String?;
  final grupoMeta = meta?['grupo_atual'] as int?;
  final dominioLogin = (meta?['dominio_login'] as String?) ?? dominioLoginPadrao;

  var consulta = sb.schema('nucleo').from('funcionarios').select('cod_funcionario, cod_grupo_empresa, nome, cargos(perfil)').eq('cod_usuario', uid).eq('ativo', true);
  if (grupoMeta != null) consulta = consulta.eq('cod_grupo_empresa', grupoMeta);
  final f = await consulta.order('cod_grupo_empresa').limit(1).maybeSingle();
  if (f == null && !(ehArcsys && grupoMeta != null)) {
    final email = sb.auth.currentUser?.email ?? 'este e-mail';
    await sb.auth.signOut();
    throw StateError('$email não está cadastrado como funcionário. Peça ao administrador para cadastrar você com este e-mail.');
  }
  final grp = (f?['cod_grupo_empresa'] as int?) ?? grupoMeta!;
  final codFunc = (f?['cod_funcionario'] as int?) ?? 0;
  final nome = (f?['nome'] as String?) ?? sb.auth.currentUser?.email ?? 'Equipe ArcSys';
  final perfil = ehArcsys ? 'administrador' : ((f?['cargos'] as Map<String, dynamic>?)?['perfil'] as String? ?? 'operacional');
  final hoje = _diaIso(DateTime.now());
  final extras = await Future.wait([
    sb.schema('nucleo').from('grupos_empresa_modulos').select('data_fim, modulos(sigla)').eq('cod_grupo_empresa', grp),
    sb.schema('nucleo').from('permissoes').select('descricao, perfis').eq('cod_grupo_empresa', grp),
    sb.schema('nucleo').from('telas').select('rota, perfis').eq('cod_grupo_empresa', grp),
    sb.schema('nucleo').from('funcionarios_telas').select('rota, liberada').eq('cod_funcionario', codFunc),
  ]);
  final grpRow = await sb.schema('nucleo').from('grupos_empresa').select('descricao').eq('cod_grupo_empresa', grp).maybeSingle();
  final nomeGrupo = grpRow?['descricao'] as String? ?? 'ArcSys';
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
    if (chave != null) permissoes[chave] = parsearPerfisBanco(p['perfis'] as List?);
  }
  final regrasTelas = <String, Set<Cargo>>{
    for (final t in (extras[2] as List).cast<Map<String, dynamic>>())
      '${t['rota']}': parsearPerfisBanco(t['perfis'] as List?),
  };
  final telasExtras = <String>{}, telasOcultas = <String>{};
  for (final e in (extras[3] as List).cast<Map<String, dynamic>>()) {
    (e['liberada'] == true ? telasExtras : telasOcultas).add('${e['rota']}');
  }
  return (
    codFuncionario: codFunc,
    nome: nome,
    nomeGrupo: nomeGrupo,
    cargo: _porNome(Cargo.values, perfil, Cargo.operacional),
    grupo: grp,
    trocarSenha: trocarSenha,
    segundoFator: segundoFator,
    dominioLogin: dominioLogin,
    contratados: contratados,
    permissoes: permissoes,
    regrasTelas: regrasTelas,
    telasExtras: telasExtras,
    telasOcultas: telasOcultas,
  );
}
