# The clickable prototype

Ruling **P-01** (owner, 2026-12-15, [`../product/decisions.md`](../product/decisions.md) § P): every screen of
Brain 3 is designed here, by using it, before its task is built. The owner's words: "O protótipo precisa ser navegável
e clicável, não apenas screenshots."

- **Open it:** `open docs/prototipo/index.html` (no server, nothing leaves the browser). `vitrine.html` lists every
  screen; `vitrine.html?tela=<id>` shows that screen's versions side by side, phone (390×844) and computer
  (1440×900), all clickable.
- **Switch versions:** the floating "Protótipo" panel, or `←` `→` (or `1`–`5`, or the version's letter). The version
  left open on a screen stays when the owner comes back to it. In the prototype the number keys switch versions; in the
  app they go to the areas (E-05).
- **Fake data:** the Forno & Farinha bakery (A-07), in `dados.js`. "Ver tudo vazio" empties the lists, and "Ver como ›
  Primeira vez" shows a fresh install. Everything the owner does stays in this browser only.
- **Colour:** `../mockups/_tokens.css` holds Brain 2's tokens (U1) as the daisyUI themes `brain` and `brain-escuro`,
  the same values as `app/assets/tailwind/themes.css` (P2-01). No screen file has a colour literal.
- **Check:** `node docs/prototipo/conferir.mjs` renders every version of every screen (with data, empty, first run)
  and refuses colour literals, sizes outside the type scale, and fewer than 4 or more than 5 versions.

The engine (`_proto.js`, `vitrine.html`, `passeio.html`) comes from the app-builder skill (`novo-app`) and is not
edited here. The shared frame (sidebar, Ir para…, activity drawer, formats) is `telas/_shell.js`; it follows the
wireframe's navigation (E-05, E-06) and is not a pick.

## How a pick lands

1. The owner picks in the prototype itself: the "Protótipo" panel of every screen has "Escolher a versão X" (or the space bar) and, with Tab (Tab again comes back),
   "Ir para minhas escolhas". `escolhas.html` (Minhas escolhas) lists every screen and the non-visual decisions, says
   what is missing, links to each page, and copies the answers as text for the chat (`telas/_escolher.js`; stored in
   the browser only). The owner can also pick in chat or on the issue, or ask for a change (a change opens a new
   round of 4–5 versions of what it touches; a change stated exactly is applied as said).
2. The builder records the pick the same day: `escolhas.js`, the log below, and a comment on every issue the screen
   feeds (table below). For a screen whose issue waits with `awaits-choice`, the pick is relayed to the pipeline.
3. The UI task builds the picked version. Rulings still win: a version shapes how ruled content reads, never what it is.

## Screens and the issues they feed

| Screen ids (`telas/` file) | Issues |
|---|---|
| `estilos` (estilos.js) | #34 P2-01 |
| `inicio` (inicio.js) | #38 P2-05 |
| `mobile`, the shared frame (diaadia.js, _shell.js) | #36 P2-03 |
| `jump`, `atalhos` (diaadia.js) | #37 P2-04 |
| `atividade`, `sozinho` (diaadia.js, revisao.js) | #63 P3-15 |
| `estados` (diaadia.js) | #53 P3-05, #54 P3-06 |
| `revisao`, `pergunta` (revisao.js) | #40 P2-07, #56 P3-08, #74 P4-10 |
| `portoes` (revisao.js) | #52 P3-04 |
| `perguntar` (revisao.js) | #84 P5-05 |
| `tarefas`, `tarefa`, `nova-tarefa` (tarefas.js) | #39 P2-06, #51 P3-03, #55 P3-07 |
| `planejamento`, `goal` (tarefas.js) | #41 P2-08, #57 P3-09, #94 P6-04 |
| `documentos`, `leitor` (documentos.js) | #42 P2-09, #60 P3-12 |
| `pessoas`, `pessoa` (documentos.js) | #43 P2-10, #58 P3-10, #86 P5-07 |
| `decisoes`, `conquistas`, `linha` (registros.js) | #43 P2-10, #58 P3-10 |
| `foco` (registros.js) | #92 P6-02 |
| `relatorios`, `encomendas` (registros.js) | #101 P7-02, #100 P7-01 |
| `portfolio`, `oportunidades`, `oportunidade`, `matriz`, `processos`, `mapa`, `areas` (portfolio.js) | #46 P2-13, #59 P3-11 |
| `drive-pastas` (portfolio.js) | #96 P6-06 |
| `cfg-visao`, `cfg-perfil`, `cfg-instancia`, `cfg-aparencia` (configuracoes-1/2.js) | #44 P2-11, #61 P3-13 |
| `cfg-saude` (configuracoes-1.js) | #113 P8-07 |
| `cfg-rotina` (configuracoes-1.js) | #75 P4-11 |
| `cfg-agentes` (configuracoes-1.js) | #72 P4-08 |
| `cfg-memoria` (configuracoes-1.js) | #89 P5-10, #88 P5-09, #83 P5-04 |
| `cfg-fontes`, `cfg-repos` (configuracoes-1.js) | #71 P4-07 |
| `cfg-conexoes` (configuracoes-2.js) | #91 P6-01 |
| `cfg-portas`, `cfg-privacidade` (configuracoes-2.js) | #98 P6-08 |
| `cfg-backup` (configuracoes-2.js) | #95 P6-05 |
| `cfg-atualizacao` (configuracoes-2.js) | #111 P8-05 |
| `cfg-sugestoes` (configuracoes-2.js) | #97 P6-07 |
| `ext-instaladas`, `ext-cadeia`, `ext-desligar`, `ext-off` (extensoes.js) | #62 P3-14 |
| `ext-loja`, `ext-instalar` (extensoes.js) | #105 P7-06 |
| `ext-criar` (extensoes.js) | #103 P7-04 |
| `ext-dev` (extensoes.js) | #112 P8-06 |
| `imp-origem`, `imp-relatorio`, `imp-troca` (extensoes.js) | #117 P9-01, #119 P9-03 |
| `wz-*`, 12 steps (configuracao.js) | #110 P8-04 |
| `inst-falha` (configuracao.js) | #108 P8-02, #113 P8-07 |

## Pick log

| Date | Screen | Version | Owner's words | Issues told |
|---|---|---|---|---|
