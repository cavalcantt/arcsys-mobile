import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/banco.dart';
import '../dados/providers.dart';
import '../dominio/configuracao.dart';
import '../dominio/motor.dart';
import '../dominio/perfil.dart';
import 'comprovante.dart';
import 'pegue_lotes.dart';

enum _Modo { entrada, saida, transferencia, ajuste }

Future<void> abrirEntrada(BuildContext context, WidgetRef ref, {String? item}) => _abrir(context, ref, _Modo.entrada, item);
Future<void> abrirSaida(BuildContext context, WidgetRef ref, {String? item}) => _abrir(context, ref, _Modo.saida, item);
Future<void> abrirTransferencia(BuildContext context, WidgetRef ref, {String? item}) => _abrir(context, ref, _Modo.transferencia, item);
Future<void> abrirAjuste(BuildContext context, WidgetRef ref, {String? item}) => _abrir(context, ref, _Modo.ajuste, item);

Future<void> _abrir(BuildContext context, WidgetRef ref, _Modo modo, String? item) {
  final chave = GlobalKey<_FormularioState>();
  final (titulo, subtitulo, botao) = switch (modo) {
    _Modo.entrada => ('Entrada de material', 'Compra, doação ou devolução. Leia a chave da NF-e para preencher sozinho.', 'Dar entrada'),
    _Modo.saida => ('Saída de material', 'Para um setor. O sistema escolhe o lote que vence primeiro.', 'Lançar saída'),
    _Modo.transferencia => ('Transferência entre locais', 'Leva o material de um local para outro, com os mesmos lotes.', 'Transferir'),
    _Modo.ajuste => ('Ajuste de saldo', 'Corrige o saldo de um local. Sempre com o motivo.', 'Ajustar'),
  };
  return mostrarModal<void>(
    context,
    titulo: titulo,
    subtitulo: subtitulo,
    conteudo: (_) => _Formulario(key: chave, modo: modo, itemInicial: item),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      FilledButton(
        onPressed: () {
          final antes = ref.read(lancamentosProvider).length;
          final msg = chave.currentState?.confirmar(ref);
          if (msg == null) return;
          Navigator.pop(ctx);
          final novos = ref.read(lancamentosProvider);
          // celular: comprovante em ticket; computador: o aviso de sempre
          if (MediaQuery.sizeOf(context).width < Quebra.celular && novos.length > antes) {
            mostrarComprovante(context, ref, novos.last);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
          }
        },
        child: Text(botao),
      ),
    ],
  );
}

class _Formulario extends ConsumerStatefulWidget {
  const _Formulario({super.key, required this.modo, this.itemInicial});
  final _Modo modo;
  final String? itemInicial;

  @override
  ConsumerState<_Formulario> createState() => _FormularioState();
}

/// Lote e validade são lidos na embalagem, não adivinhados pelo sistema.
const _avisoLote = 'Este material é controlado por lote: leia o lote e a validade na embalagem e preencha abaixo.';

class _FormularioState extends ConsumerState<_Formulario> {
  late String? _item = widget.itemInicial;
  String? _local;
  String? _destino;
  String? _setor;
  final _qtd = TextEditingController(text: '1');
  final _custo = TextEditingController();
  final _lote = TextEditingController();
  final _doc = TextEditingController();
  final _motivo = TextEditingController();
  DateTime? _validade;
  String? _erro;
  String? _aviso;

  ({List<LocalEstoque> locais, List<Setor> setores, String local, String destino, String? setor}) _resolverPadroes(Cadastros cad, ConfiguracaoEstoque cfg, String? filialAtiva) {
    final locais = cad.locaisAtivos.isNotEmpty ? cad.locaisAtivos : cad.locais;
    final codLocais = {for (final l in locais) l.codigo};
    final daFilial = filialAtiva == null ? null : locais.where((l) => l.filial == filialAtiva).map((l) => l.codigo).firstOrNull;
    final localPadrao = _local != null && codLocais.contains(_local)
        ? _local!
        : (daFilial ?? (codLocais.contains(cfg.localPadrao) ? cfg.localPadrao : (locais.isNotEmpty ? locais.first.codigo : '')));
    final destinoPadrao = _destino != null && codLocais.contains(_destino) && _destino != localPadrao
        ? _destino!
        : (locais.where((l) => l.codigo != localPadrao).map((l) => l.codigo).firstOrNull ?? localPadrao);
    final setores = cad.setoresAtivos.isNotEmpty ? cad.setoresAtivos : cad.setores;
    final codSetores = {for (final s in setores) s.codigo};
    final setorPadrao = _setor != null && codSetores.contains(_setor) ? _setor : setores.firstOrNull?.codigo;
    return (locais: locais, setores: setores, local: localPadrao, destino: destinoPadrao, setor: setorPadrao);
  }

