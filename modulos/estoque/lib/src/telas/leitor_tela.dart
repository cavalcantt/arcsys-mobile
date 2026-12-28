import 'dart:typed_data';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/consulta_produto.dart';
import '../dados/providers.dart';
import '../dominio/enderecos.dart';
import '../dominio/leitura.dart';
import '../widgets/cadastro_material.dart';
import '../widgets/ficha_item.dart';
import '../widgets/formularios.dart';
import '../widgets/leitor_celular.dart';
import '../widgets/o_que_tem_aqui.dart';
import '../widgets/operacao_rapida.dart';
import '../widgets/resultado_leitura.dart';

/// Ler com a câmera: o código de barras ou o QR da etiqueta diz o que é o
/// item; a foto do rótulo preenche o cadastro de um produto novo. A pessoa
/// só confere.
class LeitorTela extends ConsumerStatefulWidget {
  const LeitorTela({super.key});

  static const passos = [
    PassoAjuda(
      titulo: 'Ler com a câmera',
      texto: 'Aponte para o código de barras do produto ou para o QR da etiqueta. Se o item já existe, ele abre com as ações de entrada e saída. Se é novo, o sistema busca o produto e preenche o cadastro.',
    ),
    PassoAjuda(
      alvo: 'modo',
      titulo: 'Código ou foto',
      texto: '"Código ou QR" lê códigos. "Foto do rótulo" lê o que está escrito na embalagem (nome, marca, peso, lote e validade) quando o produto não tem código ou não está na base.',
    ),
    PassoAjuda(alvo: 'resultado', titulo: 'Conferir', texto: 'Nada é salvo sozinho: o cadastro abre preenchido para a pessoa conferir. A leitura diz de onde veio cada informação.'),
  ];

  static const passosCelular = [
    PassoAjuda(
      titulo: 'Ler placa ou código',
      texto: 'O QR da placa e a tag NFC dão no mesmo lugar: abre o cartão para escolher entrada ou saída e confirmar a quantidade, digitando ou no menos e mais.',
    ),
    PassoAjuda(
      alvo: 'modo',
      titulo: 'QR, NFC ou rótulo',
      texto: '"QR ou código" usa a câmera. "Tag NFC" lê a placa encostando o celular. "Rótulo" fotografa a embalagem para cadastrar um produto novo.',
    ),
    PassoAjuda(alvo: 'resultado', titulo: 'O que foi lido', texto: 'Produto novo abre o cadastro preenchido para conferir. Nada é salvo sozinho.'),
  ];

  @override
  ConsumerState<LeitorTela> createState() => _LeitorTelaState();
}

