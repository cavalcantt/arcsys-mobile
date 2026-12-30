import 'package:flutter/foundation.dart';

/// Ramo de uma empresa do grupo. Muda pouco: serve para filtrar e para os
/// relatórios de consumo e de patrimônio por ramo.
enum RamoEmpresa {
  funeraria('Funerária'),
  crematorio('Crematório'),
  clinica('Clínica de especialidades'),
  odontologia('Clínica odontológica'),
  planos('Planos de assistência'),
  administracao('Administração'),
  outro('Outro');

  const RamoEmpresa(this.rotulo);
  final String rotulo;
}

/// Uma empresa (CNPJ) do grupo. Todo consumo, compra e bem do patrimônio diz
/// de qual empresa é, para saber quanto cada uma gastou e o que cada uma tem.
/// [pontoApoio] é a filial que atende a empresa (onde fica o estoque dela).
@immutable
class EmpresaGrupo {
  const EmpresaGrupo({
    required this.codigo,
    required this.nome,
    this.razaoSocial,
    required this.cnpj,
    required this.ramo,
    this.endereco,
    required this.pontoApoio,
    this.ativo = true,
  });

  final String codigo;
  final String nome;
  final String? razaoSocial;
  final String cnpj;
  final RamoEmpresa ramo;
  final String? endereco;
  final String pontoApoio;
  final bool ativo;

  String get rotulo => '$nome · $cnpj';

  EmpresaGrupo copyWith({
    String? nome,
    String? razaoSocial,
    String? cnpj,
    RamoEmpresa? ramo,
    String? endereco,
    String? pontoApoio,
    bool? ativo,
  }) => EmpresaGrupo(
    codigo: codigo,
    nome: nome ?? this.nome,
    razaoSocial: razaoSocial ?? this.razaoSocial,
    cnpj: cnpj ?? this.cnpj,
    ramo: ramo ?? this.ramo,
    endereco: endereco ?? this.endereco,
    pontoApoio: pontoApoio ?? this.pontoApoio,
    ativo: ativo ?? this.ativo,
  );
}

/// Pessoa que retira material no almoxarifado (não precisa ter login).
/// Ela se identifica no balcão pelo crachá com QR ([qr]) ou procurando o
/// nome na lista; a empresa (CNPJ) vem do cadastro dela.
@immutable
class PessoaGrupo {
  const PessoaGrupo({required this.codigo, required this.nome, required this.empresa, this.setor, this.funcao, this.ativo = true});

  /// P001, P002...
  final String codigo;
  final String nome;

  /// Código da empresa (CNPJ) onde trabalha.
  final String empresa;

  /// Setor ou centro de custo para onde vai o consumo (código do cadastro).
  final String? setor;
  final String? funcao;
  final bool ativo;

  /// O que vai no QR do crachá e do app.
  String get qr {
    final norm = codigoDoTexto(codigo);
    return 'PES:${norm ?? codigo}';
  }

  /// Acha o código da pessoa no que foi lido: "PES:P001", "PES:1", "p001" ou "1".
  static String? codigoDoTexto(String texto) {
    final t = texto.trim().toUpperCase();
    final m = RegExp(r'^(?:PES[:\s-]*)?P?0*(\d+)$').firstMatch(t);
    if (m == null) return null;
    final n = int.parse(m.group(1)!);
    return n == 0 ? null : 'P${n.toString().padLeft(3, '0')}';
  }

  /// Número inteiro do código (ex.: "P001" -> 1, "1" -> 1, "PES:P015" -> 15).
  static int? numeroDoCodigo(String texto) {
    final t = texto.trim().toUpperCase();
    final m = RegExp(r'^(?:PES[:\s-]*)?P?0*(\d+)$').firstMatch(t);
    if (m == null) return null;
    final n = int.parse(m.group(1)!);
    return n == 0 ? null : n;
  }

  PessoaGrupo copyWith({String? nome, String? empresa, String? setor, String? funcao, bool? ativo}) =>
      PessoaGrupo(codigo: codigo, nome: nome ?? this.nome, empresa: empresa ?? this.empresa, setor: setor ?? this.setor, funcao: funcao ?? this.funcao, ativo: ativo ?? this.ativo);
}

/// Pontos de apoio (filiais), empresas e pessoas do grupo.
@immutable
class GrupoEmpresas {
  const GrupoEmpresas({required this.pontosApoio, required this.empresas, this.pessoas = const []});

  /// Nomes das filiais; a primeira é a central.
  final List<String> pontosApoio;
  final List<EmpresaGrupo> empresas;
  final List<PessoaGrupo> pessoas;

  PessoaGrupo? pessoa(String codigo) {
    for (final p in pessoas) {
      if (p.codigo == codigo) return p;
    }
    final alvoNum = PessoaGrupo.numeroDoCodigo(codigo);
    if (alvoNum != null) {
      for (final p in pessoas) {
        if (PessoaGrupo.numeroDoCodigo(p.codigo) == alvoNum) return p;
      }
    }
    return null;
  }

  List<PessoaGrupo> get pessoasAtivas => [for (final p in pessoas) if (p.ativo) p];

  GrupoEmpresas copyWith({List<String>? pontosApoio, List<EmpresaGrupo>? empresas, List<PessoaGrupo>? pessoas}) =>
      GrupoEmpresas(pontosApoio: pontosApoio ?? this.pontosApoio, empresas: empresas ?? this.empresas, pessoas: pessoas ?? this.pessoas);

  String get central => pontosApoio.isEmpty ? '' : pontosApoio.first;

  EmpresaGrupo? empresa(String codigo) {
    for (final e in empresas) {
      if (e.codigo == codigo) return e;
    }
    return null;
  }

  List<EmpresaGrupo> doPonto(String ponto) => [for (final e in empresas) if (e.pontoApoio == ponto && e.ativo) e];

  List<EmpresaGrupo> get ativas => [for (final e in empresas) if (e.ativo) e];
}
