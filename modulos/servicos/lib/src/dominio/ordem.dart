import 'package:flutter/material.dart';

/// Regras das ordens de serviço, sem tela. São as mesmas do portal web
/// (`src/cadastros/ordensServico/regras.ts`) e do banco (schema ordem_servico).

/// Etapas da OS, na ordem do quadro (kanban).
enum EtapaOrdem {
  aberta('Aberta', Icons.inbox_outlined, 'Chegou e ainda não foi analisada'),
  aguardandoAprovacao('Aguardando aprovação', Icons.approval_outlined, 'O custo previsto passou do limite e o gestor precisa aprovar'),
  programada('Programada', Icons.event_outlined, 'Tem responsável e data para começar'),
  emExecucao('Em execução', Icons.construction_outlined, 'Alguém está trabalhando nela agora'),
  aguardandoMaterial('Aguardando material', Icons.inventory_outlined, 'Parada esperando peça do estoque ou da compra'),
  concluida('Concluída', Icons.task_alt_rounded, 'Serviço feito, com checklist e custo fechados'),
  cancelada('Cancelada', Icons.block_rounded, 'Não será feita; o motivo fica no histórico');

  const EtapaOrdem(this.rotulo, this.icone, this.explicacao);
  final String rotulo;
  final IconData icone;
  final String explicacao;

  bool get encerrada => this == concluida || this == cancelada;
}

/// Prioridade e o prazo que ela dá para terminar, em horas a partir da abertura.
enum Prioridade {
  urgente('Urgente', 4, 4),
  alta('Alta', 24, 3),
  normal('Normal', 72, 2),
  baixa('Baixa', 168, 1);

  const Prioridade(this.rotulo, this.horasDePrazo, this.peso);
  final String rotulo;
  final int horasDePrazo;
  final int peso;
}

/// Acima deste custo previsto, a OS espera a aprovação do gestor.
const limiteDeCustoSemAprovacao = 1500.0;

enum TipoResponsavel { funcionario, equipe, prestador }

typedef Responsavel = ({TipoResponsavel tipo, String nome});

/// A OS pode estar ligada a um bem do patrimônio, a um veículo da frota ou só a um lugar.
enum TipoVinculo { bem, veiculo, local }

typedef Vinculo = ({TipoVinculo tipo, String codigo, String descricao});

@immutable
class CategoriaServico {
  const CategoriaServico({required this.codigo, required this.nome, required this.icone, required this.cor, required this.checklistPadrao});
  final String codigo;
  final String nome;
  final IconData icone;
  final Color cor;

  /// Copiado para cada OS nova da categoria.
  final List<String> checklistPadrao;
}

typedef ItemChecklist = ({String texto, bool feito});

@immutable
class RegistroOrdem {
  const RegistroOrdem({required this.quando, required this.quem, required this.texto, this.etapaNova});
  final DateTime quando;
  final String quem;
  final String texto;
  final EtapaOrdem? etapaNova;
}

@immutable
class OrdemServico {
  const OrdemServico({
    required this.numero,
    required this.titulo,
    required this.descricao,
    required this.categoria,
    required this.prioridade,
    required this.etapa,
    required this.solicitante,
    required this.setor,
    required this.filial,
    required this.abertaEm,
    required this.prazo,
    required this.checklist,
    required this.historico,
    this.responsavel,
    this.vinculo,
    this.custoPrevisto = 0,
    this.custoMaoDeObra = 0,
    this.concluidaEm,
    this.avaliacao,
  });

  final String numero;
  final String titulo;
  final String descricao;
  final String categoria;
  final Prioridade prioridade;
  final EtapaOrdem etapa;
  final String solicitante;
  final String setor;
  final String filial;
  final DateTime abertaEm;
  final DateTime prazo;
  final Responsavel? responsavel;
  final Vinculo? vinculo;
  final double custoPrevisto;
  final double custoMaoDeObra;
  final List<ItemChecklist> checklist;
  final List<RegistroOrdem> historico;
  final DateTime? concluidaEm;
  final int? avaliacao;

  bool get foiAprovada => historico.any((r) => r.texto.startsWith('Aprovada'));
  int get itensFeitos => checklist.where((i) => i.feito).length;
  bool atrasada(DateTime agora) => !etapa.encerrada && prazo.isBefore(agora);

  OrdemServico copiar({EtapaOrdem? etapa, Responsavel? responsavel, List<ItemChecklist>? checklist, List<RegistroOrdem>? historico, DateTime? concluidaEm, int? avaliacao}) => OrdemServico(
    numero: numero,
    titulo: titulo,
    descricao: descricao,
    categoria: categoria,
    prioridade: prioridade,
    etapa: etapa ?? this.etapa,
    solicitante: solicitante,
    setor: setor,
    filial: filial,
    abertaEm: abertaEm,
    prazo: prazo,
    responsavel: responsavel ?? this.responsavel,
    vinculo: vinculo,
    custoPrevisto: custoPrevisto,
    custoMaoDeObra: custoMaoDeObra,
    checklist: checklist ?? this.checklist,
    historico: historico ?? this.historico,
    concluidaEm: concluidaEm ?? this.concluidaEm,
    avaliacao: avaliacao ?? this.avaliacao,
  );
}

abstract final class RegrasOrdem {
  static String numero(int sequencial) => 'OS-${sequencial.toString().padLeft(6, '0')}';

  static String proximoNumero(List<OrdemServico> ordens) {
    final maior = ordens.fold(0, (m, o) => (int.tryParse(o.numero.replaceAll(RegExp(r'\D'), '')) ?? 0) > m ? int.parse(o.numero.replaceAll(RegExp(r'\D'), '')) : m);
    return numero(maior + 1);
  }

  static DateTime prazoPelaPrioridade(DateTime abertaEm, Prioridade p) => abertaEm.add(Duration(hours: p.horasDePrazo));

  static bool precisaDeAprovacao(double custoPrevisto) => custoPrevisto > limiteDeCustoSemAprovacao;

  /// Por que a OS não pode ir para [destino], ou nulo quando pode.
  static String? motivoParaNaoMover(OrdemServico o, EtapaOrdem destino) {
    if (o.etapa.encerrada) return 'A OS já está ${o.etapa.rotulo.toLowerCase()}.';
    final precisaResponsavel = {EtapaOrdem.programada, EtapaOrdem.emExecucao, EtapaOrdem.aguardandoMaterial, EtapaOrdem.concluida};
    if (precisaResponsavel.contains(destino) && o.responsavel == null) return 'Defina quem vai fazer o serviço antes.';
    if (destino != EtapaOrdem.cancelada && destino != EtapaOrdem.aguardandoAprovacao && precisaDeAprovacao(o.custoPrevisto) && !o.foiAprovada) {
      return 'O custo previsto passa de ${limiteDeCustoSemAprovacao.toStringAsFixed(0)} reais: precisa da aprovação do gestor.';
    }
    if (destino == EtapaOrdem.concluida && o.itensFeitos < o.checklist.length) return 'Marque todos os itens do checklist antes de concluir.';
    return null;
  }

  /// Mais urgente primeiro: atrasadas, depois pela prioridade e pelo prazo.
  static int compararPorUrgencia(OrdemServico a, OrdemServico b, DateTime agora) {
    final atraso = (b.atrasada(agora) ? 1 : 0) - (a.atrasada(agora) ? 1 : 0);
    if (atraso != 0) return atraso;
    final peso = b.prioridade.peso - a.prioridade.peso;
    if (peso != 0) return peso;
    return a.prazo.compareTo(b.prazo);
  }
}
