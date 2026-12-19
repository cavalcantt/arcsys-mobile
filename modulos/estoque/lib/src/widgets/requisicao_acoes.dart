import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dados/requisicoes.dart';
import '../dominio/requisicao.dart';
import 'retirada_almoxarife.dart';

export 'retirada_almoxarife.dart';

void _aviso(BuildContext context, String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

String _erro(Object e) => switch (e) {
  ArgumentError(:final message) => '$message',
  StateError(:final message) => message,
  _ => '$e',
};

double? _num(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

String resumoItens(Cadastros cad, List<ItemRequisicao> itens) =>
    [for (final i in itens) '${Formato.quantidade(i.quantidade)} ${cad.item(i.item)?.unidade ?? ''} ${cad.item(i.item)?.descricao ?? i.item}'].join(' · ');

/// O gestor aprova o pedido com item crítico (um toque).
void aprovarRequisicao(BuildContext context, WidgetRef ref, RequisicaoEstoque r) {
  try {
    ref.read(requisicoesEstoqueProvider.notifier).aprovar(r.codigo);
    _aviso(context, '${r.codigo} aprovada: já está na fila do almoxarifado.');
  } catch (e) {
    _aviso(context, _erro(e));
  }
}

/// Na entrega, a pessoa encosta o crachá de novo (NFC) ou mostra o QR dele:
/// é a prova de que recebeu. Devolve o nome de quem confirmou, ou nulo.
Future<String?> lerCrachaDaEntrega(BuildContext context, WidgetRef ref, RequisicaoEstoque r) async {
  String? lido;
  if (nfcDisponivel) {
    _aviso(context, 'Encoste o crachá no celular...');
    try {
      lido = await lerLinkNfc();
    } catch (_) {}
  }
  if (lido == null && context.mounted) lido = await lerCodigoComCamera(context, titulo: 'Ler o crachá', subtitulo: 'Aponte a câmera para o QR do crachá');
  if (lido == null || !context.mounted) return null;
  final codigo = SugestoesBalcao.pessoaLida(lido, PessoaGrupo.codigoDoTexto);
  final p = codigo == null ? null : ref.read(empresasGrupoProvider).pessoa(codigo);
  if (p == null) {
    _aviso(context, 'Crachá não reconhecido.');
    return null;
  }
  if (r.pessoa != null && p.codigo != r.pessoa) {
    _aviso(context, 'Este crachá é de ${p.nome}, não de ${r.solicitante}.');
    return null;
  }
  return p.nome;
}

/// O almoxarife separa e dá a baixa. Pode entregar menos que o pedido.
Future<void> abrirBaixaRequisicao(BuildContext context, WidgetRef ref, RequisicaoEstoque r) async {
  final cad = ref.read(cadastrosProvider);
  final motor = ref.read(motorProvider);
  final agora = DateTime.now();
  final campos = {
    for (final i in r.itens)
      i.item: TextEditingController(
        text: Formato.quantidade(i.quantidade <= motor.disponivel(i.item, r.origem, hoje: agora) ? i.quantidade : motor.disponivel(i.item, r.origem, hoje: agora)),
      ),
  };
  final levador = TextEditingController();
  String? recebedor;
  await mostrarModal<void>(
    context,
    titulo: '${r.tipo == TipoRequisicao.retirada ? 'Entregar' : 'Separar e enviar'} ${r.codigo}',
    subtitulo: r.tipo == TipoRequisicao.retirada ? 'Para ${r.solicitante}' : 'De ${cad.local(r.origem)?.nome} para ${cad.local(r.destino ?? '')?.nome}',
    conteudo: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in r.itens) ...[
          Builder(
            builder: (ctx) {
              final tem = motor.disponivel(i.item, r.origem, hoje: agora);
              String lotes;
              try {
                final ls = motor.escolherLotes(i.item, r.origem, i.quantidade <= tem ? i.quantidade : tem, hoje: agora).where((l) => l.lote != null);
                lotes = ls.isEmpty ? '' : 'Pegue do lote ${ls.map((l) => l.lote).join(', ')}';
              } catch (_) {
                lotes = '';
              }
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cad.item(i.item)?.rotulo ?? i.item, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          'Pediu ${Formato.quantidade(i.quantidade)} · tem ${Formato.quantidade(tem)}${lotes.isEmpty ? '' : ' · $lotes'}',
                          style: TextStyle(color: tem < i.quantidade ? Cores.perigo : Cores.textoSuave),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Espaco.m),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: campos[i.item],
                      decoration: InputDecoration(labelText: 'Entregar', suffixText: cad.item(i.item)?.unidade),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: Espaco.g),
        ],
        if (r.tipo == TipoRequisicao.transferencia)
          TextField(
            controller: levador,
            decoration: const InputDecoration(labelText: 'Quem vai levar (motorista)'),
          ),
        if (r.tipo == TipoRequisicao.retirada)
          StatefulBuilder(
            builder: (ctx, set) => Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
              child: Row(
                children: [
                  Icon(recebedor == null ? Icons.badge_outlined : Icons.verified_rounded, color: recebedor == null ? Cores.textoSuave : Cores.sucesso, size: 28),
                  const SizedBox(width: Espaco.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(recebedor == null ? 'Quem recebe: ${r.solicitante}' : 'Recebido por $recebedor', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(recebedor == null ? 'A pessoa encosta o crachá para confirmar que recebeu (opcional).' : 'Crachá conferido na entrega.', style: Theme.of(ctx).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (recebedor == null)
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final n = await lerCrachaDaEntrega(context, ref, r);
                        if (n != null) set(() => recebedor = n);
                      },
                      icon: const Icon(Icons.contactless_outlined, size: 18),
                      label: const Text('Crachá'),
                    ),
                ],
              ),
            ),
          ),
      ],
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      FilledButton(
        onPressed: () {
          try {
            final q = {for (final e in campos.entries) e.key: _num(e.value.text) ?? 0};
            final feito = ref.read(requisicoesEstoqueProvider.notifier).atender(r.codigo, quantidades: q, levadoPor: levador.text, recebidoPor: recebedor);
            Navigator.pop(ctx);
            _aviso(context, feito.situacao == SituacaoRequisicao.emCaminho ? '${r.codigo} em caminho.' : '${r.codigo} entregue. Baixa feita.');
          } catch (e) {
            _aviso(context, _erro(e));
          }
        },
        child: Text(r.tipo == TipoRequisicao.retirada ? 'Dar baixa e entregar' : 'Dar baixa e enviar'),
      ),
    ],
  );
}

