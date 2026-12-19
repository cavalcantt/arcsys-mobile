import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/placa.dart';

/// O que abre quando alguém lê a placa (/i/EST-0001): conta a leitura e vai
/// direto para a operação. Placa desativada ou desconhecida mostra o motivo.
class ResolverPlacaTela extends ConsumerStatefulWidget {
  const ResolverPlacaTela({super.key, required this.codigo});
  final String codigo;

  @override
  ConsumerState<ResolverPlacaTela> createState() => _ResolverPlacaTelaState();
}

class _ResolverPlacaTelaState extends ConsumerState<ResolverPlacaTela> {
  String? _problema;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _resolver());
  }

  /// Endereço da operação com o filtro da placa (categoria, família, item e o nome dele).
  static String _comFiltro(String rota, PlacaAberta p) {
    final uri = Uri.parse(rota);
    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      if (p.categoria != null) 'cat': p.categoria!,
      if (p.familia != null) 'fam': p.familia!,
      if (p.item != null) 'item': p.item!,
      if (p.nomeDoFiltro != null) 'filtro': p.nomeDoFiltro!,
    }).toString();
  }

  Future<void> _resolver() async {
    if (!mounted) return;
    final codigo = widget.codigo.toUpperCase();
    // com login: a placa vem do banco, que registra a leitura e diz o filtro
    final abrirNoBanco = ref.read(abrirPlacaNoBancoProvider);
    if (abrirNoBanco != null) {
      try {
        final p = await abrirNoBanco(codigo);
        if (!mounted) return;
        final acao = RegrasPlaca.acao(p.acao, ref.read(acoesPlacaProvider));
        if (acao == null) return setState(() => _problema = 'A ação desta placa não está contratada.');
        context.go(_comFiltro(acao.rota(p.local, p.endereco, codigo), p));
      } catch (e) {
        if (mounted) setState(() => _problema = e is StateError ? e.message : 'Não deu para abrir a placa $codigo. Confira a internet e tente de novo.');
      }
      return;
    }
    final placa = ref.read(placasProvider).where((p) => p.codigo == codigo).firstOrNull;
    if (placa == null) return setState(() => _problema = 'A placa $codigo não está cadastrada. Avise o responsável pelo estoque.');
    if (!placa.ativa) return setState(() => _problema = 'A placa $codigo está desativada.');
    final acao = RegrasPlaca.acao(placa.acao, ref.read(acoesPlacaProvider));
    if (acao == null) return setState(() => _problema = 'A ação desta placa não está contratada.');
    ref.read(placasProvider.notifier).registrarLeitura(codigo, quem: ref.read(usuarioProvider)?.nome);
    context.go(acao.rota(placa.local, placa.endereco, placa.codigo));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(Espaco.xg),
        child: _problema == null
            ? const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: Espaco.g),
                  Text('Abrindo a placa...'),
                ],
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.nfc_rounded, size: 48, color: Cores.alerta),
                    const SizedBox(height: Espaco.g),
                    Text(_problema!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: Espaco.g),
                    FilledButton(onPressed: () => context.go('/'), child: const Text('Ir para o início')),
                  ],
                ),
              ),
      ),
    ),
  );
}
