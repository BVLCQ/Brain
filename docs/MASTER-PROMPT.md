# Master prompt: build Brain 3

**For:** Hermes, running Claude Opus 5.5 at high effort, as a coding agent with a terminal. It starts in a fresh
session with no memory of how this plan was made, and may run at any time of day.

**How to start:** open a Hermes session whose working directory is a clone of `github.com/BVLCQ/Brain`, then paste
this file as the first message. §8 explains how to keep the session on course with `/goal`.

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
and undoable **doors**: focus blocks in the calendar, exports, backups, opportunity one-pagers and feedback issues.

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
| 11 | [`mockups/`](mockups/README.md) | the layout direction (A, Cockpit). Read its status block: some elements must not be built |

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
   - Auto-sync never approves, sends, publishes or writes the calendar.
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

- **Where the work lives.** Brain is moving to the owner's local delivery pipeline (A-11 … A-15,
  [ADR-0009](adr/0009-delivery-through-the-local-pipeline.md)). Until P0-09 merges, the work stays on GitHub, one task
  per PR, under M-04's transition rule (Bugbot). P0-09 starts as soon as the platform passes its own acceptance.
- **Unit of work** (A-14). Every task is an issue, with its options table. Tasks ship **batched by scope**: one
  worktree, one branch and one PR per scope, with one commit per task in dependency order. The PR title starts with
  its task IDs.
  - A task with a migration or a data-model change is a scope of its own.
  - A UI task first gets four variations on its issue ([`engineering/live-testing.md`](engineering/live-testing.md)
    §9) and waits for the owner's letter; a page ported from mockup direction A is already picked (E-08).
  - At most two PRs are in flight. You own git: your children never commit, push, open PRs or run the suites.
- **Plan first.** For each task, read the ruling, the spec section, the Brain 2 module and its tests, and the
  comparable code in the reference apps ([`engineering/sota.md`](engineering/sota.md)). List the rules with
  `file:line` in the PR description. Then write the tests, then the code.
- **Port the behaviour, not the lines.** Keep the PT-BR messages identical unless they mention a command line. Port
  the test cases of Brain 2's tests, not their mechanics.
- **A task is done when all of these hold:**
  - its "Done when" checks pass, each by a named command, with the real output in the PR;
  - `bin/ci` is green;
  - UI changes carry live evidence (both viewports; both themes);
  - the phase file is ticked;
  - the reference-map rows it implements are marked;
  - the PR body has every section of workflow.md §6.
- **Merge rule (M-04).**
  - **On the pipeline:** the Hermes reviewer reviews each new head, and its fixer applies clear findings. You answer
    the rest. The merge check merges once the reviewer, CI and the data gate are green on the head, no owner comment is
    unanswered, there is no `hold`, and `main` is green. **You never merge by hand.**
  - **Until P0-09:** Cursor Bugbot reviews the current head, and you merge when it is satisfied and CI is green, or on
    green CI when it is out of credits, saying so.
  - **Either way,** the owner's approval is not needed. Never force-push, and never skip hooks.
- **Mockups.**
  - For a ported page, start from the mockups (direction A).
  - For a new flow with no mockup, build it to ui-style.md and keyboard.md, capture the evidence, and flag it for the
    owner in the phase report. Do not wait.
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
| **6 Doors** | Foco, exports, goal exports, backup and restore, one-pagers, feedback | 5 |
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

**Unverified until Phase 0:**

- that Ruby and its gems install with no compiler on a clean macOS and Linux;
- that the container runtime installs without a terminal;
- which agents can run restricted when nobody is present;
- the Hindsight version behind the pinned digest, and LM Studio's unattended install;
- what each agent's Google connector can write (P0-07, [ADR-0007](adr/0007-google-through-the-agents-connector.md)).

## 7. Definition of done for 3.0

See [`plan/roadmap.md`](plan/roadmap.md) § "Definition of done for Brain 3.0". In one line: every Brain 2 map row is
resolved; every invariant has its test; user 2 installs alone; user 1 runs on Brain 3 and can go back; no command line
on any screen; no owner data anywhere.

## 8. Running this in Hermes

Use one standing goal per phase, in phase order, with a completion contract and, once it exists, the `bin/ci` quality
gate. See the Hermes docs, "Persistent Goals". The ready-to-paste goal for each phase is in
[`plan/goals.md`](plan/goals.md).

```text
/goal draft Complete Phase N of Brain 3 exactly as docs/plan/phases/phase-N-*.md defines it, working by docs/MASTER-PROMPT.md: every task merged under the M-04 rule, its "Done when" checks shown with real output, and docs/reports/phase-N.md written. Stop and ask when an OWNER task blocks every remaining task.
/goal gate add bin/ci
```

- **Phase 0:** add the `bin/ci` gate only after P0-01 merges. Before then the command does not exist, and a failing
  gate pauses the goal.
- **Turn budget:** a goal runs 20 continuation turns by default (`goals.max_turns`), too few for a phase: set
  `hermes config set goals.max_turns 300` once. When it pauses at the budget, `/goal resume` continues.
- **One builder session.** It forms the scopes and owns git. On the pipeline it never merges, and it answers the
  owner's PR comments and the reviewer's findings. Don't split the work into Kanban cards: the parent owns git and two
  PRs at most are in flight (A-14).
- **The owner's messages always come first.** If he redirects you, follow him and update the goal.

## 9. Your first hour

1. Read §2, items 1–8.
2. Clone the reference apps ([`engineering/sota.md`](engineering/sota.md)) and Brain 2, read-only (§2).
3. Build Brain 2's demo with `./brain demo --dir /tmp/brain2-demo --open` and click through every page, so you know
   the product you are porting. The demo is fictional. Never open a real instance.
4. Open [`plan/phases/phase-0-foundations.md`](plan/phases/phase-0-foundations.md) and start P0-01.
