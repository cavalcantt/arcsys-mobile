import 'dart:convert';

import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:http/http.dart' as http;
import 'package:nucleo_ui/nucleo_ui.dart' show Formato;

import 'motor_arc.dart';

enum ProvedorIaArc {
  local('Regras locais (grátis)'),
  groq('Groq · Llama 3.3 (chave grátis)'),
  gemini('Gemini · Google AI Studio (chave grátis)'),
  servidor('Servidor Pocket AI');

  const ProvedorIaArc(this.rotulo);
  final String rotulo;

  static ProvedorIaArc porNome(String? nome) =>
      ProvedorIaArc.values.firstWhere((v) => v.name == nome, orElse: () => ProvedorIaArc.local);
}

Map<String, dynamic> _montarContextoArcSys({
  required String? nomeUsuario,
  required Cadastros cadastros,
  required MotorEstoque motor,
  required List<AlertaEstoque> alertas,
  required List<RequisicaoEstoque> requisicoes,
  required DateTime hoje,
}) {
  final ativos = cadastros.itens.where((i) => i.ativo).toList();
  return {
    'agora': hoje.toIso8601String(),
    'usuario': nomeUsuario ?? 'Gestor Demo',
    'valor_total_estoque': Formato.moeda(motor.valorTotal),
    'locais': [
      for (final l in cadastros.locaisAtivos) {'codigo': l.codigo, 'nome': l.nome, 'tipo': l.tipo.name},
    ],
    'itens': [
      for (final it in ativos.take(35))
        {
          'codigo': it.codigo,
          'descricao': it.descricao,
          'unidade': it.unidade,
          'saldo': motor.saldoItem(it.codigo),
          'minimo': it.minimo,
        },
    ],
    'alertas': [
      for (final a in alertas.take(20))
        {
          'tipo': a.tipo.name,
          'material': cadastros.item(a.item)?.descricao ?? a.item,
          'saldo': motor.saldoItem(a.item),
        },
    ],
    'movimentos_recentes': [
      for (final m in motor.movimentos.reversed.take(25))
        {
          'tipo': m.tipo.rotulo,
          'material': cadastros.item(m.item)?.descricao ?? m.item,
          'qtd': m.quantidade,
          'quem': m.quem,
          'origem': m.origem,
          'destino': m.destino,
          'quando': m.quando.toIso8601String(),
        },
    ],
    'requisicoes': [
      for (final r in requisicoes.take(15))
        {
          'codigo': r.codigo,
          'tipo': r.tipo.name,
          'situacao': r.situacao.rotulo,
          'solicitante': r.solicitante,
          'origem': r.origem,
          'destino': r.destino,
          'motivo_repeticao': r.motivo,
          'itens': [
            for (final ri in r.itens)
              {'material': cadastros.item(ri.item)?.descricao ?? ri.item, 'qtd': ri.quantidade},
          ],
        },
    ],
  };
}

String _promptSistema(Map<String, dynamic> ctx) => '''
Você é o ARC, assistente de voz de bolso do sistema de estoque ArcSys.
Responda SEMPRE em JSON válido seguindo exatamente este formato:
{
  "acao": "responder | pdf_transferencias | pdf_movimentacoes | pdf_em_baixa | pdf_posicao | qrcode | grafico_consumo | grafico_estoque | preparar_requisicao | fora_do_sistema",
  "titulo": "Título curto (até 24 caracteres)",
  "fala": "Resposta natural e objetiva em português do Brasil (1 a 2 frases curtas para voz)",
  "kpis": [{"label": "Rótulo", "value": "Valor", "emphasis": "ok|warn|danger|normal"}],
  "linhas": [{"titulo": "Item", "detalhe": "Detalhe"}],
  "material": "nome do material quando aplicável ou null",
  "quantidade": 1,
  "destino": "local/filial opcional ou null"
}
Regras obrigatórias:
1. Nunca invente quantidades, pessoas, protocolos ou materiais. Baseie-se apenas no JSON do contexto abaixo.
2. Se o usuário perguntar algo sem relação com o estoque, almoxarifado ou sistema da empresa (ex.: futebol, piadas, receitas), use "acao": "fora_do_sistema" e "fala": "$mensagemForaDoSistema".
3. Para abrir uma requisição/transferência de material, use "acao": "preparar_requisicao", preenchendo "material", "quantidade" e "destino".
4. Para gerar PDF/Excel, use "pdf_transferencias", "pdf_movimentacoes", "pdf_em_baixa" ou "pdf_posicao".
5. Para QR Code, use "acao": "qrcode" com "material". Para gráficos, use "grafico_consumo" ou "grafico_estoque".

Contexto atual do ArcSys:
${jsonEncode(ctx)}
''';

