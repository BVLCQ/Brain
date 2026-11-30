> **Status: partial — sections 1, 2.1 (render pipeline) and 2.2 (view model) are written; the rest is missing.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# 02 — Views and derived data (Brain v2 → v3 inventory)

Source: clean clone at commit `0399292`, Brain `2.63.4`. All paths are relative to the clone root; line numbers are those of
that commit. Method: every file in §1 was read in full; the view-model payload was dumped from a fictional demo instance
(`brain demo --dir <scratch>/demo`, then `render.view_model()` introspected with Python 3.12); defects marked
**[confirmed]** were reproduced in scratch copies of that demo or with in-memory probes; defects marked **[reasoning]** come
from reading the code only. Anything not verified is marked **unverified**.

Vocabulary (from `AGENTS.md`): *ledger* = `vault/PROCESSED/_ledger/events.jsonl`; *FRESH* = the 100 %-derived zone
`vault/FRESH/`; *colheita / harvest* = turning owner edits of derived Markdown back into ledger events; *dono* = owner;
*noturno* = nightly headless run (`BRAIN_NIGHTLY=1`); *gate* = explicit owner approval; *ficha* = one-record Markdown file under
`FRESH/records/`; *retrato* = the static `file://` panel.

Companion slices: the fold (`state.py`), event schema and `Brain.record` are specified in `01-ledger-core.md`; this file only
restates what the views depend on.

---

## 1. Scope read

| File | Lines | Read in full | Role |
|---|---:|---|---|
| `AGENTS.md` | 487 | yes | constitution: zones, FRESH rules, portfolio rules, PLANNING grammar |
| `brainlib/model.py` | 629 | yes | `ModelBuilder.build` — the view model every surface consumes |
| `brainlib/render.py` | 267 | yes | `view_model` (model + health + notes + forms…), `render_all`, cleanup, open panel/bridge |
| `brainlib/render_md.py` | 744 | yes | `Pages`: every FRESH Markdown view except portfolio |
| `brainlib/render_portfolio.py` | 256 | yes | `processes.md`, `opportunities.md`, PROC/OPP fichas, `portfolio.html` payload |
| `brainlib/harvest.py` | 546 | yes | two-way Markdown: owner edits → events; agent-window guard |
| `brainlib/index.py` | 587 | yes | SQLite projection `FRESH/_index/brain.sqlite`, FTS5, `brain query` back end |
| `brainlib/planning.py` | 626 | yes | `goals.md` parser/writer, progress math, node add/edit |
| `brainlib/portfolio.py` | 186 | yes | portfolio aggregates: gaps, matrix, funnel, ranking, duplicates |
| `brainlib/ice_rubric.py` | 267 | yes | ICE rubric text (single source for CLI, TUI, panel, guide) |
| `brainlib/cli_portfolio.py` | 533 | yes | `brain area|process|opportunity|doc` commands, promote gate |
| `brainlib/linked.py` | 87 | yes | linked-files collection for every ficha |
| `template/FRESH/.keep.md` | 4 | yes | folder anchor |
| `template/PLANNING/goals.md` | 11 | yes | empty tree seed (syntax explained inside an HTML comment-safe preamble) |
| `template/PLANNING/log.md` | 5 | yes | append-only plan log seed |
| `template/PROFILE/profile.md` | 16 | yes | curated profile seed |
| `template/PROCESSED/_ledger/.keep.md` | 4 | yes | folder anchor |
| `template/RAW/inbox/.keep.md` | 4 | yes | folder anchor (ignored by `/dump`) |
| `template/reports/.keep.md` | 4 | yes | folder anchor |
| `template/eval/memory-gold.example.jsonl` | 16 | yes | example gold set for the memory eval (slice of another inventory) |
| `guides/user-guide.md` | 1081 | yes | what the owner is told (§2.4, §8, §9, §13 are the views/harvest/portfolio contract) |

