import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/placa.dart';

/// As ações de placa de todos os módulos contratados. O app liga
/// (`overrideWith`) juntando `DefinicaoModulo.acoesPlaca`.
final acoesPlacaProvider = Provider<List<AcaoPlaca>>((ref) => const []);

/// Endereço do sistema que vai nas placas (https://app.empresa.com.br).
/// No navegador, é o próprio endereço aberto; no build dá para fixar com
/// `--dart-define=URL_PLACAS=https://...`.
const _urlFixa = String.fromEnvironment('URL_PLACAS');
final urlBasePlacasProvider = Provider<String>((ref) => _urlFixa.isNotEmpty ? _urlFixa : (kIsWeb ? Uri.base.origin : 'https://arcsys-mobile.web.app'));

/// Com login, a placa é lida no banco (nucleo.abrir_etiqueta_pelo_codigo),
/// que registra quem leu e devolve o que ela abre. O app liga
/// (`overrideWith`) quando o banco está ativo; nulo = demonstração.
typedef PlacaAberta = ({String acao, String local, String? endereco, String? categoria, String? familia, String? item, String? nomeDoFiltro});
final abrirPlacaNoBancoProvider = Provider<Future<PlacaAberta> Function(String codigo)?>((ref) => null);
final salvarPlacaNoBancoProvider = Provider<void Function(Placa placa)? >((ref) => null);
final excluirPlacaNoBancoProvider = Provider<void Function(String codigo)? >((ref) => null);

final placasProvider = NotifierProvider<PlacasNotifier, List<Placa>>(PlacasNotifier.new);

class PlacasNotifier extends Notifier<List<Placa>> {
  @override
  List<Placa> build() {
    final hoje = ref.read(hojeProvider);
    Placa p(String codigo, String acao, String local, {String? endereco, String? nome, int leituras = 0, int diasLeitura = 0}) => Placa(
      codigo: codigo,
      acao: acao,
      local: local,
      endereco: endereco,
      nome: nome,
      criadaEm: hoje.subtract(const Duration(days: 40)),
      leituras: leituras,
      ultimaLeitura: leituras == 0 ? null : hoje.subtract(Duration(days: diasLeitura, hours: 2)),
      ultimoLeitor: leituras == 0 ? null : 'Juliana Prado',
    );
    return [
      p('EST-0001', 'estoque.entrada', 'ALM', leituras: 42, nome: 'Almoxarifado · entrada'),
      p('EST-0002', 'estoque.saida', 'ALM', leituras: 318, nome: 'Almoxarifado · saída'),
      p('EST-0003', 'estoque.consulta', 'ALM', leituras: 9, diasLeitura: 3),
      p('EST-0004', 'estoque.saida', 'PRE', leituras: 156, nome: 'Sala de preparo · saída'),
      p('EST-0005', 'estoque.saida', 'GAR', leituras: 12, diasLeitura: 6, nome: 'Garagem · pneus e óleo'),
      p('EST-0006', 'estoque.entrada', 'DEP', leituras: 0),
      p('EST-0007', 'estoque.saida', 'DEP', leituras: 0),
    ];
  }

  AcaoPlaca _acao(String id) {
    final a = RegrasPlaca.acao(id, ref.read(acoesPlacaProvider));
    if (a == null) throw ArgumentError('Ação $id não existe nos módulos contratados');
    return a;
  }

  void substituir(List<Placa> lista) => state = [...lista];

  Placa criar({String? codigo, required String acao, required String local, String? endereco, String? nome, String? categoria, String? familia, String? item, String? nomeDoFiltro}) {
    final a = _acao(acao);
    final bruto = codigo?.trim().toUpperCase() ?? '';
    if (bruto.isNotEmpty && !RegExp(r'^[A-Z0-9][A-Z0-9_-]{0,19}$').hasMatch(bruto)) {
      throw ArgumentError('Use apenas números ou letras no código (sem espaços ou símbolos).');
    }
    final codigoFinal = bruto.isEmpty ? RegrasPlaca.proximoCodigo(a.prefixo, state) : bruto;
    if (state.any((p) => p.codigo.toUpperCase() == codigoFinal.toUpperCase())) {
      throw ArgumentError('Já existe uma placa com o código $codigoFinal.');
    }
    final placa = Placa(
      codigo: codigoFinal,
      acao: acao,
      local: local,
      endereco: endereco,
      nome: nome == null || nome.trim().isEmpty ? null : nome.trim(),
      categoria: categoria,
      familia: familia,
      item: item,
      nomeDoFiltro: nomeDoFiltro,
      criadaEm: DateTime.now(),
    );
    state = [...state, placa];
    ref.read(salvarPlacaNoBancoProvider)?.call(placa);
    return placa;
  }

  /// Várias placas para o mesmo lugar (ex.: entrada e saída do almoxarifado).
  List<Placa> criarConjunto({required String local, required List<String> acoes, String? endereco}) => [for (final a in acoes) criar(acao: a, local: local, endereco: endereco)];

  /// Muda o que a placa faz ou onde ela está. O link gravado continua igual.
  void alterar(String codigo, {String? acao, String? local, String? endereco, bool semEndereco = false, String? nome, bool limparNome = false}) {
    if (acao != null) _acao(acao);
    final deveLimparNome = limparNome || (nome != null && nome.trim().isEmpty);
    final nomeLimpo = nome == null || deveLimparNome ? null : nome.trim();
    Placa? atualizada;
    state = [
      for (final p in state)
        if (p.codigo == codigo)
          atualizada = p.copyWith(acao: acao, local: local, endereco: endereco, limparEndereco: semEndereco, nome: nomeLimpo, limparNome: deveLimparNome)
        else
          p,
    ];
    if (atualizada != null) ref.read(salvarPlacaNoBancoProvider)?.call(atualizada);
  }

  void alternar(String codigo) {
    Placa? atualizada;
    state = [
      for (final p in state)
        if (p.codigo == codigo) atualizada = p.copyWith(ativa: !p.ativa) else p,
    ];
    if (atualizada != null) ref.read(salvarPlacaNoBancoProvider)?.call(atualizada);
  }

  void excluir(String codigo) {
    state = [for (final p in state) if (p.codigo != codigo) p];
    ref.read(excluirPlacaNoBancoProvider)?.call(codigo);
  }

  /// Conta a leitura (quem e quando) e devolve a placa.
  Placa? registrarLeitura(String codigo, {String? quem}) {
    Placa? achada;
    state = [
      for (final p in state)
        if (p.codigo == codigo) achada = p.copyWith(leituras: p.leituras + 1, ultimaLeitura: DateTime.now(), ultimoLeitor: quem) else p,
    ];
    return achada;
  }
}
