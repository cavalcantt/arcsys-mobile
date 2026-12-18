import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/frota.dart';

/// O que a frota guarda: veículos, abastecimentos e checklists. Nada se apaga.
typedef EstadoFrota = ({List<Veiculo> veiculos, List<Abastecimento> abastecimentos, List<ChecklistVeiculo> checklists});

final frotaProvider = NotifierProvider<FrotaNotifier, EstadoFrota>(FrotaNotifier.new);

class FrotaNotifier extends Notifier<EstadoFrota> {
  @override
  EstadoFrota build() => _demo(ref.read(hojeProvider));

  String get _quem => ref.read(usuarioProvider)?.nome ?? 'Motorista';

  Veiculo veiculo(String placa) => state.veiculos.firstWhere((v) => v.placa == placa, orElse: () => throw StateError('Veículo $placa não encontrado'));

  void _trocarVeiculo(String placa, Veiculo Function(Veiculo) f) =>
      state = (veiculos: [for (final v in state.veiculos) v.placa == placa ? f(v) : v], abastecimentos: state.abastecimentos, checklists: state.checklists);

  /// Checklist de saída (o veículo sai com o motorista) ou de retorno (volta disponível).
  /// Item não conforme vira alerta da frota.
  void registrarChecklist({required String placa, required TipoChecklist tipo, required int km, required List<ItemDoChecklist> itens, String? observacao}) {
    final v = veiculo(placa);
    final erro = RegrasFrota.erroNaQuilometragem(v, km);
    if (erro != null) throw ArgumentError(erro);
    if (tipo == TipoChecklist.saida && v.situacao != SituacaoVeiculo.disponivel) throw StateError('${v.nome} não está disponível (${v.situacao.rotulo.toLowerCase()}).');
    if (itens.any((i) => !i.conforme) && (observacao ?? '').trim().length < 5) throw ArgumentError('Descreva o problema que você marcou.');
    final c = ChecklistVeiculo(placa: placa, tipo: tipo, quando: DateTime.now(), motorista: _quem, km: km, itens: itens, observacao: (observacao ?? '').trim().isEmpty ? null : observacao!.trim());
    state = (veiculos: state.veiculos, abastecimentos: state.abastecimentos, checklists: [c, ...state.checklists]);
    _trocarVeiculo(placa, (v) => tipo == TipoChecklist.saida ? v.copiar(situacao: SituacaoVeiculo.emViagem, kmAtual: km, motoristaAtual: _quem) : v.copiar(situacao: SituacaoVeiculo.disponivel, kmAtual: km, limparMotorista: true));
  }

  void registrarAbastecimento({required String placa, required double litros, required double valorTotal, required int km, required String posto, bool tanqueCheio = true}) {
    final v = veiculo(placa);
    final erro = RegrasFrota.erroNaQuilometragem(v, km);
    if (erro != null) throw ArgumentError(erro);
    if (litros <= 0 || litros > 300) throw ArgumentError('Confira os litros.');
    if (valorTotal <= 0) throw ArgumentError('Informe o valor pago.');
    if (posto.trim().length < 3) throw ArgumentError('Informe o posto.');
    final a = Abastecimento(placa: placa, quando: DateTime.now(), litros: litros, valorTotal: valorTotal, km: km, posto: posto.trim(), motorista: _quem, tanqueCheio: tanqueCheio);
    state = (veiculos: state.veiculos, abastecimentos: [a, ...state.abastecimentos], checklists: state.checklists);
    _trocarVeiculo(placa, (v) => v.copiar(kmAtual: km));
  }
}

EstadoFrota _demo(DateTime hoje) {
  DateTime dias(int n) => hoje.add(Duration(days: n));
  final veiculos = [
    Veiculo(placa: 'FUN1A23', numeroDaFrota: '001', modelo: 'Mercedes-Benz Sprinter funerário', tipo: TipoVeiculo.funerario, filial: 'Araçatuba (central)', situacao: SituacaoVeiculo.disponivel, kmAtual: 59850, consumoDeReferencia: 9, proximaRevisaoKm: 60000, licenciamentoVence: dias(120)),
    Veiculo(placa: 'STR0E25', numeroDaFrota: '025', modelo: 'Fiat Strada Endurance 1.3', tipo: TipoVeiculo.picape, filial: 'Araçatuba (central)', situacao: SituacaoVeiculo.disponivel, kmAtual: 62400, consumoDeReferencia: 11, proximaRevisaoKm: 70000, licenciamentoVence: dias(18)),
    Veiculo(placa: 'MST4R40', numeroDaFrota: '040', modelo: 'Renault Master furgão', tipo: TipoVeiculo.van, filial: 'Filial 1', situacao: SituacaoVeiculo.emViagem, kmAtual: 88120, consumoDeReferencia: 8.5, proximaRevisaoKm: 89000, licenciamentoVence: dias(200), motoristaAtual: 'Antônio Faria'),
    Veiculo(placa: 'COR0L12', numeroDaFrota: '012', modelo: 'Toyota Corolla de cortejo', tipo: TipoVeiculo.seda, filial: 'Araçatuba (central)', situacao: SituacaoVeiculo.emManutencao, kmAtual: 41300, consumoDeReferencia: 12, proximaRevisaoKm: 50000, licenciamentoVence: dias(90)),
  ];
  Abastecimento a(String placa, int diasAtras, double litros, double valor, int km, {bool cheio = true}) =>
      Abastecimento(placa: placa, quando: hoje.subtract(Duration(days: diasAtras)), litros: litros, valorTotal: valor, km: km, posto: 'Posto Rodovia', motorista: 'Antônio Faria', tanqueCheio: cheio);
  return (
    veiculos: veiculos,
    abastecimentos: [a('MST4R40', 2, 62, 372, 88100), a('MST4R40', 9, 58, 348, 87640), a('FUN1A23', 4, 55, 341, 59800), a('FUN1A23', 12, 60, 372, 59310), a('STR0E25', 6, 40, 236, 62380), a('STR0E25', 15, 42, 248, 61920)],
    checklists: const [],
  );
}
