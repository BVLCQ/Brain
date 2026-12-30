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
- **One review, one fix** (the owner, 2026-12-28, A-20). There is no second review to catch what the fix missed: a fixer
  answers every blocker and CI's red in one round and one push, and says why for any finding that does not hold.

## Build
- Test first for every rule and invariant the item touches; cover every presence (owner, agent, agent relaying the
  owner, unattended) where it applies, boundaries (empty, max, invalid, unicode incl. U+2028/U+2029/U+0085).
- Tests never depend on the machine: CI runs in `Etc/GMT+3`, in a container. A test that proves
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
- **Run the test files you wrote or changed, and nothing else** (A-20). Not the area, `test/static`, the sweeps, a second
  zone, `ci-here` or `bin/ci`, and never in a queue behind another lane. Forgejo CI runs everything, once, on the PR, and
  its red is an ordinary fix. A system file you changed needs `bin/rails tailwindcss:build` first. The pre-push hook (data
  gate, docs coupling, RuboCop on changed files) runs as it is.
- **A test that waits runs five times** (#431). When you wrote or changed a test that starts, signals or waits for a process,
  or that waits on a page, run that file alone five times in a row, each with another seed, in place of A-20's one run of it:
  `for n in 1 2 3 4 5; do bin/rails test test/system/x_test.rb --seed $RANDOM || break; done`. One failure in five is a
  failure, to be understood and never run again to green. It is that file only: every other file still runs once, and A-20
  wins wherever this seems to ask for more. The Verification section gives the five seeds.
- **Name in the PR body what CI must prove for you**: with a new page, route or write, the three sweeps
  (`live_updates_test`, `owner_guard_test`, `catalog_parity_test`); with a new command, `test/mcp`. Read them as you
  write, since they are where CI's first red sits (#181, #185).
- **Pre-review (A-16)** before pushing the final head: review your own diff (`git diff origin/main...HEAD`) as a
  hostile reviewer against `review-pitfalls.md` and the task's Done-when (its phase-file section or row). Write
  findings as `file:line · harm · fix`, fix the blockers, and run the test files that changed. Once: it is a reading, not a round.
  - **One more probe, for each wait in a test you changed** (#431): what is waited for and what is asserted next are the
    same fact. A lock that is free is not a process that is gone; content on screen is not a frame that has loaded. Five
    green runs on a Mac do not show every race of a busy Linux, so this is read even when they pass
    ([`testing.md`](../testing.md) §9, `review-pitfalls.md` 133 and 134).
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
Branch, head sha (pushed), the results of the test files you ran (last lines), the PR body path, evidence files,
and anything left undone or doubtful. Keep it short.

## PR body keywords
A plan task is done by its `Task:` trailer on `main`, never by an issue; name it by its id. For a bug PR: Forgejo
closes an issue on "close/closes/fix/fixes/resolve #N" anywhere in a merged PR's body, even inside "the code PR
closes #N". Only the PR that finishes the fix may contain such a phrase. A partial PR names its issue as "Part of #N"
and never uses those verbs next to an issue number.
