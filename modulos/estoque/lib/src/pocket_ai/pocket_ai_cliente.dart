import 'dart:async';
import 'dart:convert';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:nucleo/nucleo.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../dados/banco.dart';
import '../dados/providers.dart';
import '../widgets/assistente_estoque.dart' show responder;
import 'pocket_ai_audio.dart';
import 'pocket_ai_protocolo.dart';
import 'voz_nativa.dart';

const _defaultPocketAiUrl = String.fromEnvironment('POCKET_AI_URL', defaultValue: '');

/// URL configuravel em tempo real do servidor Pocket AI Core (ex.: https://...lhr.life ou http://192.168.2.193:8000).
final pocketAiUrlProvider = NotifierProvider<PocketAiUrlNotifier, String>(PocketAiUrlNotifier.new);

class PocketAiUrlNotifier extends Notifier<String> {
  @override
  String build() => _defaultPocketAiUrl;

  void definir(String url) => state = url.trim().replaceAll(RegExp(r'/+$'), '');
}

class PocketAiEstado {
  const PocketAiEstado({
    this.estado = EstadoPocketAi.ocioso,
    this.conectado = false,
    this.mudo = false,
    this.statusTexto = '',
    this.transcricaoParcial = '',
    this.erro,
    this.sessionId,
    this.mensagens = const [],
    this.previewAtual,
    this.resultadoAtual,
    this.relatorioAtual,
  });

  final EstadoPocketAi estado;
  final bool conectado;
  final bool mudo;
  final String statusTexto;
  final String transcricaoParcial;
  final String? erro;
  final String? sessionId;
  final List<MensagemPocketAi> mensagens;
  final PreviewOperacaoPocketAi? previewAtual;
  final ResultadoOperacaoPocketAi? resultadoAtual;
  final RelatorioPocketAi? relatorioAtual;

  PocketAiEstado copyWith({
    EstadoPocketAi? estado,
    bool? conectado,
    bool? mudo,
    String? statusTexto,
    String? transcricaoParcial,
    String? erro,
    bool limparErro = false,
    String? sessionId,
    List<MensagemPocketAi>? mensagens,
    PreviewOperacaoPocketAi? previewAtual,
    bool limparPreview = false,
    ResultadoOperacaoPocketAi? resultadoAtual,
    bool limparResultado = false,
    RelatorioPocketAi? relatorioAtual,
  }) => PocketAiEstado(
    estado: estado ?? this.estado,
    conectado: conectado ?? this.conectado,
    mudo: mudo ?? this.mudo,
    statusTexto: statusTexto ?? this.statusTexto,
    transcricaoParcial: transcricaoParcial ?? this.transcricaoParcial,
    erro: limparErro ? null : (erro ?? this.erro),
    sessionId: sessionId ?? this.sessionId,
    mensagens: mensagens ?? this.mensagens,
    previewAtual: limparPreview ? null : (previewAtual ?? this.previewAtual),
    resultadoAtual: limparResultado ? null : (resultadoAtual ?? this.resultadoAtual),
    relatorioAtual: relatorioAtual ?? this.relatorioAtual,
  );
}

final pocketAiControladorProvider = NotifierProvider<PocketAiControlador, PocketAiEstado>(PocketAiControlador.new);

/// Controlador do chat e voz no aplicativo Flutter.
class PocketAiControlador extends Notifier<PocketAiEstado> {
  final PocketAiAudio _audio = PocketAiAudio();
  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  int _seq = 0;
  bool _escutandoNativo = false;
  bool _recebeuAudioServidorNoTurno = false;

  @override
  PocketAiEstado build() {
    ref.onDispose(() {
      _wsSub?.cancel();
      _ws?.sink.close();
      pararVozNativa();
      pararFalaNativa();
      _audio.dispose();
    });
    return const PocketAiEstado();
  }

