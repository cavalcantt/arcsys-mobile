import 'package:cadastros/cadastros.dart';
import 'package:compras/compras.dart';
import 'package:compras/src/dominio/mensagens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  test('número do WhatsApp no formato internacional', () {
    expect(MensagemWhatsApp.numero('(18) 99123-4567'), '5518991234567');
    expect(MensagemWhatsApp.numero('018 3624-3900'), '551836243900');
    expect(MensagemWhatsApp.numero('+55 11 98888-7777'), '5511988887777');
    expect(MensagemWhatsApp.numero('123'), isNull);
    final link = MensagemWhatsApp.link('5518991234567', 'Olá & tudo bem?');
    expect(link.host, 'wa.me');
    expect(link.queryParameters['text'], 'Olá & tudo bem?');
  });

  test('mensagem da cotação lista os itens', () {
    final m = MensagemWhatsApp.cotacao(
      empresa: 'Cardassi',
      codigo: 'COT-031',
      contato: 'Marcos',
      responderAte: DateTime(2026, 11, 29),
      itens: const [(descricao: 'Urna popular pinus 1,80m', quantidade: 12, unidade: 'un'), (descricao: 'Fluido arterial 1L', quantidade: 2.5, unidade: 'L')],
    );
    expect(m, contains('Olá, Marcos! Aqui é da Cardassi.'));
    expect(m, contains('1. 12 un · Urna popular pinus 1,80m'));
    expect(m, contains('2. 2,5 L · Fluido arterial 1L'));
    expect(m, contains('responda até 29/11'));
  });

  test('cotação criada sem preço, resposta lançada vira vencedora', () {
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15))]);
    addTearDown(c.dispose);
    final n = c.read(cotacoesProvider.notifier);
    final cot = n.criar(itens: const [(item: '2', quantidade: 10)], fornecedores: ['F001', 'F002']);
    expect(cot.respondidas, 0);
    n.marcarEnviada(cot.codigo, 'F001');
    n.registrarResposta(cot.codigo, 'F001', precos: {'2': 700}, prazoDias: 5);
    n.registrarResposta(cot.codigo, 'F002', precos: {'2': 650}, prazoDias: 7, frete: 40);
    final atual = c.read(cotacoesProvider).firstWhere((x) => x.codigo == cot.codigo);
    expect(atual.propostas.first.enviadaEm, isNotNull);
    expect(atual.vencedores(), {'2': 'F002'});
    expect(() => n.registrarResposta(cot.codigo, 'F001', precos: {'2': 0}, prazoDias: 1), throwsArgumentError);
  });

  test('e-mail da cotação abre com assunto e texto, e o cadastro traz WhatsApp e e-mail', () {
    final u = MensagemEmail.link('cotacao@fornecedor.example', 'Pedido de cotação COT-031', 'Olá, tudo bem?');
    expect(u.scheme, 'mailto');
    expect(u.path, 'cotacao@fornecedor.example');
    expect(u.toString(), contains('subject=Pedido%20de%20cota'));
    final f = CatalogoDemo.fornecedores.first;
    expect(f.temWhatsApp, isTrue);
    expect(f.temEmail, isTrue);
    expect(f.comContatos(email: 'novo@fornecedor.example').telefone, f.telefone, reason: 'mudar o e-mail não apaga o WhatsApp');
  });

  test('mensagem da cotação inclui o link público quando informado', () {
    final link = MensagemWhatsApp.linkPublicoCotacao('ABC12345');
    expect(link, 'https://cardassi-orcamento.web.app/c/ABC12345');
    final m = MensagemWhatsApp.cotacao(
      empresa: 'Cardassi',
      codigo: 'COT-031',
      link: link,
      itens: const [(descricao: 'Luva nitrílica', quantidade: 10, unidade: 'cx')],
    );
    expect(m, contains(link));
    expect(m, contains('preencha os seus valores neste link'));
  });
}
