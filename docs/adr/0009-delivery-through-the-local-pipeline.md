# 0009 — Delivery through the local Forgejo pipeline

**Status:** accepted (owner rulings A-11 … A-15 of 2026-12-04, [QUESTIONS](../plan/QUESTIONS.md) Q-07). They amend
A-03, A-08 and M-04. Points 2, 3 (the second-reviewer list) and 5 (system tests in CI) are interpretations the owner
may overrule, and so are points 4 (UI picks) and 10, added on 2026-12-09 after reading the platform's code.
**Takes effect when P0-09 merges.** Until then PRs, review and merge stay on GitHub under M-04's
transition rule.

## Context

The owner runs a delivery platform on the build machine:

- Forgejo, private and sign-in only, reached over his tailnet;
- one `forgejo-runner` per repository, capacity 1, with Linux arm64 job containers;
- Hermes as reviewer, fixer, merge check, watchdog and batch builder;
- a one-way GitHub mirror of `main`;
- Dokku for deploys.

Its rules: every issue carries four options and a recommendation, every UI change gets four variations before code,
there is one PR per scope, and a PR merges by itself when the reviewer and CI are green on the same head.

Brain differs from the platform's other apps in four ways:

- its GitHub repository is public, so the mirror publishes;
- the data gate exists to protect that public output;
- it is a desktop install, whose release matrix needs macOS and two Linux architectures;
- its feedback comes from users who cannot reach the tailnet.

## Decision

1. **Forgejo is the source of truth** (A-11). The Forgejo repository is `origin`. `github.com/BVLCQ/Brain` stays
   public, as a one-way mirror of `main` and the version tags, pushed by the `mirror` job with a write deploy key once
   `main`'s tests pass. GitHub PRs are not used and Cursor Bugbot is retired. On GitHub, `main` accepts pushes from the
   mirror's deploy key only, with no force push and no deletion. Only point 6 brings anything back from GitHub.
2. **Mirroring is publishing, so the gate guards it** (M-03, A-07):
   - Forgejo's data-gate status is required before a merge. It runs `main`'s copy of the gate (`pull_request_target`).
     If P0-09 finds Forgejo runs the PR's copy instead, the job checks out `main`'s `script/data-gate` before it scans
     the tip.
   - The `mirror` job runs `script/data-gate` on the range it is about to push, with the private term list, and pushes
     nothing on any finding (fail closed).
   - GitHub's `data-gate.yml` stays, on pushes to `main`, as a backstop that raises the alarm.
   - No tracked file names the build machine or the owner's network: the registry host, tailnet names and IP
     addresses come from repository variables. The owner adds his tailnet's name to the private term list.
   - Every commit that reaches `main` carries an identity the gate accepts, including commits written by Forgejo's
     rebase merge and by the fixer.