Read in part, only to resolve what the files above call: `brainlib/state.py` (Process/Opportunity/DocLink dataclasses,
`_apply_portfolio`, `blocked`, `effective_status`), `brainlib/schema.py` (`_validate_portfolio`, enums), `brainlib/core.py`
(`record`, `sweep_proposals`, `_index_update`), `brainlib/cli.py` (`cmd_plan`, `_create_goal/_create_project`, `cmd_query`,
`cmd_index`, `cmd_render`, `cmd_open`, `cmd_sync`, `cmd_status`), `brainlib/util.py`, `brainlib/ids.py`, `brainlib/notes.py`,
`brainlib/opener.py`, `brainlib/search.py`, and the callers of the harvest guard (`runner.py`, `serve.py`, `tui/`).

---

## 2. Feature inventory

### 2.1 The render pipeline (`brain render`, `brain open`, `brain sync`)

`render.render_all(brain, do_harvest=True, window=_UNSET)` — `brainlib/render.py:133-172` — is the only writer of FRESH. Order:

| # | Step | Where |
|---|---|---|
| 1 | Resolve the agent window: read **and delete** `vault/logs/harvest-guard.json` (`consume_agent_window`); an explicit `window=` (nightly final render) just deletes the file | `render.py:134-137`, `harvest.py:214-221` |
| 2 | `brain.sweep_proposals()` — closes proposals the owner already resolved elsewhere (`proposal.superseded`, by `system`) | `render.py:139`, `core.py:231-246` |
| 3 | **Harvest** owner edits → ledger events (skipped with `--no-harvest`) | `render.py:140`, §2.4 |
| 4 | Build the view model `view_model(brain)` | `render.py:141`, §2.2 |
| 5 | Build every Markdown page in memory (`Pages.files: {Path: text}`), then the two HTML panels (`dashboard/index.html`, `dashboard/portfolio.html`) | `render.py:142-160` |
| 6 | `util.atomic_write` each file — **writes only when the text changed** (mtime of an unchanged file is preserved) | `render.py:161`, `util.py:112-127` |
| 7 | `_cleanup`: delete `*.md` in the managed dirs (`projects`, `people`, `records/actions`, `records/decisions`, `records/processes`, `records/opportunities`) that were not produced this run; `FRESH/notes/` is never touched | `render.py:17-18,49-62` |
| 8 | `harvest.save_state` → `FRESH/.render-state.json` (what was rendered, the baseline of the next harvest) | `render.py:163`, `harvest.py:545-546` |
| 9 | `index.update(brain)` best-effort (any exception swallowed) | `render.py:164-168` |

Return value / CLI output (`render.summary`, `render.py:175-184`), exact strings:

```
✓ views regeneradas: 48 arquivos (33 mudaram) · 2 obsoletos removidos
  colhido das suas edições: action.closed TASK-0004, deliverable.updated PROJ-1.3
  painel: <vault>/FRESH/dashboard/index.html
  mapa de oportunidades: <vault>/FRESH/dashboard/portfolio.html
  ⚠ <title>: <detail>        (first 6 of: harvest notices + doctor checks whose level != "ok"; ✗ for level "error")
```

`--json` prints the report dict `{harvested: ["<type> <id>"], written, total, removed: [rel], dashboard, portfolio, warnings: [{level,title,detail,…}]}`.

| Command | Flags | Behaviour | file:line |
|---|---|---|---|
| `brain render` | `--no-harvest`, `--open [execucao\|portfolio]` (const `execucao`), `--json` | pipeline above; `--open` then `open_dashboard` | `cli.py:805-810,1381-1386` |
| `brain open [execucao\|portfolio]` | `--setup` | onboarding wizard if `onboard.needed` or `--setup` (needs the bridge; else `BrainError` code 5: `a ponte local não subiu, então a configuração guiada não abriu — detalhe em vault/logs/serve.log (ou rode \`./brain serve\` e tente de novo)`); otherwise render + open panel | `cli.py:813-824` |
| `brain sync` | `--json` | harvest only (`harvest.run(b)`, **no window, guard file not consumed**, no re-render) | `cli.py:833-835`, `cli.py:1395-1397` |
| `brain status` | `--json` | `model.build` counts + `inbox` + `events`; text `minhas abertas N (atrasadas N, 7d N) · aguardando outros N · conquistas 30d N · propostas N · rascunhos N · inbox N` | `cli.py:734-743` |

