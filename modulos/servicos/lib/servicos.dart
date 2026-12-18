/// Módulo Manutenção e serviços: ordens de serviço de qualquer área (predial,
/// elétrica, refrigeração, automotiva, equipamentos), com prioridade e prazo,
/// aprovação do gestor acima do limite, checklist e histórico. No celular, o
/// técnico vê as OS dele; quem passa pela placa NFC/QR abre a OS do lugar.
library;

import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

import 'src/telas/ficha_ordem_tela.dart';
import 'src/telas/ordens_tela.dart';
import 'src/telas/painel_servicos_tela.dart';

export 'src/dados/providers.dart' show ordensServicoProvider, OrdensNotifier, categoriasServicoProvider;
export 'src/dominio/ordem.dart';

const _gestao = {Cargo.diretoria, Cargo.gerente, Cargo.administrador, Cargo.tecnicoManutencao};
const _todos = {..._gestao, Cargo.almoxarife, Cargo.comprador, Cargo.operacional, Cargo.analistaFinanceiro, Cargo.analistaRh};

/// O que a placa NFC/QR abre: a OS já com o lugar da placa preenchido.
final acoesPlacaServicos = [
  AcaoPlaca(
    id: 'servicos.abrirOrdem',
    rotulo: 'Abrir ordem de serviço',
    descricao: 'Abre a OS com o lugar da placa já preenchido',
    icone: Icons.construction_outlined,
    prefixo: 'MAN',
    rota: (local, endereco, placa) => Uri(path: '/servicos/ordens', queryParameters: {'abrir': '1', 'local': endereco ?? local}).toString(),
  ),
];

final moduloServicos = DefinicaoModulo(
  id: ModuloId.servicos,
  acoesPlaca: acoesPlacaServicos,
  inicio: TelaModulo(caminho: '/servicos', titulo: 'Painel de serviços', icone: Icons.space_dashboard_outlined, cargos: _todos, construir: (_) => const PainelServicosTela()),
  grupos: [
    GrupoTelas('Ordens de serviço', [
      TelaModulo(caminho: '/servicos/ordens', titulo: 'Ordens de serviço', descricao: 'Abrir, acompanhar e concluir', icone: Icons.construction_outlined, cargos: _todos, construir: (_) => const OrdensTela()),
      TelaModulo(caminho: '/servicos/ordem', titulo: 'Ficha da OS', icone: Icons.description_outlined, cargos: _todos, mostrarNoMenu: false, construir: (_) => const FichaOrdemTela()),
    ]),
  ],
);
