import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import '../dominio/perfil.dart';
import '../widgets/painel_ao_vivo.dart';
import '../widgets/painel_atencao.dart';
import '../widgets/painel_celular.dart';
import '../widgets/painel_graficos.dart';
import '../widgets/painel_operacao.dart';

/// Painel do estoque, o coração do sistema: primeiro o que precisa de
/// atenção, depois o que está acontecendo agora; os números e os gráficos
/// vêm em seguida.
class PainelEstoqueTela extends ConsumerStatefulWidget {
  const PainelEstoqueTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Painel do estoque', texto: 'Tudo o que importa numa tela: o que precisa de atenção, o que está acontecendo agora e os números do estoque.'),
    PassoAjuda(
      alvo: 'atencao',
      titulo: 'Precisa de atenção',
      texto: 'Sem saldo, abaixo do mínimo, vencido ou vencendo e serviços sem baixa, do mais grave para o mais leve. Cada cartão tem a ação ali mesmo: dar entrada, pedir compra, descartar ou baixar o kit. Toque nas pílulas para filtrar.',
    ),
    PassoAjuda(
      alvo: 'aovivo',
      titulo: 'Agora no estoque',
      texto: 'Cada movimento aparece na hora em que é lançado, em qualquer tela ou no celular. Ao lado, quanto entrou e saiu hoje, o gráfico do dia e o que mais saiu. "Ver ao vivo" simula a equipe trabalhando, para a demonstração.',
    ),
    PassoAjuda(alvo: 'numeros', titulo: 'Números do estoque', texto: 'Valor pelo custo médio, itens para repor, lotes com validade perto e quantos serviços dá para atender com o que tem.'),
    PassoAjuda(
      alvo: 'graficos',
      titulo: 'Gráficos',
      texto: '"Ver gráficos", no topo, troca a página pelos gráficos: entradas e saídas de 14 dias, onde está o dinheiro (por categoria), a saúde de cada categoria, quem mais consome e o que mais sai. "Voltar ao painel" desfaz.',
    ),
  ];

  @override
  ConsumerState<PainelEstoqueTela> createState() => _PainelEstoqueTelaState();
}

class _PainelEstoqueTelaState extends ConsumerState<PainelEstoqueTela> {
  bool _graficos = false;

