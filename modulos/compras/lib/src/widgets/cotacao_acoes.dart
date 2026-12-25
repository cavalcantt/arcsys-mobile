import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/providers.dart';
import '../dominio/compras.dart';
import '../dominio/mensagens.dart';

/// Nova cotação: os itens (com o que o estoque sugere já marcado), os
/// fornecedores e até quando responder.
Future<void> abrirNovaCotacao(BuildContext context, WidgetRef ref, {List<String> itensIniciais = const []}) {
  final cad = ref.read(cadastrosProvider);
  final sugestoes = ref.read(necessidadesCompraProvider);
  final linhas = <String, TextEditingController>{
    for (final n in sugestoes) n.item: TextEditingController(text: Formato.quantidade(n.quantidade)),
    for (final i in itensIniciais) i: TextEditingController(text: Formato.quantidade(sugestoes.where((n) => n.item == i).firstOrNull?.quantidade ?? 1)),
  };
  final marcados = <String>{...itensIniciais, if (itensIniciais.isEmpty) ...sugestoes.map((n) => n.item)};
  var fornecedores = <String>{};
  var prazo = DateTime.now().add(const Duration(days: 2));
  final obs = TextEditingController();

  Set<String> sugerirFornecedores() => {
    for (final c in marcados)
      for (final f in cad.fornecedores)
        if (f.categorias.contains(cad.item(c)?.categoria.prefixo)) f.codigo,
  };
  fornecedores = sugerirFornecedores();

  return abrirFormularioSimples(
    context,
    titulo: 'Nova cotação',
    subtitulo: 'Escolha os itens e os fornecedores. Depois mande pelo WhatsApp.',
    textoSalvar: 'Criar cotação',
    campos: (ctx, set) {
      final t = Theme.of(ctx).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sugestoes.isNotEmpty) ...[Text('O estoque sugere (abaixo do mínimo)', style: t.titleSmall), const SizedBox(height: Espaco.p)],
          for (final e in linhas.entries)
            Row(
              children: [
                Checkbox(
                  value: marcados.contains(e.key),
                  onChanged: (v) => set(() {
                    v == true ? marcados.add(e.key) : marcados.remove(e.key);
                    fornecedores = sugerirFornecedores();
                  }),
                ),
                Expanded(child: Text(cad.item(e.key)?.rotulo ?? e.key, style: t.bodyMedium)),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: e.value,
                    decoration: InputDecoration(isDense: true, suffixText: cad.item(e.key)?.unidade),
                  ),
                ),
              ],
            ),
          const SizedBox(height: Espaco.p),
          Autocomplete<ItemCadastro>(
            displayStringForOption: (i) => i.rotulo,
            optionsBuilder: (v) => cad.itens.where((i) => i.ativo && !linhas.containsKey(i.codigo) && RegrasCadastro.corresponde(i, v.text)).take(10),
            onSelected: (i) => set(() {
              linhas[i.codigo] = TextEditingController(text: '1');
              marcados.add(i.codigo);
              fornecedores = sugerirFornecedores();
            }),
            fieldViewBuilder: (context, c, f, _) => TextField(
              controller: c,
              focusNode: f,
              decoration: const InputDecoration(labelText: 'Acrescentar item (número ou descrição)', prefixIcon: Icon(Icons.add_rounded)),
            ),
          ),
          const SizedBox(height: Espaco.g),
          CampoMultiSelecao(
            rotulo: 'Fornecedores (já vêm os que vendem essas categorias)',
            opcoes: [for (final f in cad.fornecedores) f.rotulo],
            selecionadas: {
              for (final f in cad.fornecedores)
                if (fornecedores.contains(f.codigo)) f.rotulo,
            },
            aoMudar: (v) => set(
              () => fornecedores = {
                for (final f in cad.fornecedores)
                  if (v.contains(f.rotulo)) f.codigo,
              },
            ),
          ),
          const SizedBox(height: Espaco.g),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(context: ctx, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)), initialDate: prazo);
                    if (d != null) set(() => prazo = d);
                  },
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text('Responder até ${Formato.data(prazo)}'),
                ),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: obs,
                  decoration: const InputDecoration(labelText: 'Observação para o fornecedor (opcional)'),
                ),
              ),
            ],
          ),
        ],
      );
    },
    salvar: () => tentar(() {
      final itens = <ItemPedido>[
        for (final c in marcados)
          if ((numero(linhas[c]?.text ?? '') ?? 0) > 0) (item: c, quantidade: numero(linhas[c]!.text)!),
      ];
      ref.read(cotacoesProvider.notifier).criar(itens: itens, fornecedores: fornecedores.toList(), responderAte: prazo, observacao: obs.text.trim().isEmpty ? null : obs.text.trim());
    }),
    sucesso: 'Cotação criada. Agora mande para cada fornecedor pelo WhatsApp.',
  );
}