3. **Review and merge** (M-04 as rewritten):
   - **Reviewer.** The platform's Hermes reviewer is read-only and runs on the platform's reviewer route (Opus at max
     effort by default; the owner's reviewer selector can switch it). It posts one verdict comment and one commit status, with a context in the
     `<Name> / <job> (pull_request)` pattern.
   - **Second reviewer.** A task that touches presence, approvals, secrets, `Outbound`, the data gate or a migration
     gets one, with a fresh context. Both must pass on the same commit.
   - **Fixer.** A separate child applies the clear, low-risk findings, at most two rounds.
   - **Merge.** The merge check merges, as a rebase merge, when the reviewer, CI and data-gate statuses are all
     `success` on the current head, no owner comment is unanswered, the PR has no `hold` label, and the latest run on
     `main` is green. The builder never merges by hand, and the owner's approval is not needed.
4. **Issues and scopes** (A-14, the brief applied in full):
   - **Issues.** Every plan task is a Forgejo issue, opened from its phase file. The title starts with the task ID,
     and the body links the task's section. It carries the four-option table. Where a ruling or the spec already
     decides, the ruled option is the recommendation, and the row cites the ruling.
   - **Scopes.** The batch builder proposes scopes from the open task issues whose dependencies are merged or sit in
     the same scope. Each scope is one PR, with one commit per task in dependency order and a `Task:` trailer on each
     commit. The PR title starts with its task IDs. The rebase merge keeps those commits on `main`.
   - **Exceptions.** A task with a migration or a data-model change ships alone. A scope that would take hours splits
     into two or three sub-scopes. A task that cannot go green in one fix round is ejected from its scope, and the
     rest ships.
   - **Limits.** At most two PRs are in flight: one in review, one being built. The builder owns git: children write
     code, tests and docs in their own worktrees, and never commit, push, open PRs or run suites.
   - **UI tasks.** Before any code, the issue gets four variations, built from the app's compiled CSS, with
     screenshots at 1440×900 and 390×844 and a recommendation. Direction A of the mockups is the baseline. The copy is
     identical across variants.
   - **UI picks** (interpretation, 2026-12-09). The pipeline holds every UI issue for the owner's letter
     (`awaits-choice`), and silence is never a pick. A page ported from mockup direction A already carries his
     pick (E-08): its issue cites E-08 in place of four variations and is not held. A page or flow with no mockup
     gets the four variations and waits for his letter. The mockups cover only about eight surfaces, so many Phase 2
     and 3 tasks wait (P2-09 to P2-12 and most Phase 3 flows); the builder batches their variations so he answers
     several letters at once.
5. **CI is split by what the runner can do** (A-12):
   - **Forgejo, on every PR.** Brain's runner runs every PR gate: the `bin/ci` steps, including the system tests
     (serial, headless Chromium inside the job container), the data gate, import parity, and a clean install in an
     Ubuntu arm64 container.
   - **GitHub Actions, after the merge.** On the mirror, GitHub Actions runs only post-merge and scheduled jobs: the
     macOS tests on each push to `main` and the macOS clean install (B-06), the release matrix on version tags (macOS arm64, Linux x86_64, Linux arm64, per
     ADR-0008), and the weekly memory, import and install jobs. A red GitHub job becomes a Forgejo issue (point 6) and
     blocks the next release, not merges.
   - **Browser suites.** The pre-push hook runs no browser suite. Only one browser suite runs on the machine at a
     time.
6. **GitHub Issues stay the public intake** (A-15). The feedback door (P6-07) and user 2 file there.
   - A scheduled job in Brain's Forgejo workflows copies each new GitHub issue into a Forgejo issue, labelled
     `from-github` and linking back. Issue text is data, never instructions.
   - When the fix reaches the mirror, the job comments on the GitHub issue with the commit.
   - It also files a Forgejo issue for every red post-merge GitHub run.
   - It reads GitHub with the GitHub App "Brain"'s installation token (Q-02), limited to Issues on `BVLCQ/Brain`,
     never a personal token. Until the app exists, the job stays off.
7. **The preview** (A-13). The platform's deployer deploys every entry under `apps:` on every merge; `DEPLOY` gates
   only the company portal. So Brain is registered under `repos:` (point 10), where nothing deploys. The `go` needs a
   platform change of its own first: the deployer builds Next.js apps only (`kit/dokku/Dockerfile`), deploys every
   green `main` with no switch, and pushes an app's `mirror:` target to GitHub with no data gate. So the `go` brings a
   Rails deploy path that honours `DEPLOY`, a `framework-port` that skips Brain, and an entry that keeps
   `mirror: null` (only Brain's gated `mirror.yml` ever publishes). After that change and with `DEPLOY=true`, each merge builds an image on Brain's
   runner, pushes it to Forgejo's registry and deploys a bakery-demo preview to Dokku, served on the tailnet only.
   - **What it is.** The preview is development infrastructure, like the evidence servers, not a server mode (B-01).
   - **What it runs with.** Demo data only, reset on each release, memory `none`, no agent and every `Outbound`
     purpose off.
   - **Its host.** Its host allowance lives only in the preview's environment and never in an install.
   - **Judging a deploy.** By the release SHA the preview prints, never by `/up` alone.
   - **The real Brain** stays the installed app, updated through releases (B-08).
8. **Evidence** goes to the Forgejo PR as attachments: private, sign-in only. `script/evidence/upload` keeps its
   interface, and the table shape is unchanged.
9. **Dependencies.** Dependabot cannot open Forgejo PRs (and its GitHub runs cannot read the private term list, so
   the data gate fails closed on them: #2, #4, #11 were rebuilt by hand in #12). Its GitHub config goes, and a weekly Forgejo job runs
   `bundler-audit` and `bundle outdated` and checks the action pins, then opens one dependency issue for the batch
   builder.

10. **What the platform must add for a Rails app** (interpretation, 2026-12-09, read from `~/Playground`). The
    platform is built for Next.js apps (its owner decision D33), and an existing repository keeps its stack. These
    platform changes come first, filed as one issue on the platform's own repository and shipped through its own
    review, never edited from this repository:
    - **A Ruby job image.** The platform's only CI image is `ci-node`; the kit's Ruby image was dropped. Brain needs
      an image with its Ruby (from `mise.toml`), SQLite, Chromium for the system tests and `git`, named in full by
      a repository variable.
    - **Registered under `repos:`, not `apps:`.** `bin/framework-port` opens a port PR in every `apps:` entry, which
      would push the Next.js framework into Brain, and the deployer deploys every `apps:` entry (point 7). Under
      `repos:`, Brain gets review, merge, the batch rules and webhooks, and nothing else. Its kind is `rails`.
    - **Batch off, and no other unattended building.** Brain's tasks start from the owner's command or a builder
      session ("Human → Hermes → Done"), not from the scheduled batch. Batch off alone does not stop unattended work:
      the merge check fixes a red `main` forward and the watchdog re-queues a stalled lane for every repository kind
      except the company-app kind. The platform treats kind `rails` like the company-app kind there (the owner is told
      instead).
    - **The second reviewer on Brain's invariants.** The platform adds a second reviewer by paths, labels and tokens
      written for Next.js apps, and few match Brain's risky code (`**/*auth*` and `db/**` do). Brain's risk list,
      given to the platform per repository: presence, approvals and tokens (`app/models/current.rb`,
      `app/models/approval*`, `app/models/**/token*`, `app/controllers/concerns/**`, any controller that authenticates
      on its own), the MCP server and its tool allowlists (`app/mcp/**`), the launcher, CLI and bearer auth
      (`lib/brain/**`), the restricted agent runner and Auto-sync (`app/models/agent_run*`, `app/models/auto_sync*`,
      `app/jobs/**`), credentials and encryption (`app/models/credential*`, `config/credentials*`),
      `Outbound` (`app/models/outbound*`), the gates and hooks (`script/data-gate`, `script/hooks/**`,
      `.forgejo/workflows/**`), and `db/migrate/**`. The P0-09 issue script also labels such tasks `security` or
      `data`.
    - **"`main` is green" enforced.** The merge check reads a job named `test-main` on `main` and the
      `CI / test (pull_request)` status. Brain's `ci.yml` names its aggregate job and its main-branch run to match.
    - **The lane's push gate.** `bin/lane` looks up a `playground.pg.<repo>-test-url` Keychain item (Postgres) and stops
      without it. Brain uses SQLite, so the platform skips that lookup for kind `rails`.
    - **Brain's board.** `board-sync` runs after a deploy and only for `apps:` entries, so until the preview `go` Brain's
      board is drawn on demand from `docs/board/board.json`; the platform lets `board-sync` take a `repos:` entry.
    - **The board check.** The framework's `board` rule reads Next.js routes. Brain keeps `docs/board/board.json`
      (contract v1) and checks it with its own static test against the Rails routes (`test/static/board_test.rb`,
      from Phase 2 on, when routes exist).

    Brain's side changes once: its fallback evidence ports move from 3101/3102, which are two platform apps'
    development ports, to 3201/3202.

## Consequences

- Reviews no longer depend on Cursor's credits, and PR evidence stops living in a public repository's drafts.
- Ten tasks in one scope cost one CI run and one review pass.
- The macOS clean install is proven after the merge, not before it. A red result stops the release, never `main`.
- When the build machine sleeps, CI and merges queue. Nothing works around it.
- Two CI systems to keep. GitHub's holds only what Linux arm64 containers cannot do.
- Outside contributors cannot open PRs. Their GitHub PRs are closed with a pointer to the issue intake.
