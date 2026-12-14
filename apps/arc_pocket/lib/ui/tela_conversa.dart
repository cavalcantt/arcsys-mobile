import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../servidor/conversa.dart';
import '../servidor/sessao.dart';
import 'cartao_resposta.dart';
import 'marca_arc.dart';

/// Perguntas de exemplo (só atalhos: o ARC entende qualquer pergunta).
const _sugestoes = [
  'Quanto temos em estoque hoje?',
  'O que está faltando?',
  'O que preciso cotar com urgência?',
  'Quem mais pegou luvas este mês?',
  'Qual filial mais consumiu nos últimos 30 dias?',
  'Quais materiais estão parados?',
];

class TelaConversa extends ConsumerStatefulWidget {
  const TelaConversa({super.key});

  @override
  ConsumerState<TelaConversa> createState() => _TelaConversaState();
}

class _TelaConversaState extends ConsumerState<TelaConversa> {
  final _texto = TextEditingController();
  final _rolagem = ScrollController();

  @override
  void dispose() {
    _texto.dispose();
    _rolagem.dispose();
    super.dispose();
  }

  void _enviar([String? t]) {
    final pergunta = t ?? _texto.text;
    if (pergunta.trim().isEmpty) return;
    _texto.clear();
    ref.read(conversaProvider.notifier).enviarTexto(pergunta);
  }

  void _descer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_rolagem.hasClients) {
        _rolagem.animateTo(_rolagem.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(conversaProvider);
    final sessao = ref.watch(sessaoProvider);
    ref.listen(conversaProvider.select((e) => e.falas.length), (_, _) => _descer());
    ref.listen(conversaProvider.select((e) => e.aviso), (_, aviso) {
      if (aviso != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
    });

    return Scaffold(
      backgroundColor: Cores.fundo,
      appBar: AppBar(
        backgroundColor: Cores.fundo,
        surfaceTintColor: Colors.transparent,
        titleSpacing: Espaco.g,
        title: Row(
          children: [
            MarcaArc(tamanho: 28, ativo: c.momento != Momento.parado),
            const SizedBox(width: Espaco.m),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ARC', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Cores.texto)),
                Text(_rotuloMomento(c.momento), style: const TextStyle(fontSize: 12, color: Cores.textoSuave)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: c.mudo ? 'Ligar a voz' : 'Silenciar',
            onPressed: ref.read(conversaProvider.notifier).alternarMudo,
            icon: Icon(c.mudo ? Icons.volume_off_rounded : Icons.volume_up_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais',
            onSelected: (v) => switch (v) {
              'nova' => ref.read(conversaProvider.notifier).novaConversa(),
              'ajustes' => _ajustes(context),
              _ => ref.read(sessaoProvider.notifier).sair(),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'nova', child: Text('Nova conversa')),
              PopupMenuItem(value: 'ajustes', child: Text('Servidor')),
              PopupMenuItem(value: 'sair', child: Text('Sair')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (sessao.demonstracao)
              Container(
                width: double.infinity,
                color: Cores.alertaSuave,
                padding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: Espaco.p),
                child: const Text('Demonstração: os números são fictícios. Entre com seu login para ver os dados da empresa.', style: TextStyle(fontSize: 13, color: Cores.texto)),
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: c.falas.isEmpty ? _Boas(nome: sessao.primeiroNome, aoEscolher: _enviar) : _lista(c),
                ),
              ),
            ),
            _BarraEntrada(controle: _texto, aoEnviar: _enviar),
          ],
        ),
      ),
    );
  }

  Widget _lista(EstadoConversa c) => ListView.builder(
    controller: _rolagem,
    padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.g),
    itemCount: c.falas.length + (c.momento == Momento.consultando ? 1 : 0),
    itemBuilder: (_, i) {
      if (i == c.falas.length) return const _Pensando();
      final f = c.falas[i];
      final Widget filho;
      if (f.minha) {
        filho = Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: Espaco.m),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(Raio.g)),
            child: Text(f.texto!, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.35)),
          ),
        );
      } else if (f.erro != null) {
        filho = Container(
          padding: const EdgeInsets.all(Espaco.m),
          decoration: BoxDecoration(color: Cores.perigoSuave, borderRadius: BorderRadius.circular(Raio.m)),
          child: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Cores.perigo, size: 20),
              const SizedBox(width: Espaco.p),
              Expanded(child: Text(f.erro!, style: const TextStyle(color: Cores.texto))),
            ],
          ),
        );
      } else {
        final r = f.resposta!;
        filho = CartaoResposta(resposta: r, aoRepetir: r.audioBase64 == null ? null : () => ref.read(conversaProvider.notifier).repetir(r));
      }
      return Padding(padding: const EdgeInsets.only(bottom: Espaco.m), child: filho);
    },
  );

  String _rotuloMomento(Momento m) => switch (m) {
    Momento.parado => 'Pronto para ouvir',
    Momento.ouvindo => 'Ouvindo… toque para enviar',
    Momento.consultando => 'Consultando os dados…',
    Momento.falando => 'Respondendo… toque para parar',
  };

  Future<void> _ajustes(BuildContext context) async {
    final ctrl = TextEditingController(text: ref.read(conversaProvider).servidor);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Servidor do ARC'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Endereço', hintText: 'https://arc.exemplo.com.br')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) ref.read(conversaProvider.notifier).definirServidor(ctrl.text);
    ctrl.dispose();
  }
}

