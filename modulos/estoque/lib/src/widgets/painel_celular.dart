import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dados/requisicoes.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../dominio/requisicao.dart';
import 'apoio.dart';
import 'ficha_item.dart';
import 'requisicao_acoes.dart';

const _dias = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];
const _meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

/// Raio e sombra dos cartões do celular: brancos, bem arredondados, sem borda.
const raioCelular = 22.0;
final sombraCelular = [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: .06), blurRadius: 24, offset: const Offset(0, 8))];

/// Início no celular, no estilo dos apps: data e saudação grandes, um número
/// em destaque, dois atalhos, o que precisa de atenção deslizando para o lado
/// e o histórico numa lista só.
class PainelCelular extends ConsumerWidget {
  const PainelCelular({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final motor = ref.watch(motorProvider);
    final cad = ref.watch(cadastrosProvider);
    final alertas = ref.watch(alertasProvider);
    final movimentos = [...ref.watch(movimentosProvider)]..sort((a, b) => b.quando.compareTo(a.quando));
    final u = ref.watch(usuarioProvider);
    final perms = ref.watch(permissoesSistemaProvider);
    final verValores = podeFazer(u, PermissaoSistema.verValores, perms);
    // mesma data que os alertas e o motor usam: com DateTime.now() o cabeçalho
    // mostrava um dia e os números, outro
    final agora = ref.watch(hojeProvider);
    final vencido = motor.valorVencido(hoje: agora);
    final itensComSaldo = cad.itens.where((i) => i.ativo && motor.saldoItem(i.codigo) > 0).length;

    final repor = alertas.where((a) => a.tipo == TipoAlerta.abaixoMinimo || a.tipo == TipoAlerta.semSaldo).length;
    final validade = alertas.where((a) => a.tipo == TipoAlerta.vencendo || a.tipo == TipoAlerta.vencido).length;
    final urgentes = [
      for (final a in alertas)
        if (a.tipo != TipoAlerta.parado && a.tipo != TipoAlerta.acimaMaximo) a,
    ];
    final semana = motor.movimentacaoDiaria(hoje: agora, dias: 7);
    final saldo7 = semana.fold(0.0, (s, d) => s + d.entradas - d.saidas);
    final unidEntrou = motor.movimentos.where((m) => m.quando.year == agora.year && m.quando.month == agora.month && m.quando.day == agora.day && m.tipo == TipoMovimento.entrada).fold(0.0, (s, m) => s + m.quantidade.abs());
    final unidSaiu = motor.movimentos.where((m) => m.quando.year == agora.year && m.quando.month == agora.month && m.quando.day == agora.day && m.tipo.consome).fold(0.0, (s, m) => s + m.quantidade.abs());
    final nome = (u?.nome ?? '').split(' ').first;
    final esperando = [
      for (final r in ref.watch(requisicoesEstoqueProvider))
        if (r.situacao == SituacaoRequisicao.aguardandoAprovacao) r,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Row(
          children: [
            Expanded(child: Text('${_dias[agora.weekday - 1]}, ${agora.day} de ${_meses[agora.month - 1]}', style: t.bodyMedium?.copyWith(color: Cores.textoSuave))),
            _Chip(texto: 'Visão Gestão', cor: cor, icone: Icons.space_dashboard_outlined),
          ],
        ),
        const SizedBox(height: 2),
        Text('${Formato.saudacao(agora)}${nome.isEmpty ? '' : ',\n$nome'}', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, height: 1.08, letterSpacing: -.6, fontSize: 32)),
        const SizedBox(height: 22),
        _Cartao(
          aoTocar: () => context.go('/estoque/itens'),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(verValores ? 'Valor em estoque' : 'Itens com saldo', style: t.bodySmall?.copyWith(fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(
                      verValores ? Formato.moedaCurta(motor.valorTotal) : Formato.inteiro(itensComSaldo),
                      style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.5),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (verValores) ...[
                          _Chip(
                            texto: '${Formato.moedaCurta(saldo7.abs())} em 7 dias',
                            cor: saldo7 >= 0 ? Cores.sucesso : Cores.textoSuave,
                            icone: saldo7 >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                          ),
                          // dinheiro que já saiu do caixa e não vira serviço:
                          // some do painel quando não há lote vencido
                          if (vencido > 0.009) _Chip(texto: '${Formato.moedaCurta(vencido)} vencido', cor: Cores.perigo),
                        ] else ...[
                          _Chip(texto: '${Formato.inteiro(cad.itens.where((i) => i.ativo).length)} cadastrados', cor: Cores.info),
                          if (validade > 0) _Chip(texto: '$validade em alerta de validade', cor: Cores.perigo),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Emblema3D(assetNome: 'modulo_almoxarifado.png', iconeFallback: Icons.inventory_2_outlined, cor: cor, tamanho: 56, flutuar: false),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _Mini(icone: Icons.trending_down_rounded, cor: repor > 0 ? Cores.alerta : Cores.sucesso, valor: '$repor', rotulo: 'Para repor', aoTocar: () => context.go('/estoque/itens?filtro=repor')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Mini(
                  icone: Icons.event_busy_outlined,
                  cor: validade > 0 ? Cores.perigo : Cores.sucesso,
                  valor: '$validade',
                  rotulo: 'Validade perto',
                  aoTocar: () => context.go('/estoque/validade'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // o dia em quantidades: valores ficam no cartão de estoque acima
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _Mini(icone: Icons.south_west_rounded, cor: Cores.sucesso, valor: Formato.quantidade(unidEntrou), rotulo: 'Entrou hoje', aoTocar: () => context.go('/estoque/movimentacoes'))),
              const SizedBox(width: 12),
              Expanded(child: _Mini(icone: Icons.north_east_rounded, cor: cor, valor: Formato.quantidade(unidSaiu), rotulo: 'Saiu hoje', aoTocar: () => context.go('/estoque/movimentacoes'))),
            ],
          ),
        ),
        // o que espera o gestor: pedidos com item crítico, aprova num toque
        if (esperando.isNotEmpty) ...[
          const SizedBox(height: 28),
          _Cabeca(titulo: 'Esperando a sua aprovação', contagem: esperando.length),
          const SizedBox(height: 12),
          for (final r in esperando)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Cartao(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const _Chip(texto: 'Item crítico', cor: Cores.alerta),
                        if (r.motivo != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: _Chip(texto: r.motivo!, cor: Cores.alerta),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      r.tipo == TipoRequisicao.transferencia
                          ? '${r.codigo} · ${cad.local(r.origem)?.nome ?? r.origem} → ${cad.local(r.destino ?? '')?.nome ?? r.destino}'
                          : '${r.codigo} · ${r.solicitante}',
                      style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(resumoItens(cad, r.itens), style: t.bodySmall),
                    const SizedBox(height: 12),
                    if (ref.read(requisicoesEstoqueProvider.notifier).podeAprovar)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(onPressed: () => abrirRecusaRequisicao(context, ref, r), child: const Text('Recusar')),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(onPressed: () => aprovarRequisicao(context, ref, r), icon: const Icon(Icons.verified_outlined, size: 18), label: const Text('Aprovar')),
                          ),
                        ],
                      )
                    else
                      Text('O gestor aprova antes de sair.', style: t.bodySmall),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 28),
        _Cabeca(titulo: 'Precisa de atenção', contagem: urgentes.length),
        const SizedBox(height: 12),
        if (urgentes.isEmpty)
          _Cartao(
            child: Row(
              children: [
                const _Bolha(icone: Icons.check_rounded, cor: Cores.sucesso),
                const SizedBox(width: 14),
                Expanded(child: Text('Tudo certo. Nada abaixo do mínimo nem vencendo.', style: t.bodyMedium)),
              ],
            ),
          )
        else
          // desliza para o lado; o texto fica inteiro e todos os cartões
          // ficam com a altura do maior
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, a) in urgentes.take(8).indexed) ...[
                    if (i > 0) const SizedBox(width: 12),
                    SizedBox(
                      width: 236,
                      child: _CartaoAlerta(alerta: a, nome: cad.item(a.item)?.descricao ?? a.item, aoTocar: () => abrirFichaItem(context, ref, a.item)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 28),
        _Cabeca(titulo: 'Últimos lançamentos', aoVer: () => context.go('/estoque/movimentacoes')),
        const SizedBox(height: 12),
        _Cartao(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              for (final (i, m) in movimentos.take(5).indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 54),
                _LinhaMovimento(movimento: m, nome: cad.item(m.item)?.descricao ?? m.item, quantidade: quantidadeCurta(cad, m.item, m.quantidade), agora: agora),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.child, this.aoTocar, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final VoidCallback? aoTocar;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => CartaoCelular(aoTocar: aoTocar, padding: padding, child: child);
}

class _Bolha extends StatelessWidget {
  const _Bolha({required this.icone, required this.cor, this.tamanho = 44});
  final IconData icone;
  final Color cor;
  final double tamanho;
  @override
  Widget build(BuildContext context) => BolhaCelular(icone: icone, cor: cor, tamanho: tamanho);
}

class _Chip extends StatelessWidget {
  const _Chip({required this.texto, required this.cor, this.icone});
  final String texto;
  final Color cor;
  final IconData? icone;
  @override
  Widget build(BuildContext context) {
    if (icone == null) return ChipCelular(texto: texto, cor: cor);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: cor.withValues(alpha: .10), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 13, color: cor),
          const SizedBox(width: 4),
          Flexible(child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cor))),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.icone, required this.cor, required this.valor, required this.rotulo, required this.aoTocar});
  final IconData icone;
  final Color cor;
  final String valor;
  final String rotulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Cartao(
      aoTocar: aoTocar,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Bolha(icone: icone, cor: cor, tamanho: 36),
              const Spacer(),
              const Icon(Icons.arrow_outward_rounded, size: 18, color: Cores.textoFraco),
            ],
          ),
          const SizedBox(height: 14),
          Text(valor, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          Text(rotulo, style: t.bodySmall?.copyWith(fontSize: 13)),
        ],
      ),
    );
  }
}

