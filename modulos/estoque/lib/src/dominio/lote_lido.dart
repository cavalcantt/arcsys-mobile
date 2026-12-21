import 'package:nucleo_ui/nucleo_ui.dart' show Formato;

import 'motor.dart';

/// O que dizer a quem leu a etiqueta de um lote antes de tirar material. O
/// sistema sempre baixa pelo que vence primeiro; se a caixa na mão é de outro
/// lote, a pessoa precisa saber para pegar a certa (senão o registro mente).
({String texto, bool certo}) conferirLoteLido(MotorEstoque motor, {required String item, required String local, required String lote, required DateTime hoje}) {
  bool mesmo(String? l) => l != null && l.trim().toUpperCase() == lote.trim().toUpperCase();
  final aqui = motor.saldos.where((s) => s.item == item && s.local == local && mesmo(s.lote)).firstOrNull;
  if (aqui == null) return (texto: 'O lote $lote não tem saldo neste local. Confira a etiqueta.', certo: false);
  final validade = aqui.validade == null ? '' : ' (vence ${Formato.data(aqui.validade!)})';
  if ((aqui.diasParaVencer(hoje) ?? 0) < 0) return (texto: 'O lote $lote venceu em ${Formato.data(aqui.validade!)}: não use, separe para descarte.', certo: false);
  final primeiro = motor.lotesNaOrdemDeSaida(item, local, hoje: hoje).firstOrNull;
  if (primeiro != null && !mesmo(primeiro.lote)) {
    return (texto: 'Você leu o lote $lote$validade, mas o lote ${primeiro.lote ?? 'sem número'} vence antes: pegue dele primeiro.', certo: false);
  }
  return (texto: 'Lote $lote$validade: é o certo para sair agora.', certo: true);
}

/// O local onde está o lote lido: o [preferido] se ele tiver saldo lá; senão o
/// primeiro local com saldo do lote; nulo se o lote não tem saldo em lugar nenhum.
String? localDoLote(MotorEstoque motor, String item, String lote, String preferido) {
  final locais = [
    for (final s in motor.saldos)
      if (s.item == item && s.lote != null && s.lote!.trim().toUpperCase() == lote.trim().toUpperCase()) s.local,
  ];
  return locais.contains(preferido) ? preferido : locais.firstOrNull;
}
