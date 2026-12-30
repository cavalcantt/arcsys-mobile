import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/banco_compras.dart';
import '../dados/providers.dart';
import '../dominio/compras.dart';
import '../dominio/mensagens.dart';

/// Fila de envio grátis (1 toque por fornecedor): abre o WhatsApp ou e-mail já
/// com a mensagem pronta e o link público para o fornecedor responder sozinho.
Future<void> abrirEnviarParaTodos(BuildContext context, WidgetRef ref, String codigo) => mostrarModal<void>(
  context,
  titulo: 'Enviar $codigo para todos',
  subtitulo: 'Cada toque abre a conversa do próximo fornecedor com o texto e o link prontos.',
  conteudo: (_) => _FilaEnvio(codigo: codigo),
);

class _FilaEnvio extends ConsumerStatefulWidget {
  const _FilaEnvio({required this.codigo});
  final String codigo;

  @override
  ConsumerState<_FilaEnvio> createState() => _FilaEnvioState();
}

class _FilaEnvioState extends ConsumerState<_FilaEnvio> {
  final _abertosAgora = <String>{};
  String? _enviandoAuto;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final org = ref.watch(organizacaoProvider);
    final bancoAtivo = ref.watch(bancoComprasAtivoProvider);
    final c = ref.watch(cotacoesProvider).where((x) => x.codigo == widget.codigo).firstOrNull;
    if (c == null) return const Text('Cotação não encontrada.');

    String? numeroDe(Fornecedor? f) => MensagemWhatsApp.numero(f?.telefone ?? '');
    String? emailDe(Fornecedor? f) => (f?.email?.trim().isNotEmpty ?? false) ? f!.email!.trim() : null;
    bool jaFoi(Proposta p) => _abertosAgora.contains(p.fornecedor) || p.enviadaEm != null;

    String montarTexto(Proposta p, Fornecedor? f) {
      final link = p.codigoDeAcesso == null ? null : MensagemWhatsApp.linkPublicoCotacao(p.codigoDeAcesso!);
      return MensagemWhatsApp.cotacao(
        empresa: org.nome,
        codigo: c.codigo,
        contato: f?.contato,
        responderAte: c.prazoResposta,
        observacao: c.observacao,
        link: link,
        itens: [for (final i in c.itens) (descricao: cad.item(i.item)?.descricao ?? i.item, quantidade: i.quantidade, unidade: cad.item(i.item)?.unidade ?? 'un')],
      );
    }

