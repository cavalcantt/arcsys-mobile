import 'package:flutter/material.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'catalogo.dart';

/// Em que módulo a tela está, pelo começo do caminho (/patrimonio/bens → Patrimônio).
ModuloId? moduloDoCaminho(String caminho) {
  String raiz(String c) => c.split('/').where((p) => p.isNotEmpty).firstOrNull ?? '';
  final r = raiz(caminho);
  for (final m in catalogoModulos.values) {
    if (m.todasAsTelas.any((t) => raiz(t.caminho) == r)) return m.id;
  }
  return null;
}

/// Tema das telas do módulo: botões, ícones e destaques na cor dele.
Widget comTemaDoModulo(ModuloId? id, Widget child) => id == null
    ? child
    : Theme(
        data: temaPlataforma(primaria: id.cor),
        child: child,
      );

/// Emblema 3D do módulo: a ilustração quando existe (`assets/3d/modulo_<id>.png`),
/// senão o cubo 3D desenhado na cor do módulo com o ícone dele.
class EmblemaModulo extends StatelessWidget {
  const EmblemaModulo(this.id, {super.key, this.tamanho = 26});
  final ModuloId id;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Emblema3D(assetNome: 'modulo_${id.name}.png', iconeFallback: id.iconeAtivo, cor: id.cor, tamanho: tamanho, flutuar: false);
}

String _nomeCurto(ModuloId id) => switch (id) {
  ModuloId.almoxarifado => 'Estoque',
  ModuloId.compras => 'Compras',
  ModuloId.identificacao => 'Placas',
  ModuloId.servicos => 'Serviços',
  ModuloId.frota => 'Frota',
  ModuloId.patrimonio => 'Patrimônio',
  ModuloId.equipe => 'Equipe',
  ModuloId.financeiro => 'Financeiro',
  _ => id.nomePara(TipoOrganizacao.empresa),
};

/// Faixa no topo da tela com o módulo atual: emblema, nome e o que ele faz.
/// Sem borda colorida: o módulo se identifica pelo emblema e pela etiqueta.
class FaixaModulo extends StatelessWidget {
  const FaixaModulo(this.id, {super.key, this.compacta = false});
  final ModuloId id;

  /// No celular: só o emblema e o nome curto em uma linha.
  final bool compacta;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final nome = id.nomePara(TipoOrganizacao.empresa);
    if (compacta) {
      return Container(
        padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
        decoration: BoxDecoration(color: Color.lerp(Colors.white, id.cor, .10), borderRadius: BorderRadius.circular(Raio.total)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmblemaModulo(id, tamanho: 22),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _nomeCurto(id),
                  maxLines: 1,
                  softWrap: false,
                  style: t.labelLarge?.copyWith(color: Color.lerp(id.cor, Colors.black, .25), fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Espaco.xg, vertical: Espaco.m),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Color.lerp(Colors.white, id.cor, .09)!, Cores.fundo], stops: const [0, .7]),
      ),
      child: Row(
        children: [
          EmblemaModulo(id, tamanho: 36),
          const SizedBox(width: Espaco.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  nome,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Color.lerp(id.cor, Colors.black, .3)),
                ),
                Text(id.descricao, style: t.bodySmall?.copyWith(color: Cores.textoSuave)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: id.cor.withValues(alpha: .12), borderRadius: BorderRadius.circular(Raio.total)),
            child: Text(
              'Módulo $nome',
              style: t.labelMedium?.copyWith(color: Color.lerp(id.cor, Colors.black, .2), fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
