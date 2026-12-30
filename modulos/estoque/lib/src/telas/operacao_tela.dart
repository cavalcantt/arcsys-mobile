import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/filtro_da_placa.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../widgets/operacao_local.dart';
import '../widgets/operacao_pecas.dart';
import '../widgets/operacao_rapida.dart';
import '../widgets/pegue_lotes.dart';

/// O que a placa pode abrir no estoque.
enum TipoOperacao {
  entrada('Entrada de material', 'Entrada', Icons.south_west_rounded),
  saida('Saída de material', 'Saída', Icons.north_east_rounded),
  contagem('Contagem do local', 'Contar', Icons.fact_check_outlined),
  consulta('O que tem aqui', 'Consultar', Icons.search_rounded),
  falta('Avisar falta', 'Falta', Icons.report_outlined);

  const TipoOperacao(this.titulo, this.curto, this.icone);
  final String titulo;
  final String curto;
  final IconData icone;
}

/// Tela que a placa (NFC ou QR) abre no celular, com o estoque e a prateleira
/// já preenchidos: escolher o item, a quantidade e confirmar.
/// Endereço: /estoque/operacao?tipo=saida&local=ALM&end=A-1&placa=EST-0002
class OperacaoTela extends ConsumerStatefulWidget {
  const OperacaoTela({super.key});

  static const passos = [
    PassoAjuda(
      titulo: 'Operação pela placa',
      texto: 'A placa já disse onde você está. No celular, ao relar na placa abre um cartão: escolha entrada ou saída, ajuste a quantidade nas casinhas e confirme. Fica registrado quem fez, quando e de qual lote.',
    ),
    PassoAjuda(alvo: 'outra', titulo: 'Outra coisa', texto: 'Leu a placa de saída mas quer contar, consultar ou avisar falta? Troque aqui, sem precisar de outra placa.'),
    PassoAjuda(
      alvo: 'form',
      titulo: 'Depois de confirmar',
      texto: 'Dá para desfazer nos primeiros 30 segundos. Na saída, o sistema pode perguntar quantos ficaram: é a conferência que mantém o estoque certo sem inventário geral.',
    ),
  ];

  @override
  ConsumerState<OperacaoTela> createState() => _OperacaoTelaState();
}

class _OperacaoTelaState extends ConsumerState<OperacaoTela> {
  TipoOperacao? _tipo;
  String? _item;

  /// Filtro que a placa guarda (categoria, família ou item); vem no endereço.
  FiltroDaPlaca? _filtro;
  bool _itemDoFiltroAplicado = false;
  bool _setorDoEnderecoAplicado = false;
  double _qtd = 1;
  String? _setor;
  String? _motivo;
  final _custo = TextEditingController();
  final _lote = TextEditingController();
  DateTime? _validade;
  String? _erro;
  List<Movimento>? _feito;
  DateTime? _quando;
  double? _conferido;
  bool _conferenciaFeita = false;

  /// O pop-up da placa abre uma vez só, ao chegar pela placa no celular.
  bool _popupAberto = false;

  @override
  void dispose() {
    _custo.dispose();
    _lote.dispose();
    super.dispose();
  }

  void _novo({TipoOperacao? tipo, String? item}) => setState(() {
    if (tipo != null) _tipo = tipo;
    _item = item;
    _qtd = 1;
    _erro = null;
    _feito = null;
    _conferido = null;
    _conferenciaFeita = false;
    _lote.clear();
    _validade = null;
  });

  void _confirmar(String local, String? placa) {
    final cad = ref.read(cadastrosProvider);
    final i = _item == null ? null : cad.item(_item!);
    if (i == null) return setState(() => _erro = 'Escolha o item.');
    final a = ref.read(acoesEstoqueProvider);
    try {
      final ms = _tipo == TipoOperacao.entrada
          ? a.entrada(
              item: i.codigo,
              local: local,
              quantidade: _qtd,
              custoUnitario: numero(_custo.text) ?? ref.read(motorProvider).custoMedio(i.codigo),
              lote: _lote.text.trim().isEmpty ? null : _lote.text.trim(),
              validade: _validade,
              documento: placa == null ? null : 'Placa $placa',
            )
          : a.saida(
              item: i.codigo,
              local: local,
              quantidade: _qtd,
              setor: _setor ?? cad.setoresAtivos.firstOrNull?.codigo,
              motivo: _motivo ?? ref.read(configuracaoProvider).motivosSaida.firstOrNull ?? 'Consumo',
            );
      setState(() {
        _feito = ms;
        _quando = DateTime.now();
        _erro = null;
      });
    } on SaldoInsuficiente catch (e) {
      setState(() => _erro = 'Aqui só tem ${Formato.quantidade(e.disponivel)} ${i.unidade} que pode sair (lotes vencidos não saem).');
    } on ArgumentError catch (e) {
      setState(() => _erro = '${e.message}');
    }
  }

