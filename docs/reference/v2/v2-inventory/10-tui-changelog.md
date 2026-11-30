> **Status: partial — Part A, sections A.0–A.12 (the TUI, key maps, panels, forms, flows) are written; the A.13 parity table and Part B (CHANGELOG digest) are missing.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# 10 — TUI inventory (dropped in v3) + CHANGELOG digest

Slice of the Brain v2 reverse-engineering (Segundo Cérebro v2, Brain 2.63.4, clone at commit `0399292`).
All paths are relative to the clone root. Line numbers refer to that commit.
Portuguese product terms, labels, messages and IDs are verbatim.

Reading guide for the v3 implementer:

- **Part A** is the TUI (`./brain tui`, Textual). v3 drops it ("No TUI then, just renderUI"). Everything in
  Part A that the parity table (A.13) marks *TUI-only* must be re-homed in the web UI or in the server, or
  consciously dropped.
- **Part B** is the CHANGELOG: what broke repeatedly, what the owner ruled, what is recent, what is still open.
- Sections 4–6 are my findings, v3 recommendations and questions.

---

## 1. Scope read

| File | Lines | Read in full? | Notes |
|---|---:|---|---|
| `AGENTS.md` | 487 | yes | constitution; vocabulary |
| `brainlib/tui/app.py` | 2,171 | yes | `BrainApp`, keys, execution, agent launcher, palette |
| `brainlib/tui/rows.py` | 1,204 | yes | list rows + detail pane renderers |
| `brainlib/tui/store.py` | 794 | yes | view model for the TUI, faces/panels, lists, filter graph |
| `brainlib/tui/modals.py` | 613 | yes | Form / Choice / Picker / Confirm / Agent / Text / Filter modals |
| `brainlib/tui/ask_keys.py` | 243 | yes | answering `ASK-####`, permissions, resume |
| `brainlib/tui/config_keys.py` | 71 | yes | face Configurações |
| `brainlib/tui/feedback_keys.py` | 39 | yes | `FB-####` (porta 7) |
| `brainlib/tui/portfolio_keys.py` | 264 | yes | face Portfólio |
| `brainlib/tui/__init__.py` | 70 | yes | `brain tui` entry, venv setup |
| `brainlib/tui/bridge.py` | 300 | yes (not on the list, but it *is* the ⚡ launcher and the log line) | `run_brain`, `agent_argv`, `resume_argv`, `StreamParser`, `record_run` |
| `brainlib/tui/dates.py` | 2 | yes | re-export of `brainlib/dates.py` |
| `brainlib/tui/tui.tcss` | 39 | yes | layout CSS (panel sizes) |
| `CHANGELOG.md` | 1,217 | yes (3 chunks: 1–420, 421–820, 821–1217) | 81 version headings |
| `guides/plans/state-of-memory.md` | 1,042 | skim: 1–256 and 985–1042 | status header, design, owner gates, gains, risks |
| `guides/plans/onboarding-in-settings.md` | 126 | yes | SUPERSEDED proposal |
| `tests/test_brain.py` | 3,260 | only 985–1134 | panel coverage sets (`READ_ONLY_VIEWS`, `AGENT_ONLY`, `NOT_IN_PANEL`, `DYNAMIC`) |
| `tests/test_tui.py` | 2,735 | only 2550–2659 | `CoverageTest` (the class named in the task lives here, not in `test_brain.py`) |
| `brainlib/forms.py` | 1,533 | only 150–629 | the 65 form definitions the TUI opens (`open_form`) |
| `brainlib/assets/src/{core,extra,forms}.js` | 2,103 / 4,768 / 433 | **grep only** | used to fill the "in web panel" column |
| `brainlib/serve.py` | — | only 965–1045 | panel-side agent job, to compare with the TUI launcher |
| `brainlib/runner.py` | — | only 20–60 | `PRESETS`, `HEADLESS_TOOLS` |
| `brainlib/config.py` | — | only 244–270 | `is_external_write`, `check_allow_rule` |
| `brainlib/doctor.py` | — | only 1195–1219 | `fix_for` |
| `brainlib/cli.py` | — | only 1668–1680 | `memory recall --bank` |

Not read (so anything about them below is marked *unverified*): `brainlib/model.py`, `harvest.py`, `dupes.py`,
`notes.py`, `linked.py`, `opener.py`, `watch.py`, `providers.py`, `portfolio.py`, `search.py`, the rest of `forms.py`.

---

## 2. Part A — TUI inventory

### A.0 What the TUI is

**Packaging and start-up** (`brainlib/tui/__init__.py`)

- Optional extra: the core is stdlib-only; the TUI needs Textual (`__init__.py:3-5`).
- `./brain tui --setup` creates venv `.venv-tui` in the framework root and installs `requirements-tui.txt` with
  `pip --require-hashes` (`__init__.py:28-46`). Timeouts: venv 120 s, pip 600 s (`:20-21`); timeout or missing
  requirements file → `BrainError(code=3)`.
- `./brain tui` refuses nightly mode: *"o TUI não abre no modo noturno (BRAIN_NIGHTLY=1): não há dono presente"*,
  exit code 4 (`__init__.py:54-55`; test `tests/test_tui.py:2626-2631`).
- If Textual is not importable and the venv exists, it re-execs itself inside the venv once
  (`BRAIN_TUI_REEXEC=1`, sets `BRAIN_HOME`) (`__init__.py:56-61`); otherwise error code 3 pointing to
  `./brain tui --setup` (`:62-63`); a partial venv gives a named-dependency error (`:66-69`).

**Architecture rule** (`app.py:1-6`, `bridge.py:1-5`, `store.py:1-4`)

- Reads are in-process: `Store` builds `Brain(inst)`, `model.build(brain)` (the same view model the HTML panel
  embeds) and `doctor.checks(brain)` (`store.py:215-251`).
- **Every write is `./brain <args>` as a subprocess, and the exact line is shown in the log**
  (`bridge.run_brain`, `bridge.py:114-124`; log in `app.py:1184`).
- Documented or de-facto exceptions to "writes only through `./brain`":
  1. `vault/logs/agent-runs.jsonl` — one JSON line per ⚡ run, written directly (`bridge.py:282-300`, declared
     exception in the docstring).
  2. `PLANNING/goals.md` — the `E` gate writes the edited file with `util.atomic_write` *before* running
     `brain plan log`, and rolls it back the same way (`app.py:1640-1662`). See defect D-01.
  3. `harvest.begin_agent_window` / `end_agent_window` around each ⚡ run (`app.py:1900-1904`) — writes are
     *unverified* (module not read).
  4. `services.kick(inst, reason="open")` on mount (`app.py:393-394`) — starts/revives services; *unverified*.
- Subprocess env: `BRAIN_HOME=<instance root>`, `BRAIN_NIGHTLY` removed (`bridge.py:104-107`); the agent
  additionally gets `BRAIN_AGENT=1` (`bridge.py:110-111`). `stdin=DEVNULL`, default timeout 300 s →
  `rc 124 "tempo esgotado (300s)"`; `OSError` → `rc 127` (`bridge.py:114-124`).
- Argument hardening: `safe_args` rewrites user text starting with `-` as `--opt=value` and moves positional
  values starting with `-` after `--` (`bridge.py:57-89`); `display()` redacts secret option values as `***`
  and shortens any argument longer than 300 chars *only for display* (`bridge.py:92-101`).

**Screen layout** (`app.py:362-377`, `tui.tcss`)

```
┌ facebar (1 line, top) ────  [Execução] · Portfólio · Configurações                tab ⇄ face ┐
│ left 40% (min 46 cols)            │ right                                                    │
│  [1] panel  › tabs…   n de m      │  Detalhe   (detail pane, scrollable; "-small" = 8 lines  │
│  [2] panel                        │             when the log has focus)                      │
│  [3] panel                        │  [6] Log de comandos › Log · Feedback   (10 lines; fills │
│  [4] panel                        │       when focused; the Feedback tab swaps the log for a │
│  [5] panel                        │       list panel)                                        │
└ key bar (1 line, bottom): context keys (left)        global keys + version badge (right) ────┘
```

- Five numbered list panels on the left; the one with focus (or the last list focused, `lp`) fills the column,
  the others show `UCAP = 3` lines (`app.py:45`, `:486`). Exception: with *Status › Resumo* focused, panel 2
  fills (`fill_panel`, `app.py:467-468`).
- Panel border title: ` [n] Name › tab · tab …` with the active tab bold, others dim; with ≥ 4 tabs the
  inactive ones are abbreviated to 3 letters (`app.py:550-567`); a yellow count badge follows a tab
  (`_badge`, `app.py:581-607`); suffixes `· vista <…>`, `· ordem <…>`, `· ordem ↑ antigo`, `· ⌕ filtro: a › b`
  in bold magenta (`:568-576`). Border subtitle (right): ` 3 de 12 ` and, when filtered,
  `· filtrado de 80 ` (`_panel_subtitle`, `app.py:648-660`).
- Detail subtitle: `ampliado · esc volta`, `filtro: …`, and the busy text (`executando…` / `agente…`)
  (`app.py:662-671`).
- Selected row: `▌` marker (cyan when the panel has focus, dim otherwise) + background `primary-muted`
  (`app.py:495-517`).
- Zoom (`enter`): hides the left column (`.-zoom #left { display: none }`), detail takes the screen; `j/k`
  then scroll the detail 3 lines at a time (`app.py:973-976`).
- Mouse: click a tab in a title to switch, click a row to select, **double click = enter**, wheel moves the
  selection (`app.py:737-765`); every key hint in the bottom bar and every face name is clickable
  (`app.py:673-697`, `:767-768`); IDs in the detail pane are links (`app.jump`), files are links
  (`app.open_file` / `app.read_file`), documents are links (`app.open_doc`) (`rows.py:45-49`, `:319-328`,
  `:908-910`).
- Theme toggle `ctrl+t`: `textual-light` ↔ `textual-dark` (`app.py:875-877`). Colours are ANSI names so they
  follow the terminal theme (`rows.py:3`).
- Version badge at the right of the key bar: `v<ver>` dim, or `v<ver> · atualização (N)` bold yellow when the
  cached upstream check says `behind > 0` (cache only, no network) (`app.py:715-724`).

**State, reload, concurrency**

- Navigation state is per face and remembered when switching: focused panel, last list panel, tab per panel,
  selection per (panel, tab) by index *and* by id, scroll window, filter stack, zoom, show-all, action view,
  action sort, source sort (`_new_nav`, `app.py:241-246`). `collapsed` (plan nodes and source groups) is
  global to the app and not persisted (`app.py:233`).
- Selection is restored by **id** after every reload, falling back to index (`sel_index`, `app.py:437-451`).
- Auto-reload: every 4 s `_watch` compares `Store.signature()` and reloads when the vault changed outside
  the TUI; log line `↻ o vault mudou fora do TUI; releitura feita` (`app.py:391`, `:1221-1234`). Signature =
  (mtime_ns, size) of the ledger, `PLANNING/goals.md`, `watch.toml`, `brain.toml` + sorted inbox file names
  (`store.py:283-287`). Not watched: notes, reports, FRESH, PROFILE (see D-14).
- `brain.toml` is re-read on every load when its stat changed, so `[tui].agent_allow`, `[outbound].allow`
  and `[publish].destinations` take effect without reopening; broken TOML keeps the previous config
  (`store.py:270-281`).
- One `asyncio.Lock` serialises command batches and agent runs (`app.py:1177`, `:1894`). While busy, `q`
  warns once: *"<busy> em andamento: sair agora interrompe. Aperte q de novo para sair mesmo assim."*
  (`app.py:869-874`); `busy` is always cleared in `finally` (`app.py:1203-1209`, `:1916-1921`).
- Start-up log: `TUI pronto · ? ajuda · : comandos · g buscar`, then `⚠ N aviso(s) de saúde · painel 1, aba
  Saúde` when the doctor has non-ok checks (`app.py:392-397`). (The text still says "painel 1, aba Saúde";
  Saúde moved to face Configurações in 2.9.0 — stale string.)
- Unreadable ledger at start: `ERRO: …` + *"Rode `brain validate` para ver o que está quebrado."*; the app
  stays up with `store = None`, every panel shows `Sem dados: ledger ilegível.`, only `q` works, and the
  Sistema tab is still listed (`app.py:384-390`, `:405-409`, `:472-473`, `:829`).

### A.1 Faces, panels and tabs

Declared in `store.py:27-76`. `Tab` / `Shift+Tab` rotate faces (carousel); each face remembers where it was
(`app.py:917-943`). Panel 6 is common to all faces. Opening panel per face: `FACE_START = [2, 3, 1]`.

| Face (index) | Panel | Tabs (in order) |
|---|---|---|
| **Execução** (0) | [1] Status | Resumo · Fontes · Sistema |
| | [2] Ações | mine · waiting · watching |
| | [3] Plano | Todos · Ativo · Congelado · Depois · Finalizado |
| | [4] Aprovar | Perguntas · Propostas · Outbox · Foco · Publicar |
| | [5] Registro | Decisões · Entregas · Artefatos |
| | [6] Log de comandos | Log · Feedback |
| **Portfólio** (1) | [1] Visão | Resumo · Por área · Por goal |
| | [2] Processos | Todos · Por área · Lacunas |
| | [3] Oportunidades | Triagem · Priorizadas · Em curso · Arquivo |
| | [4] Matriz | Matriz · Ranking |
| | [5] Registro | Áreas · Documentos · Pessoas |
| | [6] Log de comandos | Log · Feedback |
| **Configurações** (2) | [1] Memória | Provedores |
| | [2] Instância | Saúde |
| | [6] Log de comandos | Log · Feedback |

Notes:

- `AGENTS.md:372-374` still says Configurações has "Memória: Provedores, Harnesses"; the *Harnesses* tab was
  removed in 2.25.0 (`store.py:67-71` has only `Provedores`). Doc drift.
- Oportunidades tabs map to statuses (`store.py:77-90`): Triagem = `ideia, triagem`; Priorizadas =
  `priorizada`; Em curso = `em-andamento, piloto, validando`; Arquivo = every other status in
  `schema.OPP_STATUS` (today `descartada, em-espera, entregue`). A status unknown to the named groups always
  lands in the last tab (`store.py:751-754`).
- Plano tabs filter goals and projects by status (`ativo`, `congelado`, `depois`, `finalizado`): a goal in
  that status is shown with **all** its projects; a project in that status is shown inside its goal even when
  the goal has another status (`store.py:19-23`, `:576-594`).
- Tab badges (yellow number, `app.py:581-607`):
  - Aprovar › Perguntas = open ASKs; Propostas = `counts.proposals_open`; Outbox = messages in
    `rascunho|aprovada`; Foco = 1 when the focus plan is `proposto`; Publicar = publications in
    `solicitada|aprovada`.
  - Plano › each status tab = number of goals + projects in that status.
  - Log › Feedback = FBs in `pendente|falhou`.
  - Status › Fontes = enabled sources with `failures > 0`.
  - Configurações › Instância › Saúde = doctor checks with level ≠ `ok`.
  - Portfólio has no badges (`app.py:582`).

### A.2 Row types

`Item(id, kind, data, q, extra)` (`store.py:193-199`); `q` is the text the `/` filter matches. Row renderer:
`rows.row` (`rows.py:104-245`); every row is "left text truncated with ellipsis + right text glued to the
border" (`rows.two`, `rows.py:57-67`).

