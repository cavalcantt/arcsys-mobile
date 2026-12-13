import 'package:estoque/src/pocket_ai/pocket_ai_protocolo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('desserializa preview, resultado, relatorio, grafico e qr do protocolo Pocket AI', () {
    final prev = PreviewOperacaoPocketAi.fromJson({
      'operation_id': 'op_123',
      'tipo': 'requisicao',
      'resumo': 'Requisição: 5 CX de Luva G',
      'detalhes': [
        {'titulo': 'Material', 'detalhe': 'Luva G'},
      ],
      'alertas': ['Item crítico'],
      'expires_at': '2026-12-12T18:00:00Z',
    });
    expect(prev.operationId, 'op_123');
    expect(prev.detalhes.first.titulo, 'Material');

    final res = ResultadoOperacaoPocketAi.fromJson({
      'operation_id': 'op_123',
      'status': 'confirmed',
      'protocolo': 'RQ-0014',
      'mensagem': 'Confirmado',
    });
    expect(res.protocolo, 'RQ-0014');

    final rep = RelatorioPocketAi.fromJson({
      'report_id': 'rep_abc',
      'titulo': 'Movimentações',
      'resumo': '2 movimentos',
      'url': 'http://localhost:8000/v1/reports/rep_abc?token=x',
      'excel_url': 'http://localhost:8000/v1/reports/rep_abc/excel?token=x',
      'qr_url': 'http://localhost:8000/v1/reports/rep_abc?token=x',
      'expires_at': '2026-12-12T18:15:00Z',
    });
    expect(rep.reportId, 'rep_abc');
    expect(rep.excelUrl, contains('/excel'));

    final gr = GraficoPocketAi.fromJson({
      'titulo': 'Saldo por Material',
      'barras': [
        {'label': 'Luva M', 'value': 80, 'display_value': '80 CX', 'emphasis': 'ok'},
      ],
    });
    expect(gr.barras.first.value, 80.0);

    final qr = QrPocketAi.fromJson({
      'titulo': 'Luva M',
      'subtitulo': 'Etiqueta',
      'payload': 'https://portal-gestao-cardassi.web.app/i/1001',
      'codigo': 'ET-1001',
    });
    expect(qr.codigo, 'ET-1001');
  });
}
