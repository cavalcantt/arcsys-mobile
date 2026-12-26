import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import 'apoio.dart';
import 'formularios.dart';
import 'pedir_compra.dart';

/// O que fazer depois de fechar a folha do material.
enum AcaoFicha { entrada, saida, transferencia, pedirCompra }

/// Ficha do material no celular: sobe de baixo, mostra o essencial — saldo,
/// onde está e os lotes com validade — e deixa a ação à mão. O detalhe
/// completo (histórico, custo, cobertura) fica no computador.
Future<void> abrirFichaItemEmFolha(BuildContext context, WidgetRef ref, String codigo) async {
  final cad = ref.read(cadastrosProvider);
  final item = cad.item(codigo);
  if (item == null) return;

  final escolha = await mostrarCartaoAcao<AcaoFicha>(context, construir: (ctx) => _Conteudo(codigo: codigo));
  if (escolha == null || !context.mounted) return;
  switch (escolha) {
    case AcaoFicha.entrada:
      await abrirEntrada(context, ref, item: codigo);
    case AcaoFicha.saida:
      await abrirSaida(context, ref, item: codigo);
    case AcaoFicha.transferencia:
      await abrirTransferencia(context, ref, item: codigo);
    case AcaoFicha.pedirCompra:
      await abrirPedidoDeCompra(context, ref, item: codigo);
  }
}

class _Conteudo extends ConsumerWidget {
  const _Conteudo({required this.codigo});
  final String codigo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final item = cad.item(codigo)!;
    final saldo = motor.saldoItem(codigo);
    final porLocal = motor.saldoPorLocal(codigo);
    final lotes = [
      for (final s in motor.saldos)
        if (s.item == codigo && s.validade != null) s,
    ]..sort((a, b) => a.validade!.compareTo(b.validade!));
    final falta = saldo < item.minimo;
    final cor = saldo <= 0
        ? Cores.perigo
        : falta
        ? Cores.alerta
        : Cores.sucesso;

    return ConteudoCartaoAcao(
      ilustracao: ImagemCategoria(item.categoria, tamanho: 72),
      titulo: item.descricao,
      texto: 'Nº ${item.codigo} · ${item.categoria.nome}',
      miolo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // o saldo é o que a pessoa veio ver
          Container(
            padding: const EdgeInsets.all(Espaco.g),
            decoration: BoxDecoration(color: cor.withValues(alpha: .08), borderRadius: BorderRadius.circular(Raio.m)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      text: Formato.quantidade(saldo),
                      style: t.headlineSmall?.copyWith(fontSize: 32, fontWeight: FontWeight.w800, color: cor),
                      children: [
                        TextSpan(
                          text: ' ${item.unidade}',
                          style: t.bodyMedium?.copyWith(color: cor),
                        ),
                      ],
                    ),
                  ),
                ),
                Text('mínimo ${Formato.quantidade(item.minimo)}', style: t.bodySmall),
              ],
            ),
          ),
          if (falta) ...[
            const SizedBox(height: Espaco.p),
            Text(
              saldo <= 0 ? 'Sem saldo: precisa de entrada.' : 'Abaixo do mínimo: vale repor.',
              style: t.bodySmall?.copyWith(color: cor, fontWeight: FontWeight.w700),
            ),
          ],

          const SizedBox(height: Espaco.g),
          Text('Onde está', style: t.titleSmall),
          const SizedBox(height: Espaco.xs),
          if (porLocal.isEmpty)
            Text('Nenhum saldo guardado agora.', style: t.bodySmall)
          else
            for (final e in porLocal.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(nomeLocal(cad, e.key), style: t.bodyMedium)),
                    Text('${Formato.quantidade(e.value)} ${item.unidade}', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),

          if (lotes.isNotEmpty) ...[
            const SizedBox(height: Espaco.g),
            Text('Lotes · sai primeiro o que vence antes', style: t.titleSmall),
            const SizedBox(height: Espaco.xs),
            for (final s in lotes.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(s.lote ?? 'sem lote', style: t.bodyMedium)),
                    Text(
                      '${Formato.quantidade(s.quantidade)} · ${_vencimento(s, hoje)}',
                      style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: (s.diasParaVencer(hoje) ?? 1) < 0 ? Cores.perigo : Cores.texto),
                    ),
                  ],
                ),
              ),
            if (lotes.length > 4) Text('e mais ${lotes.length - 4} lotes.', style: t.bodySmall),
          ],

          if (falta) ...[
            const SizedBox(height: Espaco.g),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Medidas.botao)),
              onPressed: () => Navigator.pop(context, AcaoFicha.pedirCompra),
              icon: const Icon(Icons.shopping_cart_outlined, size: 18),
              label: const Text('Pedir para compras'),
            ),
            const SizedBox(height: Espaco.p),
          ] else
            const SizedBox(height: Espaco.g),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(Medidas.botao)),
            onPressed: () => Navigator.pop(context, AcaoFicha.transferencia),
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Transferir'),
          ),
        ],
      ),
      principal: 'Saída',
      aoPrincipal: () => Navigator.pop(context, AcaoFicha.saida),
      secundario: 'Entrada',
      aoSecundario: () => Navigator.pop(context, AcaoFicha.entrada),
    );
  }

  String _vencimento(Saldo s, DateTime hoje) {
    final d = s.diasParaVencer(hoje) ?? 0;
    if (d < 0) return 'venceu';
    if (d == 0) return 'vence hoje';
    return 'em $d dias';
  }
}