class _Boas extends StatelessWidget {
  const _Boas({required this.nome, required this.aoEscolher});
  final String nome;
  final void Function(String) aoEscolher;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Espaco.gg),
      children: [
        const SizedBox(height: Espaco.xg),
        const Center(child: MarcaArc(tamanho: 88)),
        const SizedBox(height: Espaco.gg),
        Text(nome.isEmpty ? 'Olá!' : 'Olá, $nome!', textAlign: TextAlign.center, style: tema.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: Cores.texto)),
        const SizedBox(height: Espaco.p),
        Text(
          'Toque no microfone e pergunte do seu jeito, ou escolha um exemplo.',
          textAlign: TextAlign.center,
          style: tema.textTheme.bodyMedium?.copyWith(color: Cores.textoSuave),
        ),
        const SizedBox(height: Espaco.gg),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Espaco.p,
          runSpacing: Espaco.p,
          children: [
            for (final s in _sugestoes)
              ActionChip(
                label: Text(s),
                onPressed: () => aoEscolher(s),
                backgroundColor: Cores.superficie,
                side: const BorderSide(color: Cores.borda),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.total)),
              ),
          ],
        ),
      ],
    );
  }
}

class _Pensando extends StatelessWidget {
  const _Pensando();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(bottom: Espaco.m),
    child: Row(
      children: [
        SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: Espaco.m),
        Text('Consultando os dados…', style: TextStyle(color: Cores.textoSuave)),
      ],
    ),
  );
}

class _BarraEntrada extends ConsumerWidget {
  const _BarraEntrada({required this.controle, required this.aoEnviar});
  final TextEditingController controle;
  final void Function([String?]) aoEnviar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(conversaProvider);
    final n = ref.read(conversaProvider.notifier);
    final cor = Theme.of(context).colorScheme.primary;
    final ouvindo = c.momento == Momento.ouvindo;
    final ocupado = c.momento == Momento.consultando;
    return Container(
      decoration: const BoxDecoration(color: Cores.superficie, boxShadow: Sombras.leve),
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.m, Espaco.m, Espaco.m),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Row(
            children: [
              Expanded(
                child: ouvindo
                    ? Row(
                        children: [
                          const Icon(Icons.graphic_eq_rounded, color: Cores.perigo),
                          const SizedBox(width: Espaco.p),
                          const Expanded(child: Text('Ouvindo… toque no botão para enviar', style: TextStyle(color: Cores.textoSuave))),
                          TextButton(onPressed: n.cancelarEscuta, child: const Text('Cancelar')),
                        ],
                      )
                    : TextField(
                        controller: controle,
                        enabled: !ocupado,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => aoEnviar(),
                        decoration: InputDecoration(
                          hintText: 'Pergunte sobre o estoque…',
                          filled: true,
                          fillColor: Cores.fundo,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(Raio.total), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: Espaco.m),
                          suffixIcon: IconButton(tooltip: 'Enviar', onPressed: ocupado ? null : () => aoEnviar(), icon: const Icon(Icons.send_rounded)),
                        ),
                      ),
              ),
              const SizedBox(width: Espaco.p),
              Semantics(
                button: true,
                label: switch (c.momento) {
                  Momento.ouvindo => 'Enviar a fala',
                  Momento.falando => 'Parar a resposta',
                  _ => 'Falar com o ARC',
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ouvindo ? Cores.perigo : (ocupado ? Cores.bordaForte : cor),
                    boxShadow: [BoxShadow(color: (ouvindo ? Cores.perigo : cor).withValues(alpha: 0.35), blurRadius: ouvindo ? 18 : 10)],
                  ),
                  child: IconButton(
                    onPressed: ocupado ? null : n.alternarMicrofone,
                    icon: Icon(
                      switch (c.momento) {
                        Momento.ouvindo => Icons.arrow_upward_rounded,
                        Momento.falando => Icons.stop_rounded,
                        _ => Icons.mic_rounded,
                      },
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
