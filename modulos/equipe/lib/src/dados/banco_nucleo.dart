// Liga o Núcleo (equipe, acessos, empresas, filiais e dados da organização) ao Supabase.
// ignore_for_file: argument_type_not_assignable
import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../dominio/equipe.dart';
import 'providers.dart';

typedef LinhaNucleo = Map<String, dynamic>;

final bancoNucleoAtivoProvider = NotifierProvider<BancoNucleoAtivoNotifier, bool>(BancoNucleoAtivoNotifier.new);

class BancoNucleoAtivoNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void definir(bool v) => state = v;
}

final bancoNucleoProvider = Provider<BancoNucleo>(BancoNucleo.new);

Cargo _cargoPorPerfil(String perfil) => Cargo.values.firstWhere((c) => c.name == perfil, orElse: () => Cargo.operacional);
RamoEmpresa _ramoPorNome(Object? nome) => RamoEmpresa.values.firstWhere((r) => r.name == '$nome', orElse: () => RamoEmpresa.outro);
int? _num(String? v) => v != null && RegExp(r'^\d+$').hasMatch(v) ? int.parse(v) : null;

/// Converte regras de telas vindas de `nucleo.telas` para o mapa [RegrasCargo].
RegrasCargo regrasTelasDoBanco(List<LinhaNucleo> linhas) {
  final mapa = <String, Set<Cargo>>{};
  for (final l in linhas) {
    final rota = '${l['rota'] ?? ''}'.trim();
    if (rota.isEmpty) continue;
    final perfis = (l['perfis'] as List? ?? const []).map((p) => _cargoPorPerfil('$p')).toSet();
    mapa[rota] = perfis;
  }
  return mapa;
}

/// Converte `nucleo.funcionarios` + `nucleo.cargos` + `nucleo.funcionarios_telas` em [Profissional].
List<Profissional> profissionaisDoBanco({
  required List<LinhaNucleo> funcionarios,
  required List<LinhaNucleo> cargos,
  required List<LinhaNucleo> excecoes,
  required Set<ModuloId> contratados,
}) {
  final perfilCargo = <int, String>{for (final c in cargos) c['cod_cargo'] as int: '${c['perfil']}'};
  final extrasPorFunc = <int, Set<String>>{};
  final ocultasPorFunc = <int, Set<String>>{};
  for (final ex in excecoes) {
    final cod = ex['cod_funcionario'] as int?;
    final rota = '${ex['rota'] ?? ''}'.trim();
    if (cod == null || rota.isEmpty) continue;
    if (ex['liberada'] == true) {
      extrasPorFunc.putIfAbsent(cod, () => <String>{}).add(rota);
    } else {
      ocultasPorFunc.putIfAbsent(cod, () => <String>{}).add(rota);
    }
  }
  return [
    for (final f in funcionarios)
      () {
        final cod = f['cod_funcionario'] as int;
        final perfil = perfilCargo[f['cod_cargo']] ?? 'operacional';
        return Profissional(
          codigo: '$cod',
          nome: '${f['nome'] ?? ''}',
          cargo: _cargoPorPerfil(perfil),
          modulos: {...contratados},
          email: f['email'] as String?,
          telefone: f['telefone'] as String?,
          setor: f['cod_setor'] == null ? null : '${f['cod_setor']}',
          ativo: f['ativo'] != false,
          telasExtras: extrasPorFunc[cod] ?? const {},
          telasOcultas: ocultasPorFunc[cod] ?? const {},
        );
      }(),
  ];
}

class BancoNucleo {
  BancoNucleo(this.ref);
  final Ref ref;

  SupabaseClient get _sb => Supabase.instance.client;
  int? _grupo;
  Set<ModuloId> _contratados = const {};
  final _filialPorNome = <String, int>{};
  final _empresaDaFilial = <String, String>{};
  final _ativoFilial = <String, bool>{};
  final _detalhesFilial = <String, ({String? razaoSocial, String? cnpj, String? endereco})>{};
  final _cargoPorPerfil = <String, int>{};
  final _funcionariosExistentes = <int>{};
  int? _primeiraEmpresaAtiva;
  Future<void> _fila = Future.value();
  int _pendentes = 0;
  RealtimeChannel? _canal;
  Timer? _espera;
  Future<void>? _recarregando;

