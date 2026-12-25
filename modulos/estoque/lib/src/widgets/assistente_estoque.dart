import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dominio/assistente.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../pocket_ai/pocket_ai_cliente.dart';
import '../pocket_ai/pocket_ai_protocolo.dart';
import '../pocket_ai/voz_nativa.dart';
import 'apoio.dart';

/// A resposta pronta para a tela (modo local sem servidor Pocket AI).
typedef Resposta = ({String texto, List<({String titulo, String detalhe})> linhas, String? caminho, String? rotuloCaminho});

/// Pergunte ao estoque: chat com voz em português (Web Speech API / Edge TTS)
/// e integração opcional com servidor Pocket AI Core.
Future<void> abrirAssistenteEstoque(BuildContext context, WidgetRef ref) {
  if (MediaQuery.sizeOf(context).width < Quebra.celular) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => const FractionallySizedBox(heightFactor: .90, child: _Assistente()),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(Espaco.xg),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720), child: const _Assistente()),
    ),
  );
}

const _sugestoes = [AssuntoPergunta.falta, AssuntoPergunta.valor, AssuntoPergunta.validade, AssuntoPergunta.parado, AssuntoPergunta.hoje];

class _Assistente extends ConsumerStatefulWidget {
  const _Assistente();

  @override
  ConsumerState<_Assistente> createState() => _AssistenteState();
}

class _AssistenteState extends ConsumerState<_Assistente> {
  final _campo = TextEditingController();
  final _foco = FocusNode();
  final _rolagem = ScrollController();

  @override
  void initState() {
    super.initState();
    _campo.addListener(() => setState(() {}));
    Future.microtask(() {
      final url = ref.read(pocketAiUrlProvider);
      final st = ref.read(pocketAiControladorProvider);
      if (url.isNotEmpty && !st.conectado) {
        ref.read(pocketAiControladorProvider.notifier).conectar();
      }
    });
  }

