import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';

import '../dominio/ordem.dart';
import 'demo_servicos.dart';

final categoriasServicoProvider = Provider<List<CategoriaServico>>((ref) => categoriasDemo);

final ordensServicoProvider = NotifierProvider<OrdensNotifier, List<OrdemServico>>(OrdensNotifier.new);

/// Ordens de serviço. Nada se apaga: a OS cancelada continua na lista e todo
/// passo fica no histórico com quem fez e quando.
class OrdensNotifier extends Notifier<List<OrdemServico>> {
  @override
  List<OrdemServico> build() => ordensDemo(ref.read(hojeProvider));

  String get _quem => ref.read(usuarioProvider)?.nome ?? 'Sistema';

  OrdemServico? ordem(String numero) => state.where((o) => o.numero == numero).firstOrNull;

  OrdemServico _achar(String numero) => ordem(numero) ?? (throw StateError('OS $numero não encontrada'));

  void _trocar(String numero, OrdemServico Function(OrdemServico) f) => state = [for (final o in state) o.numero == numero ? f(o) : o];

  RegistroOrdem _registro(String texto, [EtapaOrdem? etapa]) => RegistroOrdem(quando: DateTime.now(), quem: _quem, texto: texto, etapaNova: etapa);

  /// Abre a OS: o prazo sai da prioridade e o checklist vem da categoria.
  /// Acima do limite de custo, nasce esperando a aprovação do gestor.
  OrdemServico abrir({required String titulo, required String descricao, required String categoria, required Prioridade prioridade, required String filial, String? setor, String? local, double custoPrevisto = 0}) {
    if (titulo.trim().length < 5) throw ArgumentError('Escreva um título que diga o problema (ex.: "Vazamento no banheiro").');
    final cat = ref.read(categoriasServicoProvider).where((c) => c.codigo == categoria).firstOrNull ?? (throw ArgumentError('Escolha a categoria do serviço.'));
    final agora = DateTime.now();
    final etapa = RegrasOrdem.precisaDeAprovacao(custoPrevisto) ? EtapaOrdem.aguardandoAprovacao : EtapaOrdem.aberta;
    final nova = OrdemServico(
      numero: RegrasOrdem.proximoNumero(state),
      titulo: titulo.trim(),
      descricao: descricao.trim(),
      categoria: cat.codigo,
      prioridade: prioridade,
      etapa: etapa,
      solicitante: _quem,
      setor: setor ?? '',
      filial: filial,
      abertaEm: agora,
      prazo: RegrasOrdem.prazoPelaPrioridade(agora, prioridade),
      vinculo: (local ?? '').trim().isEmpty ? null : (tipo: TipoVinculo.local, codigo: local!.trim(), descricao: local.trim()),
      custoPrevisto: custoPrevisto,
      checklist: [for (final t in cat.checklistPadrao) (texto: t, feito: false)],
      historico: [_registro('OS aberta', etapa)],
    );
    state = [nova, ...state];
    return nova;
  }

  void mover(String numero, EtapaOrdem destino, {String? motivo}) {
    final o = _achar(numero);
    final erro = RegrasOrdem.motivoParaNaoMover(o, destino);
    if (erro != null) throw StateError(erro);
    if (destino == EtapaOrdem.cancelada && (motivo ?? '').trim().length < 5) throw ArgumentError('Diga por que a OS foi cancelada.');
    final texto = destino == EtapaOrdem.cancelada ? 'Cancelada: ${motivo!.trim()}' : 'Movida para ${destino.rotulo.toLowerCase()}';
    _trocar(numero, (o) => o.copiar(etapa: destino, concluidaEm: destino == EtapaOrdem.concluida ? DateTime.now() : null, historico: [...o.historico, _registro(texto, destino)]));
  }

  void aprovar(String numero) {
    final o = _achar(numero);
    if (o.etapa != EtapaOrdem.aguardandoAprovacao) throw StateError('Esta OS não espera aprovação.');
    _trocar(numero, (o) => o.copiar(etapa: EtapaOrdem.aberta, historico: [...o.historico, _registro('Aprovada pelo gestor', EtapaOrdem.aberta)]));
  }

  void definirResponsavel(String numero, Responsavel responsavel) {
    if (responsavel.nome.trim().length < 3) throw ArgumentError('Informe quem vai fazer o serviço.');
    _trocar(numero, (o) => o.copiar(responsavel: responsavel, historico: [...o.historico, _registro('Responsável: ${responsavel.nome}')]));
  }

  void alternarItem(String numero, int posicao) {
    final o = _achar(numero);
    if (o.etapa.encerrada) throw StateError('A OS já está encerrada.');
    _trocar(numero, (o) => o.copiar(checklist: [for (final (i, item) in o.checklist.indexed) i == posicao ? (texto: item.texto, feito: !item.feito) : item]));
  }

  void avaliar(String numero, int nota) {
    if (nota < 1 || nota > 5) throw ArgumentError('A nota vai de 1 a 5.');
    _trocar(numero, (o) => o.copiar(avaliacao: nota, historico: [...o.historico, _registro('Avaliação: $nota de 5')]));
  }
}
