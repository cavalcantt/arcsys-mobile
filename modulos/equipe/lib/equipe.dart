/// Módulo Equipe e acessos: cadastro de profissionais, quem vê o quê e os
/// dados da empresa (logo, nome e contatos).
/// O cargo dá o acesso padrão de cada tela; a pessoa pode ter exceções.
/// O app liga as telas de todos os módulos em [telasDoPortalProvider].
library;

import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';

import 'src/telas/acessos_tela.dart';
import 'src/telas/empresa_tela.dart';
import 'src/telas/empresas_nucleo_tela.dart';
import 'src/telas/profissionais_tela.dart';

export 'src/dados/banco_nucleo.dart' show BancoNucleo, bancoNucleoAtivoProvider, bancoNucleoProvider, profissionaisDoBanco, regrasTelasDoBanco;
export 'src/dados/providers.dart';
export 'src/dominio/equipe.dart';
export 'src/telas/empresa_tela.dart' show EmpresaTela;
export 'src/telas/empresas_nucleo_tela.dart' show EmpresasNucleoTela;
export 'src/telas/formulario_profissional.dart' show abrirProfissional;

const _gestao = {Cargo.diretoria, Cargo.gerente, Cargo.administrador};

final moduloEquipe = DefinicaoModulo(
  id: ModuloId.equipe,
  inicio: TelaModulo(
    caminho: '/equipe',
    titulo: 'Profissionais',
    descricao: 'Quem usa o sistema e o cargo',
    icone: Icons.groups_outlined,
    cargos: _gestao,
    construir: (_) => const ProfissionaisTela(),
  ),
  grupos: [
    GrupoTelas('Grupo', [
      TelaModulo(
        caminho: '/equipe/empresa',
        titulo: 'Dados do grupo',
        descricao: 'Logo, nome, CNPJ e contatos',
        icone: Icons.storefront_outlined,
        cargos: _gestao,
        construir: (_) => const EmpresaTela(),
      ),
    ]),
    GrupoTelas('Empresas e filiais', [
      TelaModulo(
        caminho: '/equipe/empresas',
        titulo: 'Empresas e filiais',
        descricao: 'Empresas do grupo e suas filiais',
        icone: Icons.business_outlined,
        cargos: _gestao,
        construir: (_) => const EmpresasNucleoTela(),
      ),
    ]),
    GrupoTelas('Acessos', [
      TelaModulo(
        caminho: '/equipe/acessos',
        titulo: 'Quem vê o quê',
        descricao: 'O acesso de cada cargo a cada tela',
        icone: Icons.admin_panel_settings_outlined,
        cargos: _gestao,
        construir: (_) => const AcessosTela(),
      ),
    ]),
  ],
);