    Future<void> dispararAutomatico(Proposta p, {required bool porEmail}) async {
      final f = cad.fornecedor(p.fornecedor);
      final destino = porEmail ? emailDe(f) : numeroDe(f);
      if (destino == null) return;
      setState(() => _enviandoAuto = '${p.fornecedor}-${porEmail ? 'email' : 'wa'}');
      final res = await ref.read(bancoComprasProvider).enviarMensagemAutomatica(
        canal: porEmail ? 'email' : 'whatsapp',
        destino: destino,
        assunto: 'Pedido de cotação ${c.codigo} · ${org.nome}',
        mensagem: montarTexto(p, f),
        tipo: 'cotacao',
        codigoCotacao: c.codigo,
        fornecedor: p.fornecedor,
      );
      if (!mounted) return;
      setState(() {
        _enviandoAuto = null;
        if (res.ok) _abertosAgora.add(p.fornecedor);
      });
      if (res.ok && !jaFoi(p)) {
        ref.read(cotacoesProvider.notifier).marcarEnviada(c.codigo, p.fornecedor, meio: porEmail ? 'email' : 'whatsapp');
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.mensagem)));
    }

    Future<void> disparar(Proposta p, {required bool porEmail}) async {
      final f = cad.fornecedor(p.fornecedor);
      final texto = montarTexto(p, f);
      if (porEmail) {
        final email = emailDe(f);
        if (email == null) return;
        await launchUrl(MensagemEmail.link(email, 'Pedido de cotação ${c.codigo} · ${org.nome}', texto), mode: LaunchMode.externalApplication);
        if (!jaFoi(p)) ref.read(cotacoesProvider.notifier).marcarEnviada(c.codigo, p.fornecedor, meio: 'email');
      } else {
        final numero = numeroDe(f);
        if (numero == null) return;
        await launchUrl(MensagemWhatsApp.link(numero, texto), mode: LaunchMode.externalApplication);
        if (!jaFoi(p)) ref.read(cotacoesProvider.notifier).marcarEnviada(c.codigo, p.fornecedor);
      }
      if (mounted) setState(() => _abertosAgora.add(p.fornecedor));
    }

    final fila = [
      for (final p in c.propostas)
        if (!p.respondida && (numeroDe(cad.fornecedor(p.fornecedor)) != null || emailDe(cad.fornecedor(p.fornecedor)) != null)) p,
    ];
    final proximo = fila.where((p) => !jaFoi(p)).firstOrNull;
    final proxForn = proximo == null ? null : cad.fornecedor(proximo.fornecedor);
    final proxPorEmail = proximo != null && numeroDe(proxForn) == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Aviso(
          titulo: 'Disparo sem custo e sem risco de bloqueio',
          texto: 'As mensagens saem do WhatsApp ou e-mail deste celular, já com o link para o fornecedor responder sem login.',
          icone: Icons.smartphone_rounded,
          cor: Cores.info,
        ),
        const SizedBox(height: Espaco.m),
        if (proximo != null) ...[
          FilledButton.icon(
            onPressed: () => disparar(proximo, porEmail: proxPorEmail),
            icon: Icon(proxPorEmail ? Icons.mail_outline_rounded : Icons.chat_outlined, size: 18),
            label: Text('Enviar para ${proxForn?.nomeFantasia ?? proximo.fornecedor}'),
          ),
          const SizedBox(height: Espaco.m),
        ],
        for (final p in c.propostas)
          Builder(
            builder: (_) {
              final f = cad.fornecedor(p.fornecedor);
              final temWa = numeroDe(f) != null;
              final temEmail = emailDe(f) != null;
              final (selo, cor) = p.respondida
                  ? ('Respondeu', Cores.sucesso)
                  : jaFoi(p)
                  ? ('Enviada', Cores.info)
                  : (temWa || temEmail)
                  ? ('Na fila', Cores.textoSuave)
                  : ('Sem contato', Cores.alerta);
              return Padding(
                padding: const EdgeInsets.only(bottom: Espaco.p),
                child: Superficie(
                  padding: const EdgeInsets.all(Espaco.m),
                  raio: Raio.m,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(f?.nomeFantasia ?? p.fornecedor, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                          const SizedBox(width: Espaco.p),
                          Etiqueta(selo, cor: cor),
                        ],
                      ),
                      const SizedBox(height: Espaco.xs),
                      Text(
                        [if (temWa) f!.telefone!, if (temEmail) f!.email!, if (!temWa && !temEmail) 'Cadastre WhatsApp ou e-mail'].join(' · '),
                        style: t.bodySmall,
                      ),
                      if (!p.respondida && (temWa || temEmail)) ...[
                        const SizedBox(height: Espaco.p),
                        Wrap(
                          spacing: Espaco.p,
                          runSpacing: Espaco.p,
                          children: [
                            if (bancoAtivo && temWa)
                              FilledButton.tonalIcon(
                                onPressed: _enviandoAuto != null ? null : () => dispararAutomatico(p, porEmail: false),
                                icon: const Icon(Icons.bolt_rounded, size: 17),
                                label: Text(_enviandoAuto == '${p.fornecedor}-wa' ? 'Enviando…' : 'WhatsApp automático'),
                              ),
                            if (bancoAtivo && temEmail)
                              FilledButton.tonalIcon(
                                onPressed: _enviandoAuto != null ? null : () => dispararAutomatico(p, porEmail: true),
                                icon: const Icon(Icons.mark_email_read_outlined, size: 17),
                                label: Text(_enviandoAuto == '${p.fornecedor}-email' ? 'Enviando…' : 'E-mail automático'),
                              ),
                            if (temWa)
                              OutlinedButton.icon(
                                onPressed: () => disparar(p, porEmail: false),
                                icon: const Icon(Icons.chat_outlined, size: 17),
                                label: Text(jaFoi(p) ? 'Reenviar WhatsApp' : 'WhatsApp manual'),
                              ),
                            if (temEmail)
                              OutlinedButton.icon(
                                onPressed: () => disparar(p, porEmail: true),
                                icon: const Icon(Icons.mail_outline_rounded, size: 17),
                                label: Text(jaFoi(p) ? 'Reenviar e-mail' : 'E-mail manual'),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        if (proximo == null && fila.isNotEmpty)
          Text('Todos os fornecedores com contato já receberam.', style: t.bodyMedium?.copyWith(color: Cores.sucesso, fontWeight: FontWeight.w700)),
      ],
    );
  }
}
