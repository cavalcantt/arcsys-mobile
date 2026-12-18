import 'package:flutter/material.dart';

import '../dominio/ordem.dart';

/// Categorias de serviço da demonstração (as mesmas do banco e do portal web).
const categoriasDemo = [
  CategoriaServico(codigo: 'PRE', nome: 'Manutenção predial', icone: Icons.home_repair_service_outlined, cor: Color(0xFFC2410C), checklistPadrao: ['Isolar a área', 'Executar o reparo', 'Limpar o local', 'Foto do antes e depois']),
  CategoriaServico(codigo: 'AUT', nome: 'Manutenção automotiva', icone: Icons.directions_car_outlined, cor: Color(0xFF4F46E5), checklistPadrao: ['Conferir a quilometragem', 'Executar o serviço', 'Teste de rodagem', 'Atualizar a ficha do veículo']),
  CategoriaServico(codigo: 'ELE', nome: 'Elétrica', icone: Icons.electrical_services_outlined, cor: Color(0xFFCA8A04), checklistPadrao: ['Desligar o disjuntor', 'Executar o serviço', 'Teste de carga', 'Religar e conferir']),
  CategoriaServico(codigo: 'REF', nome: 'Refrigeração', icone: Icons.ac_unit_outlined, cor: Color(0xFF0891B2), checklistPadrao: ['Limpar os filtros', 'Higienizar a serpentina', 'Medir a temperatura de saída', 'Conferir o dreno']),
  CategoriaServico(codigo: 'TEC', nome: 'Tecnologia', icone: Icons.computer_outlined, cor: Color(0xFF0284C7), checklistPadrao: ['Diagnóstico', 'Configuração', 'Teste com o usuário']),
  CategoriaServico(codigo: 'PAT', nome: 'Reparo de equipamento', icone: Icons.build_outlined, cor: Color(0xFF7C3AED), checklistPadrao: ['Diagnóstico', 'Orçamento', 'Reparo', 'Teste de funcionamento']),
];

List<OrdemServico> ordensDemo(DateTime agora) {
  const central = 'Araçatuba (central)';
  OrdemServico os(
    int n,
    String titulo,
    String descricao,
    String categoria,
    Prioridade prioridade,
    EtapaOrdem etapa,
    int horasAtras, {
    String solicitante = 'Marta Ribeiro',
    String setor = 'Velório',
    String filial = central,
    Responsavel? responsavel,
    Vinculo? vinculo,
    double custoPrevisto = 0,
    double maoDeObra = 0,
    int feitos = 0,
    int? avaliacao,
  }) {
    final abertaEm = agora.subtract(Duration(hours: horasAtras));
    final cat = categoriasDemo.firstWhere((c) => c.codigo == categoria);
    final concluida = etapa == EtapaOrdem.concluida;
    return OrdemServico(
      numero: RegrasOrdem.numero(n),
      titulo: titulo,
      descricao: descricao,
      categoria: categoria,
      prioridade: prioridade,
      etapa: etapa,
      solicitante: solicitante,
      setor: setor,
      filial: filial,
      abertaEm: abertaEm,
      prazo: RegrasOrdem.prazoPelaPrioridade(abertaEm, prioridade),
      responsavel: responsavel,
      vinculo: vinculo,
      custoPrevisto: custoPrevisto,
      custoMaoDeObra: maoDeObra,
      checklist: [for (final (i, t) in cat.checklistPadrao.indexed) (texto: t, feito: concluida || i < feitos)],
      historico: [RegistroOrdem(quando: abertaEm, quem: solicitante, texto: 'OS aberta', etapaNova: EtapaOrdem.aberta)],
      concluidaEm: concluida ? abertaEm.add(const Duration(hours: 20)) : null,
      avaliacao: avaliacao,
    );
  }

  const sergio = (tipo: TipoResponsavel.funcionario, nome: 'Sérgio Almeida');
  return [
    os(118, 'Vazamento no banheiro da sala de velório 2', 'Água escorrendo embaixo da pia. O piso está molhado e há risco de queda.', 'PRE', Prioridade.urgente, EtapaOrdem.emExecucao, 5, responsavel: sergio, feitos: 2, maoDeObra: 80),
    os(119, 'Ar-condicionado não gela', 'O aparelho liga, mas sai ar quente. A sala recebe velório amanhã às 8h.', 'REF', Prioridade.alta, EtapaOrdem.aguardandoMaterial, 30,
        filial: 'Filial 1', responsavel: (tipo: TipoResponsavel.prestador, nome: 'Refrigeração Polar'), vinculo: (tipo: TipoVinculo.bem, codigo: 'PAT-000011', descricao: 'Ar-condicionado split 12.000 BTUs'), custoPrevisto: 650, feitos: 1),
    os(120, 'Troca de óleo e filtros da Sprinter', 'Revisão dos 60.000 km gerada pelo plano preventivo.', 'AUT', Prioridade.normal, EtapaOrdem.programada, 20,
        solicitante: 'Plano preventivo', setor: 'Frota', responsavel: (tipo: TipoResponsavel.prestador, nome: 'Auto Center Rodovia'), vinculo: (tipo: TipoVinculo.veiculo, codigo: 'FUN1A23', descricao: 'Mercedes Sprinter funerário'), custoPrevisto: 890),
    os(121, 'Configurar computador do comercial', 'Notebook novo do comercial: e-mail, impressora e sistema dos planos.', 'TEC', Prioridade.normal, EtapaOrdem.aberta, 2, solicitante: 'Fernanda Alves', setor: 'Comercial'),
    os(122, 'Troca do quadro elétrico da capela', 'Disjuntores antigos desarmando. Orçamento do eletricista em anexo.', 'ELE', Prioridade.alta, EtapaOrdem.aguardandoAprovacao, 26,
        solicitante: 'Sérgio Almeida', setor: 'Manutenção', responsavel: (tipo: TipoResponsavel.prestador, nome: 'Eletro Noroeste'), custoPrevisto: 4200),
    os(125, 'Autoclave não fecha o ciclo', 'Para no meio da esterilização com erro E3.', 'PAT', Prioridade.urgente, EtapaOrdem.aberta, 7,
        solicitante: 'Dra. Camila Souza', setor: 'Clínica', vinculo: (tipo: TipoVinculo.bem, codigo: 'PAT-000008', descricao: 'Autoclave 21 litros')),
    os(115, 'Lâmpadas queimadas no estacionamento', 'Três postes apagados no fundo do estacionamento.', 'ELE', Prioridade.normal, EtapaOrdem.concluida, 96, solicitante: 'Antônio Faria', setor: 'Frota', responsavel: sergio, maoDeObra: 60, avaliacao: 5),
  ];
}
