import 'dart:convert';

import 'package:arc_pocket/servidor/cliente_arc.dart';
import 'package:arc_pocket/servidor/conversa.dart';
import 'package:arc_pocket/servidor/sessao.dart';
import 'package:arc_pocket/ui/cartao_resposta.dart';
import 'package:arc_pocket/ui/rosto_arc.dart';
import 'package:arc_pocket/ui/tela_rosto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _turno({String sessao = 'sess_1'}) => {
  'version': '2.0',
  'session_id': sessao,
  'turn_id': 't1',
  'transcript': 'quem mais pegou luvas',
  'speech_text': 'Quem mais pegou luvas foi o Carlos.',
  'provider_used': 'claude',
  'contingency_notice': null,
  'display': {
    'kind': 'chart',
    'title': 'Quantidade por funcionario',
    'kpis': [
      {'label': 'Total (Quantidade)', 'value': '42', 'emphasis': 'normal'},
    ],
    'lines': [
      {'titulo': 'Carlos Silva', 'detalhe': '30'},
    ],
    'chart': {
      'titulo': 'Quantidade por funcionario',
      'tipo': 'bar',
      'unidade': '',
      'barras': [
        {'label': 'Carlos Silva', 'value': 30, 'display_value': '30', 'emphasis': 'normal'},
        {'label': 'Ana Oliveira', 'value': 12, 'display_value': '12', 'emphasis': 'normal'},
      ],
    },
  },
  'assistant_audio': {'mime_type': 'audio/mpeg', 'data_base64': 'AAAA'},
  'usage': <String, dynamic>{},
};

void main() {
  test('lê a resposta do servidor (fala, tela, áudio e sessão)', () {
    final r = RespostaArc.doJson(_turno());
    expect(r.fala, contains('Carlos'));
    expect(r.indicadores.single.valor, '42');
    expect(r.barras, hasLength(2));
    expect(r.transcricao, 'quem mais pegou luvas');
    expect(r.audioMime, 'audio/mpeg');
    expect(r.sessao, 'sess_1');
    expect(r.temDetalhes, isTrue);
  });

  test('envia o login, reaproveita a sessão e trata os erros do servidor', () async {
    final corpos = <Map<String, dynamic>>[];
    final cabecalhos = <Map<String, String>>[];
    var status = 200;
    final cliente = ClienteArc(
      servidor: 'http://arc.teste/',
      token: () => 'jwt-123',
      cliente: MockClient((req) async {
        corpos.add(jsonDecode(req.body) as Map<String, dynamic>);
        cabecalhos.add(req.headers);
        expect(req.url.toString(), 'http://arc.teste/v2/agent/turn');
        return http.Response(status == 200 ? jsonEncode(_turno()) : jsonEncode({'detail': 'Sessao invalida ou expirada.'}), status, headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );

    await cliente.perguntar(texto: 'quem mais pegou luvas?');
    expect(cabecalhos.first['Authorization'], 'Bearer jwt-123');
    expect(corpos.first['session_id'], isNull);
    await cliente.perguntar(texto: 'e no mês passado?');
    expect(corpos.last['session_id'], 'sess_1');

    status = 401;
    await expectLater(cliente.perguntar(texto: 'oi'), throwsA(isA<ErroArc>().having((e) => e.precisaEntrar, 'precisaEntrar', isTrue)));
    status = 503;
    await expectLater(cliente.perguntar(texto: 'oi'), throwsA(isA<ErroArc>().having((e) => e.mensagem, 'mensagem', contains('indisponível'))));
  });

  test('sem login não chama o servidor', () async {
    var chamou = false;
    final cliente = ClienteArc(servidor: 'http://x', token: () => null, cliente: MockClient((_) async {
      chamou = true;
      return http.Response('{}', 200);
    }));
    await expectLater(cliente.perguntar(texto: 'oi'), throwsA(isA<ErroArc>()));
    expect(chamou, isFalse);
  });

  testWidgets('o cartão mostra a fala, os indicadores e o gráfico', (tester) async {
    var repetiu = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CartaoResposta(resposta: RespostaArc.doJson(_turno()), aoRepetir: () => repetiu = true)),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Quem mais pegou luvas'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Ana Oliveira'), findsOneWidget);
    await tester.tap(find.byTooltip('Ouvir de novo'));
    expect(repetiu, isTrue);
  });

  test('sem login entra em demonstração e usa o token demo', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(sessaoProvider.notifier).entrarSemLogin();
    expect(c.read(sessaoProvider).logado, isTrue);
    expect(c.read(sessaoProvider).demonstracao, isTrue);
    expect(c.read(sessaoProvider.notifier).token(), 'demo');
  });

  testWidgets('o rosto desenha todos os momentos', (tester) async {
    for (final m in Momento.values) {
      await tester.pumpWidget(MaterialApp(home: Scaffold(backgroundColor: corFundoRosto, body: Center(child: RostoArc(momento: m, escala: 1.5)))));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(RostoArc), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tela inicial mostra o rosto e avisa quando não dá para gravar', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: TelaRosto())));
    expect(find.byType(RostoArc), findsOneWidget);
    expect(find.textContaining('Toque no rosto'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(Scaffold)) + const Offset(60, 40));
    await tester.pump();
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
