# Phase 2 report — The app, read-only

Date: 2026-12-16 · Task: P2-15 · Plan: [`phases/phase-2-app-read.md`](../plan/phases/phase-2-app-read.md) · Checklists:
[`../plan/checklists/`](../plan/checklists/)

As in the Phase 1 report, **#n** is a Forgejo issue. Each task's commit on `main` carries its issue (`Issue: #n`); the
PR cell is left out, because the rebase merge does not record it in git.

## 1. Verdict

**Phase 2 is done once this PR merges.** Every Brain 2 page exists in the browser, read-only, on the final shell and
design system, over the bakery demo. The exit criteria hold (§3). The route sweep, the keyboard sweep and the live
updates sweep now read their pages from the routes, so a page added later is swept without anyone editing a list.

Measuring Início on the scale fixture found one real problem: Revisão's badge, on every page, compared every open
task with every other for duplicates, twice on Início. At 1,000 tasks that cost 9.6 s for Início and 4.6 s for any
other page. P2-15 fixed it without changing a single result: Início is now 0.56 s at that volume (§4). What is left of
that scan is an open item (§6).

## 2. What shipped

| Task | What | Commit | Issue |
|---|---|---|---|
| P2-01 | Design system: Tailwind v4, vendored daisyUI 5, Brain 2's tokens in both themes, the `b-*` layer, Heroicons, the styleguide, axe-core in system tests | `1524f83` | #34 |
| P2-02 | Owner session and local security: the launcher's one-time code, `/dev/session`, loopback hosts, the foreign-`Origin` refusal, CSP, CSRF | `72c8318` | #35 |
| P2-03 | The shell: sidebar from `lib/nav.rb`, off-canvas below 900 px, banner slot, toasts, page header, activity drawer | `c027a2e`, `e6dcd0b` | #36 |
| P2-04 | Keyboard foundation: `hotkey`, Shift keycaps, the `?` sheet, `navigable_list`, the ⌘K jump menu | `6fdb181` | #37 |
| P2-05 | Início (Cockpit), pick A | `10acb84` | #38 |
| P2-06 | Tarefas: board, list, KPI filters, a task's page | `6cc7508` | #39 |
| P2-07 | Revisão: the one queue, proposals, questions with their thread | `060590b` | #40 |
| P2-08 | Planejamento: the four columns, a goal's page | `deed7f3` | #41 |
| P2-09 | Documentos and the reader, "Mostrar na pasta" | `add7576` | #42 |
| P2-10 | Pessoas, Decisões, Conquistas, Linha do tempo | `74fab38`, `d912e2d` | #43 |
| P2-11 | Configurações, read-only, every section | `2264632` | #44 |
| P2-12 | The UI extension points | `eea821f` | #45 |
| P2-13 | Portfólio, in the `processes` and `opportunities` extensions | `4aa1c80` | #46 |
| P2-14 | Live updates over Solid Cable | `f17287e` | #47 |
| P2-15 | This pass: the route sweep, empty states, the measurements and this report | this PR | #48 |

