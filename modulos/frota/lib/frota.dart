/// Módulo Gestão de frota: veículos por tipo de carroceria, checklist de
/// saída e de retorno feito pelo motorista no celular, abastecimento com o
/// consumo real e alertas de revisão, licenciamento e problemas do checklist.
library;

import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

import 'src/telas/checklist_tela.dart';
import 'src/telas/painel_frota_tela.dart';
import 'src/telas/veiculos_tela.dart';

export 'src/dados/providers.dart' show frotaProvider, FrotaNotifier, EstadoFrota;
export 'src/dominio/frota.dart';

const _gestao = {Cargo.diretoria, Cargo.gerente, Cargo.administrador};
const _todos = {..._gestao, Cargo.motorista, Cargo.operacional, Cargo.tecnicoManutencao};

/// A placa colada no veículo abre o checklist dele.
final acoesPlacaFrota = [
  AcaoPlaca(
    id: 'frota.checklist',
    rotulo: 'Checklist do veículo',
    descricao: 'Abre o checklist de saída ou de retorno do veículo da placa',
    icone: Icons.fact_check_outlined,
    prefixo: 'VEI',
    rota: (local, endereco, placa) => Uri(path: '/frota/checklist', queryParameters: {'placa': endereco ?? local}).toString(),
  ),
];

final moduloFrota = DefinicaoModulo(
  id: ModuloId.frota,
  acoesPlaca: acoesPlacaFrota,
  inicio: TelaModulo(caminho: '/frota', titulo: 'Painel da frota', icone: Icons.space_dashboard_outlined, cargos: _todos, construir: (_) => const PainelFrotaTela()),
  grupos: [
    GrupoTelas('Frota', [
      TelaModulo(caminho: '/frota/veiculos', titulo: 'Veículos', descricao: 'Situação, km e o que vence', icone: Icons.airport_shuttle_outlined, cargos: _todos, construir: (_) => const VeiculosTela()),
      TelaModulo(caminho: '/frota/checklist', titulo: 'Checklist do veículo', descricao: 'Saída e retorno', icone: Icons.fact_check_outlined, cargos: _todos, construir: (_) => const ChecklistTela()),
    ]),
  ],
);
