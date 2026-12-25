/// Mensagens prontas para mandar ao fornecedor pelo WhatsApp. A pessoa vê o
/// texto, pode mudar e só então envia: nada sai sozinho.
abstract final class MensagemWhatsApp {
  /// Número só com dígitos e com o 55 do Brasil: "(18) 99123-4567" → "5518991234567".
  /// Nulo se não parece um celular ou fixo válido.
  static String? numero(String texto) {
    var d = texto.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('0')) d = d.substring(1);
    if (d.length == 10 || d.length == 11) d = '55$d';
    if (!d.startsWith('55') || d.length < 12 || d.length > 13) return null;
    return d;
  }

  /// Endereço que abre a conversa no WhatsApp com o texto já escrito.
  static Uri link(String numero, String texto) => Uri.https('wa.me', '/$numero', {'text': texto});

  static String _data(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  static String _q(double q) => q == q.roundToDouble() ? q.toStringAsFixed(0) : q.toStringAsFixed(1).replaceAll('.', ',');

  /// Endereço público onde o fornecedor responde a cotação sem login.
  static String linkPublicoCotacao(String codigoDeAcesso) => 'https://arcsys-orcamento.web.app/c/$codigoDeAcesso';

  /// Pedido de cotação: a lista dos itens e o que precisamos saber.
  static String cotacao({
    required String empresa,
    required String codigo,
    required List<({String descricao, double quantidade, String unidade})> itens,
    String? contato,
    DateTime? responderAte,
    String? observacao,
    String? link,
  }) {
    final b = StringBuffer()
      ..writeln('Olá${contato == null || contato.isEmpty ? '' : ', $contato'}! Aqui é da $empresa.')
      ..writeln('Gostaríamos de uma cotação ($codigo) para:')
      ..writeln();
    for (final (n, i) in itens.indexed) {
      b.writeln('${n + 1}. ${_q(i.quantidade)} ${i.unidade} · ${i.descricao}');
    }
    b.writeln();
    if (link != null && link.isNotEmpty) {
      b
        ..writeln('Se possível, preencha os seus valores neste link e nos dê o retorno:')
        ..writeln(link)
        ..writeln('(ou responda aqui com o preço de cada item, o prazo de entrega e o frete)');
    } else {
      b.writeln('Por favor, informe o preço de cada item, o prazo de entrega e o frete.');
    }
    if (responderAte != null) b.writeln('Se puder, responda até ${_data(responderAte)}.');
    if (observacao != null && observacao.trim().isNotEmpty) b.writeln(observacao.trim());
    b.write('Obrigado!');
    return b.toString();
  }

  /// Pedido para quem ganhou a cotação.
  static String pedido({required String empresa, required String codigo, required List<({String descricao, double quantidade, String unidade, double preco})> itens, String? contato, double frete = 0}) {
    final b = StringBuffer()
      ..writeln('Olá${contato == null || contato.isEmpty ? '' : ', $contato'}! Aqui é da $empresa.')
      ..writeln('Fechamos a cotação $codigo com vocês. Pode separar:')
      ..writeln();
    var total = frete;
    for (final (n, i) in itens.indexed) {
      total += i.quantidade * i.preco;
      b.writeln('${n + 1}. ${_q(i.quantidade)} ${i.unidade} · ${i.descricao} · R\$ ${i.preco.toStringAsFixed(2).replaceAll('.', ',')}');
    }
    b.writeln();
    if (frete > 0) b.writeln('Frete: R\$ ${frete.toStringAsFixed(2).replaceAll('.', ',')}');
    b
      ..writeln('Total: R\$ ${total.toStringAsFixed(2).replaceAll('.', ',')}')
      ..writeln('Por favor, confirme o prazo de entrega e mande a nota fiscal junto.')
      ..write('Obrigado!');
    return b.toString();
  }
}

/// E-mail para o fornecedor: abre o programa de e-mail com o assunto e o texto
/// prontos (o mesmo texto da mensagem do WhatsApp).
abstract final class MensagemEmail {
  static Uri link(String email, String assunto, String texto) => Uri(
    scheme: 'mailto',
    path: email,
    query: 'subject=${Uri.encodeComponent(assunto)}&body=${Uri.encodeComponent(texto)}',
  );
}
