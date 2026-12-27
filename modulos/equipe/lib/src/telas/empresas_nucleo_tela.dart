import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/banco_nucleo.dart';

/// Empresas (CNPJs) e suas filiais no Núcleo (hierarquia Grupo → Empresa → Filial).
class EmpresasNucleoTela extends ConsumerStatefulWidget {
  const EmpresasNucleoTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Empresas e filiais', texto: 'Primeiro cadastre a empresa (CNPJ) dentro do grupo, depois vincule as filiais dela. O nome de exibição é o que aparece no sistema; a razão social fica para notas e fiscal.'),
    PassoAjuda(alvo: 'empresas', titulo: 'Empresas', texto: 'Cada empresa tem nome de exibição, razão social opcional, CNPJ válido e ramo.'),
    PassoAjuda(alvo: 'filiais', titulo: 'Filiais', texto: 'Toque em uma filial para editar ou em "Nova filial" para vincular uma unidade à empresa (com CNPJ e endereço opcionais).'),
  ];

  @override
  ConsumerState<EmpresasNucleoTela> createState() => _EmpresasNucleoTelaState();
}

class _EmpresasNucleoTelaState extends ConsumerState<EmpresasNucleoTela> {
  String _busca = '';
  int _filtro = 0;

  Future<void> _abrirEmpresa({EmpresaGrupo? editar}) {
    final notifier = ref.read(empresasGrupoProvider.notifier);
    final nome = TextEditingController(text: editar?.nome);
    final razao = TextEditingController(text: editar?.razaoSocial);
    final cnpj = TextEditingController(text: editar?.cnpj);
    final endereco = TextEditingController(text: editar?.endereco);
    var ramo = editar?.ramo ?? RamoEmpresa.outro;
    var ativo = editar?.ativo ?? true;

    return abrirFormularioSimples(
      context,
      titulo: editar == null ? 'Nova empresa' : 'Editar ${editar.nome}',
      subtitulo: editar == null ? 'Nome de exibição e dados fiscais (NF-e)' : editar.cnpj,
      sucesso: editar == null ? 'Empresa cadastrada.' : 'Empresa atualizada.',
      campos: (_, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nome,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome de exibição', hintText: 'Ex.: Santa Rita Saúde, Funerária Cardassi'),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: razao,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Razão social (fiscal / NF-e, opcional)', hintText: 'Ex.: AJMM Administradora de Serviços Ltda.'),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: cnpj,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'CNPJ', hintText: '00.000.000/0000-00'),
          ),
          const SizedBox(height: Espaco.m),
          DropdownButtonFormField<RamoEmpresa>(
            isExpanded: true,
            initialValue: ramo,
            decoration: const InputDecoration(labelText: 'Ramo de atuação'),
            items: [for (final r in RamoEmpresa.values) DropdownMenuItem(value: r, child: Text(r.rotulo))],
            onChanged: (v) => set(() => ramo = v ?? ramo),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: endereco,
            decoration: const InputDecoration(labelText: 'Endereço (opcional)', hintText: 'Ex.: Rua Bahia, 271 — Vila Mendonça'),
          ),
          if (editar != null) ...[
            const SizedBox(height: Espaco.p),
            InterruptorAtivo(ativo: ativo, aoMudar: (v) => set(() => ativo = v)),
          ],
        ],
      ),
      salvar: () => tentar(() {
        final razaoLimpa = razao.text.trim();
        final endLimpo = endereco.text.trim();
        final empresa = EmpresaGrupo(
          codigo: editar?.codigo ?? notifier.proximoCodigo(),
          nome: nome.text.trim(),
          razaoSocial: razaoLimpa.isEmpty ? null : razaoLimpa,
          cnpj: cnpj.text.trim(),
          ramo: ramo,
          endereco: endLimpo.isEmpty ? null : endLimpo,
          pontoApoio: editar?.pontoApoio ?? '',
          ativo: ativo,
        );
        notifier.salvar(empresa);
        if (ref.read(bancoNucleoAtivoProvider)) {
          ref.read(bancoNucleoProvider).salvarEmpresaGrupo(empresa);
        }
      }),
    );
  }

  Future<void> _confirmarExclusaoFilial(String nome) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Excluir $nome?'),
        content: const Text('A exclusão é definitiva. Se a filial já possuir vínculos no sistema, desative-a para manter o histórico.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Cores.perigo),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir filial'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    ref.read(empresasGrupoProvider.notifier).excluirFilial(nome);
    if (ref.read(bancoNucleoAtivoProvider)) {
      ref.read(bancoNucleoProvider).excluirFilial(nome);
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Filial excluída.')));
  }

  Future<void> _abrirFilial({String? atual}) {
    final grupo = ref.read(empresasGrupoProvider);
    final empresas = grupo.empresas;
    final opcoes = [for (final e in empresas) if (e.ativo) e];
    final empresasLista = opcoes.isNotEmpty ? opcoes : empresas;
    final banco = ref.read(bancoNucleoProvider);
    final empInicial = (atual != null ? banco.empresaDaFilial(atual) : null) ??
        empresasLista.firstOrNull?.codigo ??
        '';
    final detalhes = atual != null ? banco.detalhesDaFilial(atual) : null;
    var empresaCodigo = empInicial;
    var ativo = atual != null ? banco.filialAtiva(atual) : true;
    final nome = TextEditingController(text: atual);
    final razao = TextEditingController(text: detalhes?.razaoSocial);
    final cnpj = TextEditingController(text: detalhes?.cnpj);
    final endereco = TextEditingController(text: detalhes?.endereco);

    return abrirFormularioSimples(
      context,
      titulo: atual == null ? 'Nova filial' : 'Editar filial',
      subtitulo: 'Unidade vinculada a uma empresa do grupo',
      sucesso: atual == null ? 'Filial criada.' : 'Filial atualizada.',
      campos: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: empresasLista.any((e) => e.codigo == empresaCodigo) ? empresaCodigo : empresasLista.firstOrNull?.codigo,
            decoration: const InputDecoration(labelText: 'Empresa'),
            items: [for (final e in empresasLista) DropdownMenuItem(value: e.codigo, child: Text(e.nome))],
            onChanged: (v) => set(() => empresaCodigo = v ?? empresaCodigo),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: nome,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome de exibição da filial', hintText: 'Ex.: Filial 1 · Av. Prestes Maia'),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: razao,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Razão social (fiscal / NF-e, opcional)', hintText: 'Ex.: ICAL Serviços Administrativos Ltda.'),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: cnpj,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'CNPJ da filial (opcional)', hintText: '00.000.000/0000-00'),
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: endereco,
            decoration: const InputDecoration(labelText: 'Endereço (opcional)', hintText: 'Ex.: Av. Prestes Maia, 32 — Boa Vista'),
          ),
          if (atual != null) ...[
            const SizedBox(height: Espaco.p),
            InterruptorAtivo(ativo: ativo, aoMudar: (v) => set(() => ativo = v)),
            const SizedBox(height: Espaco.p),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Cores.perigo),
                onPressed: () {
                  Navigator.pop(ctx);
                  _confirmarExclusaoFilial(atual);
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Excluir filial'),
              ),
            ),
          ],
        ],
      ),
      salvar: () => tentar(() {
        if (empresaCodigo.isEmpty) throw ArgumentError('Cadastre uma empresa antes de criar a filial.');
        final cnpjLimpo = cnpj.text.trim();
        if (cnpjLimpo.isNotEmpty) {
          final digitos = cnpjLimpo.replaceAll(RegExp(r'\D'), '');
          if (digitos.length != 14) throw ArgumentError('O CNPJ tem 14 números.');
          if (!RegrasCadastro.cnpjValido(digitos)) throw ArgumentError('CNPJ inválido.');
        }
        final novo = nome.text.trim();
        ref.read(empresasGrupoProvider.notifier).salvarFilial(atual, novo, empresaCodigo: empresaCodigo);
        if (ref.read(bancoNucleoAtivoProvider)) {
          ref.read(bancoNucleoProvider).salvarFilial(
                atual,
                novo,
                empresaCodigo: empresaCodigo,
                razaoSocial: razao.text.trim(),
                cnpj: cnpjLimpo,
                endereco: endereco.text.trim(),
                ativo: ativo,
              );
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grupo = ref.watch(empresasGrupoProvider);
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final celular = MediaQuery.sizeOf(context).width < Quebra.celular;
    final q = RegrasCadastro.normalizar(_busca.trim());
    final empresas = [
      for (final e in grupo.empresas)
        if ((_filtro == 0 || (_filtro == 1 ? e.ativo : !e.ativo)) &&
            (q.isEmpty || RegrasCadastro.normalizar('${e.nome} ${e.razaoSocial ?? ''} ${e.cnpj} ${e.pontoApoio} ${e.ramo.rotulo}').contains(q)))
          e,
    ];

    final conteudo = [
      ParCelular(
        a: MiniCelular(icone: Icons.business_outlined, cor: cor, valor: '${grupo.empresas.where((e) => e.ativo).length}', rotulo: 'Empresas ativas'),
        b: MiniCelular(icone: Icons.store_mall_directory_outlined, cor: Cores.info, valor: '${grupo.pontosApoio.length}', rotulo: 'Filiais'),
      ),
      const SizedBox(height: 16),
      AlvoAjuda(
        id: 'empresas',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => _abrirEmpresa(),
              icon: const Icon(Icons.add_business_outlined, size: 18),
              label: const Text('Nova empresa (CNPJ)'),
            ),
            const SizedBox(height: Espaco.m),
            TextField(
              onChanged: (v) => setState(() => _busca = v),
              decoration: const InputDecoration(hintText: 'Buscar empresa, razão social, CNPJ ou filial', prefixIcon: Icon(Icons.search_rounded)),
            ),
            const SizedBox(height: Espaco.p),
            Wrap(
              spacing: Espaco.p,
              children: [
                ChoiceChip(label: const Text('Todas'), selected: _filtro == 0, onSelected: (_) => setState(() => _filtro = 0)),
                ChoiceChip(label: const Text('Ativas'), selected: _filtro == 1, onSelected: (_) => setState(() => _filtro = 1)),
                ChoiceChip(label: const Text('Inativas'), selected: _filtro == 2, onSelected: (_) => setState(() => _filtro = 2)),
              ],
            ),
            const SizedBox(height: Espaco.m),
            if (empresas.isEmpty)
              const EstadoVazio(titulo: 'Nenhuma empresa encontrada', texto: 'Cadastre a primeira empresa do grupo (ex.: Santa Rita Saúde).', icone: Icons.business_outlined)
            else
              for (final e in empresas)
                Padding(
                  padding: const EdgeInsets.only(bottom: Espaco.p),
                  child: CartaoItem(
                    inicio: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: (e.ativo ? cor : Cores.textoFraco).withValues(alpha: .10), borderRadius: BorderRadius.circular(Raio.p)),
                      child: Icon(Icons.business_rounded, size: 20, color: e.ativo ? cor : Cores.textoFraco),
                    ),
                    titulo: e.nome,
                    subtitulo: [
                      e.cnpj,
                      if ((e.razaoSocial ?? '').trim().isNotEmpty && e.razaoSocial!.trim().toLowerCase() != e.nome.trim().toLowerCase()) e.razaoSocial!.trim(),
                      if (e.pontoApoio.isNotEmpty) e.pontoApoio,
                    ].join('\n'),
                    etiquetas: [
                      Etiqueta(e.ramo.rotulo, cor: Cores.textoSuave),
                      if (!e.ativo) const Etiqueta('Inativa', cor: Cores.textoFraco),
                    ],
                    onTap: () => _abrirEmpresa(editar: e),
                  ),
                ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      AlvoAjuda(
        id: 'filiais',
        child: Secao(
          titulo: 'Filiais',
          subtitulo: grupo.empresas.isEmpty ? 'Cadastre uma empresa acima antes de adicionar filiais' : 'Unidades vinculadas às empresas do grupo',
          acao: OutlinedButton.icon(
            onPressed: grupo.empresas.isEmpty ? null : () => _abrirFilial(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Nova filial'),
          ),
          child: grupo.pontosApoio.isEmpty
              ? Text('Nenhuma filial cadastrada ainda.', style: t.bodySmall)
              : Wrap(
                  spacing: Espaco.p,
                  runSpacing: Espaco.p,
                  children: [
                    for (final f in grupo.pontosApoio)
                      () {
                        final ativa = ref.read(bancoNucleoProvider).filialAtiva(f);
                        return ActionChip(
                          avatar: Icon(Icons.location_on_outlined, size: 16, color: ativa ? null : Cores.textoFraco),
                          label: Text(ativa ? f : '$f (inativa)'),
                          onPressed: grupo.empresas.isEmpty ? null : () => _abrirFilial(atual: f),
                        );
                      }(),
                  ],
                ),
        ),
      ),
    ];

    if (celular) {
      return ListaCelular(
        filhos: [
          Text('Empresas e filiais', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 30)),
          const SizedBox(height: 4),
          Text('Empresas do grupo e suas filiais', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: 18),
          ...conteudo,
        ],
      );
    }
    return TelaPadrao(
      titulo: 'Empresas e filiais',
      subtitulo: 'Empresas do grupo e suas filiais',
      passos: EmpresasNucleoTela.passos,
      filhos: conteudo,
    );
  }
}