/// Mensagem pronta no WhatsApp para um fornecedor. A pessoa confere o
/// número e o texto e abre o WhatsApp, que é onde a mensagem é enviada.
/// Por onde a cotação ou o pedido vai para o fornecedor.
enum CanalEnvio { whatsapp, email }

/// Manda a cotação (ou o pedido) pelo WhatsApp ou pelo e-mail do cadastro do
/// fornecedor. A mensagem já vem pronta; quem envia é a pessoa de compras.
Future<void> abrirWhatsApp(BuildContext context, WidgetRef ref, {required Cotacao cotacao, required String fornecedor, bool pedido = false, CanalEnvio canal = CanalEnvio.whatsapp}) {
  final cad = ref.read(cadastrosProvider);
  final org = ref.read(organizacaoProvider);
  final f = cad.fornecedor(fornecedor);
  if (f == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fornecedor não encontrado no cadastro.')));
    return Future.value();
  }
  final porEmail = canal == CanalEnvio.email;
  final tel = TextEditingController(text: porEmail ? (f.email ?? '') : (f.telefone ?? ''));
  final assunto = TextEditingController(text: '${pedido ? 'Pedido de compra' : 'Pedido de cotação'} ${cotacao.codigo} · ${org.nome}');
  var salvar = porEmail ? !f.temEmail : !f.temWhatsApp;
  final venc = cotacao.vencedores();
  final proposta = cotacao.propostas.firstWhere((p) => p.fornecedor == fornecedor);
  final texto = TextEditingController(
    text: pedido
        ? MensagemWhatsApp.pedido(
            empresa: org.nome,
            codigo: cotacao.codigo,
            contato: f.contato,
            itens: [
              for (final i in cotacao.itens)
                if (venc[i.item] == fornecedor)
                  (descricao: cad.item(i.item)?.descricao ?? i.item, quantidade: i.quantidade, unidade: cad.item(i.item)?.unidade ?? 'un', preco: proposta.precos[i.item] ?? 0),
            ],
            frete: proposta.frete,
          )
        : MensagemWhatsApp.cotacao(
            empresa: org.nome,
            codigo: cotacao.codigo,
            contato: f.contato,
            responderAte: cotacao.prazoResposta,
            observacao: cotacao.observacao,
            link: proposta.codigoDeAcesso == null ? null : MensagemWhatsApp.linkPublicoCotacao(proposta.codigoDeAcesso!),
            itens: [for (final i in cotacao.itens) (descricao: cad.item(i.item)?.descricao ?? i.item, quantidade: i.quantidade, unidade: cad.item(i.item)?.unidade ?? 'un')],
          ),
  );
  return abrirFormularioSimples(
    context,
    titulo: '${pedido ? 'Pedido' : 'Cotação'} para ${f.nomeFantasia} ${porEmail ? 'por e-mail' : 'no WhatsApp'}',
    subtitulo: porEmail
        ? 'O e-mail vem do cadastro do fornecedor. O seu programa de e-mail abre com a mensagem pronta; é você quem envia.'
        : 'O número vem do cadastro do fornecedor. O WhatsApp abre com a mensagem pronta; é você quem envia.',
    textoSalvar: porEmail ? 'Abrir o e-mail' : 'Abrir no WhatsApp',
    campos: (ctx, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: tel,
          keyboardType: porEmail ? TextInputType.emailAddress : TextInputType.phone,
          onChanged: (_) => set(() {}),
          decoration: porEmail
              ? const InputDecoration(labelText: 'E-mail do fornecedor', prefixIcon: Icon(Icons.mail_outline_rounded))
              : const InputDecoration(labelText: 'WhatsApp do fornecedor (com DDD)', hintText: '(11) 99123-4567', prefixIcon: Icon(Icons.chat_outlined)),
        ),
        if (salvar || tel.text.trim() != (porEmail ? f.email ?? '' : f.telefone ?? '').trim())
          LinhaInterruptor(titulo: porEmail ? 'Guardar este e-mail no cadastro do fornecedor' : 'Guardar este número no cadastro do fornecedor', valor: salvar, aoMudar: (v) => set(() => salvar = v)),
        if (porEmail) ...[
          const SizedBox(height: Espaco.m),
          TextField(
            controller: assunto,
            decoration: const InputDecoration(labelText: 'Assunto'),
          ),
        ],
        const SizedBox(height: Espaco.p),
        TextField(
          controller: texto,
          minLines: 8,
          maxLines: 16,
          decoration: const InputDecoration(labelText: 'Mensagem', alignLabelWithHint: true),
        ),
      ],
    ),
    salvar: () {
      if (porEmail) {
        final e = tel.text.trim();
        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) return 'E-mail inválido. Confira o endereço do fornecedor.';
        if (salvar) ref.read(cadastrosProvider.notifier).atualizarFornecedor(f.comContatos(email: e));
        if (!pedido) ref.read(cotacoesProvider.notifier).marcarEnviada(cotacao.codigo, fornecedor, meio: 'email');
        launchUrl(MensagemEmail.link(e, assunto.text, texto.text), mode: LaunchMode.externalApplication);
        return null;
      }
      final n = MensagemWhatsApp.numero(tel.text);
      if (n == null) return 'Número inválido. Use o DDD e o número, ex.: (18) 99123-4567.';
      if (salvar) ref.read(cadastrosProvider.notifier).atualizarFornecedor(f.comTelefone(tel.text.trim()));
      if (!pedido) ref.read(cotacoesProvider.notifier).marcarEnviada(cotacao.codigo, fornecedor);
      launchUrl(MensagemWhatsApp.link(n, texto.text), mode: LaunchMode.externalApplication);
      return null;
    },
  );
}

