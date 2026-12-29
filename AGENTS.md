# Brain — Development Guide

Brain ("Segundo Cérebro") is a personal second brain for professional work. It runs on its owner's computer, keeps
tasks, decisions, goals, a portfolio and the source documents behind them, and lets the owner's coding agents act
through a CLI and MCP. [`docs/product/brain.md`](docs/product/brain.md) explains what it is and why.

**Status: being built.** This repository holds Brain 3, a Rails rebuild of Brain 2. Brain 2 is a Python CLI in its
own repository; it is the behavioural oracle, not this codebase. The building agent starts at
[`docs/MASTER-PROMPT.md`](docs/MASTER-PROMPT.md) and follows [`docs/plan/`](docs/plan/README.md).

Until Phase 0 lands, the repository holds only documentation. Each command below is created by the first task that
needs it, and that task must keep the name:

- most come from P0-01 and P0-02;
- `demo:reset` comes from P1-19;
- `/dev/session` comes from P2-02;
- `bin/memory-dev` comes from P5-01.

This file guides agents that **build** Brain. Agents that **use** Brain read the contract the running app serves
(`brain://contract` over MCP, and `brain skill install`).

These instructions are defaults with reasons, not law. When the code in front of you disagrees, take the better path
and flag the conflict. Invariants (data loss, security, secrets, owner data, CI gates) are surfaced, never
overridden. **The owner's rulings in [`docs/product/decisions.md`](docs/product/decisions.md) win every conflict.**
Attack your own diff before calling it done. Before editing or reviewing code, read [`STYLE.md`](STYLE.md) and
[`docs/engineering/review-pitfalls.md`](docs/engineering/review-pitfalls.md), the bugs reviews keep finding.

Reference material:

| Path | What it holds |
|---|---|
| `docs/MASTER-PROMPT.md` | where the building agent starts |
| `docs/product/decisions.md` | the owner's rulings (law) |
| `docs/product/brain.md` | what Brain is, and the glossary |
| `docs/spec/01…11` | the functional spec, one file per area (11 is extensions) |
| `docs/design/ui-style.md`, `docs/design/keyboard.md` | the visual and interaction contracts |
| `docs/adr/` | architecture decisions, append-only |
| `docs/plan/` | roadmap, the work list (`ROADMAP-TASKS.md`), phases, questions and answers, suggested Jira cards |
| `docs/engineering/` | stack, reference apps, workflow, testing, live testing |
| `docs/engineering/agent-briefs/` | the briefs the driver hands to builder, reviewer and evidence subagents (A-17) |
| `docs/engineering/driver-runs.md` | the build driver as a harness session the owner opens (nothing automatic), its lock, and how to start it (A-19) |
| `docs/reference/v2/` | maps of Brain 2: events, commands, forms, modules, tests, defects |
| `docs/mockups/` | navigable layout mockups (direction A is the chosen one) |

## Stack

- Ruby 4.0 · Rails 8.1 (omakase)
- SQLite in WAL mode (primary + Solid Queue + Solid Cache + Solid Cable)
- Hotwire (Turbo + Stimulus) + importmap, **no Node in the app**
- Tailwind v4 + daisyUI 5 (vendored, compiled by the `tailwindcss-ruby` binary)
- Solid Queue inside Puma
- Active Storage (local disk)
- jbuilder
- the `mcp` gem (Streamable HTTP at `/mcp`)
- Hindsight 1.3 in a container (memory), with embeddings from LM Studio's headless runtime (`llmster`) serving
  `bge-m3`
- Minitest + fixtures, Selenium system tests, Playwright for live evidence (dev only)
- RuboCop (Omakase), Brakeman, bundler-audit, importmap audit, gitleaks
- mise for runtimes
- CI: Forgejo Actions on the owner's local delivery pipeline for every PR gate, plus GitHub Actions on the public
  mirror for the post-merge macOS and release jobs (A-12).

Versions and the reason for each: [`docs/engineering/stack.md`](docs/engineering/stack.md).

## Commands

- Setup: `bin/setup` (bundle, `db:prepare`, demo data, git hooks)
- Development server: `bin/dev` (web on `127.0.0.1:3000` with Solid Queue in Puma, plus the Tailwind watcher)
- Tests:
  - all: `bin/rails test`
  - one: `bin/rails test test/path/to_test.rb:LINE`
  - system: `bin/rails test:system`
- The whole gate, as CI runs it: `bin/ci` (steps in `config/ci.rb`). A developer may run it by hand; a build lane
  does not, since Forgejo CI runs it on every PR (A-20)
