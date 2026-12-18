# Driver runs: short, fresh, scheduled (A-18)

The driver is not one long session. A 10-hour session re-reads a huge context on every step, which costs time and the
5-hour usage window. Instead, a scheduled run starts every hour, from zero, and ends.

## How a run works

- **Fresh.** Nothing is carried over. The run reads the repo (`origin/main`: `workflow.md` §1, `agent-briefs/`,
  `decisions.md`, `review-pitfalls.md`) and Forgejo, finishes in-flight work, starts lanes, and ends.
- **The lock.** `~/.cache/brain/driver.lock` holds `holder:` and `since:`. A run that finds a lock younger than 3 hours
  says so in one line and stops; an older one is stale and is replaced. The run removes it as its last act.
- **The 90-minute bound.** No new builder starts after 90 minutes of the run. It never ends while a subagent it started
  is running, and leaves every lane pushed and every verdict recorded as the `Hermes / review (pull_request)` status.
- **Merging and rebasing.** Merge only via `fj merge`, after confirming mergeability in a separate step. Rebase
  conflicts are resolved one block at a time, and a self-made rebase is pushed only after `bin/rails test test/static`
  plus the touched area's tests.
- **The report.** At most 6 lines in Brazilian Portuguese: what merged and is live, what is in review, which lanes are
  building, and what waits on the owner and why.

Everything the run needs is in the repo and Forgejo, so it survives a change of Claude account or machine.

## Recreate it under any account or machine

Prerequisite: the AI-Builder plugin that provides the skill `/build-nuvem-app` must be installed
for the account (its name is in the owner's plugin list; the data gate keeps it out of this repository). The prompt, verbatim:

````text
You are one short, fresh run of Brain's build driver. Brain is the owner's Rails app at ~/Github/Brain (Forgejo repo apps/brain). Everything you need lives in the repo and in Forgejo, not in any earlier conversation.

## 1. The lock (do this first)

Read `~/.cache/brain/driver.lock`.
- If it exists and its `since:` is less than 3 hours old, another driver is running. Reply with one line ("Outro condutor está rodando desde <since>; saí sem fazer nada.") and stop.
- Otherwise write it: `printf 'holder: scheduled run\nsince: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > ~/.cache/brain/driver.lock`.
- Remove it as the very last thing you do, however the run ends.

## 2. Run the driver

Invoke the skill `/build-nuvem-app` with the argument `brain`, and follow it. Before dispatching anything, read these from the repo's main branch (`git -C ~/Github/Brain fetch -q origin` first, then read at origin/main):
- `docs/engineering/workflow.md` §1: the driver rules. They cover order by unblocking, folding follow-ups, the lane caps (3 by day, 5 between 22:00 and 08:00), the ~5-Opus-agent cap counting reviewers and fixers, models per lane type, migration PRs outside the 3-PR cap, and the two PR hazards.
- `docs/engineering/agent-briefs/`: builder.md, reviewer.md and evidence.md. Hand the matching brief to every subagent.
- `docs/product/decisions.md`: the rulings, A-16, A-17 and A-18 included. They win every conflict.
- `docs/engineering/review-pitfalls.md`.

## 3. Bound the run

- Start no new builder after 90 minutes of this run.
- Never end while a subagent you started is still running: wait for its report.
- Before ending, leave every lane's work pushed to its branch, every review and fix-round summary posted, and every verdict recorded as the `Hermes / review (pull_request)` status.

## 4. Merging and rebasing

- Merge only through the skill's `fj merge`, and only after confirming in a separate step that the PR is mergeable. Never chain a merge and a PR opening in one command.
- Resolve rebase conflicts one block at a time, never with one replacement over a whole file.
- Before pushing a rebase you did yourself, run `bin/rails test test/static` plus the touched area's tests, with `LANG=en_US.UTF-8`.

## 5. Safety, always

- Never push to main. Never use --no-verify, and never force-push without --force-with-lease.
- Never read, print or commit secrets.
- Never touch ports 8790, 8787, 8105 or 1234, the owner's data folders, his Hindsight containers, LM Studio's models, or the delivery platform's services.
- Stop only processes you started.

## 6. Report

At the end, write at most 6 lines in Brazilian Portuguese: what merged and is live, what is in review, which lanes are building, and what waits on the owner and why. Then remove the lock.
````

Schedule it in one of two ways.

### (a) The Claude desktop app's Scheduled tasks

Create a task named `brain-driver-hourly` with the prompt above, repeating hourly (cron `0 * * * *`), in the Brain
checkout. It runs with the account signed in to the app, while the app is open and the Mac awake (a run missed while
the app was closed starts when it opens). Each run is a session in the sidebar the owner can open. Choose the task's
permission mode on its page (Edit), so a run nobody answers does not stall on a prompt.

### (b) launchd or crontab with the CLI

This uses whatever account the `claude` CLI is logged into (`claude auth login`), and runs without the app open. Save
the prompt to a file (for example `~/.config/brain/driver-prompt.md`), then run it hourly from `~/Github/Brain`, with
`claude -p "$(cat ~/.config/brain/driver-prompt.md)"` and its output appended to a log under `~/.cache/brain/`. On
macOS that is a launchd agent with `StartCalendarInterval` (`Minute` 0); elsewhere, a crontab line.

The wrapper script that launchd or cron starts must do two more things:

- **Put docker on `PATH`.** The Forgejo client reads CI job logs with `docker exec` inside the Forgejo container. On
  macOS with OrbStack or Docker Desktop, docker lives in `/usr/local/bin`, which a launchd agent's minimal `PATH` lacks.
  Without it, every headless run fails to read a red CI log, and red PRs wait for an interactive run.
- **Release a dead run's lock.** A run that dies (the usage limit, a crash) never reaches the prompt's last step, and
  its lock then blocks every run for 3 hours. After `claude` exits, the wrapper removes the lock when its holder is the
  scheduled run's. Under launchd that is safe, because launchd never starts a job that is still running: a run still
  going at the next hour makes launchd skip that hour. Cron does start overlapping runs, so a crontab line wraps the
  script in `flock -n`. A lock an interactive session took has another holder, and stays.
  The wrapper also fails the run, with a notification, when `claude` exits non-zero, and says so when the cause was
  the usage limit.

A headless run cannot answer a permission prompt, so the commands the driver runs must be allowed beforehand, in the
owner's Claude Code settings (an allow list: git, `bin/ci`, `bin/rails`, the platform's Forgejo client, edits inside the
repository and the lane worktrees). That is the owner's decision. Never schedule it with a mode that skips every
permission check.
