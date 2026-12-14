// Login do ARC: o mesmo Supabase da plataforma. Só o login fica no app; os
// dados vêm do servidor do ARC, lidos com este login (a RLS do banco vale).
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://umakcltrliodajataicb.supabase.co');
const _chave = String.fromEnvironment('SUPABASE_CHAVE', defaultValue: 'sb_publishable_N9Q7UhOvFV4inDvnV9mfhw_Fdu7N8pq');

Future<void> iniciarSupabase() => Supabase.initialize(url: _url, publishableKey: _chave);

class EstadoSessao {
  const EstadoSessao({this.nome, this.carregando = false, this.erro, this.iniciando = false, this.demonstracao = false});
  final String? nome;

  /// Sem login: o servidor responde com dados fictícios (nenhum dado real é lido).
  final bool demonstracao;
  final bool carregando;

  /// Conferindo se já havia login salvo (só na abertura do app).
  final bool iniciando;
  final String? erro;
  bool get logado => nome != null;
  String get primeiroNome => (nome ?? '').trim().split(RegExp(r'\s+')).first;
}

final sessaoProvider = NotifierProvider<SessaoNotifier, EstadoSessao>(SessaoNotifier.new);

class SessaoNotifier extends Notifier<EstadoSessao> {
  SupabaseClient get _sb => Supabase.instance.client;

  @override
  EstadoSessao build() => const EstadoSessao(iniciando: true);

  /// JWT atual (renovado pelo SDK); nulo sem login.
  String? token() {
    if (state.demonstracao) return 'demo';
    try {
      return _sb.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  Future<void> retomar() async {
    try {
      if (_sb.auth.currentSession == null) {
        state = const EstadoSessao();
        return;
      }
      state = EstadoSessao(nome: await _funcionario());
    } catch (e) {
      state = EstadoSessao(erro: _texto(e));
    }
  }

  Future<void> entrar(String email, String senha) async {
    state = const EstadoSessao(carregando: true);
    try {
      await _sb.auth.signInWithPassword(email: email.trim(), password: senha);
      state = EstadoSessao(nome: await _funcionario());
    } catch (e) {
      state = EstadoSessao(erro: _texto(e));
    }
  }

  Future<void> entrarComGoogle() async {
    await _sb.auth.signInWithOAuth(OAuthProvider.google, redirectTo: kIsWeb ? '${Uri.base.origin}/' : null);
  }

  /// Entra sem conta, para testar: dados de demonstração do servidor.
  void entrarSemLogin() => state = const EstadoSessao(nome: 'Visitante', demonstracao: true);

  Future<void> sair() async {
    if (!state.demonstracao) await _sb.auth.signOut();
    state = const EstadoSessao();
  }

  /// O login precisa ser de um funcionário ativo (o mesmo vínculo que o servidor confere).
  Future<String> _funcionario() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) throw StateError('Faça login para continuar.');
    await _sb.schema('nucleo').rpc('vincular_login');
    final f = await _sb.schema('nucleo').from('funcionarios').select('nome').eq('cod_usuario', uid).eq('ativo', true).limit(1).maybeSingle();
    if (f == null) {
      final email = _sb.auth.currentUser?.email ?? 'Este e-mail';
      await _sb.auth.signOut();
      throw StateError('$email não está cadastrado como funcionário. Peça ao administrador para cadastrar você.');
    }
    return '${f['nome']}';
  }

  static String _texto(Object e) {
    if (e is AuthException) return e.message == 'Invalid login credentials' ? 'E-mail ou senha incorretos.' : e.message;
    if (e is StateError) return e.message;
    return 'Não consegui entrar agora. Tente de novo.';
  }
}
