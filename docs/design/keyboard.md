# Mouse-first, keyboard-complete

The owner's rule:

> "Render should be keyboard shortcut rich, but must be a 'mouse first' app. Shortcuts = power-users. Mouse = new
> users. It is the same philosophy as DHH's Fizzy, Basecamp, etc. Users should be able to do all the app allows
> both by clicking through or by keyboard."

Rulings: E-01 to E-06, E-21 and U10. This file is the contract every screen follows.

## 1. The rule: a key presses a visible control (E-02)

Every keyboard action is bound to a **visible, clickable control**, and pressing the key clicks that control. This
is Fizzy's `hotkey` controller (`app/javascript/controllers/hotkey_controller.js`). Brain uses it with one
extension. Fizzy ignores keys typed in `input, textarea, lexxy-editor`; Brain also ignores IME composition, `select`
and `contenteditable`:

```erb
<%= button_to t(".close"), task_closure_path(@task),
      class: "btn btn-sm",
      data: { controller: "hotkey", action: "keydown.d@document->hotkey#click" },
      aria: { keyshortcuts: "d" } %>
```

```js
// app/javascript/controllers/hotkey_controller.js — the Fizzy pattern
click(event) {
  if (this.#isClickable && !this.#shouldIgnore(event)) {
    event.preventDefault()
    if (!event.repeat) this.element.click()
  }
}
#shouldIgnore(event) {
  return event.defaultPrevented || event.isComposing ||
         event.target.closest("input, textarea, select, [contenteditable]")
}
get #isClickable() { return getComputedStyle(this.element).pointerEvents !== "none" }
```

Consequences:

- A shortcut **can never do something the screen cannot**. There are no JS-only actions.
- **A held key presses once.** The repeats a keyboard sends while a key is down press nothing, ↵ on a button or a link included, so holding `x` in Revisão judges
  the pair on screen and not the ones after it, which nobody read. What only moves (`j`, `k`, the arrows) goes on repeating.
- **Gates still apply.** A key that triggers a gated action opens the same confirmation the click opens.
- **A gate never accepts on the key that opened it.** `a` is Aceitar on every confirm gate, so it is never a control's
  that opens one: the page's keys are inert while a dialog is open, and a second press of the opener would land on
  Aceitar before the owner read the plan (P5-10h's review, #203). An opener takes another letter (`l` the door, `u`
  Atualizar and Desinstalar…, `x` Cancelar o trabalho), and `GateOpenersTest` keeps the two apart. Where a prototype pick
  gives an opener `a`, this contract wins.
- **No key approves a gate before it could be read.** ⌘↵ sends the form that opens a gate, and it is the gate's as well, so letters kept
  apart are not enough: two quick presses merged two people with the plan never read (P10-02c's review). Every dialog that asks for a yes
  takes no key for it (⌘↵, `a`, ↵ or Space on the button, ↵ in its field) until it has been on the screen for **one second**
  (`reading_helpers`), whatever opened it, and again when it comes back refused. A second is more than a double press
  takes. A press before that does nothing and loses nothing; a held key never counts. The mouse does not wait. A form's dialog asks
  for nothing yet, so its ⌘↵ is immediate. **A key that passes to the next item's control when it acts** (`p`, Permitir, on Limites dos agentes)
  waits the same second on each one (`read_first_controller`). Desinstalar is a page, not a dialog, and no key is its button's.
- One helper (`hotkey_button_to`, `hotkey_link_to`) writes both `data-action` and `aria-keyshortcuts`, so the
  declaration exists once.

## 2. Discoverability (E-03)

- **Holding Shift** shows keycaps (`kbd kbd-sm`) next to every control that has a key. They are absolutely
  positioned (`b-keycap`), so **the layout never shifts** while Shift is held. Releasing Shift or losing window
  focus hides them.
- **`?`** opens the cheat sheet for the current page: the global keys, then this page's keys, grouped. It is built
  from the DOM (`[aria-keyshortcuts]`), so it can never disagree with the controls.
- **Tooltips and menus** show the key next to the label (`Concluir  D`).
- On first use, Início shows one dismissible hint: "Segure Shift para ver os atalhos."

### The keys of one letter, off (WCAG 2.1.4, P10-02c)

Configurações › Atalhos has one switch, "Teclas de uma letra", on as Brain comes. It is the owner's, kept by Brain for every browser (`Preference#letter_keys?`,
`settings.letter_keys_set`). Off:

