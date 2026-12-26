import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/banco_nucleo.dart';

/// Empresas (CNPJs) e filiais (pontos de apoio) do grupo no Núcleo.
class EmpresasNucleoTela extends ConsumerStatefulWidget {
  const EmpresasNucleoTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Empresas e filiais', texto: 'As filiais são os pontos de apoio; as empresas são os CNPJs vinculados a cada filial.'),
    PassoAjuda(alvo: 'filiais', titulo: 'Filiais', texto: 'Toque em uma filial para renomear ou em "+ Nova filial" para cadastrar.'),
    PassoAjuda(alvo: 'empresas', titulo: 'Empresas (CNPJs)', texto: 'Cada empresa tem CNPJ válido, ramo e filial vinculada.'),
  ];

  @override
  ConsumerState<EmpresasNucleoTela> createState() => _EmpresasNucleoTelaState();
}

class _EmpresasNucleoTelaState extends ConsumerState<EmpresasNucleoTela> {
  String _busca = '';
  int _filtro = 0;

  Future<void> _abrirFilial({String? atual}) {
    final nome = TextEditingController(text: atual);
    return abrirFormularioSimples(
      context,
      titulo: atual == null ? 'Nova filial' : 'Editar filial',
      subtitulo: 'Ponto de apoio do grupo empresarial',
      sucesso: atual == null ? 'Filial criada.' : 'Filial atualizada.',
      campos: (_, _) => TextField(
        controller: nome,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nome da filial', hintText: 'Ex.: Araçatuba (central)'),
      ),
      salvar: () => tentar(() {
        final novo = nome.text.trim();
        ref.read(empresasGrupoProvider.notifier).salvarFilial(atual, novo);
        if (ref.read(bancoNucleoAtivoProvider)) {
          ref.read(bancoNucleoProvider).salvarFilial(atual, novo);
        }
      }),
    );
  }

  Future<void> _abrirEmpresa({EmpresaGrupo? editar}) {
    final grupo = ref.read(empresasGrupoProvider);
    final notifier = ref.read(empresasGrupoProvider.notifier);
    final pontos = grupo.pontosApoio;
    final nome = TextEditingController(text: editar?.nome);
    final cnpj = TextEditingController(text: editar?.cnpj);
    var ramo = editar?.ramo ?? RamoEmpresa.outro;
    var ponto = editar != null && pontos.contains(editar.pontoApoio) ? editar.pontoApoio : (pontos.firstOrNull ?? '');
    var ativo = editar?.ativo ?? true;

    return abrirFormularioSimples(
      context,
      titulo: editar == null ? 'Nova empresa' : 'Editar ${editar.nome}',
      subtitulo: editar == null ? 'Cadastre o CNPJ e vincule à filial' : editar.cnpj,
      sucesso: editar == null ? 'Empresa cadastrada.' : 'Empresa atualizada.',
      campos: (_, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nome,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da empresa'),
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
          if (pontos.isNotEmpty) ...[
            const SizedBox(height: Espaco.m),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: pontos.contains(ponto) ? ponto : pontos.first,
              decoration: const InputDecoration(labelText: 'Filial vinculada'),
              items: [for (final f in pontos) DropdownMenuItem(value: f, child: Text(f))],
              onChanged: (v) => set(() => ponto = v ?? ponto),
            ),
          ],
          if (editar != null) ...[
            const SizedBox(height: Espaco.p),
            InterruptorAtivo(ativo: ativo, aoMudar: (v) => set(() => ativo = v)),
          ],
        ],
      ),
      salvar: () => tentar(() {
        final empresa = EmpresaGrupo(
          codigo: editar?.codigo ?? notifier.proximoCodigo(),
          nome: nome.text.trim(),
          cnpj: cnpj.text.trim(),
          ramo: ramo,
          pontoApoio: ponto,
          ativo: ativo,
        );
        notifier.salvar(empresa);
        if (ref.read(bancoNucleoAtivoProvider)) {
          ref.read(bancoNucleoProvider).salvarEmpresaGrupo(empresa);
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
            (q.isEmpty || RegrasCadastro.normalizar('${e.nome} ${e.cnpj} ${e.pontoApoio} ${e.ramo.rotulo}').contains(q)))
          e,
    ];

    final conteudo = [
      ParCelular(
        a: MiniCelular(icone: Icons.business_outlined, cor: cor, valor: '${grupo.empresas.where((e) => e.ativo).length}', rotulo: 'Empresas ativas'),
        b: MiniCelular(icone: Icons.store_mall_directory_outlined, cor: Cores.info, valor: '${grupo.pontosApoio.length}', rotulo: 'Filiais'),
      ),
      const SizedBox(height: 16),
      AlvoAjuda(
        id: 'filiais',
        child: Secao(
          titulo: 'Filiais (pontos de apoio)',
          subtitulo: 'Toque para renomear ou adicione uma nova filial',
          acao: OutlinedButton.icon(
            onPressed: () => _abrirFilial(),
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
                      ActionChip(
                        avatar: const Icon(Icons.location_on_outlined, size: 16),
                        label: Text(f),
                        onPressed: () => _abrirFilial(atual: f),
                      ),
                  ],
                ),
        ),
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
              decoration: const InputDecoration(hintText: 'Buscar empresa, CNPJ ou filial', prefixIcon: Icon(Icons.search_rounded)),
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
              const EstadoVazio(titulo: 'Nenhuma empresa encontrada', texto: 'Mude o filtro ou cadastre uma nova empresa.', icone: Icons.business_outlined)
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
                    subtitulo: '${e.cnpj}\n${e.pontoApoio.isEmpty ? 'Sem filial' : e.pontoApoio}',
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
    ];

    if (celular) {
      return ListaCelular(
        filhos: [
          Text('Empresas e filiais', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6, fontSize: 30)),
          const SizedBox(height: 4),
          Text('CNPJs e pontos de apoio do grupo', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: 18),
          ...conteudo,
        ],
      );
    }
    return TelaPadrao(
      titulo: 'Empresas e filiais',
      subtitulo: 'CNPJs e pontos de apoio do grupo empresarial',
      passos: EmpresasNucleoTela.passos,
      filhos: conteudo,
    );
  }
}
