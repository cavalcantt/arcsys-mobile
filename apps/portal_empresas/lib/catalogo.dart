import 'package:compras/compras.dart';
import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:identificacao/identificacao.dart';
import 'package:nucleo/nucleo.dart';

/// Módulos ativos no app mobile: Controle de estoque (com placas QR/NFC),
/// Compras e Núcleo. Os demais módulos permanecem em `modulos/` para uso futuro.
final catalogoModulos = <ModuloId, DefinicaoModulo>{
  ModuloId.almoxarifado: moduloEstoque,
  ModuloId.identificacao: moduloIdentificacao,
  ModuloId.compras: moduloCompras,
  ModuloId.equipe: moduloEquipe,
};

/// Descrição exibida para cada módulo ativo.
const descricaoModulos = {
  ModuloId.almoxarifado: 'Saldo por local e lote, baixa do kit por serviço, inventário pelo celular e validade.',
  ModuloId.identificacao: 'Placas com NFC e QR que abrem a entrada, a saída e a contagem direto no celular.',
  ModuloId.compras: 'Solicitação de compra, cotação com fornecedores pelo WhatsApp, mapa comparativo, pedido e recebimento.',
  ModuloId.equipe: 'Empresas, filiais, profissionais, cargos e quem vê o quê.',
};
