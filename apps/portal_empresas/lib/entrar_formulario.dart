import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'entrar_tela.dart';

String mensagemErroLogin(Object e) {
  if (e is StateError) return e.message;
  final baixo = '$e'.toLowerCase();
  if (baixo.contains('invalid login credentials')) return 'Usuário ou senha inválidos.';
  if (baixo.contains('refresh_token') || baixo.contains('refresh token') || baixo.contains('session')) {
    return 'Sua sessão expirou. Entre novamente.';
  }
  if (baixo.contains('email not confirmed')) return 'E-mail ainda não confirmado.';
  if (baixo.contains('network') || baixo.contains('socketexception') || baixo.contains('failed to fetch')) {
    return 'Sem conexão com a internet. Verifique e tente novamente.';
  }
  return 'Não foi possível concluir o acesso. Tente novamente.';
}

/// Formulário de login com campos largos e sem corte de texto:
/// - E-mail/usuário cresce até 2 linhas quando longo e mostra a prévia com `@cardassi.com`.
/// - Senha usa padding otimizado e, quando exibida ("olhinho"), quebra em até 3 linhas
///   para conferir cada caractere sem cortar nada.
class EntrarComSenha extends ConsumerStatefulWidget {
  const EntrarComSenha({super.key});

  @override
  ConsumerState<EntrarComSenha> createState() => _EntrarComSenhaState();
}

