import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'leitor_partes.dart';

/// Leitor no celular, no jeito dos apps de câmera: a imagem ocupa a tela
/// inteira e já abre lendo, sem rolagem. Em cima ficam o modo e a ajuda; no
/// meio, a moldura com a linha que varre; embaixo, o botão redondo, a
/// lanterna e o teclado.
///
/// O QR da placa ou do produto e a tag NFC dão no mesmo lugar: o pop-up para
/// confirmar a entrada ou a saída. O que foi lido aparece em cartão por cima,
/// nunca numa lista que rola.
class LeitorCelular extends StatefulWidget {
  const LeitorCelular({super.key, required this.aoLer, required this.aoFotografar, this.aoAjuda});

  /// Recebe o texto lido (QR, código de barras, link da tag ou digitado).
  final ValueChanged<String> aoLer;
  final ValueChanged<ImageSource> aoFotografar;

  /// Abre o "Como funciona" da tela.
  final VoidCallback? aoAjuda;

  @override
  State<LeitorCelular> createState() => _LeitorCelularState();
}

class _LeitorCelularState extends State<LeitorCelular> with SingleTickerProviderStateMixin {
  int _modo = 0;
  MobileScannerController? _camera;
  bool _aberta = false;
  bool _lanterna = false;
  bool _esperandoNfc = false;
  late final AnimationController _varredura = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    // a câmera já abre: ler é a única coisa que se faz nesta tela
    _abrir();
  }

  @override
  void dispose() {
    _varredura.dispose();
    _camera?.dispose();
    super.dispose();
  }

  void _abrir() {
    _camera ??= MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
    setState(() => _aberta = true);
  }

  void _fechar() {
    _camera?.stop();
    setState(() {
      _aberta = false;
      _lanterna = false;
    });
  }

  void _trocarModo(int v) {
    if (v == _modo) return;
    _fechar();
    setState(() => _modo = v);
    if (v == 0) _abrir();
  }

  void _lido(String v) {
    _fechar();
    widget.aoLer(v);
  }

  Future<void> _digitar() async {
    // sem controlador: o pop-up ainda se desenha enquanto fecha
    var texto = '';
    final v = await mostrarCartaoAcao<String>(
      context,
      construir: (ctx) => ConteudoCartaoAcao(
        ilustracao: const Caixa3D(tamanho: 72),
        titulo: 'Digitar o código',
        texto: 'Número do item, código de barras ou código da placa (ex.: 1, 2 ou número do item).',
        miolo: TextField(
          autofocus: true,
          onChanged: (v) => texto = v,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(labelText: 'Código', prefixIcon: Icon(Icons.keyboard_outlined)),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        principal: 'Ler',
        aoPrincipal: () => Navigator.pop(ctx, texto),
        secundario: 'Cancelar',
      ),
    );
    if (v != null && v.trim().isNotEmpty) widget.aoLer(v.trim());
  }

  Future<void> _lerNfc() async {
    setState(() => _esperandoNfc = true);
    try {
      final lido = await lerLinkNfc();
      if (lido != null) widget.aoLer(lido);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Unsupported operation: ', ''))));
    } finally {
      if (mounted) setState(() => _esperandoNfc = false);
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Cores.texto,
    child: Stack(
      fit: StackFit.expand,
      children: [
        switch (_modo) {
          0 => _camerinha(context),
          1 => _nfc(context),
          _ => _rotulo(context),
        },
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Espaco.g),
            child: Column(
              children: [
                _topo(context),
                const Spacer(),
                _dica(context),
                const SizedBox(height: Espaco.g),
                _botoes(context),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  /// Em cima: voltar, o modo e a ajuda.
  Widget _topo(BuildContext context) => Row(
    children: [
      Redondo(icone: Icons.arrow_back_rounded, dica: 'Voltar', aoTocar: () => Navigator.of(context).maybePop()),
      const SizedBox(width: Espaco.p),
      Expanded(
        child: AlvoAjuda(
          id: 'modo',
          child: SeletorCapsulaFluida<int>(
            valorSelecionado: _modo,
            itens: const [
              ItemCapsula(valor: 0, rotulo: 'QR', icone: Icons.qr_code_scanner_rounded),
              ItemCapsula(valor: 1, rotulo: 'NFC', icone: Icons.nfc_rounded),
              ItemCapsula(valor: 2, rotulo: 'Rótulo', icone: Icons.photo_camera_outlined),
            ],
            aoMudar: _trocarModo,
          ),
        ),
      ),
      if (widget.aoAjuda != null) ...[const SizedBox(width: Espaco.p), Redondo(icone: Icons.help_outline_rounded, dica: 'Como funciona', aoTocar: widget.aoAjuda!)],
    ],
  );

  Widget _dica(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Cores.texto.withValues(alpha: .55), borderRadius: BorderRadius.circular(Raio.total)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: Espaco.p),
      child: Text(
        switch (_modo) {
          0 => 'Aponte para o QR da placa ou para o código de barras.',
          1 => 'Encoste o celular na placa.',
          _ => 'Fotografe o rótulo: lemos nome, marca, lote e validade.',
        },
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white),
      ),
    ),
  );

  /// A câmera ocupando tudo, com a moldura e a linha que varre.
  Widget _camerinha(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_aberta && _camera != null)
          MobileScanner(
            controller: _camera,
            fit: BoxFit.cover,
            onDetect: (cap) {
              final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (v != null) _lido(v);
            },
            errorBuilder: (context, e) => SemCamera(erro: e.errorCode.name, aoDigitar: _digitar),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [cor.withValues(alpha: .25), Cores.texto]),
            ),
            child: const Center(child: Caixa3D(tamanho: 150)),
          ),
        _alvo(context),
      ],
    );
  }

  /// A moldura quadrada no meio, com a linha de leitura.
  Widget _alvo(BuildContext context) {
    final parado = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Center(
      child: LayoutBuilder(
        builder: (context, c) {
          final lado = (c.maxWidth - Espaco.xg * 2).clamp(120.0, c.maxHeight * .46);
          return SizedBox(
            width: lado,
            height: lado,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const CustomPaint(painter: Moldura()),
                if (!parado && _modo == 0)
                  AnimatedBuilder(
                    animation: _varredura,
                    builder: (context, _) => Align(
                      alignment: Alignment(0, _varredura.value * 2 - 1),
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: Espaco.g),
                        decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0), Colors.white, Colors.white.withValues(alpha: 0)])),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _nfc(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    final t = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [cor.withValues(alpha: .30), Cores.texto]),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                if (_esperandoNfc) const Pulso(cor: Colors.white, tamanho: 130),
                Container(
                  width: 118,
                  height: 118,
                  decoration: const BoxDecoration(color: Cores.superficie, shape: BoxShape.circle, boxShadow: Sombras.leve),
                  child: Icon(Icons.nfc_rounded, size: 58, color: cor),
                ),
              ],
            ),
            const SizedBox(height: Espaco.g),
            Text(
              _esperandoNfc ? 'Aproxime da placa' : 'Tag NFC',
              style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
            ),
            if (!nfcDisponivel)
              Padding(
                padding: const EdgeInsets.fromLTRB(Espaco.xg, Espaco.p, Espaco.xg, 0),
                child: Text(
                  'Neste aparelho, encoste com a tela desbloqueada: a placa abre o link sozinha.',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium?.copyWith(color: Colors.white70),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _rotulo(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [cor.withValues(alpha: .25), Cores.texto]),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Center(child: Caixa3D(forma: FormaCaixa3D.pilha, tamanho: 150)),
          _alvo(context),
        ],
      ),
    );
  }

  /// Linha de baixo: um botão de cada lado e o grande redondo no meio.
  Widget _botoes(BuildContext context) {
    final (iconeMeio, dicaMeio, acaoMeio) = switch (_modo) {
      0 => (_aberta ? Icons.close_rounded : Icons.qr_code_scanner_rounded, _aberta ? 'Fechar a câmera' : 'Abrir a câmera', _aberta ? _fechar : _abrir),
      1 => (Icons.nfc_rounded, 'Ler a tag NFC', _esperandoNfc || !nfcDisponivel ? null : _lerNfc),
      _ => (Icons.photo_camera_rounded, 'Tirar foto do rótulo', () => widget.aoFotografar(ImageSource.camera)),
    };
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        if (_modo == 2)
          Redondo(icone: Icons.image_outlined, dica: 'Escolher uma foto', aoTocar: () => widget.aoFotografar(ImageSource.gallery))
        else
          Redondo(icone: Icons.keyboard_outlined, dica: 'Digitar o código', aoTocar: _digitar),
        Disparo(icone: iconeMeio, dica: dicaMeio, aoTocar: acaoMeio),
        if (_modo == 0)
          Redondo(
            icone: _lanterna ? Icons.flash_on_rounded : Icons.flash_off_rounded,
            dica: _lanterna ? 'Apagar a lanterna' : 'Acender a lanterna',
            ativo: _lanterna,
            aoTocar: _aberta
                ? () {
                    _camera?.toggleTorch();
                    setState(() => _lanterna = !_lanterna);
                  }
                : null,
          )
        else
          Redondo(icone: Icons.keyboard_outlined, dica: 'Digitar o código', aoTocar: _digitar),
      ],
    );
  }
}
