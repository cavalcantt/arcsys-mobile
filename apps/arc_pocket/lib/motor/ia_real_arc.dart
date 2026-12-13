import 'dart:convert';

import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:http/http.dart' as http;
import 'package:nucleo_ui/nucleo_ui.dart' show Formato;

import 'motor_arc.dart';

enum ProvedorIaArc {
  local('Regras locais (demo/offline)'),
  servidor('Servidor ARC Core 2.0'),
  muse('Muse Spark 1.3 · Meta API'),
  claude('Claude Sonnet · Anthropic'),
  groq('Groq · GPT-OSS / Llama'),
  gemini('Gemini · Google AI Studio');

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

String _promptSistema(Map<String, dynamic> ctx) {
  final usuario = '${ctx['usuario'] ?? 'Gestor'}'.trim();
  final primeiroNome = usuario.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).firstOrNull ?? 'Gestor';
  return '''
Você é o ARC, assistente de voz de bolso inteligente e natural do sistema de estoque ArcSys.
Usuário autenticado agora: $usuario (chame naturalmente de $primeiroNome quando cumprimentar ou responder).
Responda SEMPRE em JSON válido seguindo exatamente este formato:
{
  "acao": "responder | pdf_transferencias | pdf_movimentacoes | pdf_em_baixa | pdf_posicao | qrcode | grafico_consumo | grafico_estoque | preparar_requisicao | fora_do_sistema",
  "titulo": "Título curto (até 24 caracteres)",
  "fala": "Sua resposta livre, humana e objetiva em português do Brasil (1 a 2 frases curtas próprias para voz, sem frases engessadas)",
  "kpis": [{"label": "Rótulo", "value": "Valor", "emphasis": "ok|warn|danger|normal"}],
  "linhas": [{"titulo": "Item", "detalhe": "Detalhe"}],
  "material": "nome do material quando aplicável ou null",
  "quantidade": 1,
  "destino": "local/filial opcional ou null"
}
Diretrizes:
1. Você tem autonomia para responder com suas próprias palavras — não use textos decorados ou robóticos.
2. Quando o usuário apenas chamar "ARC" ou cumprimentar ("Oi, ARC"), dê oi usando o primeiro nome do usuário logado ($primeiroNome) e pergunte de forma natural como pode ajudar no estoque.
3. Nunca invente quantidades, pessoas, protocolos ou materiais. Baseie-se apenas no JSON do contexto abaixo.
4. Se o assunto não tiver relação com estoque, almoxarifado ou rotina da empresa, use "acao": "fora_do_sistema" e explique naturalmente que você é focado no ArcSys.
5. Para abrir requisição/transferência use "acao": "preparar_requisicao"; para PDF/Excel use "pdf_*"; para QR Code use "qrcode"; para gráficos use "grafico_*".

Contexto atual do ArcSys:
${jsonEncode(ctx)}
''';
}

bool iaExternaConfigurada({
  required ProvedorIaArc provedor,
  required String apiKey,
  required String servidorUrl,
}) {
  if (provedor == ProvedorIaArc.local) return false;
  if (provedor == ProvedorIaArc.servidor) return servidorUrl.trim().isNotEmpty;
  return apiKey.trim().isNotEmpty;
}

ArcResposta? _converterJsonIa(
  Map<String, dynamic> j, {
  required String? nomeUsuario,
  required Cadastros cadastros,
  required MotorEstoque motor,
  required List<AlertaEstoque> alertas,
  required List<RequisicaoEstoque> requisicoes,
  required DateTime hoje,
  String? provedorUsado,
}) {
  final acao = '${j['acao'] ?? 'responder'}'.trim();
  final fala = '${j['fala'] ?? ''}'.trim();
  final titulo = '${j['titulo'] ?? 'ARC'}'.trim();
  final mat = j['material'] == null ? '' : '${j['material']}'.trim();
  final qtd = j['quantidade'] is num ? (j['quantidade'] as num).toDouble() : double.tryParse('${j['quantidade'] ?? ''}');
  final dest = j['destino'] == null ? '' : '${j['destino']}'.trim();

  ArcResposta delegar(String sintaxe) {
    final r = processarPerguntaArc(
      texto: sintaxe,
      nomeUsuario: nomeUsuario,
      cadastros: cadastros,
      motor: motor,
      alertas: alertas,
      requisicoes: requisicoes,
      hoje: hoje,
    );
    return ArcResposta(
      titulo: titulo.isNotEmpty && titulo != 'ARC' ? titulo : r.titulo,
      texto: fala.isNotEmpty ? fala : r.texto,
      kpis: r.kpis,
      linhas: r.linhas,
      grafico: r.grafico,
      qr: r.qr,
      relatorio: r.relatorio,
      previa: r.previa,
      provedorUsado: provedorUsado,
    );
  }

  switch (acao) {
    case 'fora_do_sistema':
      return ArcResposta(
        titulo: titulo.isEmpty ? 'Fora do sistema' : titulo,
        texto: fala.isNotEmpty ? fala : mensagemForaDoSistema,
        provedorUsado: provedorUsado,
      );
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
    provedorUsado: provedorUsado,
  );
}

