import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/ordem.dart';
import '../widgets/formularios_ordem.dart';
import 'ordens_tela.dart';

/// Painel de Manutenção e serviços: o que está aberto, atrasado e esperando
/// aprovação. No celular, a versão no padrão do estoque.
class PainelServicosTela extends ConsumerWidget {
  const PainelServicosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Manutenção e serviços', texto: 'O resumo das ordens de serviço: quantas estão em andamento, atrasadas e esperando a aprovação.'),
    PassoAjuda(alvo: 'numeros', titulo: 'Números', texto: 'Toque num número para ver a lista filtrada.'),
    PassoAjuda(alvo: 'urgentes', titulo: 'Mais urgentes', texto: 'As OS que mais precisam de atenção, atrasadas primeiro.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (MediaQuery.sizeOf(context).width < Quebra.celular) return const _PainelServicosCelular();
    final ordens = ref.watch(ordensServicoProvider);
    final agora = ref.watch(hojeProvider);
    final andamento = ordens.where((o) => !o.etapa.encerrada).toList()..sort((a, b) => RegrasOrdem.compararPorUrgencia(a, b, agora));
    final atrasadas = andamento.where((o) => o.atrasada(agora)).length;
    final aprovar = andamento.where((o) => o.etapa == EtapaOrdem.aguardandoAprovacao).length;
    final concluidas = ordens.where((o) => o.etapa == EtapaOrdem.concluida).length;

    return TelaPadrao(
      titulo: 'Painel de serviços',
      subtitulo: 'Manutenção e serviços: as ordens de serviço da empresa',
      passos: passos,
      filhos: [
        if (aprovar > 0) DicaSistema(texto: '${Formato.plural(aprovar, 'OS espera', 'OS esperam')} a aprovação do gestor.', acao: 'Ver', aoAgir: () => context.go('/servicos/ordens')),
        AlvoAjuda(
          id: 'numeros',
          child: Grade(
            filhos: [
              CartaoIndicador(rotulo: 'Em andamento', valor: Formato.inteiro(andamento.length), icone: Icons.construction_outlined, onTap: () => context.go('/servicos/ordens')),
              CartaoIndicador(rotulo: 'Atrasadas', valor: Formato.inteiro(atrasadas), icone: Icons.alarm_outlined, cor: atrasadas == 0 ? Cores.sucesso : Cores.perigo, onTap: () => context.go('/servicos/ordens')),
              CartaoIndicador(rotulo: 'Para aprovar', valor: Formato.inteiro(aprovar), icone: Icons.approval_outlined, cor: aprovar == 0 ? Cores.sucesso : Cores.alerta, onTap: () => context.go('/servicos/ordens')),
              CartaoIndicador(rotulo: 'Concluídas', valor: Formato.inteiro(concluidas), icone: Icons.task_alt_rounded, cor: Cores.sucesso),
            ],
          ),
        ),
        AlvoAjuda(
          id: 'urgentes',
          child: Secao(
            titulo: 'Mais urgentes',
            acao: FilledButton.icon(onPressed: () => abrirNovaOrdem(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Abrir OS')),
            child: ListaCartoes<OrdemServico>(itens: andamento.take(6).toList(), vazio: const EstadoVazio(titulo: 'Nada em andamento', texto: 'Nenhuma OS aberta agora.'), cartao: (o) => cartaoDaOrdem(context, o, agora)),
          ),
        ),
      ],
    );
  }
}

/// Início do módulo no celular, no mesmo padrão do estoque: saudação, o
/// número principal, os pares de mini-indicadores, a ação principal, o que
/// precisa de atenção e as minhas OS.
class _PainelServicosCelular extends ConsumerWidget {
  const _PainelServicosCelular();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agora = ref.watch(hojeProvider);
    final u = ref.watch(usuarioProvider);
    final ordens = ref.watch(ordensServicoProvider);
    final cor = Theme.of(context).colorScheme.primary;
    final andamento = ordens.where((o) => !o.etapa.encerrada).toList()..sort((a, b) => RegrasOrdem.compararPorUrgencia(a, b, agora));
    final atrasadas = andamento.where((o) => o.atrasada(agora)).toList();
    final aprovar = andamento.where((o) => o.etapa == EtapaOrdem.aguardandoAprovacao).toList();
    final emExecucao = andamento.where((o) => o.etapa == EtapaOrdem.emExecucao).length;
    final semResponsavel = andamento.where((o) => o.responsavel == null).length;
    // as minhas: o técnico vê o que está com ele; o gestor vê as mais urgentes
    final minhas = [
      for (final o in andamento)
        if (o.responsavel?.nome == u?.nome) o,
    ];
    final lista = minhas.isNotEmpty ? minhas : andamento;
    final atencao = <Widget>[
      for (final o in atrasadas)
        AlertaCelular(etiqueta: 'Atrasada', cor: Cores.perigo, titulo: o.titulo, texto: '${o.numero} · ${o.filial}', aoTocar: () => context.go('/servicos/ordem?n=${o.numero}')),
      for (final o in aprovar)
        AlertaCelular(etiqueta: 'Para aprovar', cor: Cores.alerta, titulo: o.titulo, texto: '${o.numero} · ${Formato.moeda(o.custoPrevisto)}', aoTocar: () => context.go('/servicos/ordem?n=${o.numero}')),
    ];

    return ListaCelular(
      filhos: [
        SaudacaoCelular(agora: agora, nome: u?.nome ?? ''),
        DestaqueCelular(
          rotulo: 'OS em andamento',
          valor: andamento.length.toDouble(),
          formatar: (v) => Formato.inteiro(v),
          emblema: Icon(Icons.construction_rounded, size: 56, color: cor),
          aoTocar: () => context.go('/servicos/ordens'),
          chips: [
            ChipCelular(texto: Formato.plural(emExecucao, 'em execução', 'em execução'), cor: cor),
            if (atrasadas.isNotEmpty) ChipCelular(texto: Formato.plural(atrasadas.length, 'atrasada', 'atrasadas'), cor: Cores.perigo),
          ],
        ),
        ParCelular(
          a: MiniCelular(icone: Icons.alarm_outlined, cor: atrasadas.isEmpty ? Cores.sucesso : Cores.perigo, valor: '${atrasadas.length}', rotulo: 'Atrasadas', aoTocar: () => context.go('/servicos/ordens')),
          b: MiniCelular(icone: Icons.approval_outlined, cor: aprovar.isEmpty ? Cores.sucesso : Cores.alerta, valor: '${aprovar.length}', rotulo: 'Para aprovar', aoTocar: () => context.go('/servicos/ordens')),
        ),
        ParCelular(
          a: MiniCelular(icone: Icons.person_off_outlined, cor: semResponsavel == 0 ? Cores.sucesso : Cores.info, valor: '$semResponsavel', rotulo: 'Sem responsável', aoTocar: () => context.go('/servicos/ordens')),
          b: MiniCelular(icone: Icons.assignment_ind_outlined, cor: cor, valor: '${minhas.length}', rotulo: 'Comigo', aoTocar: () => context.go('/servicos/ordens')),
        ),
        const SizedBox(height: 16),
        AcaoCelular(icone: Icons.add_rounded, rotulo: 'Abrir ordem de serviço', aoTocar: () => abrirNovaOrdem(context, ref)),
        CabecaCelular(titulo: 'Precisa de atenção', contagem: atencao.length),
        if (atencao.isEmpty)
          const CartaoCelular(
            child: Row(
              children: [
                BolhaCelular(icone: Icons.check_rounded, cor: Cores.sucesso),
                SizedBox(width: 14),
                Expanded(child: Text('Tudo no prazo e nada esperando aprovação.')),
              ],
            ),
          )
        else
          DeslizaCelular(filhos: atencao.take(8).toList()),
        CabecaCelular(titulo: minhas.isNotEmpty ? 'As minhas OS' : 'Mais urgentes', aoVer: () => context.go('/servicos/ordens')),
        ListaLinhasCelular(
          vazio: 'Nenhuma OS em andamento.',
          linhas: [
            for (final o in lista.take(6))
              LinhaCelular(
                icone: o.etapa.icone,
                cor: o.atrasada(agora) ? Cores.perigo : cor,
                titulo: o.titulo,
                detalhe: '${o.numero} · ${o.etapa.rotulo} · prazo ${Formato.dataHora(o.prazo)}',
                aoTocar: () => context.go('/servicos/ordem?n=${o.numero}'),
              ),
          ],
        ),
      ],
    );
  }
}
