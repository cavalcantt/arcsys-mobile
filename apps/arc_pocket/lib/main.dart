import 'package:estoque/estoque.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'ui/tela_arc.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await iniciarSupabase();
  usePathUrlStrategy();
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
  runApp(const ProviderScope(child: ArcPocketApp()));
}

class ArcPocketApp extends StatelessWidget {
  const ArcPocketApp({super.key, this.buscarClima = true});

  final bool buscarClima;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ARC · Pocket AI',
    debugShowCheckedModeBanner: false,
    theme: temaPlataforma(primaria: const Color(0xFF002B6D)),
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: ArcHomeTela(buscarClima: buscarClima),
  );
}
