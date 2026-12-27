import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dominio/codigos.dart';
import '../dominio/empresas.dart';

/// Demonstração: os nomes das 6 cidades e a lista dos 23 CNPJs ainda vêm da
/// Cardassi. Até lá, as filiais têm número e as empresas são exemplos.
const _pontos = ['Araçatuba (central)', 'Filial 1', 'Filial 2', 'Filial 3', 'Filial 4', 'Filial 5', 'Filial 6'];

const _empresas = [
  EmpresaGrupo(codigo: 'E01', nome: 'Funerária Cardassi', cnpj: '00.000.001/0001-01', ramo: RamoEmpresa.funeraria, pontoApoio: 'Araçatuba (central)'),
  EmpresaGrupo(codigo: 'E02', nome: 'Crematório Cardassi', cnpj: '00.000.002/0001-02', ramo: RamoEmpresa.crematorio, pontoApoio: 'Araçatuba (central)'),
  EmpresaGrupo(codigo: 'E03', nome: 'Clínica de Especialidades', cnpj: '00.000.003/0001-03', ramo: RamoEmpresa.clinica, pontoApoio: 'Araçatuba (central)'),
  EmpresaGrupo(codigo: 'E04', nome: 'Clínica Odontológica', cnpj: '00.000.004/0001-04', ramo: RamoEmpresa.odontologia, pontoApoio: 'Araçatuba (central)'),
  EmpresaGrupo(codigo: 'E05', nome: 'Cardassi Planos', cnpj: '00.000.005/0001-05', ramo: RamoEmpresa.planos, pontoApoio: 'Araçatuba (central)'),
  EmpresaGrupo(codigo: 'E06', nome: 'Funerária Filial 1', cnpj: '00.000.006/0001-06', ramo: RamoEmpresa.funeraria, pontoApoio: 'Filial 1'),
  EmpresaGrupo(codigo: 'E07', nome: 'Funerária Filial 2', cnpj: '00.000.007/0001-07', ramo: RamoEmpresa.funeraria, pontoApoio: 'Filial 2'),
  EmpresaGrupo(codigo: 'E08', nome: 'Clínica Filial 2', cnpj: '00.000.008/0001-08', ramo: RamoEmpresa.clinica, pontoApoio: 'Filial 2'),
  EmpresaGrupo(codigo: 'E09', nome: 'Funerária Filial 3', cnpj: '00.000.009/0001-09', ramo: RamoEmpresa.funeraria, pontoApoio: 'Filial 3'),
  EmpresaGrupo(codigo: 'E10', nome: 'Funerária Filial 4', cnpj: '00.000.010/0001-10', ramo: RamoEmpresa.funeraria, pontoApoio: 'Filial 4'),
  EmpresaGrupo(codigo: 'E11', nome: 'Funerária Filial 5', cnpj: '00.000.011/0001-11', ramo: RamoEmpresa.funeraria, pontoApoio: 'Filial 5'),
  EmpresaGrupo(codigo: 'E12', nome: 'Funerária Filial 6', cnpj: '00.000.012/0001-12', ramo: RamoEmpresa.funeraria, pontoApoio: 'Filial 6'),
];

const _pessoas = [
  PessoaGrupo(codigo: 'P001', nome: 'Carlos Henrique', empresa: 'E01', setor: 'OPE', funcao: 'Agente funerário'),
  PessoaGrupo(codigo: 'P002', nome: 'Juliana Prado', empresa: 'E01', setor: 'PRP', funcao: 'Tanatopraxista'),
  PessoaGrupo(codigo: 'P003', nome: 'Marta Ribeiro', empresa: 'E01', setor: 'CER', funcao: 'Cerimonialista'),
  PessoaGrupo(codigo: 'P004', nome: 'Rogério Lima', empresa: 'E02', setor: 'CRM', funcao: 'Operador do crematório'),
  PessoaGrupo(codigo: 'P005', nome: 'Antônio Faria', empresa: 'E01', setor: 'FRT', funcao: 'Motorista'),
  PessoaGrupo(codigo: 'P006', nome: 'Dra. Camila Souza', empresa: 'E04', setor: 'ADM', funcao: 'Dentista'),
  PessoaGrupo(codigo: 'P007', nome: 'Dr. Paulo Mendes', empresa: 'E03', setor: 'ADM', funcao: 'Médico'),
  PessoaGrupo(codigo: 'P008', nome: 'Fernanda Alves', empresa: 'E05', setor: 'COM', funcao: 'Vendas de planos'),
  PessoaGrupo(codigo: 'P009', nome: 'Luana Teixeira', empresa: 'E03', setor: 'ADM', funcao: 'Recepção da clínica'),
  PessoaGrupo(codigo: 'P010', nome: 'Diego Martins', empresa: 'E06', setor: 'OPE', funcao: 'Agente funerário · Filial 1'),
];

