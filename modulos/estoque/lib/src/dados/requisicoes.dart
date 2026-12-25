import 'package:cadastros/cadastros.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/configuracao.dart';
import '../dominio/movimento.dart';
import '../dominio/requisicao.dart';
import 'banco.dart';
import 'providers.dart';

final requisicoesEstoqueProvider = NotifierProvider<RequisicoesEstoqueNotifier, List<RequisicaoEstoque>>(RequisicoesEstoqueNotifier.new);

/// O fluxo da requisição: pedir → baixa → (em caminho → entrada) ou entregue.
/// Quem pede nunca mexe no saldo: só o almoxarife dá a baixa.
class RequisicoesEstoqueNotifier extends Notifier<List<RequisicaoEstoque>> {
  void substituir(List<RequisicaoEstoque> v) => state = v;
  BancoEstoque get _banco => ref.read(bancoEstoqueProvider);

  @override
  List<RequisicaoEstoque> build() {
    if (ref.watch(bancoAtivoProvider)) return const [];
    final hoje = ref.read(hojeProvider);
    return [
      RequisicaoEstoque(
        codigo: RegrasRequisicao.numero(4),
        tipo: TipoRequisicao.transferencia,
        origem: 'ALM',
        destino: 'FL2',
        itens: const [(item: '3', quantidade: 2)],
        solicitante: 'Bruno Oliveira',
        criadaEm: hoje.subtract(const Duration(minutes: 50)),
        canal: CanalPedido.portal,
        situacao: SituacaoRequisicao.aguardandoAprovacao,
        etapas: [
          (rotulo: 'Pedido', quem: 'Bruno Oliveira', quando: hoje.subtract(const Duration(minutes: 50)), texto: 'Almoxarifado Filial 2 pede ao central'),
          (rotulo: 'Espera o gestor', quem: 'Sistema', quando: hoje.subtract(const Duration(minutes: 50)), texto: 'Item crítico: Urna semi-luxo com visor 1,90m'),
        ],
      ),
      RequisicaoEstoque(
        codigo: RegrasRequisicao.numero(3),
        tipo: TipoRequisicao.retirada,
        origem: 'ALM',
        itens: const [(item: '12', quantidade: 1)],
        solicitante: 'Juliana Prado',
        pessoa: 'P002',
        empresa: 'E01',
        setor: 'PRP',
        criadaEm: hoje.subtract(const Duration(minutes: 35)),
        canal: CanalPedido.balcao,
        motivo: 'Uso em outro serviço',
        situacao: SituacaoRequisicao.aguardandoAprovacao,
        etapas: [
          (rotulo: 'Pedido', quem: 'Juliana Prado', quando: hoje.subtract(const Duration(minutes: 35)), texto: 'Tablet do almoxarifado · Uso em outro serviço'),
          (rotulo: 'Espera o gestor', quem: 'Sistema', quando: hoje.subtract(const Duration(minutes: 35)), texto: 'Item crítico: Kit maquiagem de preparação'),
        ],
      ),
      RequisicaoEstoque(
        codigo: RegrasRequisicao.numero(2),
        tipo: TipoRequisicao.transferencia,
        origem: 'ALM',
        destino: 'FL1',
        itens: const [(item: '28', quantidade: 4), (item: '33', quantidade: 2), (item: '34', quantidade: 3)],
        solicitante: 'Diego Martins',
        criadaEm: hoje.subtract(const Duration(hours: 3)),
        canal: CanalPedido.portal,
        etapas: [(rotulo: 'Pedido', quem: 'Diego Martins', quando: hoje.subtract(const Duration(hours: 3)), texto: 'Almoxarifado Filial 1 pede ao central')],
      ),
      RequisicaoEstoque(
        codigo: RegrasRequisicao.numero(1),
        tipo: TipoRequisicao.retirada,
        origem: 'ALM',
        itens: const [(item: '28', quantidade: 1), (item: '29', quantidade: 5)],
        solicitante: 'Juliana Prado',
        pessoa: 'P002',
        empresa: 'E01',
        setor: 'PRP',
        criadaEm: hoje.subtract(const Duration(minutes: 20)),
        canal: CanalPedido.balcao,
        etapas: [(rotulo: 'Pedido', quem: 'Juliana Prado', quando: hoje.subtract(const Duration(minutes: 20)), texto: CanalPedido.balcao.rotulo)],
      ),
    ];
  }

