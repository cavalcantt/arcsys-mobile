import 'package:flutter/material.dart';

/// O que aparece quando se tenta abrir um módulo fora do contrato.
const mensagemModuloNaoLiberado = 'Módulo não liberado. Consulte a ArcSys para liberação.';

/// Todos os módulos que a plataforma oferece. A ordem é a do menu.
enum ModuloId {
  educacao('Educação', Icons.school_outlined, Icons.school_rounded, empresa: false, cor: Color(0xFF4F5BD5), descricao: 'Escolas, alunos e inclusão'),
  saude('Saúde', Icons.health_and_safety_outlined, Icons.health_and_safety_rounded, empresa: false, cor: Color(0xFFD64545), descricao: 'Unidades e atendimentos'),
  assistenciaSocial('Assistência Social', Icons.diversity_1_outlined, Icons.diversity_1_rounded, empresa: false, cor: Color(0xFFDB2777), descricao: 'Famílias e benefícios'),
  compras(
    'Compras e Licitações',
    Icons.shopping_cart_outlined,
    Icons.shopping_cart_rounded,
    nomeEmpresa: 'Compras',
    cor: Color(0xFF2563EB),
    descricao: 'Solicitações, cotações e pedidos',
  ),
  almoxarifado(
    'Estoque e Almoxarifado',
    Icons.inventory_2_outlined,
    Icons.inventory_2_rounded,
    nomeEmpresa: 'Controle de estoque',
    cor: Color(0xFF0F8A5F),
    descricao: 'Saldos, entradas, saídas e requisições',
  ),
  identificacao('Placas NFC e QR', Icons.nfc_rounded, Icons.nfc_rounded, cor: Color(0xFFD97706), descricao: 'Placas que abrem o sistema no celular'),
  // Patrimônio: por enquanto só no portal das empresas.
  patrimonio('Patrimônio', Icons.chair_outlined, Icons.chair_rounded, prefeitura: false, cor: Color(0xFF7C3AED), descricao: 'Bens, plaquetas e inventário'),
  // RH: fora da oferta para empresas por enquanto (o código fica em modulos/rh).
  rh('Pessoas e RH', Icons.badge_outlined, Icons.badge_rounded, empresa: false, cor: Color(0xFF0891B2), descricao: 'Servidores, folha e ponto'),
  // Financeiro: fora da oferta para empresas por enquanto (o código fica em modulos/financeiro).
  financeiro(
    'Financeiro',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet_rounded,
    empresa: false,
    cor: Color(0xFF0D9488),
    descricao: 'Contas a pagar e a receber',
  ),
  protocolo('Protocolo e Documentos', Icons.description_outlined, Icons.description_rounded, empresa: false, cor: Color(0xFF64748B), descricao: 'Processos e documentos'),
  // Ordens de serviço, preventivas e o patrimônio da manutenção (portal das empresas).
  servicos('Manutenção e serviços', Icons.construction_outlined, Icons.construction_rounded, prefeitura: false, cor: Color(0xFFC2410C), descricao: 'Ordens de serviço, preventivas e patrimônio'),
  // Veículos, checklist do motorista e abastecimento (portal das empresas).
  frota('Gestão de frota', Icons.airport_shuttle_outlined, Icons.airport_shuttle_rounded, prefeitura: false, cor: Color(0xFF4F46E5), descricao: 'Veículos, checklist e abastecimento'),
  // Cadastro de profissionais e quem vê o quê (por enquanto só no portal das empresas).
  equipe('Equipe e acessos', Icons.groups_outlined, Icons.groups_rounded, prefeitura: false, cor: Color(0xFF475569), descricao: 'Pessoas, cargos e quem vê o quê');

  const ModuloId(this.nome, this.icone, this.iconeAtivo, {this.empresa = true, this.prefeitura = true, this.nomeEmpresa, required this.cor, required this.descricao});

  /// Cor do módulo: o menu, a faixa do topo e os botões das telas dele usam
  /// esta cor, para a pessoa saber em que módulo está.
  final Color cor;

  /// O que o módulo faz, em uma linha (aparece embaixo do nome).
  final String descricao;

  final String nome;
  final IconData icone;
  final IconData iconeAtivo;

  /// Se o módulo também é vendido para empresas privadas.
  final bool empresa;

  /// Se o módulo aparece no portal da prefeitura.
  final bool prefeitura;

  /// Nome no portal das empresas, quando é diferente (ex.: "Compras", sem licitação).
  final String? nomeEmpresa;

