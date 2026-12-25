import 'dart:math';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/banco.dart';
import '../dados/providers.dart';
import '../dominio/inventario.dart';
import '../dominio/motor.dart';
import '../widgets/apoio.dart';
import '../widgets/painel_inventario.dart';

/// Inventário: contagem cega por local (quem conta não vê o saldo do
/// sistema). No fim, o sistema mostra as diferenças e lança os ajustes.
class InventarioTela extends ConsumerStatefulWidget {
  const InventarioTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Inventário', texto: 'Conte o que tem em cada local. A contagem é cega: quem conta não vê o saldo do sistema, para não ser influenciado.'),
    PassoAjuda(alvo: 'nova', titulo: 'Abrir contagem', texto: 'Escolha o local. Entram todos os itens que têm saldo ali. No celular, dá para ler o código de barras do item.'),
    PassoAjuda(alvo: 'contagem', titulo: 'Contar', texto: 'Use + e - ou digite a quantidade. A barra mostra quanto já foi contado.'),
    PassoAjuda(
      alvo: 'contagem',
      titulo: 'Fechar',
      texto: 'Ao fechar, aparecem as diferenças em quantidade e em reais e a acurácia (itens que bateram). Com o motivo, o sistema lança um ajuste para cada diferença.',
    ),
  ];

  @override
  ConsumerState<InventarioTela> createState() => _InventarioTelaState();
}

class _InventarioTelaState extends ConsumerState<InventarioTela> {
  String? _local;

  @override
  Widget build(BuildContext context) {
    // celular: a contagem cabe na mão — nome em cima, menos e mais embaixo
    if (MediaQuery.sizeOf(context).shortestSide < Quebra.celular) return const PainelInventario();
    final cad = ref.watch(cadastrosProvider);
    final config = ref.watch(configuracaoProvider);
    final motor = ref.watch(motorProvider);
    final contagens = ref.watch(inventariosProvider);
    final aberta = contagens.where((c) => !c.finalizada).firstOrNull;
    final fechadas = contagens.where((c) => c.finalizada).toList();
    final locais = cad.locaisAtivos;
    final localAtual = (_local != null && locais.any((l) => l.codigo == _local))
        ? _local!
        : (locais.any((l) => l.codigo == config.localPadrao) ? config.localPadrao : (locais.firstOrNull?.codigo ?? config.localPadrao));

    final celular = MediaQuery.sizeOf(context).width < Quebra.celular;
    return TelaPadrao(
      titulo: 'Inventário',
      subtitulo: 'Contagem cega por local, diferenças e ajuste automático',
      passos: InventarioTela.passos,
      filhos: [
        // celular: abrir contagem num cartão, com o local e o botão na largura toda
        if (celular && aberta == null)
          AlvoAjuda(
            id: 'nova',
            child: Superficie(
              padding: const EdgeInsets.all(Espaco.g),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Caixa3D(forma: FormaCaixa3D.pilha, tamanho: 56),
                      const SizedBox(width: Espaco.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Nova contagem', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            Text('Entram todos os itens com saldo no local.', style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Espaco.g),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: locais.any((l) => l.codigo == localAtual) ? localAtual : null,
                    decoration: const InputDecoration(labelText: 'Local'),
                    items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.nome))],
                    onChanged: (v) => setState(() => _local = v ?? localAtual),
                  ),
                  const SizedBox(height: Espaco.m),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                    onPressed: locais.isEmpty ? null : () => ref.read(inventariosProvider.notifier).abrir(localAtual),
                    icon: const Icon(Icons.fact_check_outlined, size: 18),
                    label: const Text('Abrir contagem'),
                  ),
                ],
              ),
            ),
          )
        else
          BarraAcoesLista(
            acoes: [
              if (aberta == null)
                AlvoAjuda(
                  id: 'nova',
                  child: Wrap(
                    spacing: Espaco.p,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 240,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: locais.any((l) => l.codigo == localAtual) ? localAtual : null,
                          decoration: const InputDecoration(labelText: 'Local', isDense: true),
                          items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.nome))],
                          onChanged: (v) => setState(() => _local = v ?? localAtual),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: locais.isEmpty ? null : () => ref.read(inventariosProvider.notifier).abrir(localAtual),
                        icon: const Icon(Icons.fact_check_outlined, size: 18),
                        label: const Text('Abrir contagem'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (aberta == null && fechadas.isEmpty)
          const EstadoVazio(
            titulo: 'Nenhuma contagem ainda',
            texto: 'Escolha um local e abra a contagem. Comece pela sala de preparo: é pequena e mostra como funciona.',
            icone: Icons.fact_check_outlined,
          ),
        if (aberta != null)
          AlvoAjuda(
            id: 'contagem',
            child: _Contagem(contagem: aberta, cad: cad, motor: motor),
          ),
        for (final c in fechadas) _Resultado(contagem: c, cad: cad, motor: motor),
      ],
    );
  }
}

