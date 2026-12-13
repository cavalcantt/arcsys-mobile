import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui';

@JS('window')
external JSObject get _window;

@JS('SpeechSynthesisUtterance')
extension type _SpeechSynthesisUtterance._(JSObject _) implements JSObject {
  external factory _SpeechSynthesisUtterance(String text);
  external set lang(String value);
  external set rate(double value);
}

@JS('Audio')
extension type _HtmlAudioElement._(JSObject _) implements JSObject {
  external factory _HtmlAudioElement(String src);
  external JSAny? play();
  external void pause();
}

JSFunction? _recognitionCtor() {
  final sr = _window['SpeechRecognition'];
  if (sr != null && sr.isA<JSFunction>()) return sr as JSFunction;
  final wsr = _window['webkitSpeechRecognition'];
  if (wsr != null && wsr.isA<JSFunction>()) return wsr as JSFunction;
  return null;
}

JSObject? _activeRec;
JSObject? _wakeRec;
bool _wakeAtivo = false;
Timer? _wakeRestartTimer;
_HtmlAudioElement? _activeAudio;
Timer? _activeAudioTimer;

bool get vozArcDisponivel => _recognitionCtor() != null;

({String texto, bool finalizada}) _extrairResultado(JSObject ev, {int startIndex = 0}) {
  final results = ev['results'] as JSObject?;
  if (results == null) return (texto: '', finalizada: false);
  final len = (results['length'] as JSNumber?)?.toDartInt ?? 0;
  final buf = StringBuffer();
  var finalizada = false;
  for (var i = startIndex; i < len; i++) {
    final res = results['$i'] as JSObject?;
    if (res == null) continue;
    final alt = res['0'] as JSObject?;
    final chunk = (alt?['transcript'] as JSString?)?.toDart.trim() ?? '';
    if (chunk.isNotEmpty) {
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(chunk);
    }
    if ((res['isFinal'] as JSBoolean?)?.toDart ?? false) {
      finalizada = true;
    }
  }
  return (texto: buf.toString().trim(), finalizada: finalizada);
}

bool escutarComandoArc({
  required void Function(String texto) aoTranscrever,
  void Function(String parcial)? aoParcial,
  required void Function(String erro) aoErro,
  required VoidCallback aoTerminar,
}) {
  final ctor = _recognitionCtor();
  if (ctor == null) return false;
  try {
    pararComandoArc();
    final rec = ctor.callAsConstructor<JSObject>();
    rec['lang'] = 'pt-BR'.toJS;
    rec['interimResults'] = true.toJS;
    rec['continuous'] = false.toJS;
    rec['maxAlternatives'] = 1.toJS;

    var recebeuFinal = false;
    var ultimoParcial = '';

    rec['onresult'] = ((JSObject ev) {
      try {
        final r = _extrairResultado(ev);
        if (r.texto.isEmpty) return;
        ultimoParcial = r.texto;
        aoParcial?.call(r.texto);
        if (r.finalizada && !recebeuFinal) {
          recebeuFinal = true;
          aoTranscrever(r.texto);
        }
      } catch (_) {}
    }).toJS;

    rec['onerror'] = ((JSObject ev) {
      final err = (ev['error'] as JSString?)?.toDart ?? 'erro';
      final msg = switch (err) {
        'not-allowed' || 'service-not-allowed' => 'Permita o acesso ao microfone no navegador.',
        'no-speech' => 'Não ouvi nenhuma fala. Tente de novo.',
        'audio-capture' => 'Nenhum microfone encontrado.',
        _ => 'Falha no microfone ($err).',
      };
      aoErro(msg);
    }).toJS;

    rec['onend'] = (() {
      _activeRec = null;
      if (!recebeuFinal) {
        if (ultimoParcial.isNotEmpty) {
          recebeuFinal = true;
          aoTranscrever(ultimoParcial);
        } else {
          aoTerminar();
        }
      }
    }).toJS;

    _activeRec = rec;
    rec.callMethod('start'.toJS);
    return true;
  } catch (e) {
    _activeRec = null;
    aoErro('Não consegui abrir o microfone: $e');
    aoTerminar();
    return false;
  }
}

