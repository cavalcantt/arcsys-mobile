import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dominio/codigos.dart';
import '../dominio/integracao.dart';
import '../dominio/modelos.dart';
import 'catalogo_demo.dart';

/// Tudo o que está cadastrado. Hoje vem da demonstração; com o banco, do Supabase.
/// Os cadastros definem a nomenclatura de cada organização: a funerária tem
/// "Urnas", a prefeitura tem "Merenda" e "Material escolar".
class Cadastros {
  const Cadastros({required this.categorias, required this.unidades, required this.itens, required this.fornecedores, required this.locais, required this.setores});

  final List<CategoriaItem> categorias;
  final List<UnidadeMedida> unidades;
  final List<ItemCadastro> itens;
  final List<Fornecedor> fornecedores;
  final List<LocalEstoque> locais;
  final List<Setor> setores;

  static T? _achar<T>(List<T> l, bool Function(T) f) {
    for (final x in l) {
      if (f(x)) return x;
    }
    return null;
  }

  ItemCadastro? item(String codigo) => _achar(itens, (i) => i.codigo == codigo);
  Fornecedor? fornecedor(String codigo) => _achar(fornecedores, (f) => f.codigo == codigo);
  LocalEstoque? local(String codigo) => _achar(locais, (l) => l.codigo == codigo);
  Setor? setor(String codigo) => _achar(setores, (s) => s.codigo == codigo);
  UnidadeMedida? unidade(String sigla) => _achar(unidades, (u) => u.sigla.toLowerCase() == sigla.trim().toLowerCase());
  CategoriaItem? categoria(String prefixo) => _achar(categorias, (c) => c.prefixo == prefixo);

  List<CategoriaItem> get categoriasAtivas => [
    for (final c in categorias)
      if (c.ativo) c,
  ];
  List<UnidadeMedida> get unidadesAtivas => [
    for (final u in unidades)
      if (u.ativo) u,
  ];
  List<LocalEstoque> get locaisAtivos => [
    for (final l in locais)
      if (l.ativo) l,
  ];
  List<Setor> get setoresAtivos => [
    for (final s in setores)
      if (s.ativo) s,
  ];

  Cadastros copyWith({List<CategoriaItem>? categorias, List<UnidadeMedida>? unidades, List<ItemCadastro>? itens, List<Fornecedor>? fornecedores, List<LocalEstoque>? locais, List<Setor>? setores}) =>
      Cadastros(
        categorias: categorias ?? this.categorias,
        unidades: unidades ?? this.unidades,
        itens: itens ?? this.itens,
        fornecedores: fornecedores ?? this.fornecedores,
        locais: locais ?? this.locais,
        setores: setores ?? this.setores,
      );
}

final cadastrosProvider = NotifierProvider<CadastrosNotifier, Cadastros>(CadastrosNotifier.new);

/// Criar, editar e inativar. Nada se apaga: o que já foi usado fica inativo,
/// para o histórico continuar fazendo sentido.
class CadastrosNotifier extends Notifier<Cadastros> {
  /// Troca tudo pelo que veio do banco.
  void substituir(Cadastros c) => state = c;

  @override
  Cadastros build() => const Cadastros(
    categorias: CatalogoDemo.categorias,
    unidades: CatalogoDemo.unidades,
    itens: CatalogoDemo.itens,
    fornecedores: CatalogoDemo.fornecedores,
    locais: CatalogoDemo.locais,
    setores: CatalogoDemo.setores,
  );

  static String _codigo(String c) => c.trim().toUpperCase();

  // Itens

  ({String desc, String? ref, double minimo, double maximo, double custo, String? barras}) _validarCamposItem({
    required String descricao,
    String? referencia,
    required double minimo,
    required double maximo,
    required double custoReferencia,
    String? codigoBarras,
    String? codigoIgnorado,
  }) {
    final desc = RegrasCadastro.padronizarDescricao(descricao);
    if (desc.length < 3) throw ArgumentError('A descrição é obrigatória');
    final ref = referencia == null || referencia.trim().isEmpty ? null : referencia.trim();
    if (ref != null && state.itens.any((i) => i.codigo != codigoIgnorado && i.referencia == ref)) throw ArgumentError('O código de referência $ref já está em outro item');
    if (!minimo.isFinite || minimo < 0) throw ArgumentError('O estoque mínimo não pode ser negativo');
    if (!maximo.isFinite || maximo < 0) throw ArgumentError('O estoque máximo não pode ser negativo');
    if (!custoReferencia.isFinite || custoReferencia < 0) throw ArgumentError('O custo de referência não pode ser negativo');
    if (maximo > 0 && minimo > maximo) throw ArgumentError('O mínimo não pode ser maior que o máximo');
    final barras = codigoBarras == null || codigoBarras.trim().isEmpty ? null : codigoBarras.trim();
    if (barras != null && state.itens.any((i) => i.codigo != codigoIgnorado && i.codigoBarras == barras)) throw ArgumentError('Este código de barras já está em outro item');
    return (desc: desc, ref: ref, minimo: minimo, maximo: maximo, custo: custoReferencia, barras: barras);
  }

