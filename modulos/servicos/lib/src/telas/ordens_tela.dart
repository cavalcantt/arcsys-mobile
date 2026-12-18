import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/ordem.dart';
import '../widgets/formularios_ordem.dart';

/// Etiqueta de alerta da OS: atraso primeiro, depois a aprovação.
({String texto, Color cor})? alertaDaOrdem(OrdemServico o, DateTime agora) {
  if (o.atrasada(agora)) return (texto: 'Atrasada', cor: Cores.perigo);
  if (o.etapa == EtapaOrdem.aguardandoAprovacao) return (texto: 'Para aprovar', cor: Cores.alerta);
  if (o.responsavel == null && !o.etapa.encerrada) return (texto: 'Sem responsável', cor: Cores.info);
  return null;
}

String explicacaoDoAlerta(String texto) => switch (texto) {
  'Atrasada' => 'Passou do prazo que a prioridade dá para terminar.',
  'Para aprovar' => 'O custo previsto passou de R\$ 1.500: o gestor precisa aprovar antes de seguir.',
  _ => 'Ninguém foi definido para fazer o serviço.',
};

/// Cartão da OS, igual na lista, no painel e no celular.
CartaoItem cartaoDaOrdem(BuildContext context, OrdemServico o, DateTime agora) {
  final alerta = alertaDaOrdem(o, agora);
  return CartaoItem(
    inicio: Icon(o.etapa.icone, color: Theme.of(context).colorScheme.primary),
    titulo: '${o.numero} · ${o.titulo}',
    subtitulo: '${o.filial} · ${o.solicitante}${o.responsavel == null ? '' : ' · ${o.responsavel!.nome}'}',
    alerta: alerta,
    explicacaoAlerta: alerta == null ? null : explicacaoDoAlerta(alerta.texto),
    etiquetas: [
      Etiqueta(o.etapa.rotulo, cor: o.etapa == EtapaOrdem.concluida ? Cores.sucesso : Cores.textoSuave),
      Etiqueta(o.prioridade.rotulo, cor: o.prioridade == Prioridade.urgente ? Cores.perigo : (o.prioridade == Prioridade.alta ? Cores.alerta : Cores.textoSuave)),
    ],
    onTap: () => context.go('/servicos/ordem?n=${o.numero}'),
  );
}

/// Todas as OS, a mais urgente primeiro, com busca e filtro pela etapa.
class OrdensTela extends ConsumerStatefulWidget {
  const OrdensTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Ordens de serviço', texto: 'Todas as OS, a mais urgente primeiro: atrasadas, depois pela prioridade e pelo prazo.'),
    PassoAjuda(alvo: 'abrir', titulo: 'Abrir OS', texto: 'Diga o problema, a categoria e a prioridade. O prazo e o checklist saem sozinhos.'),
    PassoAjuda(alvo: 'lista', titulo: 'Alertas', texto: '"Atrasada": passou do prazo. "Para aprovar": custo acima de R\$ 1.500. "Sem responsável": ninguém foi definido.'),
  ];

  @override
  ConsumerState<OrdensTela> createState() => _OrdensTelaState();
}

class _OrdensTelaState extends ConsumerState<OrdensTela> {
  int _rapido = 0;
  String _busca = '';

  @override
  void initState() {
    super.initState();
    // a placa NFC/QR abre /servicos/ordens?abrir=1&local=...: já abre a OS com o lugar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final parametros = GoRouterState.of(context).uri.queryParameters;
      if (parametros['abrir'] == '1') abrirNovaOrdem(context, ref, local: parametros['local']);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ordens = ref.watch(ordensServicoProvider);
    final agora = ref.watch(hojeProvider);
    final q = _busca.trim().toLowerCase();
    bool doFiltro(OrdemServico o) => switch (_rapido) {
      1 => o.etapa == EtapaOrdem.aguardandoAprovacao,
      2 => o.atrasada(agora),
      3 => o.etapa.encerrada,
      _ => !o.etapa.encerrada,
    };
    final lista = [
      for (final o in ordens)
        if (doFiltro(o) && (q.isEmpty || '${o.numero} ${o.titulo} ${o.filial} ${o.solicitante} ${o.responsavel?.nome ?? ''}'.toLowerCase().contains(q))) o,
    ]..sort((a, b) => RegrasOrdem.compararPorUrgencia(a, b, agora));
    int contar(bool Function(OrdemServico) f) => ordens.where(f).length;

    return TelaPadrao(
      titulo: 'Ordens de serviço',
      subtitulo: 'A mais urgente primeiro',
      passos: OrdensTela.passos,
      filhos: [
        BarraFiltros(
          dica: 'Buscar por número, problema, unidade ou responsável',
          aoBuscar: (v) => setState(() => _busca = v),
          rapidos: [
            FiltroRapido('Em andamento', contagem: contar((o) => !o.etapa.encerrada)),
            FiltroRapido('Para aprovar', contagem: contar((o) => o.etapa == EtapaOrdem.aguardandoAprovacao)),
            FiltroRapido('Atrasadas', contagem: contar((o) => o.atrasada(agora))),
            FiltroRapido('Encerradas', contagem: contar((o) => o.etapa.encerrada)),
          ],
          rapidoAtual: _rapido,
          aoMudarRapido: (v) => setState(() => _rapido = v),
        ),
        AlvoAjuda(
          id: 'abrir',
          child: BarraAcoesLista(
            contagem: Formato.plural(lista.length, 'OS', 'OS'),
            acoes: [FilledButton.icon(onPressed: () => abrirNovaOrdem(context, ref), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Abrir OS'))],
          ),
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<OrdemServico>(
            itens: lista,
            vazio: const EstadoVazio(titulo: 'Nenhuma OS', texto: 'Mude o filtro ou a busca.'),
            cartao: (o) => cartaoDaOrdem(context, o, agora),
          ),
        ),
      ],
    );
  }
}
