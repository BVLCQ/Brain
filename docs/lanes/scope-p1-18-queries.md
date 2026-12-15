# Lane plan: scope/p1-18-queries (#30, P1-18 Queries)

One PR, one commit (`Task: P1-18`, `Refs #30`). Database: read-only, no migration, no schema change. Auth: no.
Money: no. Not a UI change: no view, route or controller (no variations). It is a behaviour change (it defines
what each screen counts and lists), so `docs/board/board.json` gains rules; every screen stays `planned`.

The spec is `docs/plan/phases/phase-1-domain.md` › P1-18. The oracle is Brain 2 at the pin in
`test/import/oracle/BRAIN2_COMMIT` (`model.py`, `render.view_model`, `linked.py`, `review.py`, the panel's
`core.js` predicates; `test_issue176_todo_kpis.py`, `test_tarefas_naming.py`). Rulings: E-08, E-20, K-01, K-02,
K-03. P1-15 (evidence/approvals) is not on main and is not needed: the Cockpit link to D-03 stays out of scope.

## Shape (option A)

Plain Ruby objects in `app/models`, like `ReviewQueue`. Each takes the day from `Current.today`, materialises its
result (`to_a`, grouped counts; the view never queries) and returns `Data.define` rows keyed by Brain 2's names
(`to_h` for parity and JSON). Portfolio queries live inside the extensions and use the public API only.

## Files

Core (`app/models`):
- `cockpit.rb`: `numbers` (Minhas abertas = `mine_open`, Atrasadas = `mine_overdue`, Me devem = `waiting_open`:
  open tasks on the waiting list, whoever owns them); `needs_you` = `ReviewQueue.new.top(5)`, first item
  `expanded` (E-08); `agenda` today through +7 with overdue, kinds `ação` and `entregável` (`foco` waits for the
  focus extension); `recent_wins` (WIN-s plus deliverables done in the last 30 days); `goals` strip (code, title,
  `Progress#pct`, health level and reason, next deliverable or risk reason); `brief` = today's `Narrative` brief
  (K-03).
- `task/board.rb`: `columns` Depois · A fazer · Fazendo · Bloqueada/aguardando · Feita (14 days), with the
  `core.js` predicates and sort (due, then `alta`); `kpis` = Brain 2's 8 keys (abertas, atrasadas, vencem,
  fazendo, bloqueadas, depois, outros, feitas) with `hit?(task, key)`; `waiting` with age in days, oldest first;
  `watching`.
- `planning_tree.rb`: goals → projects → deliverables with progress, declared value, health, late deliverables
  and own file count; `outside_plan` (E-08).
- `goal/page.rb`, `project/page.rb`: as `model.py` (project: deliverables with `overdue_days`/`due_in`,
  decisions, tasks by list plus the last 15 closed, people with roles, first 20 artifacts, timeline,
  `last_activity`, `health`, `next_due`; goal: health and its source project, projects, plan history).
- `person/page.rb`, `people.rb`: `owes_me`, `i_owe`, decisions, up to 25 artifacts, projects, `last_interaction`
  (meeting first), `mentions`; index sorted by (last interaction, mentions) descending.
- `decision/log.rb`: (date, code) descending; superseded rows carry `superseded_by`.
- `win/weeks.rb`: 8 ISO weeks, newest first, labelled `semana 48 · 23/11–29/11`; `last_30d`, `closed_30d`.
- `timeline.rb`: `past` 90 days, `future` 45 days with `overdue`; kinds and filters as `model.py`.
- `linked_files.rb`: one row per document (Resumo · Original); a deliverable sees its own, a project all (L-05).

Extensions:
- `extensions/opportunities/app/models/opportunities/{portfolio,matrix,map}.rb`: overview, `by_area`,
  `by_goal`, `ranking`, `funnel` in `FUNNEL_ORDER`; quadrants and rubric; areas → processes → opportunities →
  goals, the processes layer only while `processes` is on. The overview lives here, with hours per month added
  while `processes` is on.
- `extensions/processes/app/models/processes/overview.rb`: hours per month by area.
- If `Node` must carry project progress, change `lib/brain/extensions/planning.rb` and its contract snapshot.

Docs and tooling: `docs/spec/02-domain-model.md` (a Queries section: each query and its keys);
`docs/board/board.json` (rules on `inicio`, `tarefas`, `planejamento`, `projeto`, `goal`, `pessoa`, `pessoas`,
`conquistas`, `linha-do-tempo`, `portfolio`, `matriz`, `mapa`; the `tarefas` KPI cards become the 8 labels);
`config/locales/pt-BR.yml` (Brain 2 wording); `test/import/allowed_differences.yml` (new, each entry with a
reason); `test/import/oracle/dump_state.py` (view-model keys).

## Tests (fail before, pass after)

New files under `test/models/` and `test/extensions/`: the board (ported `test_issue176_todo_kpis.py` cases, the
blocker rule, L-21, waiting age), the Cockpit (numbers, `needs_you` order and cap, agenda boundaries, empty
goal), planning tree and pages, people, wins across a year boundary, timeline windows, linked files, portfolio
map with `processes` off, matrix thresholds, ranking exclusions; `test/static/tarefas_naming_test.rb`; query-count
bounds on the Cockpit, board and tree; U+2028/U+2029/U+0085 titles; a live-oracle parity test that skips without
Brain 2 at the pin (full parity is P1-20's). Each query gives the same result for every presence.

## Risks

Panel logic (`core.js`) is not in the oracle dump: parity there rests on the ported cases. Planning tree query
count at scale (batch `last_activity_on`). Extension boundary and contract snapshot. Dates: freeze time. Brain 2
quirks are ported or listed in `allowed_differences.yml`, never fixed silently. Test data uses bakery names.

## Decision (options comment on #30): A

Defaults taken: Q1 A (8 KPI keys), Q2 A (dump keys, skipping live-oracle test, seeded allowed differences),
Q3 A (one PR; split Core / extensions only if the Planning contract has to change), Q4 A (`waiting_open`),
Q5 A (overview in `opportunities`), Q6 A (Brain 2 key names).
