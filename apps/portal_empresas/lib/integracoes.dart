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
  abrirPlacaNoBancoProvider.overrideWith((ref) => ref.watch(bancoAtivoProvider) ? ref.read(bancoEstoqueProvider).abrirEtiqueta : null),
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
  // O Financeiro recebe do Estoque os serviços do mês e o custo de material.
  resumoServicosProvider.overrideWith((ref) {
    final kits = ref.watch(kitsProvider);
    final hoje = ref.watch(hojeProvider);
    final ats = ref.watch(atendimentosProvider).where((a) => a.kitBaixado && hoje.difference(a.abertura).inDays < 30).toList();
    return [
      for (final k in kits)
        if (ats.any((a) => a.kit == k.codigo))
          ResumoServico(
            plano: k.nome,
            quantidade: ats.where((a) => a.kit == k.codigo).length,
            receita: ats.where((a) => a.kit == k.codigo).length * k.precoVenda,
            custoMaterial: ats.where((a) => a.kit == k.codigo).fold(0.0, (s, a) => s + a.custoBaixado!),
          ),
    ];
  }),
];
