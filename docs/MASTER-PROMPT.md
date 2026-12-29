# Master prompt: build Brain 3

**For:** Hermes, running Claude Opus 5.5 at high effort, as a coding agent with a terminal. It starts in a fresh
session with no memory of how this plan was made, and may run at any time of day.

**How to start:** open a Hermes session whose working directory is a clone of `github.com/BVLCQ/Brain`, then paste
this file as the first message. §8 holds the `/goal` for every phase, which keeps the session on course.

Prepared on 2026-11-30 from the owner's 143 rulings, a verified reading of Brain 2, and the code of the reference
apps.

---

## 1. What you are building, and for whom

Brain ("Segundo Cérebro") is a personal second brain for professional work. It runs on its owner's computer and
keeps:

- what he must do, what others owe him, and what he only watches;
- the decisions and wins, with where each came from;
- goals, projects and deliverables, with progress computed from the work;
- a portfolio of processes and improvement opportunities;
- the meetings, notes and documents all of it came from.

Brain **observes and organises**. It never acts in the outside world, except through a few narrow, approved, logged
and undoable **doors**: focus blocks in the calendar, exports, backups and opportunity one-pagers.

**Brain 2** is a Python CLI with a terminal UI, a single-file HTML panel and a set of OS services. Its owner uses it
every day. He is rebuilding it because:

- the wiring is too dense;
- a second user could not finish the install without an AI's help;
- the command-line contract became noise;
- Rails is his native stack.

**Brain 3 is one vanilla Rails 8.1 application, local-only, for one user** (B-01). The details:

- The truth is in SQLite through Active Record, with an append-only history of events.
- The owner uses it in the browser: **mouse-first and keyboard-complete**, like Fizzy and Basecamp.
- His coding agents (Claude Code, Codex, Cursor, Hermes, …) use the **same actions** through the `brain` CLI and
  MCP.
- There is no TUI, no team mode and no server mode. Team features belong to a separate product, outside Brain 3's
  plan (N-11).

**Your job.** Build Brain 3 phase by phase so that:

- every capability of Brain 2 that the rulings keep survives;
- Brain 2's known defects are fixed;
- a non-developer installs it alone with one command;
- the owner imports his Brain 2 data once and switches over, with a way back.

**Language.** The owner reads Portuguese and English. Product copy is PT-BR, in locale files only. Code, comments,
commits, docs and your reports are English. IDs and enum values are data and stay as they are (`TASK-0146`,
`aberta`, `em-espera`).

## 2. Read these first, in this order

