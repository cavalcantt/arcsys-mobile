import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import '../dominio/servicos.dart';
import '../widgets/apoio.dart';
import '../widgets/editor_kit.dart';

/// Kits por plano: o que cada serviço consome, quanto custa em material,
/// a margem e quantos kits dá para montar com o estoque de hoje.
class KitsTela extends ConsumerWidget {
  const KitsTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Kits por plano', texto: 'A ficha técnica de cada plano: os itens e a quantidade que cada serviço consome. É ela que a baixa do atendimento usa.'),
    PassoAjuda(
      alvo: 'kits',
      titulo: 'Quantos dá para atender',
      texto: 'O número grande é quantos serviços do plano dá para fazer com o saldo do almoxarifado. O item que limita aparece embaixo: é o primeiro a comprar.',
    ),
    PassoAjuda(alvo: 'kits', titulo: 'Custo e margem', texto: 'O custo do kit usa o custo médio de cada item. A barra mostra quanto do valor do plano vai em material.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kits = ref.watch(kitsProvider);
    final motor = ref.watch(motorProvider);
    final cad = ref.watch(cadastrosProvider);
    final hoje = ref.watch(hojeProvider);
    final config = ref.watch(configuracaoProvider);
    final verValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final localBase = cad.local(config.localPadrao)?.codigo ?? cad.locaisAtivos.firstOrNull?.codigo ?? config.localPadrao;
    final piores = [...kits]..sort((a, b) => a.possiveis(motor, local: localBase, hoje: hoje).quantidade.compareTo(b.possiveis(motor, local: localBase, hoje: hoje).quantidade));
    final critico = piores.firstOrNull;
    final pc = critico?.possiveis(motor, local: localBase, hoje: hoje);

    return TelaPadrao(
      titulo: config.kits,
      subtitulo: 'O que cada serviço consome e quantos dá para atender hoje',
      passos: passos,
      filhos: [
        if (critico != null && pc != null && pc.quantidade <= 2)
          DicaSistema(texto: 'O ${critico.nome.toLowerCase()} só tem material para ${Formato.plural(pc.quantidade, 'serviço', 'serviços')}. Quem limita: ${cad.item(pc.gargalo ?? '')?.rotulo}.'),
        BarraAcoesLista(
          acoes: [
            FilledButton.icon(onPressed: () => abrirEditorKit(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: Text('Novo ${config.kit.toLowerCase()}')),
          ],
        ),
        AlvoAjuda(
          id: 'kits',
          child: kits.isEmpty
              ? const EstadoVazio(titulo: 'Nenhum kit cadastrado', texto: 'Crie o primeiro kit para acompanhar o consumo por serviço.', icone: Icons.widgets_outlined)
              : Grade(
                  maxColunas: 2,
                  larguraMinima: 460,
                  filhos: [for (final k in kits) _CartaoKit(kit: k, motor: motor, cad: cad, hoje: hoje, localBase: localBase, verValores: verValores)],
                ),
        ),
      ],
    );
  }
}

class _CartaoKit extends ConsumerStatefulWidget {
  const _CartaoKit({required this.kit, required this.motor, required this.cad, required this.hoje, required this.localBase, required this.verValores});
  final KitServico kit;
  final MotorEstoque motor;
  final Cadastros cad;
  final DateTime hoje;
  final String localBase;
  final bool verValores;

  @override
  ConsumerState<_CartaoKit> createState() => _CartaoKitState();
}

class _CartaoKitState extends ConsumerState<_CartaoKit> {
  bool _todos = false;

