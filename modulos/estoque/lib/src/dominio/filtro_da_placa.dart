import 'package:cadastros/cadastros.dart';

/// O que a placa filtra ao abrir a operação: uma categoria (prefixo), uma
/// família (código) ou um item. Vem no endereço que a leitura da placa monta:
/// /estoque/operacao?...&cat=ESC&fam=5&item=40&filtro=Escritório › Canetas
class FiltroDaPlaca {
  const FiltroDaPlaca({this.categoria, this.familia, this.item, this.nome});

  final String? categoria;
  final String? familia;
  final String? item;

  /// Nome para mostrar no topo ("Escritório › Canetas").
  final String? nome;

  /// Lê o filtro do endereço; sem nada, devolve nulo (a placa abre o local todo).
  static FiltroDaPlaca? doEndereco(Map<String, String> q) {
    String? v(String chave) => (q[chave] ?? '').trim().isEmpty ? null : q[chave]!.trim();
    if (v('cat') == null && v('fam') == null && v('item') == null) return null;
    return FiltroDaPlaca(categoria: v('cat'), familia: v('fam'), item: v('item'), nome: v('filtro'));
  }

  /// O item entra no filtro?
  bool aceita(ItemCadastro i) =>
      (item == null || i.codigo == item) && (familia == null || i.familia == familia) && (categoria == null || i.categoria.prefixo == categoria);
}
