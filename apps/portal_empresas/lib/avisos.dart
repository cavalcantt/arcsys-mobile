import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'casca_celular.dart';
import 'identidade_modulo.dart';

/// Sino com os avisos do time da pessoa (Compras vê "abaixo do mínimo",
/// o Estoque vê "chegou o pedido").
class SinoAvisos extends ConsumerWidget {
  const SinoAvisos({super.key});

  Set<String> _modulos(Usuario? u) => {for (final m in u?.modulos ?? const <ModuloId>{}) m.name};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meus = _modulos(ref.watch(usuarioProvider));
    final avisos = [
      for (final n in ref.watch(notificacoesProvider))
        if (meus.contains(n.paraModulo)) n,
    ];
    final novos = avisos.where((n) => !n.lida).length;
    return IconButton(
      tooltip: novos == 0 ? 'Avisos' : Formato.plural(novos, 'aviso novo', 'avisos novos'),
      onPressed: () => _abrir(context, ref, meus),
      icon: Badge(isLabelVisible: novos > 0, label: Text('$novos'), child: Icon(novos > 0 ? Icons.notifications_active_outlined : Icons.notifications_none_rounded)),
    );
  }

  void _abrir(BuildContext context, WidgetRef ref, Set<String> meus) => mostrarModal<void>(
    context,
    titulo: 'Avisos',
    subtitulo: 'Do estoque para compras e de compras para o estoque',
    conteudo: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final avisos = [
          for (final n in ref.watch(notificacoesProvider))
            if (meus.contains(n.paraModulo)) n,
        ];
        if (avisos.isEmpty) {
          return const EstadoVazio(titulo: 'Nenhum aviso', texto: 'Quando um item ficar abaixo do mínimo ou um pedido chegar, o aviso aparece aqui.', icone: Icons.notifications_none_rounded);
        }
        return ListaCartoes<Notificacao>(
          itens: avisos,
          cartao: (n) => CartaoItem(
            inicio: Icon(switch (n.tipo) {
              TipoNotificacao.acabou => Icons.remove_shopping_cart_outlined,
              TipoNotificacao.abaixoMinimo => Icons.trending_down_rounded,
              TipoNotificacao.chegou => Icons.local_shipping_outlined,
              TipoNotificacao.vencendo => Icons.event_busy_outlined,
              TipoNotificacao.informacao => Icons.info_outline_rounded,
            }, color: n.lida ? Cores.textoFraco : Theme.of(ctx).colorScheme.primary),
            titulo: n.titulo,
            subtitulo: '${n.texto} · ${LinhaDoTempoRelativo.de(n.quando)}',
            alerta: n.lida ? null : (texto: 'Novo', cor: n.tipo == TipoNotificacao.acabou ? Cores.perigo : Cores.alerta),
            explicacaoAlerta: 'Toque para abrir a tela que resolve.',
            onTap: () {
              ref.read(notificacoesProvider.notifier).marcarLida(n.id);
              Navigator.pop(ctx);
              final rota = n.rota;
              if (rota == null) return;
              final caminhoDestino = Uri.parse(rota).path;
              final modulo = moduloDoCaminho(caminhoDestino);
              if (modulo != null && !ref.read(municipioProvider).contratou(modulo)) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(mensagemModuloNaoLiberado)));
                return;
              }
              if (!telasNoCelular.contains(caminhoDestino)) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Esta tela fica disponível no portal web.')));
                return;
              }
              context.go(rota);
            },
          ),
        );
      },
    ),
    acoes: (ctx) => [
      Consumer(
        builder: (_, refAcao, _) {
          final temNaoLidos = refAcao.watch(notificacoesProvider).any((n) => meus.contains(n.paraModulo) && !n.lida);
          return TextButton(
            onPressed: temNaoLidos ? () => refAcao.read(notificacoesProvider.notifier).marcarTodas(meus) : null,
            child: const Text('Marcar todos como lidos'),
          );
        },
      ),
      FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
    ],
  );
}

/// "agora", "há 5 min", "hoje, 14:20".
abstract final class LinhaDoTempoRelativo {
  static String de(DateTime quando) {
    final d = DateTime.now().difference(quando);
    if (d.inSeconds < 60) return 'agora';
    if (d.inMinutes < 60) return 'há ${d.inMinutes} min';
    return Formato.dataHora(quando);
  }
}
