import 'package:arc_pocket/main.dart';
import 'package:arc_pocket/motor/motor_arc.dart';
import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  test('wake word ARC reconhece ARC, Oi ARC, Arq e E o Arks com saudacao personalizada', () {
    for (final fala in ['ARC', 'Oi, ARC', 'E o Arks?', 'Ei Ark!', 'Arks', 'Arq']) {
      final w = interpretarPalavraChaveArc(fala);
      expect(w.detectou, isTrue, reason: 'Falhou ao detectar: $fala');
      expect(w.comando, isEmpty);
    }

    final w2 = interpretarPalavraChaveArc('E o Arks, quantas luvas saíram hoje?');
    expect(w2.detectou, isTrue);
    expect(w2.comando, 'quantas luvas saíram hoje?');

    final w3 = interpretarPalavraChaveArc('ARC, quantas luvas saíram hoje?');
    expect(w3.detectou, isTrue);
    expect(w3.comando, 'quantas luvas saíram hoje?');

    expect(saudacaoArc('Carlos Cavalcanti'), 'Oi, Carlos! O que o senhor deseja?');
    expect(saudacaoArc(null), 'Oi! O que o senhor deseja?');
  });

  test('motor ARC responde consultas de estoque, documentos e trava fora do assunto', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final cad = container.read(cadastrosProvider);
    final motor = container.read(motorProvider);
    final alertas = container.read(alertasProvider);
    final reqs = container.read(requisicoesEstoqueProvider);
    final hoje = container.read(hojeProvider);

    ArcResposta ask(String txt) => processarPerguntaArc(
      texto: txt,
      nomeUsuario: 'Guilherme Cardassi',
      cadastros: cad,
      motor: motor,
      alertas: alertas,
      requisicoes: reqs,
      hoje: hoje,
    );

    expect(ask('E o Arks?').texto, 'Oi, Guilherme! O que o senhor deseja?');
    expect(ask('Quem ganhou o jogo ontem?').texto, mensagemForaDoSistema);
    expect(ask('Como está o meu estoque hoje?').texto, contains('itens ativos'));
    expect(ask('Qual material está em baixa e precisa de cotação?').kpis, isNotEmpty);
    expect(ask('Quem é o funcionário que está mais consumindo o estoque hoje?').grafico?.barras, isNotEmpty);

    final qr = ask('Gerar QR Code de luva');
    expect(qr.qr != null || qr.texto.contains('Encontrei'), isTrue);

    final pdf = ask('Gerar relatório em PDF das transferências');
    expect(pdf.relatorio, isNotNull);
    expect(pdf.relatorio!.colunas, contains('Origem'));
  });

  testWidgets('ArcPocketApp inicia so com o rostinho e sobe painel 240x284 ao deslizar para cima', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ArcPocketApp(buscarClima: false)));
    await tester.pump();

    // Estado inicial: SOMENTE o rostinho, sem navbar e sem "Toque para falar"
    expect(find.byKey(const Key('arc_rosto_puro')), findsOneWidget);
    expect(find.text('Toque para falar'), findsNothing);
    expect(find.text('Dados'), findsNothing);
    expect(find.text('QR'), findsNothing);

    // Deslizar para cima revela barra superior, abas e informacoes
    await tester.fling(find.byKey(const Key('arc_rosto_puro')), const Offset(0, -140), 600);
    await tester.pumpAndSettle();

    expect(find.text('ARC'), findsOneWidget);
    expect(find.text('Dados'), findsOneWidget);
    expect(find.text('QR'), findsOneWidget);
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Valor em estoque'), findsOneWidget);
    expect(find.text('Hoje'), findsOneWidget);

    await tester.tap(find.text('7d'));
    await tester.pump();
    await tester.tap(find.text('30d'));
    await tester.pump();

    await tester.tap(find.text('QR'));
    await tester.pump();
    expect(find.textContaining('Portal ARC'), findsOneWidget);

    await tester.tap(find.text('Menu'));
    await tester.pump();
    expect(find.text('Hardware · ESP32-S3'), findsOneWidget);

    await tester.tap(find.text('PDF Transf.'));
    await tester.pump();
    expect(find.text('Baixar PDF'), findsOneWidget);
    expect(find.text('Excel'), findsOneWidget);

    // Volta para somente o rostinho sem navbar
    await tester.tap(find.text('Rosto'));
    await tester.pump();
    expect(find.byKey(const Key('arc_rosto_puro')), findsOneWidget);
    expect(find.text('Dados'), findsNothing);
  });
}
