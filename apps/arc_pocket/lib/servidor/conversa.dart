// Estado da conversa: as falas, o que o ARC está fazendo agora e a voz.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../voz/voz.dart';
import 'cliente_arc.dart';
import 'sessao.dart';

enum Momento { parado, ouvindo, consultando, falando }

class Fala {
  const Fala.minha(this.texto) : resposta = null, erro = null;
  const Fala.arc(RespostaArc this.resposta) : texto = null, erro = null;
  const Fala.erro(String this.erro) : texto = null, resposta = null;
  final String? texto;
  final RespostaArc? resposta;
  final String? erro;
  bool get minha => texto != null;
}

class EstadoConversa {
  const EstadoConversa({this.falas = const [], this.momento = Momento.parado, this.aviso, this.mudo = false, this.servidor = servidorPadrao});
  final List<Fala> falas;
  final Momento momento;
  final String? aviso;
  final bool mudo;
  final String servidor;

  EstadoConversa copia({List<Fala>? falas, Momento? momento, String? aviso, bool limparAviso = false, bool? mudo, String? servidor}) => EstadoConversa(
    falas: falas ?? this.falas,
    momento: momento ?? this.momento,
    aviso: limparAviso ? null : (aviso ?? this.aviso),
    mudo: mudo ?? this.mudo,
    servidor: servidor ?? this.servidor,
  );
}

final conversaProvider = NotifierProvider<ConversaNotifier, EstadoConversa>(ConversaNotifier.new);

class ConversaNotifier extends Notifier<EstadoConversa> {
  ClienteArc? _cliente;

  @override
  EstadoConversa build() => EstadoConversa(
    mudo: lerPreferencia('arc_mudo') == '1',
    servidor: (lerPreferencia('arc_servidor') ?? '').trim().isEmpty ? servidorPadrao : lerPreferencia('arc_servidor')!.trim(),
  );

  ClienteArc get _arc => _cliente ??= ClienteArc(servidor: state.servidor, token: ref.read(sessaoProvider.notifier).token);

  void definirServidor(String url) {
    final limpo = url.trim().isEmpty ? servidorPadrao : url.trim();
    salvarPreferencia('arc_servidor', limpo);
    _cliente = null;
    state = state.copia(servidor: limpo);
  }

  void alternarMudo() {
    final mudo = !state.mudo;
    salvarPreferencia('arc_mudo', mudo ? '1' : '');
    if (mudo) pararAudio();
    state = state.copia(mudo: mudo, momento: mudo && state.momento == Momento.falando ? Momento.parado : null);
  }

  void novaConversa() {
    pararAudio();
    cancelarGravacao();
    _arc.novaConversa();
    state = state.copia(falas: const [], momento: Momento.parado, limparAviso: true);
  }

  Future<void> enviarTexto(String texto) async {
    final t = texto.trim();
    if (t.isEmpty || state.momento == Momento.consultando) return;
    pararAudio();
    state = state.copia(falas: [...state.falas, Fala.minha(t)], momento: Momento.consultando, limparAviso: true);
    await _perguntar(() => _arc.perguntar(texto: t, comVoz: !state.mudo));
  }

  /// Toque no microfone: começa a ouvir; segundo toque envia.
  Future<void> alternarMicrofone() async {
    switch (state.momento) {
      case Momento.consultando:
        return;
      case Momento.falando:
        pararAudio();
        state = state.copia(momento: Momento.parado);
        return;
      case Momento.ouvindo:
        state = state.copia(momento: Momento.consultando);
        final audio = await pararGravacao();
        if (audio == null) {
          state = state.copia(momento: Momento.parado, aviso: 'Não ouvi nada. Toque e fale de novo.');
          return;
        }
        await _perguntar(() => _arc.perguntar(audio: audio, comVoz: !state.mudo), comAudio: true);
      case Momento.parado:
        pararAudio();
        final erro = await comecarGravacao();
        state = erro == null ? state.copia(momento: Momento.ouvindo, limparAviso: true) : state.copia(aviso: erro);
    }
  }

  void cancelarEscuta() {
    cancelarGravacao();
    state = state.copia(momento: Momento.parado);
  }

  void repetir(RespostaArc r) {
    if (r.audioBase64 == null || r.audioMime == null) return;
    state = state.copia(momento: Momento.falando);
    tocarAudio(r.audioMime!, r.audioBase64!, aoTerminar: _terminouDeFalar);
  }

  void pararFala() {
    pararAudio();
    state = state.copia(momento: Momento.parado);
  }

  Future<void> _perguntar(Future<RespostaArc> Function() chamada, {bool comAudio = false}) async {
    try {
      final r = await chamada();
      final falas = [...state.falas];
      // pergunta falada: a transcrição do servidor entra como a fala da pessoa
      if (comAudio) falas.add(Fala.minha((r.transcricao ?? '').trim().isEmpty ? 'Pergunta por voz' : r.transcricao!.trim()));
      falas.add(Fala.arc(r));
      final vaiFalar = !state.mudo && r.audioBase64 != null && r.audioMime != null;
      state = state.copia(falas: falas, momento: vaiFalar ? Momento.falando : Momento.parado, aviso: r.aviso);
      if (vaiFalar) tocarAudio(r.audioMime!, r.audioBase64!, aoTerminar: _terminouDeFalar);
    } on ErroArc catch (e) {
      if (e.precisaEntrar) await ref.read(sessaoProvider.notifier).retomar();
      state = state.copia(falas: [...state.falas, Fala.erro(e.mensagem)], momento: Momento.parado);
    }
  }

  void _terminouDeFalar() {
    if (state.momento == Momento.falando) state = state.copia(momento: Momento.parado);
  }
}