/// Chegou no destino: quem recebe conta sem ver o enviado (contagem cega) e
/// dá a entrada. Se não bater, aponta o motivo da divergência.
Future<void> abrirRecebimentoRequisicao(BuildContext context, WidgetRef ref, RequisicaoEstoque r) async {
  final cad = ref.read(cadastrosProvider);
  final config = ref.read(configuracaoProvider);
  final cega = config.contagemCega;
  final enviados = {
    for (final e in r.atendidos.entries)
      if (e.value > 0) e.key: e.value,
  };
  final campos = {for (final e in enviados.entries) e.key: TextEditingController(text: cega ? '' : Formato.quantidade(e.value))};
  final obs = TextEditingController();
  String? motivo;
  var conferir = false;
  await mostrarModal<void>(
    context,
    titulo: 'Receber ${r.codigo}',
    subtitulo: cega ? 'Conte o que chegou e digite. O sistema só compara no fim.' : 'Confira o que chegou. Se faltou, digite o que veio.',
    conteudo: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final contados = {for (final e in campos.entries) e.key: _num(e.value.text) ?? 0};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final e in campos.entries) ...[
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cad.item(e.key)?.rotulo ?? e.key, style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          conferir && (contados[e.key] ?? 0) < enviados[e.key]! - 1e-9
                              ? 'Enviado ${Formato.quantidade(enviados[e.key]!)}: faltou ${Formato.quantidade(enviados[e.key]! - (contados[e.key] ?? 0))}'
                              : (cega ? 'Conte e digite' : 'Enviado: ${Formato.quantidade(enviados[e.key]!)}'),
                          style: TextStyle(color: conferir && (contados[e.key] ?? 0) < enviados[e.key]! - 1e-9 ? Cores.perigo : Cores.textoSuave, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: e.value,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => set(() => conferir = false),
                      decoration: InputDecoration(labelText: 'Chegou', suffixText: cad.item(e.key)?.unidade),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Espaco.g),
            ],
            if (conferir) ...[
              const Text(
                'Chegou diferente do enviado. Qual o motivo?',
                style: TextStyle(fontWeight: FontWeight.w700, color: Cores.perigo),
              ),
              const SizedBox(height: Espaco.p),
              Wrap(
                spacing: Espaco.p,
                runSpacing: Espaco.p,
                children: [for (final m in config.motivosDivergencia) ChoiceChip(label: Text(m), selected: motivo == m, onSelected: (_) => set(() => motivo = m))],
              ),
              const SizedBox(height: Espaco.m),
              TextField(
                controller: obs,
                decoration: const InputDecoration(labelText: 'Observação (opcional)'),
              ),
            ],
            // o botão fica aqui para enxergar o "conferir" (o rodapé não reconstrói)
            const SizedBox(height: Espaco.g),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () {
                if (campos.values.any((c) => c.text.trim().isEmpty)) return _aviso(context, 'Conte e digite a quantidade de cada item.');
                final falta = enviados.entries.any((e) => (contados[e.key] ?? 0) < e.value - 1e-9);
                if (falta && !conferir) return set(() => conferir = true);
                try {
                  final feito = ref
                      .read(requisicoesEstoqueProvider.notifier)
                      .receber(r.codigo, recebidos: contados, divergencia: falta ? (motivo: motivo ?? '', observacao: obs.text.trim().isEmpty ? null : obs.text.trim()) : null);
                  Navigator.pop(ctx);
                  _aviso(context, feito.situacao == SituacaoRequisicao.comDivergencia ? 'Entrada feita com a divergência apontada. O gestor foi avisado.' : 'Entrada feita. Tudo conferido.');
                } catch (e) {
                  _aviso(context, _erro(e));
                }
              },
              child: Text(conferir ? 'Dar entrada com divergência' : 'Dar entrada'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> abrirRecusaRequisicao(BuildContext context, WidgetRef ref, RequisicaoEstoque r) async {
  final motivo = TextEditingController();
  await mostrarModal<void>(
    context,
    titulo: 'Recusar ${r.codigo}',
    conteudo: (ctx) => TextField(
      controller: motivo,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Motivo (quem pediu vai ver)'),
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Voltar')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Cores.perigo),
        onPressed: () {
          try {
            ref.read(requisicoesEstoqueProvider.notifier).recusar(r.codigo, motivo: motivo.text);
            Navigator.pop(ctx);
          } catch (e) {
            _aviso(context, _erro(e));
          }
        },
        child: const Text('Recusar'),
      ),
    ],
  );
}

/// Filial pede ao central (ou a outra filial).
Future<void> abrirNovaTransferencia(BuildContext context, WidgetRef ref) async {
  final cad = ref.read(cadastrosProvider);
  final locais = cad.locaisAtivos;
  var origem = cad.local('ALM')?.codigo ?? locais.first.codigo;
  var destino = locais.firstWhere((l) => l.codigo != origem && l.tipo == TipoLocal.unidade, orElse: () => locais.last).codigo;
  var itens = <ItemRequisicao>[];
  final kits = ref.read(kitsProvider);
  String? kit;
  final vezes = TextEditingController(text: '1');
  await mostrarModal<void>(
    context,
    titulo: 'Nova requisição de transferência',
    subtitulo: 'Um almoxarifado pede ao outro; nada sai sem ela',
    conteudo: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CampoRotulado(
            rotulo: 'Quem pede (destino)',
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: destino,
              items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.nome, maxLines: 1, softWrap: false))],
              onChanged: (v) => set(() => destino = v ?? destino),
            ),
          ),
          const SizedBox(height: Espaco.g),
          CampoRotulado(
            rotulo: 'Pede para (origem)',
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: origem,
              items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.nome, maxLines: 1, softWrap: false))],
              onChanged: (v) => set(() => origem = v ?? origem),
            ),
          ),
          if (kits.isNotEmpty) ...[
            const SizedBox(height: Espaco.g),
            CampoRotulado(
              rotulo: 'Usar um kit (opcional)',
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: kit,
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Sem kit: item por item', maxLines: 1, softWrap: false)),
                  for (final k in kits) DropdownMenuItem<String?>(value: k.codigo, child: Text('${k.codigo} · ${k.nome}', maxLines: 1, softWrap: false)),
                ],
                onChanged: (v) => set(() => kit = v),
              ),
            ),
            if (kit != null) ...[
              const SizedBox(height: Espaco.m),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 110,
                    child: CampoRotulado(
                      rotulo: 'Quantos kits',
                      child: TextField(controller: vezes, keyboardType: TextInputType.number, textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: Espaco.m),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () {
                        final k = kits.firstWhere((x) => x.codigo == kit);
                        final n = _num(vezes.text) ?? 0;
                        if (n <= 0) return;
                        set(() => itens = [...itens, for (final l in k.linhas) (item: l.item, quantidade: l.quantidade * n)]);
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Adicionar kit', maxLines: 1, softWrap: false),
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: Espaco.g),
          EditorItens(itens: itens, aoMudar: (v) => set(() => itens = v)),
        ],
      ),
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar', maxLines: 1, softWrap: false)),
      FilledButton(
        onPressed: () {
          try {
            final r = ref.read(requisicoesEstoqueProvider.notifier).pedirTransferencia(origem: origem, destino: destino, itens: itens, kit: kit);
            Navigator.pop(ctx);
            _aviso(context, '${r.codigo} enviada para ${cad.local(origem)?.nome}.');
          } catch (e) {
            _aviso(context, _erro(e));
          }
        },
        child: const Text('Pedir', maxLines: 1, softWrap: false),
      ),
    ],
  );
}
