import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/frota.dart';
import '../widgets/formularios_frota.dart';

/// Checklist do motorista (/frota/checklist?placa=STR0E25): botões grandes,
/// quase sem digitar. Saída leva o veículo para "em viagem"; retorno devolve.
class ChecklistTela extends ConsumerStatefulWidget {
  const ChecklistTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Checklist do veículo', texto: 'Antes de sair e ao voltar, confira cada item. Leva menos de um minuto.'),
    PassoAjuda(alvo: 'veiculo', titulo: 'Veículo e quilometragem', texto: 'Escolha o veículo e digite a quilometragem do painel. Ela não pode voltar.'),
    PassoAjuda(alvo: 'itens', titulo: 'Itens', texto: 'Toque no item que não está bom. Ele vira alerta para a frota e você descreve o problema.'),
  ];

  @override
  ConsumerState<ChecklistTela> createState() => _ChecklistTelaState();
}

class _ChecklistTelaState extends ConsumerState<ChecklistTela> {
  String? _placa;
  TipoChecklist _tipo = TipoChecklist.saida;
  final _km = TextEditingController();
  final _observacao = TextEditingController();
  final _problemas = <String>{};

  @override
  void dispose() {
    _km.dispose();
    _observacao.dispose();
    super.dispose();
  }

  void _escolher(Veiculo v) => setState(() {
    _placa = v.placa;
    _km.text = '${v.kmAtual}';
    _tipo = v.situacao == SituacaoVeiculo.emViagem ? TipoChecklist.retorno : TipoChecklist.saida;
  });

  void _enviar() {
    try {
      ref.read(frotaProvider.notifier).registrarChecklist(
        placa: _placa!,
        tipo: _tipo,
        km: int.tryParse(_km.text.trim()) ?? 0,
        itens: [for (final t in itensDoChecklist) (texto: t, conforme: !_problemas.contains(t))],
        observacao: _observacao.text,
      );
      avisoFrota(context, _tipo == TipoChecklist.saida ? 'Boa viagem! Checklist de saída registrado.' : 'Checklist de retorno registrado. Veículo disponível.');
      context.go('/frota');
    } catch (e) {
      avisoFrota(context, erroFrota(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final veiculos = ref.watch(frotaProvider).veiculos.where((v) => v.situacao != SituacaoVeiculo.emManutencao).toList();
    final daRota = GoRouterState.of(context).uri.queryParameters['placa'];
    if (_placa == null && daRota != null) {
      final v = veiculos.where((v) => v.placa == daRota).firstOrNull;
      if (v != null) WidgetsBinding.instance.addPostFrameCallback((_) => _escolher(v));
    }
    final escolhido = veiculos.where((v) => v.placa == _placa).firstOrNull;

    return TelaPadrao(
      titulo: 'Checklist do veículo',
      subtitulo: escolhido == null ? 'Escolha o veículo' : '${_tipo == TipoChecklist.saida ? 'Saída' : 'Retorno'} · ${escolhido.nome}',
      passos: ChecklistTela.passos,
      filhos: [
        AlvoAjuda(
          id: 'veiculo',
          child: Secao(
            titulo: 'Veículo',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final v in veiculos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Espaco.p),
                    child: CartaoItem(
                      inicio: Icon(iconeDoTipo(v.tipo), color: Theme.of(context).colorScheme.primary),
                      titulo: '${v.nome} · ${v.placa}',
                      subtitulo: '${v.situacao.rotulo}${v.motoristaAtual == null ? '' : ' com ${v.motoristaAtual}'} · ${v.kmAtual} km',
                      etiquetas: [if (v.placa == _placa) const Etiqueta('Escolhido', cor: Cores.sucesso)],
                      onTap: () => _escolher(v),
                    ),
                  ),
                if (escolhido != null) ...[
                  const SizedBox(height: Espaco.p),
                  SeletorCapsulaFluida<TipoChecklist>(
                    itens: const [ItemCapsula(valor: TipoChecklist.saida, rotulo: 'Saída', icone: Icons.logout_rounded), ItemCapsula(valor: TipoChecklist.retorno, rotulo: 'Retorno', icone: Icons.login_rounded)],
                    valorSelecionado: _tipo,
                    aoMudar: (t) => setState(() => _tipo = t),
                  ),
                  const SizedBox(height: Espaco.g),
                  TextField(controller: _km, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quilometragem do painel', suffixText: 'km')),
                ],
              ],
            ),
          ),
        ),
        if (escolhido != null)
          AlvoAjuda(
            id: 'itens',
            child: Secao(
              titulo: 'Confira',
              subtitulo: _problemas.isEmpty ? 'Toque no que não estiver bom' : Formato.plural(_problemas.length, 'problema marcado', 'problemas marcados'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final t in itensDoChecklist)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: !_problemas.contains(t),
                      title: Text(t),
                      subtitle: _problemas.contains(t) ? const Text('Com problema', style: TextStyle(color: Cores.perigo)) : null,
                      onChanged: (ok) => setState(() => ok == true ? _problemas.remove(t) : _problemas.add(t)),
                    ),
                  if (_problemas.isNotEmpty) ...[
                    const SizedBox(height: Espaco.p),
                    TextField(controller: _observacao, minLines: 2, maxLines: 3, decoration: const InputDecoration(labelText: 'O que está errado')),
                  ],
                  const SizedBox(height: Espaco.g),
                  FilledButton.icon(onPressed: _enviar, icon: const Icon(Icons.check_rounded, size: 18), label: Text(_tipo == TipoChecklist.saida ? 'Registrar a saída' : 'Registrar o retorno')),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