- Lint with auto-fix: `bin/rubocop -A`
- Security: `bin/brakeman --no-pager` · `bin/bundler-audit` · `bin/importmap audit` · `bin/gitleaks-audit`
- Owner-data gate: `script/data-gate` (on the diff) · `script/data-gate --all` (on the tree)
- Docs pins: `script/check_agents_docs`
- Demo data: `bin/rails demo:reset` (the bakery; idempotent)
- Is the server up? `curl -fsS http://127.0.0.1:3000/up`. Runtime versions: `mise ls`.
- Live evidence: `script/evidence/capture <scenario.json>` · `script/evidence/upload <pr> <files…>`

## Environment

- **Runtimes come from mise** (`mise.toml` pins Ruby). Non-interactive and background shells need
  `export PATH="$HOME/.local/share/mise/shims:$PATH"` before `bin/rails`.
- **Databases are SQLite, one set per checkout**, in the repository's `storage/`, with the bakery demo. In a fresh
  worktree, run `bin/rails db:prepare` **and** `bin/rails tailwindcss:build` once. `app/assets/builds` is per
  checkout, and without the build, pages render unstyled.
- **Remotes.** `origin` is Brain's repository on the owner's private Forgejo, where issues, PRs and evidence live.
  `github.com/BVLCQ/Brain` (public) is the one-way mirror of `main` and the tags, and the public issue intake
  ([ADR-0009](docs/adr/0009-delivery-through-the-local-pipeline.md)). Nothing is pushed to the mirror by hand: the
  platform's host deployer does, behind the data gate (Q-24 B).
- **Ports and the owner's services:**

  | Port or service | What it is | Rule |
  |---|---|---|
  | 3000 | the main development server | yours |
  | 3001 / 3002 | evidence servers, base and head ([`docs/engineering/live-testing.md`](docs/engineering/live-testing.md)) | yours |
  | 8790 | the owner's **installed** Brain 3, with real data | never use, stop or kill |
  | 8840, or the next free one | the installed Brain's port for the owner's phone (ADR-0035); a checkout has one only with `BRAIN_PHONE_PORT` | never use, stop or kill |
  | 8105 | the AI-Builder platform's deployed Brain, the live copy of `main` the deployer serves | never use, stop or kill |
  | 8787 | Brain 2's bridge | never use, stop or kill |
  | 1234 | the machine's LM Studio server | embeddings for development only; never stop it, and never load or unload its models |
  | Brain 2's or the installed Brain's Hindsight containers | the owner's memory | never use, stop or kill |
  | the delivery platform: Forgejo, the runners, Dokku, the Hermes reviewer, merge and watchdog jobs | the owner's machinery | never stop, restart or reconfigure; P0-09 adds Brain the way its runbook says |

- **Never read the owner's data.** The installed app keeps it in its data directory
  (`~/Library/Application Support/Brain/`, or `~/.local/share/brain/`), and Brain 2 keeps it in its `vault/`. A
  checkout never points at either. For realistic volume, use the generated scale fixture.
- **Memory in development.** Tests never need Hindsight; they use recorded fixtures. For live memory work,
  `bin/memory-dev` starts a Hindsight under its own Compose project (`brain-dev`), bound to loopback on a free port
  that is neither Brain 2's nor the installed Brain's, with embeddings from the machine's LM Studio server.

## Development workflow

The full guide is [`docs/engineering/workflow.md`](docs/engineering/workflow.md).

- **Run the test files you write or change, and nothing else** (A-20). Forgejo CI runs everything, once, on the PR: no
  area, no `test/static`, no second time zone in the lane. A red in CI is read and fixed like any other finding.
- **Plan first.** Read the ruling in `decisions.md`, the spec section, and the plan task (`docs/plan/phases/`). Then
  write the plan: the business flow, files to touch, migrations, and test strategy.
- **Reference apps first.** For any non-trivial feature, search the reference apps for the comparable pattern before
  building, and match its level ([`docs/engineering/sota.md`](docs/engineering/sota.md)). The people who build those
  apps are the bar for our pull requests, in code style and in architecture.
- **Before calling work done:**
  1. Review your own diff. Write findings as `file:line`, the harm, and the minimal fix. Fix the blockers and review
     again. Run the three probes every pre-review runs (`review-pitfalls.md` 60–62): the callers of every changed
     method, with nil and omitted; the case of every path or basename a refusal compares; the ADR or ruling lines
     the change touches, quoted in the PR body.
  2. For a UI change, commit the evidence scenario (`test/evidence/<task-id>.json`); the driver captures it after the
     review approves (below).
