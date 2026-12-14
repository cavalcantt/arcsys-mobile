import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../servidor/conversa.dart';
import '../servidor/sessao.dart';
import 'rosto_arc.dart';

class TelaEntrar extends ConsumerStatefulWidget {
  const TelaEntrar({super.key});

  @override
  ConsumerState<TelaEntrar> createState() => _TelaEntrarState();
}

class _TelaEntrarState extends ConsumerState<TelaEntrar> {
  final _email = TextEditingController();
  final _senha = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  void _entrar() => ref.read(sessaoProvider.notifier).entrar(_email.text, _senha.text);

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessaoProvider);
    final tema = Theme.of(context);
    return Scaffold(
      backgroundColor: Cores.fundo,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Espaco.gg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 120,
                        height: 96,
                        decoration: BoxDecoration(color: corFundoRosto, borderRadius: BorderRadius.circular(24)),
                        alignment: Alignment.center,
                        child: const RostoArc(momento: Momento.parado, escala: 0.9),
                      ),
                    ),
                    const SizedBox(height: Espaco.g),
                    Text('ARC', textAlign: TextAlign.center, style: tema.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: Cores.texto)),
                    const SizedBox(height: Espaco.xs),
                    Text('Pergunte sobre o estoque, por voz ou por texto.', textAlign: TextAlign.center, style: tema.textTheme.bodyMedium?.copyWith(color: Cores.textoSuave)),
                    const SizedBox(height: Espaco.xg),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'E-mail'),
                    ),
                    const SizedBox(height: Espaco.m),
                    TextField(
                      controller: _senha,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _entrar(),
                      decoration: const InputDecoration(labelText: 'Senha'),
                    ),
                    if (s.erro != null) ...[
                      const SizedBox(height: Espaco.m),
                      Text(s.erro!, style: const TextStyle(color: Cores.perigo)),
                    ],
                    const SizedBox(height: Espaco.g),
                    FilledButton(
                      onPressed: s.carregando ? null : _entrar,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      child: Text(s.carregando ? 'Entrando…' : 'Entrar'),
                    ),
                    const SizedBox(height: Espaco.p),
                    OutlinedButton.icon(
                      onPressed: s.carregando ? null : () => ref.read(sessaoProvider.notifier).entrarComGoogle(),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      icon: const Icon(Icons.account_circle_outlined),
                      label: const Text('Entrar com o Google'),
                    ),
                    const SizedBox(height: Espaco.gg),
                    TextButton(
                      onPressed: s.carregando ? null : ref.read(sessaoProvider.notifier).entrarSemLogin,
                      child: const Text('Testar sem login (visitante)'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