void pararComandoArc() {
  final rec = _activeRec;
  _activeRec = null;
  if (rec == null) return;
  try {
    rec.callMethod('stop'.toJS);
  } catch (_) {}
}

bool escutarPalavraChaveArc({
  required void Function(String texto, bool finalizada) aoOuvir,
  required void Function(String erro) aoErro,
}) {
  final ctor = _recognitionCtor();
  if (ctor == null) return false;
  pararPalavraChaveArc();
  _wakeAtivo = true;

  void iniciarCiclo() {
    if (!_wakeAtivo) return;
    try {
      final rec = ctor.callAsConstructor<JSObject>();
      rec['lang'] = 'pt-BR'.toJS;
      rec['interimResults'] = true.toJS;
      rec['continuous'] = true.toJS;
      rec['maxAlternatives'] = 1.toJS;

      rec['onresult'] = ((JSObject ev) {
        if (!_wakeAtivo) return;
        try {
          final startIdx = (ev['resultIndex'] as JSNumber?)?.toDartInt ?? 0;
          final r = _extrairResultado(ev, startIndex: startIdx);
          if (r.texto.isNotEmpty) {
            aoOuvir(r.texto, r.finalizada);
          }
        } catch (_) {}
      }).toJS;

      rec['onerror'] = ((JSObject ev) {
        final err = (ev['error'] as JSString?)?.toDart ?? 'erro';
        if (err == 'not-allowed' || err == 'service-not-allowed' || err == 'audio-capture') {
          _wakeAtivo = false;
          _wakeRec = null;
          aoErro(err == 'audio-capture' ? 'Nenhum microfone encontrado.' : 'Permita o acesso ao microfone no navegador.');
        }
      }).toJS;

      rec['onend'] = (() {
        _wakeRec = null;
        if (_wakeAtivo) {
          _wakeRestartTimer?.cancel();
          _wakeRestartTimer = Timer(const Duration(milliseconds: 280), iniciarCiclo);
        }
      }).toJS;

      _wakeRec = rec;
      rec.callMethod('start'.toJS);
    } catch (e) {
      _wakeAtivo = false;
      _wakeRec = null;
      aoErro('Não consegui iniciar escuta contínua "ARC": $e');
    }
  }

  iniciarCiclo();
  return true;
}

void pararPalavraChaveArc() {
  _wakeAtivo = false;
  _wakeRestartTimer?.cancel();
  _wakeRestartTimer = null;
  final rec = _wakeRec;
  _wakeRec = null;
  if (rec == null) return;
  try {
    rec.callMethod('abort'.toJS);
  } catch (_) {
    try {
      rec.callMethod('stop'.toJS);
    } catch (_) {}
  }
}

