import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../tema/tokens.dart';

/// Logo da empresa num quadro branco. Usa, nesta ordem: a imagem enviada no
/// cadastro ([logo]), o arquivo do app ([asset]) ou a inicial do [nome].
class MarcaEmpresa extends StatelessWidget {
  const MarcaEmpresa({super.key, required this.nome, this.logo, this.asset, this.cor, this.altura = 42, this.largura});

  final String nome;
  final Uint8List? logo;
  final String? asset;
  final Color? cor;
  final double altura;

  /// Largura do quadro. Sem ela, o quadro é quadrado sem logo e 1,6 vez a altura com logo.
  final double? largura;

  bool get _temImagem => logo != null || asset != null;

  @override
  Widget build(BuildContext context) {
    final c = cor ?? Theme.of(context).colorScheme.primary;
    if (!_temImagem) {
      return Container(
        width: largura ?? altura,
        height: altura,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Color.lerp(c, Colors.white, .25)!, c]),
          borderRadius: BorderRadius.circular(Raio.m),
        ),
        alignment: Alignment.center,
        child: Text(
          nome.trim().isEmpty ? '?' : nome.trim().substring(0, 1).toUpperCase(),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: altura * .42),
        ),
      );
    }
    final imagem = logo != null ? Image.memory(logo!, fit: BoxFit.contain, gaplessPlayback: true) : Image.asset(asset!, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink());
    return Container(
      width: largura ?? altura * 1.6,
      height: altura,
      padding: EdgeInsets.symmetric(horizontal: altura * .12, vertical: altura * .14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Raio.m),
        border: Border.all(color: Cores.borda),
      ),
      child: Semantics(label: 'Logo de $nome', image: true, child: imagem),
    );
  }
}
