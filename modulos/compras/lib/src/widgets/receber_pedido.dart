import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';

/// A conferência do recebimento: a nota fiscal e, para cada material
/// controlado por lote, o lote e a validade lidos na embalagem. É aqui que
/// esses dois dados entram no sistema — antes disso eles só existem impressos
/// na caixa, e o sistema não tem como adivinhar nenhum dos dois.
void abrirRecebimento(BuildContext context, WidgetRef ref, PedidoCompra pedido) {
  final cad = ref.read(cadastrosProvider);
  final hoje = ref.read(hojeProvider);
  final veValores = podeFazer(ref.read(usuarioProvider), PermissaoSistema.verValores, ref.read(permissoesSistemaProvider));
  final nf = TextEditingController();
  final lotes = <String, TextEditingController>{};
  final quantidades = <String, TextEditingController>{};
  final validades = <String, DateTime?>{};
  for (final l in pedido.linhas) {
    quantidades[l.item] = TextEditingController(text: Formato.quantidade(l.quantidade));
    if (cad.item(l.item)?.controle != ControleItem.loteValidade) continue;
    lotes[l.item] = TextEditingController();
    validades[l.item] = null;
  }
  final erro = ValueNotifier<String?>(null);

  mostrarModal<void>(
    context,
    titulo: 'Receber ${pedido.codigo}',
    subtitulo: '${cad.fornecedor(pedido.fornecedor)?.nomeFantasia ?? pedido.fornecedor}${veValores ? ' · ${Formato.moeda(pedido.total)}' : ''}',
    conteudo: (ctx) => _Conferencia(pedido: pedido, cad: cad, hoje: hoje, nf: nf, lotes: lotes, quantidades: quantidades, validades: validades, erro: erro, veValores: veValores),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      FilledButton(
        onPressed: () {
          final qtds = <String, double>{};
          for (final l in pedido.linhas) {
            final q = numero(quantidades[l.item]!.text);
            if (q == null || !q.isFinite || q < 0) {
              erro.value = 'Quantidade recebida inválida para ${cad.item(l.item)?.rotulo ?? l.item}.';
              return;
            }
            qtds[l.item] = q;
          }
          final faltando = <String>[];
          final conferidos = <String, LoteRecebido>{};
          for (final e in lotes.entries) {
            if ((qtds[e.key] ?? 0) <= 0) continue;
            final validade = validades[e.key];
            if (e.value.text.trim().isEmpty || validade == null) {
              faltando.add(cad.item(e.key)?.rotulo ?? e.key);
              continue;
            }
            conferidos[e.key] = (lote: e.value.text.trim(), validade: validade);
          }
          if (faltando.isNotEmpty) {
            erro.value = 'Falta o lote e a validade de ${faltando.join(', ')}. Os dois estão impressos na embalagem.';
            return;
          }
          try {
            ref.read(pedidosProvider.notifier).receber(pedido.codigo, notaFiscal: nf.text.trim(), lotes: conferidos, quantidades: qtds);
          } catch (e) {
            erro.value = e is StateError ? e.message : e is ArgumentError ? '${e.message}' : '$e';
            return;
          }
          Navigator.pop(ctx);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${pedido.codigo} recebido. Entrada no estoque e conta a pagar lançadas.')));
        },
        child: const Text('Confirmar recebimento'),
      ),
    ],
  ).whenComplete(() {
    for (final c in [nf, ...lotes.values, ...quantidades.values]) {
      c.dispose();
    }
    erro.dispose();
  });
}

class _Conferencia extends StatefulWidget {
  const _Conferencia({
    required this.pedido,
    required this.cad,
    required this.hoje,
    required this.nf,
    required this.lotes,
    required this.quantidades,
    required this.validades,
    required this.erro,
    required this.veValores,
  });
  final PedidoCompra pedido;
  final Cadastros cad;
  final DateTime hoje;
  final TextEditingController nf;
  final Map<String, TextEditingController> lotes;
  final Map<String, TextEditingController> quantidades;
  final Map<String, DateTime?> validades;
  final ValueNotifier<String?> erro;
  final bool veValores;