  @override
  Widget build(BuildContext context) {
    final KitServico(:linhas, :precoVenda) = widget.kit;
    final motor = widget.motor;
    final cad = widget.cad;
    final t = Theme.of(context).textTheme;
    final p = widget.kit.possiveis(motor, local: widget.localBase, hoje: widget.hoje);
    final custo = widget.kit.custo(motor);
    final material = precoVenda <= 0 ? 0.0 : custo / precoVenda;
    final cor = p.quantidade <= 1
        ? Cores.perigo
        : p.quantidade <= 3
        ? Cores.alerta
        : Cores.sucesso;
    int daPara(LinhaKit l) => (motor.disponivel(l.item, widget.localBase, hoje: widget.hoje) / l.quantidade + 1e-9).floor();
    final ordem = [...linhas]..sort((a, b) => daPara(a).compareTo(daPara(b)));
    final gargalo = cad.item(p.gargalo ?? '');
    final primeiro = cad.item(linhas.isEmpty ? '' : linhas.first.item);

    return Superficie(
      onTap: () => abrirEditorKit(context, ref, editar: widget.kit),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (primeiro != null) ...[ImagemCategoria(primeiro.categoria, tamanho: 56), const SizedBox(width: Espaco.m)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nº ${widget.kit.codigo}', style: t.bodySmall),
                    Text(widget.kit.nome, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    if (widget.kit.descricao != null) Text(widget.kit.descricao!, style: t.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Espaco.g),
          Container(
            padding: const EdgeInsets.all(Espaco.g),
            decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  Formato.inteiro(p.quantidade),
                  style: t.displayMedium?.copyWith(fontWeight: FontWeight.w900, color: cor, height: 1),
                ),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.quantidade == 1 ? 'serviço dá para atender' : 'serviços dá para atender', style: t.titleSmall),
                      if (gargalo != null)
                        Text(
                          'Quem limita: ${gargalo.descricao}',
                          style: t.bodyMedium?.copyWith(color: p.quantidade <= 3 ? cor : Cores.textoSuave, fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.verValores) ...[
            const SizedBox(height: Espaco.m),
            Row(
              children: [
                Expanded(child: _Valor('Material', Formato.moeda(custo, casas: 0))),
                Expanded(child: _Valor('Plano', Formato.moeda(precoVenda, casas: 0))),
                Expanded(child: _Valor('Material no preço', Formato.porcento(material))),
              ],
            ),
            const SizedBox(height: 6),
            BarraProgresso(valor: material, cor: Cores.inclusao),
          ],
          const SizedBox(height: Espaco.g),
          Text('O que vai no kit', style: t.titleSmall),
          const SizedBox(height: Espaco.p),
          for (final l in ordem.take(_todos ? 99 : 4))
            _LinhaKit(linha: l, item: cad.item(l.item), daPara: daPara(l), limita: l.item == p.gargalo, cor: cor, custo: l.quantidade * motor.custoMedio(l.item), verValores: widget.verValores),
          if (linhas.length > 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => setState(() => _todos = !_todos), child: Text(_todos ? 'Ver menos' : 'Ver mais (${linhas.length - 4})')),
            ),
        ],
      ),
    );
  }
}

class _Valor extends StatelessWidget {
  const _Valor(this.rotulo, this.valor);
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(rotulo, style: t.bodySmall),
        Text(valor, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _LinhaKit extends StatelessWidget {
  const _LinhaKit({required this.linha, required this.item, required this.daPara, required this.limita, required this.cor, required this.custo, required this.verValores});
  final LinhaKit linha;
  final ItemCadastro? item;
  final int daPara;
  final bool limita;
  final Color cor;
  final double custo;
  final bool verValores;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Espaco.p),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Cores.borda)),
      ),
      child: Row(
        children: [
          if (item != null) ImagemCategoria(item!.categoria, tamanho: 34),
          const SizedBox(width: Espaco.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item?.descricao ?? linha.item, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                Text(
                  '${Formato.quantidade(linha.quantidade)} ${item?.unidade ?? ''} por serviço · dá para $daPara',
                  style: t.bodySmall?.copyWith(color: limita ? cor : null, fontWeight: limita ? FontWeight.w700 : null),
                ),
              ],
            ),
          ),
          if (verValores) Text(Formato.moeda(custo), style: t.bodyMedium),
        ],
      ),
    );
  }
}