  /// Nome do módulo para o tipo de organização.
  String nomePara(TipoOrganizacao tipo) => tipo == TipoOrganizacao.empresa ? (nomeEmpresa ?? nome) : nome;

  /// Módulos que aparecem (abertos ou com cadeado) para o tipo de organização.
  static List<ModuloId> disponiveisPara(TipoOrganizacao tipo) => [
    for (final m in values)
      if (tipo == TipoOrganizacao.prefeitura ? m.prefeitura : m.empresa) m,
  ];
}

/// Prefeitura ou empresa privada. Muda nomes e quais módulos aparecem.
enum TipoOrganizacao { prefeitura, empresa }

/// Uma tela de um módulo, como aparece no menu e nas rotas.
@immutable
class TelaModulo {
  const TelaModulo({required this.caminho, required this.titulo, required this.icone, required this.construir, this.descricao, this.cargos, this.mostrarNoMenu = true, this.somenteCelular = false});

  /// Só aparece no menu do celular (ex.: ler com a câmera).
  final bool somenteCelular;

  /// Falso para telas abertas por link ou placa (ex.: a operação do celular).
  final bool mostrarNoMenu;

  /// Caminho da rota, sempre começando pelo módulo: `/educacao/alunos`.
  final String caminho;
  final String titulo;
  final String? descricao;
  final IconData icone;
  final WidgetBuilder construir;

  /// Cargos que veem a tela. Nulo = todos os cargos com acesso ao módulo.
  final Set<Cargo>? cargos;
}

/// Grupo de telas no menu (ex.: "Matrícula" dentro de Educação).
@immutable
class GrupoTelas {
  const GrupoTelas(this.titulo, this.telas);
  final String? titulo;
  final List<TelaModulo> telas;
}

/// O que cada módulo entrega para a plataforma. O app junta as definições
/// dos módulos contratados e monta o menu e as rotas.
@immutable
class DefinicaoModulo {
  const DefinicaoModulo({required this.id, required this.inicio, required this.grupos, this.acoesPlaca = const []});

  final ModuloId id;

  /// O que uma placa (NFC ou QR) pode abrir neste módulo. O módulo de placas
  /// junta as ações de todos os módulos contratados.
  final List<AcaoPlaca> acoesPlaca;

  /// Tela de entrada do módulo (o painel).
  final TelaModulo inicio;
  final List<GrupoTelas> grupos;

  Iterable<TelaModulo> get todasAsTelas sync* {
    yield inicio;
    for (final g in grupos) {
      yield* g.telas;
    }
  }
}

/// Cargos dos servidores. Definem o que cada pessoa vê.
enum Cargo {
  prefeito('Prefeito(a)'),
  secretario('Secretário(a)'),
  equipeSecretaria('Equipe da Secretaria'),
  diretor('Diretor(a) de escola'),
  coordenador('Coordenador(a) pedagógico(a)'),
  secretarioEscolar('Secretário(a) escolar'),
  professor('Professor(a) da turma'),
  professorAee('Professor(a) de AEE'),
  profissionalApoio('Profissional de apoio'),
  nutricionista('Nutricionista'),
  administrador('Administrador do sistema'),

  // Empresas privadas
  diretoria('Diretoria'),
  gerente('Gerente administrativo'),
  comprador('Comprador(a)'),
  almoxarife('Almoxarife'),
  analistaFinanceiro('Analista financeiro'),
  analistaRh('Analista de RH'),
  tecnicoManutencao('Técnico de manutenção'),
  motorista('Motorista'),
  operacional('Equipe operacional');

  const Cargo(this.rotulo);
  final String rotulo;
}

/// Uma ação que a placa física abre (ex.: "Entrada de material"). O módulo que
/// oferece a ação diz para qual tela ir, com o local e a prateleira da placa.
@immutable
class AcaoPlaca {
  const AcaoPlaca({required this.id, required this.rotulo, required this.descricao, required this.icone, required this.prefixo, required this.rota});

  /// Único em toda a plataforma (ex.: "estoque.entrada").
  final String id;
  final String rotulo;

  /// O que a pessoa vai fazer ao ler a placa.
  final String descricao;
  final IconData icone;

  /// Começo do código da placa (EST, MAN, VEI).
  final String prefixo;

  /// Tela que abre: recebe o local, a prateleira (pode ser nula) e o código da placa.
  final String Function(String local, String? endereco, String placa) rota;
}
