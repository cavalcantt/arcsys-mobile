import 'dart:async';
import 'dart:convert';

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

// Tokens visuais ARC Pocket AI 2.0 (Secao 7 de ARC_2_Especificacao.md)
const Color _bgVisor = Color(0xFF0B1220);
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
  int _aba = 0; // 0: ARC, 1: Dados, 2: QR, 3: Menu
  int _periodoDados = 0; // 0: Hoje, 1: 7d, 2: 30d
  bool _qrMostrarPareamento = false;
  _EstadoVisor _estado = _EstadoVisor.ocioso;
  bool _modoArcAutomatico = false;
  bool _pausaWake = false;
  bool _mudo = false;
  bool _piscando = false;
  String _parcial = '';
  ArcMensagem? _respostaAtual;
  ArcQr? _ultimoQr;
  String? _erro;

  ProvedorIaArc _provedor = ProvedorIaArc.local;
  String _apiKey = '';
  String _servidorUrl = '';

  int _tempC = 26;
  String _climaDesc = 'Parcialmente nublado';
  DateTime _agora = DateTime.now();

  Timer? _piscaTimer;
  Timer? _fechaPiscaTimer;
  Timer? _relogioTimer;
  Timer? _retomarWakeTimer;

  @override
  void initState() {
    super.initState();
    _carregarPrefs();
    _piscaTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!mounted) return;
      setState(() => _piscando = true);
      _fechaPiscaTimer?.cancel();
      _fechaPiscaTimer = Timer(const Duration(milliseconds: 160), () {
        if (mounted) setState(() => _piscando = false);
      });
    });
    _relogioTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _agora = DateTime.now());
    });
    Future.microtask(() async {
      await _retomarSessao();
      if (widget.buscarClima) unawaited(_carregarClima());
      if (vozArcDisponivel && mounted) {
        _ligarModoArcAutomatico(silencioso: true);
      }
    });
  }

  @override
  void dispose() {
    _piscaTimer?.cancel();
    _fechaPiscaTimer?.cancel();
    _relogioTimer?.cancel();
    _retomarWakeTimer?.cancel();
    pararPalavraChaveArc();
    pararComandoArc();
    pararFalaArc();
    super.dispose();
  }

  void _carregarPrefs() {
    _provedor = ProvedorIaArc.porNome(lerPrefArc('arc_provedor'));
    _apiKey = lerPrefArc('arc_api_key') ?? '';
    _servidorUrl = lerPrefArc('arc_servidor_url') ?? '';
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

  String? _nomeLogado() => ref.read(usuarioProvider)?.nome ?? (ref.read(bancoAtivoProvider) ? null : 'Gestor Demo');

  String _horaFormatada() => '${_agora.hour.toString().padLeft(2, '0')}:${_agora.minute.toString().padLeft(2, '0')}';

  String? _tokenSupabaseAtual() {
    if (!ref.read(bancoAtivoProvider)) return null;
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  void _retomarWakeSeAtivo() {
    if (!_modoArcAutomatico || _pausaWake || !mounted) return;
    if (_estado == _EstadoVisor.escutando || _estado == _EstadoVisor.pensando || _estado == _EstadoVisor.previa) {
      return;
    }
    _retomarWakeTimer?.cancel();
    _retomarWakeTimer = Timer(const Duration(milliseconds: 450), () {
      if (_modoArcAutomatico && !_pausaWake && _estado != _EstadoVisor.escutando && _estado != _EstadoVisor.pensando && mounted) {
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
          if (!finalizada) return;
          _pausaWake = true;
          pararPalavraChaveArc();
          unawaited(_processarPergunta(r.comando));
          return;
        }
        _acordarComArc();
      },
      aoErro: (msg) {
        if (!mounted) return;
        setState(() {
          _modoArcAutomatico = false;
          _estado = _respostaAtual != null ? _EstadoVisor.resposta : _EstadoVisor.ocioso;
          _erro = silencioso ? null : msg;
        });
      },
    );
    if (ok && mounted) {
      setState(() {
        _modoArcAutomatico = true;
        if (_estado == _EstadoVisor.ocioso) _estado = _EstadoVisor.ouvindoWake;
      });
    }
  }

  void _ligarModoArcAutomatico({bool silencioso = false}) {
    if (!vozArcDisponivel) {
      if (!silencioso) setState(() => _erro = 'Voz "Oi, ARC" precisa de Chrome ou Edge.');
      return;
    }
    _pausaWake = false;
    _iniciarEscutaWake(silencioso: silencioso);
  }

  void _alternarModoArc() {
    if (_modoArcAutomatico) {
      _retomarWakeTimer?.cancel();
      _pausaWake = false;
      pararPalavraChaveArc();
      setState(() {
        _modoArcAutomatico = false;
        if (_estado == _EstadoVisor.ouvindoWake) _estado = _EstadoVisor.ocioso;
      });
      return;
    }
    pararComandoArc();
    pararFalaArc();
    setState(() => _erro = null);
    _ligarModoArcAutomatico(silencioso: false);
  }

  void _acordarComArc() {
    _pausaWake = true;
    _retomarWakeTimer?.cancel();
    pararPalavraChaveArc();
    final oi = saudacaoArc(_nomeLogado());
    setState(() {
      _aba = 0;
      _estado = _EstadoVisor.falando;
      _erro = null;
      _respostaAtual = ArcMensagem(minha: false, texto: oi, titulo: 'ARC ativo');
    });
    if (!_mudo) {
      falarVozArc(
        oi,
        aoTerminar: () {
          _pausaWake = false;
          if (mounted) _tocarParaFalar();
        },
      );
    } else {
      _pausaWake = false;
      _tocarParaFalar();
    }
  }

  void _tocarRostoOuMic() {
    if (!_modoArcAutomatico && vozArcDisponivel) {
      _modoArcAutomatico = true;
    }
    _tocarParaFalar();
  }

  void _pararTudo() {
    pararComandoArc();
    pararFalaArc();
    _pausaWake = false;
    setState(() {
      _parcial = '';
      _estado = _respostaAtual != null
          ? _EstadoVisor.resposta
          : (_modoArcAutomatico ? _EstadoVisor.ouvindoWake : _EstadoVisor.ocioso);
    });
    _retomarWakeSeAtivo();
  }

  void _tocarParaFalar() {
    if (!vozArcDisponivel) {
      _abrirConfigSheet();
      return;
    }
    if (_estado == _EstadoVisor.escutando || _estado == _EstadoVisor.falando) {
      _pararTudo();
      return;
    }

    _pausaWake = true;
    _retomarWakeTimer?.cancel();
    pararPalavraChaveArc();
    pararFalaArc();
    setState(() {
      _aba = 0;
      _estado = _EstadoVisor.escutando;
      _parcial = '';
      _erro = null;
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
          _erro = msg;
          _estado = _modoArcAutomatico ? _EstadoVisor.ouvindoWake : _EstadoVisor.ocioso;
        });
        _retomarWakeSeAtivo();
      },
      aoTerminar: () {
        if (!mounted) return;
        _pausaWake = false;
        if (_estado == _EstadoVisor.escutando) {
          setState(() {
            _parcial = '';
            _estado = _respostaAtual != null
                ? _EstadoVisor.resposta
                : (_modoArcAutomatico ? _EstadoVisor.ouvindoWake : _EstadoVisor.ocioso);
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

    _pausaWake = true;
    pararPalavraChaveArc();
    pararComandoArc();
    setState(() {
      _aba = 0;
      _estado = _EstadoVisor.pensando;
      _erro = null;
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
    if (!_mudo) {
      falarVozArc(r.texto, aoTerminar: _retomarWakeSeAtivo);
    } else {
      _retomarWakeSeAtivo();
    }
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
      if (!_mudo) falarVozArc(msgOk, aoTerminar: _retomarWakeSeAtivo);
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
  }

  void _abrirConfigSheet() {
    final emailC = TextEditingController();
    final senhaC = TextEditingController();
    final textoC = TextEditingController();
    final chaveC = TextEditingController(text: _apiKey);
    final urlC = TextEditingController(text: _servidorUrl);
    var provTemp = _provedor;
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
                        decoration: _darkInput('Perguntar por texto (ex.: Oi, ARC)...'),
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
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _provedor = provTemp;
                      _apiKey = chaveC.text.trim();
                      _servidorUrl = urlC.text.trim();
                    });
                    salvarPrefArc('arc_provedor', provTemp.name);
                    salvarPrefArc('arc_api_key', _apiKey);
                    salvarPrefArc('arc_servidor_url', _servidorUrl);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Salvar configuração de IA'),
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

    final modalCheia =
        _estado == _EstadoVisor.escutando || _estado == _EstadoVisor.pensando || (_estado == _EstadoVisor.previa && _respostaAtual?.previa != null);

    return Scaffold(
      backgroundColor: const Color(0xFF060911),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Carcaça exclusiva 240 x 284 (Waveshare ESP32-S3-Touch-LCD-1.83)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1626),
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(color: _bordaVisor, width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 36, offset: Offset(0, 16))],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 288,
                        height: 340.8,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              width: 240,
                              height: 284,
                              color: _bgVisor,
                              child: Column(
                                children: [
                                  _BarraStatus24px(
                                    hora: _horaFormatada(),
                                    online: bancoAtivo || _provedor == ProvedorIaArc.servidor || _modoArcAutomatico,
                                    micAtivo: _modoArcAutomatico || _estado == _EstadoVisor.escutando,
                                    mudo: _mudo,
                                  ),
                                  if (modalCheia)
                                    Expanded(child: _buildOverlay(context))
                                  else ...[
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
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _modoArcAutomatico ? _ciano : (bancoAtivo ? _verde : _ambar),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'ARC 2.0 · ESP32-S3 240×284 · $nomeVisor',
                            style: const TextStyle(color: _txtSec, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Controles externos discretos fora da tela fisica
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
                      icon: Icon(_mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: _txtSec),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Login, IA 2.0 e texto',
                      onPressed: _abrirConfigSheet,
                      icon: Icon(
                        Icons.tune_rounded,
                        color: _provedor != ProvedorIaArc.local ? _ciano : _txtSec,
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

  Widget _buildOverlay(BuildContext context) {
    if (_estado == _EstadoVisor.escutando) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const _BadgeEstado(icone: Icons.mic_rounded, texto: 'Ouvindo', cor: _erroCol),
            InkWell(
              onTap: _pararTudo,
              borderRadius: BorderRadius.circular(22),
              child: const _RostoRoboVisor(corOlho: _erroCol, piscando: false),
            ),
            Text(
              _parcial.isNotEmpty ? _parcial : 'Pode falar agora...',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _txtPri, fontSize: 11, fontWeight: FontWeight.w600),
            ),
            SizedBox(
              width: double.infinity,
              height: 36,
              child: OutlinedButton.icon(
                onPressed: _pararTudo,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _erroCol,
                  side: const BorderSide(color: _erroCol),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.stop_rounded, size: 16),
                label: const Text('Parar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      );
    }

    if (_estado == _EstadoVisor.pensando) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const _BadgeEstado(icone: Icons.sync_rounded, texto: 'Pensando', cor: _ambar),
            const SizedBox(height: 14),
            const _RostoRoboVisor(corOlho: _ambar, piscando: true),
            const SizedBox(height: 14),
            Text(
              _provedor == ProvedorIaArc.local ? 'Consultando ArcSys...' : 'Consultando ${_provedor.name.toUpperCase()}...',
              style: const TextStyle(color: _txtPri, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
    }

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
        return _buildAbaArc(nomeVisor);
    }
  }

  Widget _buildAbaArc(String nomeVisor) {
    if (_respostaAtual != null && (_estado == _EstadoVisor.resposta || _estado == _EstadoVisor.falando)) {
      final msg = _respostaAtual!;
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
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
            const SizedBox(height: 5),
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
                    Text(msg.texto, style: const TextStyle(color: _txtPri, fontSize: 12, height: 1.3)),
                    if (msg.qr != null) ...[
                      const SizedBox(height: 8),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                          child: QrImageView(data: msg.qr!.payload, size: 84, backgroundColor: Colors.white),
                        ),
                      ),
                    ] else if (msg.grafico != null && msg.grafico!.barras.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _MiniGraficoVisor(barras: msg.grafico!.barras),
                    ] else if (msg.linhas.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      for (final l in msg.linhas.take(3))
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
            const SizedBox(height: 4),
            if (msg.relatorio != null) ...[
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 28,
                      child: FilledButton(
                        onPressed: () {
                          final rep = msg.relatorio!;
                          abrirPdfRelatorio(rep.titulo, rep.subtitulo, rep.colunas, rep.linhas, [for (final k in rep.kpis) (label: k.label, value: k.value)]);
                        },
                        style: FilledButton.styleFrom(backgroundColor: _ciano, foregroundColor: _bgVisor, padding: EdgeInsets.zero),
                        child: const Text('Baixar PDF', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: SizedBox(
                      height: 28,
                      child: OutlinedButton(
                        onPressed: () => baixarExcelCsv(msg.relatorio!.titulo, msg.relatorio!.colunas, msg.relatorio!.linhas),
                        style: OutlinedButton.styleFrom(foregroundColor: _txtPri, side: const BorderSide(color: _bordaVisor), padding: EdgeInsets.zero),
                        child: const Text('Excel', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 30,
                    child: FilledButton.icon(
                      onPressed: _tocarParaFalar,
                      style: FilledButton.styleFrom(backgroundColor: _cardVisor, foregroundColor: _ciano, padding: EdgeInsets.zero),
                      icon: Icon(_estado == _EstadoVisor.falando ? Icons.stop_rounded : Icons.mic_rounded, size: 14),
                      label: Text(_estado == _EstadoVisor.falando ? 'Parar' : 'Falar', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                SizedBox(
                  height: 30,
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _respostaAtual = null;
                      _estado = _modoArcAutomatico ? _EstadoVisor.ouvindoWake : _EstadoVisor.ocioso;
                    }),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _txtSec,
                      side: const BorderSide(color: _bordaVisor),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('Robô', style: TextStyle(fontSize: 10.5)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final corEstado = _erro != null ? _erroCol : (_modoArcAutomatico ? _verde : _ciano);
    final labelEstado = _erro != null ? 'Erro' : (_modoArcAutomatico ? 'Ouvindo ARC' : 'Pronto');
    final iconeEstado = _erro != null ? Icons.error_outline_rounded : (_modoArcAutomatico ? Icons.hearing_rounded : Icons.check_circle_outline_rounded);

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Olá, $nomeVisor',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _txtSec, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              InkWell(
                onTap: _alternarModoArc,
                borderRadius: BorderRadius.circular(10),
                child: _BadgeEstado(icone: iconeEstado, texto: labelEstado, cor: corEstado),
              ),
            ],
          ),
          InkWell(
            onTap: _tocarRostoOuMic,
            borderRadius: BorderRadius.circular(22),
            child: _RostoRoboVisor(corOlho: _ciano, piscando: _piscando),
          ),
          SizedBox(
            width: double.infinity,
            height: 36,
            child: FilledButton.icon(
              onPressed: _tocarRostoOuMic,
              style: FilledButton.styleFrom(
                backgroundColor: _cardVisor,
                foregroundColor: _ciano,
                side: const BorderSide(color: _bordaVisor),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              icon: const Icon(Icons.mic_rounded, size: 16),
              label: Text(
                _erro != null ? 'Tentar falar' : 'Toque para falar',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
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
                padding: const EdgeInsets.all(10), // Quiet zone de alto contraste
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
      (_mudo ? 'Sem voz' : 'Com voz', _mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, () {
        setState(() => _mudo = !_mudo);
        salvarPrefArc('arc_mudo', _mudo ? '1' : '');
        if (_mudo) pararFalaArc();
      }),
      (_modoArcAutomatico ? 'ARC Auto' : 'Toque mic', Icons.hearing_rounded, _alternarModoArc),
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

class _BarraStatus24px extends StatelessWidget {
  const _BarraStatus24px({
    required this.hora,
    required this.online,
    required this.micAtivo,
    required this.mudo,
  });

  final String hora;
  final bool online;
  final bool micAtivo;
  final bool mudo;

  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        color: const Color(0xFF09101C),
        child: Row(
          children: [
            Text(hora, style: const TextStyle(color: _txtPri, fontSize: 10.5, fontWeight: FontWeight.w800)),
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

class _RostoRoboVisor extends StatelessWidget {
  const _RostoRoboVisor({required this.corOlho, required this.piscando});

  final Color corOlho;
  final bool piscando;

  @override
  Widget build(BuildContext context) => Container(
        width: 172,
        height: 102,
        decoration: BoxDecoration(
          color: _cardVisor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: corOlho.withValues(alpha: .55), width: 2),
          boxShadow: [BoxShadow(color: corOlho.withValues(alpha: .18), blurRadius: 16)],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 22,
                  height: piscando ? 4 : 28,
                  decoration: BoxDecoration(
                    color: corOlho,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [BoxShadow(color: corOlho.withValues(alpha: .55), blurRadius: 8)],
                  ),
                ),
                const SizedBox(width: 34),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 22,
                  height: piscando ? 4 : 28,
                  decoration: BoxDecoration(
                    color: corOlho,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [BoxShadow(color: corOlho.withValues(alpha: .55), blurRadius: 8)],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(width: 42, height: 10, child: CustomPaint(painter: _SorrisoPainter(corOlho))),
          ],
        ),
      );
}

class _SorrisoPainter extends CustomPainter {
  const _SorrisoPainter(this.cor);
  final Color cor;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = cor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(4, 2)
      ..quadraticBezierTo(size.width / 2, size.height + 2, size.width - 4, 2);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _SorrisoPainter old) => old.cor != cor;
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
