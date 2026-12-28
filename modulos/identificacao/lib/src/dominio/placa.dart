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
    this.categoria,
    this.familia,
    this.item,
    this.nomeDoFiltro,
    this.ativa = true,
    this.leituras = 0,
    this.ultimaLeitura,
    this.ultimoLeitor,
  });

  /// EST-0001 ou código numérico simples (1, 2, 3...). É o que vai no link: /i/1.
  final String codigo;

  /// Id da [AcaoPlaca] (ex.: "estoque.saida").
  final String acao;

  /// Código do local (estoque) onde a placa fica.
  final String local;

  /// Prateleira (A-1), quando a placa é de uma posição.
  final String? endereco;

  /// Nome que aparece na placa (opcional).
  final String? nome;

  /// Filtros opcionais da placa (categoria, família, item).
  final String? categoria;
  final String? familia;
  final String? item;
  final String? nomeDoFiltro;
  final bool ativa;
  final DateTime criadaEm;
  final int leituras;
  final DateTime? ultimaLeitura;
  final String? ultimoLeitor;

  Placa copyWith({
    String? acao,
    String? local,
    String? endereco,
    bool limparEndereco = false,
    String? nome,
    bool limparNome = false,
    String? categoria,
    bool limparCategoria = false,
    String? familia,
    bool limparFamilia = false,
    String? item,
    bool limparItem = false,
    String? nomeDoFiltro,
    bool limparNomeDoFiltro = false,
    bool? ativa,
    int? leituras,
    DateTime? ultimaLeitura,
    String? ultimoLeitor,
  }) => Placa(
    codigo: codigo,
    acao: acao ?? this.acao,
    local: local ?? this.local,
    endereco: limparEndereco ? null : (endereco ?? this.endereco),
    nome: limparNome ? null : (nome ?? this.nome),
    categoria: limparCategoria ? null : (categoria ?? this.categoria),
    familia: limparFamilia ? null : (familia ?? this.familia),
    item: limparItem ? null : (item ?? this.item),
    nomeDoFiltro: limparNomeDoFiltro ? null : (nomeDoFiltro ?? this.nomeDoFiltro),
    ativa: ativa ?? this.ativa,
    criadaEm: criadaEm,
    leituras: leituras ?? this.leituras,
    ultimaLeitura: ultimaLeitura ?? this.ultimaLeitura,
    ultimoLeitor: ultimoLeitor ?? this.ultimoLeitor,
  );
}

abstract final class RegrasPlaca {
  /// Próximo código numérico simples e sequencial: 1, 2, 3, 4... (sem zeros à esquerda nem letras).
  static String proximoCodigo(String prefixo, Iterable<Placa> placas) {
    var maior = 0;
    for (final p in placas) {
      if (RegExp(r'^\d+$').hasMatch(p.codigo)) {
        final n = int.tryParse(p.codigo) ?? 0;
        if (n > maior) maior = n;
      } else {
        final m = RegExp(r'-(\d+)$').firstMatch(p.codigo);
        if (m != null) {
          final n = int.tryParse(m.group(1)!) ?? 0;
          if (n > maior) maior = n;
        }
      }
    }
    return '${maior + 1}';
  }

  /// Link gravado na tag e no QR. Nunca muda depois de gravado.
  static String link(String base, String codigo) => '${base.endsWith('/') ? base.substring(0, base.length - 1) : base}/i/$codigo';

  /// Tira o código de um link lido (https://.../i/1 ou /i/EST-0001).
  static String? codigoDoLink(String texto) {
    final m = RegExp(r'/i/([A-Za-z0-9_-]+)/?(?:[?#].*)?$').firstMatch(texto.trim());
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
