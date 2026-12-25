import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/codigos.dart';
import '../dominio/modelos.dart';
import 'formulario.dart';

/// Rascunho do item enquanto a pessoa preenche (os passos extras do módulo
/// também leem e escrevem aqui).
class RascunhoItem {
  RascunhoItem([ItemCadastro? i])
    : categoria = i?.categoria,
      unidade = i?.unidade ?? 'un',
      controle = i?.controle ?? ControleItem.quantidade,
      fornecedores = {...?i?.fornecedores},
      ativo = i?.ativo ?? true {
    descricao.text = i?.descricao ?? '';
    barras.text = i?.codigoBarras ?? '';
    minimo.text = i == null ? '0' : Formato.quantidade(i.minimo);
    maximo.text = i == null ? '0' : Formato.quantidade(i.maximo);
    custo.text = i == null ? '' : Formato.decimal(i.custoReferencia, casas: 2);
    observacao.text = i?.observacao ?? '';
    referencia.text = i?.referencia ?? '';
  }

  CategoriaItem? categoria;
  final referencia = TextEditingController();
  final descricao = TextEditingController();
  String unidade;
  ControleItem controle;
  final barras = TextEditingController();
  final minimo = TextEditingController();
  final maximo = TextEditingController();
  final custo = TextEditingController();
  final observacao = TextEditingController();
  Set<String> fornecedores;
  bool ativo;
}

