import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/frota.dart';
import '../widgets/formularios_frota.dart';

/// Painel da frota: veículos, o que pede atenção e o gasto com combustível.
/// No celular, no padrão do estoque, com o checklist e o abastecimento à mão.
class PainelFrotaTela extends ConsumerWidget {
  const PainelFrotaTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Gestão de frota', texto: 'Os veículos, quem está com cada um, o que vence e quanto se gasta com combustível.'),
    PassoAjuda(alvo: 'numeros', titulo: 'Números', texto: 'Disponíveis, em viagem e em manutenção. Toque para ver os veículos.'),
    PassoAjuda(alvo: 'alertas', titulo: 'Alertas', texto: 'Revisão por km, licenciamento, consumo alto e problemas marcados no checklist do motorista.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (MediaQuery.sizeOf(context).width < Quebra.celular) return const _PainelFrotaCelular();
    final frota = ref.watch(frotaProvider);
    final hoje = ref.watch(hojeProvider);
    final alertas = RegrasFrota.alertas(frota.veiculos, frota.abastecimentos, frota.checklists, hoje);
    int contar(SituacaoVeiculo s) => frota.veiculos.where((v) => v.situacao == s).length;
    final gasto = frota.abastecimentos.fold(0.0, (s, a) => s + a.valorTotal);

    return TelaPadrao(
      titulo: 'Painel da frota',
      subtitulo: 'Gestão de frota: veículos, checklist e abastecimento',
      passos: passos,
      filhos: [
        AlvoAjuda(
          id: 'numeros',
          child: Grade(
            filhos: [
              CartaoIndicador(rotulo: 'Disponíveis', valor: '${contar(SituacaoVeiculo.disponivel)} de ${frota.veiculos.length}', icone: Icons.check_circle_outline, cor: Cores.sucesso, onTap: () => context.go('/frota/veiculos')),
              CartaoIndicador(rotulo: 'Em viagem', valor: Formato.inteiro(contar(SituacaoVeiculo.emViagem)), icone: Icons.route_outlined, onTap: () => context.go('/frota/veiculos')),
              CartaoIndicador(rotulo: 'Em manutenção', valor: Formato.inteiro(contar(SituacaoVeiculo.emManutencao)), icone: Icons.build_outlined, cor: Cores.alerta, onTap: () => context.go('/frota/veiculos')),
              CartaoIndicador(rotulo: 'Combustível', valor: Formato.moedaCurta(gasto), icone: Icons.local_gas_station_outlined, detalhe: Formato.plural(frota.abastecimentos.length, 'abastecimento')),
            ],
          ),
        ),
        AlvoAjuda(
          id: 'alertas',
          child: Secao(
            titulo: 'Precisa de atenção',
            acao: FilledButton.icon(onPressed: () => abrirAbastecimento(context, ref), icon: const Icon(Icons.local_gas_station_outlined, size: 18), label: const Text('Abastecimento')),
            child: ListaCartoes<AlertaFrota>(
              itens: alertas,
              vazio: const EstadoVazio(titulo: 'Tudo em dia', texto: 'Nenhuma revisão, documento ou problema pendente.'),
              cartao: (a) => CartaoItem(
                inicio: Icon(Icons.warning_amber_rounded, color: a.grave ? Cores.perigo : Cores.alerta),
                titulo: a.texto,
                alerta: (texto: a.titulo, cor: a.grave ? Cores.perigo : Cores.alerta),
                onTap: () => context.go('/frota/veiculos'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PainelFrotaCelular extends ConsumerWidget {
  const _PainelFrotaCelular();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoje = ref.watch(hojeProvider);
    final u = ref.watch(usuarioProvider);
    final frota = ref.watch(frotaProvider);
    final cor = Theme.of(context).colorScheme.primary;
    final alertas = RegrasFrota.alertas(frota.veiculos, frota.abastecimentos, frota.checklists, hoje);
    final disponiveis = frota.veiculos.where((v) => v.situacao == SituacaoVeiculo.disponivel).length;
    final emViagem = frota.veiculos.where((v) => v.situacao == SituacaoVeiculo.emViagem).toList();
    final manutencao = frota.veiculos.where((v) => v.situacao == SituacaoVeiculo.emManutencao).length;
    final gasto = frota.abastecimentos.fold(0.0, (s, a) => s + a.valorTotal);
    // o veículo que está com esta pessoa (o motorista vê o dele primeiro)
    final comigo = frota.veiculos.where((v) => v.motoristaAtual != null && v.motoristaAtual == u?.nome).firstOrNull;

    return ListaCelular(
      filhos: [
        SaudacaoCelular(agora: hoje, nome: u?.nome ?? ''),
        DestaqueCelular(
          rotulo: 'Veículos disponíveis',
          valor: disponiveis.toDouble(),
          formatar: (v) => '${Formato.inteiro(v)} de ${frota.veiculos.length}',
          emblema: Icon(Icons.airport_shuttle_rounded, size: 56, color: cor),
          aoTocar: () => context.go('/frota/veiculos'),
          chips: [
            ChipCelular(texto: Formato.plural(emViagem.length, 'em viagem', 'em viagem'), cor: cor),
            if (manutencao > 0) ChipCelular(texto: Formato.plural(manutencao, 'na oficina', 'na oficina'), cor: Cores.alerta),
          ],
        ),
        ParCelular(
          a: MiniCelular(icone: Icons.warning_amber_rounded, cor: alertas.isEmpty ? Cores.sucesso : Cores.alerta, valor: '${alertas.length}', rotulo: 'Alertas', aoTocar: () => context.go('/frota/veiculos')),
          b: MiniCelular(icone: Icons.local_gas_station_outlined, cor: cor, valor: Formato.moedaCurta(gasto), rotulo: 'Combustível', aoTocar: () => context.go('/frota/veiculos')),
        ),
        const SizedBox(height: 16),
        AcaoCelular(icone: Icons.fact_check_outlined, rotulo: comigo == null ? 'Checklist de saída' : 'Checklist de retorno · ${comigo.nome}', aoTocar: () => context.go(comigo == null ? '/frota/checklist' : '/frota/checklist?placa=${comigo.placa}')),
        const SizedBox(height: 10),
        AcaoCelular(icone: Icons.local_gas_station_outlined, rotulo: 'Registrar abastecimento', cheio: false, aoTocar: () => abrirAbastecimento(context, ref, placa: comigo?.placa)),
        CabecaCelular(titulo: 'Precisa de atenção', contagem: alertas.length),
        if (alertas.isEmpty)
          const CartaoCelular(
            child: Row(
              children: [
                BolhaCelular(icone: Icons.check_rounded, cor: Cores.sucesso),
                SizedBox(width: 14),
                Expanded(child: Text('Revisões, documentos e checklists em dia.')),
              ],
            ),
          )
        else
          DeslizaCelular(filhos: [for (final a in alertas.take(8)) AlertaCelular(etiqueta: a.titulo, cor: a.grave ? Cores.perigo : Cores.alerta, titulo: a.placa, texto: a.texto, aoTocar: () => context.go('/frota/veiculos'))]),
        CabecaCelular(titulo: 'Últimos abastecimentos', aoVer: () => context.go('/frota/veiculos')),
        ListaLinhasCelular(
          vazio: 'Nenhum abastecimento ainda.',
          linhas: [
            for (final a in frota.abastecimentos.take(5))
              LinhaCelular(icone: Icons.local_gas_station_outlined, cor: cor, titulo: '${a.placa} · ${Formato.moeda(a.valorTotal)}', detalhe: '${Formato.quantidade(a.litros)} L · ${a.posto} · ${Formato.dataHora(a.quando)}'),
          ],
        ),
      ],
    );
  }
}
