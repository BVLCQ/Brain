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
  the same values as `app/assets/tailwind/themes.css` (P2-01). The app's themes are `brain` and `brain-dark`;
  `brain-escuro` is the prototype's alias for `brain-dark`. No screen file has a colour literal.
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
   round of 4–5 versions of what it touches; a change stated exactly is applied as said). A new round sets the
   screen's `rodada` (2, 3…) and `rodada_atual` to the new letters; a pick counts only for the round it was made in,
   so the screen shows as "Rodada nova · falta escolher" in Minhas escolhas, with the owner's earlier pick and request.
2. The builder records the pick the same day: `escolhas.js`, the log below, and a comment on every issue the screen
   feeds (table below). For a screen whose issue waits with `awaits-choice`, the pick is relayed to the pipeline.
3. The UI task builds the picked version. Rulings still win: a version shapes how ruled content reads, never what it is.

## Reading a pick (for builders)

- **What the pick decides.** Layout, arrangement, hierarchy, and which controls show and where. Rulings, the specs,
  [`keyboard.md`](../design/keyboard.md) and [`ui-style.md`](../design/ui-style.md) decide content, gates, keys,
  component classes and tokens, and they win where a version differs (P-01).
- **Content the spec requires and the version omits** is built in the version's style. For example, Início A gets
  "Hoje e próximos 7 dias" and "Conquistas recentes" under the numbers, and shows 5 items in "Precisa de você"
  (spec/04 §4).
