import 'package:compras/compras.dart';
import 'package:estoque/estoque.dart';
import 'package:equipe/equipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'avisos.dart';
import 'casca_celular.dart';
import 'catalogo.dart';
import 'entrar_tela.dart';
import 'identidade_modulo.dart';

/// Moldura do portal das empresas: menu lateral (ou gaveta no celular) com os módulos.
/// Módulos não contratados aparecem com cadeado, como vitrine.
class Casca extends ConsumerWidget {
  const Casca({super.key, required this.caminho, required this.child});
  final String caminho;
  final Widget child;

  /// Mudou o cadastro ou as regras: a sessão de quem está dentro acompanha.
  void _atualizarSessao(WidgetRef ref) {
    final u = ref.read(usuarioProvider);
    if (u == null) return;
    final p = ref.read(profissionaisProvider).where((p) => p.nome == u.nome).firstOrNull;
    if (p == null) return;
    if (!p.ativo) return ref.read(usuarioProvider.notifier).sair();
    ref.read(usuarioProvider.notifier).entrar(usuarioDoProfissional(ref, p));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(profissionaisProvider, (_, _) => _atualizarSessao(ref));
    ref.listen(regrasCargoProvider, (_, _) => _atualizarSessao(ref));
    // pelo menor lado: celular deitado continua celular (o mapa gira)
    final largo = MediaQuery.sizeOf(context).shortestSide >= Quebra.celular;
    final menu = _Menu(caminho: caminho);
    if (largo) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(width: 276, child: menu),
            const VerticalDivider(width: 1),
            Expanded(
              child: Builder(
                builder: (context) {
                  final mod = moduloDoCaminho(caminho);
                  return Column(
                    children: [
                      if (mod != null) FaixaModulo(mod),
                      Expanded(child: comTemaDoModulo(mod, child)),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      );
    }
    // celular: barra de navegação embaixo e só as telas do dia a dia
    return CascaCelular(caminho: caminho, child: child);
  }
}

class _Menu extends ConsumerStatefulWidget {
  const _Menu({required this.caminho});
  final String caminho;

  @override
  ConsumerState<_Menu> createState() => _MenuState();
}

class _MenuState extends ConsumerState<_Menu> {
  final TextEditingController _buscaCtrl = TextEditingController();
  bool _buscando = false;
  String _filtro = '';

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(municipioProvider);
    final u = ref.watch(usuarioProvider);
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final q = _filtro.trim().toLowerCase();
    final abertos = [
      for (final mod in catalogoModulos.values)
        if (m.contratou(mod.id) && (u?.podeAbrir(mod.id) ?? false)) mod,
    ];
    // módulos fora do contrato ficam escondidos do menu por enquanto (11/12/2026);
    // a vitrine volta trocando por: [for (final id in ModuloId.disponiveisPara(m.tipo)) if (!m.contratou(id)) id]
    const bloqueados = <ModuloId>[];

    void ir(String destino) {
      if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) Navigator.pop(context);
      context.go(destino);
    }

    return Material(
      color: Cores.superficie,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.g + 4, Espaco.g, Espaco.m),
              child: Container(
                padding: const EdgeInsets.all(Espaco.m),
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(Cores.superficie, cor, 0.08)!, Cores.fundo]),
                  borderRadius: BorderRadius.circular(Raio.g),
                  border: Border.all(color: Cores.borda),
                ),
                child: Row(
                  children: [
                    MarcaEmpresa(nome: m.nome, logo: m.logo, asset: m.brasao, cor: cor, altura: 44, largura: m.temMarca ? 76 : 44),
                    const SizedBox(width: Espaco.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.nomeCompleto, style: t.titleMedium?.copyWith(fontSize: 14)),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Pulso(cor: Cores.sucesso, tamanho: 5),
                              const SizedBox(width: 4),
                              Expanded(child: Text(m.ramo ?? 'Gestão empresarial', style: t.bodySmall)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SinoAvisos(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Espaco.m, 0, Espaco.m, Espaco.p),
              child: _buscando
                  ? TextField(
                      controller: _buscaCtrl,
                      autofocus: true,
                      onChanged: (v) => setState(() => _filtro = v),
                      decoration: InputDecoration(
                        hintText: 'Filtrar telas...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: IconButton(
                          tooltip: 'Fechar busca',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() {
                            _buscando = false;
                            _filtro = '';
                            _buscaCtrl.clear();
                          }),
                        ),
                      ),
                    )
                  : Toque(
                      onTap: () => setState(() => _buscando = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: Espaco.m, vertical: 9),
                        decoration: BoxDecoration(
                          color: Cores.fundo,
                          borderRadius: BorderRadius.circular(Raio.m),
                          border: Border.all(color: Cores.borda),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded, size: 17, color: Cores.textoFraco),
                            const SizedBox(width: Espaco.p),
                            Expanded(
                              child: Text('Buscar tela...', style: t.bodySmall?.copyWith(color: Cores.textoFraco)),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: Espaco.m),
                children: [
                  for (final mod in abertos) ...[
                    if (q.isEmpty) _TituloModulo(mod.id),
                    if ((u?.podeVer(mod.inicio) ?? false) && (q.isEmpty || mod.inicio.titulo.toLowerCase().contains(q)))
                      _ItemMenu(tela: mod.inicio, cor: mod.id.cor, ativo: widget.caminho == mod.inicio.caminho, aoTocar: () => ir(mod.inicio.caminho)),
                    for (final g in mod.grupos) ...[
                      Builder(
                        builder: (_) {
                          final visiveis = [
                            for (final tela in g.telas)
                              if (tela.mostrarNoMenu &&
                                  (!tela.somenteCelular || MediaQuery.sizeOf(context).shortestSide < Quebra.celular) &&
                                  (u?.podeVer(tela) ?? false) &&
                                  (q.isEmpty || tela.titulo.toLowerCase().contains(q)))
                                tela,
                          ];
                          if (visiveis.isEmpty) return const SizedBox.shrink();
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (g.titulo != null)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(Espaco.m, Espaco.m, Espaco.m, Espaco.xs),
                                  child: Text(
                                    g.titulo!.toUpperCase(),
                                    style: t.bodySmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: Cores.textoFraco),
                                  ),
                                ),
                              for (final tela in visiveis) _ItemMenu(tela: tela, cor: mod.id.cor, ativo: widget.caminho.startsWith(tela.caminho), aoTocar: () => ir(tela.caminho)),
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                  if (bloqueados.isNotEmpty && q.isEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: Espaco.g),
                      child: Divider(),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Espaco.m, 0, Espaco.m, Espaco.xs),
                      child: Text(
                        'OUTROS MÓDULOS',
                        style: t.bodySmall?.copyWith(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .8, color: Cores.textoFraco),
                      ),
                    ),
                    for (final id in bloqueados)
                      ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.m)),
                        leading: Icon(id.icone, size: 20, color: Cores.textoFraco),
                        title: Text(id.nomePara(m.tipo), style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
                        trailing: const Icon(Icons.lock_outline_rounded, size: 16, color: Cores.textoFraco),
                        onTap: () => _mostrarModulo(context, id),
                      ),
                  ],
                ],
              ),
            ),
            if (u != null)
              Padding(
                padding: const EdgeInsets.all(Espaco.m),
                child: Container(
                  padding: const EdgeInsets.all(Espaco.m),
                  decoration: BoxDecoration(
                    color: Cores.fundo,
                    borderRadius: BorderRadius.circular(Raio.g),
                    border: Border.all(color: Cores.borda),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(cor, Colors.white, 0.28)!, cor]),
                          borderRadius: BorderRadius.circular(Raio.m),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          u.iniciais,
                          style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: Espaco.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.nome, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 13.5)),
                            Text(u.unidade ?? u.cargo.rotulo, style: t.bodySmall),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Sair',
                        onPressed: () {
                          if (ref.read(bancoComprasAtivoProvider)) ref.read(bancoComprasProvider).desligar();
                          if (ref.read(bancoAtivoProvider)) ref.read(bancoEstoqueProvider).sair();
                          ref.read(usuarioProvider.notifier).sair();
                        },
                        icon: const Icon(Icons.logout_rounded, size: 19, color: Cores.textoSuave),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _mostrarModulo(BuildContext context, ModuloId id) => mostrarModal<void>(
    context,
    titulo: id.nomePara(TipoOrganizacao.empresa),
    subtitulo: 'Módulo disponível para contratar',
    conteudo: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EmblemaModulo(id, tamanho: 64),
        const SizedBox(height: Espaco.g),
        Text(descricaoModulos[id] ?? '', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Espaco.m),
        const DicaSistema(texto: 'Este módulo pode ser liberado no contrato. Ele entra no mesmo login e usa o mesmo cadastro de itens, fornecedores e pessoas.'),
      ],
    ),
    acoes: (context) => [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Entendi'))],
  );
}

