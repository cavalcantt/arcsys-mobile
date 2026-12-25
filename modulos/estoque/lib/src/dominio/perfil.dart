import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

/// Como a pessoa usa o app no celular.
enum PerfilCelular {
  /// Quem anda pelo galpão: ler a tag ou o QR, dar entrada, saída,
  /// transferência e contar. Nada de cadastro nem de cotação.
  operacao,

  /// Quem acompanha: dinheiro no estoque, cotações, pendências e o mapa.
  gestao,
}

/// Almoxarife e equipe operacional usam o celular para executar; os demais
/// cargos acompanham. No computador todos continuam vendo tudo.
PerfilCelular perfilDoCargo(Cargo? cargo) => switch (cargo) {
  Cargo.almoxarife || Cargo.operacional || Cargo.motorista || Cargo.tecnicoManutencao => PerfilCelular.operacao,
  _ => PerfilCelular.gestao,
};

/// Permite que gestores e administradores testem a visão operacional no celular.
bool podeAlternarVisaoCelular(Cargo? cargo) =>
    cargo == Cargo.administrador || cargo == Cargo.diretoria || cargo == Cargo.gerente;

PerfilCelular perfilEfetivoCelular(Cargo? cargo, PerfilCelular? override) =>
    podeAlternarVisaoCelular(cargo) && override != null ? override : perfilDoCargo(cargo);

final visaoCelularOverrideProvider =
    NotifierProvider<VisaoCelularOverrideNotifier, PerfilCelular?>(VisaoCelularOverrideNotifier.new);

class VisaoCelularOverrideNotifier extends Notifier<PerfilCelular?> {
  @override
  PerfilCelular? build() => null;

  void definir(PerfilCelular? v) => state = v;
}

/// Filial selecionada pela pessoa quando a empresa tem mais de uma filial.
final filialAtivaProvider = NotifierProvider<FilialAtivaNotifier, String?>(FilialAtivaNotifier.new);

class FilialAtivaNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void definir(String? v) => state = v;
}