| kind | Where | Item id | Left | Right |
|---|---|---|---|---|
| `resumo` | Execução › Status › Resumo | `resumo` | (no list: fixed scoreboard, A.3) | — |
| `sgrp` | Fontes group header | `sgrp:<kind\|avulsa>` | `▾ `/`▸ ` + label bold + ` (count)` | `⚠ N` red when the group has problems |
| `src` | Fontes | `src:<key>` | status glyph + key + `kind · window` dim | state (below) |
| `sys` | Sistema | `sys:<op>` | `▸ name` | `⚡` (agent) · `porta ` (door) · `info` · `⏎` |
| `action` | Ações | `TASK-####` | status glyph · id dim · `! ` red if `priority == "alta"` · title | due tag (below) |
| `g` | Plano | `GOAL-#` | `▾`/`▸` · id · title bold | `NN%` + `·<declared>` faint |
| `p` | Plano | `PROJ-#` | indent 2 · `▾`/`▸` · id · title | `⚠N ` red (late deliverables) + 6-cell bar + `NN%` (green at 100) |
| `d` | Plano | `PROJ-#.#` | indent 4 · `[x]`/`[~]`/`[ ]`/`[-]` · id · title | done date if done, else due or `sem prazo` (red if overdue) |
| `ask` | Aprovar › Perguntas | `ASK-####` | `?` violet (open) / `✓` green (respondida, aplicada) / `✗` faint · id · text | kind (amber) when open, else status |
| `prop` | Aprovar › Propostas | `PROP-####` | `◆` amber (open) / faint · id · summary | kind when open, else status |
| `msg` | Aprovar › Outbox | `MSG-####` | `●` coloured by status · id · ` → <first name>` · ` · text` | status |
| `fday` | Aprovar › Foco | `d:<YYYY-MM-DD>` | weekday+day · `N bloco(s)` | 8-cell bar (minutes ÷ 240) + duration |
| `fwarn` | Aprovar › Foco | `f:warn` | `⚠ não cabe: N · sem prazo: M` | — |
| `pub` | Aprovar › Publicar | `PUB-####` | `●` · id · destination · ` · <report file name>` | status |
| `dec` | Registro › Decisões | `DEC-####` | id · title | date |
| `del` | Registro › Entregas | `WIN-####` | id · title | date |
| `art` | Registro › Artefatos | artifact id (path) | 4-letter kind (`reun`, `doc `, `nota`, `conn`) · title | date |
| `fb` | Log › Feedback | `FB-####` | glyph · id · `[sugestão]`/`[bug]` · title | `#<issue>` + ` divergiu` / ` retratada` / ` aberta` / ` fechada` / ` apagada`; or status + ` aguardando leitura` |
| `pvfunil` | Portfólio › Visão › Resumo | `pv:funil` | `▤ Funil · ideia 3 · triagem 1 …` | — |
| `pvgaps` | Portfólio › Visão › Resumo | `pv:gaps` | `⚠ N lacuna(s)` / `✓ 0 lacunas` | — |
| `pgrp` | Portfólio group header | `grp:<id>` | `▾ label` bold | sub (counts or `NN%`) |
| `opp` | Portfólio (several) | `OPP-####` | `N. ` rank (when ranked) · status glyph · id · title | ICE score (pink when suggested, bold when firm, `—` when none) + quadrant short name |
| `proc` | Portfólio › Processos | `PROC-####` | id · title · ` · <área> · <responsável>` dim | `N h/mês` + ` ⚠ <first gap>` |
| `mx` | Portfólio › Matriz | `mx:<quadrant>` | quadrant name bold | count |
| `area` | Portfólio › Registro › Áreas | area slug | id · name | `N proc · M opp` |
| `docl` | Portfólio › Registro › Documentos | `<target>#<n>` | `[kind]` · title or ref | target id |
| `per` | Portfólio › Registro › Pessoas | person id | id · name | relation |
| `prov` | Configurações › Memória | `prov:<slot>` | slot label bold · provider label · `· model` | `☁ ` (cloud) / `local` + ` · sem chave` red |
| `doc` | Configurações › Instância › Saúde | `doc:<i>` | `✓`/`⚠`/`✗` · `title: detail` | `⚡` when the fix is an agent action |

Glyph vocabularies (`rows.py:16-29`):

- Action status: `aberta ○` · `fazendo ◐` · `aguardando ◔` · `bloqueada ⊘` · `fechada ✓` · `descartada ✗`.
  In detail lists the mark is `⚠` red when overdue, else the status glyph (`status_mark`, `rows.py:95-100`).
- Deliverable status: `feito [x]` · `em-andamento [~]` · `nao-iniciado [ ]` · `cancelado [-]`.
- Opportunity status: `ideia ○` · `triagem ◔` · `priorizada ◆` · `em-andamento ▶` · `piloto ◐` ·
  `validando ◑` · `entregue ✓` · `em-espera ‖` · `descartada ✗`.
- Provenance colours: `doc` cyan · `observado` magenta · `declarado` green · `sem-fonte` red · `sistema` dim.
- Message status colours: `rascunho` amber · `aprovada` cyan · `enviada` green · `falhou` red · `cancelada` faint.
- Agent-suggested values are colour-coded until the owner confirms: **due date** purple `#a855f7`
  (`rows.py:18`), **ICE** `hot_pink` (`rows.py:17`).
- Quadrant short names: `ganho rápido → rápido`, `aposta → aposta`, `preencher depois → depois`,
  `evitar → evitar`.

Due tag (`due_tag`, `rows.py:79-92`): closed → weekday+day of `closed` (or due) faint; no due → `sem prazo`;
overdue → `Nd atraso` red; `due_in == 0` → `hoje` amber; `== 1` → `amanhã` amber; otherwise weekday+day dim.
When `due_suggested`, the same text is purple instead.

Source row state, in precedence order (`rows.py:187-207`): disabled → `○ key` dim + `[desligada]`; not in
`watch.toml` → `◌` + `fora do watch`; `failures > 0` → `✗` red + `N falha(s)`; never pulled → `○` amber +
`nunca puxada`; `problem` → `⚠` amber + `<problem_reason or 'atrasada'> · <date of last ok>`; else `●` green +
date of last ok.

Feedback row glyphs (`rows.py:153-169`): `pendente ◌` amber · `falhou ⚠` red · `retirado ✗` dim ·
`retratado ↺` amber · anything else (`criado`) `✓` green.

### A.3 What each list contains (filters, order)

All from `Store._items` / `_items_face` / `_items_cfg` (`store.py:535-794`).

**Execução**

- **[1] Status › Resumo** — no list. A fixed 3-line scoreboard (`_summary`, `app.py:520-548`):
  line 1 ` N minhas  ⚠ N atrasada(s)  N em 7d`; line 2 ` N aguardando  N propostas  N rascunho(s)  N
  pergunta(s) ⚡`; line 3 ` N inbox ⚡  N conquistas  N sem prazo`. Fields: `counts.mine_open`,
  `mine_overdue`, `mine_due_7d`, `waiting_open`, `proposals_open`, drafts (`outbox` in `rascunho`), open
  ASKs, inbox file count (files in `RAW/inbox/` except `.keep.md`, `store.py:221-222`), `wins_30d`,
  `mine_no_due`. No selection, no filter, `enter` does nothing there (`app.py:891`, `:977`, `:2137`).
- **[1] Status › Fontes** — sources of `watch.toml` joined with what the ledger knows of each pull
  (`last_ok`, `last_error`, `consecutive_failures`, `pulls`, `last_changed`) plus status from
  `watch.source_status` (`enabled`, `problem`, `problem_reason`); connectors that exist only in the ledger
  appear as "avulsas (fora do watch)" (`store.py:289-305`). Grouped by kind; group order: groups with a
  problem first, then alphabetical, "avulsas" last (`store.py:646`). Inside a group: enabled-with-problem,
  then enabled-ok, then disabled; within each bucket by last pull, newest first (default) or oldest first
  (`o` toggles; never-pulled go last in "oldest first") (`store.py:641-655`). Headers are not selectable
  unless the group is collapsed (`app.py:417-421`). While filtering there are no headers and collapsed
  groups open (`store.py:635`, `:660`).
- **[1] Status › Sistema** — the fixed `SYS_OPS` list (A.8).
- **[2] Ações** — actions of the tab's list (`mine` / `waiting` / `watching`). Visible: open ones; on the
  *mine* tab also actions `fechada` in the last **14 days** (never `descartada`); with `T` (todas) everything
  (`store.py:557-566`). Then the view filter `v` (`ACTION_VIEWS = Todas · Esta semana · Mais adiante ·
  Depois`, `store.py:38`, rule in A.11). Sort `O` (`ACTION_SORTS = Prazo · ID`): open first, then (no-due
  last, due ascending, id) or just id (`store.py:570-573`).
- **[3] Plano** — goal → projects → deliverables as a tree, in `goals.md` order; collapsed nodes hide their
  children; filtering expands everything (`store.py:548`, `:576-594`).
- **[4] Aprovar › Perguntas** — ASKs `aberta` and `respondida` (answered, waiting for the agent to apply);
  `T` shows all. Open first, then by id (`store.py:596-599`).
- **[4] Aprovar › Propostas** — proposals `aberta`; `T` all (`store.py:600-602`).
- **[4] Aprovar › Outbox** — messages `rascunho|aprovada`; `T` all (`store.py:603-605`).
- **[4] Aprovar › Foco** — one row per day of the current focus plan (blocks = `applied` when the plan is
  `aplicado`, else `blocks`), plus the `fwarn` row when the plan has `at_risk` entries
  (`store.py:493-501`, `:606-610`).
- **[4] Aprovar › Publicar** — publications `solicitada|aprovada`; `T` all (`store.py:611-613`).
- **[5] Registro** — Decisões (all), Entregas (all), Artefatos (all), in view-model order
  (`store.py:614-620`).

**Portfólio** (`store.py:671-740`) — only processes with `status == "ativo"` are listed anywhere except the
Documentos tab.

- **[1] Visão › Resumo** — `pvfunil` row, the top-5 of `portfolio.ranking` (with rank), `pvgaps` row.
- **[1] Visão › Por área** — group per area (`N processos · M oportunidades`), opportunities ranked by score
  desc then id.
- **[1] Visão › Por goal** — group per goal (`GOAL-# title`, sub = progress `%` or `—`), opportunities linked
  to it; a final group `sem goal ainda` when there are any.
- **[2] Processos › Todos** — active processes sorted by (area, id). **› Por área** — grouped by area.
  **› Lacunas** — only processes with `gaps`.
- **[3] Oportunidades** — by status group (see A.1), ranked by score desc then id.
- **[4] Matriz › Matriz** — four rows, one per quadrant (`portfolio.QUADRANTS`), the detail pane draws the
  2×2. **› Ranking** — every ranked opportunity with its position.
- **[5] Registro › Áreas** — areas. **› Documentos** — every document linked to any process or opportunity
  (one row per link). **› Pessoas** — all people.

**Configurações** (`store.py:777-794`)

- **[1] Memória › Provedores** — one row per slot of `providers.SLOTS` (llm · embeddings · reranker ·
  decision), from `providers.stack(brain)`.
- **[2] Instância › Saúde** — `doctor.checks(brain)` in order, each with `extra.fix = doctor.fix_for(check)`.

**[6] Log › Feedback** (all faces) — FBs `pendente|falhou`; `T` all. Order: pendente, falhou, criado,
retratado, retirado, then id (`store.py:537-545`).

Empty-list texts (`app.py:478-484`): `nada para "<filtros>"  ·  esc tira o último filtro`; Feedback:
`vazio — n registra sugestão/bug (vira issue no GitHub)`; otherwise `vazio`.

### A.4 Detail pane, per kind

`rows.detail` dispatches by kind (`rows.py:365-373`). Common building blocks:

- **Arquivos linkados** (`files_section`, `rows.py:331-340`): `store.linked_files(node, sources, docs)` →
  `[kind] <name underlined>  ver  → <app or 'padrão do sistema'>`. Click on the name opens with the machine's
  app or the built-in reader depending on `[open]`/`[tui.open]` mode; `ver` always opens the read-only reader
  (`app.py:773-825`). Empty: `Nenhum arquivo ligado.`
- **Notas** (`notes_section`, `rows.py:376-389`): notes linked to the id, newest first: creation timestamp
  (link to the file) + `arquivada no RAW` / `na inbox, o /dump arquiva` + `· editada <ts>`, then the full
  text with a `▌ ` gutter. Empty: `Nenhuma. N cria uma nota ligada a <id>.`
- **Decisões** (`decisions_section`, `rows.py:392-402`): decisions of the node (goal → of its projects;
  deliverable → of its project, titled "Decisões do projeto"), newest first; superseded ones faint with
  their status.
- **Equivalente na CLI**: most details end with the literal `brain …` line that shows the same thing
  (`Doc.cmd`, `rows.py:306-308`).