  @override
  void dispose() {
    _campo.dispose();
    _foco.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  void _sugerir(String pergunta) {
    _campo.value = TextEditingValue(
      text: pergunta,
      selection: TextSelection.collapsed(offset: pergunta.length),
    );
    _foco.requestFocus();
  }

  void _descer() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_rolagem.hasClients) {
      _rolagem.animateTo(_rolagem.position.maxScrollExtent, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    }
  });

  Future<void> _perguntar() async {
    final pergunta = _campo.text.trim();
    if (pergunta.isEmpty) return;
    _campo.clear();
    await ref.read(pocketAiControladorProvider.notifier).enviarTexto(pergunta);
    _descer();
  }

  Future<void> _tocarVoz() async {
    final ctrl = ref.read(pocketAiControladorProvider.notifier);
    final st = ref.read(pocketAiControladorProvider);
    if (st.estado == EstadoPocketAi.escutando) {
      await ctrl.pararVoz();
    } else {
      await ctrl.iniciarVoz();
    }
    _descer();
  }

  Future<void> _configurarServidor() async {
    final atual = ref.read(pocketAiUrlProvider);
    final c = TextEditingController(text: atual.isEmpty ? 'http://192.168.2.193:8000' : atual);
    String? feedback;
    bool ok = false;
    bool testando = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Servidor Pocket AI'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Opcional: informe o endereço do Pocket AI Core para gerar PDFs, QR Codes e criar requisições/saídas por voz.'),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                decoration: const InputDecoration(
                  labelText: 'URL do Pocket AI',
                  hintText: 'https://...',
                  border: OutlineInputBorder(),
                ),
              ),
              if (feedback != null) ...[
                const SizedBox(height: 10),
                Text(feedback!, style: TextStyle(color: ok ? Colors.green.shade700 : Colors.red.shade700, fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ],
          ),
          actions: [
            if (atual.isNotEmpty)
              TextButton(
                onPressed: () {
                  ref.read(pocketAiUrlProvider.notifier).definir('');
                  Navigator.pop(ctx);
                },
                child: const Text('Modo local'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
            FilledButton(
              onPressed: testando
                  ? null
                  : () async {
                      setLocal(() {
                        testando = true;
                        feedback = null;
                      });
                      final res = await ref.read(pocketAiControladorProvider.notifier).testarConexao(c.text);
                      if (!ctx.mounted) return;
                      setLocal(() {
                        testando = false;
                        ok = res.ok;
                        feedback = res.mensagem;
                      });
                    },
              child: Text(testando ? 'Testando...' : 'Testar e conectar'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
  }

  void _mostrarQrDialog(RelatorioPocketAi rep) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(rep.titulo),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(data: rep.qrUrl, size: 210, backgroundColor: Colors.white),
            const SizedBox(height: 10),
            Text(rep.resumo, textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodySmall),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
          FilledButton.icon(
            onPressed: () => launchUrl(Uri.parse(rep.url), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
            label: const Text('Abrir PDF'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PocketAiEstado>(pocketAiControladorProvider, (prev, next) {
      if (next.transcricaoParcial.isNotEmpty && next.transcricaoParcial != prev?.transcricaoParcial) {
        _campo.value = TextEditingValue(
          text: next.transcricaoParcial,
          selection: TextSelection.collapsed(offset: next.transcricaoParcial.length),
        );
      }
      if (next.mensagens.length != (prev?.mensagens.length ?? 0)) {
        _descer();
      }
    });

    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final urlRemota = ref.watch(pocketAiUrlProvider);
    final remotoAtivo = urlRemota.isNotEmpty;
    final pocket = ref.watch(pocketAiControladorProvider);
    final temVoz = vozNativaDisponivel || remotoAtivo;

    final vazio = pocket.mensagens.isEmpty;
    final processando = pocket.estado == EstadoPocketAi.processando;
    final podeEnviar = _campo.text.trim().isNotEmpty && !processando;
    final verValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final sugestoes = verValores ? _sugestoes : _sugestoes.where((a) => a != AssuntoPergunta.valor).toList();

    return Column(
      children: [
        // cabeçalho
        Padding(
          padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.g, Espaco.p, Espaco.m),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: cor.withValues(alpha: .10), shape: BoxShape.circle),
                child: Icon(temVoz ? Icons.mic_rounded : Icons.auto_awesome_rounded, color: cor, size: 20),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pocket AI · Estoque', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text(
                      remotoAtivo
                          ? (pocket.conectado ? 'Conectado · voz, operações e PDF' : 'Pronto · voz e consultas locais')
                          : (vozNativaDisponivel ? 'Voz PT-BR pronta · sem configuração' : 'Respondo pelo que está registrado agora'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: pocket.mudo ? 'Ativar áudio' : 'Silenciar voz',
                onPressed: () => ref.read(pocketAiControladorProvider.notifier).alternarMudo(),
                icon: Icon(pocket.mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded),
              ),
              IconButton(tooltip: 'Configurar servidor', onPressed: _configurarServidor, icon: const Icon(Icons.settings_outlined)),
              IconButton(tooltip: 'Fechar', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close_rounded)),
            ],
          ),
        ),
        const Divider(height: 1),

        // corpo da conversa
        Expanded(
          child: _ListaConversa(
            pocket: pocket,
            remotoAtivo: remotoAtivo,
            rolagem: _rolagem,
            cor: cor,
            aoSugerir: _sugerir,
            aoConfirmar: (id) => ref.read(pocketAiControladorProvider.notifier).confirmarOperacao(id),
            aoCancelar: (id) => ref.read(pocketAiControladorProvider.notifier).cancelarOperacao(id),
            aoAbrirQr: _mostrarQrDialog,
            sugestoes: sugestoes,
          ),
        ),

        // sugestões rápidas depois da primeira pergunta
        if (!vazio)
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Espaco.g),
              itemCount: sugestoes.length,
              separatorBuilder: (_, _) => const SizedBox(width: Espaco.p),
              itemBuilder: (_, i) => Center(
                child: ActionChip(label: Text(sugestoes[i].texto), onPressed: () => _sugerir(sugestoes[i].texto)),
              ),
            ),
          ),

        // campo sempre embaixo + botão de microfone
        Padding(
          padding: EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.g + MediaQuery.viewInsetsOf(context).bottom),
          child: Row(
            children: [
              if (temVoz) ...[
                IconButton.filledTonal(
                  tooltip: pocket.estado == EstadoPocketAi.escutando ? 'Parar gravação' : 'Falar no microfone',
                  onPressed: processando ? null : _tocarVoz,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(50, 50),
                    backgroundColor: pocket.estado == EstadoPocketAi.escutando ? Colors.red.shade600 : cor.withValues(alpha: .12),
                    foregroundColor: pocket.estado == EstadoPocketAi.escutando ? Colors.white : cor,
                  ),
                  icon: Icon(pocket.estado == EstadoPocketAi.escutando ? Icons.stop_rounded : Icons.mic_rounded),
                ),
                const SizedBox(width: Espaco.p),
              ],
              Expanded(
                child: TextField(
                  controller: _campo,
                  focusNode: _foco,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _perguntar(),
                  decoration: InputDecoration(
                    hintText: temVoz ? 'Toque no microfone ou escreva...' : 'Escreva a sua pergunta',
                    filled: true,
                    fillColor: Cores.fundo,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide(color: cor.withValues(alpha: .4)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Espaco.p),
              IconButton.filled(
                tooltip: 'Enviar pergunta',
                onPressed: podeEnviar ? _perguntar : null,
                style: IconButton.styleFrom(minimumSize: const Size(50, 50)),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ListaConversa extends StatelessWidget {
  const _ListaConversa({
    required this.pocket,
    required this.remotoAtivo,
    required this.rolagem,
    required this.cor,
    required this.aoSugerir,
    required this.aoConfirmar,
    required this.aoCancelar,
    required this.aoAbrirQr,
    required this.sugestoes,
  });

  final PocketAiEstado pocket;
  final bool remotoAtivo;
  final ScrollController rolagem;
  final Color cor;
  final ValueChanged<String> aoSugerir;
  final ValueChanged<String> aoConfirmar;
  final ValueChanged<String> aoCancelar;
  final ValueChanged<RelatorioPocketAi> aoAbrirQr;
  final List<AssuntoPergunta> sugestoes;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (pocket.mensagens.isEmpty) {
      final lista = remotoAtivo
          ? const [
              'Quanto saiu do estoque hoje?',
              'Mostre o gráfico do estoque',
              'Gere planilha Excel das movimentações',
              'Cadastre o material Máscara N95 na unidade caixa',
              'Gere o QR Code da Luva Nitrílica M',
              'Solicite 5 caixas de Luva Nitrílica G para Filial Birigui',
            ]
          : [for (final a in sugestoes) a.texto];

      return ListView(
        padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.xg, Espaco.g, Espaco.g),
        children: [
          Text('O que você quer saber?', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Toque no microfone para falar, ou escolha um exemplo:', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: Espaco.g),
          for (final ex in lista) ...[
            _Sugestao(texto: ex, aoTocar: () => aoSugerir(ex)),
            const SizedBox(height: Espaco.p),
          ],
        ],
      );
    }

    return ListView(
      controller: rolagem,
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.g, Espaco.g, Espaco.m),
      children: [
        for (final m in pocket.mensagens)
          if (m.minha)
            _BalaoMeu(texto: m.texto, cor: cor)
          else
            _BalaoRemoto(
              msg: m,
              aoConfirmar: aoConfirmar,
              aoCancelar: aoCancelar,
              aoAbrirQr: aoAbrirQr,
            ),
        if (pocket.estado == EstadoPocketAi.escutando) const _BolhaPensando(texto: 'Escutando você falar...'),
        if (pocket.estado == EstadoPocketAi.processando) _BolhaPensando(texto: pocket.statusTexto.isEmpty ? 'Processando...' : pocket.statusTexto),
        if (pocket.erro != null && pocket.estado == EstadoPocketAi.erro)
          Container(
            margin: const EdgeInsets.only(bottom: Espaco.m),
            padding: const EdgeInsets.all(Espaco.m),
            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(14)),
            child: Text(pocket.erro!, style: TextStyle(color: Colors.red.shade800)),
          ),
      ],
    );
  }
}

class _BalaoMeu extends StatelessWidget {
  const _BalaoMeu({required this.texto, required this.cor});
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.only(bottom: Espaco.m, left: Espaco.xg),
      padding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: Espaco.m - 2),
      decoration: BoxDecoration(
        color: cor,
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(6)),
      ),
      child: Text(texto, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white)),
    ),
  );
}

