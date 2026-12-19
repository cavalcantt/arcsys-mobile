# Regras para quem mexe neste código (pessoas e IAs)

Vale para o Claude Code, o Antigravity e qualquer dev. Leia antes de mudar algo.

## 1. Estrutura

```
pacotes/nucleo      organização (prefeitura ou empresa), módulos, usuário, permissões (não conhece módulo nenhum)
pacotes/nucleo_ui   design system: tema, componentes, ajuda passo a passo
pacotes/cadastros   cadastros usados por mais de um módulo (itens com código e descrição, fornecedores,
                    locais, setores) e os eventos entre módulos (não conhece módulo nenhum)
modulos/<nome>      um módulo por pasta (educacao, saude, compras...)
apps/<nome>         apps que juntam os módulos (portal_prefeitura, portal_empresas)
docs/               arquitetura, escopo, fluxogramas (Mermaid), tarefas
ferramentas/        scripts (mapa do código etc.)
```

Dentro de cada módulo:

```
lib/<modulo>.dart        a DefinicaoModulo (menu e rotas) e o que o módulo exporta
lib/src/dominio/         modelos e regras de negócio (sem tela)
lib/src/dados/           providers e fontes de dados (demonstração hoje, Supabase depois)
lib/src/telas/           uma tela por arquivo, sempre com TelaPadrao
lib/src/widgets/         peças usadas só neste módulo
```

## 2. Regras (os testes em `apps/portal_prefeitura/test/arquitetura_test.dart` conferem)

1. **Módulo não importa outro módulo.** Só `nucleo`, `nucleo_ui` e `cadastros`. Se dois módulos precisam da mesma coisa, ela sobe para um pacote. Quando um módulo precisa saber o que outro fez, ele lê um evento ou um resumo do `cadastros`, e o app liga os dois (ex.: `apps/portal_empresas/lib/integracoes.dart`).
2. **O núcleo não conhece módulo nenhum.**
3. **Toda tela usa `TelaPadrao` e tem `passos:` (o "Como funciona").** Marque as partes da tela com `AlvoAjuda(id: ...)` e explique cada uma em um passo.
4. **Arquivo com no máximo 450 linhas.** Passou disso, divida por assunto.
5. **Só componentes e tokens do `nucleo_ui`** (`Cores`, `Espaco`, `Raio`, `Superficie`, `CartaoIndicador`, `Secao`, `TabelaDados`, `BarrasHorizontais`, `Rosca`, `Etiqueta`, `Aviso`, `EstadoVazio`). Nada de cor ou espaçamento solto no código.
6. Regra de negócio fica em `dominio/`, nunca dentro do `build` de uma tela.
7. **Nunca colocar chave, senha ou token no repositório.** Chaves entram por `--dart-define`.

## 3. Padrões de design (o que faz o sistema ser melhor que os outros)

### Cartões
- **Cartão simples em vez de grade.** Listas são feitas de `CartaoItem` dentro de `ListaCartoes`. Tabela ou grade (`TabelaDados`) só quando for muito necessário: comparar muitas colunas ou digitar em sequência (lançar notas e chamada).
- **Elevação 1,5 (`Sombras.leve`), sem borda.** Nada de borda colorida, faixa lateral ou fundo chamativo. Visual clean.
- **Mesmo tamanho:** espaço fixo entre os cartões (`Espaco.m` nas listas, `Espaco.g` na grade) e, numa fileira, todos com a altura do maior (a `Grade` já faz).
- **Texto sempre inteiro.** Proibido cortar com "..." (`TextOverflow.ellipsis`): o texto quebra a linha e o cartão cresce. O teste de arquitetura confere.
- **Alerta se explica e pulsa:** o alerta é uma **etiqueta com o nome do problema** ("Sem PEI", "Abaixo da frequência", "Prioridade legal") que pulsa de leve, no **canto superior direito, na mesma linha do título** (`CartaoItem(alerta: (texto: ..., cor: ...), explicacaoAlerta: ...)`). Ao passar o mouse, mostra o motivo. O "Como funciona" da tela explica o que cada alerta quer dizer. **Nunca um ponto colorido sozinho** (ninguém sabe o que ele significa) e nunca borda vermelha.
- **Etiqueta (tag) só para coisa rápida**, no máximo 2 ou 3 por cartão. O resto vai no texto de apoio.

### Movimento
- Tudo entra com animação curta (aparecer subindo, em sequência, 200 a 400 ms): `Entrada` e `EntradaEmSequencia`. A `TelaPadrao` já anima os blocos.
- Ao tocar, o cartão **afunda e volta** (`Toque`); com o mouse, sobe de leve.
- Modal entra subindo com fade. Passos do cadastro deslizam.
- Respeitar "reduzir movimento" do sistema (os componentes já respeitam).

