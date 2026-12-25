import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/modelos.dart';
import 'formulario.dart';

/// Locais de estoque e as prateleiras de cada um (corredores × níveis).
class LocaisTela extends ConsumerWidget {
  const LocaisTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Locais e prateleiras', texto: 'Onde fica o estoque: almoxarifado, depósitos, salas, unidades e veículos. Cada saldo é guardado por local.'),
    PassoAjuda(alvo: 'novo', titulo: 'Prateleiras', texto: 'Diga quantos corredores (A, B, C...) e quantos níveis o local tem. O sistema monta os endereços (A-1, A-2...) e o mapa do estoque.'),
    PassoAjuda(alvo: 'lista', titulo: 'Editar', texto: 'Toque no local para mudar o nome, as prateleiras ou inativar.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cad = ref.watch(cadastrosProvider);
    return TelaPadrao(
      titulo: 'Locais e prateleiras',
      subtitulo: '${Formato.plural(cad.locais.length, 'local', 'locais')} · ${cad.locais.fold(0, (s, l) => s + l.enderecos.length)} endereços de prateleira',
      passos: passos,
      filhos: [
        BarraAcoesLista(
          acoes: [
            AlvoAjuda(
              id: 'novo',
              child: FilledButton.icon(onPressed: () => abrirLocal(context, ref), icon: const Icon(Icons.add_location_alt_outlined, size: 18), label: const Text('Novo local')),
            ),
          ],
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<LocalEstoque>(
            itens: cad.locais,
            cartao: (l) => CartaoItem(
              inicio: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .1), borderRadius: BorderRadius.circular(Raio.m)),
                child: Icon(l.tipo.icone, color: Theme.of(context).colorScheme.primary),
              ),
              titulo: l.rotulo,
              subtitulo:
                  '${l.tipo.rotulo} · guarda: ${l.categorias.isEmpty ? 'todas as categorias' : [for (final p in l.categorias) cad.categoria(p)?.nome ?? p].join(', ')} · ${l.temPrateleiras ? '${Formato.plural(l.corredores.length, 'corredor', 'corredores')} (${l.corredores.join(', ')}) × ${Formato.plural(l.niveis, 'nível', 'níveis')} = ${l.enderecos.length} endereços' : 'sem prateleiras'}',
              etiquetas: [if (!l.ativo) const Etiqueta('Inativo', cor: Cores.textoFraco)],
              onTap: () => abrirLocal(context, ref, editar: l),
            ),
          ),
        ),
      ],
    );
  }
}

const _letras = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

