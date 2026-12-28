import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../dados/providers.dart';
import '../dominio/placa.dart';

/// Nova placa ou edição: o que ela faz, em que estoque e prateleira fica.
Future<void> abrirPlaca(BuildContext context, WidgetRef ref, {Placa? editar}) {
  final acoes = ref.read(acoesPlacaProvider);
  final cad = ref.read(cadastrosProvider);
  final locais = cad.locaisAtivos;
  if (acoes.isEmpty || locais.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(acoes.isEmpty ? 'Nenhuma ação de placa disponível.' : 'Cadastre ao menos um local ativo antes de criar placas.')),
    );
    return Future.value();
  }
  var acao = (editar != null && acoes.any((a) => a.id == editar.acao)) ? editar.acao : acoes.first.id;
  var local = (editar != null && locais.any((l) => l.codigo == editar.local)) ? editar.local : locais.first.codigo;
  String? endereco = editar?.endereco;
  final nome = TextEditingController(text: editar?.nome);
  return abrirFormularioSimples(
    context,
    titulo: editar == null ? 'Nova placa' : 'Editar ${editar.codigo}',
    subtitulo: editar == null ? 'O código e o link saem sozinhos' : 'O link gravado não muda: só o que a placa abre',
    sucesso: editar == null ? 'Placa criada. Imprima o QR e grave a tag.' : 'Placa atualizada.',
    campos: (ctx, set) {
      final l = cad.local(local);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('O que a placa abre', style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: Espaco.p),
          for (final a in acoes)
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: OpcaoLista(titulo: a.rotulo, subtitulo: a.descricao, icone: a.icone, marcada: acao == a.id, onTap: () => set(() => acao = a.id)),
            ),
          const SizedBox(height: Espaco.p),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: locais.any((x) => x.codigo == local) ? local : locais.first.codigo,
                  decoration: const InputDecoration(labelText: 'Estoque onde fica'),
                  items: [for (final x in locais) DropdownMenuItem(value: x.codigo, child: Text(x.rotulo))],
                  onChanged: (v) => set(() {
                    local = v ?? local;
                    endereco = null;
                  }),
                ),
              ),
              if (l != null && l.temPrateleiras) ...[
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: l.enderecos.contains(endereco) ? endereco : null,
                    decoration: const InputDecoration(labelText: 'Prateleira (opcional)'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('O estoque todo')),
                      for (final e in l.enderecos) DropdownMenuItem<String?>(value: e, child: Text(e)),
                    ],
                    onChanged: (v) => set(() => endereco = v),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: Espaco.g),
          TextField(
            controller: nome,
            decoration: const InputDecoration(labelText: 'Nome na placa (opcional)', hintText: 'Almoxarifado · saída'),
          ),
        ],
      );
    },
    salvar: () => tentar(() {
      final n = ref.read(placasProvider.notifier);
      if (editar == null) {
        n.criar(acao: acao, local: local, endereco: endereco, nome: nome.text);
      } else {
        n.alterar(editar.codigo, acao: acao, local: local, endereco: endereco, semEndereco: endereco == null, nome: nome.text.trim());
      }
    }),
  );
}

/// Placas para um lugar de uma vez: por padrão entrada e saída.
Future<void> abrirConjunto(BuildContext context, WidgetRef ref) {
  final acoes = ref.read(acoesPlacaProvider);
  final cad = ref.read(cadastrosProvider);
  final locais = cad.locaisAtivos;
  if (acoes.isEmpty || locais.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(acoes.isEmpty ? 'Nenhuma ação de placa disponível.' : 'Cadastre ao menos um local ativo antes de criar placas.')),
    );
    return Future.value();
  }
  var local = locais.first.codigo;
  String? endereco;
  final marcadas = <String>{
    for (final a in acoes)
      if (a.id.endsWith('.entrada') || a.id.endsWith('.saida')) a.id,
  };
  return abrirFormularioSimples(
    context,
    titulo: 'Placas para um local',
    subtitulo: 'Uma placa por ação. Entrada e saída já vêm marcadas.',
    textoSalvar: 'Criar placas',
    sucesso: 'Placas criadas. Imprima e grave as tags.',
    campos: (ctx, set) {
      final l = cad.local(local);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: locais.any((x) => x.codigo == local) ? local : locais.first.codigo,
            decoration: const InputDecoration(labelText: 'Estoque'),
            items: [for (final x in locais) DropdownMenuItem(value: x.codigo, child: Text(x.rotulo))],
            onChanged: (v) => set(() {
              local = v ?? local;
              endereco = null;
            }),
          ),
          if (l != null && l.temPrateleiras) ...[
            const SizedBox(height: Espaco.g),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: l.enderecos.contains(endereco) ? endereco : null,
              decoration: const InputDecoration(labelText: 'Prateleira (opcional)'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('O estoque todo')),
                for (final e in l.enderecos) DropdownMenuItem<String?>(value: e, child: Text(e)),
              ],
              onChanged: (v) => set(() => endereco = v),
            ),
          ],
          const SizedBox(height: Espaco.g),
          for (final a in acoes)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: marcadas.contains(a.id),
              onChanged: (v) => set(() => v == true ? marcadas.add(a.id) : marcadas.remove(a.id)),
              secondary: Icon(a.icone),
              title: Text(a.rotulo),
              subtitle: Text(a.descricao),
            ),
        ],
      );
    },
    salvar: () => tentar(() {
      if (marcadas.isEmpty) throw ArgumentError('Marque pelo menos uma ação');
      ref
          .read(placasProvider.notifier)
          .criarConjunto(
            local: local,
            endereco: endereco,
            acoes: [
              for (final a in acoes)
                if (marcadas.contains(a.id)) a.id,
            ],
          );
    }),
  );
}

/// Arte da placa para imprimir (e de guia para a peça impressa em 3D): nome
/// da empresa, a ação em letras grandes, o local, o QR e o código.
class ArtePlaca extends ConsumerWidget {
  const ArtePlaca({super.key, required this.placa, this.largura = 300});
  final Placa placa;
  final double largura;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final org = ref.watch(organizacaoProvider);
    final cad = ref.watch(cadastrosProvider);
    final acao = RegrasPlaca.acao(placa.acao, ref.watch(acoesPlacaProvider));
    final cor = Theme.of(context).colorScheme.primary;
    final link = RegrasPlaca.link(ref.watch(urlBasePlacasProvider), placa.codigo);
    return Container(
      width: largura,
      padding: const EdgeInsets.all(Espaco.g),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Raio.g), boxShadow: Sombras.leve),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            org.nome.toUpperCase(),
            style: t.bodySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Cores.texto),
          ),
          const SizedBox(height: Espaco.p),
          Row(
            children: [
              Icon(acao?.icone ?? Icons.nfc_rounded, color: cor, size: 28),
              const SizedBox(width: Espaco.p),
              Expanded(
                child: Text(
                  (acao?.rotulo ?? placa.acao).toUpperCase(),
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: cor),
                ),
              ),
            ],
          ),
          Text([cad.local(placa.local)?.nome ?? placa.local, if (placa.endereco != null) 'prateleira ${placa.endereco}'].join(' · '), style: t.bodyMedium),
          const SizedBox(height: Espaco.m),
          Center(
            child: QrImageView(data: link, size: largura * .55, padding: EdgeInsets.zero),
          ),
          const SizedBox(height: Espaco.m),
          Row(
            children: [
              const Icon(Icons.nfc_rounded, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text('Aproxime o celular ou leia o QR', style: t.bodySmall)),
              Text(placa.codigo, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}
