import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dados/requisicoes.dart';
import '../dominio/requisicao.dart';
import '../widgets/balcao_partes.dart';

/// Balcão do almoxarifado: o tablet fica no almoxarifado e a pessoa pede o
/// material sozinha. Encosta o crachá (NFC) ou toca no próprio nome, escolhe
/// a categoria, o material e a quantidade, e toca em PEDIR. O pedido cai para
/// o almoxarife, que dá a baixa e entrega. Pensado para quem tem pouca prática:
/// cartões grandes, pouco texto, um passo por vez.
class BalcaoTela extends ConsumerStatefulWidget {
  const BalcaoTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Balcão do almoxarifado', texto: 'Fica num tablet no almoxarifado. Quem vai pegar material faz o pedido aqui, sem precisar de login próprio.'),
    PassoAjuda(titulo: '1. Quem é você', texto: 'Encoste o crachá no tablet (NFC), mostre o QR do crachá ou toque no seu nome.'),
    PassoAjuda(titulo: '2. O que vai pegar', texto: 'As categorias que a pessoa mais usa aparecem primeiro. Toque no material para somar; use o − e o + para acertar a quantidade.'),
    PassoAjuda(titulo: '3. Pedir', texto: 'O pedido vai para o almoxarife em Requisições. É ele quem dá a baixa no estoque e entrega.'),
  ];

  @override
  ConsumerState<BalcaoTela> createState() => _BalcaoTelaState();
}

enum _Passo { quem, categoria, materiais, pronto }

class _BalcaoTelaState extends ConsumerState<BalcaoTela> {
  _Passo _passo = _Passo.quem;
  String? _local;
  PessoaGrupo? _pessoa;

