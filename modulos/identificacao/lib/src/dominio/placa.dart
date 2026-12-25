import 'package:flutter/foundation.dart';
import 'package:nucleo/nucleo.dart';

/// Placa física (NFC + QR). Guarda só o código; o resto fica no cadastro, então
/// dá para mudar o local ou a ação sem regravar a tag.
@immutable
class Placa {
  const Placa({
    required this.codigo,
    required this.acao,
    required this.local,
    required this.criadaEm,
    this.endereco,
    this.nome,
    this.ativa = true,
    this.leituras = 0,
    this.ultimaLeitura,
    this.ultimoLeitor,
  });

  /// EST-0001. É o que vai no link: /i/EST-0001.
  final String codigo;

  /// Id da [AcaoPlaca] (ex.: "estoque.saida").
  final String acao;

  /// Código do local (estoque) onde a placa fica.
  final String local;

  /// Prateleira (A-1), quando a placa é de uma posição.
  final String? endereco;

  /// Nome que aparece na placa (opcional).
  final String? nome;
  final bool ativa;
  final DateTime criadaEm;
  final int leituras;
  final DateTime? ultimaLeitura;
  final String? ultimoLeitor;

  Placa copyWith({String? acao, String? local, String? endereco, bool limparEndereco = false, String? nome, bool limparNome = false, bool? ativa, int? leituras, DateTime? ultimaLeitura, String? ultimoLeitor}) => Placa(
    codigo: codigo,
    acao: acao ?? this.acao,
    local: local ?? this.local,
    endereco: limparEndereco ? null : (endereco ?? this.endereco),
    nome: limparNome ? null : (nome ?? this.nome),
    ativa: ativa ?? this.ativa,
    criadaEm: criadaEm,
    leituras: leituras ?? this.leituras,
    ultimaLeitura: ultimaLeitura ?? this.ultimaLeitura,
    ultimoLeitor: ultimoLeitor ?? this.ultimoLeitor,
  );
}

abstract final class RegrasPlaca {
  /// Próximo código com o prefixo da ação: EST-0001, EST-0002...
  static String proximoCodigo(String prefixo, Iterable<Placa> placas) {
    var maior = 0;
    for (final p in placas) {
      if (!p.codigo.startsWith('$prefixo-')) continue;
      final n = int.tryParse(p.codigo.substring(prefixo.length + 1)) ?? 0;
      if (n > maior) maior = n;
    }
    return '$prefixo-${(maior + 1).toString().padLeft(4, '0')}';
  }

  /// Link gravado na tag e no QR. Nunca muda depois de gravado.
  static String link(String base, String codigo) => '${base.endsWith('/') ? base.substring(0, base.length - 1) : base}/i/$codigo';

  /// Tira o código de um link lido (https://.../i/EST-0001 → EST-0001).
  static String? codigoDoLink(String texto) {
    final m = RegExp(r'/i/([A-Za-z0-9-]+)/?(?:[?#].*)?$').firstMatch(texto.trim());
    return m?.group(1)?.toUpperCase();
  }

  static AcaoPlaca? acao(String id, List<AcaoPlaca> acoes) {
    for (final a in acoes) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Placas sem leitura há mais de [dias] (podem ter caído ou estar no lugar errado).
  static List<Placa> semUso(Iterable<Placa> placas, DateTime hoje, {int dias = 30}) => [
    for (final p in placas)
      if (p.ativa && (p.ultimaLeitura == null ? hoje.difference(p.criadaEm).inDays > dias : hoje.difference(p.ultimaLeitura!).inDays > dias)) p,
  ];
}