ArcResposta? _converterJsonIa(
  Map<String, dynamic> j, {
  required String? nomeUsuario,
  required Cadastros cadastros,
  required MotorEstoque motor,
  required List<AlertaEstoque> alertas,
  required List<RequisicaoEstoque> requisicoes,
  required DateTime hoje,
}) {
  final acao = '${j['acao'] ?? 'responder'}'.trim();
  final fala = '${j['fala'] ?? ''}'.trim();
  final titulo = '${j['titulo'] ?? 'ARC'}'.trim();
  final mat = j['material'] == null ? '' : '${j['material']}'.trim();
  final qtd = j['quantidade'] is num ? (j['quantidade'] as num).toDouble() : double.tryParse('${j['quantidade'] ?? ''}');
  final dest = j['destino'] == null ? '' : '${j['destino']}'.trim();

  ArcResposta delegar(String sintaxe) => processarPerguntaArc(
    texto: sintaxe,
    nomeUsuario: nomeUsuario,
    cadastros: cadastros,
    motor: motor,
    alertas: alertas,
    requisicoes: requisicoes,
    hoje: hoje,
  );

  switch (acao) {
    case 'fora_do_sistema':
      return const ArcResposta(titulo: 'Fora do sistema', texto: mensagemForaDoSistema);
    case 'pdf_transferencias':
      return delegar('gerar relatório em pdf das transferências');
    case 'pdf_movimentacoes':
      return delegar('gerar relatório em pdf das movimentações');
    case 'pdf_em_baixa':
      return delegar('gerar relatório em pdf dos materiais em baixa');
    case 'pdf_posicao':
      return delegar('gerar relatório em pdf da posição do estoque');
    case 'qrcode':
      return delegar(mat.isNotEmpty ? 'gerar qr code de $mat' : 'gerar qr code');
    case 'grafico_consumo':
      return delegar('gráfico de consumo por funcionário');
    case 'grafico_estoque':
      return delegar('gráfico de estoque por material');
    case 'preparar_requisicao':
      if (mat.isEmpty) return delegar('preparar requisição');
      final qTxt = qtd != null ? '${qtd == qtd.roundToDouble() ? qtd.toInt() : qtd}' : '1';
      final destTxt = dest.isNotEmpty ? ' para $dest' : '';
      return delegar('gere uma requisição de $qTxt $mat$destTxt');
  }

  if (fala.isEmpty) return null;
  final kpis = [
    for (final item in (j['kpis'] as List? ?? const []).take(2))
      if (item is Map)
        ArcKpi(
          label: '${item['label'] ?? ''}',
          value: '${item['value'] ?? ''}',
          emphasis: '${item['emphasis'] ?? 'normal'}',
        ),
  ];
  final linhas = [
    for (final l in (j['linhas'] as List? ?? const []).take(4))
      if (l is Map) ArcLinha(titulo: '${l['titulo'] ?? ''}', detalhe: '${l['detalhe'] ?? ''}'),
  ];
  return ArcResposta(
    titulo: titulo.isEmpty ? 'ARC' : titulo,
    texto: fala,
    kpis: kpis,
    linhas: linhas,
  );
}

