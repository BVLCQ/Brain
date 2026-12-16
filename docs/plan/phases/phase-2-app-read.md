# Phase 2 — The app, read-only

**Goal:** every Brain 2 page exists in the browser, read-only, on the final shell and design system, over the
imported demo. The owner can read his day in Brain 3.

Every task follows [`../../design/ui-style.md`](../../design/ui-style.md) and [`../../design/keyboard.md`](../../design/keyboard.md),
starts from the screen's prototype pick (P-01: [`../../prototipo/escolhas.js`](../../prototipo/escolhas.js), read as
[`../../prototipo/README.md`](../../prototipo/README.md) § "Reading a pick" says), and carries live evidence: both
viewports, both themes. Inventory: [`../../reference/v2/v2-inventory/04-panel-ui.md`](../../reference/v2/v2-inventory/04-panel-ui.md).

**Exit:** every page renders the demo in both themes with no `undefined`/`NaN`, one `h1`, axe AA clean, keys equal to
controls, and the render times measured with their targets set.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P2-01 | Design system | Tailwind v4 + vendored daisyUI 5; `themes.css` with Brain 2's tokens (both themes; choose the `*-content` colours for AA); `tokens.css` (closed type scale, fonts, `@theme inline` semantic tokens); the `b-*` layer; one icon set (Heroicons or Lucide, recorded in stack.md); a dev-only `/styleguide` with every component in both themes; static tests (colour literals, type scale, `b-*` referenced); axe-core in system tests; evaluate Fizzy's Trusted Types helper | the styleguide screenshots in both themes; the static tests green | E-14, E-19, U1, U2, U15 | P1-19 |
| P2-02 | Owner session and local security | launcher one-time code → `HttpOnly`, `SameSite=Strict` cookie; `/dev/session` in development and test only; `config.hosts` loopback; foreign-`Origin` refusal; CSP with no inline script; `frame-ancestors 'none'`; CSRF; then P0-09's last item: `BRAIN_PREVIEW=1` signs the demo owner in on the preview (Q-09 A), and the platform's `tailnet: true` puts it on the tailnet | request tests per rule; `dev_routes_test` green; the preview's `/release` answers over the tailnet behind the sign-in | L-01, L-02 | P1-03 |
| P2-03 | Shell | layout; sidebar from the `lib/nav.rb` registry (Core entries; extension entries arrive with P2-12; number keys, review badge, status dots, theme, version → Novidades); off-canvas below 900 px; banner slot; toasts container; page header pattern; activity drawer (read); static tests `locales_test`, `no_command_strings_test` and `html_safe_test` ([`testing.md`](../../engineering/testing.md) §5) | system test of the shell on desktop and mobile; nav single source; the three static tests green | E-05, E-10, E-21, U9, B-11, L-07, M-06 | P2-01, P2-02 |
| P2-04 | Keyboard foundation | `hotkey` (Fizzy's, extended); `hotkey_button_to` / `hotkey_link_to`; Shift keycaps (`b-keycap`, no layout shift); `?` cheat sheet from the DOM; `navigable_list`; ⌘K jump menu (go to screens, open records by code or title, legacy codes too); keys off on mobile | the five keyboard tests in keyboard.md §5 green on the shell | E-01 … E-06, U10 | P2-03 |
| P2-05 | Início (Cockpit) | "Seu dia" (the `agent_text` renderer: `##` sections, lists, ID tags from the data, plain-text fallback on malformed code spans; up to 3 sections open, then "Mostrar tudo"); "Precisa de você" (top 5, first expanded with its gate shown read-only); three numbers; today and the next 7 days; recent wins; goals strip; link to "O que o agente fez sozinho" | system test on the demo; untrusted-text and malformed-code-span fixtures render safely | E-08, E-20, E-22, M-06, U13 | P2-04, P1-18 |
| P2-06 | Tarefas | board (Depois · A fazer · Fazendo · Bloqueada/aguardando · Feita 14 dias) and list view; the KPI strip as filters; Aguardando (age); Observando; the task page with its history from events; provenance chips | system tests; sentence-case card titles (L-09 CSS test) | E-20, G-10, L-09 | P2-05 |
| P2-07 | Revisão | the unified queue with one anatomy, filtered by kind; the question page with its thread; proposal pages; gates shown read-only | system test per item kind | D-09, E-09 | P2-05 |
| P2-08 | Planejamento | tree: goals → projects → deliverables; progress, computed with the declared value beside it; health; late deliverables; each deliverable's own files (one row per document); **Fora do plano** | system test; L-05 test on the demo | E-08, K-01, L-05 | P2-05 |
| P2-09 | Documentos and the reader | inbox list; all originals by kind and date; the reader with **Original · Resumo** tabs; "Mostrar na pasta", the same label on every system (O-08; inert reveal only, never executing scripts or arbitrary IDE commands); when the file is gone from its folder (`Original.missing_files`, P1-22), "Mostrar na pasta" says the file is missing | system test on a demo artifact; L-05 rows; refusal on executable open | E-16, E-17, O-08 | P2-05, P1-22 |
| P2-10 | Pessoas, Decisões, Conquistas, Linha do tempo | person pages (owes, is owed, decisions together); decisions table (superseded struck through); wins by week; timeline by day with filters | system tests | K-03 | P2-05 |
| P2-11 | Configurações (read) | every section of [`spec/04`](../../spec/04-ui.md) §4, read-only; Saúde lists the checks from the model | system test; secrets show only "definida"/"ausente" | B-07, B-12, M-05 | P2-03 |
| P2-12 | UI extension points | the `lib/nav.rb` registry with extension entries and their default number keys (O-09: the Core pages keep `1`–`7`; an extension page gets the next free key of `8`, `9`, `0` in the order the extensions were turned on, and none when all three are taken; a key the owner set wins and never moves; the editor is P3-13); pages; record tabs; Início blocks; review item kinds; ⌘K actions; settings panels; health checks; wizard steps | the shell, keyboard and route-sweep tests pass with a test extension on and off; the default number keys follow O-09 | N-01, E-02, E-08, E-09, O-09 | P1-05, P2-03, P2-04, P2-07, P2-11 |
| P2-13 | Portfólio (in the `processes` and `opportunities` extensions) | Visão geral (KPIs, clickable funnel, by area, by goal); Oportunidades board plus a lateral row; Processos (hours per month); Matriz (impact × ease, rubric); Mapa; Áreas (a list with their numbers that links to Configurações › Perfil › Áreas, O-01); opportunity and process pages | system tests; suggested ICE in pink; Áreas links to Perfil › Áreas | K-02, U15, O-01 | P2-05, P2-12 |
| P2-14 | Live updates | Turbo Stream broadcasts after commits (counts, cards, drawer entries); Solid Cable | system test: a write from another session appears without a reload | E-13 | P2-06 |
| P2-15 | Quality and performance pass | route sweep in both themes (no `undefined`/`NaN`, one `h1`, axe AA, no console errors); every empty state teaches the next step; measure Início on the demo and on `demo:scale` and set the targets; `docs/reports/phase-2.md` with try-it recipes | the sweep green; targets recorded with their measurements | E-19, L-19 | P2-01 … P2-14 |

**P2-04 checklist** (the rulings are E-01 … E-06, E-21 and U10; P-06 accepted keyboard.md § Number keys; the screens
are the owner's picks `jump` B and `atalhos` A):

- [x] `hotkey` is Fizzy's controller, extended: it also ignores IME composition, selects, contenteditable and any
  control behind an open dialog.
- [x] `hotkey_link_to`, `hotkey_button_to` and `hotkey_options` (for a plain `<button>`) write the binding and
  `aria-keyshortcuts` together. ⌘K and Ctrl+K are bound together; `?` and the backtick are key names registered in
  `controllers/application.js`.
- [x] The shell's keys: each numbered area's key, from `lib/nav.rb` (never a second list); ⌘K on the sidebar's
  Ir para…; the backtick on the page header's Atividade; `?` on its new Atalhos desta página button.
- [x] Holding Shift shows a `kbd` keycap (`b-keycap`) at each keyed control's corner, in a fixed layer over the page,
  so nothing moves; releasing Shift or leaving the window hides them.
- [x] `?` opens the cheat sheet (pick A): the global keys beside this page's, read from the visible controls'
  `aria-keyshortcuts` each time it opens; the keys without a button show only on a page with a navigable list.
- [x] `navigable_list` (Fizzy's, trimmed): j/k and the arrows walk a list, ←/→ the columns of a board, ↵ opens,
  Space selects; from a text field only the arrows and ↵, so letters still type.
- [x] The jump menu (pick B): one ranked list (`JumpMenu`), the exact code first in any accepted form (legacy ones
  too), then titles, records before screens, then text, each with its reason; `/ir-para` answers the dialog's frame.
- [x] No keys below 900 px or on a phone (Fizzy's `shouldLoad`): `hotkey`, `keycaps` and `navigable_list` do not
  load, and the controls stay.
- [x] Tests: the five of keyboard.md §5 in `test/system/keyboard_test.rb` (on every shell page), the jump menu's
  keys and axe in both themes, keys off on mobile; `HotkeysHelper`, `JumpMenu` and `/ir-para`.
- [ ] Left to later tasks: the actions in the jump menu and ⌘↵ (Nova tarefa with P3, Perguntar ao Brain with P5-05,
  the extensions' with P2-12); goals, projects, proposals and questions found by title (they are not in the search
  index, so only their code finds them); the record pages the results open (P2-06 … P2-10); Início's one-time
  "Segure Shift" hint (P2-05); ⌘Z and ⌘↵ (P3); `n` and each page's own keys, with their pages.

**P2-05 checklist** (the rulings are E-08, E-20, E-22, M-06 and U13; the screen is the owner's pick A of `inicio`,
"Cockpit em duas colunas"):

- [x] `/` is the Cockpit in pick A's two columns: Seu dia and Precisa de você on the left; the three numbers, Hoje e
  próximos 7 dias, Conquistas recentes, Objetivos and the link to "O que o agente fez sozinho" on the right (the
  README's reading of pick A puts the week and the wins under the numbers); one column below `lg`. Every part comes
  from P1-18's `Cockpit`, materialised by the controller, so the page asks no query of its own and the same number of
  queries for any number of tasks or codes.
- [x] `AgentText` reads agent text (`#`/`##` sections, `###` labels, `-`/`*`/`+` and numbered lists, paragraphs, code
  spans) into pieces; the `agent_text` helper prints them with tag helpers only, escaped, never `raw` or `html_safe`.
  Terminal escapes, C0/C1 controls and bidi overrides are stripped; U+2028, U+0085, form and line feeds end a line,
  U+2029 a paragraph. A line with a code span left open is shown as the agent wrote it; anything that fails falls back
  to the whole text as plain lines.
- [x] A code becomes a tag only when it names a record Brain holds (`AgentText::Tags`, looked up together, a fixed number of queries per kind of record): a `b-code`
  link to its page (`Nav.record_path`), the record's title and status on hover and for screen readers, and a late or
  blocked status beside it. A code no record holds stays text.
- [x] Seu dia opens three sections; the others sit behind "Mostrar tudo · N seções", a native `<details>` with no key
  (it acts on nothing but the page, like the theme switch).
- [x] Precisa de você: the queue's count, the first item open in full (kind, code, provenance, age, why, its source
  linked when Brain holds the original, and its gate read-only: the effect, a door's exact text, a question's options),
  the other four in one line each, and "Ver os N itens em Revisão" past five. `ReviewQueue::Item#gate` names each
  item's gate (`confirm`, `structural`, `exact_payload`, `answer`, `merge`).
- [x] The three numbers (E-20) each open Tarefas on its filter (`?filtro=abertas|atrasadas|outros`); goals show their
  ring, health and the risk's reason or the next deliverable; "O que o agente fez sozinho" counts today's autonomous
  changes nobody undid (`Cockpit#done_alone`).
- [x] The one-time hint of keyboard.md §2, "Segure Shift para ver os atalhos.", on a computer only: Entendi hides it,
  and holding Shift retires it from the next visit without moving the page.
- [x] A project's health no longer needs the owner's record (`Project::Trackable#owners_late_tasks`), so Início renders
  on a fresh install.
- [x] Tests: `AgentText` and `agent_text` on the untrusted and malformed-code-span fixtures
  (`test/fixtures/files/agent_text/`), `Cockpit`'s new parts, `ReviewQueue::Item#gate`, `Nav.record_path`, an
  integration test of every block, and a system test on desktop and phone with axe in both themes.
- [ ] Left to later tasks: answering, accepting and rejecting inline (P3-08; until then each item opens in Revisão);
  "Nota rápida (n)" in the header (P3); the record pages the tags and chips open (P2-06 … P2-10) and Tarefas reading
  `filtro` (P2-06); "O que o agente fez sozinho" itself (P3-15); the Foco da semana block (P6-02, through P2-12's
  Início-block point); the first-run state (P8-04); the JSON face of Início (B-12); live updates (done in P2-14).

**P2-06 checklist** (the rulings are E-20, G-10 and L-09; the owner's picks are `tarefas` A and `tarefa` A, with his
change to `tarefa`: "A, mas com a "linha do tempo" da letra D."):

- [x] `/tarefas` (pick A, "Quadro com a faixa de filtros"): Brain 2's eight KPI cards on top, the five columns under
  them (Depois · A fazer · Fazendo · Bloqueada / aguardando · Feita (14 dias)), then Aguardando de outros and Observando
  side by side. The strip keeps Brain 2's eight cards (pinned by `tarefas_naming_test` and `docs/board/board.json`), not
  the prototype's six. `Task::Board` reads every part, materialised by the controller, so the page asks no query of its
  own and the same number for any number of tasks.
- [x] The KPI strip as filters (E-20): each card is a link to `?filtro=<kpi>` and the card that is on turns it off;
  `Task::Board.new(filter:)` keeps the cards its KPI counts (`hit?`, the predicate the number counts with), and
  `shows?` keeps the parts it filters: Aguardando outros only what others owe, the other KPIs only the board. A filter
  with nothing says so, with the way back. Início's three numbers land here. One of them does not match its filter:
  Início's "Minhas abertas" counts parked tasks (`Cockpit#numbers`, `Task.active.mine`), while `?filtro=abertas` leaves
  them out (`hit?`), so the number can be higher than the cards it opens. Neither count changes until the owner answers
  Q-35 ([`QUESTIONS.md`](../QUESTIONS.md)).
- [x] Cards (L-09): code, "alta", the title in sentence case (`text-base`, 600, no transform), when it is due (late in
  red, a suggested date in its own colour, U15, a parked task with no urgency, a done card's day) and its effort, its
  project and its open blockers (`Card#blocked_by`). Column headers are the only uppercase, as section labels.
- [x] The list view (`?vista=lista`, the Do's "list view"; pick A has none, so the rows are pick B's): the same cards
  one row each (code, title, due, project, effort), grouped under their column; the filter is kept across views.
- [x] Aguardando de outros with each task's age (days since anything last happened to it, Brain 2's aging_days), whose
  it is and when it is due; Observando with whose it is.
- [x] `/tarefas/TASK-…` (pick A with D's timeline, `Task::Page`): the header says where the task sits; fields (list,
  column or who owes it and its age, due with the suggestion's reason, effort, priority, project and deliverable,
  people, when and how it closed, origin, link), Bloqueada por (open first) and Notas over the Linha do tempo (its
  source, then every event of the task, oldest first, in the activity drawer's words with what it carries and its
  provenance); Proveniência and Desbloqueia on the right. A dropped task says why. Any accepted form of the code opens
  it; an unknown one is a 404.
- [x] Keys: on the board ←/→ walk the columns, j/k the cards and ↵ opens one; j/k and ↵ on the list
  (`navigable_list`, whose board mode now listens for the keys of its columns' cards and hands the focus to the column's
  first card). Off below 900 px.
- [x] Tests: `Task::Board`'s filter, `shows?` and card fields, `Task::Page`; an integration test of every block, the
  filter, the list, the empty states, the 404 and constant queries; a system test on desktop and phone with the L-09
  CSS test (computed `text-transform`, weight and size of every card title; the column labels uppercase), the keys and
  axe in both themes; the keyboard tests now sweep Tarefas, its list and a task's page.
- [ ] Left to later tasks: every write (P3-03 and P3-07: Nova tarefa (n), moving cards, Concluir (d), Editar (e),
  Adiar, Descartar, Chegou, Para mim, Parar de observar); the "Entregáveis atrasados" box of the prototype (Brain 2's
  Atrasadas counts tasks only; Planejamento shows late deliverables, P2-08); the prototype's line of others' late
  tasks under Atrasadas ("Passou do prazo, mas é de outra pessoa (não entra no número)"; until the owner asks for it,
  they show late in red under Aguardando de outros); Foco on a task's page (the focus extension, P6); the JSON face of
  each page (B-12); live updates (done in P2-14).

**P2-07 checklist** (the rulings are D-09 and E-09; the owner's picks are `revisao` A, "Lista com o item atual aberto",
and `pergunta` L, "Painel do Claude Code"):

- [x] `/revisao` (pick A): the whole queue, the item the address names (`?item=`, in any accepted form of its code) or
  the first open in full, the others one line each with their page a link away (a door's row offers "Ver payload", which
  opens it in place, never a one-click Aceitar); chips filter by kind (`?tipo=propostas|perguntas|duplicadas`,
  `ReviewQueue::FILTERS`) and keep the whole queue's counts; an unknown kind is a 404. The empty queue and an empty kind
  each say what comes next.
- [x] One anatomy: `reviews/_item` (kind, code, provenance, age, title, "Por que está aqui", the evidence, effect, and
  the gate read-only: a door's exact payload, a question's options, a pair's merge rule; the kind chip coloured as pick
  A draws it, a door info, a question warning, the rest plain) is the open item in Revisão, the top of a proposal's page
  and the first item of Início's Precisa de você. `ReviewQueue#entries` gives each item's age, page and held source to
  both pages (Cockpit's `Need` now builds on it), and `ReviewQueue#after` names the next item.
- [x] `/revisao/PROP-…` in any accepted form of the code: the anatomy, how a settled proposal ended (date and reason,
  without the open item's age and gate rule), every field and its history from the events.
- [x] `/revisao/ASK-…` (pick L, `Question::Page`): what the agent looked at folds into one row (only the codes the
  question carries, each with its record when Brain holds it; a `permissao` question's `allow:` rule is not one), the
  agent writes loose and the owner's messages are bubbles on the right, and the question is a card pinned at the bottom
  with its options in letters, Outra coisa (the free answer) and "1 de N", the open questions of the same run. An
  answered question shows the answer as the owner's bubble, then Guardou or Aplicou a resposta and Próximo da fila; a
  dropped one its reason.
- [x] The question, its thread and how the agent applied the answer are agent text (the title and a drop reason are
  its cleaned line, `AgentText#line`), read together by `AgentText.read_all` (one lookup per kind of
  record for the whole thread) and printed by `agent_text`, escaped. Every page asks the same number of queries
  however many items, messages or events there are; j/k walk the queue and ↵ opens an item.
- [x] Tests: `ReviewQueue#entries`, `#after` and `FILTERS`, `Question::Page`, `AgentText.read_all`, `ReviewsHelper`;
  an integration test per page (anatomy, filters, gates, settled states, 404s, escaping, constant queries); a system
  test per item kind (proposal, question, duplicate pair) on desktop and phone with axe in both themes; the keyboard
  tests now sweep the queue, a proposal and a question.
- [ ] Left to later tasks: every write (P3-08: Aceitar (a), Rejeitar (x) with its reason, the batch accept for
  proposals, Responder (r) by option or Outra coisa, the composer's reply, Descartar, Unificar and Manter as duas);
  Responder e retomar, which resumes the agent's session (P4-10); Desfazer a resposta (P3-05, undo); the review item
  kinds extensions register (focus plans, door payloads; P2-12 and their extensions) and the note of items an extension
  turned off keeps (O-06); the pages the chips open that are not built yet (P2-06, P2-09); the JSON face of each page
  (B-12); live updates (done in P2-14).

**P2-08 checklist** (the rulings are E-08, K-01 and L-05; the screens are the owner's picks F of `planejamento`, round 2,
"Quatro colunas, até as tarefas", with his change "Entregável + código", and B of `goal`):

- [x] `/planejamento` is pick F's four chained columns: Objetivos (computed ring, health, the reason when it asks for
  attention, the declared value beside it), the chosen goal's Projetos (code, computed %, declared %, owner, open
  tasks), Entregáveis de PROJ-n (state, due date with the late in red, how its tasks stand: done of all, late,
  blocked; then the project's tasks on no deliverable) and a fourth column titled by the chosen deliverable's name and
  code, with its tasks and only its own files, one row per document with Original · Resumo (L-05). Fora do plano closes
  the page (E-08). The columns stack below `lg`; between `lg` and `xl` the fourth takes the row below.
- [x] A branch is chosen by `?objetivo=GOAL-n` or by a project's or a deliverable's code in the path
  (`/planejamento/PROJ-1.3`, `Nav.record_path`), in any accepted form; with none, the first goal and project open on
  the first deliverable with open work. `PlanningTree::Branch` materialises it all, with a constant query count.
- [x] `/planejamento/GOAL-n` is pick B's tabs: Visão (computed, declared, deliverables done, late; why, health and the
  project it comes from; the plan's history), Projetos (each deliverable with its own files), Decisões e conquistas
  (`Goal::Page#decisions`, `#wins`) and Exportar (the folder by its name only, L-07).
- [x] Tests: `PlanningTree::Branch`, `Goal::Page`'s new parts, an integration test of both pages (escaping, not found,
  constant queries), L-05 on the demo (`test/integration/planning_demo_test.rb`), and a system test on desktop and
  phone with axe in both themes; both pages join the keyboard tests.
- [ ] Left to later tasks: every write (P3-09: Novo objetivo, Novo projeto, Marcar feito, Ligar a tarefa, Concluir, Nova
  tarefa, Editar, declaring progress); the agent's structural proposals in the page's footer (they stay in Revisão,
  E-09); exporting the goal (P6-04); the project's own page (`projeto` on the board; its code opens the branch until
  then); j/k and ←/→ over the columns (`navigable_list`); the JSON face of both pages (B-12); live updates (done in
  P2-14). "Do Portfólio" came with P2-13, as a tab of the goal's page, the one point the Core offers there.

**P2-09 checklist** (the rulings are E-16, E-17 and O-08, with P-05's amendment of ADR-0006; the owner's picks are
`documentos` B and `leitor` C):

- [x] `/documentos` (pick B, "Abas: Caixa de entrada · Todos"): opens on the inbox, the newest first, each original with
  where it stands (waiting for the agent, text extracted, waiting for the transcription, summary written); every
  original on the other tab (`aba=todos`), the newest first and up to the newest 200 with the total beside them, with a
  filter by the kinds there are (`tipo`). One row per document, titled by the agent's summary (L-05), with its kind,
  code, date, people, projects and how many decisions, tasks and questions name it as their source
  (`Original::Listing`).
- [x] `/documentos/SRC-…` (pick C, "O que saiu daqui, primeiro"): the reader, with what came out of the original (by
  kind, each with its provenance) and its people and projects on the left, and its text on the right under **Original ·
  Resumo** (`aba=original|resumo`; an inbox original opens on Original). The summary goes through `agent_text`; the
  Original tab shows extracted text or a plain-text file only, escaped and without terminal escapes or controls, up to a
  megabyte; a web page, an SVG, an image or a script is never rendered (`Original::Reading`).
- [x] "Mostrar na pasta" (O-08), the same label on every system, is an inert reveal (`Original::InFolder`): one fixed
  command with the path as its one argument and no shell (Finder `open -R`, Explorer `/select,` through WSL, the folder
  on Linux), never the file opened, never an IDE. A file that runs (a script, an app, an installer, a shortcut, or one
  with the executable bit, except on a Windows drive under WSL, where every file has it and only the name tells) is
  refused in words, with Baixar offered instead; its control is off in the reader and on its row, and its Original tab
  points to Baixar alone. When the file left its folder (`Original.missing_files`) or a link sits in its place, the
  control is off and says the file is missing, and a request is refused the same way. The reader's has `p`; Baixar (`b`)
  sends a copy as an `application/octet-stream` attachment.
- [x] Each page reads its data in the same number of queries however many originals and facts there are; j/k walk the
  inbox and the rows and ↵ opens one in the reader (`navigable_list`, off below 900 px).
- [x] Tests: `Original::InFolder` (the command per system, a name that cannot become a command, a missing file, a link,
  the refusal of a file that runs, a Windows drive under WSL, no file manager), `Original::Listing` (the limit) and
  `Original::Reading`; an integration test of both pages (blocks, empty states, L-05 rows, the limit, escaping, 404s,
  the reveal and its refusals, Baixar, constant queries, an agent's token refused on every page and action); a system
  test on the demo artifact on desktop and phone with axe in both themes; the keyboard tests sweep the list and the
  reader too, and the allowlist names the rows' Mostrar na pasta.
- [ ] Left to later tasks: P3-12's writes (the drop zone with copy or move and the duplicate notice, E-16; Marcar como
  visto and Novos, ainda não vistos; Descartar com motivo) and the original's origin (sent by the owner, copied or
  moved, or a snapshot) beside each inbox row, which no record keeps yet; Pedir ao agente agora (P4-11); the reader's
  memory card (P5-03); the JSON face of each page (B-12), until which both pages and the file's actions refuse an
  agent's token; live updates (done in P2-14); on Linux, the file selected through the file manager's D-Bus `ShowItems`
  instead of `xdg-open` on its folder, which opens whatever the desktop set for folders (no task yet; PR #209 says why).
  P3-12, P4-11 and P5-03 name theirs in their rows.

**P2-10 checklist** (the ruling is K-03; the owner's picks are `pessoas` C, `pessoa` D, `decisoes` C, `conquistas` D and
`linha` D, with his change to `linha`: "O filtro de pessoas deve ocultar as pessoas com 0 itens na linha do tempo.
Conforme os filtros acima forem sendo aplicados, as opções vão surgindo."):

- [x] `/pessoas` (pick C): everyone but the owner by relation, Sócios, Equipe, Fornecedores and Outros
  (`People#groups`, on the folded relation), whoever owes the owner the most first in each group, then the person last
  met; each row with initials, name, role, the codes of what they owe and the last interaction. The owner is counted in
  the page's line, not listed.
- [x] `/pessoas/:slug` (pick D): the person's card (relation, last interaction, e-mail, aliases) held on the left beside
  Onde estamos (one sentence from the records), Me deve and Eu devo (each task with its due date, late in red, a
  suggested date in its own colour, U15), Decisões juntos (a superseded one marked), Projetos and the five latest
  Documentos recentes (`Person::Page`). The owner's own page keeps to his decisions, projects and documents; a merged
  person's page opens the person who absorbed them.
- [x] `/decisoes` and `/decisoes/DEC-…` (pick C): the list, newest first, beside the open decision (the newest in force,
  or the one the address names in any form of its code); a superseded decision struck through in both, with "→ DEC-…"
  and the reason it was replaced (`Decision::Log` now carries `supersede_reason`); a source that is an original Brain
  holds opens in the reader.
- [x] `/conquistas` and `/conquistas/WIN-…` (pick D): one ISO week at a time with a pager that never passes this week,
  opening on the newest win's week or the week of the win the address names, marked (`Win::Page` over `Win::Weeks`,
  which now ends at any week and gives a week's records); each win with Resultado and Impacto, the evidence, provenance
  and source; beside them Também nesta semana (deliverables done, the owner's closed tasks, decisions) and the counts of
  the last 30 days.
- [x] `/linha-do-tempo` (pick D, with the owner's change): `Timeline#past` by day beside a column of filters, Tipo, then
  Projeto, then Pessoa (`Timeline::Page`). Each filter lists only the options with an item under the filters above it,
  with how many items choosing it shows, so a person with no item never shows; a choice left with no item falls away
  by itself. A past item now names its people (`Timeline::Past#people`): who decided, who a meeting cites, the owner and
  whoever a closed task involves.
- [x] Every page reads its data in the same number of queries however many records there are (`Win.with_projects`
  loads a win's project through its task or deliverable); j/k walk the people, the decisions and the timeline's items
  and ↵ opens one (`navigable_list`, off below 900 px). `record_code`, `provenance_chip`, `day_label` and
  `relative_day` (`RecordsHelper`) replace Início's own copies.
- [x] Tests: `People#groups`, `Person::Page`, `Decision::Log`, `Timeline#past`'s people, `Timeline::Page`'s cascade,
  `Win::Weeks` and `Win::Page`; an integration test per page (blocks, empty states, 404s, constant queries); a system
  test per page on desktop and phone with axe in both themes; the keyboard tests now sweep the five pages too.
  `allowed_differences.yml` lists the two added keys.
- [ ] Left to later tasks: every write (P3-10: Nova pessoa, Editar, Apelido, Juntar com…, Nova decisão, Substituir,
  Registrar conquista, each with its key); Da memória on a person's page (P5-07); Relatório da pessoa (the `reports`
  extension, P7-02); the notice of identities in doubt above Pessoas (with P3-10's people writes); the task pages the task chips open (P2-06)
  and the reader the document chips open (P2-09); what is due ahead (`Timeline#future`), which Início and Planejamento
  show; the JSON face of each page (B-12); live updates (done in P2-14).

**P2-11 checklist** (the rulings are B-07, B-12 and M-05; the owner's picks are `cfg-visao` C, `cfg-perfil` B,
`cfg-instancia` D and `cfg-aparencia` C):

- [x] `/configuracoes` and one read-only page per section, in `Nav::SETTINGS` (the one registry, beside the sidebar's
  entries): Visão geral, Saúde, Perfil (Você · Áreas), Rotina, Agentes, Memória, Fontes, Repositórios, Conexões,
  Portas, Privacidade, Backup, Atualização, Novidades (where the sidebar's version points), Aparência (Tema · Teclas ·
  App) and Instância. Each section shares the settings layout: a column menu on a computer, a row of tabs on a phone.
- [x] Visão geral (`Configurations::Overview`) computes each section's level and line: what asks for attention first, the
  rest by group, then the extensions that are off.
- [x] Saúde lists `Health::Checks.all`, one row each with its level and cause.
- [x] Secrets show only "definida" or "ausente" (`Credential.defined_among` reads the keys, never a value); a token
  never shows; no path or command on screen (L-07): Repositórios shows the folder's name, Instância no data folder.
- [x] Portas lists the four doors of spec/06 (`DoorSetting.listed`, without P-07's feedback door).
- [x] Tests: `Configurations::Overview`, `Configurations::Instance`, `Credential.defined_among`, `DoorSetting.listed`, the nav
  registry, an integration sweep of every section, and a system test on desktop and phone with axe in both themes.
- [ ] Left to later tasks: every write (P3-13 and each section's own task); Saúde's fixes and the rest of its checks
  (P8-07, `cfg-saude` D); the Atalhos editor at `/configuracoes/atalhos` (P3-13; Aparência › Teclas shows the keys
  until then); Extensões (P3-14); the setup wizard's "Configuração guiada" card (P8-04); the JSON face of each section
  for the CLI and MCP (B-12).

**P2-12 checklist** (the rulings are N-01, E-02, E-08, E-09 and O-09; the screens are the owner's picks `inicio` A,
`revisao` A, `jump` B and the settings layout, which the extensions' parts join without a pick of their own):

- [x] `lib/nav.rb` lists the Core's entries, then the nav items of the extensions that are on, in the order they were
  turned on. An extension page sits under Mais unless it asks for the numbered areas, and never declares a number key:
  `Nav.default_numbers` replays the extensions' switches (`Extension.switches`) and gives each page the next free key
  of 8, 9 and 0 as its extension turns on, frees it when the extension goes off, where a page still waiting takes it
  at once (so a page keeps its key while others come and go, and one turned on later never takes it), and gives none
  while all three are taken; Portfólio's page (`portfolio`) takes 5. `Nav.entries(owner_keys:)`
  lets a key the owner set win: it is never handed out as a default, and a page whose default he took loses it. Each
  entry carries its key now and its `default`, which Aparência › Teclas shows.
- [x] `Brain::Extensions::Points` takes the interface's points with their rules (spec/11 §4): `nav_item` (with its
  section, at no Core address), `page`, `record_tab` (on a goal), `home_block`, `jump_action`, `review_item_kind`
  (with its filter word), `settings_panel` (one section under `/configuracoes`), `health_check` and `wizard_step`; each
  names a locale key, a template of the extension's own views and a class of its own. `Brain::Extensions.slots(point)`
  is what the Core reads: the entries of the extensions that are on, in the order they were turned on, with no query
  while nothing registers the point.
- [x] The Core places them without changing its own parts: an extension's page and its records (`ExtensionPage`,
  `ExtensionPagesController`, a route after every Core route that matches the registry in memory, so routing never
  queries and the owner guard of #221 runs first; the action answers 404 while the extension is off) and its settings
  panel (`Configurations::PanelsController`, routed the same way) under the Core's page header; a goal's tab after its own;
  Início's blocks after the goals (`Cockpit#blocks`); the ⌘K actions last in the jump menu (`JumpMenu`); Revisão's
  kinds with their own chip, filter and the one anatomy, never batch-accepted (`ReviewQueue#kinds`, `#filters`); Saúde's
  checks after the Core's (`Health::Checks.extensions`). A failing block (its `with` or its template), kind or check
  is reported and never breaks the page; `Brain::Extensions::ReviewItem` refuses a field of the wrong kind, and the
  queue a code that is not of the extension's own record types; an extension that goes off takes all of it away, and its pages answer 404.
- [x] Tests: the O-09 defaults (`Nav.default_numbers`, the owner's keys, Portfólio's 5) and their replay from real
  switches; every point's rules; `slots`' order and its guard; an integration route sweep of every nav and settings
  page with the test-only `batches` extension off and on, and each of its parts appearing and leaving; the shell and
  keyboard system tests again with it on (`ShellWithExtensionTest`, `ShellMobileWithExtensionTest`,
  `KeyboardWithExtensionTest`, whose sweep adds its page, a record and its panel, and whose key 8 opens it).
- [ ] Left to later tasks: the Atalhos editor and where the owner's keys are stored (P3-13; until then no key is the
  owner's); the "Ligar" page an off extension's exact code opens, and the note of its Revisão items (P3-14, O-05,
  O-06); the wizard that shows the steps (P8-04); ⌘↵ running an action (P3); the extensions that register these
  points (P6-02 Foco da semana, P7 reports; P2-13 registered Portfólio's); the full route sweep in both themes (P2-15).

**P2-13 checklist** (the rulings are K-02, U15 and O-01; the owner's picks are `portfolio` A, `oportunidades` A,
`oportunidade` A, `matriz` D, `processos` C, `mapa` A and `areas` B):

- [x] The `opportunities` extension registers Portfólio through the public API (spec/11 §3): its nav item `portfolio`
  in the numbered areas, so it takes 5 (O-09), and its page at `/portfolio`, whose tabs open at `?aba=` (Visão geral,
  Oportunidades, Matriz, Mapa, Áreas), with an opportunity at `/portfolio/OPP-…` in any form of its code. The
  `processes` extension registers its own page under it, `/portfolio/processos`, with a process at
  `/portfolio/processos/PROC-…`; `ExtensionPage.find` now takes the longest root that holds an address, whatever order
  the extensions registered in. Processos is listed among the tabs only while `processes` is on, and Portfólio's other
  tabs on Processos' page only while `opportunities` is on.
- [x] Visão geral (pick A, `Opportunities::Overview`): the numbers `Portfolio#overview` counts (opportunities,
  prioritized, hours to gain; with `processes` on, the active processes and their hours a month), each opening what it
  counts; the funnel in stage order, each stage opening the board with its column marked and scrolled to, em-espera and
  descartada below it; beside it the cuts by process (while `processes` is on), by area (with the hours to gain) and by
  goal, with those aiming at none.
- [x] Oportunidades (pick A, `Opportunities::Board`): the seven stages side by side, scrolling sideways when they do
  not fit, each card with its area, its ICE and the process it would improve (while `processes` is on); em-espera and
  descartada in a row below, each with the reason of its last move there, read from its events; `?area=` filters by
  an area and `?etapa=` marks a stage.
- [x] Matriz (pick D, `Opportunities::Matrix#rows`, `#unscored`, `#selected`): the 5 × 5 plane of the open scored
  opportunities, the corners named by their quadrant; a point opens beside it the opportunity's three scores, each read
  against the rubric's five levels from its one source (`Opportunity::Rubric`), the chosen level marked. The open
  ones with no ICE are listed below the plane.
- [x] Processos (pick C, `Processes::ProcessesPage`): one bar per active process, the most hours a month first, and the
  chosen one in full beside them (`?proc=`), with the formula of its hours.
- [x] Mapa (pick A, `Opportunities::Map`): a column per area with its active processes, each holding the opportunities
  that would improve it, then those with no process, each with its stage and goal. The goals are read together
  (`Brain::Extensions::Planning.nodes`, one query per level), however many opportunities aim at them, as on Visão
  geral's cut by goal.
- [x] Áreas (pick B, `Opportunities::AreaCards`): a card per area with its numbers (active processes while `processes`
  is on, and opportunities), each opening what it counts, and their names; "Editar em Perfil › Áreas" opens
  `/configuracoes/perfil?aba=areas`, their one editor (O-01).
- [x] The record pages: an opportunity (pick A, `Opportunity::Page`) with every field, its process while `processes` is
  on, its ICE against the rubric with the quadrant, its promotion into the plan, its provenance and source, and its
  history from the events; a process (`Process::Page`) with every field, its people by name, its hours' formula, its
  provenance and source, and its history. Both histories read the events the import kept from Brain 2
  (`v2_opportunity_*`, `v2_process_*`) as Brain's own verbs, an unknown one as "registrou uma mudança", and never show
  an event's or a field's internal name (B-11); an imported em-espera or descartada gives its reason from Brain 2's
  `opportunity.status`, on the board's row and the opportunity's page.
- [x] A suggested ICE shows in pink (`text-sug-score`) on the board, the matrix and the opportunity's page, with the
  agent's reason, until the owner confirms it (U15).
- [x] "Do Portfólio", which P2-08 left to this extension, is a tab of the goal's page (`Opportunities::GoalTab`, the
  `record_tab` point): the opportunities that aim at the goal or were promoted into it.
- [x] `Brain::Extensions::People.names` gives an extension the names of the people it keeps by slug, in one query, and
  `Brain::Extensions::Planning.nodes` the nodes of many codes, in one query per level.
- [x] Tests: the read models of both extensions (`Opportunities::PortfolioPageTest`, `Processes::ProcessesPageTest`,
  with constant queries), `ExtensionPage.find`'s longest root, an integration test of every tab and record page (one
  h1, blocks, filters, the pink ICE, Áreas' link, escaping, 404s, each extension off, an agent's token refused, constant
  queries), a system test on desktop and phone with axe in both themes (key 5, the funnel to the board, an opportunity,
  the matrix, Processos, Áreas' editor), and `KeyboardWithPortfolioTest`, whose sweep adds every Portfólio page.
- [ ] Left to later tasks: every write (P3-11: Nova oportunidade, moving a card, Promover, Confirmar ICE and the scores,
  Editar, Novo processo, maturity, doc links); the documents linked to a process or an opportunity and the Docs count on
  Áreas (no read of doc links in the public API yet; P3-11's doc link); Pastas no Drive and the opportunity's folder
  (P6-06, `opportunity_drive`); exporting the map (P6-03); the "Ligar" page an off extension's address opens (P3-14,
  O-05); j/k over the board and the bars (`navigable_list`, each row then with an id from its record's code,
  `opportunity-<code>` or `process-<code>`, for P2-14's morph); the JSON face of each page (B-12); live updates (done in
  P2-14); the portfolio's gaps (areas with no process, a process with no playbook, ideas with no ICE or a suggested one,
  stale ideas), which need P3-11's playbook links and each record's last activity, with P4-04's `portfolio_overview`,
  whose output matches Brain 2's.

**P2-14 checklist** (the ruling is E-13; no screen of its own, so no prototype pick: the pages keep their picks and
change only when the data under them does):

- [x] One hook: `Event::Broadcastable`. Every domain change writes its event in its transaction (ADR-0001), so once it
  commits the event sends the owner's one stream (`owner_pages`) its drawer entry (`activities/_entry`, prepended to
  the drawer's `activity_list`, each entry with the event's id so a repeat shows once) and a page refresh. The
  streams go out at once, not through a job, so a write from a process that exits at once (a CLI run, a script) is
  heard; a socket that fails is reported, never raised to the writer, whose change is already saved.
- [x] The refresh morphs, the scroll kept (Fizzy's `turbo_refreshes_with method: :morph`): counts, cards, badges and
  numbers follow on every page of the owner, which covers what the earlier tasks left here: Início's numbers, Seu dia
  and Precisa de você (P2-05); Tarefas' KPI strip, board, list and a task's page (P2-06); Revisão's queue, chips and
  item pages (P2-07); Planejamento's columns and a goal's page (P2-08); Documentos and the reader (P2-09); Pessoas,
  Decisões, Conquistas and Linha do tempo (P2-10); Portfólio's tabs, an opportunity's and a process's pages and a goal's
  Do Portfólio tab (P2-13, its extensions' pages, served in the same layout); and Configurações (P2-11 named none, and
  gets it too). The sidebar's Revisão badge and the activity drawer (P2-03) follow on all of them.
- [x] What the owner opened stays open: the activity drawer, the phone's menu, the jump menu with what he typed and the
  keys sheet are left out of the morph (`data-live-keep`, the `live` controller); a toast stays until he dismisses it
  (`data-live-stay`) and the next one still arrives; an open `<details>`, dialog or expanded control stays as it is, and
  so does the item j/k selected (`navigable_list`), on its record: every row the keys walk carries an id from its record
  (unique on the page), so the morph pairs the row with its own fresh render, not the one at its position, and ↵ opens
  the same record after a row arrives above it; when a refresh takes the selected row away (resolved from another
  session), the row now in its place, or the last one, takes the selection and the focus it left, without a scroll
  (`navigable_list`). What the owner is typing, or has changed, in a field stays (its value, checked or selected),
  unless the page is the answer to his own submit of that form.
- [x] Solid Cable in development too, in its own file (`storage/development_cable.sqlite3`, created by `db:prepare`),
  so a write from another process reaches the open pages; the tests keep the in-process adapter. Solid Cable writes
  from a background thread, so every process flushes it at exit (`config/initializers/action_cable.rb`): without it a
  rake task's or a script's last write never reached the pages.
- [x] The socket is the owner's (spec/01 §8): `ApplicationCable::Connection` opens it on his session only, and refuses
  an agent's valid token (in the header or the address), a session the launcher never opened and no session; only
  his pages carry the stream's signed name (never a JSON or agent face; no channel of our own streams from a param).
  The `Origin` rule is `ForeignOriginGuard`'s, which runs first; Action Cable's own check stays on behind it as a
  second layer that compares the scheme too (the app's own pages pass it: http on the installed app's loopback, https
  on the preview through `assume_ssl`). The broadcast entry renders from the event alone, whoever is present when it
  goes out. A Solid Cable message is rendered owner HTML, so messages older than a minute are trimmed as later
  broadcasts are written (never kept a day), and the cable file is not in the backup (spec/01 §8, spec/06 §6).
- [x] Agent text in a broadcast is escaped: the entry is the drawer's own partial, printed with tag helpers, never
  `raw` or `html_safe`.
- [x] Bulk writes keep quiet: an import's events (actor `import`) send nothing and the import refreshes the pages
  once after it commits (`Brain::Extensions::CoreImport.finish`), and `demo:reset` and `demo:scale` suppress theirs
  and refresh once.
- [x] Tests: `Event::Broadcastable` (the two streams after a commit, none after a rollback, escaping, quiet in bulk, a
  failed socket), `ApplicationCable::Connection` (owner, no session, a foreign session, a valid agent token), the import
  (one refresh after its commit, none after a rollback), an integration sweep of every owner page, Portfólio's with its
  extensions on (the stream, the morph, the kept drawer, an id on every row the keys walk and no id twice, no stream
  outside the session), the socket's address (a foreign, `null`, other-port or other-host `Origin` refused by the guard,
  the same host over another scheme by Action Cable's check, and the connection behind the app's own cookie and session
  middleware: the owner's encrypted cookie opens it, none, a forged or a plain-text one does not), and system tests: the
  socket connects on the session cookie; an agent's task lands on Tarefas, its count and the open drawer without a
  reload; Início's numbers and Revisão's badge follow; an agent's markup arrives as text; the jump menu keeps what was
  typed, the person j selected stays selected; a win arriving above the selected row of Linha do tempo leaves the
  selection and ↵ on its record; a Revisão item resolved from another session hands the selection, j/k and ↵ to its
  neighbour; what the owner types in a form stays through a refresh and clears after his own submit; a toast stays; on a
  phone the open menu stays open as its badge changes.
- [ ] Left to later tasks: the HTTP faces of the writes (P3), which will make the "other session" an API, CLI or MCP
  call instead of the model method they run; Desfazer on a drawer entry (P3-15); a live job's own stream (`live_job`,
  P3-06).

