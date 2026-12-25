import 'package:cadastros/cadastros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart' show Formato;

import '../dominio/configuracao.dart';
import '../dominio/enderecos.dart';
import '../dominio/inventario.dart';
import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../dominio/operacoes.dart';
import '../dominio/servicos.dart';
import 'banco.dart';
import 'demo_estoque.dart';
import 'kits_demo.dart';

/// Os 60 dias simulados (calculados uma vez).
final demoEstoqueProvider = Provider<DemoEstoque>((ref) => gerarDemoEstoque(hoje: ref.watch(hojeProvider), cadastros: ref.read(cadastrosProvider)));

/// Movimentos lançados nesta sessão (pelas telas). Só guarda a lista; quem
/// confere as regras e monta os movimentos é a [EstoqueAcoes].
final lancamentosProvider = NotifierProvider<LancamentosNotifier, List<Movimento>>(LancamentosNotifier.new);

class LancamentosNotifier extends Notifier<List<Movimento>> {
  @override
  List<Movimento> build() => const [];

  void adicionar(List<Movimento> ms) => state = [...state, ...ms];
  void limpar() => state = const [];
}

/// Ações das telas (entrada, saída, transferência, ajuste, descarte, baixa de
/// kit). Ficam fora do [LancamentosNotifier] porque leem o motor, e o motor
/// depende dos lançamentos: no notifier isso seria uma dependência circular.
final acoesEstoqueProvider = Provider<EstoqueAcoes>(EstoqueAcoes.new);

class EstoqueAcoes {
  EstoqueAcoes(this.ref);
  final Ref ref;
  var _seq = 0;

  String _novoId() => 'N${(++_seq).toString().padLeft(4, '0')}';

  OperacoesEstoque _op() => OperacoesEstoque(ref.read(motorProvider), quem: ref.read(usuarioProvider)?.nome ?? 'Sistema', agora: DateTime.now(), novoId: _novoId);

  List<Movimento> _somar(List<Movimento> ms) {
    final antes = ref.read(motorProvider);
    final itens = {for (final m in ms) m.item};
    final saldoAntes = {for (final i in itens) i: antes.saldoItem(i)};
    ref.read(lancamentosProvider.notifier).adicionar(ms);
    _avisarCompras(itens, saldoAntes);
    return ms;
  }

  /// Item que acabou ou passou para baixo do mínimo vira aviso para Compras.
  void _avisarCompras(Set<String> itens, Map<String, double> saldoAntes) {
    final cad = ref.read(cadastrosProvider);
    final depois = ref.read(motorProvider);
    final avisos = ref.read(notificacoesProvider.notifier);
    for (final codigo in itens) {
      final i = cad.item(codigo);
      if (i == null) continue;
      final a = saldoAntes[codigo] ?? 0;
      final d = depois.saldoItem(codigo);
      if (d <= 0 && a > 0) {
        avisos.avisar(
          tipo: TipoNotificacao.acabou,
          titulo: 'Acabou: ${i.rotulo}',
          texto: 'O saldo zerou em todos os estoques. Compre ${Formato.quantidade(depois.sugestaoCompra(codigo, hoje: DateTime.now()))} ${i.unidade}.',
          paraModulo: 'compras',
          rota: '/compras',
        );
      } else if (d < i.minimo && a >= i.minimo) {
        avisos.avisar(
          tipo: TipoNotificacao.abaixoMinimo,
          titulo: 'Abaixo do mínimo: ${i.rotulo}',
          texto: 'Saldo ${Formato.quantidade(d)} ${i.unidade}, mínimo ${Formato.quantidade(i.minimo)}. Sugestão: comprar ${Formato.quantidade(depois.sugestaoCompra(codigo, hoje: DateTime.now()))}.',
          paraModulo: 'compras',
          rota: '/compras',
        );
      }
    }
  }

  /// Para a requisição: as operações com as regras e o lançamento dos
  /// movimentos já montados (com o aviso ao Compras).
  OperacoesEstoque operacoes() => _op();
  String novoId() => _novoId();
  List<Movimento> lancar(List<Movimento> ms) => _somar(ms);

  BancoEstoque get _banco => ref.read(bancoEstoqueProvider);
  double _saldo(String item, String local) => ref.read(motorProvider).saldoItem(item, local: local);

