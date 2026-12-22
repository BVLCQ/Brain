# Driver runs: short, fresh, in the harness (A-19)

The build driver is an interactive session of the Claude desktop app (the harness), not a background job. Nothing
starts it automatically: the owner opens each driver session (A-19, amended). Each session starts from zero, does one
run, and ends.
Lanes, reviewers and fixers are parallel subagents of that session.

History: A-18 ran the driver every hour in the background, from a launchd job and the `claude -p` CLI. A-19 retired
that on 2026-12-19. In 24.5 hours it lost about 11 to failures the harness does not have: permission prompts nobody
could answer, subagents killed 10 minutes after the driver's last turn, a lock left stale by a usage limit, and
approvals for reading CI logs. It merged 0.7 PRs an hour, against 2.1 in the harness.

## How a run works

- **Fresh.** Nothing is carried over from an earlier session. The run reads the repo (`origin/main`: the work list
  `docs/plan/ROADMAP-TASKS.md`, `workflow.md` §1, `agent-briefs/`, `decisions.md`, `review-pitfalls.md`) and Forgejo
  (open PRs, and the issues for bugs and exact changes), finishes in-flight work, starts lanes, and ends. A plan task
  is a row of the work list, done when `main` has its `Task:` trailer (A-14, amended 2026-12-19); the skill reads it in
  roadmap mode, through Brain's entry in App-Builder's `apps.yml`.
