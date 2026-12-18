import 'package:compras/compras.dart';
import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:frota/frota.dart';
import 'package:identificacao/identificacao.dart';
import 'package:nucleo/nucleo.dart';
import 'package:patrimonio/patrimonio.dart';
import 'package:servicos/servicos.dart';

/// Módulos que já existem no portal das empresas. Módulo novo entra aqui.
final catalogoModulos = <ModuloId, DefinicaoModulo>{
  ModuloId.almoxarifado: moduloEstoque,
  ModuloId.identificacao: moduloIdentificacao,
  ModuloId.compras: moduloCompras,
  ModuloId.patrimonio: moduloPatrimonio,
  ModuloId.servicos: moduloServicos,
  ModuloId.frota: moduloFrota,
  ModuloId.equipe: moduloEquipe,
  // Financeiro: escondido por enquanto (o código fica em modulos/financeiro).
};

/// Texto do "disponível para contratar".
const descricaoModulos = {
  ModuloId.almoxarifado: 'Saldo por local e lote, baixa do kit por serviço, inventário pelo celular e validade.',
  ModuloId.identificacao: 'Placas com NFC e QR que abrem a entrada, a saída e a contagem direto no celular.',
  ModuloId.compras: 'Solicitação de compra, cotação com fornecedores pelo WhatsApp, mapa comparativo, pedido e recebimento.',
  ModuloId.patrimonio: 'Bens com número e plaqueta QR, transferência, manutenção, baixa e inventário por filial.',
  ModuloId.servicos: 'Ordens de serviço com prioridade e prazo, aprovação do gestor, checklist, kanban e orçamento do prestador pelo link.',
  ModuloId.frota: 'Veículos por tipo, checklist de saída e de retorno pelo motorista, abastecimento, consumo e alertas de revisão.',
  ModuloId.equipe: 'Cadastro de profissionais e quem vê o quê, por cargo e por pessoa.',
  ModuloId.financeiro: 'Contas a pagar e a receber, fluxo de caixa, mensalidades dos planos e resultado por serviço.',
};