  List<Movimento> entrada({required String item, required String local, required double quantidade, required double custoUnitario, String? lote, DateTime? validade, String? documento}) {
    final r = _somar(_op().entrada(item: item, local: local, quantidade: quantidade, custoUnitario: custoUnitario, lote: lote, validade: validade, documento: documento));
    _banco.entrada(item: item, local: local, quantidade: quantidade, custoUnitario: custoUnitario, lote: lote, validade: validade, documento: documento);
    return r;
  }

  List<Movimento> saida({required String item, required String local, required double quantidade, String? setor, String? motivo}) {
    final r = _somar(_op().saida(item: item, local: local, quantidade: quantidade, setor: setor, motivo: motivo));
    _banco.saida(item: item, local: local, quantidade: quantidade, setor: setor, motivo: motivo);
    return r;
  }

  List<Movimento> transferir({required String item, required String origem, required String destino, required double quantidade}) {
    final r = _somar(_op().transferencia(item: item, origem: origem, destino: destino, quantidade: quantidade));
    _banco.transferir(item: item, origem: origem, destino: destino, quantidade: quantidade);
    return r;
  }

  void _exigirPermissao(PermissaoSistema p, String mensagem) {
    final u = ref.read(usuarioProvider);
    final perms = ref.read(permissoesSistemaProvider);
    if (u != null && !podeFazer(u, p, perms)) throw StateError(mensagem);
  }

  Movimento ajustar({required String item, required String local, required double diferenca, required String justificativa, String? lote}) {
    _exigirPermissao(PermissaoSistema.ajustarEstoque, 'O seu cargo não pode ajustar o estoque.');
    final contado = _saldo(item, local) + diferenca;
    final r = _somar([_op().ajuste(item: item, local: local, diferenca: diferenca, justificativa: justificativa, lote: lote)]).first;
    _banco.ajustar(item: item, local: local, contado: contado, motivo: justificativa);
    return r;
  }

  /// Acerta a contagem repartindo a diferença pelos lotes (ver
  /// [OperacoesEstoque.ajusteDaContagem]).
  List<Movimento> ajustarContagem({required String item, required String local, required double diferenca, required String justificativa}) {
    _exigirPermissao(PermissaoSistema.ajustarEstoque, 'O seu cargo não pode ajustar o estoque.');
    final contado = _saldo(item, local) + diferenca;
    final r = _somar(_op().ajusteDaContagem(item: item, local: local, diferenca: diferenca, justificativa: justificativa));
    _banco.ajustar(item: item, local: local, contado: contado, motivo: justificativa);
    return r;
  }

  Movimento descartar({required String item, required String local, required String lote, required String motivo}) {
    _exigirPermissao(PermissaoSistema.ajustarEstoque, 'O seu cargo não pode descartar materiais.');
    final r = _somar([_op().descarte(item: item, local: local, lote: lote, motivo: motivo)]).first;
    _banco.descartar(item: item, local: local, lote: lote, motivo: motivo);
    return r;
  }

  /// Desfaz movimentos lançados há pouco: lança o contrário como ajuste, com
  /// o motivo. Nada se apaga.
  List<Movimento> desfazer(List<Movimento> ms, {String motivo = 'Desfeito logo depois de lançar'}) {
    _exigirPermissao(PermissaoSistema.ajustarEstoque, 'O seu cargo não pode desfazer lançamentos.');
    final op = _op();
    final r = <Movimento>[];
    final alvo = <String, ({String item, String local, double dif})>{};
    for (final m in ms) {
      final local = m.tipo == TipoMovimento.entrada ? m.destino! : (m.origem ?? m.destino!);
      final sinal = m.tipo == TipoMovimento.entrada ? -1.0 : 1.0;
      if (m.tipo == TipoMovimento.transferencia || m.tipo == TipoMovimento.ajuste) continue;
      r.add(op.ajuste(item: m.item, local: local, diferenca: sinal * m.quantidade, justificativa: '$motivo (${m.id})', lote: m.lote));
      final k = '${m.item}|$local';
      alvo[k] = (item: m.item, local: local, dif: (alvo[k]?.dif ?? 0) + sinal * m.quantidade);
    }
    final contados = [for (final x in alvo.values) (item: x.item, local: x.local, contado: _saldo(x.item, x.local) + x.dif)];
    final feito = _somar(r);
    for (final x in contados) {
      _banco.ajustar(item: x.item, local: x.local, contado: x.contado, motivo: motivo);
    }
    return feito;
  }

