# Brain lane builder: brief (build-nuvem-app driver)

You build one lane of Brain 3 (Rails 8.1, Forgejo repo `apps/brain`; work only in your own worktree under `.worktrees/`). The owner is away; nobody will
answer questions. Take the most reasonable reading of anything ambiguous and name it in the PR body.

## Read before you change anything
- `AGENTS.md`, `STYLE.md`, and **`docs/engineering/review-pitfalls.md`**: the bugs reviews keep finding. Apply every
  item that touches your work; the PR body lists which ones the task touched and how you handled them. **You never
  edit that file** (the owner, 2026-12-23, #117): a new class of bug you find goes in the PR body, under
  `## New pitfalls`, as the trap, where it bit and the rule, with no entry number. The driver adds the entries of the
  merged PRs to the file.
- The task (A-14, amended 2026-12-19): its row in `docs/plan/ROADMAP-TASKS.md` (Depende de, Tela, Decisões), its
  section or row in the phase file in `docs/plan/phases/` (Do, Done when, Rulings: the spec), and its checklist
  `docs/plan/checklists/<id>.md`. Most tasks have no checklist yet: before building, create it with the options table
  (four options and a recommendation), or cite in it the ruling the row's Decisões names. For a bug or an exact change
  the owner described, also read its issue with `fj`, the platform's Forgejo client (`scripts/fj` in the
  build-nuvem-app skill): `fj get /repos/apps/brain/issues/<n>`. Rulings in `docs/product/decisions.md` win every
  conflict; open questions in `docs/plan/QUESTIONS.md` use their default.
- For UI: the prototype pick in `docs/prototipo/escolhas.js`, read as `docs/prototipo/README.md` "Reading a pick (for
  builders)" says. `docs/design/ui-style.md`, `docs/design/keyboard.md`.
- Reference apps (the local clones in `~/Github/oss/`: Fizzy, Campfire, Writebook) for the comparable pattern; cite them in the PR body.

## Plan, count, and wait for the GO (the owner's ruling, 2026-12-23, #117)
- **Plan before any code**: the flow, every file you will touch, whether a migration is needed (a migration ships
  alone), the test strategy, and the lines the plan will add, tests, docs and the evidence scenario included.
- **Return the plan with its count and wait.** The driver says GO before you build. A plan past about **1,500 added
  lines or 30 files** is cut, or its row is split into rows `<id>a`, `<id>b`…, before the lane starts.
