import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../dominio/perfil.dart';
import 'apoio.dart';
import 'ficha_item.dart';
import 'fila_estoquista.dart';
import 'formularios.dart';
import 'pedir_compra.dart';

/// Início de quem opera o galpão: o que está crítico e as transferências.
/// Nada de dinheiro aqui — valor de estoque é assunto de quem acompanha.
class PainelOperacao extends ConsumerWidget {
  const PainelOperacao({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final motor = ref.watch(motorProvider);
    final alertas = ref.watch(alertasProvider);
    final hoje = ref.watch(hojeProvider);
    final usuario = ref.watch(usuarioProvider);

    // crítico é o que trava o trabalho: acabou, está abaixo do mínimo ou
    // venceu. O resto não entra no início de quem opera.
    final criticos = [
      for (final a in alertas)
        if (a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.vencido) a,
      for (final a in alertas)
        if (a.tipo == TipoAlerta.abaixoMinimo || a.tipo == TipoAlerta.vencendo) a,
    ];
    final transferencias = [
      for (final m in motor.movimentos.toList().reversed)
        if (m.tipo == TipoMovimento.transferencia) m,
    ];

    final temRepor = criticos.any((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo);
    final rotaCriticos = temRepor ? '/estoque/itens?filtro=repor' : '/estoque/validade';
    final executaDireto = podeExecutarEstoqueDireto(usuario?.cargo);

    return ListView(
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.gg),
      children: [
        Row(
          children: [
            Expanded(child: Text('${Formato.saudacao(hoje)},', style: t.bodyMedium)),
            ChipCelular(texto: PerfilCelular.operacao.rotulo, cor: Cores.info),
          ],
        ),
        Text(usuario?.primeiroNome ?? 'tudo certo', style: t.headlineSmall?.copyWith(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.6)),
        const SizedBox(height: Espaco.g),

        _Destaque(
          criticos: criticos.length,
          aoTocar: criticos.isEmpty ? null : () => context.go(rotaCriticos),
        ),
        const SizedBox(height: Espaco.g),
        // o que fazer agora: entregar, enviar, receber, contar (respeitando o cargo)
        const FilaEstoquista(),
        const SizedBox(height: Espaco.g),

        if (executaDireto)
          // transferir é a operação que mais tira o almoxarife do lugar: fica aqui
          Superficie(
            onTap: () => abrirTransferencia(context, ref),
            padding: const EdgeInsets.all(Espaco.m),
            child: Row(
              children: [
                const Caixa3D(forma: FormaCaixa3D.esteira, tamanho: 52),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Transferir material', style: t.titleMedium),
                      Text('De um local ou setor para outro', style: t.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
              ],
            ),
          )
        else
          Superficie(
            onTap: () => context.go('/estoque/balcao'),
            padding: const EdgeInsets.all(Espaco.m),
            child: Row(
              children: [
                const Caixa3D(forma: FormaCaixa3D.caixa, tamanho: 52),
                const SizedBox(width: Espaco.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pedir retirada de material', style: t.titleMedium),
                      Text('Solicite o material para o almoxarife separar e entregar', style: t.bodySmall),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Cores.textoFraco),
              ],
            ),
          ),

        const SizedBox(height: Espaco.gg),
        _Titulo(texto: 'Avisos críticos', contagem: criticos.length, aoVer: criticos.isEmpty ? null : () => context.go('/estoque/itens?filtro=repor')),
        const SizedBox(height: Espaco.m),
        if (criticos.isEmpty)
          Superficie(
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Cores.sucesso.withValues(alpha: .12), shape: BoxShape.circle),
                  child: const Icon(Icons.verified_rounded, color: Cores.sucesso),
                ),
                const SizedBox(width: Espaco.m),
                Expanded(child: Text('Nada crítico agora. Pode tocar o dia.', style: t.bodyMedium)),
              ],
            ),
          )
        else
          for (final a in criticos.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: _Aviso(alerta: a, item: cad.item(a.item), ref: ref),
            ),

        const SizedBox(height: Espaco.gg),
        _Titulo(texto: 'Últimas transferências', aoVer: () => context.go('/estoque/movimentacoes')),
        const SizedBox(height: Espaco.m),
        Superficie(
          padding: const EdgeInsets.all(Espaco.g),
          child: transferencias.isEmpty
              ? Text('Nenhuma transferência ainda. Toque em "Transferir material" para mover algo de lugar.', style: t.bodyMedium)
              : LinhaDoTempo(eventos: [for (final m in transferencias.take(6)) eventoDoMovimento(m, cad, motor, mostrarValor: false)], agora: hoje, limite: 6),
        ),
      ],
    );
  }
}