  String get _quem => ref.read(usuarioProvider)?.nome ?? 'Almoxarifado';
  ConfiguracaoEstoque get _config => ref.read(configuracaoProvider);

  /// Pedido com item crítico espera o gestor; o gestor recebe o aviso.
  RequisicaoEstoque _conferirCriticos(RequisicaoEstoque r) {
    final criticos = RegrasRequisicao.criticos(r.itens, _config.itensCriticos);
    if (criticos.isEmpty) return r;
    final cad = ref.read(cadastrosProvider);
    final nomes = [for (final c in criticos) cad.item(c)?.descricao ?? c].join(', ');
    ref
        .read(notificacoesProvider.notifier)
        .avisar(
          tipo: TipoNotificacao.informacao,
          titulo: 'Aprovar ${r.codigo}: item crítico',
          texto: '${r.solicitante} pediu $nomes. A requisição espera a sua aprovação.',
          paraModulo: 'almoxarifado',
          rota: '/estoque',
        );
    return r.copyWith(situacao: SituacaoRequisicao.aguardandoAprovacao, etapa: (rotulo: 'Espera o gestor', quem: 'Sistema', quando: r.criadaEm, texto: 'Item crítico: $nomes'));
  }

  /// Quem aprova item crítico: respeita as permissões configuradas no sistema.
  bool get podeAprovar => podeFazer(ref.read(usuarioProvider), PermissaoSistema.aprovar, ref.read(permissoesSistemaProvider));

  /// O gestor aprova a requisição com item crítico: ela volta para a fila do almoxarifado.
  RequisicaoEstoque aprovar(String codigo) {
    if (!podeAprovar) throw StateError('O seu cargo não pode aprovar itens críticos.');
    final r = _achar(codigo);
    if (r.situacao != SituacaoRequisicao.aguardandoAprovacao) throw StateError('${r.codigo} não espera aprovação.');
    final feita = r.copyWith(situacao: SituacaoRequisicao.aberta, etapa: (rotulo: 'Aprovada', quem: _quem, quando: DateTime.now(), texto: 'Liberada pelo gestor'));
    _trocar(feita);
    _banco.aprovar(codigo);
    return feita;
  }

  String _proximo() {
    var maior = 0;
    for (final r in state) {
      final n = int.tryParse(r.codigo.replaceAll(RegExp(r'\D'), '')) ?? 0;
      if (n > maior) maior = n;
    }
    return RegrasRequisicao.numero(maior + 1);
  }

  RequisicaoEstoque _achar(String codigo) => state.firstWhere((r) => r.codigo == codigo, orElse: () => throw StateError('Requisição $codigo não encontrada'));

  void _trocar(RequisicaoEstoque r) => state = [for (final x in state) x.codigo == r.codigo ? r : x];

  static List<ItemRequisicao> _limpar(List<ItemRequisicao> itens) {
    final soma = <String, double>{};
    for (final i in itens) {
      if (!i.quantidade.isFinite) throw ArgumentError('Quantidade inválida.');
      if (i.quantidade > 0) soma[i.item] = (soma[i.item] ?? 0) + i.quantidade;
    }
    if (soma.isEmpty) throw ArgumentError('Escolha pelo menos um material.');
    return [for (final e in soma.entries) (item: e.key, quantidade: e.value)];
  }

  /// Itens que a pessoa já pegou dentro do prazo (pede o motivo).
  Set<String> repetidos(String pessoa, Iterable<String> itens) => RegrasRequisicao.repetidos(historico: state, pessoa: pessoa, itens: itens, agora: DateTime.now(), dias: _config.diasRepeticao);