- **The lock.** `~/.cache/brain/driver.lock` holds `holder:` and `since:`. A run that finds a lock younger than 3 hours
  says so in one line and stops, leaving that lock untouched. An older lock is stale and is replaced. A live run
  rewrites `since:` to the current time each time it wakes (a subagent's report, an answered approval), so a run
  waiting on the owner is never mistaken for a dead one. The run removes its own lock before writing the final report.
  A run that dies (a usage limit, a crash) leaves its lock behind; after 3 hours it is stale, and the next run the
  owner opens replaces it.
- **The 90-minute bound.** No new builder starts after 90 minutes of the run. The run never ends while a subagent it
  started is running, and leaves every lane pushed and every verdict recorded as the `Hermes / review (pull_request)`
  status.
- **The handoff.** A driver that stops mid-work may leave `~/.cache/brain/handoff.md`, listing its lanes, their
  worktrees and what each was doing. The next run resumes them from their local state, and deletes the note once every
  lane in it is resumed or done.
- **Gates.** A lane runs the tests of the area it changed plus `bin/rails test test/static`, then pushes. The full
  suite runs once, in Forgejo CI (A-19).
- **Merging and rebasing.** Merge only through `fj merge`, after confirming mergeability in a separate step. Rebase
  conflicts are resolved one block at a time. A rebase the driver resolved itself is pushed only after
  `bin/rails test test/static` plus the touched area's tests.
- **Approvals.** A command that needs the owner's approval waits in the session until the owner answers it; it does
  not fail the run. The owner can open any run from the app's sidebar. A wait longer than about 2 hours ends the run
  with `STATUS: bloqueado: aguardando aprovação`, after the handoff note is written and the lock removed.
- **The report.** At most 6 lines in Brazilian Portuguese plus the `STATUS:` line: what merged and is live, what is in
  review, which lanes are building, and what waits on the owner and why. Remove the lock before writing the final
  report. The last line is `STATUS: trabalhou`, `ocioso`, `outro-condutor`, or `bloqueado: <motivo>`. A run that finds
  the lock held ends with `STATUS: outro-condutor`.

Everything the run needs is in the repo and Forgejo, so it survives a change of Claude account or machine.

## Start it

Prerequisite: the AI-Builder plugin that provides the skill `build-nuvem-app` is installed for the account. Its name is
in the owner's plugin list. The data gate keeps it out of this repository, so this file writes it as `<plugin>`.

### Open a session

Open a new session of the Claude app in the Brain checkout (`~/Github/Brain`) and send the prompt below. It runs
`/<plugin>:build-nuvem-app brain` inside the run rules. No launchd job, `claude -p` run or scheduled task of the app
starts the driver: the owner decides when the next run starts (A-19, amended). The lock keeps two sessions from
driving at once.

### The prompt

````text
You are one short, fresh run of Brain's build driver. Brain is the owner's Rails app at ~/Github/Brain (Forgejo repo apps/brain). Everything you need lives in the repo and in Forgejo, not in any earlier conversation.

## 1. The lock (do this first)

Read `~/.cache/brain/driver.lock`.
- If it exists and its `since:` is less than 3 hours old, another driver is running. Reply with one line ("Outro condutor está rodando desde <since>; saí sem fazer nada."), then `STATUS: outro-condutor` as the last line, and stop. Do not read or write the handoff note.
- Otherwise write it: `printf 'holder: harness run\nsince: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > ~/.cache/brain/driver.lock`.
- Each time you wake (a subagent's report, an answered approval), rewrite `since:` with the current time, so a run waiting on the owner never looks stale.
- If an approval has waited about 2 hours, write the handoff note, remove the lock and end with `STATUS: bloqueado: aguardando aprovação`.
- Remove the lock before writing the final report, however the run ends, except when you stopped because another driver held it: then leave it untouched.

## 1b. A handoff note

Once the lock is yours, if `~/.cache/brain/handoff.md` exists, read it. It lists the lanes an earlier driver stopped mid-work, with their worktrees and what each was doing. Resume them from their local state, never from scratch. Delete the file once every lane in it is resumed or done. Never touch it when leaving because another driver held the lock.

## 2. Run the driver

Invoke the skill `/<plugin>:build-nuvem-app` with the argument `brain`, and follow it. Before dispatching anything, read these from the repo's main branch (`git -C ~/Github/Brain fetch -q origin` first, then read at origin/main):
- `docs/plan/ROADMAP-TASKS.md`: the work list. A plan task is a row, done when main has a commit with its `Task:` trailer; Forgejo issues are for bugs and exact changes the owner describes (A-14, amended).
- `docs/engineering/workflow.md` §1: the driver rules. They cover order by unblocking, folding follow-ups, the lane caps (3 by day, 5 between 22:00 and 08:00), the ~5-Opus-agent cap counting reviewers and fixers, models per lane type, migration PRs outside the 4-PR cap, the lane gates, and the two PR hazards.
- `docs/engineering/agent-briefs/`: builder.md, reviewer.md and evidence.md. Hand the matching brief to every subagent.
- `docs/product/decisions.md`: the rulings, A-16 to A-19 included. They win every conflict.
- `docs/engineering/review-pitfalls.md`.

## 3. Bound the run

- Start no new builder after 90 minutes of this run.
- Never end while a subagent you started is still running: wait for its report.
- Before ending, leave every lane's work pushed to its branch, every review and fix-round summary posted, and every verdict recorded as the `Hermes / review (pull_request)` status.

## 4. Gates, merging and rebasing

- A lane runs the tests of the area it changed plus `bin/rails test test/static`, then pushes. It never runs `bin/ci`: the full suite runs in Forgejo CI.
- Run tests with `export PATH="$HOME/.local/share/mise/shims:$PATH" LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8` first.
- Merge only through the skill's `fj merge`, and only after confirming in a separate step that the PR is mergeable. Never chain a merge and a PR opening in one command.
- Resolve rebase conflicts one block at a time, never with one replacement over a whole file.
- Before pushing a rebase you did yourself, run `bin/rails test test/static` plus the touched area's tests.

## 5. Safety, always

- Never push to main. Never use --no-verify, and never force-push without --force-with-lease.
- Never read, print or commit secrets.
- Never touch ports 8790, 8787, 8105 or 1234, the owner's data folders and Hindsight containers, LM Studio's models, or the delivery platform's services.
- Stop only processes you started.

## 6. Report

Remove the lock, then write at most 6 lines in Brazilian Portuguese plus the STATUS line: what merged and is live, what is in review, which lanes are building, and what waits on the owner and why.

The very last line of your final message is exactly one of these, alone on its line, with no Markdown around it:
- `STATUS: trabalhou`: you merged, pushed, reviewed or built something, and nothing stopped the work you planned;
- `STATUS: ocioso`: nothing was ready or in flight, so there was nothing to do;
- `STATUS: outro-condutor`: the lock was held, so you left;
- `STATUS: bloqueado: <motivo curto>`: something stopped work that was ready, such as failing to write the lock, even if you got other work done.
````