class _TituloModulo extends StatelessWidget {
  const _TituloModulo(this.id);
  final ModuloId id;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Espaco.m, Espaco.p, Espaco.m, Espaco.p),
    child: Row(
      children: [
        EmblemaModulo(id, tamanho: 30),
        const SizedBox(width: Espaco.p),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(id.nomePara(TipoOrganizacao.empresa), style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Color.lerp(id.cor, Colors.black, .3))),
              Text(id.descricao, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ItemMenu extends StatefulWidget {
  const _ItemMenu({required this.tela, required this.cor, required this.ativo, required this.aoTocar});
  final TelaModulo tela;

  /// Cor do módulo da tela.
  final Color cor;
  final bool ativo;
  final VoidCallback aoTocar;

  @override
  State<_ItemMenu> createState() => _ItemMenuState();
}

class _ItemMenuState extends State<_ItemMenu> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cor = widget.cor;
    final corFundo = widget.ativo ? cor.withValues(alpha: .10) : (_hover ? Cores.fundo : Colors.transparent);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: corFundo,
            borderRadius: BorderRadius.circular(Raio.m),
            border: widget.ativo ? Border.all(color: cor.withValues(alpha: .18)) : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              dense: true,
              selected: widget.ativo,
              selectedTileColor: Colors.transparent,
              selectedColor: cor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Raio.m)),
              leading: widget.ativo
                  ? Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(cor, Colors.white, 0.25)!, cor]),
                        borderRadius: BorderRadius.circular(Raio.p),
                      ),
                      child: Icon(widget.tela.icone, size: 16, color: Colors.white),
                    )
                  : Icon(widget.tela.icone, size: 20, color: _hover ? cor : Cores.textoSuave),
              title: Text(widget.tela.titulo, style: TextStyle(fontWeight: widget.ativo ? FontWeight.w700 : FontWeight.w500, fontSize: 13.5)),
              trailing: widget.ativo
                  ? Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
                    )
                  : null,
              onTap: widget.aoTocar,
            ),
          ),
        ),
      ),
    );
  }
}
