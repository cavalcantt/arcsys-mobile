import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/inventario.dart';
import '../dominio/motor.dart';
import 'apoio.dart';

/// Inventário no celular: a contagem aberta em cima, com o quanto já andou,
/// e depois um item por linha — nome em cima, o menos e mais embaixo, que é
/// o que cabe na mão. As contagens fechadas abrem o resultado em folha.
class PainelInventario extends ConsumerStatefulWidget {
  const PainelInventario({super.key});

  @override
  ConsumerState<PainelInventario> createState() => _PainelInventarioState();
}

class _PainelInventarioState extends ConsumerState<PainelInventario> {
  String _busca = '';
  String? _local;
  bool _soFaltando = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final config = ref.watch(configuracaoProvider);
    final motor = ref.watch(motorProvider);
    final contagens = ref.watch(inventariosProvider);
    final u = ref.watch(usuarioProvider);
    final perms = ref.watch(permissoesSistemaProvider);
    final podeAprovar = podeFazer(u, PermissaoSistema.ajustarEstoque, perms);
    final aberta = contagens.where((c) => !c.finalizada).firstOrNull;
    final fechadas = contagens.where((c) => c.finalizada).toList();
    final locais = cad.locaisAtivos;
    final localAtual = (_local != null && locais.any((l) => l.codigo == _local))
        ? _local!
        : (locais.any((l) => l.codigo == config.localPadrao) ? config.localPadrao : (locais.firstOrNull?.codigo ?? config.localPadrao));