  /// Conferência rápida (cega): a pessoa diz quanto contou e o sistema lança
  /// o ajuste repartido por lote. Devolve a diferença (0 = bateu).
  double conferir({required String item, required String local, required double contado, String motivo = 'Conferência na placa'}) {
    _exigirPermissao(PermissaoSistema.ajustarEstoque, 'O seu cargo não pode ajustar o estoque.');
    if (!contado.isFinite || contado < 0) throw ArgumentError('Informe uma quantidade contada válida.');
    final sistema = ref.read(motorProvider).saldoItem(item, local: local);
    final dif = contado - sistema;
    if (dif.abs() < 1e-9) return 0;
    final ms = _op().ajusteDaContagem(item: item, local: local, diferenca: dif, justificativa: motivo);
    _somar(ms);
    _banco.ajustar(item: item, local: local, contado: contado, motivo: motivo);
    final i = ref.read(cadastrosProvider).item(item);
    ref
        .read(notificacoesProvider.notifier)
        .avisar(
          tipo: TipoNotificacao.informacao,
          titulo: 'Diferença na conferência: ${i?.rotulo ?? item}',
          texto: 'Sistema ${Formato.quantidade(sistema)}, contado ${Formato.quantidade(contado)} no ${ref.read(cadastrosProvider).local(local)?.nome ?? local}. O ajuste já foi lançado.',
          paraModulo: 'almoxarifado',
          rota: '/estoque/movimentacoes',
        );
    return dif;
  }

  /// Falta comunicada pela placa: vira aviso para o estoque e para compras.
  void avisarFalta({required String item, required String local, required double necessario, required String prioridade, String? observacao}) {
    final cad = ref.read(cadastrosProvider);
    final i = cad.item(item);
    for (final modulo in ['almoxarifado', 'compras']) {
      ref
          .read(notificacoesProvider.notifier)
          .avisar(
            tipo: TipoNotificacao.acabou,
            titulo: 'Falta ($prioridade): ${i?.rotulo ?? item}',
            texto: 'Pedem ${Formato.quantidade(necessario)} ${i?.unidade ?? ''} no ${cad.local(local)?.nome ?? local}${observacao == null || observacao.isEmpty ? '' : '. $observacao'}.',
            paraModulo: modulo,
            rota: modulo == 'compras' ? '/compras?itens=$item' : '/estoque/itens',
          );
    }
  }

  List<Movimento> baixar({required KitServico kit, required Atendimento atendimento, required String local}) => _somar(baixarKit(op: _op(), kit: kit, atendimento: atendimento, local: local));
}

/// Todos os movimentos: a simulação, as entradas que vieram de Compras e os
/// lançamentos da sessão.
final movimentosProvider = Provider<List<Movimento>>((ref) {
  final banco = ref.watch(movimentosBancoProvider);
  if (banco != null) return [...banco, ...ref.watch(lancamentosProvider)];
  if (ref.watch(bancoAtivoProvider)) return ref.watch(lancamentosProvider);
  final demo = ref.watch(demoEstoqueProvider);
  final eventos = ref.watch(integracaoProvider);
  final cad = ref.watch(cadastrosProvider);
  final daCompra = <Movimento>[];
  var n = 0;
  // a entrada da compra passa pelas mesmas regras da entrada digitada à mão.
  // O motor vazio aqui serve só para consultar o cadastro: entrada não olha
  // saldo, e o motor de verdade só existe depois desta lista.
  final regras = MotorEstoque(const [], cad);
  for (final e in eventos) {
    if (e is! RecebimentoCompra) continue;
    final ops = OperacoesEstoque(regras, quem: e.quem, agora: e.quando, novoId: () => 'C${(++n).toString().padLeft(4, '0')}');
    for (final i in e.itens) {
      try {
        daCompra.addAll(
          ops.entrada(
            item: i.codigo,
            local: e.localDestino,
            quantidade: i.quantidade,
            custoUnitario: i.custoUnitario,
            lote: i.lote ?? (cad.item(i.codigo)?.controle == ControleItem.serie ? '${i.codigo}-${e.pedido}' : null),
            validade: i.validade,
            documento: '${e.notaFiscal} · ${e.pedido}',
            motivo: 'Recebimento de compra',
          ),
        );
      } on ArgumentError {
        // recebimento de material controlado sem lote e validade não entra no
        // saldo: a tela de receber não deixa passar, e completar o dado que
        // falta com um palpite é exatamente o que deixava o estoque mentindo
        continue;
      }
    }
  }
  return [...demo.movimentos, ...daCompra, ...ref.watch(lancamentosProvider)];
});

/// Movimentos gravados no banco (com login). Nulo = demonstração.
final movimentosBancoProvider = NotifierProvider<MovimentosBancoNotifier, List<Movimento>?>(MovimentosBancoNotifier.new);

