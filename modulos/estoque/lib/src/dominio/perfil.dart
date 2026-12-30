import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

/// Como a pessoa usa o app no celular.
enum PerfilCelular {
  /// Quem opera no dia a dia: ler tag/QR, fila de execução, movimentações,
  /// requisições e contagem. Sem painel financeiro (BI), sem equipe/acessos.
  operacao('Visão Operação'),

  /// Quem acompanha e aprova: indicadores financeiros, aprovações críticas,
  /// mapa 3D, relatórios, compras gerenciais e gestão de equipe.
  gestao('Visão Gestão');

  const PerfilCelular(this.rotulo);
  final String rotulo;
}

/// Cargos que podem executar movimentações diretas de almoxarifado (entrada,
/// saída direta, transferência, baixa de requisições). O cargo `operacional`
/// solicita retiradas no balcão/QR e consulta materiais, sem alterar saldo direto.
bool podeExecutarEstoqueDireto(Cargo? cargo) => switch (cargo) {
  Cargo.almoxarife || Cargo.gerente || Cargo.diretoria || Cargo.administrador || Cargo.prefeito || Cargo.secretario => true,
  _ => false,
};

/// Critério único para separar Gestores de Operadores no aplicativo móvel:
/// somente quem tem permissão de gestão (`PermissaoSistema.verBI`) entra na
/// visão `gestao`. Todos os demais cargos (inclusive `almoxarife`, `operacional`,
/// `comprador`, `consulta` e nulos) ficam restritos à visão `operacao`.
PerfilCelular perfilDoCargo(Cargo? cargo, {Map<PermissaoSistema, Set<Cargo>>? permissoes}) {
  if (cargo == null) return PerfilCelular.operacao;
  final mapa = permissoes ?? permissoesPadrao;
  final gestores = mapa[PermissaoSistema.verBI] ?? permissoesPadrao[PermissaoSistema.verBI]!;
  return gestores.contains(cargo) ? PerfilCelular.gestao : PerfilCelular.operacao;
}

bool ehGestorCelular(Usuario? u, Map<PermissaoSistema, Set<Cargo>> permissoes) =>
    u != null && perfilDoCargo(u.cargo, permissoes: permissoes) == PerfilCelular.gestao;

/// No celular, operador e gestor têm acessos estritamente separados pelo login.
bool podeAlternarVisaoCelular(Cargo? cargo) => false;

PerfilCelular perfilEfetivoCelular(Cargo? cargo, PerfilCelular? override, {Map<PermissaoSistema, Set<Cargo>>? permissoes}) =>
    perfilDoCargo(cargo, permissoes: permissoes);

final visaoCelularOverrideProvider = NotifierProvider<VisaoCelularOverrideNotifier, PerfilCelular?>(VisaoCelularOverrideNotifier.new);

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
