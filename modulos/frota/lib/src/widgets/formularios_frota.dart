import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/frota.dart';

void avisoFrota(BuildContext context, String texto) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

String erroFrota(Object e) => switch (e) {
  ArgumentError(:final message) => '$message',
  StateError(:final message) => message,
  _ => '$e',
};

double? numeroDigitado(String t) => double.tryParse(t.trim().replaceAll('.', '').replaceAll(',', '.'));

/// Abastecimento: litros, valor, quilometragem e posto. A quilometragem não volta.
Future<void> abrirAbastecimento(BuildContext context, WidgetRef ref, {String? placa}) async {
  final veiculos = ref.read(frotaProvider).veiculos;
  var escolhido = placa ?? veiculos.first.placa;
  final litros = TextEditingController();
  final valor = TextEditingController();
  final km = TextEditingController(text: '${veiculos.firstWhere((v) => v.placa == escolhido).kmAtual}');
  final posto = TextEditingController();
  var cheio = true;

  await mostrarModal<void>(
    context,
    titulo: 'Abastecimento',
    subtitulo: 'Tanque cheio ajuda a calcular o consumo certo',
    conteudo: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: escolhido,
            decoration: const InputDecoration(labelText: 'Veículo'),
            items: [for (final v in veiculos) DropdownMenuItem(value: v.placa, child: Text('${v.nome} · ${v.placa}'))],
            onChanged: (p) => set(() {
              escolhido = p ?? escolhido;
              km.text = '${veiculos.firstWhere((v) => v.placa == escolhido).kmAtual}';
            }),
          ),
          const SizedBox(height: Espaco.g),
          TextField(controller: litros, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Litros')),
          const SizedBox(height: Espaco.g),
          TextField(controller: valor, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Valor pago', prefixText: 'R\$ ')),
          const SizedBox(height: Espaco.g),
          TextField(controller: km, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Quilometragem no painel', suffixText: 'km')),
          const SizedBox(height: Espaco.g),
          TextField(controller: posto, decoration: const InputDecoration(labelText: 'Posto')),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: cheio, title: const Text('Completou o tanque'), onChanged: (v) => set(() => cheio = v)),
        ],
      ),
    ),
    acoes: (ctx) => [
      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
      FilledButton(
        onPressed: () {
          try {
            ref.read(frotaProvider.notifier).registrarAbastecimento(
              placa: escolhido,
              litros: numeroDigitado(litros.text) ?? 0,
              valorTotal: numeroDigitado(valor.text) ?? 0,
              km: int.tryParse(km.text.trim()) ?? 0,
              posto: posto.text,
              tanqueCheio: cheio,
            );
            Navigator.pop(ctx);
            avisoFrota(context, 'Abastecimento registrado.');
          } catch (e) {
            avisoFrota(ctx, erroFrota(e));
          }
        },
        child: const Text('Registrar'),
      ),
    ],
  );
}

/// Ícone do tipo de veículo.
IconData iconeDoTipo(TipoVeiculo t) => switch (t) {
  TipoVeiculo.hatch || TipoVeiculo.seda || TipoVeiculo.suv => Icons.directions_car_outlined,
  TipoVeiculo.picape => Icons.agriculture_outlined,
  TipoVeiculo.furgao || TipoVeiculo.van || TipoVeiculo.funerario => Icons.airport_shuttle_outlined,
  TipoVeiculo.bau => Icons.local_shipping_outlined,
};
