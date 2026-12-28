import 'package:cadastros/cadastros.dart';
import 'package:flutter/foundation.dart';

/// O que a câmera encontrou, já transformado em campos do cadastro. A pessoa
/// só confere e salva.
@immutable
class ProdutoLido {
  const ProdutoLido({
    required this.descricao,
    required this.fonte,
    this.marca,
    this.conteudo,
    this.unidade,
    this.gtin,
    this.lote,
    this.validade,
    this.categoria,
    this.controlaValidade = false,
    this.confianca = 'media',
    this.observacao,
  });

  final String descricao;

  /// De onde veio: "Base de produtos (Open Food Facts)", "Leitura do rótulo".
  final String fonte;
  final String? marca;
  final String? conteudo;
  final String? unidade;
  final String? gtin;
  final String? lote;
  final DateTime? validade;

  /// Prefixo da categoria sugerida.
  final String? categoria;
  final bool controlaValidade;

  /// alta, media ou baixa.
  final String confianca;
  final String? observacao;

  /// Descrição completa para o cadastro: "Bolacha maisena Marilan 200g".
  String get descricaoCompleta {
    var d = descricao.trim();
    if (marca != null && marca!.trim().isNotEmpty && !RegrasCadastro.normalizar(d).contains(RegrasCadastro.normalizar(marca!))) d = '$d ${marca!.trim()}';
    if (conteudo != null && conteudo!.trim().isNotEmpty && !RegrasCadastro.normalizar(d).contains(RegrasCadastro.normalizar(conteudo!.replaceAll(' ', '')))) {
      d = '$d ${conteudo!.trim()}';
    }
    return RegrasCadastro.padronizarDescricao(d);
  }

  factory ProdutoLido.doJson(Map<String, dynamic> j, {required String fonte}) => ProdutoLido(
    descricao: (j['descricao'] as String?)?.trim() ?? '',
    fonte: fonte,
    marca: j['marca'] as String?,
    conteudo: j['conteudo'] as String?,
    unidade: j['unidade'] as String?,
    gtin: j['gtin'] as String?,
    lote: j['lote'] as String?,
    validade: j['validade'] is String ? DateTime.tryParse(j['validade'] as String) : null,
    categoria: j['categoria'] as String?,
    controlaValidade: j['controlaValidade'] == true,
    confianca: (j['confianca'] as String?) ?? 'media',
    observacao: j['observacao'] as String?,
  );
}

/// O que um código lido quer dizer.
sealed class ResultadoCodigo {
  const ResultadoCodigo(this.bruto);
  final String bruto;
}

/// Item já cadastrado (QR do sistema ou código de barras conhecido).
class ItemEncontrado extends ResultadoCodigo {
  const ItemEncontrado(super.bruto, this.item, {this.lote});
  final ItemCadastro item;

  /// Só na etiqueta de lote: o lote que está na caixa lida.
  final String? lote;
}

/// Etiqueta de prateleira (local e endereço).
class EnderecoEncontrado extends ResultadoCodigo {
  const EnderecoEncontrado(super.bruto, this.local, this.endereco);
  final String local;
  final String endereco;
}

/// Link de uma placa NFC/QR (…/i/EST-0001): abre a operação da placa.
class PlacaLida extends ResultadoCodigo {
  const PlacaLida(super.bruto, this.codigo);
  final String codigo;
}

/// Código de barras de produto (EAN/GTIN) que ainda não está no cadastro.
class ProdutoNovo extends ResultadoCodigo {
  const ProdutoNovo(super.bruto, this.gtin);
  final String gtin;
}

/// Categoria lida pela etiqueta QR (`CAT:<codigo>`).
class CategoriaEncontrada extends ResultadoCodigo {
  const CategoriaEncontrada(super.bruto, this.categoria);
  final CategoriaItem categoria;
}

/// Setor / centro de custo lido pela etiqueta QR (`SETOR:<codigo>`).
class SetorEncontrado extends ResultadoCodigo {
  const SetorEncontrado(super.bruto, this.setor);
  final Setor setor;
}

/// Crachá lido pelo link do balcão (`/estoque/balcao?pessoa=<cod>`).
class CrachaEncontrado extends ResultadoCodigo {
  const CrachaEncontrado(super.bruto, this.pessoa);
  final String pessoa;
}