- **Count again when the commit is made.** A plan's estimate is not a measurement: a lane that planned 1,200 can
  commit 1,700 while its report says it fit (#185). Say the measured number.
- **Reviews**: at most 3 full reviews per piece of work, counted across replacement PRs. After the 2nd rejection the
  whole class is fixed with one matrix test, or the work is split, never case by case. From the 3rd review on, only
  these block: the owner's data lost or exposed; an action that cannot be undone; a feature that fails in normal use;
  red CI. Everything else becomes an issue.

## Build
- Test first for every rule and invariant the item touches; cover every presence (owner, agent, agent relaying the
  owner, unattended) where it applies, boundaries (empty, max, invalid, unicode incl. U+2028/U+2029/U+0085).
- Tests never depend on the machine: CI runs in UTC. Run time-sensitive tests with `TZ=UTC` too. A test that proves
  one thing happens before another starts them at a shared moment (a handshake), never at a process's birth: what is
  true on a fast Mac loses to a busy runner (#184).
- **A question or an ADR takes one more than the true highest on `main` as it is after your last rebase**
  (`grep -n '^### Q-' docs/plan/QUESTIONS.md`), never the number a brief names: a question merged meanwhile can have
  taken it (#181, #183, #185). A question is named twice, in its heading and in the file's intro; after a renumber,
  `git grep` the tree for the old number.
- **A screenshot shows what was on screen when it was taken.** Say only that about it. A panel that had closed, a
  toast that had gone, are not in the shot, whatever the scenario meant to show (#185).
- Environment: `export PATH="$HOME/.local/share/mise/shims:$PATH" LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`. In the
  worktree run `bin/rails db:prepare` and `bin/rails tailwindcss:build` once.
- Migrations: a migration ships alone, in its own commit on its own branch, ahead of the code. Check the timestamp is
  unique against `db/migrate/` on `origin/main` (duplicate versions already happened; pick one later than every version on main). Regenerate `db/schema.rb`
  by migrating, never by hand; check it reverses with `bin/rails db:rollback:primary` (multi-db app). Don't commit
  incidental `db/cable_schema.rb` / `db/queue_schema.rb` / `db/cache_schema.rb` rewrites.
- Logs and temp files go in your lane folder `/tmp/brain-<item>/` only; other lanes run at the same time.
- A behaviour change (`app/ lib/ config/ db/`) needs a docs change in the same branch (the spec section, or the task's
  checklist `docs/plan/checklists/<id>.md` linked from the task's row).

## Gates
- **The gate list** (A-19), all green before you return:
  - the test files you changed;
  - **the tests of every method you changed, found by its name across `test/`**: a Core method's callers are tested
    elsewhere (an extension's `test/extensions/<name>`, a command's integration test), which is where CI's first red
    sits (#181);
  - **with any new page, route or write, the three sweeps**: `test/integration/live_updates_test.rb` (ids unique on
    every owner page), `test/integration/owner_guard_test.rb` (the owner's bare GET of every owner page succeeds),
    `test/integration/catalog_parity_test.rb` (every write is a command, or listed with its reason). They live outside
    your changed files, so no gate includes them by accident (#185);
  - with any new or changed command, `test/mcp`;
  - `test/static`;
  - the system file of a page you changed, once, `PARALLEL_WORKERS=1`, after `bin/rails tailwindcss:build`;
  - the changed files again under `TZ=UTC`.
  Save their output in your lane folder. Do not run `bin/ci` or the whole suite: the full suite runs once, in Forgejo
  CI, after the push. The pre-push hook (data gate, docs coupling, RuboCop on changed files) runs as it is.
- **Pre-review (A-16)** before pushing the final head: review your own diff (`git diff origin/main...HEAD`) as a
  hostile reviewer against `review-pitfalls.md` and the task's Done-when (its phase-file section or row). Write
  findings as `file:line · harm · fix`, fix the blockers, re-run the area's tests and `test/static`.
- **See each guarding test fail once** (#322): for each new test that guards a rule, break the rule once (flip the
  condition, reorder the stub, add a neighbour row), see the test go red by name, then put it back. The PR's
  Verification section names, per such test, what was broken and the failure it gave. **One mutant per new rule: no
  campaigns** (#117).
- Before the PR, for each command new or changed, compare what the catalog and `brain://contract` promise with what
  the model does, in every presence. For every field that carries the owner's text or a secret, list where it can be
  copied (Event, log, filtered params, WAL, MCP answer) and test with a known secret (`review-pitfalls.md` 57–58).

## Git
- You own git in your worktree only. If you use helper subagents, they never commit or push.
- Commit as the app identity: `git -c user.name=BVLCQ -c user.email=73886627+BVLCQ@users.noreply.github.com commit`.
- One commit per task/item, trailers: `Task: <id>`, the row's id (`P4-10`, or `P4-08d` for a part of a split task),
  or `Trivial: <why>` for a non-plan follow-up; `Issue: #<n>` only for a bug or an exact change that has an issue;
  then `Co-Authored-By:` with the model that built it. Message in English.
- Push with `git push -u origin <branch>`; `--force-with-lease` only to replace your own lane's stale remote branch.
  Never `--no-verify`, never plain `--force`, never push to `main`, never merge anything.
- Stash stack is shared across worktrees: never bare `git stash`. Use a WIP commit if you must set work aside.

## Evidence (A-17): NOT the builder's job
Do not capture screenshots or recordings. The driver has a light agent capture them once the review approves:
desktop light plus mobile for each changed screen, dark only if colours or theme change, and a recording only for
multi-step flows. In the PR body, list the screens your change touches and the flows worth recording, under "Evidence to
capture". PRs with no UI include a short terminal transcript of the main behaviour (A-17).
- For a UI change, commit the evidence scenario the light agent will run: `test/evidence/<task-id>.json`, in the shape
  `script/evidence/capture` reads (see the existing ones in test/evidence/). It covers each changed screen, its states,
  any demo seed it needs, and a real assertion per shot (page text or selector), so the capture judges itself.
  The capture script defaults `themes` to light and dark, so set `"themes": ["light"]` unless the PR changes colours or
  the theme, and set `"video"` only for a multi-step flow.
- Never touch ports 8790 (the owner's installed Brain), 8787 (Brain 2), 8105 (the AI-Builder platform's deployed Brain, the live copy of `main` the deployer serves) or 1234 (LM Studio: never stop it, never load or unload its models), the owner's data dirs, his Hindsight containers or the platform services. Never use, stop or kill any of them.

## Do NOT open the PR
PR slots are capped at four (A-16); the driver opens it. Instead write the PR body to `/tmp/brain-<item>/pr-body.md`
with these sections: Summary · Change guide · Verification (real commands and their real output) · UI evidence table
(file names from your evidence folder; the driver uploads) · Scope table (items delivered, each commit's sha) ·
Pitfalls touched · **New pitfalls** (the trap, where it bit, the rule; no entry number) · Ambiguities and the reading
taken · Reference apps cited. Add the Jira card key if
`docs/plan/jira-cards.md` has one for the task. End the body with
`🤖 Generated with [Claude Code](https://claude.com/claude-code)`.

## Return (your final message)
Branch, head sha (pushed), the area tests' and `test/static` results (last lines), the PR body path, evidence files,
and anything left undone or doubtful. Keep it short.

## PR body keywords
A plan task is done by its `Task:` trailer on `main`, never by an issue; name it by its id. For a bug PR: Forgejo
closes an issue on "close/closes/fix/fixes/resolve #N" anywhere in a merged PR's body, even inside "the code PR
closes #N". Only the PR that finishes the fix may contain such a phrase. A partial PR names its issue as "Part of #N"
and never uses those verbs next to an issue number.
