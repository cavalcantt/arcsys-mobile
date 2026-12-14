// Voz no navegador, imitando o aparelho (ESP32-S3):
// - escuta contínua: mede o volume do microfone e, quando alguém fala, grava
//   o trecho até um silêncio curto; cada trecho vai para o servidor, que
//   transcreve e só responde o que começa com "ARC";
// - toca a fala que o servidor devolve.
// Não usa o reconhecimento de voz do navegador.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

JSObject get _janela => globalContext;

typedef AoTrecho = void Function(String mime, String base64);

JSObject? _fluxo;
JSObject? _contexto;
JSObject? _analisador;
JSObject? _gravador;
final List<JSAny> _pedacos = [];
Timer? _relogio;
bool _pausada = false;
bool _falando = false;
DateTime _inicioFala = DateTime.now();
DateTime _ultimoSom = DateTime.now();
double _ruido = 0.01;
AoTrecho? _aoTrecho;
void Function(double nivel)? _aoNivel;
void Function(bool falando)? _aoMudarFala;

bool get escutaDisponivel {
  final nav = _janela['navigator'] as JSObject?;
  return nav?['mediaDevices'] != null && _janela['MediaRecorder'] != null && (_janela['AudioContext'] ?? _janela['webkitAudioContext']) != null;
}

bool get escutando => _fluxo != null;

/// Liga o microfone e fica ouvindo. Precisa ser chamado depois de um toque (regra dos navegadores).
Future<String?> iniciarEscuta({required AoTrecho aoTrecho, void Function(double)? aoNivel, void Function(bool)? aoMudarFala}) async {
  if (!escutaDisponivel) return 'Este navegador não consegue ouvir. Use o Chrome.';
  if (_fluxo != null) return null;
  try {
    final md = (_janela['navigator'] as JSObject)['mediaDevices'] as JSObject;
    final pedido = JSObject()
      ..['audio'] = (JSObject()
        ..['echoCancellation'] = true.toJS
        ..['noiseSuppression'] = true.toJS
        ..['autoGainControl'] = true.toJS);
    _fluxo = await md.callMethod<JSPromise<JSObject>>('getUserMedia'.toJS, pedido).toDart;
    final ctor = (_janela['AudioContext'] ?? _janela['webkitAudioContext']) as JSFunction;
    _contexto = ctor.callAsConstructor<JSObject>();
    await (_contexto!.callMethod<JSPromise<JSAny?>>('resume'.toJS)).toDart;
    final fonte = _contexto!.callMethod<JSObject>('createMediaStreamSource'.toJS, _fluxo);
    _analisador = _contexto!.callMethod<JSObject>('createAnalyser'.toJS)..['fftSize'] = 1024.toJS;
    fonte.callMethod('connect'.toJS, _analisador);
    _aoTrecho = aoTrecho;
    _aoNivel = aoNivel;
    _aoMudarFala = aoMudarFala;
    _relogio = Timer.periodic(const Duration(milliseconds: 50), (_) => _medir());
    return null;
  } catch (_) {
    pararEscuta();
    return 'Não consegui usar o microfone. Permita o acesso no navegador.';
  }
}

void pararEscuta() {
  _relogio?.cancel();
  _relogio = null;
  try {
    _gravador?.callMethod('stop'.toJS);
  } catch (_) {}
  _gravador = null;
  _falando = false;
  try {
    for (final t in _fluxo!.callMethod<JSArray<JSObject>>('getTracks'.toJS).toDart) {
      t.callMethod('stop'.toJS);
    }
  } catch (_) {}
  _fluxo = null;
  try {
    _contexto?.callMethod('close'.toJS);
  } catch (_) {}
  _contexto = null;
  _analisador = null;
}

/// Enquanto o ARC consulta ou fala, para de captar (não escuta a própria voz).
void pausarEscuta(bool pausar) {
  _pausada = pausar;
  if (pausar && _falando) _descartarTrecho();
}

double _nivel() {
  final a = _analisador;
  if (a == null) return 0;
  final n = (a['fftSize'] as JSNumber).toDartInt;
  final ctor = _janela['Float32Array'] as JSFunction;
  final buf = ctor.callAsConstructor<JSObject>(n.toJS);
  a.callMethod('getFloatTimeDomainData'.toJS, buf);
  final dados = (buf as JSFloat32Array).toDart;
  var soma = 0.0;
  for (final v in dados) {
    soma += v * v;
  }
  return math.sqrt(soma / dados.length);
}

