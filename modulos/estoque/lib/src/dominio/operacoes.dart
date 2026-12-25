import 'package:cadastros/cadastros.dart';

import 'motor.dart';
import 'movimento.dart';

/// Monta os movimentos de cada operação já conferindo as regras: saldo nunca
/// negativo, saída pelo lote que vence primeiro, lote vencido não sai,
/// ajuste e descarte sempre com justificativa.
class OperacoesEstoque {
  OperacoesEstoque(this.motor, {required this.quem, required this.agora, required this.novoId});

  final MotorEstoque motor;
  final String quem;
  final DateTime agora;
  final String Function() novoId;

  ItemCadastro _item(String codigo) {
    final i = motor.cadastros.item(codigo);
    if (i == null) throw ArgumentError('Item $codigo não está cadastrado');
    return i;
  }

  void _validarQuantidade(ItemCadastro cad, double quantidade, {bool permitirNegativo = false}) {
    if (!quantidade.isFinite) throw ArgumentError('A quantidade informada é inválida');
    if (!permitirNegativo && quantidade <= 0) throw ArgumentError('A quantidade precisa ser maior que zero');
    if (permitirNegativo && quantidade == 0) throw ArgumentError('A diferença do ajuste não pode ser zero');
    final uni = motor.cadastros.unidade(cad.unidade);
    final exigeInteiro = cad.controle == ControleItem.serie || (uni != null && !uni.fracionada);
    if (exigeInteiro && (quantidade - quantidade.roundToDouble()).abs() > 1e-9) {
      throw ArgumentError('${cad.descricao} é contado em ${cad.unidade} (somente números inteiros)');
    }
  }

  /// Entrada (compra, doação, devolução). Item com lote e validade exige os
  /// dois; item por série gera um registro por unidade.
  List<Movimento> entrada({
    required String item,
    required String local,
    required double quantidade,
    required double custoUnitario,
    String? lote,
    DateTime? validade,
    String? documento,
    String? motivo,
  }) {
    final cad = _item(item);
    _validarQuantidade(cad, quantidade);
    if (!custoUnitario.isFinite || custoUnitario < 0) throw ArgumentError('O custo unitário não pode ser negativo');
    if (cad.controle == ControleItem.loteValidade && (lote == null || lote.trim().isEmpty || validade == null)) {
      throw ArgumentError('${cad.descricao} precisa de lote e validade');
    }
    if (cad.controle == ControleItem.serie) {
      final base = lote ?? '${cad.codigo}-${agora.millisecondsSinceEpoch % 100000}';
      return [
        for (var n = 1; n <= quantidade.round(); n++)
          Movimento(
            id: novoId(),
            tipo: TipoMovimento.entrada,
            item: item,
            quantidade: 1,
            quando: agora,
            quem: quem,
            destino: local,
            lote: '$base-${n.toString().padLeft(2, '0')}',
            custoUnitario: custoUnitario,
            documento: documento,
            motivo: motivo ?? 'Compra',
          ),
      ];
    }
    return [
      Movimento(
        id: novoId(),
        tipo: TipoMovimento.entrada,
        item: item,
        quantidade: quantidade,
        quando: agora,
        quem: quem,
        destino: local,
        lote: lote,
        validade: validade,
        custoUnitario: custoUnitario,
        documento: documento,
        motivo: motivo ?? 'Compra',
      ),
    ];
  }

  /// Saída para um setor ou para um serviço. Escolhe os lotes sozinho.
  List<Movimento> saida({
    required String item,
    required String local,
    required double quantidade,
    String? setor,
    String? documento,
    String? motivo,
    String? empresa,
    TipoMovimento tipo = TipoMovimento.saida,
  }) {
    final cad = _item(item);
    _validarQuantidade(cad, quantidade);
    final retiradas = motor.escolherLotes(item, local, quantidade, hoje: agora);
    return [
      for (final r in retiradas)
        Movimento(
          id: novoId(),
          tipo: tipo,
          item: item,
          quantidade: r.quantidade,
          quando: agora,
          quem: quem,
          origem: local,
          lote: r.lote,
          validade: r.validade,
          setor: setor,
          documento: documento,
          motivo: motivo,
          empresa: empresa,
        ),
    ];
  }