| kind | Detail content (in order) | ref |
|---|---|---|
| `resumo` | New brain → welcome (below). Else `Hoje · <date> <year>`; `views geradas há Nh · fontes: PLANNING + ledger` or `views ainda não geradas · rode r`; **Precisa de você** (my overdue actions; overdue `waiting` as `cobrar <first name>: …`; `N proposta(s) aguardando resposta`; `N rascunho(s) para aprovar`; `N mensagem(ns) aprovada(s) aguardando envio ⚡ S`; `plano de foco FOCUS-#### aguardando o seu ok`; `N item(ns) na inbox · tecla d para processar`; or `Nada aguardando você.`); **Foco de hoje** (today's blocks `HH:MM–HH:MM TASK title`, or `Sem blocos hoje.`); **Próximos 3 dias** (agenda items of kind `ação` due in 1..3 days, or `Nada com prazo nos próximos 3 dias.`); **Goal em foco** (first active goal: 20-cell bar, `NN% calculado`, `· NN% declarado`; or `Nenhum goal ativo. Rode /init no agente para montar o PLANNING.`) | `rows.py:478-544` |
| welcome | `Cérebro novo` · *"Ainda não há goals, pessoas nem ações aqui. Um caminho para começar:"* · **Primeiros passos**: `1  ⚡ i  primeira entrevista: monta PROFILE e PLANNING e espera o seu ok (é o /init do agente)` · `2  jogue arquivos em vault/RAW/inbox/ e processe com ⚡ d (é o /dump)` · `3  ou crie ações à mão: painel 2, tecla n` · `? ajuda do contexto · : paleta de comandos · q sai`. Shown when `Store.is_empty()`: no goals, ≤ 1 person, no actions (`store.py:307-309`) | `rows.py:468-475` |
| `sgrp` | label, `N fonte(s) · M com problema`, hint (`Grupo recolhido: espaço mostra as fontes.` / `Cabeçalho de grupo: …`) | `rows.py:416-421` |
| `src` | key + kind; warning when not in watch (*"Fonte puxada avulso (/connect). Não está no watch.toml, então o /update e o noturno não a puxam."* + `Tecla w inclui no watch.toml.`) or disabled; kv: `kind`, `estado` (`desligada` / problem reason / `ativa`), every other `watch.toml` field of the source, `último pull` (`<ts> · N pull(s)` or `nunca puxada`), `novidade`, `falhas seguidas`, `último erro` (first 200 chars); **O que acontece** (*"O /update lê esta fonte pelo MCP de leitura e grava com brain snapshot (hash igual = silêncio). Duas falhas seguidas pedem a sua atenção."*); **Arquivo** (*"config/watch.toml (fora do git). Fonte que não está lá NÃO é puxada."*); CLI line | `rows.py:424-450` |
| `sys` | name, description, door banner (` porta · <door> ` + `pede confirmação antes de rodar`), **Equivalente no chat** (`/skill <arg>`) with *"⚡ roda o agente headless, mostra o comando antes e espera o enter. O que ele escreve passa pelo ./brain."* or **Equivalente na CLI** + `⏎ executa e mostra a saída no log` | `rows.py:453-465` |
| `action` | `TASK-#### · title`; kv: `lista` (+ ` · dono <name>` when not mine), `status` (+ `  alta`), `prazo` (date · weekday · due tag; purple + `  sugerido: <due_reason>` when suggested; or `sem prazo · o foco ignora esta ação`), `esforço`, `projeto` (link + title), `entregável`, `pessoas` (first names), `bloqueada por` (only **open** blockers, as links), `destrava`, `origem` + `[prov]`, `fonte`; Arquivos linkados; **Histórico** (ledger history events mapped `opened→aberta, updated→atualizada, closed→fechada, dropped→descartada, reopened→reaberta`, each with note and a provenance tag derived from the actor `owner→declarado, agent→observado, system→sistema`, merged with notes as `nota: <title>`, newest first; plus `fechada: <how>`); Notas; `brain action show <id>` | `rows.py:547-585` |
| `g` | `GOAL-# · title`; kv `status`, `horizonte`, `por quê`, `saúde` (`health_label`), `progresso` (20-cell bar, `NN%`, `(X de Y pesos)`), `declarado` (`NN% em <date> "<note>"`); **Projetos** (link, title, bar, `%`, `⚠ N atrasado` or health label); Decisões; Arquivos linkados; hint; Notas | `rows.py:591-605`, `:639-645` |
| `p` | `PROJ-# · title`; kv `goal`, `dono`, `progresso`, `saúde` (label + ` · reason`, red when level is `em-risco`/`travado`); **Entregáveis** (glyph, link, title, `· prazo <date> · peso N`); **Ações abertas ligadas** (mine + waiting + watching); Decisões; Arquivos linkados; hint; Notas | `rows.py:606-623` |
| `d` | `PROJ-#.# · title`; kv `projeto`, `estado`, `prazo` (+ `Nd de atraso`), `peso`, `feito em`; **Ações ligadas** (or amber `Nenhuma ação aponta para este entregável.`); Decisões do projeto; *"Marcar estado é um fato, não um gate: space ou s. Criar, renomear ou fechar goal e projeto é gate: E."*; Arquivos linkados; hint; Notas | `rows.py:624-645` |
| `prop` | `PROP-#### · <kind>` (+ status); summary; kv `alvo`, `fica` (merge target), `evidência`; for `framework`: **Issue pública (o que sobe no GitHub)** = issue title + body (+ `issue registrada: FB-####`); **Se você aceitar** → `brain proposal accept <id> --quote "…"` + `depois: <effect>` (table `EFFECT`, `rows.py:648-653`); *"O cérebro não fecha nem altera nada sozinho. Rejeitada, a proposta só volta com evidência nova."* | `rows.py:656-670` |
| `ask` | `ASK-#### · pergunta do agente · <kind>` (+ status); text; **Opções** numbered, chosen one marked `▸`; kv `contexto` (IDs as links with title, paths as file links), `rodada`, `fonte` + `[prov]`, `perguntada`, `resposta` (+ ` (texto livre)`), `aplicada` (how), `descartada` (reason); **O que fazer** / **Aguardando o agente** (*"A resposta está na fila de reserva: o passo 0 do próximo /dump ou /update a aplica. R retoma o agente agora."*); CLI line; Arquivos linkados | `rows.py:673-696` |
| `msg` | `MSG-#### → <name> · slack`; step line ` rascunho → aprovada → enviada `; *"Texto exato que será enviado:"* + text; kv `ref` (+ why), `destinatário` (`✓ em [outbound].allow` / `✗ fora da allowlist`), `teto diário` (`N de <daily_max> hoje`), `trava` (`sha256:<12 hex>…`), `permalink`; for drafts *"Mudou uma vírgula? Cancele e rascunhe de novo: a aprovação não é herdada."*; for approved *"⚡ O agente envia pelo Slack MCP como você e registra o permalink com S. O TUI não envia sozinho."* | `rows.py:708-732` |
| `fday` / `fwarn` | no plan → *"Nenhum plano de foco ainda"* + *"Tecla p planeja blocos EDF para as suas ações com prazo. Nada vai ao calendário sem o seu ok."*; else `FOCUS-#### · plano de foco · <status>  modo <mode>`; `EDF nas ações mine com prazo · expediente <start>–<end> · almoço <lunch> · teto <daily_max_min>/dia`; per day: date · total, blocks `HH:MM–HH:MM TASK title`; **Não cabe** (`⚠ TASK faltam <shortfall> até <due>` or `Tudo coube.`); **Sem prazo, ignoradas pelo foco** (open `mine` actions with no due); *"Para mudar um horário, altere o prazo ou o esforço da ação e planeje de novo."*; Arquivos linkados | `rows.py:735-763` |
| `pub` | `PUB-#### · publicação`; kv `report` (file link), `destino` (`✓ em [publish].destinations` / `✗ fora de …`), `estado`, `link`; flow ` report → solicitada → aprovada → publicada ` (+ `cancelada`); *"Se o arquivo mudar depois da aprovação, o pedido precisa ser refeito (conteúdo travado por hash)."*; Arquivos linkados | `rows.py:766-784` |
| `fb` | `FB-#### · sugestão\|bug do cérebro · <status>`; `Rascunho do agente aguardando leitura.` (agent draft, pending); **Texto que sobe** = final issue title (`feedback.issue_title`) + final body (`feedback.issue_body`) rendered as minimal Markdown, text-only; kv `issue` (`#N  <url>  ·  issue <aberta \| fechada · concluída \| fechada · não será feita \| fechada \| apagada (removida do GitHub) \| estado desconhecido (s sincroniza)>` or `— ainda não publicada`), `hash` (12 hex of `public_sha`), `motivo`, `modo retratação`, `comentário`, `erro da tentativa`, `registrado`, `publicado`, `sincronizado`, `fonte`; **Porta 7** explanation; CLI line | `rows.py:814-849` |
| `dec` | `DEC-#### · title`; kv `data`, `quem decidiu`, `projeto`, `contexto`, `porquê`, `estado` (when not `ativa`), `substitui`, `fonte` + `[prov]`; Arquivos linkados; `brain decision list [--project …]` | `rows.py:852-862` |
| `del` | `WIN-#### · title`; kv `data`, `ligada a`, `resultado`, `impacto`, `evidência`; Arquivos linkados; *"Entregas alimentam o /recap e o /week. Fechar uma ação com --outcome cria uma automaticamente."* | `rows.py:865-871` |
| `art` | title; kv `tipo`, `data`, `pessoas`, `projetos`, `resumo`, `fonte RAW` (`<path> · imutável`); Arquivos linkados; *"Artefatos são append-only. Para a letra exata, clique no RAW acima (ou tecla o)."* | `rows.py:897-904` |
| `per` | name · id; kv `papel`, `relação`, `e-mail`, `aliases`; **Te deve** (open actions the person owes me); **Você deve a <first name>**; **Última interação** (`<date> · <title>` or `Sem registro.`) | `rows.py:874-894` |
| `opp` | `OPP-#### · title`; status glyph + status · kind label · area; kv `ICE` (`I × C × F = score  <quadrant>` pink + `· sugerido: c confirma, i muda` when suggested; or `sem ICE  (i define · o agente pode sugerir)`), `ganho` (+ `(N h/mês)`), `processo`, `plano` (deliverable/project/goal links with progress bar; `· p promove`), `pessoas`, `origem` (`<by> · <source or 'sem fonte'> [prov]`); `ICE sugerido porque: <reason>`; per axis the rubric label of the chosen level; **Problema**; **Sugestão** (`não consta` when empty); **Histórico de status** (`<date> from → to · reason`, or `criada em <date> como <status>`); **Evidências (N)**; **Documentos**; Arquivos linkados; Notas; `brain opportunity show <id>`; when not promoted: `níveis: goal novo (--level goal) · projeto (--goal GOAL-#) · entregável (--project PROJ-#)` + promote command | `rows.py:926-981` |
| `proc` | `PROC-#### · title`; area · `maturidade N/5`; kv `responsável` (amber when empty), `executores`, `recorrência` (+ `(N/mês)`), `duração`, `horas/mês` bold, `ferramentas`, `entradas → saídas`; `⚠ <gaps joined by ;>`; **Dores**; **Documentos**; Arquivos linkados; **Oportunidades ligadas** (or `Nenhuma. a cria uma a partir deste processo.`); **Notas** (process notes field) ; Notas (linked notes); `brain process show <id>` | `rows.py:984-1018` |
| `pgrp` | label, sub, *"Cabeçalho de grupo: as linhas abaixo dele pertencem a ele."* | `rows.py:1021-1023` |
| `pvfunil` | **Funil de oportunidades**: per status a 20-cell bar + count; **Horas/mês declaradas** (sum of `hours_saved` over opportunities not `descartada/entregue/em-espera`, *"somando só o que o dono declarou nas oportunidades vivas (o cérebro não estima ganho)"*); **Top 5 por ICE** | `rows.py:1026-1042` |
| `pvgaps` | `Lacunas · N`; sections **Áreas sem processo**, **Processos incompletos** (id, title, gaps), **Sem ICE**, **ICE só sugerido (confirme com c ou mude com i)**, **Paradas há mais de 30 dias** (`Nd`); or *"Nenhuma: todo processo tem playbook, responsável e recorrência, e toda oportunidade viva tem ICE."* | `rows.py:1045-1070` |
| `mx` | **Matriz impacto × facilidade** (*"impacto e facilidade ≥ 3 contam como altos"*): 2×2 grid — rows `impacto ≥ 3` / `impacto < 3`, columns `facilidade ≥ 3` / `facilidade < 3`; cells `ganho rápido`, `aposta`, `preencher depois`, `evitar` with the OPP ids two per line, selected quadrant in reverse video; **No quadrante <sel>** list (`ICE N · status`) | `rows.py:1073-1115` |
| `area` | `slug · name`; aliases · note; **Processos** (active, with h/mês); **Oportunidades**; `brain area update <id> --alias …` | `rows.py:1118-1134` |
| `docl` | `[kind] title`; kv `ref`, `ligado a`, `ligado em`, `vigiado` (`sim (o /update relê quando muda)` / `não`), `última leitura`; `⏎ abrir  (URL no navegador; caminho do vault no editor)`; `brain doc unlink <target> --ref …` | `rows.py:1137-1144` |
| `prov` | slot label — provider label; kv `slot`, `provedor`, `modelo`, `egress` (`☁ texto do vault vai à API do provedor` / `local — nada sai da máquina`), `chave` (`presente (<ENV>)` / `ausente — brain memory providers set <slot> --provider <p> --key …` / `não usa`); for `decision`: `recall` (`ligado (top-N candidatos · sem fallback)` / `desligado (padrão)`), `base URL`; reranker inert: `inerte (decisor ligado no recall · .env preservado)`; llm with manual docker auth: `login manual <command>`; *"Tecla m muda modo e provedores · s troca um provedor · w abre o wizard da memória."* · *"Trocou embeddings? brain memory rebuild re-deriva os vetores do vault."* | `rows.py:1178-1204` |
| `doc` | `✓/⚠/✗ title`; detail; **Como resolver** (`⚡`/`▸` + fix label + `(tecla f)`); `brain doctor --online` | `rows.py:405-413` |

Built-in file reader (`action_read_file`, `app.py:792-825`; same rules in `rows.md_text`, `rows.py:787-811`):
read-only modal; **the file text enters as text, never as markup**; fenced code dim, `#` headings bold,
`- `/`* ` bullets as `• `. Opening rule (`action_open_file`, `app.py:773-790`): if the configured mode prefers
the reader, use it unless the file "não é texto" or is "grande demais", in which case fall through to the
system app; log `abrindo <name> → <app>`.

### A.5 Key bindings

#### A.5.1 Global help — verbatim (`show_help`, `app.py:2147-2167`)

Title of the help modal: `Atalhos · <Face> · <Panel> › <Tab>` (the face name is omitted for Execução).
First block is **"Neste contexto"** = the context keys of A.5.3 with `⚡ ` / `◆ ` prefixes. Then, verbatim:

**Navegação**

| key | text |
|---|---|
| `j k ↑ ↓` | mover na lista |
| `tab / shift+tab` | próxima / anterior face (Execução · Portfólio · Configurações) |
| `1-6` | ir ao painel (6 = log) |
| `[ ] ← →` | aba anterior / próxima (h l também) |
| `enter` | ampliar o detalhe |
| `esc` | voltar |

**Em qualquer tela**

| key | text |
|---|---|
| `?` | esta ajuda — dentro do formulário do ICE, a metodologia de pontuação |
| `:` | paleta de comandos |
| `/` | filtrar a lista — de novo, refina o que sobrou; esc tira um filtro por vez |
| `g` | buscar em tudo |
| `N` | nova nota na inbox |
| `` ` `` | abre / fecha o log |
| `r` | regenerar views |
| `ctrl+t` | tema claro / escuro |
| `q` | sair |

Footer line, verbatim: `⚡ roda o agente  ·  ◆ gate — confirmar aprova`

#### A.5.2 Global keys — actual behaviour (`handle`, `app.py:837-887`)

| key | behaviour |
|---|---|
| `j` / `down`, `k` / `up` | move selection ±1 (in the log: scroll; zoomed: scroll the detail ×3) |
| `home` / `end` | first / last (log: top / bottom) |
| `pagedown` / `pageup` | ±8 |
| `1`…`6` | focus panel n (6 = log; focusing the log cancels zoom) |
| `l` / `right` / `]` | next tab (clamped, no wrap) |
| `h` / `left` / `[` | previous tab |
| `tab` / `shift+tab` | next / previous face (only on the main screen; inside modals they keep Textual's focus behaviour, `app.py:931-943`) |
| `?` | context help |
| `:` or `ctrl+p` | command palette |
| `g` | global search |
| `/` | add a filter level (not in the log, not in Resumo) |
| `r` | `brain render` — **or** "resposta livre ao agente" when the last ⚡ run left questions and has a session (`pending_reply`) |
| `N` | new note (pre-linked to the selected action / goal / project / deliverable) |
| `` ` `` | toggle focus between the log and the previous panel |
| `q` | quit (double press while busy) |
| `ctrl+t` | light/dark theme |
| `escape` | leave zoom; else pop the **last** filter level of the focused list |
| `enter` (fallback) | toggle zoom when the context defines no `enter` |

Bottom bar, right side (`refresh_hints`, `app.py:701-709`), in this order, each omitted when the context
defines the same key ("a tecla de contexto vence"): `esc tira filtro (n)` (only when filtered) · `? ajuda` ·
`: comandos` · `N nota` · `/ filtrar` (or `/ refinar filtro`) · `g buscar` · `r render` (or `r resposta ao
agente`) · `q sair`, then the version badge. Hint colours: context key cyan, **gate key yellow with `◆ `**,
**agent key magenta with `⚡ `** (`app.py:699-700`).

Legacy aliases still accepted, hidden ("por uma versão", since 2.15.0 — never removed; `KEY_ALIASES`,
`app.py:165-169`): Ações `D → d`, `a → T`; Portfólio › Registro › Pessoas `u → e`.

#### A.5.3 Context keys (`ctx_keys`, `app.py:1014-1166`; `portfolio_keys.py:21-68`; `config_keys.py:16-34`)

`◆` = gate (confirming the form is the approval); `⚡` = launches the agent. "Shown when" is the item
condition; the label is the verbatim hint text.

**Execução › [1] Status › Resumo**

| key | label | shown when | does |
|---|---|---|---|
| `i` | ⚡ primeira entrevista | brain is empty | agent `/init` |
| `n` | nota | always | `note.add` form |
| `u` | ⚡ atualizar tudo | always | agent `/update` |
| `c` | ⚡ puxar fonte | always | source picker → agent `/connect <key>` |
| `d` | ⚡ processar inbox | always | agent `/dump` |
| `b` | ⚡ brief | always | agent `/brief` |
| `o` | painel HTML | always | `brain render --open` |

**Execução › [1] Status › Fontes**

| key | label | shown when | does |
|---|---|---|---|
| `n` | adicionar | always | `watch.add` form |
| `space` | recolher grupo / mostrar grupo | row is a source or a group header | collapse/expand the kind group (session only) |
| `e` | editar | source in `watch.toml` | `watch.edit` form |
| `x` | desligar / ligar | source in `watch.toml` | `brain watch edit <key> --set enabled=false\|true` (no confirm) |
| `d` | remover / tirar da lista | any source (label depends on in-watch) | `watch.remove` confirm |
| `w` | incluir no watch | source **not** in `watch.toml` | `watch.add` form pre-filled with the key |
| `c` | ⚡ puxar | any source | agent `/connect <key>` |
| `o` | ordem: ↓ recente / ordem: ↑ antigo | always | toggle sort by last pull |
| `u` | ⚡ atualizar tudo | always | agent `/update` |

**Execução › [1] Status › Sistema**

| key | label | shown when | does |
|---|---|---|---|
| `enter` | executar | always | run the selected `SYS_OPS` entry (A.8) |
| `U` | atualizar | selected op is `sys:update` | confirm → `brain update` (apply) |

**Execução › [2] Ações** (all three tabs)

| key | label | shown when | does |
|---|---|---|---|
| `n` | nova | always | `action.new` form; list pre-set from the tab |
| `c` | fechar | action open | `action.close` form |
| `e` | editar | action open | `action.edit` form |
| `s` | status | action open | cycle `aberta → fazendo → aguardando → aberta` (refused with a log line while it has open blockers) |
| `t` | prazo | action open | `action.due` form |
| `d` | descartar | action open | `action.drop` form |
| `M` | mesclar | action open | `action.merge` form |
| `m` | cobrar | tab `waiting`, any item | pre-filled `outbox.draft` |
| `o` | reabrir | action closed | `action.reopen` form |
| `z` | depois / voltar | action open | `brain action update <id> --park\|--unpark --by owner` |
| `v` | vista: <current> | always | cycle Todas → Esta semana → Mais adiante → Depois |
| `O` | ordem: <current> | always | cycle Prazo ↔ ID |
| `T` | todas / só recentes (mine) / só abertas | always | toggle show-all |
| `enter` | ficha | always | zoom |

**Execução › [3] Plano**

| key | label | shown when | does |
|---|---|---|---|
| `n` | novo projeto / novo entregável / nova ação / novo goal ou filho | depends on the item kind (goal / project / deliverable / none); ◆ when it creates a goal or a project | `project.new` in the goal · `deliverable.new` in the project · `action.new` linked to the deliverable · `goal.new` |
| `G` | ◆ novo goal | always | `goal.new` |
| `e` | editar (◆ for goal/project) | any item | `goal.edit` / `project.edit` / `deliverable.edit` |
| `space` | feito | deliverable | toggle: not done → `deliverable.done` form (evidence); done → `brain plan deliverable <id> --status nao-iniciado --by owner` |
| `s` | estado | deliverable | `deliverable.state` form |
| `enter` | recolher | goal or project | collapse / expand |
| `P` | progresso | goal or project | `progress.declare` form |
| `E` | ◆ mudar árvore | always | edit a copy of `goals.md` in `$EDITOR` → diff → `plan.log` gate (A.6.4) |
| `S` | exportar | always | `share.export` form (kind pre-set to goal/project/status) |

**Execução › [4] Aprovar › Perguntas**

| key | label | shown when | does |
|---|---|---|---|
| `a` | responder | ASK `aberta` | option picker or free-text form (A.10.4) |
| `d` | descartar | ASK `aberta` | `ask.drop` form |
| `R` | ⚡ retomar o agente | always | resume the agent session with all answered ASKs (A.10.5) |
| `T` | todas / só abertas | always | toggle |

**› Propostas**

| key | label | shown when | does |
|---|---|---|---|
| `a` | ◆ aceitar | proposal `aberta` | `proposal.accept` form |
| `d` | rejeitar | proposal `aberta` | `proposal.reject` form |
| `T` | todas / só abertas | always | toggle |

**› Outbox**

| key | label | shown when | does |
|---|---|---|---|
| `n` | rascunhar | always | `outbox.draft` form |
| `A` | ◆ aprovar | `rascunho` | `outbox.approve` form showing the exact text |
| `S` | ⚡ enviar | `aprovada` | agent sends via Slack MCP then `brain outbox sent` |
| `d` | cancelar | `rascunho` or `aprovada` | `outbox.cancel` form |
| `T` | todas / só pendentes | always | toggle |

**› Foco**

| key | label | shown when | does |
|---|---|---|---|
| `p` | planejar | always | `focus.plan` form |
| `A` | ◆ aprovar | plan `proposto` | `focus.approve` form |
| `a` | ◆ aplicar | plan `aprovado` | `focus.apply` form (mode ics / google) |
| `s` | sync | always | `focus.sync` form (dry-run / remover agora) |

**› Publicar**

| key | label | shown when | does |
|---|---|---|---|
| `n` | pedir | always | `publish.request` form (refused with a red log line when `[publish].destinations` is empty) |
| `A` | ◆ aprovar | `solicitada` | `publish.approve` form |
| `p` | ⚡ publicar | `aprovada` | agent posts and runs `brain publish done` |
| `d` | cancelar | `solicitada` or `aprovada` | `brain publish cancel <id>` (no confirm) |

**Execução › [5] Registro**

| tab | key | label | shown when | does |
|---|---|---|---|---|
| Decisões | `n` | nova | always | `decision.new` |
| Decisões | `S` | superar | any decision | `decision.supersede` |
| Entregas | `n` | nova | always | `delivery.new` |
| Artefatos | `o` | abrir RAW | any artifact | open the RAW file in `$PAGER` (default `less`), only if it resolves inside the vault |

**[6] Log de comandos** (identical on every face)

| tab | key | label | shown when | does |
|---|---|---|---|---|
| Log | `c` | limpar o log | always | clear |
| Log | `j k` / `1-5` | (subtitle ` j k rolam · c limpa · 1-5 voltam `) | — | scroll / leave |
| Feedback | `n` | nova | always | `feedback.new` form |
| Feedback | `p` | publicar | FB `pendente` or `falhou` | `brain feedback push <id> --approval tui` (**no confirm**) |
| Feedback | `d` | retirar | FB `pendente` or `falhou` | `feedback.withdraw` form |
| Feedback | `r` | retratar | FB `criado` | `feedback.retract` form |
| Feedback | `s` | sincronizar issues | always | `brain feedback sync` |
| Feedback | `T` | todas / só pendentes | always | toggle |

**Portfólio**

| panel | key | label | shown when | does |
|---|---|---|---|---|
| [1] Visão, [4] Matriz | `o` | mapa HTML | always | `brain render --open portfolio` |
| [2] Processos | `n` | novo | always | `process.new` (needs ≥ 1 area; otherwise jumps to Áreas and opens `area.new`) |
| | `e` | editar | process row | `process.edit` |
| | `L` | ligar doc | process row | `doc.link` with the target fixed |
| | `o` | abrir playbook | process row | open the playbook document |
| | `a` | nova oportunidade | process row | `opportunity.new` pre-filled with area + process |
| | `d` | aposentar | process row | `process.retire` |
| [3] Oportunidades | `n` | nova | always | `opportunity.new` (duplicate check, A.6.3) |
| | `e` | editar | opp row | `opportunity.edit` |
| | `s` | status | opp row | status picker |
| | `i` | ICE | opp row | `opportunity.score` form (`?` = methodology) |
| | `c` | confirmar ICE | ICE is only suggested | `brain opportunity score <id> --impact I --confidence C --ease E --by owner` with the suggested values |
| | `L` | ligar doc | opp row | `doc.link` |
| | `v` | evidência | opp row | `opportunity.evidence` |
| | `O` | ⚡ one-pager | opp row | agent `/opportunity onepager <id>` |
| | `p` | ◆ promover | not promoted | `opportunity.promote` form with live diff preview |
| | `d` | descartar | status not `descartada`/`entregue` | status → `descartada` (asks the reason) |
| [4] Matriz › Ranking | `s`, `i` | status, ICE | opp row | same as above |
| [5] Registro › Áreas | `n` / `e` | nova / editar | — / any row | `area.new` / `area.edit` |
| [5] › Documentos | `enter` / `d` | abrir / desligar | any row | open the document / `doc.unlink` confirm |
| [5] › Pessoas | `n` / `e` / `a` | nova / editar / alias | — / row / row | `person.new` / `person.edit` / `person.alias` |
| [5] › Pessoas | `R` | resolver nome | always | `person.resolve` ("Quem é…?", writes nothing) |

**Configurações**

| panel | key | label | shown when | does |
|---|---|---|---|---|
| [1] Memória › Provedores | `m` | modo da memória | always | `memory.mode` form (mode + providers + keys + typed consent for full) |
| | `s` | mudar provedor | always | `memory.provider` form (one slot) |
| | `w` | wizard da memória | always | suspends the TUI and runs `brain setup --only memoria` interactively |
| | `enter` | ficha | any row | zoom |
| [2] Instância › Saúde | `f` | corrigir | check has a fix | apply `doctor.fix_for` (below) |
| | `o` | testar online | always | `brain doctor --online`, output in a modal titled "Saúde da instância" |
| | `a` | como abrir arquivos | always | `open.set` form |
| | `enter` | ampliar | always | zoom |

`f` (corrigir) behaviour (`fix_doc`, `app.py:1811-1846`; rule table in `doctor.py:1195-1219`): `agent: dump` →
⚡ `/dump`; `agent: connect` + key → ⚡ `/connect <key>`; `sys: <op>` → goes to Execução › Status › Sistema and
*selects* that op (does not run it); `go: (panel, tab)` → navigates there. Mapping at this commit: check
`inbox` → dump; `noturno` (never ran / no schedule) → select `sys:schedule`; `ações sem prazo` → Ações › mine;
`fonte <key>` → connect; `mensagens` → Outbox; `foco` → Foco; `propostas` → Propostas; `perguntas` → Perguntas.

### A.6 Modals and forms

#### A.6.1 Modal types (`modals.py`)

| Modal | Purpose | Keys | ref |
|---|---|---|---|
| `FormModal` | every form | `enter` confirm (in a multi-line box `enter` breaks the line; with an open dropdown it picks the option); `ctrl+s` confirm; `tab` next field; `space`/arrow opens a choice list; `ctrl+o` opens the multi-line text in `$VISUAL`/`$EDITOR` and brings it back; `?` opens the form's guidance (only forms with help — ICE); `esc` cancels (first `esc` closes an open suggestion list) | `modals.py:104-412` |
| `ChoiceModal` | question with few exits | arrows + `enter`, or the option's letter; `esc` returns `''` | `:415-444` |
| `PickerModal` | palette, search, source picker, ASK options, status picker | type to filter (async, cancellable), `↑↓`, `enter`, `esc` | `:447-510` |
| `ConfirmModal` | yes/no with the command preview and an optional ` porta · <door> ` banner | `enter` / `esc` | `:513-534` |
| `AgentModal` | ⚡ launch confirmation | `enter` rodar · `y` copiar o prompt · `esc` cancelar | `:537-565` |
| `TextModal` | help, reader, command output | `esc`, `q`, `?` close | `:568-583` |
| `FilterModal` | one filter level, applied live while typing | `enter` mantém · `esc` desfaz só este filtro | `:586-613` |

`FormModal` anatomy (`modals.py:123-160`): title (prefixed `◆ gate · ` in yellow and an amber border when the
form is a gate); dim subtitle; optional fixed "extra" block above the fields (diff, exact message text);
one row per field: label (+ red ` *` when required) and an `Input`, `Select`, or `TextArea`; a suggestion
dropdown under free-text fields with suggestions; a dim "resolved value" line under each field (e.g. the
date a relative expression resolves to, the duplicate warning, the model the provider would use);
**a live preview of the exact `$ brain …` command(s)** in a box with a green left border; the error line;
the key legend.

Field behaviours the web forms must reproduce (`Field`, `modals.py:37-53`):

- `req` — blocks submit with `Preencha "<label>".` and focuses the field (`:383-387`).
- `check(value[, all])` → error message blocks submit (`:388-393`).
- `res` / hint — support text under the field, debounced 120 ms while typing (`:290-297`).
- `show(values)` — conditional fields; a hidden field counts as `""`, with no required/check (`:254-260`).
- `options(values)` + `depends` — a list that is recomputed when another field changes, keeping the value
  if still valid (`:312-318`); an empty list degrades to `— escolha —` and required blocks the submit
  (`:62-67`).
- `fill` — auto-fills this field when another changes (e.g. list `mine` → owner `eu`) (`:304-309`).
- `suggest` — free text with autocomplete: filters by id/number/title words without accent/case
  (`forms.filter_options`), supports comma-separated multi-values (completes only the last token), `↓` opens
  the list, `enter` on a highlighted suggestion applies it instead of submitting (`:176-243`, `:363-373`).
- `multi` — big text box; `secret` — password input (API keys).
- Gate forms: the approval field (`auto="surface"`) is **not shown**; confirming the form is the approval and
  the surface fills `--approval`/`--quote` with `tui` (`app.py:1343`; `forms.py:86-90`). Exception: the full
  memory mode consent stays typed (`forms.py:565-566`).

#### A.6.2 Form catalogue

The TUI opens forms by id from the single spec `brainlib/forms.py` (`open_form`, `app.py:1311-1346`). All
forms the TUI opens, with the command they build and whether the web panel also has them (`where` in the
spec):

| Form id | Title | Command | Gate | TUI only? |
|---|---|---|---|---|
| `goal.new` | Novo goal {nid} | `plan add-goal "{title}" [--horizon] [--why] …` | ◆ | |
| `project.new` | Novo projeto {nid} em {goal} | `plan add-project {goal} "{title}" [--owner]` | ◆ | |
| `deliverable.new` | Novo entregável {nid} em {project} | `plan add-deliverable {project} "{title}" [--due] [--weight]` | | |
| `goal.edit` / `project.edit` | Editar {id} | `plan edit {id} [--title --status --horizon --why \| --owner]` | ◆ | |
| `deliverable.edit` | Editar {id} | `plan edit {id} [--title --due --weight]` | | |
| `plan.log` | Mudança na árvore do plano | `plan log --diff … --reason … [--evidence …]` | ◆ | **yes** — "nasce da edição do goals.md no $EDITOR (a TUI mostra o diff); o painel edita a árvore pelos formulários" (`forms.py:245-246`) |
| `deliverable.done` | Marcar {id} como feito | `plan deliverable {id} --status feito [--evidence] --by owner` | | |
| `deliverable.state` | Estado de {id} | `plan deliverable {id} --status {st} [--evidence] --by owner` | | |
| `progress.declare` | Declarar progresso de {id} | `progress {id} {pct} [--note]` | | |
| `share.export` | Exportar para um colega | `share {kind} [{target}] --format html\|md` | | |
| `action.new` | Nova ação{in_deliv} | `action open "{title}" … --by owner` | | |
| `action.edit` | Editar {id} | `action update {id} … --by owner` | | |
| `action.close` | Fechar {id} | `action close {id} --how "…" [--outcome "…"] --by owner` | | |
| `action.due` | Prazo de {id} | `action update {id} --due …\|--clear-due --by owner` | | |
| `action.drop` | Descartar {id} | `action drop {id} --reason "…" --by owner` | | |
| `action.merge` | Mesclar {id} | `action merge {id} --into {into} --by owner` | | |
| `action.reopen` | Reabrir {id} | `action reopen {id} --reason "…" --by owner` | | |
| `note.add` | Nova nota | `note add --text … [--link …]` | | |
| `note.edit` | Editar {name} | `note edit {path} --text "…"` | | **yes** — "editar a nota de hoje pede o arquivo da inbox aberto; o painel cria notas e as mostra" (`forms.py:330`) |
| `proposal.accept` | Aceitar {id} | `proposal accept {id} --quote …` + follow-ups by kind (`action close` / `action update --effort` / `action merge` / `action drop --duplicate-of`) | ◆ | |
| `proposal.reject` | Rejeitar {id} | `proposal reject {id} --quote …` | | |
| `ask.answer` | Responder {id} | `ask answer {id} "{answer}" --by owner` | | |
| `ask.drop` | Descartar {id} | `ask drop {id} --reason "…" --by owner` | | |
| `agent.arg` | {name} | (no command — collects the argument of a ⚡ skill) | | **yes** (panel has its own prompt, `forms.py:351`) |
| `ask.free` | Resposta livre ao agente | resume the session, or fallback `note add --text "…"` | | **yes** — "retoma a sessão do agente (claude --resume); o painel não roda o agente" (`forms.py:354`) |
| `outbox.draft` | Rascunhar mensagem | `outbox draft --to … --text … [--ref] [--why] [--channel email]` | | |
| `outbox.approve` | Aprovar {id} → {to_name} | `outbox approve {id} --quote …` | ◆ | |
| `outbox.cancel` | Cancelar {id} | `outbox cancel {id} [--reason]` | | |
| `focus.plan` | Planejar foco | `focus plan --days N` | | |
| `focus.approve` | Aprovar plano {id} | `focus approve {id} --quote …` | ◆ | |
| `focus.apply` | Aplicar {id} | `focus apply {id} --mode ics\|google` | ◆ | |
| `focus.sync` | Sincronizar o foco | `focus sync [--dry-run]` | | |
| `publish.request` | Pedir publicação | `publish request {report} --to {destination}` | | |
| `publish.approve` | Aprovar {id} | `publish approve {id} --quote …` | ◆ | |
| `decision.new` | Registrar decisão | `decision add "{title}" --decided-by … [--project] [--context] [--rationale] --by owner` | | |
| `decision.supersede` | Superar {id} | `decision supersede {id} --reason … [--by-decision DEC-####] --by owner` | | |
| `delivery.new` | Registrar entrega | `delivery "{title}" [--ref] [--result] [--impact] [--evidence] --by owner` | | |
| `person.new` | Nova pessoa | `person add "{name}" [--id] [--alias…] [--role] [--relation] [--email] --by owner` | | |
| `person.edit` | Editar {id} | `person update {id} …` | | |
| `person.alias` | Alias para {id} | `person alias {id} <aliases…> --by owner` | | |
| `person.resolve` | Quem é…? | `person resolve "{text}"` | | |
| `memory.ask` | Memória: perguntar | `memory recall\|reflect "{q}" --bank mem\|raw [--tags]` | | **yes** — "o painel não fala com o servidor da memória; a busca dele é o índice" (`forms.py:443`) |
| `feedback.new` | Sugestão ou bug | `feedback add "{title}" --kind sugestao\|bug [--body] [--no-push] [--force] --by owner` | ◆ | |
| `feedback.withdraw` | Retirar {id} | `feedback withdraw {id} --reason … --by owner` | | |
| `feedback.retract` | Retratar {id} | `feedback retract {id} --withdraw\|--correct --reason … [--body …]` | ◆ | |
| `process.new` / `process.edit` | Novo processo / Editar {id} | `process add\|update … --by owner` | | |
| `process.retire` | Aposentar {id} | `process retire {id} --reason … --by owner` | | |
| `opportunity.new` / `.edit` | Nova oportunidade / Editar {id} | `opportunity add\|update … --by owner` | | |
| `opportunity.status` | Status de {id} | `opportunity status {id} {status} [--reason] --by owner` | | |
| `opportunity.score` | ICE de {id} | `opportunity score {id} --impact --confidence --ease --by owner` | | |
| `opportunity.evidence` | Evidência de {id} | `opportunity evidence {id} --source … --by owner` | | |
| `opportunity.promote` | Promover {id} | `opportunity promote {id} --level goal\|project\|deliverable [--goal\|--project] --title … --approval …` | ◆ | |
| `area.new` / `area.edit` | Nova área / Editar a área {id} | `area add\|update … --by owner` | | |
| `doc.link` | Ligar documento a {target} | `doc link {target} --kind … --ref … [--title] [--watch] --by owner` | | |
| `doc.unlink` | Desligar o documento de {target} | `doc unlink {target} --ref … --by owner` (confirm only) | | |
| `watch.add` / `watch.edit` | Adicionar fonte… / Editar a fonte {key0} | `watch add {key} --kind …` / `watch edit {key0} …` | | |
| `watch.remove` | Remover a fonte {key} | `watch remove {key}` (confirm only) | | |
| `open.set` | Como abrir arquivos | `files set --mode auto\|ide\|brain [--ide …]` | | |
| `memory.mode` | Memória: modo e provedores | `memory setup --mode none\|embed\|full [--provider --model --embeddings --reranker --key --emb-key --reranker-key --approval]` | ◆ | **yes** as a form — the panel has a dedicated Memória screen (`forms.py:571-572`) |
| `memory.provider` | Provedor da memória | `memory providers set {slot} --provider … [--model --base-url --key --models --effort --efforts --recall --candidates]` | | **yes** as a form — same reason (`forms.py:610-612`) |

Forms with no fields (`watch.remove`, `doc.unlink`) open as a `ConfirmModal` with the command preview
(`app.py:1326-1333`).

#### A.6.3 TUI-side behaviour layered on top of the forms

These live in `app.py` / `portfolio_keys.py`, **not** in `forms.py`; the web panel may or may not have them.

1. **Duplicate guard on a new action** (`f_new_action.check_dup`, `app.py:1437-1484`): on confirm, builds a
   profile (title, link, project, deliverable, resolved people; "eu" → the owner) and asks
   `dupes.similar(…, threshold=dupes.STRONG)`. Hits → `ConfirmModal` **"Possível duplicata"** listing up to 3
   (`• TASK-#### · title (0.87)`) + *"Criar mesmo assim?"*, which re-runs the command with `--force`. No
   strong hit but hits at `dupes.CANDIDATE` → only a yellow log line `↳ parecidas (confira se não é a
   mesma): …`. While typing the title (≥ 8 chars), the hint under the field shows
   `parecida com TASK-#### · <title> (0.87)` (`dup_res`, `app.py:1281-1286`); the duplicate index is cached
   per store load (`store.py:253-256`).
2. **Offer an agent-suggested due date** (`after_suggest`, `app.py:1419-1431`): after creating an action with
   no due date on `mine`/`waiting`, opens the ⚡ modal **"Sugerir prazo para TASK-####"** with prompt
   `/todo prazo TASK-####` and bullets: *"Lê o contexto: PLANNING (prazos de projeto/entregável), acordos com
   pessoas, agenda e carga atual"* · *"Grava o prazo como sugestão (brain action update … --due-suggested):
   fica roxo até você definir a data"* · *"Sem base para sugerir, diz 'não consta' e deixa a ação sem prazo"*.
3. **Note of today: edit or create another** (`f_note.intercept`, `app.py:1489-1525`): if a note for the same
   link was created today and is still in the inbox, a `ChoiceModal` **"Editar a nota de hoje ou criar
   outra?"** shows when it was created/edited and its first 4 lines, with options `e` *"Editar a existente (o
   que você digitou entra no fim do texto dela)"* and `n` *"Nova nota (<file name>)"*. Editing uses the
   TUI-only `note.edit`.
4. **Chase** (`f_chase`, `app.py:1563-1566`): `m` on a `waiting` action opens `outbox.draft` with
   `to = owner of the action`, text `Oi <first name>, como está "<title>"?`, `ref = TASK id`,
   `why = "prazo venceu"` when overdue else `"acompanhamento"`.
5. **Recipient check** (`_check_recipient`, `app.py:1688-1701`): `#canal` is taken as is; a person must
   resolve to exactly one id (`pessoa '<v>' não encontrada. Cadastre em Registro › Pessoas.` /
   `'<v>' é ambíguo: a, b.`); the result must be in `[outbound].allow` (`'<to>' não está em
   [outbound].allow do config/brain.toml`).
6. **People check** in any people field (`_people_check`, `portfolio_keys.py:81-92`): each comma-separated
   name must be "eu", an id, or resolve uniquely.
7. **Opportunity duplicate guard** (`f_opp_new.intercept`, `portfolio_keys.py:130-142`):
   `portfolio.duplicates(title, problem, …)` → `ConfirmModal` "Possível duplicata" listing
   `OPP-#### (status) · title · similaridade 0.NN` + *"Gravar mesmo assim? (Se for a mesma ideia, cancele e
   use v: evidência.)"* → `--force`.
