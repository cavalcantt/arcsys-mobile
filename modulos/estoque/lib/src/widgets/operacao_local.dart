import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import 'apoio.dart';
import 'operacao_pecas.dart';

List<ItemCadastro> _itensDoLocal(WidgetRef ref, String local) {
  final cad = ref.watch(cadastrosProvider);
  final motor = ref.watch(motorProvider);
  final l = cad.local(local);
  return [
    for (final i in cad.itens)
      if (i.ativo && ((l?.guarda(i.categoria) ?? true) || motor.saldoItem(i.codigo, local: local) > 0)) i,
  ];
}

/// Contagem do local pelo celular: quem conta não vê o saldo do sistema.
/// No fim, o sistema lança um ajuste para cada diferença.
class ContagemLocal extends ConsumerStatefulWidget {
  const ContagemLocal({super.key, required this.local});
  final String local;

  @override
  ConsumerState<ContagemLocal> createState() => _ContagemLocalState();
}

class _ContagemLocalState extends ConsumerState<ContagemLocal> {
  final _contados = <String, double>{};
  String _busca = '';
  List<({String item, double dif})>? _resultado;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cego = ref.watch(configuracaoProvider).contagemCega;
    final motor = ref.watch(motorProvider);
    final itens = [
      for (final i in _itensDoLocal(ref, widget.local))
        if (RegrasCadastro.corresponde(i, _busca)) i,
    ];
    if (_resultado != null) {
      final difs = _resultado!.where((r) => r.dif.abs() > 1e-9).toList();
      final cad = ref.watch(cadastrosProvider);
      return Superficie(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Contagem fechada', style: t.titleLarge),
            Text(
              '${Formato.plural(_resultado!.length, 'item contado', 'itens contados')} · ${difs.isEmpty ? 'tudo bateu' : Formato.plural(difs.length, 'diferença ajustada', 'diferenças ajustadas')}',
              style: t.bodySmall,
            ),
            const SizedBox(height: Espaco.m),
            for (final d in difs)
              Text('${cad.item(d.item)?.rotulo}: ${d.dif > 0 ? '+' : ''}${Formato.quantidade(d.dif)}', style: t.bodyMedium?.copyWith(color: d.dif < 0 ? Cores.perigo : Cores.sucesso)),
            const SizedBox(height: Espaco.m),
            FilledButton(
              onPressed: () => setState(() {
                _resultado = null;
                _contados.clear();
              }),
              child: const Text('Nova contagem'),
            ),
          ],
        ),
      );
    }
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(cego ? 'Conte o que tem e digite. O sistema só compara no fim.' : 'Conte o que tem e corrija o número.', style: t.bodySmall),
          const SizedBox(height: Espaco.m),
          TextField(
            onChanged: (v) => setState(() => _busca = v),
            decoration: const InputDecoration(labelText: 'Buscar item', prefixIcon: Icon(Icons.search_rounded)),
          ),
          const SizedBox(height: Espaco.m),
          for (final i in itens)
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: Row(
                children: [
                  Icon(
                    _contados.containsKey(i.codigo) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: _contados.containsKey(i.codigo) ? Cores.sucesso : Cores.textoFraco,
                    size: 20,
                  ),
                  const SizedBox(width: Espaco.p),
                  Expanded(child: Text(i.rotulo, style: t.bodyMedium)),
                  IconButton.filledTonal(
                    tooltip: 'Menos um',
                    onPressed: () => setState(() => _contados[i.codigo] = ((_contados[i.codigo] ?? (cego ? 0 : motor.saldoItem(i.codigo, local: widget.local))) - 1).clamp(0, double.infinity)),
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 64,
                    child: Text(
                      _contados.containsKey(i.codigo) ? Formato.quantidade(_contados[i.codigo]!) : (cego ? '-' : Formato.quantidade(motor.saldoItem(i.codigo, local: widget.local))),
                      textAlign: TextAlign.center,
                      style: t.titleMedium,
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Mais um',
                    onPressed: () => setState(() => _contados[i.codigo] = (_contados[i.codigo] ?? (cego ? 0 : motor.saldoItem(i.codigo, local: widget.local))) + 1),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          const SizedBox(height: Espaco.m),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _contados.isEmpty
                ? null
                : () {
                    final a = ref.read(acoesEstoqueProvider);
                    setState(() => _resultado = [for (final e in _contados.entries) (item: e.key, dif: a.conferir(item: e.key, local: widget.local, contado: e.value, motivo: 'Contagem pela placa'))]);
                  },
            icon: const Icon(Icons.fact_check_outlined),
            label: Text('Fechar contagem (${Formato.plural(_contados.length, 'item', 'itens')})'),
          ),
        ],
      ),
    );
  }
}

