import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:portal_empresas/casca_celular.dart';
import 'package:portal_empresas/identidade_modulo.dart';
import 'package:portal_empresas/integracoes.dart';
import 'package:portal_empresas/main.dart';
import 'package:portal_empresas/organizacoes.dart';

Future<void> abrir(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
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
}

void main() {
  testWidgets('entra como diretoria e cai no início mobile do estoque', (tester) async {
    await abrir(tester);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Gestão de estoque e compras'), findsOneWidget);
    await tester.tap(find.text('Guilherme Cardassi'));
    await tester.pumpAndSettle();
    expect(find.text('Valor em estoque'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('todas as telas mobile dos módulos abrem sem erro', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Guilherme Cardassi'));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(Scaffold).first);
    for (final c in telasNoCelular.where((c) => organizacaoAtual.contratou(moduloDoCaminho(c) ?? ModuloId.almoxarifado))) {
      GoRouter.of(ctx).go(c);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: c);
    }
  });

  testWidgets('painel do estoque mobile: indicadores e atenção visíveis', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Guilherme Cardassi'));
    await tester.pumpAndSettle();
    expect(find.text('Valor em estoque'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Precisa de atenção'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Precisa de atenção'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('placa de saída: abre o pop-up rápido e confirma saída', (tester) async {
    await abrir(tester);
    await tester.tap(find.text('Guilherme Cardassi'));
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/i/EST-0002');
    await tester.pumpAndSettle();
    expect(find.text('Confirmar saída'), findsOneWidget);
    if (find.text('Escolha o item').evaluate().isNotEmpty) {
      await tester.tap(find.byType(ActionChip).first);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.textContaining('Confirmar saída de 1'));
    await tester.pumpAndSettle();
    expect(find.text('Saída registrada!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('placa lida sem login: entra e volta para a operação', (tester) async {
    await abrir(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/i/EST-0001');
    await tester.pumpAndSettle();
    expect(find.text('Guilherme Cardassi'), findsOneWidget);
    await tester.tap(find.text('Guilherme Cardassi'));
    await tester.pumpAndSettle();
    expect(find.text('Entrada de material'), findsWidgets);
  });
}