  bool get ativo => ref.read(bancoNucleoAtivoProvider);

  Future<void> iniciar(int grupo, {required Set<ModuloId> contratados}) async {
    _grupo = grupo;
    _contratados = {...contratados};
    ref.read(bancoNucleoAtivoProvider.notifier).definir(true);
    await recarregar();
    _ouvir(grupo);
  }

  void desligar() {
    _espera?.cancel();
    unawaited(_canal?.unsubscribe());
    _canal = null;
    _grupo = null;
    _contratados = const {};
    _filialPorNome.clear();
    _cargoPorPerfil.clear();
    _funcionariosExistentes.clear();
    _primeiraEmpresaAtiva = null;
    ref.read(bancoNucleoAtivoProvider.notifier).definir(false);
  }

  void _enfileirar(Future<void> Function() acao) {
    if (!ativo) return;
    _pendentes++;
    _fila = _fila
        .then((_) => acao())
        .catchError((Object e) {
          debugPrint('BancoNucleo erro: $e');
        })
        .whenComplete(() {
          _pendentes--;
          if (_pendentes == 0 && ativo) {
            _espera?.cancel();
            _espera = Timer(const Duration(milliseconds: 250), () => unawaited(recarregar()));
          }
        });
  }

  Future<List<LinhaNucleo>> _tudo(String tabela, {String colunas = '*', String? ordem}) async {
    final g = _grupo;
    if (g == null) return const [];
    final r = <LinhaNucleo>[];
    for (var de = 0; ; de += 1000) {
      final q = _sb.schema('nucleo').from(tabela).select(colunas).eq('cod_grupo_empresa', g);
      final pagina = await (ordem == null ? q.range(de, de + 999) : q.order(ordem).range(de, de + 999));
      r.addAll(pagina.cast<LinhaNucleo>());
      if (pagina.length < 1000) return r;
    }
  }

  Future<void> recarregar() {
    if (!ativo || _grupo == null) return Future.value();
    return _recarregando ??= _carregar().whenComplete(() => _recarregando = null);
  }