  /// A pessoa pede no balcão (tablet) ou pelo app. Não mexe no saldo.
  RequisicaoEstoque pedirRetirada({required String local, required String pessoa, required List<ItemRequisicao> itens, CanalPedido canal = CanalPedido.balcao, String? motivo}) {
    final grupo = ref.read(empresasGrupoProvider);
    final p = grupo.pessoa(pessoa);
    if (p == null || !p.ativo) throw StateError('Pessoa não cadastrada.');
    final lista = _limpar(itens);
    final motor = ref.read(motorProvider);
    final cad = ref.read(cadastrosProvider);
    for (final i in lista) {
      final tem = motor.disponivel(i.item, local, hoje: DateTime.now());
      if (i.quantidade > tem + 1e-9) throw StateError('Só tem ${tem.toStringAsFixed(0)} de ${cad.item(i.item)?.descricao ?? i.item}.');
    }
    if ((motivo ?? '').trim().isEmpty && repetidos(pessoa, lista.map((i) => i.item)).isNotEmpty) {
      throw StateError(_config.diasRepeticao == 1 ? 'Você já pegou este material hoje. Diga o motivo.' : 'Você já pegou este material nos últimos ${_config.diasRepeticao} dias. Diga o motivo.');
    }
    final agora = DateTime.now();
    final r = RequisicaoEstoque(
      codigo: _proximo(),
      tipo: TipoRequisicao.retirada,
      origem: local,
      itens: lista,
      solicitante: p.nome,
      pessoa: p.codigo,
      empresa: p.empresa,
      setor: p.setor,
      criadaEm: agora,
      canal: canal,
      motivo: motivo,
      etapas: [
        (rotulo: 'Pedido', quem: p.nome, quando: agora, texto: [canal.rotulo, ?motivo].join(' · ')),
      ],
    );
    final feita = _conferirCriticos(r);
    state = [feita, ...state];
    _banco.pedirRetirada(feita, local: local, pessoa: pessoa, canal: canal, motivo: motivo);
    return feita;
  }

  /// Contingência: o crachá não leu, a pessoa não está no cadastro ou o tablet
  /// parou. O almoxarife registra a retirada (pessoa da lista ou nome digitado)
  /// e já dá a baixa. Ninguém fica sem material.
  RequisicaoEstoque retiradaPeloAlmoxarife({required String local, required List<ItemRequisicao> itens, required String empresa, String? pessoa, String? nome, String? motivo}) {
    final grupo = ref.read(empresasGrupoProvider);
    final p = pessoa == null ? null : grupo.pessoa(pessoa);
    if (pessoa != null && (p == null || !p.ativo)) throw StateError('Pessoa inativa ou não cadastrada.');
    final quem = p?.nome ?? (nome ?? '').trim();
    if (quem.length < 3) throw ArgumentError('Escolha a pessoa ou digite o nome dela.');
    final emp = grupo.empresa(empresa);
    if (emp == null || !emp.ativo) throw ArgumentError('Escolha uma empresa (CNPJ) ativa.');
    final lista = _limpar(itens);
    final motor = ref.read(motorProvider);
    for (final i in lista) {
      final tem = motor.disponivel(i.item, local, hoje: DateTime.now());
      if (i.quantidade > tem + 1e-9) throw StateError('Só tem ${tem.toStringAsFixed(0)} de ${ref.read(cadastrosProvider).item(i.item)?.descricao ?? i.item} aqui.');
    }
    final agora = DateTime.now();
    final r = RequisicaoEstoque(
      codigo: _proximo(),
      tipo: TipoRequisicao.retirada,
      origem: local,
      itens: lista,
      solicitante: quem,
      pessoa: p?.codigo,
      empresa: empresa,
      setor: p?.setor,
      criadaEm: agora,
      canal: CanalPedido.portal,
      motivo: motivo,
      etapas: [
        (
          rotulo: 'Pedido',
          quem: _quem,
          quando: agora,
          texto:
              'Registrado pelo almoxarife para $quem${p == null ? ' (sem cadastro)' : ''}${RegrasRequisicao.criticos(lista, _config.itensCriticos).isEmpty ? '' : ' · item crítico sem aprovação (contingência)'}',
        ),
      ],
    );
    final anterior = state;
    state = [r, ...state];
    try {
      final feita = _atenderLocal(r.codigo);
      _banco.retiradaPeloAlmoxarife(feita, local: local, empresa: empresa, pessoa: pessoa, nome: nome);
      return feita;
    } catch (_) {
      state = anterior;
      rethrow;
    }
  }

