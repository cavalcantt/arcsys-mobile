import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:identificacao/identificacao.dart';
import 'package:nucleo/nucleo.dart';

import 'casca.dart';
import 'casca_celular.dart';
import 'catalogo.dart';
import 'entrar_tela.dart';
import 'identidade_modulo.dart';

/// Rotas exclusivas de quem entra com perfil de gestão no celular.
const rotasExclusivasGestao = {
  '/estoque/mapa',
  '/estoque/relatorios',
  '/compras/painel',
  '/equipe',
  '/equipe/empresas',
  '/equipe/acessos',
  '/equipe/empresa',
};

/// Rotas do ArcSys Mobile: a tela de entrada e, dentro da casca de celular,
/// somente as telas móveis (`telasNoCelular`). O contrato é conferido ao vivo
/// em cada rota para refletir os módulos reais carregados do Supabase no login.
final rotasProvider = Provider<GoRouter>((ref) {
  final mudouUsuario = ValueNotifier(0);
  ref.listen(usuarioProvider, (_, _) => mudouUsuario.value++);
  ref.onDispose(mudouUsuario.dispose);

  final telas = [
    for (final m in catalogoModulos.values)
      for (final t in m.todasAsTelas)
        if (telasNoCelular.contains(t.caminho)) (m.id, t),
  ];

  return GoRouter(
    initialLocation: '/estoque',
    refreshListenable: mudouUsuario,
    redirect: (context, estado) {
      final usuario = ref.read(usuarioProvider);
      final naEntrada = estado.matchedLocation == '/entrar';
      if (usuario == null) {
        final rotaDeepLink = estado.uri.path.startsWith('/i/') ||
            ((estado.uri.path == '/estoque/leitor' || estado.uri.path == '/estoque/operacao' || estado.uri.path == '/estoque/balcao') && estado.uri.queryParameters.isNotEmpty);
        if (!naEntrada && rotaDeepLink) {
          Future.microtask(() => ref.read(destinoAposEntrarProvider.notifier).guardar(estado.uri.toString()));
        }
        return naEntrada ? null : (Uri.base.queryParameters.containsKey('demo') ? '/entrar?demo=1' : '/entrar');
      }
      if (naEntrada) {
        final destino = ref.read(destinoAposEntrarProvider);
        if (destino != null) {
          Future.microtask(() => ref.read(destinoAposEntrarProvider.notifier).guardar(null));
          return destino;
        }
        return _primeiraTela(ref.read(permissoesSistemaProvider), usuario, ref.read(organizacaoProvider)) ?? '/sem-acesso';
      }
      return null;
    },
    errorBuilder: (context, estado) {
      final org = ref.read(organizacaoProvider);
      final modulo = moduloDoCaminho(estado.uri.path);
      return modulo != null && !org.contratou(modulo) ? const _ModuloNaoLiberado() : const _SemAcesso();
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) {
          final u = ref.read(usuarioProvider);
          if (u == null) return Uri.base.queryParameters.containsKey('demo') ? '/entrar?demo=1' : '/entrar';
          return _primeiraTela(ref.read(permissoesSistemaProvider), u, ref.read(organizacaoProvider)) ?? '/sem-acesso';
        },
      ),
      GoRoute(path: '/entrar', builder: (_, _) => const EntrarTela()),
      GoRoute(path: '/sem-acesso', builder: (_, _) => const _SemAcesso()),
      GoRoute(
        path: '/i/:codigo',
        builder: (_, estado) => ResolverPlacaTela(codigo: estado.pathParameters['codigo'] ?? ''),
      ),
      ShellRoute(
        builder: (context, estado, filho) => Casca(caminho: estado.uri.path, child: filho),
        routes: [
          for (final (modulo, tela) in telas)
            GoRoute(
              path: tela.caminho,
              redirect: (context, _) {
                final u = ref.read(usuarioProvider);
                if (u == null) return '/entrar';
                final org = ref.read(organizacaoProvider);
                final perms = ref.read(permissoesSistemaProvider);
                final ehGestor = ehGestorCelular(u, perms);
                final bloqueadaPorPerfil = !ehGestor && rotasExclusivasGestao.contains(tela.caminho);
                if (bloqueadaPorPerfil || !org.contratou(modulo) || !u.podeAbrir(modulo) || !u.podeVer(tela)) {
                  final alt = _primeiraTela(perms, u, org);
                  return alt != null && alt != tela.caminho ? alt : '/sem-acesso';
                }
                return null;
              },
              pageBuilder: (context, _) {
                final semAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
                return CustomTransitionPage(
                  transitionDuration: semAnim ? Duration.zero : const Duration(milliseconds: 180),
                  reverseTransitionDuration: semAnim ? Duration.zero : const Duration(milliseconds: 140),
                  child: tela.construir(context),
                  transitionsBuilder: (_, a, _, filho) {
                    if (semAnim) return filho;
                    final curva = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
                    return FadeTransition(
                      opacity: curva,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(curva),
                        child: filho,
                      ),
                    );
                  },
                );
              },
            ),
        ],
      ),
    ],
  );
});

