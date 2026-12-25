import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import 'apoio.dart';
import 'ficha_item.dart';
import 'formularios.dart';

/// O que fazer depois de fechar o cartão do lote.
enum _Saida { ficha, saida, descartar }

/// Detalhe de um lote: o que é, onde está, quanto tem e quando vence — com
/// a ação certa para a situação dele. Abre no cartão de ação (embaixo no
/// celular, no meio no computador), porque é decisão rápida.
Future<void> abrirFichaLote(BuildContext context, WidgetRef ref, Saldo saldo) async {
  final cad = ref.read(cadastrosProvider);
  final motor = ref.read(motorProvider);
  final hoje = ref.read(hojeProvider);
  final item = cad.item(saldo.item);
  final dias = saldo.diasParaVencer(hoje) ?? 0;
  final vencido = dias < 0;
  final cor = vencido
      ? Cores.perigo
      : dias <= 30
      ? Cores.alerta
      : Cores.sucesso;
  final valor = saldo.quantidade * motor.custoMedio(saldo.item);
  final u = ref.read(usuarioProvider);
  final perms = ref.read(permissoesSistemaProvider);
  final veValores = podeFazer(u, PermissaoSistema.verValores, perms);
  final podeAjustar = podeFazer(u, PermissaoSistema.ajustarEstoque, perms);

  final escolha = await mostrarCartaoAcao<_Saida>(
    context,
    construir: (ctx) => ConteudoCartaoAcao(
      ilustracao: Caixa3D(forma: FormaCaixa3D.pilha, tamanho: 72, cor: cor),
      titulo: item?.rotulo ?? saldo.item,
      texto: vencido ? 'Venceu há ${-dias} dias. Não sai mais: registre o descarte.' : 'Vence ${dias == 0 ? 'hoje' : 'em $dias dias'}. É o primeiro a sair.',
      miolo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Linha('Lote', saldo.lote ?? 'sem lote'),
          _Linha('Validade', saldo.validade == null ? 'sem validade' : Formato.data(saldo.validade!)),
          _Linha('Onde está', nomeLocal(cad, saldo.local)),
          _Linha('Quantidade', '${Formato.quantidade(saldo.quantidade)} ${item?.unidade ?? ''}'),
          if (veValores) _Linha('Valor pelo custo médio', Formato.moeda(valor)),
          if (saldo.entrouEm != null) _Linha('Entrou em', Formato.data(saldo.entrouEm!)),
          if (item == null) ...[
            const SizedBox(height: Espaco.p),
            const Aviso(
              titulo: 'Item fora do cadastro',
              texto: 'Este lote tem saldo mas o item não está mais no cadastro. Dá para descartar; para o resto, cadastre o item de novo.',
              icone: Icons.help_outline_rounded,
            ),
          ],
        ],
      ),
      principal: vencido ? (podeAjustar ? 'Descartar' : 'Fechar') : 'Dar saída',
      aoPrincipal: () => Navigator.pop(ctx, vencido ? (podeAjustar ? _Saida.descartar : null) : _Saida.saida),
      secundario: item == null ? null : 'Ver o item',
      aoSecundario: item == null ? null : () => Navigator.pop(ctx, _Saida.ficha),
    ),
  );

  if (escolha == null || !context.mounted) return;
  switch (escolha) {
    case _Saida.ficha:
      await abrirFichaItem(context, ref, saldo.item);
    case _Saida.saida:
      await abrirSaida(context, ref, item: saldo.item);
    case _Saida.descartar:
      _descartar(context, ref, saldo);
  }
}

void _descartar(BuildContext context, WidgetRef ref, Saldo saldo) {
  final lote = saldo.lote;
  if (lote == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Este saldo não tem lote. Use um ajuste para tirar do estoque.')));
    return;
  }
  try {
    ref.read(acoesEstoqueProvider).descartar(item: saldo.item, local: saldo.local, lote: lote, motivo: 'Vencido na prateleira');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lote $lote descartado e registrado.')));
  } catch (e) {
    final msg = e is ArgumentError ? '${e.message}' : e is StateError ? e.message : '$e';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Linha "rótulo · valor" do detalhe.
class _Linha extends StatelessWidget {
  const _Linha(this.rotulo, this.valor);
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Espaco.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(rotulo, style: t.bodySmall)),
          Expanded(
            flex: 3,
            child: Text(
              valor,
              textAlign: TextAlign.right,
              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
