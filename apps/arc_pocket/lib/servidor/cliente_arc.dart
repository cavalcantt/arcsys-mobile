// Conversa com o ARC Core (/v2/agent/turn). O app não fala com nenhuma IA
// direto e não guarda chave nenhuma: manda o texto ou o áudio com o login da
// pessoa e recebe a fala, a tela e o áudio da resposta.
import 'dart:convert';

import 'package:http/http.dart' as http;

const servidorPadrao = String.fromEnvironment('ARC_SERVIDOR', defaultValue: 'http://localhost:8000');

class Indicador {
  const Indicador(this.rotulo, this.valor, this.enfase);
  final String rotulo;
  final String valor;
  final String enfase; // normal, ok, warn, danger
}

class Linha {
  const Linha(this.titulo, this.detalhe);
  final String titulo;
  final String detalhe;
}

class Barra {
  const Barra(this.rotulo, this.valor, this.texto);
  final String rotulo;
  final double valor;
  final String texto;
}

class RespostaArc {
  const RespostaArc({
    required this.fala,
    required this.titulo,
    this.transcricao,
    this.indicadores = const [],
    this.linhas = const [],
    this.tituloGrafico,
    this.barras = const [],
    this.aviso,
    this.provedor = '',
    this.audioMime,
    this.audioBase64,
    this.sessao,
    this.ignorado = false,
    this.acordou = false,
  });

  final String fala;
  final String titulo;
  final String? transcricao;
  final List<Indicador> indicadores;
  final List<Linha> linhas;
  final String? tituloGrafico;
  final List<Barra> barras;
  final String? aviso;
  final String provedor;
  final String? audioMime;
  final String? audioBase64;
  final String? sessao;

  /// A fala não começava com "ARC": nada a fazer.
  final bool ignorado;

  /// Só chamaram o ARC: ele cumprimentou e espera a pergunta.
  final bool acordou;

  bool get temDetalhes => indicadores.isNotEmpty || linhas.isNotEmpty || barras.isNotEmpty;

  factory RespostaArc.doJson(Map<String, dynamic> j) {
    final d = (j['display'] as Map?)?.cast<String, dynamic>() ?? const {};
    final grafico = (d['chart'] as Map?)?.cast<String, dynamic>();
    final audio = (j['assistant_audio'] as Map?)?.cast<String, dynamic>();
    return RespostaArc(
      fala: '${j['speech_text'] ?? ''}',
      titulo: '${d['title'] ?? 'ARC'}',
      transcricao: j['transcript'] as String?,
      indicadores: [
        for (final k in (d['kpis'] as List? ?? const [])) Indicador('${k['label']}', '${k['value']}', '${k['emphasis'] ?? 'normal'}'),
      ],
      linhas: [for (final l in (d['lines'] as List? ?? const [])) Linha('${l['titulo']}', '${l['detalhe']}')],
      tituloGrafico: grafico?['titulo'] as String?,
      barras: [
        for (final b in (grafico?['barras'] as List? ?? const []))
          Barra('${b['label']}', (b['value'] as num?)?.toDouble() ?? 0, '${b['display_value'] ?? b['value']}'),
      ],
      aviso: j['contingency_notice'] as String?,
      provedor: '${j['provider_used'] ?? ''}',
      audioMime: audio?['mime_type'] as String?,
      audioBase64: audio?['data_base64'] as String?,
      sessao: j['session_id'] as String?,
      ignorado: j['ignorado'] == true,
      acordou: j['acordou'] == true,
    );
  }
}

/// Erro que a tela mostra como está.
class ErroArc implements Exception {
  const ErroArc(this.mensagem, {this.precisaEntrar = false});
  final String mensagem;
  final bool precisaEntrar;
  @override
  String toString() => mensagem;
}

class ClienteArc {
  ClienteArc({required this.servidor, required this.token, http.Client? cliente}) : _http = cliente ?? http.Client();

  final String servidor;
  final String? Function() token;
  final http.Client _http;
  String? _sessao;

  void novaConversa() => _sessao = null;

  /// Pergunta por texto ou por áudio (base64). [comVoz]: o servidor devolve a fala gravada.
  Future<RespostaArc> perguntar({String? texto, ({String mime, String base64})? audio, bool comVoz = true, bool exigirPalavraChave = false}) async {
    final jwt = token();
    if (jwt == null) throw const ErroArc('Entre com seu login para usar o ARC.', precisaEntrar: true);
    final base = servidor.trim().replaceAll(RegExp(r'/+$'), '');
    final corpo = <String, Object?>{
      'session_id': _sessao,
      'want_audio': comVoz,
      'exigir_palavra_chave': exigirPalavraChave,
      'text': ?texto,
      if (audio != null) ...{'audio_base64': audio.base64, 'audio_mime_type': audio.mime},
    };
    final http.Response r;
    try {
      r = await _http
          .post(Uri.parse('$base/v2/agent/turn'), headers: {'Authorization': 'Bearer $jwt', 'Content-Type': 'application/json'}, body: jsonEncode(corpo))
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      throw ErroArc('Não consegui falar com o servidor do ARC ($base). Confira a internet ou o endereço nos ajustes.');
    }
    final dados = _json(r);
    switch (r.statusCode) {
      case 200:
        final resp = RespostaArc.doJson(dados);
        _sessao = resp.sessao ?? _sessao;
        return resp;
      case 401:
        throw ErroArc(_detalhe(dados) ?? 'Sua sessão expirou. Entre de novo.', precisaEntrar: true);
      case 403:
        throw ErroArc(_detalhe(dados) ?? 'Seu perfil não tem acesso a isso.');
      case 503:
        throw const ErroArc('A inteligência do ARC está indisponível agora. Tente de novo em instantes.');
      default:
        throw ErroArc(_detalhe(dados) ?? 'O servidor do ARC respondeu com erro ${r.statusCode}.');
    }
  }

  /// Números do painel (estoque) para as telas de dados do visor.
  Future<Map<String, dynamic>> painel({String periodo = 'hoje'}) async {
    final jwt = token();
    if (jwt == null) throw const ErroArc('Entre para ver os números.', precisaEntrar: true);
    final base = servidor.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final r = await _http.get(Uri.parse('$base/v2/dashboard?periodo=$periodo'), headers: {'Authorization': 'Bearer $jwt'}).timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return _json(r);
      throw ErroArc(_detalhe(_json(r)) ?? 'Erro ${r.statusCode} ao buscar os números.');
    } on ErroArc {
      rethrow;
    } catch (_) {
      throw const ErroArc('Sem conexão com o servidor do ARC.');
    }
  }

  static Map<String, dynamic> _json(http.Response r) {
    try {
      final v = jsonDecode(utf8.decode(r.bodyBytes));
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  static String? _detalhe(Map<String, dynamic> j) {
    final d = j['detail'];
    if (d is String) return d;
    if (d is Map && d['message'] is String) return d['message'] as String;
    return null;
  }
}