  @override
  State<_Conferencia> createState() => _ConferenciaState();
}

class _ConferenciaState extends State<_Conferencia> {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = widget.cad;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DicaSistema(texto: 'Confira as quantidades com a nota. Ao confirmar, o estoque recebe a entrada e o financeiro, a conta a pagar.'),
        const SizedBox(height: Espaco.g),
        TextField(
          controller: widget.nf,
          decoration: const InputDecoration(labelText: 'Nota fiscal', prefixIcon: Icon(Icons.receipt_long_outlined)),
        ),
        ValueListenableBuilder<String?>(
          valueListenable: widget.erro,
          builder: (context, erro, _) => erro == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: Espaco.g),
                  child: Aviso(titulo: 'Não deu para receber', texto: erro, cor: Cores.perigo, icone: Icons.block_rounded),
                ),
        ),
        const SizedBox(height: Espaco.gg),
        Text('O que chegou', style: t.titleMedium),
        const SizedBox(height: Espaco.m),
        for (final l in widget.pedido.linhas)
          Padding(
            padding: const EdgeInsets.only(bottom: Espaco.m),
            child: _Linha(
              item: cad.item(l.item),
              codigo: l.item,
              quantidade: l.quantidade,
              preco: l.preco,
              qtdCtrl: widget.quantidades[l.item]!,
              lote: widget.lotes[l.item],
              validade: widget.validades[l.item],
              hoje: widget.hoje,
              veValores: widget.veValores,
              aoEscolherValidade: (d) => setState(() => widget.validades[l.item] = d),
            ),
          ),
      ],
    );
  }
}

/// Uma linha da nota: o que é, quanto chegou e, quando o material é
/// controlado por lote, o lote e a validade da embalagem.
class _Linha extends StatefulWidget {
  const _Linha({
    required this.item,
    required this.codigo,
    required this.quantidade,
    required this.preco,
    required this.qtdCtrl,
    required this.lote,
    required this.validade,
    required this.hoje,
    required this.veValores,
    required this.aoEscolherValidade,
  });
  final ItemCadastro? item;
  final String codigo;
  final double quantidade;
  final double preco;
  final TextEditingController qtdCtrl;
  final TextEditingController? lote;
  final DateTime? validade;
  final DateTime hoje;
  final bool veValores;
  final ValueChanged<DateTime> aoEscolherValidade;

  @override
  State<_Linha> createState() => _LinhaState();
}

class _LinhaState extends State<_Linha> {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final item = widget.item;
    final lote = widget.lote;
    final validade = widget.validade;
    final completo = lote != null && lote.text.trim().isNotEmpty && validade != null;
    return Superficie(
      padding: const EdgeInsets.all(Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(item?.rotulo ?? widget.codigo, style: t.bodyMedium)),
              const SizedBox(width: Espaco.p),
              Text('${Formato.quantidade(widget.quantidade)} ${item?.unidade ?? ''}${widget.veValores ? ' × ${Formato.moeda(widget.preco)}' : ''}', style: t.bodySmall),
            ],
          ),
          const SizedBox(height: Espaco.p),
          TextField(
            controller: widget.qtdCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: 'Quantidade recebida', suffixText: item?.unidade),
          ),
          if (lote != null && (numero(widget.qtdCtrl.text) ?? 0) > 0) ...[
            const SizedBox(height: Espaco.m),
            TextField(
              controller: lote,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Lote da embalagem'),
            ),
            const SizedBox(height: Espaco.p),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  firstDate: widget.hoje,
                  lastDate: DateTime(widget.hoje.year + 5),
                  initialDate: validade ?? widget.hoje.add(const Duration(days: 180)),
                );
                if (d != null) widget.aoEscolherValidade(d);
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(validade == null ? 'Escolher validade' : 'Vence ${Formato.data(validade)}'),
            ),
            const SizedBox(height: Espaco.p),
            Align(
              alignment: Alignment.centerLeft,
              child: Etiqueta(completo ? 'Conferido' : 'Falta lote e validade', cor: completo ? Cores.sucesso : Cores.alerta),
            ),
          ],
        ],
      ),
    );
  }
}
