import 'package:flutter/material.dart';

import 'tokens.dart';

/// Tema único da plataforma. [primaria] é a cor da prefeitura.
ThemeData temaPlataforma({Color primaria = Cores.primaria}) {
  final esquema = ColorScheme.fromSeed(seedColor: primaria, primary: primaria, surface: Cores.superficie);
  const textos = TextTheme(
    headlineSmall: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Cores.texto, letterSpacing: -.6, height: 1.2),
    titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Cores.texto, letterSpacing: -.3),
    titleMedium: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Cores.texto, letterSpacing: -.15),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Cores.texto),
    bodyLarge: TextStyle(fontSize: 15, color: Cores.texto, height: 1.45),
    bodyMedium: TextStyle(fontSize: 14, color: Cores.texto, height: 1.45),
    bodySmall: TextStyle(fontSize: 12.5, color: Cores.textoSuave, height: 1.4),
    labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
  );
  final bordaCampo = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Cores.borda),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: Cores.fundo,
    textTheme: textos,
    dividerColor: Cores.borda,
    dividerTheme: const DividerThemeData(color: Cores.borda, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Cores.superficie,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: const TextStyle(color: Cores.textoSuave, fontSize: 14),
      border: bordaCampo,
      enabledBorder: bordaCampo,
      focusedBorder: bordaCampo.copyWith(borderSide: BorderSide(color: primaria, width: 1.6)),
      hintStyle: const TextStyle(color: Cores.textoFraco),
    ),
    // todo botão tem a mesma altura, a mesma largura mínima e o mesmo raio
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(Medidas.botaoLarguraMinima, Medidas.botao)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.m))),
        shadowColor: WidgetStatePropertyAll(primaria.withValues(alpha: 0.32)),
        elevation: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return 0;
          if (states.contains(WidgetState.hovered)) return 5;
          return 2;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(Medidas.botaoLarguraMinima, Medidas.botao),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        backgroundColor: Cores.superficie,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        side: const BorderSide(color: Cores.borda),
        foregroundColor: Cores.texto,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.m)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, Medidas.botao),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.m)),
      ),
    ),
    chipTheme: ChipThemeData(
      side: const BorderSide(color: Cores.borda),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.total)),
      labelStyle: const TextStyle(fontSize: 13, color: Cores.texto),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Cores.texto, borderRadius: BorderRadius.circular(Raio.p)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12.5),
    ),
  );
}
