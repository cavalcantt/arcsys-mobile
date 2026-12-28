import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/enderecos.dart';
import '../dominio/filtro_da_placa.dart';
import '../dominio/lote_lido.dart';
import '../dominio/motor.dart';
import 'apoio.dart';
import 'aviso_do_lote_lido.dart';
import 'formularios.dart';
import 'pegue_lotes.dart';

/// O que a pessoa confirmou no pop-up da placa.
typedef OperacaoRapida = ({bool entrada, String item, double quantidade, String? setor});

/// Resposta do pop-up: confirmou, ou quer o formulário completo.
sealed class RespostaPlaca {
  const RespostaPlaca();
}

class Confirmou extends RespostaPlaca {
  const Confirmou(this.operacao);
  final OperacaoRapida operacao;
}

class MaisOpcoes extends RespostaPlaca {
  const MaisOpcoes({required this.entrada, this.item});
  final bool entrada;
  final String? item;
}

/// Pop-up que abre ao relar o celular na placa (NFC) ou ler o QR: entrada ou
/// saída, o item da prateleira já escolhido e a quantidade em casinhas.
/// [confirmar] lança no estoque e devolve o erro (ou nulo se deu certo); o
/// erro aparece no próprio pop-up, sem fechar.
Future<RespostaPlaca?> abrirOperacaoRapida(
  BuildContext context,
  WidgetRef ref, {
  required bool entrada,
  required String local,
  required String? endereco,
  required String? item,
  required String? Function(OperacaoRapida op) confirmar,
  FiltroDaPlaca? filtro,
  String? lote,
  String? setorInicial,
}) {
  final cad = ref.read(cadastrosProvider);
  final daPrateleira = ref.read(enderecosProvider).itemEm(local, endereco);
  var ehEntrada = entrada;
  var codigo = item ?? daPrateleira;
  var qtd = 1.0;
  // quem recebe o material: era escolhido pela máquina, e é justamente o
  // número do relatório de consumo por setor
  String? setor = (setorInicial != null && cad.setoresAtivos.any((s) => s.codigo == setorInicial)) ? setorInicial : cad.setoresAtivos.firstOrNull?.codigo;
  String? erro;
  final onde = [nomeLocal(cad, local), if (endereco != null) 'prateleira $endereco'].join(' · ');

  return mostrarCartaoAcao<RespostaPlaca>(
    context,
    construir: (ctx) => StatefulBuilder(
      builder: (ctx, atualizar) {
        final t = Theme.of(ctx).textTheme;
        final motor = ref.read(motorProvider);
        final i = codigo == null ? null : cad.item(codigo!);
        final aqui = i == null ? 0.0 : (ehEntrada ? motor.saldoItem(i.codigo, local: local) : motor.disponivel(i.codigo, local, hoje: ref.read(hojeProvider)));
        final fracionada = i != null && (cad.unidade(i.unidade)?.fracionada ?? false);
        final limiteSugestoes = filtro == null ? 4 : 8;
        final sugestoesSet = <String>{
          for (final s in motor.saldos)
            if (s.local == local && (filtro == null || (cad.item(s.item) != null && filtro.aceita(cad.item(s.item)!)))) s.item,
        };
        if (sugestoesSet.length < limiteSugestoes) {
          final locObj = cad.local(local);
          for (final it in cad.itens) {
            if (sugestoesSet.length >= limiteSugestoes) break;
            if (!it.ativo) continue;
            if (locObj != null && !locObj.guarda(it.categoria)) continue;
            if (filtro != null && !filtro.aceita(it)) continue;
            sugestoesSet.add(it.codigo);
          }
        }
        final sugestoes = sugestoesSet.take(limiteSugestoes).toList();
        final verbo = ehEntrada ? 'entrada' : 'saída';
        return ConteudoCartaoAcao(
          ilustracao: Caixa3D(forma: ehEntrada ? FormaCaixa3D.pilha : FormaCaixa3D.caixa, tamanho: 84),
          titulo: ehEntrada ? 'Confirmar entrada' : 'Confirmar saída',
          texto: i == null
              ? '$onde${filtro?.nome == null ? '' : ' · ${filtro!.nome}'}. Escolha o item.'
              : '${i.descricao} · $onde. Aqui tem ${Formato.quantidade(aqui)} ${i.unidade}.',
          corPrincipal: ehEntrada ? Cores.sucesso : null,
          miolo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SeletorCapsulaFluida<bool>(
                valorSelecionado: ehEntrada,
                itens: const [
                  ItemCapsula(valor: true, rotulo: 'Entrada', icone: Icons.south_west_rounded),
                  ItemCapsula(valor: false, rotulo: 'Saída', icone: Icons.north_east_rounded),
                ],
                aoMudar: (v) => atualizar(() {
                  ehEntrada = v;
                  erro = null;
                }),
              ),
              const SizedBox(height: Espaco.g),
              if (i == null)
                Wrap(
                  spacing: Espaco.p,
                  runSpacing: Espaco.p,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final c in sugestoes) ActionChip(label: Text(cad.item(c)?.descricao ?? c), onPressed: () => atualizar(() => codigo = c)),
                    ActionChip(
                      avatar: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('Outro item'),
                      onPressed: () => Navigator.pop(ctx, MaisOpcoes(entrada: ehEntrada)),
                    ),
                  ],
                )
              else ...[
                QuantidadeEmCaixas(
                  valor: qtd,
                  unidade: i.unidade,
                  passo: fracionada ? .5 : 1,
                  maximo: ehEntrada ? null : aqui,
                  aoMudar: (v) => atualizar(() {
                    qtd = v;
                    erro = null;
                  }),
                ),
                if (!ehEntrada && lote != null && i.codigo == item) AvisoDoLoteLido(item: i.codigo, local: local, lote: lote),
                if (!ehEntrada) PegueLotes(item: i.codigo, local: local, quantidade: qtd, compacto: true),
                const SizedBox(height: Espaco.m),
                Text.rich(
                  TextSpan(
                    text: 'Item errado? ',
                    style: t.bodySmall,
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: InkWell(
                          onTap: () => atualizar(() => codigo = null),
                          child: Text(
                            'Trocar item',
                            style: t.bodySmall?.copyWith(color: Theme.of(ctx).colorScheme.primary, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              if (!ehEntrada && i != null && cad.setoresAtivos.length > 1) ...[
                const SizedBox(height: Espaco.m),
                Text('Para qual setor', style: t.bodySmall),
                const SizedBox(height: Espaco.xs),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    children: [
                      for (final (n, st) in cad.setoresAtivos.indexed) ...[
                        if (n > 0) const SizedBox(width: Espaco.p),
                        ChoiceChip(label: Text(st.nome), selected: setor == st.codigo, onSelected: (_) => atualizar(() => setor = st.codigo)),
                      ],
                    ],
                  ),
                ),
              ],
              if (erro != null) ...[
                const SizedBox(height: Espaco.m),
                Text(
                  erro!,
                  textAlign: TextAlign.center,
                  style: t.bodySmall?.copyWith(color: Cores.perigo, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          principal: i == null ? 'Escolha o item' : 'Confirmar $verbo de ${Formato.quantidade(qtd)} ${i.unidade}',
          aoPrincipal: i == null || qtd <= 0 || (!ehEntrada && qtd > aqui)
              ? null
              : () {
                  final op = (entrada: ehEntrada, item: i.codigo, quantidade: qtd, setor: setor);
                  final e = confirmar(op);
                  if (e == null) {
                    Navigator.pop(ctx, Confirmou(op));
                  } else {
                    atualizar(() => erro = e);
                  }
                },
          secundario: 'Mais opções',
          aoSecundario: () => Navigator.pop(ctx, MaisOpcoes(entrada: ehEntrada, item: codigo)),
        );
      },
    ),
  );
}

/// Leu o código de um item no celular: abre o mesmo pop-up da placa, já no
/// local padrão (e na prateleira do item, se ele tiver), lança e mostra o
/// "deu certo".
Future<void> lancarItemRapido(BuildContext context, WidgetRef ref, String item, {bool entrada = false, String? lote}) async {
  final cad = ref.read(cadastrosProvider);
  final config = ref.read(configuracaoProvider);
  // a posição do local padrão primeiro: o mesmo item pode estar endereçado
  // em mais de um local, e quem lança do celular está no padrão
  final onde = ref.read(enderecosProvider).melhorPara(item, config.localPadrao);
  // leu a etiqueta de um lote: vale o local onde aquele lote está
  final doLote = lote == null ? null : localDoLote(ref.read(motorProvider), item, lote, onde?.local ?? config.localPadrao);
  final local = doLote ?? onde?.local ?? config.localPadrao;
  final endereco = onde?.local == local ? onde?.endereco : null;
  final r = await abrirOperacaoRapida(
    context,
    ref,
    entrada: entrada,
    local: local,
    endereco: endereco,
    item: item,
    lote: lote,
    confirmar: (op) {
      final a = ref.read(acoesEstoqueProvider);
      try {
        if (op.entrada) {
          a.entrada(item: op.item, local: local, quantidade: op.quantidade, custoUnitario: ref.read(motorProvider).custoMedio(op.item), documento: 'Leitura no celular');
        } else {
          a.saida(item: op.item, local: local, quantidade: op.quantidade, setor: op.setor, motivo: config.motivosSaida.first);
        }
        return null;
      } on SaldoInsuficiente catch (e) {
        return 'Aqui só tem ${Formato.quantidade(e.disponivel)} que pode sair (lotes vencidos não saem).';
      } on ArgumentError catch (e) {
        return '${e.message}';
      }
    },
  );
  if (!context.mounted) return;
  switch (r) {
    case Confirmou(:final operacao):
      final i = cad.item(operacao.item);
      final um = operacao.quantidade == 1;
      await mostrarSucessoCaixa(
        context,
        forma: operacao.entrada ? FormaCaixa3D.pilha : FormaCaixa3D.caixa,
        titulo: operacao.entrada ? 'Entrada registrada!' : 'Saída registrada!',
        texto:
            '${Formato.quantidade(operacao.quantidade)} ${i?.unidade ?? ''} de ${i?.descricao.toLowerCase() ?? operacao.item} '
            '${operacao.entrada ? (um ? 'entrou' : 'entraram') : (um ? 'saiu' : 'saíram')} · ${nomeLocal(cad, local)}. O saldo e o mapa já foram atualizados.',
      );
    case MaisOpcoes(:final entrada):
      if (entrada) {
        abrirEntrada(context, ref, item: item);
      } else {
        abrirSaida(context, ref, item: item);
      }
    case null:
      break;
  }
}
