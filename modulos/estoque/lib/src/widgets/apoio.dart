import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dominio/motor.dart';
import '../dominio/movimento.dart';

/// Cor de cada tipo de movimento (a mesma em todas as telas).
Color corMovimento(TipoMovimento t) => switch (t) {
  TipoMovimento.entrada => Cores.sucesso,
  TipoMovimento.saida => Cores.info,
  TipoMovimento.consumoServico => Cores.info,
  TipoMovimento.transferencia => Cores.textoSuave,
  TipoMovimento.ajuste => Cores.alerta,
  TipoMovimento.descarte => Cores.perigo,
};

Color corAlerta(TipoAlerta t) => switch (t) {
  TipoAlerta.semSaldo || TipoAlerta.vencido => Cores.perigo,
  TipoAlerta.abaixoMinimo || TipoAlerta.vencendo => Cores.alerta,
  TipoAlerta.acimaMaximo || TipoAlerta.parado => Cores.textoSuave,
};

String nomeLocal(Cadastros c, String? codigo) => codigo == null ? '' : (c.local(codigo)?.nome ?? codigo);

/// "2 un de Urna popular pinus 1,80m"
String quantidadeItem(Cadastros c, String item, double q) {
  final i = c.item(item);
  return '${Formato.quantidade(q.abs())} ${i?.unidade ?? ''} · ${i?.descricao ?? item}';
}

/// Só a quantidade com a unidade ("12 cx"), para quando o nome do item já
/// aparece ao lado.
String quantidadeCurta(Cadastros c, String item, double q) {
  final u = c.item(item)?.unidade ?? '';
  return '${Formato.quantidade(q.abs())}${u.isEmpty ? '' : ' $u'}';
}

/// Selo de cada tipo de movimento na linha do tempo.
String seloMovimento(TipoMovimento t) => switch (t) {
  TipoMovimento.entrada => 'Entrada',
  TipoMovimento.saida => 'Saída',
  TipoMovimento.consumoServico => 'Saída · serviço',
  TipoMovimento.transferencia => 'Transferência',
  TipoMovimento.ajuste => 'Ajuste',
  TipoMovimento.descarte => 'Descarte',
};

/// Linha do movimento: o selo diz o tipo, o título diz o quê e quanto, e o
/// texto diz quem fez, onde e qual lote saiu.
EventoLinha eventoDoMovimento(Movimento m, Cadastros c, MotorEstoque motor, {bool mostrarValor = true}) {
  final i = c.item(m.item);
  final q = '${Formato.quantidade(m.quantidade.abs())} ${i?.unidade ?? ''}';
  final quem = m.quem;
  final frase = switch (m.tipo) {
    TipoMovimento.entrada => '$quem colocou no ${nomeLocal(c, m.destino)}',
    TipoMovimento.saida => '$quem tirou do ${nomeLocal(c, m.origem)}${m.setor == null ? '' : ' para ${c.setor(m.setor!)?.nome ?? m.setor}'}',
    TipoMovimento.consumoServico => '$quem tirou do ${nomeLocal(c, m.origem)} para ${m.documento ?? 'o serviço'}',
    TipoMovimento.transferencia => '$quem levou de ${nomeLocal(c, m.origem)} para ${nomeLocal(c, m.destino)}',
    TipoMovimento.ajuste => '$quem ajustou no ${nomeLocal(c, m.destino)}',
    TipoMovimento.descarte => '$quem descartou do ${nomeLocal(c, m.origem)}',
  };
  final detalhes = [
    frase,
    if (m.lote != null) 'lote ${m.lote}',
    if (m.tipo == TipoMovimento.entrada && m.documento != null) m.documento!,
    if (m.motivo != null && m.tipo != TipoMovimento.entrada && m.tipo != TipoMovimento.consumoServico) m.motivo!,
  ];
  final valor = m.quantidade.abs() * (m.custoUnitario ?? motor.custoMedio(m.item));
  final entra = m.tipo == TipoMovimento.entrada || (m.tipo == TipoMovimento.ajuste && m.quantidade > 0);
  return EventoLinha(
    chave: m.id,
    icone: m.tipo.icone,
    cor: corMovimento(m.tipo),
    selo: seloMovimento(m.tipo),
    titulo: '$q · ${i?.rotulo ?? m.item}',
    subtitulo: detalhes.join(' · '),
    quando: m.quando,
    valor: !mostrarValor || m.tipo == TipoMovimento.transferencia ? null : '${entra ? '+' : '-'} ${Formato.moeda(valor, casas: 0)}',
  );
}

/// Ícone com a categoria do item (quadradinho com fundo suave).
class IconeCategoria extends StatelessWidget {
  const IconeCategoria(this.categoria, {super.key, this.cor});
  final CategoriaItem categoria;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final c = cor ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(Raio.m)),
      child: Icon(categoria.icone, color: c, size: 22),
    );
  }
}

/// Imagem 3D da categoria (assets/3d/cat_sigla.png, ex.: cat_urn.png). Sem a imagem, mostra o ícone.
class ImagemCategoria extends StatelessWidget {
  const ImagemCategoria(this.categoria, {super.key, this.tamanho = 48});
  final CategoriaItem categoria;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Emblema3D(assetNome: 'cat_${categoria.prefixo.toLowerCase()}.png', iconeFallback: categoria.icone, tamanho: tamanho, flutuar: false);
}

/// Vai para outro módulo (ex.: Compras). Se ele não estiver no contrato,
/// avisa que não foi liberado: a empresa vê que o recurso existe.
void irParaModulo(BuildContext context, ModuloId modulo, String caminho) {
  if (ProviderScope.containerOf(context, listen: false).read(organizacaoProvider).contratou(modulo)) {
    context.go(caminho);
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(mensagemModuloNaoLiberado)));
}

/// Botão que leva para outro módulo: opaco e com cadeado quando o módulo não foi contratado.
class BotaoOutroModulo extends ConsumerWidget {
  const BotaoOutroModulo({super.key, required this.modulo, required this.caminho, required this.rotulo});
  final ModuloId modulo;
  final String caminho;
  final String rotulo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liberado = ref.watch(organizacaoProvider).contratou(modulo);
    final botao = FilledButton.tonalIcon(
      onPressed: () => irParaModulo(context, modulo, caminho),
      icon: Icon(liberado ? Icons.request_quote_outlined : Icons.lock_outline_rounded, size: 18),
      label: Text(rotulo),
    );
    return liberado ? botao : Opacity(opacity: .45, child: botao);
  }
}
