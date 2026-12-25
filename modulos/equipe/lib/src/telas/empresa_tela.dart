import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';

/// Dados da empresa: logo, nome, razão social, CNPJ e contatos. O logo e o
/// nome aparecem no menu, na tela de entrada, nas placas e nas cotações.
class EmpresaTela extends ConsumerStatefulWidget {
  const EmpresaTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Dados da empresa', texto: 'O cadastro da empresa: o logo e o nome aparecem no menu, na entrada, nas placas e nas mensagens de cotação.'),
    PassoAjuda(alvo: 'logo', titulo: 'Logo', texto: 'Envie a imagem do logo (PNG ou JPG, de preferência com fundo transparente). Ela troca na hora em todo o sistema.'),
    PassoAjuda(alvo: 'dados', titulo: 'Dados', texto: 'Razão social, CNPJ, telefone, e-mail e endereço. Clique em Salvar para valer em todo o sistema.'),
  ];

  /// CNPJ com os dois dígitos verificadores certos (vazio também vale).
  static bool cnpjValido(String texto) => _EmpresaTelaState.cnpjValido(texto);

  @override
  ConsumerState<EmpresaTela> createState() => _EmpresaTelaState();
}

class _EmpresaTelaState extends ConsumerState<EmpresaTela> {
  late final Organizacao _inicial = ref.read(organizacaoProvider);
  late final _nome = TextEditingController(text: _inicial.nome);
  late final _razao = TextEditingController(text: _inicial.razaoSocial);
  late final _cnpj = TextEditingController(text: _inicial.cnpj);
  late final _ramo = TextEditingController(text: _inicial.ramo);
  late final _telefone = TextEditingController(text: _inicial.telefone);
  late final _email = TextEditingController(text: _inicial.email);
  late final _endereco = TextEditingController(text: _inicial.endereco);
  late final _cidade = TextEditingController(text: _inicial.cidade);
  late final _uf = TextEditingController(text: _inicial.uf);
  late Uint8List? _logo = _inicial.logo;
  late bool _semLogo = !_inicial.temMarca;
  bool _alterado = false;
  String? _erroCnpj;

  @override
  void dispose() {
    for (final c in [_nome, _razao, _cnpj, _ramo, _telefone, _email, _endereco, _cidade, _uf]) {
      c.dispose();
    }
    super.dispose();
  }

  void _mudou() => setState(() {
    _alterado = true;
    _erroCnpj = null;
  });

