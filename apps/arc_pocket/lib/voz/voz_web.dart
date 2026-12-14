// Voz no navegador, imitando o aparelho (ESP32-S3):
// - o microfone fica sempre aberto; o áudio vira PCM 16 kHz (o mesmo que o
//   aparelho manda) e guarda sempre o último meio segundo, para não cortar o
//   começo da fala ("ARC");
// - quando alguém fala, junta o trecho até um silêncio curto e manda um WAV
//   para o servidor, que transcreve e só responde o que começa com "ARC";
// - toca a fala que o servidor devolve num único player, liberado no
//   primeiro toque (os celulares bloqueiam áudio sem toque).
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

JSObject get _janela => globalContext;

typedef AoTrecho = void Function(String mime, String base64);

const _taxa = 16000;
const _preFala = _taxa ~/ 2; // 0,5 s antes da fala
const _maxFala = _taxa * 12; // 12 s

JSObject? _fluxo;
JSObject? _contexto;
JSObject? _processador;
double _taxaEntrada = 48000;
bool _pausada = false;
bool _falando = false;
double _ruido = 0.008;
int _silencioAmostras = 0;
final _anterior = <double>[]; // anel de pré-fala
final _trecho = <double>[];
AoTrecho? _aoTrecho;
void Function(bool falando)? _aoMudarFala;

bool get escutaDisponivel {
  final nav = _janela['navigator'] as JSObject?;
  return nav?['mediaDevices'] != null && (_janela['AudioContext'] ?? _janela['webkitAudioContext']) != null;
}

bool get escutando => _fluxo != null;

/// Liga o microfone e fica ouvindo. Precisa ser chamado num toque (regra dos navegadores).
Future<String?> iniciarEscuta({required AoTrecho aoTrecho, void Function(double)? aoNivel, void Function(bool)? aoMudarFala}) async {
  _liberarSom();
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
    _taxaEntrada = (_contexto!['sampleRate'] as JSNumber).toDartDouble;
    final fonte = _contexto!.callMethod<JSObject>('createMediaStreamSource'.toJS, _fluxo);
    final proc = _contexto!.callMethod<JSObject>('createScriptProcessor'.toJS, 4096.toJS, 1.toJS, 1.toJS);
    proc['onaudioprocess'] = ((JSObject ev) {
      final buf = ev['inputBuffer'] as JSObject;
      final canal = (buf.callMethod<JSFloat32Array>('getChannelData'.toJS, 0.toJS)).toDart;
      _processar(canal);
    }).toJS;
    fonte.callMethod('connect'.toJS, proc);
    // o processador só roda ligado na saída; o ganho zero evita eco no alto-falante
    final mudo = _contexto!.callMethod<JSObject>('createGain'.toJS);
    (mudo['gain'] as JSObject)['value'] = 0.toJS;
    proc.callMethod('connect'.toJS, mudo);
    mudo.callMethod('connect'.toJS, _contexto!['destination']);
    _processador = proc;
    _aoTrecho = aoTrecho;
    _aoMudarFala = aoMudarFala;
    return null;
  } catch (_) {
    pararEscuta();
    return 'Não consegui usar o microfone. Permita o acesso no navegador.';
  }
}

void pararEscuta() {
  try {
    _processador?['onaudioprocess'] = null;
    _processador?.callMethod('disconnect'.toJS);
  } catch (_) {}
  _processador = null;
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
  _falando = false;
  _trecho.clear();
  _anterior.clear();
}

/// Enquanto o ARC consulta ou fala, para de captar (não escuta a própria voz).
void pausarEscuta(bool pausar) {
  _pausada = pausar;
  if (pausar) {
    _falando = false;
    _trecho.clear();
    _anterior.clear();
  }
}