  Future<void> _carregar() async {
    final g = _grupo;
    if (g == null) return;
    final grupoRow = await _sb.schema('nucleo').from('grupos_empresa').select('descricao, razao_social, cnpj, ramo, cidade, uf, telefone, email, endereco').eq('cod_grupo_empresa', g).maybeSingle();
    final [filiais, empresas, cargos, funcs, excecoes, telas] = await Future.wait<List<LinhaNucleo>>([
      _tudo('filiais', ordem: 'cod_filial'),
      _tudo('empresas', ordem: 'cod_empresa'),
      _tudo('cargos'),
      _tudo('funcionarios', colunas: 'cod_funcionario, cod_grupo_empresa, cod_empresa, cod_setor, cod_cargo, nome, email, telefone, ativo', ordem: 'nome'),
      _tudo('funcionarios_telas', colunas: 'cod_funcionario, rota, liberada'),
      _tudo('telas', colunas: 'rota, perfis'),
    ]);

    _filialPorNome
      ..clear()
      ..addAll({for (final f in filiais) '${f['descricao']}': f['cod_filial'] as int});
    _empresaDaFilial.clear();
    _ativoFilial.clear();
    _detalhesFilial.clear();
    for (final f in filiais) {
      final nomeF = '${f['descricao']}';
      if (f['cod_empresa'] != null) {
        _empresaDaFilial[nomeF] = '${f['cod_empresa']}';
      }
      _ativoFilial[nomeF] = f['ativo'] != false;
      _detalhesFilial[nomeF] = (
        razaoSocial: f['razao_social'] as String?,
        cnpj: f['cnpj'] as String?,
        endereco: f['endereco'] as String?,
      );
    }
    _cargoPorPerfil.clear();
    for (final c in cargos) {
      _cargoPorPerfil.putIfAbsent('${c['perfil']}', () => c['cod_cargo'] as int);
    }
    _funcionariosExistentes
      ..clear()
      ..addAll([for (final f in funcs) f['cod_funcionario'] as int]);
    _primeiraEmpresaAtiva = (empresas.where((e) => e['ativo'] == true).firstOrNull ?? empresas.firstOrNull)?['cod_empresa'] as int?;

    if (grupoRow != null) {
      final atual = ref.read(organizacaoProvider);
      ref.read(empresaEditadaProvider.notifier).salvar(
            Organizacao(
              nome: '${grupoRow['descricao'] ?? atual.nome}',
              uf: (grupoRow['uf'] as String?) ?? atual.uf,
              modulosContratados: _contratados.isEmpty ? atual.modulosContratados : _contratados,
              corPrincipal: atual.corPrincipal,
              tipo: atual.tipo,
              brasao: atual.brasao,
              logo: atual.logo,
              cidade: (grupoRow['cidade'] as String?) ?? atual.cidade,
              ramo: (grupoRow['ramo'] as String?) ?? atual.ramo,
              razaoSocial: grupoRow['razao_social'] as String?,
              cnpj: grupoRow['cnpj'] as String?,
              telefone: grupoRow['telefone'] as String?,
              email: grupoRow['email'] as String?,
              endereco: grupoRow['endereco'] as String?,
            ),
            gravarNoBanco: false,
          );
    }

    final filialNome = {for (final f in filiais) f['cod_filial'] as int: '${f['descricao']}'};
    final cargoNome = {for (final c in cargos) c['cod_cargo'] as int: '${c['descricao']}'};
    final pontos = [...filiais]..sort((a, b) => (b['central'] == true ? 1 : 0) - (a['central'] == true ? 1 : 0));
    ref.read(empresasGrupoProvider.notifier).substituir(
          GrupoEmpresas(
            pontosApoio: [for (final f in pontos) '${f['descricao']}'],
            empresas: [
              for (final e in empresas)
                EmpresaGrupo(
                  codigo: '${e['cod_empresa']}',
                  nome: '${e['descricao']}',
                  razaoSocial: e['razao_social'] as String?,
                  cnpj: '${e['cnpj'] ?? ''}',
                  ramo: _ramoPorNome(e['ramo']),
                  endereco: e['endereco'] as String?,
                  pontoApoio: (pontos.where((f) => f['cod_empresa'] == e['cod_empresa']).firstOrNull?['descricao'] as String?) ??
                      filialNome[e['cod_filial']] ??
                      '',
                  ativo: e['ativo'] != false,
                ),
            ],
            pessoas: [
              for (final f in funcs)
                PessoaGrupo(
                  codigo: '${f['cod_funcionario']}',
                  nome: '${f['nome']}',
                  empresa: '${f['cod_empresa']}',
                  setor: f['cod_setor'] == null ? null : '${f['cod_setor']}',
                  funcao: cargoNome[f['cod_cargo']],
                  ativo: f['ativo'] != false,
                ),
            ],
          ),
        );

    ref.read(profissionaisProvider.notifier).substituir(
          profissionaisDoBanco(funcionarios: funcs, cargos: cargos, excecoes: excecoes, contratados: _contratados),
        );
    ref.read(regrasCargoProvider.notifier).substituir(regrasTelasDoBanco(telas));
  }