  Future<void> _escolherLogo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 92);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    setState(() {
      _logo = bytes;
      _semLogo = false;
      _alterado = true;
    });
  }

  void _tirarLogo() => setState(() {
    _logo = null;
    _semLogo = true;
    _alterado = true;
  });

  static String _digitos(String s) => s.replaceAll(RegExp(r'\D'), '');

  /// CNPJ com os dois dígitos verificadores certos (vazio também vale).
  static bool cnpjValido(String texto) {
    final d = _digitos(texto);
    if (d.isEmpty) return true;
    if (d.length != 14 || RegExp(r'^(\d)\1+$').hasMatch(d)) return false;
    int dv(int n) {
      final pesos = n == 12 ? [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2] : [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];
      var soma = 0;
      for (var i = 0; i < n; i++) {
        soma += int.parse(d[i]) * pesos[i];
      }
      final r = soma % 11;
      return r < 2 ? 0 : 11 - r;
    }

    return dv(12) == int.parse(d[12]) && dv(13) == int.parse(d[13]);
  }

  void _salvar() {
    if (_nome.text.trim().isEmpty) return;
    if (!cnpjValido(_cnpj.text)) {
      setState(() => _erroCnpj = 'CNPJ inválido. Confira os números.');
      return;
    }
    final uf = _uf.text.trim().toUpperCase();
    if (uf.isNotEmpty && !RegExp(r'^[A-Z]{2}$').hasMatch(uf)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UF inválida: use 2 letras (ex.: SP).')));
      return;
    }
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final atual = ref.read(organizacaoProvider);
    final nova = Organizacao(
      nome: _nome.text.trim(),
      uf: v(_uf)?.toUpperCase() ?? atual.uf,
      modulosContratados: atual.modulosContratados,
      corPrincipal: atual.corPrincipal,
      tipo: atual.tipo,
      brasao: _semLogo || _logo != null ? null : atual.brasao,
      logo: _semLogo ? null : _logo,
      cidade: v(_cidade),
      ramo: v(_ramo),
      razaoSocial: v(_razao),
      cnpj: v(_cnpj),
      telefone: v(_telefone),
      email: v(_email),
      endereco: v(_endereco),
    );
    ref.read(empresaEditadaProvider.notifier).salvar(nova);
    setState(() {
      _alterado = false;
      _erroCnpj = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Dados da empresa salvos.')));
  }

  @override
  Widget build(BuildContext context) {
    final org = ref.watch(organizacaoProvider);
    final t = Theme.of(context).textTheme;
    final largo = MediaQuery.sizeOf(context).width >= Quebra.celular;
    Widget campo(TextEditingController c, String rotulo, {String? dica, TextInputType? teclado, String? erro}) => TextField(
      controller: c,
      keyboardType: teclado,
      onChanged: (_) => _mudou(),
      decoration: InputDecoration(labelText: rotulo, hintText: dica, errorText: erro),
    );
    Widget dupla(Widget a, Widget b) => largo
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: Espaco.m),
              Expanded(child: b),
            ],
          )
        : Column(children: [a, const SizedBox(height: Espaco.m), b]);

    final logoAtual = _semLogo ? null : _logo;
    final assetAtual = _semLogo || _logo != null ? null : org.brasao ?? _inicial.brasao;

    return TelaPadrao(
      titulo: 'Dados da empresa',
      subtitulo: 'Logo, nome e contatos que aparecem no sistema',
      passos: EmpresaTela.passos,
      acoes: [
        FilledButton.icon(
          onPressed: _alterado && _nome.text.trim().isNotEmpty ? _salvar : null,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Salvar'),
        ),
      ],
      filhos: [
        AlvoAjuda(
          id: 'logo',
          child: Secao(
            titulo: 'Logo',
            subtitulo: 'PNG ou JPG, de preferência com fundo transparente',
            child: Wrap(
              spacing: Espaco.g,
              runSpacing: Espaco.m,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MarcaEmpresa(nome: _nome.text, logo: logoAtual, asset: assetAtual, cor: org.corPrincipal, altura: 96, largura: 200),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: Espaco.p,
                      runSpacing: Espaco.p,
                      children: [
                        OutlinedButton.icon(onPressed: _escolherLogo, icon: const Icon(Icons.upload_rounded, size: 18), label: Text(logoAtual == null && assetAtual == null ? 'Enviar logo' : 'Trocar logo')),
                        if (logoAtual != null || assetAtual != null)
                          TextButton.icon(onPressed: _tirarLogo, icon: const Icon(Icons.delete_outline_rounded, size: 18), label: const Text('Tirar logo')),
                      ],
                    ),
                    const SizedBox(height: Espaco.p),
                    Text('Aparece no menu, na entrada e nas placas.', style: t.bodySmall),
                  ],
                ),
              ],
            ),
          ),
        ),
        AlvoAjuda(
          id: 'dados',
          child: Secao(
            titulo: 'Dados da empresa',
            subtitulo: 'Usados nas cotações e nos documentos',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                dupla(campo(_nome, 'Nome no sistema'), campo(_razao, 'Razão social')),
                const SizedBox(height: Espaco.m),
                dupla(
                  campo(_cnpj, 'CNPJ', dica: '00.000.000/0000-00', teclado: TextInputType.number, erro: _erroCnpj),
                  campo(_ramo, 'Ramo', dica: 'Ex.: Comércio, serviços, indústria'),
                ),
                const SizedBox(height: Espaco.m),
                dupla(
                  campo(_telefone, 'Telefone', dica: '(11) 0000-0000', teclado: TextInputType.phone),
                  campo(_email, 'E-mail', teclado: TextInputType.emailAddress),
                ),
                const SizedBox(height: Espaco.m),
                campo(_endereco, 'Endereço', dica: 'Rua, número e bairro'),
                const SizedBox(height: Espaco.m),
                Row(
                  children: [
                    Expanded(flex: 3, child: campo(_cidade, 'Cidade')),
                    const SizedBox(width: Espaco.m),
                    Expanded(
                      child: TextField(
                        controller: _uf,
                        maxLength: 2,
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (_) => _mudou(),
                        decoration: const InputDecoration(labelText: 'UF', counterText: ''),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