/// Código que o sistema não reconhece.
class CodigoDesconhecido extends ResultadoCodigo {
  const CodigoDesconhecido(super.bruto);
}

abstract final class Leitura {
  /// Conteúdo do QR da etiqueta do item.
  static String qrItem(String codigo) => 'ITEM:$codigo';

  /// Conteúdo do QR da etiqueta da prateleira.
  static String qrEndereco(String local, String endereco) => 'END:$local:$endereco';

  /// Conteúdo do QR da etiqueta da categoria.
  static String qrCategoria(String codigo) => 'CAT:$codigo';

  /// Conteúdo do QR do centro de custo / setor.
  static String qrSetor(String codigo) => 'SETOR:$codigo';

  /// Conteúdo do QR da etiqueta do lote (impressa no portal web).
  static String qrLote(String item, String lote) => 'LOTE:$item:$lote';

  /// O item pelo número, com ou sem os zeros que o portal mostra (000125 = 125).
  static ItemCadastro? _acharItem(Cadastros cad, String codigo) =>
      cad.item(codigo) ?? cad.item(codigo.toUpperCase()) ?? (RegExp(r'^\d+$').hasMatch(codigo) ? cad.item(codigo.replaceFirst(RegExp(r'^0+(?=\d)'), '')) : null);

  /// Confere o dígito verificador de EAN-8, UPC-A, EAN-13 e GTIN-14.
  static bool gtinValido(String c) {
    if (!RegExp(r'^(\d{8}|\d{12}|\d{13}|\d{14})$').hasMatch(c)) return false;
    final d = c.split('').map(int.parse).toList();
    var soma = 0;
    for (var i = 0; i < d.length - 1; i++) {
      final peso = (d.length - 1 - i).isOdd ? 3 : 1;
      soma += d[i] * peso;
    }
    return (10 - soma % 10) % 10 == d.last;
  }

  static ResultadoCodigo interpretar(String bruto, Cadastros cad) {
    final c = bruto.trim();
    if (c.startsWith('http://') || c.startsWith('https://') || c.startsWith('/estoque/leitor?') || c.startsWith('/estoque/balcao?')) {
      final uri = Uri.tryParse(c);
      if (uri != null) {
        final caminho = uri.path.replaceFirst(RegExp(r'/$'), '');
        final q = uri.queryParameters['q']?.trim();
        if (caminho.endsWith('/estoque/leitor') && q != null && q.isNotEmpty && q != c) {
          return interpretar(q, cad);
        }
        final pessoa = uri.queryParameters['pessoa']?.trim();
        if (caminho.endsWith('/estoque/balcao') && pessoa != null && pessoa.isNotEmpty) {
          return CrachaEncontrado(c, pessoa);
        }
      }
    }
    final placa = RegExp(r'/i/([A-Za-z0-9_-]+)/?(?:[?#].*)?$').firstMatch(c);
    if (placa != null) return PlacaLida(c, placa.group(1)!.toUpperCase());
    final cat = RegExp(r'^CAT:([A-Za-z0-9_-]+)$', caseSensitive: false).firstMatch(c);
    if (cat != null) {
      final valor = cat.group(1)!.trim();
      final achada = cad.categorias.where((x) => x.codigo == valor || x.prefixo.toUpperCase() == valor.toUpperCase()).firstOrNull;
      return achada == null ? CodigoDesconhecido(c) : CategoriaEncontrada(c, achada);
    }
    final setor = RegExp(r'^SETOR:([A-Za-z0-9_-]+)$', caseSensitive: false).firstMatch(c);
    if (setor != null) {
      final valor = setor.group(1)!.trim().toLowerCase();
      final achado = cad.setores.where((s) => s.codigo.toLowerCase() == valor).firstOrNull;
      return achado == null ? CodigoDesconhecido(c) : SetorEncontrado(c, achado);
    }
    final item = RegExp(r'^ITEM:([A-Za-z0-9_-]+)$', caseSensitive: false).firstMatch(c);
    if (item != null) {
      final i = _acharItem(cad, item.group(1)!);
      return i == null ? CodigoDesconhecido(c) : ItemEncontrado(c, i);
    }
    final lote = RegExp(r'^LOTE:([A-Za-z0-9_-]+):(.+)$', caseSensitive: false).firstMatch(c);
    if (lote != null) {
      final i = _acharItem(cad, lote.group(1)!);
      return i == null ? CodigoDesconhecido(c) : ItemEncontrado(c, i, lote: lote.group(2)!.trim());
    }
    final end = RegExp(r'^END:([A-Z0-9]+):([A-Z]-\d+)$', caseSensitive: false).firstMatch(c);
    if (end != null) return EnderecoEncontrado(c, end.group(1)!.toUpperCase(), end.group(2)!.toUpperCase());
    for (final i in cad.itens) {
      if (i.codigoBarras != null && i.codigoBarras == c) return ItemEncontrado(c, i);
    }
    // digitado à mão: o código da placa sozinho (EST-0002) ou o número do item (29)
    final soPlaca = RegExp(r'^([A-Za-z]{2,5}-\d{2,})$').firstMatch(c);
    if (soPlaca != null) return PlacaLida(c, soPlaca.group(1)!.toUpperCase());
    if (RegExp(r'^\d{1,6}$').hasMatch(c)) {
      final i = _acharItem(cad, c);
      if (i != null) return ItemEncontrado(c, i);
    }
    if (gtinValido(c)) return ProdutoNovo(c, c);
    return CodigoDesconhecido(c);
  }