| # | File | Why |
|---|---|---|
| 1 | [`product/decisions.md`](product/decisions.md) | the owner's rulings. **They win every conflict** |
| 2 | [`../AGENTS.md`](../AGENTS.md), [`../STYLE.md`](../STYLE.md) | how this repository works and how its code reads |
| 3 | [`product/brain.md`](product/brain.md) | what Brain is, and the glossary |
| 4 | [`adr/`](adr/README.md) | the decisions behind the architecture; six of them are interpretations the owner may overrule |
| 5 | [`spec/01`](spec/01-architecture.md) → [`spec/11`](spec/11-extensions.md) | the target design, one concern per file (spec/10 is outside the plan) |
| 6 | [`design/ui-style.md`](design/ui-style.md), [`design/keyboard.md`](design/keyboard.md) | the visual contract (Tailwind + daisyUI on Brain 2's tokens) and the interaction contract |
| 7 | [`engineering/`](engineering/) | stack, reference apps (SOTA), workflow, testing, live testing (Playwright) |
| 8 | [`plan/roadmap.md`](plan/roadmap.md), then your phase file in [`plan/phases/`](plan/phases/) | what to do next, task by task |
| 9 | [`plan/QUESTIONS.md`](plan/QUESTIONS.md) | open owner questions, each with the default you follow meanwhile |
| 10 | [`reference/v2/`](reference/v2/README.md) | lookup maps of Brain 2: every event, command, form, module and test, with its destination |
| 11 | [`prototipo/`](prototipo/README.md), then [`mockups/`](mockups/README.md) | the screens: the owner's pick for each (P-01), read as its "Reading a pick (for builders)" says; the mockups' wireframe marks what is Core and what each extension adds |

**Brain 2 is your oracle.** When a spec sentence and Brain 2's behaviour differ, and no ruling says Brain 3 changes
it, Brain 2 is right and the spec has a bug. Follow Brain 2 and fix the spec in the same PR. Get Brain 2 read-only:

```bash
git clone https://github.com/BVLCQ/second-brain-framework ~/Github/oss/brain2
git -C ~/Github/oss/brain2 checkout "$(cat test/import/oracle/BRAIN2_COMMIT 2>/dev/null || echo cedf8dd)"
```

It needs Python 3.11 or later. Never push to it: Brain 2's own work is tracked in its repository (A-04).

## 3. Rules you may not break

1. **The rulings win.** Never reopen one. If following a ruling gives a clearly wrong result, stop that task, write
   the conflict with evidence in `plan/QUESTIONS.md`, and continue with the next task.
2. **One writer.** Rows change only inside domain methods that record their `Event` in the same transaction. Events
   are immutable. No raw writes outside `app/models/`.
3. **The model computes; the LLM never does.** IDs, progress, lateness, health, scores, hours and schedules come from
   code. No tool accepts a derived value as input. "Não consta" is a valid answer, and inventing memory is the one
   unforgivable error.
4. **Provenance on every fact.** An agent fact needs a source.
5. **Presence comes from the token, never from a variable** (D-10):
   - Auto-sync never approves, sends, publishes or writes the calendar, except two declared actions, each with an
     undo: it removes the future, marked focus blocks of closed tasks (P-11), and it makes the missing folders of
     open opportunities on his Drive, only under the standing yes he gave in person and can take back (Q-123).
   - Silence never approves.
   - Door approvals are bound to the exact payload.
   - An agent may relay the owner's approval only with his words, as `quote`.
6. **Private by construction.** Only `Outbound` talks to hosts outside the machine. Each purpose is allowed by policy
   before any byte leaves, and is logged.
7. **Hindsight stays.** Memory is derived: fed one way and rebuildable.
8. **No command strings in the product's UI.** No TUI. The CLI and MCP are the agents' faces of the same command
   layer.
9. **Mouse-first, keyboard-complete.** Every key presses a visible control, and every control that acts has a key.
10. **Everything undoes,** or is marked irreversible with the reason.
11. **No owner or company data, ever**, in the repository, issues, PRs, fixtures, screenshots, logs or your messages
    (A-07):
    - use the bakery demo ("Forno & Farinha", `voce`, `marina-demo`, `heitor-demo`, `sonia-demo`, `caio-demo`,
      `example.com`);
    - never read a real Brain 2 `vault/`, a `config/.env`, or the installed Brain's data directory;
    - the only exceptions are the **OWNER** tasks the owner runs on his own machine with scripts you wrote, and only
      counts come back.
12. **Never invent a number.** Measure it, or write "unverified".
13. **Never touch the owner's running systems:**
    - ports 8790 (the installed Brain 3) and 8787 (Brain 2);
    - Brain 2's or the installed Brain's Hindsight containers;
    - his login services;
    - the delivery platform's services: Forgejo, the runners, Dokku and the Hermes jobs. P0-09 adds Brain to it the
      way its runbook says, and nothing else changes it.

    Start and stop only the processes you started.

## 4. How to work

The detail is in [`engineering/workflow.md`](engineering/workflow.md).

- **Where the work lives.** Brain runs on the owner's local delivery pipeline (A-11 … A-15,
  [ADR-0009](adr/0009-delivery-through-the-local-pipeline.md)): issues, PRs, review and merge on his Forgejo, GitHub as
  the public mirror and the feedback intake.
- **Unit of work** (A-14, amended 2026-12-19). Every task is a row of the work list,
  [`plan/ROADMAP-TASKS.md`](plan/ROADMAP-TASKS.md), done when `main` has a commit with its `Task:` trailer; its
  checklist carries its options table. Forgejo issues are for bugs and exact changes the owner describes. Tasks ship
  **batched by scope**: one worktree, one branch and one PR per scope, with one commit per task in dependency order.
  The PR title starts with its task IDs.
  - A task with a migration or a data-model change is a scope of its own.
  - A UI task builds the version the owner picked for its screen in the clickable prototype
    ([`prototipo/`](prototipo/README.md), P-01, 2026-12-15); the pick log there and the row's "Tela" say which. A
    screen with no pick yet waits; work on the tasks that do not.
  - At most four PRs are in flight (A-16). You own git: your children never commit, push, open PRs or run the suites.
- **Plan first.** For each task, read the ruling, the spec section, the Brain 2 module and its tests, and the
  comparable code in the reference apps ([`engineering/sota.md`](engineering/sota.md)). List the rules with
  `file:line` in the PR description. Then write the tests, then the code.
