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

/// Lançamentos no celular: o que entrou e saiu hoje em quantidades em cima,
/// as operações do dia em cartões grandes no meio (ler a etiqueta, entrada,
/// saída, transferência, ajuste e inventário), o pedido para compras logo
/// abaixo e o histórico recente no fim. Nada de filtro avançado: isso é no
/// computador.
class PainelLancamentos extends ConsumerStatefulWidget {
  const PainelLancamentos({super.key});

  @override
  ConsumerState<PainelLancamentos> createState() => _PainelLancamentosState();
}

class _PainelLancamentosState extends ConsumerState<PainelLancamentos> {
  TipoMovimento? _tipo;
  final _chaveHistorico = GlobalKey();

  void _filtrarERolar(TipoMovimento tipo) {
    setState(() => _tipo = _tipo == tipo ? null : tipo);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _chaveHistorico.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);

    final doDia = [
      for (final m in motor.movimentos)
        if (m.quando.year == hoje.year && m.quando.month == hoje.month && m.quando.day == hoje.day) m,
    ];
    final entradasDia = doDia.where((m) => m.tipo == TipoMovimento.entrada).toList();
    final saidasDia = doDia.where((m) => m.tipo.consome).toList();
    final unidEntrou = entradasDia.fold(0.0, (s, m) => s + m.quantidade.abs());
    final unidSaiu = saidasDia.fold(0.0, (s, m) => s + m.quantidade.abs());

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

        // o dia em quantidades: operacional não mostra valores em reais
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Numero(
                  icone: Icons.south_west_rounded,
                  cor: Cores.sucesso,
                  rotulo: 'Entrou hoje',
                  valor: Formato.quantidade(unidEntrou),
                  detalhe: Formato.plural(entradasDia.length, 'lançamento', 'lançamentos'),
                  ativo: _tipo == TipoMovimento.entrada,
                  aoTocar: () => _filtrarERolar(TipoMovimento.entrada),
                ),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: _Numero(
                  icone: Icons.north_east_rounded,
                  cor: Cores.inclusao,
                  rotulo: 'Saiu hoje',
                  valor: Formato.quantidade(unidSaiu),
                  detalhe: Formato.plural(saidasDia.length, 'lançamento', 'lançamentos'),
                  ativo: _tipo == TipoMovimento.saida,
                  aoTocar: () => _filtrarERolar(TipoMovimento.saida),
                ),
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
        Text('Últimos lançamentos', key: _chaveHistorico, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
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
                    for (final m in lista.take(10)) eventoDoMovimento(m, cad, motor, mostrarValor: false),
                  ],
                  agora: hoje,
                  limite: 10,
                ),
        ),
      ],
    );
  }
}

/// Um número do dia, em cartão clicável para filtrar o histórico.
class _Numero extends StatelessWidget {
  const _Numero({required this.icone, required this.cor, required this.rotulo, required this.valor, this.detalhe, this.ativo = false, this.aoTocar});
  final IconData icone;
  final Color cor;
  final String rotulo;
  final String valor;
  final String? detalhe;
  final bool ativo;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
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
                decoration: BoxDecoration(color: cor.withValues(alpha: ativo ? .22 : .12), shape: BoxShape.circle),
                child: Icon(icone, size: 17, color: cor),
              ),
              const Spacer(),
              Icon(ativo ? Icons.filter_alt_rounded : Icons.arrow_outward_rounded, size: 17, color: ativo ? cor : Cores.textoFraco),
            ],
          ),
          const SizedBox(height: Espaco.p),
          Text(rotulo, style: t.bodySmall),
          Text(valor, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          if (detalhe != null) Text(detalhe!, style: t.bodySmall?.copyWith(color: ativo ? cor : Cores.textoFraco, fontWeight: ativo ? FontWeight.w600 : null)),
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
