// Voz no navegador: grava o microfone (MediaRecorder) e toca o áudio que o
// servidor devolve. Quem transcreve e quem fala é o servidor: o app não
// depende do reconhecimento de voz do navegador.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSObject get _janela => globalContext;

JSObject? _gravador;
JSObject? _fluxo;
final List<JSAny> _pedacos = [];
JSObject? _audioAtual;

bool get gravacaoDisponivel {
  final nav = _janela['navigator'] as JSObject?;
  return nav?['mediaDevices'] != null && _janela['MediaRecorder'] != null;
}

String _tipoSuportado() {
  final mr = _janela['MediaRecorder'] as JSObject;
  for (final t in const ['audio/webm;codecs=opus', 'audio/webm', 'audio/ogg;codecs=opus', 'audio/mp4']) {
    final ok = mr.callMethod<JSBoolean>('isTypeSupported'.toJS, t.toJS).toDart;
    if (ok) return t;
  }
  return '';
}

/// Pede o microfone e começa a gravar. Devolve a mensagem de erro, ou nulo se começou.
Future<String?> comecarGravacao() async {
  if (!gravacaoDisponivel) return 'Este navegador não grava áudio. Digite a pergunta.';
  try {
    final nav = _janela['navigator'] as JSObject;
    final md = nav['mediaDevices'] as JSObject;
    final pedido = JSObject()..['audio'] = true.toJS;
    final fluxo = await md.callMethod<JSPromise<JSObject>>('getUserMedia'.toJS, pedido).toDart;
    _fluxo = fluxo;
    _pedacos.clear();
    final tipo = _tipoSuportado();
    final ctor = _janela['MediaRecorder'] as JSFunction;
    final opcoes = JSObject();
    if (tipo.isNotEmpty) opcoes['mimeType'] = tipo.toJS;
    final g = ctor.callAsConstructor<JSObject>(fluxo, opcoes);
    g['ondataavailable'] = ((JSObject ev) {
      final dado = ev['data'];
      if (dado != null) _pedacos.add(dado);
    }).toJS;
    g.callMethod('start'.toJS);
    _gravador = g;
    return null;
  } catch (_) {
    _soltarMicrofone();
    return 'Não consegui usar o microfone. Permita o acesso no navegador.';
  }
}

/// Para de gravar e devolve o áudio em base64 (nulo se não gravou nada).
Future<({String mime, String base64})?> pararGravacao() async {
  final g = _gravador;
  _gravador = null;
  if (g == null) return null;
  final fim = Completer<void>();
  g['onstop'] = (() => fim.complete()).toJS;
  g.callMethod('stop'.toJS);
  await fim.future.timeout(const Duration(seconds: 3), onTimeout: () {});
  _soltarMicrofone();
  if (_pedacos.isEmpty) return null;
  final mime = (g['mimeType'] as JSString?)?.toDart ?? 'audio/webm';
  final blobCtor = _janela['Blob'] as JSFunction;
  final opcoes = JSObject()..['type'] = mime.toJS;
  final blob = blobCtor.callAsConstructor<JSObject>(_pedacos.toJS, opcoes);
  _pedacos.clear();
  final leitor = (_janela['FileReader'] as JSFunction).callAsConstructor<JSObject>();
  final lido = Completer<String>();
  leitor['onloadend'] = (() => lido.complete((leitor['result'] as JSString?)?.toDart ?? '')).toJS;
  leitor.callMethod('readAsDataURL'.toJS, blob);
  final url = await lido.future;
  final virgula = url.indexOf(',');
  if (virgula < 0) return null;
  final b64 = url.substring(virgula + 1);
  if (b64.length < 200) return null; // toque rápido demais, sem fala
  return (mime: mime.split(';').first, base64: b64);
}

void cancelarGravacao() {
  final g = _gravador;
  _gravador = null;
  try {
    g?.callMethod('stop'.toJS);
  } catch (_) {}
  _pedacos.clear();
  _soltarMicrofone();
}

void _soltarMicrofone() {
  final f = _fluxo;
  _fluxo = null;
  if (f == null) return;
  try {
    final trilhas = f.callMethod<JSArray<JSObject>>('getTracks'.toJS).toDart;
    for (final t in trilhas) {
      t.callMethod('stop'.toJS);
    }
  } catch (_) {}
}

/// Toca o áudio da resposta. [aoTerminar] é chamado no fim, num erro ou ao parar.
void tocarAudio(String mime, String base64, {void Function()? aoTerminar}) {
  pararAudio();
  try {
    final audio = (_janela['Audio'] as JSFunction).callAsConstructor<JSObject>('data:$mime;base64,$base64'.toJS);
    var avisou = false;
    void fim() {
      if (avisou) return;
      avisou = true;
      if (identical(_audioAtual, audio)) _audioAtual = null;
      aoTerminar?.call();
    }

    audio['onended'] = fim.toJS;
    audio['onerror'] = fim.toJS;
    audio['onpause'] = fim.toJS;
    _audioAtual = audio;
    audio.callMethod('play'.toJS);
  } catch (_) {
    aoTerminar?.call();
  }
}

void pararAudio() {
  final a = _audioAtual;
  _audioAtual = null;
  try {
    a?.callMethod('pause'.toJS);
  } catch (_) {}
}

String? lerPreferencia(String chave) {
  try {
    final ls = _janela['localStorage'] as JSObject?;
    return (ls?.callMethod<JSAny?>('getItem'.toJS, chave.toJS) as JSString?)?.toDart;
  } catch (_) {
    return null;
  }
}

void salvarPreferencia(String chave, String valor) {
  try {
    final ls = _janela['localStorage'] as JSObject?;
    ls?.callMethod('setItem'.toJS, chave.toJS, valor.toJS);
  } catch (_) {}
}