`open_dashboard` (`render.py:240-267`): kicks services, replaces a stale bridge (`↻ a ponte do painel era de uma versão anterior — reiniciando`), reuses or spawns `brain serve --port 8787` detached (log `vault/logs/serve.log`, waits ≤3 s; ≤15 s for onboarding), prints `✓ ponte CLI no ar — abrindo o painel vivo (<url>)`; on macOS tries to focus an already-open tab (`util.focus_open_tab`), else `util.open_url`. Fallback is the `file://` portrait: `retrato file:// — ./brain serve liga os comandos (e o --open passa a abrir o vivo)` or `abra no navegador: file://<path>\n(retrato — ./brain serve liga os comandos)`. Bridge failures print `⚠ não consegui subir a ponte (<e>) — abrindo o retrato` / `⚠ a ponte não respondeu a tempo — abrindo o retrato (log: logs/serve.log)`.

HTML injection (`render_html`, `render.py:35-41`): the model is `json.dumps(ensure_ascii=False, default=str)`, then `<`→`\u003c`, `>`→`\u003e`, `&`→`\u0026`, U+2028/2029 escaped, and substituted **once** for the literal `__DATA__` inside `<script id="data" type="application/json">` of `brainlib/assets/dashboard.html` (or `portfolio.html`). The bridge serves the same asset with `{}` (`render_shell_html`, `render.py:44-46`) and the client hydrates from `/api/data` / `/api/portfolio` (`serve.py:701,708`).

### 2.2 The VIEW MODEL — `render.view_model(brain)` = `model.build(brain)` + panel extras

One dict, rebuilt from scratch on every call (no caching, no incremental update). Demo size: 116 KB of JSON for 66 events. `model.build` is also called directly (without the extras) by `brain plan show`, `brain status`, the MCP server (`mcp_server.py:208`), `search.py:67` (refold fallback), `share.py:260`, `onepager.py:134`, `memory.py:419` (Hindsight entity documents) and the TUI store (`tui/store.py:219`).

Consumers legend: **P** = panel JS (`assets/src/core.js|extra.js`), **T** = TUI, **MD** = FRESH Markdown, **MCP** = read-only MCP tools, **S** = share/one-pager exports, **Mem** = memory sync.

#### 2.2.1 Top-level keys (dumped from the demo; `M` = `model.build`, `V` = added by `view_model`)