8. **Area prerequisite** (`_need_area`, `portfolio_keys.py:71-79`): creating a process or opportunity with no
   area cadastrada logs *"Cadastre uma área primeiro (painel 5 › Áreas, tecla n)."*, navigates there and
   opens `area.new`.
9. **Status picker rules** (`pick_status` / `set_status`, `portfolio_keys.py:158-186`): order `ideia, triagem,
   priorizada, em-andamento, piloto, validando, entregue, em-espera, descartada`; notes ` ← atual`,
   ` (pede motivo)` for lateral statuses (`schema.OPP_REASON_STATUS`), ` (só promovendo: p)` for
   `em-andamento` when not promoted; choosing `em-andamento` unpromoted is refused with a log line;
   lateral statuses open `opportunity.status` to collect the reason; the others run directly.
10. **Promote preview** (`promote_diff`, `app.py:1288-1299`): the hint under "nível" shows the exact lines
    the promotion will add to `goals.md` (`cria:` + `+ …`), computed by `cli_portfolio.promote_proposal`.
11. **Provider model hint** (`provider_model`, `app.py:1301-1306`): shows the recommended model(s) per
    operation for the chosen provider.
12. **After-accept guidance** (`f_accept.after`, `app.py:1673-1679`): for `mudar-plano` → *"Proposta aceita.
    Para executar a mudança do plano, use E (gate) no painel 3."*; `framework` → *"Proposta aceita. A issue
    vai pro GitHub do framework (porta 7) — veja o resultado no log › Feedback."*; `atualizar-acao`/`outro` →
    *"Proposta aceita. Aplique a mudança na ação com e (editar), se for o caso."*
