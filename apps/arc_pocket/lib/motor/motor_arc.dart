import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:nucleo_ui/nucleo_ui.dart' show Formato;

const String mensagemForaDoSistema =
    'Isso não tem relação com o sistema. Me pergunte sobre o estoque, saldos, saídas, '
    'transferências, consumo de funcionários, materiais em baixa, requisições, QR Code ou relatórios em PDF e Excel.';

String _norm(String s) {
  const com = 'áàâãäéèêëíìîïóòôõöúùûüçñýÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑÝ';
  const sem = 'aaaaaeeeeiiiiooooouuuucnyAAAAAEEEEIIIIOOOOOUUUUCNY';
  var out = s.trim().toLowerCase();
  for (var i = 0; i < com.length; i++) {
    out = out.replaceAll(com[i], sem[i]);
  }
  return out;
}

String _fmtHoraData(DateTime dt) {
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$d/$m $hh:$mm';
}

final _arcWakeRegExp = RegExp(
  r'(?:^|\s)(?:(?:e\s+o|e\s+a|e\s+ai|eae|ei|oi|ok|ola|fala|alo|hey)[\s,]+)?(?:arc(?:sys|s)?|h?ark(?:s)?|arq(?:ui(?:s)?|ue(?:s)?)?|arco(?:s)?|arx)(?:\s*[,.:!?-]*\s*|\s*$)(.*)$',
  caseSensitive: false,
);

/// Detecta a palavra de ativação "ARC" (ou variantes fonéticas do microfone PT-BR)
/// e separa eventual comando falado logo depois na mesma frase.
({bool detectou, String comando}) interpretarPalavraChaveArc(String texto) {
  final limpo = texto.trim();
  if (limpo.isEmpty) return (detectou: false, comando: '');
  final norm = _norm(limpo);
  final match = _arcWakeRegExp.firstMatch(norm);
  if (match == null) return (detectou: false, comando: '');
  final restoNorm = (match.group(1) ?? '').trim();
  if (restoNorm.isEmpty) return (detectou: true, comando: '');
  final start = match.start + (match.group(0)!.length - (match.group(1) ?? '').length);
  final comandoOriginal = start >= 0 && start < limpo.length ? limpo.substring(start).trim() : restoNorm;
  return (detectou: true, comando: comandoOriginal);
}

