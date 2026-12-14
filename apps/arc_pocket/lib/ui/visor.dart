// O visor do ARC Pocket: exatamente 240×284, como a tela do aparelho
// (Waveshare ESP32-S3-Touch-LCD-1.83). Tudo é por voz; a tela só mostra o
// rosto, a resposta e os números.
//
// Navegação (igual a um tileview do LVGL, para o firmware copiar):
//   ← → deslizar: Rosto · Estoque · Agenda
//   ↓ puxar de cima: painel rápido (voz, silenciar, nova conversa, sair)
//   toque no rosto: liga o microfone (1ª vez) / interrompe a fala
//   toque num número: o ARC explica aquele número falando
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../servidor/cliente_arc.dart';
import '../servidor/conversa.dart';
import '../servidor/sessao.dart';
import 'rosto_arc.dart';

const larguraVisor = 240.0;
const alturaVisor = 284.0;
const _cartao = Color(0xFF111A2B);
const _borda = Color(0xFF1E2B42);
const _ambar = Color(0xFFFBBF24);
const _vermelho = Color(0xFFFB7185);
const _verde = Color(0xFF4ADE80);

final painelEstoqueProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) => ref.read(assistenteProvider.notifier).arc.painel());

class Visor extends ConsumerStatefulWidget {
  const Visor({super.key});

  @override
  ConsumerState<Visor> createState() => _VisorState();
}

class _VisorState extends ConsumerState<Visor> {
  final _paginas = PageController();
  int _pagina = 0;
  bool _painelRapido = false;
  double? _inicioArraste;

  @override
  void dispose() {
    _paginas.dispose();
    super.dispose();
  }

  void _irPara(int i) => _paginas.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: larguraVisor,
      height: alturaVisor,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: ColoredBox(
          color: corFundoRosto,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: (d) => _inicioArraste = d.localPosition.dy,
            onVerticalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (!_painelRapido && (_inicioArraste ?? 999) < 48 && v > 200) setState(() => _painelRapido = true);
              if (_painelRapido && v < -200) setState(() => _painelRapido = false);
            },
            child: Stack(
              children: [
                Column(
                  children: [
                    _BarraStatus(pagina: _pagina),
                    Expanded(
                      child: PageView(
                        controller: _paginas,
                        onPageChanged: (i) => setState(() => _pagina = i),
                        children: [
                          const _PaginaRosto(),
                          _PaginaEstoque(aoPerguntar: (t) {
                            ref.read(assistenteProvider.notifier).perguntarTexto(t);
                            _irPara(0);
                          }),
                          const _PaginaAgenda(),
                        ],
                      ),
                    ),
                    _Pontos(atual: _pagina, total: 3),
                    const SizedBox(height: 6),
                  ],
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  right: 0,
                  top: _painelRapido ? 0 : -alturaVisor,
                  height: alturaVisor,
                  child: _PainelRapido(aoFechar: () => setState(() => _painelRapido = false)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BarraStatus extends ConsumerStatefulWidget {
  const _BarraStatus({required this.pagina});
  final int pagina;

  @override
  ConsumerState<_BarraStatus> createState() => _BarraStatusState();
}

class _BarraStatusState extends ConsumerState<_BarraStatus> {
  late final Timer _relogio = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));

  @override
  void dispose() {
    _relogio.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(assistenteProvider);
    final demo = ref.watch(sessaoProvider.select((s) => s.demonstracao));
    final agora = DateTime.now();
    final hora = '${agora.hour.toString().padLeft(2, '0')}:${agora.minute.toString().padLeft(2, '0')}';
    const titulos = ['ARC', 'Estoque', 'Agenda'];
    return SizedBox(
      height: 24,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Text(hora, style: const TextStyle(color: corTextoRosto, fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(width: 6),
            Text(titulos[widget.pagina], style: const TextStyle(color: corTextoRostoSuave, fontSize: 10.5)),
            const Spacer(),
            if (demo) const Text('DEMO', style: TextStyle(color: _ambar, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
            const SizedBox(width: 6),
            Icon(a.mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, size: 12, color: corTextoRostoSuave),
            const SizedBox(width: 4),
            Icon(a.ligado ? Icons.mic_rounded : Icons.mic_off_rounded, size: 12, color: a.ligado ? _verde : corTextoRostoSuave),
          ],
        ),
      ),
    );
  }
}

class _Pontos extends StatelessWidget {
  const _Pontos({required this.atual, required this.total});
  final int atual;
  final int total;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < total; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == atual ? 14 : 5,
          height: 5,
          decoration: BoxDecoration(color: i == atual ? corTextoRosto : const Color(0xFF334155), borderRadius: BorderRadius.circular(3)),
        ),
    ],
  );
}

// ───────────── Rosto e resposta ─────────────

class _PaginaRosto extends ConsumerWidget {
  const _PaginaRosto();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(assistenteProvider);
    final n = ref.read(assistenteProvider.notifier);
    final r = a.ultima;
    final legenda = !a.ligado
        ? (a.erro ?? 'Toque em mim para eu começar a ouvir')
        : switch (a.momento) {
            Momento.ouvindo => 'Ouvindo…',
            Momento.consultando => 'Pensando…',
            Momento.falando => a.legenda ?? '',
            Momento.parado when a.janelaAberta => 'Pode continuar…',
            Momento.parado => (a.legenda?.isNotEmpty ?? false) ? a.legenda! : 'Diga “ARC” e a sua pergunta',
          };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: r != null && a.momento == Momento.parado ? n.fecharResultado : n.tocar,
      child: r != null && a.momento != Momento.consultando
          ? _Resultado(resposta: r, momento: a.momento)
          : Column(
              children: [
                const Spacer(),
                RostoArc(momento: a.momento, escala: 1.25),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    legenda,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: a.erro != null && !a.ligado ? _ambar : corTextoRosto, fontSize: 12.5, height: 1.3),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
    );
  }
}

