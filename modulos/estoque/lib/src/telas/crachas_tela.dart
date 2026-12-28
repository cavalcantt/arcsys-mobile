import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../widgets/balcao_partes.dart';

const _urlBase = String.fromEnvironment('URL_PLACAS', defaultValue: 'https://arcsys-mobile.web.app');

/// Link gravado no crachá (NFC e QR): encostou no tablet, o balcão já abre
/// com a pessoa identificada.
String linkCracha(PessoaGrupo p) => '$_urlBase/estoque/balcao?pessoa=${p.codigo}';

/// Quem retira material e o crachá de cada um.
class CrachasTela extends ConsumerStatefulWidget {
  const CrachasTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Pessoas e crachás', texto: 'Quem pega material no almoxarifado. Não precisa de login: a pessoa se identifica no balcão pelo crachá ou pelo nome.'),
    PassoAjuda(
      alvo: 'lista',
      titulo: 'Crachá',
      texto: 'O crachá tem o QR e um chip NFC com o mesmo link. Encostando no tablet, o balcão já abre com a pessoa. "Gravar no NFC" funciona no Chrome do Android.',
    ),
  ];

  @override
  ConsumerState<CrachasTela> createState() => _CrachasTelaState();
}

class _CrachasTelaState extends ConsumerState<CrachasTela> {
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final grupo = ref.watch(empresasGrupoProvider);
    final cad = ref.watch(cadastrosProvider);
    final q = _busca.trim().toLowerCase();
    final lista = [
      for (final p in grupo.pessoas)
        if (q.isEmpty || '${p.nome} ${p.funcao ?? ''}'.toLowerCase().contains(q)) p,
    ]..sort((a, b) => a.nome.compareTo(b.nome));
    return TelaPadrao(
      titulo: 'Pessoas e crachás',
      subtitulo: 'Quem retira material e o crachá NFC e QR de cada um',
      passos: CrachasTela.passos,
      filhos: [
        BarraFiltros(dica: 'Buscar pessoa', aoBuscar: (v) => setState(() => _busca = v)),
        BarraAcoesLista(
          contagem: Formato.plural(lista.length, 'pessoa'),
          acoes: [FilledButton.icon(onPressed: () => _nova(context, grupo, cad), icon: const Icon(Icons.person_add_alt_1_rounded, size: 18), label: const Text('Nova pessoa'))],
        ),
        AlvoAjuda(
          id: 'lista',
          child: ListaCartoes<PessoaGrupo>(
            itens: lista,
            vazio: const EstadoVazio(titulo: 'Ninguém encontrado', texto: 'Mude a busca.'),
            cartao: (p) => CartaoItem(
              inicio: AvatarPessoa(p.nome, tamanho: 44),
              titulo: p.nome,
              subtitulo: [?p.funcao, grupo.empresa(p.empresa)?.nome ?? p.empresa, ?cad.setor(p.setor ?? '')?.nome].join(' · '),
              etiquetas: [
                Etiqueta(p.codigo, cor: Cores.textoSuave),
                if (!p.ativo) const Etiqueta('Inativa', cor: Cores.textoSuave),
              ],
              onTap: () => _cracha(context, p, grupo),
            ),
          ),
        ),
      ],
    );
  }

  void _cracha(BuildContext context, PessoaGrupo p, GrupoEmpresas grupo) => mostrarModal<void>(
    context,
    titulo: 'Crachá de ${p.nome}',
    subtitulo: 'Imprima, cole no crachá e grave o mesmo link no chip NFC',
    conteudo: (ctx) => Center(
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(Espaco.gg),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Raio.g), boxShadow: Sombras.media),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AvatarPessoa(p.nome, tamanho: 64),
            const SizedBox(height: Espaco.m),
            Text(
              p.nome,
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(grupo.empresa(p.empresa)?.nome ?? '', textAlign: TextAlign.center, style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: Espaco.g),
            QrImageView(data: linkCracha(p), size: 170, padding: EdgeInsets.zero),
            const SizedBox(height: Espaco.p),
            Text(p.codigo, style: Theme.of(ctx).textTheme.titleMedium?.copyWith(letterSpacing: 2, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar')),
      if (nfcDisponivel)
        FilledButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            messenger.showSnackBar(const SnackBar(content: Text('Encoste o crachá no celular...')));
            try {
              await gravarLinkNfc(linkCracha(p));
              messenger.showSnackBar(const SnackBar(content: Text('Crachá gravado.')));
            } catch (e) {
              messenger.showSnackBar(SnackBar(content: Text('$e')));
            }
          },
          icon: const Icon(Icons.nfc_rounded),
          label: const Text('Gravar no NFC'),
        ),
    ],
  );

  void _nova(BuildContext context, GrupoEmpresas grupo, Cadastros cad) {
    final nome = TextEditingController();
    final funcao = TextEditingController();
    var empresa = grupo.ativas.first.codigo;
    String? setor;
    mostrarModal<void>(
      context,
      titulo: 'Nova pessoa',
      subtitulo: 'Quem vai retirar material no almoxarifado',
      conteudo: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: nome,
              decoration: const InputDecoration(labelText: 'Nome completo'),
            ),
            const SizedBox(height: Espaco.g),
            TextField(
              controller: funcao,
              decoration: const InputDecoration(labelText: 'Função (ex.: Cozinha, Motorista)'),
            ),
            const SizedBox(height: Espaco.g),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: empresa,
              decoration: const InputDecoration(labelText: 'Empresa (CNPJ)'),
              items: [for (final e in grupo.ativas) DropdownMenuItem(value: e.codigo, child: Text('${e.nome} · ${e.cnpj}'))],
              onChanged: (v) => set(() => empresa = v ?? empresa),
            ),
            const SizedBox(height: Espaco.g),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: setor,
              decoration: const InputDecoration(labelText: 'Setor (ajuda o balcão a sugerir os materiais)'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Sem setor')),
                for (final s in cad.setoresAtivos) DropdownMenuItem(value: s.codigo, child: Text(s.nome)),
              ],
              onChanged: (v) => set(() => setor = v),
            ),
          ],
        ),
      ),
      acoes: (ctx) => [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final n = ref.read(empresasGrupoProvider.notifier);
            try {
              n.salvarPessoa(PessoaGrupo(codigo: n.proximaPessoa(), nome: nome.text, empresa: empresa, setor: setor, funcao: funcao.text.trim().isEmpty ? null : funcao.text.trim()));
              Navigator.pop(ctx);
            } on ArgumentError catch (e) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${e.message}')));
            }
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