| Key | Src | Type | How computed | Consumers | file:line |
|---|---|---|---|---|---|
| `generated_at` | M | ISO datetime str | `util.iso_now()` at build | MD headers, P | `model.py:360` |
| `today` | M | `YYYY-MM-DD` | `util.today()` (instance time zone) | all | `model.py:360` |
| `owner` | M | `{id, name}` | `brain.owner`, `cfg["owner"]["name"]` | P, T, MD | `model.py:361` |
| `goals` | M | list | §2.2.3 | P, T, MD, MCP, S | `model.py:333-350` |
| `projects` | M | list | §2.2.4 | P, T, MD, MCP, S | `model.py:271-331` |
| `actions` | M | list (ALL actions, open and closed, ledger order) | §2.2.2 | P, T, MD, MCP, S | `model.py:260` |
| `decisions` | M | list, sorted `(date, id)` desc | §2.2.5 | P, T, MD, MCP, S, Mem | `model.py:262-263` |
| `deliveries` | M | list (`WIN-`), sorted `(date, id)` desc | §2.2.5 | P, T, MD, MCP, S, Mem | `model.py:264-265` |
| `deliverables_done` | M | list, sorted by date desc | one row per `deliverable.updated` event with `status == "feito"` whose id still exists in the plan, plus plan deliverables that are `feito` **with** a `feito:` date and no event (`by: "owner"`, `evidence: "PLANNING/goals.md"`, `prov: "declarado"`) | P, MD (wins, home), S | `model.py:186-200` |
| `artifacts` | M | list, sorted by date desc | §2.2.5 | P, T | `model.py:266-267` |
| `people` | M | list, sorted `(last_interaction.date, mentions)` desc | §2.2.6 | P, T, MD, MCP | `model.py:441-484` |
| `wins` | M | `{weeks, last_30d, closed_30d}` | §2.2.7 | P, MD, MCP | `model.py:486-522` |
| `agenda` | M | list | §2.2.7 | P, T, MD, MCP | `model.py:524-547` |
| `timeline` | M | `{past, future, back, ahead}` | §2.2.7 | P, MD, MCP | `model.py:563-600` |
| `focus` | M | dict or `null` | newest non-`substituido` focus plan (max id), merged with its `focus.planned` event data | P, T, MD, MCP | `model.py:549-561` |
| `proposals` | M | list `{id, kind, summary, target, into, evidence, date}` | only `status == "aberta"` | P, T, MD | `model.py:368-370` |
| `outbox` | M | list `{id, to, to_name, text, status, ref, why, drafted, sent, link, files}` | all messages, id desc; `to_name` = person name unless `to` starts with `#` | P, T, MD | `model.py:371-374` |
| `shares` | M | list `{id, report, destination, status, link, date, files}` | all `PUB-` | P, T | `model.py:375-376` |
| `plan_changes` | M | list `{…c, date}` | `st.plan_changes` | **nobody** (only used inside `_timeline`) | `model.py:377` |
| `plan_warnings` | M | list[str] | `plan.warnings` (parser) | MD `goals.md` only | `model.py:378` |
| `feedback` | M | list of 19 keys: `id, kind, title, body, issue_title, issue_body, text_sha, status, reason, comment_url, retract_mode, added_by, number, url, issue_state, issue_reason, issue_diverged, error, added, pushed, synced` | all `FB-`, id desc | P | `model.py:379-387` |
| `portfolio` | M | dict | §2.2.8 (`portfolio.build`) | P, T, MD, MCP, S | `model.py:388` |
| `providers` | M | `{llm, embeddings, reranker, decision}` | `providers.stack(brain)`; `{}` on any exception | P (Configurações › Memória) | `model.py:389,607-613` |
| `memory_mode` | M | `"none"\|"embed"\|"full"\|""` | `memory.mode(cfg["memory"])` | P | `model.py:390,616-622` |
| `questions` | M | list `{id, text, kind, status, options, context, run, answer, asked, source, files}` | `ASK-` with status `aberta` or `respondida`, id asc | P, MD (home) | `model.py:391-394` |
| `counts` | M | dict of 14 ints | §2.2.9 | P (badges), T, MCP, `brain status` | `model.py:395-411` |
| `by_id` | M | `{actions: [ids]}` | list of action ids | **nobody** (dead) | `model.py:412` |
| `agent_ok` | M | bool | `shutil.which` of the configured runner's argv[0] — no process spawned | P (⚡ buttons) | `model.py:413,625-629` |
| `open` | M | `{mode, ide, reader}` | `[open]` config: `mode` default `"auto"`, `ide` default `""`, `reader = opener.prefer_reader(cfg)` | P, T | `model.py:27-33,414` |
| `onboarding` | V | `{needed: bool}` | `onboard.needed(brain)` | P | `render.py:96` |
| `health` | V | list `{level: ok\|warn\|error, title, detail, fix}` | `doctor.checks(brain)` + `doctor.fix_for(c)` | P, MD `health.md`, render warnings | `render.py:97` |
| `services` | V | `{state, label, deps, reason}` | `services.read_status(inst)` | P | `render.py:99` |
| `freshness` | V | `{last_dump_at, last_dump_age_h, dump_reason, last_render_at, last_render_age_h, last_memory_sync_at, last_memory_sync_age_h, inbox_backlog, inbox_oldest_age_h, stale{dump,render,memory_sync,inbox}, thresholds{dump_warn_h:48, render_warn_h:26, memory_sync_warn_h:26, inbox_warn_count:1, inbox_oldest_warn_h:48}}` | `doctor.freshness(brain)` | P | `render.py:100` |
| `sources` | V | list | `watch.toml` sources merged with ledger connector telemetry: each `{…source, in_watch, last_ok, last_error, failures, pulls, last_changed, last_snapshot, enabled, problem, problem_reason, files}`; connectors not in the watch file are appended with `in_watch: false, kind: ""` | P (Fontes) | `render.py:65-88,101` |
| `source_kinds` | V | list of `[kind, label]` | `watch.KINDS` | P forms | `render.py:102` |
| `doc_kinds` | V | sorted list | `schema.DOC_KINDS` | P forms | `render.py:103` |
| `forms` | V | dict of 58 form specs | `forms.export()` | P | `render.py:104` |
| `form_static` | V | `{recurrence, opp_kinds, providers, memory_embs, reports, destinations, re, weekdays, date_help, secret_flags}` | `forms.static(brain)` | P | `render.py:105` |
| `notes` | V | list | every `FRESH/notes/*.md` parsed (`notes.parse_note`), `body` and `text` cut at 20 000 chars | P | `render.py:21-32,106` |
| `daily_brief` | V | `{exists, is_today, date, generated_at, empty, text}` | `notes.daily_brief(fresh)` | P ("Seu dia") | `render.py:108` |
| `review` | V | `{total, counts{proposal,outbox,publish,ask,focus,dupe}, batch_acceptable, ports}` | `review.summary(brain)` | P | `render.py:110` |
| `update` | V | `{version, behind, ahead, remote_version, checked_at, news, summary, current, checked, stale, error, cli_cmd: "./brain update"}` | cached upstream check (no network) + CHANGELOG entry of the running version | P | `render.py:111-119` |