- **Scope.** Never change things outside the task's scope without flagging it first.
- **Servers.** Start or restart only the exact process and port you verified. Never do broad process kills, and
  never disturb a server you did not start.
- **Git discipline.**
  - One workstream is one branch and one worktree, under `.worktrees/`.
  - Commit trailers are provenance: `Task: P2-07` when the commit implements a plan task, `Trivial: <reason>`
    otherwise.
  - The enforced coupling is a hook: a change in behaviour (`app/`, `lib/`, `config/`, `db/`) needs a docs change in
    the same PR. That is the spec section it implements, or the task's checklist, a file of its own in
    `docs/plan/checklists/` (`P2-15.md`), linked from the task's row.
  - Blocked by a hook? Fix the root cause. Never `--no-verify`, and never `--force`.
- **The work list and scopes (A-14, amended 2026-12-19).** Every plan task is a row of the "Tarefas" table in
  [`docs/plan/ROADMAP-TASKS.md`](docs/plan/ROADMAP-TASKS.md), done when `main` has a commit with its `Task:` trailer
  (a split task's open part has its own row and trailer, `Task: P4-08d`). Its checklist carries the options table,
  four options and a recommendation, or its row cites the ruling that decides; a lane creates the checklist
  (`docs/plan/checklists/<id>.md`) before it builds, when the task has none. Forgejo issues are for bugs, exact
  changes the owner describes, and discussion. Tasks ship batched by scope, one PR per scope and one commit per task:
  - a migration or data-model change ships alone;
  - a UI task builds the version the owner picked for its screen in the clickable prototype
    ([`docs/prototipo/`](docs/prototipo/README.md), P-01); until that screen has a pick, the task waits and you work on
    tasks that do not;
  - at most four PRs are in flight (A-16, amended 2026-12-22); migration-only PRs do not count toward that cap (A-18); a lane runs
    the test files it wrote or changed before pushing, and Forgejo's CI runs everything else, once (A-20);
  - at most about five Opus agents at once in total, counting lanes, reviewers and fixers (A-17), and a task too big
    for one reviewable PR is split before its lane starts;
  - before opening its PR, a lane runs a pre-review of its own diff against
    [`docs/engineering/review-pitfalls.md`](docs/engineering/review-pitfalls.md);
  - you own git, and your children never commit or push.
- **Pull requests and merging (M-04).** Every change ships as a PR with its testing evidence attached.
  1. **One review, one fix** (A-20). The review and CI read the same head at the same time; one fix round answers both,
     in one push. The fixed head has no second review.
  2. The merge check merges once the reviewer, CI and the data gate are green on the current head, no owner comment
     is unanswered, there is no `hold` label, and `main` is green.
  3. Never merge by hand. The one exception is the PR that only repairs a red `main` (Q-122, ADR-0009 §3).
  - The owner's approval is **not** needed to merge.
- **Jira (A-03).** Every plan task maps to a suggested card in [`docs/plan/jira-cards.md`](docs/plan/jira-cards.md).
  The owner creates the cards; agents only suggest them. When a card key exists, put it in the PR body.
- **Questions.** A question for the owner goes in [`docs/plan/QUESTIONS.md`](docs/plan/QUESTIONS.md), with the options
  and a recommendation, and the work continues on the recommended default. Never reopen a ruling. An interpretation
  becomes an ADR.

## Testing

Offline tests and live browser testing are both mandatory, and the PR carries the evidence. The full guides are
[`docs/engineering/testing.md`](docs/engineering/testing.md) and
[`docs/engineering/live-testing.md`](docs/engineering/live-testing.md).

### Offline

- Minitest with fixtures, Rails built-ins only. Prefer existing fixtures over creating records in code.
- Test names start with a verb, never "should": `test "closes the task with evidence"`.
- System tests assert DOM structure (selectors, visible content), never just a 200. CI runs them
  in four processes (A-20), so a test never counts on another's page, file or window.
- Cover the paths: conditions, boundaries (empty, max, invalid, unicode including U+2028, U+2029 and U+0085), exceptions, and **every presence**: owner,
  agent, agent relaying the owner, and unattended.
- No real network: WebMock is always on, and VCR cassettes stand in for providers. Google doors use a fake agent
  runner, because Brain never calls Google.
- The static suite (`test/static/`) holds the invariants below as tests: one writer, no command strings in the UI,
  outbound only, no colour literals, the closed type scale, referenced `b-*` selectors, keys equal controls, and catalog
  parity.

### Live browser testing (Playwright)

Real-browser evidence for every change that touches what a person sees or does, captured **locally**:

- **Servers.** Run `bin/rails server -p 3002` (head) from the PR's own worktree under `.worktrees/`. A base server on
  3001 is needed only when a comparison is wanted (A-17).
  - Check the ports first: `lsof -nP -iTCP:3001 -iTCP:3002 -sTCP:LISTEN`. If they are taken, use free adjacent ports
    (3201/3202).
  - Never kill a server you did not start. Never use 8790 or 8787.
- **Signing in.** Use the development-only route (`/dev/session`), which only exists in development and test.
- **The flow.** Exercise the changed flow with real assertions (page text, URL). Evidence is reduced for this phase
  (A-17) and captured **once, after the review approves**, by a lighter agent:
  - **desktop 1440×900 in the light theme, plus mobile 390×844**, for each screen the PR changes;
  - the **dark theme** only when colours or the theme change;
  - a **recording** only for multi-step flows (drag, undo, a gate dialog sequence);
  - **no "before" capture** from a base server, and a fix round recaptures only the screens it changed;
  - a PR with no UI carries a terminal transcript.
- **Upload.** `script/evidence/upload <pr> <files…>` attaches the evidence to the Forgejo PR, and prints the Markdown
  for the PR body. The body has these sections: Summary, Change guide, Verification (with real output), UI evidence
  table, video, and the scope table.

### Canonical test data (fictional, reused forever)

Brain is single-user. The demo is the bakery **"Forno & Farinha"**:

- the owner `voce` ("Você (demo)", sócio-padeiro);
- `marina-demo` (sócia, chef de confeitaria);
- `heitor-demo` (padeiro-chefe);
- `sonia-demo` (contadora externa);
- `caio-demo` (empreiteiro da reforma, externo);
- three goals with projects and deliverables, a portfolio, decisions, wins, open review items and processed originals.

`bin/rails demo:reset` builds it idempotently in any worktree that will serve traffic (SQLite is per checkout). Test
fixtures are the same cast. **Every example, fixture, screenshot, issue and PR uses the demo. Never real people,
companies or the owner's data** (A-07). Write people as their `-demo` slugs, never as bare first names: only the
declared fictional cast above is exempt from the data gate, so appending `-demo` to any real name or value never
hides it.

Stable assertion strings: page titles fall back to "Brain", and the nav labels come from `lib/nav.rb` (`Início`,
`Tarefas`, `Revisão`, `Planejamento`, `Portfólio`, `Documentos`, `Pessoas`).

## Code style

- The full reference is [`STYLE.md`](STYLE.md). Read it before editing or reviewing code. RuboCop (Omakase)
  decides formatting.
- **Vanilla first.** No external vendor, service or gem when Rails or the platform already does the job:
  - Redis → Solid Cache, Queue and Cable;
  - Devise → a one-user session;
  - Sidekiq → Solid Queue;
  - a JS build → importmap.

  Every new dependency must justify why the built-in path is not enough, in the PR.
- **PT-BR only in the product** (B-11). Every user-facing string lives in `config/locales/pt-BR.yml`. Code
  identifiers, comments and commit messages are in English.
- Hotwire (Turbo + Stimulus) for interactions. Tailwind v4 + daisyUI 5 for styling
  ([`docs/design/ui-style.md`](docs/design/ui-style.md)).

## Guardrails (domain invariants)

- **The owner's rulings win** ([`docs/product/decisions.md`](docs/product/decisions.md)). Never reopen one.
  Interpretations become ADRs the owner can overrule.
- **No owner data in this repository** (A-07). The bakery demo only. `script/data-gate` runs in the pre-push hook and
  in CI, with a private term list that never enters the repository. Passing the scan does not replace reading the
  diff. The one exception is the copyright line in `LICENSE` (Q-04), which the gate allows there only.
- **One writer** (C-06, [ADR-0001](docs/adr/0001-active-record-is-the-truth.md)). Rows change only in domain methods
  that record their `Event` in the same transaction. Events are immutable.
- **The model computes** progress, health, lateness, ICE, hours, codes and the focus schedule. These are never input,
  and never the LLM's.
- **Provenance on every fact.** An agent fact needs a source. "Não consta" is a valid answer, and inventing memory is
  the one unforgivable error.
- **Presence and autonomy** ([ADR-0003](docs/adr/0003-autonomy-approvals-and-undo.md)):
  - Auto-sync never approves, sends, publishes or writes the calendar, except two declared actions, each listed in the
    activity drawer with an undo: it removes the future, marked focus blocks of closed tasks (P-11), and it makes the
    missing folders of open opportunities on his Drive, only under one standing yes he gave in person and can take back
    at any time (D-10, Q-123);
  - doors are approved item by item, on the exact payload;
  - every action has an undo, or is marked irreversible with a reason.
- **Outbound only.** No connection to a non-loopback host outside `Outbound`. Remote `base_url` settings require
  `https` (`http` only on loopback or private local networks), and switching memory providers clears the previous
  vendor's key. A new flow of the owner's data to a third party is called out in the PR.
- **No Google sign-in** ([ADR-0007](docs/adr/0007-google-through-the-agents-connector.md)). Brain holds no Google
  client, token or key. Every Google read and write goes through the agent's own connector, one approved door run at
  a time, with only that door's tools allowed. Restricted agent runs never pass vendor bypass flags.
- **Agent text is untrusted.** It is escaped and never `html_safe`; malformed code spans fall back to plain text.
  Titles and statuses come from the data, and CLI/log readers strip ANSI/ESC control sequences.
- **No command strings on screen** (L-07).
- **Mouse-first, keyboard-complete** (E-01, E-02). Every key presses a visible control, and every control that acts
  has a key ([`docs/design/keyboard.md`](docs/design/keyboard.md)).
- **daisyUI first, tokens only.** Raw colours live only in `app/assets/tailwind/themes.css`. The type scale is closed,
  at seven sizes.
- **Single-source nav.** `lib/nav.rb` is the one nav registry: the Core's entries plus those extensions register. It
  renders the sidebar and the mobile drawer.
- **Extensions use the public API only** (N-02, [spec/11](docs/spec/11-extensions.md)). An official extension never
  reaches into the Core's internals, a static test enforces it, and every official extension works on macOS, Linux
  and Windows (N-10).
- **One editor per fact.** Each fact (profile, shifts, a provider key, a source) has exactly one editing surface.
- **The evidence rule.** No new abstraction, component or gem without three real uses. The moment a third
  repetition appears, extract it.
- **Migrations.** Foreign keys and indexes on every reference, `null: false` where owned, reversible, with
  `db/schema.rb` committed.
- **Secrets.** `config/master.key`, credentials, `.env` files and any data directory are never read, printed,
  passed as CLI flags, handed wholesale to containers, or committed.
- **Pinned literals.** A value restated in the docs (a port, a version, a server name) must match the file that
  defines it. `script/check_agents_docs` checks the pins, as Fizzy's script of the same name does.

## Reference apps (SOTA)

Fizzy, Once Campfire and Writebook, all by 37signals, are the bar for structure, Rails style and Hotwire. Local
clones go in `~/Github/oss/`. [`docs/engineering/sota.md`](docs/engineering/sota.md) lists the clone commands, which
Brain feature maps to which reference file, and what Brain does differently. When a reference shaped the approach,
cite its repository and file in the PR body.

## Project layout

```
AGENTS.md · STYLE.md · README.md · LICENSE · CLAUDE.md (imports AGENTS.md)
app/models/                  the domain: models, concerns (Task::Closeable, Eventable…), POROs
app/controllers/             thin; HTML + JSON on every action (the command layer)
app/views/                   ERB + Turbo; jbuilder for JSON
app/javascript/controllers/  hotkey · navigable_list · dialog · jump · keycaps · live_job · theme · …
app/assets/tailwind/         application.css (entry) · themes.css (ONLY raw colours) · tokens.css · brain.css (b-*)
app/mcp/                     MCP server, tool groups, prompts (skills)
extensions/                  official extensions (Rails engines), one folder each (spec/11)
samples/                     a declarative extension for the demo of a checkout alone (Q-53)
app/jobs/                    shallow jobs (_later / _now)
lib/nav.rb                   THE nav single source
lib/brain/                   launcher, platform helpers, CLI client
bin/brain                    the CLI
config/ci.rb                 the bin/ci steps
config/recurring.yml         the schedule (read by Rotina and Saúde)
script/                      install · data-gate · check_agents_docs · evidence/ · hooks/
test/                        models · controllers · integration · cli · mcp · system · import · privacy · static
vendor/daisyui/              daisyui.mjs + daisyui-theme.mjs (pinned)
docs/                        MASTER-PROMPT · product · spec · design · adr · plan · engineering · reference · mockups · reports
```
