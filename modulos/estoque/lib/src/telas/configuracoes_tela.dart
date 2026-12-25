import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/configuracao.dart';
import '../widgets/dica_posicao.dart';

/// Configurações do estoque: os nomes que o sistema usa, os prazos dos
/// alertas e os motivos de cada movimento. É o que adapta o mesmo sistema
/// a uma funerária, a um almoxarifado de prefeitura ou a uma loja.
class ConfiguracoesEstoqueTela extends ConsumerStatefulWidget {
  const ConfiguracoesEstoqueTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Configurações do estoque', texto: 'Aqui a organização diz como chama as coisas e como o estoque funciona. Muda os nomes nas telas na hora.'),
    PassoAjuda(
      alvo: 'nomes',
      titulo: 'Nomes',
      texto: 'Ex.: uma empresa de serviços pode usar "Atendimento" e "Kit do serviço"; uma operação industrial pode usar "Ordem" e "Kit de manutenção". Quem não baixa por serviço desliga essa parte.',
    ),
    PassoAjuda(alvo: 'regras', titulo: 'Regras', texto: 'Quantos dias antes de vencer o lote vira alerta, quando um item conta como sem giro e de qual local sai a baixa dos kits.'),
    PassoAjuda(alvo: 'motivos', titulo: 'Motivos', texto: 'As opções que aparecem ao lançar uma saída, um ajuste ou um descarte. Todo movimento fica com o motivo.'),
  ];

  @override
  ConsumerState<ConfiguracoesEstoqueTela> createState() => _ConfiguracoesEstoqueTelaState();
}

class _ConfiguracoesEstoqueTelaState extends ConsumerState<ConfiguracoesEstoqueTela> {
  late ConfiguracaoEstoque _c = ref.read(configuracaoProvider);
  late final _servico = TextEditingController(text: _c.servico);
  late final _servicos = TextEditingController(text: _c.servicos);
  late final _kit = TextEditingController(text: _c.kit);
  late final _kits = TextEditingController(text: _c.kits);