After assembly `_attach_files` adds a `files` list (§2.8) to every action, decision, delivery, artifact, project, project deliverable, goal, person, opportunity, process, question, share, outbox message and the focus dict (`model.py:81-117,416`).

#### 2.2.2 `actions[]` — 37 keys (`model.py:128-151`)

| Key | Computation |
|---|---|
| `id`, `title`, `owner`, `list` (`mine\|waiting\|watching`), `effort_min`, `priority`, `deliverable`, `people`, `link`, `origin`, `source`, `prov`, `how`, `outcome`, `unblocks`, `due_reason` | straight from the folded `Action` |
| `owner_name` | `st.person_name(owner)` (`—` if empty, the id if unknown) |
| `status` | **effective** status: `"bloqueada"` when the action is open and at least one `blocked_by` action is still open, else the stored status (`state.py:395-408`) |
| `kanban` | `KANBAN[status]`: `aberta→"a fazer"`, `fazendo→"fazendo"`, `aguardando→"aguardando"`, `bloqueada→"bloqueada"`, `fechada→"feita"`, `descartada→"descartada"` (`model.py:15-16`) |
| `open` | `Action.open` |
| `mine` | `owner == brain.owner` (independent of `list`) |
| `due`, `opened`, `closed` | ISO date or `null` |
| `due_in` | `(due − today).days` when open and dated, else `null` (negative when overdue; **also set for parked actions**) |
| `due_suggested` | `open and due and due_suggested` |
| `overdue_days` | `(today − due).days` if open **and not parked** and `due < today`, else `0` |
| `aging_days` | days since `last_activity or opened`, open actions only, else `null` |
| `parked` | `open and parked` ("depois") |
| `project` | `a.project or plan.project_of(a.deliverable)`; `project_title`; `goal = plan.goal_of(project)` |
| `blocked_by` | only the blockers that are open actions; `blocked_by_all` = raw list (may contain PLANNING ids, which never block) |
| `source_label` | `"sem fonte registrada"` if empty; `"declarado no chat"` if `chat`; `"<artifact title> (DD/MM)"` if the source (before `#`) is a known artifact id; else the file name (`model.py:46-54`) |
| `history` | per event `{date, ts, type (suffix after "action."), by, note}`; `note = data.note or how or reason or title or "k=v, …"` of the remaining data (`model.py:153-157`) |
| `files` | §2.8 |

#### 2.2.3 `goals[]` (`model.py:333-350`)

`id, title, status, horizon, why, progress{done,total,weight_done,weight_total,pct}, declared{pct,date,note}|null, projects[ids], health, health_label, health_from, health_reason, last_activity, files`. `health` is the level of the **worst** project by `HEALTH_ORDER` (§3 R02-12); `health_from` is that project's id; a goal with no project is `"em-dia"` with `health_reason ""`. `declared` is the **last** `progress.declared` event for the node. `last_activity` = max of its projects'.

