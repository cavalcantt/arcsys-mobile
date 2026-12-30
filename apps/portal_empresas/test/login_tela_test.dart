import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';
import 'package:portal_empresas/integracoes.dart';
import 'package:portal_empresas/main.dart';
import 'package:portal_empresas/organizacoes.dart';

void main() {
  testWidgets('tela de login em celular estreito (360px) não corta e-mail nem senha', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          organizacaoProvider.overrideWithValue(organizacaoAtual),
          hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)),
          ...integracoes,
        ],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();

    final campos = find.byType(TextField);
    expect(campos, findsNWidgets(2));

    // Digita usuário sem arroba: deve mostrar a prévia com @cardassi.com
    await tester.enterText(campos.at(0), 'aderruan.cavalcanti');
    await tester.pumpAndSettle();
    expect(find.text('Entrará como aderruan.cavalcanti@cardassi.com'), findsOneWidget);

    // Digita e-mail completo longo: campo aceita 2 linhas para nunca cortar
    await tester.enterText(campos.at(0), 'aderruan.cavalcanti.gestao@cardassi.com');
    await tester.pumpAndSettle();
    final campoEmail = tester.widget<TextField>(campos.at(0));
    expect(campoEmail.maxLines, 2);

    // Digita senha longa e toca no olhinho: campo expande até 3 linhas visíveis
    await tester.enterText(campos.at(1), 'SenhaCorporativaMuitoLonga#2026!');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(campos.at(1)).obscureText, isTrue);

    await tester.tap(find.byTooltip('Mostrar senha'));
    await tester.pumpAndSettle();
    final campoSenhaVisivel = tester.widget<TextField>(campos.at(1));
    expect(campoSenhaVisivel.obscureText, isFalse);
    expect(find.text('Senha digitada: SenhaCorporativaMuitoLonga#2026!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
