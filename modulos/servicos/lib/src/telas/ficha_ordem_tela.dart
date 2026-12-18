import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/ordem.dart';
import '../widgets/formularios_ordem.dart';

/// Ficha da OS (/servicos/ordem?n=OS-000125): o que é, quem faz, o checklist,
/// o próximo passo e o histórico. No celular é a tela do técnico.
class FichaOrdemTela extends ConsumerWidget {
  const FichaOrdemTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Ficha da OS', texto: 'Tudo sobre a ordem de serviço: o problema, onde, quem faz, o prazo e o custo.'),
    PassoAjuda(alvo: 'proximo', titulo: 'Próximo passo', texto: 'O botão principal leva a OS para a etapa seguinte. Se faltar algo (responsável, aprovação, checklist), ele explica o quê.'),
    PassoAjuda(alvo: 'checklist', titulo: 'Checklist', texto: 'Marque cada item ao fazer. A OS só conclui com todos marcados.'),
    PassoAjuda(alvo: 'historico', titulo: 'Histórico', texto: 'Cada passo com quem fez e quando. Nada se apaga.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final numero = GoRouterState.of(context).uri.queryParameters['n'] ?? '';
    final o = ref.watch(ordensServicoProvider).where((x) => x.numero == numero).firstOrNull;
    final agora = ref.watch(hojeProvider);
    final podeAprovar = ref.watch(usuarioProvider)?.cargo.podeAprovarServico ?? false;

    if (o == null) {
      return TelaPadrao(
        titulo: 'OS não encontrada',
        passos: passos,
        filhos: [
          EstadoVazio(titulo: numero.isEmpty ? 'Número inválido' : '$numero não existe', texto: 'Procure a OS na lista.'),
          Center(child: OutlinedButton(onPressed: () => context.go('/servicos/ordens'), child: const Text('Ver todas as OS'))),
        ],
      );
    }

    final proxima = proximaEtapa(o);
    Widget linha(String rotulo, String valor) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Espaco.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(rotulo, style: const TextStyle(color: Cores.textoSuave))),
          Expanded(child: Text(valor, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );

    return TelaPadrao(
      titulo: '${o.numero} · ${o.titulo}',
      subtitulo: '${o.etapa.rotulo} · ${o.prioridade.rotulo}',
      passos: passos,
      filhos: [
        if (o.atrasada(agora)) DicaSistema(texto: 'Passou do prazo (${Formato.dataHora(o.prazo)}). Avise quem pediu e priorize esta OS.'),
        AlvoAjuda(
          id: 'proximo',
          child: Secao(
            titulo: 'Próximo passo',
            subtitulo: o.etapa.explicacao,
            child: Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                if (o.etapa == EtapaOrdem.aguardandoAprovacao && podeAprovar)
                  FilledButton.icon(
                    onPressed: () {
                      try {
                        ref.read(ordensServicoProvider.notifier).aprovar(o.numero);
                        avisoServicos(context, '${o.numero} aprovada.');
                      } catch (e) {
                        avisoServicos(context, erroServicos(e));
                      }
                    },
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: const Text('Aprovar'),
                  ),
                if (proxima != null) FilledButton.icon(onPressed: () => moverOrdem(context, ref, o, proxima), icon: Icon(proxima.icone, size: 18), label: Text(proxima == EtapaOrdem.concluida ? 'Concluir' : proxima.rotulo)),
                if (!o.etapa.encerrada) OutlinedButton.icon(onPressed: () => definirResponsavel(context, ref, o), icon: const Icon(Icons.person_outline, size: 18), label: Text(o.responsavel == null ? 'Definir quem faz' : 'Trocar quem faz')),
                if (o.etapa == EtapaOrdem.emExecucao) OutlinedButton.icon(onPressed: () => moverOrdem(context, ref, o, EtapaOrdem.aguardandoMaterial), icon: const Icon(Icons.inventory_outlined, size: 18), label: const Text('Esperando material')),
              ],
            ),
          ),
        ),
        Secao(
          titulo: 'A ordem de serviço',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (o.descricao.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: Espaco.p), child: Text(o.descricao)),
              linha('Unidade', o.filial),
              if (o.vinculo != null) linha(switch (o.vinculo!.tipo) { TipoVinculo.bem => 'Bem', TipoVinculo.veiculo => 'Veículo', TipoVinculo.local => 'Onde' }, '${o.vinculo!.descricao}${o.vinculo!.tipo == TipoVinculo.local ? '' : ' (${o.vinculo!.codigo})'}'),
              linha('Pediu', '${o.solicitante}${o.setor.isEmpty ? '' : ' · ${o.setor}'}'),
              linha('Quem faz', o.responsavel?.nome ?? 'Ainda não definido'),
              linha('Prazo', Formato.dataHora(o.prazo)),
              if (o.custoPrevisto > 0) linha('Custo previsto', Formato.moeda(o.custoPrevisto)),
            ],
          ),
        ),
        AlvoAjuda(
          id: 'checklist',
          child: Secao(
            titulo: 'Checklist',
            subtitulo: '${o.itensFeitos} de ${o.checklist.length} feitos',
            child: Column(
              children: [
                for (final (i, item) in o.checklist.indexed)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: item.feito,
                    title: Text(item.texto),
                    onChanged: o.etapa.encerrada
                        ? null
                        : (_) {
                            try {
                              ref.read(ordensServicoProvider.notifier).alternarItem(o.numero, i);
                            } catch (e) {
                              avisoServicos(context, erroServicos(e));
                            }
                          },
                  ),
              ],
            ),
          ),
        ),
        AlvoAjuda(
          id: 'historico',
          child: Secao(
            titulo: 'Histórico',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in o.historico.reversed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Espaco.xs),
                    child: Text('${Formato.dataHora(r.quando)} · ${r.quem}: ${r.texto}'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Quem pode aprovar OS acima do limite (o mesmo "aprovar" do portal).
extension AprovacaoDoCargo on Cargo {
  bool get podeAprovarServico => {Cargo.diretoria, Cargo.gerente, Cargo.administrador}.contains(this);
}
