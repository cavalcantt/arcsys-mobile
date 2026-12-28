import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../dados/providers.dart';
import '../dominio/placa.dart';

/// Placas no celular, no padrão do estoque: é aqui que se grava a tag
/// encostando o celular, se testa a placa e se ativa ou desativa. O link
/// gravado é o mesmo da web (/i/EST-0001), então a placa abre nos dois.
class PlacasCelular extends ConsumerWidget {
  const PlacasCelular({super.key});

  Future<void> _gravar(BuildContext context, String link) async {
    final m = ScaffoldMessenger.of(context);
    m.showSnackBar(const SnackBar(content: Text('Encoste a tag atrás do celular para gravar...')));
    try {
      await gravarLinkNfc(link);
      m.showSnackBar(SnackBar(content: Text('Tag gravada: $link')));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text(e is UnsupportedError ? '${e.message}' : 'Não gravou: $e')));
    }
  }

  /// Lê a placa (NFC ou QR) e vai para o que ela abre, como o funcionário faria.
  Future<void> _testar(BuildContext context) async {
    String? lido;
    if (nfcDisponivel) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Encoste o celular na placa...')));
      try {
        lido = await lerLinkNfc();
      } catch (_) {}
    }
    if (lido == null && context.mounted) lido = await lerCodigoComCamera(context, titulo: 'Testar a placa', subtitulo: 'Aponte para o QR da placa');
    if (lido == null || !context.mounted) return;
    final codigo = RegrasPlaca.codigoDoLink(lido);
    if (codigo == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Este código não é de uma placa do sistema.')));
      return;
    }
    context.go('/i/$codigo');
  }

  void _abrir(BuildContext context, WidgetRef ref, Placa p, String link, AcaoPlaca? a, Cadastros cad) => mostrarCartaoAcao<void>(
    context,
    construir: (ctx) => ConteudoCartaoAcao(
      ilustracao: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: sombraCartaoCelular),
        child: QrImageView(data: link, size: 150, padding: EdgeInsets.zero),
      ),
      titulo: '${p.codigo} · ${p.nome ?? a?.rotulo ?? p.acao}',
      texto: [cad.local(p.local)?.nome ?? p.local, if (p.endereco != null) 'prateleira ${p.endereco}', if (p.nomeDoFiltro != null) p.nomeDoFiltro!, if (!p.ativa) 'desativada'].join(' · '),
      miolo: TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Cores.perigo),
        onPressed: () async {
          final confirmar = await showDialog<bool>(
            context: ctx,
            builder: (d) => AlertDialog(
              title: Text('Excluir placa ${p.codigo}?'),
              content: const Text('A placa e o histórico de leituras dela serão apagados.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Cores.perigo),
                  onPressed: () => Navigator.pop(d, true),
                  child: const Text('Excluir'),
                ),
              ],
            ),
          );
          if (confirmar == true && ctx.mounted) {
            ref.read(placasProvider.notifier).excluir(p.codigo);
            Navigator.pop(ctx);
          }
        },
        icon: const Icon(Icons.delete_outline_rounded, size: 18),
        label: const Text('Excluir placa'),
      ),
      principal: p.ativa ? (nfcDisponivel ? 'Gravar a tag' : 'Testar a placa') : 'Ativar a placa',
      aoPrincipal: () {
        Navigator.pop(ctx);
        if (!p.ativa) {
          ref.read(placasProvider.notifier).alternar(p.codigo);
          return;
        }
        nfcDisponivel ? _gravar(context, link) : context.go('/i/${p.codigo}');
      },
      secundario: p.ativa ? 'Desativar a placa' : 'Fechar',
      aoSecundario: p.ativa
          ? () {
              ref.read(placasProvider.notifier).alternar(p.codigo);
              Navigator.pop(ctx);
            }
          : null,
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placas = ref.watch(placasProvider);
    final acoes = ref.watch(acoesPlacaProvider);
    final cad = ref.watch(cadastrosProvider);
    final base = ref.watch(urlBasePlacasProvider);
    final hoje = ref.watch(hojeProvider);
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final semUso = RegrasPlaca.semUso(placas, hoje);
    final leituras = placas.fold(0, (s, p) => s + p.leituras);
    return ListaCelular(
      filhos: [
        Text('Placas NFC e QR', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 32)),
        const SizedBox(height: 4),
        Text('Encoste o celular para gravar e testar', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
        const SizedBox(height: 18),
        DestaqueCelular(
          rotulo: 'Leituras desde a instalação',
          valor: leituras.toDouble(),
          formatar: (v) => Formato.inteiro(v.round()),
          emblema: Icon(Icons.nfc_rounded, size: 56, color: cor),
          chips: [
            ChipCelular(texto: Formato.plural(placas.where((p) => p.ativa).length, 'placa ativa', 'placas ativas'), cor: cor),
            if (!nfcDisponivel) const ChipCelular(texto: 'NFC desligado', cor: Cores.alerta),
          ],
        ),
        ParCelular(
          a: MiniCelular(icone: Icons.touch_app_outlined, cor: cor, valor: '${placas.where((p) => p.ultimaLeitura != null && hoje.difference(p.ultimaLeitura!).inDays < 7).length}', rotulo: 'Lidas na semana'),
          b: MiniCelular(icone: Icons.hourglass_empty_rounded, cor: semUso.isEmpty ? Cores.sucesso : Cores.alerta, valor: '${semUso.length}', rotulo: 'Sem uso há 30 dias'),
        ),
        const SizedBox(height: 16),
        AcaoCelular(icone: Icons.nfc_rounded, rotulo: 'Testar uma placa', aoTocar: () => _testar(context)),
        CabecaCelular(titulo: 'As placas', contagem: placas.length),
        ListaLinhasCelular(
          vazio: 'Nenhuma placa cadastrada. Crie no computador, em Placas NFC e QR.',
          linhas: [
            for (final p in placas)
              Builder(
                builder: (context) {
                  final a = RegrasPlaca.acao(p.acao, acoes);
                  final link = RegrasPlaca.link(base, p.codigo);
                  final parada = semUso.contains(p);
                  return LinhaCelular(
                    icone: a?.icone ?? Icons.nfc_rounded,
                    cor: !p.ativa ? Cores.textoFraco : (parada ? Cores.alerta : cor),
                    titulo: '${p.codigo} · ${p.nome ?? a?.rotulo ?? p.acao}',
                    detalhe: [cad.local(p.local)?.nome ?? p.local, if (p.endereco != null) p.endereco!, if (p.nome != null) a?.rotulo ?? p.acao, p.ultimaLeitura == null ? 'nunca lida' : '${p.leituras} leituras'].join(' · '),
                    direita: !p.ativa ? const ChipCelular(texto: 'Desativada', cor: Cores.textoSuave) : (parada ? const ChipCelular(texto: 'Sem uso', cor: Cores.alerta) : const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco)),
                    aoTocar: () => _abrir(context, ref, p, link, a, cad),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}
