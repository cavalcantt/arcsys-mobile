import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'modulo.dart';

/// Nome antigo, mantido para o código da Educação e do portal da prefeitura.
typedef Municipio = Organizacao;

/// Quem usa a plataforma: uma prefeitura ou uma empresa privada. Cada uma tem a
/// sua configuração (nome, cor, brasão ou logo) e o seu contrato (quais
/// módulos estão liberados).
@immutable
class Organizacao {
  const Organizacao({
    required this.nome,
    required this.uf,
    required this.modulosContratados,
    this.corPrincipal = const Color(0xFF4F5BD5),
    this.brasao,
    this.tipo = TipoOrganizacao.prefeitura,
    this.cidade,
    this.ramo,
    this.razaoSocial,
    this.cnpj,
    this.telefone,
    this.email,
    this.endereco,
    this.logo,
  });

  /// Dados do cadastro da empresa (aparecem nos documentos e nas cotações).
  final String? razaoSocial;
  final String? cnpj;
  final String? telefone;
  final String? email;
  final String? endereco;

  /// Logo enviado no cadastro da empresa. Quando existe, vale mais que o [brasao].
  final Uint8List? logo;

  bool get temMarca => logo != null || brasao != null;

  Organizacao copyWith({
    String? nome,
    String? cidade,
    String? uf,
    String? ramo,
    String? razaoSocial,
    String? cnpj,
    String? telefone,
    String? email,
    String? endereco,
    Uint8List? logo,
    bool tirarLogo = false,
    Color? corPrincipal,
    Set<ModuloId>? modulosContratados,
  }) => Organizacao(
    nome: nome ?? this.nome,
    uf: uf ?? this.uf,
    modulosContratados: modulosContratados ?? this.modulosContratados,
    corPrincipal: corPrincipal ?? this.corPrincipal,
    brasao: tirarLogo ? null : brasao,
    tipo: tipo,
    cidade: cidade ?? this.cidade,
    ramo: ramo ?? this.ramo,
    razaoSocial: razaoSocial ?? this.razaoSocial,
    cnpj: cnpj ?? this.cnpj,
    telefone: telefone ?? this.telefone,
    email: email ?? this.email,
    endereco: endereco ?? this.endereco,
    logo: tirarLogo ? null : (logo ?? this.logo),
  );

  final TipoOrganizacao tipo;

  /// Cidade da empresa (na prefeitura, a cidade é o próprio [nome]).
  final String? cidade;

  /// Ramo da empresa, usado nos textos de ajuda (ex.: "Serviços funerários").
  final String? ramo;

  bool get ehEmpresa => tipo == TipoOrganizacao.empresa;

  final String nome;
  final String uf;

  /// Módulos que a prefeitura contratou. Os outros aparecem no menu como
  /// "disponível para contratar", sem abrir.
  final Set<ModuloId> modulosContratados;

  final Color corPrincipal;

  /// Caminho do brasão em assets (opcional).
  final String? brasao;

  String get nomeCompleto => ehEmpresa ? nome : 'Prefeitura de $nome';
  String get cidadeUf => '${cidade ?? nome} / $uf';

  bool contratou(ModuloId id) => modulosContratados.contains(id);
}
