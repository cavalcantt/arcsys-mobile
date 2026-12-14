// O assistente em si: escuta contínua, palavra "ARC", resposta falada.
// Imita o aparelho: ninguém digita; a pessoa fala "ARC, ..." e ele responde.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../voz/voz.dart';
import 'cliente_arc.dart';
import 'sessao.dart';

enum Momento {
  /// Esperando alguém dizer "ARC".
  parado,

  /// Captando uma fala.
  ouvindo,

  /// Esperando o servidor (transcrição e resposta).
  consultando,

  /// Falando a resposta.
  falando,
}

class EstadoAssistente {
  const EstadoAssistente({
    this.momento = Momento.parado,
    this.ligado = false,
    this.legenda,
    this.ultima,
    this.janelaAberta = false,
    this.mudo = false,
    this.erro,
    this.servidor = servidorPadrao,
  });

  final Momento momento;

  /// Microfone ligado (o navegador só libera depois de um toque).
  final bool ligado;

  /// O que aparece embaixo do rosto: a última resposta ou o cumprimento.
  final String? legenda;

  /// Última resposta com números (abre a tela de resultado).
  final RespostaArc? ultima;

  /// Logo depois de responder, dá para continuar sem dizer "ARC" de novo.
  final bool janelaAberta;
  final bool mudo;
  final String? erro;
  final String servidor;

  EstadoAssistente copia({
    Momento? momento,
    bool? ligado,
    String? legenda,
    RespostaArc? ultima,
    bool limparUltima = false,
    bool? janelaAberta,
    bool? mudo,
    String? erro,
    bool limparErro = false,
    String? servidor,
  }) => EstadoAssistente(
    momento: momento ?? this.momento,
    ligado: ligado ?? this.ligado,
    legenda: legenda ?? this.legenda,
    ultima: limparUltima ? null : (ultima ?? this.ultima),
    janelaAberta: janelaAberta ?? this.janelaAberta,
    mudo: mudo ?? this.mudo,
    erro: limparErro ? null : (erro ?? this.erro),
    servidor: servidor ?? this.servidor,
  );
}

final assistenteProvider = NotifierProvider<AssistenteNotifier, EstadoAssistente>(AssistenteNotifier.new);

class AssistenteNotifier extends Notifier<EstadoAssistente> {
  ClienteArc? _cliente;
  DateTime? _janelaAte;
  static const _janela = Duration(seconds: 10);

  @override
  EstadoAssistente build() {
    ref.onDispose(pararEscuta);
    final daPagina = parametroDaPagina('servidor');
    if (daPagina != null && daPagina.trim().isNotEmpty) salvarPreferencia('arc_servidor', daPagina.trim());
    final salvo = (lerPreferencia('arc_servidor') ?? '').trim();
    return EstadoAssistente(mudo: lerPreferencia('arc_mudo') == '1', servidor: salvo.isEmpty ? servidorPadrao : salvo);
  }

  /// Descobre o servidor: ?servidor= no link > arquivo servidor.txt do site > o último usado.
  /// O servidor.txt deixa trocar o endereço (túnel de teste) sem mandar link novo.
  Future<void> descobrirServidor() async {
    if ((parametroDaPagina('servidor') ?? '').trim().isNotEmpty) return;
    try {
      final r = await http.get(Uri.base.resolve('/servidor.txt?t=${DateTime.now().millisecondsSinceEpoch}')).timeout(const Duration(seconds: 6));
      final url = r.body.trim();
      if (r.statusCode == 200 && url.startsWith('http') && !url.contains('<')) definirServidor(url);
    } catch (_) {}
  }

  ClienteArc get arc => _cliente ??= ClienteArc(servidor: state.servidor, token: ref.read(sessaoProvider.notifier).token);

  /// Primeiro toque: liga o microfone. Depois: interrompe a fala.
  Future<void> tocar() async {
    if (state.momento == Momento.falando) {
      pararAudio();
      return;
    }
    if (state.ligado) return;
    final erro = await iniciarEscuta(
      aoTrecho: _ouviu,
      aoMudarFala: (falando) {
        if (state.momento == Momento.parado || state.momento == Momento.ouvindo) {
          state = state.copia(momento: falando ? Momento.ouvindo : Momento.parado);
        }
      },
    );
    state = erro == null ? state.copia(ligado: true, limparErro: true) : state.copia(erro: erro);
  }

  void desligar() {
    pararEscuta();
    pararAudio();
    state = state.copia(ligado: false, momento: Momento.parado);
  }

  void alternarMudo() {
    final mudo = !state.mudo;
    salvarPreferencia('arc_mudo', mudo ? '1' : '');
    if (mudo) pararAudio();
    state = state.copia(mudo: mudo);
  }

  void definirServidor(String url) {
    final limpo = url.trim().isEmpty ? servidorPadrao : url.trim();
    salvarPreferencia('arc_servidor', limpo);
    _cliente = null;
    state = state.copia(servidor: limpo);
  }

  void novaConversa() {
    arc.novaConversa();
    _janelaAte = null;
    state = state.copia(limparUltima: true, legenda: '', janelaAberta: false);
  }

  void fecharResultado() => state = state.copia(limparUltima: true);

  /// Pergunta sem falar (toque num número do painel): a resposta vem falada.
  Future<void> perguntarTexto(String texto) => _perguntar(() => arc.perguntar(texto: texto, comVoz: !state.mudo));

  void _ouviu(String mime, String base64) {
    final exigir = _janelaAte == null || DateTime.now().isAfter(_janelaAte!);
    _perguntar(() => arc.perguntar(audio: (mime: mime, base64: base64), comVoz: !state.mudo, exigirPalavraChave: exigir), silenciosoSeIgnorado: true);
  }

  Future<void> _perguntar(Future<RespostaArc> Function() chamada, {bool silenciosoSeIgnorado = false}) async {
    if (state.momento == Momento.consultando) return;
    pausarEscuta(true);
    pararAudio();
    state = state.copia(momento: Momento.consultando, limparErro: true);
    try {
      final r = await chamada();
      if (r.ignorado) {
        _voltarAOuvir(abrirJanela: false);
        return;
      }
      state = state.copia(
        legenda: r.fala,
        ultima: r.temDetalhes ? r : null,
        limparUltima: !r.temDetalhes,
      );
      if (!state.mudo && r.audioBase64 != null && r.audioMime != null) {
        state = state.copia(momento: Momento.falando);
        tocarAudio(r.audioMime!, r.audioBase64!, aoTerminar: () => _voltarAOuvir(abrirJanela: true));
      } else {
        _voltarAOuvir(abrirJanela: true);
      }
    } on ErroArc catch (e) {
      if (e.precisaEntrar) await ref.read(sessaoProvider.notifier).retomar();
      state = state.copia(erro: e.mensagem, legenda: e.mensagem);
      _voltarAOuvir(abrirJanela: false);
    }
  }

  void _voltarAOuvir({required bool abrirJanela}) {
    _janelaAte = abrirJanela ? DateTime.now().add(_janela) : _janelaAte;
    final aberta = _janelaAte != null && DateTime.now().isBefore(_janelaAte!);
    state = state.copia(momento: Momento.parado, janelaAberta: aberta);
    pausarEscuta(false);
    if (aberta) {
      Future.delayed(_janela, () {
        if (_janelaAte != null && DateTime.now().isAfter(_janelaAte!)) state = state.copia(janelaAberta: false);
      });
    }
  }
}