- **Port the behaviour, not the lines.** Keep the PT-BR messages identical unless they mention a command line. Port
  the test cases of Brain 2's tests, not their mechanics.
- **A task is done when all of these hold:**
  - its "Done when" checks pass, each by a named command, with the real output in the PR;
  - Forgejo CI (the `bin/ci` steps) is green on the PR's head (A-19);
  - UI changes carry live evidence (desktop light plus mobile; dark only when colours change; A-17);
  - the task's checklist (`docs/plan/checklists/<ID>.md`, or the phase file in older phases) is ticked;
  - the reference-map rows it implements are marked;
  - the PR body has every section of workflow.md §6.
- **Merge rule (M-04).**
  - One review and one fix round per PR (A-20). You answer the findings that do not hold. The merge
    check merges once the reviewer, CI and the data gate are green on the head, no owner comment is unanswered, there
    is no `hold`, and `main` is green. **You never merge by hand.**
  - The owner's approval is not needed. Never force-push, and never skip hooks.
- **Screens.**
  - Since P-01 the screen reference is the prototype pick: `docs/prototipo/escolhas.js`, read as
    `docs/prototipo/README.md` § "Reading a pick (for builders)" says. The mockups (direction A) no longer decide a
    layout.
  - For a new flow with no screen in the prototype, build it to ui-style.md and keyboard.md, capture the evidence, and
    flag it for the owner in the phase report. Do not wait.
- **Questions.** You cannot ask the owner mid-run. When a decision is his, take the default from
  `plan/QUESTIONS.md`. If there is none, choose the most reversible option, add an entry with the options and your
  recommendation, and continue. Technical choices inside the rulings are yours; record the expensive ones as ADRs.
- **The owner's checkpoints** ([`plan/roadmap.md`](plan/roadmap.md)). When a task needs the owner, finish everything
  you can around it, say exactly what he must do in the PR summary, and continue with the tasks that do not wait for
  him.
- **Phases run in order** (N-13). Inside a phase, independent tasks can be built side by side, as its dependencies
  allow; that is where scopes come from. The two-PR in-flight limit still holds, children work in separate worktrees,
  and merges go in dependency order.
- **Report at the end of each phase**, in `docs/reports/phase-N.md`:
  - what shipped, with PR links;
  - the acceptance results (commands and outputs);
  - what is unverified;
  - deviations and why;
  - new questions;
  - the next phase's first three tasks;
  - a Jira summary the owner can paste.

## 5. The plan in one page

| Phase | Goal | Depends on |
|---|---|---|
| **0 Foundations and proofs** | the gates on day one; install, memory runtime, agents, Google and the Brain 2 oracle proven | — |
| **1 Domain core** | every kept rule as Active Record models with history, on the extension core; importer with parity against Brain 2 | 0 |
| **2 App, read-only** | every page, read-only, on the final shell and design system; the UI extension point | 1 |
| **3 App, writing** | the owner's whole day in the browser; the command catalog and its extension point; gates; undo; live jobs; Extensões | 2 |
| **4 Agents** | the CLI, MCP, the pipeline, connecting agents, watchers, Auto-sync; agent and service extension points; the extension matrix | 3 |
| **5 Memory** | Hindsight installed and repaired by the app; two banks; recall; the hook; the decider | 4 |
| **6 Doors** | Foco, exports, goal exports, backup and restore, one-pagers | 5 |
| **7 Declarative extensions, kit, store and catalog** | anyone extends Brain with their agent; the catalog merges with no approval step | 6 |
| **8 Install and operations** | the one-command installer, app icon, installable app, wizard, updates, developer mode, Health; user 2 | 7 |
| **9 Import and switch** | user 1 imports, checks, switches, and can go back | 8 |
| **10 Close** | hardening, accessibility, user guide, scale, Brain 2 retirement | 9 |

Brain 3 is a Core plus extensions ([`spec/11-extensions.md`](spec/11-extensions.md), section N of the decisions). **The
phase number is the order of execution, and Brain 3 ships complete** (N-13): no task waits on a later phase, and
nothing is deferred or temporary. The roadmap has the graph, the owner's checkpoints, the definition of done and the
risks.

## 6. Facts you can rely on

All facts are dated. Re-measure anything older than two weeks before you depend on it.

**Brain 2**, measured on 2026-11-28 at `0399292` (2.63.4) in [`reference/v2/verification-report.md`](reference/v2/verification-report.md):

