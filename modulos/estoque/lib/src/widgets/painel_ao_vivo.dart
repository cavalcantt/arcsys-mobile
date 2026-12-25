import 'dart:async';
import 'dart:math';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/banco.dart';
import '../dados/providers.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import 'apoio.dart';
import 'formularios.dart';

/// "Agora no estoque": o que entrou e saiu, quem colocou, quem tirou e de
/// qual lote, na ordem em que aconteceu. Os números do dia e o gráfico ficam
/// atrás de "Ver em gráficos".
class PainelAoVivo extends ConsumerStatefulWidget {
  const PainelAoVivo({super.key});

  @override
  ConsumerState<PainelAoVivo> createState() => _PainelAoVivoState();
}

class _PainelAoVivoState extends ConsumerState<PainelAoVivo> {
  Timer? _timer;
  Timer? _relogio;
  final _rnd = Random(7);
  int _filtro = 0; // 0 todos, 1 entradas, 2 saídas
  bool _graficos = false;

  @override
  void initState() {
    super.initState();
    // atualiza "há 2 min" sem precisar de movimento novo
    _relogio = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _relogio?.cancel();
    super.dispose();
  }

  void _alternar() {
    if (ref.read(bancoAtivoProvider)) return;
    ref.read(aoVivoProvider.notifier).alternar();
    _timer?.cancel();
    if (ref.read(aoVivoProvider)) {
      _simular();
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _simular());
    }
  }

  /// Demonstração: lança um uso pequeno de algum setor, como a equipe faria.
  void _simular() {
    if (!mounted || ref.read(bancoAtivoProvider)) return;
    const opcoes = [('29', 2.0, 'PRE', 'PRP'), ('30', 1.0, 'PRE', 'PRP'), ('23', 2.0, 'ALM', 'CER'), ('21', 1.0, 'ALM', 'CER'), ('34', 1.0, 'ALM', 'CER'), ('10', 1.0, 'ALM', 'PRP')];
    final (item, q, local, setor) = opcoes[_rnd.nextInt(opcoes.length)];
    try {
      ref.read(acoesEstoqueProvider).saida(item: item, local: local, quantidade: q, setor: setor, motivo: 'Uso do setor');
    } on SaldoInsuficiente {
      // sem saldo: pula
    } on ArgumentError {
      // item fora do cadastro desta organização
    }
  }

  bool _passa(Movimento m) => switch (_filtro) {
    1 => m.tipo == TipoMovimento.entrada,
    2 => m.tipo.consome,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final aoVivo = ref.watch(aoVivoProvider);
    final agora = DateTime.now();
    final inicio = DateTime(agora.year, agora.month, agora.day);
    final doDia = [
      for (final m in motor.movimentos)
        if (!m.quando.isBefore(inicio)) m,
    ];
    final eventos = motor.movimentos.reversed.where(_passa).take(8).map((m) => eventoDoMovimento(m, cad, motor)).toList();
    final nEntradas = doDia.where((m) => m.tipo == TipoMovimento.entrada).length;
    final nSaidas = doDia.where((m) => m.tipo.consome).length;

    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 22,
                child: Center(
                  child: aoVivo ? const Pulso(cor: Cores.sucesso, tamanho: 10) : const Icon(Icons.sensors_rounded, size: 20, color: Cores.textoSuave),
                ),
              ),
              const SizedBox(width: Espaco.p),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Agora no estoque', style: t.titleLarge),
                    Text(aoVivo ? 'Ao vivo: cada movimento aparece na hora' : 'Quem colocou, quem tirou e de qual lote, do mais novo para o mais antigo', style: t.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Espaco.m),
          Wrap(
            spacing: Espaco.m,
            runSpacing: Espaco.p,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: Espaco.p,
                runSpacing: Espaco.p,
                children: [
                  _Pilula(rotulo: 'Todos  ${doDia.length} hoje', ativo: _filtro == 0, aoTocar: () => setState(() => _filtro = 0)),
                  _Pilula(rotulo: 'Entradas  $nEntradas', ativo: _filtro == 1, cor: Cores.sucesso, aoTocar: () => setState(() => _filtro = 1)),
                  _Pilula(rotulo: 'Saídas  $nSaidas', ativo: _filtro == 2, cor: Cores.info, aoTocar: () => setState(() => _filtro = 2)),
                ],
              ),
              Wrap(
                spacing: Espaco.p,
                runSpacing: Espaco.p,
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _graficos = !_graficos),
                    icon: Icon(_graficos ? Icons.list_rounded : Icons.bar_chart_rounded, size: 18),
                    label: Text(_graficos ? 'Ver a lista' : 'Ver em gráficos'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _alternar,
                    icon: aoVivo ? const Pulso(cor: Cores.sucesso, tamanho: 8) : const Icon(Icons.play_circle_outline_rounded, size: 18),
                    label: Text(aoVivo ? 'Parar ao vivo' : 'Ver ao vivo'),
                  ),
                  OutlinedButton.icon(onPressed: () => abrirSaida(context, ref), icon: const Icon(Icons.north_east_rounded, size: 18), label: const Text('Saída')),
                  FilledButton.icon(onPressed: () => abrirEntrada(context, ref), icon: const Icon(Icons.south_west_rounded, size: 18), label: const Text('Entrada')),
                ],
              ),
            ],
          ),
          const SizedBox(height: Espaco.g),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _graficos
                ? _GraficosDoDia(key: const ValueKey('graficos'), doDia: doDia, motor: motor, cad: cad, agora: agora)
                : Column(
                    key: const ValueKey('lista'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (eventos.isEmpty)
                        const EstadoVazio(titulo: 'Nada por aqui', texto: 'Nenhum movimento deste tipo ainda.', icone: Icons.inbox_outlined)
                      else
                        LinhaDoTempo(eventos: eventos, agora: agora, limite: 8, espaco: Espaco.m),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(onPressed: () => context.go('/estoque/movimentacoes'), child: const Text('Ver todas as movimentações')),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Pilula extends StatelessWidget {
  const _Pilula({required this.rotulo, required this.ativo, required this.aoTocar, this.cor});
  final String rotulo;
  final bool ativo;
  final VoidCallback aoTocar;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final c = cor ?? Cores.texto;
    return Toque(
      onTap: aoTocar,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: Espaco.m, vertical: 7),
        decoration: BoxDecoration(color: ativo ? c : Cores.fundo, borderRadius: BorderRadius.circular(Raio.total)),
        child: Text(
          rotulo,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: ativo ? Colors.white : c),
        ),
      ),
    );
  }
}