  /// Transferência entre locais (ex.: almoxarifado para a sala de preparo).
  List<Movimento> transferencia({required String item, required String origem, required String destino, required double quantidade, String? motivo}) {
    final cad = _item(item);
    _validarQuantidade(cad, quantidade);
    if (origem == destino) throw ArgumentError('Origem e destino são o mesmo local');
    final retiradas = motor.escolherLotes(item, origem, quantidade, hoje: agora);
    return [
      for (final r in retiradas)
        Movimento(
          id: novoId(),
          tipo: TipoMovimento.transferencia,
          item: item,
          quantidade: r.quantidade,
          quando: agora,
          quem: quem,
          origem: origem,
          destino: destino,
          lote: r.lote,
          validade: r.validade,
          motivo: motivo,
        ),
    ];
  }

  /// Ajuste depois da contagem: a diferença entre o contado e o sistema.
  ///
  /// Com [lote], a conta é a daquele lote — é assim que a contagem acerta o
  /// estoque sem deixar um lote dizendo uma coisa e o total outra.
  Movimento ajuste({required String item, required String local, required double diferenca, required String justificativa, String? lote}) {
    final cad = _item(item);
    _validarQuantidade(cad, diferenca, permitirNegativo: true);
    if (justificativa.trim().length < 5) throw ArgumentError('Explique o motivo do ajuste');
    final saldo = lote == null ? motor.saldoItem(item, local: local) : motor.saldoLote(item, local, lote);
    if (diferenca < 0 && saldo + diferenca < -1e-9) throw SaldoInsuficiente(item, -diferenca, saldo);
    return Movimento(id: novoId(), tipo: TipoMovimento.ajuste, item: item, quantidade: diferenca, quando: agora, quem: quem, destino: local, lote: lote, motivo: justificativa.trim());
  }

  /// A diferença da contagem repartida pelos lotes do item naquele local.
  ///
  /// Falta: tira dos lotes na mesma ordem em que sairiam (vence antes, sai
  /// antes), nunca deixando um lote negativo. Sobra: entra no primeiro lote
  /// válido (não vencido). Item sem lote continua com um ajuste só, sem lote.
  List<Movimento> ajusteDaContagem({required String item, required String local, required double diferenca, required String justificativa}) {
    if (!diferenca.isFinite) throw ArgumentError('A diferença do ajuste é inválida');
    if (diferenca.abs() < 1e-9) return const [];
    final lotes = motor.lotesNaOrdemDeSaida(item, local);
    if (lotes.isEmpty || lotes.every((l) => l.lote == null)) {
      return [ajuste(item: item, local: local, diferenca: diferenca, justificativa: justificativa)];
    }
    if (diferenca > 0) {
      final validos = motor.lotesNaOrdemDeSaida(item, local, hoje: agora);
      final alvo = validos.isNotEmpty ? validos.first : lotes.first;
      return [ajuste(item: item, local: local, diferenca: diferenca, justificativa: justificativa, lote: alvo.lote)];
    }

    final movimentos = <Movimento>[];
    var falta = -diferenca;
    for (final l in lotes) {
      if (falta <= 1e-9) break;
      final tira = falta < l.quantidade ? falta : l.quantidade;
      if (tira <= 1e-9) continue;
      movimentos.add(ajuste(item: item, local: local, diferenca: -tira, justificativa: justificativa, lote: l.lote));
      falta -= tira;
    }
    // contou menos do que existe em lote nenhum: o resto vira um ajuste solto
    if (falta > 1e-9) movimentos.add(ajuste(item: item, local: local, diferenca: -falta, justificativa: justificativa));
    return movimentos;
  }

  /// Descarte de um lote (vencido, avariado).
  Movimento descarte({required String item, required String local, required String lote, required String motivo}) {
    if (motivo.trim().length < 5) throw ArgumentError('Informe o motivo do descarte (pelo menos 5 caracteres)');
    Saldo? s;
    for (final x in motor.saldos) {
      if (x.item == item && x.local == local && x.lote == lote) s = x;
    }
    if (s == null) throw ArgumentError('Lote $lote não tem saldo em $local');
    return Movimento(id: novoId(), tipo: TipoMovimento.descarte, item: item, quantidade: s.quantidade, quando: agora, quem: quem, origem: local, lote: lote, validade: s.validade, motivo: motivo.trim());
  }
}