  /// Chegou pela placa (NFC ou QR) no celular: abre o pop-up de quantidade
  /// por cima da tela, para confirmar a entrada ou a saída num toque.
  void _talvezAbrirPopup(TipoOperacao tipo, String local, String? endereco, String? placa) {
    if (_popupAberto || placa == null || _feito != null) return;
    if (tipo != TipoOperacao.entrada && tipo != TipoOperacao.saida) return;
    if (MediaQuery.sizeOf(context).width >= Quebra.celular) return;
    _popupAberto = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _popup(tipo == TipoOperacao.entrada, local, endereco, placa));
  }

  Future<void> _popup(bool entrada, String local, String? endereco, String? placa) async {
    if (!mounted) return;
    final r = await abrirOperacaoRapida(
      context,
      ref,
      entrada: entrada,
      local: local,
      endereco: endereco,
      item: _item,
      filtro: _filtro,
      setorInicial: _setor,
      confirmar: (op) {
        setState(() {
          _tipo = op.entrada ? TipoOperacao.entrada : TipoOperacao.saida;
          _item = op.item;
          _qtd = op.quantidade;
          _setor = op.setor;
        });
        _confirmar(local, placa);
        return _erro;
      },
    );
    if (!mounted) return;
    switch (r) {
      case Confirmou(:final operacao):
        final cad = ref.read(cadastrosProvider);
        final i = cad.item(operacao.item);
        final onde = endereco == null ? cad.local(local)?.nome ?? local : 'a prateleira $endereco';
        await mostrarSucessoCaixa(
          context,
          forma: operacao.entrada ? FormaCaixa3D.pilha : FormaCaixa3D.caixa,
          titulo: operacao.entrada ? 'Entrada registrada!' : 'Saída registrada!',
          texto:
              '${Formato.quantidade(operacao.quantidade)} ${i?.unidade ?? ''} de ${i?.descricao.toLowerCase() ?? operacao.item} ${_verbo(operacao.entrada, operacao.quantidade)}$onde. O saldo e o mapa já foram atualizados.',
          principal: 'Outro item',
          aoPrincipal: () {
            _novo();
            _popup(operacao.entrada, local, endereco, placa);
          },
          secundario: 'Ver o que foi feito',
        );
      case MaisOpcoes(:final entrada, :final item):
        _novo(tipo: entrada ? TipoOperacao.entrada : TipoOperacao.saida, item: item);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = GoRouterState.of(context).uri.queryParameters;
    final tipo = _tipo ?? TipoOperacao.values.where((t) => t.name == q['tipo']).firstOrNull ?? TipoOperacao.consulta;
    final cad = ref.watch(cadastrosProvider);
    final local = cad.local(q['local'] ?? '') ?? cad.locaisAtivos.firstOrNull;
    if (local == null) {
      return const TelaPadrao(
        titulo: 'Operação pela placa',
        passos: OperacaoTela.passos,
        filhos: [EstadoVazio(titulo: 'Nenhum local carregado', texto: 'Aguarde o carregamento ou cadastre um local no estoque.', icone: Icons.nfc_rounded)],
      );
    }
    final endereco = q['end'];
    final placa = q['placa'];
    _filtro = FiltroDaPlaca.doEndereco(q);
    // placa de um item só: ele já vem escolhido
    if (!_itemDoFiltroAplicado && _filtro?.item != null && _item == null) {
      _item = _filtro!.item;
      _itemDoFiltroAplicado = true;
    }
    if (!_setorDoEnderecoAplicado && (q['setor'] ?? '').trim().isNotEmpty && _setor == null) {
      _setor = q['setor']!.trim();
      _setorDoEnderecoAplicado = true;
    }
    final onde = [local.nome, if (endereco != null) 'prateleira $endereco', if (_filtro?.nome != null) _filtro!.nome!, if (placa != null) 'placa $placa'].join(' · ');
    _talvezAbrirPopup(tipo, local.codigo, endereco, placa);

    return TelaPadrao(
      titulo: tipo.titulo,
      subtitulo: onde,
      passos: OperacaoTela.passos,
      filhos: [
        AlvoAjuda(
          id: 'outra',
          // celular: as opções numa linha só, deslizando para o lado
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final (i, t) in TipoOperacao.values.indexed) ...[
                  if (i > 0) const SizedBox(width: Espaco.p),
                  ChoiceChip(
                    avatar: Icon(t.icone, size: 18),
                    label: Text(t.curto),
                    selected: t == tipo,
                    onSelected: (_) => _novo(tipo: t, item: _item),
                  ),
                ],
              ],
            ),
          ),
        ),
        AlvoAjuda(
          id: 'form',
          child: switch (tipo) {
            TipoOperacao.entrada || TipoOperacao.saida => _feito == null ? _formulario(tipo, local, endereco, placa) : _depois(tipo, local),
            TipoOperacao.contagem => ContagemLocal(local: local.codigo),
            TipoOperacao.consulta => ConsultaLocal(
              local: local.codigo,
              aoEscolher: (t, item) => _novo(tipo: TipoOperacao.values.byName(t), item: item),
            ),
            TipoOperacao.falta => FaltaLocal(local: local.codigo, endereco: endereco, itemInicial: _item),
          },
        ),
      ],
    );
  }

  Widget _formulario(TipoOperacao tipo, LocalEstoque local, String? endereco, String? placa) {
    final cad = ref.watch(cadastrosProvider);
    final config = ref.watch(configuracaoProvider);
    final verValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final i = _item == null || _item!.isEmpty ? null : cad.item(_item!);
    final entrada = tipo == TipoOperacao.entrada;
    final fora = i != null && !local.guarda(i.categoria);
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SeletorItemLocal(local: local.codigo, endereco: endereco, filtro: _filtro, selecionado: i?.codigo, aoEscolher: (c) => setState(() => _item = c.isEmpty ? null : c)),
          if (fora) ...[const SizedBox(height: Espaco.m), Aviso(titulo: 'Este estoque não guarda ${i.categoria.nome}', texto: 'Confira se a placa é deste local. Dá para confirmar assim mesmo.')],
          if (i != null) ...[
            const SizedBox(height: Espaco.g),
            ContadorGrande(valor: _qtd, unidade: i.unidade, passo: (cad.unidade(i.unidade)?.fracionada ?? false) ? .5 : 1, aoMudar: (v) => setState(() => _qtd = v)),
            if (!entrada) PegueLotes(item: i.codigo, local: local.codigo, quantidade: _qtd),
            const SizedBox(height: Espaco.g),
            if (entrada) ...[
              Row(
                children: [
                  if (verValores)
                    Expanded(
                      child: TextField(
                        controller: _custo,
                        decoration: InputDecoration(
                          labelText: 'Custo unitário (vazio = o de sempre)',
                          prefixText: 'R\$ ',
                          hintText: Formato.decimal(ref.read(motorProvider).custoMedio(i.codigo), casas: 2),
                        ),
                      ),
                    ),
                  if (verValores && i.controle != ControleItem.quantidade) const SizedBox(width: Espaco.m),
                  if (i.controle != ControleItem.quantidade)
                    Expanded(
                      child: TextField(
                        controller: _lote,
                        decoration: InputDecoration(labelText: i.controle == ControleItem.serie ? 'Série (opcional)' : 'Lote'),
                      ),
                    ),
                ],
              ),
              if (i.controle == ControleItem.loteValidade) ...[
                const SizedBox(height: Espaco.m),
                OutlinedButton.icon(
                  onPressed: () async {
                    final hoje = DateTime.now();
                    final d = await showDatePicker(context: context, firstDate: hoje, lastDate: DateTime(hoje.year + 5), initialDate: _validade ?? hoje.add(const Duration(days: 180)));
                    if (d != null) setState(() => _validade = d);
                  },
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(_validade == null ? 'Validade do lote' : 'Vence ${Formato.data(_validade!)}'),
                ),
              ],
            ] else if (cad.setoresAtivos.isNotEmpty || config.motivosSaida.isNotEmpty)
              Row(
                children: [
                  if (cad.setoresAtivos.isNotEmpty)
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: cad.setoresAtivos.any((s) => s.codigo == _setor) ? _setor : cad.setoresAtivos.first.codigo,
                        decoration: const InputDecoration(labelText: 'Para qual setor'),
                        items: [for (final s in cad.setoresAtivos) DropdownMenuItem(value: s.codigo, child: Text(s.nome))],
                        onChanged: (v) => setState(() => _setor = v),
                      ),
                    ),
                  if (cad.setoresAtivos.isNotEmpty && config.motivosSaida.isNotEmpty) const SizedBox(width: Espaco.m),
                  if (config.motivosSaida.isNotEmpty)
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: config.motivosSaida.contains(_motivo) ? _motivo : config.motivosSaida.first,
                        decoration: const InputDecoration(labelText: 'Motivo'),
                        items: [for (final m in config.motivosSaida) DropdownMenuItem(value: m, child: Text(m))],
                        onChanged: (v) => setState(() => _motivo = v),
                      ),
                    ),
                ],
              ),
          ],
          if (_erro != null) ...[const SizedBox(height: Espaco.g), Aviso(titulo: 'Não deu', texto: _erro!, cor: Cores.perigo, icone: Icons.block_rounded)],
          const SizedBox(height: Espaco.g),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), backgroundColor: entrada ? Cores.sucesso : null),
            onPressed: i == null ? null : () => _confirmar(local.codigo, placa),
            icon: Icon(tipo.icone),
            label: Text(i == null ? 'Escolha o item' : '${entrada ? 'Dar entrada' : 'Tirar'} ${Formato.quantidade(_qtd)} ${i.unidade}'),
          ),
        ],
      ),
    );
  }

  /// Depois de confirmar: o que foi feito, desfazer, conferência e próximo.
  Widget _depois(TipoOperacao tipo, LocalEstoque local) {
    final t = Theme.of(context).textTheme;
    final cad = ref.watch(cadastrosProvider);
    final config = ref.watch(configuracaoProvider);
    final ms = _feito!;
    final i = cad.item(ms.first.item)!;
    final total = ms.fold(0.0, (s, m) => s + m.quantidade);
    final podeDesfazer = _quando != null && DateTime.now().difference(_quando!).inSeconds <= 30;
    final lotes = ms.map((m) => m.lote).whereType<String>().toSet().join(', ');
    return Superficie(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Cores.sucesso, size: 36),
              const SizedBox(width: Espaco.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tipo == TipoOperacao.entrada ? 'Entrada' : 'Saída'} registrada', style: t.titleLarge),
                    Text(
                      '${Formato.quantidade(total)} ${i.unidade} · ${i.rotulo}${lotes.isEmpty ? '' : ' · lote $lotes'} · ${ms.first.quem} às ${Formato.dataHora(ms.first.quando).split(' ').last}',
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (tipo == TipoOperacao.saida && config.conferirAposSaida && !_conferenciaFeita) ...[
            const SizedBox(height: Espaco.g),
            const Divider(),
            const SizedBox(height: Espaco.p),
            Text('Conferência rápida: quantos ficaram aqui?', style: t.titleMedium),
            Text('Conte o que sobrou de ${i.descricao.toLowerCase()} neste local. Leva poucos segundos e mantém o estoque certo.', style: t.bodySmall),
            const SizedBox(height: Espaco.m),
            ContadorGrande(rotulo: 'Ficaram', valor: _conferido ?? 0, unidade: i.unidade, aoMudar: (v) => setState(() => _conferido = v)),
            const SizedBox(height: Espaco.m),
            // Wrap: no celular os dois botões não cabem lado a lado
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [
                TextButton(onPressed: () => setState(() => _conferenciaFeita = true), child: const Text('Agora não')),
                FilledButton(
                  onPressed: _conferido == null
                      ? null
                      : () {
                          final dif = ref.read(acoesEstoqueProvider).conferir(item: i.codigo, local: local.codigo, contado: _conferido!);
                          setState(() => _conferenciaFeita = true);
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(dif == 0 ? 'Bateu com o sistema.' : 'Diferença de ${Formato.quantidade(dif)} ${i.unidade}: ajuste lançado e o estoque avisado.')));
                        },
                  child: const Text('Confirmar conferência'),
                ),
              ],
            ),
          ],
          const SizedBox(height: Espaco.g),
          Wrap(
            spacing: Espaco.p,
            runSpacing: Espaco.p,
            children: [
              FilledButton.icon(onPressed: () => _novo(), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Outro item')),
              OutlinedButton.icon(
                onPressed: () => _novo(tipo: TipoOperacao.falta, item: i.codigo),
                icon: const Icon(Icons.report_outlined, size: 18),
                label: const Text('Avisar falta'),
              ),
              if (podeDesfazer)
                TextButton.icon(
                  onPressed: () {
                    ref.read(acoesEstoqueProvider).desfazer(ms);
                    _novo(item: i.codigo);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Desfeito. O contrário foi lançado como ajuste.')));
                  },
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Desfazer'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "entrou na" / "entraram na", "saiu da" / "saíram da".
String _verbo(bool entrada, double quantidade) => switch ((entrada, quantidade == 1)) {
  (true, true) => 'entrou n',
  (true, false) => 'entraram n',
  (false, true) => 'saiu d',
  (false, false) => 'saíram d',
};