The same PR carries two fixes to how the phase is built. Each task's checklist now has a file of its own, so parallel
lanes stop editing the same lines (#216). Query counts in the tests now count reads the query cache answers too
(#240).

## 3. Exit criteria

From the phase file: "every page renders the demo in both themes with no `undefined`/`NaN`, one `h1`, axe AA clean,
keys equal to controls, and the render times measured with their targets set."

| Criterion | Status | Evidence |
|---|---|---|
| Every page, both themes, no `undefined`/`NaN`, one `h1`, axe AA clean | **met** | `test/system/route_sweep_test.rb` covers 60 addresses with Portfólio's (44 on a fresh install, which has no records to open). It runs on the fixtures in both themes and on a phone, and on a fresh install in both themes. It also catches empty chips, headings out of order, console errors and empty states with no next step. A probe test proves each check fires, axe included |
| Keys equal to controls | **met** | `test/system/keyboard_test.rb`'s five tests, now over the same derived page list, with the test extension and with Portfólio's |
| Every empty state teaches the next step | **met** | `empty_state` and `data-next-step` on every list's empty state; the sweep fails on one without its step (§5) |
| Render times measured, targets set | **met** | §4 |
| ARIA state in system tests (L-19) | **met** | `aria-expanded` of the drawer and the phone's menu: `shell_test.rb`, `keyboard_test.rb`, `live_updates_test.rb` |

## 4. Measurements and targets

**How they were taken.** `test/performance/home_benchmark.rb` runs inside the app, in the development environment,
with the log at `warn`. It signs the demo owner in through `/dev/session`, warms the page up 5 times, then times 30
requests one at a time (`RUNS`, `WARMUP` and `PAGE` change that). It prints the median, the p95, the max, the queries
of the last request (cached reads included, as in the suite) and the page's size. No browser and no network are
involved, so the numbers are the app's own time. The volumes are `bin/rails demo:reset` (13 tasks) and
`bin/rails "demo:scale[1000]"` (1,013 tasks, 810 of them open, 255 decisions, 105 originals, 102 wins).

**The machine.** A developer laptop, in development mode, with other work running alongside, so repeated runs spread
by about ±15%. Treat the numbers as orders of magnitude, not as exact values. What carries to any machine is the
ratio between the demo and the scale fixture, and the query counts. Development mode reloads code and checks files on
each request, so the installed app (production mode) is faster.

| Page and volume | Before P2-15 | After P2-15 | Target |
|---|---|---|---|
| Início, demo | median 42–44 ms, p95 48–59 ms, 90 queries | median 37–38 ms, p95 46–48 ms, 79 queries, 38 KB | **p95 ≤ 100 ms** |
| Início, scale 1,000 | median 9.6 s (3 runs), 91 queries | median 559–566 ms, p95 587–626 ms, 80 queries, 107 KB | **p95 ≤ 1 s** |
| Tarefas, scale 1,000 | median 4.6 s (3 runs) | median 623 ms, p95 646 ms, 25 queries | none yet (the shell's share, below) |
| Tarefas, demo | | median 26 ms, p95 29 ms | |
| Início's queries, any volume | 90–91 | 79–80 | **≤ 90**, asserted on the fixtures (`home_page_test.rb`) |

**What the time was.** The sidebar's Revisão badge counts the review queue on every page. The queue includes the
unjudged duplicate pairs, and `DuplicatePair.unjudged` scored every pair of open tasks: 327,645 pairs at 810 open
tasks. It also re-read both titles' stems for each pair, and Início ran the scan twice, once for the badge and once
for Precisa de você. SQL was 36 ms of a 17 s request profiled under load.

**The fix keeps every result.**
- The stems of each title are read once per scan.
- The scan compares only the pairs that can reach its threshold (`Task::Similarity#pairs`). Without a title stem or
  a link in common, and with neither task citing the other, a pair scores at most 0.2: the same deliverable plus a
  person in common. At 810 open tasks, 39,704 pairs share a stem.
- Início, Revisão, a question's page and Configurações › Extensões hand the shell's queue on (to the Cockpit, to
  `ReviewQueue#of_kind`, to `Question::Page` and to `Extension::InstalledList`), so the scan runs once on each of
  those pages. Configurações' overview and the extensions' dialogs still build a queue of their own.

The scan's output was compared pair by pair, with scores and reasons, before and after, on the scale fixture. It was
identical at threshold 0 (all 327,645 pairs) and at 0.21, 0.25 and 0.3. The scan alone went from 4.3 s to 0.6 s.

**What the suite guards.** Wall-clock numbers depend on the machine, so they are never asserted. The suite asserts
what does not:
- Início's query budget (≤ 90);
- one scan per page, on Início (`home_page_test.rb`) and on the three pages that built a second queue
  (`review_scan_test.rb`);
- Início's constant query count for any number of tasks (P2-05);
- the pruned scan equal to the full one above 0.2, on the oracle's pairs and on seeded random profiles at seven
  thresholds (`similarity_test.rb`).

The targets above are for this benchmark. A CI job that runs it and fails beyond the margin is not built yet (§6).

## 5. Empty states

Every list's empty state says what is missing, then teaches the next step: where its items come from, or where to go.
The prototype's pick A of `estados` is the pattern. In this read-only phase, a next step never names a control that
does not exist yet. The Core prints them with `empty_state(text, next_step)`, and the extensions write the same
markup in their own views. `data-next-step` is what the route sweep checks.

| Where | Change |
|---|---|
| Início: Seu dia, Precisa de você, Hoje e próximos 7 dias, Conquistas, Objetivos | marked; the copy already taught |
| Tarefas: the page, a filter with nothing, Aguardando de outros, Observando, the list, a task's Notas and Desbloqueia | marked; the last five gain their next step |
| Revisão: the empty queue, an empty kind | marked; the copy already taught |
| Planejamento: no goals (the copy now teaches), a goal with no projects, a project with no deliverables, a deliverable with no tasks; a goal's history, projects, decisions, wins | marked, each with its next step |
| Documentos: no originals; a kind with none, now with "Ver todos os originais" | marked |
| Pessoas, Decisões, Conquistas, Linha do tempo: each page; a person's four lists; a week with no win; "Também nesta semana" | marked; the person's lists and the week gain their next step |
| A proposal's history; the activity drawer | marked; the history gains its next step |
| Configurações: Saúde, Perfil, Áreas, Rotina, Agentes, Fontes, Repositórios, Backup, Novidades | marked; Saúde, Perfil, Áreas, Rotina, Agentes, Repositórios and Backup gain their next step |
| Portfólio: no opportunities, no areas, no processes (the copy now teaches), Visão geral's cuts by process and by area (each with its link), a goal's Do Portfólio tab, an opportunity's or a process's history | marked |

Some states stay one line on purpose, because each is a state of a page that has content, not a list to fill:
- a board's empty column, an empty area of the Mapa, the board's empty lateral row;
- "all clear" states: the inbox read, nothing out of the plan, nothing left the machine, nothing asks for attention;
- a record's answer that nothing came out of it, such as an original read with no facts.

spec/04 §8 records this reading.

## 6. Open items

- **The duplicate scan still runs on every page.** At 1,000 tasks it is about 0.45 s of Início's 0.56 s, because
  the generated titles share many stems. The next steps are scoring a pair's reasons only once it passes the
  threshold, or keeping the candidate pairs when tasks change instead of on each read. Both are beyond a read-only
  pass; the second is a data-model change.
- **No CI job runs `test/performance/`** (testing.md §7). The benchmark exists and the targets are recorded; the
  job that records the numbers on `main` and fails beyond the margin is not built.
- **Phases 3 and 8 still keep their checklists in their phase files.** They move to `docs/plan/checklists/` when the
  lanes now editing those files land (#216).
- **Q-35** (whether Início's "Minhas abertas" counts parked tasks) is open, and works on its default.
- The jump menu's search latency and an import of the scale ledger have no targets yet (testing.md §7). The import's
  time on the scale fixture is in the Phase 1 report §5.

## 7. Try it

Run these in a checkout, on the bakery demo; never on your own data. Sign in at `/dev/session`.

1. **Read your day.** `bin/rails demo:reset`, then `bin/dev`, then open `http://127.0.0.1:3000/dev/session`. Início
   shows Seu dia, Precisa de você with its first item open, the three numbers, the week, the wins and the goals.
2. **Walk it with the keyboard.** Hold Shift to see every key. Press `?` for this page's keys and ⌘K to jump,
   by a code (`TASK-0901`, or a legacy one such as `a-901`) or by a word of a title. The keys `1`–`7` open the areas,
   and `5` opens Portfólio.
3. **Tarefas.** Click a number on the strip to filter, switch to Lista, and use j/k and ↵ to open a task and read its
   timeline.
4. **Revisão.** Open a proposal, then the question with its thread, and filter by kind.
5. **Planejamento.** Choose a goal, a project and a deliverable, then open the goal's page and its tabs.
6. **Documentos.** Open an original in the reader, switch between Original and Resumo, and try "Mostrar na pasta".
7. **Live updates.** With Tarefas open, run this in another terminal:
   `bin/rails runner 'Current.set(presence: "agent", actor_name: "claude-code") { Task.open(title: "Testar ao vivo", prov: "observado", source: "SRC-0001") }'`.
   The card, its count and the activity drawer follow without a reload.
8. **A fresh install.** `bin/rails db:drop:primary db:create:primary db:schema:load:primary` empties the checkout's
   database (with the server stopped). Every page then shows its empty state and the next step. Run
   `bin/rails demo:reset` to get the bakery back.
9. **Volume.** `bin/rails "demo:scale[1000]"` takes about 40 s. Then run
   `bin/rails runner test/performance/home_benchmark.rb`, or `PAGE=/tarefas bin/rails runner …`, and compare with §4.
10. **The sweeps.** `PARALLEL_WORKERS=1 bin/rails test test/system/route_sweep_test.rb test/system/keyboard_test.rb`.

## 8. Evidence

P2-15's PR carries the before and after screenshots: the fresh install's empty states and the demo's pages, at
1440×900 and 390×844, light and dark at desktop, plus a video of a fresh install's pages. The scenarios are
`test/evidence/p2-15-empty-states.json` and `test/evidence/p2-15-demo-pages.json`. Each task's own evidence is on its
PR.

## 9. Jira summary (to paste)

> **Fase 2 — O app, só leitura: concluída.** Todas as telas do Brain 2 existem no navegador, em leitura, com a casca,
> o sistema visual e o teclado finais, sobre o demo da padaria: Início, Tarefas, Revisão, Planejamento, Documentos e
> o leitor, Pessoas, Decisões, Conquistas, Linha do tempo, Configurações e Portfólio, com atualização ao vivo. Uma
> varredura automática abre todas as telas nos dois temas, no celular e numa instalação vazia, e confere acessibilidade
> (WCAG 2.2 AA), um título por tela, nenhum "undefined"/"NaN", nenhum erro no console e que toda lista vazia ensina o
> próximo passo. Medição: o Início abre em ~40 ms no demo e ~0,6 s com 1.000 tarefas. Antes da correção desta passada,
> levava 9,6 s, porque a busca de duplicatas comparava todas as tarefas em toda tela. Pendências: deixar essa busca
> ainda mais leve e criar o job de CI das medições.