#### 2.2.4 `projects[]` (`model.py:271-331`)

| Key | Computation |
|---|---|
| `id, title, goal, goal_title, status, owner, meta` | from the plan (`meta` = raw folded-key dict of the `- key: value` lines) |
| `progress` | `plan.progress(pid)` (§3 R02-08) |
| `declared` | last `progress.declared` or `null` |
| `deliverables[]` | `{id, title, status, due, done_date, weight, overdue_days, due_in, files}`; `overdue_days` only when `due < today` and status not `feito`/`cancelado`; `due_in` set whenever there is a due date (even when done) |
| `decisions` | ids of decisions whose `project == pid` |
| `actions` | `{mine, waiting, watching}` = open ids by `list`; `closed` = the 15 most recently closed ids |
| `people[]` | `{id, name, roles[], count}` for known people only; roles accumulate: `dono de ação` (action owner), `envolvido` (action people), `decidiu`, `citado` (artifact people), `dono do projeto`; `count` = number of role hits; sorted by `count` desc |
| `artifacts` | first 20 artifact ids citing the project |
| `timeline[]` | `{date, kind, id, title, who?}` with kinds `reunião` (artifact kind `reuniao`), `decisão`, `entrega`, `entregável`, `ação aberta`, `ação fechada`/`ação descartada`; undated items dropped; sorted `(date, id)` desc (`model.py:419-439`) |
| `last_activity` | max date over: every action-history event, decisions, artifacts, deliverable events, deliveries of the project (`model.py:202-224`) |
| `health` | `{level, label, reason}` (§3 R02-11) |
| `next_due` | `{id, title, date}` of the open deliverable with the earliest due date (may be in the past), or `null` |

#### 2.2.5 `decisions[]`, `deliveries[]`, `artifacts[]`

- decision (`model.py:159-168`): `id, title, date, decided_by[], decided_by_names[], project, project_title, goal, context, rationale, status (ativa|substituida), supersedes, superseded_by, source, source_label, prov, files`.
- delivery (`model.py:170-178`): `id, title, date, ref, project (via ref → action's project or plan node), project_title, result (default text "resultado não declarado"), evidence, impact, prov, source, source_label, files`.
- artifact (`model.py:180-183`): `id (vault-relative path of the PROCESSED artefact), kind, title, date, raw, people[], projects[], summary, prov, deliverable, files`.

#### 2.2.6 `people[]` (`model.py:441-484`)

`id, name, aliases, role, relation, email, is_owner, last_interaction{date,title,artifact}|null, owes_me[], i_owe[], decisions[], artifacts[≤25], projects[], mentions, files`.
- `last_interaction` = the newest **meeting** artifact citing the person, else the newest artifact of any kind.
- `owes_me` = ids of open actions **owned by** that person (any list) — empty for the owner.
- `i_owe` = ids of open actions owned by the brain owner that cite the person in `people`.
- `projects` = projects of actions the person owns or is cited in + projects of decisions they made + projects of artifacts citing them (sorted).
- `mentions` = number of artifacts citing the person.

#### 2.2.7 `wins`, `agenda`, `timeline`, `focus`