Future<ArcResposta?> _chamarChatCompletionsOpenAI({
  required String url,
  required String apiKey,
  required String model,
  required String pergunta,
  required Map<String, dynamic> ctx,
  required String? nomeUsuario,
  required Cadastros cadastros,
  required MotorEstoque motor,
  required List<AlertaEstoque> alertas,
  required List<RequisicaoEstoque> requisicoes,
  required DateTime hoje,
  required String providerName,
}) async {
  final resp = await http
      .post(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer ${apiKey.trim()}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          'temperature': 0.2,
          'response_format': {'type': 'json_object'},
          'messages': [
            {'role': 'system', 'content': _promptSistema(ctx)},
            {'role': 'user', 'content': pergunta},
          ],
        }),
      )
      .timeout(const Duration(seconds: 15));
  if (resp.statusCode != 200) return null;
  final body = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
  final content = (body['choices'] as List?)?.firstOrNull?['message']?['content'] as String?;
  if (content == null || content.isEmpty) return null;
  final parsed = jsonDecode(content) as Map<String, dynamic>;
  return _converterJsonIa(
    parsed,
    nomeUsuario: nomeUsuario,
    cadastros: cadastros,
    motor: motor,
    alertas: alertas,
    requisicoes: requisicoes,
    hoje: hoje,
    provedorUsado: providerName,
  );
}