  void _somarQtd(double delta) {
    final atual = _num(_qtd) ?? 0;
    final proximo = (atual + delta).clamp(0.0, 999999.0);
    setState(() {
      _qtd.text = Formato.quantidade(proximo);
      _erro = null;
    });
  }

  @override
  void dispose() {
    for (final c in [_qtd, _custo, _lote, _doc, _motivo]) {
      c.dispose();
    }
    super.dispose();
  }

  // o parser dos cadastros entende "1.234,50", "13,5" e "13.50"; o que
  // havia aqui apagava o ponto e transformava 13.50 em 1350
  double? _num(TextEditingController c) => numero(c.text);

  /// Simula a leitura da chave da NF-e: preenche o item abaixo do mínimo, a
  /// quantidade sugerida e o custo. Lote e validade continuam em branco, que
  /// é onde eles estão na vida real: impressos na embalagem.
  void _lerNota() {
    final cad = ref.read(cadastrosProvider);
    final motor = ref.read(motorProvider);
    final hoje = ref.read(hojeProvider);
    final alvo = ref.read(alertasProvider).where((a) => a.tipo == TipoAlerta.abaixoMinimo || a.tipo == TipoAlerta.semSaldo).map((a) => a.item).firstOrNull ?? cad.itens.first.codigo;
    final i = cad.item(alvo)!;
    setState(() {
      _item = alvo;
      final sug = motor.sugestaoCompra(alvo, hoje: hoje);
      _qtd.text = Formato.quantidade(sug > 0 ? sug : (i.maximo > 0 ? i.maximo : 10));
      _custo.text = Formato.decimal(i.custoReferencia, casas: 2);
      _doc.text = 'NF ${18900 + DateTime.now().second}';
      // lote e validade não vêm da chave da nota: estão impressos na
      // embalagem. Quem recebe lê e digita — inventar aqui é criar validade
      // falsa no estoque
      _erro = null;
      _aviso = i.controle == ControleItem.loteValidade ? _avisoLote : null;
    });
  }

  /// Lança e devolve a mensagem de sucesso; nulo se algo impediu (o erro aparece na tela).
  String? confirmar(WidgetRef ref) {
    final cad = ref.read(cadastrosProvider);
    final item = _item == null ? null : cad.item(_item!);
    final q = _num(_qtd);
    if (item == null) return _falhar('Escolha o item pelo código ou pela descrição.');
    if (q == null || (widget.modo != _Modo.ajuste && q <= 0)) return _falhar('Informe a quantidade.');
    final l = ref.read(acoesEstoqueProvider);
    final cfg = ref.read(configuracaoProvider);
    final pad = _resolverPadroes(cad, cfg, ref.read(filialAtivaProvider));
    final veValores = podeFazer(ref.read(usuarioProvider), PermissaoSistema.verValores, ref.read(permissoesSistemaProvider));
    try {
      switch (widget.modo) {
        case _Modo.entrada:
          final custoInformado = veValores ? _num(_custo) : null;
          final custoPadrao = ref.read(motorProvider).custoMedio(item.codigo);
          final custo = custoInformado ?? (custoPadrao > 0 ? custoPadrao : item.custoReferencia);
          l.entrada(
            item: item.codigo,
            local: pad.local,
            quantidade: q,
            custoUnitario: custo,
            lote: _lote.text.trim().isEmpty ? null : _lote.text.trim(),
            validade: _validade,
            documento: _doc.text.trim().isEmpty ? null : _doc.text.trim(),
          );
          return 'Entrada de ${Formato.quantidade(q)} ${item.unidade} de ${item.descricao}.';
        case _Modo.saida:
          final ms = l.saida(item: item.codigo, local: pad.local, quantidade: q, setor: pad.setor, motivo: _motivo.text.trim().isEmpty ? 'Uso do setor' : _motivo.text.trim());
          final lotes = ms.map((m) => m.lote).whereType<String>().join(', ');
          return 'Saída de ${Formato.quantidade(q)} ${item.unidade}${lotes.isEmpty ? '' : ' (lotes $lotes)'}.';
        case _Modo.transferencia:
          l.transferir(item: item.codigo, origem: pad.local, destino: pad.destino, quantidade: q);
          return 'Transferido ${Formato.quantidade(q)} ${item.unidade} para ${cad.local(pad.destino)?.nome}.';
        case _Modo.ajuste:
          l.ajustar(item: item.codigo, local: pad.local, diferenca: q, justificativa: _motivo.text);
          return 'Ajuste de ${q > 0 ? '+' : ''}${Formato.quantidade(q)} lançado.';
      }
    } on SaldoInsuficiente catch (e) {
      return _falhar('Saldo insuficiente: pedido ${Formato.quantidade(e.pedido)}, disponível ${Formato.quantidade(e.disponivel)} (sem contar lotes vencidos).');
    } on ArgumentError catch (e) {
      return _falhar('${e.message}');
    } on StateError catch (e) {
      return _falhar(e.message);
    }
  }