/// Saudação padrão quando o usuário chama "Oi, ARC".
String saudacaoArc(String? nomeUsuario) {
  final partes = (nomeUsuario ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return 'Oi! O que o senhor deseja?';
  return 'Oi, ${partes.first}! O que o senhor deseja?';
}

class ArcKpi {
  const ArcKpi({required this.label, required this.value, this.emphasis = 'normal'});
  final String label;
  final String value;
  final String emphasis; // normal | ok | warn | danger
}

class ArcLinha {
  const ArcLinha({required this.titulo, required this.detalhe});
  final String titulo;
  final String detalhe;
}

class ArcBarra {
  const ArcBarra({required this.label, required this.value, required this.displayValue, this.emphasis = 'normal'});
  final String label;
  final double value;
  final String displayValue;
  final String emphasis;
}

class ArcGrafico {
  const ArcGrafico({required this.titulo, this.barras = const []});
  final String titulo;
  final List<ArcBarra> barras;
}

class ArcQr {
  const ArcQr({required this.titulo, required this.subtitulo, required this.payload, this.codigo});
  final String titulo;
  final String subtitulo;
  final String payload;
  final String? codigo;
}

class ArcRelatorio {
  const ArcRelatorio({
    required this.titulo,
    required this.subtitulo,
    required this.colunas,
    required this.linhas,
    this.kpis = const [],
  });
  final String titulo;
  final String subtitulo;
  final List<String> colunas;
  final List<List<String>> linhas;
  final List<ArcKpi> kpis;
}

class ArcPreviaRequisicao {
  const ArcPreviaRequisicao({
    required this.id,
    required this.tipo,
    required this.itemCodigo,
    required this.itemDescricao,
    required this.unidade,
    required this.quantidade,
    required this.origemCodigo,
    required this.origemNome,
    this.destinoCodigo,
    this.destinoNome,
    required this.resumo,
  });

  final String id;
  final TipoRequisicao tipo;
  final String itemCodigo;
  final String itemDescricao;
  final String unidade;
  final double quantidade;
  final String origemCodigo;
  final String origemNome;
  final String? destinoCodigo;
  final String? destinoNome;
  final String resumo;
}

class ArcMensagem {
  const ArcMensagem({
    required this.minha,
    required this.texto,
    this.titulo,
    this.kpis = const [],
    this.linhas = const [],
    this.grafico,
    this.qr,
    this.relatorio,
    this.previa,
    this.acaoConcluida = false,
    this.avisoContingencia,
    this.provedorUsado,
  });

  final bool minha;
  final String texto;
  final String? titulo;
  final List<ArcKpi> kpis;
  final List<ArcLinha> linhas;
  final ArcGrafico? grafico;
  final ArcQr? qr;
  final ArcRelatorio? relatorio;
  final ArcPreviaRequisicao? previa;
  final bool acaoConcluida;
  final String? avisoContingencia;
  final String? provedorUsado;

  ArcMensagem marcarConcluida({String? novoTexto}) => ArcMensagem(
    minha: minha,
    texto: novoTexto ?? texto,
    titulo: titulo,
    kpis: kpis,
    linhas: linhas,
    grafico: grafico,
    qr: qr,
    relatorio: relatorio,
    previa: previa,
    acaoConcluida: true,
    avisoContingencia: avisoContingencia,
    provedorUsado: provedorUsado,
  );
}

class ArcResposta {
  const ArcResposta({
    required this.texto,
    this.titulo,
    this.kpis = const [],
    this.linhas = const [],
    this.grafico,
    this.qr,
    this.relatorio,
    this.previa,
    this.avisoContingencia,
    this.provedorUsado,
    this.audioBase64,
    this.audioMimeType,
  });

  final String texto;
  final String? titulo;
  final List<ArcKpi> kpis;
  final List<ArcLinha> linhas;
  final ArcGrafico? grafico;
  final ArcQr? qr;
  final ArcRelatorio? relatorio;
  final ArcPreviaRequisicao? previa;
  final String? avisoContingencia;
  final String? provedorUsado;
  final String? audioBase64;
  final String? audioMimeType;
}

List<ItemCadastro> _buscarItens(String consulta, Cadastros cad) {
  final q = _norm(consulta);
  if (q.isEmpty) return const [];
  final ativos = cad.itens.where((i) => i.ativo).toList();
  final exatos = ativos.where((i) => _norm(i.descricao) == q || _norm(i.codigo) == q).toList();
  if (exatos.isNotEmpty) return exatos;

  final substr = ativos.where((i) => _norm(i.descricao).contains(q)).toList();
  if (substr.isNotEmpty) return substr;

  final tokens = q.split(RegExp(r'\s+')).where((t) => t.length >= 2).toList();
  if (tokens.isEmpty) return const [];
  final scored = <(int, ItemCadastro)>[];
  for (final it in ativos) {
    final desc = _norm(it.descricao);
    var hits = 0;
    for (final t in tokens) {
      if (desc.contains(t) || (t.endsWith('s') && desc.contains(t.substring(0, t.length - 1)))) {
        hits++;
      }
    }
    if (hits > 0) scored.add((hits, it));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  if (scored.isEmpty) return const [];
  final top = scored.first.$1;
  return [for (final s in scored) if (s.$1 == top) s.$2];
}

LocalEstoque? _buscarLocal(String? consulta, Cadastros cad) {
  if (consulta == null || consulta.trim().isEmpty) return null;
  final q = _norm(consulta);
  for (final l in cad.locaisAtivos) {
    if (_norm(l.codigo) == q || _norm(l.nome) == q || _norm(l.nome).contains(q)) {
      return l;
    }
  }
  final tokens = q.split(RegExp(r'\s+')).where((t) => t.length >= 3).toList();
  for (final l in cad.locaisAtivos) {
    final n = _norm(l.nome);
    if (tokens.any(n.contains)) return l;
  }
  return null;
}

({double? qtd, String? material, String? destino}) _parsePedidoRequisicao(String text) {
  double? qty;
  final mNum = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(text);
  if (mNum != null) {
    qty = double.tryParse(mNum.group(1)!.replaceAll(',', '.'));
  } else {
    const palavras = {
      'vinte': 20.0,
      'quinze': 15.0,
      'dez': 10.0,
      'nove': 9.0,
      'oito': 8.0,
      'sete': 7.0,
      'seis': 6.0,
      'cinco': 5.0,
      'quatro': 4.0,
      'tres': 3.0,
      'duas': 2.0,
      'dois': 2.0,
      'uma': 1.0,
      'um': 1.0,
    };
    final nt = _norm(text);
    for (final e in palavras.entries) {
      if (RegExp('\\b${e.key}\\b').hasMatch(nt)) {
        qty = e.value;
        break;
      }
    }
  }

  final principal = text.split(RegExp(r'[.!?;]+\s*(?:quero|preciso|seriam|manda|envia)\b', caseSensitive: false)).first.trim();
  String? dest;
  var esquerda = principal;
  final mDest = RegExp(
    r'\b(?:para|na|no|ao|em)\s+(?:o\s+|a\s+)?(?:almoxarifado\s+(?:da\s+|do\s+)?|filial\s+(?:de\s+|da\s+)?|setor\s+(?:de\s+)?)*([A-Za-zÀ-ÿ0-9\s]+)$',
    caseSensitive: false,
  ).firstMatch(principal);
  if (mDest != null) {
    dest = mDest
        .group(1)!
        .replaceAll(RegExp(r'^(?:almoxarifado|filial|setor|da|do|de)\s+', caseSensitive: false), '')
        .trim();
    esquerda = principal.substring(0, mDest.start).trim();
  }

  var mat = esquerda.replaceAll(
    RegExp(
      r'^(?:solicite|peca|peça|pedir|(?:ger[ae]r?|faz(?:er)?|fa[çc]a|abrir|nova)\s+(?:uma\s+)?requisi[çc][ãa]o\s+de|transferir|quero|preciso de)\s*',
      caseSensitive: false,
    ),
    '',
  );
  mat = mat.replaceAll(RegExp(r'\b\d+(?:[.,]\d+)?\b'), '');
  mat = mat.replaceAll(
    RegExp(r'\b(?:caixas?|unidades?|frascos?|pacotes?|um|uma|dois|duas|tres|três|quatro|cinco|seis|sete|oito|nove|dez|vinte)\s+(?:de\s+)?', caseSensitive: false),
    '',
  );
  mat = mat.replaceAll(RegExp(r'[.?!-]+$'), '').trim();
  return (qtd: qty, material: mat.isEmpty ? null : mat, destino: dest?.isEmpty == true ? null : dest);
}

DateTime _inicioPeriodo(String q, DateTime hoje) {
  final base = DateTime(hoje.year, hoje.month, hoje.day);
  if (q.contains('mes')) return base.subtract(const Duration(days: 30));
  if (q.contains('semana')) return base.subtract(const Duration(days: 7));
  if (q.contains('ontem')) return base.subtract(const Duration(days: 1));
  return base;
}

String _rotuloPeriodo(String q) {
  if (q.contains('mes')) return 'nos últimos 30 dias';
  if (q.contains('semana')) return 'na última semana';
  if (q.contains('ontem')) return 'ontem';
  return 'hoje';
}

String? _materialNaFrase(String q, Cadastros cad) {
  if (q.contains('luva')) return 'luva';
  if (q.contains('urna')) return 'urna';
  if (q.contains('formol')) return 'formol';
  if (q.contains('alcool')) return 'alcool';
  if (q.contains('mascara')) return 'mascara';
  for (final it in cad.itens) {
    final palavras = _norm(it.descricao).split(RegExp(r'\s+')).where((p) => p.length >= 4);
    for (final p in palavras) {
      if (q.contains(p)) return it.descricao;
    }
  }
  return null;
}

/// Motor conversacional local do ARC ligado diretamente aos dados do estoque.
ArcResposta processarPerguntaArc({
  required String texto,
  required String? nomeUsuario,
  required Cadastros cadastros,
  required MotorEstoque motor,
  required List<AlertaEstoque> alertas,
  required List<RequisicaoEstoque> requisicoes,
  required DateTime hoje,
}) {
  final wake = interpretarPalavraChaveArc(texto);
  final entrada = wake.detectou && wake.comando.isNotEmpty ? wake.comando : texto.trim();
  final q = _norm(entrada);

  const saudacoes = {'oi', 'ola', 'bom dia', 'boa tarde', 'boa noite', 'e ai', 'eae', 'tudo bem'};
  if ((wake.detectou && wake.comando.isEmpty) || saudacoes.contains(q)) {
    return ArcResposta(
      titulo: 'ARC ativo',
      texto: saudacaoArc(nomeUsuario),
    );
  }

  // Ajuda
  if (['o que voce faz', 'como funciona', 'quais perguntas', 'me ajuda', 'ajuda'].any(q.contains) &&
      _materialNaFrase(q, cadastros) == null) {
    return const ArcResposta(
      titulo: 'Como posso ajudar',
      texto:
          'Posso consultar saldos, saídas e baixas de hoje, transferências entre filiais, consumo por funcionário, '
          'avisos de repetição, materiais em baixa, criar requisições e gerar QR Code, gráficos e relatórios em PDF ou Excel.',
      linhas: [
        ArcLinha(titulo: 'Estoque', detalhe: 'Saldos, saídas, em baixa'),
        ArcLinha(titulo: 'Pessoas', detalhe: 'Quem mais consome, repetição'),
        ArcLinha(titulo: 'Documentos', detalhe: 'Requisição, QR, PDF e Excel'),
      ],
    );
  }

  // 1. Gerar QR Code
  if (['qr code', 'qrcode', 'qr ', 'etiqueta'].any(q.contains) || q == 'qr') {
    final alvo = entrada
        .replaceAll(RegExp(r'^(?:gere|gerar|crie|criar|mostre|mostrar|fa[çc]a)\s+(?:o\s+|um\s+)?(?:qr\s*code|qrcode|qr|etiqueta)\s*(?:de|do|da|para)?\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'[.?!]+$'), '')
        .trim();
    final cands = _buscarItens(alvo, cadastros);
    if (cands.length == 1) {
      final it = cands.first;
      return ArcResposta(
        titulo: 'QR Code pronto',
        texto: 'Gerei o QR Code de ${it.descricao} (${it.codigo}). Escaneie pela câmera para abrir a ficha.',
        qr: ArcQr(
          titulo: it.descricao,
          subtitulo: 'Etiqueta de material (${it.unidade})',
          payload: 'https://portal-empresas.web.app/i/${it.codigo}',
          codigo: 'IT-${it.codigo}',
        ),
        linhas: [ArcLinha(titulo: 'Código', detalhe: it.codigo), ArcLinha(titulo: 'Saldo', detalhe: '${Formato.quantidade(motor.saldoItem(it.codigo))} ${it.unidade}')],
      );
    }
    final loc = _buscarLocal(alvo, cadastros);
    if (loc != null) {
      return ArcResposta(
        titulo: 'QR Code de local',
        texto: 'Gerei o QR Code do local ${loc.nome} (${loc.codigo}).',
        qr: ArcQr(
          titulo: loc.nome,
          subtitulo: 'Local de estoque (${loc.codigo})',
          payload: 'https://portal-empresas.web.app/i/${loc.codigo}',
          codigo: loc.codigo,
        ),
      );
    }
    if (cands.length > 1) {
      return ArcResposta(
        titulo: 'Qual material?',
        texto: 'Encontrei ${cands.length} materiais parecidos: ${cands.take(4).map((e) => e.descricao).join(', ')}. Qual deles você quer no QR Code?',
      );
    }
    return const ArcResposta(
      titulo: 'QR Code',
      texto: 'Informe o nome do material ou local para eu gerar o QR Code. Por exemplo: "Gerar QR Code de Luva".',
    );
  }

  // 2. Relatorios PDF / Excel
  final wantsExcel = q.contains('excel') || q.contains('xlsx') || q.contains('planilha');
  final wantsReport = wantsExcel || ['pdf', 'relatorio', 'exportar', 'baixar'].any(q.contains);
  if (wantsReport && !q.contains('requisic')) {
    if (q.contains('transferenc')) {
      final inicio = _inicioPeriodo(q.contains('hoje') ? 'hoje' : 'semana', hoje);
      final movs = [
        for (final m in motor.movimentos)
          if (m.tipo == TipoMovimento.transferencia && !m.quando.isBefore(inicio)) m,
      ];
      final reqsTr = [
        for (final r in requisicoes)
          if (r.tipo == TipoRequisicao.transferencia && !r.criadaEm.isBefore(inicio)) r,
      ];
      final linhasTab = <List<String>>[
        for (final m in movs)
          [
            _fmtHoraData(m.quando),
            cadastros.item(m.item)?.descricao ?? m.item,
            Formato.quantidade(m.quantidade),
            cadastros.local(m.origem ?? '')?.nome ?? (m.origem ?? '-'),
            cadastros.local(m.destino ?? '')?.nome ?? (m.destino ?? '-'),
            'Concluída',
          ],
        for (final r in reqsTr)
          for (final ri in r.itens)
            [
              _fmtHoraData(r.criadaEm),
              cadastros.item(ri.item)?.descricao ?? ri.item,
              Formato.quantidade(ri.quantidade),
              cadastros.local(r.origem)?.nome ?? r.origem,
              cadastros.local(r.destino ?? '')?.nome ?? (r.destino ?? '-'),
              r.situacao.rotulo,
            ],
      ];
      return ArcResposta(
        titulo: 'Relatório de Transferências',
        texto: 'Relatório de transferências pronto com ${linhasTab.length} registro(s). Use os botões abaixo para baixar PDF ou Excel.',
        kpis: [ArcKpi(label: 'Registros', value: '${linhasTab.length}', emphasis: 'ok')],
        relatorio: ArcRelatorio(
          titulo: 'Transferências entre Locais',
          subtitulo: 'Período: ${_rotuloPeriodo(q.contains('hoje') ? 'hoje' : 'semana')}',
          colunas: const ['Data', 'Material', 'Qtd', 'Origem', 'Destino', 'Situação'],
          linhas: linhasTab,
          kpis: [ArcKpi(label: 'Transferências', value: '${linhasTab.length}')],
        ),
      );
    }

    if (['baixa', 'critico', 'minimo', 'cotacao', 'falta'].any(q.contains)) {
      final faltando = [
        for (final a in alertas)
          if (a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo) a,
      ];
      final linhasTab = <List<String>>[
        for (final a in faltando)
          [
            cadastros.item(a.item)?.descricao ?? a.item,
            Formato.quantidade(motor.saldoItem(a.item)),
            Formato.quantidade(cadastros.item(a.item)?.minimo ?? 0),
            a.tipo == TipoAlerta.semSaldo ? 'Sem saldo' : 'Abaixo do mínimo',
          ],
      ];
      return ArcResposta(
        titulo: 'Relatório · Em baixa',
        texto: 'Relatório de materiais em baixa para cotação pronto com ${linhasTab.length} item(ns).',
        kpis: [ArcKpi(label: 'Em baixa', value: '${linhasTab.length}', emphasis: linhasTab.isEmpty ? 'ok' : 'warn')],
        relatorio: ArcRelatorio(
          titulo: 'Materiais em Baixa e Cotação',
          subtitulo: 'Itens abaixo do mínimo ou zerados',
          colunas: const ['Material', 'Saldo', 'Mínimo', 'Situação'],
          linhas: linhasTab,
          kpis: [ArcKpi(label: 'Para cotar', value: '${linhasTab.length}')],
        ),
      );
    }

    // Padrao: relatorio de movimentacoes recentes ou posicao do estoque
    final posicao = ['posicao', 'saldo', 'estoque', 'materiais', 'itens'].any(q.contains) &&
        !['moviment', 'saida', 'entrada'].any(q.contains);
    if (posicao) {
      final ativos = cadastros.itens.where((i) => i.ativo).toList();
      final linhasTab = <List<String>>[
        for (final it in ativos)
          [
            it.descricao,
            it.categoria.nome,
            '${Formato.quantidade(motor.saldoItem(it.codigo))} ${it.unidade}',
            Formato.moeda(motor.valorItem(it.codigo)),
          ],
      ];
      return ArcResposta(
        titulo: 'Posição do Estoque',
        texto: 'Relatório geral do estoque pronto com ${ativos.length} itens (${Formato.moeda(motor.valorTotal)}).',
        kpis: [ArcKpi(label: 'Itens', value: '${ativos.length}'), ArcKpi(label: 'Valor total', value: Formato.moeda(motor.valorTotal), emphasis: 'ok')],
        relatorio: ArcRelatorio(
          titulo: 'Posição Atual do Estoque',
          subtitulo: 'Catálogo ativo e saldos',
          colunas: const ['Material', 'Categoria', 'Saldo', 'Valor'],
          linhas: linhasTab,
          kpis: [ArcKpi(label: 'Itens', value: '${ativos.length}'), ArcKpi(label: 'Total', value: Formato.moeda(motor.valorTotal))],
        ),
      );
    }

    final inicio = _inicioPeriodo(q, hoje);
    final movs = [
      for (final m in motor.movimentos.reversed)
        if (!m.quando.isBefore(inicio)) m,
    ];
    final linhasTab = <List<String>>[
      for (final m in movs.take(40))
        [
          _fmtHoraData(m.quando),
          m.tipo.rotulo,
          cadastros.item(m.item)?.descricao ?? m.item,
          Formato.quantidade(m.quantidade),
          m.quem,
        ],
    ];
    return ArcResposta(
      titulo: 'Relatório de Movimentações',
      texto: 'Relatório de movimentações (${_rotuloPeriodo(q)}) pronto com ${movs.length} lançamento(s).',
      kpis: [ArcKpi(label: 'Lançamentos', value: '${movs.length}', emphasis: 'ok')],
      relatorio: ArcRelatorio(
        titulo: 'Movimentações do Estoque',
        subtitulo: 'Período: ${_rotuloPeriodo(q)}',
        colunas: const ['Data', 'Tipo', 'Material', 'Quantidade', 'Responsável'],
        linhas: linhasTab,
        kpis: [ArcKpi(label: 'Registros', value: '${movs.length}')],
      ),
    );
  }

  // 3. Graficos
  if (['grafico', 'graficos', 'barras', 'barra'].any(q.contains)) {
    if (['consum', 'funcionario', 'saida', 'saidas'].any(q.contains)) {
      return _respostaConsumoFuncionarios(q: q, motor: motor, hoje: hoje);
    }
    final top = [...cadastros.itens.where((i) => i.ativo)]
      ..sort((a, b) => motor.saldoItem(b.codigo).compareTo(motor.saldoItem(a.codigo)));
    final barras = [
      for (final it in top.take(6))
        ArcBarra(
          label: it.descricao,
          value: motor.saldoItem(it.codigo),
          displayValue: '${Formato.quantidade(motor.saldoItem(it.codigo))} ${it.unidade}',
          emphasis: motor.saldoItem(it.codigo) <= 0
              ? 'danger'
              : (it.minimo > 0 && motor.saldoItem(it.codigo) < it.minimo ? 'warn' : 'ok'),
        ),
    ];
    return ArcResposta(
      titulo: 'Saldo por Material',
      texto: 'Aqui está o gráfico dos materiais em estoque.',
      grafico: ArcGrafico(titulo: 'Saldo por Material', barras: barras),
    );
  }

  // 4. Criar requisicao (em 1 ou 2 frases)
  const gatilhosReq = [
    'solicite',
    'peca',
    'pedir',
    'requisit',
    'transferir',
    'gere uma requisic',
    'gerar requisic',
    'gerar uma requisic',
    'gera uma requisic',
    'fazer requisic',
    'fazer uma requisic',
    'nova requisic',
    'abrir requisic',
  ];
  const exclusoesReq = ['quais', 'pendentes', 'abertas', 'tivemos', 'houve', 'situacao', 'repetic', 'aviso'];
  if (gatilhosReq.any(q.contains) && !exclusoesReq.any(q.contains)) {
    final parsed = _parsePedidoRequisicao(entrada);
    if (parsed.material == null) {
      return const ArcResposta(
        titulo: 'Falta o material',
        texto: 'Qual material e quantas unidades você quer colocar na requisição?',
      );
    }
    final cands = _buscarItens(parsed.material!, cadastros);
    if (cands.isEmpty) {
      return ArcResposta(
        titulo: 'Material não encontrado',
        texto: 'Não encontrei "${parsed.material}" no catálogo para abrir a requisição.',
      );
    }
    if (cands.length > 1) {
      return ArcResposta(
        titulo: 'Escolha o material',
        texto: 'Encontrei mais de um material: ${cands.take(4).map((e) => e.descricao).join(', ')}. Qual deles você quer pedir?',
      );
    }
    final it = cands.first;
    final qtd = parsed.qtd ?? 1.0;
    final ativos = cadastros.locaisAtivos;
    final central = ativos.where((l) => l.tipo == TipoLocal.almoxarifado).firstOrNull ?? ativos.firstOrNull;
    if (central == null) {
      return const ArcResposta(titulo: 'Sem local ativo', texto: 'Não há almoxarifado ativo cadastrado.');
    }
    final destLocal = _buscarLocal(parsed.destino, cadastros);
    final isTransferencia = destLocal != null && destLocal.codigo != central.codigo;
    final tipoReq = isTransferencia ? TipoRequisicao.transferencia : TipoRequisicao.retirada;
    final origemLoc = isTransferencia ? central : (destLocal ?? central);
    final disponivel = motor.disponivel(it.codigo, origemLoc.codigo, hoje: hoje);
    if (qtd > disponivel + 1e-9) {
      return ArcResposta(
        titulo: 'Saldo insuficiente',
        texto: 'Só há ${Formato.quantidade(disponivel)} ${it.unidade} disponível de ${it.descricao} em ${origemLoc.nome}.',
      );
    }
    final resumo = isTransferencia
        ? 'Transferir ${Formato.quantidade(qtd)} ${it.unidade} de ${it.descricao} para ${destLocal.nome}'
        : 'Requisição de ${Formato.quantidade(qtd)} ${it.unidade} de ${it.descricao} (${origemLoc.nome})';
    return ArcResposta(
      titulo: 'Confirmar requisição',
      texto: 'Preparei: $resumo. Confirma a gravação?',
      linhas: [
        ArcLinha(titulo: 'Material', detalhe: it.descricao),
        ArcLinha(titulo: 'Quantidade', detalhe: '${Formato.quantidade(qtd)} ${it.unidade}'),
        ArcLinha(titulo: isTransferencia ? 'Destino' : 'Local', detalhe: isTransferencia ? destLocal.nome : origemLoc.nome),
      ],
      previa: ArcPreviaRequisicao(
        id: 'req_${hoje.microsecondsSinceEpoch}',
        tipo: tipoReq,
        itemCodigo: it.codigo,
        itemDescricao: it.descricao,
        unidade: it.unidade,
        quantidade: qtd,
        origemCodigo: origemLoc.codigo,
        origemNome: origemLoc.nome,
        destinoCodigo: isTransferencia ? destLocal.codigo : null,
        destinoNome: isTransferencia ? destLocal.nome : null,
        resumo: resumo,
      ),
    );
  }

  // 5. Quem mais consome / ranking de funcionarios
  if (['consumindo', 'mais consome', 'maior consumo', 'quem consumiu'].any(q.contains)) {
    return _respostaConsumoFuncionarios(q: q, motor: motor, hoje: hoje);
  }

  // 6. Avisos de repeticao de retirada
  if (['repetic', 'repetid', 'aviso de retirada', 'aviso de repet'].any(q.contains)) {
    final reps = [
      for (final r in requisicoes)
        if ((r.motivo ?? '').trim().isNotEmpty) r,
    ];
    if (reps.isEmpty) {
      return const ArcResposta(
        titulo: 'Retiradas repetidas',
        texto: 'Nenhum funcionário recebeu aviso de repetição nas requisições registradas.',
        kpis: [ArcKpi(label: 'Avisos', value: '0', emphasis: 'ok')],
      );
    }
    final r0 = reps.first;
    final mat0 = r0.itens.map((ri) => cadastros.item(ri.item)?.descricao ?? ri.item).join(', ');
    return ArcResposta(
      titulo: 'Retiradas repetidas',
      texto: '${reps.length} aviso(s) de repetição. Destaque: ${r0.solicitante} pediu $mat0 — motivo: ${r0.motivo}.',
      kpis: [ArcKpi(label: 'Avisos', value: '${reps.length}', emphasis: 'warn')],
      linhas: [
        for (final r in reps.take(5))
          ArcLinha(
            titulo: '${r.solicitante} · ${r.itens.map((ri) => cadastros.item(ri.item)?.descricao ?? ri.item).join(', ')}',
            detalhe: r.motivo ?? '',
          ),
      ],
    );
  }

  // 7. Quem pegou a ultima unidade de um material
  if ((q.contains('ultima') || q.contains('ultimo')) && ['pegou', 'retirou', 'retirada', 'funcionario', 'quem'].any(q.contains)) {
    final matHint = _materialNaFrase(q, cadastros) ?? 'luva';
    final cands = _buscarItens(matHint, cadastros);
    final ids = {for (final c in cands) c.codigo};
    for (final m in motor.movimentos.reversed) {
      if (m.tipo.consome && (ids.isEmpty || ids.contains(m.item))) {
        final it = cadastros.item(m.item);
        final desc = it?.descricao ?? m.item;
        final un = it?.unidade ?? 'un';
        return ArcResposta(
          titulo: 'Última retirada',
          texto: 'Quem pegou a última retirada de $desc foi ${m.quem} (${Formato.quantidade(m.quantidade)} $un, em ${_fmtHoraData(m.quando)}).',
          kpis: [ArcKpi(label: 'Quantidade', value: '${Formato.quantidade(m.quantidade)} $un')],
          linhas: [
            ArcLinha(titulo: 'Funcionário', detalhe: m.quem),
            ArcLinha(titulo: 'Material', detalhe: desc),
            ArcLinha(titulo: 'Quando', detalhe: _fmtHoraData(m.quando)),
          ],
        );
      }
    }
    return ArcResposta(titulo: 'Última retirada', texto: 'Nenhuma saída recente encontrada para "$matHint".');
  }

  // 8. Transferencias entre locais/filiais
  if (q.contains('transferenc')) {
    final inicio = _inicioPeriodo(q.contains('hoje') ? 'hoje' : 'semana', hoje);
    String? origFiltro;
    String? destFiltro;
    final mRota = RegExp(
      r'\b(?:da|de)\s+(?:filial\s+(?:de\s+)?)?([a-z0-9\s]+?)\s+para\s+(?:a\s+|o\s+)?(?:filial\s+(?:de\s+)?)?([a-z0-9\s]+)$',
    ).firstMatch(q.replaceAll(RegExp(r'[.?!]+$'), ''));
    if (mRota != null) {
      origFiltro = _buscarLocal(mRota.group(1), cadastros)?.codigo;
      destFiltro = _buscarLocal(mRota.group(2), cadastros)?.codigo;
    }
    final registros = <ArcLinha>[];
    for (final m in motor.movimentos.reversed) {
      if (m.tipo != TipoMovimento.transferencia || m.quando.isBefore(inicio)) continue;
      if (origFiltro != null && m.origem != origFiltro) continue;
      if (destFiltro != null && m.destino != destFiltro) continue;
      final it = cadastros.item(m.item);
      registros.add(
        ArcLinha(
          titulo: '${it?.descricao ?? m.item} (${m.origem ?? '-'} → ${m.destino ?? '-'})',
          detalhe: '${Formato.quantidade(m.quantidade)} ${it?.unidade ?? ''}'.trim(),
        ),
      );
    }
    for (final r in requisicoes) {
      if (r.tipo != TipoRequisicao.transferencia || r.criadaEm.isBefore(inicio)) continue;
      if (origFiltro != null && r.origem != origFiltro) continue;
      if (destFiltro != null && r.destino != destFiltro) continue;
      for (final ri in r.itens) {
        final it = cadastros.item(ri.item);
        registros.add(
          ArcLinha(
            titulo: '${it?.descricao ?? ri.item} (${r.origem} → ${r.destino ?? '-'})',
            detalhe: '${Formato.quantidade(ri.quantidade)} · ${r.situacao.rotulo}',
          ),
        );
      }
    }
    if (registros.isEmpty) {
      return ArcResposta(
        titulo: 'Transferências',
        texto: 'Não encontrei transferências registradas ${_rotuloPeriodo(q.contains('hoje') ? 'hoje' : 'semana')}.',
        kpis: const [ArcKpi(label: 'Transferências', value: '0')],
      );
    }
    return ArcResposta(
      titulo: 'Transferências',
      texto: 'Foram ${registros.length} transferência(s): ${registros.take(3).map((e) => '${e.titulo} (${e.detalhe})').join('; ')}.',
      kpis: [ArcKpi(label: 'Transferências', value: '${registros.length}', emphasis: 'ok')],
      linhas: registros.take(6).toList(),
    );
  }

  // 9. Movimentacoes / saidas / baixas (inclusive filtrando por material)
  if (['saiu', 'sairam', 'saidas', 'saida', 'entrou', 'entradas', 'entrada', 'moviment', 'baixa', 'baixas'].any(q.contains)) {
    final inicio = _inicioPeriodo(q, hoje);
    final isEntrada = q.contains('entrou') || q.contains('entrada');
    final matHint = _materialNaFrase(q, cadastros);
    final cands = matHint != null ? _buscarItens(matHint, cadastros) : const <ItemCadastro>[];
    final ids = {for (final c in cands) c.codigo};

    final filtrados = <Movimento>[];
    for (final m in motor.movimentos.reversed) {
      if (m.quando.isBefore(inicio)) continue;
      if (isEntrada ? m.tipo != TipoMovimento.entrada : !m.tipo.consome) continue;
      if (ids.isNotEmpty && !ids.contains(m.item)) continue;
      filtrados.add(m);
    }
    final soma = filtrados.fold<double>(0, (acc, m) => acc + m.quantidade);
    final alvoTxt = matHint != null ? ' de $matHint' : '';
    if (filtrados.isEmpty) {
      return ArcResposta(
        titulo: 'Movimentações',
        texto: 'Não houve ${isEntrada ? 'entradas' : 'saídas'}$alvoTxt ${_rotuloPeriodo(q)}.',
        kpis: const [ArcKpi(label: 'Lançamentos', value: '0')],
      );
    }
    var speech = 'Foram ${filtrados.length} lançamento(s) de ${isEntrada ? 'entrada' : 'saída'}$alvoTxt ${_rotuloPeriodo(q)}, somando ${Formato.quantidade(soma)} unidades.';
    if (q.contains('baixa')) {
      speech += ' Sim, todas as ${filtrados.length} baixa(s) foram efetivadas no estoque.';
    }
    return ArcResposta(
      titulo: 'Movimentações · ${_rotuloPeriodo(q)}',
      texto: speech,
      kpis: [
        ArcKpi(label: 'Lançamentos', value: '${filtrados.length}'),
        ArcKpi(label: 'Total un.', value: Formato.quantidade(soma), emphasis: 'ok'),
      ],
      linhas: [
        for (final m in filtrados.take(5))
          ArcLinha(
            titulo: cadastros.item(m.item)?.descricao ?? m.item,
            detalhe: '${Formato.quantidade(m.quantidade)} · ${m.quem}',
          ),
      ],
    );
  }

  // 10. Em baixa / cotacao / validade / parado
  if (['em baixa', 'cotacao', 'cotar', 'critico', 'faltando', 'falta', 'abaixo', 'minimo', 'venc', 'validade'].any(q.contains)) {
    final faltando = [
      for (final a in alertas)
        if (a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo) a,
    ];
    final vencendo = [
      for (final a in alertas)
        if (a.tipo == TipoAlerta.vencendo || a.tipo == TipoAlerta.vencido) a,
    ];
    if (faltando.isEmpty && vencendo.isEmpty) {
      return const ArcResposta(
        titulo: 'Em baixa e Cotação',
        texto: 'Nenhum material está abaixo do mínimo para cotação e não há lotes vencendo.',
        kpis: [ArcKpi(label: 'Em baixa', value: '0', emphasis: 'ok')],
      );
    }
    final nomes = [for (final a in faltando.take(3)) cadastros.item(a.item)?.descricao ?? a.item].join(', ');
    final textoResp = faltando.isNotEmpty
        ? 'Precisam de cotação/reposição: $nomes — total de ${faltando.length} item(ns) em baixa e ${vencendo.length} lote(s) em validade.'
        : 'Nenhum item abaixo do mínimo para cotação; há ${vencendo.length} lote(s) vencendo ou vencidos.';
    return ArcResposta(
      titulo: 'Em baixa e Cotação',
      texto: textoResp,
      kpis: [
        ArcKpi(label: 'Em baixa', value: '${faltando.length}', emphasis: faltando.isEmpty ? 'ok' : 'warn'),
        ArcKpi(label: 'Validade', value: '${vencendo.length}', emphasis: vencendo.isEmpty ? 'ok' : 'danger'),
      ],
      linhas: [
        for (final a in faltando.take(5))
          ArcLinha(
            titulo: cadastros.item(a.item)?.descricao ?? a.item,
            detalhe: '${Formato.quantidade(motor.saldoItem(a.item))} / mín ${Formato.quantidade(cadastros.item(a.item)?.minimo ?? 0)}',
          ),
      ],
    );
  }

  // 11. Requisicoes pendentes
  if (q.contains('requisic') || q.contains('pedido') || q.contains('pendente') || q.contains('rq-')) {
    final abertas = [for (final r in requisicoes) if (!r.situacao.encerrada) r];
    return ArcResposta(
      titulo: 'Requisições',
      texto: abertas.isEmpty
          ? 'Não há requisições abertas no momento.'
          : 'Há ${abertas.length} requisição(ões) em andamento (${requisicoes.length} no total).',
      kpis: [
        ArcKpi(label: 'Em aberto', value: '${abertas.length}', emphasis: abertas.isEmpty ? 'ok' : 'warn'),
        ArcKpi(label: 'Total', value: '${requisicoes.length}'),
      ],
      linhas: [
        for (final r in abertas.take(5))
          ArcLinha(titulo: '${r.codigo} · ${r.solicitante}', detalhe: r.situacao.rotulo),
      ],
    );
  }

  // 12. Visao geral do estoque ou busca por material especifico (com trava anti-alucinacao)
  const cuesVisaoGeral = [
    'como esta o estoque',
    'como ta o estoque',
    'meu estoque',
    'resumo do estoque',
    'visao geral',
    'quantos itens',
    'quantos materiais',
    'quais materiais',
    'lista de materiais',
    'o que tem no estoque',
    'o que temos no estoque',
    'saldo geral',
    'posicao do estoque',
    'valor do estoque',
    'quanto vale',
    'estoque geral',
    'situacao do estoque',
  ];
  const cuesEstoque = [
    'saldo',
    'estoque',
    'quantos',
    'quantas',
    'quanto tem',
    'tem ',
    'material',
    'materiais',
    'item',
    'itens',
    'produto',
    'caixa',
    'unidade',
    'lote',
    'preco',
    'valor',
    'almoxarifado',
    'filial',
  ];

  final querGeral = cuesVisaoGeral.any(q.contains) || const {'estoque', 'almoxarifado', 'materiais', 'itens', 'saldo', 'resumo'}.contains(q);
  final temPistaEstoque = querGeral || cuesEstoque.any(q.contains);

  if (querGeral) {
    final ativos = cadastros.itens.where((i) => i.ativo).toList();
    final baixa = alertas.where((a) => a.tipo == TipoAlerta.semSaldo || a.tipo == TipoAlerta.abaixoMinimo).length;
    final ordenados = [...ativos]..sort((a, b) => motor.valorItem(b.codigo).compareTo(motor.valorItem(a.codigo)));
    return ArcResposta(
      titulo: 'Posição do Estoque',
      texto: 'São ${ativos.length} itens ativos no catálogo, $baixa abaixo do mínimo. Valor total de ${Formato.moeda(motor.valorTotal)}.',
      kpis: [
        ArcKpi(label: 'Itens ativos', value: '${ativos.length}'),
        ArcKpi(label: 'Valor total', value: Formato.moeda(motor.valorTotal), emphasis: 'ok'),
      ],
      linhas: [
        for (final it in ordenados.take(5))
          ArcLinha(titulo: it.descricao, detalhe: '${Formato.quantidade(motor.saldoItem(it.codigo))} ${it.unidade}'),
      ],
    );
  }

  final termoLimpo = entrada
      .replaceAll(RegExp(r'^(?:qual|quanto|quantos|quantas|tem|saldo|estoque|ver|consultar|de|do|da|os|as|o|a)\b\s*', caseSensitive: false), '')
      .replaceAll(RegExp(r'\b(?:qual|quanto|tem|saldo|no estoque|em estoque|de|do|da)\b', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[.?!]+$'), '')
      .trim();

  final cands = termoLimpo.length >= 3 ? _buscarItens(termoLimpo, cadastros) : const <ItemCadastro>[];
  if (cands.isEmpty) {
    if (!temPistaEstoque) {
      return const ArcResposta(titulo: 'Fora do sistema', texto: mensagemForaDoSistema);
    }
    return ArcResposta(
      titulo: 'Material não encontrado',
      texto: termoLimpo.isEmpty
          ? mensagemForaDoSistema
          : 'Não encontrei nenhum material parecido com "$termoLimpo" no catálogo.',
    );
  }

  if (cands.length > 1) {
    return ArcResposta(
      titulo: 'Esclarecer material',
      texto: 'Encontrei ${cands.length} materiais: ${cands.take(4).map((e) => e.descricao).join(', ')}. Qual deles você quer?',
      linhas: [
        for (final c in cands.take(5))
          ArcLinha(titulo: c.descricao, detalhe: '${Formato.quantidade(motor.saldoItem(c.codigo))} ${c.unidade}'),
      ],
    );
  }

  final it = cands.first;
  final saldo = motor.saldoItem(it.codigo);
  final porLocal = motor.saldoPorLocal(it.codigo);
  return ArcResposta(
    titulo: it.descricao,
    texto: 'Tem ${Formato.quantidade(saldo)} ${it.unidade} de ${it.descricao} no estoque (${Formato.moeda(motor.valorItem(it.codigo))}).',
    kpis: [
      ArcKpi(label: 'Saldo', value: '${Formato.quantidade(saldo)} ${it.unidade}', emphasis: saldo < it.minimo ? 'warn' : 'ok'),
      ArcKpi(label: 'Mínimo', value: '${Formato.quantidade(it.minimo)} ${it.unidade}'),
    ],
    linhas: [
      for (final e in porLocal.entries)
        ArcLinha(titulo: cadastros.local(e.key)?.nome ?? e.key, detalhe: '${Formato.quantidade(e.value)} ${it.unidade}'),
    ],
  );
}

ArcResposta _respostaConsumoFuncionarios({
  required String q,
  required MotorEstoque motor,
  required DateTime hoje,
}) {
  final inicio = _inicioPeriodo(q, hoje);
  final porPessoa = <String, double>{};
  final qtdMovs = <String, int>{};
  for (final m in motor.movimentos) {
    if (!m.tipo.consome || m.quando.isBefore(inicio)) continue;
    final quem = m.quem.trim().isEmpty ? 'Não informado' : m.quem.trim();
    porPessoa[quem] = (porPessoa[quem] ?? 0) + m.quantidade;
    qtdMovs[quem] = (qtdMovs[quem] ?? 0) + 1;
  }
  if (porPessoa.isEmpty) {
    return ArcResposta(
      titulo: 'Consumo · ${_rotuloPeriodo(q)}',
      texto: 'Ainda não há retiradas registradas por funcionário ${_rotuloPeriodo(q)}.',
    );
  }
  final ranking = porPessoa.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final lider = ranking.first;
  return ArcResposta(
    titulo: 'Consumo · ${_rotuloPeriodo(q)}',
    texto: 'Quem mais consumiu ${_rotuloPeriodo(q)} foi ${lider.key}, com ${Formato.quantidade(lider.value)} un. em ${qtdMovs[lider.key]} retirada(s).',
    grafico: ArcGrafico(
      titulo: 'Consumo por Funcionário',
      barras: [
        for (var i = 0; i < ranking.length && i < 6; i++)
          ArcBarra(
            label: ranking[i].key,
            value: ranking[i].value,
            displayValue: '${Formato.quantidade(ranking[i].value)} un.',
            emphasis: i == 0 ? 'warn' : 'normal',
          ),
      ],
    ),
  );
}