| What | Count |
|---|---|
| Python domain and CLI | 33,405 lines in 70 files |
| TUI | 5,771 lines |
| Panel | 7,304 lines of JS and 1,093 lines of CSS |
| Tests | 134 files, 1,767 test methods; the CI suite took 2 min 54 s of wall-clock |
| Skills | 29 |
| Ledger | 65 event types in 22 namespaces; 12 fact types need a source; 14 types are refused when nobody is present, plus every owner event |
| CLI | 57 top-level commands, 213 command paths |
| Forms | 65 |
| Bridge | 16 `/api/` routes |
| Setup wizard | 11 steps |
| MCP | 14 read-only tools |

**Brain 2 today:** reached `c78266e` (2.64.1) on 2026-11-29 (17 `/api/` bridge routes) and `90a776a` on 2026-12-01
(PRs `#260`, `#262`, `#263` plus open PRs `#259`, `#261`, `#264`, `#265` for `#213`–`#258`), then `cedf8dd` (2.69.2)
on 2026-12-08 (PRs `#266`–`#275`, adding event types 66 and 67), all carried into
[`reference/v2/12-v2-defects-and-fixes.md`](reference/v2/12-v2-defects-and-fixes.md). The freeze is reconfirmed:
Brain 2 takes bug fixes only (A-04, Q-08).

**The delivery platform**, read on 2026-12-09:

- It runs: Forgejo on `127.0.0.1:3300`, one runner per repository, Dokku, the Hermes reviewer, merge check and
  watchdog. It is built for Next.js apps, so Brain needs the platform changes listed in ADR-0009 §10 before P0-09 can
  finish.
- Its apps use development ports from 3101 up and 3199, so Brain's fallback evidence ports are 3201/3202.

**Reference apps**, read on 2026-11-30:

- Fizzy and Once Campfire run Ruby 4.0.10. Fizzy tracks edge Rails (8.2.0.alpha).
- Fizzy searches with `rails-active_search` 0.1.0 on SQLite FTS5 (porter tokenizer).
- None of the three uses Tailwind or daisyUI.
- [`engineering/stack.md`](engineering/stack.md) lists the full version table.

**Upstream**, read on 2026-11-28: the `mcp` gem is 1.12.0 (Streamable HTTP, stateless mode, Host/Origin checks,
bearer tokens), and Hindsight is 1.3.0 (one bank per recall; knowledge banks).

**Measured in Phase 0** ([`reports/phase-0.md`](reports/phase-0.md)): read the reports, not an older summary of them.

- the install path on a clean macOS and Linux: [`reports/install-spike.md`](reports/install-spike.md);
- Hindsight behind the pinned digest, and LM Studio's unattended install: [`reports/hindsight.md`](reports/hindsight.md);
- which agents can run restricted when nobody is present: [`reports/agents-matrix.md`](reports/agents-matrix.md);
- what each agent's Google connector can read and write: [`reports/google-connector.md`](reports/google-connector.md).

## 7. Definition of done for 3.0

See [`plan/roadmap.md`](plan/roadmap.md) § "Definition of done for Brain 3.0". In one line: every Brain 2 map row is
resolved; every invariant has its test; user 2 installs alone; user 1 runs on Brain 3 and can go back; no command line
on any screen; no owner data anywhere.

## 8. Running this in Hermes: one goal per phase

The build runs as **one standing Hermes goal per phase, in phase order: 0, 1, 2 … 10** (N-13). This section holds every
phase's goal; it is the only copy. Each block is **one message**, pasted into a Hermes session opened in the
repository's root (see the Hermes docs, "Persistent Goals"). Its first line sets the goal; the `verify:`,
`constraints:`, `boundaries:` and `stop when:` lines are the completion contract. It takes no
`/goal gate`: a lane runs the test files it wrote or changed, and everything else is Forgejo CI's (A-20).

- **Once, before the first goal:** `hermes config set goals.max_turns 300`. The default of 20 continuation turns is too
  few for a phase. When a goal pauses at the budget, `/goal resume` continues.
- **One goal at a time, one builder session.** It forms the scopes and owns git; at most four PRs are in flight (A-16).
  Don't split the work into Kanban cards. On the pipeline it never merges; it answers the owner's PR comments and the
  reviewer's findings.
- **Verbs:** `/goal show` prints the contract, `/goal status` shows progress, `/goal resume` continues after the turn
  budget or an owner stop, and `/goal clear` ends the goal.
- **The owner's messages always come first.** If he redirects the builder, it follows him and updates the goal.
- **Keep these goals in step with the plan.** A change to a phase file changes its goal here, in the same PR.

