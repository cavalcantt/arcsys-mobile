import 'package:cadastros/cadastros.dart';
import 'package:compras/compras.dart';
import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'avisos.dart';
import 'casca_celular_barra.dart';
import 'catalogo.dart';
import 'identidade_modulo.dart';

/// Telas que abrem no celular. As outras (cadastros, configurações, kits,
/// equipe e acessos, grades) ficam no computador; o link direto ainda abre.
const telasNoCelular = {
  '/estoque',
  '/estoque/operacao',
  '/estoque/mapa',
  '/estoque/atendimentos',
  '/estoque/leitor',
  '/estoque/itens',
  '/estoque/movimentacoes',
  '/estoque/validade',
  '/estoque/inventario',
  '/estoque/relatorios',
  '/estoque/requisicoes',
  '/estoque/balcao', //
  '/compras/painel', '/compras', '/compras/requisicoes', '/compras/pedidos', //
  '/patrimonio', '/patrimonio/inventario', '/patrimonio/bens', //
  '/servicos', '/servicos/ordens', '/servicos/ordem', //
  '/frota', '/frota/veiculos', '/frota/checklist', //
  '/placas',
};

/// Barra de baixo de cada módulo no celular (o estoque e o compras montam a deles pelo perfil).
const _barras = <ModuloId, List<DestinoBarra>>{
  ModuloId.compras: [
    DestinoBarra('Início', Icons.home_outlined, Icons.home_rounded, caminho: '/compras/painel'),
    DestinoBarra('Cotações', Icons.request_quote_outlined, Icons.request_quote_rounded, caminho: '/compras'),
    DestinoBarra('Pedidos', Icons.local_shipping_outlined, Icons.local_shipping_rounded, caminho: '/compras/pedidos'),
  ],
  ModuloId.patrimonio: [
    DestinoBarra('Início', Icons.home_outlined, Icons.home_rounded, caminho: '/patrimonio'),
    DestinoBarra('Conferir', Icons.fact_check_outlined, Icons.fact_check_rounded, caminho: '/patrimonio/inventario'),
    DestinoBarra('Bens', Icons.chair_outlined, Icons.chair_rounded, caminho: '/patrimonio/bens'),
  ],
  ModuloId.servicos: [
    DestinoBarra('Início', Icons.home_outlined, Icons.home_rounded, caminho: '/servicos'),
    DestinoBarra('Ordens', Icons.construction_outlined, Icons.construction_rounded, caminho: '/servicos/ordens'),
  ],
  ModuloId.frota: [
    DestinoBarra('Início', Icons.home_outlined, Icons.home_rounded, caminho: '/frota'),
    DestinoBarra('Checklist', Icons.fact_check_outlined, Icons.fact_check_rounded, caminho: '/frota/checklist'),
    DestinoBarra('Veículos', Icons.airport_shuttle_outlined, Icons.airport_shuttle_rounded, caminho: '/frota/veiculos'),
  ],
  ModuloId.identificacao: [DestinoBarra('Placas', Icons.nfc_outlined, Icons.nfc_rounded, caminho: '/placas')],
};

/// A primeira tela de cada módulo no celular (o seletor de módulos leva para ela).
const inicioNoCelular = <ModuloId, String>{ModuloId.almoxarifado: '/estoque', ModuloId.compras: '/compras/painel', ModuloId.patrimonio: '/patrimonio', ModuloId.servicos: '/servicos', ModuloId.frota: '/frota', ModuloId.identificacao: '/placas'};

/// Moldura do celular no estilo dos apps: topo limpo (logo e avisos), a tela,
/// e embaixo uma barra flutuante em pílula com o botão redondo da IA ao
/// lado, que abre o "Pergunte ao estoque".
class CascaCelular extends ConsumerWidget {
  const CascaCelular({super.key, required this.caminho, required this.child});
  final String caminho;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(organizacaoProvider);
    final u = ref.watch(usuarioProvider);
    final telas = {
      for (final m in catalogoModulos.values)
        if (org.contratou(m.id))
          for (final t in m.todasAsTelas) t.caminho: t,
    };
    bool pode(String c) => telas[c] != null && (u?.podeVer(telas[c]!) ?? false);