  String _obterToken() {
    if (!ref.read(bancoAtivoProvider)) return 'demo';
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken ?? 'demo';
    } catch (_) {
      return 'demo';
    }
  }

  Uri? _wsUri(String baseUrl) {
    final clean = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty) return null;
    final u = Uri.tryParse(clean);
    if (u == null || !u.hasScheme) return null;
    final wsScheme = u.scheme == 'https' ? 'wss' : 'ws';
    return u.replace(scheme: wsScheme, path: '${u.path}/v1/ws');
  }

  Future<({bool ok, String mensagem})> testarConexao(String baseUrl) async {
    final clean = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty) return (ok: false, mensagem: 'Informe o endereço do servidor.');
    try {
      final resp = await http.get(Uri.parse('$clean/health')).timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        ref.read(pocketAiUrlProvider.notifier).definir(clean);
        await conectar();
        return (ok: true, mensagem: 'Conectado (${data['ai_provider']} · v${data['protocol_version']}).');
      }
      return (ok: false, mensagem: 'Servidor respondeu HTTP ${resp.statusCode}.');
    } catch (e) {
      return (ok: false, mensagem: 'Não alcançou $clean: $e');
    }
  }

  Future<bool> conectar() async {
    final baseUrl = ref.read(pocketAiUrlProvider);
    final uri = _wsUri(baseUrl);
    if (uri == null) return false;
    try {
      await _wsSub?.cancel();
      await _ws?.sink.close();
      _ws = WebSocketChannel.connect(uri);
      _wsSub = _ws!.stream.listen(
        _onEvent,
        onError: (Object _) {
          state = state.copyWith(conectado: false, estado: EstadoPocketAi.ocioso);
        },
        onDone: () {
          state = state.copyWith(conectado: false);
        },
      );
      _enviarWs({
        'type': 'session.start',
        'token': _obterToken(),
        'client_kind': 'flutter',
        'want_audio': !state.mudo,
        'session_id': ?state.sessionId,
      });
      return true;
    } catch (_) {
      state = state.copyWith(conectado: false, estado: EstadoPocketAi.ocioso);
      return false;
    }
  }

  void alternarMudo() {
    final novo = !state.mudo;
    _audio.mudo = novo;
    if (novo) {
      _audio.pararReproducao();
      pararFalaNativa();
    }
    state = state.copyWith(mudo: novo);
  }

  Future<void> enviarTexto(String texto) async {
    final clean = texto.trim();
    if (clean.isEmpty) return;
    _recebeuAudioServidorNoTurno = false;

    state = state.copyWith(
      estado: EstadoPocketAi.processando,
      statusTexto: 'Consultando estoque...',
      limparErro: true,
      mensagens: [...state.mensagens, MensagemPocketAi(minha: true, texto: clean)],
    );

    final baseUrl = ref.read(pocketAiUrlProvider);
    if (baseUrl.isEmpty) {
      _responderLocal(clean);
      return;
    }

    if (!state.conectado) {
      await conectar();
    }
    if (state.conectado) {
      _enviarWs({'type': 'text.input', 'text': clean, 'want_audio': !state.mudo});
      return;
    }
    await _enviarViaRest(baseUrl, text: clean, textoFallbackLocal: clean);
  }

  void _responderLocal(String pergunta) {
    final verValores = podeFazer(ref.read(usuarioProvider), PermissaoSistema.verValores, ref.read(permissoesSistemaProvider));
    final r = responder(
      pergunta,
      cadastros: ref.read(cadastrosProvider),
      motor: ref.read(motorProvider),
      alertas: ref.read(alertasProvider),
      hoje: ref.read(hojeProvider),
      verValores: verValores,
    );
    final msg = MensagemPocketAi(
      minha: false,
      texto: r.texto,
      titulo: 'ESTOQUE AGORA',
      linhas: [for (final l in r.linhas) LinhaPocketAi(titulo: l.titulo, detalhe: l.detalhe)],
      caminho: r.caminho,
      rotuloCaminho: r.rotuloCaminho,
    );
    state = state.copyWith(
      estado: EstadoPocketAi.ocioso,
      mensagens: [...state.mensagens, msg],
    );
    if (!state.mudo) falarVozNativa(r.texto);
  }

  Future<bool> iniciarVoz() async {
    pararFalaNativa();
    await _audio.pararReproducao();

    // Na web (celular no navegador), Web Speech API PT-BR e 100% gratis e dispensa upload de audio
    if (vozNativaDisponivel) {
      _escutandoNativo = true;
      state = state.copyWith(
        estado: EstadoPocketAi.escutando,
        statusTexto: 'Pode falar em português...',
        transcricaoParcial: '',
        limparErro: true,
      );
      final ok = escutarVozNativa(
        aoParcial: (parcial) {
          state = state.copyWith(transcricaoParcial: parcial);
        },
        aoTranscrever: (texto) {
          _escutandoNativo = false;
          state = state.copyWith(transcricaoParcial: '');
          unawaited(enviarTexto(texto));
        },
        aoErro: (msg) {
          _escutandoNativo = false;
          state = state.copyWith(estado: EstadoPocketAi.erro, transcricaoParcial: '', erro: msg);
        },
        aoTerminar: () {
          _escutandoNativo = false;
          if (state.estado == EstadoPocketAi.escutando) {
            state = state.copyWith(estado: EstadoPocketAi.ocioso, transcricaoParcial: '', statusTexto: '');
          }
        },
      );
      if (!ok) _escutandoNativo = false;
      return ok;
    }

    final baseUrl = ref.read(pocketAiUrlProvider);
    if (baseUrl.isEmpty) {
      state = state.copyWith(estado: EstadoPocketAi.erro, erro: 'Microfone nativo indisponível; digite ou configure o servidor Pocket AI.');
      return false;
    }
    if (!state.conectado) await conectar();
    _seq = 0;
    final ok = await _audio.iniciarGravacao(
      onChunk: (chunk) {
        if (state.conectado) {
          _seq++;
          _enviarWs({
            'type': 'audio.chunk',
            'data_base64': base64Encode(chunk),
            'mime_type': 'audio/pcm;rate=16000',
            'seq': _seq,
          });
        }
      },
    );
    if (!ok) {
      state = state.copyWith(estado: EstadoPocketAi.erro, erro: 'Microfone indisponível ou sem permissão.');
      return false;
    }
    state = state.copyWith(estado: EstadoPocketAi.escutando, statusTexto: 'Escutando você...', limparErro: true);
    return true;
  }

  Future<void> pararVoz() async {
    if (_escutandoNativo) {
      _escutandoNativo = false;
      pararVozNativa();
      if (state.estado == EstadoPocketAi.escutando) {
        state = state.copyWith(estado: EstadoPocketAi.ocioso, transcricaoParcial: '', statusTexto: '');
      }
      return;
    }
    final bytes = await _audio.pararGravacao();
    if (bytes.isEmpty) {
      state = state.copyWith(estado: EstadoPocketAi.ocioso, statusTexto: '');
      return;
    }
    state = state.copyWith(estado: EstadoPocketAi.processando, statusTexto: 'Transcrevendo...');
    if (state.conectado) {
      _enviarWs({'type': 'audio.end', 'mime_type': 'audio/pcm;rate=16000', 'want_audio': !state.mudo});
    } else {
      await _enviarViaRest(ref.read(pocketAiUrlProvider), audioBytes: bytes);
    }
  }

  Future<void> confirmarOperacao(String operationId) async {
    state = state.copyWith(estado: EstadoPocketAi.processando, statusTexto: 'Gravando no ArcSys...');
    if (state.conectado) {
      _enviarWs({'type': 'operation.confirm', 'operation_id': operationId});
      return;
    }
    final baseUrl = ref.read(pocketAiUrlProvider);
    try {
      final resp = await http
          .post(
            Uri.parse('$baseUrl/v1/operations/$operationId/confirm'),
            headers: {'Authorization': 'Bearer ${_obterToken()}', 'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        _processarMapa(jsonDecode(resp.body) as Map<String, dynamic>);
      }
    } catch (e) {
      state = state.copyWith(estado: EstadoPocketAi.erro, erro: 'Erro ao confirmar: $e');
    }
  }

  Future<void> cancelarOperacao(String operationId) async {
    if (state.conectado) {
      _enviarWs({'type': 'operation.cancel', 'operation_id': operationId});
      return;
    }
    final baseUrl = ref.read(pocketAiUrlProvider);
    try {
      final resp = await http
          .post(
            Uri.parse('$baseUrl/v1/operations/$operationId/cancel'),
            headers: {'Authorization': 'Bearer ${_obterToken()}', 'Content-Type': 'application/json'},
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        _processarMapa(jsonDecode(resp.body) as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  void limparErro() => state = state.copyWith(estado: EstadoPocketAi.ocioso, limparErro: true);

  void _enviarWs(Map<String, dynamic> payload) {
    try {
      _ws?.sink.add(jsonEncode(payload));
    } catch (e) {
      if (kDebugMode) debugPrint('PocketAI WS send error: $e');
    }
  }

  Future<void> _enviarViaRest(String baseUrl, {String? text, Uint8List? audioBytes, String? textoFallbackLocal}) async {
    try {
      final resp = await http
          .post(
            Uri.parse('$baseUrl/v1/turn'),
            headers: {'Authorization': 'Bearer ${_obterToken()}', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': ?text,
              if (audioBytes != null) ...{'audio_base64': base64Encode(audioBytes), 'audio_mime_type': 'audio/pcm;rate=16000'},
              'session_id': ?state.sessionId,
              'want_audio': !state.mudo,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) {
        if (textoFallbackLocal != null) {
          _responderLocal(textoFallbackLocal);
          return;
        }
        state = state.copyWith(estado: EstadoPocketAi.erro, erro: 'Erro ${resp.statusCode}: ${resp.body}');
        return;
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      if (body['transcript'] != null) {
        _adicionarTranscricao('${body['transcript']}');
      }
      if (body['assistant_audio'] is Map) {
        _processarMapa(Map<String, dynamic>.from(body['assistant_audio'] as Map));
      }
      if (body['assistant_text'] is Map) {
        _processarMapa(Map<String, dynamic>.from(body['assistant_text'] as Map));
      }
      if (body['operation_preview'] is Map) {
        _processarMapa(Map<String, dynamic>.from(body['operation_preview'] as Map));
      }
      if (body['operation_result'] is Map) {
        _processarMapa(Map<String, dynamic>.from(body['operation_result'] as Map));
      }
      if (body['report_ready'] is Map) {
        _processarMapa(Map<String, dynamic>.from(body['report_ready'] as Map));
      }
      state = state.copyWith(estado: EstadoPocketAi.ocioso, sessionId: body['session_id'] as String?);
    } catch (e) {
      if (textoFallbackLocal != null) {
        _responderLocal(textoFallbackLocal);
        return;
      }
      state = state.copyWith(estado: EstadoPocketAi.erro, erro: 'Falha REST: $e');
    }
  }

  void _onEvent(dynamic raw) {
    try {
      final j = jsonDecode('$raw') as Map<String, dynamic>;
      _processarMapa(j);
    } catch (_) {}
  }

  void _adicionarTranscricao(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    state = state.copyWith(mensagens: [...state.mensagens, MensagemPocketAi(minha: true, texto: clean)]);
  }

  void _processarMapa(Map<String, dynamic> j) {
    final tipo = j['type'] as String?;
    switch (tipo) {
      case 'session.ready':
        state = state.copyWith(
          conectado: true,
          sessionId: j['session_id'] as String?,
          estado: EstadoPocketAi.ocioso,
          statusTexto: 'Pronto (${j['user_name'] ?? ''})',
          limparErro: true,
        );
      case 'status':
        final st = j['state'] as String?;
        final mapped = switch (st) {
          'listening' => EstadoPocketAi.escutando,
          'processing' => EstadoPocketAi.processando,
          'responding' => EstadoPocketAi.respondendo,
          'error' => EstadoPocketAi.erro,
          _ => EstadoPocketAi.ocioso,
        };
        if (mapped == EstadoPocketAi.ocioso && !_recebeuAudioServidorNoTurno && !state.mudo) {
          final ultima = state.mensagens.lastWhere((m) => !m.minha, orElse: () => const MensagemPocketAi(minha: false, texto: ''));
          if (ultima.texto.isNotEmpty) falarVozNativa(ultima.texto);
        }
        state = state.copyWith(estado: mapped, statusTexto: '${j['message'] ?? ''}');
      case 'transcript':
        _adicionarTranscricao('${j['text'] ?? ''}');
      case 'assistant.text':
        final msg = MensagemPocketAi(
          minha: false,
          texto: '${j['speech_text'] ?? ''}',
          titulo: j['display_title'] as String?,
          linhas: [for (final d in (j['display_lines'] as List? ?? const [])) LinhaPocketAi.fromJson(Map<String, dynamic>.from(d as Map))],
          kpis: [for (final k in (j['kpis'] as List? ?? const [])) KpiPocketAi.fromJson(Map<String, dynamic>.from(k as Map))],
          grafico: j['chart'] is Map ? GraficoPocketAi.fromJson(Map<String, dynamic>.from(j['chart'] as Map)) : null,
          qr: j['qr'] is Map ? QrPocketAi.fromJson(Map<String, dynamic>.from(j['qr'] as Map)) : null,
          caminho: j['route'] as String?,
          rotuloCaminho: j['route_label'] as String?,
        );
        state = state.copyWith(
          estado: EstadoPocketAi.respondendo,
          mensagens: [...state.mensagens, msg],
        );
      case 'assistant.audio':
        final b64 = '${j['data_base64'] ?? ''}';
        final mime = '${j['mime_type'] ?? 'audio/mpeg'}';
        if (b64.isNotEmpty) {
          _recebeuAudioServidorNoTurno = true;
          _audio.reproduzirBase64(b64, mime);
        }
      case 'operation.preview':
        final prev = PreviewOperacaoPocketAi.fromJson(j);
        final msgs = [...state.mensagens];
        if (msgs.isNotEmpty && !msgs.last.minha) {
          msgs[msgs.length - 1] = msgs.last.copyWith(preview: prev);
        } else {
          msgs.add(MensagemPocketAi(minha: false, texto: prev.resumo, preview: prev));
        }
        state = state.copyWith(previewAtual: prev, mensagens: msgs, estado: EstadoPocketAi.respondendo);
      case 'operation.result':
        final res = ResultadoOperacaoPocketAi.fromJson(j);
        final qrOp = res.qrPayload != null && res.qrPayload!.isNotEmpty
            ? QrPocketAi(
                titulo: 'QR ${res.protocolo ?? 'ArcSys'}',
                subtitulo: res.mensagem,
                payload: res.qrPayload!,
                codigo: res.protocolo,
              )
            : null;
        final msgs = [...state.mensagens, MensagemPocketAi(minha: false, texto: res.mensagem, resultado: res, qr: qrOp)];
        if (!state.mudo) falarVozNativa(res.mensagem);
        state = state.copyWith(
          resultadoAtual: res,
          limparPreview: true,
          mensagens: msgs,
          estado: EstadoPocketAi.ocioso,
        );
      case 'report.ready':
        final rep = RelatorioPocketAi.fromJson(j);
        final msgs = [...state.mensagens];
        if (msgs.isNotEmpty && !msgs.last.minha) {
          msgs[msgs.length - 1] = msgs.last.copyWith(relatorio: rep);
        } else {
          msgs.add(MensagemPocketAi(minha: false, texto: rep.resumo, relatorio: rep));
        }
        state = state.copyWith(relatorioAtual: rep, mensagens: msgs);
      case 'error':
        state = state.copyWith(estado: EstadoPocketAi.erro, erro: '${j['message'] ?? 'Erro no Pocket AI.'}');
    }
  }
}