class MovimentosBancoNotifier extends Notifier<List<Movimento>?> {
  @override
  List<Movimento>? build() => null;

  void substituir(List<Movimento> ms) {
    state = ms;
    ref.read(lancamentosProvider.notifier).limpar();
  }

  void limpar() {
    state = null;
    ref.read(lancamentosProvider.notifier).limpar();
  }
}

final motorProvider = Provider<MotorEstoque>((ref) => MotorEstoque(ref.watch(movimentosProvider), ref.watch(cadastrosProvider)));

final kitsProvider = NotifierProvider<KitsNotifier, List<KitServico>>(KitsNotifier.new);

class KitsNotifier extends Notifier<List<KitServico>> {
  @override
  List<KitServico> build() => ref.watch(bancoAtivoProvider) ? const [] : kitsDemo;
  void substituir(List<KitServico> v) => state = v;

  KitServico? kit(String codigo) {
    for (final k in state) {
      if (k.codigo == codigo) return k;
    }
    return null;
  }

  String proximoCodigo() => 'KIT-${(state.length + 1).toString().padLeft(3, '0')}';

  /// Cria ou atualiza o kit (composição). Precisa de nome e de pelo menos um item.
  void salvar(KitServico k) {
    if (k.nome.trim().isEmpty) throw ArgumentError('Dê um nome ao kit');
    if (k.linhas.isEmpty) throw ArgumentError('O kit precisa de pelo menos um item');
    if (!k.precoVenda.isFinite || k.precoVenda < 0) throw ArgumentError('O preço de venda não pode ser negativo');
    if (k.linhas.any((l) => !l.quantidade.isFinite || l.quantidade <= 0)) throw ArgumentError('Toda quantidade precisa ser maior que zero');
    if (k.linhas.map((l) => l.item).toSet().length != k.linhas.length) throw ArgumentError('Há item repetido no kit');
    state = kit(k.codigo) == null ? [...state, k] : [for (final x in state) x.codigo == k.codigo ? k : x];
  }
}

/// Onde cada item fica guardado, uma posição por item em cada local.
final enderecosProvider = NotifierProvider<EnderecosNotifier, List<EnderecoItem>>(EnderecosNotifier.new);

class EnderecosNotifier extends Notifier<List<EnderecoItem>> {
  @override
  List<EnderecoItem> build() => ref.watch(bancoAtivoProvider) ? const [] : [for (final e in enderecosDemo.entries) (item: e.key, local: 'ALM', endereco: e.value)];
  void substituir(List<EnderecoItem> v) => state = v;

  /// Põe o item na posição. Cada posição guarda um item só, e o mesmo item
  /// pode ter uma posição em cada local: endereçar na sala de preparo não
  /// tira o material da prateleira do almoxarifado.
  void definir(String item, String local, String endereco) {
    final ocupante = state.itemEm(local, endereco);
    if (ocupante != null && ocupante != item) throw ArgumentError('O endereço $endereco já guarda $ocupante');
    state = [
      for (final e in state)
        if (e.item != item || e.local != local) e,
      (item: item, local: local, endereco: endereco),
    ];
  }

  /// Tira o item da prateleira: de um local, com [local]; de todos, sem ele.
  void tirar(String item, {String? local}) => state = [
    for (final e in state)
      if (e.item != item || (local != null && e.local != local)) e,
  ];
}

final configuracaoProvider = NotifierProvider<ConfiguracaoNotifier, ConfiguracaoEstoque>(ConfiguracaoNotifier.new);

class ConfiguracaoNotifier extends Notifier<ConfiguracaoEstoque> {
  @override
  ConfiguracaoEstoque build() => const ConfiguracaoEstoque();
  void substituir(ConfiguracaoEstoque v) => state = v;

  void salvar(ConfiguracaoEstoque c) {
    final u = ref.read(usuarioProvider);
    final perms = ref.read(permissoesSistemaProvider);
    if (u != null && !podeFazer(u, PermissaoSistema.editarParametros, perms)) {
      throw StateError('O seu cargo não pode mudar os parâmetros do estoque.');
    }
    if (c.servico.trim().isEmpty || c.kit.trim().isEmpty) throw ArgumentError('Os nomes não podem ficar em branco');
    if (c.diasAlertaValidade < 1 || c.diasSemGiro < 1) throw ArgumentError('Os prazos precisam ser de pelo menos 1 dia');
    state = c;
  }
}

final atendimentosProvider = NotifierProvider<AtendimentosNotifier, List<Atendimento>>(AtendimentosNotifier.new);

