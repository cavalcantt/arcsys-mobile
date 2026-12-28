import 'package:cadastros/cadastros.dart';
import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:identificacao/identificacao.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'catalogo.dart';

/// Ligações entre módulos que só o app pode fazer, porque ele conhece todos.
/// Os módulos não se importam: um publica, o outro lê, e o app liga os dois.
final List<Override> integracoes = [
  // Equipe e acessos: as telas (do menu) de cada módulo contratado.
  telasDoPortalProvider.overrideWith((ref) {
    final org = ref.watch(organizacaoProvider);
    return [
      for (final m in catalogoModulos.values)
        if (org.contratou(m.id))
          (
            id: m.id,
            nome: m.id.nomePara(org.tipo),
            telas: [
              for (final t in m.todasAsTelas)
                if (t.mostrarNoMenu) t,
            ],
          ),
    ];
  }),
  // As placas abrem as ações que cada módulo contratado oferece.
  acoesPlacaProvider.overrideWith((ref) {
    final org = ref.watch(organizacaoProvider);
    return [
      for (final m in catalogoModulos.values)
        if (org.contratou(m.id)) ...m.acoesPlaca,
    ];
  }),
  // Com login, a placa lida é resolvida no banco (com o filtro que foi cadastrado no portal web).
  abrirPlacaNoBancoProvider.overrideWith((ref) {
    final ativo = ref.watch(bancoAtivoProvider);
    if (!ativo) return null;
    final banco = ref.read(bancoEstoqueProvider);
    void sincronizar() {
      ref.read(placasProvider.notifier).substituir([
        for (final e in banco.etiquetasLidas)
          Placa(
            codigo: e.codigo,
            acao: e.acao,
            local: e.local,
            endereco: e.endereco,
            nome: e.nome,
            categoria: e.categoria,
            familia: e.familia,
            item: e.item,
            nomeDoFiltro: e.nomeDoFiltro,
            ativa: e.ativa,
            criadaEm: e.criadaEm,
            leituras: e.leituras,
            ultimaLeitura: e.ultimaLeitura,
            ultimoLeitor: e.ultimoLeitor,
          ),
      ]);
    }
    banco.aoAtualizarEtiquetas = sincronizar;
    if (banco.etiquetasLidas.isNotEmpty) {
      Future.microtask(sincronizar);
    }
    return banco.abrirEtiqueta;
  }),
  salvarPlacaNoBancoProvider.overrideWith((ref) {
    if (!ref.watch(bancoAtivoProvider)) return null;
    final banco = ref.read(bancoEstoqueProvider);
    return (Placa p) => banco.salvarEtiqueta(
      codigo: p.codigo,
      acao: p.acao,
      local: p.local,
      endereco: p.endereco,
      nome: p.nome,
      categoria: p.categoria,
      familia: p.familia,
      item: p.item,
      ativa: p.ativa,
    );
  }),
  excluirPlacaNoBancoProvider.overrideWith((ref) {
    if (!ref.watch(bancoAtivoProvider)) return null;
    final banco = ref.read(bancoEstoqueProvider);
    return banco.excluirEtiqueta;
  }),
  // Compras recebe do Estoque o que está abaixo do mínimo e quanto pedir.
  necessidadesCompraProvider.overrideWith((ref) {
    final motor = ref.watch(motorProvider);
    final hoje = ref.watch(hojeProvider);
    final cad = ref.watch(cadastrosProvider);
    return [
      for (final i in cad.itens)
        if (motor.sugestaoCompra(i.codigo, hoje: hoje) > 0)
          NecessidadeCompra(
            item: i.codigo,
            quantidade: motor.sugestaoCompra(i.codigo, hoje: hoje),
            saldo: motor.saldoItem(i.codigo),
            minimo: i.minimo,
            motivo: 'Saldo ${Formato.quantidade(motor.saldoItem(i.codigo))}, mínimo ${Formato.quantidade(i.minimo)}',
          ),
    ];
  }),
];
