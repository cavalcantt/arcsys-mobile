import 'dart:convert';

import 'package:cadastros/cadastros.dart';
import 'package:estoque/src/dados/consulta_produto.dart';
import 'package:estoque/src/dados/providers.dart';
import 'package:estoque/src/dominio/leitura.dart';
import 'package:estoque/src/dominio/lote_lido.dart';
import 'package:estoque/src/dominio/motor.dart';
import 'package:estoque/src/dominio/movimento.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nucleo/nucleo.dart';

const cad = Cadastros(
  categorias: CatalogoDemo.categorias,
  unidades: CatalogoDemo.unidades,
  itens: CatalogoDemo.itens,
  fornecedores: CatalogoDemo.fornecedores,
  locais: CatalogoDemo.locais,
  setores: CatalogoDemo.setores,
);

void main() {
  test('QR do item, QR da prateleira, EAN novo e código estranho', () {
    expect(Leitura.interpretar(Leitura.qrItem('2'), cad), isA<ItemEncontrado>());
    final e = Leitura.interpretar(Leitura.qrEndereco('ALM', 'A-1'), cad) as EnderecoEncontrado;
    expect((e.local, e.endereco), ('ALM', 'A-1'));
    expect(Leitura.interpretar('7891000100103', cad), isA<ProdutoNovo>());
    expect(Leitura.interpretar('7891000100104', cad), isA<CodigoDesconhecido>()); // dígito errado
    expect(Leitura.interpretar('qualquer coisa', cad), isA<CodigoDesconhecido>());
    expect((Leitura.interpretar('https://arcsys-mobile.web.app/i/1', cad) as PlacaLida).codigo, '1');
    expect((Leitura.interpretar(Leitura.qrCategoria(cad.categorias.first.prefixo), cad) as CategoriaEncontrada).categoria.prefixo, cad.categorias.first.prefixo);
    expect((Leitura.interpretar(Leitura.qrSetor(cad.setores.first.codigo), cad) as SetorEncontrado).setor.codigo, cad.setores.first.codigo);
    expect((Leitura.interpretar('https://arcsys-mobile.web.app/estoque/leitor?q=ITEM%3A2', cad) as ItemEncontrado).item.codigo, '2');
    expect((Leitura.interpretar('https://arcsys-mobile.web.app/estoque/leitor?q=CAT%3A${cad.categorias.first.prefixo}', cad) as CategoriaEncontrada).categoria.prefixo, cad.categorias.first.prefixo);
    expect((Leitura.interpretar('https://arcsys-mobile.web.app/estoque/balcao?pessoa=27', cad) as CrachaEncontrado).pessoa, '27');
  });

  test('digitado à mão: o código da placa e o número do item', () {
    final p = Leitura.interpretar('est-0002', cad) as PlacaLida;
    expect(p.codigo, 'EST-0002');
    expect((Leitura.interpretar('29', cad) as ItemEncontrado).item.codigo, '29');
    expect(Leitura.interpretar('99999', cad), isA<CodigoDesconhecido>());
  });

  test('etiqueta de lote do portal e número com zeros', () {
    final l = Leitura.interpretar(Leitura.qrLote('29', 'L2612/A'), cad) as ItemEncontrado;
    expect((l.item.codigo, l.lote), ('29', 'L2612/A'));
    expect((Leitura.interpretar('000029', cad) as ItemEncontrado).item.codigo, '29');
    expect((Leitura.interpretar('ITEM:000029', cad) as ItemEncontrado).lote, isNull);
    expect(Leitura.interpretar('LOTE:99999:X', cad), isA<CodigoDesconhecido>());
    expect(Leitura.interpretar('000000', cad), isA<CodigoDesconhecido>());
  });

  test('lote lido: certo, outro vence antes, vencido e sem saldo', () {
    final hoje = DateTime(2026, 12, 21);
    var n = 0;
    Movimento entrada(String lote, DateTime validade, String local) =>
        Movimento(id: '${n++}', tipo: TipoMovimento.entrada, item: '29', quantidade: 5, quando: DateTime(2026, 12, 1), quem: 'Ana', destino: local, lote: lote, validade: validade);
    final motor = MotorEstoque([entrada('A', DateTime(2027, 1, 10), 'ALM'), entrada('B', DateTime(2027, 6, 1), 'ALM'), entrada('V', DateTime(2026, 12, 1), 'ALM'), entrada('P', DateTime(2027, 2, 1), 'PRE')], cad);
    ({String texto, bool certo}) ler(String lote) => conferirLoteLido(motor, item: '29', local: 'ALM', lote: lote, hoje: hoje);
    expect(ler('a').certo, isTrue);
    expect(ler('B').texto, contains('o lote A vence antes'));
    expect(ler('V').texto, contains('não use'));
    expect(ler('P').texto, contains('não tem saldo neste local'));
    expect(localDoLote(motor, '29', 'P', 'ALM'), 'PRE');
    expect(localDoLote(motor, '29', 'A', 'ALM'), 'ALM');
    expect(localDoLote(motor, '29', 'X', 'ALM'), isNull);
  });

  test('dígito verificador do EAN', () {
    expect(Leitura.gtinValido('7891000100103'), isTrue);
    expect(Leitura.gtinValido('96385074'), isTrue);
    expect(Leitura.gtinValido('1234'), isFalse);
  });

  test('sugere categoria e unidade pelo texto do produto', () {
    expect(Leitura.sugerirCategoria('Bolacha maisena', CatalogoDemo.categorias), 'ALI');
    expect(Leitura.sugerirCategoria('Pneu aro 15', CatalogoDemo.categorias), 'FRO');
    expect(Leitura.sugerirUnidade('200 g', CatalogoDemo.unidades), 'pct');
    expect(Leitura.sugerirUnidade('1 L', CatalogoDemo.unidades), 'un');
    const p = ProdutoLido(descricao: 'Bolacha maisena', marca: 'Marca X', conteudo: '200 g', fonte: 'teste');
    expect(p.descricaoCompleta, 'Bolacha maisena Marca X 200g');
  });

  test('código de barras novo é buscado na base de produtos', () async {
    final cliente = MockClient((req) async {
      expect(req.url.host, 'world.openfoodfacts.org');
      return http.Response(
        jsonEncode({
          'status': 1,
          'product': {
            'product_name_pt': 'Biscoito maisena',
            'brands': 'Marca Y, Outra',
            'quantity': '200 g',
            'categories_tags': ['en:biscuits'],
          },
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final p = await ConsultaProduto(cliente: cliente).porCodigoDeBarras('7891000100103', cad);
    expect(p!.descricaoCompleta, 'Biscoito maisena Marca Y 200g');
    expect(p.categoria, 'ALI');
    expect(p.unidade, 'pct');
    final nada = await ConsultaProduto(cliente: MockClient((_) async => http.Response('{"status":0}', 200))).porCodigoDeBarras('7891000100103', cad);
    expect(nada, isNull);
  });

  test('saída que passa do mínimo avisa o time de compras', () {
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(DateTime(2026, 11, 27, 15))]);
    addTearDown(c.dispose);
    final i = c.read(cadastrosProvider).item('29')!; // máscara PFF2
    final motor = c.read(motorProvider);
    final total = motor.saldoItem('29');
    final noPreparo = motor.saldoItem('29', local: 'PRE');
    final tirar = total - i.minimo + 1;
    expect(total, greaterThanOrEqualTo(i.minimo), reason: 'o item precisa começar acima do mínimo');
    expect(tirar, lessThanOrEqualTo(noPreparo));
    c.read(acoesEstoqueProvider).saida(item: '29', local: 'PRE', quantidade: tirar, setor: 'PRP');
    final avisos = c.read(notificacoesProvider);
    expect(avisos.where((n) => n.paraModulo == 'compras'), isNotEmpty);
  });
}