    final perms = ref.watch(permissoesSistemaProvider);
    final ehGestor = podeFazer(u, PermissaoSistema.verBI, perms);
    final visaoOverride = ref.watch(visaoCelularOverrideProvider);
    final operacao = perfilEfetivoCelular(u?.cargo, visaoOverride) == PerfilCelular.operacao;
    final meus = [
      for (final m in catalogoModulos.values)
        if (org.contratou(m.id) && (u?.podeAbrir(m.id) ?? false) && inicioNoCelular.containsKey(m.id) && pode(inicioNoCelular[m.id]!)) m.id,
    ];
    final atualMod = moduloDoCaminho(caminho) ?? (meus.isEmpty ? ModuloId.almoxarifado : meus.first);
    final usarQrNaBarra = atualMod == ModuloId.almoxarifado && pode('/estoque/leitor');
    final pendentesSol = atualMod == ModuloId.compras ? ref.watch(requisicoesProvider).where((r) => r.pendenteAnalise).length : 0;
    final pendentesPed = atualMod == ModuloId.compras
        ? ref.watch(pedidosProvider).where((p) => !p.cancelado && (p.etapa == EtapaPedido.emitido || p.atrasado(ref.watch(hojeProvider)))).length
        : 0;
    final destinos = atualMod == ModuloId.compras
        ? <DestinoBarra>[
            if (ehGestor && pode('/compras/painel')) const DestinoBarra('Início', Icons.home_outlined, Icons.home_rounded, caminho: '/compras/painel'),
            if (!ehGestor && pode('/compras/requisicoes')) DestinoBarra('Solicit.', Icons.playlist_add_outlined, Icons.playlist_add_rounded, caminho: '/compras/requisicoes', badge: pendentesSol),
            if (pode('/compras')) const DestinoBarra('Cotações', Icons.request_quote_outlined, Icons.request_quote_rounded, caminho: '/compras'),
            if (pode('/compras/pedidos')) DestinoBarra('Pedidos', Icons.local_shipping_outlined, Icons.local_shipping_rounded, caminho: '/compras/pedidos', badge: pendentesPed),
            const DestinoBarra('Mais', Icons.grid_view_outlined, Icons.grid_view_rounded),
          ]
        : atualMod != ModuloId.almoxarifado && _barras.containsKey(atualMod)
        ? <DestinoBarra>[
            for (final d in _barras[atualMod]!)
              if (pode(d.caminho!)) d,
            const DestinoBarra('Mais', Icons.grid_view_outlined, Icons.grid_view_rounded),
          ]
        : <DestinoBarra>[
            if (pode('/estoque')) const DestinoBarra('Início', Icons.home_outlined, Icons.home_rounded, caminho: '/estoque'),
            if (operacao) ...[
              if (pode('/estoque/itens')) const DestinoBarra('Materiais', Icons.inventory_2_outlined, Icons.inventory_2_rounded, caminho: '/estoque/itens'),
              if (pode('/estoque/movimentacoes')) const DestinoBarra('Lançar', Icons.swap_vert_rounded, Icons.swap_vert_rounded, caminho: '/estoque/movimentacoes'),
            ] else ...[
              if (pode('/estoque/mapa')) const DestinoBarra('Mapa 3D', Icons.view_in_ar_outlined, Icons.view_in_ar_rounded, caminho: '/estoque/mapa'),
              if (pode('/estoque/relatorios')) const DestinoBarra('Relatórios', Icons.summarize_outlined, Icons.summarize_rounded, caminho: '/estoque/relatorios'),
            ],
            const DestinoBarra('Mais', Icons.grid_view_outlined, Icons.grid_view_rounded),
          ];
    final atual = destinos.indexWhere((d) => d.caminho == caminho);

