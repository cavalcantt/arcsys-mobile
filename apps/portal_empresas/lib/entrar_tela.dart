import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:compras/compras.dart';
import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'catalogo.dart';

/// Encerra a sessão com segurança: aguarda o signOut no banco antes de limpar o usuário e permissões.
Future<void> sairDaSessao(WidgetRef ref) async {
  ref.read(visaoCelularOverrideProvider.notifier).definir(null);
  ref.read(filialAtivaProvider.notifier).definir(null);
  if (ref.read(bancoNucleoAtivoProvider)) ref.read(bancoNucleoProvider).desligar();
  if (ref.read(bancoComprasAtivoProvider)) ref.read(bancoComprasProvider).desligar();
  if (ref.read(bancoAtivoProvider)) await ref.read(bancoEstoqueProvider).sair();
  ref.invalidate(profissionaisProvider);
  ref.invalidate(empresaEditadaProvider);
  ref.invalidate(permissoesSistemaProvider);
  ref.invalidate(regrasCargoProvider);
  ref.invalidate(notificacoesProvider);
  ref.read(usuarioProvider.notifier).sair();
}

/// Usuário da sessão a partir do cadastro (cargo, regras do cargo e exceções da pessoa).
Usuario usuarioDoProfissional(WidgetRef ref, Profissional p) {
  final telas = [for (final g in ref.read(telasDoPortalProvider)) ...g.telas];
  return RegrasAcesso.usuarioDe(p, telas, ref.read(regrasCargoProvider));
}

/// Usuário da sessão a partir do funcionário do banco: aplica contrato,
/// permissões, regras por tela e exceções individuais vindas do Supabase.
Usuario usuarioDoBanco(WidgetRef ref, SessaoBanco f) {
  final org = ref.read(organizacaoProvider);
  final contratados = f.contratados.intersection(catalogoModulos.keys.toSet());
  ref.read(empresaEditadaProvider.notifier).salvar(
    org.copyWith(nome: f.nomeGrupo, tirarLogo: f.grupo != 1, modulosContratados: contratados),
    gravarNoBanco: false,
  );
  ref.read(permissoesSistemaProvider.notifier).substituir(f.permissoes);
  ref.read(regrasCargoProvider.notifier).substituir(f.regrasTelas);
  if (contratados.contains(ModuloId.equipe)) unawaited(ref.read(bancoNucleoProvider).iniciar(f.grupo, contratados: contratados));
  if (contratados.contains(ModuloId.compras)) unawaited(ref.read(bancoComprasProvider).iniciar(f.grupo));
  final todos = ref.read(profissionaisProvider);
  final refProf = todos.where((p) => p.cargo == f.cargo).firstOrNull;
  final baseModulos = refProf == null ? contratados : usuarioDoProfissional(ref, refProf).modulos;
  final modulos = baseModulos.isEmpty ? contratados : contratados.intersection(baseModulos);
  final telas = [for (final g in ref.read(telasDoPortalProvider)) ...g.telas];
  final extras = <String>{...f.telasExtras};
  final ocultas = <String>{...f.telasOcultas};
  for (final t in telas) {
    if (extras.contains(t.caminho) || ocultas.contains(t.caminho)) continue;
    final regra = f.regrasTelas[t.caminho];
    if (regra != null) {
      if (regra.contains(f.cargo)) {
        extras.add(t.caminho);
      } else {
        ocultas.add(t.caminho);
      }
    }
  }
  return Usuario(
    nome: f.nome,
    cargo: f.cargo,
    modulos: modulos,
    telasExtras: extras,
    telasOcultas: ocultas,
  );
}