- **A key that writes one character does nothing**: a letter, a digit, `?`, `` ` ``, `[`, any other sign, with Shift, Alt or AltGr or without. Tab, ↵, Esc, the arrows,
  Space and everything with ⌘ or Ctrl go on, and so does what he types in a field.
- **There is one door**: `silenceLetterKeys` (`keyboard_helpers.js`) stops the key at the window, before any script of the page, an extension's too. A controller needs no guard of its own.
- **Nothing says a key that does nothing.** `hotkey_options` and `row_hotkey_data` write no binding and no `aria-keyshortcuts`, so Shift, the sidebar's numbers and the cheat sheet have
  none. A `kbd` written by hand asks `key_acts?(key)`. Atalhos and Aparência › Teclas still list the numbers, which are kept, and say that they do not act.
- **Every act stays in reach.** A control that has a letter is one Tab reaches (`LetterKeysTest`). A confirm gate's Aceitar takes ⌘↵ in place of `a`.
- It holds at once: the page's `<body>` says it (`data-letter-keys`), so a page already open obeys after its refresh, and so does a dialog open over it.
  What a refresh leaves as he has it (`data-live-keep`: the setup's ways and tree) takes its controls' keys from the server all the same (`live_controller`).

## 3. Keys

### Global

| Key | Action |
|---|---|
| ⌘K (Ctrl+K outside macOS) | jump menu: go to a screen, open a record by code or title, run an action (E-04). **Not** J or ⌘J. |
| `1`–`7` | areas, by default: 1 Início · 2 Tarefas · 3 Revisão · 4 Planejamento · 5 Portfólio · 6 Documentos · 7 Pessoas (E-05). Every page's number is a default the owner can change (O-09); `8`, `9` and `0` go to extension pages by default, as `QUESTIONS.md` reads Q-21 (the owner accepted this on 2026-12-15, P-06): the next free one, in the order the extensions were turned on; a page keeps its key while others go off, and none is left once all three are taken; a key the owner set wins and never moves (`lib/nav.rb`, P2-12). The owner sets, clears or resets any page's key on Configurações › Atalhos (P3-13), and the key he sets is the sidebar entry's key, so it presses that visible control. Inside Configurações the areas are not on screen, so no number does anything there (P-28) |
| `?` | cheat sheet |
| `` ` `` | activity drawer |
| `n` | the page's "new" (Documentos: nota rápida; Tarefas: nova tarefa; Decisões: nova decisão…) |
| `Esc` | close the dialog, menu or drawer; otherwise go back. Inside Configurações it presses the "<" of the menu (P-28), after an open box of the page, a search with text, and a control of the page with an Esc of its own. It leaves nothing behind that would be lost: while the page holds something not saved, or a token shown once, it stays and a toast says so |
| ⌘Z (Ctrl+Z) | presses the Desfazer of the newest toast that has one, when not typing (E-11); with no such toast it does nothing, since a key presses a visible control |
| ⌘↵ (Ctrl+↵) | save or submit the current form |
| `v` | mostrar tudo: opens, whole, the first value that a gate's line cut, in the dialog or on the open item (#72); any other one is a Tab away. Also "Ler o texto inteiro" of a skill that is not Brain's, on Agentes and in the dialog that turns its extension on. Only while there is one |
| `Tab` / `Shift+Tab` | focus, as the browser defines it. **Never** remapped (E-06) |

### Lists and boards (`navigable_list`, from Fizzy)

| Key | Action |
|---|---|
| `j` / `k`, ↓ / ↑ | next and previous item |
| ← / → | previous and next column (boards) |
| `↵` | open the item |
| `Space` | select or unselect (batch accept in Revisão, proposals only; D-08) |

A list starts on its first item, or on the item its page shows as picked ("O que o agente fez sozinho" starts on the
row whose closure it shows, after ↵ too); the item the keys are on has an outline of its own, apart from the picked
one's background. A filtered board starts on its first column with cards, the one it opens scrolled to,
so between 900 and 1279 px, where the keys are on and the board still scrolls sideways, the selection never scrolls it
back to the first column. ↵ opens the item that has the focus. Where an item begins with a control that acts (an extension's card: its
switch), ↵ presses it only once he has walked to that item: the one a page selects by itself, he did not choose.

Tarefas' number cards have no letter: Tab reaches each, ↵ adds it to the chosen ones or takes it out, and the focus stays on it (P-29), or on the
card he has gone on to by the time the page comes. The keys are then on the cards and not on the board: `j`, `k` and the arrows move nothing until Tab
takes him into the board. A card is a link, so Space scrolls the page, as on any link.

Back on Tarefas, Pessoas, Documentos or the board of opportunities, a list starts on the item he left it from (`returns`, P10-02b). A field inside a list keeps its own keys: a radio its arrows
and Space, a text box all of them; only the jump menu's box walks its list. A page's key goes on acting from a radio or a checkbox, which take no letter.

**A key acts on what he sees and on the item he is at.** Under the activity drawer no key of the page acts but ⌘K, whose menu opens over it, and the toasts' ⌘Z. A control beside a list that is about one of its items names it (`hotkey_about`: Foco's Ajustar
and Tirar, a decision's Substituir), and its key is quiet while the keys are on another one: ↵ picks that one first.
A control of one item is quiet too when the key comes from inside another item, whichever is selected: he ticked the box of one, or Tab took him to its link or button. A list that no key walks
marks its rows (`data-hotkey-item`: the projects and deliverables of Planejamento, the agents, the doors, the points of the matrix, the drafts), and the controls of the open one name it. ↵ and Space on a control press
that control, never the selected item's. In a list that starts without the focus, `j` and `k` take the focus along once it is inside.

A form he gives up, by Cancelar, ✕ or Esc, leads back to the page he opened it from. In a field that already has words the caret starts after them, and a gate that asks for the reason opens in its box, when the whole
dialog is in sight.

### On the focused item (examples; each page declares its own)

| Key | Tarefas | Revisão | Planejamento |
|---|---|---|---|
| `d` | concluir (P3-07) | — | marcar entregável feito |
| `e` | editar | enviar (an export that waits to go to Drive) | editar (gate when structural) |
| `t` | prazo (Prazo, the due date alone) | aceitar todas as propostas (the batch bar) | — |
| `s` | — | aceitar selecionadas (the batch bar) | — |
| `n` | nova tarefa | — | novo entregável (on a project's branch) |
| `m` | para mim (list `mine`) | — | — |
| `a` | — | aceitar (proposal), unir (duplicate pair) | — |
| `x` | — | rejeitar (proposal), manter as duas (duplicate pair), não enviar (export) | — |
| `r` | — | responder (question) | — |

Revisão's `a`, `e`, `x` and `r` act on the open item only while it is the selected one, so `j` then `a` never accepts an
item the keys have left (P3-08). A question's page (the owner's pick L of `pergunta`, P3-08) has `a` to `h` for its
answers, each pressing the answer of its letter (the one after the options is Outra coisa, which opens the owner's own
words; its box takes the focus with it; answers past the eighth stay a click), `x` (Descartar) and, once answered, `u` (Desfazer a resposta). In its
composer ↵ sends the message and Shift+↵ breaks the line; the free answer's field sends on ⌘↵ (Ctrl+↵) only.

A task's page (P3-03) has `e` (Editar) and `t` (Prazo); `d` stays Concluir's, which P3-07 builds, because the owner's
pick of `tarefa` (A) shows "Concluir d" (P-01). P3-07 adds `o` (Reabrir, the TUI's), `x` (Descartar, the map's free key
once `d` is Concluir), `z` (Depois and Tirar de Depois, the TUI's), `c` (Confirmar prazo; on a firm date with an agent's other date waiting beside it, Decidir, which opens its proposal, #69)
and `m` (Para mim). `x` and `o` act at one press, with no dialog and with Desfazer (`⌘Z`), as Revisão's `x` on a duplicate
pair does: nobody is asked why (Q-38). On the
board, the selected card's own controls take `[` and `]` (move it a column left or right, the TUI's previous and next),
`d` (Concluir) and `o` (Reabrir on a done card); every other card keeps its buttons with no key (card_keys). `E-forms-map` gives Concluir `x` and Prazo `d` (rows 14 and 15), but a
pick wins over the map, so Prazo takes `t`, Brain 2's own key for it (the TUI's `t` prazo). Pessoas and Conquistas have
`n` (Nova pessoa, Registrar conquista).

