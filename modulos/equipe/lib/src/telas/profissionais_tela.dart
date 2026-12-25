import 'package:cadastros/cadastros.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nucleo/nucleo.dart';
import 'package:nucleo_ui/nucleo_ui.dart';

import '../dados/providers.dart';
import '../dominio/equipe.dart';
import 'formulario_profissional.dart';

/// Profissionais: quem trabalha na empresa, o cargo, o setor e o que cada um
/// vê. O cargo traz o acesso padrão; a pessoa pode ter exceções.
class ProfissionaisTela extends ConsumerStatefulWidget {
  const ProfissionaisTela({super.key});

  static const passos = [
    PassoAjuda(titulo: 'Profissionais', texto: 'Todas as pessoas que usam o sistema. O cargo define o que cada uma vê; dá para abrir ou esconder telas só para uma pessoa.'),
    PassoAjuda(alvo: 'novo', titulo: 'Novo profissional', texto: 'Nome, cargo, setor e os módulos que abre. No fim do cadastro aparece o que ela vai ver, já no padrão do cargo.'),
    PassoAjuda(alvo: 'lista', titulo: 'Exceções', texto: 'Quem tem alguma tela liberada ou escondida fora do padrão do cargo aparece com a etiqueta "acesso próprio".'),
  ];

  @override
  ConsumerState<ProfissionaisTela> createState() => _ProfissionaisTelaState();
}

class _ProfissionaisTelaState extends ConsumerState<ProfissionaisTela> {
  String _busca = '';
  int _rapido = 0;

  @override
  Widget build(BuildContext context) {
    final todos = ref.watch(profissionaisProvider);
    final cad = ref.watch(cadastrosProvider);
    final org = ref.watch(organizacaoProvider);
    final q = RegrasCadastro.normalizar(_busca.trim());
    final lista = [
      for (final p in todos)
        if ((_rapido == 0 || (_rapido == 1 ? p.ativo : !p.ativo)) && (q.isEmpty || RegrasCadastro.normalizar('${p.nome} ${p.cargo.rotulo} ${p.cpf ?? ''}').contains(q))) p,
    ];
    String setor(Profissional p) => cad.setor(p.setor ?? '')?.nome ?? 'Sem setor';
    final comExcecao = todos.where((p) => p.telasExtras.isNotEmpty || p.telasOcultas.isNotEmpty).length;

    return TelaPadrao(
      titulo: 'Profissionais',
      subtitulo: 'Quem usa o sistema, o cargo e o que cada um vê',
      passos: ProfissionaisTela.passos,
      filhos: [
        Grade(
          maxColunas: 3,
          larguraMinima: 220,
          filhos: [
            CartaoIndicador(rotulo: 'Ativos', valor: '${todos.where((p) => p.ativo).length}', icone: Icons.groups_outlined, detalhe: 'de ${todos.length} cadastrados'),
            CartaoIndicador(rotulo: 'Cargos em uso', valor: '${todos.map((p) => p.cargo).toSet().length}', icone: Icons.badge_outlined, detalhe: 'Cada cargo tem um acesso padrão'),
            CartaoIndicador(rotulo: 'Com acesso próprio', valor: '$comExcecao', icone: Icons.tune_rounded, detalhe: 'Telas fora do padrão do cargo'),
          ],
        ),
        AlvoAjuda(
          id: 'lista',
          child: VisaoDados<Profissional>(
            titulo: 'Equipe',
            itens: lista,
            chaveItem: (p) => p.codigo,
            rotuloContagem: 'profissionais',
            filtros: (seletor) => BarraFiltros(
              dica: 'Buscar nome, cargo ou CPF',
              aoBuscar: (v) => setState(() => _busca = v),
              rapidos: const [FiltroRapido('Todos'), FiltroRapido('Ativos'), FiltroRapido('Inativos')],
              rapidoAtual: _rapido,
              aoMudarRapido: (v) => setState(() => _rapido = v),
              direita: seletor,
            ),
            acoes: [
              AlvoAjuda(
                id: 'novo',
                child: FilledButton.icon(onPressed: () => abrirProfissional(context, ref), icon: const Icon(Icons.person_add_alt_1_rounded, size: 18), label: const Text('Novo profissional')),
              ),
            ],
            aoTocarItem: (p) => abrirProfissional(context, ref, editar: p),
            colunas: [
              ColunaGrade(chave: 'cod', titulo: 'Nº', texto: (p) => p.codigo, largura: 60),
              ColunaGrade(chave: 'nome', titulo: 'Nome', texto: (p) => p.nome, largura: 220),
              ColunaGrade(chave: 'cargo', titulo: 'Cargo', texto: (p) => p.cargo.rotulo, largura: 180, agrupavel: true),
              ColunaGrade(chave: 'setor', titulo: 'Setor', texto: setor, largura: 180, agrupavel: true),
              ColunaGrade(chave: 'modulos', titulo: 'Módulos', texto: (p) => [for (final m in p.modulos) m.nomePara(org.tipo)].join(', '), largura: 260),
              ColunaGrade(chave: 'ativo', titulo: 'Situação', texto: (p) => p.ativo ? 'Ativo' : 'Inativo', largura: 100, agrupavel: true),
            ],
            construtorCartoes: (context, itens) => itens.isEmpty
                ? const EstadoVazio(titulo: 'Ninguém encontrado', texto: 'Mude a busca ou cadastre um profissional.', icone: Icons.groups_outlined)
                : ListaCartoes<Profissional>(
                    itens: itens,
                    cartao: (p) => CartaoItem(
                      inicio: CircleAvatar(
                        backgroundColor: p.ativo ? Theme.of(context).colorScheme.primary.withValues(alpha: .12) : Cores.fundo,
                        child: Text(
                          _iniciais(p.nome),
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ativo ? Theme.of(context).colorScheme.primary : Cores.textoFraco),
                        ),
                      ),
                      titulo: p.nome,
                      subtitulo: '${p.cargo.rotulo} · ${setor(p)}',
                      etiquetas: [
                        for (final m in p.modulos) Etiqueta(m.nomePara(org.tipo), icone: m.icone, cor: Cores.textoSuave),
                        if (p.telasExtras.isNotEmpty || p.telasOcultas.isNotEmpty) const Etiqueta('acesso próprio', icone: Icons.tune_rounded, cor: Cores.alerta),
                        if (!p.ativo) const Etiqueta('inativo', cor: Cores.textoFraco),
                      ],
                      onTap: () => abrirProfissional(context, ref, editar: p),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  static String _iniciais(String nome) {
    final limpo = nome.trim();
    if (limpo.isEmpty) return '?';
    final partes = limpo.split(RegExp(r'\s+'));
    return partes.length == 1 ? partes.first[0].toUpperCase() : (partes.first[0] + partes.last[0]).toUpperCase();
  }
}