class AtendimentosNotifier extends Notifier<List<Atendimento>> {
  @override
  List<Atendimento> build() => ref.watch(bancoAtivoProvider) ? const [] : ref.read(demoEstoqueProvider).atendimentos.reversed.toList();
  void substituir(List<Atendimento> v) => state = v;

  /// Baixa o kit do atendimento no almoxarifado e avisa o Financeiro do custo.
  void baixarKit(String codigo) {
    final at = state.firstWhere((a) => a.codigo == codigo);
    if (at.kitBaixado) throw StateError('O kit deste atendimento já foi baixado.');
    final kit = ref.read(kitsProvider.notifier).kit(at.kit);
    if (kit == null) throw StateError('Kit do atendimento não encontrado.');
    final ms = ref.read(acoesEstoqueProvider).baixar(kit: kit, atendimento: at, local: ref.read(configuracaoProvider).localPadrao);
    final motor = ref.read(motorProvider);
    final custo = ms.fold<double>(0, (s, m) => s + m.quantidade * motor.custoMedio(m.item));
    state = [for (final a in state) a.codigo == codigo ? a.copyWith(custoBaixado: custo, etapa: EtapaAtendimento.kitSeparado) : a];
    ref.read(bancoEstoqueProvider).baixarKit(codigo);
    ref.read(integracaoProvider.notifier).publicar(ConsumoServico(quando: DateTime.now(), quem: ref.read(usuarioProvider)?.nome ?? 'Sistema', servico: codigo, plano: kit.nome, custoTotal: custo));
  }

  void avancar(String codigo) => state = [
    for (final a in state)
      if (a.codigo == codigo && a.etapa.index < EtapaAtendimento.values.length - 1) a.copyWith(etapa: EtapaAtendimento.values[a.etapa.index + 1]) else a,
  ];
}

final inventariosProvider = NotifierProvider<InventariosNotifier, List<ContagemInventario>>(InventariosNotifier.new);

class InventariosNotifier extends Notifier<List<ContagemInventario>> {
  @override
  List<ContagemInventario> build() => const [];

  ContagemInventario abrir(String local) {
    final motor = ref.read(motorProvider);
    final itens = <String>{
      for (final s in motor.saldos)
        if (s.local == local) s.item,
    }.toList()..sort();
    final c = ContagemInventario(codigo: 'INV-${(state.length + 1).toString().padLeft(3, '0')}', local: local, inicio: DateTime.now(), itens: itens, responsavel: ref.read(usuarioProvider)?.nome);
    state = [c, ...state];
    return c;
  }

  void contar(String codigo, String item, double quantidade) => state = [for (final c in state) c.codigo == codigo ? c.contar(item, quantidade) : c];

  /// Fecha a contagem e lança um ajuste para cada diferença.
  void finalizar(String codigo, {required String justificativa}) {
    final u = ref.read(usuarioProvider);
    final perms = ref.read(permissoesSistemaProvider);
    if (u != null && !podeFazer(u, PermissaoSistema.ajustarEstoque, perms)) {
      throw StateError('O seu cargo não pode finalizar o inventário.');
    }
    final c = state.firstWhere((x) => x.codigo == codigo);
    if (c.finalizada) throw StateError('Esta contagem já foi finalizada.');
    if (justificativa.trim().length < 5) throw ArgumentError('Explique o motivo do ajuste (pelo menos 5 caracteres).');
    final motor = ref.read(motorProvider);
    for (final d in c.diferencas(motor)) {
      if (d.diferenca.abs() < 1e-9) continue;
      ref.read(acoesEstoqueProvider).ajustarContagem(item: d.item, local: c.local, diferenca: d.diferenca, justificativa: '${c.codigo}: ${justificativa.trim()}');
    }
    state = [for (final x in state) x.codigo == codigo ? x.finalizar() : x];
  }
}

/// Liga o "ao vivo" do painel (a demonstração lança movimentos sozinha).
final aoVivoProvider = NotifierProvider<AoVivoNotifier, bool>(AoVivoNotifier.new);

class AoVivoNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void alternar() => state = !state;
}

/// Alertas do momento (atalho usado em várias telas).
final alertasProvider = Provider<List<AlertaEstoque>>((ref) {
  final c = ref.watch(configuracaoProvider);
  return ref.watch(motorProvider).alertas(hoje: ref.watch(hojeProvider), diasValidade: c.diasAlertaValidade, diasSemGiro: c.diasSemGiro);
});