/// Resposta com números: rosto pequeno no canto, o número principal grande e até 4 barras.
class _Resultado extends StatelessWidget {
  const _Resultado({required this.resposta, required this.momento});
  final RespostaArc resposta;
  final Momento momento;

  @override
  Widget build(BuildContext context) {
    final r = resposta;
    final principal = r.indicadores.isNotEmpty ? r.indicadores.first : null;
    final barras = r.barras.isNotEmpty ? r.barras.take(4).toList() : const <Barra>[];
    final linhas = barras.isEmpty ? r.linhas.take(4).toList() : const <Linha>[];
    final maior = barras.fold<double>(0, (m, b) => b.valor.abs() > m ? b.valor.abs() : m);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(width: 34, height: 24, child: FittedBox(child: RostoArc(momento: momento, escala: 0.5))),
              const SizedBox(width: 8),
              Expanded(
                child: Text(r.tituloGrafico ?? r.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: corTextoRostoSuave, fontSize: 10.5)),
              ),
            ],
          ),
          if (principal != null) ...[
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(principal.valor, style: const TextStyle(color: corTextoRosto, fontSize: 26, fontWeight: FontWeight.w800)),
            ),
            Text(principal.rotulo, style: const TextStyle(color: corTextoRostoSuave, fontSize: 10)),
          ],
          const SizedBox(height: 6),
          for (final b in barras) ...[
            Row(
              children: [
                Expanded(child: Text(b.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: corTextoRosto, fontSize: 10.5))),
                Text(b.texto, style: const TextStyle(color: corTextoRosto, fontSize: 10.5, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: maior <= 0 ? 0 : b.valor.abs() / maior, minHeight: 5, backgroundColor: _borda, color: corDoMomento(Momento.parado)),
            ),
            const SizedBox(height: 5),
          ],
          for (final l in linhas)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(child: Text(l.titulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: corTextoRosto, fontSize: 10.5))),
                  const SizedBox(width: 6),
                  Text(l.detalhe, style: const TextStyle(color: corTextoRostoSuave, fontSize: 10.5)),
                ],
              ),
            ),
          const Spacer(),
          const Center(child: Text('toque para voltar ao rosto', style: TextStyle(color: Color(0xFF475569), fontSize: 9))),
        ],
      ),
    );
  }
}

// ───────────── Estoque ─────────────

