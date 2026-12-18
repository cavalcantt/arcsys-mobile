import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

/// Empresas que usam o portal. O build escolhe pela variável `EMPRESA`:
/// `flutter run -d chrome --dart-define=EMPRESA=cardassi`.
const _empresas = {
  'cardassi': Organizacao(
    nome: 'Cardassi',
    uf: 'SP',
    cidade: 'Araçatuba',
    ramo: 'Serviços funerários',
    tipo: TipoOrganizacao.empresa,
    corPrincipal: Color(0xFF002B6D),
    brasao: 'assets/marca/cardassi.png',
    // 18/12/2026: os mesmos módulos contratados no banco (nucleo.grupos_empresa_modulos)
    modulosContratados: {ModuloId.almoxarifado, ModuloId.compras, ModuloId.identificacao, ModuloId.patrimonio, ModuloId.servicos, ModuloId.frota, ModuloId.equipe},
  ),
  'demonstracao': Organizacao(
    nome: 'Empresa Demonstração',
    uf: 'SP',
    cidade: 'Araçatuba',
    ramo: 'Serviços',
    tipo: TipoOrganizacao.empresa,
    corPrincipal: Color(0xFF3F51C8),
    modulosContratados: {ModuloId.almoxarifado, ModuloId.compras, ModuloId.equipe},
  ),
};

const _escolhida = String.fromEnvironment('EMPRESA', defaultValue: 'cardassi');

/// Dados de fábrica; o cadastro da empresa (Equipe › Dados da empresa) passa por cima.
final organizacaoAtual = _empresas[_escolhida] ?? _empresas['cardassi']!;