/// Reduz para 16 kHz (média simples) e mede o volume do bloco.
void _processar(Float32List entrada) {
  if (_pausada) return;
  final passo = _taxaEntrada / _taxa;
  final saida = <double>[];
  var soma = 0.0;
  for (var pos = 0.0; pos < entrada.length; pos += passo) {
    final ini = pos.floor();
    final fim = math.min(entrada.length, (pos + passo).floor().clamp(ini + 1, entrada.length));
    var acc = 0.0;
    for (var i = ini; i < fim; i++) {
      acc += entrada[i];
    }
    final v = acc / (fim - ini);
    saida.add(v);
    soma += v * v;
  }
  final nivel = math.sqrt(soma / math.max(1, saida.length));
  final limiar = math.max(0.012, _ruido * 3);
  final temSom = nivel > limiar;

  if (!_falando) {
    _ruido = _ruido * 0.95 + math.min(nivel, 0.04) * 0.05;
    _anterior.addAll(saida);
    if (_anterior.length > _preFala) _anterior.removeRange(0, _anterior.length - _preFala);
    if (temSom) {
      _falando = true;
      _silencioAmostras = 0;
      _trecho
        ..clear()
        ..addAll(_anterior);
      _anterior.clear();
      _aoMudarFala?.call(true);
    }
    return;
  }

  _trecho.addAll(saida);
  _silencioAmostras = temSom ? 0 : _silencioAmostras + saida.length;
  final acabou = _silencioAmostras > _taxa * 0.9 || _trecho.length > _maxFala;
  if (!acabou) return;
  _falando = false;
  _aoMudarFala?.call(false);
  final falaReal = _trecho.length - _silencioAmostras - _preFala;
  if (falaReal < _taxa * 0.5) {
    _trecho.clear(); // estalo ou barulho curto
    return;
  }
  final wav = _wav(_trecho);
  _trecho.clear();
  _aoTrecho?.call('audio/wav', base64Encode(wav));
}

Uint8List _wav(List<double> amostras) {
  final dados = ByteData(44 + amostras.length * 2);
  void texto(int pos, String t) {
    for (var i = 0; i < t.length; i++) {
      dados.setUint8(pos + i, t.codeUnitAt(i));
    }
  }

  texto(0, 'RIFF');
  dados.setUint32(4, 36 + amostras.length * 2, Endian.little);
  texto(8, 'WAVE');
  texto(12, 'fmt ');
  dados
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, _taxa, Endian.little)
    ..setUint32(28, _taxa * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  texto(36, 'data');
  dados.setUint32(40, amostras.length * 2, Endian.little);
  for (var i = 0; i < amostras.length; i++) {
    dados.setInt16(44 + i * 2, (amostras[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return dados.buffer.asUint8List();
}

// ───────────── Som da resposta ─────────────

JSObject? _player;
void Function()? _fimAtual;

/// Cria o player dentro de um toque e toca um silêncio: depois disso o
/// celular deixa o mesmo player tocar as respostas sem novo toque.
void _liberarSom() {
  if (_player != null) return;
  try {
    final p = (_janela['Audio'] as JSFunction).callAsConstructor<JSObject>();
    p['src'] = 'data:audio/wav;base64,${base64Encode(_wav(List.filled(800, 0.0)))}'.toJS;
    p.callMethod<JSAny?>('play'.toJS);
    _player = p;
  } catch (_) {}
}

/// Toca o áudio da resposta. [aoTerminar] é chamado no fim, num erro ou ao parar.
void tocarAudio(String mime, String base64, {void Function()? aoTerminar}) {
  pararAudio();
  _liberarSom();
  final p = _player;
  if (p == null) {
    aoTerminar?.call();
    return;
  }
  var avisou = false;
  void fim() {
    if (avisou) return;
    avisou = true;
    _fimAtual = null;
    aoTerminar?.call();
  }

  _fimAtual = fim;
  p['onended'] = fim.toJS;
  p['onerror'] = fim.toJS;
  p['src'] = 'data:$mime;base64,$base64'.toJS;
  try {
    final promessa = p.callMethod<JSPromise<JSAny?>?>('play'.toJS);
    promessa?.toDart.catchError((_) {
      fim();
      return null;
    });
  } catch (_) {
    fim();
  }
}

void pararAudio() {
  final fim = _fimAtual;
  _fimAtual = null;
  try {
    _player?.callMethod('pause'.toJS);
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
