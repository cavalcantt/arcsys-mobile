import 'package:cadastros/cadastros.dart';
import 'package:estoque/estoque.dart';
import 'package:estoque/src/dados/banco.dart' show parsearPerfisBanco;
import 'package:estoque/src/dados/providers.dart' show inventariosProvider;
import 'package:estoque/src/dominio/operacoes.dart';
import 'package:estoque/src/dominio/relatorios.dart';
import 'package:estoque/src/widgets/apoio.dart';
import 'package:estoque/src/widgets/assistente_estoque.dart' show responder;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nucleo/nucleo.dart';

void main() {
  final hoje = DateTime(2026, 11, 27, 15);

  ProviderContainer criar({Cargo cargo = Cargo.diretoria}) {
    final c = ProviderContainer(overrides: [hojeProvider.overrideWithValue(hoje)]);
    c.read(usuarioProvider.notifier).entrar(Usuario(nome: 'Teste', cargo: cargo, modulos: const {ModuloId.almoxarifado}));
    addTearDown(c.dispose);
    return c;
  }

  group('OperacoesEstoque e MotorEstoque', () {
    test('rejeita NaN, Infinity, <= 0, custo negativo e fração em unidade inteira', () {
      final c = criar();
      final motor = c.read(motorProvider);
      var seq = 0;
      final op = OperacoesEstoque(motor, quem: 'Teste', agora: hoje, novoId: () => 'T${++seq}');

      expect(() => op.entrada(item: '1', local: 'ALM', quantidade: double.nan, custoUnitario: 10), throwsArgumentError);
      expect(() => op.entrada(item: '1', local: 'ALM', quantidade: double.infinity, custoUnitario: 10), throwsArgumentError);
      expect(() => op.entrada(item: '1', local: 'ALM', quantidade: 0, custoUnitario: 10), throwsArgumentError);
      expect(() => op.entrada(item: '1', local: 'ALM', quantidade: -2, custoUnitario: 10), throwsArgumentError);
      expect(() => op.entrada(item: '1', local: 'ALM', quantidade: 1, custoUnitario: -5), throwsArgumentError);
      expect(() => op.entrada(item: '1', local: 'ALM', quantidade: 1.5, custoUnitario: 10), throwsArgumentError);

      expect(() => motor.escolherLotes('1', 'ALM', double.nan, hoje: hoje), throwsArgumentError);
      expect(() => motor.escolherLotes('1', 'ALM', double.infinity, hoje: hoje), throwsArgumentError);
      expect(() => motor.escolherLotes('1', 'ALM', 0, hoje: hoje), throwsArgumentError);
    });

    test('descarte exige motivo não vazio', () {
      final c = criar();
      final motor = c.read(motorProvider);
      var seq = 0;
      final op = OperacoesEstoque(motor, quem: 'Teste', agora: hoje, novoId: () => 'T${++seq}');
      expect(() => op.descarte(item: '1', local: 'ALM', lote: 'L1', motivo: '   '), throwsArgumentError);
    });

    test('ajusteDaContagem com sobra ignora lote vencido', () {
      final cad = criar().read(cadastrosProvider);
      final vencido = DateTime(2026, 10, 1);
      final valido = DateTime(2027, 10, 1);
      final motor = MotorEstoque(
        [
          Movimento(id: 'M1', tipo: TipoMovimento.entrada, item: '29', quantidade: 5, quando: DateTime(2026, 1), quem: 'T', destino: 'ALM', lote: 'LV', validade: vencido, custoUnitario: 10),
          Movimento(id: 'M2', tipo: TipoMovimento.entrada, item: '29', quantidade: 5, quando: DateTime(2026, 2), quem: 'T', destino: 'ALM', lote: 'LOK', validade: valido, custoUnitario: 10),
        ],
        cad,
      );
      var seq = 0;
      final op = OperacoesEstoque(motor, quem: 'Teste', agora: hoje, novoId: () => 'A${++seq}');
      final ms = op.ajusteDaContagem(item: '29', local: 'ALM', diferenca: 2, justificativa: 'Sobra conferida');
      expect(ms, isNotEmpty);
      expect(ms.first.lote, isNot('LV'));
    });

    test('baixarKit bloqueia baixa dupla e consolida linhas duplicadas', () {
      final c = criar();
      final atendimentos = c.read(atendimentosProvider);
      final kits = c.read(kitsProvider);
      final aberto = atendimentos.where((a) => !a.kitBaixado).firstOrNull;
      if (aberto != null) {
        final kit = kits.firstWhere((k) => k.codigo == aberto.kit);
        final acoes = c.read(acoesEstoqueProvider);
        final agora = DateTime.now();
        for (final f in kit.faltas(c.read(motorProvider), local: 'ALM', hoje: agora)) {
          acoes.entrada(item: f.item, local: 'ALM', quantidade: f.quantidade + 2, custoUnitario: 10, lote: 'LT-KIT', validade: agora.add(const Duration(days: 365)));
        }
        c.read(atendimentosProvider.notifier).baixarKit(aberto.codigo);
        expect(() => c.read(atendimentosProvider.notifier).baixarKit(aberto.codigo), throwsStateError);
      }

      final motor = c.read(motorProvider);
      final kitDup = const KitServico(
        codigo: 'KD',
        nome: 'Kit duplicado',
        precoVenda: 100,
        linhas: [(item: '29', quantidade: 1000), (item: '29', quantidade: 1000)],
      );
      final faltas = kitDup.faltas(motor, local: 'ALM', hoje: hoje);
      expect(faltas.length, 1);
      expect(faltas.single.quantidade, greaterThan(1000));
    });
  });

  group('Inventário e Requisições', () {
    test('InventariosNotifier bloqueia contagem em inventário finalizado, negativo ou NaN', () {
      final c = criar();
      final inv = c.read(inventariosProvider.notifier);
      final aberto = inv.abrir('ALM');
      expect(() => inv.contar(aberto.codigo, aberto.itens.first, -1), throwsArgumentError);
      expect(() => inv.contar(aberto.codigo, aberto.itens.first, double.nan), throwsArgumentError);
      inv.contar(aberto.codigo, aberto.itens.first, 1);
      inv.finalizar(aberto.codigo, justificativa: 'Fechamento de teste');
      expect(() => inv.contar(aberto.codigo, aberto.itens.first, 2), throwsStateError);
    });

    test('RequisicoesEstoqueNotifier exige permissão para aprovar e bloqueia saldo insuficiente', () {
      final cOp = criar(cargo: Cargo.operacional);
      final rnOp = cOp.read(requisicoesEstoqueProvider.notifier);
      expect(rnOp.podeAprovar, isFalse);

      final cDir = criar(cargo: Cargo.diretoria);
      final rnDir = cDir.read(requisicoesEstoqueProvider.notifier);
      expect(rnDir.podeAprovar, isTrue);
      final p = cDir.read(cadastrosProvider).locaisAtivos.first.codigo;
      final pessoa = cDir.read(empresasGrupoProvider).pessoas.first.codigo;
      expect(() => rnDir.pedirRetirada(local: p, pessoa: pessoa, itens: const [(item: '29', quantidade: 999999)]), throwsStateError);
      final disp = cDir.read(motorProvider).disponivel('29', p, hoje: hoje);
      final req = rnDir.pedirRetirada(local: p, pessoa: pessoa, itens: [(item: '29', quantidade: disp > 1 ? 2 : disp)]);
      if (req.situacao == SituacaoRequisicao.aguardandoAprovacao) {
        rnDir.aprovar(req.codigo);
      }
      // esgota o saldo antes do atendimento para validar o bloqueio e rollback
      cDir.read(acoesEstoqueProvider).saida(item: '29', local: p, quantidade: disp, setor: cDir.read(cadastrosProvider).setoresAtivos.first.codigo);
      expect(() => rnDir.atender(req.codigo), throwsA(isA<SaldoInsuficiente>()));
      expect(cDir.read(requisicoesEstoqueProvider).firstWhere((x) => x.codigo == req.codigo).situacao, SituacaoRequisicao.aberta);
    });
  });

  group('Relatórios, privacidade e segurança', () {
    test('montarRelatorio formata valores em pt-BR sem ponto decimal inglês', () {
      final c = criar();
      final r = montarRelatorio(
        TipoRelatorio.valores,
        motor: c.read(motorProvider),
        cadastros: c.read(cadastrosProvider),
        alertas: c.read(alertasProvider),
        atendimentos: c.read(atendimentosProvider),
        de: hoje.subtract(const Duration(days: 30)),
        ate: hoje,
      );
      expect(r.total, contains('R\$'));
      expect(RegExp(r'\d+\.\d{2}$').hasMatch(r.total.trim()), isFalse);
    });

    test('verValores == false oculta R\$ em eventoDoMovimento e responder()', () {
      final c = criar();
      final motor = c.read(motorProvider);
      final cad = c.read(cadastrosProvider);
      final alertas = c.read(alertasProvider);
      final mov = motor.movimentos.first;
      final ev = eventoDoMovimento(mov, cad, motor, mostrarValor: false);
      expect(ev.valor, isNull);

      for (final p in ['Quanto vale o estoque?', 'O que está parado?', 'Resumo do estoque']) {
        final resp = responder(p, cadastros: cad, motor: motor, alertas: alertas, hoje: hoje, verValores: false);
        expect(resp.texto, isNot(contains('R\$')), reason: p);
        for (final l in resp.linhas) {
          expect(l.detalhe, isNot(contains('R\$')), reason: '$p -> ${l.titulo}');
        }
      }
    });

    test('parsearPerfisBanco ignora perfis desconhecidos sem escalar privilégio', () {
      final l = parsearPerfisBanco(['desconhecido', 'superadmin_fake']);
      expect(l, isEmpty);
      final ok = parsearPerfisBanco(['almoxarife', 'desconhecido']);
      expect(ok, [Cargo.almoxarife]);
    });
  });
}