- **Controls the spec requires** are added in the version's style:
  - Descartar, with a reason dialog, in the question card's footer;
  - the reasons for Rejeitar and "Desfazer a resposta" ("Manter as duas" acts at one press: a task's act asks no reason, D-12);
  - "Desfazer a resposta" is hidden once the question is `aplicada`;
  - a door item shows "Ver payload", never a one-click Aceitar;
  - Início's "nota rápida" is a header button, "Nota rápida (n)".
- **States the version doesn't draw** follow its patterns: a `permissao` question, `aplicada`, `descartada`, a resume
  that is running or that failed, a question from Auto-sync.
- **Not specs:**
  - demo heuristics: agent steps built by regex, canned replies, hardcoded highlights, per-option effect lines;
  - demo copy: write neutral copy that claims nothing the spec doesn't back;
  - hash routes (spec/04's routes win);
  - static key bars and always-visible kbd hints (keyboard.md: keycaps show on Shift);
  - text glyphs used as icons (Heroicons through `icon()`, ui-style §9);
  - the "+" attach control (not built);
  - planner constants in the demo (spec/06 and Brain 2's values win).
- **Pergunta L:**
  - answering resumes the agent's session when it supports resuming (spec/07); otherwise it keeps the step-0
    outcome;
  - "Outra coisa" is the free answer (`ask.free`, [`E-forms-map`](../reference/v2/E-forms-map.md));
  - "1 de 1" counts the open questions of the same agent run;
  - the agent's steps show only the context codes the question carries; an optional `steps` field on
    `brain_review.ask` is technical and allowed.
- **Theme names.** `brain` and `brain-dark`; the prototype's `brain-escuro` is an alias. ui-style.md's `--color-*`
  names are canonical, and `_tokens.css`'s `--b-*` names carry the same values.
- **Início blocks.** The "Foco da semana" block is registered by P6-02 through the P2-12 Início-block point. Início's
  inline answer, approve and reject are wired by P3-08.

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
| `relatorios`, `encomendas` (registros.js) | #101 P7-02, #100 P7-01f and P7-01g |
| `portfolio`, `oportunidades`, `oportunidade`, `matriz`, `processos`, `mapa`, `areas` (portfolio.js) | #46 P2-13, #59 P3-11 |
| `drive-pastas` (portfolio.js) | #96 P6-06 |
| `cfg-visao`, `cfg-perfil`, `cfg-instancia`, `cfg-aparencia` (configuracoes-1/2.js) | #44 P2-11, #61 P3-13 |
| `cfg-saude` (configuracoes-1.js) | #113 P8-07 |
| `cfg-rotina` (configuracoes-1.js) | #75 P4-11 |
| `cfg-agentes` (configuracoes-1.js) | #72 P4-08 |
| `cfg-limites` (limites.js) | P4-16, P4-16b |
| `cfg-memoria` (configuracoes-1.js) | #89 P5-10, #88 P5-09, #83 P5-04 |
| `cfg-fontes`, `cfg-repos` (configuracoes-1.js) | #71 P4-07 |
| `cfg-conexoes` (configuracoes-2.js) | #91 P6-01 |
| `cfg-portas`, `cfg-privacidade` (configuracoes-2.js) | #98 P6-08 |
| `cfg-backup` (configuracoes-2.js) | #95 P6-05a, P6-05c |
| `cfg-atualizacao` (configuracoes-2.js) | #111 P8-05 |
| ~~`cfg-sugestoes`~~ — removed by the owner on 2026-12-15 (P-07) | ~~#97 P6-07~~ |
| `ext-instaladas`, `ext-cadeia`, `ext-desligar`, `ext-off` (extensoes.js) | #62 P3-14 |
| `ext-loja`, `ext-instalar` (extensoes.js) | #105 P7-06 |
| `ext-criar` (extensoes.js) | #103 P7-04 |
| `ext-dev` (extensoes.js) | #112 P8-06 |
| `imp-origem`, `imp-relatorio`, `imp-troca` (extensoes.js) | #117 P9-01, #119 P9-03 |
| `wz-*`, 11 steps since `wz-chaves` merged into `wz-memoria` (configuracao.js) | #110 P8-04 |
| `inst-falha` (configuracao.js) | #108 P8-02, #113 P8-07 |
| `celular` (celular.js), pick A (P-21) | P8-16, P8-17, P8-18 |
| `campos` (campos.js), pick B (P-22) | P10-02d |
| `cfg-menu` (cfg-menu.js) | P2-17 (issue 441) |
| `tarefas-quadros` (tarefas-quadros.js) | P2-16 (issue 442) |
| `memoria-servidor` (memoria-servidor.js) | P5-14; amends P-03 |
| `documentos-navegar` (documentos-navegar.js) | P3-17 |

## `celular`, Brain on his phone: the owner picked A

Asked by the owner on 2026-12-29 (N-14): "Já na 3.0: Entra no plano agora; mostro o desenho das telas antes de construir." On the same day, after using the four in this prototype, he picked **A** (P-21). One screen, one pick:
it settles the page at the computer and what the phone shows, because the two ends of one pairing cannot be picked apart.

**Its scenes.** `#/celular/<cena>`: eleven at the computer (`desligada`, `falta`, `deslogado`, `https`, `funnel`, `pronto`, `parear`, `confirmar`, `vencido`,
`aparelhos`, `tirar`) and eight on the phone (`tel-parear`, `tel-numero`, `tel-inicio`, `tel-nao`, `tel-fora`, `tel-tirado`, `tel-iphone`, `tel-android`). The dashed bar
"Cena", and each dashed button that starts with "Protótipo:", stand for what the other device does; they are not the app's, and `limpo=1` in the address hides them. On a wide window the phone
is drawn; on a narrow one it takes the page. `conferir.mjs` draws every scene (`def.cenas`).

| Version | How a phone gets in | Best for | Costs |
|---|---|---|---|
| **A · Uma página que acompanha** (recommended) | it reads a QR, and he confirms the number at the computer | one page, from nothing to ready; then nothing to remember | the way stays on until he turns it off; a phone leaves after 30 days without use |
| B · O celular pede, o computador responde | the phone asks, and he presses, among three numbers at the computer, the one it shows | no code to read or type; what the phone may not do is set aside for the computer | whoever is in his network can ask while the page accepts (10 minutes); two tabs to learn; one more list to build |
| C · Os dois lado a lado | the icon first, then a code typed in the window | the first time, with somebody who never did it | five steps, 8 characters typed on a phone; a page of its own on the phone, to build and keep |
| D · Aberto por um tempo | A's QR, for a pass that ends in 7 days | the least time open | he has to remember to open it before leaving: at the office with the way closed, nothing opens it; a pass to renew each week |

**Why A.** The way in is made once and then it is out of his way, with the same two protections as the others: the code that ends and the number on both screens. What the phone may not do is said before he touches it, and not
after. B's "Deixar separado para o computador" can be added to A later without moving anything.

**What a pick changes in [ADR-0035](../adr/0035-brain-from-the-phone.md).** A is what it reads. B changes item 7: no code, a window of 10 minutes, and the number chosen among three. C is item 8's fallback.
D changes items 1 and 6: a way that closes at a time, and a device that ends in 7 days. The pick is recorded there with the pick log.

**In every version:** the same failures, in the same words (`FALHAS`); the name of the computer that becomes public, accepted before it is; Tirar o acesso with no Desfazer, and saying so; Funnel closes the way; nothing of his kept on
the phone; no command on screen. What the phone may do is drawn as [Q-144](../plan/QUESTIONS.md)'s option A and changes with his answer. `n` authorises, `s` confirms, `x` refuses, `v` looks again, `o` opens what is outside, `l` turns it on or off,
`j`/`k` walk the devices, `r` takes the one in focus away, `z` all, `Esc` leaves. In the app the keys are declared in `keyboard.md` by P8-16.

**Not specs:** the QR is a drawing that no camera reads; the address, the times and the number are invented. The icons' steps on iPhone and Android are to be read again on real phones (P8-19).

**Changed with it:** Configurações has the section Celular, and the extensions' lists have the thirteenth official one.

## `campos`, the edge of a field: the owner picked B

Q-149 (WCAG 2.2 AA, 1.4.11). On 2026-12-31, after using the four here, he picked **B** (P-22). Not a page of the app: Brain's forms, drawn in the four options. `#/campos/<cena>`: `tarefa`, `filtros`, `config`, `estados`.
Changing the version, the theme or D's state changes the colours and nothing else: what was typed, the focus and the scroll stay.

The contrast under each name is measured in the browser, on a real field at rest, against a card and against the page:

| Version | Light, card / page | Dark, card / page | Meets 3:1 |
|---|---|---|---|
| A · Como é hoje | 1.51 / 1.38 | 1.76 / 1.92 | no |
| **B · Borda mais forte** (recommended) | 3.76 / 3.45 | 3.78 / 4.12 | yes |
| C · Fundo cinza (`neutral`); the fill alone is 1.14 / 1.04 and 1.14 / 1.24 | 1.71 / 1.57 | 2.03 / 2.21 | no |
| D · Forte só para quem pede (`prefers-contrast: more`) | A's, or B's when asked | A's, or B's when asked | only when asked |

**B's colours.** One new token, `--b-field-edge` in `_tokens.css`: `#7c8492` in light, `#6b7587` in dark, 3:1 on every surface a field may sit on
(`base-100`, `base-200`, `neutral`, `base-300`). Under the mouse the edge is `muted`, new in B, since daisyUI has none. In focus (the text's colour
and an outline), refused (`error`) and disabled it stays as it is. Switches do not change: theirs already passes. In the app a refused field of a
command's form (`forms/_field`) has only the red words, and so it is drawn in `tarefa`.

## `cfg-limites`, Limites dos agentes: the owner picked A on 2026-12-31

Asked by the owner on 2026-12-28 (Q-37): "Toggle para tudo que ele precisa, uma sessão exclusiva com todas as opções. Me dê
5 opções no protótipo". When he says yes in a conversation, the agent brings that yes to Brain with his words; this section
of Configurações has a switch for each thing it may bring. Off, the agent is told no and he does it in Brain.

| Version | Best for | Costs | Rule |
|---|---|---|---|
| **A · Por assunto** (recommended) | finding any switch by the screen names he knows; a whole subject opens, closes and turns on or off | one click to open a subject | one for all agents |
| B · Pelo risco, com um nível | settling it with one choice, and seeing what a mistaken yes would do | tasks and goals are spread over the risks | one for all agents |
| C · Agente ao lado de agente | trusting one agent more than another, switch by switch | three times the switches; on a phone, one agent at a time | one per agent, over a general one |
| D · Dois lados | seeing at a glance what the agent brings and what is his alone; a line changes side with its switch | the longest page, and a line leaves its place | one for all agents |
| E · Pelo que aconteceu | adjusting with use, from what was brought and what was refused | the whole list comes last; little to see on the first day | one for all agents |

**Why A.** It is the only one where every switch is found by a name he already uses, on one page, with no wall of them; the last
refusal is on top with Permitir. C's per-agent rule can be added to A later without moving anything.

**The list** is `ATOS` in `telas/limites.js`: 52 switches. Each one's `cat` names the commands it covers, from
`test/snapshots/command_catalog.json` and the extensions' `engine.rb` (the snapshot has the Core's alone). Every owner act, door
and autonomous change is under a switch or in `SO_VOCE`. `:dele` marks a fact an agent does alone, except over what the owner
decided (`owner_word`, D-11): only that part needs his yes, so only that part answers to the switch.

**What it starts with.** A switch starts on when the act stays in Brain, touches one thing at a time and is put right with a
click: 27, the things he says yes to every day. The other 25 start off, because a yes he never gave would cost most there:

- the plan: creating, changing, closing, removing or promoting into it (5);
- one yes for many records: a batch, two people into one, going back on what he decided (3);
- how Brain works or protects itself: profile, Auto-sync's times, sources, repositories, developer mode, opening a door, turning the
  weekly backup off (7);
- what does not come back, or spends: deleting a conversation, the memory's keys, rebuild, update and rewritten pages, resuming an
  agent (6);
- what acts outside Brain: calendar, Drive documents and folders, moving his files (4).

**What the switch never changes.** A door asks one yes per send, on the exact content, on or off: the switch only says whether that
yes may come through the conversation. Auto-sync never brings a yes (D-10). What only he does in person (`SO_VOCE`, this page
included) has no switch, since one there would lie. An act a new version or extension brings starts off.

**In every version:** search (it also finds what has no switch), a mixed state for a group, "Mudadas por você" (in E, its own block) with
Voltar for each and Voltar ao começo for all, the last refusals with Permitir, and Desfazer (⌘Z). `j`/`k` walk the switches, Space turns
one, `/` searches, `p` presses Permitir and `r` Voltar ao começo. In the prototype Tab goes to Minhas escolhas unless a switch has the
focus; with `?solo=1` it is the browser's own.

**Changed with it:** the card "Aprovações retransmitidas" of `cfg-agentes`, drawn in its pick C and never built, is now one line with a
link here, since a fact has one editor.

## `cfg-menu`, the menu inside Configurações: the owner picked A on 2026-12-31

Asked by the owner on 2026-12-31 (issue 441): "Quando acessar a página de Configurações, o menu de configs precisa substituir o
menu principal, com um botão de "<" / voltar ali do lado de "Configurações"." Today the page shows two menus side by side.

| Version | Where "<" goes | Best for | Costs | On a phone |
|---|---|---|---|---|
| **A · Troca o menu inteiro** (recommended) | the page he was on | his words to the letter: one menu on screen, and he is back where he was | eighteen names in a row, with no division | the drawer has the sections; going back is two taps |
| B · Por assunto, com procura | the page he was on, and it says which | finding a setting without knowing its section ("tema", "chave") | a fuller menu, which scrolls on a low screen; a new key, `/` | the same drawer, and "<" in the top bar too: one tap |
| C · Faixa de ícones ao lado | the page he was on | going from Configurações to any page in one click; `1`–`7` go on acting | the main menu does not leave whole, so it is not what he asked; icons to learn, and each extension's page needs one | the drawer has the strip and the sections |
| D · Um assunto aberto por vez | always Início | a short menu | one more click to change subject; he loses the page he was on | the sections are a page, as in a phone's own settings, and "<" goes up one step |

**Why A.** It is what he asked, and the way back is the one he expects. B's groups and search can be added to it later without moving anything.

**In every version:** `Esc` presses "<" (keyboard.md's "otherwise go back"), "Ir para…" (⌘K) stays, the foot stays, and the row of tabs
at the top of a phone goes. The sections, their order and their groups are `Nav::SETTINGS`'.

**What a pick changes.** In A, B and D the areas are not on screen inside Configurações, so their number keys do nothing there until he goes
back: a key presses a visible control (E-02). Where he was is unknown when he opens Configurações by its address: "<" then goes to Início.

**Routes.** `#/cfg-menu/<seção>`, and `#/cfg-menu/ir-<área>` for a page outside. It opens as if he came from Tarefas.

## `tarefas-quadros`, the number cards of Tarefas: the owner picked A, with the cards alone on 2026-12-31

Asked by the owner on 2026-12-31 (issue 442): "Hover "remove" o contorno, mas deveria intensificar ou adicionar uma sombra. Também
precisamos permitir "multipla seleção" e não apenas 1 de cada vez." The edge goes today because the hover paints the card with
`base-200`, the page's own colour, which ui-style.md §5 forbids.

| Version | Under the mouse | Chosen | How two combine | Best for | Costs |
|---|---|---|---|---|---|
| **A · Cada clique soma ou tira** (recommended) | stronger edge and shadow | tint, blue edge, ✓ | "ou" | joining cards with nothing to learn, the same with a mouse and a finger | going from one card to another is two clicks |
| B · Um clique troca, ⇧ ou ⌘ soma | stronger, thicker edge | filled with blue | "ou" | who nearly always looks at one card, as today | adding is hidden in the keyboard, so it needs one more button (`s`), the only way on a phone; in the app, Shift held also shows the keycaps |
| C · Caixinha em cada quadro | shadow (in dark, a stronger edge too) | blue edge, box ticked | "ou" | having both without a key: the card shows only itself, its box adds | eight boxes always on screen, two targets in one card |
| D · Situação cruza com prazo | stronger edge and shadow | as A | "ou" inside a group, "e" between the two | exact questions: "fazendo" and "vence em 7 dias" | the numbers change with the choice, and the groups have to be understood |

**Why A.** One gesture, which works on both screens. With "ou" a second card never empties the list.

**In every version:** a band under the cards says how many tasks are listed, which cards are on, each with ✕, and Limpar filtros (`l`); a task in two
cards counts once. The choice is in the address, and Quadro and Lista filter alike. Tab reaches a card, and ↵ presses it (Space too, in the prototype only: the app's card is a link).

**Cards that contradict.** In A, B and C nothing contradicts, since they add up; Abertas already holds four of the others, and the band says so. In D a
card that would leave nothing says "não combina" and does not press; its number is "1 de 2" while the other group filters.

**Not specs:** one task is late here, so that the red shows; the app's demo has none.

## `memoria-servidor`, a memory server that is not Brain's: the owner picked A on 2026-12-31

Asked by the owner on 2026-12-31: "Quero poder usar um servidor de memória fora do computador". It changes P-03, under which Brain talks only to the server it
runs on this computer; the ruling is P-25, and how the page looks is this pick.

| Version | Where the choice sits | How the two are compared | Best for | Costs |
|---|---|---|---|---|
| **A · Dois lugares, no topo** (recommended) | two cards at the top of Memória, as Modo's; the form opens under them | side by side, always on screen | seeing at all times where his texts are, with the way back one click away | the top of the page, every day, for a choice made once |
| B · Uma linha, com janela | a line in the Servidor card; a dialog | not side by side: the dialog says what changes | leaving the page as it is today | it sits at the end of the page, hard to find |
| C · Passo a passo | a link in the Servidor number; three steps in place | a table, in the first step | one thing at a time: compare, test, check | three steps even for a small change; the comparison is gone after the first |
| D · Uma página própria | one line in Memória, and a page under it | the whole table, on the page | room for all of it together | one more click, and one more page to keep |

**Why A.** Where his texts are is the most important fact of that page, and A is the only one that always shows it, beside what the other place would change.

**In every version:**

- The address is `https`; `http` only for this computer or a private network (`Outbound::Destination`'s rule), and then the page says that who is in the network can read what passes.
- The key is written and never shown. Another address clears it. "Usar este servidor" turns on only after Testar passes for what is typed.
- Before that press the page says what goes there (what `Memory::Corpus` sends, and each question), that who runs that server can read it and pass it on without Brain seeing, what Brain no
  longer does for it, and that the memory is filled again there from Brain's records. The press is the consent (P-10).
- The server on this computer stays as it is. Going back sends it what changed since, clears the other's key, and says that what already went there stays there.
- When it does not answer, the records go on answering, what is new waits, and Brain offers no repair.

**Keys:** `o` opens the choice, `t` tests, `g` or ⌘↵ uses it, `h` goes back, `i` and `v` walk C's steps, `Esc` gives up.

**Open for the task, not settled by the pick:** the mode and the providers are drawn as the other server's, so Brain shows no cost and no list of who receives the text after it. What the server's API lets Brain read or set
is to be proven first.

**Scenes.** `#/memoria-servidor/<cena>`: `escolher`, `testado`, `recusada`, `sem-resposta`, `enchendo`, `fora`, `trocar`, `caiu`. The dashed "Protótipo:" bars stand for what the other server
does; `limpo=1` hides them. Nothing done here is kept: reloading goes back to the scene.

## `documentos-navegar`, finding a document in Brain: the owner picked B on 2026-12-31

Asked by the owner on 2026-12-31: "Evita duplicidades, mas eu preciso de uma forma fácil de navegar pelos documentos (PELO BRAIN)". Today Todos os originais lists the newest 200, by kind.

| Version | How he gets there | Best for | Costs | On a phone |
|---|---|---|---|---|
| **A · Pastas ao lado** (recommended) | a column of folders by date (year, month), kind, project and person; a search inside the open one | browsing as in the Finder, without knowing the name | a fifth of the width; crossing two folders only through the search | the folders are a page, and the list is the next |
| B · Busca com filtros que somam | one field, and filters by kind, person, project and period; "ou" inside a filter, "e" between them | remembering something about the document, and crossing it | he needs something to look for; no folder in sight | the filters in two rows |
| C · Colunas com prévia | the Finder's column view, the last column being the preview | leafing through many with the arrows alone | a wide screen, cut titles, no search | one column at a time |
| D · Projeto ou pessoa primeiro | cards of projects or people, and the documents inside, by kind | thinking by subject | what has no project or person is one big pile; no way in by date | the same cards, one under the other |

**Why A.** It answers his words: folders as he knows them, and one document in every folder it belongs to without a second copy. B's filters can be added to its search later.

**In every version:** the place is in the address, and it is the same address in the four. A folder here is a view, never a folder on disk: the document's page says in how many places it appears, that it is one, and
which file it is. Counts pass the total for that reason, and the page says so. Fifty rows at a time, with Mostrar mais.

**Two dates.** The folders by date go by the day the document is about, as the list does today; on disk the file is in the month it arrived (P-05). They can differ, and the document's page shows the one on disk.

**Keys:** `/` search, `l` clear, `m` more, `j` `k` or the arrows walk the rows, `↵` opens; in A's folders and C's columns `→` enters and `←` goes back (there they do not switch versions). B: `t`, `e`, `p`, `i` open the
filters. D: `p` projects, `e` people. On a document: `p` Mostrar na pasta, `o` the reader.

**Not specs:** the 640 originals, made in the browser from the bakery's cast and things. The search looks at title, file, code, people, projects and kind, not inside the text. A row opens a short dialog; in the app it
opens the reader, which gains "Aparece em".

**The frame of the four** (`cfg-menu`, `tarefas-quadros`, `memoria-servidor`, `documentos-navegar`) is `telas/_app.js`: the app as it is built (sidebar, top bar, 900 px), not the older `_shell.js`. The dashed bar at the foot has the
versions by name and is the prototype's; `solo=1` hides it, and then the number keys go to the areas, as in the app.

## Pick log

| Date | Screen | Version | Owner's words | Issues told |
|---|---|---|---|---|
| 2026-12-15 | `estilos` | C | — | #34 |
| 2026-12-15 | `mobile` | A | — | #36 |
| 2026-12-15 | `jump` | B | — | #37 |
| 2026-12-15 | `atalhos` | A | — | #37 |
| 2026-12-15 | `atividade` | D | "Adicione também aquele filtro/agrupamento por tipo, igual no exemplo B." — exact change applied to D | #63 |
| 2026-12-15 | `estados` | A | — | #53, #54 |
| 2026-12-15 | `inicio` | A | — | #38 |
| 2026-12-15 | `revisao` | A | — | #40, #56, #74 |
| 2026-12-15 | `sozinho` | A | — | #63 |
| 2026-12-15 | `perguntar` | B | "B, todavia, quero que as sessões fiquem armazenadas para poder voltar nelas. Precisamos permitir que o usuário apague e edite o título de sessões antigas." — exact change applied to B; ruling P-08 | #84 |
| 2026-12-15 | `tarefas` | A | — | #39, #51, #55 |
| 2026-12-15 | `tarefa` | A | "A, mas com a "linha do tempo" da letra D." — exact change applied to A | #39, #51, #55 |
| 2026-12-15 | `nova-tarefa` | A | — | #39, #51, #55 |
| 2026-12-15 | `goal` | B | — | #41, #57, #94 |
| 2026-12-15 | `documentos` | B | "Depois de enviar para o agente, está duplicando o novo elemento" — prototype bug fixed | #42, #60 |
| 2026-12-15 | `leitor` | C | — | #42, #60 |
| 2026-12-15 | `pessoas` | C | — | #43, #58, #86 |
| 2026-12-15 | `pessoa` | D | — | #43, #58, #86 |
| 2026-12-15 | `decisoes` | C | — | #43, #58 |
| 2026-12-15 | `conquistas` | D | — | #43, #58 |
| 2026-12-15 | `linha` | D | "O filtro de pessoas deve ocultar as pessoas com 0 itens na linha do tempo. Conforme os filtros acima forem sendo aplicados, as opções vão surgindo." — exact change applied to D | #43, #58 |
| 2026-12-15 | `foco` | A | "A, mas em vez de ter um seletor de "30 minutos antes, depois, etc", eu quero poder arrastar o bloco para o local desejado. Também quero poder aumentar ou diminuir como no Google Calendar (clicando na borda e arrastando para cima ou para baixo)" — exact change applied to A | #92 |
| 2026-12-15 | `encomendas` | A | "Entendo que é só um exemplo de extensão e não será desenvolvido." — right: an example extension on the demo data, not a planned task | #101, #100 |
| 2026-12-15 | `portfolio` | A | — | #46, #59 |
| 2026-12-15 | `oportunidades` | A | — | #46, #59 |
| 2026-12-15 | `oportunidade` | A | — | #46, #59 |
| 2026-12-15 | `matriz` | D | — | #46, #59 |
| 2026-12-15 | `processos` | C | — | #46, #59 |
| 2026-12-15 | `mapa` | A | — | #46, #59 |
| 2026-12-15 | `areas` | B | — | #46, #59 |
| 2026-12-15 | `drive-pastas` | B | — | #96 |
| 2026-12-15 | `cfg-visao` | C | — | #44, #61 |
| 2026-12-15 | `cfg-saude` | D | — | #113 |
| 2026-12-15 | `cfg-perfil` | B | — | #44, #61 |
| 2026-12-15 | `cfg-rotina` | B | — | #75 |
| 2026-12-15 | `cfg-agentes` | C | — | #72 |
| 2026-12-15 | `cfg-memoria` | C | — | #89, #88, #83 |
| 2026-12-15 | `cfg-fontes` | C | "C, mas a caixa de adicionar nova fonte precisa ficar no topo e precisa permitir "tirar" uma fonte, assim como na A" — exact change applied to C | #71 |
| 2026-12-15 | `cfg-repos` | B | "Adicionar repos precisa ficar acima" — exact change applied to B | #71 |
| 2026-12-15 | `cfg-conexoes` | C | — | #91 |
| 2026-12-15 | `cfg-portas` | D | — | #98 |
| 2026-12-15 | `cfg-privacidade` | B | — | #98 |
| 2026-12-15 | `cfg-backup` | B | — | #95 |
| 2026-12-15 | `cfg-atualizacao` | B | — | #111 |
| 2026-12-15 | `cfg-aparencia` | C | — | #44, #61 |
| 2026-12-15 | `cfg-instancia` | D | — | #44, #61 |
| 2026-12-15 | `ext-instaladas` | B | — | #62 |
| 2026-12-15 | `ext-loja` | A | — | #105 |
| 2026-12-15 | `ext-instalar` | A | — | #105 |
| 2026-12-15 | `ext-cadeia` | A | — | #62 |
| 2026-12-15 | `ext-desligar` | B | — | #62 |
| 2026-12-15 | `ext-criar` | A | — | #103 |
| 2026-12-15 | `ext-dev` | D | — | #112 |
| 2026-12-15 | `ext-off` | A | — | #62 |
| 2026-12-15 | `imp-origem` | A | — | #117, #119 |
| 2026-12-15 | `imp-relatorio` | D | — | #117, #119 |
| 2026-12-15 | `imp-troca` | A | — | #117, #119 |
| 2026-12-15 | `wz-inicio` | A | — | #110 |
| 2026-12-15 | `wz-voce` | C | — | #110 |
| 2026-12-15 | `wz-sobre` | C | — | #110 |
| 2026-12-15 | `wz-agente` | C | — | #110 |
| 2026-12-15 | `wz-extensoes` | B | — | #110 |
| 2026-12-15 | `wz-conectores` | D | — | #110 |
| 2026-12-15 | `wz-maquina` | B | — | #110 |
| 2026-12-15 | `wz-app` | B | "Quero as janelas de exemplo do A. Como fica no navegador e como fica instalando (mostrando que a URL some)" — exact change applied to B | #110 |
| 2026-12-15 | `wz-pronto` | B | — | #110 |
| 2026-12-15 | `inst-falha` | C | — | #108, #113 |
| 2026-12-15 | `pergunta` | (B) | "Quero que você crie mais variações do B. Estamos simulando uma conversa do Claude Code, que é o formato que quero, mas ainda não ficou muito harmoniozo" — new round (rodada 2) | #40, #56, #74 |
| 2026-12-15 | `portoes` | (D) | "Não entendi o que essa funcionalidade faz. Preciso de mais contexto para decidir. Ainda, se eu não entendi, o usuário também não vai entender. Depois de entender, decidimos o layout" — no pick: explained to the owner first | #52 |
| 2026-12-15 | `planejamento` | (D) | "D, mas eu quero adicionar também as tasks relacionadas aos entregáveis. Crie novas variações do layout D." — new round (rodada 2) | #41, #57, #94 |
| 2026-12-15 | `relatorios` | (A) | "As opções A,C,E estão iguais, preciso dessas opções para decidir." — new round (rodada 2): the versions now differ | #101, #100 |
| 2026-12-15 | `cfg-sugestoes` | — | "Não desenvolver essa tela e nem essa funcionalidade, no futuro iremos usar o Feed my app Back (app próprio que gerencia feedbacks de clientes)" — screen removed; ruling P-07 drops P6-07 | #97 |
| 2026-12-15 | `wz-memoria` | — | "Não gostei de nenhuma opção. Quero que você pense da mesma forma que fez na configuração (pós wizard)" — new round (rodada 2), with the memory key (P-09) | #110 |
| 2026-12-15 | `wz-chaves` | — | "A chave precisa ficar junto à config de memória, que usa o HindSight. Não faz sentido estar em etapa separada, use o mesmo padrão da config pós wizard." — merged into wz-memoria (P-09) | #110 |
| 2026-12-15 | `wz-plan` | (D) | "Observe como o Brain 2 faz: Pode descrever, subir um arquivo com AI ou fazer à mão. quero trazer exatamente esse formato. Crie variações dos 3. O fazer à mão do Brain 2 está muito legal!" — new round (rodada 2), modelled on Brain 2 | #110 |
| 2026-12-15 | `planejamento` | F (round 2) | "Tarefas de PROJ-1.3 vira 'Entregável + código'" — exact change applied to F | #41, #57, #94 |
| 2026-12-15 | `relatorios` | E (round 2) | "Em 'Gerar relatório', pode filtrar o tipo. Se for tipo <> de pessoa, traga um seletor. Se for uma pessoa, traga uma caixa de texto pesquisável que vai auto-preenchendo ao digitar. Podemos ter >100 pessoas mapeadas no Brain" — exact change applied to E | #101, #100 |
| 2026-12-15 | `wz-memoria` | F (round 2) | "Não precisamos da confirmação 'ok' para full." — ruling P-10, applied to F | #110 |
| 2026-12-15 | `cfg-memoria` | C | "Não precisamos da confirmação 'ok' para full." — ruling P-10, applied to C | #89, #88, #83 |
| 2026-12-15 | `wz-plan` | G (round 2) | "'Goal · objetivo grande → Projeto · como chegar lá → Entregável · o que sai pronto' deve ficar visível em todos os cards." — exact change applied to G | #110 |
| 2026-12-15 | `pergunta` | (J, round 2) | "A versão J é a que mais se parece com uma conversa no Claude Code. Mas ainda não está como eu quero. Veja outras soluções como Claude Code, Antigravity," (the note was cut there) — round 3: k–n, recommended L | #40, #56, #74 |
| 2026-12-15 | `portoes` | D | After the builder explained the five gates in chat (confirm, exact text, plan change, reason, typed "ok"), the owner: "Sim, vale a D" | #52 |
| 2026-12-15 | `pergunta` | L (round 3) | "L" — "Painel do Claude Code": the conversation as in the Claude Code panel, steps folded into one row, the question as a card above the composer | #40, #56, #74 |
| 2026-12-31 | `cfg-limites` | A | "Por assunto" — ruling P-24; what the catalog gained since the drawing is placed in P4-16's [checklist](../plan/checklists/P4-16.md) | P4-16, P4-16b |
| 2026-12-31 | `cfg-menu` | A | "Troca o menu inteiro" — ruling P-28 | #441, P2-17 |
| 2026-12-31 | `tarefas-quadros` | A | "A, mas sem a sessão: Mostrando 5 tarefas: Clique em outro quadro para somar. pode manter apenas os quadros." — exact change applied to A; ruling P-29 | #442, P2-16 |
| 2026-12-31 | `memoria-servidor` | A | "Dois lugares, no topo" — ruling P-30 | P5-14 |
| 2026-12-31 | `documentos-navegar` | B | "Busca com filtros que somam" — ruling P-31 | P3-17 |

A version in brackets was the owner's provisional letter on a screen that got a new round (or, for `portoes`, an
explanation first); the screen's pick comes from the new round.

P-07 (no feedback door) also took the Sugestões door out of three picked screens, with no change to their layout:
`cfg-portas` D (door 7 is gone), `cfg-privacidade` B (the GitHub destination and its consent are gone) and
`cfg-conexoes` C (the GitHub connection is gone, so the list has only Google). `inst-falha` C keeps "Copiar
diagnóstico" and no longer sends a report.