class _Contagem extends ConsumerWidget {
  const _Contagem({required this.contagem, required this.cad, required this.motor});
  final ContagemInventario contagem;
  final Cadastros cad;
  final MotorEstoque motor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final n = ref.read(inventariosProvider.notifier);
    final bancoAtivo = ref.watch(bancoAtivoProvider);
    return Secao(
      titulo: '${contagem.codigo} · ${nomeLocal(cad, contagem.local)}',
      subtitulo: '${contagem.contados.length} de ${contagem.itens.length} itens contados',
      acao: Wrap(
        spacing: Espaco.p,
        children: [
          if (!bancoAtivo)
            TextButton(
              onPressed: () {
                // Demonstração: conta tudo com o saldo do sistema e umas poucas diferenças.
                final r = Random(contagem.codigo.hashCode);
                for (final i in contagem.itens) {
                  final s = motor.saldoItem(i, local: contagem.local);
                  final d = r.nextInt(10) == 0 ? (r.nextBool() ? 1 : -1) : 0;
                  n.contar(contagem.codigo, i, max(0, s + d).toDouble());
                }
              },
              child: const Text('Contar tudo (demonstração)'),
            ),
          FilledButton(onPressed: contagem.contados.isEmpty ? null : () => _fechar(context, ref), child: const Text('Fechar contagem')),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BarraProgresso(valor: contagem.progresso),
          const SizedBox(height: Espaco.g),
          for (final codigo in contagem.itens)
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: Row(
                children: [
                  Icon(
                    contagem.contados.containsKey(codigo) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: contagem.contados.containsKey(codigo) ? Cores.sucesso : Cores.textoFraco,
                  ),
                  const SizedBox(width: Espaco.p),
                  Expanded(child: Text(cad.item(codigo)?.rotulo ?? codigo, style: t.bodyMedium)),
                  IconButton.filledTonal(tooltip: 'Menos um', onPressed: () => n.contar(contagem.codigo, codigo, (contagem.contados[codigo] ?? 0) - 1), icon: const Icon(Icons.remove_rounded)),
                  SizedBox(
                    width: 70,
                    child: Text(contagem.contados.containsKey(codigo) ? Formato.quantidade(contagem.contados[codigo]!) : '-', textAlign: TextAlign.center, style: t.titleMedium),
                  ),
                  IconButton.filledTonal(tooltip: 'Mais um', onPressed: () => n.contar(contagem.codigo, codigo, (contagem.contados[codigo] ?? 0) + 1), icon: const Icon(Icons.add_rounded)),
                  const SizedBox(width: Espaco.p),
                  SizedBox(width: 30, child: Text(cad.item(codigo)?.unidade ?? '', style: t.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _fechar(BuildContext context, WidgetRef ref) {
    final motivo = TextEditingController(text: 'Diferença encontrada na contagem');
    final difs = contagem.diferencas(motor).where((d) => d.diferenca.abs() > 1e-9).toList();
    final verValores = podeFazer(ref.read(usuarioProvider), PermissaoSistema.verValores, ref.read(permissoesSistemaProvider));
    mostrarModal<void>(
      context,
      titulo: 'Fechar ${contagem.codigo}',
      subtitulo: 'Acurácia ${Formato.porcento(contagem.acuracia(motor))} · ${Formato.plural(difs.length, 'diferença', 'diferenças')}',
      conteudo: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (difs.isEmpty) const DicaSistema(texto: 'Tudo bateu com o sistema. Nenhum ajuste será lançado.'),
          for (final d in difs) _LinhaDiferenca(d: d, cad: cad, verValores: verValores),
          const SizedBox(height: Espaco.g),
          TextField(
            controller: motivo,
            decoration: const InputDecoration(labelText: 'Motivo dos ajustes'),
          ),
        ],
      ),
      acoes: (ctx) => [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Continuar contando')),
        FilledButton(
          onPressed: () {
            ref.read(inventariosProvider.notifier).finalizar(contagem.codigo, justificativa: motivo.text);
            Navigator.pop(ctx);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${contagem.codigo} fechada. ${Formato.plural(difs.length, 'ajuste lançado', 'ajustes lançados')}.')));
          },
          child: const Text('Fechar e ajustar'),
        ),
      ],
    );
  }
}

class _LinhaDiferenca extends StatelessWidget {
  const _LinhaDiferenca({required this.d, required this.cad, this.verValores = true});
  final DiferencaContagem d;
  final Cadastros cad;
  final bool verValores;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cor = d.diferenca < 0 ? Cores.perigo : Cores.sucesso;
    return Padding(
      padding: const EdgeInsets.only(bottom: Espaco.p),
      child: Row(
        children: [
          Expanded(child: Text(cad.item(d.item)?.rotulo ?? d.item, style: t.bodyMedium)),
          Text('sistema ${Formato.quantidade(d.sistema)} · contado ${Formato.quantidade(d.contado)}', style: t.bodySmall),
          const SizedBox(width: Espaco.m),
          Etiqueta(verValores ? '${d.diferenca > 0 ? '+' : ''}${Formato.quantidade(d.diferenca)} · ${Formato.moeda(d.valor, casas: 0)}' : '${d.diferenca > 0 ? '+' : ''}${Formato.quantidade(d.diferenca)}', cor: cor),
        ],
      ),
    );
  }
}

class _Resultado extends StatelessWidget {
  const _Resultado({required this.contagem, required this.cad, required this.motor});
  final ContagemInventario contagem;
  final Cadastros cad;
  final MotorEstoque motor;

  @override
  Widget build(BuildContext context) => CartaoItem(
    inicio: const Icon(Icons.verified_outlined, color: Cores.sucesso),
    titulo: '${contagem.codigo} · ${nomeLocal(cad, contagem.local)}',
    subtitulo: '${Formato.plural(contagem.contados.length, 'item contado', 'itens contados')} · ${Formato.data(contagem.inicio)}${contagem.responsavel == null ? '' : ' · ${contagem.responsavel}'}',
    etiquetas: const [Etiqueta('Fechada e ajustada', cor: Cores.sucesso)],
  );
}