    final cor = Theme.of(context).colorScheme.primary;
    final inicioMod = inicioNoCelular[atualMod] ?? '/estoque';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final router = GoRouter.of(context);
        if (router.canPop()) {
          router.pop();
        } else if (caminho != inicioMod) {
          context.go(inicioMod);
        } else {
          final m = ScaffoldMessenger.of(context);
          m.clearSnackBars();
          m.showSnackBar(const SnackBar(content: Text('Para encerrar a sessão, toque em Mais › Sair.')));
        }
      },
      child: Scaffold(
      backgroundColor: Cores.fundo,
      body: DecoratedBox(
        // leve tom da marca no topo, como nos apps
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .32], colors: [Color.lerp(Cores.fundo, cor, .08)!, Cores.fundo]),
        ),
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Positioned.fill(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
                      child: Row(
                        children: [
                          MarcaEmpresa(nome: org.nome, logo: org.logo, asset: org.brasao, altura: 38, largura: org.temMarca ? 70 : 38),
                          const SizedBox(width: 8),
                          // quem abre mais de um módulo troca por aqui
                          Expanded(
                            child: Center(
                              child: GestureDetector(
                                onTap: meus.length > 1 ? () => _trocarModulo(context, atualMod, meus) : null,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(child: FaixaModulo(atualMod, compacta: true)),
                                    if (meus.length > 1) const Icon(Icons.unfold_more_rounded, size: 18, color: Cores.textoSuave),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (usarQrNaBarra) ...[
                            _Redondo(
                              child: Builder(
                                builder: (ctx) => IconButton(
                                  tooltip: 'Pergunte ao estoque',
                                  icon: Icon(Icons.auto_awesome_rounded, color: cor),
                                  onPressed: () => abrirAssistenteEstoque(ctx, ref),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          const _Redondo(child: SinoAvisos()),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(padding: const EdgeInsets.only(bottom: 92), child: comTemaDoModulo(moduloDoCaminho(caminho), child)),
                    ),
                  ],
                ),
              ),
              // véu para o conteúdo sumir suave atrás da barra
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 110,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Cores.fundo.withValues(alpha: 0), Cores.fundo]),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16 + MediaQuery.paddingOf(context).bottom,
                child: Row(
                  children: [
                    Expanded(
                      child: PilulaBarra(destinos: destinos, atual: atual, aoTocar: (d) => d.caminho == null ? _abrirMais(context, ref, telas, pode, atualMod, meus) : context.go(d.caminho!)),
                    ),
                    const SizedBox(width: 12),
                    if (usarQrNaBarra)
                      BotaoFlutuanteCelular(
                        icone: Icons.qr_code_scanner_rounded,
                        rotulo: 'Ler QR',
                        dica: 'Ler QR, código ou placa',
                        aoTocar: () => context.go('/estoque/leitor'),
                      )
                    else
                      Builder(
                        builder: (ctx) => BotaoFlutuanteCelular(
                          icone: Icons.auto_awesome_rounded,
                          dica: 'Pergunte ao estoque',
                          aoTocar: () => abrirAssistenteEstoque(ctx, ref),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// Troca de módulo: os que a pessoa abre, cada um com a cor e o emblema dele.
  void _trocarModulo(BuildContext context, ModuloId atual, List<ModuloId> meus) => mostrarModal<void>(
    context,
    titulo: 'Trocar de módulo',
    subtitulo: 'Os módulos que você abre neste celular.',
    conteudo: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in meus)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CartaoCelular(
              cor: m == atual ? Color.lerp(Colors.white, m.cor, .08) : null,
              aoTocar: () {
                Navigator.pop(ctx);
                context.go(inicioNoCelular[m]!);
              },
              child: Row(
                children: [
                  EmblemaModulo(m, tamanho: 40),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.nomePara(TipoOrganizacao.empresa), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(m.descricao, style: Theme.of(ctx).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (m == atual) Icon(Icons.check_circle_rounded, color: m.cor) else const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  /// "Mais": o pouco que não entra na barra, os outros módulos e quem está usando o app.
  void _abrirMais(BuildContext context, WidgetRef ref, Map<String, TelaModulo> telas, bool Function(String) pode, ModuloId atualMod, List<ModuloId> meus) {
    final u = ref.read(usuarioProvider);
    final operacao = perfilEfetivoCelular(u?.cargo, ref.read(visaoCelularOverrideProvider)) == PerfilCelular.operacao;
    // quem opera tem ler a etiqueta e o inventário nos cartões de Lançamentos:
    // aqui sobra só a validade
    const noMaisDaOperacao = ['/estoque/validade'];
    const noMaisDaGestao = [
      '/estoque/leitor',
      '/estoque/itens',
      '/estoque/movimentacoes',
      '/estoque/inventario',
      '/estoque/validade',
      '/estoque/requisicoes',
      '/estoque/balcao',
      '/estoque/atendimentos',
    ];
    const noMaisCompras = ['/compras/requisicoes', '/compras/painel'];
    final lista = [
      if (atualMod == ModuloId.almoxarifado)
        for (final c in operacao ? noMaisDaOperacao : noMaisDaGestao)
          if (pode(c)) telas[c]!,
      if (atualMod == ModuloId.compras)
        for (final c in noMaisCompras)
          if (pode(c) && c != caminho) telas[c]!,
      // os outros módulos da pessoa entram como atalho para o início deles
      for (final m in meus)
        if (m != atualMod) TelaModulo(caminho: inicioNoCelular[m]!, titulo: m.nomePara(TipoOrganizacao.empresa), descricao: m.descricao, icone: m.icone, construir: (_) => const SizedBox.shrink()),
    ];
    mostrarModal<void>(
      context,
      titulo: 'Mais',
      subtitulo: 'As outras telas que funcionam no celular.',
      conteudo: (ctx) {
        final t = Theme.of(ctx).textTheme;
        final cor = Theme.of(ctx).colorScheme.primary;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (u != null) ...[
              Superficie(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      child: Text(u.iniciais, style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: Espaco.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(u.nome, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                          Text(u.unidade ?? u.cargo.rotulo, style: t.bodySmall),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        ref.read(visaoCelularOverrideProvider.notifier).definir(null);
                        ref.read(filialAtivaProvider.notifier).definir(null);
                        ref.invalidate(empresaEditadaProvider);
                        if (ref.read(bancoComprasAtivoProvider)) ref.read(bancoComprasProvider).desligar();
                        if (ref.read(bancoAtivoProvider)) ref.read(bancoEstoqueProvider).sair();
                        ref.read(usuarioProvider.notifier).sair();
                      },
                      child: const Text('Sair'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Espaco.m),
              if (podeAlternarVisaoCelular(u.cargo) && atualMod == ModuloId.almoxarifado) ...[
                Text('VISÃO DO APP', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: .8)),
                const SizedBox(height: Espaco.p),
                SeletorVisaoCelular(
                  operacao: operacao,
                  aoMudar: (usarOperacao) {
                    ref.read(visaoCelularOverrideProvider.notifier).definir(usarOperacao ? PerfilCelular.operacao : PerfilCelular.gestao);
                    Navigator.pop(ctx);
                    context.go('/estoque');
                  },
                ),
                const SizedBox(height: Espaco.m),
              ],
              if (ref.read(empresasGrupoProvider).pontosApoio.length > 1) ...[
                CampoRotulado(
                  rotulo: 'Filial ativa',
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: ref.read(filialAtivaProvider),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Todas as filiais', maxLines: 1, softWrap: false)),
                      for (final f in ref.read(empresasGrupoProvider).pontosApoio) DropdownMenuItem<String?>(value: f, child: Text(f, maxLines: 1, softWrap: false)),
                    ],
                    onChanged: (v) {
                      ref.read(filialAtivaProvider.notifier).definir(v);
                      Navigator.pop(ctx);
                    },
                  ),
                ),
                const SizedBox(height: Espaco.m),
              ],
            ],
            Superficie(
              padding: EdgeInsets.zero,
              child: Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(Raio.g),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (i, tela) in lista.indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 60),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: Espaco.g, vertical: 2),
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(color: cor.withValues(alpha: .08), borderRadius: BorderRadius.circular(Raio.p)),
                          child: Icon(tela.icone, size: 19, color: cor),
                        ),
                        title: Text(tela.titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: tela.descricao == null ? null : Text(tela.descricao!),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
                        onTap: () {
                          Navigator.pop(ctx);
                          context.go(tela.caminho);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Redondo extends StatelessWidget {
  const _Redondo({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: .06), blurRadius: 12)],
    ),
    child: child,
  );
}
