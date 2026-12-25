import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/movimento.dart';
import 'apoio.dart';
import 'formularios.dart';
import 'pedir_compra.dart';

/// Lançamentos no celular: o que entrou e saiu hoje em cima, as operações do
/// dia em cartões grandes no meio (ler a etiqueta, entrada, saída,
/// transferência, ajuste e inventário), o pedido para compras logo abaixo e o
/// histórico recente no fim. Nada de filtro avançado: isso é no computador.
class PainelLancamentos extends ConsumerStatefulWidget {
  const PainelLancamentos({super.key});

  @override
  ConsumerState<PainelLancamentos> createState() => _PainelLancamentosState();
}

class _PainelLancamentosState extends ConsumerState<PainelLancamentos> {
  TipoMovimento? _tipo;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final veValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));

    final doDia = [
      for (final m in motor.movimentos)
        if (m.quando.year == hoje.year && m.quando.month == hoje.month && m.quando.day == hoje.day) m,
    ];
    final qtdEntrou = doDia.where((m) => m.tipo == TipoMovimento.entrada).length;
    final qtdSaiu = doDia.where((m) => m.tipo.consome).length;
    final entrou = doDia.where((m) => m.tipo == TipoMovimento.entrada).fold(0.0, (s, m) => s + m.quantidade * (m.custoUnitario ?? motor.custoMedio(m.item)));
    final saiu = doDia.where((m) => m.tipo.consome).fold(0.0, (s, m) => s + m.quantidade * motor.custoMedio(m.item));

    final recentes = motor.movimentos.toList()..sort((a, b) => b.quando.compareTo(a.quando));
    final lista = _tipo == null
        ? recentes
        : [
            for (final m in recentes)
              if (m.tipo == _tipo) m,
          ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.gg),
      children: [
        Text('Lançamentos', style: t.headlineSmall?.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.5)),
        Text('O que você registra fica no histórico, com seu nome', style: t.bodySmall),
        const SizedBox(height: Espaco.g),

        // o dia em dinheiro (ou quantidade para quem não vê valores)
        IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: veValores
                    ? _Numero(icone: Icons.south_west_rounded, cor: Cores.sucesso, rotulo: 'Entrou hoje', valor: Formato.moedaCurta(entrou))
                    : _Numero(icone: Icons.south_west_rounded, cor: Cores.sucesso, rotulo: 'Entradas hoje', valor: '$qtdEntrou'),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: veValores
                    ? _Numero(icone: Icons.north_east_rounded, cor: Cores.inclusao, rotulo: 'Saiu hoje', valor: Formato.moedaCurta(saiu))
                    : _Numero(icone: Icons.north_east_rounded, cor: Cores.inclusao, rotulo: 'Saídas hoje', valor: '$qtdSaiu'),
              ),
            ],
          ),
        ),
        const SizedBox(height: Espaco.g),

        // tudo o que quem opera faz no dia, em cartões grandes: a leitura da
        // etiqueta vem primeiro, porque é por ela que o dia começa
        Grade(
          maxColunas: 2,
          larguraMinima: 150,
          filhos: [
            _Operacao(forma: FormaCaixa3D.palete, rotulo: 'Ler tag ou QR', texto: 'Aponte para a etiqueta', aoTocar: () => context.go('/estoque/leitor')),
            _Operacao(forma: FormaCaixa3D.caixa, rotulo: 'Entrada', texto: 'Chegou material', aoTocar: () => abrirEntrada(context, ref)),
            _Operacao(forma: FormaCaixa3D.palete, rotulo: 'Saída', texto: 'Saiu para o setor', aoTocar: () => abrirSaida(context, ref)),
            _Operacao(forma: FormaCaixa3D.esteira, rotulo: 'Transferência', texto: 'Mudou de lugar', aoTocar: () => abrirTransferencia(context, ref)),
            if (podeFazer(ref.watch(usuarioProvider), PermissaoSistema.ajustarEstoque, ref.watch(permissoesSistemaProvider)))
              _Operacao(forma: FormaCaixa3D.pilha, rotulo: 'Ajuste', texto: 'Acertar o saldo', aoTocar: () => abrirAjuste(context, ref)),
            _Operacao(forma: FormaCaixa3D.caixa, rotulo: 'Inventário', texto: 'Contar e acertar', aoTocar: () => context.go('/estoque/inventario')),
          ],
        ),
        const SizedBox(height: Espaco.g),

        // pedir para quem compra
        Superficie(
          onTap: () => abrirPedidoDeCompra(context, ref),
          padding: const EdgeInsets.all(Espaco.m),
          child: Row(
            children: [
              const Caixa3D(forma: FormaCaixa3D.esteira, tamanho: 48),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pedir para compras', style: t.titleMedium),
                    Text('Material, quantidade e o motivo', style: t.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
            ],
          ),
        ),

        const SizedBox(height: Espaco.gg),
        Text('Últimos lançamentos', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: Espaco.m),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              ChoiceChip(label: Text('Todos ${recentes.length}'), selected: _tipo == null, onSelected: (_) => setState(() => _tipo = null)),
              for (final tipo in TipoMovimento.values) ...[
                const SizedBox(width: Espaco.p),
                ChoiceChip(label: Text(tipo.rotulo), selected: _tipo == tipo, onSelected: (_) => setState(() => _tipo = tipo)),
              ],
            ],
          ),
        ),
        const SizedBox(height: Espaco.m),
        Superficie(
          padding: const EdgeInsets.all(Espaco.g),
          child: lista.isEmpty
              ? const Text('Nada lançado ainda.')
              : LinhaDoTempo(
                  eventos: [
                    for (final m in lista.take(10))
                      eventoDoMovimento(m, cad, motor, mostrarValor: podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider))),
                  ],
                  agora: hoje,
                  limite: 10,
                ),
        ),
      ],
    );
  }
}

/// Um número do dia, em cartão.
class _Numero extends StatelessWidget {
  const _Numero({required this.icone, required this.cor, required this.rotulo, required this.valor});
  final IconData icone;
  final Color cor;
  final String rotulo;
  final String valor;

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
        ],
      ),
    );
  }
}

/// Cartão grande de uma operação, com a caixa 3D.
class _Operacao extends StatelessWidget {
  const _Operacao({required this.forma, required this.rotulo, required this.texto, required this.aoTocar});
  final FormaCaixa3D forma;
  final String rotulo;
  final String texto;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Superficie(
      onTap: aoTocar,
      padding: const EdgeInsets.all(Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Caixa3D(forma: forma, tamanho: 64)),
          const SizedBox(height: Espaco.p),
          Text(rotulo, style: t.titleMedium),
          Text(texto, style: t.bodySmall),
        ],
      ),
    );
  }
}