  /// Prefixo da categoria aberta; '*' = os que a pessoa mais pega.
  String? _categoria;
  final _carrinho = <String, double>{};
  String _busca = '';
  String? _feito;
  bool _esperaGestor = false;
  bool _ouvindoNfc = false;
  Timer? _volta;
  bool _lido = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lido) return;
    _lido = true;
    final q = GoRouterState.of(context).uri.queryParameters;
    final cad = ref.read(cadastrosProvider);
    _local = cad.local(q['local'] ?? '')?.codigo ?? cad.local(ref.read(configuracaoProvider).localPadrao)?.codigo ?? cad.locaisAtivos.first.codigo;
    // o crachá NFC grava o link do balcão com a pessoa: encostou, já entra identificado
    if (q['pessoa'] != null) WidgetsBinding.instance.addPostFrameCallback((_) => _identificar(q['pessoa']!));
  }

  @override
  void dispose() {
    _volta?.cancel();
    super.dispose();
  }

  void _recomecar() => setState(() {
    _volta?.cancel();
    _passo = _Passo.quem;
    _pessoa = null;
    _categoria = null;
    _carrinho.clear();
    _busca = '';
    _feito = null;
  });

  void _avisar(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t, style: const TextStyle(fontSize: 18))));

  void _identificar(String lido) {
    final grupo = ref.read(empresasGrupoProvider);
    final codigo = SugestoesBalcao.pessoaLida(lido, PessoaGrupo.codigoDoTexto);
    final p = codigo == null ? null : grupo.pessoa(codigo);
    if (p == null || !p.ativo) return _avisar('Crachá não encontrado. Toque no seu nome.');
    setState(() {
      _pessoa = p;
      _passo = _Passo.categoria;
    });
  }

  Future<void> _ouvirNfc() async {
    if (_ouvindoNfc) return;
    setState(() => _ouvindoNfc = true);
    while (mounted && _passo == _Passo.quem) {
      try {
        final t = await lerLinkNfc(espera: const Duration(minutes: 10));
        if (t != null && mounted) _identificar(t);
      } catch (e) {
        if (mounted) _avisar('Não deu para ler o crachá: toque no seu nome.');
        break;
      }
    }
    if (mounted) setState(() => _ouvindoNfc = false);
  }

  void _lerQr() {
    var lido = false;
    mostrarModal<void>(
      context,
      titulo: 'Mostre o QR do crachá',
      conteudo: (ctx) => SizedBox(
        height: 360,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Raio.g),
          child: MobileScanner(
            onDetect: (cap) {
              if (lido) return;
              final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (v == null) return;
              lido = true;
              Navigator.of(ctx).pop();
              _identificar(v);
            },
            errorBuilder: (context, e) => const Center(child: Text('A câmera não abriu. Toque no seu nome na lista.')),
          ),
        ),
      ),
      acoes: (ctx) => [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Voltar'))],
    );
  }

  Future<void> _pedir() async {
    final p = _pessoa!;
    final itens = [for (final e in _carrinho.entries) (item: e.key, quantidade: e.value)];
    final notifier = ref.read(requisicoesEstoqueProvider.notifier);
    String? motivo;
    if (notifier.repetidos(p.codigo, _carrinho.keys).isNotEmpty) {
      motivo = await _perguntarMotivo();
      if (motivo == null) return;
    }
    try {
      final r = notifier.pedirRetirada(local: _local!, pessoa: p.codigo, itens: itens, motivo: motivo);
      setState(() {
        _feito = r.codigo;
        _esperaGestor = r.situacao == SituacaoRequisicao.aguardandoAprovacao;
        _passo = _Passo.pronto;
      });
      _volta = Timer(const Duration(seconds: 12), () => mounted ? _recomecar() : null);
    } catch (e) {
      _avisar(e is StateError ? e.message : '$e');
    }
  }

  Future<String?> _perguntarMotivo() => mostrarModal<String>(
    context,
    titulo: ref.read(configuracaoProvider).diasRepeticao == 1 ? 'Você já pegou isso hoje' : 'Você já pegou isso nos últimos ${ref.read(configuracaoProvider).diasRepeticao} dias',
    subtitulo: 'Por que precisa de novo?',
    conteudo: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in ref.read(configuracaoProvider).motivosRepeticao) ...[
          SizedBox(
            height: 64,
            child: FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, m),
              child: Text(m, style: const TextStyle(fontSize: 20)),
            ),
          ),
          const SizedBox(height: Espaco.m),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final grupo = ref.watch(empresasGrupoProvider);
    final motor = ref.watch(motorProvider);
    final historico = ref.watch(requisicoesEstoqueProvider);
    final agora = DateTime.now();
    final local = _local ?? cad.locaisAtivos.first.codigo;
    final disponiveis = {
      for (final i in cad.itens)
        if (i.ativo && !i.categoria.patrimonial && motor.disponivel(i.codigo, local, hoje: agora) > 0) i.codigo: motor.disponivel(i.codigo, local, hoje: agora),
    };

    return TelaPadrao(
      titulo: 'Balcão do almoxarifado',
      subtitulo: cad.local(local)?.nome,
      passos: BalcaoTela.passos,
      filhos: [
        if (_pessoa != null && _passo != _Passo.pronto) _cabecalhoPessoa(grupo),
        if (_carrinho.isNotEmpty && _passo != _Passo.pronto) _barraPedido(cad),
        ...switch (_passo) {
          _Passo.quem => _passoQuem(grupo, cad),
          _Passo.categoria => _passoCategoria(cad, historico, disponiveis),
          _Passo.materiais => _passoMateriais(cad, historico, disponiveis),
          _Passo.pronto => _passoPronto(),
        },
      ],
    );
  }

  List<Widget> _passoQuem(GrupoEmpresas grupo, Cadastros cad) {
    final q = _busca.trim().toLowerCase();
    final pessoas = [
      for (final p in grupo.pessoasAtivas)
        if (q.isEmpty || p.nome.toLowerCase().contains(q)) p,
    ]..sort((a, b) => a.nome.compareTo(b.nome));
    return [
      TituloPasso(
        numero: 1,
        texto: 'Quem é você?',
        direita: DropdownButton<String>(
          isExpanded: true,
          value: _local,
          underline: const SizedBox.shrink(),
          items: [for (final l in cad.locaisAtivos) DropdownMenuItem(value: l.codigo, child: Text(l.nome))],
          onChanged: (v) => setState(() => _local = v),
        ),
      ),
      Superficie(
        child: Wrap(
          spacing: Espaco.g,
          runSpacing: Espaco.m,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.contactless_rounded, size: 56, color: Theme.of(context).colorScheme.primary),
            Text('Encoste o crachá no tablet', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (nfcDisponivel)
              FilledButton.icon(onPressed: _ouvindoNfc ? null : _ouvirNfc, icon: const Icon(Icons.nfc_rounded), label: Text(_ouvindoNfc ? 'Esperando o crachá...' : 'Ligar o leitor do crachá')),
            OutlinedButton.icon(onPressed: _lerQr, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('Mostrar o QR do crachá')),
          ],
        ),
      ),
      Text('Ou toque no seu nome:', style: Theme.of(context).textTheme.titleLarge),
      if (grupo.pessoasAtivas.length > 12)
        TextField(
          onChanged: (v) => setState(() => _busca = v),
          style: const TextStyle(fontSize: 20),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Procurar o nome'),
        ),
      Grade(
        maxColunas: 5,
        larguraMinima: 190,
        filhos: [
          for (final p in pessoas)
            CartaoPessoa(
              pessoa: p,
              empresa: grupo.empresa(p.empresa)?.nome ?? '',
              aoTocar: () => setState(() {
                _pessoa = p;
                _passo = _Passo.categoria;
              }),
            ),
        ],
      ),
      // contingência: ninguém fica sem material
      Center(
        child: SizedBox(
          height: 60,
          child: OutlinedButton.icon(
            onPressed: () => mostrarModal<void>(
              context,
              titulo: 'Não achou o seu nome?',
              conteudo: (ctx) => Column(
                children: [
                  const Icon(Icons.support_agent_rounded, size: 96, color: Cores.alerta),
                  const SizedBox(height: Espaco.g),
                  Text(
                    'Chame o almoxarife.',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: Espaco.p),
                  Text(
                    'Ele faz a sua retirada pelo sistema, em Requisições › Retirada pelo almoxarife, e entrega o material.',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(color: Cores.textoSuave),
                  ),
                ],
              ),
              acoes: (ctx) => [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi'))],
            ),
            icon: const Icon(Icons.help_outline_rounded, size: 26),
            label: const Text('Não achei meu nome', style: TextStyle(fontSize: 20)),
          ),
        ),
      ),
    ];
  }

  List<Widget> _passoCategoria(Cadastros cad, List<RequisicaoEstoque> historico, Map<String, double> disponiveis) {
    final p = _pessoa!;
    final comMaterial = {for (final c in disponiveis.keys) cad.item(c)!.categoria.prefixo};
    final ordem = SugestoesBalcao.categorias(
      historico: historico,
      pessoa: p.codigo,
      setor: p.setor,
      categoriaDoItem: (i) => cad.item(i)?.categoria.prefixo,
      todas: [
        for (final c in cad.categoriasAtivas)
          if (comMaterial.contains(c.prefixo)) c.prefixo,
      ],
    );
    final mais = [
      for (final i in SugestoesBalcao.maisPegos(historico, p.codigo))
        if (disponiveis.containsKey(i)) i,
    ];
    Widget tile(String chave, IconData icone, String nome, String detalhe, {bool destaque = false}) => Toque(
      onTap: () => setState(() {
        _categoria = chave;
        _passo = _Passo.materiais;
      }),
      child: Container(
        padding: const EdgeInsets.all(Espaco.g),
        decoration: BoxDecoration(
          color: destaque ? Color.lerp(Colors.white, Theme.of(context).colorScheme.primary, .1) : Cores.superficie,
          borderRadius: BorderRadius.circular(Raio.xg),
          boxShadow: Sombras.leve,
        ),
        child: Column(
          children: [
            Icon(icone, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: Espaco.m),
            Text(
              nome,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              detalhe,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Cores.textoSuave),
            ),
          ],
        ),
      ),
    );
    return [
      const TituloPasso(numero: 2, texto: 'O que você vai pegar?'),
      Grade(
        maxColunas: 4,
        larguraMinima: 200,
        filhos: [
          if (mais.isNotEmpty) tile('*', Icons.star_rounded, 'Os que você mais pega', Formato.plural(mais.length, 'material', 'materiais'), destaque: true),
          for (final pre in ordem)
            tile(pre, cad.categoria(pre)!.icone, cad.categoria(pre)!.nome, Formato.plural(disponiveis.keys.where((c) => cad.item(c)!.categoria.prefixo == pre).length, 'material', 'materiais')),
        ],
      ),
    ];
  }

  List<Widget> _passoMateriais(Cadastros cad, List<RequisicaoEstoque> historico, Map<String, double> disponiveis) {
    final itens = _categoria == '*'
        ? [
            for (final i in SugestoesBalcao.maisPegos(historico, _pessoa!.codigo))
              if (disponiveis.containsKey(i)) cad.item(i)!,
          ]
        : [
            for (final c in disponiveis.keys)
              if (cad.item(c)!.categoria.prefixo == _categoria) cad.item(c)!,
          ];
    return [
      TituloPasso(
        numero: 3,
        texto: _categoria == '*' ? 'Os que você mais pega' : cad.categoria(_categoria!)?.nome ?? '',
        direita: OutlinedButton.icon(onPressed: () => setState(() => _passo = _Passo.categoria), icon: const Icon(Icons.arrow_back_rounded), label: const Text('Outras categorias')),
      ),
      Grade(
        maxColunas: 4,
        larguraMinima: 220,
        filhos: [
          for (final i in itens)
            CartaoMaterial(
              item: i,
              disponivel: disponiveis[i.codigo]!,
              quantidade: _carrinho[i.codigo] ?? 0,
              critico: ref.watch(configuracaoProvider).itensCriticos.contains(i.codigo),
              aoMudar: (v) => setState(() => v <= 0 ? _carrinho.remove(i.codigo) : _carrinho[i.codigo] = v),
            ),
        ],
      ),
    ];
  }

  List<Widget> _passoPronto() => [
    Superficie(
      child: Column(
        children: [
          const Icon(Icons.check_circle_rounded, size: 120, color: Cores.sucesso),
          const SizedBox(height: Espaco.g),
          Text('Pedido feito!', style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: Espaco.p),
          Text(
            _esperaGestor ? 'Tem item crítico: o gestor aprova e o almoxarife entrega.' : 'Espere o almoxarife entregar.',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Cores.textoSuave),
          ),
          const SizedBox(height: Espaco.m),
          Text(_feito ?? '', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 1)),
          const SizedBox(height: Espaco.gg),
          SizedBox(
            height: 60,
            child: FilledButton(
              onPressed: _recomecar,
              child: const Text('Novo pedido', style: TextStyle(fontSize: 20)),
            ),
          ),
        ],
      ),
    ),
  ];

  Widget _cabecalhoPessoa(GrupoEmpresas grupo) => Superficie(
    child: Row(
      children: [
        AvatarPessoa(_pessoa!.nome, tamanho: 52),
        const SizedBox(width: Espaco.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Olá, ${_pessoa!.nome.replaceAll(RegExp(r'^(Dra?\.)\s*'), '').split(' ').first}!', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              Text(grupo.empresa(_pessoa!.empresa)?.nome ?? '', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Cores.textoSuave)),
            ],
          ),
        ),
        TextButton.icon(onPressed: _recomecar, icon: const Icon(Icons.close_rounded), label: const Text('Não sou eu')),
      ],
    ),
  );

  Widget _barraPedido(Cadastros cad) => Superficie(
    child: Wrap(
      spacing: Espaco.m,
      runSpacing: Espaco.m,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Text('Seu pedido:', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        for (final e in _carrinho.entries) Etiqueta('${Formato.quantidade(e.value)} × ${cad.item(e.key)?.descricao ?? e.key}'),
        SizedBox(
          height: 60,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Cores.sucesso, padding: const EdgeInsets.symmetric(horizontal: 32)),
            onPressed: _pedir,
            icon: const Icon(Icons.send_rounded, size: 26),
            label: const Text('PEDIR', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 1)),
          ),
        ),
      ],
    ),
  );
}
