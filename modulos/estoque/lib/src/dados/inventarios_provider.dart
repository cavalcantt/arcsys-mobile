import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/inventario.dart';
import 'banco.dart';
import 'providers.dart';

final inventariosProvider = NotifierProvider<InventariosNotifier, List<ContagemInventario>>(InventariosNotifier.new);

class InventariosNotifier extends Notifier<List<ContagemInventario>> {
  @override
  List<ContagemInventario> build() => const [];

  void substituir(List<ContagemInventario> lista) => state = lista;

  ContagemInventario abrir(String local) {
    final motor = ref.read(motorProvider);
    final itens = <String>{
      for (final s in motor.saldos)
        if (s.local == local) s.item,
    }.toList()..sort();
    final c = ContagemInventario(
      codigo: 'INV-${(state.length + 1).toString().padLeft(3, '0')}',
      local: local,
      inicio: DateTime.now(),
      itens: itens,
      responsavel: ref.read(usuarioProvider)?.nome,
    );
    state = [c, ...state];
    if (ref.read(bancoAtivoProvider)) {
      ref.read(bancoEstoqueProvider).iniciarContagem(c.codigo, local: local);
    }
    return c;
  }

  void contar(String codigo, String item, double quantidade) {
    final alvo = state.where((c) => c.codigo == codigo).firstOrNull;
    state = [for (final c in state) c.codigo == codigo ? c.contar(item, quantidade) : c];
    if (alvo != null && ref.read(bancoAtivoProvider)) {
      if (alvo.situacao == SituacaoContagem.emRecontagem) {
        ref.read(bancoEstoqueProvider).registrarRecontagem(codigo, item: item, quantidade: quantidade);
      } else {
        ref.read(bancoEstoqueProvider).registrarContagem(codigo, item: item, quantidade: quantidade);
      }
    }
  }

  /// Operador conclui a contagem física e envia para conferência do gestor.
  void concluir(String codigo) {
    final c = state.firstWhere((x) => x.codigo == codigo);
    if (c.finalizada) throw StateError('Esta contagem já foi finalizada.');
    state = [for (final x in state) x.codigo == codigo ? x.copyWith(situacao: SituacaoContagem.aguardandoConferencia) : x];
    if (ref.read(bancoAtivoProvider)) {
      ref.read(bancoEstoqueProvider).concluirContagem(codigo);
    }
  }

  /// Gestor aprova a contagem e lança um ajuste para cada diferença.
  void finalizar(String codigo, {required String justificativa}) {
    final u = ref.read(usuarioProvider);
    final perms = ref.read(permissoesSistemaProvider);
    if (u != null && !podeFazer(u, PermissaoSistema.ajustarEstoque, perms)) {
      throw StateError('O seu cargo não pode aprovar ajustes de inventário.');
    }
    final c = state.firstWhere((x) => x.codigo == codigo);
    if (c.finalizada) throw StateError('Esta contagem já foi finalizada.');
    if (justificativa.trim().length < 5) throw ArgumentError('Explique o motivo do ajuste (pelo menos 5 caracteres).');
    if (ref.read(bancoAtivoProvider)) {
      state = [for (final x in state) x.codigo == codigo ? x.copyWith(situacao: SituacaoContagem.aprovada, finalizada: true, aprovadoPor: u?.nome) : x];
      ref.read(bancoEstoqueProvider).aprovarContagem(codigo, justificativa: justificativa);
      return;
    }
    final motor = ref.read(motorProvider);
    for (final d in c.diferencas(motor)) {
      if (d.diferenca.abs() < 1e-9) continue;
      ref.read(acoesEstoqueProvider).ajustarContagem(item: d.item, local: c.local, diferenca: d.diferenca, justificativa: '${c.codigo}: ${justificativa.trim()}');
    }
    state = [for (final x in state) x.codigo == codigo ? x.finalizar() : x];
  }

  void cancelar(String codigo, {required String motivo}) {
    if (motivo.trim().length < 5) throw ArgumentError('Informe o motivo do cancelamento (pelo menos 5 caracteres).');
    state = [for (final x in state) x.codigo == codigo ? x.copyWith(situacao: SituacaoContagem.cancelada, finalizada: true) : x];
    if (ref.read(bancoAtivoProvider)) {
      ref.read(bancoEstoqueProvider).cancelarContagem(codigo, motivo: motivo);
    }
  }
}
