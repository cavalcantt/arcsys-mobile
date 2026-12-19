import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/enderecos.dart';
import '../dominio/filtro_da_placa.dart';
import '../dominio/leitura.dart';

/// Escolha do item na operação pela placa: primeiro o item da prateleira,
/// depois os itens das categorias que aquele estoque guarda. Dá para buscar
/// pelo número ou nome e para ler o código de barras do produto.
class SeletorItemLocal extends ConsumerStatefulWidget {
  const SeletorItemLocal({super.key, required this.local, required this.selecionado, required this.aoEscolher, this.endereco, this.filtro});
  final String local;

  /// Filtro da placa: só a categoria, a família ou o item dela.
  final FiltroDaPlaca? filtro;
  final String? endereco;
  final String? selecionado;
  final ValueChanged<String> aoEscolher;

  @override
  ConsumerState<SeletorItemLocal> createState() => _SeletorItemLocalState();
}

class _SeletorItemLocalState extends ConsumerState<SeletorItemLocal> {
  String _busca = '';

  Future<void> _lerCodigo() async {
    final lido = await mostrarModal<String>(
      context,
      titulo: 'Ler o código de barras do produto',
      subtitulo: 'Aponte a câmera para o código',
      conteudo: (ctx) => SizedBox(
        height: 320,
        child: MobileScanner(
          onDetect: (cap) {
            final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
            if (v != null && Navigator.of(ctx).canPop()) Navigator.pop(ctx, v);
          },
          errorBuilder: (context, e) => const Center(child: Text('Não deu para abrir a câmera. Busque pelo nome.')),
        ),
      ),
    );
    if (lido == null || !mounted) return;
    final r = Leitura.interpretar(lido, ref.read(cadastrosProvider));
    if (r is ItemEncontrado) {
      widget.aoEscolher(r.item.codigo);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Código $lido não está no cadastro. Cadastre pela tela Ler placa ou código.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final t = Theme.of(context).textTheme;
    final local = cad.local(widget.local);
    final daPrateleira = ref.watch(enderecosProvider).itemEm(widget.local, widget.endereco);
    final doLocal = [
      for (final i in cad.itens)
        if (i.ativo && (local?.guarda(i.categoria) ?? true) && (widget.filtro?.aceita(i) ?? true) && RegrasCadastro.corresponde(i, _busca)) i,
    ]..sort((a, b) => (a.codigo == daPrateleira ? 0 : 1).compareTo(b.codigo == daPrateleira ? 0 : 1));
    final atual = widget.selecionado == null ? null : cad.item(widget.selecionado!);

    if (atual != null) {
      return Container(
        padding: const EdgeInsets.all(Espaco.m),
        decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
        child: Row(
          children: [
            Icon(atual.categoria.icone, size: 28),
            const SizedBox(width: Espaco.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(atual.rotulo, style: t.titleMedium),
                  Text('Aqui: ${Formato.quantidade(motor.saldoItem(atual.codigo, local: widget.local))} ${atual.unidade} · ${atual.categoria.nome}', style: t.bodySmall),
                ],
              ),
            ),
            TextButton(onPressed: () => widget.aoEscolher(''), child: const Text('Trocar')),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _busca = v),
                decoration: const InputDecoration(labelText: 'Qual item? (número ou nome)', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            const SizedBox(width: Espaco.p),
            IconButton.filledTonal(tooltip: 'Ler o código de barras do produto', onPressed: _lerCodigo, icon: const Icon(Icons.qr_code_scanner_rounded)),
          ],
        ),
        const SizedBox(height: Espaco.p),
        for (final i in doLocal.take(8))
          Padding(
            padding: const EdgeInsets.only(bottom: Espaco.p),
            child: OpcaoLista(
              titulo: i.rotulo,
              subtitulo: '${i.codigo == daPrateleira ? 'Desta prateleira · ' : ''}aqui: ${Formato.quantidade(motor.saldoItem(i.codigo, local: widget.local))} ${i.unidade}',
              onTap: () => widget.aoEscolher(i.codigo),
            ),
          ),
        if (doLocal.length > 8) Text('Mais ${doLocal.length - 8}: busque pelo nome ou número.', style: t.bodySmall),
      ],
    );
  }
}

/// Quantidade com botões grandes de - e + (fácil no celular, de luva).
class ContadorGrande extends StatelessWidget {
  const ContadorGrande({super.key, required this.valor, required this.aoMudar, this.unidade, this.passo = 1, this.rotulo = 'Quantidade'});
  final double valor;
  final ValueChanged<double> aoMudar;
  final String? unidade;
  final double passo;
  final String rotulo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(rotulo, style: t.bodySmall),
        const SizedBox(height: Espaco.p),
        Row(
          children: [
            SizedBox(
              width: 64,
              height: 56,
              child: IconButton.filledTonal(tooltip: 'Menos', onPressed: valor - passo < 0 ? null : () => aoMudar(valor - passo), icon: const Icon(Icons.remove_rounded, size: 28)),
            ),
            Expanded(
              child: Text(
                '${Formato.quantidade(valor)} ${unidade ?? ''}',
                textAlign: TextAlign.center,
                style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            SizedBox(
              width: 64,
              height: 56,
              child: IconButton.filled(tooltip: 'Mais', onPressed: () => aoMudar(valor + passo), icon: const Icon(Icons.add_rounded, size: 28)),
            ),
          ],
        ),
      ],
    );
  }
}