  /// Cadastra um item novo com o próximo código sequencial. [referencia] é o
  /// código que a empresa já usava (não pode repetir). A descrição é
  /// padronizada. Devolve o item como ficou.
  ItemCadastro cadastrarItem({
    required String descricao,
    required CategoriaItem categoria,
    required String unidade,
    String? referencia,
    ControleItem controle = ControleItem.quantidade,
    double custoReferencia = 0,
    double minimo = 0,
    double maximo = 0,
    List<String> fornecedores = const [],
    String? codigoBarras,
    String? observacao,
  }) {
    final v = _validarCamposItem(descricao: descricao, referencia: referencia, minimo: minimo, maximo: maximo, custoReferencia: custoReferencia, codigoBarras: codigoBarras);
    final cod = RegrasCadastro.proximoCodigo(state.itens);
    final item = ItemCadastro(
      codigo: cod,
      descricao: v.desc,
      categoria: categoria,
      unidade: unidade,
      controle: controle,
      custoReferencia: v.custo,
      minimo: v.minimo,
      maximo: v.maximo,
      fornecedores: fornecedores,
      codigoBarras: v.barras,
      observacao: observacao,
      referencia: v.ref,
    );
    state = state.copyWith(itens: [...state.itens, item]);
    return item;
  }

  void atualizarItem(ItemCadastro novo) {
    final v = _validarCamposItem(
      descricao: novo.descricao,
      referencia: novo.referencia,
      minimo: novo.minimo,
      maximo: novo.maximo,
      custoReferencia: novo.custoReferencia,
      codigoBarras: novo.codigoBarras,
      codigoIgnorado: novo.codigo,
    );
    final x = ItemCadastro(
      codigo: novo.codigo,
      descricao: v.desc,
      categoria: novo.categoria,
      unidade: novo.unidade,
      controle: novo.controle,
      custoReferencia: v.custo,
      minimo: v.minimo,
      maximo: v.maximo,
      fornecedores: novo.fornecedores,
      codigoBarras: v.barras,
      observacao: novo.observacao,
      referencia: v.ref,
      ativo: novo.ativo,
      familia: novo.familia,
      forma: novo.forma,
    );
    state = state.copyWith(itens: [for (final i in state.itens) i.codigo == novo.codigo ? x : i]);
  }

  void alternarItem(String codigo) => state = state.copyWith(itens: [for (final i in state.itens) i.codigo == codigo ? i.copyWith(ativo: !i.ativo) : i]);

  // Categorias

  void salvarCategoria(CategoriaItem c, {bool nova = false}) {
    final prefixo = _codigo(c.prefixo);
    if (!RegExp(r'^[A-Z0-9]{2,5}$').hasMatch(prefixo)) throw ArgumentError('O prefixo tem de 2 a 5 letras ou números (ex.: URN, MAT)');
    if (c.nome.trim().isEmpty) throw ArgumentError('Dê um nome à categoria');
    if (nova && state.categoria(prefixo) != null) throw ArgumentError('Já existe a categoria $prefixo');
    final cat = CategoriaItem(prefixo: prefixo, nome: c.nome.trim(), icone: c.icone, descricao: c.descricao, ativo: c.ativo, forma: c.forma, patrimonial: c.patrimonial);
    state = state.copyWith(
      categorias: nova ? [...state.categorias, cat] : [for (final x in state.categorias) x.prefixo == prefixo ? cat : x],
      itens: [for (final i in state.itens) i.categoria.prefixo == prefixo ? i.copyWith(categoria: cat) : i],
    );
  }

  // Unidades

  void salvarUnidade(UnidadeMedida u, {bool nova = false}) {
    final sigla = u.sigla.trim();
    final nome = u.nome.trim();
    if (sigla.isEmpty || nome.isEmpty) throw ArgumentError('Sigla e nome são obrigatórios');
    if (nova && state.unidade(sigla) != null) throw ArgumentError('Já existe a unidade $sigla');
    final x = UnidadeMedida(sigla: sigla, nome: nome, fracionada: u.fracionada, ativo: u.ativo);
    state = state.copyWith(unidades: nova ? [...state.unidades, x] : [for (final y in state.unidades) y.sigla.toLowerCase() == sigla.toLowerCase() ? x : y]);
  }

  // Locais

  void salvarLocal(LocalEstoque l, {bool nova = false}) {
    final cod = _codigo(l.codigo);
    if (!RegExp(r'^[A-Z0-9]{2,6}$').hasMatch(cod)) throw ArgumentError('O código do local tem de 2 a 6 letras ou números');
    if (l.nome.trim().isEmpty) throw ArgumentError('Dê um nome ao local');
    if (nova && state.local(cod) != null) throw ArgumentError('Já existe o local $cod');
    if (l.niveis < 0 || l.niveis > 12) throw ArgumentError('Os níveis vão de 0 a 12');
    final x = LocalEstoque(codigo: cod, nome: l.nome.trim(), tipo: l.tipo, corredores: l.corredores, niveis: l.niveis, ativo: l.ativo, categorias: l.categorias, filial: l.filial);
    state = state.copyWith(locais: nova ? [...state.locais, x] : [for (final y in state.locais) y.codigo == cod ? x : y]);
  }

