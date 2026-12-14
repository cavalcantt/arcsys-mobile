// ARC no celular: cliente de teste do agente (Marco A). Toda a inteligência
// fica no servidor (pocket_ai/backend); o app só faz login, grava a voz,
// mostra a resposta e toca a fala.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'servidor/conversa.dart';
import 'servidor/sessao.dart';
import 'ui/tela_aparelho.dart';
import 'ui/tela_entrar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  await iniciarSupabase();
  runApp(const ProviderScope(child: ArcApp()));
}

class ArcApp extends StatelessWidget {
  const ArcApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ARC',
    debugShowCheckedModeBanner: false,
    theme: temaPlataforma(primaria: const Color(0xFF1F4FD8)),
    color: const Color(0xFF02040A),
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Portao(),
  );
}

/// Sem login vai para a entrada; com login, para a conversa.
class Portao extends ConsumerStatefulWidget {
  const Portao({super.key});

  @override
  ConsumerState<Portao> createState() => _PortaoState();
}

class _PortaoState extends ConsumerState<Portao> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(assistenteProvider.notifier).descobrirServidor();
      ref.read(sessaoProvider.notifier).retomar();
    });
    // volta do login com o Google
    Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedIn && !ref.read(sessaoProvider).logado && !ref.read(sessaoProvider).carregando) ref.read(sessaoProvider.notifier).retomar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessaoProvider);
    if (s.iniciando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return s.logado ? const TelaAparelho() : const TelaEntrar();
  }
}
