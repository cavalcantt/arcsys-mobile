import 'dart:math';

import 'package:cadastros/cadastros.dart';

import '../dominio/motor.dart';
import '../dominio/movimento.dart';
import '../dominio/operacoes.dart';
import '../dominio/servicos.dart';
import 'kits_demo.dart';

/// Resultado da simulação: 60 dias de uso de uma funerária de porte médio.
typedef DemoEstoque = ({List<Movimento> movimentos, List<Atendimento> atendimentos});

const _familias = [
  'Oliveira',
  'Santos',
  'Ferreira',
  'Pereira',
  'Almeida',
  'Costa',
  'Rodrigues',
  'Gomes',
  'Martins',
  'Araújo',
  'Barbosa',
  'Ribeiro',
  'Carvalho',
  'Rocha',
  'Dias',
  'Moreira',
  'Nunes',
  'Mendes',
  'Freitas',
  'Cardoso',
  'Teixeira',
  'Correia',
  'Vieira',
  'Pinto',
  'Moura',
  'Batista',
  'Campos',
  'Lopes',
  'Machado',
  'Monteiro',
];
const _equipe = ['Carlos Henrique', 'Juliana Prado', 'Marta Ribeiro', 'Rogério Lima', 'Antônio Faria'];

/// Simulação com semente fixa: a demonstração é sempre igual para o mesmo "hoje".
DemoEstoque gerarDemoEstoque({required DateTime hoje, required Cadastros cadastros}) {
  if (cadastros.itens.isEmpty || cadastros.locais.isEmpty) {
    return (movimentos: const [], atendimentos: const []);
  }
  final rnd = Random(42);
  final motor = MotorEstoque(const [], cadastros);
  final atendimentos = <Atendimento>[];
  var seq = 0;
  String novoId() => 'M${(++seq).toString().padLeft(5, '0')}';
  final dia0 = DateTime(hoje.year, hoje.month, hoje.day);

  OperacoesEstoque op(DateTime quando, String quem) => OperacoesEstoque(motor, quem: quem, agora: quando, novoId: novoId);

  String loteDe(DateTime d, String item) => 'L${(d.year % 100).toString().padLeft(2, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}${item.padLeft(3, '0')}';

  int nf = 18200;
  void comprar(DateTime quando, ItemCadastro i, double qtd, {int? validadeDias}) {
    final custo = i.custoReferencia * (0.95 + rnd.nextDouble() * .1);
    final validade = switch (i.categoria.prefixo) {
      'ORN' => 6,
      'VEL' => 150,
      _ => 320,
    };
    motor.registrarTodos(
      op(quando, 'Patrícia Gomes').entrada(
        item: i.codigo,
        local: 'ALM',
        quantidade: qtd,
        custoUnitario: double.parse(custo.toStringAsFixed(2)),
        lote: switch (i.controle) {
          ControleItem.serie => '${i.codigo}-$nf',
          ControleItem.loteValidade => loteDe(quando, i.codigo),
          ControleItem.quantidade => null,
        },
        validade: i.controle == ControleItem.loteValidade ? quando.add(Duration(days: validadeDias ?? validade)) : null,
        documento: 'NF ${nf++}',
        motivo: 'Compra',
      ),
    );
  }

  // Saldo inicial, 60 dias atrás.
  final inicio = dia0.subtract(const Duration(days: 60)).add(const Duration(hours: 8));
  for (final i in cadastros.itens) {
    // bem durável (patrimônio) não fica no estoque
    if (i.categoria.patrimonial || i.maximo <= 0) continue;
    final qtd = i.controle == ControleItem.serie ? i.maximo : (i.maximo * .85).roundToDouble();
    // O fluido arterial do saldo inicial vence logo: aparece o alerta de validade.
    comprar(inicio, i, qtd, validadeDias: i.codigo == '7' ? 78 : (i.codigo == '11' ? 70 : null));
  }

  // Compras pendentes: item → dia em que chega.
  final chegada = <String, int>{};
  // Itens cuja última compra ainda não chegou (o pedido está em Compras).
  const atrasados = {'1', '8', '21'};
  final pesos = {'KIT-BAS': 45, 'KIT-SEM': 25, 'KIT-LUX': 10, 'KIT-CRE': 15, 'KIT-INF': 5};
  String sortearKit() {
    var r = rnd.nextInt(100);
    for (final e in pesos.entries) {
      if (r < e.value) return e.key;
      r -= e.value;
    }
    return 'KIT-BAS';
  }

  for (var d = -59; d <= 0; d++) {
    final dia = dia0.add(Duration(days: d));

    // 1. Chegam as compras do dia.
    for (final e in [...chegada.entries]) {
      if (e.value != d) continue;
      final i = cadastros.item(e.key)!;
      final falta = i.maximo - motor.saldoItem(i.codigo);
      final quando = d == 0 && hoje.hour < 9 ? hoje.subtract(const Duration(minutes: 30)) : dia.add(const Duration(hours: 9));
      if (falta > 0) comprar(quando, i, falta.ceilToDouble());
      chegada.remove(e.key);
    }

    // 2. Atendimentos do dia.
    final n = [1, 2, 2, 3, 3, 3, 4][rnd.nextInt(7)];
    for (var k = 0; k < n; k++) {
      final quando = dia.add(Duration(hours: 6 + rnd.nextInt(15), minutes: rnd.nextInt(60)));
      final sorteado = sortearKit();
      final kit = kitsDemo.firstWhere((x) => x.codigo == sorteado);
      final codigo = 'AT-${(2400 + atendimentos.length).toString()}';
      final sala = kit.codigo == 'KIT-CRE' ? 'CRE' : (rnd.nextBool() ? 'VE1' : 'VE2');
      final idade = hoje.difference(quando).inHours;
      // Os mais recentes ainda estão em andamento (os últimos ficam sem baixa).
      final etapa = idade < 9
          ? EtapaAtendimento.aberto
          : idade < 18
          ? EtapaAtendimento.kitSeparado
          : idade < 30
          ? EtapaAtendimento.cerimonia
          : EtapaAtendimento.concluido;
      if (quando.isAfter(hoje)) continue;
      var at = Atendimento(
        codigo: codigo,
        familia: 'Família ${_familias[rnd.nextInt(_familias.length)]}',
        kit: kit.codigo,
        abertura: quando,
        sala: sala,
        etapa: etapa,
        responsavel: _equipe[rnd.nextInt(_equipe.length)],
      );
      if (etapa != EtapaAtendimento.aberto) {
        final o = op(quando.add(const Duration(minutes: 40)), at.responsavel!);
        // Faltou algo? Compra de urgência no mesmo dia (acontece na vida real).
        for (final f in kit.faltas(motor, local: 'ALM', hoje: quando)) {
          final i = cadastros.item(f.item)!;
          comprar(quando, i, (i.minimo > f.quantidade ? i.minimo : f.quantidade).ceilToDouble());
        }
        final ms = baixarKit(op: o, kit: kit, atendimento: at, local: 'ALM');
        motor.registrarTodos(ms);
        at = at.copyWith(custoBaixado: ms.fold<double>(0, (s, m) => s + m.quantidade * motor.custoMedio(m.item)));
      }
      atendimentos.add(at);
    }

    // Lotes vencidos há mais de 2 dias vão para descarte (os recentes ficam no alerta).
    for (final s in [...motor.saldos]) {
      final dv = s.diasParaVencer(dia);
      if (dv != null && dv < -2 && s.lote != null) {
        motor.registrar(op(dia.add(const Duration(hours: 7)), 'Juliana Prado').descarte(item: s.item, local: s.local, lote: s.lote!, motivo: 'Vencido'));
      }
    }

    // 3. Uso diário da sala de preparo e transferências semanais.
    final manha = dia.add(const Duration(hours: 7, minutes: 30));
    if ((d % 7 == 0 || d == -59) && manha.isBefore(hoje)) {
      for (final (item, q) in [('28', 3.0), ('29', 30.0), ('30', 18.0), ('9', 1.0), ('32', 2.0)]) {
        try {
          motor.registrarTodos(op(manha, 'Juliana Prado').transferencia(item: item, origem: 'ALM', destino: 'PRE', quantidade: q, motivo: 'Reposição semanal'));
        } on SaldoInsuficiente {
          // sem saldo no central: a reposição fica para a próxima semana
        }
      }
    }
    for (final (item, q, local, setor) in [
      ('29', 3.0, 'PRE', 'PRP'),
      ('30', 2.0, 'PRE', 'PRP'),
      if (d % 3 == 0) ('28', 1.0, 'PRE', 'PRP'),
      if (d % 5 == 0) ('33', 1.0, 'ALM', 'CER'),
      if (d % 4 == 0) ('34', 1.0, 'ALM', 'CER'),
      if (d % 6 == 0) ('35', 2.0, 'ALM', 'FRT'),
      if (d % 9 == 0) ('37', 1.0, 'ALM', 'ADM'),
      if (d % 4 == 1) ('31', 1.0, 'ALM', 'PRP'),
    ]) {
      final quando = dia.add(Duration(hours: 10, minutes: rnd.nextInt(300)));
      if (quando.isAfter(hoje)) continue;
      try {
        motor.registrarTodos(op(quando, 'Juliana Prado').saida(item: item, local: local, quantidade: q, setor: setor, motivo: 'Uso do setor'));
      } on SaldoInsuficiente {
        // sem saldo no local
      }
    }

    // 4. Fim do dia: o que ficou abaixo do mínimo vira pedido de compra.
    for (final i in cadastros.itens) {
      if (chegada.containsKey(i.codigo)) continue;
      if (motor.saldoItem(i.codigo) >= i.minimo) continue;
      if (atrasados.contains(i.codigo) && d > -8) continue; // o pedido destes ainda está em Compras
      final f = i.fornecedores.isEmpty ? null : cadastros.fornecedor(i.fornecedores.first);
      chegada[i.codigo] = d + (f?.prazoEntregaDias ?? 3);
    }
  }

  return (movimentos: motor.movimentos, atendimentos: atendimentos);
}