  @override
  Widget build(BuildContext context) {
    // celular: quem opera o galpão vê os botões do dia a dia; quem acompanha
    // vê os números e o dinheiro
    if (MediaQuery.sizeOf(context).width < Quebra.celular) {
      final perms = ref.watch(permissoesSistemaProvider);
      final operacao = perfilEfetivoCelular(ref.watch(usuarioProvider)?.cargo, ref.watch(visaoCelularOverrideProvider), permissoes: perms) == PerfilCelular.operacao;
      return operacao ? const PainelOperacao() : const PainelCelular();
    }
    final motor = ref.watch(motorProvider);
    final cad = ref.watch(cadastrosProvider);
    final hoje = ref.watch(hojeProvider);
    final alertas = ref.watch(alertasProvider);
    final kits = ref.watch(kitsProvider);
    final config = ref.watch(configuracaoProvider);

    final abaixo = alertas.where((a) => a.tipo == TipoAlerta.abaixoMinimo || a.tipo == TipoAlerta.semSaldo).length;
    final vencendo = alertas.where((a) => a.tipo == TipoAlerta.vencendo || a.tipo == TipoAlerta.vencido).length;
    final parados = alertas.where((a) => a.tipo == TipoAlerta.parado);
    final valorParado = parados.fold(0.0, (s, a) => s + motor.valorItem(a.item));
    final dias = motor.movimentacaoDiaria(hoje: DateTime.now(), dias: 7);
    final entradasSemana = dias.fold(0.0, (s, d) => s + d.entradas);
    final saidasSemana = dias.fold(0.0, (s, d) => s + d.saidas);
    final kit = kits.isEmpty ? null : kits.first;
    final possiveis = kit?.possiveis(motor, local: config.localPadrao, hoje: hoje);

    return TelaPadrao(
      titulo: 'Painel do estoque',
      subtitulo: 'O que precisa de atenção e o que está acontecendo agora',
      passos: PainelEstoqueTela.passos,
      // "Ver gráficos" troca a visualização da página (não muda dados), por isso fica no topo.
      acoes: [
        AlvoAjuda(
          id: 'graficos',
          child: FilledButton.tonalIcon(
            onPressed: () => setState(() => _graficos = !_graficos),
            icon: Icon(_graficos ? Icons.space_dashboard_outlined : Icons.insights_rounded, size: 18),
            label: Text(_graficos ? 'Voltar ao painel' : 'Ver gráficos'),
          ),
        ),
      ],
      filhos: [
        AlvoAjuda(
          id: 'numeros',
          child: Grade(
            maxColunas: 4,
            larguraMinima: 220,
            filhos: [
              CartaoIndicador(
                rotulo: 'Valor em estoque',
                valor: Formato.moedaCurta(motor.valorTotal),
                icone: Icons.savings_outlined,
                variacao: '${entradasSemana >= saidasSemana ? '↑' : '↓'} ${Formato.moedaCurta((entradasSemana - saidasSemana).abs())} em 7 dias',
                variacaoPositiva: entradasSemana >= saidasSemana,
              ),
              CartaoIndicador(
                rotulo: 'Para repor',
                valor: Formato.inteiro(abaixo),
                icone: Icons.trending_down_rounded,
                cor: abaixo > 0 ? Cores.alerta : Cores.sucesso,
                detalhe: abaixo > 0 ? 'Sem saldo ou abaixo do mínimo' : 'Tudo acima do mínimo',
                onTap: () => context.go('/estoque/itens'),
              ),
              CartaoIndicador(
                rotulo: 'Validade',
                valor: Formato.inteiro(vencendo),
                icone: Icons.event_busy_outlined,
                cor: vencendo > 0 ? Cores.perigo : Cores.sucesso,
                detalhe: 'Lotes vencidos ou em ${config.diasAlertaValidade} dias',
                onTap: () => context.go('/estoque/validade'),
              ),
              if (config.usaServicos && kit != null && possiveis != null)
                CartaoIndicador(
                  rotulo: 'Serviços garantidos',
                  valor: Formato.inteiro(possiveis.quantidade),
                  icone: Icons.inventory_rounded,
                  detalhe: '${kit.nome}. Limite: ${cad.item(possiveis.gargalo ?? '')?.descricao ?? '-'}',
                  onTap: () => context.go('/estoque/kits'),
                )
              else
                CartaoIndicador(
                  rotulo: 'Sem giro',
                  valor: Formato.moedaCurta(valorParado),
                  icone: Icons.hourglass_empty_rounded,
                  detalhe: '${Formato.plural(parados.length, 'item', 'itens')} sem saída há ${config.diasSemGiro} dias',
                ),
            ],
          ),
        ),
        if (_graficos)
          const PainelGraficos()
        else ...[
          const AlvoAjuda(id: 'atencao', child: PainelAtencao()),
          const AlvoAjuda(id: 'aovivo', child: PainelAoVivo()),
          BlocoLeituraIA(
            resumo: _leitura(cad, abaixo, valorParado, possiveis, kit?.nome),
            nivel: abaixo > 3 ? NivelLeituraIA.medio : NivelLeituraIA.info,
            pontosChave: [for (final a in alertas.where((a) => a.tipo == TipoAlerta.abaixoMinimo || a.tipo == TipoAlerta.semSaldo).take(3)) '${cad.item(a.item)?.descricao}: ${a.explicacao}'],
          ),
        ],
      ],
    );
  }

  String _leitura(Cadastros cad, int abaixo, double parado, ({int quantidade, String? gargalo})? p, String? kit) {
    final partes = <String>[
      if (abaixo > 0) '${Formato.plural(abaixo, 'item precisa', 'itens precisam')} de reposição.',
      if (p != null && kit != null)
        'Com o saldo de hoje dá para ${p.quantidade} serviços do ${kit.toLowerCase()}; quem limita é ${cad.item(p.gargalo ?? '')?.descricao.toLowerCase() ?? 'nenhum item'}.',
      if (parado > 0) 'Há ${Formato.moeda(parado, casas: 0)} em itens sem saída: dá para comprar menos deles.',
    ];
    return partes.isEmpty ? 'Estoque em ordem: nada abaixo do mínimo nem vencendo.' : partes.join(' ');
  }
}