- `wins.weeks[]` (`model.py:486-522`): one bucket per ISO week from `today − (wins_weeks−1) weeks` to today (config `[views].wins_weeks`, default 8), newest first: `{key: "2026-W48", label: "semana 48 · 23/11–29/11", deliveries[WIN ids], deliverables[ids], closed[action ids], decisions[ids]}`. `closed` counts only actions with `mine` and status `fechada`. `last_30d` = deliveries + deliverables_done dated ≥ today−30d; `closed_30d` = owner's closed actions in the same window.
- `agenda[]` (`model.py:524-547`): `{date, kind, id, title, project, overdue_days, status, start?}`; kinds: `ação` (open `mine`-list actions of the owner with `due ≤ today+7`, **including overdue ones**), `entregável` (open deliverables with `due ≤ today+7`), `foco` (blocks of every focus plan that is `aplicado` → `applied`, or `proposto`/`aprovado` → `blocks`, whose day is in `[today, today+7]`; title `"HH:MM–HH:MM · <action title>"`, `id` = the action id). Sort: `(date, focus first, start, id)`.
- `timeline` (`model.py:563-600`): `back = today − timeline_back_days` (default 90), `ahead = today + timeline_ahead_days` (default 45). `past[]` `{date, kind, id, title, project, who?}` kinds `entrega`, `entregável`, `decisão`, `plano` (id `plan-<seq>`, title = the diff text), `reunião`, `ação fechada` (owner's only), filtered to `[back, today]`, sorted desc. `future[]` `{date, kind, id, title, project, overdue}`: open deliverables and the owner's open actions with `due ≤ ahead` (no lower bound: overdue items appear with `overdue: true`), sorted asc.
- `focus` (`model.py:549-561`): `{id, status, mode, quote, blocks[{action,start,end,minutes}], applied[], plan_file, at_risk[], missing_effort[], consumed[], horizon{start,end}, busy[{start,end,title}], created, files}`.

#### 2.2.8 `portfolio` (`portfolio.build`, `portfolio.py:134-186`)

| Key | Shape / computation |
|---|---|
| `areas[]` | `{id, name, aliases, note, processes (active count), opportunities (count, any status)}` |
| `processes[]` | sorted by id: `id, title, area, status (ativo|aposentado), owner, owner_name, executors[], executor_names[], recurrence, per_month, duration_min, hours_month, tools[], io, pains[], maturity, notes[], docs[{ref,kind,title,date,watch,read}], playbook (first doc of kind playbook)|null, gaps[], retired_reason, source, prov, added, last_activity, opportunities[ids], files` |
| `opportunities[]` | sorted by id: `id, title, area, process, kind, kind_label, problem, suggestion, gain, hours_saved, status, impact, confidence, ease, score, ice_suggested, ice_reason, quadrant, goal, goal_title, project, project_title, project_progress, deliverable, deliverable_title, promoted (""|goal|project|deliverable), people[], people_names[], notes[], evidence[], evidence_count, docs[], status_history[{date,from,to,reason}], source, prov, by, added, last_activity, files` |
| `gaps` | `{areas_without_process[], processes[{id,gaps[]}], no_ice[], ice_suggested[], stale[{id,days}], total}` (§2.6) |
| `funnel` | `{status: count}` in `FUNNEL_ORDER` |
| `matrix` | `{"ganho rápido": [ids], "aposta": […], "preencher depois": […], "evitar": […]}` |
| `by_area`, `by_goal` | `{area: [ids]}`, `{goal or "": [ids]}` |
| `ranking` | ids with a score and status not in `{entregue, descartada}`, by `(-score, id)` |
| `ice_rubric` | `ice_rubric.as_dict()` (§2.6.5) |
| `counts` | `{opportunities, prioritized (status priorizada), processes (active), gaps (= gaps.total)}` |

`render_portfolio.html_payload(m)` (`render_portfolio.py:216-256`) is the **reduced** model injected in `portfolio.html` (a file meant to circulate): `generated_at, today, owner, portfolio` (with a `url` added to every doc and playbook, §2.6.6), plus only the people, goals, projects, actions, decisions and artifacts linked to the portfolio, each trimmed to a whitelist of keys, plus `forms`, `doc_kinds` and `form_static` minus `reports` and `destinations`.

#### 2.2.9 `counts` (`model.py:395-411`)

| Key | Definition |
|---|---|
| `mine_open` | open actions with `mine` and `list == "mine"` |
| `mine_overdue` | of those, `overdue_days > 0` (parked excluded by construction) |
| `mine_due_7d` | of those, not parked and `0 ≤ due_in ≤ 7` |
| `mine_blocked` | of those, effective status `bloqueada` |
| `mine_no_due`, `mine_no_effort` | of those, without `due` / without `effort_min` |
| `waiting_open`, `watching_open` | open actions by list (any owner) |
| `wins_30d` | `wins.last_30d` |
| `decisions_30d` | decisions with `(today − date).days ≤ 30` (future-dated decisions also count) |
| `proposals_open`, `questions_open` | status `aberta` |
| `outbox_pending` | messages `rascunho` or `aprovada` |
| `feedback_pending` | feedbacks `pendente` or `falhou` |

<!-- CONTINUE -->
