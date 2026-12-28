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
  owner opens replaces it. **The lock is per machine**: it cannot see a run on another computer, so never drive one
  repository from two machines at once. A driver that hands over to another machine ends its run there first, with
  every lane pushed or merged and the lock removed.
- **The 90-minute bound.** No new builder starts after 90 minutes of the run. The run never ends while a subagent it
  started is running, and leaves every lane pushed and every verdict recorded as the `Hermes / review (pull_request)`
  status.
- **The handoff.** A driver that stops mid-work may leave `~/.cache/brain/handoff.md`, listing its lanes, their
  worktrees and what each was doing. The next run resumes them from their local state, and deletes the note once every
  lane in it is resumed or done.
- **Gates.** A lane runs the test files it wrote or changed, then pushes. Forgejo CI runs everything, once, on the
  PR (A-20).
- **Merging and rebasing.** Merge only through `fj merge`, after confirming mergeability in a separate step. Rebase
  conflicts are resolved one block at a time. A rebase the driver resolved itself is pushed after the
  test files a conflict touched.
- **Approvals.** A command that needs the owner's approval waits in the session until the owner answers it; it does
  not fail the run. The owner can open any run from the app's sidebar. A wait longer than about 2 hours ends the run
  with `STATUS: bloqueado: aguardando aprovação`, after the handoff note is written and the lock removed.
- **The report.** At most 6 lines in Brazilian Portuguese plus the `STATUS:` line: what merged and is live, what is in
  review, which lanes are building, and what waits on the owner and why. Remove the lock before writing the final
  report. The last line is `STATUS: trabalhou`, `ocioso`, `outro-condutor`, or `bloqueado: <motivo>`. A run that finds
  the lock held ends with `STATUS: outro-condutor`.

Everything the run needs is in the repo and Forgejo, so it survives a change of Claude account or machine.

**A handover is a clean stop, not a note.** The next run starts from zero and reads the repo and Forgejo, so a driver
that stops leaves nothing behind that only it knows: every lane is merged or pushed to its branch with its verdict
recorded, the questions for the owner are in `docs/plan/QUESTIONS.md`, a plan a lane will need is in
`docs/plan/plans/`, and the lock is removed. The handoff note (`~/.cache/brain/handoff.md`) is only for lanes whose
work stayed in a worktree on that machine.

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
- `docs/product/decisions.md`: the rulings, A-16 to A-20 included. They win every conflict.
- `docs/engineering/review-pitfalls.md`.

## 3. Bound the run

- Start no new builder after 90 minutes of this run.
- Never end while a subagent you started is still running: wait for its report.
- Before ending, leave every lane's work pushed to its branch, every review and fix-round summary posted, and every verdict recorded as the `Hermes / review (pull_request)` status.

## 4. Gates, merging and rebasing

- A lane runs the test files it wrote or changed, then pushes (A-20). Forgejo CI runs everything else, once, on the PR. No brief of yours asks a lane for more.
- Run tests with `export PATH="$HOME/.local/share/mise/shims:$PATH" LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8` first.
- Merge only through the skill's `fj merge`, and only after confirming in a separate step that the PR is mergeable. Never chain a merge and a PR opening in one command.
- Resolve rebase conflicts one block at a time, never with one replacement over a whole file.
- Before pushing a rebase you did yourself, run the test files a conflict touched, if any.
- One review and one fix per PR (A-20): the review starts with CI, one push answers both, and the fixed head merges on green CI.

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

## From Claude Code, or from another machine

A run does not depend on the Claude desktop app or on the plugin's skill. The review and the merge are the run's own:
its reviewer subagent and its call through the client.

**Two ways to work from a second machine.** Each Mac that runs the delivery platform has its own Forgejo, and a
mirrored `main` is all they share (the platform's runbook, "One app on two Macs", in the App-Builder
repository's `docs/RUNBOOK.md`). So before choosing:

- **The same Forgejo** (the short path). The second machine clones from the Forgejo that already holds the
  repository, over the owner's tailnet, with a credential to push and a token to call its API. Every pull request,
  issue and CI run stays where it is. CI keeps running on the machine that hosts the runner; a second machine adds
  lanes, not CI.
- **The platform installed there** (the platform's own way, by the App-Builder repository's `INSTALL.md`): that machine gets its own Forgejo,
  its own runner for the app and its own deployer. It brings CI capacity with it, and it costs this: pull requests,
  issues, branches and CI runs do not travel, only a merged and mirrored `main`. Merge or close everything open on
  the machine you leave first (`bin/sync-main <slug> --check` there must say `equal`), re-file on the new Forgejo
  every issue that must stay open, and read the runbook's paragraph on the build lock, so two Macs never build the
  same app at once.

**On the new machine, once**

- A clone of the repository and a credential to push to `origin`. The clone URL is whatever `git remote -v` prints
  in an existing checkout. Then what `bin/setup` needs: `mise` with the pinned Ruby, `bin/setup`, and
  `bin/rails tailwindcss:build` once.
- The private term list at its path ([`workflow.md`](workflow.md) §4), copied by the owner by hand. It never travels
  through a chat, a commit or a pull request. Without it the hooks stop, and say how to create it.
- A way to make four Forgejo calls: list the open pull requests and issues, read the checks of a head, post a
  comment, and merge. The platform's client `fj` makes them where it is set up (its machine file and a Keychain
  token: macOS today). Elsewhere they are Forgejo's own API, with a token the owner creates for that machine and
  keeps out of the repository, and its web pages. A review's verdict is a comment on the pull request and a commit
  status on the head, with the context `Hermes / review (pull_request)`.