### Onde ficam os botões
- **No topo da tela só o título e o "Como funciona".** Botão que muda dados (Novo, Entrada, Saída, Transferir, Salvar) fica **perto do que ele muda**: logo acima da lista (`BarraAcoesLista` ou `VisaoDados(acoes: ...)`), no canto da seção (`Secao(acao: ...)`) ou no fim do formulário.
- Exceção: botão que só **troca a visualização da página** (ex.: "Ver gráficos" no painel) pode ficar ao lado do "Como funciona".
- **Cartões ou Grade** é o seletor pequeno (`SeletorVisao`), no **canto direito da barra de filtros**: `VisaoDados(filtros: (seletor) => BarraFiltros(..., direita: seletor))`.

### Filtros
- **Toda tela com informação tem a `BarraFiltros`:** busca (**atalho Ctrl K ou /**, Esc limpa) e **período** quando a informação tiver data.
- **No máximo 4 filtros rápidos** (pílulas). Passou disso, vai no **multifiltro** (botão "Filtros").
- **O multifiltro não usa nuvem de tags.** Abre na modal padrão com **um campo por assunto** (`CampoMultiSelecao`, seleção múltipla com pesquisa, como uma LOV: mostra "Todos" ou o que está marcado e, ao tocar, abre a lista com busca, "Marcar todos" e "Limpar"). O período também fica lá dentro. Motivo (leis de Hick e da carga cognitiva): muitas opções soltas cansam e escondem o que a pessoa procura.
- **Botões de filtro na cor do sistema** (`BotaoFiltro`): fundo azul clarinho e texto azul; preenchido de azul quando tem filtro ligado. Nada de botão cinza.

### Modais e botões
- **Toda modal é a `mostrarModal`:** mesmo tamanho em todo o sistema, perto de metade da tela (56% da largura e 76% da altura, entre 560 e 960 px); tela cheia no celular. Proibido `showDialog` direto nos módulos (o teste confere).
- **Na web não existe painel de baixo (bottom sheet):** é sempre a modal padrão. `showModalBottomSheet` é proibido em todo o projeto (o teste confere). Escolha de período: `escolherPeriodo`.
- **Ação rápida é o pop-up de ação** (`mostrarCartaoAcao` + `ConteudoCartaoAcao`): o fundo desfoca e um cartão branco sobe, preso embaixo no celular e no meio no computador, com ilustração 3D, um botão cheio e um suave. Serve para confirmar quantidade (placa NFC, `QuantidadeEmCaixas`), baixar um kit, ver um corredor. Depois de feito, `mostrarSucessoCaixa`. Formulário grande continua na `mostrarModal`.
- **Ilustração de caixa em 3D:** `Caixa3D` (caixa, pilha, palete, esteira), desenhada em tela, em papelão ou na cor da marca. **Rastreio de etapas numa linha só:** `TrilhaPontos`.
- **Botões padronizados pelo tema:** mesma altura (44 px), mesma largura mínima e mesmo raio. Um botão principal (`FilledButton`) por área; os outros `OutlinedButton` ou `TextButton`.
- **Formulário grande vira cadastro em passos** (`mostrarCadastroEmPassos`), com a barra de etapas, a revisão no fim e o **Preenchimento rápido**, que completa com os valores mais comuns para a pessoa só revisar.

### 3D
- Onde der sentido, usar ilustração **3D** (renderizada no Blender ou gerada pelo Antigravity): ícone de cada módulo, tela de boas-vindas, estado vazio, conquistas. Pedidos em `docs/arte/`.
- Mesmo estilo em tudo: 3D suave, cores da plataforma, fundo transparente, luz de cima.

### Ajuda e automação
- **Toda tela ajuda:** o "Como funciona" (passo a passo) e uma **dica do sistema** (`DicaSistema`) quando houver algo a fazer ("12 alunos sem endereço: o mapa não mostra eles").
- As decisões de layout seguem as leis de UX de `docs/LEIS_UX.md`.
- Inspiração visual: `docs/REFERENCIAS_VISUAIS.md` (o que pegar de cada referência e onde usar).
- **Automatizar primeiro:** antes de criar um formulário, pergunte se o sistema consegue fazer sozinho (encaixar vaga, avisar a família, gerar o documento, preencher pelo OCR, sugerir a rota).
- **Relatório sempre com prévia:** nada vai direto para a impressora. Abre a prévia (`RelatorioPrevia`), com a **leitura do relatório** em cima, onde o sistema (e depois a IA) aponta o que importa, e só então Imprimir ou Baixar PDF.
- **Tecnologia que agrega valor, de preferência gratuita:** mapa (OpenStreetMap), QR code, NFC, OCR (ML Kit no celular), reconhecimento facial com consentimento, assinatura gov.br. A lista e onde usar cada uma está em `docs/REQUISITOS_EDITAIS.md`.
- **Limpo:** fundo claro, cartões com elevação leve, uma cor principal (a da prefeitura) e cores de status só para status.

## 4. Padrões de desenvolvimento

- **Linguagem:** código, nomes e comentários em **português** (`Aluno`, `frequenciaDa`, `encaixarAutomaticamente`). Termos técnicos do Flutter ficam como são.
- **Estado:** Riverpod 3 (`Provider`, `NotifierProvider`). **Rotas:** go_router, sempre com o caminho começando pelo módulo (`/educacao/alunos`).
- **Textos para o usuário:** frases curtas e simples, sem reticências, sem jargão. Números no padrão brasileiro com `Formato` (`1.251`, `90,6%`, `26/11/2026`).
- **Layout:** pensar no celular primeiro (`Grade`, `TabelaDados` já se ajustam). Largura máxima de 1320 px no conteúdo.
- **Acessibilidade:** todo botão de ícone tem `tooltip`; cor nunca é a única informação (use também texto ou ícone); contraste mínimo de 4,5:1.
- **Dados de exemplo:** sorteio com semente fixa, para a demonstração ser sempre igual.
- **Commits:** em português, curtos, com prefixo `feat:`, `fix:`, `refactor:`, `docs:` ou `chore:`. Uma ideia por commit.
- **Branches:** `main` sempre funcionando; trabalho em `feat/<assunto>`; o Antigravity em `antigravity/<numero>-<assunto>`.
- **Testes:**
  - regra de negócio nova → teste de unidade (ex.: matrícula automática);
  - tela nova → teste de widget que abre a tela e confere o principal;
  - fluxo importante (entrar, matricular) → teste de integração.

## 5. Skills que usamos

As skills são manuais prontos de "como fazer bem" cada tipo de tarefa. Ficam em
`C:\Users\Cavalcanti\Downloads\cinic_solutions\.claude\skills\` (Claude Code) e
`C:\Users\Cavalcanti\Downloads\cinic_solutions\.agents\skills\` (outros agentes). No Antigravity, peça para ler o `SKILL.md` da skill antes de começar.

| Para | Skill | Quando usar |
|---|---|---|
| **Design e layout** | `ui-ux-pro-max` | Escolher estilo, cores, tipografia, gráficos; revisar se a tela está bonita e fácil |
| | `impeccable` | Revisar e polir uma tela: hierarquia, espaçamento, estados vazios e de erro |
| | `design-taste-frontend` / `frontend-design` | Direção visual moderna, fugir do "cara de template" |
| | **Mobbin** (MCP) | Buscar telas de referência de apps e painéis reais antes de desenhar |
| **Acessibilidade** | `accessibility-review` / `web-design-guidelines` | Conferir contraste, toque, leitor de tela (prefeitura exige) |
| **Flutter** | `flutter-apply-architecture-best-practices` | Organizar camadas (domínio, dados, tela) |
| | `flutter-build-responsive-layout` | Tela que funciona no celular, tablet e computador |
| | `flutter-fix-layout-issues` | Erros de layout (overflow, tamanho infinito) |
| **Testes** | `flutter-add-widget-test` | Teste de uma tela |
| | `flutter-add-integration-test` | Teste de um fluxo inteiro |
| | `dart-run-static-analysis` | `flutter analyze` e `dart fix` |
| | `dart-fix-runtime-errors` | Corrigir erro que só aparece rodando |
| **Revisão de código** | `code-review` / `ponytail-review` | Revisar uma mudança antes de juntar na `main` |
| | `ponytail-audit` | Auditoria do projeto inteiro (bugs, código morto, o que enxugar) |
| | `security-audit` | Segurança antes de publicar |
| **Mapa do código** | `graphify` | Gerar o grafo do código para entender quem usa quem (ver seção 6) |
| **Banco** | `supabase` / `supabase-postgres-best-practices` | Tabelas, RLS, migrações, desempenho |
| **LGPD** | `lgpd-audit` / `lgpd-eca-digital-minors` | Dados de crianças, saúde e cidadãos |

## 6. Obsidian: ver o código e a documentação como mapa

O Obsidian é **gratuito e não precisa de conta**. Ele só abre uma pasta do computador.

1. Instale em https://obsidian.md e escolha **Open folder as vault**, apontando para a pasta `portal_municipal`.
2. Em `docs/` estão a arquitetura, o escopo de cada módulo e os fluxogramas em **Mermaid**. O Obsidian desenha os fluxogramas sozinho, e o GitHub também.
3. **Mapa do código:** rode `bash ferramentas/mapa_codigo.sh obsidian`. Ele gera `graphify-out/obsidian/`, com uma nota por parte do código ligada às notas que ela usa. No Obsidian, abra a **visão de grafo** (Ctrl+G) para navegar.
4. Sem Obsidian, o mesmo mapa sai em `graphify-out/graph.html`, que abre no navegador.

A pasta `graphify-out/` e as configurações pessoais do Obsidian (`.obsidian/workspace*`) ficam fora do git. Refaça o mapa sempre que entrar algo grande.

Ao documentar uma decisão ou um fluxo novo, crie uma nota em `docs/` e ligue as notas com `[[nome-da-nota]]`.

## 7. Antes de entregar

```bash
flutter analyze                          # na raiz: zero avisos
cd apps/portal_prefeitura && flutter test
```

## 8. Como dividir o trabalho entre IAs

Veja `docs/COLABORACAO.md`.

## Passagem

Resumo do estado do projeto, do banco, do git e do deploy (web e app): `arcsys_portal_web/docs/PASSAGEM_ANTIGRAVITY.md` (repositório cavalcantt/portal-gestao-web). Regra fixa: o portal web (React) cria e cadastra; este app (Flutter) executa.