  /// Um almoxarifado pede a outro (filial ao central, ou à filial mais perto).
  RequisicaoEstoque pedirTransferencia({required String origem, required String destino, required List<ItemRequisicao> itens, String? observacao, String? kit}) {
    if (origem == destino) throw ArgumentError('Origem e destino são o mesmo almoxarifado.');
    final lista = _limpar(itens);
    final agora = DateTime.now();
    final cad = ref.read(cadastrosProvider);
    final r = RequisicaoEstoque(
      codigo: _proximo(),
      tipo: TipoRequisicao.transferencia,
      origem: origem,
      destino: destino,
      itens: lista,
      solicitante: _quem,
      criadaEm: agora,
      canal: CanalPedido.portal,
      observacao: observacao,
      kit: kit,
      etapas: [(rotulo: 'Pedido', quem: _quem, quando: agora, texto: '${cad.local(destino)?.nome ?? destino} pede a ${cad.local(origem)?.nome ?? origem}')],
    );
    final feita = _conferirCriticos(r);
    state = [feita, ...state];
    _banco.pedirTransferencia(feita, origem: origem, destino: destino, observacao: observacao, kit: kit);
    return feita;
  }

  /// O almoxarife separa e dá a baixa. Retirada: entrega na hora. Transferência:
  /// o material vai para "em caminho" (fora dos dois estoques) até a entrada.
  /// [quantidades] permite atender menos que o pedido (o que tem).
  RequisicaoEstoque atender(String codigo, {Map<String, double>? quantidades, String? levadoPor, String? recebidoPor}) {
    final feita = _atenderLocal(codigo, quantidades: quantidades, levadoPor: levadoPor, recebidoPor: recebidoPor);
    _banco.atender(codigo, quantidades: quantidades, levadoPor: levadoPor, recebidoPor: recebidoPor);
    return feita;
  }

  RequisicaoEstoque _atenderLocal(String codigo, {Map<String, double>? quantidades, String? levadoPor, String? recebidoPor}) {
    final r = _achar(codigo);
    if (r.situacao != SituacaoRequisicao.aberta) throw StateError('${r.codigo} não está aberta.');
    final q = {for (final i in r.itens) i.item: quantidades?[i.item] ?? i.quantidade};
    for (final e in q.entries) {
      if (e.value < 0 || e.value > r.pedido(e.key) + 1e-9) throw ArgumentError('Quantidade fora do pedido.');
    }
    if (q.values.every((v) => v <= 0)) throw ArgumentError('Nada para entregar: use "Recusar".');
    final acoes = ref.read(acoesEstoqueProvider);
    final op = acoes.operacoes();
    final agora = DateTime.now();
    final ms = <Movimento>[];
    if (r.tipo == TipoRequisicao.retirada) {
      for (final e in q.entries) {
        if (e.value > 0) ms.addAll(op.saida(item: e.key, local: r.origem, quantidade: e.value, setor: r.setor, documento: r.codigo, motivo: 'Retirada · ${r.solicitante}', empresa: r.empresa));
      }
      acoes.lancar(ms);
      final atualizada = r.copyWith(
        situacao: SituacaoRequisicao.entregue,
        atendidos: q,
        recebidoPor: recebidoPor,
        etapa: (
          rotulo: 'Baixa e entrega',
          quem: _quem,
          quando: agora,
          texto: recebidoPor == null ? 'Entregue para ${r.solicitante}' : 'Entregue para ${r.solicitante} · recebido por $recebidoPor (crachá)',
        ),
      );
      _trocar(atualizada);
      return atualizada;
    }
    if ((levadoPor ?? '').trim().isEmpty) throw ArgumentError('Diga quem vai levar o material.');
    for (final e in q.entries) {
      if (e.value > 0) ms.addAll(op.transferencia(item: e.key, origem: r.origem, destino: RegrasRequisicao.localTransito, quantidade: e.value, motivo: '${r.codigo} em caminho'));
    }
    acoes.lancar(ms);
    final atualizada = r
        .copyWith(
          atendidos: q,
          enviados: [for (final m in ms) (item: m.item, lote: m.lote, validade: m.validade, quantidade: m.quantidade)],
          etapa: (rotulo: 'Baixa', quem: _quem, quando: agora, texto: null),
        )
        .copyWith(situacao: SituacaoRequisicao.emCaminho, etapa: (rotulo: 'Em caminho', quem: levadoPor!.trim(), quando: agora, texto: 'Levado por ${levadoPor.trim()}'));
    _trocar(atualizada);
    return atualizada;
  }