class _BolhaPensando extends StatelessWidget {
  const _BolhaPensando({required this.texto});
  final String texto;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: Espaco.m),
      padding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: Espaco.m),
      decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(18)),
      child: Text(texto, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}

class _BalaoRemoto extends StatelessWidget {
  const _BalaoRemoto({
    required this.msg,
    required this.aoConfirmar,
    required this.aoCancelar,
    required this.aoAbrirQr,
  });

  final MensagemPocketAi msg;
  final ValueChanged<String> aoConfirmar;
  final ValueChanged<String> aoCancelar;
  final ValueChanged<RelatorioPocketAi> aoAbrirQr;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(bottom: Espaco.m, right: Espaco.xg),
      padding: const EdgeInsets.all(Espaco.g),
      decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.g)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (msg.kpis.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final k in msg.kpis)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(k.value, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                        Text(k.label, style: t.labelSmall?.copyWith(color: Cores.textoSuave)),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Espaco.p),
          ],
          Text(msg.texto, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
          if (msg.grafico != null && msg.grafico!.barras.isNotEmpty) ...[
            const SizedBox(height: Espaco.m),
            _CartaoGrafico(grafico: msg.grafico!),
          ],
          if (msg.qr != null) ...[
            const SizedBox(height: Espaco.m),
            _CartaoQr(qr: msg.qr!),
          ],
          if (msg.linhas.isNotEmpty) ...[
            const SizedBox(height: Espaco.p),
            for (final l in msg.linhas)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(l.titulo, style: t.bodySmall)),
                    const SizedBox(width: Espaco.p),
                    Text(l.detalhe, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: Cores.texto)),
                  ],
                ),
              ),
          ],
          if (msg.preview != null) ...[
            const SizedBox(height: Espaco.m),
            for (final a in msg.preview!.alertas)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(a, style: t.bodySmall?.copyWith(color: Colors.amber.shade900, fontWeight: FontWeight.w600)),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => aoCancelar(msg.preview!.operationId),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: Espaco.p),
                Expanded(
                  child: FilledButton(
                    onPressed: () => aoConfirmar(msg.preview!.operationId),
                    child: const Text('Confirmar'),
                  ),
                ),
              ],
            ),
          ],
          if (msg.resultado?.protocolo != null) ...[
            const SizedBox(height: Espaco.p),
            Chip(
              avatar: const Icon(Icons.verified_rounded, size: 18, color: Colors.green),
              label: Text('Protocolo ${msg.resultado!.protocolo!}'),
            ),
          ],
          if (msg.relatorio != null) ...[
            const SizedBox(height: Espaco.p),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => launchUrl(Uri.parse(msg.relatorio!.url), mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                  label: const Text('Abrir PDF'),
                ),
                if (msg.relatorio!.excelUrl != null)
                  FilledButton.tonalIcon(
                    onPressed: () => launchUrl(Uri.parse(msg.relatorio!.excelUrl!), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.table_chart_rounded, size: 18),
                    label: const Text('Baixar Excel'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => aoAbrirQr(msg.relatorio!),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                  label: const Text('QR Code'),
                ),
              ],
            ),
          ],
          if (msg.caminho != null) ...[
            const SizedBox(height: Espaco.p),
            TextButton.icon(
              onPressed: () {
                if (msg.caminho!.startsWith('/compras')) return irParaModulo(context, ModuloId.compras, msg.caminho!);
                Navigator.of(context).maybePop();
                context.go(msg.caminho!);
              },
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(msg.rotuloCaminho ?? 'Ver'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CartaoGrafico extends StatelessWidget {
  const _CartaoGrafico({required this.grafico});
  final GraficoPocketAi grafico;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final maxV = grafico.barras.fold<double>(1.0, (m, b) => b.value > m ? b.value : m);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(grafico.titulo, style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final b in grafico.barras)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(b.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall)),
                      const SizedBox(width: 8),
                      Text(b.displayValue, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      minHeight: 8,
                      value: (b.value / maxV).clamp(0.04, 1.0),
                      backgroundColor: Cores.fundo,
                      color: b.emphasis == 'danger'
                          ? Colors.red.shade600
                          : (b.emphasis == 'warn' ? Colors.amber.shade700 : cor),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CartaoQr extends StatelessWidget {
  const _CartaoQr({required this.qr});
  final QrPocketAi qr;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          QrImageView(data: qr.payload, size: 92, backgroundColor: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(qr.titulo, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(qr.subtitulo, style: t.bodySmall),
                if (qr.codigo != null) ...[
                  const SizedBox(height: 4),
                  Chip(label: Text(qr.codigo!), visualDensity: VisualDensity.compact),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sugestao extends StatelessWidget {
  const _Sugestao({required this.texto, required this.aoTocar});
  final String texto;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Material(
    color: Cores.fundo,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: aoTocar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(texto, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            ),
            const Icon(Icons.north_west_rounded, size: 18, color: Cores.textoFraco),
          ],
        ),
      ),
    ),
  );
}

/// Monta a resposta local: interpreta a pergunta e busca os números de agora.
Resposta responder(String pergunta, {required Cadastros cadastros, required MotorEstoque motor, required List<AlertaEstoque> alertas, required DateTime hoje, bool verValores = true}) {
  final lida = interpretarPergunta(pergunta, cadastros);
  switch (lida.assunto) {
    case AssuntoPergunta.valor:
      if (!verValores) {
        return (
          texto: 'Valores em reais ficam restritos a perfis com permissão financeira ou de gestão.',
          linhas: const [],
          caminho: null,
          rotuloCaminho: null,
        );
      }
      final porCategoria = <String, double>{};
      for (final i in cadastros.itens) {
        final v = motor.valorItem(i.codigo);
        if (v > 0) porCategoria[i.categoria.nome] = (porCategoria[i.categoria.nome] ?? 0) + v;
      }
      final ordenado = porCategoria.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return (
        texto: 'Hoje o estoque vale ${Formato.moeda(motor.valorTotal)}, pelo custo médio.',
        linhas: [for (final e in ordenado.take(5)) (titulo: e.key, detalhe: Formato.moeda(e.value))],
        caminho: '/estoque/itens',
        rotuloCaminho: 'Ver os materiais',
      );

    case AssuntoPergunta.falta:
      final faltando = [
        for (final a in alertas)
          if (a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo) a,
      ];
      if (faltando.isEmpty) return (texto: 'Nada abaixo do mínimo. O estoque está completo.', linhas: const [], caminho: null, rotuloCaminho: null);
      final sem = faltando.where((a) => a.tipo == TipoAlerta.semSaldo).length;
      return (
        texto: sem > 0 ? '${Formato.plural(faltando.length, 'item', 'itens')} para repor, $sem já sem nenhum.' : '${Formato.plural(faltando.length, 'item', 'itens')} abaixo do mínimo.',
        linhas: [
          for (final a in faltando.take(8))
            (titulo: cadastros.item(a.item)?.rotulo ?? a.item, detalhe: '${Formato.quantidade(motor.saldoItem(a.item))} de ${Formato.quantidade(cadastros.item(a.item)?.minimo ?? 0)}'),
        ],
        caminho: '/compras',
        rotuloCaminho: 'Cotar o que falta',
      );

    case AssuntoPergunta.validade:
      final lotes = [
        for (final s in motor.saldos)
          if (s.validade != null && (s.diasParaVencer(hoje) ?? 9999) <= 90) s,
      ]..sort((a, b) => a.validade!.compareTo(b.validade!));
      if (lotes.isEmpty) return (texto: 'Nenhum lote vence nos próximos 90 dias.', linhas: const [], caminho: null, rotuloCaminho: null);
      final vencidos = lotes.where((s) => (s.diasParaVencer(hoje) ?? 0) < 0).length;
      return (
        texto: vencidos > 0 ? '${Formato.plural(lotes.length, 'lote')} em atenção, $vencidos já vencidos.' : '${Formato.plural(lotes.length, 'lote')} vence em até 90 dias.',
        linhas: [
          for (final s in lotes.take(8))
            (
              titulo: cadastros.item(s.item)?.rotulo ?? s.item,
              detalhe: (s.diasParaVencer(hoje) ?? 0) < 0 ? 'venceu há ${-(s.diasParaVencer(hoje) ?? 0)} dias' : 'vence em ${s.diasParaVencer(hoje)} dias',
            ),
        ],
        caminho: '/estoque/validade',
        rotuloCaminho: 'Ver validade e lotes',
      );

    case AssuntoPergunta.parado:
      final parados = [
        for (final a in alertas)
          if (a.tipo == TipoAlerta.parado) a,
      ];
      if (parados.isEmpty) return (texto: 'Nada parado: tudo que está guardado teve movimento.', linhas: const [], caminho: null, rotuloCaminho: null);
      final valor = parados.fold(0.0, (s, a) => s + motor.valorItem(a.item));
      return (
        texto: verValores ? '${Formato.plural(parados.length, 'item', 'itens')} sem giro, ${Formato.moeda(valor)} parados.' : '${Formato.plural(parados.length, 'item', 'itens')} sem giro.',
        linhas: [
          for (final a in parados.take(8))
            (
              titulo: cadastros.item(a.item)?.rotulo ?? a.item,
              detalhe: verValores ? Formato.moeda(motor.valorItem(a.item)) : '${Formato.quantidade(motor.saldoItem(a.item))} ${cadastros.item(a.item)?.unidade ?? ''}'.trim(),
            ),
        ],
        caminho: '/estoque/itens',
        rotuloCaminho: 'Ver os materiais',
      );

    case AssuntoPergunta.hoje:
      final doDia = [
        for (final m in motor.movimentos)
          if (m.quando.year == hoje.year && m.quando.month == hoje.month && m.quando.day == hoje.day) m,
      ];
      if (doDia.isEmpty) return (texto: 'Nenhum lançamento hoje ainda.', linhas: const [], caminho: null, rotuloCaminho: null);
      final entradas = doDia.where((m) => m.tipo == TipoMovimento.entrada).length;
      final saidas = doDia.where((m) => m.tipo == TipoMovimento.saida).length;
      return (
        texto: '${Formato.plural(doDia.length, 'lançamento')} hoje: $entradas de entrada e $saidas de saída.',
        linhas: [for (final m in doDia.reversed.take(8)) (titulo: cadastros.item(m.item)?.rotulo ?? m.item, detalhe: '${m.tipo.rotulo} · ${Formato.quantidade(m.quantidade)}')],
        caminho: '/estoque/movimentacoes',
        rotuloCaminho: 'Ver as movimentações',
      );

    case AssuntoPergunta.item:
      final i = cadastros.item(lida.item!)!;
      final saldo = motor.saldoItem(i.codigo);
      final porLocal = motor.saldoPorLocal(i.codigo);
      return (
        texto: saldo <= 0
            ? '${i.rotulo} está sem saldo.'
            : 'Tem ${Formato.quantidade(saldo)} ${i.unidade} de ${i.rotulo}${saldo < i.minimo ? ', abaixo do mínimo de ${Formato.quantidade(i.minimo)}' : ''}.${verValores ? ' Dá ${Formato.moeda(motor.valorItem(i.codigo))} pelo custo médio.' : ''}',
        linhas: [for (final e in porLocal.entries) (titulo: cadastros.local(e.key)?.nome ?? e.key, detalhe: '${Formato.quantidade(e.value)} ${i.unidade}')],
        caminho: '/estoque/itens',
        rotuloCaminho: 'Abrir os materiais',
      );

    case AssuntoPergunta.resumo:
      final repor = alertas.where((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo).length;
      final vencendo = alertas.where((a) => a.tipo == TipoAlerta.vencendo || a.tipo == TipoAlerta.vencido).length;
      return (
        texto:
            '${lida.entendeu ? '' : 'Ainda não entendi essa. Do que sei agora: '}'
            '${verValores ? 'o estoque vale ${Formato.moeda(motor.valorTotal)}, ' : ''}'
            '${repor == 0 ? 'nada para repor' : '${Formato.plural(repor, 'item', 'itens')} para repor'} e '
            '${vencendo == 0 ? 'nada vencendo' : '${Formato.plural(vencendo, 'lote')} em validade'}.',
        linhas: const [],
        caminho: null,
        rotuloCaminho: null,
      );
  }
}
