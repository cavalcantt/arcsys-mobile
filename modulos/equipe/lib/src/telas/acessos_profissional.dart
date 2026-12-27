import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/equipe.dart';

/// Bloco compartilhado de exceções individuais por profissional (celular e desktop).
class AcessosPorProfissional extends ConsumerWidget {
  const AcessosPorProfissional({
    super.key,
    required this.profissional,
    required this.ativos,
    required this.aoEscolher,
    required this.grupos,
    required this.regras,
  });

  final Profissional? profissional;
  final List<Profissional> ativos;
  final ValueChanged<String> aoEscolher;
  final List<TelasDoModulo> grupos;
  final RegrasCargo regras;

  void _alternarTela(WidgetRef ref, Profissional p, ModuloId modId, TelaModulo tela, bool liberar) {
    final extras = {...p.telasExtras}..remove(tela.caminho);
    final ocultas = {...p.telasOcultas}..remove(tela.caminho);
    final padrao = RegrasAcesso.cargoVe(tela, p.cargo, regras);
    if (liberar != padrao) {
      (liberar ? extras : ocultas).add(tela.caminho);
    }
    final modulos = liberar && !p.modulos.contains(modId) ? {...p.modulos, modId} : p.modulos;
    ref.read(profissionaisProvider.notifier).salvar(
          p.copyWith(modulos: modulos, telasExtras: extras, telasOcultas: ocultas),
        );
  }

  void _voltarPadrao(WidgetRef ref, Profissional p) {
    ref.read(profissionaisProvider.notifier).salvar(
          p.copyWith(telasExtras: const {}, telasOcultas: const {}),
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(organizacaoProvider);
    final t = Theme.of(context).textTheme;
    final p = profissional;
    if (ativos.isEmpty || p == null) {
      return const EstadoVazio(
        titulo: 'Nenhum profissional ativo',
        texto: 'Cadastre um profissional em Equipe para ajustar exceções individuais.',
        icone: Icons.group_off_outlined,
      );
    }
    final totalExc = p.telasExtras.length + p.telasOcultas.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CampoRotulado(
          rotulo: 'Profissional',
          child: DropdownButtonFormField<String>(
            key: ValueKey('prof_${p.codigo}'),
            isExpanded: true,
            initialValue: p.codigo,
            items: [
              for (final a in ativos)
                DropdownMenuItem(
                  value: a.codigo,
                  child: Text('${a.nome} · ${a.cargo.rotulo}', maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v != null) aoEscolher(v);
            },
          ),
        ),
        const SizedBox(height: Espaco.m),
        if (totalExc > 0) ...[
          Superficie(
            padding: const EdgeInsets.all(Espaco.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Espaco.p,
                  runSpacing: Espaco.xs,
                  children: [
                    Etiqueta(p.cargo.rotulo, cor: Cores.info),
                    Etiqueta(Formato.plural(totalExc, 'exceção individual', 'exceções individuais'), cor: Cores.alerta),
                  ],
                ),
                const SizedBox(height: Espaco.p),
                OutlinedButton.icon(
                  onPressed: () => _voltarPadrao(ref, p),
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Voltar ao padrão'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Espaco.m),
        ] else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: Espaco.m),
            child: Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.xs,
              children: [
                Etiqueta(p.cargo.rotulo, cor: Cores.info),
                const Etiqueta('Segue o padrão do cargo', cor: Cores.textoSuave),
              ],
            ),
          ),
        ],
        for (final g in grupos)
          Padding(
            padding: const EdgeInsets.only(bottom: Espaco.m),
            child: Secao(
              titulo: g.id.nomePara(org.tipo),
              subtitulo: '${g.telas.length} telas · exceções valem só para ${p.nome.split(' ').first}',
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    for (final (i, tela) in g.telas.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      () {
                        final ve = RegrasAcesso.pessoaVe(tela, p, regras);
                        final exc = ve != RegrasAcesso.cargoVe(tela, p.cargo, regras);
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(tela.icone, size: 20, color: ve ? Cores.texto : Cores.textoFraco),
                          title: Text(tela.titulo, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                          subtitle: Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Etiqueta(
                                exc ? (ve ? 'Liberado só para esta pessoa' : 'Bloqueado só para esta pessoa') : 'Padrão do cargo',
                                cor: exc ? (ve ? Cores.sucesso : Cores.alerta) : Cores.textoSuave,
                              ),
                            ),
                          ),
                          value: ve,
                          onChanged: (v) => _alternarTela(ref, p, g.id, tela, v),
                        );
                      }(),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
