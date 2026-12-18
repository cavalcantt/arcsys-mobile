import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/frota.dart';
import '../widgets/formularios_frota.dart';

/// Os veículos da empresa: situação, quem está com ele, km e o que vence.
class VeiculosTela extends ConsumerStatefulWidget {
  const VeiculosTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Veículos', texto: 'Todos os veículos, com a situação, a quilometragem e quem está com cada um.'),
    PassoAjuda(alvo: 'lista', titulo: 'Alertas', texto: '"Revisão": faltam menos de 1.500 km ou passou. "Licenciamento": vence em 30 dias. "Consumo alto": rende menos de 80% do esperado.'),
  ];

  @override
  ConsumerState<VeiculosTela> createState() => _VeiculosTelaState();
}

class _VeiculosTelaState extends ConsumerState<VeiculosTela> {
  int _rapido = 0;
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final frota = ref.watch(frotaProvider);
    final hoje = ref.watch(hojeProvider);
    final alertas = RegrasFrota.alertas(frota.veiculos, frota.abastecimentos, frota.checklists, hoje);
    final q = _busca.trim().toLowerCase();
    final lista = [
      for (final v in frota.veiculos)
        if ((_rapido == 0 || v.situacao == SituacaoVeiculo.values[_rapido - 1]) && (q.isEmpty || '${v.placa} ${v.nome} ${v.filial} ${v.motoristaAtual ?? ''}'.toLowerCase().contains(q))) v,
    ];

    return TelaPadrao(
      titulo: 'Veículos',
      subtitulo: 'Frota da empresa',
      passos: VeiculosTela.passos,
      filhos: [
        BarraFiltros(
          dica: 'Buscar por placa, modelo ou motorista',
          aoBuscar: (v) => setState(() => _busca = v),
          rapidos: [
            FiltroRapido('Todos', contagem: frota.veiculos.length),
            for (final s in SituacaoVeiculo.values) FiltroRapido(s.rotulo, contagem: frota.veiculos.where((v) => v.situacao == s).length),
          ],
          rapidoAtual: _rapido,
          aoMudarRapido: (v) => setState(() => _rapido = v),
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<Veiculo>(
            itens: lista,
            vazio: const EstadoVazio(titulo: 'Nenhum veículo', texto: 'Mude o filtro ou a busca.'),
            cartao: (v) {
              final doVeiculo = alertas.where((a) => a.placa == v.placa).firstOrNull;
              final consumo = RegrasFrota.consumoMedio(frota.abastecimentos.where((a) => a.placa == v.placa).toList());
              return CartaoItem(
                inicio: Icon(iconeDoTipo(v.tipo), color: Theme.of(context).colorScheme.primary),
                titulo: '${v.nome} · ${v.placa}',
                subtitulo: '${v.tipo.rotulo} · ${v.filial} · ${Formato.inteiro(v.kmAtual)} km${v.motoristaAtual == null ? '' : ' · com ${v.motoristaAtual}'}',
                alerta: doVeiculo == null ? null : (texto: doVeiculo.titulo, cor: doVeiculo.grave ? Cores.perigo : Cores.alerta),
                explicacaoAlerta: doVeiculo?.texto,
                etiquetas: [
                  Etiqueta(v.situacao.rotulo, cor: v.situacao == SituacaoVeiculo.disponivel ? Cores.sucesso : Cores.textoSuave),
                  if (consumo != null) Etiqueta('${Formato.decimal(consumo)} km/l', cor: Cores.textoSuave),
                ],
                onTap: v.situacao == SituacaoVeiculo.emManutencao ? null : () => context.go('/frota/checklist?placa=${v.placa}'),
              );
            },
          ),
        ),
      ],
    );
  }
}