JSObject? _selecionarMelhorVozPtBr(JSObject synth, String perfilVoz) {
  try {
    final voices = synth.callMethod('getVoices'.toJS) as JSObject?;
    if (voices == null) return null;
    final len = (voices['length'] as JSNumber?)?.toDartInt ?? 0;
    if (len == 0) return null;

    const mascNomes = ['antonio', 'fabio', 'donato', 'julio', 'nicolau', 'valerio', 'felipe', 'daniel'];
    const femNomes = ['thalita', 'francisca', 'brenda', 'elza', 'giovanna', 'leila', 'leticia', 'manuela', 'yara', 'luciana', 'maria'];

    JSObject? melhor;
    var melhorScore = -9999;

    for (var i = 0; i < len; i++) {
      final v = voices['$i'] as JSObject?;
      if (v == null) continue;
      final lang = ((v['lang'] as JSString?)?.toDart ?? '').toLowerCase().replaceAll('_', '-');
      if (!lang.startsWith('pt')) continue;

      final nome = ((v['name'] as JSString?)?.toDart ?? '').toLowerCase();
      final localService = (v['localService'] as JSBoolean?)?.toDart ?? true;

      var score = lang == 'pt-br' ? 60 : 20;
      if (nome.contains('natural') || nome.contains('neural')) score += 100;
      if (nome.contains('online') || nome.contains('google')) score += 80;
      if (!localService) score += 30;
      if (localService && nome.contains('desktop')) score -= 40;

      if (perfilVoz == 'masculina' && mascNomes.any(nome.contains)) {
        score += 40;
      } else if (perfilVoz == 'feminina' && femNomes.any(nome.contains)) {
        score += 40;
      } else if (perfilVoz == 'auto' && (nome.contains('antonio') || nome.contains('thalita') || nome.contains('francisca') || nome.contains('google'))) {
        score += 10;
      }

      if (score > melhorScore) {
        melhorScore = score;
        melhor = v;
      }
    }
    return melhor;
  } catch (_) {
    return null;
  }
}

void falarVozArc(String texto, {String perfilVoz = 'auto', VoidCallback? aoTerminar}) {
  final clean = texto.trim();
  if (clean.isEmpty) {
    aoTerminar?.call();
    return;
  }
  pararFalaArc();

  var disparou = false;
  void finalizar() {
    if (disparou) return;
    disparou = true;
    aoTerminar?.call();
  }

  try {
    final synth = _window['speechSynthesis'] as JSObject?;
    if (synth == null) {
      finalizar();
      return;
    }
    try {
      synth.callMethod('resume'.toJS);
    } catch (_) {}

    final utt = _SpeechSynthesisUtterance(clean)
      ..lang = 'pt-BR'
      ..rate = 1.02;
    final uttJs = utt as JSObject;
    uttJs['pitch'] = 1.0.toJS;

    final melhorVoz = _selecionarMelhorVozPtBr(synth, perfilVoz);
    if (melhorVoz != null) {
      uttJs['voice'] = melhorVoz;
    }

    if (aoTerminar != null) {
      final timer = Timer(Duration(milliseconds: 700 + clean.length * 65), finalizar);
      uttJs['onend'] = (() {
        timer.cancel();
        finalizar();
      }).toJS;
      uttJs['onerror'] = (() {
        timer.cancel();
        finalizar();
      }).toJS;
    }
    synth.callMethod('speak'.toJS, utt);
  } catch (_) {
    finalizar();
  }
}

bool tocarAudioBase64Arc(String mimeType, String dataBase64, {VoidCallback? aoTerminar}) {
  final b64 = dataBase64.trim();
  if (b64.isEmpty) {
    aoTerminar?.call();
    return false;
  }
  pararFalaArc();

  var disparou = false;
  void finalizar() {
    if (disparou) return;
    disparou = true;
    _activeAudioTimer?.cancel();
    _activeAudioTimer = null;
    _activeAudio = null;
    aoTerminar?.call();
  }

  try {
    final mime = mimeType.trim().isEmpty ? 'audio/mpeg' : mimeType.trim();
    final audio = _HtmlAudioElement('data:$mime;base64,$b64');
    _activeAudio = audio;
    _activeAudioTimer = Timer(const Duration(seconds: 30), finalizar);

    audio['onended'] = (() => finalizar()).toJS;
    audio['onerror'] = (() => finalizar()).toJS;
    audio.play();
    return true;
  } catch (_) {
    finalizar();
    return false;
  }
}

void pararFalaArc() {
  _activeAudioTimer?.cancel();
  _activeAudioTimer = null;
  final audio = _activeAudio;
  _activeAudio = null;
  if (audio != null) {
    try {
      audio.pause();
    } catch (_) {}
  }
  try {
    final synth = _window['speechSynthesis'] as JSObject?;
    synth?.callMethod('cancel'.toJS);
  } catch (_) {}
}
