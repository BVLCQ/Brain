# Development workflow

The short version is in [`AGENTS.md`](../../AGENTS.md). This file is the long version, task by task.

**Two modes.** Brain is moving to the owner's local delivery pipeline: Forgejo, Brain's own runner, the Hermes
reviewer and merge check, a GitHub mirror and a Dokku preview (A-11 … A-15,
[ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md)).

- **This file describes the pipeline mode.** PRs, review and merge live on the owner's Forgejo; GitHub is the public
  mirror and the feedback intake.
- **The work list lives in the repository** (A-14, amended 2026-12-19): the "Tarefas" table of
  [`docs/plan/ROADMAP-TASKS.md`](../plan/ROADMAP-TASKS.md), one row per plan task. A task is done when `main` has a
  commit with its `Task:` trailer. Forgejo issues are for bugs, exact changes the owner describes, and discussion.

## 1. Pick up a scope

1. **Take the ready rows of the work list** ([`ROADMAP-TASKS.md`](../plan/ROADMAP-TASKS.md): not done, and every
   "Depende de" done), plus the open bug issues. Each row's spec is its phase file (`docs/plan/phases/phase-N-*.md`)
   and its checklist. The roadmap ([`docs/plan/roadmap.md`](../plan/roadmap.md)) says which phases may
   run in parallel. When you start a phase, apply the version policy in [`stack.md`](stack.md) first (A-10).
