import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import 'apoio.dart';
import 'ficha_lote.dart';

/// Validade no celular: o dinheiro em risco em cima, a busca, as faixas em
/// filtro e os lotes na ordem de quem vence primeiro. Tocar abre o lote.
class PainelValidade extends ConsumerStatefulWidget {
  const PainelValidade({super.key});

  @override
  ConsumerState<PainelValidade> createState() => _PainelValidadeState();
}

class _PainelValidadeState extends ConsumerState<PainelValidade> {
  /// 0 todos · 1 vencidos · 2 até 30 dias · 3 até 90 dias
  int _faixa = 0;
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);

    final lotes = [
      for (final s in motor.saldos)
        if (s.validade != null) s,
    ]..sort((a, b) => a.validade!.compareTo(b.validade!));

    int dias(Saldo s) => s.diasParaVencer(hoje) ?? 0;
    int faixaDe(int d) => d < 0
        ? 1
        : d <= 30
        ? 2
        : d <= 90
        ? 3
        : 4;
    bool noFiltro(int f) => switch (_faixa) {
      1 => f == 1,
      2 => f == 2,
      3 => f == 2 || f == 3,
      _ => true,
    };
    List<Saldo> na(List<int> fs) => [
      for (final s in lotes)
        if (fs.contains(faixaDe(dias(s)))) s,
    ];
    double valor(List<int> fs) => na(fs).fold(0.0, (t, s) => t + s.quantidade * motor.custoMedio(s.item));

    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final s in lotes)
        if (noFiltro(faixaDe(dias(s))) && (q.isEmpty || RegrasCadastro.normalizar('${cad.item(s.item)?.rotulo ?? s.item} ${s.lote ?? ''}').contains(q))) s,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.gg),
      children: [
        Text('Validade', style: t.headlineSmall?.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.5)),
        Text('Sai primeiro o que vence antes; vencido vai para descarte', style: t.bodySmall),
        const SizedBox(height: Espaco.g),

        if (podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider))) ...[
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _Numero(icone: Icons.block_rounded, cor: Cores.perigo, rotulo: 'Vencido', valor: Formato.moedaCurta(valor(const [1])), detalhe: Formato.plural(na(const [1]).length, 'lote')),
                ),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: _Numero(
                    icone: Icons.timer_outlined,
                    cor: Cores.alerta,
                    rotulo: 'Vence em 30 dias',
                    valor: Formato.moedaCurta(valor(const [2])),
                    detalhe: Formato.plural(na(const [2]).length, 'lote'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espaco.g),
        ],

        TextField(
          onChanged: (v) => setState(() => _busca = v),
          decoration: const InputDecoration(hintText: 'Buscar lote ou material', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: Espaco.p),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final (i, r) in ['Todos', 'Vencidos', 'Até 30 dias', 'Até 90 dias'].indexed) ...[
                if (i > 0) const SizedBox(width: Espaco.p),
                ChoiceChip(label: Text(r), selected: _faixa == i, onSelected: (_) => setState(() => _faixa = i)),
              ],
            ],
          ),
        ),
        const SizedBox(height: Espaco.m),

        if (lista.isEmpty)
          const EstadoVazio(titulo: 'Nada nesta faixa', texto: 'Nenhum lote vence neste período.', icone: Icons.verified_outlined)
        else
          for (final s in lista.take(40))
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: _CartaoLote(saldo: s, dias: dias(s), faixa: faixaDe(dias(s)), item: cad.item(s.item), local: nomeLocal(cad, s.local)),
            ),
      ],
    );
  }
}

class _Numero extends StatelessWidget {
  const _Numero({required this.icone, required this.cor, required this.rotulo, required this.valor, required this.detalhe});
  final IconData icone;
  final Color cor;
  final String rotulo;
  final String valor;
  final String detalhe;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Superficie(
      padding: const EdgeInsets.all(Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: cor.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icone, size: 17, color: cor),
          ),
          const SizedBox(height: Espaco.p),
          Text(rotulo, style: t.bodySmall),
          Text(valor, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text(detalhe, style: t.bodySmall),
        ],
      ),
    );
  }
}

/// Um lote na lista: o material, o lote e quanto falta para vencer.
class _CartaoLote extends ConsumerWidget {
  const _CartaoLote({required this.saldo, required this.dias, required this.faixa, required this.item, required this.local});
  final Saldo saldo;
  final int dias;
  final int faixa;
  final ItemCadastro? item;
  final String local;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cor = switch (faixa) {
      1 => Cores.perigo,
      2 => Cores.alerta,
      3 => Cores.info,
      _ => Cores.sucesso,
    };
    final i = item;
    return Superficie(
      padding: const EdgeInsets.all(Espaco.m),
      onTap: () => abrirFichaLote(context, ref, saldo),
      child: Row(
        children: [
          if (i == null) const Icon(Icons.inventory_2_outlined, size: 32) else IconeCategoria(i.categoria, cor: cor),
          const SizedBox(width: Espaco.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(i?.rotulo ?? saldo.item, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text('${saldo.lote == null ? 'Sem lote' : 'Lote ${saldo.lote}'} · $local', style: t.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Espaco.p),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${Formato.quantidade(saldo.quantidade)} ${i?.unidade ?? ''}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(
                dias < 0
                    ? 'venceu'
                    : dias == 0
                    ? 'hoje'
                    : 'em $dias dias',
                style: t.bodySmall?.copyWith(color: cor, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