Future<ArcResposta> responderComIaOuLocal({
  required String texto,
  required ProvedorIaArc provedor,
  required String apiKey,
  required String servidorUrl,
  required String? accessToken,
  required String? nomeUsuario,
  required Cadastros cadastros,
  required MotorEstoque motor,
  required List<AlertaEstoque> alertas,
  required List<RequisicaoEstoque> requisicoes,
  required DateTime hoje,
}) async {
  final wake = interpretarPalavraChaveArc(texto);
  if (wake.detectou && wake.comando.isEmpty) {
    return ArcResposta(titulo: 'ARC ativo', texto: saudacaoArc(nomeUsuario));
  }
  final pergunta = wake.detectou ? wake.comando : texto.trim();

  if (provedor == ProvedorIaArc.servidor && servidorUrl.trim().isNotEmpty) {
    try {
      final resp = await http
          .post(
            Uri.parse('${servidorUrl.trim().replaceAll(RegExp(r'/+$'), '')}/v1/turn'),
            headers: {
              'Authorization': 'Bearer ${accessToken ?? 'demo'}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'text': pergunta, 'want_audio': false}),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final body = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final at = body['assistant_text'] as Map<String, dynamic>?;
        if (at != null) {
          return ArcResposta(
            titulo: at['display_title'] as String? ?? 'ARC',
            texto: '${at['speech_text'] ?? ''}',
            kpis: [
              for (final k in (at['kpis'] as List? ?? const []))
                ArcKpi(label: '${k['label'] ?? ''}', value: '${k['value'] ?? ''}', emphasis: '${k['emphasis'] ?? 'normal'}'),
            ],
            linhas: [
              for (final l in (at['display_lines'] as List? ?? const []))
                ArcLinha(titulo: '${l['titulo'] ?? ''}', detalhe: '${l['detalhe'] ?? ''}'),
            ],
          );
        }
      }
    } catch (_) {}
  }

  if (provedor == ProvedorIaArc.groq && apiKey.trim().isNotEmpty) {
    try {
      final ctx = _montarContextoArcSys(
        nomeUsuario: nomeUsuario,
        cadastros: cadastros,
        motor: motor,
        alertas: alertas,
        requisicoes: requisicoes,
        hoje: hoje,
      );
      final resp = await http
          .post(
            Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
            headers: {
              'Authorization': 'Bearer ${apiKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': 'llama-3.3-70b-versatile',
              'temperature': 0.2,
              'response_format': {'type': 'json_object'},
              'messages': [
                {'role': 'system', 'content': _promptSistema(ctx)},
                {'role': 'user', 'content': pergunta},
              ],
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final body = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final content = (body['choices'] as List?)?.firstOrNull?['message']?['content'] as String?;
        if (content != null && content.isNotEmpty) {
          final parsed = jsonDecode(content) as Map<String, dynamic>;
          final conv = _converterJsonIa(
            parsed,
            nomeUsuario: nomeUsuario,
            cadastros: cadastros,
            motor: motor,
            alertas: alertas,
            requisicoes: requisicoes,
            hoje: hoje,
          );
          if (conv != null) return conv;
        }
      }
    } catch (_) {}
  }

  if (provedor == ProvedorIaArc.gemini && apiKey.trim().isNotEmpty) {
    try {
      final ctx = _montarContextoArcSys(
        nomeUsuario: nomeUsuario,
        cadastros: cadastros,
        motor: motor,
        alertas: alertas,
        requisicoes: requisicoes,
        hoje: hoje,
      );
      final resp = await http
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${apiKey.trim()}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'systemInstruction': {
                'parts': [{'text': _promptSistema(ctx)}],
              },
              'contents': [
                {
                  'role': 'user',
                  'parts': [{'text': pergunta}],
                },
              ],
              'generationConfig': {
                'temperature': 0.2,
                'responseMimeType': 'application/json',
              },
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final body = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final textOut = (body['candidates'] as List?)?.firstOrNull?['content']?['parts']?.firstOrNull?['text'] as String?;
        if (textOut != null && textOut.isNotEmpty) {
          final parsed = jsonDecode(textOut) as Map<String, dynamic>;
          final conv = _converterJsonIa(
            parsed,
            nomeUsuario: nomeUsuario,
            cadastros: cadastros,
            motor: motor,
            alertas: alertas,
            requisicoes: requisicoes,
            hoje: hoje,
          );
          if (conv != null) return conv;
        }
      }
    } catch (_) {}
  }

  return processarPerguntaArc(
    texto: texto,
    nomeUsuario: nomeUsuario,
    cadastros: cadastros,
    motor: motor,
    alertas: alertas,
    requisicoes: requisicoes,
    hoje: hoje,
  );
}
