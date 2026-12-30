/// Módulo Estoque e Almoxarifado: saldo por local e lote, baixa do kit por
/// serviço, transferências, inventário e validade. Serve prefeituras e empresas:
/// os nomes e as regras saem dos cadastros e das configurações.
library;

import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

import 'src/telas/atendimentos_tela.dart';
import 'src/telas/balcao_tela.dart';
import 'src/telas/configuracoes_tela.dart';
import 'src/telas/crachas_tela.dart';
import 'src/telas/estrutura_tela.dart';
import 'src/telas/etiquetas_tela.dart';
import 'src/telas/inventario_tela.dart';
import 'src/telas/itens_tela.dart';
import 'src/telas/kits_tela.dart';
import 'src/telas/leitor_tela.dart';
import 'src/telas/mapa_estoque_tela.dart';
import 'src/telas/movimentacoes_tela.dart';
import 'src/telas/operacao_tela.dart';
import 'src/telas/painel_tela.dart';
import 'src/telas/relatorios_tela.dart';
import 'src/telas/requisicoes_estoque_tela.dart';
import 'src/telas/validade_tela.dart';

export 'src/dados/banco.dart' show iniciarSupabase, bancoEstoqueProvider, bancoAtivoProvider, BancoEstoque, SessaoBanco;
export 'src/dados/banco_sessao.dart' show dominioLoginPadrao, lerManterConectado, lerUltimoUsuario, normalizarLoginBanco, salvarPreferenciaLogin, temSessaoSalvaNoBanco;
export 'src/dados/consulta_produto.dart' show ConsultaProduto, consultaProdutoProvider, FalhaLeitura;
export 'src/dados/providers.dart'
    show motorProvider, alertasProvider, atendimentosProvider, kitsProvider, lancamentosProvider, acoesEstoqueProvider, EstoqueAcoes, configuracaoProvider, enderecosProvider;
export 'src/dados/requisicoes.dart' show requisicoesEstoqueProvider, RequisicoesEstoqueNotifier;
export 'src/dominio/configuracao.dart';
export 'src/dominio/enderecos.dart';
export 'src/dominio/leitura.dart';
export 'src/dominio/motor.dart' show MotorEstoque, AlertaEstoque, TipoAlerta, Saldo, SaldoInsuficiente;
export 'src/dominio/movimento.dart' show Movimento, TipoMovimento;
export 'src/dominio/perfil.dart';
export 'src/dominio/requisicao.dart';
export 'src/dominio/servicos.dart' show KitServico, Atendimento, EtapaAtendimento;
export 'src/telas/operacao_tela.dart' show OperacaoTela, TipoOperacao;
export 'src/telas/painel_tela.dart' show PainelEstoqueTela;
export 'src/telas/relatorios_tela.dart' show RelatoriosTela;
export 'src/widgets/assistente_estoque.dart' show abrirAssistenteEstoque;
export 'src/widgets/formularios.dart' show abrirEntrada, abrirSaida, abrirTransferencia, abrirAjuste;

const _gestao = {Cargo.diretoria, Cargo.gerente, Cargo.almoxarife, Cargo.comprador, Cargo.administrador, Cargo.prefeito, Cargo.secretario};
const _operacao = {..._gestao, Cargo.operacional};
const _cadastro = {Cargo.diretoria, Cargo.gerente, Cargo.almoxarife, Cargo.administrador, Cargo.secretario};

TelaModulo _t(String caminho, String titulo, String descricao, IconData icone, Set<Cargo> cargos, Widget Function() tela, {bool somenteCelular = false}) =>
    TelaModulo(caminho: caminho, titulo: titulo, descricao: descricao, icone: icone, cargos: cargos, somenteCelular: somenteCelular, construir: (_) => tela());

String _rotaOperacao(String tipo, String local, String? endereco, String placa) =>
    Uri(path: '/estoque/operacao', queryParameters: {'tipo': tipo, 'local': local, 'end': ?endereco, 'placa': placa}).toString();

/// O que uma placa pode abrir no estoque.
final acoesPlacaEstoque = [
  AcaoPlaca(
    id: 'estoque.entrada',
    rotulo: 'Entrada de material',
    descricao: 'Abre o recebimento com o local já preenchido',
    icone: Icons.south_west_rounded,
    prefixo: 'EST',
    rota: (l, e, p) => _rotaOperacao('entrada', l, e, p),
  ),
  AcaoPlaca(
    id: 'estoque.saida',
    rotulo: 'Saída de material',
    descricao: 'Abre a retirada e, depois, a conferência rápida',
    icone: Icons.north_east_rounded,
    prefixo: 'EST',
    rota: (l, e, p) => _rotaOperacao('saida', l, e, p),
  ),
  AcaoPlaca(
    id: 'estoque.contagem',
    rotulo: 'Contagem do local',
    descricao: 'Conta o que tem no local e ajusta as diferenças',
    icone: Icons.fact_check_outlined,
    prefixo: 'EST',
    rota: (l, e, p) => _rotaOperacao('contagem', l, e, p),
  ),
  AcaoPlaca(
    id: 'estoque.consulta',
    rotulo: 'Consultar o local',
    descricao: 'Mostra o que tem aqui, com atalhos para entrada e saída',
    icone: Icons.search_rounded,
    prefixo: 'EST',
    rota: (l, e, p) => _rotaOperacao('consulta', l, e, p),
  ),
  AcaoPlaca(
    id: 'estoque.falta',
    rotulo: 'Avisar falta',
    descricao: 'Comunica a falta para o estoque e para a cotação',
    icone: Icons.report_outlined,
    prefixo: 'EST',
    rota: (l, e, p) => _rotaOperacao('falta', l, e, p),
  ),
];