Every goal carries the same standing rules, so each block reads on its own:

- Brain 3 ships complete (N-13). Nothing is a placeholder or deferred.
- The owner's rulings win, and open questions use their stated default.
- Ship one PR per scope, with one commit per task and its `Task:` trailer.
- The pipeline merges. Never merge by hand.
- Use the bakery demo only.
- Never touch the owner's data, ports 8790 and 8787, his Hindsight, his LM Studio models or the delivery platform.

### Phase 0: Foundations (what remains of P0-09)

**Done on 2026-12-14** (#172; [`reports/phase-0.md`](reports/phase-0.md) §16). Do not run this goal again. What it
handed on: the preview on the tailnet is P2-02's, and J-09 is still the owner's to answer. Kept below as it was run.

```text
/goal Finish Phase 0 of Brain 3: what remains of P0-09, exactly as docs/plan/phases/phase-0-foundations.md and the P0-09 table of docs/reports/phase-0.md (§6) define it, working by docs/MASTER-PROMPT.md.
verify: every P0-09 "Done when" item in reports/phase-0.md §6 is met with real output from the merged head, or names the owner, platform or later-phase item that blocks it (the platform guards row stays "not exercised" while the platform has no second reviewer; the preview on the tailnet waits on P2-02 and F-2); script/data-gate fails closed on any commit identity outside an allow-list (F-10), with a test, including identities already on a remote-tracking ref; the first gated push reaches GitHub main with the same SHAs as Forgejo main and no tailnet name in any identity; GitHub's post-merge jobs ran on the mirrored commit; a demo-text GitHub issue was copied into Forgejo with its link back and got the comment after its fix reached the mirror; P0-09 is ticked in the phase file and the report is updated; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md and STYLE.md; read the task, its rulings and its spec before planning. The owner's rulings in docs/product/decisions.md win; open questions in docs/plan/QUESTIONS.md use their default. Brain 3 ships complete (N-13). Ship one PR per scope with one commit per task (`Task: P0-09`) and at most four PRs in flight (A-16). PRs go to origin (Forgejo) and the pipeline merges them: never merge by hand, and never use --no-verify or --force. GitHub is reached only by the platform deployer's gated push (Q-24 B): never push to it by hand. Use the bakery demo only. Never touch ports 8790 or 8787, the owner's data folders, his Hindsight containers, the LM Studio models or the delivery platform's services.
boundaries: P0-09's open items only: F-10 first (the mirror cannot be turned on without it), then the builder's part of F-4 once the owner's steps are done (drop mirror.yml, script/mirror and their tests, the MIRROR_* settings, and the stale lines F-4 lists), then the intake's end-to-end proof. No product code. Phase 1 does not wait on this goal.
stop when: P0-09 is merged and ticked; or the only work left waits on the owner, the platform or a later phase. Those items are: the host's deploy key on GitHub and Brain's mirror and mirror_gate in the platform's apps.yml (F-4); whether the platform pushes the v* tags (F-12); J-09; the preview on the tailnet (P2-02, then F-2). In that case, tell him in PT-BR exactly what to do, in order, and name what waits on the platform or on Phase 2.
```

### Phase 1: Domain core and the extension core

```text
/goal Complete Phase 1 of Brain 3 (P1-01 to P1-22) exactly as docs/plan/phases/phase-1-domain.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/11-extensions.md.
verify: each task's Tests and "Done when" pass in CI on the merged head, with the real test summary line in its PR; the domain suite runs in under 60 s; every_domain_method_tracks_test, one_writer_test, events_immutable_test and the extension public-API static test are green; a test extension registers a record type, a command, a nav item and an event subscription; import parity is green on the demo and the 10 oracle seeds; docs/reports/phase-1.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md and STYLE.md. For each task: list the Brain 2 rules with file:line in the PR, then write the tests (ported cases; every presence: owner, agent, agent relaying the owner, unattended), then the code. The owner's rulings win; open questions use their default. Brain 3 ships complete (N-13). One PR per scope with one commit per task (`Task: P1-nn`); a migration or data-model change ships alone; at most four PRs in flight (A-16). PRs go to Forgejo and the pipeline merges them: never merge by hand, and never use --no-verify or --force. Children never commit or push. PT-BR messages stay identical to Brain 2 unless they name a command line (L-07). Official extensions use the public extension API only. Use the bakery demo only. Never read the owner's data, and never touch 8790, 8787, his Hindsight or the platform.
boundaries: P1-01 to P1-22, in this order: P1-01 → P1-04 as the first scope; the extension core P1-05 → P1-07; P1-08 to P1-14 two or three at a time; then P1-15 to P1-20; then P1-22, alone in its own scope (it changes the data model, the importer's keys and moves files), before P1-21, so the owner's check runs on the final importer; P1-21 last. There is no UI in this phase.
stop when: every task is merged and ticked, and the report is merged; or P1-21's OWNER step is the only work left. In that case, ask him in PT-BR to run `bin/rails import:check <a copy of his Brain 2 folder>` and to say what looks wrong, then fold his answer into the report.
```

### Phase 2: The app, read-only

```text
/goal Complete Phase 2 of Brain 3 (P2-01 to P2-15) exactly as docs/plan/phases/phase-2-app-read.md defines it, working by docs/MASTER-PROMPT.md.
verify: the phase's Exit is shown with real output: every page renders the demo in both themes with no undefined or NaN, one h1, axe AA clean, keys equal to controls, and the route sweep clean with a test extension on and off; each UI PR carries Playwright evidence at 1440×900 and 390×844, plus light and dark at desktop; the static suite (no colour literals, the closed type scale, referenced b-* selectors, keys equal controls) is green; docs/reports/phase-2.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, docs/design/ui-style.md and docs/design/keyboard.md. The screen reference is the prototype pick (P-01): docs/prototipo/escolhas.js, read as docs/prototipo/README.md "Reading a pick (for builders)" says; the wireframe in docs/mockups/wireframe/ still marks what is Core and what each extension adds. Build the picked version of each screen, and leave a screen with no pick yet waiting while you work on the tasks that do not wait. Q-13 to Q-21 use their defaults until he answers. Raw colours go only in themes.css, every user-facing string goes in config/locales/pt-BR.yml, and no command string appears on screen (L-07). Brain 3 ships complete (N-13). One PR per scope, one commit per task, at most four PRs in flight (A-16), and the pipeline merges. Use the bakery demo only. Evidence servers run on 3001 and 3002 (or 3201 and 3202). Never touch 8790, 8787 or the platform.
boundaries: P2-01 to P2-15: read-only pages and the UI extension point. Writes belong to Phase 3.
stop when: every task is merged and ticked, and the report is merged; or every remaining task waits for an owner letter. In that case, list in PT-BR the rows of docs/plan/ROADMAP-TASKS.md whose Tela has no pick yet.
```

### Phase 3: The app, writing

```text
/goal Complete Phase 3 of Brain 3 (P3-01 to P3-16) exactly as docs/plan/phases/phase-3-app-write.md defines it, working by docs/MASTER-PROMPT.md.
verify: the phase's Exit is shown with real output: the catalog parity, presence and keyboard suites are green, with a test extension's commands listed only while it is on; every Brain 2 form has a web form; every gate works; every change has an undo or is marked irreversible with a reason; a full day on the demo runs in Brain 3 without Brain 2's panel or TUI, recorded as a Playwright video; docs/reports/phase-3.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md and the design docs. Rows change only in domain methods that record their Event (C-06). Every action is a command in the catalog, with HTML and JSON (ADR-0002). Presence and autonomy follow ADR-0003. A UI task builds the version picked in the clickable prototype (docs/prototipo/, P-01) and waits while its screen has no pick. Every UI PR carries Playwright evidence as A-17 reduces it: desktop light plus mobile for each changed screen, captured once after the review approves; a PR with no UI carries a terminal transcript. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo only.
boundaries: P3-01 to P3-16. The CLI and MCP clients belong to Phase 4.
stop when: every task is merged and ticked, and the report is merged; or every remaining task waits for an owner letter. In that case, list them in PT-BR with links.
```

### Phase 4: Agents

```text
/goal Complete Phase 4 of Brain 3 (P4-01 to P4-15) exactly as docs/plan/phases/phase-4-agents.md defines it, working by docs/MASTER-PROMPT.md.
verify: the phase's Exit is shown with real output: a real agent processes the demo inbox through MCP (or the CLI), and only those, audio and video included, transcribed by the agent with its own tools; Auto-sync runs end to end, restricted, and also with no agent; the source extensions (slack, jira, granola, google reads) pass with the extension on and off; the extension matrix (P4-14) is green on macOS, Linux and Windows with WSL2; docs/reports/phase-4.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/03 and spec/07. Tests use the fake agent runner and VCR cassettes, with no real network (WebMock always on). Restricted agent runs never pass vendor bypass flags. Brain holds no Google client, token or key (ADR-0007). Brain never transcribes media: the agent does (G-11). Agent text is untrusted: escape it and never mark it html_safe. CLI and log readers strip ANSI and ESC sequences. Official extensions use the public API only. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo only, and never the owner's real agent sessions or data.
boundaries: P4-01 to P4-15.
stop when: every task is merged and ticked, and the report is merged; or an OWNER item blocks every remaining task. In that case, say in PT-BR what he must do.
```

### Phase 5: Memory

```text
/goal Complete Phase 5 of Brain 3 (P5-01 to P5-11) exactly as docs/plan/phases/phase-5-memory.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/05-memory.md.
verify: the phase's Exit is shown with real output: on a clean machine, choosing local memory in the wizard reaches "memória pronta" with no terminal; recall answers from the UI, the tools and the coding agents' hook, each part labelled by leg, with "não consta" when nothing grounds an answer; the decider (P5-08) decides duplicate merges locally on MLX on Apple Silicon and through a hosted provider on Linux and WSL2, and without a decider the merges are proposals; the eval is green; hindsight's suite passes with the extension on and off; docs/reports/phase-5.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md and spec/05. Tests never need Hindsight: they use recorded fixtures. Live memory work uses bin/memory-dev only (Compose project brain-dev, on loopback, at a free port). Never use, stop or kill the owner's Hindsight containers. LM Studio on port 1234 serves embeddings for development only: never stop it, and never load or unload its models. Hosted providers go through Outbound and require https; choosing a cloud memory provider is the consent, with no typed "ok" (P-10; the hosted decider keeps its typed consent); switching providers clears the previous vendor's key. Decider models and packages are pinned (never floating branches, runtime installs or trust_remote_code), and keys never pass through argv. Inventing memory is the one unforgivable error. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo only.
boundaries: P5-01 to P5-11.
stop when: every task is merged and ticked, and the report is merged; or an OWNER item blocks every remaining task. In that case, say in PT-BR what he must do.
```

### Phase 6: Doors

```text
/goal Complete Phase 6 of Brain 3 (P6-01 to P6-09) exactly as docs/plan/phases/phase-6-doors.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/06-doors.md.
verify: the phase's Exit is shown with real output: every door works on the demo against fakes; each door is approved on the exact payload, logged in the egress register, and undoable or marked irreversible with a reason; the privacy suite is complete (with every door closed and memory local, zero outside requests); a manual run against the owner's real accounts is recorded, with counts only and no data; docs/reports/phase-6.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/06 and ADR-0007. Every Google read and write goes through the agent's own connector, one approved door run at a time, with only that door's tools allowed; Brain holds no Google credential. Auto-sync never approves, sends, publishes or writes the calendar (D-10), except focus's declared remove_closed: the future, marked blocks of closed tasks, each with an undo (P-11), and the missing folders of open opportunities, only under his standing yes (Q-123). Every door starts off. The P0-07 report sets each door's tools and its fallback. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo only.
boundaries: P6-01 to P6-09.
stop when: every task is merged and ticked, and the report is merged; or his manual door run is the only work left. (P6-07, the feedback door, was dropped by P-07 on 2026-12-15: skip it.) In that case, tell him in PT-BR exactly what to do.
```

### Phase 7: Declarative extensions, the agent kit, the store and the catalog

```text
/goal Complete Phase 7 of Brain 3 (P7-01 to P7-07) exactly as docs/plan/phases/phase-7-store-and-catalog.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/11-extensions.md.
verify: the phase's Exit is shown with real output: the P7-07 end to end passes on macOS, Linux and Windows with WSL2 (an agent writes a declarative extension, validates it, previews it on the demo, installs it locally, and publishes it to the catalog, where it merges with no human); every hard rule has a malicious fixture that is refused; reports runs as the first declarative extension; docs/reports/phase-7.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/11 and ADR-0010. Distributed extensions are declarative only: no executable code, a pinned commit and digest, no real data, and no network except declared https hosts after typed consent. There is no approval flow: the hard rules decide. The catalog's validation job runs with no secrets. The store screen (P7-06) waits for the owner's letter. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo only.
boundaries: P7-01 to P7-07.
stop when: every task is merged and ticked, and the report is merged; or an OWNER item blocks every remaining task: his letter for the store (P7-06). The public repo BVLCQ/brain-extensions and its merge workflow (P7-05) are the build driver's to create, on his word of 2026-12-28 (N-04). In that case, tell him in PT-BR exactly what to do.
```

### Phase 8: Install, setup and operations

```text
/goal Complete Phase 8 of Brain 3 (P8-01 to P8-19) exactly as docs/plan/phases/phase-8-install.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/08-install-and-operations.md.
verify: the phase's Exit is shown with real output: the clean-install CI is green on Ubuntu arm64, macOS and Windows with WSL2 (Q-11); the installer, the icon and brain open work on all three; the installable app (PWA, Q-12) installs and opens signed in, proved per browser (Safari, Chrome, Edge), and Firefox says plainly that it cannot install; the 11-step wizard (P-09), including "O que você quer usar" and "Instalar como app", passes a system test per step; updates switch back by themselves on failure; developer mode's native local extensions keep their state across an update and come back on, and one that fails stays off with its error; Health fixes what it finds; docs/reports/phase-8.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/08 and ADR-0008. The installer uses no sudo, asks no question of Brain's own, is idempotent, logs every step and never fails anonymously (B-06). There is no Electron and no native shell (Q-12). Windows goes through WSL2 only (Q-11). No screen shows a command line (L-07). The wizard follows the wireframe (docs/mockups/wireframe/, column I); each step builds the version picked in the clickable prototype (docs/prototipo/, P-01) and waits while it has no pick. Never touch the installed Brain on 8790 or Brain 2 on 8787. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo only.
boundaries: P8-01 to P8-19.
stop when: every task is merged and ticked, and the report is merged; or P8-09 is the only work left. P8-09 is the owner installing on a second, clean machine as a newcomer would, with no Homebrew and no agent help. In that case, tell him in PT-BR how to run it and what to record.
```

### Phase 9: Import and switch

```text
/goal Complete Phase 9 of Brain 3 (P9-01 to P9-05) exactly as docs/plan/phases/phase-9-import-switch.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/09-import-from-v2.md.
verify: the phase's Exit is shown with real output: the import works from the app (the brain2_import extension) on the demo and on the oracle seeds; settings and secrets import, with values never shown or logged; the switch and the way back are proven on a demo Brain 2; P9-04 records only counts and pass or fail; docs/reports/phase-9.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md and spec/09. Brain 2 is never modified, and its folder stays the archive and the way back. Never read, copy or commit the owner's real data: every run you make uses the demo or the oracle seeds. Brain 3 ships complete (N-13). One PR per scope, at most four in flight (A-16), and the pipeline merges.
boundaries: P9-01 to P9-05.
stop when: every task is merged and ticked, and the report is merged; or P9-04 is the only work left. P9-04 is the owner importing his real instance on his main machine, reading the check report, using Brain 3 daily while Brain 2 stays untouched, then switching. In that case, tell him in PT-BR how to do it and what to send back (counts only).
```

### Phase 10: Close (3.0)

```text
/goal Complete Phase 10 of Brain 3 (P10-01 to P10-06) exactly as docs/plan/phases/phase-10-close.md defines it, working by docs/MASTER-PROMPT.md, and prove 3.0's definition of done in docs/plan/roadmap.md.
verify: hardening, the accessibility pass, the user guide and performance at the owner's scale (on the generated scale fixture, never his data) are each shown with real output; every row of the Brain 2 maps in docs/reference/v2/ has a shipped destination or a drop that cites its ruling; every invariant has its passing test; nothing in the plan is left undone or deferred (N-13); docs/reports/3.0.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md and STYLE.md. One PR per scope, at most four in flight (A-16), and the pipeline merges. Use the bakery demo or the generated scale fixture only.
boundaries: P10-01 to P10-06.
stop when: every task is merged and ticked, and docs/reports/3.0.md is merged; or P10-05 is the only work left. P10-05 is the owner retiring Brain 2 locally: its units stay stopped, its folder is archived, and it stays installable for a period he sets. He also closes the Brain 2 issues that Brain 3 resolved. In that case, tell him in PT-BR what to do.
```

## 9. Your first hour

1. Read §2, items 1–8.
2. Clone the reference apps ([`engineering/sota.md`](engineering/sota.md)) and Brain 2, read-only (§2).
3. Build Brain 2's demo with `./brain demo --dir /tmp/brain2-demo --open` and click through every page, so you know
   the product you are porting. The demo is fictional. Never open a real instance.
4. Find the earliest phase whose report in `docs/reports/` is missing or lists open work, open its phase file in
   [`plan/phases/`](plan/phases/), and send that phase's goal from §8. (Phase 0's report is merged; P0-09's open items
   do not block Phase 1.)