/// Lança o que o fornecedor respondeu: preço de cada item, prazo e frete.
Future<void> abrirResposta(BuildContext context, WidgetRef ref, {required Cotacao cotacao, required String fornecedor}) {
  final cad = ref.read(cadastrosProvider);
  final p = cotacao.propostas.firstWhere((x) => x.fornecedor == fornecedor);
  final precos = {for (final i in cotacao.itens) i.item: TextEditingController(text: p.precos[i.item] == null ? '' : Formato.decimal(p.precos[i.item]!, casas: 2))};
  final prazo = TextEditingController(text: '${p.prazoDias}');
  final frete = TextEditingController(text: p.frete == 0 ? '' : Formato.decimal(p.frete, casas: 2));
  return abrirFormularioSimples(
    context,
    titulo: 'Resposta de ${cad.fornecedor(fornecedor)?.nomeFantasia ?? fornecedor}',
    subtitulo: 'Deixe em branco o item que ele não tem.',
    textoSalvar: 'Lançar resposta',
    sucesso: 'Resposta lançada. O mapa comparativo já foi atualizado.',
    campos: (ctx, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in cotacao.itens)
          Padding(
            padding: const EdgeInsets.only(bottom: Espaco.p),
            child: Row(
              children: [
                Expanded(child: Text('${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''} · ${cad.item(i.item)?.rotulo ?? i.item}')),
                const SizedBox(width: Espaco.p),
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: precos[i.item],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(isDense: true, labelText: 'Preço unitário', prefixText: 'R\$ '),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Espaco.p),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: prazo,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Prazo (dias)'),
              ),
            ),
            const SizedBox(width: Espaco.m),
            Expanded(
              child: TextField(
                controller: frete,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Frete (opcional)', prefixText: 'R\$ '),
              ),
            ),
          ],
        ),
      ],
    ),
    salvar: () => tentar(() {
      final m = <String, double>{};
      for (final e in precos.entries) {
        final txt = e.value.text.trim();
        if (txt.isEmpty) continue;
        final v = numero(txt);
        if (v == null || !v.isFinite || v <= 0) throw ArgumentError('Preço inválido para o item ${e.key}.');
        m[e.key] = v;
      }
      if (m.isEmpty) throw ArgumentError('Informe o preço de pelo menos um item');
      final prazoVal = int.tryParse(prazo.text.trim());
      if (prazoVal == null || prazoVal < 0) throw ArgumentError('Informe um prazo de entrega válido.');
      final freteTxt = frete.text.trim();
      final freteVal = freteTxt.isEmpty ? 0.0 : numero(freteTxt);
      if (freteVal == null || !freteVal.isFinite || freteVal < 0) throw ArgumentError('Frete inválido.');
      ref.read(cotacoesProvider.notifier).registrarResposta(cotacao.codigo, fornecedor, precos: m, prazoDias: prazoVal, frete: freteVal);
    }),
  );
}
