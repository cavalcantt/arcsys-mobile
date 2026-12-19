/// Módulo Compras: cadastro de itens com código e descrição, fornecedores,
/// solicitações de compra, cotações com mapa comparativo, pedidos de compra
/// e histórico de preços.
library;

import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

import 'src/telas/cotacoes_tela.dart';
import 'src/telas/fornecedores_tela.dart';
import 'src/telas/historico_precos_tela.dart';
import 'src/telas/itens_cadastro_tela.dart';
import 'src/telas/painel_compras_tela.dart';
import 'src/telas/pedidos_tela.dart';
import 'src/telas/requisicoes_tela.dart';

export 'src/dados/banco_compras.dart' show bancoComprasProvider, bancoComprasAtivoProvider;
export 'src/dados/providers.dart' show pedidosProvider, requisicoesProvider, cotacoesProvider;
export 'src/dominio/compras.dart';

const _compras = {Cargo.diretoria, Cargo.gerente, Cargo.comprador, Cargo.analistaFinanceiro, Cargo.administrador, Cargo.prefeito, Cargo.secretario};
const _cadastro = {..._compras, Cargo.almoxarife};

/// Menu completo: a tela de entrada continua sendo as cotações (os atalhos do
/// Estoque abrem `/compras?itens=` com os itens já marcados).
final moduloCompras = DefinicaoModulo(
  id: ModuloId.compras,
  inicio: TelaModulo(caminho: '/compras', titulo: 'Cotações', icone: Icons.request_quote_outlined, cargos: _cadastro, construir: (_) => const CotacoesTela()),
  grupos: [
    GrupoTelas('Compras', [
      TelaModulo(
        caminho: '/compras/painel',
        titulo: 'Painel de compras',
        descricao: 'Gasto, atrasos e economia',
        icone: Icons.space_dashboard_outlined,
        cargos: _compras,
        construir: (_) => const PainelComprasTela(),
      ),
      TelaModulo(
        caminho: '/compras/requisicoes',
        titulo: 'Solicitações de compra',
        descricao: 'Do setor, do app e do estoque mínimo',
        icone: Icons.playlist_add_rounded,
        cargos: _cadastro,
        construir: (_) => const RequisicoesTela(),
      ),
      TelaModulo(
        caminho: '/compras/pedidos',
        titulo: 'Pedidos de compra',
        descricao: 'Aprovação, envio e recebimento',
        icone: Icons.local_shipping_outlined,
        cargos: _compras,
        construir: (_) => const PedidosTela(),
      ),
      TelaModulo(
        caminho: '/compras/precos',
        titulo: 'Histórico de preços',
        descricao: 'Por item e por fornecedor',
        icone: Icons.show_chart_rounded,
        cargos: _compras,
        construir: (_) => const HistoricoPrecosTela(),
      ),
    ]),
    GrupoTelas('Cadastros', [
      TelaModulo(
        caminho: '/compras/fornecedores',
        titulo: 'Fornecedores',
        descricao: 'Contato, WhatsApp e prazo',
        icone: Icons.storefront_outlined,
        cargos: _cadastro,
        construir: (_) => const FornecedoresTela(),
      ),
      TelaModulo(caminho: '/compras/itens', titulo: 'Cadastro de itens', icone: Icons.qr_code_2_rounded, cargos: _cadastro, construir: (_) => const ItensCadastroTela()),
    ]),
  ],
);