13. **Jump to what was just created**: goal/project/deliverable (id pre-computed with
    `planning.next_*_id`, `app.py:1389-1400`), process/opportunity (last id of the prefix,
    `portfolio_keys.py:147-152`), person (`slugify(name)`, `app.py:1758-1765`), message draft (goes to
    Outbox, `app.py:1703-1709`), source (`app.py:1990-2002`).
14. **Form "today"** is recomputed on every form open so a TUI left open overnight does not resolve
    "amanhã" one day early (`form_model`, `app.py:1271-1277`).

#### A.6.4 The `E` structural gate (TUI-only flow) — `edit_plan` / `gate_for_plan`, `app.py:1611-1668`

1. Copy `PLANNING/goals.md` to a temp dir; open it in `$VISUAL`/`$EDITOR` (default `vi`; `cursor`/`code` get
   `--wait` appended, `app.py:48-53`) with the terminal handed over (`App.suspend`).
2. Unchanged → log `PLANNING/goals.md: nada mudou`.
3. Changed → open the `plan.log` gate form with the unified diff (1 line of context) above the fields, first
   40 diff lines coloured, then `… +N linhas`. Fields: *resumo do diff* (required), *motivo* (required),
   *evidência*.
4. On confirm: if the real `goals.md` changed since step 1 → abort (*"goals.md mudou fora do TUI enquanto o
   gate estava aberto: edição abortada para não sobrescrever"*). Else write the new content atomically and
   run `brain plan log --diff … --reason … [--evidence …] --approval tui`.
5. If the command fails → restore the previous content (*"registro do gate falhou: goals.md voltou ao que
   era"*), unless the file changed again meanwhile (*"goals.md mudou de novo fora do TUI: não desfiz a
   edição; confira e registre com E (gate)"*).
6. Cancel → *"mudança do PLANNING descartada (goals.md não foi alterado)"*.

The panel replaces this with per-node forms and toasts `mudança livre no goals.md: E na TUI abre o editor e
mostra o diff (gate) — aqui, n cria e e edita o item` (`brainlib/assets/src/extra.js:2153`, `:2169`).

### A.7 How a command runs (the write pipeline)

`run_cmds` → `_exec` (`app.py:1169-1219`). This is the only write path of the TUI besides the exceptions in A.0.

| Step | Behaviour | ref |
|---|---|---|
| 1 | A batch is a list of argv lists. It runs in a Textual worker (`exclusive=False`) under the single `asyncio.Lock`; a second batch or an agent run waits for the first | `app.py:1173`, `:1177` |
| 2 | `busy = "executando…"` shows in the detail subtitle | `app.py:1180-1181` |
| 3 | Per command: log `$ brain …` in cyan (the hardened, redacted line of `bridge.display`), then `bridge.run_brain` in a thread | `app.py:1184-1185` |
| 4 | stdout: first **40** lines to the log (green when rc 0), then `… +N linhas`; no stdout and rc 0 → `✓ ok` | `app.py:1186-1197` |
| 5 | Failure: stderr in red, or `saiu com código <rc>`; **the batch stops at the first failure** (later commands of a multi-step form are not run, earlier ones are not undone) | `app.py:1192-1195` |
| 6 | `on_fail()` when any command failed (only user: the `E` gate rollback) | `app.py:1198-1199` |
| 7 | Success and `render=True` → `brain render` runs automatically; log `↻ brain render · <first stdout line or 'views regeneradas'>`; any later stdout line starting with `⚠ colheita:` is shown in yellow; a failed render is a **warning**, not an error: `⚠ brain render falhou (código N) — FRESH e o painel HTML ficaram velhos: <last line, 160 chars>` | `app.py:1236-1248`; test `tests/test_tui_fixes.py::test_render_failure_logged_as_warning` |
| 8 | Store reload (always, also after a failure); a broken ledger gives `ERRO ao reler o ledger: …` and keeps the previous data | `app.py:1250-1254` |
| 9 | `finally`: `busy = ""`, quit confirmation disarmed, redraw | `app.py:1203-1209`; test `tests/test_tui.py::test_busy_resets_when_worker_raises` |
| 10 | `show="<title>"` → the full output of the batch opens in a `TextModal` (used by doctor online, upstream scan, providers, memory ask, ICE score, open.set) | `app.py:1210-1211` |
| 11 | `after()` runs only on success, **with `self.face` temporarily set to the face where the command was started**, so navigation callbacks act on the right face even if the owner switched faces meanwhile | `app.py:1212-1219` (no test found) |

Which calls skip the automatic render (`render=False`): `brain render` itself, every Sistema op, `watch add/edit/remove`
and the enable toggle, `note add`/`note edit`, `share`, `focus sync`, `publish request`, `person resolve`,
`memory recall/reflect`, `memory setup`, `memory providers set`, `files set`, the agent-argument form
(`app.py:1257`, `:1521`, `:1525`, `:1586`, `:1732`, `:1739`, `:1772`, `:1775`, `:1871`, `:2011`, `:2029`, `:2043`,
`:2061`; `config_keys.py:50`, `:59`, `:64`).

Commands that run with **no form and no confirmation** (one key press = one ledger event):

| Key | Command | ref |
|---|---|---|
| Ações `s` | `action update <id> --status <next> --by owner` | `app.py:1541-1548` |
| Ações `z` | `action update <id> --park\|--unpark --by owner` | `app.py:1366-1368` |
| Plano `space` on a done deliverable | `plan deliverable <id> --status nao-iniciado --by owner` | `app.py:1571-1573` |
| Fontes `x` | `watch edit <key> --set enabled=false\|true` | `app.py:2023-2030` |
| Publicar `d` | `publish cancel <id>` | `app.py:1745-1746` |
| Feedback `p` | `feedback push <id> --approval tui` (**publishes a public GitHub issue**) | `feedback_keys.py:20-22` |
| Feedback `s` | `feedback sync` (network read) | `feedback_keys.py:38-39` |
| Oportunidades `c` | `opportunity score <id> --impact I --confidence C --ease E --by owner` (suggested values) | `portfolio_keys.py:197-200` |
| Oportunidades `s` to a non-lateral status | `opportunity status <id> <status> --by owner` | `portfolio_keys.py:186` |
| `r` | `render` | `app.py:1256-1257` |

### A.8 The Sistema tab (`SYS_OPS`, `store.py:92-190`)

Execução › [1] Status › Sistema lists 36 fixed operations (24 commands + 12 agent skills). `enter` runs the selected one (`run_sys`,
`app.py:1853-1878`). The same table is the **allowlist of the web panel's agent endpoint**
(`serve.py:955-964`: only entries with `"agent"` are accepted by `POST /api/agent`).

Flags: `confirm` = `ConfirmModal` first; `door` = confirm with the ` porta · <door> ` banner; `show` = output
in a modal; `external` = interactive, terminal handed over; `info` = prints a hint only; `apply` = second
command behind `U` + confirm.

| id | Name | Command | Flags | Description shown (verbatim) |
|---|---|---|---|---|
| `sys:render` | Regenerar views | `render` | — | Colhe checkboxes e status editados à mão e reescreve todo o FRESH (Markdown e painel HTML). Roda sozinho depois de cada escrita feita aqui. |
| `sys:open` | Abrir o painel HTML | `render --open` | — | Regenera as views e abre o painel (um arquivo, offline) no navegador. |
| `sys:openpf` | Abrir o mapa de oportunidades (HTML) | `render --open portfolio` | — | Regenera as views e abre o mapa do portfólio — oportunidades, processos, áreas, pessoas e arquivos — num arquivo só, offline e navegável, feito para compartilhar (FRESH/dashboard/portfolio.html). |
| `sys:sync` | Colher edições do dono | `sync` | — | Só colhe o que você editou à mão (checkbox em todo.md, status: na ficha da ação, goals.md), sem redesenhar as views. |
| `sys:validate` | Validar o ledger | `validate` | — | Relê o livro-razão inteiro, o PLANNING e os aliases. Sai com código 4 se achar inconsistência. |
| `sys:doctor` | Saúde online | `doctor --online` | show "Saúde da instância" | O mesmo que a aba Saúde, mais o teste do servidor de memória (Hindsight), se estiver ligado. |
| `sys:update` | Atualizar o framework | `update --check`; apply `update` | apply | git pull seguro, sem tocar no vault nem na config. Mostra primeiro o que chegou (--check); U aplica. |
| `sys:upstream` | Varredura upstream | `upstream scan` | show "Varredura upstream" | Procura dado pessoal em melhorias locais antes de elas subirem ao repositório público. |
| `sys:hook` | Hook pre-push: status | `upstream hook status` | — | Mostra se o hook que roda a varredura antes do push está instalado. |
| `sys:memory` | Memória: sincronizar | `memory sync` | — | Envia ao Hindsight só o que mudou. O vault continua sendo a verdade. Exige [memory] engine = hindsight. |
| `sys:memstatus` | Memória: status | `memory status` | — | Estado dos bancos brain-mem e brain-raw e o que está pendente. |
| `sys:recall` | Memória: perguntar | form `memory.ask` → `memory recall\|reflect "…" --bank mem\|raw [--tags]` | show "Memória" | recall devolve os trechos; reflect pede uma resposta sintetizada. O trecho ainda precisa apontar para um documento do vault (/ask confirma no arquivo). |
| `sys:memsetup` | Memória: criar bancos | `memory setup` | confirm | Cria ou atualiza os bancos brain-mem e brain-raw no servidor. |
| `sys:provshow` | Memória: provedores | `memory providers show` | show "Provedores" | O stack atual: LLM, embeddings e reranker — quem é local, quem é nuvem (egress), chave presente. |
| `sys:provcatalog` | Memória: modelos do LLM | `memory providers catalog --refresh` | show "Provedores" | A lista viva do provedor do LLM: o mais novo de cada linha (o padrão acompanha) e os níveis de esforço de cada modelo. |
| `sys:wizmem` | Wizard da memória (terminal interativo) | `setup --only memoria` | external | Re-roda o passo Memória do setup: modo, provedores, chaves. Configuração é seção viva, não uma vez só. |
| `sys:memrebuild` | Memória: reconstruir tudo | `memory rebuild` | confirm | APAGA os dois bancos e reenvia tudo a partir do vault. Demora; o vault não é tocado. |
| `sys:backup` | Backup do vault | `backup` | door `backup · Drive` | Zip do vault para a pasta de backup configurada (escopo drive.file). Retenção de 8 cópias. |
| `sys:backupst` | Backup: ver últimos | `backup --status` | — | Mostra o último backup e o total na pasta do Drive. |
| `sys:nightly` | Rotina noturna agora | `nightly --skip-agent` | confirm | render, foco sync, memória, backup (se for o dia) e render final, sem o agente. |
| `sys:schedule` | Agendar o noturno | `schedule install --time 05:00` | confirm | Instala a entrada no crontab (05:00). |
| `sys:schedst` | Agendamento: ver | `schedule status` | — | Mostra a linha do crontab, se houver. |
| `sys:unsched` | Agendamento: remover | `schedule remove` | confirm | Remove a entrada do noturno do crontab. |
| `sys:ai-dump` | Processar a inbox (/dump) | ⚡ `/dump` | agent | Arquiva o que está em RAW/inbox/, extrai decisões, ações e fatos com proveniência e grava tudo pelo ./brain. |
| `sys:ai-update` | Atualizar tudo (/update) | ⚡ `/update` | agent | Puxa as fontes do watch.toml pelo MCP de leitura, grava os snapshots, processa a inbox e regenera as views. |
| `sys:ai-connect` | Puxar uma fonte (/connect) | ⚡ `/connect <key>` (source picker) | agent | Escolhe uma fonte, lê o estado atual pelo MCP (só leitura), grava o snapshot e processa a novidade. |
| `sys:ai-brief` | Brief do dia (/brief) | ⚡ `/brief` | agent | Hoje, ações atrasadas, próximos 3 dias e goal em foco. A narrativa vai para FRESH/notes/. |
| `sys:ai-week` | Cockpit da semana (/week) | ⚡ `/week` | agent | Lookahead de 14 dias, radar de goals, ações envelhecendo e foco sugerido. |
| `sys:ai-gmail` | Ler emails (/gmail) | ⚡ `/gmail [arg]` — arg "filtro ou janela", optional | agent | Puxa emails pelo MCP de leitura: snapshot na inbox, /dump e um digest do que é novo e do que cobra você. |
| `sys:ai-slack` | Ler Slack (/slack) | ⚡ `/slack <arg>` — arg "canal ou pessoa", **required** | agent | Puxa mensagens de um canal ou conversa pelo MCP de leitura e processa o que mudou. |
| `sys:ai-drive` | Ler doc do Drive (/drive) | ⚡ `/drive <arg>` — arg "termo ou id", **required** | agent | Docs vivos do Drive: busca um termo ou exporta um id, e processa como change digest. |
| `sys:ai-calendar` | Ler a agenda (/calendar) | ⚡ `/calendar [arg]` — arg "janela", optional | agent | Snapshot da agenda: combustível do planejador de foco. |
| `sys:ai-recap` | Recap de goal, projeto ou período (/recap) | ⚡ `/recap <arg>` — arg "alvo", **required** | agent | Documento datado e compartilhável com histórico e impacto de um goal, projeto ou período. |
| `sys:ai-upgrade` | Reconciliar o framework (/upgrade) | ⚡ `/upgrade` | agent | Atualiza o framework e devolve ao repo as melhorias locais. Use quando um git pull puro falhar por divergência. |
| `sys:ai-init` | Primeira entrevista (/init) | ⚡ `/init` | agent | Descobre quem é o dono, seus goals, projetos e pessoas, e monta PROFILE e PLANNING como proposta, com gate. |
| `sys:mcp` | Servidor MCP (somente leitura) | (not run) | info | Expõe o cérebro por stdio para outras IAs consultarem; nenhuma ferramenta escreve. Registre com: claude mcp add segundo-cerebro -- brain mcp |

Notes:

- `sys:mcp` only logs `$ brain mcp  (fica ouvindo em stdio; registre-o na outra IA: claude mcp add
  segundo-cerebro -- brain mcp)` (`app.py:1868-1870`).
- `sys:wizmem` logs `$ brain setup --only memoria  (terminal interativo)` and suspends the TUI
  (`app.py:1861-1866`; same in `config_keys.py:67-71`).
- `sys:schedule` hard-codes `05:00` and its text says "crontab"; the CLI help says *"agenda o noturno (launchd
  no macOS, crontab nos demais)"* (`cli.py:1714`). The TUI text is stale on macOS and the time is not
  editable here (see defect D-08).
- The agent ops `sys:ai-week … sys:ai-upgrade` carry a `do` list — the three bullets shown in the launch modal
  (`store.py:156-184`); the first five (`dump`, `update`, `connect`, `brief`, `init`) have their own flows
  with bullets built in `app.py:1937-1971`.
- With an unreadable ledger the tab still lists the ops, but no key except `q` is handled (`app.py:829`), so
  `validate` cannot actually be launched from there — the start-up message tells the owner to run
  `brain validate` in a terminal (`app.py:388`). See defect D-09.

### A.9 Agent launcher (⚡) and runner integration

#### A.9.1 Launch points

Every ⚡ key opens the same confirmation modal (`ask_agent`, `app.py:1881-1891`) with a title, a bullet list
"O agente vai:" and the prompt. Prompt = what would be typed in the agent chat.

| Where (key) | Modal title | Prompt | Bullets (verbatim) | ref |
|---|---|---|---|---|
| Resumo `i`, `sys:ai-init` | Primeira entrevista | `/init` | Pergunta quem você é, seus goals, projetos e pessoas · Monta PROFILE e PLANNING como proposta (diff) · Só grava a árvore depois do seu ok (gate) | `app.py:1937-1939` |
| Resumo `d`, `sys:ai-dump`, Saúde `f` (check `inbox`) | Processar a inbox | `/dump` | Arquiva N item(ns) de vault/RAW/inbox/ em RAW/<ano>/<mês>/ (mover, nunca editar) · Extrai decisões, ações e fatos com proveniência · Grava tudo pelo ./brain e regenera as views | `app.py:1941-1943` |
| Resumo `b`, `sys:ai-brief` | Brief do dia | `/brief` | Lê FRESH/home.md e todo.md · Escreve a narrativa em FRESH/notes/ no formato do painel (Markdown mínimo, ids soltos) | `app.py:1945-1946` |
| Resumo `c` (picker "Puxar qual fonte?"), Fontes `c`, `sys:ai-connect`, Saúde `f` (check `fonte <key>`) | Puxar a fonte <key> | `/connect <key>` | Lê a fonte pelo MCP, só leitura · Grava com brain snapshot (hash igual = silêncio) · Processa a novidade (/dump só nesse item) · *MCP_NOTE* | `app.py:1950-1952`, `:1973-1987` |
| Resumo `u`, Fontes `u`, `sys:ai-update` | Atualizar tudo (/update) | `/update` | Lê N fonte(s) do watch.toml pelo MCP de leitura: k1, k2… (first 5, then `e mais N`) · Grava cada leitura com brain snapshot (hash igual = silêncio) · Processa a inbox (/dump), roda o render e sincroniza a memória, se ligada · *MCP_NOTE* | `app.py:1959-1971` |
| `sys:ai-week/gmail/slack/drive/calendar/recap/upgrade` | op name | `<skill> [arg]` | the op's `do` list (A.8) | `app.py:1923-1935` |
| Outbox `S` (message `aprovada`) | Enviar MSG-#### pelo Slack | long prompt below | Confere que o texto bate com o hash aprovado · Envia pelo Slack MCP como você para <name> · Registra o permalink: brain outbox sent MSG-#### --link … | `app.py:2064-2070` |
| Publicar `p` (publication `aprovada`) | Publicar PUB-#### | long prompt below | Confere o hash do report · Posta em <destination> · Registra o link: brain publish done PUB-#### --link … | `app.py:2072-2077` |
| Oportunidades `O` | One-pager de OPP-#### | `/opportunity onepager OPP-####` | Confere os campos e as evidências (o que não consta, não consta) · Com a porta do Drive ligada: Resumo em tabelas (segue o Brain) + Detalhamento escrito pelo agente · Sem a porta: brain share opportunity OPP-#### (vault/reports/share/) · publicar é outro gate (/publish) | `portfolio_keys.py:206-212` |
| after creating an action with no due date | Sugerir prazo para TASK-#### | `/todo prazo TASK-####` | see A.6.3 item 2 | `app.py:1419-1427` |
| Perguntas `R`, the "Retomar o agente agora?" confirm, free reply `r` | (no modal: runs at once) | resume prompt, A.10.5 | — | `ask_keys.py:166-180` |

*MCP_NOTE* = `Precisa de permissão para as ferramentas MCP de leitura ([runner].allow ou [runner].command no
brain.toml)` (`app.py:1948`).

Verbatim long prompts (they are the contract with the agent for doors 2 and 3):

- Send (`app.py:2066-2068`): `Envie a mensagem MSG-####, que o dono já aprovou. Leia `./brain outbox show
  MSG-####` e envie EXATAMENTE esse texto pelo MCP do Slack, como o dono, para <to>. Depois registre com
  `./brain outbox sent MSG-#### --link <permalink>`. Se o texto divergir do aprovado ou o destinatário não
  estiver em [outbound].allow, pare e avise.`
- Publish (`app.py:2074-2076`): `Publique o pedido PUB-####, que o dono já aprovou: leia `./brain publish
  list`, publique o conteúdo de <report> em <destination> (Slack canvas ou Drive, conforme o destino) e
  registre com `./brain publish done PUB-#### --link <link>`. Se o arquivo mudou depois da aprovação, pare e
  avise.`

Guards before the modal:

- `/update` with no source in `watch.toml`: `Nenhuma fonte no config/watch.toml: o /update não teria o que
  puxar. Painel 1, aba Fontes, tecla n.`; with all sources disabled: `Todas as fontes do config/watch.toml
  estão desligadas (tecla x liga).` (`app.py:1960-1967`; test
  `tests/test_tui.py::test_update_without_sources_explains_instead_of_asking_the_agent`).
- Source picker with no known source: `Nenhuma fonte conhecida. Cadastre em Painel 1, aba Fontes, tecla n.`
  (`app.py:1974-1977`).
- Agent ops with an argument open the TUI-only form `agent.arg` first (label, placeholder and required flag
  come from the op) (`app.py:1933-1935`).

#### A.9.2 The launch modal (`AgentModal`, `modals.py:537-565`)

```
⚡ <title>
Isto roda o agente fora do TUI. O que ele escreve passa pelo ./brain.
$ <the full argv, shell-quoted; any argument ≥ 90 chars cut to 87 + "…">
O agente vai:
  • <bullet>
enter rodar · y copiar o prompt · esc cancelar
```

- No agent available (`argv is None`): the command line is replaced by `Nenhum agente headless encontrado
  ([runner] em config/brain.toml). Copie o prompt com y e cole no chat do agente.` and `enter` does nothing
  (`modals.py:551-553`, `:558-559`).
- `y` copies **the bare prompt** (without the owner prefix) to the clipboard and logs `prompt copiado: cole
  no chat do agente` (`app.py:1888-1890`).
- The argv is computed when the modal opens, not when `enter` is pressed (`app.py:1882-1883`): a
  `[tui].agent_allow` change made while the modal is open is not in that run.

#### A.9.3 Building the command (`bridge.py:128-189`, `runner.py:20-60`)

| Piece | Rule | ref |
|---|---|---|
| Run id | `run-YYYYMMDD-HHMMSS` (local clock, 1 s resolution) | `bridge.py:132-133` |
| Prompt sent | `O dono está presente (sessão do TUI) e pediu esta tarefa. ` + `Id desta rodada: <run>. Dúvida que precisa do dono vira pergunta: `./brain ask add "…" --run <run> --source …` (não deixe só no relatório). ` + the prompt | `bridge.py:128`, `:136-140` |
| `[runner].command` set | `shlex.split(command)` with `{prompt}` replaced in each part; no flags added; no resume | `bridge.py:169-170` |
| `[runner].agent` | `auto` tries `cursor, claude, codex, agy, gemini` and takes the first binary on `PATH`; `none` or nothing found → no agent | `bridge.py:149-162`; `runner.py:56` |
| Preset `claude` | `claude -p <prompt> [--model M] [--effort E] --output-format stream-json --verbose [--disallowedTools …] --permission-mode acceptEdits --allowedTools Read Grep Glob "Bash(./brain *)" "Bash(./brain)" <[runner].allow + oppdrive tools + [tui].agent_allow + extra>` | `bridge.py:143-146`, `:174-180`; `runner.py:24`, `:48-49`; tests `tests/test_tui.py::test_agent_argv_claude_gets_runner_allow_then_tui_extras`, `::test_agent_argv_claude_uses_tui_model_and_effort_before_allowed_tools` |
| Other presets | `cursor-agent -p --force --output-format text <prompt>` · `codex exec --full-auto <prompt>` · `agy -p <prompt> --dangerously-skip-permissions` · `gemini -p <prompt> --yolo` — **full-bypass flags, no tool allowlist, no stream-json, no resume** | `runner.py:47-53` |
| Env | `BRAIN_HOME=<instance>`, `BRAIN_AGENT=1`, `BRAIN_NIGHTLY` removed; cwd = instance root; stdin closed | `bridge.py:104-111`, `:251` |
| Timeout | `[runner].timeout_min` × 60 s (default 45 min); on expiry log `tempo esgotado (N min)`, rc 124, the process is killed | `bridge.py:245`, `:265-278`; `config.py:83` |
| Quit mid-run | the worker is cancelled and the agent process is killed (`finally`) | `bridge.py:272-278`; test `tests/test_review_tui.py::test_cancelled_run_kills_the_agent` |
| Spawn failure | `não consegui rodar <bin>: <error>`, rc 127 | `bridge.py:253-255` |

`BRAIN_AGENT=1` is what makes the ledger refuse owner-only acts from the agent's own `./brain` calls
(gates, `ask answer`, `update` apply; `gates.py:20-28`). It does **not** block `brain agent allow` — see
defect D-02.

#### A.9.4 During and after the run (`_agent`, `app.py:1893-1921`)

1. Lock taken; `busy = "agente…"`; log `⚡ <first line of the prompt, 100 chars>` (magenta).
2. `harvest.begin_agent_window(inst, "tui")` writes `harvest-guard.json` (0600) so the next render does not
   harvest the agent's edits as if they were the owner's; `end_agent_window` closes it in `finally`
   (`app.py:1900-1904`; `harvest.py:161-211`).
3. Output is streamed line by line into the log, indented two spaces, magenta. With stream-json
   (`StreamParser`, `bridge.py:205-238`): only `assistant` text blocks are shown (non-empty lines); the
   `result` event stores the final text and the list of `permission_denials`; `is_error` logs `erro do
   agente: <result or subtype>`; any line that is not JSON passes through as text (other agents). Line
   buffer limit 16 MiB (`bridge.py:252`).
4. Denials → one `ASK` per distinct denial (A.10.2).
5. `record_run` appends one line to `vault/logs/agent-runs.jsonl` (A.15).
6. `last_run = info` when the run had a session id (needed to resume).
7. Log `✓ agente terminou` or `✗ agente saiu com código <rc>`.
8. `brain render` (same warning rule as A.7 step 7), store reload.
9. `report_run` (A.10.7); a failed resume adds `o resume falhou (sessão expirada ou outro agente): as
   respostas ficam na fila, o próximo /update ou ⚡ as aplica (passo 0)`.
10. `finally`: busy cleared.

The TUI does not show a progress bar, token usage or cost, and cannot cancel a run except by quitting
(`q` twice).

### A.10 Agent questions (`ASK-####`) — answering, permissions, resuming (`ask_keys.py`)

#### A.10.1 Where questions come from and where they show

- The agent asks with `./brain ask add "…" [--option …] --context … --kind
  identidade|classificacao|permissao|confirmacao|outro --run <run> --source …`; the run prefix of every ⚡ prompt
  tells it to do so (`bridge.py:139-140`). The TUI itself writes `ASK`s only for permission denials (A.10.2).
- List: Execução › [4] Aprovar › Perguntas (A.3); badge = open questions; the Resumo scoreboard shows
  `N pergunta(s) ⚡`; the health check `perguntas` jumps there with `f` (A.5.3).
- States shown: `aberta` (violet `?`) → `respondida` (green `✓`, "Aguardando o agente") → `aplicada`; or
  `descartada` (`rows.py:673-696`).

#### A.10.2 Permission denials become questions (`after_run`, `ask_keys.py:198-217`)

After a ⚡ run that reported `permission_denials` (Claude stream-json only):

1. Denials are de-duplicated by `(tool_name, canonical JSON of tool_input)` (`ask_keys.py:219-227`).
2. For each, a rule is derived (`rule_for`, `ask_keys.py:24-38`):
   - `Bash`: first line of the command → shell words (heredoc markers `<<…` dropped; on unbalanced quotes a
     plain `split`) → `Bash(<w0>:*)`, or `Bash(<w0> <w1>:*)` when the first word starts with `./`
     (so `./brain add <<'JSON'…` → `Bash(./brain add:*)`); empty command → `Bash`.
   - any other tool → the tool name itself (`mcp__server__tool`, `Write`, `WebFetch`…).
3. `config.is_external_write(rule)` decides the kind of question (`config.py:226-254`: explicit list
   `mcp__slack__slack_send_message`, `mcp__slack__slack_send_message_draft`; any `mcp__…` whose tool name
   contains one of the 40 write verbs of `config.WRITE_VERBS` — send, post, create, update, delete, move, schedule, add, upload, share,
   edit, reply, forward, publish, write, approve, … ; and any MCP rule without a tool part or with `*`).

| Case | Question text (verbatim template) | Options | Context |
|---|---|---|---|
| external write | `O agente tentou usar <tool> (<detail>), que escreve no mundo exterior. Isso não é liberado por aqui: enviar, postar, criar ou mover passa pelas portas (/outbox, /publish, /focus), cada uma com o seu gate.` | `entendi` | `allow:<rule>`, `externo` |
| anything else | `O agente não pôde usar <tool>: <detail or rule>. Liberar sempre?` | `liberar sempre`, `não liberar` | `allow:<rule>` |

`<detail>` = first line of the Bash command, or the JSON of the tool input, cut to 140 chars
(`ask_keys.py:41-45`).

Command run for each (as the agent, on behalf of the bridge): `ask add <text> --kind permissao --run <run>
--prov observado --source logs/agent-runs.jsonl#<run> --by agent --context <ctx> --option …`; the log shows
only `$ brain ask add … …` (first three args) (`ask_keys.py:210-217`). Test:
`tests/test_tui.py::test_denied_permissions_become_questions_and_external_writes_are_never_freed`.

#### A.10.3 What "liberar sempre" may grant (`safe_rule`, `scope_for`, `ask_keys.py:48-63`, `:108-114`)

The rule is **re-derived from the question's context and re-checked at answer time** — the context is text
the agent can write, so it is not trusted:

- `config.check_allow_rule(rule)` must accept it (non-empty, single line, ≤ 300 chars; `Bash(...)` only with
  a literal prefix + `:*`; `mcp__server[__tool]`; or one of the plain tools `Read, Edit, Write, Glob, Grep,
  NotebookEdit, WebFetch, WebSearch, Task`, optionally with a parenthesised argument) (`config.py:257-276`).
  A bare `Bash` (denial with an empty command) is invalid, so nothing is granted for it.
- MCP rules are additionally refused when they name a whole server (`mcp__slack`), contain `*`, or are an
  external write.
- Context containing `externo` → nothing is granted even if the typed answer is "liberar sempre".
- Scope: `mcp__…` → `runner` (`[runner].allow`, valid for the nightly too); everything else → `tui`
  (`[tui].agent_allow`, ⚡ actions only).
- The option label shows the exact effect in yellow: `  → <rule> em [runner].allow|[tui].agent_allow`, or
  `  → nada: esta regra não é liberada por aqui` (`ask_keys.py:79-83`).

Tests: `tests/test_review_tui.py::test_safe_rule_refuses_external_wide_and_invalid`,
`::test_typed_allow_on_external_question_allows_nothing`,
`::test_resume_never_passes_external_write_to_allowed_tools`, `::test_rule_for_survives_multiline_quotes`.

#### A.10.4 Answering (`f_answer`, `ask_keys.py:68-125`)

- `a` on an `aberta` question.
- **With options** → `PickerModal` titled `<ASK-id> · <text>`, placeholder `escolha uma opção ou “outra
  resposta…”`, rows `1  <option>` … plus a last cyan row `outra resposta…` (shown when the filter is empty
  or contains "outra"). Picking an option answers at once; "outra resposta…" opens the free-text form.
- **Without options** → form `ask.answer` (field *resposta*, required, with the options as suggestions).
- Commands (`_answer_cmds`):

| Question | Answer | Batch |
|---|---|---|
| any kind except `permissao` | any text | `ask answer <id> "<text>" --by owner` |
| `permissao` | `liberar sempre` and a safe rule exists | `ask answer …` → `agent allow <rule> --scope tui\|runner` → `ask applied <id> --how "regra <rule> liberada em <scope>" --by system` |
| `permissao` | `entendi` | `ask answer …` → `ask applied <id> --how "o dono leu a explicação" --by system` |
| `permissao` | anything else (incl. `não liberar`, free text, or `liberar sempre` with no safe rule) | `ask answer …` → `ask applied <id> --how "nada foi liberado" --by system` |

- `d` → form `ask.drop` (*motivo*, required) → `ask drop <id> --reason "…" --by owner`.
- After an answer (`_after_answer`, `ask_keys.py:132-151`): the selection moves to the next open question;
  when it was the **last open question of that run** and the run is the one whose session the TUI still
  holds, a `ConfirmModal` **"Retomar o agente agora?"** lists `ASK-#### = <answer>` for the run and resumes
  on `enter`; `esc` logs `respostas na fila: o próximo /update ou ⚡ as aplica (passo 0)`. When the session is
  not available: `respostas na fila: o próximo /update ou ⚡ as aplica no passo 0 (a sessão do agente que
  perguntou não está mais aqui)`.

Tests: `tests/test_tui.py::test_answer_by_option_by_free_text_and_drop`,
`::test_answering_the_last_open_question_offers_to_resume_the_agent`.

#### A.10.5 Resuming the agent (`resume_now`, `ask_keys.py:156-180`; `bridge.resume_argv`, `bridge.py:183-189`)

- Only the `claude` preset resumes: `claude -p <prompt> --resume <session_id> <same flags and allowlist>`;
  a custom `[runner].command` or any other preset returns no argv → `este agente não retoma sessão: as
  respostas ficam na fila (passo 0 do próximo /update ou ⚡)`.
- The session id lives **only in memory** (`last_run`), for the **last** run that had one; closing the TUI or
  running another ⚡ action loses the ability to resume the earlier one (`app.py:239`, `:1908-1909`).
- Prompt: `O dono respondeu: ASK-0001 = <a>; ASK-0002 = <b>. <free text> Aplique (passo 0) e continue de onde
  parou.` (`ask_keys.py:170-172`), with the standard owner/run prefix and a **new** run id; the log row
  records `resumed_from = <previous run id>`.
- `R` (Perguntas): resumes with **all** questions in state `respondida`, of any run
  (`resume_with_answers`, `ask_keys.py:156-164`). Messages: `nenhuma resposta aguardando o agente (responda
  uma pergunta primeiro)`; `sem sessão do agente para retomar: as respostas ficam na fila e o próximo
  /update ou ⚡ as aplica (passo 0)`.
- No confirmation modal on resume (the argv is not shown first).
- Fallback is always the **reserve queue**: step 0 of the next `/dump` or `/update` reads
  `brain ask list --answered` and applies each (`AGENTS.md`, section "Perguntas do agente").

Tests: `tests/test_tui.py::test_resume_argv_keeps_flags_and_adds_the_new_allow`,
`::test_resume_without_session_leaves_answers_in_the_queue`.

#### A.10.6 Free reply (`free_reply`, `ask_keys.py:182-195`)

- Key `r` **only while `pending_reply` is set** (the last run left open questions and had a session), or
  the palette entry "Resposta livre ao agente" at any time.
- Form `ask.free` (TUI-only): one multi-line field *resposta*; subtitle `Continua a conversa do agente na
  mesma sessão.` or `Não há sessão do agente para retomar: o texto vira uma nota na inbox (o próximo /update
  lê).`
- With a session → resume with the text (plus any `respondida` answers). Without → `note add --text "<text>"`
  and log `sem sessão do agente para retomar: gravei como nota para o próximo /update ler`.
- `pending_reply` is cleared only when a resume starts (`ask_keys.py:179`) — see defect D-06.

Test: `tests/test_tui.py::test_free_reply_resumes_the_session_or_saves_a_note`.

#### A.10.7 After-run report (`report_run`, `ask_keys.py:229-243`)

One actionable log line when the run left open questions: `⚠ o agente deixou N pergunta(s) e M permissão(ões)
negada(s) · K para responder (painel 4 › Perguntas) · r resposta livre` (the last part only with a session).
Test: `tests/test_tui.py::test_agent_round_with_stream_json_reports_questions_and_denials`. The plural of
"permissão" is built wrong (defect D-05).

### A.11 Finding things: palette, search, filters, views

#### A.11.1 Command palette (`:` or `ctrl+p`; `palette` / `run_catalog`, `app.py:2080-2122`; `CMD_CATALOG`, `app.py:55-162`)

- `PickerModal` titled `Comandos`, placeholder `digite para buscar: fechar, foco, backup…`. 105 entries:
  name (30 cols, bold) + the CLI line (cyan) + the key (yellow).
- Match: every typed term must be a substring of `name + " " + cli line`, accent- and case-insensitive
  (`util.fold`).
- Choosing an entry **navigates** to `(face, panel, tab)`, clears the filter of that face and then *presses
  the entry's key* — so the action applies to whatever item is selected there, and silently does nothing when
  the key is not valid for that item (`app.py:2110-2122`).
- Entries with a `sys:` id select that op in the Sistema list and run it directly (confirmations still
  apply) (`app.py:2112-2119`; test
  `tests/test_tui_fixes_2.py::test_palette_saude_online_and_wizmem_run_sys_directly`).
- Four entries have no place: `Buscar no ledger` (search), `Nova nota`, `Resposta livre ao agente`,
  `Metodologia ICE` (opens the rubric as a text modal: `brain opportunity rubric` equivalent;
  `rows.ice_methodology`, `rows.py:1147-1175`).
- The catalogue is hand-maintained and has drifted: see defect D-03 (entries for Fontes point to the Sistema
  tab; seven agent entries point to a tab index that no longer exists).
- Help (`?`) knows the face and lists the context keys (A.5.1); test
  `tests/test_tui.py::test_help_and_palette_know_the_face`.

#### A.11.2 Global search (`g`; `search`, `app.py:2124-2134`)

- `PickerModal` titled `Buscar no ledger e nos artefatos`, placeholder `brain search …`, empty text `Nada
  encontrado. “Não consta” também é resposta.`
- Runs `search.search(brain, q, limit=14)` in a thread for queries of ≥ 2 chars, cancelling the previous
  search while typing (`modals.py:473-491`; test
  `tests/test_eng_tui_app.py::test_closing_picker_mid_search_does_not_crash_app`). The search uses the
  SQLite FTS index when present plus note hits, else the view model (`search.py:37-67`).
- Row: kind (9 cols) · last path segment of the id (16 chars) · title. `enter` → `jump(id)`.
- `jump` (`app.py:985-1011`; `Store.locate`, `store.py:749-775`): maps an id to `(face, panel, tab)` —
  OPP → Portfólio › Oportunidades (tab by status), PROC → Processos › Todos, person → Portfólio › Registro ›
  Pessoas, TASK → Ações (tab by list), GOAL/PROJ → Plano › Todos (expanding the collapsed ancestors), ASK /
  PROP / MSG / `d:<day>` / PUB → Aprovar tabs, DEC / WIN / artifact → Registro tabs. It clears zoom and filter,
  and when the item is hidden by the "only open" default it turns on *todas* (and resets the action view).
  Unknown id: `<id>: não encontrei onde mostrar`. Not locatable: `FB-####`, areas, sources, documents.
  Tests: `tests/test_tui.py` class `StoreLocateTest`.

#### A.11.3 Cascaded list filter (`/`; `open_filter`, `app.py:2136-2145`; `Store.items`/`refine`, `store.py:515-533`)

- Applies to **one list** (panel + tab) of the current face; the state is `(panel, tab, f1, f2, …)`.
  Not available in the log or in Resumo.
- `FilterModal`: title `Filtrar lista` (or `Filtrar lista — filtro N` with `sobre: f1 › f2` above), placeholder
  `texto, id ou projeto` (first level) / `refinar o que sobrou…`; **live** while typing; `enter mantém · esc
  desfaz só este filtro`.
- Pressing `/` again does not reopen the last filter: it adds a new level over what is left. `esc` on the
  main screen removes the last level, one at a time — but only when the focused list is the filtered one
  (`app.py:882-884`; test `tests/test_tui_fixes_2.py::test_escape_does_not_clear_filter_of_another_tab`).
- Where it shows: panel title `· ⌕ filtro: a › b`; subtitle `3 de 12 · filtrado de 80`; detail subtitle
  `filtro: a › b`; key bar `esc tira filtro (n)` and `/ refinar filtro`; empty list `nada para "a › b"  ·  esc
  tira o último filtro`.
- While filtering: trees open (collapsed nodes are ignored) and group headers disappear
  (`store.py:548`, `:635`, `:660`, `:692`).
- Matching, per level:
  - **Text**: accent/case-insensitive substring of the row's search text `q` (A.2: id, title, plus a few
    fields per kind — e.g. action: project + owner name; ASK: kind, text, answer, context; opportunity:
    status, area, problem; process: area, owner, pains; source: kind, channel, problem reason).
  - **An exact id, on the Execução face only** (`node_for`, `store.py:367-373`; legacy ids accepted and
    normalised): the level becomes a **relation filter** — it keeps the rows associated with that id.
