import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dados/requisicoes.dart';
import '../dominio/perfil.dart';
import '../dominio/requisicao.dart';

void _aviso(BuildContext context, String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

String _erro(Object e) => switch (e) {
  ArgumentError(:final message) => '$message',
  StateError(:final message) => message,
  _ => '$e',
};

double? _num(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

/// Lista de materiais com quantidade, em linhas largas e fáceis de tocar no celular.
class EditorItens extends StatefulWidget {
  const EditorItens({super.key, required this.itens, required this.aoMudar});
  final List<ItemRequisicao> itens;
  final ValueChanged<List<ItemRequisicao>> aoMudar;

  @override
  State<EditorItens> createState() => _EditorItensState();
}

class _EditorItensState extends State<EditorItens> {
  ItemCadastro? _item;
  final _qtd = TextEditingController(text: '1');
  var _chave = 0;

  @override
  void dispose() {
    _qtd.dispose();
    super.dispose();
  }

  void _somar(double delta) {
    final atual = _num(_qtd.text) ?? 0;
    final prox = (atual + delta).clamp(0.0, 999999.0);
    setState(() => _qtd.text = Formato.quantidade(prox));
  }

  void _adicionar() {
    final q = _num(_qtd.text);
    if (_item == null || q == null || q <= 0) return;
    widget.aoMudar([...widget.itens, (item: _item!.codigo, quantidade: q)]);
    setState(() {
      _item = null;
      _qtd.text = '1';
      _chave++;
    });
  }

  @override
  Widget build(BuildContext context) => Consumer(
    builder: (context, ref, _) {
      final cad = ref.watch(cadastrosProvider);
      final passo = (_item != null && (cad.unidade(_item!.unidade)?.fracionada ?? false)) ? 0.5 : 1.0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampoRotulado(
            rotulo: 'Material',
            ajuda: _item == null ? null : 'Unidade: ${_item!.unidade}',
            child: Autocomplete<ItemCadastro>(
              key: ValueKey(_chave),
              displayStringForOption: (i) => i.rotulo,
              optionsBuilder: (v) => cad.itens.where((i) => i.ativo && !i.categoria.patrimonial && RegrasCadastro.corresponde(i, v.text)).take(12),
              onSelected: (i) => setState(() => _item = i),
              fieldViewBuilder: (context, c, f, _) => TextField(
                controller: c,
                focusNode: f,
                decoration: const InputDecoration(hintText: 'Digite o código ou nome do material', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
          ),
          const SizedBox(height: Espaco.m),
          CampoRotulado(
            rotulo: 'Quantidade',
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  height: 52,
                  child: IconButton.filledTonal(
                    tooltip: 'Menos',
                    onPressed: (_num(_qtd.text) ?? 0) <= 0 ? null : () => _somar(-passo),
                    icon: const Icon(Icons.remove_rounded, size: 24),
                  ),
                ),
                const SizedBox(width: Espaco.p),
                Expanded(
                  child: TextField(
                    controller: _qtd,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    decoration: InputDecoration(suffixText: _item?.unidade),
                  ),
                ),
                const SizedBox(width: Espaco.p),
                SizedBox(
                  width: 52,
                  height: 52,
                  child: IconButton.filled(
                    tooltip: 'Mais',
                    onPressed: () => _somar(passo),
                    icon: const Icon(Icons.add_rounded, size: 24),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espaco.m),
          FilledButton.tonalIcon(
            onPressed: _item == null ? null : _adicionar,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Adicionar material', maxLines: 1, softWrap: false),
          ),
          if (widget.itens.isNotEmpty) ...[
            const SizedBox(height: Espaco.m),
            Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                for (final (n, i) in widget.itens.indexed)
                  InputChip(
                    label: Text('${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''} ${cad.item(i.item)?.descricao ?? i.item}'),
                    onDeleted: () => widget.aoMudar([...widget.itens]..removeAt(n)),
                  ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

/// Contingência: o almoxarife registra a retirada e já dá a baixa.
Future<void> abrirRetiradaAlmoxarife(BuildContext context, WidgetRef ref) async {
  final cad = ref.read(cadastrosProvider);
  final grupo = ref.read(empresasGrupoProvider);
  final todosLocais = cad.locaisAtivos.isNotEmpty ? cad.locaisAtivos : cad.locais;
  final filiais = grupo.pontosApoio;
  var filial = ref.read(filialAtivaProvider);
  if (filial != null && !filiais.contains(filial)) filial = null;
  var local = cad.local(ref.read(configuracaoProvider).localPadrao)?.codigo ?? todosLocais.first.codigo;
  if (filial == null && filiais.length > 1) {
    filial = cad.local(local)?.filial ?? filiais.first;
  }

  List<LocalEstoque> locaisDaFilial() {
    if (filial == null || filiais.length <= 1) return todosLocais;
    final da = [for (final l in todosLocais) if (l.filial == filial) l];
    return da.isNotEmpty ? da : todosLocais;
  }

  final iniciais = locaisDaFilial();
  if (!iniciais.any((l) => l.codigo == local)) local = iniciais.first.codigo;

  PessoaGrupo? pessoa;
  final nome = TextEditingController();
  var empresa = grupo.ativas.first.codigo;
  var itens = <ItemRequisicao>[];

  await mostrarModal<void>(
    context,
    titulo: 'Retirada pelo almoxarife',
    subtitulo: 'Quando o crachá ou o tablet não deu certo: a baixa sai na hora',
    conteudo: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final locais = locaisDaFilial();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CampoRotulado(
              rotulo: 'Quem vai levar',
              ajuda: pessoa == null ? 'Não está na lista? Digite o nome completo.' : 'Pessoa cadastrada',
              child: Autocomplete<PessoaGrupo>(
                displayStringForOption: (p) => p.nome,
                optionsBuilder: (v) => grupo.pessoasAtivas.where((p) => p.nome.toLowerCase().contains(v.text.toLowerCase())),
                onSelected: (p) => set(() {
                  pessoa = p;
                  empresa = p.empresa;
                }),
                fieldViewBuilder: (context, c, f, _) => TextField(
                  controller: c,
                  focusNode: f,
                  onChanged: (v) {
                    nome.text = v;
                    if (pessoa != null && v != pessoa!.nome) set(() => pessoa = null);
                  },
                  decoration: const InputDecoration(hintText: 'Digite ou escolha o nome', prefixIcon: Icon(Icons.person_search_rounded)),
                ),
              ),
            ),
            const SizedBox(height: Espaco.g),
            EditorItens(itens: itens, aoMudar: (v) => set(() => itens = v)),
            if (filiais.length > 1) ...[
              const SizedBox(height: Espaco.g),
              CampoRotulado(
                rotulo: 'Unidade / filial de saída',
                ajuda: 'De qual unidade (Matriz ou filial) o material está saindo.',
                child: DropdownButtonFormField<String>(
                  key: ValueKey('filial_$filial'),
                  isExpanded: true,
                  initialValue: filial ?? filiais.first,
                  items: [for (final f in filiais) DropdownMenuItem(value: f, child: Text(f, maxLines: 1, softWrap: false))],
                  onChanged: (v) => set(() {
                    filial = v;
                    final prox = locaisDaFilial();
                    if (!prox.any((l) => l.codigo == local)) local = prox.first.codigo;
                  }),
                ),
              ),
            ],
            const SizedBox(height: Espaco.g),
            CampoRotulado(
              rotulo: 'Saindo de qual estoque',
              ajuda: 'O saldo será descontado deste local.',
              child: DropdownButtonFormField<String>(
                key: ValueKey('local_${filial}_$local'),
                isExpanded: true,
                initialValue: locais.any((l) => l.codigo == local) ? local : locais.first.codigo,
                items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.nome, maxLines: 1, softWrap: false))],
                onChanged: (v) => set(() => local = v ?? local),
              ),
            ),
            if (grupo.ativas.length > 1) ...[
              const SizedBox(height: Espaco.g),
              CampoRotulado(
                rotulo: 'Empresa que consome (CNPJ)',
                ajuda: 'Preenchida automaticamente ao escolher o funcionário.',
                child: DropdownButtonFormField<String>(
                  key: ValueKey(empresa),
                  isExpanded: true,
                  initialValue: empresa,
                  items: [for (final e in grupo.ativas) DropdownMenuItem(value: e.codigo, child: Text('${e.nome} · ${e.cnpj}', maxLines: 1, softWrap: false))],
                  onChanged: (v) => set(() => empresa = v ?? empresa),
                ),
              ),
            ],
          ],
        );
      },
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar', maxLines: 1, softWrap: false)),
      FilledButton(
        onPressed: () {
          try {
            final r = ref.read(requisicoesEstoqueProvider.notifier).retiradaPeloAlmoxarife(local: local, itens: itens, empresa: empresa, pessoa: pessoa?.codigo, nome: nome.text, motivo: null);
            Navigator.pop(ctx);
            _aviso(context, '${r.codigo}: baixa feita e entregue para ${r.solicitante}.');
          } catch (e) {
            _aviso(context, _erro(e));
          }
        },
        child: const Text('Dar baixa e entregar', maxLines: 1, softWrap: false),
      ),
    ],
  );
}
