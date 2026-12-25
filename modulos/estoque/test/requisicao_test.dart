import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  ProviderContainer criar() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  double saldo(ProviderContainer c, String item, String local) => c.read(motorProvider).saldoItem(item, local: local);

  test('retirada no balcão: pedir não mexe no saldo; a baixa do almoxarife tira e lança na empresa', () {
    final c = criar();
    final n = c.read(requisicoesEstoqueProvider.notifier);
    final antes = saldo(c, '29', 'ALM');
    final r = n.pedirRetirada(local: 'ALM', pessoa: 'P003', itens: const [(item: '29', quantidade: 2)]);
    expect(r.situacao, SituacaoRequisicao.aberta);
    expect(r.empresa, 'E01');
    expect(saldo(c, '29', 'ALM'), antes);
    final feita = n.atender(r.codigo);
    expect(feita.situacao, SituacaoRequisicao.entregue);
    expect(saldo(c, '29', 'ALM'), closeTo(antes - 2, 1e-9));
    final mov = c.read(lancamentosProvider).last;
    expect(mov.empresa, 'E01');
    expect(mov.documento, r.codigo);
  });

  test('pegar de novo o mesmo material no prazo pede o motivo', () {
    final c = criar();
    final n = c.read(requisicoesEstoqueProvider.notifier);
    n.pedirRetirada(local: 'ALM', pessoa: 'P001', itens: const [(item: '28', quantidade: 1)]);
    expect(() => n.pedirRetirada(local: 'ALM', pessoa: 'P001', itens: const [(item: '28', quantidade: 1)]), throwsStateError);
    final r = n.pedirRetirada(local: 'ALM', pessoa: 'P001', itens: const [(item: '28', quantidade: 1)], motivo: 'Crítico ou emergência');
    expect(r.motivo, 'Crítico ou emergência');
  });

  test('item crítico espera o gestor; aprovar devolve para a fila do almoxarifado', () {
    final c = criar();
    final n = c.read(requisicoesEstoqueProvider.notifier);
    c.read(configuracaoProvider.notifier).salvar(c.read(configuracaoProvider).copyWith(itensCriticos: ['29']));
    final r = n.pedirRetirada(local: 'ALM', pessoa: 'P003', itens: const [(item: '29', quantidade: 1)]);
    expect(r.situacao, SituacaoRequisicao.aguardandoAprovacao);
    expect(() => n.atender(r.codigo), throwsStateError);
    expect(() => n.aprovar(r.codigo), throwsStateError, reason: 'sem usuário gestor não aprova');
    c.read(usuarioProvider.notifier).entrar(const Usuario(nome: 'Gestor', cargo: Cargo.diretoria, modulos: {ModuloId.almoxarifado}));
    expect(n.aprovar(r.codigo).situacao, SituacaoRequisicao.aberta);
    expect(n.atender(r.codigo, recebidoPor: 'Marta Ribeiro').recebidoPor, 'Marta Ribeiro');
  });

  test('não deixa pedir mais do que tem no almoxarifado', () {
    final c = criar();
    expect(() => c.read(requisicoesEstoqueProvider.notifier).pedirRetirada(local: 'ALM', pessoa: 'P003', itens: const [(item: '29', quantidade: 99999)]), throwsStateError);
  });

  test('transferência: baixa põe em caminho (fora dos dois estoques); a entrada confere e registra o que faltou', () {
    final c = criar();
    final n = c.read(requisicoesEstoqueProvider.notifier);
    final antesAlm = saldo(c, '34', 'ALM');
    final r = n.pedirTransferencia(origem: 'ALM', destino: 'FL1', itens: const [(item: '34', quantidade: 3)]);
    expect(() => n.atender(r.codigo), throwsArgumentError, reason: 'precisa dizer quem leva');
    final emCaminho = n.atender(r.codigo, levadoPor: 'Antônio Faria');
    expect(emCaminho.situacao, SituacaoRequisicao.emCaminho);
    expect(saldo(c, '34', 'ALM'), closeTo(antesAlm - 3, 1e-9));
    expect(saldo(c, '34', 'FL1'), 0);
    expect(saldo(c, '34', RegrasRequisicao.localTransito), closeTo(3, 1e-9));

    // chegou menos: sem o motivo da divergência a entrada não é aceita
    expect(() => n.receber(r.codigo, recebidos: const {'34': 2}), throwsArgumentError);
    final recebida = n.receber(r.codigo, recebidos: const {'34': 2}, divergencia: (motivo: 'Faltou na caixa', observacao: null));
    expect(recebida.divergencia?.motivo, 'Faltou na caixa');
    expect(recebida.situacao, SituacaoRequisicao.comDivergencia);
    expect(recebida.faltas, {'34': 1.0});
    expect(saldo(c, '34', 'FL1'), closeTo(2, 1e-9));
    expect(saldo(c, '34', RegrasRequisicao.localTransito), closeTo(0, 1e-9));
    expect(recebida.etapas.map((e) => e.rotulo), ['Pedido', 'Baixa', 'Em caminho', 'Entrada']);
  });

  test('contingência: o almoxarife registra a retirada de quem não está no cadastro e já entrega', () {
    final c = criar();
    final r = c.read(requisicoesEstoqueProvider.notifier).retiradaPeloAlmoxarife(local: 'ALM', itens: const [(item: '29', quantidade: 1)], empresa: 'E03', nome: 'Maria da Cozinha');
    expect(r.situacao, SituacaoRequisicao.entregue);
    expect(r.pessoa, isNull);
    expect(r.solicitante, 'Maria da Cozinha');
  });

  test('balcão: o crachá traz a pessoa e as categorias seguem o histórico, depois o setor', () {
    expect(SugestoesBalcao.pessoaLida('https://x.web.app/estoque/balcao?pessoa=P004', PessoaGrupo.codigoDoTexto), 'P004');
    expect(SugestoesBalcao.pessoaLida('PES:P012', PessoaGrupo.codigoDoTexto), 'P012');
    expect(SugestoesBalcao.pessoaLida('7', PessoaGrupo.codigoDoTexto), 'P007');

    final hist = [
      RequisicaoEstoque(
        codigo: 'RQ-1',
        tipo: TipoRequisicao.retirada,
        origem: 'ALM',
        itens: const [(item: 'x', quantidade: 1)],
        solicitante: 'Ana',
        pessoa: 'P1',
        criadaEm: DateTime(2026),
        canal: CanalPedido.balcao,
      ),
    ];
    final semHistorico = SugestoesBalcao.categorias(historico: const [], pessoa: 'P1', setor: 'ADM', categoriaDoItem: (_) => 'LIM', todas: ['EPI', 'LIM', 'ESC', 'ALI']);
    expect(semHistorico.take(3), ['ESC', 'ALI', 'LIM']);
    final comHistorico = SugestoesBalcao.categorias(historico: hist, pessoa: 'P1', setor: 'ADM', categoriaDoItem: (_) => 'EPI', todas: ['EPI', 'LIM', 'ESC', 'ALI']);
    expect(comHistorico.first, 'EPI');
  });
}