  void _ouvir(int grupo) {
    unawaited(_canal?.unsubscribe());
    void aoMudar(PostgresChangePayload _) {
      if (_pendentes > 0) return;
      _espera?.cancel();
      _espera = Timer(const Duration(milliseconds: 700), () => unawaited(recarregar()));
    }

    final filtro = PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'cod_grupo_empresa', value: grupo);
    _canal = _sb
        .channel('nucleo-$grupo')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'nucleo', table: 'funcionarios', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'nucleo', table: 'empresas', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'nucleo', table: 'filiais', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'nucleo', table: 'telas', filter: filtro, callback: aoMudar)
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'nucleo', table: 'funcionarios_telas', filter: filtro, callback: aoMudar)
        .subscribe();
  }

  Future<int> _resolverCargo(int grupo, Cargo cargo) async {
    final existente = _cargoPorPerfil[cargo.name];
    if (existente != null) return existente;
    final row = await _sb
        .schema('nucleo')
        .from('cargos')
        .insert({'cod_grupo_empresa': grupo, 'descricao': cargo.rotulo, 'perfil': cargo.name, 'ativo': true})
        .select('cod_cargo')
        .single();
    final cod = row['cod_cargo'] as int;
    _cargoPorPerfil[cargo.name] = cod;
    return cod;
  }

  void salvarProfissional(Profissional p) => _enfileirar(() async {
        final g = _grupo;
        if (g == null) return;
        final codCargo = await _resolverCargo(g, p.cargo);
        final dados = {
          'nome': p.nome.trim(),
          'email': (p.email ?? '').trim().isEmpty ? null : p.email!.trim().toLowerCase(),
          'telefone': (p.telefone ?? '').trim().isEmpty ? null : p.telefone!.trim(),
          'cod_setor': _num(p.setor),
          'cod_cargo': codCargo,
          'ativo': p.ativo,
        };
        var codFunc = _num(p.codigo);
        if (codFunc != null && _funcionariosExistentes.contains(codFunc)) {
          await _sb.schema('nucleo').from('funcionarios').update(dados).eq('cod_funcionario', codFunc);
        } else {
          final emp = _primeiraEmpresaAtiva;
          if (emp == null) throw StateError('Cadastre uma empresa antes de criar profissionais.');
          final row = await _sb
              .schema('nucleo')
              .from('funcionarios')
              .insert({'cod_grupo_empresa': g, 'cod_empresa': emp, ...dados})
              .select('cod_funcionario')
              .single();
          codFunc = row['cod_funcionario'] as int;
          _funcionariosExistentes.add(codFunc);
        }
        await _sb.schema('nucleo').from('funcionarios_telas').delete().eq('cod_funcionario', codFunc);
        final exc = [
          for (final r in p.telasExtras) {'cod_grupo_empresa': g, 'cod_funcionario': codFunc, 'rota': r, 'liberada': true},
          for (final r in p.telasOcultas) {'cod_grupo_empresa': g, 'cod_funcionario': codFunc, 'rota': r, 'liberada': false},
        ];
        if (exc.isNotEmpty) {
          await _sb.schema('nucleo').from('funcionarios_telas').insert(exc);
        }
      });

  void alternarProfissional(String codigo, bool ativo) => _enfileirar(() async {
        final cod = _num(codigo);
        if (cod == null) return;
        await _sb.schema('nucleo').from('funcionarios').update({'ativo': ativo}).eq('cod_funcionario', cod);
      });

  void salvarRegraTela(String rota, Set<Cargo>? cargos) => _enfileirar(() async {
        final g = _grupo;
        if (g == null) return;
        if (cargos == null) {
          await _sb.schema('nucleo').from('telas').delete().eq('cod_grupo_empresa', g).eq('rota', rota);
        } else {
          await _sb
              .schema('nucleo')
              .from('telas')
              .upsert({'cod_grupo_empresa': g, 'rota': rota, 'perfis': [for (final c in cargos) c.name]}, onConflict: 'cod_grupo_empresa,rota');
        }
      });

  void salvarDadosEmpresa(Organizacao org) => _enfileirar(() async {
        final g = _grupo;
        if (g == null) return;
        await _sb.schema('nucleo').from('grupos_empresa').update({
          'descricao': org.nome.trim(),
          'razao_social': org.razaoSocial,
          'cnpj': org.cnpj,
          'ramo': org.ramo,
          'cidade': org.cidade,
          'uf': org.uf,
          'telefone': org.telefone,
          'email': org.email,
          'endereco': org.endereco,
        }).eq('cod_grupo_empresa', g);
      });

  String? empresaDaFilial(String nomeFilial) => _empresaDaFilial[nomeFilial];
  bool filialAtiva(String nomeFilial) => _ativoFilial[nomeFilial] ?? true;
  ({String? razaoSocial, String? cnpj, String? endereco})? detalhesDaFilial(String nomeFilial) => _detalhesFilial[nomeFilial];

  void salvarFilial(
    String? nomeAtual,
    String nomeNovo, {
    String? empresaCodigo,
    String? razaoSocial,
    String? cnpj,
    String? endereco,
    bool? ativo,
  }) =>
      _enfileirar(() async {
        final g = _grupo;
        if (g == null) return;
        final limpo = nomeNovo.trim();
        final codEmpresa = _num(empresaCodigo);
        final extras = {
          'razao_social': (razaoSocial ?? '').trim().isEmpty ? null : razaoSocial!.trim(),
          'cnpj': (cnpj ?? '').trim().isEmpty ? null : cnpj!.trim(),
          'endereco': (endereco ?? '').trim().isEmpty ? null : endereco!.trim(),
          'ativo': ?ativo,
        };
        if (nomeAtual != null && _filialPorNome.containsKey(nomeAtual)) {
          final cod = _filialPorNome[nomeAtual]!;
          final alteracao = {
            'descricao': limpo,
            if (empresaCodigo != null) 'cod_empresa': codEmpresa,
            ...extras,
          };
          await _sb.schema('nucleo').from('filiais').update(alteracao).eq('cod_filial', cod);
          _filialPorNome.remove(nomeAtual);
          _filialPorNome[limpo] = cod;
          final empAnterior = _empresaDaFilial.remove(nomeAtual);
          final empFinal = empresaCodigo ?? empAnterior;
          if (empFinal != null) _empresaDaFilial[limpo] = empFinal;
          final ativoAnterior = _ativoFilial.remove(nomeAtual) ?? true;
          _ativoFilial[limpo] = ativo ?? ativoAnterior;
          _detalhesFilial.remove(nomeAtual);
          _detalhesFilial[limpo] = (
            razaoSocial: extras['razao_social'] as String?,
            cnpj: extras['cnpj'] as String?,
            endereco: extras['endereco'] as String?,
          );
          return;
        }
        final row = await _sb
            .schema('nucleo')
            .from('filiais')
            .insert({'cod_grupo_empresa': g, 'descricao': limpo, 'cod_empresa': codEmpresa, 'ativo': ativo ?? true, ...extras})
            .select('cod_filial')
            .single();
        _filialPorNome[limpo] = row['cod_filial'] as int;
        if (empresaCodigo != null) _empresaDaFilial[limpo] = empresaCodigo;
        _ativoFilial[limpo] = ativo ?? true;
        _detalhesFilial[limpo] = (
          razaoSocial: extras['razao_social'] as String?,
          cnpj: extras['cnpj'] as String?,
          endereco: extras['endereco'] as String?,
        );
      });

  void alternarFilial(String nome, bool ativo) => _enfileirar(() async {
        final cod = _filialPorNome[nome];
        if (cod == null) return;
        await _sb.schema('nucleo').from('filiais').update({'ativo': ativo}).eq('cod_filial', cod);
        _ativoFilial[nome] = ativo;
      });

  void excluirFilial(String nome) => _enfileirar(() async {
        final cod = _filialPorNome[nome];
        if (cod == null) return;
        try {
          await _sb.schema('nucleo').from('filiais').delete().eq('cod_filial', cod);
          _filialPorNome.remove(nome);
          _empresaDaFilial.remove(nome);
          _ativoFilial.remove(nome);
          _detalhesFilial.remove(nome);
        } on PostgrestException catch (e) {
          if (e.code == '23503') {
            throw StateError('Esta filial já possui vínculos no sistema e não pode ser excluída. Desative-a.');
          }
          rethrow;
        }
      });

  void salvarEmpresaGrupo(EmpresaGrupo e) => _enfileirar(() async {
        final g = _grupo;
        if (g == null) return;
        final razao = (e.razaoSocial ?? '').trim();
        final end = (e.endereco ?? '').trim();
        final linha = {
          'descricao': e.nome.trim(),
          'razao_social': razao.isEmpty ? null : razao,
          'cnpj': e.cnpj.trim(),
          'ramo': e.ramo.name,
          'endereco': end.isEmpty ? null : end,
          'ativo': e.ativo,
        };
        final cod = _num(e.codigo);
        if (cod != null) {
          await _sb.schema('nucleo').from('empresas').update(linha).eq('cod_empresa', cod);
          if (_primeiraEmpresaAtiva == null && e.ativo) _primeiraEmpresaAtiva = cod;
        } else {
          final row = await _sb
              .schema('nucleo')
              .from('empresas')
              .insert({'cod_grupo_empresa': g, ...linha})
              .select('cod_empresa')
              .single();
          final novoCod = row['cod_empresa'] as int;
          if (_primeiraEmpresaAtiva == null && e.ativo) _primeiraEmpresaAtiva = novoCod;
        }
      });
}
