/// Modelos do protocolo compartilhado Pocket AI v1.0 (ESP32-S3, Flutter e React).
enum EstadoPocketAi { ocioso, escutando, processando, respondendo, erro }

class LinhaPocketAi {
  const LinhaPocketAi({required this.titulo, required this.detalhe});
  final String titulo;
  final String detalhe;

  factory LinhaPocketAi.fromJson(Map<String, dynamic> j) => LinhaPocketAi(
    titulo: '${j['titulo'] ?? ''}',
    detalhe: '${j['detalhe'] ?? ''}',
  );
}

class KpiPocketAi {
  const KpiPocketAi({required this.label, required this.value, this.emphasis = 'normal'});
  final String label;
  final String value;
  final String emphasis;

  factory KpiPocketAi.fromJson(Map<String, dynamic> j) => KpiPocketAi(
    label: '${j['label'] ?? ''}',
    value: '${j['value'] ?? ''}',
    emphasis: '${j['emphasis'] ?? 'normal'}',
  );
}

class BarraGraficoPocketAi {
  const BarraGraficoPocketAi({
    required this.label,
    required this.value,
    required this.displayValue,
    this.emphasis = 'normal',
  });

  final String label;
  final double value;
  final String displayValue;
  final String emphasis;

  factory BarraGraficoPocketAi.fromJson(Map<String, dynamic> j) => BarraGraficoPocketAi(
    label: '${j['label'] ?? ''}',
    value: (j['value'] is num) ? (j['value'] as num).toDouble() : double.tryParse('${j['value'] ?? 0}') ?? 0,
    displayValue: '${j['display_value'] ?? ''}',
    emphasis: '${j['emphasis'] ?? 'normal'}',
  );
}

class GraficoPocketAi {
  const GraficoPocketAi({
    required this.titulo,
    this.tipo = 'bar',
    this.unidade = '',
    this.barras = const [],
  });

  final String titulo;
  final String tipo;
  final String unidade;
  final List<BarraGraficoPocketAi> barras;

  factory GraficoPocketAi.fromJson(Map<String, dynamic> j) => GraficoPocketAi(
    titulo: '${j['titulo'] ?? ''}',
    tipo: '${j['tipo'] ?? 'bar'}',
    unidade: '${j['unidade'] ?? ''}',
    barras: [for (final b in (j['barras'] as List? ?? const [])) BarraGraficoPocketAi.fromJson(Map<String, dynamic>.from(b as Map))],
  );
}

class QrPocketAi {
  const QrPocketAi({
    required this.titulo,
    required this.subtitulo,
    required this.payload,
    this.codigo,
  });

  final String titulo;
  final String subtitulo;
  final String payload;
  final String? codigo;

  factory QrPocketAi.fromJson(Map<String, dynamic> j) => QrPocketAi(
    titulo: '${j['titulo'] ?? ''}',
    subtitulo: '${j['subtitulo'] ?? ''}',
    payload: '${j['payload'] ?? ''}',
    codigo: j['codigo'] as String?,
  );
}

class PreviewOperacaoPocketAi {
  const PreviewOperacaoPocketAi({
    required this.operationId,
    required this.tipo,
    required this.resumo,
    required this.detalhes,
    required this.alertas,
    required this.expiresAt,
  });

  final String operationId;
  final String tipo;
  final String resumo;
  final List<LinhaPocketAi> detalhes;
  final List<String> alertas;
  final DateTime expiresAt;

  factory PreviewOperacaoPocketAi.fromJson(Map<String, dynamic> j) => PreviewOperacaoPocketAi(
    operationId: '${j['operation_id'] ?? ''}',
    tipo: '${j['tipo'] ?? ''}',
    resumo: '${j['resumo'] ?? ''}',
    detalhes: [for (final d in (j['detalhes'] as List? ?? const [])) LinhaPocketAi.fromJson(Map<String, dynamic>.from(d as Map))],
    alertas: [for (final a in (j['alertas'] as List? ?? const [])) '$a'],
    expiresAt: DateTime.tryParse('${j['expires_at'] ?? ''}') ?? DateTime.now().add(const Duration(minutes: 5)),
  );
}

class ResultadoOperacaoPocketAi {
  const ResultadoOperacaoPocketAi({
    required this.operationId,
    required this.status,
    required this.mensagem,
    this.protocolo,
    this.qrPayload,
  });

  final String operationId;
  final String status;
  final String mensagem;
  final String? protocolo;
  final String? qrPayload;

  factory ResultadoOperacaoPocketAi.fromJson(Map<String, dynamic> j) => ResultadoOperacaoPocketAi(
    operationId: '${j['operation_id'] ?? ''}',
    status: '${j['status'] ?? ''}',
    mensagem: '${j['mensagem'] ?? ''}',
    protocolo: j['protocolo'] as String?,
    qrPayload: j['qr_payload'] as String?,
  );
}

class RelatorioPocketAi {
  const RelatorioPocketAi({
    required this.reportId,
    required this.titulo,
    required this.resumo,
    required this.url,
    required this.qrUrl,
    required this.expiresAt,
    this.excelUrl,
    this.formatoPrincipal = 'pdf',
  });

  final String reportId;
  final String titulo;
  final String resumo;
  final String url;
  final String? excelUrl;
  final String qrUrl;
  final String formatoPrincipal;
  final DateTime expiresAt;

  factory RelatorioPocketAi.fromJson(Map<String, dynamic> j) => RelatorioPocketAi(
    reportId: '${j['report_id'] ?? ''}',
    titulo: '${j['titulo'] ?? ''}',
    resumo: '${j['resumo'] ?? ''}',
    url: '${j['url'] ?? ''}',
    excelUrl: j['excel_url'] as String?,
    qrUrl: '${j['qr_url'] ?? j['url'] ?? ''}',
    formatoPrincipal: '${j['formato_principal'] ?? 'pdf'}',
    expiresAt: DateTime.tryParse('${j['expires_at'] ?? ''}') ?? DateTime.now().add(const Duration(minutes: 15)),
  );
}

class MensagemPocketAi {
  const MensagemPocketAi({
    required this.minha,
    required this.texto,
    this.titulo,
    this.linhas = const [],
    this.kpis = const [],
    this.grafico,
    this.qr,
    this.caminho,
    this.rotuloCaminho,
    this.preview,
    this.resultado,
    this.relatorio,
  });

  final bool minha;
  final String texto;
  final String? titulo;
  final List<LinhaPocketAi> linhas;
  final List<KpiPocketAi> kpis;
  final GraficoPocketAi? grafico;
  final QrPocketAi? qr;
  final String? caminho;
  final String? rotuloCaminho;
  final PreviewOperacaoPocketAi? preview;
  final ResultadoOperacaoPocketAi? resultado;
  final RelatorioPocketAi? relatorio;

  MensagemPocketAi copyWith({
    PreviewOperacaoPocketAi? preview,
    ResultadoOperacaoPocketAi? resultado,
    RelatorioPocketAi? relatorio,
    GraficoPocketAi? grafico,
    QrPocketAi? qr,
  }) => MensagemPocketAi(
    minha: minha,
    texto: texto,
    titulo: titulo,
    linhas: linhas,
    kpis: kpis,
    grafico: grafico ?? this.grafico,
    qr: qr ?? this.qr,
    caminho: caminho,
    rotuloCaminho: rotuloCaminho,
    preview: preview ?? this.preview,
    resultado: resultado ?? this.resultado,
    relatorio: relatorio ?? this.relatorio,
  );
}