/// O cartão de cima: quantos avisos críticos esperam por você.
class _Destaque extends StatelessWidget {
  const _Destaque({required this.criticos, this.aoTocar});
  final int criticos;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final tudoCerto = criticos == 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Raio.xg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: tudoCerto ? [Color.lerp(cor, Colors.black, .18)!, cor] : [Color.lerp(Cores.perigo, Colors.black, .22)!, Cores.perigo],
        ),
        boxShadow: Sombras.media,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Raio.xg),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.all(Espaco.gg - 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tudoCerto ? 'Nada crítico' : 'Avisos críticos', style: t.bodyMedium?.copyWith(color: Colors.white70)),
                const SizedBox(height: Espaco.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      tudoCerto ? 'tudo certo' : '$criticos',
                      style: t.headlineSmall?.copyWith(fontSize: tudoCerto ? 34 : 54, color: Colors.white, fontWeight: FontWeight.w800, height: 1),
                    ),
                    if (!tudoCerto) ...[
                      const SizedBox(width: Espaco.p),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text('materiais', style: t.bodyLarge?.copyWith(color: Colors.white70)),
                      ),
                    ],
                  ],
                ),
                if (!tudoCerto) ...[
                  const SizedBox(height: Espaco.p),
                  Row(
                    children: [
                      Flexible(
                        child: Text('Toque para ver e solicitar reposição', style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: .9), fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_rounded, size: 15, color: Colors.white),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Um aviso crítico: largura total, abre modal confortável ao tocar.
class _Aviso extends StatelessWidget {
  const _Aviso({required this.alerta, required this.item, required this.ref});
  final AlertaEstoque alerta;
  final ItemCadastro? item;
  final WidgetRef ref;

  Future<void> _abrirModal(BuildContext context) async {
    final cor = corAlerta(alerta.tipo);
    final vencimento = alerta.tipo == TipoAlerta.vencido || alerta.tipo == TipoAlerta.vencendo;
    final motor = ref.read(motorProvider);
    final hoje = ref.read(hojeProvider);
    final saldo = motor.disponivelItem(alerta.item, hoje: hoje);
    final unidade = item?.unidade ?? '';

    final escolha = await mostrarCartaoAcao<String>(
      context,
      construir: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return ConteudoCartaoAcao(
          ilustracao: BolhaCelular(icone: vencimento ? Icons.schedule_rounded : Icons.inventory_2_outlined, cor: cor, tamanho: 60),
          titulo: item?.rotulo ?? alerta.item,
          texto: alerta.explicacao,
          miolo: Container(
            padding: const EdgeInsets.all(Espaco.m),
            decoration: BoxDecoration(color: Cores.fundo, borderRadius: BorderRadius.circular(Raio.m)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ChipCelular(texto: alerta.tipo.rotulo, cor: cor),
                const SizedBox(height: Espaco.p),
                Text('Saldo disponível: ${Formato.quantidade(saldo)} $unidade', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                if (item != null) Text('Mínimo: ${Formato.quantidade(item!.minimo)} $unidade', style: t.bodySmall),
              ],
            ),
          ),
          principal: vencimento ? 'Ver validade e lotes' : 'Solicitar para compras',
          aoPrincipal: () => Navigator.pop(ctx, 'acao'),
          secundario: 'Ver material',
          aoSecundario: () => Navigator.pop(ctx, 'material'),
        );
      },
    );
    if (!context.mounted) return;
    if (escolha == 'acao') {
      if (vencimento) {
        context.go('/estoque/validade');
      } else {
        await abrirPedidoDeCompra(context, ref, item: alerta.item);
      }
    } else if (escolha == 'material') {
      await abrirFichaItem(context, ref, alerta.item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cor = corAlerta(alerta.tipo);
    final vencimento = alerta.tipo == TipoAlerta.vencido || alerta.tipo == TipoAlerta.vencendo;
    return CartaoCelular(
      aoTocar: () => _abrirModal(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BolhaCelular(icone: vencimento ? Icons.schedule_rounded : (item?.categoria.icone ?? Icons.inventory_2_outlined), cor: cor, tamanho: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ChipCelular(texto: alerta.tipo.rotulo, cor: cor),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20, color: Cores.textoFraco),
            ],
          ),
          const SizedBox(height: 10),
          Text(item?.rotulo ?? alerta.item, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.25)),
          const SizedBox(height: 4),
          Text(alerta.explicacao, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35)),
          const SizedBox(height: 10),
          Text(
            vencimento ? 'Toque para ver validade e lotes' : 'Toque para solicitar para compras',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cor),
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo({required this.texto, this.contagem, this.aoVer});
  final String texto;
  final int? contagem;
  final VoidCallback? aoVer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(contagem == null || contagem == 0 ? texto : '$texto · $contagem', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        ),
        if (aoVer != null) TextButton(onPressed: aoVer, child: const Text('Ver todos')),
      ],
    );
  }
}