- Tests: `tests/test_tui.py::test_cascading_filters_refine_and_esc_removes_one_at_a_time`,
  `::test_cascading_filter_empty_state_names_the_whole_chain`,
  `::test_cascading_filter_is_per_list_and_store_accepts_a_stack`,
  `::test_filter_by_id_shows_everything_associated`.

**The relation graph** (`_build_graph`, `store.py:315-347`; `related`, `store.py:375-393`). Undirected edges:

| From | To |
|---|---|
| action | its project, its deliverable, every blocker (open or not), everything it unblocks, its people, its owner |
| decision | its project, who decided, the decision it supersedes, the one that superseded it |
| delivery (WIN) | its `ref`, its project |
| artifact | its projects, its people |
| proposal | its target |
| message | its `ref`, its recipient |

`related(node)`:

- **Plan node** (goal / project / deliverable): the node + its ancestors + everything below it + the direct
  neighbours of the node and of everything below; for a deliverable, also the decisions of its project.
- **Any other id**: the node + its direct neighbours + the plan ancestors of each of them.
- Then, in both cases, every **person** adjacent to anything already in the set.

Which rows a relation filter keeps (`_shown`, `store.py:742-747`): rows of kind action, goal, project,
deliverable, proposal, ASK, message, decision, delivery, person, artifact → kept when their id is in the
set; focus day → kept when any of its blocks is for an action in the set; other kinds fall back to the text
rule. Not in the graph (so never matched by relation): ASK context ids, publications, opportunities,
processes, feedback, focus plan id (smell S-04).

