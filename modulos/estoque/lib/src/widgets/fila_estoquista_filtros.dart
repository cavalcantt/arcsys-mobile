import 'package:flutter/material.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

/// Grupos de filtro da fila do estoquista no celular.
enum GrupoFila {
  entregar('Entregar', 'Entregar no balcão', Icons.back_hand_outlined, Cores.perigo),
  enviar('Enviar', 'Separar e enviar', Icons.local_shipping_outlined, null),
  receber('Receber', 'Receber no local', Icons.move_to_inbox_outlined, Cores.inclusao),
  contar('Contagem e validade', 'Contagem e validade', Icons.fact_check_outlined, Cores.info),
  gestor('Esperando gestor', 'Esperando gestor', Icons.hourglass_top_rounded, Cores.textoSuave);

  const GrupoFila(this.curto, this.titulo, this.icone, this.corFixa);
  final String curto;
  final String titulo;
  final IconData icone;
  final Color? corFixa;
}

/// Modal limpa para escolher qual grupo de tarefas exibir em "O que fazer agora".
void abrirModalFiltrosFila(
  BuildContext context, {
  required GrupoFila? atual,
  required int total,
  required int Function(GrupoFila) contar,
  required ValueChanged<GrupoFila?> aoEscolher,
}) {
  final primaria = Theme.of(context).colorScheme.primary;
  final opcoes = <({GrupoFila? grupo, String titulo, IconData icone, Color cor, int qtd})>[
    (grupo: null, titulo: 'Todas as tarefas', icone: Icons.list_alt_rounded, cor: primaria, qtd: total),
    for (final g in GrupoFila.values)
      if (g != GrupoFila.gestor || contar(g) > 0)
        (grupo: g, titulo: g.titulo, icone: g.icone, cor: g.corFixa ?? primaria, qtd: contar(g)),
  ];
  mostrarModal<void>(
    context,
    titulo: 'Filtrar tarefas',
    subtitulo: 'Escolha o que deseja ver na fila agora.',
    conteudo: (ctx) => Superficie(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(Raio.g),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, o) in opcoes.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 56),
              ListTile(
                leading: BolhaCelular(icone: o.icone, cor: o.cor, tamanho: 34),
                title: Text(o.titulo, style: TextStyle(fontWeight: atual == o.grupo ? FontWeight.w800 : FontWeight.w600)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChipCelular(texto: '${o.qtd}', cor: o.cor),
                    if (atual == o.grupo) ...[const SizedBox(width: 6), Icon(Icons.check_rounded, color: o.cor, size: 18)],
                  ],
                ),
                onTap: () {
                  aoEscolher(o.grupo);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
