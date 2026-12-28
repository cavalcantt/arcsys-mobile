import 'package:flutter/material.dart';
import 'package:nucleo_ui/nucleo_ui.dart' show FormaVolume;

/// Grupo de itens. O [prefixo] forma o código (URN-001, TAN-014).
@immutable
class CategoriaItem {
  const CategoriaItem({required this.prefixo, required this.nome, required this.icone, this.codigo, this.descricao, this.ativo = true, this.forma = FormaVolume.caixa, this.patrimonial = false});

  /// Código numérico simples vindo do banco (1, 2, 3...).
  final String? codigo;
  final String prefixo;
  final String nome;
  final IconData icone;

  /// O que entra nesta categoria (ajuda quem cadastra a escolher certo).
  final String? descricao;
  final bool ativo;

  /// Como os itens aparecem nas prateleiras do mapa 3D.
  final FormaVolume forma;

  /// Bem durável (cadeira, ar-condicionado, computador): quando o Compras
  /// recebe, cada unidade vai para o Patrimônio esperar o número e a plaqueta.
  final bool patrimonial;

  @override
  bool operator ==(Object other) => other is CategoriaItem && other.prefixo == prefixo;

  @override
  int get hashCode => prefixo.hashCode;
}

/// Como o item é controlado no estoque.
enum ControleItem {
  /// Só a quantidade (copos, papel).
  quantidade('Só quantidade'),

  /// Lote e validade: sai sempre o que vence primeiro (fluidos, flores).
  loteValidade('Lote e validade'),

  /// Cada unidade tem número próprio (urnas): sabe-se qual foi para qual atendimento.
  serie('Número de série');

  const ControleItem(this.rotulo);
  final String rotulo;
}

/// Item que a empresa compra, guarda ou consome. Todo item tem **código e
/// descrição**. O código é um número sequencial (1, 2, 3...) dado pelo sistema;
/// o código que a empresa já usava fica em [referencia].
@immutable
class ItemCadastro {
  const ItemCadastro({
    required this.codigo,
    required this.descricao,
    required this.categoria,
    required this.unidade,
    this.controle = ControleItem.quantidade,
    this.custoReferencia = 0,
    this.minimo = 0,
    this.maximo = 0,
    this.fornecedores = const [],
    this.codigoBarras,
    this.observacao,
    this.ativo = true,
    this.referencia,
    this.forma,
    this.familia,
  });

  /// Código da família (subcategoria, ex.: Escritório › Canetas), quando tem.
  final String? familia;

  /// Número sequencial, guardado como texto de dígitos (no banco, inteiro).
  final String codigo;

  /// Código antigo ou do fornecedor (opcional).
  final String? referencia;

  int get numero => int.tryParse(codigo) ?? 0;
  final String descricao;
  final CategoriaItem categoria;

  /// un, cx, pct, L, kg.
  final String unidade;
  final ControleItem controle;

  /// Preço da última compra (o custo médio de verdade sai do estoque).
  final double custoReferencia;

  /// Estoque mínimo e máximo da empresa toda.
  final double minimo;
  final double maximo;

  /// Códigos dos fornecedores habituais.
  final List<String> fornecedores;
  final String? codigoBarras;
  final String? observacao;
  final bool ativo;

  /// Forma própria no mapa 3D (nulo = a da categoria).
  final FormaVolume? forma;

  /// Como o item aparece na prateleira do mapa.
  FormaVolume get formaNoMapa => forma ?? categoria.forma;

  String get rotulo => '$codigo · $descricao';

  ItemCadastro copyWith({
    String? descricao,
    CategoriaItem? categoria,
    String? unidade,
    ControleItem? controle,
    double? custoReferencia,
    double? minimo,
    double? maximo,
    List<String>? fornecedores,
    String? codigoBarras,
    String? observacao,
    bool? ativo,
    String? referencia,
    FormaVolume? forma,
    String? familia,
  }) => ItemCadastro(
    codigo: codigo,
    familia: familia ?? this.familia,
    descricao: descricao ?? this.descricao,
    categoria: categoria ?? this.categoria,
    unidade: unidade ?? this.unidade,
    controle: controle ?? this.controle,
    custoReferencia: custoReferencia ?? this.custoReferencia,
    minimo: minimo ?? this.minimo,
    maximo: maximo ?? this.maximo,
    fornecedores: fornecedores ?? this.fornecedores,
    codigoBarras: codigoBarras ?? this.codigoBarras,
    observacao: observacao ?? this.observacao,
    ativo: ativo ?? this.ativo,
    referencia: referencia ?? this.referencia,
    forma: forma ?? this.forma,
  );
}