2. **Form the scope** (A-14): tasks that share a feature or a theme, and whose dependencies are merged or inside the
   scope.
   - A task with a migration or a data-model change is a scope of its own.
   - Split a scope that would take hours into two or three sub-scopes.
   - At most four PRs are in flight (A-16, amended 2026-12-22). Migration-only PRs do not count toward that cap (A-18).
   - **Lane gates** (A-20): a lane runs the test files it wrote or changed, then pushes. No area, no `test/static`, no
     sweep, no second zone, no `bin/ci`: Forgejo CI runs everything, once, on the PR. A long run in a lane slows the CI
     that shares its machine: the same suite took 6 minutes on a quiet Mac and 22 on a busy one. The one file that runs
     more than once is a new or changed test that waits for a process or a page: five times, alone
     ([`testing.md`](testing.md) §9, #431).
   - **Size, and the GO** (the owner, 2026-12-23, #117): a lane returns its plan with a line count and builds only
     after the driver's GO. A plan past about 1,500 added lines or 30 files is cut, or its row is split into rows
     `<id>a`, `<id>b`…, before the lane starts. The first lane of a split writes the rows into the work list and the
     phase file and creates the checklist; a lane that would rewrite those rows waits for that PR to merge.
   - **One review, one fix** (A-20, in place of #117's three): plan, build, review, fix, deploy. The review names every
     blocker the first time. One fix round answers the review and CI together, in one push, and the head merges on green
     CI. There is no second review: the driver reads the fix's diff against the blockers. One that is still there and
     would lose or expose the owner's data, or cannot be undone, sends the task back to the work list; the rest becomes
     an issue. A reviewer reads CI's result and runs no tests ([`agent-briefs/reviewer.md`](agent-briefs/reviewer.md)).
   - **[`review-pitfalls.md`](review-pitfalls.md) is the driver's to edit** (the owner, 2026-12-23, #117): a builder,
     a fixer or a reviewer who finds a new class of bug writes it in the PR body under `## New pitfalls`, with no
     entry number. The driver adds the entries of the merged PRs in one docs PR, numbers them there, and opens it
     when no other open PR touches the file.
   - Never build a task that already has an open PR.
   - **Order by unblocking** (A-16): start lanes, and merge PRs, in the order of how many open plan tasks depend on
     each item, counted transitively through the work list's "Depende de", rather than whatever is ready first.
   - **Fold follow-ups** (A-16): a review follow-up goes into the next lane that already touches its files and is not a
     migration or data-model scope, as its own commit (`Trivial:`, or `Task:` if it is a plan task) in that lane's PR, and
     the issue or the row says where it went. With no such lane by the end of the phase, it takes its own lane.
   - **Lanes** (A-16): up to three at a time by day, up to five between 22:00 and 08:00 when there is ready work. A
     lane is not a PR: lanes past the fourth build and pre-review, and open their PR only when one of the four PR
     slots frees.
     - The caps count lanes **in use at once**, never a quota for the day. A lane is in use until its PR is merged,
       fix rounds included, and a merged PR frees its lane at once. Never let the count sit at zero while the work
       list has a ready row.
       - **Sized per machine** (the owner, 2026-12-25). Three and five were measured on the 16 GB machine that hosts
       the CI runners and the deployer. On a larger machine the run finds its own numbers: start from these, add one
       lane at a time, and keep the count at which the load, the CI queue and the usage window all stayed healthy for
        a whole run. Two things no machine makes larger: the usage window, and CI capacity, which a runner gives
        the Forgejo it is registered to ([`driver-runs.md`](driver-runs.md), "CI capacity").
   - **Agents** (A-16, A-17): builders and fixers run on Opus 5.5; effort high for security, the owner's data on disk,
     the command layer and extensions' runtime, lighter for UI-only and docs-only work. Pass the model and the effort
     on every agent call. Every builder and fixer brief points to [`review-pitfalls.md`](review-pitfalls.md) and asks
     for a pre-review in the lane.
   - **Briefs** (A-17): the driver hands [`agent-briefs/`](agent-briefs/README.md) to every subagent: `builder.md`,
     `reviewer.md`, `evidence.md`. They are the source of truth.
   - **PR hazards.**
     - Forgejo closes an issue on "close/closes/fix/fixes/resolve #N" anywhere in a merged PR body. A migration-only PR
       writes "Part of #N". After merging one, check its issue is still open.
     - Parallel lanes pick the same migration timestamp. Take one later than every one on `origin/main`, and check it
       against `db/migrate` before pushing. Don't commit incidental `db/*_schema.rb` rewrites.
   - **Token budget** (A-17): at most about five Opus agents at once in total, counting lanes, reviewers and fixers.
     The 5-hour usage window is the bound, not the number of lanes (ten at once exhausted it in 3h50 and killed nine
     agents mid-work). Up to five night lanes still build, within that total.
   - **Model routing** (A-17): reviews of security, owner-data, command-layer and extension-runtime work use the most
     capable model (Opus high). Small PRs (migration-only, docs, follow-ups, test-only) are reviewed by Sonnet.
     Trivial rebases and doc nits are the driver's own, with no agent. Evidence is captured by Haiku 5.5 high, with
     Sonnet after two failures.
   - **Evidence** (A-17): the builder commits `test/evidence/<task-id>.json`; a light agent runs it once, after the review approves, as
     [`live-testing.md`](live-testing.md) §5 says. A PR with no UI carries a terminal transcript.
   - **Pre-flight sizing** (A-17): a task too big for one reviewable PR is split before its lane starts.
   - **Shared registries** (A-17): the test registries every lane appends to (catalog parity, `owner_guard` samples,
     the gates `CATALOG`, `route_pages`) become one file per area, in a follow-up after the Phase 3 write lanes merge.
   - **Short, fresh driver runs in the harness** (A-18, A-19): the driver is an interactive Claude app session the
     owner opens (nothing starts it automatically). It starts from zero, reads the repo and Forgejo, finishes
     in-flight work, starts lanes, and ends ([`driver-runs.md`](driver-runs.md)). It starts no new builder after 90
     minutes, never ends while its subagents run, and leaves every lane pushed and every verdict recorded.
     `~/.cache/brain/driver.lock` (stale after 3 hours) allows one driver at a time. The hourly background runs of
     A-18 are retired.
   - **Migration-only PRs** (A-18) do not count toward the PRs in flight (four since 2026-12-22); every other PR
     keeps A-16's cap.
   - **Hot shared files** (A-18, issue #300): `config/locales/pt-BR.yml` becomes `config/locales/pt-BR/<area>.yml`,
     `test/test_helper.rb` loads `test/support/*.rb` by glob, and the shared test registries split per area, after the
     in-flight Phase 3 write PRs merge.
   - **Flaky tests first** (A-18): a lane fixing a flake that hits other lanes' gates goes ahead of new feature lanes.
     Open `from-github` red-run issues are release blockers and take that same flakes-first slot (#324).
   - **Driver rebases and merges** (A-18): the driver may push a rebase it resolved itself after
     running the test files a conflict touched; Forgejo CI runs everything (A-20).
     Conflicts are resolved one block at a time, never with one replacement over a whole file. It confirms a PR is
     mergeable in its own step before `fj merge`, and never chains a merge and a PR opening in one command.
3. **Settle the options.** Every task carries a table in its checklist (`docs/plan/checklists/<ID>.md`), or cites
   in its row's "Decisões" the ruling that decides: `# | Question | Options (A–D) | Recommended | Why`. Most tasks
   have no checklist yet: the lane creates it, with that table or the ruling, before it builds.
   - A choice a ruling or the spec already makes cites it, as the recommended option.
   - A choice nothing covers gets four options, a one-line trade-off each, and a recommendation. The lane proceeds on
     it, and the owner's veto on any row overrides it.
   - A choice that changes the data model, permissions or routing, with no ruling behind it, is a blocking question:
     that task waits for his answer. The rest of the scope continues.
4. **UI tasks get four variations first,** on the task's checklist (or the PR), before any code, and wait for the
   owner's letter; pages ported from mockup direction A are already picked (E-08)
   ([`live-testing.md`](live-testing.md) §9).
5. Read, in this order:
   - the rulings the task cites (`docs/product/decisions.md`);
   - the spec section;
   - the ADRs it touches;
   - the Brain 2 reference it ports (`docs/reference/v2/`);
   - the comparable code in the reference apps ([`sota.md`](sota.md)).
6. Write the plan into the PR description draft before coding: the business flow, files to touch, migrations, the
   test strategy (which presences, which boundaries), and the evidence you will capture.
7. If something is ambiguous, check `docs/plan/QUESTIONS.md`. If the question is new, add it there with the options and
   a recommendation, and continue on the recommended default. Never block on a question, and never reopen a ruling.

## 2. Worktree and branch

```bash
git fetch origin
git worktree add .worktrees/p2-07-review-queue -b p2-07-review-queue origin/main
cd .worktrees/p2-07-review-queue
bin/setup                       # bundle, db:prepare, demo data, hooks
bin/rails tailwindcss:build     # app/assets/builds is per checkout
```

- One scope is one branch and one worktree. Name the branch after its first task and theme (`p2-07-review-queue`).
  The work list reads a task as in flight from the branch `task/<id>` or an open PR whose title starts with its id,
  so the PR title starts with the task IDs (section 6).
- **A task split into PRs** (A-17 (4)) gets a row per part still to build, the task id plus a letter (`P4-08d`), and
  that part's commits carry `Task: P4-08d`. The task's own row stands for what already merged under `Task: P4-08`.
- **You own git.** Children write code, tests and docs in a worktree each and never commit, push, open PRs or run the
  suites. You stack their work onto the scope's branch, resolve conflicts there, and run every test and capture.
- `.worktrees/` is git-ignored.
- Remove the worktree after the merge: `git worktree remove .worktrees/p2-07-review-queue`.

## 3. Commits

- Small, each green. The subject is imperative and in English: `Add the review queue query`.
- **One commit per task** in a scope PR, named for the task, with its `Task:` trailer. The rebase merge replays the
  commits onto `main`, so a fix is its own commit, never folded into a merge commit.
- The trailers are provenance:
  - `Task: P2-07`, the plan task (or `Task: P4-08d`, the part of a split task) the commit implements;
  - `Trivial: <reason>`, for anything outside a plan task (a typo, a dependency bump).
- **Docs ride with behaviour.** A PR that changes behaviour (`app/`, `lib/`, `config/`, `db/`) updates the spec section
  it implements or ticks the task's acceptance checklist. The `pre-push` hook checks this for the pushed range, and CI
  checks it for the PR.
- **One checklist file per task** (#216). A task's acceptance checklist lives in `docs/plan/checklists/<ID>.md`
  (`P2-15.md`), linked from the end of the "Done when" cell of its row in the phase file, never appended to the phase
  file itself: parallel lanes then each edit their own row and their own file. The first task that writes a checklist
  creates its file and the link. Phase 2's checklists moved there; Phases 3 and 8 move theirs when their open lanes
  land, and the closed phases keep theirs where they are.
- **Hooks** live in `script/hooks/`. `bin/setup` installs them through `git config core.hooksPath script/hooks`.

  | Hook | Checks |
  |---|---|
  | `pre-commit` | owner-data gate on the staged diff; no secrets (gitleaks, staged mode) |
  | `commit-msg` | a `Task:` or `Trivial:` trailer |
  | `pre-push` | owner-data gate on the pushed range; the docs-coupling check; `bin/rubocop` on changed files |

  `pre-commit` and `pre-push` **fail closed**: if `script/data-gate`, `gitleaks`, or Ruby is missing or not executable (exit 126/127), the hook blocks the commit or push rather than warning and passing.
  Never `--no-verify` and never `--force`. A blocked hook is a bug to fix, in the change or in the hook (with a PR).

## 4. The owner-data gate (A-07)

The repository is public, and every example uses the fictional bakery. `script/data-gate` is the Ruby port of Brain
2's gate (`scripts/dev/public_gate.py` and the scan in `brainlib/upstream.py`). It refuses a range of commits that
contains any of the following:

- e-mail addresses outside `example.com` / `example.org` / `*.test`;
- personal paths (`/Users/<name>`, `/home/<name>`), except declared-fictional ones (a user name ending in
  `-demo`);
- tokens and keys (handed to gitleaks). A line that ends with `# secret-scan: allow` is read by none of the secret
  rules, tokens and keys included, as on the platform's gate; it never exempts a private term;
- a **hard-coded password**: a quoted literal of eight or more characters after `password`, `passwd`, `secret`,
  `api_key` / `api-key` / `apikey` or `token`, with `=` or `:` between, unless the literal starts with `app-builder.`.
  This is the platform's own rule ("password assignment", App-Builder's `datagate.py`), transcribed with one change
  of alphabet: Python's `\s` is every Unicode whitespace and Ruby's is ASCII only, so `[\x1c-\x1f[:space:]]` stands
  for it, after the keyword and inside the literal; a no-break space or U+2028 between `token` and `=` must read as
  the platform reads it, or the mirror is refused on what passed here. Its gate reads the same private list, and the
  mirror publishes history commit by commit behind it, so a PR that passes this gate must also pass that one;
- phone, CPF, CNPJ and IP shapes;
- a term from the **private term list** (below);
- **opaque attachments**, found by suffix or by magic bytes, including a blob added and deleted inside the range:
  archives, PDF and Office documents, SQLite and other databases, data files, e-mail stores, disk images, binaries,
  dumps and backups, keystores and cipher text. Brain 2's `OPAQUE_SUFFIXES` and `OPAQUE_MAGIC` are the list;
- images or videos outside `docs/mockups/` and `test/fixtures/files/` that were not produced by the evidence runner;
- the author and committer of every commit in the range: each e-mail must be the owner's GitHub no-reply address or
  on a fictional domain (`example.com`, `.invalid`, …), or the range is refused, even when a remote already has that
  address (F-10); every other address, local part included, and every name new to the remotes are checked against the
  term list, as Brain 2 checks them. That includes the
  commits the pipeline writes: rebase merges and the fixer's commits
  ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §2);
- the build machine's names: the tailnet, private-network IPs and the registry host. Workflows read them from
  repository variables.

### The private term list

These are the real names, companies, domains, products and channels that must never appear. The list is **never
committed**, because publishing it would publish the very data it protects.

- **Format.** UTF-8 text with one term per line; a line starting with `#` is a comment.
  - A plain line matches as a case-insensitive substring of the raw text. `<company>_prod`, `<company>VPN` and
    `<company>-demo` are all findings.
  - `person: <name>` matches as a whole word, case-insensitive, after **only the declared fictional cast** (`marina-demo`,
    `heitor-demo`, `sonia-demo`, `caio-demo`, `voce`, `contato@example.com`) is exempted. Appending `-demo` to any real
    name, e-mail, CPF or IP never hides it from the gate.
  - Matching normalizes **NFKC + casefold** and strips Unicode format characters (`Cf`: zero-width spaces, soft hyphens,
    bidi marks) so invisible characters cannot bypass a term.
  - `regex: <pattern>` is a case-insensitive regular expression on the raw text, for a shape a plain term cannot
    express, such as an account ID format. It uses only syntax that Ruby and Python read the same way.
  - `canary: <value>` is one random string with no meaning, matched like a plain line. It is the only term a test
    may plant in a public PR (P0-01). Read it with `grep '^canary:'`, and never open the rest of the file.
  - `allow: <literal>` is the owner's word that this exact text is fine wherever it appears: it is blanked before any
    private term or secret rule reads a line, as on the platform's gate. The line is still read as a plain term too
    (the whole line, as it always was), which with the blanking matches nothing. The other rules (e-mail, phone,
    home path, IP) never read it. An allowed literal shorter than four characters is an error: it would blank more
    than any term could match.
  - **A test never carries an `allow:` line as literal text.** A test that needs the shape builds it in code, from
    an invented literal. A line copied out of the private list is a private term the moment it lands in a diff, and
    the whole of an allowed line is still read as a plain term (above).
  - Plain lines and `person:` lines are Brain 2's split between its private list and its ledger terms. The list
    builder emits curated name parts of 3+ chars from multi-word ledger names (excluding stopwords and `demo`) as
    their own `person:` lines, and `script/data-gate` matches each line as written.
- **Many names are also ordinary words.** When the gate flags ordinary text, reword that line. Never edit, weaken or
  bypass the list. A finding inside a vendored third-party file cannot be reworded: leave that file out of the
  commit and ask the owner in the session, never in an issue, a PR or a file. The local gate shows him the file and
  line.
- **Locally**, the gate reads the file at `BRAIN_PRIVATE_TERMS_FILE` (default `~/.config/brain/private-terms`, mode
  0600, outside every repository). Without it, the hooks stop and say how to create it.
- **In CI**, it reads the repository secret `BRAIN_PRIVATE_TERMS`: the same file, **base64-encoded**, like Brain 2's
  `PUBLIC_DENYLIST_B64`. The gate step decodes it into a 0600 temporary file.
- **Fail closed.** These are errors, never a pass:
  - a missing, unreadable, empty or comment-only list;
  - a plain or `canary:` term shorter than four characters, or a `person:` term shorter than three;
  - an `allow:` literal shorter than four characters;
  - a `regex:` line that does not compile.
- **The owner keeps the list.** It is built from his Brain 2 data: people, companies, domains and account IDs. When
  it changes, the same file is uploaded again to **both** secrets named `BRAIN_PRIVATE_TERMS`: the Forgejo
  repository's, which its CI reads, and the public mirror's own copy on GitHub, which
  `.github/workflows/data-gate.yml` reads. One updated without the other turns the mirror's backstop red on the next
  push: on 2026-12-25 the Forgejo copy alone was rewritten, and GitHub's refused the same eighteen commits until its
  copy followed.

### Where it runs, and what it prints

| Run | Covers | Prints |
|---|---|---|
| `pre-commit` and `pre-push` hooks; `script/data-gate` | the staged diff; the pushed range | rule, file and line, **never the value** |
| `script/data-gate --all` | the whole tree | the same |
| `.forgejo/workflows/data-gate.yml` | the PR tip against `main`; a required status | rule names only. For the private list, **one bit**: "a private term appears", with no file, line or count |
| the platform's host deployer (Q-24 B) | the range it is about to publish to GitHub, with GitHub `main`'s copy of `script/data-gate` and then the commit's, in a container with no network; on any finding it pushes nothing | the same |
| `.github/workflows/data-gate.yml` | every push to the public mirror's `main`; a backstop that raises the alarm | the same |

The GitHub log is public, and on GitHub anyone can open a PR with files they name. If the log printed a path for one
candidate term and not for another, it would reveal which names are on the list. So CI prints none, on Forgejo too.

`data-gate.yml` is its own workflow, ported from Brain 2. The Forgejo copy keeps the same design; if Forgejo runs the
PR's copy, the job checks out `main`'s `script/data-gate` before scanning (ADR-0009 §2):

- Its triggers are `pull_request_target` and `push` to `main`. It therefore always runs **`main`'s copy** of the
  workflow and of `script/data-gate`, so a PR cannot edit the gate that judges it.
- It checks out the PR tip into a detached worktree and scans it. It never runs the PR's code.
- The job has **no `if:`**, because on `pull_request` a skipped job counts as passing.
- The secret reaches only the gate step's `env:`. There is no `${{ secrets.* }}` inside `run:`, and no `set -x`.
- It posts a **commit status**: `pending` first, then the result. Branch protection requires that status, never a
  check run named `data-gate`. On GitHub it is named `data-gate (status)`. On Forgejo, protection names the exact
  context, copied from a real run. A PR's own workflow can create a check run with any name, but a fork's token
  cannot post a status.

A gate change applies to PRs opened **after** it merges, because `pull_request_target` runs `main`'s copy. A PR that
changes the gate is therefore proved before the merge with a throwaway mirror workflow (P0-01).

Passing the gate does not replace reading your own diff.

**A branch that changes `script/data-gate` is judged by `main`'s copy, and its own clean run proves nothing.** Run
`main`'s copy on the range before pushing, in the branch's worktree:

```sh
git show origin/main:script/data-gate > /tmp/gate-from-main && ruby /tmp/gate-from-main --base origin/main
```

It needs the project's Ruby, the one `mise` pins. Under an older Ruby the script dies at its line 30, which reads as
if the copy could not run: on 2026-12-25 that failure was mistaken for the script needing its own folder. From a
checkout of `origin/main`, the same scan is `script/data-gate --root <the branch's worktree> --base origin/main`.

**A line the gate refused, once pushed, is not fixed by a later commit.** The mirror's gate walks history commit by
commit, so the line stays refused whatever follows it. Cut a replacement branch from `main` with the line corrected,
open a new PR, and close the old one with its reason. Never force-push.

## 5. Before opening the PR

1. **Run the test files you wrote or changed** (A-20), then push. The pre-push hook runs the data gate, the docs coupling
   and RuboCop on changed files (§3). Everything else runs once, in Forgejo CI. A developer may run `bin/ci` by hand; a
   lane does not. `bin/ci` runs these steps (`config/ci.rb`). The composite actions the Forgejo jobs run hold the same
   steps, which `test/static/ci_parity_test.rb` keeps equal, with the Rails suite run in `Etc/GMT+3`:
   - `bin/setup --skip-server`;
   - `script/check_agents_docs`;
   - `bin/rubocop`;
   - `bin/bundler-audit check --update`;
   - `bin/importmap audit`;
   - `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`;
   - `bin/gitleaks-audit`;
   - `script/data-gate --all`;
   - `actionlint` and `zizmor --offline` over `.github/workflows` and `.forgejo/workflows`;
   - `bin/rails test`;
   - `script/extension-matrix` (P4-14);
   - `PARALLEL_WORKERS=4 bin/rails test:system`;
   - `RAILS_ENV=test bin/rails db:seed:replant` (the demo seeds still load).
2. **Review your own diff**, as a reviewer would. Findings are `file:line`, the harm and the minimal fix. Fix the
   blockers and review again. Walk [`review-pitfalls.md`](review-pitfalls.md) first: it lists the bugs reviews keep
   finding. This is the pre-review (A-16): it happens in the lane, before the PR opens, so the PR's review finds
   nothing the lane could have. For each new test that guards a rule, break the rule once (flip the condition, reorder
   the stub, add a neighbour row), see the test go red, then put the rule back. The PR's Verification section names,
   per such test, what was broken and the failure it gave (#322). One mutant per new rule, no campaigns (#117). A new
   class of bug found here goes in the PR body under `## New pitfalls`, never into `review-pitfalls.md` by your hand.
   Check especially:
   - one writer;
   - presence and gates;
   - undo;
   - provenance;
   - outbound;
   - escaping of agent text;
   - keys versus controls;
   - copy (PT-BR, no command strings);
   - owner data.
3. **Live evidence** ([`live-testing.md`](live-testing.md)), for anything a person sees or does: commit the
   evidence scenario; the driver captures it after the review approves (A-17).

## 6. The pull request

- **Title:** its task IDs, then the scope: `P2-07 P2-08 Review queue and question threads`.
- **Body**, in this order:
  1. **Summary**: what changes for the owner, in two or three sentences.
  2. **Task and rulings**: `Task: P2-07` · rulings `E-09, D-08` · Jira card key, if the owner created one.
  3. **Change guide**: the files in reading order, and why each changed.
  4. **Reference**: the reference-app files that shaped it, if any.
  5. **Verification**: the commands you ran and their **real output**, with the test counts, never "tests pass".
  6. **UI evidence**: a table of the screenshots of each changed screen (desktop light and mobile; dark only when
     colours change; A-17), plus the video for a multi-step flow, or a terminal transcript when there is no UI
     ([`live-testing.md`](live-testing.md)).
  7. **Risks and undo**: what could go wrong, and how the owner undoes it.
  8. **Outbound**: say so if the PR adds a flow of the owner's data to a third party (STYLE, "Talking to the outside
     world").
  9. **Scope table**: each task, its commit, the option built from its table, and its evidence. A task is done when its
     commit lands on `main`; an issue the PR fixes closes when it merges.
- Create the PR and set its body from a file, never from inline JSON in a shell command.

## 7. Review and merge (M-04)

The owner's ruling, as rewritten on 2026-12-04 (M-04, A-11): the reviewer's status, CI and the data gate green on
the current head, no unanswered owner comment, no `hold`, `main` green, then the pipeline merges. No owner approval.

1. **CI** runs on Forgejo on every push to the PR: the checks, the tests, the system tests, import parity, the clean
   Ubuntu install when install files change, and the data gate ([`testing.md`](testing.md) §8).
   - Never push a new head while CI is still running on the previous one. The push cancels the running jobs, and a
     cancelled run reads as a failure on a head that was passing. Read the run's end, then push.
2. **The Hermes reviewer** reads the PR once (A-20), while CI runs on the same head.
   - It posts one comment, with a verdict per task (`APPROVE | APPROVE WITH NITS | REJECT`) and findings as `file:line`,
     the scenario that breaks and the fix.
   - It posts one commit status on the head.
3. **The fixer**, a different child, applies the findings that hold, with CI's red if there is one, in **one round and one
   push**. Answer in the thread, with the reason, any finding that does not hold. The driver reads the fix's diff against
   the blockers and records the review as passed on the new head; there is no second review (A-20).
4. **The merge check** merges, as a rebase merge, when every condition of the ruling holds. You never merge by hand, but for
   the repair of a red `main` (Q-122, below).
5. **Stops.** Each stop adds `needs-owner`, a PR comment with options and a recommendation, and a message on the
   owner's stop channel.
   - **Red CI:** one re-run, then one fixer round. Still red: eject that task from the scope, sending it back to the
     work list (its row stays not done) with a PR comment, and ship the rest. A single-task PR gets `needs-owner`.
   - **A stalled review** (no verdict after 20 minutes): one retry on the same head. A second stall marks the status
     failed and adds `needs-owner`.
   - **A red `main`:** nothing merges but its repair (Q-122). Make one fix-forward attempt as a new PR, cut from `main`'s tip, with
     the repair and nothing else and the red run in its body. Reviewed and with its own checks green, you merge it by hand and
     tell the owner ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §3). Then report.
   - **A conflict:** rebase on `main`, run the test files the conflict touched, push. The review carries over. After any merge,
     rebase the other open PRs, so that the commit CI tests is the one that lands: `main` does not test it again.
6. **The owner's controls.**
   - The `hold` label pauses a PR, and only he lifts it.
   - His comment on a PR wakes the builder, which answers and reworks.
   - The preview deploys on every merge; there is no switch for it (ADR-0009 §7).
   - He can still revert any merge.

## 8. After the merge

- On `main`, `test-main` confirms that the commit already passed as the PR's head (A-20). Then the platform's host deployer gates the range with Brain's `script/data-gate`
  and pushes `main` (and any new `v*` tag) to GitHub (Q-24 B), where the post-merge jobs run (testing.md §8). A red
  GitHub job comes back as a Forgejo issue.
- The platform deploys the preview. Judge it by the release SHA `/release` prints. A failed deploy leaves the old
  release serving, and its fix goes through a new PR.
- Tick each task's checklist (`docs/plan/checklists/<ID>.md`), if the PR didn't already.
- If the task finishes a phase, write the phase report (`docs/reports/phase-N.md`):
  - what shipped;
  - the measurements taken;
  - the open questions;
  - the evidence links;
  - the Jira summary the owner can paste.
- Remove the worktree.

## 9. Releases

- Versions are `3.MINOR.PATCH`. The changelog (`CHANGELOG.md`) opens every version with **one sentence for
  non-technical readers**, which becomes the Novidades entry (B-15), followed by the technical notes.
- **A dispatch of `release.yml` on that `main`, green in `sign`, comes before the tag.** `script/release <version>` does not look at the signing key nor at its papers of passage, and `sign` does: a tag it stops has to be
  deleted on Forgejo and on GitHub, and until then `script/release-key trocar` refuses.
- `script/release <version>` cuts a release from the owner's checkout, with `FORGEJO_API_URL`, `FORGEJO_TOKEN` and
  `FORGEJO_REPOSITORY` set (the token is read, never printed). It refuses, in one line and before it pushes anything:
  - a version that is not `3.MINOR.PATCH` in ASCII digits, or that differs from `Brain::Constants::VERSION`;
  - a tag `v<version>` that already exists on Forgejo or on GitHub;
  - a `main` that is not green: Forgejo's combined status for main's SHA must be `success`, GitHub's CI macOS run for
    that SHA must have finished green, and Install must be green on that SHA, or on main's last completed run when
    no push to that SHA touched an install file. No Install run of main, older or newer, may still be going.

  Then it tags main's SHA (a plain `v<version>`: the deployer keeps an annotated one off GitHub, since its message goes through no data gate) with the owner's git, pushes the tag to Forgejo, and waits, up
  to 15 minutes, until the mirror shows the tag on GitHub. After a timeout the tag stays on Forgejo, and
  `script/release wait <version>` resumes the wait.
- The tag on GitHub runs `release.yml` (testing.md §8). Each platform's job runs
  `script/release build --platform <platform> --out dist --tag v<version>`, on a machine of that platform with the
  Ruby `mise.toml` pins, and smokes the tarball with no compiler. A read-only `assets` job writes `SIZES.json`
  (`script/release sizes`) and `SHA256SUMS` (`script/release checksums`). A read-only `sign` job, the only one that sees
  the owner's key, signs that list (`script/release sign`, B-18), or stops the release: also when a version already tagged could not follow to that key (P8-21). `publish`, the one job that may write and
  that runs no checkout, no mise and no third-party action, verifies the checksums, the papers of passage and the signature, creates a draft GitHub Release
  with the sizes and GitHub's generated notes (until P8-05 brings the `CHANGELOG.md` convention), uploads every
  asset, and only then makes it public. Run again, it drops the draft a stopped run left and makes another; a version that is out, or a GitHub that does not
  answer, stops it. That is the release the app's update check reads
  ([`../spec/08-install-and-operations.md`](../spec/08-install-and-operations.md) §5). A red release job publishes
  nothing and comes back as a Forgejo issue. Running the workflow by hand builds, smokes, writes the checksums and
  sizes, and tries the signing once there is a key, without publishing.
- `script/release build` runs locally the same way, and writes nothing in the checkout: it stages a copy outside it.

## 10. Working with the owner

- The owner reads the PR's Summary and the evidence. Write those for him, in plain words.
- Escalate (stop, explain in five lines or fewer, propose two paths) only when:
  - a ruling conflicts with another ruling;
  - following a rule produces a clearly wrong result;
  - a change would touch the owner's real data or a running Brain.