  /// Chegou no destino: quem recebe confere e dá a entrada. O que faltou fica
  /// registrado como divergência (sai do "em caminho" com justificativa).
  RequisicaoEstoque receber(String codigo, {Map<String, double>? recebidos, ({String motivo, String? observacao})? divergencia}) {
    final feita = _receberLocal(codigo, recebidos: recebidos, divergencia: divergencia);
    _banco.receber(codigo, recebidos: recebidos, divergencia: divergencia);
    return feita;
  }

  RequisicaoEstoque _receberLocal(String codigo, {Map<String, double>? recebidos, ({String motivo, String? observacao})? divergencia}) {
    final r = _achar(codigo);
    if (r.situacao != SituacaoRequisicao.emCaminho) throw StateError('${r.codigo} não está em caminho.');
    final rec = {for (final e in r.atendidos.entries) e.key: recebidos?[e.key] ?? e.value};
    for (final e in rec.entries) {
      if (e.value < 0 || e.value > (r.atendidos[e.key] ?? 0) + 1e-9) throw ArgumentError('Recebido não pode passar do que foi enviado.');
    }
    final difere = rec.entries.any((e) => e.value < (r.atendidos[e.key] ?? 0) - 1e-9);
    if (difere && (divergencia == null || divergencia.motivo.trim().isEmpty)) throw ArgumentError('Chegou diferente do enviado: aponte o motivo da divergência.');
    final acoes = ref.read(acoesEstoqueProvider);
    final op = acoes.operacoes();
    final agora = DateTime.now();
    final ms = <Movimento>[];
    for (final p in RegrasRequisicao.repartir(r.enviados, rec)) {
      if (p.entra > 0) {
        ms.add(
          Movimento(
            id: acoes.novoId(),
            tipo: TipoMovimento.transferencia,
            item: p.lote.item,
            quantidade: p.entra,
            quando: agora,
            quem: _quem,
            origem: RegrasRequisicao.localTransito,
            destino: r.destino,
            lote: p.lote.lote,
            validade: p.lote.validade,
            documento: r.codigo,
            motivo: '${r.codigo} recebida',
          ),
        );
      }
      if (p.falta > 1e-9) {
        ms.add(op.ajuste(item: p.lote.item, local: RegrasRequisicao.localTransito, diferenca: -p.falta, justificativa: 'Divergência na ${r.codigo}: não chegou', lote: p.lote.lote));
      }
    }
    acoes.lancar(ms);
    final faltou = rec.entries.any((e) => e.value < (r.atendidos[e.key] ?? 0) - 1e-9);
    final cad = ref.read(cadastrosProvider);
    final texto = faltou
        ? 'Faltou: ${[for (final e in rec.entries)
            if (e.value < (r.atendidos[e.key] ?? 0)) '${((r.atendidos[e.key] ?? 0) - e.value).toStringAsFixed(0)} ${cad.item(e.key)?.descricao ?? e.key}'].join(', ')}'
        : 'Tudo conferido';
    final atualizada = r.copyWith(
      situacao: faltou ? SituacaoRequisicao.comDivergencia : SituacaoRequisicao.recebida,
      recebidos: rec,
      divergencia: faltou ? divergencia : null,
      etapa: (rotulo: 'Entrada', quem: _quem, quando: agora, texto: faltou ? '$texto · ${divergencia!.motivo}${divergencia.observacao == null ? '' : ' · ${divergencia.observacao}'}' : texto),
    );
    if (faltou) {
      ref
          .read(notificacoesProvider.notifier)
          .avisar(tipo: TipoNotificacao.informacao, titulo: 'Divergência na ${r.codigo}', texto: '$texto. Motivo: ${divergencia!.motivo}.', paraModulo: 'almoxarifado', rota: '/estoque/requisicoes');
    }
    _trocar(atualizada);
    return atualizada;
  }

  void recusar(String codigo, {required String motivo}) {
    final r = _achar(codigo);
    if (r.situacao != SituacaoRequisicao.aberta && r.situacao != SituacaoRequisicao.aguardandoAprovacao) throw StateError('Só dá para recusar uma requisição aberta.');
    if (motivo.trim().length < 3) throw ArgumentError('Diga o motivo da recusa.');
    _trocar(r.copyWith(situacao: SituacaoRequisicao.recusada, etapa: (rotulo: 'Recusada', quem: _quem, quando: DateTime.now(), texto: motivo.trim())));
    _banco.recusar(codigo, motivo.trim());
  }
}