  // Setores

  void salvarSetor(Setor s, {bool nova = false}) {
    final cod = _codigo(s.codigo);
    if (cod.length < 2) throw ArgumentError('O código do setor tem pelo menos 2 letras');
    if (s.nome.trim().isEmpty) throw ArgumentError('Dê um nome ao setor');
    if (nova && state.setor(cod) != null) throw ArgumentError('Já existe o setor $cod');
    final x = Setor(codigo: cod, nome: s.nome.trim(), responsavel: s.responsavel, ativo: s.ativo);
    state = state.copyWith(setores: nova ? [...state.setores, x] : [for (final y in state.setores) y.codigo == cod ? x : y]);
  }

  // Fornecedores

  void _validarFornecedor(Fornecedor f, {String? codigoIgnorado}) {
    if (f.nomeFantasia.trim().isEmpty && f.razaoSocial.trim().isEmpty) throw ArgumentError('Informe o nome fantasia ou a razão social');
    if (!RegrasCadastro.cnpjValido(f.cnpj)) throw ArgumentError('CNPJ inválido');
    final digitos = f.cnpj.replaceAll(RegExp(r'\D'), '');
    if (state.fornecedores.any((x) => x.codigo != codigoIgnorado && x.cnpj.replaceAll(RegExp(r'\D'), '') == digitos)) throw ArgumentError('Fornecedor já cadastrado');
    if (f.prazoEntregaDias < 0) throw ArgumentError('O prazo de entrega não pode ser negativo');
  }

  Fornecedor cadastrarFornecedor(Fornecedor f) {
    if (state.fornecedores.any((x) => x.codigo == f.codigo)) throw ArgumentError('Já existe um fornecedor com o código ${f.codigo}');
    _validarFornecedor(f);
    state = state.copyWith(fornecedores: [...state.fornecedores, f]);
    return f;
  }

  void atualizarFornecedor(Fornecedor f) {
    _validarFornecedor(f, codigoIgnorado: f.codigo);
    state = state.copyWith(fornecedores: [for (final x in state.fornecedores) x.codigo == f.codigo ? f : x]);
  }

  String proximoCodigoFornecedor() {
    var maior = 0;
    for (final f in state.fornecedores) {
      final n = int.tryParse(f.codigo.replaceAll(RegExp(r'\D'), '')) ?? 0;
      if (n > maior) maior = n;
    }
    return 'F${(maior + 1).toString().padLeft(3, '0')}';
  }
}

/// Eventos entre módulos (mais novo no fim).
final integracaoProvider = NotifierProvider<IntegracaoNotifier, List<EventoIntegracao>>(IntegracaoNotifier.new);

class IntegracaoNotifier extends Notifier<List<EventoIntegracao>> {
  @override
  List<EventoIntegracao> build() => const [];

  void publicar(EventoIntegracao e) => state = [...state, e];
}

/// Sugestões de compra do estoque. Vazio por padrão; o app liga ao módulo de
/// Estoque (`overrideWith`) quando os dois estão contratados.
final necessidadesCompraProvider = Provider<List<NecessidadeCompra>>((ref) => const []);

/// Serviços do mês por plano. Vazio por padrão; o app liga ao Estoque.
final resumoServicosProvider = Provider<List<ResumoServico>>((ref) => const []);

/// Folha do mês. Nulo por padrão; o app liga ao RH quando ele estiver contratado.
final resumoFolhaProvider = Provider<ResumoFolha?>((ref) => null);

/// Avisos entre os times (mais novo primeiro). Com o banco, viram também
/// notificação no celular e e-mail.
final notificacoesProvider = NotifierProvider<NotificacoesNotifier, List<Notificacao>>(NotificacoesNotifier.new);

class NotificacoesNotifier extends Notifier<List<Notificacao>> {
  var _seq = 0;

  @override
  List<Notificacao> build() => const [];

  /// Publica o aviso. Não repete o mesmo aviso ainda não lido (ex.: o mesmo
  /// item abaixo do mínimo a cada saída).
  void avisar({required TipoNotificacao tipo, required String titulo, required String texto, required String paraModulo, String? rota}) {
    if (state.any((n) => !n.lida && n.titulo == titulo && n.paraModulo == paraModulo)) return;
    state = [Notificacao(id: 'N${++_seq}', tipo: tipo, titulo: titulo, texto: texto, quando: DateTime.now(), paraModulo: paraModulo, rota: rota), ...state];
  }

  void marcarLida(String id) => state = [for (final n in state) n.id == id ? n.lidaAgora() : n];

  void marcarTodas(Set<String> modulos) => state = [for (final n in state) modulos.contains(n.paraModulo) ? n.lidaAgora() : n];
}
