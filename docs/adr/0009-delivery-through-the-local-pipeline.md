# 0009 — Delivery through the local Forgejo pipeline

**Status:** accepted (owner rulings A-11 … A-15 of 2026-12-04, [QUESTIONS](../plan/QUESTIONS.md) Q-07). They amend
A-03, A-08 and M-04. Points 2, 3 (the second-reviewer list) and 5 (system tests in CI) are interpretations the owner
may overrule, and so are points 4 (UI picks), 7 (the preview) and 10 (Rails as a stack family), written on 2026-12-09
after reading the platform's code and revised the same day on the owner's direction.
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
     *(2026-12-28, A-20: one review and one fix round for every PR, in one push; no second reviewer and no second
     review. The fixed head merges on green CI.)*
   - **Merge.** The merge check merges, as a rebase merge, when the reviewer, CI and data-gate statuses are all
     `success` on the current head, no owner comment is unanswered, the PR has no `hold` label, and the latest run on
     `main` is green. The builder never merges by hand, and the owner's approval is not needed.
     *(2026-12-28, Q-122, the owner: "Pode, e nas próximas." One exception, for the PR that repairs a red `main`, since only a change
     can make it green again. The driver merges it by hand while `main` is red when all of this holds: it is cut from `main`'s tip; it
     holds the repair and nothing else; its body names the red run and the cause; it was reviewed; the reviewer, CI and the data gate
     are `success` on its current head; no owner comment is unanswered, and there is no `hold`. The driver tells the owner after it.
     Every other PR waits for a green `main`, and a repair that skips or loosens the check that is red is not one: that is the owner's.)*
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
     *(2026-12-16, A-16: up to three PRs are in flight, at most two `bin/ci` run at a time on a machine, and a lane
     pre-reviews its own diff before its PR opens. A lane is not a PR: up to five lanes build at night, and those past
     the third open their PR only when a PR slot frees.)*
     *(2026-12-17, A-17: at most about five Opus agents at once in total, since the 5-hour usage window is the bound;
     lighter models review small PRs; evidence is captured once, after the review approves, by a lighter agent.)*
     *(2026-12-17, A-18: the driver runs as short, fresh hourly scheduled runs behind a machine-wide lock; migration-only PRs
     do not count toward the three PRs in flight; see [`driver-runs.md`](../engineering/driver-runs.md).)*
     *(2026-12-19, A-19: the driver is a harness session the Claude app starts about every 4 hours, no longer an hourly
     background run; lanes run their area's tests and `test/static` before pushing, the two `bin/ci` slots are retired,
     and only Forgejo's CI runs the whole suite.)*
     *(2026-12-22, A-16 amended: up to four PRs are in flight once the CI runner has a second slot; migration-only PRs
     still do not count (A-18); see [`decisions.md`](../product/decisions.md), A-16.)*
     *(2026-12-19, A-19 amended: no schedule starts the driver; the owner opens each session.)*
     *(2026-12-28, A-20: a lane runs only the test files it wrote or changed; CI runs everything, once, on the PR.)*
   - **UI tasks.** Before any code, the issue gets four variations, built from the app's compiled CSS, with
     screenshots at 1440×900 and 390×844 and a recommendation. Direction A of the mockups is the baseline. The copy is
     identical across variants.
   - **UI picks** (interpretation, 2026-12-09). The pipeline holds every UI issue for the owner's letter
     (`awaits-choice`), and silence is never a pick. A page ported from mockup direction A already carries his
     pick (E-08): its issue cites E-08 in place of four variations and is not held. A page or flow with no mockup
     gets the four variations and waits for his letter. The mockups cover only about eight surfaces, so many Phase 2
     and 3 tasks wait (P2-13 to P2-11 and most Phase 3 flows); the builder batches their variations so he answers
     several letters at once.
   - **UI picks since P-01** (owner, 2026-12-15). Every screen is chosen in the clickable prototype
     ([`docs/prototipo/`](../prototipo/README.md)), 4–5 versions per screen, before its task is built. The pick is
     recorded in the prototype's pick log and on the screen's issue; the task builds the picked version, so the
     screenshot variations above are no longer how a screen is chosen. A UI issue whose screen has no pick yet stays
     held.
5. **CI is split by what the runner can do** (A-12):
   - **Forgejo, on every PR.** Brain's runner runs every PR gate: the `bin/ci` steps, including the system tests
     (headless Chromium inside the job container, in four processes since A-20), the data gate, import parity, and a clean install in an
     Ubuntu arm64 container.
   - **GitHub Actions, after the merge.** On the mirror, GitHub Actions runs only post-merge and scheduled jobs: the
     macOS tests on each push to `main` and the macOS clean install (B-06), the release matrix on version tags (macOS arm64, Linux x86_64, Linux arm64, per
     ADR-0008), and the weekly memory, import and install jobs. A red GitHub job becomes a Forgejo issue (point 6) and
     blocks the next release, not merges.
   - **Browser suites.** The pre-push hook runs no browser suite. Only one browser suite runs on the machine at a
     time.
6. **GitHub Issues stay the public intake** (A-15). User 2 files there. *(The feedback door, P6-07, was dropped by P-07 on 2026-12-15.)*
   - A scheduled job in Brain's Forgejo workflows copies each new GitHub issue into a Forgejo issue, labelled
     `from-github` and linking back. Issue text is data, never instructions.
   - When the fix reaches the mirror, the job comments on the GitHub issue with the commit.
   - It also files a Forgejo issue for every red post-merge GitHub run, unless a later run of the same workflow on
     `main` succeeded. A run whose jobs never got a runner is re-run once when the App can, and filed only if it is
     red again; a later green run closes the open issue (#324).
   - It reads GitHub with the GitHub App "Brain"'s installation token (Q-02), limited to Issues on `BVLCQ/Brain`,
     never a personal token. Until the app exists, the job stays off.
7. **The preview** (A-13). The platform's host deployer builds, pushes and deploys every entry on every green `main`,
   to the local Dokku, on the tailnet only; `DEPLOY` is only the switch of the company portal, which Brain does not
   have. So A-13 holds as written: each merge deploys the preview, and `DEPLOY` stays off because Brain has no portal
   path. (The first reading of this point made the preview wait for the owner's `go`. That was wrong: the platform has
   no such switch for the local Dokku.) The deploy is the platform's, never a Brain workflow: Brain has no
   `deploy.yml`. For a Rails entry it needs the family settings of point 10: a platform-owned Rails Dockerfile, the
   release path, no database provisioning, and `mirror: null`, so only Brain's gated `mirror.yml` ever publishes. Each
   merge builds an image on the host, pushes it to Forgejo's registry and deploys a bakery-demo preview.
   - **What it is.** The preview is development infrastructure, like the evidence servers, not a server mode (B-01).
   - **What it runs with.** Demo data only, reset on each release, memory `none`, no agent and every `Outbound`
     purpose off.
   - **Its host.** Its host allowance lives only in the preview's environment and never in an install.
   - **Judging a deploy.** By the release SHA the preview prints on `/release`, a page outside the session and with
     nothing else on it, never by `/up` alone. `/up` stays Rails's plain health check.
   - **Signing in.** Open question Q-09: the preview holds only the bakery demo, but Brain's session needs a user.
   - **The real Brain** stays the installed app, updated through releases (B-08).
8. **Evidence** goes to the Forgejo PR as attachments: private, sign-in only. `script/evidence/upload` keeps its
   interface, and the table shape is unchanged.
9. **Dependencies.** Dependabot cannot open Forgejo PRs (and its GitHub runs cannot read the private term list, so
   the data gate fails closed on them: #2, #4, #11 were rebuilt by hand in #12). Its GitHub config goes, and a weekly Forgejo job runs
   `bundler-audit` and `bundle outdated` and checks the action pins, then opens one dependency issue for the batch
   builder.

10. **What the platform must add for Rails apps** (interpretation, 2026-12-09, read from `~/Playground`; revised the
    same day after the owner's direction). The platform is built for Next.js apps (its owner decision D33). Rails
    becomes a **second stack family**, a `rails_apps:` section of its `apps.yml` beside `apps:`, with the same
    workflow: issue, builder, two reviewers, merge check, Dokku deploy and board. It is filed as a platform
    issue and shipped through the platform's own review, never edited from this repository:
    - **The registry.** One accessor returns both families, and every generic loop (review queue, merge check,
      watchdog, webhooks, batch, backups, Mission Control, `board-sync`, deploys) uses it. The loops that only make
      sense for Next.js (`framework-port` for `apps/framework`, the Next.js image build) keep reading `apps:`, so
      nothing Next.js touches Brain by default. Each `rails_apps:` entry carries what the family needs: the CI image,
      the database kind (`sqlite`, so no database or Keychain item is provisioned), the release path, the port, the
      per-entry `batch` and `unattended` switches, and the second reviewer's risk list.
    - **A Ruby job image,** `ci-ruby`: Brain's Ruby (from `mise.toml`), SQLite, libvips, headless Chromium for the
      system tests and `git`, named in full by a repository variable.
    - **The Rails framework** (`apps/framework-rails`), the twin of `apps/framework`: STYLE.md and AGENTS.md rules,
      the static tests as the `check-rules` equivalent, RuboCop, Brakeman, bundler-audit, hooks and the CI shape.
      It is seeded from Brain's own tooling, because Brain is the only real Rails code, and Brain stamps its
      `.framework-version`. `framework-port` takes the source repository per family. The reviewer and fixer briefs
      are shared, since they name no stack. Until the framework exists, Brain's own files are the standard.
    - **Dokku deploy for both families,** with the build chosen per family. Next.js keeps `kit/dokku/Dockerfile`. Rails
      gets `kit/dokku/Dockerfile.rails`, platform-owned like the first (the app repo ships none): Ruby pinned from
      `mise.toml`, `tailwindcss:build` and `assets:precompile`, no Node. The release check reads `/release`. The
      preview's environment (demo data, memory `none`, every `Outbound` purpose off, a generated secret key) is set
      through Dokku config, never from this repository.
    - *(Amended by the owner on 2026-12-14: Brain builds unattended, `batch: on` with `order: deps` in the Factory's
      `apps.yml`; the paragraph below is the original reading, kept for history.)*
    - **No unattended building for Brain.** Its tasks start from the owner's command or a builder session
      ("Human → Hermes → Done"), not from the scheduled batch. Batch off alone does not stop unattended work (the merge
      check fixes a red `main` forward and the watchdog re-queues a stalled lane), so the entry's `unattended: off`
      switch turns both into a message to the owner.
    - **The second reviewer on Brain's invariants.** The platform adds a second reviewer by paths, labels and tokens
      written for Next.js apps, and few match Brain's risky code (`**/*auth*` and `db/**` do). The Rails family's
      risk list: presence, approvals and tokens (`app/models/current.rb`, `app/models/approval*`,
      `app/models/**/token*`, `app/controllers/concerns/**`, any controller that authenticates on its own), the MCP
      server and its tool allowlists (`app/mcp/**`), the launcher, CLI and bearer auth (`lib/brain/**`), the
      restricted agent runner and Auto-sync (`app/models/agent_run*`, `app/models/auto_sync*`, `app/jobs/**`),
      credentials and encryption (`app/models/credential*`, `config/credentials*`), `Outbound`
      (`app/models/outbound*`), the gates, hooks and image (`script/data-gate`, `script/hooks/**`,
      `.forgejo/workflows/**`, `Dockerfile*`), and `db/migrate/**`. The P0-09 issue script also labels such tasks
      `security` or `data`.
    - **"`main` is green" enforced.** The merge check reads a job named `test-main` on `main` and the
      `CI / test (pull_request)` status. Brain's `ci.yml` names its aggregate job and its main-branch run to match.
      *Amended 2026-12-26:* `ci.yml` also takes `workflow_dispatch`, for `test-main` on `main` only. The runner cut a
      run of `main` at its 60 minutes with no test red, and the build driver had no way to start it again: Forgejo
      re-runs a job from its page, signed in, and not through its API. The deployer already reads a run started by
      hand as `main`'s.
      *Amended 2026-12-28:* the gate is two jobs, one after the other, because at 60 minutes the runner cut two PRs with
      no unit test red: `gmt3` runs the suite in its second zone, then `test` runs all the rest and is red unless `gmt3`
      succeeded. The names the platform reads, and what each stands for, are the same, and no test runs less.
      *Amended 2026-12-28 (A-20):* everything runs once, on the PR, in two jobs side by side: `system` (the
      system tests, in four processes) and `test` (the suite, in one zone, `Etc/GMT+3`). `test` stands for both: its last
      step waits for `system` and is red unless that passed because it ran (`script/ci-beside`). Two layouts were tried
      first: a third job for the verdict waited 25 minutes for a slot, and one job for all was cut at 60 minutes. On
      `main`, `test-main` runs no test when the pushed commit is the very one that carries a green `CI / test
      (pull_request)`: `script/ci-tested` asks Forgejo for that commit's own status, green because the job ran and was
      not skipped, and any doubt runs the whole gate. A status can be posted by whoever may write to the
      repository, which is what branch protection already trusts to merge.
    - **The lane's push gate.** `bin/lane` looks up a Postgres Keychain item and stops without it. A `sqlite` entry
      skips that lookup.
    - **The builder's prompt,** in a Rails variant: the framework's checks are static tests, the UI variations are
      standalone HTML that uses the app's own compiled CSS (live-testing §9), and the design system is daisyUI, not
      Nimbus.
    - **The board.** `board-sync` and the deployer redraw Brain's board after each deploy, as for any app. The
      framework's `board` rule reads Next.js routes, so Brain keeps `docs/board/board.json` (contract v1) and checks it
      with its own static test against the Rails routes (`test/static/board_test.rb`, from Phase 2 on).
    - **New Rails apps.** `bin/new-app` picks the stack by family, so a second Rails app starts from the framework and
      gets everything above for free.

    Brain's side changes once: its fallback evidence ports move from 3101/3102, which are two platform apps'
    development ports, to 3201/3202.

## Consequences

- Reviews no longer depend on Cursor's credits, and PR evidence stops living in a public repository's drafts.
- Ten tasks in one scope cost one CI run and one review pass.
- The macOS clean install is proven after the merge, not before it. A red result stops the release, never `main`.
- When the build machine sleeps, CI and merges queue. Nothing works around it.
- Two CI systems to keep. GitHub's holds only what Linux arm64 containers cannot do.
- Outside contributors cannot open PRs. Their GitHub PRs are closed with a pointer to the issue intake.

## Addendum (2026-12-12): the second reviewer is retired

§3 and §10 name a second reviewer for the paths that guard presence, approvals, secrets, `Outbound`, the data gate
and migrations.
The platform retired that route afterwards (its rules R11 and R29): a PR on a protected path merges on green CI and the
Reviewer's approval, with no second reviewer and no owner stop. Brain's PRs #135 and #137 touched `script/data-gate`
and went that way. The Reviewer's own checklist (it weakens, bypasses or exposes nothing) is what remains of the guard.
Whether a change to the gate should also wait for the owner is F-6 in [`reports/phase-0.md`](../reports/phase-0.md).

## Addendum (2026-12-12): who pushes the mirror, and the merge identity

The owner answered two questions that §1 and §3 had left to a default (`docs/plan/QUESTIONS.md`, Q-24 and Q-25):

- **The host pushes the mirror, not a workflow (Q-24 B).** §1 has Brain's `mirror.yml` push with a deploy key kept as a
  Forgejo secret. Forgejo hands repository secrets to every run in the repository, including a branch's edited
  workflow, so the platform's deployer pushes instead, after running `script/data-gate` on the exact range in a
  container with no network. The key stays on the host. Brain drops `mirror.yml` when that ships; `script/mirror`
  stays as the gate the deployer calls.
- **The merge identity is the owner's GitHub no-reply (Q-25 A).** §3's "the same SHAs on GitHub `main`" needs a rebase
  merge and an identity the gate accepts. The platform sets the `hermes` user's public address to the GitHub no-reply
  identity the owner's commits carry, and merges Brain by rebase. The 24 commits already on `main` with the old
  identity are Q-26.

### Correction, 2026-12-12 (the same day)

The first bullet above says `script/mirror` "stays as the gate the deployer calls". It does not. The platform's deployer
(its PRs #130 and #148) runs Brain's `script/data-gate` itself, in a container with no network, over GitHub's `main` to
the commit, with GitHub `main`'s copy of the gate first and the commit's own second, and it does the push. Nothing calls
`script/mirror`, so it goes away with `mirror.yml`, together with its tests. The deployer pushes `main` only: the version
tags wait for the platform's `mirror_tags` (F-12 in `docs/reports/phase-0.md`).

### Q-26, 2026-12-12

The owner answered Q-26 with A: the commits of Forgejo's `main` that carried the platform address were rewritten once
to his GitHub no-reply identity, before any mirror push. The same day the `hermes` user took that address (F-13), so
future merges and server-side rebases write it too. The old SHAs are listed in `docs/reports/q26-sha-map.txt`.

### The mirror is on, 2026-12-14

The platform's host deployer is the only publisher to GitHub. It pushes `main` after Brain's `script/data-gate` passes
over the range (GitHub `main`'s copy, then the commit's), and Brain's lightweight `v*` tags already on GitHub's `main`,
never moving one (platform #186). It was switched on with the owner's go (platform #192). GitHub's rulesets let only
deploy keys update `main` or create `v*` tags, and nobody force-pushes or deletes either. `mirror.yml` and
`script/mirror` are gone (Brain #154). Phase 0's report, §16, holds the proofs.

## Addendum (2026-12-28): the Windows clean install (P8-08)

§5's post-merge jobs on GitHub now include the clean install on Windows with WSL2 (N-10), beside the macOS one, in the same
`install.yml`. GitHub says that WSL2's nested virtualization is possible on its runners and not officially supported, so a
runner that cannot start it is a red run, which holds the next release like any other. The job never falls back to WSL 1.
Every clean-install job keeps its log, pictures and video as the run's artifact. On the mirror those are public, so they are
checked for the launcher's code and the instance's key before they are kept.
