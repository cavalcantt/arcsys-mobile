import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window')
external JSObject get _window;

@JS('document')
external JSObject get _document;

@JS('URL')
external JSObject get _urlApi;

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSString> parts, JSObject options);
}

String _csvCell(String s) {
  final clean = s.replaceAll('"', '""');
  return '"$clean"';
}

String _htmlEsc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

void _baixarBlob(String conteudo, String mime, String arquivo) {
  final blob = _Blob([conteudo.toJS].toJS, ({'type': mime}).jsify() as JSObject);
  final objectUrl = _urlApi.callMethod<JSString>('createObjectURL'.toJS, blob).toDart;
  final anchor = _document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  anchor['href'] = objectUrl.toJS;
  anchor['download'] = arquivo.toJS;
  final body = _document['body'] as JSObject?;
  body?.callMethod('appendChild'.toJS, anchor);
  anchor.callMethod('click'.toJS);
  body?.callMethod('removeChild'.toJS, anchor);
  Timer(const Duration(seconds: 2), () {
    _urlApi.callMethod('revokeObjectURL'.toJS, objectUrl.toJS);
  });
}

void baixarExcelCsv(String nomeBase, List<String> colunas, List<List<String>> linhas) {
  final buf = StringBuffer('\uFEFF');
  buf.writeln(colunas.map(_csvCell).join(';'));
  for (final row in linhas) {
    buf.writeln([for (var i = 0; i < colunas.length; i++) _csvCell(i < row.length ? row[i] : '')].join(';'));
  }
  final slug = nomeBase.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  _baixarBlob(buf.toString(), 'text/csv;charset=utf-8;', '$slug.csv');
}

void abrirPdfRelatorio(
  String titulo,
  String subtitulo,
  List<String> colunas,
  List<List<String>> linhas,
  List<({String label, String value})> kpis,
) {
  final kpisHtml = [
    for (final k in kpis)
      '<div class="kpi"><div class="kv">${_htmlEsc(k.value)}</div><div class="kl">${_htmlEsc(k.label)}</div></div>',
  ].join();
  final headHtml = [for (final c in colunas) '<th>${_htmlEsc(c)}</th>'].join();
  final rowsHtml = [
    for (final r in linhas)
      '<tr>${[for (var i = 0; i < colunas.length; i++) '<td>${_htmlEsc(i < r.length ? r[i] : '—')}</td>'].join()}</tr>',
  ].join();

  final html = '''<!doctype html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8" />
  <title>${_htmlEsc(titulo)} · ARC Pocket AI</title>
  <style>
    body { font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif; color: #0f172a; margin: 28px; background: #fff; }
    .top { display: flex; justify-content: space-between; align-items: flex-start; border-bottom: 2px solid #002b6d; padding-bottom: 12px; margin-bottom: 16px; }
    h1 { font-size: 20px; margin: 0 0 4px; color: #002b6d; }
    .sub { color: #52607a; font-size: 13px; }
    .kpis { display: flex; gap: 12px; flex-wrap: wrap; margin-bottom: 16px; }
    .kpi { border: 1px solid #d0d9e8; border-radius: 10px; padding: 8px 14px; background: #f6f8fc; }
    .kv { font-size: 16px; font-weight: 800; color: #002b6d; }
    .kl { font-size: 11px; color: #52607a; }
    table { width: 100%; border-collapse: collapse; font-size: 12.5px; }
    th { text-align: left; background: #002b6d; color: #fff; padding: 8px 10px; }
    td { padding: 7px 10px; border-bottom: 1px solid #e6ebf3; }
    tr:nth-child(even) td { background: #f8fafc; }
    .btn { background: #002b6d; color: #fff; border: none; border-radius: 8px; padding: 8px 14px; font-weight: 700; cursor: pointer; }
    @media print { .no-print { display: none; } body { margin: 12px; } }
  </style>
</head>
<body>
  <div class="top">
    <div>
      <h1>${_htmlEsc(titulo)}</h1>
      <div class="sub">${_htmlEsc(subtitulo)} · Gerado pelo ARC Pocket AI</div>
    </div>
    <button class="btn no-print" onclick="window.print()">Salvar PDF / Imprimir</button>
  </div>
  ${kpisHtml.isNotEmpty ? '<div class="kpis">$kpisHtml</div>' : ''}
  <table>
    <thead><tr>$headHtml</tr></thead>
    <tbody>$rowsHtml</tbody>
  </table>
  <script>window.addEventListener('load', function(){ setTimeout(function(){ window.print(); }, 250); });</script>
</body>
</html>''';

  final blob = _Blob([html.toJS].toJS, ({'type': 'text/html;charset=utf-8'}).jsify() as JSObject);
  final objectUrl = _urlApi.callMethod<JSString>('createObjectURL'.toJS, blob).toDart;
  final opened = _window.callMethod<JSAny?>('open'.toJS, objectUrl.toJS, '_blank'.toJS);
  if (opened == null) {
    _baixarBlob(html, 'text/html;charset=utf-8', 'relatorio-arc.html');
  }
  Timer(const Duration(seconds: 30), () {
    _urlApi.callMethod('revokeObjectURL'.toJS, objectUrl.toJS);
  });
}
