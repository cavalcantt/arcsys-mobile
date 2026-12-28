/// Módulo Placas NFC e QR: placas físicas com um link próprio (/i/EST-0001)
/// que abrem direto a operação no celular. As operações vêm dos outros
/// módulos (AcaoPlaca); este módulo só cadastra as placas e resolve o link.
library;

import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

import 'src/telas/placas_tela.dart';

export 'src/dados/providers.dart'
    show acoesPlacaProvider, placasProvider, urlBasePlacasProvider, abrirPlacaNoBancoProvider, salvarPlacaNoBancoProvider, excluirPlacaNoBancoProvider, PlacaAberta;
export 'src/dominio/placa.dart';
export 'src/telas/resolver_placa_tela.dart' show ResolverPlacaTela;

const _gestao = {Cargo.diretoria, Cargo.gerente, Cargo.almoxarife, Cargo.administrador, Cargo.secretario};

final moduloIdentificacao = DefinicaoModulo(
  id: ModuloId.identificacao,
  inicio: TelaModulo(caminho: '/placas', titulo: 'Placas NFC e QR', icone: Icons.nfc_rounded, cargos: _gestao, construir: (_) => const PlacasTela()),
  grupos: const [],
);