String? _primeiraTela(Map<PermissaoSistema, Set<Cargo>> perms, Usuario u, Municipio m) {
  final ehGestor = ehGestorCelular(u, perms);
  final ordem = u.cargo == Cargo.comprador || u.cargo == Cargo.analistaFinanceiro
      ? [ModuloId.compras, ...inicioNoCelular.keys.where((k) => k != ModuloId.compras)]
      : inicioNoCelular.keys.toList();
  for (final id in ordem) {
    if (!m.contratou(id) || !u.podeAbrir(id)) continue;
    if (!ehGestor && id == ModuloId.equipe) continue;
    final mod = catalogoModulos[id];
    if (mod == null) continue;
    final preferida = id == ModuloId.compras && !ehGestor ? '/compras/requisicoes' : inicioNoCelular[id]!;
    final telaPref = mod.todasAsTelas.where((t) => t.caminho == preferida).firstOrNull;
    if (telaPref != null && u.podeVer(telaPref) && (ehGestor || !rotasExclusivasGestao.contains(telaPref.caminho))) {
      return telaPref.caminho;
    }
    for (final t in mod.todasAsTelas) {
      if (telasNoCelular.contains(t.caminho) && u.podeVer(t) && (ehGestor || !rotasExclusivasGestao.contains(t.caminho))) {
        return t.caminho;
      }
    }
  }
  return null;
}

class _ModuloNaoLiberado extends ConsumerWidget {
  const _ModuloNaoLiberado();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(usuarioProvider);
    final voltar = u == null ? '/entrar' : (_primeiraTela(ref.watch(permissoesSistemaProvider), u, ref.watch(organizacaoProvider)) ?? '/sem-acesso');
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(voltar);
            }
          },
        ),
      ),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock_outline_rounded, size: 48), SizedBox(height: 12), Text(mensagemModuloNaoLiberado, textAlign: TextAlign.center)]),
        ),
      ),
    );
  }
}

class _SemAcesso extends ConsumerWidget {
  const _SemAcesso();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(usuarioProvider);
    final destino = u == null ? null : _primeiraTela(ref.watch(permissoesSistemaProvider), u, ref.watch(organizacaoProvider));
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_accounts_outlined, size: 48),
              const SizedBox(height: 12),
              const Text('Você não tem acesso a esta tela no aplicativo. Fale com o administrador.', textAlign: TextAlign.center),
              const SizedBox(height: 20),
              if (destino != null) ...[
                FilledButton(onPressed: () => context.go(destino), child: const Text('Voltar ao início')),
                const SizedBox(height: 8),
              ],
              TextButton(
                onPressed: () async {
                  await sairDaSessao(ref);
                },
                child: const Text('Sair / trocar de conta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
