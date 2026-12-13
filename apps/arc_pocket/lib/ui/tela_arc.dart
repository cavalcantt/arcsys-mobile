import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart' show Formato;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/prefs_arc.dart';
import '../exportacao/exportar_arc.dart';
import '../motor/ia_real_arc.dart';
import '../motor/motor_arc.dart';
import '../voz/voz_arc.dart';

// Tokens visuais ARC Pocket AI 2.0
const Color _bgVisor = Color(0xFF0B1220);
const Color _bgRostoPuro = Color(0xFF070C16);
const Color _cardVisor = Color(0xFF162236);
const Color _bordaVisor = Color(0xFF23344D);
const Color _txtPri = Color(0xFFF1F5F9);
const Color _txtSec = Color(0xFF9CAFC6);
const Color _ciano = Color(0xFF39D5E8);
const Color _verde = Color(0xFF4ADE80);
const Color _ambar = Color(0xFFFBBF24);
const Color _erroCol = Color(0xFFFB7185);

enum _EstadoVisor { ocioso, ouvindoWake, escutando, pensando, falando, resposta, previa }

class ArcHomeTela extends ConsumerStatefulWidget {
  const ArcHomeTela({super.key, this.buscarClima = true});

  final bool buscarClima;

  @override
  ConsumerState<ArcHomeTela> createState() => _ArcHomeTelaState();
}

class _ArcHomeTelaState extends ConsumerState<ArcHomeTela> {
  int _aba = 1; // Ao deslizar para cima abre em Dados (ou ultima aba escolhida)
  int _periodoDados = 0; // 0: Hoje, 1: 7d, 2: 30d
  bool _painelAberto = false;
  bool _qrMostrarPareamento = false;
  _EstadoVisor _estado = _EstadoVisor.ouvindoWake;
  bool _pausaWake = false;
  bool _micBloqueado = false;
  bool _mudo = false;
  bool _piscando = false;
  bool _bocaFalandoAberta = false;
  Alignment _olhar = Alignment.center;
  String _parcial = '';
  ArcMensagem? _respostaAtual;
  ArcQr? _ultimoQr;
  double _dragDy = 0;

  ProvedorIaArc _provedor = ProvedorIaArc.local;
  String _apiKey = '';
  String _servidorUrl = '';
  String _nomePadraoAparelho = '';
  String _perfilVoz = 'auto';

  int _tempC = 26;
  String _climaDesc = 'Parcialmente nublado';
  DateTime _agora = DateTime.now();

  Timer? _piscaTimer;
  Timer? _fechaPiscaTimer;
  Timer? _olharTimer;
  Timer? _voltaOlharTimer;
  Timer? _bocaTimer;
  Timer? _relogioTimer;
  Timer? _retomarWakeTimer;
  Timer? _wakeDebounceTimer;
  Timer? _wakeCmdDebounceTimer;