#### A.11.4 Action views and sorting (`action_view`, `store.py:42-53`; `store.py:557-575`)

- `v` cycles the view; the rule for an **open** action: `Depois` when `parked`; with a due date → `Esta
  semana` when due ≤ the coming Sunday (so everything overdue is included), else `Mais adiante`; without a
  due date → `Esta semana` only when status is `fazendo`, else `Mais adiante`. Closed actions appear only in
  `Todas`. Tests: `tests/test_tui.py` class `ActionViewTest`.
- `O` cycles the sort: `Prazo` (open first; no-due last; due ascending; id) or `ID` (open first; id).
- `T` toggles show-all (per face, shared by every list of that face).
- The active view and sort are shown in the panel title (`· vista Esta semana`, `· ordem id`).
- Fontes `o` toggles newest/oldest last pull (A.3).

### A.12 Files, the Configurações face, feedback, portfolio

#### A.12.1 Opening files

| Action | Behaviour | ref |
|---|---|---|
| Click a linked file name | `opener.prefer_reader(cfg)` → built-in reader when `[open].mode = "brain"`, or `auto` with no `[open].ide` and none of `cursor`, `code`, `zed` on `PATH`; `mode = "ide"` → application. In reader mode a file that is "não é texto" or "grande demais" (> 200,000 bytes) falls through to the application | `app.py:773-790`; `opener.py:46-70` |
| Application used | per-extension mapping in `[open]` (legacy `[tui.open]` still read) → else `[open].ide` → else the system default; log `abrindo <name> → <app or 'padrão do sistema'>` | `opener.py:17-31`, `:116-127` |
| `ver` link | always the read-only reader (`TextModal` titled with the file name) | `app.py:792-825` |
| Path safety | every open goes through `opener.resolve` (vault-relative; refuses paths leaving the vault) | `opener.py:62-64`, `:73` |
| Artefatos `o` | RAW file in `$PAGER` (default `less`) with the terminal handed over; refused when not found or outside the vault: `RAW não encontrado para este artefato (ou fora do vault)` | `app.py:1781-1789` |
| Linked document (`enter` in Portfólio › Registro › Documentos, `o` on a process, click in a detail) | `http(s)` ref → browser; a bare Drive id → `https://drive.google.com/file/d/<id>/view`; a vault path (`RAW/…` resolved by `rawsort.resolve`) → the file-open rule above; missing → `<ref>: arquivo não encontrado no vault`; browser failure → `não consegui abrir o navegador: <e>` | `portfolio_keys.py:242-264` |
| Playbook `o` | `PROC-#### não tem playbook ligado (tecla L, tipo playbook).` when none; drift guard when the playbook ref left the doc list | `portfolio_keys.py:108-118` |
| `ctrl+o` in a multi-line form field | opens the text in `$VISUAL`/`$EDITOR` on a temp `brain-nota-*.md` and reads it back; failure: `não consegui abrir o editor: <e>` | `app.py:1596-1609` |
| `open.set` form (Saúde `a`) | `files set --mode auto\|ide\|brain [--ide …]`, output in a modal titled "Saúde" | `config_keys.py:61-65` |