- The machine that hosts Forgejo and the deployer stays on and awake, or nothing is tested, merged or deployed. If
  the platform is installed on the new machine too, each machine hosts its own.

**CI capacity (a recommendation for the first run on a larger machine)**

The owner asked for this to be written down (2026-12-25). Every job of this repository runs on the `ci` label inside
a container: the install job in `ubuntu:24.04`, the rest in the image `vars.CI_IMAGE` names, pinned by digest. The
platform keeps **one runner per repository**, and `bin/runner check` requires it to be alone on its repo, so a
second runner for the same Forgejo is not something to register by hand. In order:

1. **Read first:** in the App-Builder repository, `docs/RUNBOOK.md` ("What runs where", "One app on two Macs") and
   `INSTALL.md`. They decide which of the two ways above applies.
2. **The short path, no platform change:** on the machine that hosts the runner, once it no longer runs lanes, set
   the app's `ci_capacity` to 2 in the active `apps.yml` (it was 2 until 2026-12-23, and was lowered to 1 when
   lanes shared the machine). Measure before and after (`uptime`, idle CPU, swap, a run's time alone against
   overlapped): the runner shares that machine with the deployer and, today, three other apps' runners. Apply it as
   the platform's runner procedure says: `bin/runner ensure <slug>`, a restart of `runner-<slug>` in a window with
   no job running, then `bin/runner check <slug>`.
3. **Real headroom:** the platform installed on the new machine, by its `INSTALL.md`. Bootstrap creates that
   machine's own runner for the app; set its `ci_capacity` for its cores, the same way. Accept the costs listed
   under "the platform installed there".
4. **Not by hand:** a second runner registered for the same repository on the same Forgejo. It needs a change to the
   platform first (a runner for an app on a second Mac), and that change is the platform's own pull request.

**The prompt**

The prompt above, with three substitutions:

1. "Open a new session of the Claude app" is "start Claude Code in the checkout". `CLAUDE.md` imports `AGENTS.md`,
   so the session already carries the repository's rules.
2. Step 2's skill invocation is replaced by reading, at `origin/main`, the documents that step names. They are the
   whole of the driver's rules: [`workflow.md`](workflow.md) §1 holds the lane caps, the size and the GO, the review
   limits and the merge hazards.
3. Every `fj …` is the client where it is set up, and the same call through the API or the page otherwise.

Lanes, reviewers and fixers are subagents of the session, each in a worktree of its own with its brief from
[`agent-briefs/`](agent-briefs/). The run never starts more of them at once than `workflow.md` §1 allows for its
machine, and never starts a builder on a plan that is not in the repository or in the pull request it will open.

**Sizing on a new machine**

The counts in [`workflow.md`](workflow.md) §1 (lanes in use, agents at once) were measured on the machine that hosts
the platform: 16 GB, running the CI runners and the deployer beside the lanes. They are not the numbers of every
machine. A run on a larger machine sizes itself, as §1 says (the owner, 2026-12-25):

1. Start from the numbers in the table below.
2. Add one lane at a time, and watch three things: the machine's load against its cores, the CI queue (a pull
   request waiting long for a runner means the lanes are ahead of CI, not faster), and the plan's usage window.
3. Keep the count at which all three stayed healthy for a whole run, and write it in the table, in a docs pull
   request, so the next run starts there.

Two things no machine makes larger. The usage window: ten agents at once used it up in 3h50 and killed nine mid-work,
on any hardware. And the CI runners' capacity: a runner serves the Forgejo it is registered to, so more lanes on a
second computer only lengthen the CI queue until capacity is added. The subsection "CI capacity" above gives the
ways, in order, and the one to avoid.

| Machine | Lanes by day · at night | Agents at once | Measured |
|---|---|---|---|
| 16 GB, hosting the CI runners and the deployer | 3 · 5 | about 5 | 2026-12-22, three days of runs |
| MacBook Pro M4 Pro, 24 GB, hosting two CI jobs and the deployer | 3 · not yet | about 5 | 2026-12-25, one run by day: load 10 to 16 on 12 cores |

On that run CI was the limit, not the lanes. With both jobs busy, `CI / test` took 19 to 41 minutes of its 45, and an
approved pull request waited for a slot longer than its tests took. So 3 is where
the next run starts, not a proven count: this one added no lane, and did not measure the usage window.