class _LeitorTelaState extends ConsumerState<LeitorTela> {
  int _modo = 0;
  bool _cameraAberta = false;
  MobileScannerController? _camera;
  final _digitado = TextEditingController();
  ResultadoCodigo? _codigo;
  ProdutoLido? _lido;
  Uint8List? _foto;
  String? _erro;
  bool _carregando = false;
  String? _queryLida;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final q = GoRouterState.of(context).uri.queryParameters['q']?.trim();
    if (q != null && q.isNotEmpty && q != _queryLida) {
      _queryLida = q;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ler(q);
      });
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    _digitado.dispose();
    super.dispose();
  }

  void _abrirCamera() {
    _camera ??= MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
    setState(() => _cameraAberta = true);
  }

  void _fecharCamera() {
    _camera?.stop();
    setState(() => _cameraAberta = false);
  }

  Future<void> _ler(String bruto) async {
    if (bruto.trim().isEmpty) return;
    _fecharCamera();
    final cad = ref.read(cadastrosProvider);
    final r = Leitura.interpretar(bruto, cad);
    if (r is PlacaLida) {
      context.go('/i/${r.codigo}');
      return;
    }
    if (r is CrachaEncontrado) {
      context.go(Uri(path: '/estoque/balcao', queryParameters: {'pessoa': r.pessoa}).toString());
      return;
    }
    if (r is CategoriaEncontrada) {
      final config = ref.read(configuracaoProvider);
      final local = cad.local(config.localPadrao)?.codigo ?? cad.locaisAtivos.firstOrNull?.codigo ?? 'ALM';
      context.go(
        Uri(
          path: '/estoque/operacao',
          queryParameters: {
            'tipo': 'saida',
            'local': local,
            'cat': r.categoria.prefixo,
            'filtro': r.categoria.nome,
            'placa': 'CAT-${r.categoria.codigo ?? r.categoria.prefixo}',
          },
        ).toString(),
      );
      return;
    }
    if (r is SetorEncontrado) {
      final config = ref.read(configuracaoProvider);
      final local = cad.local(config.localPadrao)?.codigo ?? cad.locaisAtivos.firstOrNull?.codigo ?? 'ALM';
      context.go(
        Uri(
          path: '/estoque/operacao',
          queryParameters: {
            'tipo': 'saida',
            'local': local,
            'setor': r.setor.codigo,
            'placa': 'SETOR-${r.setor.codigo}',
          },
        ).toString(),
      );
      return;
    }
    setState(() {
      _codigo = r;
      _lido = null;
      _erro = null;
    });
    final celular = MediaQuery.sizeOf(context).width < Quebra.celular;
    // celular: leu um item, abre o pop-up para confirmar a quantidade
    if (r is ItemEncontrado && celular) {
      lancarItemRapido(context, ref, r.item.codigo, lote: r.lote);
      return;
    }
    if (r is ProdutoNovo) {
      setState(() => _carregando = true);
      try {
        final p = await ref.read(consultaProdutoProvider).porCodigoDeBarras(r.gtin, cad);
        if (!mounted) return;
        setState(() {
          _lido = p;
          if (p == null) _erro = 'Este código não está na base de produtos. Tire uma foto do rótulo para preencher o cadastro.';
        });
      } on FalhaLeitura catch (e) {
        if (mounted) setState(() => _erro = e.mensagem);
      } finally {
        if (mounted) setState(() => _carregando = false);
      }
    }
    if (celular && mounted) await mostrarResultadoLeitura(context, ref, codigo: _codigo, lido: _lido, erro: _erro);
  }

  Future<void> _fotografar(ImageSource origem) async {
    final x = await ImagePicker().pickImage(source: origem, maxWidth: 1600, imageQuality: 85);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    setState(() {
      _foto = bytes;
      _carregando = true;
      _erro = null;
      _lido = null;
      _codigo = null;
    });
    try {
      final p = await ref.read(consultaProdutoProvider).lerRotulo(bytes, x.mimeType ?? 'image/jpeg', ref.read(cadastrosProvider));
      if (mounted) setState(() => _lido = p);
    } on FalhaLeitura catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
    if (mounted && MediaQuery.sizeOf(context).width < Quebra.celular) {
      await mostrarResultadoLeitura(context, ref, lido: _lido, erro: _erro);
    }
  }

  @override
  Widget build(BuildContext context) {
    final consulta = ref.watch(consultaProdutoProvider);
    if (MediaQuery.sizeOf(context).width < Quebra.celular) {
      // celular: a câmera ocupa a tela e já abre lendo; o que foi lido vem em
      // cartão por cima, então aqui nada rola
      return LeitorCelular(aoLer: _ler, aoFotografar: _fotografar, aoAjuda: () => mostrarPassoAPasso(context, LeitorTela.passosCelular));
    }
    return TelaPadrao(
      titulo: 'Ler placa ou código',
      subtitulo: 'Código de barras, QR da etiqueta ou foto do rótulo',
      passos: LeitorTela.passos,
      filhos: [
        AlvoAjuda(
          id: 'modo',
          child: SeletorCapsulaFluida<int>(
            valorSelecionado: _modo,
            itens: const [
              ItemCapsula(valor: 0, rotulo: 'Código ou QR', icone: Icons.qr_code_scanner_rounded),
              ItemCapsula(valor: 1, rotulo: 'Foto do rótulo', icone: Icons.photo_camera_outlined),
            ],
            aoMudar: (v) {
              _fecharCamera();
              setState(() => _modo = v);
            },
          ),
        ),
        BarraAcoesLista(
          acoes: [OutlinedButton.icon(onPressed: () => context.go('/estoque/etiquetas'), icon: const Icon(Icons.qr_code_2_rounded, size: 18), label: const Text('Etiquetas QR'))],
        ),
        if (_modo == 0) _areaCodigo() else _areaFoto(consulta.leitorConfigurado),
        AlvoAjuda(id: 'resultado', child: _resultado()),
      ],
    );
  }

  Widget _areaCodigo() => Superficie(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_cameraAberta && _camera != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(Raio.m),
            child: SizedBox(
              height: 300,
              child: MobileScanner(
                controller: _camera,
                onDetect: (cap) {
                  final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
                  if (v != null) _ler(v);
                },
                errorBuilder: (context, e) => Center(
                  child: Padding(padding: const EdgeInsets.all(Espaco.g), child: Text('Não deu para abrir a câmera (${e.errorCode.name}). Digite o código abaixo.')),
                ),
              ),
            ),
          )
        else
          Wrap(
            spacing: Espaco.p,
            runSpacing: Espaco.p,
            children: [
              FilledButton.icon(onPressed: _abrirCamera, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('Abrir a câmera')),
              if (nfcDisponivel)
                OutlinedButton.icon(
                  onPressed: () async {
                    final m = ScaffoldMessenger.of(context);
                    m.showSnackBar(const SnackBar(content: Text('Aproxime o celular da placa...')));
                    try {
                      final lido = await lerLinkNfc();
                      if (lido != null) _ler(lido);
                    } catch (e) {
                      m.showSnackBar(SnackBar(content: Text('Não leu a tag: $e')));
                    }
                  },
                  icon: const Icon(Icons.nfc_rounded),
                  label: const Text('Ler tag NFC'),
                ),
            ],
          ),
        if (_cameraAberta) ...[const SizedBox(height: Espaco.p), TextButton(onPressed: _fecharCamera, child: const Text('Fechar a câmera'))],
        const SizedBox(height: Espaco.g),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _digitado,
                onSubmitted: _ler,
                decoration: const InputDecoration(labelText: 'Ou digite o código (barras, QR ou número do item)', prefixIcon: Icon(Icons.keyboard_outlined)),
              ),
            ),
            const SizedBox(width: Espaco.m),
            OutlinedButton(onPressed: () => _ler(_digitado.text), child: const Text('Ler')),
          ],
        ),
      ],
    ),
  );

  Widget _areaFoto(bool configurado) => Superficie(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!configurado) ...[
          const DicaSistema(texto: 'Leitor de rótulo em modo demonstração: a leitura devolve um exemplo. Para ler de verdade, publique a função ler-rotulo e informe o endereço no build.'),
          const SizedBox(height: Espaco.g),
        ],
        Wrap(
          spacing: Espaco.p,
          runSpacing: Espaco.p,
          children: [
            FilledButton.icon(onPressed: () => _fotografar(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Tirar foto do rótulo')),
            OutlinedButton.icon(onPressed: () => _fotografar(ImageSource.gallery), icon: const Icon(Icons.image_outlined), label: const Text('Escolher uma foto')),
          ],
        ),
        if (_foto != null) ...[
          const SizedBox(height: Espaco.g),
          ClipRRect(
            borderRadius: BorderRadius.circular(Raio.m),
            child: Image.memory(_foto!, height: 220, fit: BoxFit.contain),
          ),
        ],
      ],
    ),
  );

  Widget _resultado() {
    final t = Theme.of(context).textTheme;
    if (_carregando) {
      return const Superficie(
        child: Row(
          children: [
            SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
            SizedBox(width: Espaco.m),
            Text('Lendo...'),
          ],
        ),
      );
    }
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final r = _codigo;
    if (r is ItemEncontrado) {
      final i = r.item;
      return CartaoItem(
        inicio: const Icon(Icons.check_circle_rounded, color: Cores.sucesso, size: 32),
        titulo: i.rotulo,
        subtitulo: '${r.lote == null ? '' : 'Lote ${r.lote} · '}${i.categoria.nome} · dá para usar ${Formato.quantidade(motor.disponivelItem(i.codigo, hoje: ref.watch(hojeProvider)))} ${i.unidade}',
        direita: Wrap(
          spacing: Espaco.p,
          runSpacing: Espaco.p,
          children: [
            OutlinedButton(onPressed: () => abrirFichaItem(context, ref, i.codigo), child: const Text('Ficha')),
            OutlinedButton(
              onPressed: () => abrirSaida(context, ref, item: i.codigo),
              child: const Text('Saída'),
            ),
            FilledButton(
              onPressed: () => abrirEntrada(context, ref, item: i.codigo),
              child: const Text('Entrada'),
            ),
          ],
        ),
      );
    }
    if (r is EnderecoEncontrado) {
      final aqui = ref.watch(enderecosProvider).itemEm(r.local, r.endereco);
      return CartaoItem(
        inicio: const Icon(Icons.shelves, size: 30),
        titulo: '${cad.local(r.local)?.nome ?? r.local} · prateleira ${r.endereco}',
        subtitulo: aqui == null ? 'Posição livre' : 'Guarda ${cad.item(aqui)?.rotulo ?? aqui}',
        direita: FilledButton(
          onPressed: () => abrirOQueTemAqui(context, ref, local: r.local, endereco: aqui == null ? null : r.endereco),
          child: Text(aqui == null ? 'Ver o local' : 'O que tem aqui'),
        ),
      );
    }
    if (_lido != null) {
      final p = _lido!;
      Widget campo(String rotulo, String? valor) => valor == null || valor.isEmpty
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  SizedBox(width: 110, child: Text(rotulo, style: t.bodySmall)),
                  Expanded(child: Text(valor, style: t.bodyMedium)),
                ],
              ),
            );
      return Secao(
        titulo: p.descricaoCompleta,
        subtitulo: 'Lido por: ${p.fonte}',
        acao: FilledButton.icon(
          onPressed: () => abrirCadastroMaterial(context, ref, lido: p),
          icon: const Icon(Icons.fact_check_outlined, size: 18),
          label: const Text('Conferir e cadastrar'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            campo('Marca', p.marca),
            campo('Conteúdo', p.conteudo),
            campo('Código de barras', p.gtin),
            campo('Categoria', p.categoria == null ? 'Escolher no cadastro' : cad.categoria(p.categoria!)?.nome),
            campo('Unidade', p.unidade),
            campo('Lote', p.lote),
            campo('Validade', p.validade == null ? null : Formato.data(p.validade!)),
            if (p.confianca == 'baixa' || p.observacao != null) ...[
              const SizedBox(height: Espaco.p),
              Aviso(titulo: 'Confira com atenção', texto: p.observacao ?? 'A leitura teve pouca certeza.', icone: Icons.visibility_outlined),
            ],
          ],
        ),
      );
    }
    if (_erro != null) {
      return Aviso(
        titulo: 'Não achei',
        texto: _erro!,
        acao: r is ProdutoNovo
            ? Wrap(
                spacing: Espaco.p,
                children: [
                  TextButton(onPressed: () => setState(() => _modo = 1), child: const Text('Foto do rótulo')),
                  TextButton(
                    onPressed: () => abrirCadastroMaterial(
                      context,
                      ref,
                      lido: ProdutoLido(descricao: '', gtin: r.gtin, fonte: 'Código de barras lido'),
                    ),
                    child: const Text('Cadastrar com o código'),
                  ),
                ],
              )
            : null,
      );
    }
    if (r is CodigoDesconhecido) {
      return Aviso(titulo: 'Código não reconhecido', texto: '"${r.bruto}" não é um item, uma etiqueta do sistema nem um código de barras válido.');
    }
    return const EstadoVazio(titulo: 'Pronto para ler', texto: 'Abra a câmera ou tire a foto do rótulo. O resultado aparece aqui.', icone: Icons.center_focus_weak_rounded);
  }
}