Tests: `tests/test_issue175_open.py`, `tests/test_opener_windows.py`.

#### A.12.2 The Configurações face (`config_keys.py`; lists in A.3, detail in A.4, keys in A.5.3)

- **Memória › Provedores** — four rows (llm · embeddings · reranker · decision) from `providers.stack`.
  - `m` → form `memory.mode`, pre-filled with the current mode (`none`/`embed`/`full`; anything else shows as
    `embed`) and the current provider of llm / embeddings / reranker; runs `memory setup --mode …` and shows
    the output in a modal "Provedores". The full mode keeps a **typed** consent (the only gate form whose
    approval field is visible; `forms.py:565-566`; test
    `tests/test_issue21_implicit_approval.py::test_memory_mode_full_retains_quote_input_in_tui`).
  - `s` → form `memory.provider` (one slot; every option `memory providers set` accepts: provider, model,
    base URL, key, per-operation models, effort, per-operation efforts, decision-in-recall, candidate cap).
    Pre-fill: provider = the current **embeddings** provider, whatever row is selected (smell S-06).
    Since 2.59.0 the web panel's bridge no longer accepts this command line: the form lives only in the TUI
    and the terminal (CHANGELOG 2.59.0).
  - `w` → suspends the TUI and runs the interactive wizard `brain setup --only memoria`.
  - Sistema ops for memory (A.8): sync, status, create banks, providers show, model catalogue refresh,
    rebuild (confirm), ask (recall/reflect).
- **Instância › Saúde** — `doctor.checks` (offline). `f` fixes (A.5.3 table), `o` runs `doctor --online` into a
  modal, `a` opens `open.set`.
- **Harnesses** — there is **no harness UI in the TUI**. The tab existed and was removed in 2.25.0 (CHANGELOG
  2.25.0: connection became CLI-only `brain harness connect|disconnect|status`); `tests/test_tui.py`
  `CoverageTest.NOT_IN_TUI` lists the three commands. `AGENTS.md:372-374` and a comment in `CoverageTest`
  still mention it (doc drift). In the panel this is *Configurações › Agentes/Harness* (CHANGELOG 2.58.0).
- Nothing else of `brain.toml` is editable here: `[runner]`, `[tui]` (model, effort, agent_allow),
  `[outbound].allow`, `[publish].destinations`, `[focus]`, `[oppdrive]`, `[feedback]` have no TUI form
  (the allowlist grows only through "liberar sempre").

#### A.12.3 Feedback keys (`feedback_keys.py`; panel 6 › Feedback, all faces)

| Key | Behaviour | ref |
|---|---|---|
| `n` | form `feedback.new` (tipo `💡 sugestão` / `🐞 bug`; título with a duplicate-title check `fb_dup` that reveals a *criar mesmo assim* field; descrição; publicar `agora` / `depois (--no-push)`). Gate form: confirming is the approval. There is deliberately **no context field** — vault ids must not reach a public issue | `feedback_keys.py:1-18`; `forms.py:444-451` |
| `p` | `feedback push <id> --approval tui` for `pendente`/`falhou`, **no confirmation** | `feedback_keys.py:20-22` |
| `d` | form `feedback.withdraw` (reason); guard toast `<id> está <status> — retirar vale para rascunho pendente ou falhou` | `feedback_keys.py:24-29` |
| `r` | form `feedback.retract` (`--withdraw` / `--correct`, reason, new body); guard toast `<id> está <status> — retratar vale para issue já criada` | `feedback_keys.py:31-36` |
| `s` | `feedback sync` | `feedback_keys.py:38-39` |
| `T` | pending only ↔ all | `app.py:1153` |

The two guard messages use Textual's `notify` toast — the only place in the TUI that does not use the log
(smell S-07). Not in the TUI: `feedback approve` (hash-bound approval, chat/CLI), `feedback revise`,
`feedback pushed|failed` (`tests/test_tui.py` `CoverageTest`).

#### A.12.4 Portfolio keys (`portfolio_keys.py`)

Keys are tabulated in A.5.3, forms in A.6.2, TUI-side rules in A.6.3 (items 6–10 and 13). What remains:

- `ctx_keys_face` is a mixin chain: `ConfigKeys` handles face 2 and delegates to `PortfolioKeys` for face 1
  (`config_keys.py:16-19`; MRO in `app.py:222`).
- ICE (`i`): form `opportunity.score` with the agent's reason in the subtitle (` Sugestão do agente: …`), `?`
  opens **Metodologia · ICE** (three rubric tables — per axis: Nota, Critério, an anchor column, a links
  column — plus rules; header `Score = impacto × confiança × facilidade · 1–5 por eixo · o CLI calcula
  (1–125).`), output modal titled "ICE gravado" (`portfolio_keys.py:191-195`; `rows.py:1147-1175`; test
  `tests/test_tui.py::test_ice_form_dropdowns_methodology_and_palette`).
- `c` confirms the suggested ICE without a form (A.7).
- `d` on an opportunity = status `descartada`, which is a lateral status, so the reason form opens
  (`portfolio_keys.py:188-189`, `:183-185`).
- Promote (`p`) is the structural gate from the portfolio side; after it the TUI jumps back to the
  opportunity (`portfolio_keys.py:214-216`; test
  `tests/test_tui.py::test_promote_is_a_gate_and_really_creates_the_project`).
- Not in the TUI: every `oppdrive` command (agent-only), `person merge` (agent-only), `review list|accept`,
  `seed folder`, `query …`, `index …`, `route`, `memory dossier|eval|supersede|cost|auth|models …`
  (`tests/test_tui.py` `CoverageTest.AGENT_ONLY` / `NOT_IN_TUI`).

<!-- CONTINUE -->