    return ListView(
      padding: const EdgeInsets.fromLTRB(Espaco.g, Espaco.p, Espaco.g, Espaco.gg),
      children: [
        Text('Inventário', style: t.headlineSmall?.copyWith(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.5)),
        Text('Conte o que está na prateleira; o sistema mostra a diferença', style: t.bodySmall),
        const SizedBox(height: Espaco.g),

        if (aberta == null)
          _Abrir(
            locais: locais,
            local: localAtual,
            aoMudarLocal: (v) => setState(() => _local = v),
            aoAbrir: locais.isEmpty ? null : () => ref.read(inventariosProvider.notifier).abrir(localAtual),
          )
        else
          _Andamento(
            contagem: aberta,
            motor: motor,
            podeAprovar: podeAprovar,
            aoConcluir: () {
              try {
                ref.read(inventariosProvider.notifier).concluir(aberta.codigo);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contagem enviada para conferência do gestor.')));
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is StateError ? e.message : '$e')));
              }
            },
            aoFechar: () => _fechar(context, aberta),
          ),

        if (aberta != null) ...[
          const SizedBox(height: Espaco.g),
          TextField(
            onChanged: (v) => setState(() => _busca = v),
            decoration: const InputDecoration(hintText: 'Buscar o material na lista', prefixIcon: Icon(Icons.search_rounded)),
          ),
          const SizedBox(height: Espaco.p),
          Row(
            children: [
              ChoiceChip(label: const Text('Todos'), selected: !_soFaltando, onSelected: (_) => setState(() => _soFaltando = false)),
              const SizedBox(width: Espaco.p),
              ChoiceChip(label: Text('Falta contar ${aberta.itens.length - aberta.contados.length}'), selected: _soFaltando, onSelected: (_) => setState(() => _soFaltando = true)),
            ],
          ),
          const SizedBox(height: Espaco.m),
          for (final codigo in _lista(aberta, cad))
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: _LinhaContagem(
                nome: cad.item(codigo)?.rotulo ?? codigo,
                unidade: cad.item(codigo)?.unidade ?? '',
                sistema: motor.saldoItem(codigo, local: aberta.local),
                contado: aberta.contados[codigo],
                contagemCega: config.contagemCega,
                aoContar: (v) => ref.read(inventariosProvider.notifier).contar(aberta.codigo, codigo, v),
              ),
            ),
        ],

        if (fechadas.isNotEmpty) ...[
          const SizedBox(height: Espaco.gg),
          Text('Contagens fechadas', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: Espaco.m),
          for (final c in fechadas)
            Padding(
              padding: const EdgeInsets.only(bottom: Espaco.p),
              child: CartaoItem(
                inicio: const Icon(Icons.verified_rounded, color: Cores.sucesso, size: 28),
                titulo: '${c.codigo} · ${nomeLocal(cad, c.local)}',
                subtitulo: '${Formato.plural(c.contados.length, 'item contado', 'itens contados')} · ${Formato.data(c.inicio)}',
                direita: Text(Formato.porcento(c.acuracia(motor), casas: 0), style: t.titleMedium),
                onTap: () => _verResultado(context, c, cad, motor),
              ),
            ),
        ],
      ],
    );
  }

  List<String> _lista(ContagemInventario c, Cadastros cad) {
    final q = RegrasCadastro.normalizar(_busca.trim());
    return [
      for (final i in c.itens)
        if ((!_soFaltando || !c.contados.containsKey(i)) && (q.isEmpty || RegrasCadastro.normalizar(cad.item(i)?.rotulo ?? i).contains(q))) i,
    ];
  }

  /// Resultado de uma contagem fechada: onde bateu e onde não bateu.
  void _verResultado(BuildContext context, ContagemInventario c, Cadastros cad, MotorEstoque motor) {
    final difs = c.diferencas(motor).where((d) => d.diferenca.abs() > 1e-9).toList();
    mostrarCartaoAcao<void>(
      context,
      construir: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return ConteudoCartaoAcao(
          ilustracao: const Caixa3D(forma: FormaCaixa3D.pilha, tamanho: 72),
          titulo: c.codigo,
          texto: '${nomeLocal(cad, c.local)} · acurácia ${Formato.porcento(c.acuracia(motor), casas: 0)}',
          miolo: difs.isEmpty
              ? const DicaSistema(texto: 'Tudo bateu com o sistema nesta contagem.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Onde não bateu', style: t.titleSmall),
                    const SizedBox(height: Espaco.p),
                    for (final d in difs)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            Expanded(child: Text(cad.item(d.item)?.rotulo ?? d.item, style: t.bodyMedium)),
                            Text(
                              '${d.diferenca > 0 ? '+' : ''}${Formato.quantidade(d.diferenca)}',
                              style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: d.diferenca < 0 ? Cores.perigo : Cores.sucesso),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
          principal: 'Fechar',
          aoPrincipal: () => Navigator.pop(ctx),
        );
      },
    );
  }

  void _fechar(BuildContext context, ContagemInventario c) {
    final motivo = TextEditingController(text: 'Diferença encontrada na contagem');
    final motor = ref.read(motorProvider);
    final cad = ref.read(cadastrosProvider);
    final difs = c.diferencas(motor).where((d) => d.diferenca.abs() > 1e-9).toList();
    mostrarCartaoAcao<void>(
      context,
      construir: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return ConteudoCartaoAcao(
          ilustracao: const Caixa3D(tamanho: 72),
          titulo: 'Fechar ${c.codigo}',
          texto: difs.isEmpty ? 'Tudo bateu com o sistema.' : '${Formato.plural(difs.length, 'diferença', 'diferenças')} para ajustar.',
          miolo: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final d in difs.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(cad.item(d.item)?.rotulo ?? d.item, style: t.bodySmall)),
                      Text('sistema ${Formato.quantidade(d.sistema)} · contado ${Formato.quantidade(d.contado)}', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              if (difs.isNotEmpty) ...[
                const SizedBox(height: Espaco.m),
                TextField(
                  controller: motivo,
                  decoration: const InputDecoration(labelText: 'Motivo dos ajustes'),
                ),
              ],
            ],
          ),
          principal: 'Aprovar e ajustar',
          aoPrincipal: () {
            try {
              ref.read(inventariosProvider.notifier).finalizar(c.codigo, justificativa: motivo.text);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${c.codigo} aprovada e ajustes lançados.')));
            } catch (e) {
              final msg = e is StateError ? e.message : e is ArgumentError ? '${e.message}' : '$e';
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
            }
          },
          secundario: 'Continuar contando',
        );
      },
    );
  }
}

/// Abrir uma contagem nova.
class _Abrir extends StatelessWidget {
  const _Abrir({required this.locais, required this.local, required this.aoMudarLocal, required this.aoAbrir});
  final List<LocalEstoque> locais;
  final String local;
  final ValueChanged<String> aoMudarLocal;
  final VoidCallback? aoAbrir;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: Caixa3D(forma: FormaCaixa3D.pilha, tamanho: 72)),
          const SizedBox(height: Espaco.m),
          Text('Nenhuma contagem aberta', style: t.titleMedium, textAlign: TextAlign.center),
          Text('Escolha o local e comece a contar.', style: t.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: Espaco.g),
          DropdownButtonFormField<String>(
            initialValue: locais.any((l) => l.codigo == local) ? local : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Local'),
            items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.nome))],
            onChanged: (v) => v == null ? null : aoMudarLocal(v),
          ),
          const SizedBox(height: Espaco.m),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50), shape: const StadiumBorder()),
            onPressed: aoAbrir,
            icon: const Icon(Icons.play_arrow_rounded, size: 20),
            label: const Text('Abrir contagem'),
          ),
        ],
      ),
    );
  }
}

