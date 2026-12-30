import 'dart:async';

import 'package:cadastros/cadastros.dart';
import 'package:compras/compras.dart';
import 'package:equipe/equipe.dart';
import 'package:estoque/estoque.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import 'catalogo.dart';
import 'entrar_formulario.dart';

/// Módulos liberados por padrão para cada cargo quando o login vem do banco
/// (evita depender da lista `equipeDemo` antes de `BancoNucleo` concluir a carga).
Set<ModuloId> modulosPadraoDoCargo(Cargo cargo) => switch (cargo) {
  Cargo.diretoria || Cargo.gerente || Cargo.administrador => {ModuloId.almoxarifado, ModuloId.identificacao, ModuloId.compras, ModuloId.equipe},
  Cargo.comprador => {ModuloId.compras, ModuloId.almoxarifado},
  Cargo.analistaFinanceiro => {ModuloId.compras, ModuloId.almoxarifado},
  Cargo.almoxarife => {ModuloId.almoxarifado, ModuloId.identificacao},
  Cargo.operacional || Cargo.tecnicoManutencao || Cargo.motorista => {ModuloId.almoxarifado, ModuloId.identificacao},
  Cargo.analistaRh => {ModuloId.almoxarifado},
  _ => {ModuloId.almoxarifado},
};

/// Encerra a sessão com segurança: aguarda o signOut no banco antes de limpar o usuário e permissões.
Future<void> sairDaSessao(WidgetRef ref) async {
  ref.read(visaoCelularOverrideProvider.notifier).definir(null);
  ref.read(filialAtivaProvider.notifier).definir(null);
  if (ref.read(bancoNucleoAtivoProvider)) ref.read(bancoNucleoProvider).desligar();
  if (ref.read(bancoComprasAtivoProvider)) ref.read(bancoComprasProvider).desligar();
  if (ref.read(bancoAtivoProvider)) await ref.read(bancoEstoqueProvider).sair();
  ref.invalidate(profissionaisProvider);
  ref.invalidate(empresaEditadaProvider);
  ref.invalidate(permissoesSistemaProvider);
  ref.invalidate(regrasCargoProvider);
  ref.invalidate(notificacoesProvider);
  ref.read(usuarioProvider.notifier).sair();
}

/// Usuário da sessão a partir do cadastro (cargo, regras do cargo e exceções da pessoa).
Usuario usuarioDoProfissional(WidgetRef ref, Profissional p) {
  final telas = [for (final g in ref.read(telasDoPortalProvider)) ...g.telas];
  return RegrasAcesso.usuarioDe(p, telas, ref.read(regrasCargoProvider));
}

/// Usuário da sessão a partir do funcionário do banco: aplica contrato,
/// permissões, regras por tela e exceções individuais vindas do Supabase.
Usuario usuarioDoBanco(WidgetRef ref, SessaoBanco f) {
  final org = ref.read(organizacaoProvider);
  final contratados = f.contratados.intersection(catalogoModulos.keys.toSet());
  ref.read(empresaEditadaProvider.notifier).salvar(
    org.copyWith(nome: f.nomeGrupo, tirarLogo: f.grupo != 1, modulosContratados: contratados),
    gravarNoBanco: false,
  );
  ref.read(permissoesSistemaProvider.notifier).substituir(f.permissoes);
  ref.read(regrasCargoProvider.notifier).substituir(f.regrasTelas);

  // Só inicia BancoNucleo se o usuário tiver perfil de gestão/acesso à equipe.
  final perfil = perfilDoCargo(f.cargo, permissoes: f.permissoes);
  if (contratados.contains(ModuloId.equipe) && perfil == PerfilCelular.gestao) {
    unawaited(ref.read(bancoNucleoProvider).iniciar(f.grupo, contratados: contratados));
  }
  if (contratados.contains(ModuloId.compras)) {
    unawaited(ref.read(bancoComprasProvider).iniciar(f.grupo));
  }

  final telas = [for (final g in ref.read(telasDoPortalProvider)) ...g.telas];
  final extras = <String>{...f.telasExtras};
  final ocultas = <String>{...f.telasOcultas};
  for (final t in telas) {
    if (extras.contains(t.caminho) || ocultas.contains(t.caminho)) continue;
    final regra = f.regrasTelas[t.caminho];
    if (regra != null) {
      if (regra.contains(f.cargo)) {
        extras.add(t.caminho);
      } else {
        ocultas.add(t.caminho);
      }
    }
  }

  final baseModulos = <ModuloId>{...modulosPadraoDoCargo(f.cargo)};
  // Se houver exceção individual liberando tela de outro módulo contratado, inclui o módulo.
  for (final m in catalogoModulos.values) {
    if (m.todasAsTelas.any((t) => extras.contains(t.caminho))) baseModulos.add(m.id);
  }
  final modulos = contratados.intersection(baseModulos);

  return Usuario(
    nome: f.nome,
    cargo: f.cargo,
    modulos: modulos.isEmpty ? contratados : modulos,
    telasExtras: extras,
    telasOcultas: ocultas,
  );
}

