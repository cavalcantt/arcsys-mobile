import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import 'apoio.dart';
import 'ficha_item.dart';
import 'pedir_compra.dart';

/// Materiais no celular: o valor guardado em cima, a busca, quatro filtros e
/// a lista enxuta. O detalhe de cada material abre em folha.
class PainelMateriais extends ConsumerStatefulWidget {
  const PainelMateriais({super.key});

  @override
  ConsumerState<PainelMateriais> createState() => _PainelMateriaisState();
}

class _PainelMateriaisState extends ConsumerState<PainelMateriais> {
  String _busca = '';
  int _filtro = 0;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final alertas = ref.watch(alertasProvider);
    final veValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));

    final porItem = <String, List<AlertaEstoque>>{};
    for (final a in alertas) {
      porItem.putIfAbsent(a.item, () => []).add(a);
    }
    bool repor(String c) => (porItem[c] ?? const []).any((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo);
    bool validade(String c) => (porItem[c] ?? const []).any((a) => a.tipo == TipoAlerta.vencido || a.tipo == TipoAlerta.vencendo);
    bool parado(String c) => (porItem[c] ?? const []).any((a) => a.tipo == TipoAlerta.parado);

    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final i in cad.itens)
        if (i.ativo &&
            (q.isEmpty || RegrasCadastro.corresponde(i, _busca)) &&
            switch (_filtro) {
              1 => repor(i.codigo),
              2 => validade(i.codigo),
              3 => parado(i.codigo),
              _ => true,
            })
          i,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.gg),
      children: [
        Text('Materiais', style: t.headlineSmall?.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.5)),
        Text('Toque num material para ver onde está e lançar', style: t.bodySmall),
        const SizedBox(height: Espaco.g),

        IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: veValores
                    ? _Numero(icone: Icons.savings_outlined, rotulo: 'Guardado', valor: Formato.moedaCurta(motor.valorTotal))
                    : _Numero(icone: Icons.inventory_2_outlined, rotulo: 'Materiais', valor: Formato.inteiro(cad.itens.where((i) => i.ativo).length)),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: _Numero(icone: Icons.trending_down_rounded, cor: Cores.alerta, rotulo: 'Para repor', valor: Formato.inteiro(cad.itens.where((i) => repor(i.codigo)).length)),
              ),
            ],
          ),
        ),
        const SizedBox(height: Espaco.g),

        TextField(
          onChanged: (v) => setState(() => _busca = v),
          decoration: const InputDecoration(hintText: 'Buscar por nome, código ou categoria', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: Espaco.p),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final (i, r) in ['Todos', 'Repor', 'Validade', 'Parados'].indexed) ...[
                if (i > 0) const SizedBox(width: Espaco.p),
                ChoiceChip(label: Text(r), selected: _filtro == i, onSelected: (_) => setState(() => _filtro = i)),
              ],
            ],
          ),
        ),
        const SizedBox(height: Espaco.m),

        if (lista.isEmpty)
          const EstadoVazio(titulo: 'Nada encontrado', texto: 'Mude a busca ou o filtro.', icone: Icons.inventory_2_outlined)
        else
          for (final i in lista.take(40))
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: _CartaoMaterial(item: i, motor: motor, hoje: hoje, alertas: porItem[i.codigo] ?? const [], cad: cad),
            ),
        if (lista.length > 40)
          Padding(
            padding: const EdgeInsets.only(top: Espaco.p),
            child: Text('Mostrando 40 de ${lista.length}. Use a busca para achar o resto.', style: t.bodySmall, textAlign: TextAlign.center),
          ),
      ],
    );
  }
}

class _Numero extends StatelessWidget {
  const _Numero({required this.icone, required this.rotulo, required this.valor, this.cor});
  final IconData icone;
  final String rotulo;
  final String valor;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = cor ?? Theme.of(context).colorScheme.primary;
    return Superficie(
      padding: const EdgeInsets.all(Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: c.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icone, size: 17, color: c),
          ),
          const SizedBox(height: Espaco.p),
          Text(rotulo, style: t.bodySmall),
          Text(valor, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// Um material na lista: nome, onde está e o saldo. O resto é no detalhe.
class _CartaoMaterial extends ConsumerWidget {
  const _CartaoMaterial({required this.item, required this.motor, required this.hoje, required this.alertas, required this.cad});
  final ItemCadastro item;
  final MotorEstoque motor;
  final DateTime hoje;
  final List<AlertaEstoque> alertas;
  final Cadastros cad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    // o número grande é o que dá para usar; lote vencido aparece à parte,
    // porque está na prateleira mas não atende ninguém
    final saldo = motor.disponivelItem(item.codigo, hoje: hoje);
    final vencido = motor.vencidoItem(item.codigo, hoje: hoje);
    final principal = alertas.isEmpty ? null : alertas.first;
    final porLocal = motor.saldoPorLocal(item.codigo);
    final cor = principal == null ? Cores.sucesso : corAlerta(principal.tipo);

    return Superficie(
      padding: const EdgeInsets.all(Espaco.m),
      onTap: () => abrirFichaItem(context, ref, item.codigo),
      child: Row(
        children: [
          ImagemCategoria(item.categoria, tamanho: 46),
          const SizedBox(width: Espaco.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.descricao, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(['Nº ${item.codigo}', if (porLocal.isNotEmpty) nomeLocal(cad, porLocal.keys.first), if (porLocal.length > 1) '+${porLocal.length - 1}'].join(' · '), style: t.bodySmall),
                if (principal != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: Espaco.p,
                      runSpacing: Espaco.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        EtiquetaAlerta(principal.tipo.rotulo, cor: cor, explicacao: principal.explicacao),
                        if (principal.tipo == TipoAlerta.semSaldo || principal.tipo == TipoAlerta.abaixoMinimo)
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(horizontal: Espaco.p),
                            ),
                            onPressed: () => abrirPedidoDeCompra(context, ref, item: item.codigo),
                            child: const Text('Pedir'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Espaco.p),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(Formato.quantidade(saldo), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text(item.unidade, style: t.bodySmall),
              if (vencido > 0.009)
                Text(
                  '+${Formato.quantidade(vencido)} vencido',
                  style: t.bodySmall?.copyWith(color: Cores.perigo, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
