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

/// Materiais no celular: resumo em quantidades em cima (sem valores em reais),
/// busca, quatro filtros e a lista enxuta. O detalhe de cada material abre em
/// folha.
class PainelMateriais extends ConsumerStatefulWidget {
  const PainelMateriais({super.key, this.filtroInicial = 0});
  final int filtroInicial;

  @override
  ConsumerState<PainelMateriais> createState() => _PainelMateriaisState();
}

class _PainelMateriaisState extends ConsumerState<PainelMateriais> {
  String _busca = '';
  late int _filtro;

  @override
  void initState() {
    super.initState();
    _filtro = widget.filtroInicial;
  }

  @override
  void didUpdateWidget(covariant PainelMateriais oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filtroInicial != widget.filtroInicial) {
      _filtro = widget.filtroInicial;
    }
  }

  Future<void> _abrirModalReposicao(List<ItemCadastro> itensRepor, MotorEstoque motor, DateTime hoje) async {
    final escolhido = await mostrarCartaoAcao<String>(
      context,
      construir: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return ConteudoCartaoAcao(
          ilustracao: const BolhaCelular(icone: Icons.trending_down_rounded, cor: Cores.alerta, tamanho: 60),
          titulo: 'Itens para repor',
          texto: 'Toque em pedir para enviar a solicitação direto ao time de compras.',
          miolo: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in itensRepor.take(12)) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: Espaco.p),
                      padding: const EdgeInsets.all(Espaco.m),
                      decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.descricao, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                                Text(
                                  'Saldo ${Formato.quantidade(motor.disponivelItem(item.codigo, hoje: hoje))} ${item.unidade} · mínimo ${Formato.quantidade(item.minimo)}',
                                  style: t.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: Espaco.p),
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(horizontal: Espaco.m),
                            ),
                            onPressed: () => Navigator.pop(ctx, item.codigo),
                            child: const Text('Pedir'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (itensRepor.length > 12)
                    Text('e mais ${itensRepor.length - 12} itens na lista filtrada.', style: t.bodySmall, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
          principal: 'Solicitar compra',
          aoPrincipal: () => Navigator.pop(ctx, itensRepor.first.codigo),
          secundario: 'Ver lista filtrada',
        );
      },
    );
    if (escolhido != null && mounted) {
      await abrirPedidoDeCompra(context, ref, item: escolhido);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final alertas = ref.watch(alertasProvider);

    final porItem = <String, List<AlertaEstoque>>{};
    for (final a in alertas) {
      porItem.putIfAbsent(a.item, () => []).add(a);
    }
    bool repor(String c) => (porItem[c] ?? const []).any((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo);
    bool validade(String c) => (porItem[c] ?? const []).any((a) => a.tipo == TipoAlerta.vencido || a.tipo == TipoAlerta.vencendo);
    bool parado(String c) => (porItem[c] ?? const []).any((a) => a.tipo == TipoAlerta.parado);

    final ativos = cad.itens.where((i) => i.ativo).toList();
    final totalUnidades = ativos.fold<double>(0, (s, i) => s + motor.disponivelItem(i.codigo, hoje: hoje));
    final itensRepor = ativos.where((i) => repor(i.codigo)).toList();

    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final i in ativos)
        if ((q.isEmpty || RegrasCadastro.corresponde(i, _busca)) &&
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Numero(
                  icone: Icons.inventory_2_outlined,
                  rotulo: 'Em estoque',
                  valor: Formato.inteiro(ativos.length),
                  detalhe: '${Formato.quantidade(totalUnidades)} un no saldo',
                  ativo: _filtro == 0,
                  aoTocar: () => setState(() => _filtro = 0),
                ),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: _Numero(
                  icone: Icons.trending_down_rounded,
                  cor: itensRepor.isEmpty ? Cores.sucesso : Cores.alerta,
                  rotulo: 'Para repor',
                  valor: Formato.inteiro(itensRepor.length),
                  detalhe: itensRepor.isEmpty ? 'Tudo no mínimo' : 'Toque para solicitar',
                  ativo: _filtro == 1,
                  aoTocar: () {
                    setState(() => _filtro = 1);
                    if (itensRepor.isNotEmpty) {
                      _abrirModalReposicao(itensRepor, motor, hoje);
                    }
                  },
                ),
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

        if (_filtro == 1 && lista.isNotEmpty) ...[
          Superficie(
            onTap: () => abrirPedidoDeCompra(context, ref, item: lista.first.codigo),
            padding: const EdgeInsets.all(Espaco.m),
            child: Row(
              children: [
                const BolhaCelular(icone: Icons.shopping_cart_outlined, cor: Cores.alerta, tamanho: 40),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Solicitar reposição para compras', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                      Text(Formato.plural(lista.length, 'material abaixo do mínimo', 'materiais abaixo do mínimo'), style: t.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
              ],
            ),
          ),
          const SizedBox(height: Espaco.m),
        ],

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
  const _Numero({required this.icone, required this.rotulo, required this.valor, this.cor, this.detalhe, this.ativo = false, this.aoTocar});
  final IconData icone;
  final String rotulo;
  final String valor;
  final Color? cor;
  final String? detalhe;
  final bool ativo;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = cor ?? Theme.of(context).colorScheme.primary;
    return Superficie(
      onTap: aoTocar,
      padding: const EdgeInsets.all(Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.withValues(alpha: ativo ? .22 : .12), shape: BoxShape.circle),
                child: Icon(icone, size: 17, color: c),
              ),
              const Spacer(),
              Icon(ativo ? Icons.filter_alt_rounded : Icons.arrow_outward_rounded, size: 17, color: ativo ? c : Cores.textoFraco),
            ],
          ),
          const SizedBox(height: Espaco.p),
          Text(rotulo, style: t.bodySmall),
          Text(valor, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          if (detalhe != null) Text(detalhe!, style: t.bodySmall?.copyWith(color: ativo ? c : Cores.textoFraco, fontWeight: ativo ? FontWeight.w600 : null)),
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