class _PaginaEstoque extends ConsumerWidget {
  const _PaginaEstoque({required this.aoPerguntar});
  final void Function(String) aoPerguntar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final painel = ref.watch(painelEstoqueProvider);
    return painel.when(
      loading: () => const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      error: (e, _) => _Mensagem(texto: e is ErroArc ? e.mensagem : 'Não consegui buscar os números.', aoTocar: () => ref.invalidate(painelEstoqueProvider)),
      data: (d) {
        String n(Object? v) => v is num ? (v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1)) : '—';
        final abaixo = (d['em_baixa_count'] as num?) ?? 0;
        final pend = (d['requisicoes_pendentes'] as num?) ?? 0;
        final cartoes = [
          ('Valor em estoque', '${d['valor_estoque_formatado'] ?? '—'}', corTextoRosto, 'Quanto temos em estoque hoje?'),
          ('Abaixo do mínimo', n(abaixo), abaixo > 0 ? _vermelho : _verde, 'O que está faltando?'),
          ('Saídas hoje', n(d['saidas_hoje_qtd']), corTextoRosto, 'O que saiu hoje?'),
          ('Pedidos abertos', n(pend), pend > 0 ? _ambar : _verde, 'Quais requisições estão pendentes?'),
        ];
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(painelEstoqueProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: 1.55,
                children: [
                  for (final (rotulo, valor, cor, pergunta) in cartoes)
                    _CartaoNumero(rotulo: rotulo, valor: valor, cor: cor, aoTocar: () => aoPerguntar(pergunta)),
                ],
              ),
              const SizedBox(height: 6),
              const Text('Mais saem', style: TextStyle(color: corTextoRostoSuave, fontSize: 10)),
              const SizedBox(height: 3),
              for (final t in ((d['top_itens'] as List?) ?? const []).take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      Expanded(child: Text('${t['label']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: corTextoRosto, fontSize: 10.5))),
                      Text('${t['display_value']}', style: const TextStyle(color: corTextoRostoSuave, fontSize: 10.5)),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CartaoNumero extends StatelessWidget {
  const _CartaoNumero({required this.rotulo, required this.valor, required this.cor, required this.aoTocar});
  final String rotulo;
  final String valor;
  final Color cor;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Material(
    color: _cartao,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: aoTocar,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(rotulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: corTextoRostoSuave, fontSize: 9.5)),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor, style: TextStyle(color: cor, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    ),
  );
}

// ───────────── Agenda (Cinic Solutions) ─────────────

class _PaginaAgenda extends StatelessWidget {
  const _PaginaAgenda();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.event_note_rounded, color: corTextoRostoSuave, size: 28),
        SizedBox(height: 8),
        Text('Agenda', style: TextStyle(color: corTextoRosto, fontSize: 14, fontWeight: FontWeight.w700)),
        SizedBox(height: 4),
        Text(
          'A agenda do Cinic Solutions aparece aqui quando o ARC for ligado a ela: próximos atendimentos do dia e quem está na sala.',
          textAlign: TextAlign.center,
          style: TextStyle(color: corTextoRostoSuave, fontSize: 10.5, height: 1.35),
        ),
      ],
    ),
  );
}

class _Mensagem extends StatelessWidget {
  const _Mensagem({required this.texto, required this.aoTocar});
  final String texto;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: aoTocar,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text('$texto\nToque para tentar de novo.', textAlign: TextAlign.center, style: const TextStyle(color: corTextoRostoSuave, fontSize: 11, height: 1.35)),
      ),
    ),
  );
}

// ───────────── Painel rápido (puxar de cima) ─────────────

class _PainelRapido extends ConsumerWidget {
  const _PainelRapido({required this.aoFechar});
  final VoidCallback aoFechar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(assistenteProvider);
    final n = ref.read(assistenteProvider.notifier);
    final s = ref.watch(sessaoProvider);
    Widget botao(IconData icone, String rotulo, VoidCallback acao, {bool ativo = false}) => Material(
      color: ativo ? const Color(0xFF1D4ED8) : _cartao,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: acao,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone, color: corTextoRosto, size: 20),
            const SizedBox(height: 4),
            Text(rotulo, textAlign: TextAlign.center, style: const TextStyle(color: corTextoRosto, fontSize: 9.5)),
          ],
        ),
      ),
    );
    return ColoredBox(
      color: const Color(0xF2070C16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.nome ?? '', style: const TextStyle(color: corTextoRosto, fontSize: 12, fontWeight: FontWeight.w700)),
            Text(s.demonstracao ? 'Demonstração · números fictícios' : 'Conectado', style: const TextStyle(color: corTextoRostoSuave, fontSize: 9.5)),
            const SizedBox(height: 10),
            Expanded(
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  botao(a.ligado ? Icons.mic_rounded : Icons.mic_off_rounded, a.ligado ? 'Ouvindo' : 'Microfone', a.ligado ? n.desligar : n.tocar, ativo: a.ligado),
                  botao(a.mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded, a.mudo ? 'Sem voz' : 'Com voz', n.alternarMudo, ativo: !a.mudo),
                  botao(Icons.refresh_rounded, 'Nova conversa', () {
                    n.novaConversa();
                    aoFechar();
                  }),
                  botao(Icons.logout_rounded, 'Sair', () {
                    n.desligar();
                    ref.read(sessaoProvider.notifier).sair();
                  }),
                ],
              ),
            ),
            Center(
              child: GestureDetector(
                onTap: aoFechar,
                child: Container(width: 36, height: 4, decoration: BoxDecoration(color: const Color(0xFF475569), borderRadius: BorderRadius.circular(3))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