  @override
  void initState() {
    super.initState();
    _carregarPrefs();

    _piscaTimer = Timer.periodic(const Duration(milliseconds: 3400), (_) {
      if (!mounted) return;
      setState(() => _piscando = true);
      _fechaPiscaTimer?.cancel();
      _fechaPiscaTimer = Timer(const Duration(milliseconds: 150), () {
        if (mounted) setState(() => _piscando = false);
      });
    });

    _olharTimer = Timer.periodic(const Duration(milliseconds: 6200), (_) {
      if (!mounted || _estado != _EstadoVisor.ouvindoWake) return;
      const alvos = [Alignment(-0.28, -0.06), Alignment(0.28, -0.04), Alignment(0.0, -0.14)];
      final idx = DateTime.now().second % alvos.length;
      setState(() => _olhar = alvos[idx]);
      _voltaOlharTimer?.cancel();
      _voltaOlharTimer = Timer(const Duration(milliseconds: 1100), () {
        if (mounted) setState(() => _olhar = Alignment.center);
      });
    });

    _bocaTimer = Timer.periodic(const Duration(milliseconds: 180), (_) {
      if (!mounted || _estado != _EstadoVisor.falando) return;
      setState(() => _bocaFalandoAberta = !_bocaFalandoAberta);
    });

    _relogioTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _agora = DateTime.now());
    });

    // Modo Alexa sempre ativo por padrao imediatamente na abertura
    if (vozArcDisponivel) {
      _iniciarEscutaWake(silencioso: true);
    }

    Future.microtask(() async {
      await _retomarSessao();
      if (widget.buscarClima) unawaited(_carregarClima());
    });
  }

  @override
  void dispose() {
    _piscaTimer?.cancel();
    _fechaPiscaTimer?.cancel();
    _olharTimer?.cancel();
    _voltaOlharTimer?.cancel();
    _bocaTimer?.cancel();
    _relogioTimer?.cancel();
    _retomarWakeTimer?.cancel();
    _wakeDebounceTimer?.cancel();
    _wakeCmdDebounceTimer?.cancel();
    pararPalavraChaveArc();
    pararComandoArc();
    pararFalaArc();
    super.dispose();
  }

  void _carregarPrefs() {
    _provedor = ProvedorIaArc.porNome(lerPrefArc('arc_provedor'));
    _apiKey = lerPrefArc('arc_api_key') ?? '';
    _servidorUrl = lerPrefArc('arc_servidor_url') ?? '';
    _nomePadraoAparelho = lerPrefArc('arc_nome_aparelho') ?? '';
    final pv = lerPrefArc('arc_perfil_voz');
    _perfilVoz = const {'auto', 'masculina', 'feminina'}.contains(pv) ? pv! : 'auto';
    _mudo = lerPrefArc('arc_mudo') == '1';
  }

  Future<void> _retomarSessao() async {
    try {
      final f = await ref.read(bancoEstoqueProvider).retomar();
      if (f != null && mounted) {
        ref.read(usuarioProvider.notifier).entrar(
              Usuario(nome: f.nome, cargo: f.cargo, modulos: const {ModuloId.almoxarifado}),
            );
      }
    } catch (_) {}
  }

  Future<void> _carregarClima() async {
    try {
      final resp = await http
          .get(
            Uri.parse(
              'https://api.open-meteo.com/v1/forecast?latitude=-21.2089&longitude=-50.4328&current=temperature_2m,weather_code&timezone=America%2FSao_Paulo',
            ),
          )
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final cur = (jsonDecode(resp.body) as Map<String, dynamic>)['current'] as Map<String, dynamic>?;
        final temp = cur?['temperature_2m'];
        final code = (cur?['weather_code'] as num?)?.toInt() ?? 2;
        if (temp != null && mounted) {
          setState(() {
            _tempC = (temp as num).round();
            _climaDesc = switch (code) {
              0 => 'Céu limpo',
              1 => 'Quase limpo',
              2 => 'Parcialmente nublado',
              3 => 'Nublado',
              51 || 53 || 55 => 'Garoa',
              61 || 63 || 65 || 80 || 81 => 'Chuva',
              95 => 'Trovoada',
              _ => 'Parcialmente nublado',
            };
          });
        }
      }
    } catch (_) {}
  }

  String? _nomeLogado() {
    final logado = ref.read(usuarioProvider)?.nome.trim();
    if (logado != null && logado.isNotEmpty) return logado;
    if (_nomePadraoAparelho.trim().isNotEmpty) return _nomePadraoAparelho.trim();
    return ref.read(bancoAtivoProvider) ? null : 'Gestor Demo';
  }

  String _horaFormatada() => '${_agora.hour.toString().padLeft(2, '0')}:${_agora.minute.toString().padLeft(2, '0')}';

  String? _tokenSupabaseAtual() {
    if (!ref.read(bancoAtivoProvider)) return null;
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  void _garantirEscutaAtivaSeBloqueada() {
    if (!vozArcDisponivel || !_micBloqueado) return;
    _iniciarEscutaWake(silencioso: false);
  }

  void _retomarWakeSeAtivo() {
    if (!vozArcDisponivel || _pausaWake || !mounted) return;
    if (_estado == _EstadoVisor.escutando || _estado == _EstadoVisor.pensando || _estado == _EstadoVisor.previa) {
      return;
    }
    _retomarWakeTimer?.cancel();
    _retomarWakeTimer = Timer(const Duration(milliseconds: 350), () {
      if (!_pausaWake && _estado != _EstadoVisor.escutando && _estado != _EstadoVisor.pensando && mounted) {
        _iniciarEscutaWake(silencioso: true);
      }
    });
  }

  void _iniciarEscutaWake({bool silencioso = false}) {
    final ok = escutarPalavraChaveArc(
      aoOuvir: (texto, finalizada) {
        final r = interpretarPalavraChaveArc(texto);
        if (!r.detectou) return;

        if (r.comando.isNotEmpty) {
          _wakeDebounceTimer?.cancel();
          if (mounted) setState(() => _parcial = r.comando);
          if (finalizada) {
            _wakeCmdDebounceTimer?.cancel();
            _dispararComandoWake(r.comando);
          } else {
            _wakeCmdDebounceTimer?.cancel();
            _wakeCmdDebounceTimer = Timer(const Duration(milliseconds: 1100), () {
              if (mounted && _estado != _EstadoVisor.pensando) {
                _dispararComandoWake(r.comando);
              }
            });
          }
          return;
        }

        _wakeCmdDebounceTimer?.cancel();
        if (finalizada) {
          _wakeDebounceTimer?.cancel();
          _acordarComArc();
        } else {
          _wakeDebounceTimer?.cancel();
          _wakeDebounceTimer = Timer(const Duration(milliseconds: 700), () {
            if (mounted && _estado != _EstadoVisor.escutando && _estado != _EstadoVisor.pensando) {
              _acordarComArc();
            }
          });
        }
      },
      aoErro: (msg) {
        if (!mounted) return;
        setState(() {
          _micBloqueado = true;
          _estado = _respostaAtual != null ? _EstadoVisor.resposta : _EstadoVisor.ocioso;
        });
      },
    );
    if (ok && mounted) {
      setState(() {
        _micBloqueado = false;
        if (_estado == _EstadoVisor.ocioso) _estado = _EstadoVisor.ouvindoWake;
      });
    }
  }

  void _dispararComandoWake(String comando) {
    _wakeDebounceTimer?.cancel();
    _wakeCmdDebounceTimer?.cancel();
    _pausaWake = true;
    pararPalavraChaveArc();
    unawaited(_processarPergunta(comando));
  }

  void _falarResposta(
    String texto, {
    String? audioBase64,
    String? audioMimeType,
    VoidCallback? aoTerminar,
  }) {
    if (_mudo) {
      aoTerminar?.call();
      return;
    }
    if (audioBase64 != null && audioBase64.isNotEmpty) {
      final ok = tocarAudioBase64Arc(audioMimeType ?? 'audio/mpeg', audioBase64, aoTerminar: aoTerminar);
      if (ok) return;
    }
    falarVozArc(texto, perfilVoz: _perfilVoz, aoTerminar: aoTerminar);
  }

  void _acordarComArc() {
    _wakeDebounceTimer?.cancel();
    _wakeCmdDebounceTimer?.cancel();
    _pausaWake = true;
    _retomarWakeTimer?.cancel();
    pararPalavraChaveArc();

    final usaIaExterna = iaExternaConfigurada(provedor: _provedor, apiKey: _apiKey, servidorUrl: _servidorUrl);
    if (!usaIaExterna) {
      final oi = saudacaoArc(_nomeLogado());
      setState(() {
        _painelAberto = false;
        _respostaAtual = null;
        _parcial = '';
        _estado = _EstadoVisor.falando;
      });
      _falarResposta(
        oi,
        aoTerminar: () {
          _pausaWake = false;
          if (mounted) _escutarPosSaudacao();
        },
      );
      return;
    }

    setState(() {
      _painelAberto = false;
      _respostaAtual = null;
      _parcial = '';
      _estado = _EstadoVisor.pensando;
    });
    unawaited(() async {
      final r = await responderComIaOuLocal(
        texto: 'Oi, ARC',
        provedor: _provedor,
        apiKey: _apiKey,
        servidorUrl: _servidorUrl,
        accessToken: _tokenSupabaseAtual(),
        nomeUsuario: _nomeLogado(),
        cadastros: ref.read(cadastrosProvider),
        motor: ref.read(motorProvider),
        alertas: ref.read(alertasProvider),
        requisicoes: ref.read(requisicoesEstoqueProvider),
        hoje: ref.read(hojeProvider),
      );
      if (!mounted) return;
      setState(() => _estado = _EstadoVisor.falando);
      _falarResposta(
        r.texto,
        audioBase64: r.audioBase64,
        audioMimeType: r.audioMimeType,
        aoTerminar: () {
          _pausaWake = false;
          if (mounted) _escutarPosSaudacao();
        },
      );
    }());
  }

  void _pararTudo() {
    _wakeDebounceTimer?.cancel();
    _wakeCmdDebounceTimer?.cancel();
    pararComandoArc();
    pararFalaArc();
    _pausaWake = false;
    setState(() {
      _parcial = '';
      _estado = _respostaAtual != null ? _EstadoVisor.resposta : _EstadoVisor.ouvindoWake;
    });
    _retomarWakeSeAtivo();
  }

  void _escutarPosSaudacao() {
    if (!vozArcDisponivel) return;
    _pausaWake = true;
    _retomarWakeTimer?.cancel();
    pararPalavraChaveArc();
    pararFalaArc();
    setState(() {
      _painelAberto = false;
      _estado = _EstadoVisor.escutando;
      _parcial = '';
    });

    escutarComandoArc(
      aoParcial: (p) {
        if (mounted) setState(() => _parcial = p);
      },
      aoTranscrever: (texto) {
        if (!mounted) return;
        _pausaWake = false;
        _parcial = '';
        final arc = interpretarPalavraChaveArc(texto);
        if (arc.detectou && arc.comando.isEmpty) {
          _acordarComArc();
          return;
        }
        unawaited(_processarPergunta(arc.detectou ? arc.comando : texto));
      },
      aoErro: (msg) {
        if (!mounted) return;
        _pausaWake = false;
        setState(() {
          _parcial = '';
          _micBloqueado = msg.toLowerCase().contains('permita') || msg.toLowerCase().contains('nenhum microfone');
          _estado = _respostaAtual != null ? _EstadoVisor.resposta : _EstadoVisor.ouvindoWake;
        });
        _retomarWakeSeAtivo();
      },
      aoTerminar: () {
        if (!mounted) return;
        _pausaWake = false;
        if (_estado == _EstadoVisor.escutando) {
          setState(() {
            _parcial = '';
            _estado = _respostaAtual != null ? _EstadoVisor.resposta : _EstadoVisor.ouvindoWake;
          });
          _retomarWakeSeAtivo();
        }
      },
    );
  }

  Future<void> _processarPergunta(String entrada) async {
    final clean = entrada.trim();
    if (clean.isEmpty) return;

    final wake = interpretarPalavraChaveArc(clean);
    if (wake.detectou && wake.comando.isEmpty) {
      _acordarComArc();
      return;
    }

    _wakeDebounceTimer?.cancel();
    _wakeCmdDebounceTimer?.cancel();
    _pausaWake = true;
    pararPalavraChaveArc();
    pararComandoArc();
    setState(() {
      _painelAberto = false;
      _parcial = '';
      _estado = _EstadoVisor.pensando;
    });

    final r = await responderComIaOuLocal(
      texto: clean,
      provedor: _provedor,
      apiKey: _apiKey,
      servidorUrl: _servidorUrl,
      accessToken: _tokenSupabaseAtual(),
      nomeUsuario: _nomeLogado(),
      cadastros: ref.read(cadastrosProvider),
      motor: ref.read(motorProvider),
      alertas: ref.read(alertasProvider),
      requisicoes: ref.read(requisicoesEstoqueProvider),
      hoje: ref.read(hojeProvider),
    );
    if (!mounted) return;

    final msg = ArcMensagem(
      minha: false,
      texto: r.texto,
      titulo: r.titulo,
      kpis: r.kpis,
      linhas: r.linhas,
      grafico: r.grafico,
      qr: r.qr,
      relatorio: r.relatorio,
      previa: r.previa,
      avisoContingencia: r.avisoContingencia,
      provedorUsado: r.provedorUsado,
    );

    setState(() {
      _respostaAtual = msg;
      if (msg.qr != null) {
        _ultimoQr = msg.qr;
        _qrMostrarPareamento = false;
      }
      _estado = msg.previa != null ? _EstadoVisor.previa : _EstadoVisor.resposta;
    });

    _pausaWake = false;
    _falarResposta(
      r.texto,
      audioBase64: r.audioBase64,
      audioMimeType: r.audioMimeType,
      aoTerminar: _retomarWakeSeAtivo,
    );
  }

  void _confirmarPrevia(ArcPreviaRequisicao prev) {
    try {
      final notif = ref.read(requisicoesEstoqueProvider.notifier);
      final RequisicaoEstoque criada;
      if (prev.tipo == TipoRequisicao.transferencia && prev.destinoCodigo != null) {
        criada = notif.pedirTransferencia(
          origem: prev.origemCodigo,
          destino: prev.destinoCodigo!,
          itens: [(item: prev.itemCodigo, quantidade: prev.quantidade)],
          observacao: 'Gerada via ARC Pocket AI 2.0',
        );
      } else {
        final pessoa = ref.read(empresasGrupoProvider).pessoasAtivas.firstOrNull;
        if (pessoa == null) {
          throw StateError('Nenhuma pessoa ativa no cadastro para vincular à retirada.');
        }
        criada = notif.pedirRetirada(
          local: prev.origemCodigo,
          pessoa: pessoa.codigo,
          itens: [(item: prev.itemCodigo, quantidade: prev.quantidade)],
          canal: CanalPedido.app,
        );
      }
      final msgOk = 'Requisição ${criada.codigo} gravada (${criada.situacao.rotulo}).';
      setState(() {
        _respostaAtual = ArcMensagem(minha: false, titulo: criada.codigo, texto: msgOk);
        _estado = _EstadoVisor.resposta;
      });
      _falarResposta(msgOk, aoTerminar: _retomarWakeSeAtivo);
    } catch (e) {
      final errTxt = e is StateError ? e.message : '$e';
      setState(() {
        _respostaAtual = ArcMensagem(minha: false, titulo: 'Não gravado', texto: errTxt);
        _estado = _EstadoVisor.resposta;
      });
    }
  }

  void _cancelarPrevia() {
    setState(() {
      _respostaAtual = const ArcMensagem(minha: false, titulo: 'Cancelado', texto: 'Operação cancelada.');
      _estado = _EstadoVisor.resposta;
    });
    _retomarWakeSeAtivo();
  }

  void _abrirConfigSheet() {
    final emailC = TextEditingController();
    final senhaC = TextEditingController();
    final textoC = TextEditingController();
    final chaveC = TextEditingController(text: _apiKey);
    final urlC = TextEditingController(text: _servidorUrl);
    final nomeAparelhoC = TextEditingController(text: _nomePadraoAparelho);
    var provTemp = _provedor;
    var vozTemp = _perfilVoz;
    var carregandoLogin = false;
    String? errLogin;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _bgVisor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('ARC Core 2.0 · Ajustes', style: TextStyle(color: _txtPri, fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: _txtSec)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: textoC,
                        style: const TextStyle(color: _txtPri, fontSize: 13),
                        decoration: _darkInput('Testar comando (ex.: Oi, ARC)...'),
                        onSubmitted: (v) {
                          if (v.trim().isEmpty) return;
                          Navigator.pop(ctx);
                          unawaited(_processarPergunta(v));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final v = textoC.text.trim();
                        if (v.isEmpty) return;
                        Navigator.pop(ctx);
                        unawaited(_processarPergunta(v));
                      },
                      child: const Text('Enviar'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(color: _bordaVisor),
                const SizedBox(height: 10),
                const Text('Gateway de Inteligência (IA)', style: TextStyle(color: _ciano, fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                DropdownButtonFormField<ProvedorIaArc>(
                  initialValue: provTemp,
                  dropdownColor: _cardVisor,
                  style: const TextStyle(color: _txtPri, fontSize: 13),
                  decoration: _darkInput('Motor de respostas'),
                  items: [
                    for (final p in ProvedorIaArc.values) DropdownMenuItem(value: p, child: Text(p.rotulo)),
                  ],
                  onChanged: (v) {
                    if (v != null) setSheet(() => provTemp = v);
                  },
                ),
                if (provTemp == ProvedorIaArc.muse ||
                    provTemp == ProvedorIaArc.claude ||
                    provTemp == ProvedorIaArc.groq ||
                    provTemp == ProvedorIaArc.gemini) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: chaveC,
                    obscureText: true,
                    style: const TextStyle(color: _txtPri, fontSize: 13),
                    decoration: _darkInput('Chave API de ${provTemp.name.toUpperCase()}'),
                  ),
                ],
                if (provTemp == ProvedorIaArc.servidor) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: urlC,
                    style: const TextStyle(color: _txtPri, fontSize: 13),
                    decoration: _darkInput('URL do servidor ARC Core (ex.: http://localhost:8000)'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: nomeAparelhoC,
                  style: const TextStyle(color: _txtPri, fontSize: 13),
                  decoration: _darkInput('Nome padrão no aparelho (ex.: Ruan)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: vozTemp,
                  dropdownColor: _cardVisor,
                  style: const TextStyle(color: _txtPri, fontSize: 13),
                  decoration: _darkInput('Voz do ARC'),
                  items: const [
                    DropdownMenuItem(value: 'auto', child: Text('Voz Neural Automática (PT-BR)')),
                    DropdownMenuItem(value: 'masculina', child: Text('Voz Masculina Neural (Antônio / Online)')),
                    DropdownMenuItem(value: 'feminina', child: Text('Voz Feminina Neural (Thalita / Francisca)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setSheet(() => vozTemp = v);
                  },
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _provedor = provTemp;
                      _apiKey = chaveC.text.trim();
                      _servidorUrl = urlC.text.trim();
                      _nomePadraoAparelho = nomeAparelhoC.text.trim();
                      _perfilVoz = vozTemp;
                    });
                    salvarPrefArc('arc_provedor', provTemp.name);
                    salvarPrefArc('arc_api_key', _apiKey);
                    salvarPrefArc('arc_servidor_url', _servidorUrl);
                    salvarPrefArc('arc_nome_aparelho', _nomePadraoAparelho);
                    salvarPrefArc('arc_perfil_voz', _perfilVoz);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Salvar configuração de IA e Voz'),
                ),
                const SizedBox(height: 16),
                const Divider(color: _bordaVisor),
                const SizedBox(height: 10),
                Text(
                  ref.read(bancoAtivoProvider) ? 'Logado no banco real: ${ref.read(usuarioProvider)?.nome ?? ''}' : 'Login no ArcSys (atual: Demonstração)',
                  style: const TextStyle(color: _ciano, fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailC,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(color: _txtPri, fontSize: 13),
                  decoration: _darkInput('E-mail do funcionário'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: senhaC,
                  obscureText: true,
                  style: const TextStyle(color: _txtPri, fontSize: 13),
                  decoration: _darkInput('Senha'),
                ),
                if (errLogin != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(errLogin!, style: const TextStyle(color: _erroCol, fontSize: 12)),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (ref.read(bancoAtivoProvider))
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            await ref.read(bancoEstoqueProvider).sair();
                            ref.read(usuarioProvider.notifier).sair();
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Usar Demo'),
                        ),
                      ),
                    if (ref.read(bancoAtivoProvider)) const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: carregandoLogin
                            ? null
                            : () async {
                                setSheet(() {
                                  carregandoLogin = true;
                                  errLogin = null;
                                });
                                try {
                                  final f = await ref.read(bancoEstoqueProvider).entrar(emailC.text, senhaC.text);
                                  ref.read(usuarioProvider.notifier).entrar(
                                        Usuario(nome: f.nome, cargo: f.cargo, modulos: const {ModuloId.almoxarifado}),
                                      );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                } catch (e) {
                                  setSheet(() {
                                    carregandoLogin = false;
                                    errLogin = e is StateError ? e.message : '$e';
                                  });
                                }
                              },
                        child: Text(carregandoLogin ? 'Entrando...' : 'Entrar no ArcSys'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _darkInput(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _txtSec, fontSize: 12),
        filled: true,
        fillColor: _cardVisor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _bordaVisor)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _bordaVisor)),
      );

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(usuarioProvider);
    final bancoAtivo = ref.watch(bancoAtivoProvider);
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final alertas = ref.watch(alertasProvider);
    final requisicoes = ref.watch(requisicoesEstoqueProvider);
    final hoje = ref.watch(hojeProvider);

    final nomeVisor = (usuario?.nome ?? (bancoAtivo ? 'Usuário' : 'Gestor Demo')).split(' ').first;
    final emBaixa = alertas.where((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo).length;
    final pendentes = requisicoes.where((r) => !r.situacao.encerrada).length;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _garantirEscutaAtivaSeBloqueada(),
      child: Scaffold(
        backgroundColor: const Color(0xFF060911),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B101B),
                      borderRadius: BorderRadius.circular(34),
                      border: Border.all(color: _bordaVisor, width: 2.5),
                      boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 36, offset: Offset(0, 16))],
                    ),
                    child: SizedBox(
                      width: 288,
                      height: 340.8,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) => _dragDy = 0,
                            onVerticalDragUpdate: (d) => _dragDy += d.delta.dy,
                            onVerticalDragEnd: (d) {
                              final v = d.primaryVelocity ?? 0;
                              if (!_painelAberto && (v < -120 || _dragDy < -24)) {
                                setState(() {
                                  _painelAberto = true;
                                  _aba = _aba == 0 ? 1 : _aba;
                                });
                              } else if (_painelAberto && (v > 120 || _dragDy > 24)) {
                                setState(() => _painelAberto = false);
                              } else if (!_painelAberto && _respostaAtual != null && _estado == _EstadoVisor.resposta && (v > 120 || _dragDy > 24)) {
                                setState(() {
                                  _respostaAtual = null;
                                  _estado = _EstadoVisor.ouvindoWake;
                                });
                              }
                            },
                            child: Container(
                              width: 240,
                              height: 284,
                              color: _bgRostoPuro,
                              child: _buildConteudo240x284(cad, motor, emBaixa, pendentes, nomeVisor, hoje, bancoAtivo),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Controles externos discretos (fora da tela fisica 240x284)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _mudo ? 'Ativar voz' : 'Silenciar voz',
                        onPressed: () {
                          setState(() => _mudo = !_mudo);
                          salvarPrefArc('arc_mudo', _mudo ? '1' : '');
                          if (_mudo) pararFalaArc();
                        },
                        icon: Icon(_mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: _txtSec.withValues(alpha: 0.65), size: 20),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Login, IA 2.0 e texto',
                        onPressed: _abrirConfigSheet,
                        icon: Icon(
                          Icons.tune_rounded,
                          size: 20,
                          color: _provedor != ProvedorIaArc.local ? _ciano : _txtSec.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConteudo240x284(
    Cadastros cad,
    MotorEstoque motor,
    int emBaixa,
    int pendentes,
    String nomeVisor,
    DateTime hoje,
    bool bancoAtivo,
  ) {
    // 1. Previa pendente de confirmacao
    if (_estado == _EstadoVisor.previa && _respostaAtual?.previa != null) {
      return Column(
        children: [
          _BarraStatus24px(
            hora: _horaFormatada(),
            online: bancoAtivo || _provedor == ProvedorIaArc.servidor || !_micBloqueado,
            micAtivo: !_micBloqueado,
            mudo: _mudo,
          ),
          Expanded(child: _buildConfirmacaoOverlay()),
        ],
      );
    }

    // 2. Painel completo revelado ao deslizar para cima
    if (_painelAberto) {
      return ColoredBox(
        color: _bgVisor,
        child: Column(
          children: [
            GestureDetector(
              onTap: () => setState(() => _painelAberto = false),
              child: _BarraStatus24px(
                hora: _horaFormatada(),
                online: bancoAtivo || _provedor == ProvedorIaArc.servidor || !_micBloqueado,
                micAtivo: !_micBloqueado,
                mudo: _mudo,
                mostrarFechar: true,
              ),
            ),
            SizedBox(
              height: 212,
              width: 240,
              child: _buildAba(cad, motor, emBaixa, pendentes, nomeVisor, hoje),
            ),
            _BarraAbas48px(
              aba: _aba,
              aoMudar: (i) => setState(() => _aba = i),
            ),
          ],
        ),
      );
    }

    // 3. Resposta de voz chegando na tela quando solicitada
    if (_estado == _EstadoVisor.resposta && _respostaAtual != null) {
      return ColoredBox(
        color: _bgVisor,
        child: Column(
          children: [
            _BarraStatus24px(
              hora: _horaFormatada(),
              online: bancoAtivo || _provedor == ProvedorIaArc.servidor || !_micBloqueado,
              micAtivo: !_micBloqueado,
              mudo: _mudo,
            ),
            Expanded(child: _buildCardResposta(_respostaAtual!)),
          ],
        ),
      );
    }

    // 4. Modo padrao: SOMENTE o rostinho animado (Alexa sempre escutando "ARC")
    return _TelaRostoPuro(
      key: const Key('arc_rosto_puro'),
      estado: _estado,
      piscando: _piscando,
      bocaAberta: _bocaFalandoAberta,
      olhar: _olhar,
      parcial: _parcial,
      micBloqueado: _micBloqueado,
      onLiberarMic: () => _iniciarEscutaWake(silencioso: false),
      onSubirPainel: () => setState(() {
        _painelAberto = true;
        _aba = _aba == 0 ? 1 : _aba;
      }),
    );
  }

  Widget _buildConfirmacaoOverlay() {
    final prev = _respostaAtual!.previa!;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _BadgeEstado(icone: Icons.verified_user_rounded, texto: 'Confirmar operação', cor: _ambar),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _cardVisor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _bordaVisor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(prev.resumo, style: const TextStyle(color: _txtPri, fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                for (final l in _respostaAtual!.linhas.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      children: [
                        Expanded(child: Text(l.titulo, style: const TextStyle(color: _txtSec, fontSize: 10.5))),
                        Text(l.detalhe, style: const TextStyle(color: _ciano, fontSize: 10.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: OutlinedButton(
                    onPressed: _cancelarPrevia,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _txtSec,
                      side: const BorderSide(color: _bordaVisor),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Cancelar', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: FilledButton(
                    onPressed: () => _confirmarPrevia(prev),
                    style: FilledButton.styleFrom(
                      backgroundColor: _verde,
                      foregroundColor: _bgVisor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Confirmar', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardResposta(ArcMensagem msg) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (msg.titulo ?? 'ARC').toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _ciano, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                  ),
                ),
                if (msg.avisoContingencia != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(color: _ambar.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
                    child: const Text('Conting.', style: TextStyle(color: _ambar, fontSize: 8.5, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (msg.kpis.isNotEmpty) ...[
                      Row(
                        children: [
                          for (final k in msg.kpis.take(2))
                            Expanded(
                              child: Container(
                                margin: const EdgeInsets.only(right: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                decoration: BoxDecoration(
                                  color: _cardVisor,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _bordaVisor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(k.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _txtPri, fontSize: 12, fontWeight: FontWeight.w800)),
                                    Text(k.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _txtSec, fontSize: 9)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(msg.texto, style: const TextStyle(color: _txtPri, fontSize: 12, height: 1.32)),
                    if (msg.qr != null) ...[
                      const SizedBox(height: 8),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                          child: QrImageView(data: msg.qr!.payload, size: 96, backgroundColor: Colors.white),
                        ),
                      ),
                    ] else if (msg.grafico != null && msg.grafico!.barras.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _MiniGraficoVisor(barras: msg.grafico!.barras),
                    ] else if (msg.linhas.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final l in msg.linhas.take(4))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            children: [
                              Expanded(child: Text(l.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _txtSec, fontSize: 10.5))),
                              const SizedBox(width: 4),
                              Text(l.detalhe, style: const TextStyle(color: _ciano, fontSize: 10.5, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            if (msg.relatorio != null) ...[
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 30,
                      child: FilledButton(
                        onPressed: () {
                          final rep = msg.relatorio!;
                          abrirPdfRelatorio(rep.titulo, rep.subtitulo, rep.colunas, rep.linhas, [for (final k in rep.kpis) (label: k.label, value: k.value)]);
                        },
                        style: FilledButton.styleFrom(backgroundColor: _ciano, foregroundColor: _bgVisor, padding: EdgeInsets.zero),
                        child: const Text('Baixar PDF', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: SizedBox(
                      height: 30,
                      child: OutlinedButton(
                        onPressed: () => baixarExcelCsv(msg.relatorio!.titulo, msg.relatorio!.colunas, msg.relatorio!.linhas),
                        style: OutlinedButton.styleFrom(foregroundColor: _txtPri, side: const BorderSide(color: _bordaVisor), padding: EdgeInsets.zero),
                        child: const Text('Excel', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
            ],
            Row(
              children: [
                const Expanded(
                  child: Text('Diga "ARC"...', style: TextStyle(color: _txtSec, fontSize: 10, fontWeight: FontWeight.w600)),
                ),
                if (_estado == _EstadoVisor.falando) ...[
                  SizedBox(
                    height: 28,
                    child: OutlinedButton(
                      onPressed: _pararTudo,
                      style: OutlinedButton.styleFrom(foregroundColor: _erroCol, side: const BorderSide(color: _erroCol), padding: const EdgeInsets.symmetric(horizontal: 10)),
                      child: const Text('Parar', style: TextStyle(fontSize: 10)),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                SizedBox(
                  height: 28,
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _respostaAtual = null;
                      _estado = _EstadoVisor.ouvindoWake;
                    }),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _ciano,
                      side: const BorderSide(color: _bordaVisor),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('Rosto', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  Widget _buildAba(
    Cadastros cad,
    MotorEstoque motor,
    int emBaixa,
    int pendentes,
    String nomeVisor,
    DateTime hoje,
  ) {
    switch (_aba) {
      case 1:
        return _buildAbaDados(cad, motor, emBaixa, pendentes, hoje);
      case 2:
        return _buildAbaQr(nomeVisor);
      case 3:
        return _buildAbaMenu();
      case 0:
      default:
        return _buildAbaArcResumo(nomeVisor);
    }
  }

  Widget _buildAbaArcResumo(String nomeVisor) {
    if (_respostaAtual != null) {
      return _buildCardResposta(_respostaAtual!);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Olá, $nomeVisor', style: const TextStyle(color: _txtSec, fontSize: 11, fontWeight: FontWeight.w700)),
              _BadgeEstado(
                icone: _micBloqueado ? Icons.mic_off_rounded : Icons.hearing_rounded,
                texto: _micBloqueado ? 'Liberar mic' : 'Ouvindo ARC',
                cor: _micBloqueado ? _ambar : _verde,
              ),
            ],
          ),
          _OlhosBocaWidget(
            cor: _ciano,
            piscando: _piscando,
            olhar: _olhar,
            bocaModo: _BocaModo.sorriso,
            larguraOlho: 22,
            alturaOlho: 30,
            espacoOlhos: 34,
          ),
          SizedBox(
            height: 30,
            child: OutlinedButton(
              onPressed: () => setState(() => _painelAberto = false),
              style: OutlinedButton.styleFrom(
                foregroundColor: _ciano,
                side: const BorderSide(color: _bordaVisor),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('Só rosto', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAbaDados(
    Cadastros cad,
    MotorEstoque motor,
    int emBaixa,
    int pendentes,
    DateTime hoje,
  ) {
    final diasJanela = switch (_periodoDados) {
      1 => 7,
      2 => 30,
      _ => 0,
    };
    final corte = diasJanela == 0
        ? DateTime(hoje.year, hoje.month, hoje.day)
        : DateTime(hoje.year, hoje.month, hoje.day).subtract(Duration(days: diasJanela - 1));

    var entradas = 0;
    var saidas = 0;
    var transferencias = 0;
    for (final m in motor.movimentos) {
      if (m.quando.isBefore(corte)) continue;
      if (m.tipo == TipoMovimento.entrada) {
        entradas++;
      } else if (m.tipo.consome) {
        saidas++;
      } else if (m.tipo == TipoMovimento.transferencia) {
        transferencias++;
      }
    }

    final top = [...cad.itens.where((i) => i.ativo)]..sort((a, b) => motor.saldoItem(b.codigo).compareTo(motor.saldoItem(a.codigo)));
    final barras = [
      for (final it in top.take(4))
        ArcBarra(
          label: it.descricao,
          value: motor.saldoItem(it.codigo),
          displayValue: '${Formato.quantidade(motor.saldoItem(it.codigo))} ${it.unidade}',
          emphasis: motor.saldoItem(it.codigo) <= 0 ? 'danger' : (it.minimo > 0 && motor.saldoItem(it.codigo) < it.minimo ? 'warn' : 'ok'),
        ),
    ];

    const periodos = ['Hoje', '7d', '30d'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Valor em estoque', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _txtSec, fontSize: 10, fontWeight: FontWeight.w700)),
              ),
              for (var i = 0; i < periodos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 3),
                  child: InkWell(
                    onTap: () => setState(() => _periodoDados = i),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _periodoDados == i ? _ciano.withValues(alpha: 0.18) : _cardVisor,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _periodoDados == i ? _ciano : _bordaVisor),
                      ),
                      child: Text(
                        periodos[i],
                        style: TextStyle(color: _periodoDados == i ? _ciano : _txtSec, fontSize: 9, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(color: _cardVisor, borderRadius: BorderRadius.circular(8), border: Border.all(color: _bordaVisor)),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    Formato.moeda(motor.valorTotal),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _txtPri, fontSize: 13, fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(width: 6),
                Text('$pendentes req.', style: const TextStyle(color: _txtSec, fontSize: 9.5, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              _KpiMini240(label: 'Entradas', valor: '$entradas', cor: _verde),
              const SizedBox(width: 4),
              _KpiMini240(label: 'Saídas', valor: '$saidas', cor: _ciano),
              const SizedBox(width: 4),
              _KpiMini240(label: 'Transf.', valor: '$transferencias', cor: _txtPri),
              const SizedBox(width: 4),
              _KpiMini240(label: 'Críticos', valor: '$emBaixa', cor: emBaixa > 0 ? _ambar : _verde),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(child: _MiniGraficoVisor(barras: barras)),
          ),
        ],
      ),
    );
  }

  Widget _buildAbaQr(String nomeVisor) {
    final qr = (!_qrMostrarPareamento && _ultimoQr != null)
        ? _ultimoQr!
        : ArcQr(
            titulo: 'Portal ARC · $nomeVisor',
            subtitulo: 'Use a câmera do celular para parear ou abrir',
            payload: 'https://arc-pocket-ai.web.app',
            codigo: 'ARC-240',
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  qr.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _txtPri, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
              if (_ultimoQr != null)
                InkWell(
                  onTap: () => setState(() => _qrMostrarPareamento = !_qrMostrarPareamento),
                  child: Text(
                    _qrMostrarPareamento ? 'Último QR' : 'Parear',
                    style: const TextStyle(color: _ciano, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                child: QrImageView(
                  data: qr.payload,
                  size: 122,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
                  dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${qr.codigo ?? "QR"} · ${qr.subtitulo}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _txtSec, fontSize: 9.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildAbaMenu() {
    final acoes = [
      ('PDF Transf.', Icons.picture_as_pdf_rounded, () => unawaited(_processarPergunta('Gerar relatório em PDF das transferências'))),
      ('PDF Baixa', Icons.warning_amber_rounded, () => unawaited(_processarPergunta('Gerar relatório em PDF dos materiais em baixa'))),
      ('Cotação', Icons.shopping_cart_checkout_rounded, () => unawaited(_processarPergunta('Qual material está em baixa no momento e precisa de cotação?'))),
      ('Saídas hoje', Icons.output_rounded, () => unawaited(_processarPergunta('Quantas luvas saíram hoje do estoque? Foram dadas baixas?'))),
      (_mudo ? 'Sem voz' : 'Com voz', _mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, () {
        setState(() => _mudo = !_mudo);
        salvarPrefArc('arc_mudo', _mudo ? '1' : '');
        if (_mudo) pararFalaArc();
      }),
      ('IA / Login', Icons.tune_rounded, _abrirConfigSheet),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
              childAspectRatio: 2.55,
              children: [
                for (final a in acoes)
                  InkWell(
                    onTap: a.$3,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: _cardVisor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _bordaVisor),
                      ),
                      child: Row(
                        children: [
                          Icon(a.$2, color: _ciano, size: 14),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              a.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _txtPri, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: _cardVisor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _bordaVisor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Hardware · ESP32-S3', style: TextStyle(color: _ciano, fontSize: 9.5, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '$_tempC°C · $_climaDesc',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _txtSec, fontSize: 8.8, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'ESP32-S3-Touch-LCD-1.83 · 240×284 · ES8311/ES7210 · Sem NFC',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _txtSec, fontSize: 8.8, height: 1.25),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _BocaModo { sorriso, atenta, falando, pensando }

class _TelaRostoPuro extends StatelessWidget {
  const _TelaRostoPuro({
    super.key,
    required this.estado,
    required this.piscando,
    required this.bocaAberta,
    required this.olhar,
    required this.parcial,
    required this.micBloqueado,
    required this.onLiberarMic,
    required this.onSubirPainel,
  });

  final _EstadoVisor estado;
  final bool piscando;
  final bool bocaAberta;
  final Alignment olhar;
  final String parcial;
  final bool micBloqueado;
  final VoidCallback onLiberarMic;
  final VoidCallback onSubirPainel;

  @override
  Widget build(BuildContext context) {
    final cor = switch (estado) {
      _EstadoVisor.escutando => _verde,
      _EstadoVisor.pensando => _ambar,
      _ => _ciano,
    };
    final bocaModo = switch (estado) {
      _EstadoVisor.escutando => _BocaModo.atenta,
      _EstadoVisor.pensando => _BocaModo.pensando,
      _EstadoVisor.falando => bocaAberta ? _BocaModo.falando : _BocaModo.atenta,
      _ => _BocaModo.sorriso,
    };
    final olhoAlvo = estado == _EstadoVisor.pensando ? const Alignment(0.35, -0.25) : olhar;

    return ColoredBox(
      color: _bgRostoPuro,
      child: Stack(
        children: [
        Center(
          child: _OlhosBocaWidget(
            cor: cor,
            piscando: piscando && estado != _EstadoVisor.escutando,
            olhar: olhoAlvo,
            bocaModo: bocaModo,
            larguraOlho: estado == _EstadoVisor.escutando ? 36 : 32,
            alturaOlho: estado == _EstadoVisor.escutando ? 46 : 42,
            espacoOlhos: 44,
          ),
        ),
        if (parcial.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Text(
              parcial,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _txtPri.withValues(alpha: 0.78), fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          )
        else if (micBloqueado)
          Positioned(
            left: 24,
            right: 24,
            bottom: 22,
            child: GestureDetector(
              onTap: onLiberarMic,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _ambar.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _ambar.withValues(alpha: 0.4)),
                ),
                child: const Text(
                  'Toque para liberar mic',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _ambar, fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        // Tracinho discreto na borda inferior (arraste para cima ou toque no desktop)
        Positioned(
          left: 0,
          right: 0,
          bottom: 4,
          child: Center(
            child: GestureDetector(
              key: const Key('arc_grabber_subir'),
              behavior: HitTestBehavior.opaque,
              onTap: onSubirPainel,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
                child: Container(
                  width: 32,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFF334155),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
      ),
    );
  }
}

class _OlhosBocaWidget extends StatelessWidget {
  const _OlhosBocaWidget({
    required this.cor,
    required this.piscando,
    required this.olhar,
    required this.bocaModo,
    required this.larguraOlho,
    required this.alturaOlho,
    required this.espacoOlhos,
  });

  final Color cor;
  final bool piscando;
  final Alignment olhar;
  final _BocaModo bocaModo;
  final double larguraOlho;
  final double alturaOlho;
  final double espacoOlhos;

  @override
  Widget build(BuildContext context) => AnimatedAlign(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment(olhar.x * 0.25, olhar.y * 0.25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _OlhoWidget(cor: cor, piscando: piscando, largura: larguraOlho, altura: alturaOlho),
                SizedBox(width: espacoOlhos),
                _OlhoWidget(cor: cor, piscando: piscando, largura: larguraOlho, altura: alturaOlho),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 54,
              height: 16,
              child: CustomPaint(painter: _BocaExpressivaPainter(cor: cor, modo: bocaModo)),
            ),
          ],
        ),
      );
}

class _OlhoWidget extends StatelessWidget {
  const _OlhoWidget({
    required this.cor,
    required this.piscando,
    required this.largura,
    required this.altura,
  });

  final Color cor;
  final bool piscando;
  final double largura;
  final double altura;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        width: largura,
        height: piscando ? 4 : altura,
        decoration: BoxDecoration(
          color: cor,
          borderRadius: BorderRadius.circular(largura / 2),
          boxShadow: [BoxShadow(color: cor.withValues(alpha: 0.48), blurRadius: 16, spreadRadius: 1)],
        ),
      );
}

class _BocaExpressivaPainter extends CustomPainter {
  const _BocaExpressivaPainter({required this.cor, required this.modo});

  final Color cor;
  final _BocaModo modo;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    switch (modo) {
      case _BocaModo.sorriso:
        final path = Path()
          ..moveTo(6, 4)
          ..quadraticBezierTo(size.width / 2, size.height + 2, size.width - 6, 4);
        canvas.drawPath(path, p);
        break;
      case _BocaModo.atenta:
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(size.width / 2, size.height / 2), width: 18, height: 8),
          const Radius.circular(4),
        );
        canvas.drawRRect(rect, p);
        break;
      case _BocaModo.falando:
        final fill = Paint()
          ..color = cor
          ..style = PaintingStyle.fill;
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(size.width / 2, size.height / 2), width: 22, height: 13),
          const Radius.circular(6),
        );
        canvas.drawRRect(rect, fill);
        break;
      case _BocaModo.pensando:
        final path = Path();
        for (var x = 8.0; x <= size.width - 8; x += 2.0) {
          final y = size.height / 2 + math.sin((x - 8) * 0.25) * 2.5;
          if (x == 8.0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(path, p);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _BocaExpressivaPainter old) => old.cor != cor || old.modo != modo;
}

class _BarraStatus24px extends StatelessWidget {
  const _BarraStatus24px({
    required this.hora,
    required this.online,
    required this.micAtivo,
    required this.mudo,
    this.mostrarFechar = false,
  });

  final String hora;
  final bool online;
  final bool micAtivo;
  final bool mudo;
  final bool mostrarFechar;

  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        color: const Color(0xFF09101C),
        child: Row(
          children: [
            Text(hora, style: const TextStyle(color: _txtPri, fontSize: 10.5, fontWeight: FontWeight.w800)),
            if (mostrarFechar) ...[
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: _txtSec),
            ],
            const Spacer(),
            if (micAtivo)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.mic_rounded, size: 12, color: _verde),
              ),
            if (mudo)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.volume_off_rounded, size: 12, color: _ambar),
              ),
            Icon(online ? Icons.wifi_rounded : Icons.wifi_off_rounded, size: 12, color: online ? _ciano : _ambar),
            const SizedBox(width: 6),
            const Icon(Icons.battery_full_rounded, size: 13, color: _verde),
          ],
        ),
      );
}

class _BarraAbas48px extends StatelessWidget {
  const _BarraAbas48px({required this.aba, required this.aoMudar});

  final int aba;
  final ValueChanged<int> aoMudar;

  @override
  Widget build(BuildContext context) {
    const itens = [
      (Icons.smart_toy_rounded, 'ARC'),
      (Icons.bar_chart_rounded, 'Dados'),
      (Icons.qr_code_2_rounded, 'QR'),
      (Icons.grid_view_rounded, 'Menu'),
    ];
    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: Color(0xFF09101C),
        border: Border(top: BorderSide(color: _bordaVisor, width: 1)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < itens.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => aoMudar(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(itens[i].$1, size: 17, color: aba == i ? _ciano : _txtSec),
                    const SizedBox(height: 2),
                    Text(
                      itens[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        height: 1.05,
                        fontWeight: aba == i ? FontWeight.w800 : FontWeight.w600,
                        color: aba == i ? _ciano : _txtSec,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BadgeEstado extends StatelessWidget {
  const _BadgeEstado({required this.icone, required this.texto, required this.cor});

  final IconData icone;
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cor.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone, size: 11, color: cor),
            const SizedBox(width: 4),
            Text(texto, style: TextStyle(color: cor, fontSize: 9.5, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

class _KpiMini240 extends StatelessWidget {
  const _KpiMini240({required this.label, required this.valor, required this.cor});

  final String label;
  final String valor;
  final Color cor;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          decoration: BoxDecoration(
            color: _cardVisor,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: _bordaVisor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(valor, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w900)),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _txtSec, fontSize: 8.5)),
            ],
          ),
        ),
      );
}

class _MiniGraficoVisor extends StatelessWidget {
  const _MiniGraficoVisor({required this.barras});
  final List<ArcBarra> barras;

  @override
  Widget build(BuildContext context) {
    final maxV = barras.fold<double>(1, (m, b) => b.value > m ? b.value : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in barras.take(4))
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(b.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _txtSec, fontSize: 9.5))),
                    Text(b.displayValue, style: const TextStyle(color: _txtPri, fontSize: 9.5, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    value: (b.value / maxV).clamp(0.05, 1.0),
                    backgroundColor: _cardVisor,
                    color: b.emphasis == 'danger' ? _erroCol : (b.emphasis == 'warn' ? _ambar : _ciano),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