/// Como vai a contagem aberta.
class _Andamento extends StatelessWidget {
  const _Andamento({required this.contagem, required this.motor, required this.podeAprovar, required this.aoConcluir, required this.aoFechar});
  final ContagemInventario contagem;
  final MotorEstoque motor;
  final bool podeAprovar;
  final VoidCallback aoConcluir;
  final VoidCallback aoFechar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final faltam = contagem.itens.length - contagem.contados.length;
    final aguardando = contagem.situacao == SituacaoContagem.aguardandoConferencia;
    return Container(
      padding: const EdgeInsets.all(Espaco.gg - 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Raio.xg),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(cor, Colors.black, .18)!, cor]),
        boxShadow: Sombras.media,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${contagem.codigo} · ${contagem.situacao.rotulo}', style: t.bodyMedium?.copyWith(color: Colors.white70)),
          Text(
            aguardando ? 'Aguardando conferência' : (faltam == 0 ? 'Tudo contado' : '$faltam para contar'),
            style: t.headlineSmall?.copyWith(fontSize: 28, color: Colors.white, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Espaco.m),
          ClipRRect(
            borderRadius: BorderRadius.circular(Raio.total),
            child: LinearProgressIndicator(value: contagem.progresso, minHeight: 7, color: Colors.white, backgroundColor: Colors.white24),
          ),
          const SizedBox(height: Espaco.m),
          if (!aguardando)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: cor, minimumSize: const Size(0, Medidas.botao)),
              onPressed: contagem.contados.isEmpty ? null : (podeAprovar ? aoFechar : aoConcluir),
              child: Text(podeAprovar ? 'Aprovar e fechar contagem' : 'Concluir e enviar para conferência'),
            )
          else if (podeAprovar)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: cor, minimumSize: const Size(0, Medidas.botao)),
              onPressed: aoFechar,
              child: const Text('Conferir e aprovar contagem'),
            )
          else
            Text('Contagem enviada. O gestor fará a conferência e aprovação.', style: t.bodySmall?.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}

/// Uma linha da contagem: o nome em cima e o menos/mais embaixo, para caber
/// na tela do celular sem apertar nada.
class _LinhaContagem extends StatelessWidget {
  const _LinhaContagem({required this.nome, required this.unidade, required this.sistema, required this.contado, required this.aoContar, this.contagemCega = false});
  final String nome;
  final String unidade;
  final double sistema;
  final double? contado;
  final bool contagemCega;
  final ValueChanged<double> aoContar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final feito = contado != null;
    final bate = feito && (contado! - sistema).abs() < 1e-9;
    final corFeito = contagemCega ? Theme.of(context).colorScheme.primary : (bate ? Cores.sucesso : Cores.alerta);
    return Superficie(
      padding: const EdgeInsets.all(Espaco.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(feito ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 20, color: feito ? corFeito : Cores.textoFraco),
              const SizedBox(width: Espaco.p),
              Expanded(
                child: Text(nome, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: Espaco.p),
          Row(
            children: [
              Text(contagemCega ? (unidade.isEmpty ? 'Contagem cega' : 'Unidade: $unidade') : 'sistema ${Formato.quantidade(sistema)} $unidade', style: t.bodySmall),
              const Spacer(),
              IconButton.filledTonal(tooltip: 'Menos um', onPressed: () => aoContar((contado ?? 0) - 1), icon: const Icon(Icons.remove_rounded)),
              SizedBox(
                width: 62,
                child: Text(feito ? Formato.quantidade(contado!) : '—', textAlign: TextAlign.center, style: t.titleMedium),
              ),
              IconButton.filledTonal(tooltip: 'Mais um', onPressed: () => aoContar((contado ?? 0) + 1), icon: const Icon(Icons.add_rounded)),
            ],
          ),
        ],
      ),
    );
  }
}