/// Unidade de medida (un, cx, L, kg). [fracionada] = aceita quantidade quebrada (1,5 L).
@immutable
class UnidadeMedida {
  const UnidadeMedida({required this.sigla, required this.nome, this.fracionada = false, this.ativo = true});
  final String sigla;
  final String nome;
  final bool fracionada;
  final bool ativo;

  String get rotulo => '$sigla · $nome';
}

/// Empresa que vende para a organização.
@immutable
class Fornecedor {
  const Fornecedor({
    required this.codigo,
    required this.razaoSocial,
    required this.nomeFantasia,
    required this.cnpj,
    required this.cidade,
    required this.categorias,
    required this.prazoEntregaDias,
    required this.pontualidade,
    this.contato,
    this.telefone,
    this.email,
  });

  final String codigo;
  final String razaoSocial;
  final String nomeFantasia;
  final String cnpj;
  final String cidade;

  /// Prefixos das categorias que ele fornece.
  final Set<String> categorias;
  final int prazoEntregaDias;

  /// Fração das entregas que chegaram no prazo (0 a 1).
  final double pontualidade;
  final String? contato;

  /// WhatsApp do fornecedor (com DDD). A cotação e o pedido saem para este número.
  final String? telefone;

  /// E-mail para cotação e pedido, quando o fornecedor prefere por e-mail.
  final String? email;

  bool get temWhatsApp => (telefone ?? '').trim().isNotEmpty;
  bool get temEmail => (email ?? '').contains('@');

  String get rotulo => '$codigo · $nomeFantasia';

  Fornecedor comTelefone(String telefone) => comContatos(telefone: telefone);

  Fornecedor comContatos({String? telefone, String? email, String? contato}) => Fornecedor(
    codigo: codigo,
    razaoSocial: razaoSocial,
    nomeFantasia: nomeFantasia,
    cnpj: cnpj,
    cidade: cidade,
    categorias: categorias,
    prazoEntregaDias: prazoEntregaDias,
    pontualidade: pontualidade,
    contato: contato ?? this.contato,
    telefone: telefone ?? this.telefone,
    email: email ?? this.email,
  );
}

/// Tipo do local de estoque (genérico: serve empresa e prefeitura).
enum TipoLocal {
  almoxarifado('Almoxarifado', Icons.warehouse_outlined),
  deposito('Depósito', Icons.inventory_outlined),
  consumo('Ponto de consumo', Icons.meeting_room_outlined),
  unidade('Unidade ou filial', Icons.apartment_outlined),
  veiculo('Veículo', Icons.local_shipping_outlined);

  const TipoLocal(this.rotulo, this.icone);
  final String rotulo;
  final IconData icone;
}

/// Estoque (nível 1): o lugar onde fica o material. Ele diz quais
/// categorias guarda (nível 2: Alimentícia, Pneus, Plantas) e, se tiver,
/// as prateleiras (corredor × nível) do mapa. Os itens são o nível 3.
@immutable
class LocalEstoque {
  const LocalEstoque({required this.codigo, required this.nome, required this.tipo, this.corredores = const [], this.niveis = 0, this.ativo = true, this.categorias = const {}, this.filial});

  final String codigo;
  final String nome;
  final TipoLocal tipo;

  /// Nome da filial dona do local (quando houver mais de uma filial).
  final String? filial;

  /// Letras dos corredores (A, B, C). Vazio = local sem prateleiras.
  final List<String> corredores;

  /// Quantos níveis cada corredor tem.
  final int niveis;

  final bool ativo;

  /// Prefixos das categorias que este estoque guarda. Vazio = qualquer uma.
  final Set<String> categorias;

  bool guarda(CategoriaItem c) => categorias.isEmpty || categorias.contains(c.prefixo);

  bool get temPrateleiras => corredores.isNotEmpty && niveis > 0;

  /// Endereços possíveis (A-1, A-2... B-1...).
  List<String> get enderecos => [
    for (final c in corredores)
      for (var n = 1; n <= niveis; n++) '$c-$n',
  ];

  LocalEstoque copyWith({String? nome, TipoLocal? tipo, List<String>? corredores, int? niveis, bool? ativo, Set<String>? categorias, String? filial}) => LocalEstoque(
    codigo: codigo,
    nome: nome ?? this.nome,
    tipo: tipo ?? this.tipo,
    corredores: corredores ?? this.corredores,
    niveis: niveis ?? this.niveis,
    ativo: ativo ?? this.ativo,
    categorias: categorias ?? this.categorias,
    filial: filial ?? this.filial,
  );
  String get rotulo => '$codigo · $nome';
}

/// Setor que pede material e para onde o gasto é lançado (centro de custo).
@immutable
class Setor {
  const Setor({required this.codigo, required this.nome, this.responsavel, this.ativo = true});
  final String codigo;
  final String nome;
  final String? responsavel;
  final bool ativo;

  String get rotulo => '$codigo · $nome';
}