  String? _falhar(String msg) {
    setState(() {
      _erro = msg;
      _aviso = null;
    });
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final cfg = ref.watch(configuracaoProvider);
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final bancoAtivo = ref.watch(bancoAtivoProvider);
    final veValores = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.verValores, ref.watch(permissoesSistemaProvider));
    final pad = _resolverPadroes(cad, cfg, ref.watch(filialAtivaProvider));
    final item = _item == null ? null : cad.item(_item!);
    final t = Theme.of(context).textTheme;
    final entrada = widget.modo == _Modo.entrada;
    final passo = (item != null && (cad.unidade(item.unidade)?.fracionada ?? false)) ? 0.5 : 1.0;

    Widget local(String rotulo, String valor, ValueChanged<String> mudar) => CampoRotulado(
      rotulo: rotulo,
      child: DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: valor,
        items: [for (final l in pad.locais) DropdownMenuItem(value: l.codigo, child: Text(l.rotulo, maxLines: 1, softWrap: false))],
        onChanged: (v) => setState(() => mudar(v ?? valor)),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entrada && !bancoAtivo) ...[
          OutlinedButton.icon(onPressed: _lerNota, icon: const Icon(Icons.qr_code_scanner_rounded, size: 18), label: const Text('Ler chave da NF-e', maxLines: 1, softWrap: false)),
          const SizedBox(height: Espaco.g),
        ],
        CampoRotulado(
          rotulo: 'Material',
          ajuda: item == null
              ? null
              : 'Saldo em ${cad.local(pad.local)?.nome}: ${Formato.quantidade(motor.disponivel(item.codigo, pad.local, hoje: hoje))} ${item.unidade} disponível · ${item.controle.rotulo}',
          child: Autocomplete<ItemCadastro>(
            key: ValueKey(_item),
            initialValue: TextEditingValue(text: item?.rotulo ?? ''),
            displayStringForOption: (i) => i.rotulo,
            optionsBuilder: (v) {
              return cad.itens.where((i) => i.ativo && RegrasCadastro.corresponde(i, v.text)).take(12);
            },
            onSelected: (i) => setState(() {
              _item = i.codigo;
              _erro = null;
              _aviso = widget.modo == _Modo.entrada && i.controle == ControleItem.loteValidade ? _avisoLote : null;
            }),
            fieldViewBuilder: (context, ctrl, foco, enviar) => TextField(
              controller: ctrl,
              focusNode: foco,
              decoration: const InputDecoration(hintText: 'Digite o código ou descrição', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
        ),
        const SizedBox(height: Espaco.g),
        if (widget.modo == _Modo.ajuste)
          CampoRotulado(
            rotulo: 'Diferença (use - para tirar)',
            child: TextField(
              controller: _qtd,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(suffixText: item?.unidade),
            ),
          )
        else
          CampoRotulado(
            rotulo: 'Quantidade',
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  height: 52,
                  child: IconButton.filledTonal(
                    tooltip: 'Menos',
                    onPressed: (_num(_qtd) ?? 0) <= 0 ? null : () => _somarQtd(-passo),
                    icon: const Icon(Icons.remove_rounded, size: 26),
                  ),
                ),
                const SizedBox(width: Espaco.p),
                Expanded(
                  child: TextField(
                    controller: _qtd,
                    textAlign: TextAlign.center,
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(suffixText: item?.unidade),
                  ),
                ),
                const SizedBox(width: Espaco.p),
                SizedBox(
                  width: 52,
                  height: 52,
                  child: IconButton.filled(
                    tooltip: 'Mais',
                    onPressed: () => _somarQtd(passo),
                    icon: const Icon(Icons.add_rounded, size: 26),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Espaco.g),
        local(entrada ? 'Local de entrada' : 'Local de origem', pad.local, (v) => _local = v),
        if (widget.modo == _Modo.transferencia) ...[const SizedBox(height: Espaco.g), local('Local de destino', pad.destino, (v) => _destino = v)],
        if (widget.modo == _Modo.saida && pad.setores.isNotEmpty) ...[
          const SizedBox(height: Espaco.g),
          CampoRotulado(
            rotulo: 'Setor que recebe',
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: pad.setor,
              items: [for (final s in pad.setores) DropdownMenuItem(value: s.codigo, child: Text(s.nome, maxLines: 1, softWrap: false))],
              onChanged: (v) => setState(() => _setor = v),
            ),
          ),
        ],
        if (entrada && veValores) ...[
          const SizedBox(height: Espaco.g),
          CampoRotulado(
            rotulo: 'Custo unitário (opcional)',
            child: TextField(
              controller: _custo,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixText: 'R\$ ',
                hintText: item == null
                    ? '0,00'
                    : Formato.decimal(motor.custoMedio(item.codigo) > 0 ? motor.custoMedio(item.codigo) : item.custoReferencia, casas: 2),
              ),
            ),
          ),
        ],
        // qual caixa pegar: o lote que vence primeiro (e o vencido que não pode sair)
        if (item != null && (widget.modo == _Modo.saida || widget.modo == _Modo.transferencia))
          PegueLotes(item: item.codigo, local: pad.local, quantidade: double.tryParse(_qtd.text.replaceAll(',', '.')) ?? 0),
        if (entrada) ...[
          const SizedBox(height: Espaco.g),
          CampoRotulado(
            rotulo: 'Nota fiscal (opcional)',
            child: TextField(controller: _doc, decoration: const InputDecoration(hintText: 'Ex.: NF 12345')),
          ),
          if (item?.controle != ControleItem.quantidade) ...[
            const SizedBox(height: Espaco.g),
            CampoRotulado(
              rotulo: item?.controle == ControleItem.serie ? 'Série (base)' : 'Lote',
              child: TextField(controller: _lote, decoration: const InputDecoration(hintText: 'Leia na embalagem')),
            ),
          ],
          if (item?.controle == ControleItem.loteValidade) ...[
            const SizedBox(height: Espaco.g),
            CampoRotulado(
              rotulo: 'Validade',
              child: OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(context: context, firstDate: hoje, lastDate: DateTime(hoje.year + 5), initialDate: _validade ?? hoje.add(const Duration(days: 180)));
                  if (d != null) setState(() => _validade = d);
                },
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(_validade == null ? 'Escolher data' : 'Vence ${Formato.data(_validade!)}', maxLines: 1, softWrap: false),
              ),
            ),
          ],
        ],
        if (widget.modo == _Modo.saida || widget.modo == _Modo.ajuste) ...[
          const SizedBox(height: Espaco.g),
          Builder(
            builder: (context) {
              final cfg = ref.watch(configuracaoProvider);
              final opcoes = widget.modo == _Modo.ajuste ? cfg.motivosAjuste : cfg.motivosSaida;
              if (_motivo.text.isEmpty) _motivo.text = opcoes.first;
              return CampoRotulado(
                rotulo: 'Motivo',
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: opcoes.contains(_motivo.text) ? _motivo.text : opcoes.first,
                  items: [for (final m in opcoes) DropdownMenuItem(value: m, child: Text(m, maxLines: 1, softWrap: false))],
                  onChanged: (v) => setState(() => _motivo.text = v ?? _motivo.text),
                ),
              );
            },
          ),
        ],
        if (_aviso != null) ...[const SizedBox(height: Espaco.g), Aviso(titulo: 'Confira na embalagem', texto: _aviso!, cor: Cores.alerta, icone: Icons.inventory_2_outlined)],
        if (_erro != null) ...[const SizedBox(height: Espaco.g), Aviso(titulo: 'Não deu para lançar', texto: _erro!, cor: Cores.perigo, icone: Icons.block_rounded)],
      ],
    );
  }
}