class _EntrarComSenhaState extends ConsumerState<EntrarComSenha> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _novaSenha = TextEditingController();
  final _repetirSenha = TextEditingController();
  final _focoSenha = FocusNode();
  final _focoRepetir = FocusNode();

  SessaoBanco? _sessaoPendente;
  var _manterConectado = true;
  var _mostrarSenha = false;
  var _retomando = false;
  var _carregando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final manter = await lerManterConectado();
      final salvo = await lerUltimoUsuario();
      if (!mounted) return;
      setState(() {
        _manterConectado = manter;
        if (_email.text.isEmpty && salvo.isNotEmpty) _email.text = salvo;
      });
    });
    if (Uri.base.queryParameters.containsKey('demo')) return;
    if (temSessaoSalvaNoBanco()) _retomando = true;
    Future.microtask(() async {
      try {
        final f = await ref.read(bancoEstoqueProvider).retomar();
        if (f == null || !mounted) return;
        _concluirAutenticacao(f);
      } catch (e) {
        final texto = '$e'.toLowerCase();
        final expirou = texto.contains('refresh_token') || texto.contains('refresh token') || texto.contains('session');
        if (mounted) setState(() => _erro = expirou ? null : mensagemErroLogin(e));
      } finally {
        if (mounted) setState(() => _retomando = false);
      }
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    _novaSenha.dispose();
    _repetirSenha.dispose();
    _focoSenha.dispose();
    _focoRepetir.dispose();
    super.dispose();
  }

  void _concluirAutenticacao(SessaoBanco f) {
    if (f.segundoFator != null) {
      setState(() {
        _sessaoPendente = null;
        _erro = 'Esta conta exige verificação em 2 etapas. Conclua a validação no portal web antes de acessar pelo celular.';
      });
      ref.read(bancoEstoqueProvider).sair();
      return;
    }
    if (f.trocarSenha) {
      setState(() => _sessaoPendente = f);
      return;
    }
    TextInput.finishAutofillContext();
    ref.read(usuarioProvider.notifier).entrar(usuarioDoBanco(ref, f));
  }

  Future<void> _entrar() async {
    final usuarioLimpo = _email.text.replaceAll('\n', '').trim();
    if (usuarioLimpo.isEmpty || _senha.text.isEmpty) {
      setState(() => _erro = 'Informe usuário ou e-mail e senha.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final f = await ref.read(bancoEstoqueProvider).entrar(usuarioLimpo, _senha.text, manterConectado: _manterConectado);
      if (!mounted) return;
      _concluirAutenticacao(f);
    } catch (e) {
      if (mounted) setState(() => _erro = mensagemErroLogin(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _salvarNovaSenha() async {
    final s1 = _novaSenha.text;
    final s2 = _repetirSenha.text;
    if (s1.length < 6) return setState(() => _erro = 'A senha precisa ter pelo menos 6 caracteres.');
    if (s1 != s2) return setState(() => _erro = 'As duas senhas não são iguais.');
    FocusScope.of(context).unfocus();
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await ref.read(bancoEstoqueProvider).definirNovaSenha(s1);
      final pendente = _sessaoPendente;
      if (pendente != null && mounted) {
        TextInput.finishAutofillContext();
        ref.read(usuarioProvider.notifier).entrar(usuarioDoBanco(ref, pendente));
      }
    } catch (e) {
      if (mounted) setState(() => _erro = mensagemErroLogin(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Widget _campoSenha({
    required String rotulo,
    required TextEditingController controller,
    required String dica,
    FocusNode? focusNode,
    TextInputAction acao = TextInputAction.done,
    Iterable<String>? autofillHints,
    VoidCallback? aoEnviar,
    bool comOlho = true,
  }) => CampoRotulado(
    rotulo: rotulo,
    ajuda: _mostrarSenha && controller.text.isNotEmpty ? 'Senha digitada: ${controller.text}' : null,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: !_mostrarSenha,
      maxLines: 1,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: acao,
      autofillHints: autofillHints,
      scrollPadding: const EdgeInsets.only(bottom: 160),
      style: TextStyle(fontSize: 15, height: 1.35, letterSpacing: _mostrarSenha ? 0 : 1.0),
      decoration: InputDecoration(
        hintText: dica,
        contentPadding: EdgeInsets.fromLTRB(14, 15, comOlho ? 4 : 14, 15),
        suffixIconConstraints: comOlho ? const BoxConstraints(minWidth: 42, minHeight: 42) : null,
        suffixIcon: comOlho
            ? IconButton(
                padding: EdgeInsets.zero,
                tooltip: _mostrarSenha ? 'Ocultar senha' : 'Mostrar senha',
                icon: Icon(_mostrarSenha ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 21),
                onPressed: () => setState(() => _mostrarSenha = !_mostrarSenha),
              )
            : null,
      ),
      onChanged: _mostrarSenha ? (_) => setState(() {}) : null,
      onSubmitted: aoEnviar == null ? null : (_) => aoEnviar(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (_retomando) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Espaco.gg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: Espaco.m),
            Text('Abrindo sua conta…', style: t.bodyMedium?.copyWith(color: Cores.textoSuave, fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }

    final pendente = _sessaoPendente;
    if (pendente != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Primeiro acesso · Crie sua senha', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: Espaco.xs),
          Text('Olá, ${pendente.nome.split(' ').first}! Troque a senha provisória por uma senha sua (mínimo 6 caracteres).', style: t.bodySmall?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: Espaco.m),
          _campoSenha(
            rotulo: 'Nova senha',
            controller: _novaSenha,
            dica: 'Mínimo 6 caracteres',
            acao: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            aoEnviar: () => _focoRepetir.requestFocus(),
          ),
          const SizedBox(height: Espaco.m),
          _campoSenha(
            rotulo: 'Repita a nova senha',
            controller: _repetirSenha,
            dica: 'Digite novamente',
            focusNode: _focoRepetir,
            autofillHints: const [AutofillHints.newPassword],
            aoEnviar: _salvarNovaSenha,
            comOlho: false,
          ),
          if (_erro != null) Padding(padding: const EdgeInsets.only(top: Espaco.p), child: Text(_erro!, style: const TextStyle(color: Cores.perigo, fontWeight: FontWeight.w600))),
          const SizedBox(height: Espaco.m),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _carregando ? null : _salvarNovaSenha,
            icon: const Icon(Icons.check_rounded),
            label: Text(_carregando ? 'Salvando…' : 'Salvar senha e entrar'),
          ),
          TextButton(
            onPressed: _carregando
                ? null
                : () async {
                    await ref.read(bancoEstoqueProvider).sair();
                    if (mounted) setState(() => _sessaoPendente = null);
                  },
            child: const Text('Sair'),
          ),
        ],
      );
    }

    final digitado = _email.text.replaceAll('\n', '').trim();
    final previaEmail = digitado.isNotEmpty && !digitado.contains('@') ? 'Entrará como ${normalizarLoginBanco(digitado)}' : null;

    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampoRotulado(
            rotulo: 'Usuário ou e-mail',
            ajuda: previaEmail,
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              minLines: 1,
              maxLines: 2,
              scrollPadding: const EdgeInsets.only(bottom: 140),
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              style: const TextStyle(fontSize: 15, height: 1.35),
              decoration: InputDecoration(
                hintText: 'ex.: joao.silva ou nome@$dominioLoginPadrao',
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                suffixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                suffixIcon: digitado.isEmpty
                    ? null
                    : IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: 'Limpar',
                        icon: const Icon(Icons.close_rounded, size: 19, color: Cores.textoFraco),
                        onPressed: () {
                          _email.clear();
                          setState(() {});
                        },
                      ),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _focoSenha.requestFocus(),
            ),
          ),
          const SizedBox(height: Espaco.m),
          _campoSenha(
            rotulo: 'Senha',
            controller: _senha,
            dica: 'Digite sua senha',
            focusNode: _focoSenha,
            autofillHints: const [AutofillHints.password],
            aoEnviar: _entrar,
          ),
          const SizedBox(height: Espaco.p),
          InkWell(
            borderRadius: BorderRadius.circular(Raio.p),
            onTap: () => setState(() => _manterConectado = !_manterConectado),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Checkbox(
                    value: _manterConectado,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() => _manterConectado = v ?? true),
                  ),
                  Expanded(
                    child: Text('Manter conectado e salvar usuário', style: t.bodySmall?.copyWith(color: Cores.textoSuave)),
                  ),
                ],
              ),
            ),
          ),
          if (_erro != null) Padding(padding: const EdgeInsets.only(top: Espaco.p), child: Text(_erro!, style: const TextStyle(color: Cores.perigo, fontWeight: FontWeight.w600))),
          const SizedBox(height: Espaco.m),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: _carregando ? null : _entrar,
            icon: const Icon(Icons.login_rounded),
            label: Text(_carregando ? 'Entrando…' : 'Entrar'),
          ),
        ],
      ),
    );
  }
}