  void _salvar() {
    final e = tentar(() => ref.read(configuracaoProvider.notifier).salvar(_c.copyWith(servico: _servico.text.trim(), servicos: _servicos.text.trim(), kit: _kit.text.trim(), kits: _kits.text.trim())));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e ?? 'Configurações salvas.')));
  }

  Widget _motivos(String titulo, List<String> lista, ValueChanged<List<String>> mudar) {
    final novo = TextEditingController();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(titulo, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Espaco.p),
        Wrap(
          spacing: Espaco.p,
          runSpacing: Espaco.p,
          children: [
            for (final m in lista) InputChip(label: Text(m), onDeleted: lista.length <= 1 ? null : () => mudar([...lista]..remove(m))),
          ],
        ),
        const SizedBox(height: Espaco.p),
        TextField(
          controller: novo,
          decoration: const InputDecoration(labelText: 'Novo motivo (Enter para incluir)', isDense: true),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty && !lista.contains(v.trim())) mudar([...lista, v.trim()]);
          },
        ),
        const SizedBox(height: Espaco.g),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cad = ref.watch(cadastrosProvider);
    final podeEditar = podeFazer(ref.watch(usuarioProvider), PermissaoSistema.editarParametros, ref.watch(permissoesSistemaProvider));
    final locais = cad.locaisAtivos;
    return TelaPadrao(
      titulo: 'Configurações do estoque',
      subtitulo: 'Nomes, prazos e motivos desta organização',
      passos: ConfiguracoesEstoqueTela.passos,
      filhos: [
        if (!podeEditar)
          const Aviso(
            titulo: 'Somente leitura',
            texto: 'Apenas perfis com permissão para editar parâmetros podem alterar as configurações do estoque.',
            cor: Cores.info,
            icone: Icons.lock_outline_rounded,
          ),
        AlvoAjuda(
          id: 'nomes',
          child: Secao(
            titulo: 'Como o sistema chama as coisas',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinhaInterruptor(
                  valor: _c.usaServicos,
                  aoMudar: (v) => setState(() => _c = _c.copyWith(usaServicos: v)),
                  titulo: 'Baixa por serviço (kit)',
                  subtitulo: 'Cada serviço consome uma composição de itens de uma vez',
                ),
                const SizedBox(height: Espaco.p),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _servico,
                        decoration: const InputDecoration(labelText: 'Nome do serviço', hintText: 'Atendimento'),
                      ),
                    ),
                    const SizedBox(width: Espaco.m),
                    Expanded(
                      child: TextField(
                        controller: _servicos,
                        decoration: const InputDecoration(labelText: 'No plural', hintText: 'Atendimentos'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Espaco.g),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _kit,
                        decoration: const InputDecoration(labelText: 'Nome do kit', hintText: 'Kit do plano'),
                      ),
                    ),
                    const SizedBox(width: Espaco.m),
                    Expanded(
                      child: TextField(
                        controller: _kits,
                        decoration: const InputDecoration(labelText: 'No plural', hintText: 'Kits por plano'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        AlvoAjuda(
          id: 'regras',
          child: Secao(
            titulo: 'Regras',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: locais.any((l) => l.codigo == _c.localPadrao) ? _c.localPadrao : null,
                  decoration: const InputDecoration(labelText: 'Local de onde sai a baixa dos kits'),
                  items: [for (final l in locais) DropdownMenuItem(value: l.codigo, child: Text(l.rotulo))],
                  onChanged: (v) => setState(() => _c = _c.copyWith(localPadrao: v)),
                ),
                const SizedBox(height: Espaco.g),
                Text('Avisar validade ${_c.diasAlertaValidade} dias antes', style: Theme.of(context).textTheme.bodyMedium),
                Slider(
                  value: _c.diasAlertaValidade.clamp(7, 120).toDouble(),
                  min: 7,
                  max: 120,
                  divisions: 113,
                  label: '${_c.diasAlertaValidade}',
                  onChanged: (v) => setState(() => _c = _c.copyWith(diasAlertaValidade: v.round())),
                ),
                Text('Sem giro depois de ${_c.diasSemGiro} dias sem saída', style: Theme.of(context).textTheme.bodyMedium),
                Slider(
                  value: _c.diasSemGiro.clamp(15, 180).toDouble(),
                  min: 15,
                  max: 180,
                  divisions: 165,
                  label: '${_c.diasSemGiro}',
                  onChanged: (v) => setState(() => _c = _c.copyWith(diasSemGiro: v.round())),
                ),
                LinhaInterruptor(
                  valor: _c.contagemCega,
                  aoMudar: (v) => setState(() => _c = _c.copyWith(contagemCega: v)),
                  titulo: 'Inventário com contagem cega',
                  subtitulo: 'Quem conta não vê o saldo do sistema',
                ),
                LinhaInterruptor(
                  valor: _c.conferirAposSaida,
                  aoMudar: (v) => setState(() => _c = _c.copyWith(conferirAposSaida: v)),
                  titulo: 'Conferir depois da saída',
                  subtitulo: 'Na placa, depois de tirar, pergunta quantos ficaram (contagem sem parar o estoque)',
                ),
                const SizedBox(height: Espaco.g),
                Text('Regras da prateleira (mapa)', style: Theme.of(context).textTheme.titleSmall),
                Text('Tudo certo (5 volumes) a partir de ${_c.regraVolumes.cheioPctMaximo}% do máximo', style: Theme.of(context).textTheme.bodyMedium),
                Slider(
                  value: _c.regraVolumes.cheioPctMaximo.clamp(30, 100).toDouble(),
                  min: 30,
                  max: 100,
                  divisions: 14,
                  label: '${_c.regraVolumes.cheioPctMaximo}%',
                  onChanged: (v) => setState(() => _c = _c.copyWith(regraVolumes: _c.regraVolumes.copyWith(cheioPctMaximo: v.round()))),
                ),
                Text('Acabando (1 volume) abaixo de ${_c.regraVolumes.atencaoPctMinimo}% do mínimo', style: Theme.of(context).textTheme.bodyMedium),
                Slider(
                  value: _c.regraVolumes.atencaoPctMinimo.clamp(10, 90).toDouble(),
                  min: 10,
                  max: 90,
                  divisions: 16,
                  label: '${_c.regraVolumes.atencaoPctMinimo}%',
                  onChanged: (v) => setState(() => _c = _c.copyWith(regraVolumes: _c.regraVolumes.copyWith(atencaoPctMinimo: v.round()))),
                ),
                Text('Exemplo: item com mínimo 200 e máximo 1000', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                FaixasDoItem(minimo: 200, maximo: 1000, unidade: 'un', regra: _c.regraVolumes),
              ],
            ),
          ),
        ),
        AlvoAjuda(
          id: 'motivos',
          child: Secao(
            titulo: 'Motivos dos movimentos',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _motivos('Saída', _c.motivosSaida, (v) => setState(() => _c = _c.copyWith(motivosSaida: v))),
                _motivos('Ajuste', _c.motivosAjuste, (v) => setState(() => _c = _c.copyWith(motivosAjuste: v))),
                _motivos('Descarte', _c.motivosDescarte, (v) => setState(() => _c = _c.copyWith(motivosDescarte: v))),
              ],
            ),
          ),
        ),
        BarraAcoesLista(
          acoes: [FilledButton.icon(onPressed: podeEditar ? _salvar : null, icon: const Icon(Icons.save_outlined, size: 18), label: const Text('Salvar'))],
        ),
      ],
    );
  }
}