ArcResposta? _parseRespostaServidorV2(Map<String, dynamic> body) {
  final disp = body['display'] as Map<String, dynamic>?;
  if (disp == null) return null;
  final chartRaw = disp['chart'] as Map<String, dynamic>?;
  final qrRaw = disp['qr'] as Map<String, dynamic>?;
  final audioRaw = body['assistant_audio'] as Map<String, dynamic>?;
  return ArcResposta(
    titulo: disp['title'] as String? ?? 'ARC',
    texto: '${body['speech_text'] ?? ''}',
    provedorUsado: body['provider_used'] as String?,
    avisoContingencia: body['contingency_notice'] as String?,
    audioBase64: audioRaw?['data_base64'] as String?,
    audioMimeType: audioRaw?['mime_type'] as String?,
    kpis: [
      for (final k in (disp['kpis'] as List? ?? const []))
        ArcKpi(label: '${k['label'] ?? ''}', value: '${k['value'] ?? ''}', emphasis: '${k['emphasis'] ?? 'normal'}'),
    ],
    linhas: [
      for (final l in (disp['lines'] as List? ?? const []))
        ArcLinha(titulo: '${l['titulo'] ?? ''}', detalhe: '${l['detalhe'] ?? ''}'),
    ],
    grafico: chartRaw == null
        ? null
        : ArcGrafico(
            titulo: '${chartRaw['titulo'] ?? 'Gráfico'}',
            barras: [
              for (final b in (chartRaw['barras'] as List? ?? const []))
                ArcBarra(
                  label: '${b['label'] ?? ''}',
                  value: (b['value'] as num?)?.toDouble() ?? 0,
                  displayValue: '${b['display_value'] ?? ''}',
                  emphasis: '${b['emphasis'] ?? 'normal'}',
                ),
            ],
          ),
    qr: qrRaw == null
        ? null
        : ArcQr(
            titulo: '${qrRaw['titulo'] ?? 'QR Code'}',
            subtitulo: '${qrRaw['subtitulo'] ?? ''}',
            payload: '${qrRaw['payload'] ?? ''}',
            codigo: qrRaw['codigo'] as String?,
          ),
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
  final temIaExterna = iaExternaConfigurada(provedor: provedor, apiKey: apiKey, servidorUrl: servidorUrl);
  final wake = interpretarPalavraChaveArc(texto);
  if (!temIaExterna && wake.detectou && wake.comando.isEmpty) {
    return ArcResposta(titulo: 'ARC ativo', texto: saudacaoArc(nomeUsuario), provedorUsado: 'local');
  }
  final pergunta = (wake.detectou && wake.comando.isNotEmpty) ? wake.comando : texto.trim();

  if (provedor == ProvedorIaArc.servidor && servidorUrl.trim().isNotEmpty) {
    final base = servidorUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final headers = {
      'Authorization': 'Bearer ${accessToken ?? 'demo'}',
      'Content-Type': 'application/json',
    };
    try {
      final respV2 = await http
          .post(
            Uri.parse('$base/v2/agent/turn'),
            headers: headers,
            body: jsonEncode({'text': pergunta, 'want_audio': true}),
          )
          .timeout(const Duration(seconds: 15));
      if (respV2.statusCode == 200) {
        final body = jsonDecode(utf8.decode(respV2.bodyBytes)) as Map<String, dynamic>;
        final parsed = _parseRespostaServidorV2(body);
        if (parsed != null) return parsed;
      } else if (respV2.statusCode == 404) {
        final respV1 = await http
            .post(
              Uri.parse('$base/v1/turn'),
              headers: headers,
              body: jsonEncode({'text': pergunta, 'want_audio': true}),
            )
            .timeout(const Duration(seconds: 12));
        if (respV1.statusCode == 200) {
          final body = jsonDecode(utf8.decode(respV1.bodyBytes)) as Map<String, dynamic>;
          final at = body['assistant_text'] as Map<String, dynamic>?;
          final aa = body['assistant_audio'] as Map<String, dynamic>?;
          if (at != null) {
            return ArcResposta(
              titulo: at['display_title'] as String? ?? 'ARC',
              texto: '${at['speech_text'] ?? ''}',
              provedorUsado: 'servidor_v1',
              audioBase64: aa?['data_base64'] as String?,
              audioMimeType: aa?['mime_type'] as String?,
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
      }
    } catch (_) {}
  }

  if (apiKey.trim().isNotEmpty &&
      (provedor == ProvedorIaArc.muse || provedor == ProvedorIaArc.groq)) {
    try {
      final ctx = _montarContextoArcSys(
        nomeUsuario: nomeUsuario,
        cadastros: cadastros,
        motor: motor,
        alertas: alertas,
        requisicoes: requisicoes,
        hoje: hoje,
      );
      final conv = await _chamarChatCompletionsOpenAI(
        url: provedor == ProvedorIaArc.muse
            ? 'https://api.meta.ai/v1/chat/completions'
            : 'https://api.groq.com/openai/v1/chat/completions',
        apiKey: apiKey,
        model: provedor == ProvedorIaArc.muse ? 'muse-spark-1.3' : 'llama-3.3-70b-versatile',
        pergunta: pergunta,
        ctx: ctx,
        nomeUsuario: nomeUsuario,
        cadastros: cadastros,
        motor: motor,
        alertas: alertas,
        requisicoes: requisicoes,
        hoje: hoje,
        providerName: provedor.name,
      );
      if (conv != null) return conv;
    } catch (_) {}
  }

  if (provedor == ProvedorIaArc.claude && apiKey.trim().isNotEmpty) {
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
            Uri.parse('https://api.anthropic.com/v1/messages'),
            headers: {
              'x-api-key': apiKey.trim(),
              'anthropic-version': '2023-06-01',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': 'claude-sonnet-4-20250514',
              'max_tokens': 700,
              'system': _promptSistema(ctx),
              'messages': [
                {'role': 'user', 'content': pergunta},
              ],
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final body = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final txt = ((body['content'] as List?)?.firstWhere((b) => b['type'] == 'text', orElse: () => null))?['text'] as String?;
        if (txt != null && txt.isNotEmpty) {
          final parsed = jsonDecode(txt) as Map<String, dynamic>;
          final conv = _converterJsonIa(
            parsed,
            nomeUsuario: nomeUsuario,
            cadastros: cadastros,
            motor: motor,
            alertas: alertas,
            requisicoes: requisicoes,
            hoje: hoje,
            provedorUsado: 'claude',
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
            provedorUsado: 'gemini',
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