String _mensagemErroLogin(Object e) {
  if (e is StateError) return e.message;
  final texto = '$e';
  final baixo = texto.toLowerCase();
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

/// Login com e-mail e senha (banco da plataforma). Com login salvo, entra direto.
class _EntrarComSenha extends ConsumerStatefulWidget {
  const _EntrarComSenha();
  @override
  ConsumerState<_EntrarComSenha> createState() => _EntrarComSenhaState();
}

class _EntrarComSenhaState extends ConsumerState<_EntrarComSenha> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _novaSenha = TextEditingController();
  final _repetirSenha = TextEditingController();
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
        if (f.trocarSenha) {
          setState(() => _sessaoPendente = f);
        } else {
          ref.read(usuarioProvider.notifier).entrar(usuarioDoBanco(ref, f));
        }
      } catch (e) {
        final texto = '$e'.toLowerCase();
        final expirou = texto.contains('refresh_token') || texto.contains('refresh token') || texto.contains('session');
        if (mounted) setState(() => _erro = expirou ? null : _mensagemErroLogin(e));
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
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_email.text.trim().isEmpty || _senha.text.isEmpty) {
      setState(() => _erro = 'Informe usuário e senha.');
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final f = await ref.read(bancoEstoqueProvider).entrar(_email.text, _senha.text, manterConectado: _manterConectado);
      if (!mounted) return;
      if (f.trocarSenha) {
        setState(() => _sessaoPendente = f);
      } else {
        ref.read(usuarioProvider.notifier).entrar(usuarioDoBanco(ref, f));
      }
    } catch (e) {
      if (mounted) setState(() => _erro = _mensagemErroLogin(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _salvarNovaSenha() async {
    final s1 = _novaSenha.text;
    final s2 = _repetirSenha.text;
    if (s1.length < 6) return setState(() => _erro = 'A senha precisa ter pelo menos 6 caracteres.');
    if (s1 != s2) return setState(() => _erro = 'As duas senhas não são iguais.');
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await ref.read(bancoEstoqueProvider).definirNovaSenha(s1);
      final pendente = _sessaoPendente;
      if (pendente != null && mounted) {
        ref.read(usuarioProvider.notifier).entrar(usuarioDoBanco(ref, pendente));
      }
    } catch (e) {
      if (mounted) setState(() => _erro = _mensagemErroLogin(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_retomando) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Espaco.gg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: Espaco.m),
            Text('Abrindo sua conta…', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Cores.textoSuave, fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }
    final pendente = _sessaoPendente;
    if (pendente != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Primeiro acesso · Crie sua senha', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: Espaco.xs),
          Text('Olá, ${pendente.nome.split(' ').first}! Troque a senha provisória por uma senha sua (mínimo 6 caracteres).', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: Espaco.m),
          CampoRotulado(
            rotulo: 'Nova senha',
            child: TextField(
              controller: _novaSenha,
              obscureText: !_mostrarSenha,
              decoration: InputDecoration(
                hintText: 'Mínimo 6 caracteres',
                suffixIcon: IconButton(
                  tooltip: _mostrarSenha ? 'Ocultar senha' : 'Mostrar senha',
                  icon: Icon(_mostrarSenha ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _mostrarSenha = !_mostrarSenha),
                ),
              ),
            ),
          ),
          const SizedBox(height: Espaco.m),
          CampoRotulado(
            rotulo: 'Repita a nova senha',
            child: TextField(controller: _repetirSenha, obscureText: !_mostrarSenha, decoration: const InputDecoration(hintText: 'Digite novamente'), onSubmitted: (_) => _salvarNovaSenha()),
          ),
          if (_erro != null) Padding(padding: const EdgeInsets.only(top: Espaco.p), child: Text(_erro!, style: const TextStyle(color: Cores.perigo, fontWeight: FontWeight.w600))),
          const SizedBox(height: Espaco.m),
          FilledButton.icon(onPressed: _carregando ? null : _salvarNovaSenha, icon: const Icon(Icons.check_rounded), label: Text(_carregando ? 'Salvando…' : 'Salvar senha e entrar')),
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
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampoRotulado(
            rotulo: 'Usuário ou e-mail',
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              decoration: const InputDecoration(hintText: 'ex.: joao.silva'),
            ),
          ),
          const SizedBox(height: Espaco.m),
          CampoRotulado(
            rotulo: 'Senha',
            child: TextField(
              controller: _senha,
              obscureText: !_mostrarSenha,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                hintText: 'Sua senha',
                suffixIcon: IconButton(
                  tooltip: _mostrarSenha ? 'Ocultar senha' : 'Mostrar senha',
                  icon: Icon(_mostrarSenha ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _mostrarSenha = !_mostrarSenha),
                ),
              ),
              onSubmitted: (_) => _entrar(),
            ),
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
                    child: Text('Manter conectado e salvar usuário', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Cores.textoSuave)),
                  ),
                ],
              ),
            ),
          ),
          if (_erro != null) Padding(padding: const EdgeInsets.only(top: Espaco.p), child: Text(_erro!, style: const TextStyle(color: Cores.perigo, fontWeight: FontWeight.w600))),
          const SizedBox(height: Espaco.m),
          FilledButton.icon(onPressed: _carregando ? null : _entrar, icon: const Icon(Icons.login_rounded), label: Text(_carregando ? 'Entrando…' : 'Entrar')),
        ],
      ),
    );
  }
}

