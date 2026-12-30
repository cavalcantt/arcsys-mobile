import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/banco.dart';
import '../dados/providers.dart';
import '../dominio/motor.dart';

/// Pedir material para o time de compras: o que falta, quanto e por quê.
/// Sai daqui como requisição aberta; quem cota e compra é o time de compras,
/// no computador.
Future<void> abrirPedidoDeCompra(BuildContext context, WidgetRef ref, {String? item}) async {
  final cad = ref.read(cadastrosProvider);
  final motor = ref.read(motorProvider);
  var escolhido = item == null ? null : cad.item(item);
  final quantidade = TextEditingController(text: escolhido == null ? '' : _sugestao(motor, escolhido));
  final motivo = TextEditingController();
  var urgente = false;

  final enviar = await mostrarCartaoAcao<bool>(
    context,
    construir: (ctx) => StatefulBuilder(
      builder: (ctx, atualizar) {
        final t = Theme.of(ctx).textTheme;
        final pronto = escolhido != null && (double.tryParse(quantidade.text.replaceAll(',', '.')) ?? 0) > 0;
        return ConteudoCartaoAcao(
          ilustracao: const Caixa3D(forma: FormaCaixa3D.esteira, tamanho: 72),
          titulo: 'Pedir para compras',
          texto: 'Diga o que falta e por quê. O time de compras recebe e cota.',
          miolo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Autocomplete<ItemCadastro>(
                initialValue: TextEditingValue(text: escolhido?.rotulo ?? ''),
                displayStringForOption: (i) => i.rotulo,
                optionsBuilder: (v) => v.text.trim().isEmpty ? const [] : cad.itens.where((i) => i.ativo && RegrasCadastro.corresponde(i, v.text)).take(8),
                onSelected: (i) => atualizar(() {
                  escolhido = i;
                  quantidade.text = _sugestao(motor, i);
                }),
                fieldViewBuilder: (context, controlador, foco, _) => TextField(
                  controller: controlador,
                  focusNode: foco,
                  decoration: InputDecoration(
                    labelText: 'Material',
                    hintText: 'Comece a escrever o nome',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: escolhido == null ? null : const Icon(Icons.check_circle_rounded, color: Cores.sucesso),
                  ),
                ),
              ),
              if (escolhido != null) ...[
                const SizedBox(height: Espaco.p),
                Text('Tem ${Formato.quantidade(motor.saldoItem(escolhido!.codigo))} ${escolhido!.unidade} · mínimo ${Formato.quantidade(escolhido!.minimo)}', style: t.bodySmall),
              ],
              const SizedBox(height: Espaco.m),
              Builder(
                builder: (_) {
                  final passo = (escolhido != null && (cad.unidade(escolhido!.unidade)?.fracionada ?? false)) ? 0.5 : 1.0;
                  void ajustar(double delta) {
                    final atual = double.tryParse(quantidade.text.replaceAll(',', '.')) ?? 0;
                    final prox = (atual + delta).clamp(0.0, 999999.0);
                    atualizar(() => quantidade.text = Formato.quantidade(prox));
                  }
                  final valorAtual = double.tryParse(quantidade.text.replaceAll(',', '.')) ?? 0;
                  return Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton.filledTonal(
                          tooltip: 'Menos',
                          onPressed: valorAtual <= 0 ? null : () => ajustar(-passo),
                          icon: const Icon(Icons.remove_rounded, size: 22),
                        ),
                      ),
                      const SizedBox(width: Espaco.p),
                      Expanded(
                        child: TextField(
                          controller: quantidade,
                          textAlign: TextAlign.center,
                          style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => atualizar(() {}),
                          decoration: InputDecoration(labelText: 'Quantidade', suffixText: escolhido?.unidade),
                        ),
                      ),
                      const SizedBox(width: Espaco.p),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton.filled(
                          tooltip: 'Mais',
                          onPressed: () => ajustar(passo),
                          icon: const Icon(Icons.add_rounded, size: 22),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: Espaco.m),
              TextField(
                controller: motivo,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Motivo', hintText: 'Para que precisa e para quando'),
              ),
              const SizedBox(height: Espaco.p),
              LinhaInterruptor(titulo: 'É urgente', subtitulo: 'Compras vê este pedido primeiro', valor: urgente, aoMudar: (v) => atualizar(() => urgente = v)),
            ],
          ),
          principal: 'Enviar para compras',
          aoPrincipal: pronto ? () => Navigator.pop(ctx, true) : null,
          secundario: 'Cancelar',
        );
      },
    ),
  );

  if (enviar != true || escolhido == null) return;
  final qtd = double.tryParse(quantidade.text.replaceAll(',', '.')) ?? 0;
  final usuario = ref.read(usuarioProvider);
  final cadAtual = ref.read(cadastrosProvider);
  final setorCod = cadAtual.setoresAtivos.firstOrNull?.codigo ?? cadAtual.setores.firstOrNull?.codigo ?? '';
  final motivoTexto = motivo.text.trim().isEmpty ? null : motivo.text.trim();
  if (ref.read(bancoAtivoProvider)) {
    // Grava diretamente via RPC `compras.criar_solicitacao` sem depender da corrida de `BancoCompras.iniciar`.
    ref.read(bancoEstoqueProvider).solicitarCompraDireto(
      item: escolhido!.codigo,
      quantidade: qtd,
      setor: setorCod.isEmpty ? null : setorCod,
      motivo: motivoTexto,
      urgente: urgente,
    );
  } else {
    ref
        .read(integracaoProvider.notifier)
        .publicar(
          SolicitacaoCompra(
            quando: DateTime.now(),
            quem: usuario?.nome ?? 'Sistema',
            setor: setorCod,
            itens: [ItemEvento(codigo: escolhido!.codigo, quantidade: qtd, custoUnitario: motor.custoMedio(escolhido!.codigo))],
            motivo: motivoTexto,
            urgente: urgente,
          ),
        );
  }
  if (!context.mounted) return;
  await mostrarSucessoCaixa(context, titulo: 'Pedido enviado!', texto: '${Formato.quantidade(qtd)} ${escolhido!.unidade} de ${escolhido!.rotulo} foi para o time de compras.');
}

/// Quanto sugerir: o que falta para o mínimo, ou uma unidade.
String _sugestao(MotorEstoque motor, ItemCadastro item) {
  final falta = item.minimo - motor.saldoItem(item.codigo);
  return Formato.quantidade(falta > 0 ? falta : 1);
}