class _Cabeca extends StatelessWidget {
  const _Cabeca({required this.titulo, this.contagem, this.aoVer});
  final String titulo;
  final int? contagem;
  final VoidCallback? aoVer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(titulo, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 18)),
              ),
              if (contagem != null && contagem! > 0) ...[const SizedBox(width: 8), _Chip(texto: '$contagem', cor: Cores.perigo)],
            ],
          ),
        ),
        if (aoVer != null) IconButton(tooltip: 'Ver todos', onPressed: aoVer, icon: const Icon(Icons.arrow_forward_rounded, size: 20)),
      ],
    );
  }
}

class _CartaoAlerta extends StatelessWidget {
  const _CartaoAlerta({required this.alerta, required this.nome, required this.aoTocar});
  final AlertaEstoque alerta;
  final String nome;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cor = switch (alerta.tipo) {
      TipoAlerta.semSaldo || TipoAlerta.vencido => Cores.perigo,
      _ => Cores.alerta,
    };
    return _Cartao(
      aoTocar: aoTocar,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Chip(texto: alerta.tipo.rotulo, cor: cor),
          const SizedBox(height: 12),
          Text(nome, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(alerta.explicacao, style: t.bodySmall),
        ],
      ),
    );
  }
}

String _quando(DateTime q, DateTime agora) {
  final d = agora.difference(q);
  final hm = '${q.hour.toString().padLeft(2, '0')}:${q.minute.toString().padLeft(2, '0')}';
  if (d.inMinutes < 1) return 'agora';
  if (d.inMinutes < 60) return 'há ${d.inMinutes} min';
  if (q.year == agora.year && q.month == agora.month && q.day == agora.day) return 'hoje, $hm';
  return '${Formato.diaMes(q)}, $hm';
}

class _LinhaMovimento extends StatelessWidget {
  const _LinhaMovimento({required this.movimento, required this.nome, required this.quantidade, required this.agora});
  final Movimento movimento;
  final String nome;
  final String quantidade;
  final DateTime agora;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = movimento;
    final cor = m.tipo.consome ? Cores.textoSuave : Cores.sucesso;
    final corIcone = m.tipo.consome ? Theme.of(context).colorScheme.primary : Cores.sucesso;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: corIcone.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
            child: Icon(m.tipo.icone, size: 19, color: corIcone),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nome, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 1),
                Text('${m.tipo.rotulo} · ${_quando(m.quando, agora)}', style: t.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${m.tipo.consome ? '−' : '+'}$quantidade',
            style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: cor),
          ),
        ],
      ),
    );
  }
}
