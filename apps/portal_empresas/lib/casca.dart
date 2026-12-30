import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import 'casca_celular.dart';
import 'entrar_tela.dart';

/// Moldura do ArcSys Mobile: sempre exibe a experiência de celular
/// (barra inferior flutuante e somente as telas operacionais).
class Casca extends ConsumerWidget {
  const Casca({super.key, required this.caminho, required this.child});
  final String caminho;
  final Widget child;

  /// Mudou o cadastro ou as regras: a sessão acompanha em demonstração e
  /// também quando um gestor altera regras ou desativa o próprio usuário no banco.
  void _atualizarSessao(WidgetRef ref) {
    final u = ref.read(usuarioProvider);
    if (u == null) return;
    final p = ref.read(profissionaisProvider).where((p) => p.nome == u.nome).firstOrNull;
    if (p == null) return;
    if (!p.ativo) {
      if (ref.read(bancoAtivoProvider)) {
        sairDaSessao(ref);
      } else {
        ref.read(usuarioProvider.notifier).sair();
      }
      return;
    }
    if (ref.read(bancoAtivoProvider)) {
      final org = ref.read(organizacaoProvider);
      final atualizado = usuarioDoProfissional(ref, p);
      final modulos = atualizado.modulos.intersection(org.modulosContratados);
      ref.read(usuarioProvider.notifier).entrar(
        Usuario(
          nome: u.nome,
          cargo: p.cargo,
          unidade: u.unidade,
          modulos: modulos.isEmpty ? u.modulos : modulos,
          telasExtras: atualizado.telasExtras,
          telasOcultas: atualizado.telasOcultas,
        ),
      );
      return;
    }
    ref.read(usuarioProvider.notifier).entrar(usuarioDoProfissional(ref, p));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(profissionaisProvider, (_, _) => _atualizarSessao(ref));
    ref.listen(regrasCargoProvider, (_, _) => _atualizarSessao(ref));
    return CascaCelular(caminho: caminho, child: child);
  }
}