final moduloEstoque = DefinicaoModulo(
  id: ModuloId.almoxarifado,
  acoesPlaca: acoesPlacaEstoque,
  // o painel abre para todos: quem opera vê a versão de execução dele
  inicio: TelaModulo(caminho: '/estoque', titulo: 'Painel do estoque', icone: Icons.space_dashboard_outlined, cargos: _operacao, construir: (_) => const PainelEstoqueTela()),
  grupos: [
    GrupoTelas('Estoque', [
      TelaModulo(caminho: '/estoque/operacao', titulo: 'Operação pela placa', icone: Icons.nfc_rounded, cargos: _operacao, mostrarNoMenu: false, construir: (_) => const OperacaoTela()),
      _t('/estoque/leitor', 'Ler placa ou código', 'QR, tag NFC, código de barras ou rótulo', Icons.qr_code_scanner_rounded, _operacao, () => const LeitorTela(), somenteCelular: true),
      _t('/estoque/itens', 'Materiais e saldos', 'Cadastro, saldo por local e lotes', Icons.inventory_2_outlined, _operacao, () => const ItensSaldosTela()),
      _t('/estoque/estrutura', 'Estrutura do estoque', 'Estoque, categorias e itens', Icons.account_tree_rounded, _operacao, () => const EstruturaTela()),
      _t('/estoque/movimentacoes', 'Movimentações', 'Entradas, saídas, transferências e ajustes', Icons.swap_vert_rounded, _operacao, () => const MovimentacoesTela()),
      _t('/estoque/mapa', 'Mapa do estoque', 'Prateleiras por local', Icons.grid_view_rounded, _gestao, () => const MapaEstoqueTela()),
    ]),
    GrupoTelas('Requisições', [
      _t('/estoque/requisicoes', 'Requisições', 'Balcão e filiais: baixa, em caminho e entrada', Icons.assignment_outlined, _operacao, () => const RequisicoesEstoqueTela()),
      _t('/estoque/balcao', 'Balcão (tablet)', 'A pessoa pede o material sozinha', Icons.tablet_android_rounded, _operacao, () => const BalcaoTela()),
      _t('/estoque/crachas', 'Pessoas e crachás', 'Quem retira e o crachá NFC e QR', Icons.badge_outlined, _gestao, () => const CrachasTela()),
    ]),
    GrupoTelas('Serviços', [
      _t('/estoque/atendimentos', 'Baixa por serviço', 'Kit inteiro de uma vez e o custo', Icons.assignment_turned_in_outlined, _operacao, () => const AtendimentosTela()),
      _t('/estoque/kits', 'Kits e composições', 'O que cada serviço consome', Icons.widgets_outlined, _gestao, () => const KitsTela()),
    ]),
    GrupoTelas('Controle', [
      _t('/estoque/validade', 'Validade e lotes', 'Vencidos, vencendo e descarte', Icons.event_busy_outlined, _operacao, () => const ValidadeTela()),
      _t('/estoque/inventario', 'Inventário', 'Contagem e acurácia', Icons.fact_check_outlined, _operacao, () => const InventarioTela()),
      _t('/estoque/relatorios', 'Relatórios', 'Prévia na tela e exportação', Icons.summarize_outlined, _gestao, () => const RelatoriosTela()),
    ]),
    GrupoTelas('Cadastros', [
      _t('/estoque/categorias', 'Categorias de itens', 'Grupos e prefixo do código', Icons.category_outlined, _cadastro, () => const CategoriasTela()),
      _t('/estoque/unidades', 'Unidades de medida', 'un, cx, L, kg', Icons.straighten_rounded, _cadastro, () => const UnidadesTela()),
      _t('/estoque/locais', 'Locais e prateleiras', 'Corredores e níveis', Icons.shelves, _cadastro, () => const LocaisTela()),
      _t('/estoque/setores', 'Setores e centros de custo', 'Quem recebe o material', Icons.account_tree_outlined, _cadastro, () => const SetoresTela()),
      _t('/estoque/etiquetas', 'Etiquetas QR', 'Itens e prateleiras', Icons.qr_code_2_rounded, _cadastro, () => const EtiquetasTela()),
      _t('/estoque/configuracoes', 'Configurações do estoque', 'Nomes, prazos e motivos', Icons.tune_rounded, _cadastro, () => const ConfiguracoesEstoqueTela()),
    ]),
  ],
);