/// Cadastro (ou edição) do item em passos. [passosExtras] entram no fim (o
/// Estoque usa para o endereço e o saldo inicial) e [depois] roda com o item salvo.
Future<ItemCadastro?> abrirFormularioItem(
  BuildContext context,
  WidgetRef ref, {
  ItemCadastro? editar,
  RascunhoItem? rascunho,
  List<PassoCadastro> passosExtras = const [],
  void Function(ItemCadastro item)? depois,
  String titulo = 'Novo item',
  String? subtitulo,
}) async {
  final r = rascunho ?? RascunhoItem(editar);
  final cad = ref.read(cadastrosProvider);
  ItemCadastro? salvo;
  String? erro;
  await mostrarCadastroEmPassos(
    context,
    titulo: editar == null ? titulo : 'Editar ${editar.codigo}',
    subtitulo: subtitulo ?? (editar == null ? 'Todo item tem código e descrição' : editar.descricao),
    preenchimentoRapido: editar != null
        ? null
        : () {
            r.categoria ??= cad.categoriasAtivas.firstOrNull;
            if (r.categoria == null) return;
            if (r.descricao.text.isEmpty) r.descricao.text = '${r.categoria!.nome} novo';
            r.minimo.text = '5';
            r.maximo.text = '20';
            if (r.custo.text.isEmpty) r.custo.text = '10,00';
            r.fornecedores = {...cad.fornecedores.where((f) => f.categorias.contains(r.categoria!.prefixo)).take(1).map((f) => f.codigo)};
          },
    passos: [
      PassoCadastro(
        titulo: 'O que é',
        valido: () => r.categoria != null && r.descricao.text.trim().length >= 3,
        construir: (ctx) => StatefulBuilder(
          builder: (ctx, set) {
            final t = Theme.of(ctx).textTheme;
            final parecidos = editar != null ? const <({ItemCadastro item, double semelhanca})>[] : RegrasCadastro.parecidos(r.descricao.text, cad.itens, minimo: .45).take(3).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<CategoriaItem>(
                  isExpanded: true,
                  initialValue: r.categoria,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: [
                    for (final c in cad.categoriasAtivas) DropdownMenuItem(value: c, child: Text('${c.prefixo} · ${c.nome}')),
                    if (r.categoria != null && !r.categoria!.ativo) DropdownMenuItem(value: r.categoria, child: Text('${r.categoria!.prefixo} · ${r.categoria!.nome} (inativa)')),
                  ],
                  onChanged: (v) => set(() => r.categoria = v),
                ),
                if (r.categoria?.descricao != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(r.categoria!.descricao!, style: t.bodySmall),
                  ),
                const SizedBox(height: Espaco.g),
                Container(
                  padding: const EdgeInsets.all(Espaco.m),
                  decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
                  child: Row(
                    children: [
                      const Icon(Icons.tag_rounded, size: 18),
                      const SizedBox(width: Espaco.p),
                      Expanded(
                        child: Text(
                          editar == null ? 'Código: ${RegrasCadastro.proximoCodigo(cad.itens)} (o sistema dá o próximo número)' : 'Código: ${editar.codigo}',
                          style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Espaco.g),
                TextField(
                  controller: r.descricao,
                  onChanged: (_) => set(() {}),
                  decoration: const InputDecoration(labelText: 'Descrição (o que é, material, medida)'),
                ),
                if (r.descricao.text.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Fica assim: ${RegrasCadastro.padronizarDescricao(r.descricao.text)}', style: t.bodySmall),
                  ),
                const SizedBox(height: Espaco.g),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: r.barras,
                        decoration: const InputDecoration(labelText: 'Código de barras (opcional)', prefixIcon: Icon(Icons.qr_code_rounded)),
                      ),
                    ),
                    const SizedBox(width: Espaco.m),
                    Expanded(
                      child: TextField(
                        controller: r.referencia,
                        decoration: const InputDecoration(labelText: 'Código antigo ou de referência (opcional)'),
                      ),
                    ),
                  ],
                ),
                if (parecidos.isNotEmpty) ...[
                  const SizedBox(height: Espaco.g),
                  Aviso(
                    titulo: 'Já existe item parecido',
                    texto: [for (final p in parecidos) '${p.item.rotulo} (${Formato.porcento(p.semelhanca, casas: 0)} parecido)'].join('\n'),
                    icone: Icons.content_copy_rounded,
                  ),
                ],
              ],
            );
          },
        ),
      ),
      PassoCadastro(
        titulo: 'Como é controlado',
        construir: (ctx) => StatefulBuilder(
          builder: (ctx, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: cad.unidade(r.unidade) == null ? null : r.unidade,
                decoration: const InputDecoration(labelText: 'Unidade de medida'),
                items: [
                  for (final u in cad.unidadesAtivas) DropdownMenuItem(value: u.sigla, child: Text(u.rotulo)),
                  if (cad.unidade(r.unidade) != null && !cad.unidade(r.unidade)!.ativo) DropdownMenuItem(value: cad.unidade(r.unidade)!.sigla, child: Text('${cad.unidade(r.unidade)!.rotulo} (inativa)')),
                ],
                onChanged: (v) => set(() => r.unidade = v ?? r.unidade),
              ),
              const SizedBox(height: Espaco.g),
              for (final c in ControleItem.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: Espaco.p),
                  child: OpcaoLista(
                    titulo: c.rotulo,
                    subtitulo: switch (c) {
                      ControleItem.quantidade => 'Só a quantidade (papel, copos, limpeza)',
                      ControleItem.loteValidade => 'Lote e validade: sai primeiro o que vence antes',
                      ControleItem.serie => 'Cada unidade tem número próprio (equipamentos, ferramentas)',
                    },
                    marcada: r.controle == c,
                    onTap: () => set(() => r.controle = c),
                  ),
                ),
            ],
          ),
        ),
      ),
      PassoCadastro(
        titulo: 'Mínimo, máximo e compra',
        construir: (ctx) => StatefulBuilder(
          builder: (ctx, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: Espaco.m,
                runSpacing: Espaco.m,
                children: [
                  SizedBox(
                    width: 150,
                    child: TextField(
                      controller: r.minimo,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: 'Estoque mínimo', suffixText: r.unidade),
                    ),
                  ),
                  SizedBox(
                    width: 150,
                    child: TextField(
                      controller: r.maximo,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: 'Estoque máximo', suffixText: r.unidade),
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    child: TextField(
                      controller: r.custo,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Preço de referência', prefixText: 'R\$ '),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Espaco.p),
              Text('Abaixo do mínimo, o sistema avisa e sugere a compra até o máximo.', style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: Espaco.g),
              CampoMultiSelecao(
                rotulo: 'Fornecedores habituais',
                opcoes: [for (final f in cad.fornecedores) f.rotulo],
                selecionadas: {
                  for (final f in cad.fornecedores)
                    if (r.fornecedores.contains(f.codigo)) f.rotulo,
                },
                aoMudar: (v) => set(
                  () => r.fornecedores = {
                    for (final f in cad.fornecedores)
                      if (v.contains(f.rotulo)) f.codigo,
                  },
                ),
              ),
              const SizedBox(height: Espaco.g),
              TextField(
                controller: r.observacao,
                decoration: const InputDecoration(labelText: 'Observação (opcional)'),
              ),
              if (editar != null) InterruptorAtivo(ativo: r.ativo, aoMudar: (v) => set(() => r.ativo = v)),
            ],
          ),
        ),
      ),
      ...passosExtras,
    ],
    aoConcluir: () async {
      final n = ref.read(cadastrosProvider.notifier);
      erro = tentar(() {
        if (editar == null) {
          salvo = n.cadastrarItem(
            referencia: r.referencia.text,
            descricao: r.descricao.text,
            categoria: r.categoria!,
            unidade: r.unidade,
            controle: r.controle,
            custoReferencia: numero(r.custo.text) ?? 0,
            minimo: numero(r.minimo.text) ?? 0,
            maximo: numero(r.maximo.text) ?? 0,
            fornecedores: r.fornecedores.toList(),
            codigoBarras: r.barras.text,
            observacao: r.observacao.text.trim().isEmpty ? null : r.observacao.text.trim(),
          );
        } else {
          salvo = ItemCadastro(
            codigo: editar.codigo,
            descricao: r.descricao.text,
            categoria: r.categoria ?? editar.categoria,
            unidade: r.unidade,
            controle: r.controle,
            custoReferencia: numero(r.custo.text) ?? editar.custoReferencia,
            minimo: numero(r.minimo.text) ?? editar.minimo,
            maximo: numero(r.maximo.text) ?? editar.maximo,
            fornecedores: r.fornecedores.toList(),
            codigoBarras: r.barras.text.trim().isEmpty ? null : r.barras.text.trim(),
            observacao: r.observacao.text.trim().isEmpty ? null : r.observacao.text.trim(),
            ativo: r.ativo,
            referencia: r.referencia.text.trim().isEmpty ? null : r.referencia.text.trim(),
            familia: editar.familia,
            forma: editar.forma,
          );
          n.atualizarItem(salvo!);
        }
      });
      if (erro == null && salvo != null) depois?.call(salvo!);
    },
  );
  if (context.mounted) {
    if (erro != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi salvo: $erro')));
    } else if (salvo != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${salvo!.rotulo} ${editar == null ? 'cadastrado' : 'atualizado'}.')));
    }
  }
  return erro == null ? salvo : null;
}