/// Os números e o gráfico do dia (atrás de "Ver em gráficos").
class _GraficosDoDia extends StatelessWidget {
  const _GraficosDoDia({super.key, required this.doDia, required this.motor, required this.cad, required this.agora});
  final List<Movimento> doDia;
  final MotorEstoque motor;
  final Cadastros cad;
  final DateTime agora;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    double valor(Movimento m) => m.quantidade.abs() * (m.custoUnitario ?? motor.custoMedio(m.item));
    final entradas = doDia.where((m) => m.tipo == TipoMovimento.entrada).fold(0.0, (s, m) => s + valor(m));
    final saidas = doDia.where((m) => m.tipo.consome).fold(0.0, (s, m) => s + valor(m));
    final faixas = (agora.hour ~/ 2) + 1;
    final ent = List.filled(faixas, 0.0);
    final sai = List.filled(faixas, 0.0);
    for (final m in doDia) {
      final f = (m.quando.hour ~/ 2).clamp(0, faixas - 1);
      if (m.tipo == TipoMovimento.entrada) ent[f] += valor(m);
      if (m.tipo.consome) sai[f] += valor(m);
    }
    final saiu = <String, double>{};
    for (final m in doDia.where((m) => m.tipo.consome)) {
      saiu[m.item] = (saiu[m.item] ?? 0) + m.quantidade;
    }
    final topo = saiu.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return ColunasResponsivas(
      flex: const [3, 2],
      filhos: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Entradas e saídas de hoje, a cada 2 horas', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: Espaco.p),
            GraficoColunasLinha(
              altura: 170,
              rotuloA: 'Entradas',
              rotuloB: 'Saídas',
              corA: Cores.sucesso,
              corB: Cores.info,
              formatar: (v) => Formato.moeda(v, casas: 0),
              pontos: [for (var f = 0; f < faixas; f++) PontoColunas('${f * 2}h', ent[f], sai[f])],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Numero(rotulo: 'Entrou hoje', valor: Formato.moedaCurta(entradas), cor: Cores.sucesso),
                ),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: _Numero(rotulo: 'Saiu hoje', valor: Formato.moedaCurta(saidas), cor: Cores.info),
                ),
              ],
            ),
            const SizedBox(height: Espaco.g),
            Text('O que mais saiu hoje', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: Espaco.p),
            if (topo.isEmpty) Text('Nenhuma saída hoje ainda.', style: t.bodySmall),
            for (final e in topo.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(cad.item(e.key)?.rotulo ?? e.key, style: t.bodyMedium)),
                    Text('${Formato.quantidade(e.value)} ${cad.item(e.key)?.unidade ?? ''}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Numero extends StatelessWidget {
  const _Numero({required this.rotulo, required this.valor, required this.cor});
  final String rotulo;
  final String valor;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Espaco.m),
      decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: t.bodySmall),
          Text(valor, style: t.titleLarge?.copyWith(color: cor)),
        ],
      ),
    );
  }
}