  /// Palavras que indicam cada tipo de produto (para sugerir a categoria quando
  /// a base não traz uma que exista aqui). Compara com o nome e a descrição
  /// das categorias cadastradas.
  static const _pistas = {
    'aliment': [
      'bolacha',
      'biscoito',
      'biscuit',
      'cookie',
      'coffee',
      'sugar',
      'snack',
      'cafe',
      'acucar',
      'cha',
      'leite',
      'agua',
      'suco',
      'pao',
      'bolo',
      'refrigerante',
      'adocante',
      'farinha',
      'arroz',
      'feijao',
      'oleo de soja',
    ],
    'limpeza': ['detergente', 'desinfetante', 'sabao', 'alcool', 'agua sanitaria', 'limpador', 'papel toalha', 'saco de lixo'],
    'pneu': ['pneu', 'oleo de motor', 'lubrificante', 'fluido de freio', 'arrefecimento', 'filtro de oleo'],
    'flor': ['flor', 'rosa', 'coroa', 'arranjo', 'planta', 'vaso', 'muda'],
    'epi': ['luva', 'mascara', 'avental', 'oculos de protecao', 'touca'],
    'escritorio': ['papel sulfite', 'caneta', 'grampeador', 'pasta', 'envelope', 'toner'],
  };

  /// Sugere a categoria pelo texto do produto. Devolve o prefixo ou nulo.
  static String? sugerirCategoria(String texto, List<CategoriaItem> categorias) {
    final t = RegrasCadastro.normalizar(texto);
    for (final c in categorias) {
      final nomeCat = RegrasCadastro.normalizar('${c.nome} ${c.descricao ?? ''}');
      for (final e in _pistas.entries) {
        if (!nomeCat.contains(e.key)) continue;
        if (e.value.any(t.contains)) return c.prefixo;
      }
    }
    for (final c in categorias) {
      for (final palavra in RegrasCadastro.normalizar(c.nome).split(' ')) {
        if (palavra.length > 3 && t.contains(palavra)) return c.prefixo;
      }
    }
    return null;
  }

  /// Unidade pelo conteúdo do rótulo: embalagem em gramas ("200 g") conta
  /// como pacote; caixa como cx; o resto (garrafa de 1 L, galão) como unidade.
  static String sugerirUnidade(String? conteudo, List<UnidadeMedida> unidades) {
    final siglas = {for (final u in unidades) u.sigla};
    final c = RegrasCadastro.normalizar(conteudo ?? '');
    if (RegExp(r'\d\s*g\b').hasMatch(c) && siglas.contains('pct')) return 'pct';
    if ((c.contains('caixa') || RegExp(r'\bcx\b').hasMatch(c)) && siglas.contains('cx')) return 'cx';
    return 'un';
  }
}