final empresasGrupoProvider = NotifierProvider<EmpresasGrupoNotifier, GrupoEmpresas>(EmpresasGrupoNotifier.new);

class EmpresasGrupoNotifier extends Notifier<GrupoEmpresas> {
  @override
  GrupoEmpresas build() => const GrupoEmpresas(pontosApoio: _pontos, empresas: _empresas, pessoas: _pessoas);

  /// Troca tudo pelo que veio do banco.
  void substituir(GrupoEmpresas g) => state = g;

  /// Cria ou renomeia uma filial vinculada opcionalmente a uma empresa.
  void salvarFilial(String? nomeAtual, String nomeNovo, {String? empresaCodigo}) {
    final limpo = nomeNovo.trim();
    if (limpo.length < 2) throw ArgumentError('Informe o nome da filial.');
    if (state.pontosApoio.any((p) => p != nomeAtual && p.toLowerCase() == limpo.toLowerCase())) {
      throw ArgumentError('Já existe uma filial com esse nome.');
    }
    if (nomeAtual != null && state.pontosApoio.contains(nomeAtual)) {
      state = state.copyWith(
        pontosApoio: [for (final p in state.pontosApoio) p == nomeAtual ? limpo : p],
        empresas: [
          for (final e in state.empresas)
            if (e.pontoApoio == nomeAtual)
              e.copyWith(pontoApoio: limpo)
            else if (empresaCodigo != null && e.codigo == empresaCodigo && e.pontoApoio.isEmpty)
              e.copyWith(pontoApoio: limpo)
            else
              e,
        ],
      );
    } else {
      state = state.copyWith(
        pontosApoio: [...state.pontosApoio, limpo],
        empresas: empresaCodigo == null
            ? state.empresas
            : [for (final e in state.empresas) if (e.codigo == empresaCodigo && e.pontoApoio.isEmpty) e.copyWith(pontoApoio: limpo) else e],
      );
    }
  }

  /// Remove uma filial da lista e limpa referências nas empresas.
  void excluirFilial(String nome) {
    state = state.copyWith(
      pontosApoio: [for (final p in state.pontosApoio) if (p != nome) p],
      empresas: [for (final e in state.empresas) e.pontoApoio == nome ? e.copyWith(pontoApoio: '') : e],
    );
  }

  /// Nova ou alterada. Nome e CNPJ válido obrigatórios; CNPJ sem repetir.
  void salvar(EmpresaGrupo e) {
    if (e.nome.trim().length < 3) throw ArgumentError('Informe o nome da empresa.');
    final cnpj = e.cnpj.replaceAll(RegExp(r'\D'), '');
    if (cnpj.length != 14) throw ArgumentError('O CNPJ tem 14 números.');
    if (!RegrasCadastro.cnpjValido(cnpj)) throw ArgumentError('CNPJ inválido.');
    if (e.pontoApoio.isNotEmpty && state.pontosApoio.isNotEmpty && !state.pontosApoio.contains(e.pontoApoio)) throw ArgumentError('Escolha uma filial válida.');
    if (state.empresas.any((o) => o.codigo != e.codigo && o.cnpj.replaceAll(RegExp(r'\D'), '') == cnpj)) throw ArgumentError('Já existe uma empresa com esse CNPJ.');
    final existe = state.empresas.any((o) => o.codigo == e.codigo);
    state = state.copyWith(empresas: existe ? [for (final o in state.empresas) o.codigo == e.codigo ? e : o] : [...state.empresas, e]);
  }

  /// Nova ou alterada. Nome completo e empresa obrigatórios.
  PessoaGrupo salvarPessoa(PessoaGrupo p) {
    if (p.nome.trim().length < 5 || !p.nome.trim().contains(' ')) throw ArgumentError('Informe nome e sobrenome.');
    if (state.empresa(p.empresa) == null) throw ArgumentError('Escolha a empresa (CNPJ).');
    final limpa = p.copyWith(nome: p.nome.trim());
    final existe = state.pessoas.any((o) => o.codigo == p.codigo);
    state = state.copyWith(pessoas: existe ? [for (final o in state.pessoas) o.codigo == p.codigo ? limpa : o] : [...state.pessoas, limpa]);
    return limpa;
  }

  String proximaPessoa() {
    var maior = 0;
    for (final p in state.pessoas) {
      final n = int.tryParse(p.codigo.substring(1)) ?? 0;
      if (n > maior) maior = n;
    }
    return 'P${(maior + 1).toString().padLeft(3, '0')}';
  }

  String proximoCodigo() {
    var maior = 0;
    for (final e in state.empresas) {
      final n = int.tryParse(e.codigo.replaceAll(RegExp(r'\D'), '')) ?? 0;
      if (n > maior) maior = n;
    }
    return 'E${(maior + 1).toString().padLeft(2, '0')}';
  }
}