/// O que tem no local: saldo de cada item, alertas e atalhos para entrada e saída.
class ConsultaLocal extends ConsumerWidget {
  const ConsultaLocal({super.key, required this.local, required this.aoEscolher});
  final String local;

  /// (tipo, item): abre a entrada ou a saída já com o item.
  final void Function(String tipo, String item) aoEscolher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final motor = ref.watch(motorProvider);
    final alertas = {for (final a in ref.watch(alertasProvider)) a.item: a};
    final itens = [
      for (final i in _itensDoLocal(ref, local))
        if (motor.saldoItem(i.codigo, local: local) > 0 || alertas.containsKey(i.codigo)) i,
    ];
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (n, i) in itens.indexed) ...[
            if (n > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Espaco.p),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i.rotulo, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        Text('${Formato.quantidade(motor.saldoItem(i.codigo, local: local))} ${i.unidade} aqui · mínimo ${Formato.quantidade(i.minimo)}', style: t.bodySmall),
                        if (alertas[i.codigo] != null) ...[
                          const SizedBox(height: 4),
                          EtiquetaAlerta(alertas[i.codigo]!.tipo.rotulo, cor: corAlerta(alertas[i.codigo]!.tipo), explicacao: alertas[i.codigo]!.explicacao),
                        ],
                      ],
                    ),
                  ),
                  IconButton(tooltip: 'Saída deste item', onPressed: () => aoEscolher('saida', i.codigo), icon: const Icon(Icons.north_east_rounded)),
                  IconButton(tooltip: 'Entrada deste item', onPressed: () => aoEscolher('entrada', i.codigo), icon: const Icon(Icons.south_west_rounded)),
                ],
              ),
            ),
          ],
          if (itens.isEmpty) const EstadoVazio(titulo: 'Nada aqui', texto: 'Nenhum item com saldo neste local.', icone: Icons.inbox_outlined),
        ],
      ),
    );
  }
}

/// Avisar falta: vira aviso para o estoque e para compras. Não mexe no saldo.
class FaltaLocal extends ConsumerStatefulWidget {
  const FaltaLocal({super.key, required this.local, this.endereco, this.itemInicial});
  final String local;
  final String? endereco;
  final String? itemInicial;

  @override
  ConsumerState<FaltaLocal> createState() => _FaltaLocalState();
}

class _FaltaLocalState extends ConsumerState<FaltaLocal> {
  late String? _item = widget.itemInicial;
  double _qtd = 1;
  String _prioridade = 'Normal';
  final _obs = TextEditingController();
  bool _enviado = false;

  @override
  void dispose() {
    _obs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final i = _item == null ? null : cad.item(_item!);
    if (_enviado) {
      return Superficie(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.mark_chat_read_outlined, color: Cores.sucesso, size: 36),
            const SizedBox(height: Espaco.p),
            Text('Falta avisada', style: t.titleLarge),
            Text('O estoque e o time de cotação receberam o aviso de ${i?.rotulo}.', style: t.bodySmall),
            const SizedBox(height: Espaco.m),
            FilledButton(onPressed: () => setState(() => _enviado = false), child: const Text('Avisar outra falta')),
          ],
        ),
      );
    }
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SeletorItemLocal(local: widget.local, endereco: widget.endereco, selecionado: i?.codigo, aoEscolher: (c) => setState(() => _item = c.isEmpty ? null : c)),
          if (i != null) ...[
            const SizedBox(height: Espaco.g),
            ContadorGrande(rotulo: 'Quanto precisa', valor: _qtd, unidade: i.unidade, aoMudar: (v) => setState(() => _qtd = v)),
            const SizedBox(height: Espaco.g),
            Text('Prioridade', style: t.bodySmall),
            const SizedBox(height: Espaco.p),
            Wrap(
              spacing: Espaco.p,
              children: [
                for (final p in const ['Baixa', 'Normal', 'Alta', 'Urgente']) ChoiceChip(label: Text(p), selected: _prioridade == p, onSelected: (_) => setState(() => _prioridade = p)),
              ],
            ),
            const SizedBox(height: Espaco.g),
            TextField(
              controller: _obs,
              decoration: const InputDecoration(labelText: 'Observação (opcional)'),
            ),
            const SizedBox(height: Espaco.g),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () {
                ref.read(acoesEstoqueProvider).avisarFalta(item: i.codigo, local: widget.local, necessario: _qtd, prioridade: _prioridade, observacao: _obs.text.trim());
                setState(() => _enviado = true);
              },
              icon: const Icon(Icons.report_outlined),
              label: const Text('Avisar falta'),
            ),
          ],
        ],
      ),
    );
  }
}