void _medir() {
  final nivel = _nivel();
  _aoNivel?.call(nivel);
  if (_pausada) return;
  final agora = DateTime.now();
  final limiar = math.max(0.018, _ruido * 3.2);
  final temSom = nivel > limiar;
  if (!_falando) {
    // aprende o ruído do ambiente devagar
    _ruido = _ruido * 0.97 + math.min(nivel, 0.05) * 0.03;
    if (temSom) _comecarTrecho();
    return;
  }
  if (temSom) _ultimoSom = agora;
  final duracao = agora.difference(_inicioFala);
  if (agora.difference(_ultimoSom) > const Duration(milliseconds: 900) || duracao > const Duration(seconds: 12)) {
    if (duracao < const Duration(milliseconds: 1300)) {
      _descartarTrecho(); // estalo ou barulho curto
    } else {
      _fecharTrecho();
    }
  }
}

String _tipoSuportado() {
  final mr = _janela['MediaRecorder'] as JSObject;
  for (final t in const ['audio/webm;codecs=opus', 'audio/webm', 'audio/ogg;codecs=opus', 'audio/mp4']) {
    if (mr.callMethod<JSBoolean>('isTypeSupported'.toJS, t.toJS).toDart) return t;
  }
  return '';
}

void _comecarTrecho() {
  final fluxo = _fluxo;
  if (fluxo == null) return;
  _pedacos.clear();
  final tipo = _tipoSuportado();
  final opcoes = JSObject();
  if (tipo.isNotEmpty) opcoes['mimeType'] = tipo.toJS;
  final g = (_janela['MediaRecorder'] as JSFunction).callAsConstructor<JSObject>(fluxo, opcoes);
  g['ondataavailable'] = ((JSObject ev) {
    final d = ev['data'];
    if (d != null) _pedacos.add(d);
  }).toJS;
  g.callMethod('start'.toJS);
  _gravador = g;
  _falando = true;
  _inicioFala = DateTime.now();
  _ultimoSom = _inicioFala;
  _aoMudarFala?.call(true);
}

void _descartarTrecho() {
  final g = _gravador;
  _gravador = null;
  _falando = false;
  g?['onstop'] = (() => _pedacos.clear()).toJS;
  try {
    g?.callMethod('stop'.toJS);
  } catch (_) {}
  _aoMudarFala?.call(false);
}

void _fecharTrecho() {
  final g = _gravador;
  _gravador = null;
  _falando = false;
  _aoMudarFala?.call(false);
  if (g == null) return;
  final mime = (g['mimeType'] as JSString?)?.toDart ?? 'audio/webm';
  g['onstop'] = (() {
    if (_pedacos.isEmpty) return;
    final blob = (_janela['Blob'] as JSFunction).callAsConstructor<JSObject>(_pedacos.toList().toJS, JSObject()..['type'] = mime.toJS);
    _pedacos.clear();
    final leitor = (_janela['FileReader'] as JSFunction).callAsConstructor<JSObject>();
    leitor['onloadend'] = (() {
      final url = (leitor['result'] as JSString?)?.toDart ?? '';
      final i = url.indexOf(',');
      if (i > 0) _aoTrecho?.call(mime.split(';').first, url.substring(i + 1));
    }).toJS;
    leitor.callMethod('readAsDataURL'.toJS, blob);
  }).toJS;
  g.callMethod('stop'.toJS);
}

JSObject? _audioAtual;
void Function()? _fimAtual;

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
    _audioAtual = audio;
    _fimAtual = fim;
    final p = audio.callMethod<JSPromise<JSAny?>?>('play'.toJS);
    p?.toDart.catchError((_) {
      fim();
      return null;
    });
  } catch (_) {
    aoTerminar?.call();
  }
}

void pararAudio() {
  final a = _audioAtual;
  final fim = _fimAtual;
  _audioAtual = null;
  _fimAtual = null;
  try {
    a?.callMethod('pause'.toJS);
  } catch (_) {}
  fim?.call();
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

/// Parâmetro do endereço da página (ex.: ?servidor=https://...).
String? parametroDaPagina(String nome) => Uri.base.queryParameters[nome];
