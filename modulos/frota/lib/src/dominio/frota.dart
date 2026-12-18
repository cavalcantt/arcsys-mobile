import 'package:flutter/material.dart';

/// Regras da frota, sem tela. As mesmas do portal web (`src/modulos/frota/dominio.ts`).

enum TipoVeiculo {
  hatch('Hatch', 'Gol, Onix, HB20'),
  seda('Sedã', 'Corolla, Virtus'),
  suv('SUV', 'Compass, T-Cross'),
  picape('Picape', 'Strada, Saveiro, Hilux'),
  furgao('Furgão', 'Fiorino, Kangoo'),
  van('Van', 'Sprinter, Master'),
  bau('Baú', 'Caminhão com baú fechado'),
  funerario('Carro funerário', 'Sprinter ou SW adaptado');

  const TipoVeiculo(this.rotulo, this.exemplos);
  final String rotulo;
  final String exemplos;
}

enum SituacaoVeiculo {
  disponivel('Disponível', Icons.check_circle_outline),
  emViagem('Em viagem', Icons.route_outlined),
  emManutencao('Em manutenção', Icons.build_outlined);

  const SituacaoVeiculo(this.rotulo, this.icone);
  final String rotulo;
  final IconData icone;
}

@immutable
class Veiculo {
  const Veiculo({
    required this.placa,
    required this.numeroDaFrota,
    required this.modelo,
    required this.tipo,
    required this.filial,
    required this.situacao,
    required this.kmAtual,
    required this.consumoDeReferencia,
    required this.proximaRevisaoKm,
    required this.licenciamentoVence,
    this.motoristaAtual,
  });

  final String placa;
  final String numeroDaFrota;
  final String modelo;
  final TipoVeiculo tipo;
  final String filial;
  final SituacaoVeiculo situacao;
  final int kmAtual;

  /// Consumo esperado (km/l), para avisar quando o real fica muito abaixo.
  final double consumoDeReferencia;
  final int proximaRevisaoKm;
  final DateTime licenciamentoVence;
  final String? motoristaAtual;

  String get nome => '$modelo $numeroDaFrota';
  int get kmParaRevisao => proximaRevisaoKm - kmAtual;

  Veiculo copiar({SituacaoVeiculo? situacao, int? kmAtual, String? motoristaAtual, bool limparMotorista = false}) => Veiculo(
    placa: placa,
    numeroDaFrota: numeroDaFrota,
    modelo: modelo,
    tipo: tipo,
    filial: filial,
    situacao: situacao ?? this.situacao,
    kmAtual: kmAtual ?? this.kmAtual,
    consumoDeReferencia: consumoDeReferencia,
    proximaRevisaoKm: proximaRevisaoKm,
    licenciamentoVence: licenciamentoVence,
    motoristaAtual: limparMotorista ? null : (motoristaAtual ?? this.motoristaAtual),
  );
}

@immutable
class Abastecimento {
  const Abastecimento({required this.placa, required this.quando, required this.litros, required this.valorTotal, required this.km, required this.posto, required this.motorista, this.tanqueCheio = true});
  final String placa;
  final DateTime quando;
  final double litros;
  final double valorTotal;
  final int km;
  final String posto;
  final String motorista;
  final bool tanqueCheio;
}

typedef ItemDoChecklist = ({String texto, bool conforme});

enum TipoChecklist { saida, retorno }

@immutable
class ChecklistVeiculo {
  const ChecklistVeiculo({required this.placa, required this.tipo, required this.quando, required this.motorista, required this.km, required this.itens, this.observacao});
  final String placa;
  final TipoChecklist tipo;
  final DateTime quando;
  final String motorista;
  final int km;
  final List<ItemDoChecklist> itens;
  final String? observacao;

  List<ItemDoChecklist> get problemas => [
    for (final i in itens)
      if (!i.conforme) i,
  ];
}

/// O que o motorista confere antes de sair e ao voltar.
const itensDoChecklist = ['Pneus calibrados e sem corte', 'Faróis, setas e luz de freio', 'Óleo e água no nível', 'Freio e freio de mão', 'Limpeza interna', 'Documento do veículo no carro', 'Sem avaria nova na lataria'];

typedef AlertaFrota = ({String titulo, String texto, bool grave, String placa});

abstract final class RegrasFrota {
  /// Faltando menos que isto, a revisão por km entra nos alertas.
  static const kmDeAntecedencia = 1500;

  /// km/l entre abastecimentos de tanque cheio (nulo sem dados suficientes).
  static double? consumoMedio(List<Abastecimento> doVeiculo) {
    final cheios = doVeiculo.where((a) => a.tanqueCheio).toList()..sort((a, b) => a.km.compareTo(b.km));
    if (cheios.length < 2) return null;
    final km = cheios.last.km - cheios.first.km;
    final litros = cheios.skip(1).fold(0.0, (s, a) => s + a.litros);
    return litros <= 0 ? null : km / litros;
  }

  /// Quilometragem nova não pode voltar nem pular demais de uma vez.
  static String? erroNaQuilometragem(Veiculo v, int km) {
    if (km < v.kmAtual) return 'A quilometragem não pode ser menor que a atual (${v.kmAtual} km).';
    if (km - v.kmAtual > 3000) return 'Mais de 3.000 km desde o último registro: confira o número.';
    return null;
  }

  static List<AlertaFrota> alertas(List<Veiculo> veiculos, List<Abastecimento> abastecimentos, List<ChecklistVeiculo> checklists, DateTime hoje) => [
    for (final v in veiculos) ...[
      if (v.kmParaRevisao <= 0)
        (titulo: 'Revisão vencida', texto: '${v.nome}: passou ${-v.kmParaRevisao} km da revisão', grave: true, placa: v.placa)
      else if (v.kmParaRevisao <= kmDeAntecedencia)
        (titulo: 'Revisão chegando', texto: '${v.nome}: faltam ${v.kmParaRevisao} km', grave: false, placa: v.placa),
      if (v.licenciamentoVence.difference(hoje).inDays <= 30)
        (titulo: 'Licenciamento', texto: '${v.nome}: vence em ${v.licenciamentoVence.day}/${v.licenciamentoVence.month}', grave: v.licenciamentoVence.isBefore(hoje), placa: v.placa),
      if ((consumoMedio(abastecimentos.where((a) => a.placa == v.placa).toList()) ?? v.consumoDeReferencia) < v.consumoDeReferencia * .8)
        (titulo: 'Consumo alto', texto: '${v.nome}: rende menos de 80% do esperado', grave: false, placa: v.placa),
    ],
    for (final c in checklists.where((c) => c.problemas.isNotEmpty && hoje.difference(c.quando).inDays <= 7))
      (titulo: 'Problema no checklist', texto: '${c.placa}: ${c.problemas.map((p) => p.texto).join(', ')}', grave: true, placa: c.placa),
  ];
}
