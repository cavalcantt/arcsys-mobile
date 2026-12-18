import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/ordem.dart';

void avisoServicos(BuildContext context, String texto) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

String erroServicos(Object e) => switch (e) {
  ArgumentError(:final message) => '$message',
  StateError(:final message) => message,
  _ => '$e',
};

double? _numero(String t) => double.tryParse(t.trim().replaceAll('.', '').replaceAll(',', '.'));

/// Abrir OS: título, o que está acontecendo, categoria, prioridade e onde.
/// O prazo sai da prioridade e o checklist vem da categoria. [local] vem
/// preenchido quando a pessoa abre pela placa NFC/QR.
Future<void> abrirNovaOrdem(BuildContext context, WidgetRef ref, {String? local}) async {
  final categorias = ref.read(categoriasServicoProvider);
  final titulo = TextEditingController();
  final descricao = TextEditingController();
  final lugar = TextEditingController(text: local);
  final custo = TextEditingController();
  var categoria = categorias.first.codigo;
  var prioridade = Prioridade.normal;
  var filial = 'Araçatuba (central)';
  OrdemServico? criada;

  await mostrarModal<void>(
    context,
    titulo: 'Abrir ordem de serviço',
    subtitulo: 'O prazo sai da prioridade; o checklist vem da categoria',
    conteudo: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: titulo, decoration: const InputDecoration(labelText: 'O problema em uma linha', hintText: 'Ex.: Vazamento no banheiro')),
          const SizedBox(height: Espaco.g),
          TextField(controller: descricao, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'O que está acontecendo', hintText: 'Desde quando, o que já foi tentado')),
          const SizedBox(height: Espaco.g),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: categoria,
            decoration: const InputDecoration(labelText: 'Categoria'),
            items: [for (final c in categorias) DropdownMenuItem(value: c.codigo, child: Text(c.nome))],
            onChanged: (v) => set(() => categoria = v ?? categoria),
          ),
          const SizedBox(height: Espaco.g),
          Text('Prioridade', style: Theme.of(ctx).textTheme.titleSmall),
          const SizedBox(height: Espaco.p),
          Wrap(
            spacing: Espaco.p,
            runSpacing: Espaco.p,
            children: [
              for (final p in Prioridade.values)
                ChoiceChip(label: Text('${p.rotulo} · ${p.horasDePrazo < 48 ? '${p.horasDePrazo} h' : '${p.horasDePrazo ~/ 24} dias'}'), selected: prioridade == p, onSelected: (_) => set(() => prioridade = p)),
            ],
          ),
          const SizedBox(height: Espaco.g),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: filial,
            decoration: const InputDecoration(labelText: 'Unidade'),
            items: [for (final f in const ['Araçatuba (central)', 'Filial 1', 'Filial 2']) DropdownMenuItem(value: f, child: Text(f))],
            onChanged: (v) => set(() => filial = v ?? filial),
          ),
          const SizedBox(height: Espaco.g),
          TextField(controller: lugar, decoration: const InputDecoration(labelText: 'Onde (sala, andar, equipamento)')),
          const SizedBox(height: Espaco.g),
          TextField(
            controller: custo,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Custo previsto (se souber)', prefixText: 'R\$ ', helperText: 'Acima de R\$ 1.500 a OS espera a aprovação do gestor'),
          ),
        ],
      ),
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      FilledButton(
        onPressed: () {
          try {
            criada = ref.read(ordensServicoProvider.notifier).abrir(
              titulo: titulo.text,
              descricao: descricao.text,
              categoria: categoria,
              prioridade: prioridade,
              filial: filial,
              local: lugar.text,
              custoPrevisto: _numero(custo.text) ?? 0,
            );
            Navigator.pop(ctx);
          } catch (e) {
            avisoServicos(ctx, erroServicos(e));
          }
        },
        child: const Text('Abrir a OS'),
      ),
    ],
  );
  if (criada != null && context.mounted) {
    avisoServicos(context, '${criada!.numero} aberta. Prazo: ${Formato.dataHora(criada!.prazo)}.');
    context.go('/servicos/ordem?n=${criada!.numero}');
  }
}

/// Quem vai fazer: funcionário, equipe ou prestador.
Future<void> definirResponsavel(BuildContext context, WidgetRef ref, OrdemServico o) async {
  final nome = TextEditingController(text: o.responsavel?.nome);
  var tipo = o.responsavel?.tipo ?? TipoResponsavel.funcionario;
  await mostrarModal<void>(
    context,
    titulo: 'Quem vai fazer',
    subtitulo: '${o.numero} · ${o.titulo}',
    conteudo: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SeletorCapsulaFluida<TipoResponsavel>(
            itens: const [
              ItemCapsula(valor: TipoResponsavel.funcionario, rotulo: 'Funcionário'),
              ItemCapsula(valor: TipoResponsavel.equipe, rotulo: 'Equipe'),
              ItemCapsula(valor: TipoResponsavel.prestador, rotulo: 'Prestador'),
            ],
            valorSelecionado: tipo,
            aoMudar: (t) => set(() => tipo = t),
          ),
          const SizedBox(height: Espaco.g),
          TextField(controller: nome, decoration: InputDecoration(labelText: tipo == TipoResponsavel.prestador ? 'Prestador de serviço' : 'Nome')),
        ],
      ),
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      FilledButton(
        onPressed: () {
          try {
            ref.read(ordensServicoProvider.notifier).definirResponsavel(o.numero, (tipo: tipo, nome: nome.text.trim()));
            Navigator.pop(ctx);
          } catch (e) {
            avisoServicos(ctx, erroServicos(e));
          }
        },
        child: const Text('Salvar'),
      ),
    ],
  );
}

/// Próximo passo natural da OS (o botão principal da ficha).
EtapaOrdem? proximaEtapa(OrdemServico o) => switch (o.etapa) {
  EtapaOrdem.aberta => EtapaOrdem.programada,
  EtapaOrdem.programada => EtapaOrdem.emExecucao,
  EtapaOrdem.aguardandoMaterial => EtapaOrdem.emExecucao,
  EtapaOrdem.emExecucao => EtapaOrdem.concluida,
  _ => null,
};

/// Move e avisa; se a regra não deixa, mostra o motivo.
void moverOrdem(BuildContext context, WidgetRef ref, OrdemServico o, EtapaOrdem destino) {
  try {
    ref.read(ordensServicoProvider.notifier).mover(o.numero, destino);
    avisoServicos(context, '${o.numero}: ${destino.rotulo.toLowerCase()}.');
  } catch (e) {
    avisoServicos(context, erroServicos(e));
  }
}