Future<void> abrirLocal(BuildContext context, WidgetRef ref, {LocalEstoque? editar}) {
  final codigo = TextEditingController(text: editar?.codigo);
  final nome = TextEditingController(text: editar?.nome);
  var tipo = editar?.tipo ?? TipoLocal.almoxarifado;
  var prateleiras = editar?.temPrateleiras ?? true;
  var inicio = editar == null || editar.corredores.isEmpty ? 0 : _letras.indexOf(editar.corredores.first).clamp(0, 20);
  var corredores = editar == null || editar.corredores.isEmpty ? 3.0 : editar.corredores.length.toDouble().clamp(1.0, (26 - inicio).clamp(1, 10).toDouble());
  var niveis = editar == null || editar.niveis == 0 ? 4.0 : editar.niveis.toDouble().clamp(1.0, 12.0);
  var ativo = editar?.ativo ?? true;
  var cats = {...?editar?.categorias};
  final cad = ref.read(cadastrosProvider);
  List<String> letras() => [for (var i = 0; i < corredores.round() && inicio + i < 26; i++) _letras[inicio + i]];

  return abrirFormularioSimples(
    context,
    titulo: editar == null ? 'Novo local' : 'Editar ${editar.codigo}',
    subtitulo: 'Os endereços da prateleira saem dos corredores e níveis',
    sucesso: 'Local salvo.',
    campos: (ctx, set) {
      final t = Theme.of(ctx).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 140,
                child: TextField(
                  controller: codigo,
                  enabled: editar == null,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Código', hintText: 'ALM'),
                ),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: TextField(
                  controller: nome,
                  decoration: const InputDecoration(labelText: 'Nome', hintText: 'Almoxarifado central'),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espaco.g),
          DropdownButtonFormField<TipoLocal>(
            isExpanded: true,
            initialValue: tipo,
            decoration: const InputDecoration(labelText: 'Tipo'),
            items: [for (final x in TipoLocal.values) DropdownMenuItem(value: x, child: Text(x.rotulo))],
            onChanged: (v) => set(() => tipo = v ?? tipo),
          ),
          const SizedBox(height: Espaco.g),
          CampoMultiSelecao(
            rotulo: 'Categorias que este estoque guarda (vazio = todas)',
            opcoes: [for (final c in cad.categoriasAtivas) c.nome],
            selecionadas: {
              for (final c in cad.categorias)
                if (cats.contains(c.prefixo)) c.nome,
            },
            aoMudar: (v) => set(
              () => cats = {
                for (final c in cad.categorias)
                  if (v.contains(c.nome)) c.prefixo,
              },
            ),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: prateleiras, onChanged: (v) => set(() => prateleiras = v), title: const Text('Tem prateleiras com endereço')),
          if (prateleiras) ...[
            Row(
              children: [
                SizedBox(width: 170, child: Text('Corredores: ${letras().length} (${letras().join(', ')})', style: t.bodyMedium)),
                Expanded(
                  child: Slider(
                    value: corredores.clamp(1.0, 10.0),
                    min: 1,
                    max: 10,
                    divisions: 9,
                    label: '${letras().length}',
                    onChanged: (v) => set(() => corredores = v.clamp(1.0, (26 - inicio).clamp(1, 10).toDouble())),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(width: 170, child: Text('Começa pela letra ${_letras[inicio]}', style: t.bodyMedium)),
                Expanded(
                  child: Slider(
                    value: inicio.toDouble().clamp(0.0, 20.0),
                    min: 0,
                    max: 20,
                    divisions: 20,
                    label: _letras[inicio],
                    onChanged: (v) => set(() {
                      inicio = v.round();
                      final maxC = (26 - inicio).clamp(1, 10).toDouble();
                      if (corredores > maxC) corredores = maxC;
                    }),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                SizedBox(width: 170, child: Text('Níveis: ${niveis.round()}', style: t.bodyMedium)),
                Expanded(
                  child: Slider(value: niveis, min: 1, max: 12, divisions: 11, label: '${niveis.round()}', onChanged: (v) => set(() => niveis = v)),
                ),
              ],
            ),
            const SizedBox(height: Espaco.p),
            Text('Como fica (${letras().length * niveis.round()} endereços)', style: t.bodySmall),
            const SizedBox(height: Espaco.p),
            MapaCalor(
              linhas: [for (var n = 1; n <= niveis.round(); n++) 'Nível $n'],
              colunas: [for (final c in letras()) 'Corredor $c'],
              alturaCelula: 30,
              celula: (n, c) => CelulaMapa(cor: Color.lerp(Cores.superficie, Theme.of(ctx).colorScheme.primary, .18)!, sigla: '${letras()[c]}-${n + 1}', dica: 'Endereço ${letras()[c]}-${n + 1}'),
              legenda: const [],
            ),
          ],
          if (editar != null) InterruptorAtivo(ativo: ativo, aoMudar: (v) => set(() => ativo = v)),
        ],
      );
    },
    salvar: () => tentar(
      () => ref
          .read(cadastrosProvider.notifier)
          .salvarLocal(
            LocalEstoque(
              codigo: codigo.text,
              nome: nome.text,
              tipo: tipo,
              corredores: prateleiras ? letras() : const [],
              niveis: prateleiras ? niveis.round() : 0,
              ativo: ativo,
              categorias: cats,
              filial: editar?.filial,
            ),
            nova: editar == null,
          ),
    ),
  );
}
