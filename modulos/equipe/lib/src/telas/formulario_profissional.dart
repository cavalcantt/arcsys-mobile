import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/equipe.dart';

/// Novo profissional ou edição: dados, cargo, setor, módulos e, por último,
/// o que esta pessoa vê. Cada tela começa no padrão do cargo; mexer nela vira
/// uma exceção só desta pessoa.
Future<void> abrirProfissional(BuildContext context, WidgetRef ref, {Profissional? editar}) {
  final notifier = ref.read(profissionaisProvider.notifier);
  final grupos = ref.read(telasDoPortalProvider);
  final regras = ref.read(regrasCargoProvider);
  final setores = ref.read(cadastrosProvider).setores;
  final org = ref.read(organizacaoProvider);
  final nome = TextEditingController(text: editar?.nome);
  final cpf = TextEditingController(text: editar?.cpf);
  final telefone = TextEditingController(text: editar?.telefone);
  final email = TextEditingController(text: editar?.email);
  var cargo = editar?.cargo ?? Cargo.operacional;
  String? setor = editar?.setor;
  var ativo = editar?.ativo ?? true;
  final modulos = {...?editar?.modulos};
  if (modulos.isEmpty) modulos.addAll([for (final g in grupos) g.id]);
  final extras = {...?editar?.telasExtras};
  final ocultas = {...?editar?.telasOcultas};

  return abrirFormularioSimples(
    context,
    titulo: editar == null ? 'Novo profissional' : 'Editar ${editar.nome}',
    subtitulo: editar == null ? 'Nº ${notifier.proximoCodigo()} · o cargo já traz o acesso padrão' : 'Nº ${editar.codigo} · ${editar.cargo.rotulo}',
    sucesso: 'Profissional salvo.',
    campos: (ctx, set) {
      final t = Theme.of(ctx).textTheme;
      final rascunho = Profissional(codigo: editar?.codigo ?? '', nome: nome.text, cargo: cargo, modulos: modulos, telasExtras: extras, telasOcultas: ocultas);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: nome,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome completo'),
          ),
          const SizedBox(height: Espaco.m),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: cpf,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'CPF (opcional)', hintText: '000.000.000-00'),
                ),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: TextField(
                  controller: telefone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone (opcional)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espaco.m),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'E-mail (opcional)'),
          ),
          const SizedBox(height: Espaco.m),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Cargo>(
                  isExpanded: true,
                  initialValue: cargosEmpresa.contains(cargo) ? cargo : null,
                  decoration: const InputDecoration(labelText: 'Cargo'),
                  items: [for (final c in cargosEmpresa) DropdownMenuItem(value: c, child: Text(c.rotulo))],
                  onChanged: (v) => set(() {
                    cargo = v ?? cargo;
                    // trocou o cargo: as exceções antigas deixam de fazer sentido
                    extras.clear();
                    ocultas.clear();
                  }),
                ),
              ),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: setor != null && setores.any((s) => s.codigo == setor) ? setor : null,
                  decoration: const InputDecoration(labelText: 'Setor'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Sem setor')),
                    for (final s in setores) DropdownMenuItem<String?>(value: s.codigo, child: Text(s.nome)),
                  ],
                  onChanged: (v) => set(() => setor = v),
                ),
              ),
            ],
          ),
          if (editar != null) InterruptorAtivo(ativo: ativo, aoMudar: (v) => set(() => ativo = v)),
          const SizedBox(height: Espaco.g),
          Text('Módulos que abre', style: t.titleSmall),
          const SizedBox(height: Espaco.p),
          Wrap(
            spacing: Espaco.p,
            runSpacing: Espaco.p,
            children: [
              for (final g in grupos)
                FilterChip(
                  avatar: Icon(g.id.icone, size: 16),
                  label: Text(g.id.nomePara(org.tipo)),
                  selected: modulos.contains(g.id),
                  onSelected: (v) => set(() => v ? modulos.add(g.id) : modulos.remove(g.id)),
                ),
            ],
          ),
          const SizedBox(height: Espaco.g),
          Text('O que vê', style: t.titleSmall),
          Text('Começa no padrão do cargo. O que você mudar vale só para esta pessoa.', style: t.bodySmall),
          const SizedBox(height: Espaco.p),
          for (final g in grupos)
            if (modulos.contains(g.id)) ...[
              Padding(
                padding: const EdgeInsets.only(top: Espaco.m, bottom: 4),
                child: Row(
                  children: [
                    Icon(g.id.icone, size: 18, color: Cores.textoSuave),
                    const SizedBox(width: Espaco.p),
                    Text(g.id.nomePara(org.tipo), style: t.labelLarge),
                  ],
                ),
              ),
              for (final tela in g.telas)
                _LinhaTela(
                  tela: tela,
                  ve: RegrasAcesso.pessoaVe(tela, rascunho, regras),
                  doCargo: RegrasAcesso.cargoVe(tela, cargo, regras),
                  aoMudar: (v) => set(() {
                    extras.remove(tela.caminho);
                    ocultas.remove(tela.caminho);
                    final padrao = RegrasAcesso.cargoVe(tela, cargo, regras);
                    if (v != padrao) (v ? extras : ocultas).add(tela.caminho);
                  }),
                ),
            ],
        ],
      );
    },
    salvar: () => tentar(
      () => ref
          .read(profissionaisProvider.notifier)
          .salvar(
            Profissional(
              codigo: editar?.codigo ?? notifier.proximoCodigo(),
              nome: nome.text,
              cargo: cargo,
              modulos: modulos,
              cpf: cpf.text.trim().isEmpty ? null : cpf.text.trim(),
              telefone: telefone.text.trim().isEmpty ? null : telefone.text.trim(),
              email: email.text.trim().isEmpty ? null : email.text.trim(),
              setor: setor,
              ativo: ativo,
              telasExtras: extras,
              telasOcultas: ocultas,
            ),
          ),
    ),
  );
}

class _LinhaTela extends StatelessWidget {
  const _LinhaTela({required this.tela, required this.ve, required this.doCargo, required this.aoMudar});
  final TelaModulo tela;
  final bool ve;
  final bool doCargo;
  final ValueChanged<bool> aoMudar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final excecao = ve != doCargo;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(tela.icone, size: 18, color: ve ? Cores.texto : Cores.textoFraco),
          const SizedBox(width: Espaco.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tela.titulo, style: t.bodyMedium?.copyWith(color: ve ? Cores.texto : Cores.textoSuave)),
                Text(excecao ? (ve ? 'Liberado só para esta pessoa' : 'Escondido só desta pessoa') : 'Padrão do cargo', style: t.bodySmall?.copyWith(color: excecao ? Cores.alerta : Cores.textoFraco)),
              ],
            ),
          ),
          Switch(value: ve, onChanged: aoMudar),
        ],
      ),
    );
  }
}