/// Os dois acessos do app: um de administração e um de operação. O resto do
/// time continua cadastrado e entra pelo computador.
List<Profissional> acessosDoApp(List<Profissional> todos) {
  final ativos = todos.where((p) => p.ativo);
  final admin = ativos.where((p) => perfilDoCargo(p.cargo) == PerfilCelular.gestao);
  final operacao = ativos.where((p) => perfilDoCargo(p.cargo) == PerfilCelular.operacao);
  return [
    // Guilherme Cardassi, o diretor, responde pela administração
    ?admin.where((p) => p.codigo == '1').firstOrNull ?? admin.firstOrNull,
    ?operacao.where((p) => p.cargo == Cargo.operacional).firstOrNull ?? operacao.firstOrNull,
  ];
}

/// Entrada do portal das empresas: vitrine dos módulos e escolha do perfil.
class EntrarTela extends ConsumerWidget {
  const EntrarTela({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(organizacaoProvider);
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final largo = MediaQuery.sizeOf(context).width >= 900;

    final cartao = Superficie(
      padding: const EdgeInsets.all(Espaco.xg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Pulso(cor: Cores.sucesso, tamanho: 7),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Acesso corporativo',
                  style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: cor),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espaco.p),
          Text('ArcSys Mobile', style: t.headlineSmall),
          Text('Gestão de estoque e compras', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: Espaco.gg),
          const _EntrarComSenha(),
          if (kDebugMode || Uri.base.queryParameters.containsKey('demo')) ...[
            const SizedBox(height: Espaco.gg),
            Text('AMBIENTE DE DEMONSTRAÇÃO', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: Espaco.p),
            for (final p in acessosDoApp(ref.watch(profissionaisProvider)))
              Padding(
                padding: const EdgeInsets.only(bottom: Espaco.m),
                child: Superficie(
                  padding: const EdgeInsets.all(Espaco.m + 2),
                  raio: Raio.m,
                  onTap: () => ref.read(usuarioProvider.notifier).entrar(usuarioDoProfissional(ref, p)),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color.lerp(cor, Colors.white, .28)!, cor]),
                          borderRadius: BorderRadius.circular(Raio.m),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          Usuario(nome: p.nome, cargo: p.cargo, modulos: const {}).iniciais,
                          style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: Espaco.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.nome, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                            Text('${p.cargo.rotulo} · ${perfilDoCargo(p.cargo) == PerfilCelular.operacao ? 'operação' : 'administração'}', style: t.bodySmall),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );

    final vitrine = Entrada(
      child: Padding(
        padding: const EdgeInsets.all(Espaco.g),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Emblema3D(assetNome: 'modulo_almoxarifado.png', iconeFallback: Icons.inventory_2_rounded, tamanho: 96),
            const SizedBox(height: Espaco.gg),
            Text('Cada item com código,\ncada saída com motivo', style: t.headlineSmall?.copyWith(fontSize: 28, height: 1.18)),
            const SizedBox(height: Espaco.m),
            Text(
              'O estoque dá baixa no kit de cada serviço, avisa o que vence e o que está acabando, e o setor de compras recebe a sugestão do que pedir.',
              style: t.bodyMedium?.copyWith(color: Cores.textoSuave),
            ),
            const SizedBox(height: Espaco.gg),
            Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [for (final m in catalogoModulos.keys) Etiqueta(m.nomePara(org.tipo), icone: m.icone, cor: org.contratou(m) ? cor : Cores.textoFraco)],
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: true,
      child: Scaffold(
        body: FundoAmbiente(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Espaco.gg),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: largo ? 1040 : 440),
                child: largo
                    ? Row(
                        children: [
                          Expanded(flex: 11, child: vitrine),
                          const SizedBox(width: Espaco.xg),
                          Expanded(flex: 9, child: cartao),
                        ],
                      )
                    : cartao,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
