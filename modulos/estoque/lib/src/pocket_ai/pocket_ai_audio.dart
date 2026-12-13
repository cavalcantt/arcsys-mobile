import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

/// Grava microfone em PCM 16kHz mono (mesmo formato do ESP32-S3) e reproduz
/// áudio de resposta vindo em base64. Trata graciosamente ambientes sem hardware de áudio.
class PocketAiAudio {
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  StreamSubscription<Uint8List>? _sub;
  final List<int> _buffer = [];
  bool _gravando = false;
  bool mudo = false;

  bool get gravando => _gravando;

  Future<bool> iniciarGravacao({void Function(Uint8List chunk)? onChunk}) async {
    if (_gravando) return true;
    try {
      _recorder ??= AudioRecorder();
      if (!await _recorder!.hasPermission()) return false;
      _buffer.clear();
      final stream = await _recorder!.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );
      _gravando = true;
      _sub = stream.listen((chunk) {
        _buffer.addAll(chunk);
        onChunk?.call(chunk);
      });
      return true;
    } catch (_) {
      _gravando = false;
      return false;
    }
  }

  Future<Uint8List> pararGravacao() async {
    _gravando = false;
    try {
      await _sub?.cancel();
      _sub = null;
      await _recorder?.stop();
    } catch (_) {}
    final bytes = Uint8List.fromList(_buffer);
    _buffer.clear();
    return bytes;
  }

  Future<void> reproduzirBase64(String dataBase64, String mimeType) async {
    if (mudo || dataBase64.isEmpty) return;
    try {
      _player ??= AudioPlayer();
      final bytes = base64Decode(dataBase64);
      await _player!.stop();
      await _player!.play(BytesSource(bytes, mimeType: mimeType));
    } catch (_) {}
  }

  Future<void> pararReproducao() async {
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await pararGravacao();
    try {
      await _recorder?.dispose();
      await _player?.dispose();
    } catch (_) {}
  }
}
