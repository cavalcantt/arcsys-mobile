final Map<String, String> _mem = {};

String? lerPrefArc(String chave) => _mem[chave];

void salvarPrefArc(String chave, String valor) {
  if (valor.isEmpty) {
    _mem.remove(chave);
  } else {
    _mem[chave] = valor;
  }
}
