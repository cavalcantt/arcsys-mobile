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

JSFunction? _recognitionCtor() {
  final sr = _window['SpeechRecognition'];
  if (sr != null && sr.isA<JSFunction>()) return sr as JSFunction;
  final wsr = _window['webkitSpeechRecognition'];
  if (wsr != null && wsr.isA<JSFunction>()) return wsr as JSFunction;
  return null;
}

JSObject? _activeRec;

bool get vozNativaDisponivel => _recognitionCtor() != null;

({String texto, bool finalizada}) _extrairResultado(JSObject ev) {
  final results = ev['results'] as JSObject?;
  if (results == null) return (texto: '', finalizada: false);
  final len = (results['length'] as JSNumber?)?.toDartInt ?? 0;
  final buf = StringBuffer();
  var finalizada = false;
  for (var i = 0; i < len; i++) {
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

bool escutarVozNativa({
  required void Function(String texto) aoTranscrever,
  void Function(String parcial)? aoParcial,
  required void Function(String erro) aoErro,
  required VoidCallback aoTerminar,
}) {
  final ctor = _recognitionCtor();
  if (ctor == null) return false;
  try {
    pararVozNativa();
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

void pararVozNativa() {
  final rec = _activeRec;
  _activeRec = null;
  if (rec == null) return;
  try {
    rec.callMethod('stop'.toJS);
  } catch (_) {}
}

void falarVozNativa(String texto, {VoidCallback? aoTerminar}) {
  final clean = texto.trim();
  if (clean.isEmpty) {
    aoTerminar?.call();
    return;
  }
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
    synth.callMethod('cancel'.toJS);
    final utt = _SpeechSynthesisUtterance(clean)
      ..lang = 'pt-BR'
      ..rate = 1.05;
    if (aoTerminar != null) {
      final uttJs = utt as JSObject;
      final timer = Timer(Duration(milliseconds: 900 + clean.length * 70), finalizar);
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

void pararFalaNativa() {
  try {
    final synth = _window['speechSynthesis'] as JSObject?;
    synth?.callMethod('cancel'.toJS);
  } catch (_) {}
}
