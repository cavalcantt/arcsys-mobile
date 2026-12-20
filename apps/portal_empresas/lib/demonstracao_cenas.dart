import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

sealed class CenaDemo {
  const CenaDemo(this.titulo, this.frase);
  final String titulo;
  final String frase;
}

class CenaFluxo extends CenaDemo {
  const CenaFluxo(super.titulo, super.frase, this.passos);
  final List<({String titulo, String texto, IconData icone})> passos;
}

class CenaNumeros extends CenaDemo {
  const CenaNumeros(super.titulo, super.frase, this.numeros);
  final List<({String rotulo, String valor, Color cor})> numeros;
}

class CenaLista extends CenaDemo {
  const CenaLista(super.titulo, super.frase, this.linhas);
  final List<({String titulo, String detalhe, IconData icone, Color cor})> linhas;
}

class CenaRanking extends CenaDemo {
  const CenaRanking(super.titulo, super.frase, this.linhas);
  final List<({String nome, double valor, String texto})> linhas;
}

List<CenaDemo> cenasDoModulo(ModuloId id) => switch (id) {
  ModuloId.servicos => const [
    CenaFluxo('Como funciona na prática', 'Da abertura da ordem de serviço até a conclusão com custo, checklist e fotos.', [
      (titulo: 'Abertura', texto: 'Pela placa do local, pelo app ou pelo portal.', icone: Icons.add_alert_outlined),
      (titulo: 'Classificação', texto: 'Categoria, prioridade e prazo definidos na hora.', icone: Icons.category_outlined),
      (titulo: 'Orçamento', texto: 'Prestadores respondem pelo link sem ligar um por um.', icone: Icons.request_quote_outlined),
      (titulo: 'Execução', texto: 'Responsável, checklist passo a passo e peças.', icone: Icons.construction_outlined),
      (titulo: 'Conclusão', texto: 'Custo real, fotos e avaliação de quem pediu.', icone: Icons.task_alt_rounded),
    ]),
    CenaNumeros('Manutenção sob controle', 'Acompanhe todas as ordens em andamento (valores ilustrativos).', [
      (rotulo: 'OS em andamento', valor: '14', cor: Cores.info),
      (rotulo: 'Atrasadas', valor: '0', cor: Cores.sucesso),
      (rotulo: 'No prazo', valor: '96%', cor: Cores.sucesso),
      (rotulo: 'Preventivas', valor: '100%', cor: Cores.sucesso),
    ]),
    CenaLista('Orçamentos sem correria', 'Compare as propostas dos prestadores lado a lado.', [
      (titulo: 'Link direto para o prestador', detalhe: 'Informa preço e prazo sem precisar fazer login.', icone: Icons.link_rounded, cor: Cores.sucesso),
      (titulo: 'Comparativo automático', detalhe: 'Destaca a melhor proposta por valor e prazo.', icone: Icons.compare_arrows_rounded, cor: Cores.info),
      (titulo: 'Alçada de aprovação', detalhe: 'Serviços acima do limite vão para a gestão.', icone: Icons.verified_user_outlined, cor: Cores.alerta),
    ]),
    CenaRanking('Onde agir antes de quebrar', 'Categorias com mais chamados no período (exemplo).', [
      (nome: 'Refrigeração', valor: 18, texto: '18 OS'),
      (nome: 'Elétrica', valor: 14, texto: '14 OS'),
      (nome: 'Hidráulica', valor: 11, texto: '11 OS'),
      (nome: 'Equipamentos', valor: 8, texto: '8 OS'),
    ]),
    CenaLista('Integrado ao Estoque e Compras', 'Mesmo login e os mesmos cadastros da empresa.', [
      (titulo: 'Baixa automática de peças', detalhe: 'Materiais usados na OS saem direto do estoque.', icone: Icons.inventory_2_outlined, cor: Cores.sucesso),
      (titulo: 'Reposição sem esquecer', detalhe: 'Faltou peça, solicita direto ao Compras.', icone: Icons.shopping_cart_outlined, cor: Cores.alerta),
      (titulo: 'Histórico por local', detalhe: 'Acompanhe quanto cada unidade custou no tempo.', icone: Icons.history_rounded, cor: Cores.info),
    ]),
  ],
  ModuloId.frota => const [
    CenaFluxo('Como funciona na prática', 'Controle saídas, abastecimentos, pneus, revisões e documentos.', [
      (titulo: 'Saída', texto: 'Checklist no celular com km e conferência visual.', icone: Icons.logout_rounded),
      (titulo: 'Abastecimento', texto: 'Litros e valor; consumo em km/L sai sozinho.', icone: Icons.local_gas_station_outlined),
      (titulo: 'Retorno', texto: 'Conferência de chegada e medida dos pneus.', icone: Icons.login_rounded),
      (titulo: 'Alertas', texto: 'Avisos de revisão por km, pneus e documentos.', icone: Icons.notifications_outlined),
      (titulo: 'Manutenção', texto: 'Cada ocorrência gera histórico e pode abrir OS.', icone: Icons.car_repair_outlined),
    ]),
    CenaNumeros('Frota sob controle', 'Disponibilidade e obrigações em dia (valores ilustrativos).', [
      (rotulo: 'Veículos ativos', valor: '18', cor: Cores.info),
      (rotulo: 'Consumo médio', valor: '10,8 km/L', cor: Cores.sucesso),
      (rotulo: 'Revisões', valor: '3', cor: Cores.alerta),
      (rotulo: 'Documentos', valor: '100%', cor: Cores.sucesso),
    ]),
    CenaLista('Avisos antes do prejuízo', 'O sistema monitora prazos e desgaste automaticamente.', [
      (titulo: 'Revisão por quilometragem', detalhe: 'Avisa quando o veículo se aproxima da próxima troca.', icone: Icons.speed_rounded, cor: Cores.alerta),
      (titulo: 'Pneus no limite', detalhe: 'Acompanha sulco e indica rodízio ou troca.', icone: Icons.tire_repair_outlined, cor: Cores.perigo),
      (titulo: 'Licenciamento e seguro', detalhe: 'Alertas antecipados de vencimento.', icone: Icons.description_outlined, cor: Cores.sucesso),
    ]),
    CenaRanking('Custo mensal por veículo', 'Compare gastos por placa e ache desvios (exemplo).', [
      (nome: 'Furgão 01', valor: 2450, texto: 'R\$ 2.450'),
      (nome: 'Utilitário 04', valor: 1980, texto: 'R\$ 1.980'),
      (nome: 'Van 02', valor: 1640, texto: 'R\$ 1.640'),
      (nome: 'Caminhonete 03', valor: 1490, texto: 'R\$ 1.490'),
    ]),
    CenaLista('Integrado ao Estoque e Compras', 'Conecte veículos aos materiais que você já usa.', [
      (titulo: 'Peças do estoque', detalhe: 'Baixa de óleo, filtros e pneus direto do almoxarifado.', icone: Icons.inventory_2_outlined, cor: Cores.sucesso),
      (titulo: 'Compra automática', detalhe: 'Faltou item, a solicitação chega ao Compras.', icone: Icons.shopping_cart_outlined, cor: Cores.alerta),
      (titulo: 'Histórico por placa', detalhe: 'Checklists, abastecimentos e custos num só lugar.', icone: Icons.history_rounded, cor: Cores.info),
    ]),
  ],
  _ => const [
    CenaFluxo('Como funciona na prática', 'Controle bens permanentes com plaqueta QR, transferência e inventário.', [
      (titulo: 'Tombamento', texto: 'Cada bem recebe número e plaqueta QR/NFC.', icone: Icons.qr_code_2_rounded),
      (titulo: 'Responsável', texto: 'Vincule o bem à unidade e ao responsável.', icone: Icons.person_outline_rounded),
      (titulo: 'Inventário', texto: 'Confira pela câmera do celular em minutos.', icone: Icons.fact_check_outlined),
      (titulo: 'Manutenção', texto: 'Histórico completo de reparos e transferências.', icone: Icons.build_outlined),
    ]),
    CenaNumeros('Patrimônio sob controle', 'Situação dos bens por unidade (valores ilustrativos).', [
      (rotulo: 'Bens ativos', valor: '342', cor: Cores.info),
      (rotulo: 'Conferidos', valor: '98%', cor: Cores.sucesso),
      (rotulo: 'Em manutenção', valor: '4', cor: Cores.alerta),
      (rotulo: 'Divergências', valor: '0', cor: Cores.sucesso),
    ]),
    CenaLista('Integrado ao mesmo login', 'Aproveite suas unidades, filiais e equipe já cadastradas.', [
      (titulo: 'Transferência rastreada', detalhe: 'Registro de quem entregou e quem recebeu.', icone: Icons.swap_horiz_rounded, cor: Cores.info),
      (titulo: 'Baixa com motivo', detalhe: 'Descarte ou alienação com histórico permanente.', icone: Icons.archive_outlined, cor: Cores.alerta),
      (titulo: 'Conferência rápida', detalhe: 'Plaqueta QR/NFC abre a ficha na hora.', icone: Icons.nfc_rounded, cor: Cores.sucesso),
    ]),
  ],
};
