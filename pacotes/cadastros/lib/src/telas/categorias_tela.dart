import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/modelos.dart';
import 'formulario.dart';

/// Categorias de itens: definem o nome dos grupos e o prefixo do código.
/// É aqui que cada organização diz o que tem: "Urnas", "Merenda", "Medicamentos".
class CategoriasTela extends ConsumerWidget {
  const CategoriasTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Categorias', texto: 'Os grupos de itens da organização. O prefixo forma o código dos itens: categoria URN gera URN-001, URN-002.'),
    PassoAjuda(alvo: 'nova', titulo: 'Nova categoria', texto: 'Escolha o nome, o prefixo (2 a 5 letras), o ícone e uma frase do que entra nela. A frase aparece para quem cadastra itens.'),
    PassoAjuda(alvo: 'lista', titulo: 'Editar ou inativar', texto: 'Toque na categoria para mudar. Categoria inativa não aparece no cadastro de itens, mas os itens antigos continuam.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cad = ref.watch(cadastrosProvider);
    return TelaPadrao(
      titulo: 'Categorias de itens',
      subtitulo: '${Formato.plural(cad.categorias.length, 'categoria')} · o prefixo forma o código do item',
      passos: passos,
      filhos: [
        BarraAcoesLista(
          acoes: [
            AlvoAjuda(
              id: 'nova',
              child: FilledButton.icon(onPressed: () => abrirCategoria(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Nova categoria')),
            ),
          ],
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<CategoriaItem>(
            itens: cad.categorias,
            cartao: (c) {
              final n = cad.itens.where((i) => i.categoria.prefixo == c.prefixo).length;
              return CartaoItem(
                inicio: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .1), borderRadius: BorderRadius.circular(Raio.m)),
                  child: Icon(c.icone, color: Theme.of(context).colorScheme.primary),
                ),
                titulo: '${c.prefixo} · ${c.nome}',
                subtitulo: '${Formato.plural(n, 'item', 'itens')}${c.descricao == null ? '' : ' · ${c.descricao}'}',
                etiquetas: [if (!c.ativo) const Etiqueta('Inativa', cor: Cores.textoFraco)],
                onTap: () => abrirCategoria(context, ref, editar: c),
              );
            },
          ),
        ),
      ],
    );
  }
}

Future<void> abrirCategoria(BuildContext context, WidgetRef ref, {CategoriaItem? editar}) {
  final nome = TextEditingController(text: editar?.nome);
  final prefixo = TextEditingController(text: editar?.prefixo);
  final desc = TextEditingController(text: editar?.descricao);
  var icone = editar?.icone ?? iconesCategoria.first;
  var ativo = editar?.ativo ?? true;
  var forma = editar?.forma ?? FormaVolume.caixa;
  return abrirFormularioSimples(
    context,
    titulo: editar == null ? 'Nova categoria' : 'Editar ${editar.prefixo}',
    subtitulo: 'O prefixo identifica a categoria; os códigos dos itens são numéricos sequenciais',
    sucesso: 'Categoria salva.',
    campos: (ctx, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 140,
              child: TextField(
                controller: prefixo,
                enabled: editar == null,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Prefixo', hintText: 'MAT'),
              ),
            ),
            const SizedBox(width: Espaco.m),
            Expanded(
              child: TextField(
                controller: nome,
                decoration: const InputDecoration(labelText: 'Nome', hintText: 'Materiais'),
              ),
            ),
          ],
        ),
        const SizedBox(height: Espaco.g),
        TextField(
          controller: desc,
          decoration: const InputDecoration(labelText: 'O que entra nesta categoria (opcional)'),
        ),
        const SizedBox(height: Espaco.g),
        Text('Ícone', style: Theme.of(ctx).textTheme.bodySmall),
        const SizedBox(height: Espaco.p),
        Wrap(
          spacing: Espaco.p,
          runSpacing: Espaco.p,
          children: [for (final i in iconesCategoria) IconButton.filledTonal(tooltip: 'Usar este ícone', isSelected: i == icone, onPressed: () => set(() => icone = i), icon: Icon(i))],
        ),
        const SizedBox(height: Espaco.g),
        Text('Como aparece na prateleira do mapa', style: Theme.of(ctx).textTheme.bodySmall),
        const SizedBox(height: Espaco.p),
        Wrap(
          spacing: Espaco.p,
          runSpacing: Espaco.p,
          children: [for (final f in FormaVolume.values) ChoiceChip(avatar: Icon(f.icone, size: 16), label: Text(f.rotulo), selected: forma == f, onSelected: (_) => set(() => forma = f))],
        ),
        if (editar != null) InterruptorAtivo(ativo: ativo, aoMudar: (v) => set(() => ativo = v)),
      ],
    ),
    salvar: () => tentar(
      () => ref
          .read(cadastrosProvider.notifier)
          .salvarCategoria(
            CategoriaItem(
              prefixo: prefixo.text,
              nome: nome.text,
              icone: icone,
              descricao: desc.text.trim().isEmpty ? null : desc.text.trim(),
              ativo: ativo,
              forma: forma,
              patrimonial: editar?.patrimonial ?? false,
            ),
            nova: editar == null,
          ),
    ),
  );
}