Planejamento (P3-09) keeps `n` for Novo entregável on a project's branch (P3-03, the table above), so Novo objetivo,
which the owner's pick F shows with `n`, takes `o`: one key, one control per page. The chosen project's writes are
Novo projeto `p`, Editar projeto `r`, Declarar progresso `g`, Fechar `f` and Remover `x`; the chosen deliverable's are
Marcar feito or Reabrir `d`, Editar `e` and Estado `s`. A goal's page has Editar `e` (its pick), Declarar progresso
`g`, Fechar `f`, Remover `x`, and Novo projeto `p` on its Projetos tab. Its Exportar tab (P6-04) adds Exportar agora `r`, Trocar (the
folder) `t`, Usar a pasta geral `b` and Desfazer `u`.

What an extension offers on a person's page or for the chosen project (P7-02c; Gerar relatório, with `reports`) takes a letter of `t w y z h m`,
in the order the extensions were turned on: none is another control's on either page. Past the sixth it is a Tab away. A package never names a key.

The records' writes (P3-10) take Brain 2's TUI keys where it had them (Pessoas: `e` editar, `a` alias): a person's card
has `e` (Editar), `a` (Apelidos) and `u` (Unificar com…; the owner's own card only `a`); Decisões has `n` (Nova decisão)
and the open decision, while in force, `s` (Substituir); the win the address names has `e` (Editar). A gate's dialog that
opens over a form's dialog (Substituir's reason, Unificar's confirm) is the one on top, so it takes the keys: `a` there
is Aceitar, never Apelidos behind it.

A declarative extension's page (P7-01f) has the same keys whatever the package: `n` (the first field of the form that registers a record), `e`
(Exportar) and `u` (Desfazer a exportação) on the board, `b` (Voltar ao quadro) and `e` (Editar) on a record, and `v` for a text that was cut. A move takes a letter of
`m p o r s t w x z y h`, in the package's order: on the selected card, and on the record's page. A move past the eleventh is a Tab away. A package never names a key.
On a timeline or a list (P7-01g), `j`/`k` walk the records and ↵ opens the selected one in its place, or closes it; open and selected, it has `b` (Fechar), `i` (Editar, since `e` is
Exportar on the same page) and its moves' letters. A reading of Brain's (P7-02, `/relatorios`) has Gerar de novo at the first letter its moves leave,
`m` when it has none, Comentário at `i`, and Exportar at `e` once a report is open; on a record's own page Editar is `i` too when Exportar is there. The notice of an address of no record has `b` too, and a column of the board, whole, has `b` (Voltar ao quadro).
Enter on a control of a row that Tab reached presses that control, on every list the keys walk.

Documentos' drop zone (P3-12c, the owner's pick B of `documentos`) has `o` (Copiar: the original stays) and `m` (Mover para o
Brain), which choose what Enviar does, and `e` (Escolher arquivos, P3-12d: the system's window, and what he picks there goes at once, as copies); ⌘↵ (Ctrl+↵) in the paths field presses Enviar, and ↵ there breaks the line; `c` is a live job's Continuar on the same page. The move's gate has the gate's own
`a`. The page's own `n` is the quick note, a text note that enters the inbox as an original (P3-12b) — the keycap goes
with the note, never with Enviar — and `t` is Marcar todos como vistos, which is there only while the block "Novos,
ainda não vistos" has a row.

Its "Todos os originais" (P3-17, the owner's pick B of `documentos-navegar`) has `/` (the search), `t` (Tipo), `e` (Pessoa), `p` (Projeto) and `i` (Período), each
opening its filter's options with the focus on the first, or closing them, `l` (Limpar filtros, or Limpar a busca, or Limpar tudo) and `m` (Mostrar mais). The drop zone's
`o`, `m` and `e`, and Marcar todos como vistos' `t`, are of the inbox's tab, never on this one. In the field Esc clears what was typed, and `↓` goes to the list; on the
options Esc closes them; from a filter `j`, `k` and the arrows go to the list, where they walk the rows and `↵` opens one. Tab reaches each option and each chosen filter's way out.

The reader's "Ler de novo", there only while Brain could not read that PDF (#68), is `l`. Its "Marcar como visto", there
only while the original is still new (P3-12b), is `s`, and "Descartar com motivo", there while it waits in the inbox, is
`x` — the reason gate's own dialog opens over the page, and ⌘↵ is its Aceitar. On a quick note no agent has read, Editar is `e`
(P3-16c): the note's own form, over its page.

Foco (P6-02b, the owner's pick A of `foco`) has `r` (Planejar semana, or Recalcular), `j`/`k` and `↵` to pick a block, and on the
picked block `e` (Ajustar, the keyboard's way to what dragging does) and `x` (Tirar do plano). `b` downloads the plan as his
calendar's file (P6-02d), `p` is Pôr na agenda (or Atualizar a agenda, or Conferir e repor) and `t` is Tirar da agenda, each opening its gate (P6-02e).

Pastas no Drive (P6-06a, the owner's pick B of `drive-pastas`) has `r` (Escolher a pasta, or Trocar a pasta). On one opportunity's own page there
`p` is Criar a pasta (or Conferir e repor) and `t` is Desfazer, each opening its gate; on the list, where each card has its own, Tab reaches them. Its one-pager has `o` (Escrever o one-pager, or Conferir e repor), which opens its form, `u` (Atualizar o Resumo, or Conferir o Resumo, P6-06d), which opens its gate, `l` (Acrescentar ao Resumo, while it lacks a row a newer Brain brought and nothing Brain knows is in the way, P6-06k), which opens its gate, `s` (Deixar uma sugestão), which opens its form, `c` (Conferir as sugestões, while one waits), which opens its gate (P6-06h), and `z` (Desfazer, P6-06c); each line of its Resumo that is his has its own Deixar como está, Voltar a perguntar or Voltar a atualizar (P6-06j), which Tab reaches. Beside them `a` is Deixar o Auto-sync criar, which
opens its gate, and `x` is Parar, while that yes stands (P6-06b). Of the closing of a folder (P6-06f), `f` is Ver o que há dentro, Pôr na lixeira or Fechar a pasta and `d` Desfazer o fechamento or Já restaurei: conferir, each opening its gate; `m` is Agora não and `b` Trazer de volta. Of its name after the title changed (P6-06i), `n` is Mudar o nome or Ler o nome de agora and `v` Desfazer o nome, each acting at once; over a name somebody gave, `n` is Trocar pelo nome do Brain, which opens its gate.

Portfólio › Processos (P3-11a, the owner's pick C of `processos`) has `n` (Novo processo, the page header's action). A
process's page has `e` (Editar), `x` (Aposentar, which opens the reason gate's dialog, whose submit is ⌘↵) while the
process is active, and `o` (Trazer de volta) once it is retired. The maturity buttons of the detail (1 to 5, the pick's)
have no key: one per process, so the edit is the button itself, a Tab away, and Desfazer in its toast (⌘Z) takes the
change back.

Portfólio › Mapa (P6-03e, the pick A of `mapa`) has `e` (Exportar mapa) and `u` (Desfazer, on the line of the export that stands).

Portfólio's opportunities (P3-11b, the picks A of `oportunidades` and `oportunidade`) have `n` (Nova oportunidade) on
the board's tab. An opportunity's page has `e` (Editar), `r` (Renomear, the title's own command and event), `p`
(Promover, which opens the promotion's form; its submit then passes the structural gate's dialog, ⌘↵), `c` (Confirmar
o ICE, the suggestion as it stands) and `i` (Dar notas do ICE, the three axes against the rubric), and `f` (Reforçar
com fonte). The board's cards carry Mover and Editar with no key: one pair per card, so j/k and ↵ walk and open, and
the record's page carries the keys above.

Arquivos › Ligar (P3-11c, the document links of K-02) is `l` on an opportunity's page and on a process's page — the
Core command's form over the record's page. Brain 2's TUI used a capital `L` for the same act; Brain 3's keys are one
lowercase letter or digit, and `l` is free on both pages. Each link row's Desligar has no key: one per row, like the
board's Mover, and the link comes back in the toast's Desfazer (⌘Z).

A live job's card (P3-06, spec/04 §6), on the run's page (`/execucoes/:id`), has `t` (Tentar de novo, on a failed
step), `c` (Continuar, on an interrupted run) and `x` (Cancelar o trabalho, while the run is unfinished). The tasks that embed
the card on another page declare its keys there with that page's own, so none clashes (a task's page already has `t`,
Prazo).

The activity drawer (`` ` ``, the owner's pick D of `atividade`) opens on its filter by who acted, a row of tabs: ← and →
press the previous and next one (Todos, Você, Agente, Auto-sync, Extensões, Sistema), from the filter, and Tab goes on to
the rows' links and Desfazer. The arrows are the tabs' own (WAI-ARIA), so the drawer takes no letter: it sits over every
page, and a letter of its own would take one from every page under it. Esc closes it.

The /ask panel (`perguntar` B, P5-05), a dialog over the page that owns the keys while it is open, and the same content
on `/perguntas` and `/perguntas/:id`, has `s` (Sessões, or ← Conversa from the list), `n` (Nova conversa), `r` and `x`
(Renomear and Apagar the open session) and ⌘↵ (Perguntar; ↵ in the box sends too). In full mode on a provider that reflects,
`f` (Refletir) submits the same box for the memory's reflection on the question (P5-07b). The rows of the sessions list
keep their own Renomear and Apagar without a key: j/k walk the rows and ↵ opens one.

Configurações' pages that act declare theirs too:

| Key | Saúde | Instância | Atualização e Novidades | Conexões |
|---|---|---|---|---|
| `f` | Corrigir tudo o que é seguro | — | — | — |
| `r` | Checar de novo | — | — | — |
| `s` | Pacote de suporte | Pacote de suporte | — | Sondar as ferramentas (Sondar de novo once a probe stands; disabled while a probe run is unfinished) |
| `u` | — | Desinstalar… (opens the gate; its own submit is mouse-only) | — | — |
| `i` | — | Importar do Brain 2 (only while `brain2_import` is on) | — | — |
| `p` | — | — | Procurar atualização | — |
| `a` | Sincronizar agora (only while the auto_sync card warns) | — | Atualizar agora (only while a version waits) | — |

Importar do Brain 2 (P9-01b, the owner's picks A of `imp-origem` and D of `imp-relatorio`) has `o` and `r` (its tabs, Origem and
Relatório de conferência), `i` (Voltar para Instância) and ⌘↵ (Conferir e importar, whose gate has `a`, Aceitar; once there is something here, Ver as chaves in its place, with the same gate, P9-02; on an installed Brain both are there, ⌘↵ is Conferir e trocar and `k` Ver as chaves, P9-01c). The report has
`h` (Ir para o Início) and `c` (Continuar a configuração, which gives way to the live job's `c` while there is no report), and, after an import that took this Brain's place, `v` (Voltar para a anterior) and `b` (Abrir Backup), and `x` (Apagar a cópia) while the temporary copy of a Brain 2 that does not match is there (P9-01d; a comparison that was cut has its live job there too, whose Continuar is `t`). In the
setup, the import's own step has `i` (Importar do Brain 2).

The import's third tab, A troca e a volta (P9-03a, the owner's pick A of `imp-troca`), has `s` on the three pages, and the report `u` (Usar o Brain 3…). On it: ⌘↵ (Usar o
Brain 3, or Parar o Brain 2 de novo, or Trocar assim mesmo), `n` (Importar de novo), `g` (Ir para o relatório), `v` (Voltar para o Brain 2, once there is something to put back) and `b` (Abrir Backup); the live job keeps `t`, `c` and `x`. Instância has
`v` (Ver a troca e a volta) while something of Brain 2's is kept.

For who switched before a part of the switch existed, ⌘↵ on A troca e a volta is Completar a troca (P9-03b).
After the switch, `m` is Abrir Memória, while this Brain's memory waits for him (P9-03d).

Extensões has `n` (Criar com seu agente) and `m` (Abrir o modo desenvolvedor), and Criar com seu agente (P7-04) has `c` (Copiar o pedido). At a draft (P7-06d) it has
also `p` (Abrir prévia, or Entrar na prévia; P7-06f), `x` (Cancelar or Fechar e apagar the preview, or the demo in its way), `i` (Instalar como local, or Atualizar a instalada), `u` (Publicar no catálogo…, whose dialog has `c`),
`n` (Pedir outra) and `d` (Apagar o rascunho…). From one of the drafts, when there are more, j/k and ↵ walk them.

Agentes (P4-08, the owner's pick C) has, on the agent its detail shows, `o` (Conectar), `p` (Testar agora) and `d`
(Desconectar, which asks the browser's confirmation first). The live job's card it embeds keeps its `t`, `c` and `x`, so
none of the page's own takes them; the config folder's Salvar is ↵ in its field. `r` (Tirar) is the selected rule's, of what he
let the agent do: the first, until j/k move it from inside the list.

Backup (P6-05a, the owner's pick B) has `b` (Fazer backup agora, off while one is under way), `o` ("Onde e quando", which
opens and closes the form), `s` (its Salvar, a key only while the form is open), `p` (Mostrar na pasta, of the selected copy:
the newest, until j/k move it from inside the list), `r` (Restaurar…, of that same copy, which opens its gate), `v` (Voltar para a
anterior, of the Brain kept last, until j/k move it from inside that list, which opens its gate), `x` (Apagar de vez…, of that
same kept Brain, whose gate asks him to type ok; off while a backup or a restore runs, when `x` is the live job's) and, while the weekly copy is off or waits for his consent, `l` (Ligar or
Autorizar em Portas). The live job's card keeps `t`, `c` and `x`.

Celular (P8-16, the owner's pick A of `celular`) has, at the step he is in: `o` (the page the extension leads to, or Abrir Extensões) and `v` (Já instalei, Conferir de novo); `t` (the box he ticks before the address is on) and `l` (Ligar o endereço, Desligar,
or the switch); `n` (Autorizar um celular, Mostrar outro código) and `Esc` (Cancelar, Agora não); `s` (É este, autorizar) and `x` (Não é o meu). Of the selected phone, the first until j/k move it from inside the list, `r` is Tirar o acesso and `e` Mudar o nome, and `z` is
Tirar o acesso de todos. Each opens a question in its place, where `s` does it (⌘↵ saves the name) and `Esc` leaves it; the rows have no key while it is open, nor while a code waits. `p` is Pedir de novo para tirar while an address could not be taken back and no way is on.

Limites dos agentes (P4-16) gives no key to its switches, one per row and one per subject: j/k walk those in view, the subjects' and the
open ones' rows, and Space or ↵ presses the one reached. The focus stays on a switch after it is pressed. A subject opens with ↵ or Space on its title, a Tab away.
The rest of it (P4-16b) has `/` (the search, which `Esc` clears wherever the focus is; once it is empty, `Esc` is the menu's "<"), `r` (Voltar ao começo, while he has changed something) and `p` (Permitir, of the last
refusal that a switch would let through, the one the closed list shows, and only once it has been there a second, §1). The others' Permitir, each row's Voltar and Mudadas por você are a Tab away.

Fontes (P3-13) has `n` (Nova fonte), and Portas has `l` (Ligar a porta, which opens the confirm gate, whose Aceitar is
`a`) or `d` (Desligar a porta) for the door it shows; on Exportações (P6-08), `t` (Trocar, of the folder typed) and `b` (Usar a pasta
do Brain, while it is another). Perfil (P3-13) has `e` (Editar, on Você), `a` and `x` (Aplicar and Descartar the change an agent proposed, while one
waits; the same letters as Revisão's aceitar and rejeitar) and `n` (Nova área, on Áreas). Atalhos gives no key to its own
lines: one Salvar per page, and a number key there would collide with the keys it sets; nor to its switch of the letters, which a letter could not turn on again.

Configuração, the setup wizard (P8-04a), is outside the shell and has no global key but `?`. Every step has ⌘↵ (Continuar),
`v` (Voltar, from the second step on) and `q` (Sair e continuar depois). Boas-vindas has `a`, `b`… (Escolher, on the cards in
their order); while there is a demo, its card's letter presses Abrir a demo, Tentar de novo or Abrir outra, and `x` Cancelar,
Fechar e apagar or Apagar o que sobrou (P8-04l). The band on the demo's own pages stays off the keys.
A step that can be skipped has `u` (Pular). Sobre você has `p` (Pedir a proposta) and, while a proposal waits
in its place, `a` (Aplicar) and `x` (Descartar), as on Perfil; ⌘↵ works from inside its boxes, where ↵ breaks the line.
A máquina (P8-04f) has `l` and `r` (Auto-sync's switches, as on Rotina), `i` (Iniciar o Brain com o sistema, where a login
opens this Brain) and `m` (Conferir a máquina, off while one runs); the live job's card keeps `t`, `c` and `x`.
Instalar como app (P8-04g) has `u` (Agora não), and its panel, there and on Aparência › App, `i` (Instalar o Brain como app,
only while the browser offers it) and `o` (Usa outro navegador?).
Seu agente has `a`, `b`… (Escolher, on the cards in their order, while he has picked none), then `o` (Conectar) or `p` (Testar
agora), as on Agentes, and the live job's `t`, `c` and `x`; a stage folded away takes its keys with it. On O que você quer usar
the switches are reached by Tab. Conectores e fontes has `s` (Sondar as ferramentas, as on Conexões, while Google is on and an agent
can answer) and the live job's `t`, `c` and `x`; its ticks, fields and links are reached by Tab. Memória has
`i` (Instalar a memória) or `p` (Reparar, when the server does not answer), the live job's `t`, `c` and `x`, and `d` (Copiar
diagnóstico) on the failure's card; the modes and the providers are reached by Tab, as on Configurações › Memória. On an Intel
Mac, Vetores neste computador is off there, still reached by Tab, and a screen reader reads why (P5-12). On
Você e sua rotina, Acrescentar turno is ↵ in its fields and each Tirar is reached by Tab, as on Rotina. While Brain has no
owner, `q` on every page of the shell presses Continuar a configuração, in the sidebar's foot: the key that leaves the setup
comes back to it, so no page may use `q` for something else. Pronto (P8-04k) has these alone: its ⌘↵ is Abrir o Brain, and its links are reached by Tab.

Objetivos e projetos, a step of it (P8-04h), has `n` (Objetivo, a new one) and `c` (Aprovar e criar). In a line's field, ↵
presses the button that adds a line under it, or the next deliverable, and ⌘↵ presses Continuar; each ✕ is reached by Tab.
Its three ways are `d` (Descrever), `s` (Subir um arquivo) and `f` (Fazer à mão), and a way out of sight takes its keys with it (card_keys, P8-04i):
`n` and `c` are Fazer à mão's, and `p` (Pedir o rascunho, or Guardar with no agent; ⌘↵ in its field) the other two's. The draft has `a`
(Aceitar e ajustar à mão), `o` (Pedir de novo) and `x` (Descartar). While the agent works they are away, and the live job has `t`, `x` and
`r` (Continuar, whose `c` is the tree's here).

Memória (P5-10a, P5-10b, P5-10h, the owner's pick C) has `s` (Sincronizar agora), `r` (Reconstruir…, which opens the
preview whose Reconstruir is mouse-only), `p` (Reparar), `m` (Modelos mentais, the switch, in full mode only, P5-13) and `u` (Atualizar, which opens its gate, whose Aceitar is `a`
while the dialog is open; the pick showed `a`, and §1's rule moved it, #203); each part's Testar and Trocar stay per
row. The live job's card it embeds keeps its `t`, `c` and `x`.
Its two places on top (P5-14, `memoria-servidor` A) have `o` (Usar outro servidor…, or Trocar endereço ou chave), `t` (Testar, or Testar de novo; with no
key while a live job's Tentar de novo has it), `g` (Usar este servidor, once the test passed; ⌘↵ in the form) and `h` (Voltar para este…, whose dialog has ⌘↵ and Esc).
↵ in a field tests, and Esc is Cancelar.

Port the rest of Brain 2's per-page keys from:

- the panel's key bar (`brainlib/assets/src/*.js`);
- the TUI key maps ([`reference/v2/v2-inventory/10-tui-changelog.md`](../reference/v2/v2-inventory/10-tui-changelog.md)).

If a Brain 2 key conflicts with this table, this table wins, and so does the key the owner's prototype pick shows for a
control (P-01), over this table and over `E-forms-map`. A page may not reuse a global key for something else.

## 4. Rules the code enforces

- **Ignore typing.** Keys never fire inside inputs, textareas, selects, contenteditable or IME composition. The
  exceptions are Esc and ⌘↵, which have meaning in forms.
- **A form's dialog** (`forms/_dialog`) is the extensions' dialog with fields: Esc presses its visible Cancelar and
  ⌘↵ (Ctrl+↵) its submit button, from a field too. It opens with the focus on its first field that is not a combobox
  (whose list would open with it), or on the first that is wrong when a save comes back refused. Cancelled, it gives the focus back to the control that opened it, when he left by a key ([`ui-style.md`](ui-style.md) §8). A ↵ pressed again, or still held, from the control that opened it sends nothing: in a field, ↵
  submits only after another key, a press or some text (dictated, pasted) in the dialog, while ⌘↵ and the button always do. A gate's ⌘↵ waits a second instead (§1). A gate opens with the focus off its
  approving button. A combobox in it keeps its own keys while its box has the focus
  (the second exception to "ignore typing", with Esc and ⌘↵): **↓ ↑** move through the options and open the list,
  **↵** picks the highlighted one (and does not submit the form), **Esc** closes the list and only the list (a second
  Esc cancels the dialog), **Backspace** in an empty box takes the last chip back. "Nova pessoa" is the people list's
  last option, so ↓ and ↵ reach it; it has no key of its own because it is an option of a list, and each option is
  also a click.
- **Order of handling:** jump menu open → open dialog (Esc closes it) → focused field → page keys → global keys.
- **One owner per key per page.** Two visible controls with the same key on the same page are a test failure.
- **Mobile is mouse and touch only** (E-21). `navigable_list` and `keycaps` do not load on mobile (Fizzy's
  `shouldLoad` pattern). Controls stay, keys go.

- **A page with no script** ("O Brain está parado", which the service worker keeps) has no hotkeys and declares none. Its one control takes
  the focus when the page loads, so **Enter** presses it.

## 5. Tests (M-02)

1. **Every key has a visible control.** On every page of the demo, at the desktop viewport, every element with
   `aria-keyshortcuts` is visible, enabled and unique, and its key lands on it.
2. **Every action has a key.** Every control that sends something, named (`data-command`) or not, has a key, or is listed in
   `test/system/keyboard_allowlist.yml` with a reason; a button that only a script answers is in
   `KeysEqualControlsTest::GESTURES`, with its own. That test reads the markup of every page and every form. Destructive actions in menus may stay mouse-only only if the
   menu itself has a key.
3. **Key equals click.** For a sample per command family, pressing the key produces the same request, event and
   DOM as clicking.
4. **Shift reveals and does not shift.** Holding Shift shows keycaps, and element bounding boxes do not move.
5. **The cheat sheet equals the controls.** `?` lists exactly the page's `aria-keyshortcuts`.