/// Os dois acessos do app em modo demonstração: um de gestão e um de operação.
List<Profissional> acessosDoApp(List<Profissional> todos) {
  final ativos = todos.where((p) => p.ativo);
  final admin = ativos.where((p) => perfilDoCargo(p.cargo) == PerfilCelular.gestao);
  final operacao = ativos.where((p) => perfilDoCargo(p.cargo) == PerfilCelular.operacao);
  return [
    ?admin.where((p) => p.codigo == '1').firstOrNull ?? admin.firstOrNull,
    ?operacao.where((p) => p.cargo == Cargo.operacional).firstOrNull ?? operacao.firstOrNull,
  ];
}

/// Entrada do portal das empresas: tela limpa, responsiva ao teclado e sem
/// cortar e-mail ou senha no celular.
class EntrarTela extends ConsumerWidget {
  const EntrarTela({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final org = ref.watch(organizacaoProvider);
    final t = Theme.of(context).textTheme;
    final cor = Theme.of(context).colorScheme.primary;
    final largura = MediaQuery.sizeOf(context).width;
    final largo = largura >= 900;
    final compacto = largura < 520;

    final cartao = Superficie(
      padding: EdgeInsets.all(compacto ? 20 : Espaco.xg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              MarcaEmpresa(nome: org.nome, logo: org.logo, asset: org.brasao, altura: 34, largura: org.temMarca ? 60 : 34),
              const SizedBox(width: Espaco.p),
              const Pulso(cor: Cores.sucesso, tamanho: 7),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Acesso corporativo',
                  style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: cor),
                ),
              ),
            ],
          ),
          const SizedBox(height: Espaco.m),
          Text('ArcSys Mobile', style: t.headlineSmall),
          Text('Gestão de estoque e compras', style: t.bodyMedium?.copyWith(color: Cores.textoSuave)),
          const SizedBox(height: 2),
          Text('A visão de gestão ou operação abre automaticamente pelo login.', style: t.bodySmall?.copyWith(color: Cores.textoFraco)),
          const SizedBox(height: Espaco.g),
          const EntrarComSenha(),
          if (kDebugMode || Uri.base.queryParameters.containsKey('demo')) ...[
            const SizedBox(height: Espaco.gg),
            Text('AMBIENTE DE DEMONSTRAÇÃO', style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1)),
            const SizedBox(height: Espaco.p),
            for (final p in acessosDoApp(ref.watch(profissionaisProvider)))
              Padding(
                padding: const EdgeInsets.only(bottom: Espaco.m),
                child: Superficie(
                  padding: const EdgeInsets.all(Espaco.m + 2),
                  raio: Raio.m,
                  onTap: () => ref.read(usuarioProvider.notifier).entrar(usuarioDoProfissional(ref, p)),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [Color.lerp(cor, Colors.white, .28)!, cor]),
                          borderRadius: BorderRadius.circular(Raio.m),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          Usuario(nome: p.nome, cargo: p.cargo, modulos: const {}).iniciais,
                          style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: Espaco.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.nome, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                            Text('${p.cargo.rotulo} · ${perfilDoCargo(p.cargo).rotulo}', style: t.bodySmall),
                          ],
                        ),
                      ),
                      const Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );

    final vitrine = Entrada(
      child: Padding(
        padding: const EdgeInsets.all(Espaco.g),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Emblema3D(assetNome: 'modulo_almoxarifado.png', iconeFallback: Icons.inventory_2_rounded, tamanho: 96),
            const SizedBox(height: Espaco.gg),
            Text('Cada item com código,\ncada saída com motivo', style: t.headlineSmall?.copyWith(fontSize: 28, height: 1.18)),
            const SizedBox(height: Espaco.m),
            Text(
              'O estoque dá baixa no kit de cada serviço, avisa o que vence e o que está acabando, e o setor de compras recebe a sugestão do que pedir.',
              style: t.bodyMedium?.copyWith(color: Cores.textoSuave),
            ),
            const SizedBox(height: Espaco.gg),
            Wrap(
              spacing: Espaco.p,
              runSpacing: Espaco.p,
              children: [for (final m in catalogoModulos.keys) Etiqueta(m.nomePara(org.tipo), icone: m.icone, cor: org.contratou(m) ? cor : Cores.textoFraco)],
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: true,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: FundoAmbiente(
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.symmetric(horizontal: compacto ? Espaco.g : Espaco.gg, vertical: compacto ? Espaco.g : Espaco.gg),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (constraints.maxHeight - (compacto ? Espaco.g * 2 : Espaco.gg * 2)).clamp(0, double.infinity)),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: largo ? 1040 : 460),
                      child: largo
                          ? Row(
                              children: [
                                Expanded(flex: 11, child: vitrine),
                                const SizedBox(width: Espaco.xg),
                                Expanded(flex: 9, child: cartao),
                              ],
                            )
                          : cartao,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
