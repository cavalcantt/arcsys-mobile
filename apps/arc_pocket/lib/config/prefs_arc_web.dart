import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window')
external JSObject get _window;

String? lerPrefArc(String chave) {
  try {
    final ls = _window['localStorage'] as JSObject?;
    final v = ls?.callMethod<JSAny?>('getItem'.toJS, chave.toJS);
    if (v != null && v.isA<JSString>()) return (v as JSString).toDart;
  } catch (_) {}
  return null;
}

void salvarPrefArc(String chave, String valor) {
  try {
    final ls = _window['localStorage'] as JSObject?;
    if (ls == null) return;
    if (valor.isEmpty) {
      ls.callMethod('removeItem'.toJS, chave.toJS);
    } else {
      ls.callMethod('setItem'.toJS, chave.toJS, valor.toJS);
    }
  } catch (_) {}
}
