import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:portal_empresas/casca_celular.dart';
import 'package:portal_empresas/identidade_modulo.dart';
import 'package:portal_empresas/integracoes.dart';
import 'package:portal_empresas/main.dart';
import 'package:portal_empresas/organizacoes.dart';

Future<void> abrirNoCelular(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
      child: const PortalEmpresasApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Guilherme Cardassi'));
  await tester.tap(find.text('Guilherme Cardassi'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('celular: barra embaixo e início em cartões', (tester) async {
    await abrirNoCelular(tester);
    expect(find.byType(Drawer), findsNothing);
    // o botão redondo da barra abre a IA no perfil de gestão (Ler QR fica no perfil operacional)
    expect(find.byTooltip('Pergunte ao estoque'), findsOneWidget);
    expect(find.text('Ler QR'), findsNothing);
    // gestão: a navegação das especificações (Home, Mapa 3D, Relatórios)
    for (final r in ['Início', 'Mapa 3D', 'Relatórios', 'Mais']) {
      expect(find.text(r), findsOneWidget, reason: r);
    }
    await tester.scrollUntilVisible(find.text('Precisa de atenção'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Precisa de atenção'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Últimos lançamentos'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Últimos lançamentos'), findsOneWidget);
    expect(find.text('Ver gráficos'), findsNothing, reason: 'os gráficos ficam no computador');
  });

  testWidgets('celular: o botão redondo abre a IA e ela responde pelos dados', (tester) async {
    await abrirNoCelular(tester);
    await tester.tap(find.byTooltip('Pergunte ao estoque'));
    await tester.pumpAndSettle();
    expect(find.text('Pocket AI · Estoque'), findsOneWidget);
    // tocar na sugestão preenche o campo; enviar traz a resposta
    await tester.tap(find.text('O que está faltando?'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'O que está faltando?'), findsOneWidget);
    await tester.tap(find.byTooltip('Enviar pergunta'));
    await tester.pumpAndSettle();
    // a resposta sai dos alertas de agora, não de texto fixo
    expect(find.textContaining(RegExp(r'repor|mínimo|completo')), findsWidgets);
    expect(find.byType(ActionChip), findsWidgets, reason: 'as sugestões continuam à mão');
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular: as telas do dia a dia abrem sem erro', (tester) async {
    await abrirNoCelular(tester);
    final ctx = tester.element(find.byType(Scaffold).first);
    for (final c in telasNoCelular.where((c) => organizacaoAtual.contratou(moduloDoCaminho(c) ?? ModuloId.almoxarifado))) {
      GoRouter.of(ctx).go(c);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: c);
    }
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Sair'), findsOneWidget);
    expect(find.text('Categorias de itens'), findsNothing, reason: 'cadastros ficam no computador');
  });

  testWidgets('celular: relar na placa abre o pop-up de quantidade e confirma a saída', (tester) async {
    await abrirNoCelular(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/i/EST-0002');
    await tester.pumpAndSettle();
    expect(find.text('Confirmar saída'), findsOneWidget, reason: 'o pop-up abre sozinho ao chegar pela placa');
    if (find.text('Escolha o item').evaluate().isNotEmpty) {
      await tester.tap(find.byType(ActionChip).first);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Mais'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Confirmar saída de 2'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Saída registrada!'), findsOneWidget);
    await tester.tap(find.text('Ver o que foi feito'));
    await tester.pumpAndSettle();
    expect(find.text('Saída registrada'), findsOneWidget, reason: 'a tela mostra o feito, com desfazer e conferência');
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular: o pop-up da placa troca para entrada', (tester) async {
    await abrirNoCelular(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/i/EST-0002');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrada').last);
    await tester.pumpAndSettle();
    expect(find.text('Confirmar entrada'), findsOneWidget);
  });

  testWidgets('celular: serviço baixa o kit inteiro de uma vez no pop-up', (tester) async {
    await abrirNoCelular(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/estoque/atendimentos');
    await tester.pumpAndSettle();
    final botao = find.text('Baixar kit inteiro').first;
    await tester.ensureVisible(botao);
    await tester.pumpAndSettle();
    await tester.tap(botao);
    await tester.pumpAndSettle();
    final todos = find.textContaining('Baixar os ');
    if (todos.evaluate().isEmpty) {
      // kit com falta: nada sai e o pop-up diz o que falta
      expect(find.text('Falta material no kit'), findsOneWidget);
      return;
    }
    await tester.tap(todos);
    await tester.pumpAndSettle();
    expect(find.text('Kit baixado!'), findsOneWidget);
    await tester.tap(find.text('Pronto'));
    await tester.pumpAndSettle();
    expect(find.text('Kit baixado!'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular: mapa com números, galpão e corredores', (tester) async {
    await abrirNoCelular(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/estoque/mapa');
    await tester.pumpAndSettle();
    // o galpão ocupa a página inteira: os números ficam por cima e os
    // corredores abrem em folha. Nos testes não há WebGL, então aparece a
    // versão desenhada, com os mesmos dados.
    expect(find.byType(Estantes3D), findsOneWidget);
    // nada empilhado sobre o galpão: um botão só, que abre o painel
    await tester.tap(find.text('Painel'));
    await tester.pumpAndSettle();
    expect(find.text('Para onde olhar'), findsOneWidget);
    final corredores = find.textContaining('Corredores e posições');
    await tester.ensureVisible(corredores);
    await tester.pumpAndSettle();
    await tester.tap(corredores);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Posições ocupadas').first);
    await tester.pumpAndSettle();
    expect(find.text('Corredor A'), findsOneWidget);
    expect(find.text('A-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular: a quantidade do pop-up também se digita à mão', (tester) async {
    await abrirNoCelular(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/i/EST-0002');
    await tester.pumpAndSettle();
    if (find.text('Escolha o item').evaluate().isNotEmpty) {
      await tester.tap(find.byType(ActionChip).first);
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.widgetWithText(TextField, 'Quantidade'), '3');
    await tester.pumpAndSettle();
    expect(find.textContaining('Confirmar saída de 3'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Quantidade'), '999');
    await tester.pumpAndSettle();
    expect(find.textContaining('Aqui só tem'), findsOneWidget, reason: 'na saída não passa do saldo');
    expect(tester.takeException(), isNull);
  });

  testWidgets('celular: leitor com câmera, NFC e rótulo; digitar a placa abre o pop-up', (tester) async {
    await abrirNoCelular(tester);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/estoque/leitor');
    await tester.pumpAndSettle();
    // a câmera ocupa a tela e já abre lendo: o botão do meio fecha
    expect(find.textContaining('Aponte para o QR'), findsOneWidget);
    expect(find.byTooltip('Fechar a câmera'), findsOneWidget);
    await tester.tap(find.byTooltip('Digitar o código').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Código'), 'EST-0002');
    await tester.tap(find.text('Ler'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar saída'), findsOneWidget, reason: 'o QR da placa dá no mesmo pop-up da tag NFC');
    expect(tester.takeException(), isNull);
  });

  testWidgets('operação: dois acessos e a barra do dia a dia', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Guilherme Cardassi'), findsOneWidget);
    expect(find.text('Marcos Lima'), findsOneWidget);
    expect(find.text('Juliana Prado'), findsNothing);

    await tester.tap(find.text('Marcos Lima'));
    await tester.pumpAndSettle();
    for (final r in ['Início', 'Materiais', 'Lançar', 'Mais']) {
      expect(find.text(r), findsOneWidget, reason: r);
    }
    // o início de quem opera é avisos críticos e transferências
    expect(find.text('Avisos críticos'), findsWidgets);
    // dinheiro é assunto de quem acompanha: não aparece aqui
    expect(find.textContaining(r'R$'), findsNothing);
    await tester.scrollUntilVisible(find.text('Últimas transferências'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Últimas transferências'), findsOneWidget);
    for (final c in telasNoCelular.where((c) => organizacaoAtual.contratou(moduloDoCaminho(c) ?? ModuloId.almoxarifado))) {
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go(c);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: c);
    }
  });

  testWidgets('operacional: o "Mais" tem só a validade e o dia inteiro está em Lançamentos', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcos Lima'));
    await tester.pumpAndSettle();

    // os cartões de Lançamentos levam a ler a etiqueta e ao inventário, que
    // é por isso que eles saíram do "Mais"
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/estoque/movimentacoes');
    await tester.pumpAndSettle();
    for (final r in ['Ler tag ou QR', 'Entrada', 'Saída', 'Transferência', 'Inventário']) {
      expect(find.text(r), findsWidgets, reason: r);
    }
    expect(find.text('Ajuste'), findsNothing, reason: 'operacional não ajusta estoque');

    // de volta ao início, o "Mais" abre com a validade e nada mais
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/estoque');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Validade e lotes'), findsOneWidget);
    for (final r in ['Mapa do estoque', 'Baixa por serviço', 'Inventário', 'Relatórios', 'Ler placa ou código']) {
      expect(find.text(r), findsNothing, reason: r);
    }
  });

  testWidgets('operacional não vê valores em R\$ no painel nem no Pocket AI', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcos Lima'));
    await tester.pumpAndSettle();
    expect(find.textContaining('R\$'), findsNothing, reason: 'painel do operador não deve mostrar valores em reais');

    await tester.tap(find.byTooltip('Pergunte ao estoque'));
    await tester.pumpAndSettle();
    expect(find.text('Quanto vale o estoque?'), findsNothing, reason: 'sugestão de valor oculta para operacional');
    expect(find.textContaining('R\$'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rota /?demo=1 redireciona sem cair em Acesso negado', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/?demo=1');
    await tester.pumpAndSettle();
    expect(find.textContaining('não tem acesso'), findsNothing);
    expect(find.text('Guilherme Cardassi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gestão e operação têm acessos separados no celular', (tester) async {
    await abrirNoCelular(tester);
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Gestão'), findsNothing);
    expect(find.text('Operação'), findsNothing);
    expect(find.text('Ler placa ou código'), findsNothing);
    expect(find.text('Mapa do estoque'), findsNothing);
    expect(find.text('Sair'), findsOneWidget);
    await tester.tap(find.text('Sair'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Marcos Lima'));
    await tester.pumpAndSettle();
    for (final r in ['Início', 'Materiais', 'Lançar', 'Mais', 'Ler QR']) {
      expect(find.text(r), findsOneWidget, reason: r);
    }
    for (final fora in ['Mapa 3D', 'Relatórios']) {
      expect(find.text(fora), findsNothing, reason: fora);
    }
    await tester.tap(find.text('Estoque'));
    await tester.pumpAndSettle();
    expect(find.text('Equipe e acessos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seletor mostra só Estoque, Placas, Compras e Núcleo e navega pelo Núcleo', (tester) async {
    await abrirNoCelular(tester);
    await tester.tap(find.text('Estoque'));
    await tester.pumpAndSettle();
    expect(find.text('Módulos'), findsOneWidget);
    expect(find.text('Compras'), findsOneWidget);
    expect(find.text('Placas NFC e QR'), findsOneWidget);
    expect(find.text('Equipe e acessos'), findsOneWidget);
    for (final fora in ['Patrimônio', 'Ordem de serviço', 'Frota', 'Financeiro', 'Módulo não disponível']) {
      expect(find.text(fora), findsNothing, reason: fora);
    }

    await tester.tap(find.text('Equipe e acessos'));
    await tester.pumpAndSettle();
    expect(find.text('Núcleo'), findsWidgets);
    expect(tester.takeException(), isNull);

    final ctx = tester.element(find.byType(Scaffold).first);
    for (final rota in ['/equipe', '/equipe/empresas', '/equipe/acessos', '/equipe/empresa']) {
      GoRouter.of(ctx).go(rota);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: rota);
    }
  });

  testWidgets('operador não vê R\$ em Materiais nem Lançamentos e pode pedir reposição', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcos Lima'));
    await tester.pumpAndSettle();

    // Materiais: sem R$ e card Para repor abre modal com solicitação de compra
    await tester.tap(find.text('Materiais'));
    await tester.pumpAndSettle();
    expect(find.text('Em estoque'), findsOneWidget);
    expect(find.text('Para repor'), findsOneWidget);
    expect(find.textContaining('R\$'), findsNothing, reason: 'Materiais no operacional deve mostrar quantidades');
    await tester.tap(find.text('Para repor'));
    await tester.pumpAndSettle();
    expect(find.text('Itens para repor'), findsOneWidget);
    expect(find.text('Solicitar compra'), findsOneWidget);
    await tester.tap(find.text('Ver lista filtrada'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Lançamentos: sem R$ e cards filtram o histórico
    await tester.tap(find.text('Lançar'));
    await tester.pumpAndSettle();
    expect(find.text('Entrou hoje'), findsOneWidget);
    expect(find.text('Saiu hoje'), findsOneWidget);
    expect(find.textContaining('R\$'), findsNothing, reason: 'Lançamentos no operacional deve mostrar quantidades');
    await tester.tap(find.text('Entrou hoje'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Saiu hoje'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('operação: botão Filtrar abre modal e tocar em card da fila abre modal sem overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [organizacaoProvider.overrideWithValue(organizacaoAtual), hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15)), ...integracoes],
        child: const PortalEmpresasApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcos Lima'));
    await tester.pumpAndSettle();

    final botaoFiltrar = find.text('Filtrar');
    await tester.ensureVisible(botaoFiltrar);
    await tester.pumpAndSettle();
    await tester.tap(botaoFiltrar);
    await tester.pumpAndSettle();
    expect(find.text('Filtrar tarefas'), findsOneWidget);
    await tester.tap(find.text('Contagem e validade'));
    await tester.pumpAndSettle();
    expect(find.text('Limpar'), findsOneWidget);
    await tester.tap(find.text('Limpar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final cardContagem = find.text('Contagem do dia');
    if (cardContagem.evaluate().isNotEmpty) {
      await tester.ensureVisible(cardContagem.first);
      await tester.pumpAndSettle();
      await tester.tap(cardContagem.first);
      await tester.pumpAndSettle();
      expect(find.text('Contar agora'), findsOneWidget);
      expect(find.text('Ver material'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Ver material'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    } else {
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('núcleo: Quem vê o quê alterna entre Por cargo e Por profissional sem overflow', (tester) async {
    await abrirNoCelular(tester);
    final ctx = tester.element(find.byType(Scaffold).first);
    GoRouter.of(ctx).go('/equipe/acessos');
    await tester.pumpAndSettle();

    expect(find.text('Por cargo'), findsOneWidget);
    expect(find.text('Por profissional'), findsOneWidget);
    await tester.tap(find.text('Por profissional'));
    await tester.pumpAndSettle();
    expect(find.text('Profissional'), findsOneWidget);
    expect(find.text('Segue o padrão do cargo'), findsOneWidget);

    final primeiroSwitch = find.byType(SwitchListTile).first;
    await tester.ensureVisible(primeiroSwitch);
    await tester.pumpAndSettle();
    await tester.tap(primeiroSwitch);
    await tester.pumpAndSettle();
    expect(find.text('Voltar ao padrão'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(ListView).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voltar ao padrão'));
    await tester.pumpAndSettle();
    expect(find.text('Segue o padrão do cargo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
