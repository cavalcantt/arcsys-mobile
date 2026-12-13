import 'dart:async';
import 'dart:convert';

import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart' show Cores, Formato;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/prefs_arc.dart';
import '../exportacao/exportar_arc.dart';
import '../motor/ia_real_arc.dart';
import '../motor/motor_arc.dart';
import '../voz/voz_arc.dart';

enum _EstadoVisor { ocioso, ouvindoWake, escutando, pensando, falando, resposta, previa }

class ArcHomeTela extends ConsumerStatefulWidget {
  const ArcHomeTela({super.key, this.buscarClima = true});

  final bool buscarClima;

  @override
  ConsumerState<ArcHomeTela> createState() => _ArcHomeTelaState();
}

class _ArcHomeTelaState extends ConsumerState<ArcHomeTela> {
  int _aba = 0; // 0: Robô, 1: Estoque, 2: Relógio, 3: Menu
  _EstadoVisor _estado = _EstadoVisor.ocioso;
  bool _modoArcAutomatico = false;
  bool _pausaWake = false;
  bool _mudo = false;
  bool _piscando = false;
  String _parcial = '';
  ArcMensagem? _respostaAtual;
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
        ref.read(usuarioProvider.notifier).entrar(Usuario(nome: f.nome, cargo: f.cargo, modulos: const {ModuloId.almoxarifado}));
      }
    } catch (_) {}
  }

  Future<void> _carregarClima() async {
    try {
      final resp = await http
          .get(Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=-21.2089&longitude=-50.4328&current=temperature_2m,weather_code&timezone=America%2FSao_Paulo'))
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

  String _dataFormatada() {
    const dias = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    const meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
    return '${dias[(_agora.weekday - 1).clamp(0, 6)]}, ${_agora.day.toString().padLeft(2, '0')} ${meses[(_agora.month - 1).clamp(0, 11)]}';
  }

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
      _respostaAtual = ArcMensagem(minha: false, texto: oi, titulo: 'ARC ATIVO');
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
    // Se ainda não estava em escuta contínua e está em repouso, destrava o microfone e já ouve a pergunta
    if (!_modoArcAutomatico && vozArcDisponivel) {
      _modoArcAutomatico = true;
    }
    _tocarParaFalar();
  }

  void _tocarParaFalar() {
    if (!vozArcDisponivel) {
      _abrirConfigSheet();
      return;
    }
    if (_estado == _EstadoVisor.escutando) {
      pararComandoArc();
      setState(() {
        _parcial = '';
        _estado = _respostaAtual != null
            ? _EstadoVisor.resposta
            : (_modoArcAutomatico ? _EstadoVisor.ouvindoWake : _EstadoVisor.ocioso);
      });
      _retomarWakeSeAtivo();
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
    stopIfListening();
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
    );

    setState(() {
      _respostaAtual = msg;
      _estado = msg.previa != null ? _EstadoVisor.previa : _EstadoVisor.resposta;
    });

    _pausaWake = false;
    if (!_mudo) {
      falarVozArc(r.texto, aoTerminar: _retomarWakeSeAtivo);
    } else {
      _retomarWakeSeAtivo();
    }
  }

  void stopIfListening() {
    pararPalavraChaveArc();
    pararComandoArc();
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
          observacao: 'Gerada via ARC Pocket AI',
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
      backgroundColor: const Color(0xFF0F172A),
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
                      child: Text('Ajustes do ARC', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8))),
                  ],
                ),
                const SizedBox(height: 8),

                // Digitar pergunta manualmente
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: textoC,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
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
                const Divider(color: Color(0xFF1E293B)),
                const SizedBox(height: 10),

                // Inteligência Artificial
                const Text('Inteligência Artificial (IA)', style: TextStyle(color: Color(0xFF93C5FD), fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                DropdownButtonFormField<ProvedorIaArc>(
                  initialValue: provTemp,
                  dropdownColor: const Color(0xFF1E293B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _darkInput('Motor de respostas'),
                  items: [
                    for (final p in ProvedorIaArc.values) DropdownMenuItem(value: p, child: Text(p.rotulo)),
                  ],
                  onChanged: (v) {
                    if (v != null) setSheet(() => provTemp = v);
                  },
                ),
                if (provTemp == ProvedorIaArc.groq || provTemp == ProvedorIaArc.gemini) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: chaveC,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: _darkInput(provTemp == ProvedorIaArc.groq ? 'Chave gsk_... (console.groq.com)' : 'Chave AIza... (aistudio.google.com)'),
                  ),
                ],
                if (provTemp == ProvedorIaArc.servidor) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: urlC,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: _darkInput('URL do servidor Pocket AI'),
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
                const Divider(color: Color(0xFF1E293B)),
                const SizedBox(height: 10),

                // Login ArcSys (Supabase)
                Text(
                  ref.read(bancoAtivoProvider) ? 'Logado no banco real: ${ref.read(usuarioProvider)?.nome ?? ''}' : 'Login no ArcSys (atual: Demonstração)',
                  style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 12, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: emailC,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _darkInput('E-mail do funcionário'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: senhaC,
                  obscureText: true,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: _darkInput('Senha'),
                ),
                if (errLogin != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(errLogin!, style: const TextStyle(color: Color(0xFFF87171), fontSize: 12)),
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
                                  ref.read(usuarioProvider.notifier).entrar(Usuario(nome: f.nome, cargo: f.cargo, modulos: const {ModuloId.almoxarifado}));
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
    hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
    filled: true,
    fillColor: const Color(0xFF090D16),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF334155))),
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
    final totalUn = cad.itens.fold<double>(0, (s, it) => s + motor.saldoItem(it.codigo));
    final emBaixa = alertas.where((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo).length;
    final saidasHoje = motor.movimentos.where((m) => m.tipo.consome && m.quando.year == hoje.year && m.quando.month == hoje.month && m.quando.day == hoje.day).fold<double>(0, (s, m) => s + m.quantidade);
    final pendentes = requisicoes.where((r) => !r.situacao.encerrada).length;

    final modalCheia = _estado == _EstadoVisor.escutando || _estado == _EstadoVisor.pensando || (_estado == _EstadoVisor.previa && _respostaAtual?.previa != null);

    return Scaffold(
      backgroundColor: const Color(0xFF060911),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Carcaça exclusiva 240 × 284 do Pocket AI ESP32-S3
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(color: const Color(0xFF334155), width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 36, offset: Offset(0, 16))],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Ampliação proporcional mantendo exatamente 240×284 lógico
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
                              color: const Color(0xFF090D16),
                              child: modalCheia
                                  ? _buildOverlay(context)
                                  : Column(
                                      children: [
                                        Expanded(child: _buildAba(cad, motor, totalUn, emBaixa, saidasHoje, pendentes, nomeVisor)),
                                        _BarraAbasVisor(aba: _aba, aoMudar: (i) => setState(() => _aba = i)),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _modoArcAutomatico ? const Color(0xFF22D3EE) : (bancoAtivo ? const Color(0xFF22C55E) : const Color(0xFFF59E0B)),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'ESP32-S3 · 240×284 · $nomeVisor',
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Controles discretos fora do visor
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
                      icon: Icon(_mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: const Color(0xFF94A3B8)),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Login, IA e texto',
                      onPressed: _abrirConfigSheet,
                      icon: Icon(
                        Icons.tune_rounded,
                        color: _provedor != ProvedorIaArc.local ? const Color(0xFF22D3EE) : const Color(0xFF94A3B8),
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
      return Column(
        children: [
          const _BarraTopoVisor(titulo: 'ESCUTANDO...', ativo: true),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Pode falar agora', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                  InkWell(
                    onTap: _tocarParaFalar,
                    borderRadius: BorderRadius.circular(22),
                    child: const _RostoRoboVisor(corOlho: Color(0xFFF87171), piscando: false),
                  ),
                  Text(
                    _parcial.isNotEmpty ? _parcial : 'Toque no rosto para parar',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _parcial.isNotEmpty ? const Color(0xFF93C5FD) : const Color(0xFFFCA5A5), fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    if (_estado == _EstadoVisor.pensando) {
      return Column(
        children: [
          const _BarraTopoVisor(titulo: 'CONSULTANDO', ativo: true),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const _RostoRoboVisor(corOlho: Color(0xFFFBBF24), piscando: true),
                const SizedBox(height: 14),
                Text(
                  _provedor == ProvedorIaArc.local ? 'Buscando no ArcSys...' : 'Consultando IA...',
                  style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final prev = _respostaAtual!.previa!;
    return Column(
      children: [
        const _BarraTopoVisor(titulo: 'CONFIRMAR OPERAÇÃO', ativo: true),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(prev.resumo, style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (final l in _respostaAtual!.linhas.take(3))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(l.titulo, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5))),
                        Text(l.detalhe, style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 10.5, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _cancelarPrevia,
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFCBD5E1), side: const BorderSide(color: Color(0xFF475569))),
                        child: const Text('Cancelar', style: TextStyle(fontSize: 11)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _confirmarPrevia(prev),
                        style: FilledButton.styleFrom(backgroundColor: Cores.sucesso),
                        child: const Text('Confirmar', style: TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAba(
    Cadastros cad,
    MotorEstoque motor,
    double totalUn,
    int emBaixa,
    double saidasHoje,
    int pendentes,
    String nomeVisor,
  ) {
    final hora = _horaFormatada();
    switch (_aba) {
      case 1:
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
        return Column(
          children: [
            const _BarraTopoVisor(titulo: 'ESTOQUE AGORA', ativo: true),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _KpiVisor(label: 'Total un.', valor: Formato.quantidade(totalUn), cor: const Color(0xFF38BDF8)),
                        const SizedBox(width: 5),
                        _KpiVisor(label: 'Em baixa', valor: '$emBaixa', cor: emBaixa > 0 ? const Color(0xFFFBBF24) : const Color(0xFF4ADE80)),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        _KpiVisor(label: 'Saídas hoje', valor: Formato.quantidade(saidasHoje), cor: const Color(0xFF60A5FA)),
                        const SizedBox(width: 5),
                        _KpiVisor(label: 'Pendentes', valor: '$pendentes', cor: const Color(0xFFA78BFA)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Expanded(child: SingleChildScrollView(child: _MiniGraficoVisor(barras: barras))),
                  ],
                ),
              ),
            ),
          ],
        );

      case 2:
        return Column(
          children: [
            const _BarraTopoVisor(titulo: 'ARAÇATUBA', ativo: true),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(hora, style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    Text(_dataFormatada(), style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(color: const Color(0xFF131C2E), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF1E293B))),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_climaDesc.toLowerCase().contains('chuva') ? Icons.grain_rounded : Icons.wb_sunny_rounded, color: const Color(0xFFFBBF24), size: 18),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text('$_tempC°C · $_climaDesc', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      emBaixa > 0 ? '$emBaixa item(ns) em baixa' : 'Estoque em dia',
                      style: TextStyle(color: emBaixa > 0 ? const Color(0xFFFBBF24) : const Color(0xFF4ADE80), fontSize: 10.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

      case 3:
        const acoes = [
          ('Saídas hoje', Icons.output_rounded, 'Quantas luvas saíram hoje do estoque? Foram dadas baixas?'),
          ('Em baixa', Icons.warning_amber_rounded, 'Qual material está em baixa no momento e precisa de cotação?'),
          ('Consumo', Icons.leaderboard_rounded, 'Quem é o funcionário que está mais consumindo o estoque hoje?'),
          ('Transferências', Icons.swap_horiz_rounded, 'Quais materiais tivemos transferências da filial 1 para a filial 2?'),
          ('QR Luva', Icons.qr_code_2_rounded, 'Gerar QR Code de Luva'),
          ('PDF Transf.', Icons.picture_as_pdf_rounded, 'Gerar relatório em PDF das transferências'),
        ];
        return Column(
          children: [
            const _BarraTopoVisor(titulo: 'ATALHOS RÁPIDOS', ativo: true),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                padding: const EdgeInsets.all(8),
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: 1.85,
                children: [
                  for (final a in acoes)
                    InkWell(
                      onTap: () => unawaited(_processarPergunta(a.$3)),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                        decoration: BoxDecoration(color: const Color(0xFF131C2E), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF1E293B))),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(a.$2, color: const Color(0xFF38BDF8), size: 17),
                            const SizedBox(height: 3),
                            Text(a.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );

      case 0:
      default:
        if (_respostaAtual != null && (_estado == _EstadoVisor.resposta || _estado == _EstadoVisor.falando)) {
          final msg = _respostaAtual!;
          return Column(
            children: [
              _BarraTopoVisor(titulo: (msg.titulo ?? 'ARC').toUpperCase(), ativo: true),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 7, 9, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(7)),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(k.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                              Text(k.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 8.5)),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(msg.texto, style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.3)),
                              if (msg.qr != null) ...[
                                const SizedBox(height: 8),
                                Center(
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                                    child: QrImageView(data: msg.qr!.payload, size: 96, backgroundColor: Colors.white),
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
                                        Expanded(child: Text(l.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 10))),
                                        const SizedBox(width: 4),
                                        Text(l.detalhe, style: const TextStyle(color: Color(0xFF60A5FA), fontSize: 10, fontWeight: FontWeight.w700)),
                                      ],
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      if (msg.relatorio != null) ...[
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  final rep = msg.relatorio!;
                                  abrirPdfRelatorio(rep.titulo, rep.subtitulo, rep.colunas, rep.linhas, [for (final k in rep.kpis) (label: k.label, value: k.value)]);
                                },
                                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0F766E), padding: const EdgeInsets.symmetric(vertical: 6)),
                                child: const Text('Baixar PDF', style: TextStyle(fontSize: 10.5)),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => baixarExcelCsv(msg.relatorio!.titulo, msg.relatorio!.colunas, msg.relatorio!.linhas),
                                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF93C5FD), side: const BorderSide(color: Color(0xFF334155)), padding: const EdgeInsets.symmetric(vertical: 6)),
                                child: const Text('Excel', style: TextStyle(fontSize: 10.5)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _tocarParaFalar,
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0891B2), padding: const EdgeInsets.symmetric(vertical: 6)),
                              icon: const Icon(Icons.mic_rounded, size: 15),
                              label: const Text('Falar', style: TextStyle(fontSize: 11)),
                            ),
                          ),
                          const SizedBox(width: 5),
                          OutlinedButton(
                            onPressed: () => setState(() {
                              _respostaAtual = null;
                              _estado = _modoArcAutomatico ? _EstadoVisor.ouvindoWake : _EstadoVisor.ocioso;
                            }),
                            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFCBD5E1), side: const BorderSide(color: Color(0xFF334155)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                            child: const Text('Robô', style: TextStyle(fontSize: 11)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        // Repouso / ouvindo "Oi, ARC"
        return Column(
          children: [
            _BarraTopoVisor(titulo: '$hora · $_tempC°C', ativo: _modoArcAutomatico || vozArcDisponivel),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Olá, $nomeVisor',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                    InkWell(
                      onTap: _tocarRostoOuMic,
                      borderRadius: BorderRadius.circular(24),
                      child: _RostoRoboVisor(corOlho: const Color(0xFF22D3EE), piscando: _piscando),
                    ),
                    InkWell(
                      onTap: _alternarModoArc,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _modoArcAutomatico ? const Color(0xFF0E7490) : const Color(0xFF131C2E),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _modoArcAutomatico ? const Color(0xFF22D3EE) : const Color(0xFF334155)),
                        ),
                        child: Text(
                          _erro ?? (_modoArcAutomatico ? 'Ouvindo "Oi, ARC"...' : 'Toque no robô para falar'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
    }
  }
}

class _BarraTopoVisor extends StatelessWidget {
  const _BarraTopoVisor({required this.titulo, required this.ativo});
  final String titulo;
  final bool ativo;

  @override
  Widget build(BuildContext context) => Container(
    height: 30,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    color: const Color(0xFF0F172A),
    child: Row(
      children: [
        Expanded(
          child: Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
        ),
        Icon(ativo ? Icons.wifi_rounded : Icons.wifi_off_rounded, size: 13, color: ativo ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24)),
      ],
    ),
  );
}

class _BarraAbasVisor extends StatelessWidget {
  const _BarraAbasVisor({required this.aba, required this.aoMudar});
  final int aba;
  final ValueChanged<int> aoMudar;

  @override
  Widget build(BuildContext context) {
    const itens = [
      (Icons.smart_toy_rounded, 'Robô'),
      (Icons.bar_chart_rounded, 'Estoque'),
      (Icons.schedule_rounded, 'Relógio'),
      (Icons.grid_view_rounded, 'Menu'),
    ];
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        border: Border(top: BorderSide(color: Color(0xFF1E293B), width: 1)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < itens.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => aoMudar(i),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(itens[i].$1, size: 15, color: aba == i ? const Color(0xFF22D3EE) : const Color(0xFF64748B)),
                    const SizedBox(height: 1),
                    Text(
                      itens[i].$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, height: 1.05, fontWeight: aba == i ? FontWeight.w800 : FontWeight.w600, color: aba == i ? const Color(0xFF22D3EE) : const Color(0xFF64748B)),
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

class _RostoRoboVisor extends StatelessWidget {
  const _RostoRoboVisor({required this.corOlho, required this.piscando});
  final Color corOlho;
  final bool piscando;

  @override
  Widget build(BuildContext context) => Container(
    width: 176,
    height: 110,
    decoration: BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: corOlho.withValues(alpha: .5), width: 2),
      boxShadow: [BoxShadow(color: corOlho.withValues(alpha: .20), blurRadius: 18)],
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              width: 24,
              height: piscando ? 4 : 30,
              decoration: BoxDecoration(color: corOlho, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: corOlho.withValues(alpha: .6), blurRadius: 8)]),
            ),
            const SizedBox(width: 34),
            AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              width: 24,
              height: piscando ? 4 : 30,
              decoration: BoxDecoration(color: corOlho, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: corOlho.withValues(alpha: .6), blurRadius: 8)]),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(width: 44, height: 11, child: CustomPaint(painter: _SorrisoPainter(corOlho))),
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

class _KpiVisor extends StatelessWidget {
  const _KpiVisor({required this.label, required this.valor, required this.cor});
  final String label;
  final String valor;
  final Color cor;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(color: const Color(0xFF131C2E), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF1E293B))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(valor, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: cor, fontSize: 13, fontWeight: FontWeight.w900)),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9)),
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
                    Expanded(child: Text(b.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 10))),
                    Text(b.displayValue, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    value: (b.value / maxV).clamp(0.05, 1.0),
                    backgroundColor: const Color(0xFF1E293B),
                    color: b.emphasis == 'danger' ? const Color(0xFFF87171) : (b.emphasis == 'warn' ? const Color(0xFFFBBF24) : const Color(0xFF3B82F6)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
