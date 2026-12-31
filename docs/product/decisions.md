# Owner decisions

The owner ruled on 143 questions (areas A–M) on 2026-11-30, plus four setup answers. Rulings he added later carry
the next free ID in their area (A-10 … A-20, B-16 … B-18, D-11 … D-14, H-09, J-08, J-09, N-14), section N (extensions) was added on 2026-12-11, and section P (the clickable prototype) on 2026-12-15. **These rulings win every
conflict.** If a spec, plan, ADR, mockup or habit disagrees with a ruling, the ruling is right. Fix the other text
in the same PR.

Do not reopen a ruling. If following one gives a clearly wrong result, do three things:

1. Stop that task.
2. Write the conflict, with evidence, in [`docs/plan/QUESTIONS.md`](../plan/QUESTIONS.md).
3. Carry on with the next task.

How to read the table:

- **Ported** means the behaviour matches Brain 2 (the oracle), rebuilt in Rails.
- **(also Brain 2)** marks rows the owner wants in Brain 2 too. Those rows are tracked as issues in the Brain 2
  repository, not here.
- The wording here is neutral. The original table, with the owner's own notes, is private.

Where a ruling needed interpretation, the interpretation is an ADR in [`docs/adr/`](../adr/). Each one is marked
*interpretation*, and the owner may overrule it.

## Setup answers (2026-11-30)

| Topic | Answer |
|---|---|
| Repository | `BVLCQ/Brain`, public, new. Brain 2 stays in its own repository. |
| Google | Brain **never signs in to Google**. The agent's own Google connector reads and writes Calendar, Drive and Docs, one approved door run at a time. No API keys, no OAuth client, no Google Cloud project (J-01; Q-01 of 2026-11-30; [ADR-0007](../adr/0007-google-through-the-agents-connector.md)). |
| Builder | Hermes (Claude Opus 5.5, effort high), working at any time of day. It starts from [`docs/MASTER-PROMPT.md`](../MASTER-PROMPT.md). |
| Language | Code, comments, commits and docs are in English. Product copy is PT-BR and lives only in the locale files. |

## A. How the build runs

| ID | Decision |
|---|---|
| A-01 | Start Brain 3 now as a vanilla Rails app. SQLite is the truth, and Active Record does the work ([ADR-0001](../adr/0001-active-record-is-the-truth.md)). Build an app DHH would be proud of and glad to work on. The 37signals open-source apps (Fizzy, Campfire, Writebook) are the reference ([`sota.md`](../engineering/sota.md)). |
| A-02 | This repository is the revised package. The spec and the plan follow these rulings. |
| A-03 | There is no calendar estimate. Progress is measured in work items: every plan task is a card in the owner's tracker, and the PR title starts with the task ID (with A-14: a scope PR's title starts with its task IDs). |
| A-04 | Brain 2 gets bug fixes only from the first Brain 3 commit on. The exceptions are the rows marked *(also Brain 2)*. **Reconfirmed 2026-12-09** (Q-08): no new Brain 2 features. The features merged before the reconfirmation (2.67.0 to 2.69.x) are carried into Brain 3 ([`12-v2-defects-and-fixes.md`](../reference/v2/12-v2-defects-and-fixes.md)), and the import oracle is pinned at `cedf8dd`. |
| A-05 | Brain 3 is a different app in its own repository. Brain 2 keeps its repository and its update channel. |
| A-06 | The owner is both acceptance users. **User 1** imports his real data on his main machine. **User 2** is a fresh install on a second, clean machine, which is the installer's acceptance test. |
| A-07 | No personal or company information goes into the repository, issues, PRs, fixtures, screenshots or logs. Examples use the bakery demo: "Forno & Farinha" and its cast (`voce`, `marina-demo`, `heitor-demo`, `sonia-demo`, `caio-demo`). |
| A-08 | PRs merge with no human approval once their checks pass on the current head (M-04). Until P0-09 the building agent merges its own PRs once CI is green and Bugbot has approved the head; after it, the pipeline's merge check merges (A-11). |
| A-09 | *(Amended by N-01, N-06.)* Changing Brain's code is this repository's development process, not an app feature. Users install releases and send ideas through the feedback door (J-06; *dropped by P-07: ideas go to the owner's Feed my app Back*). A developer who also uses Brain runs two instances: the installed app with real data, and a development checkout with demo data. |
| A-10 | Brain runs the **latest stable** Ruby and Rails, pinned to exact versions, and adopts each new stable release ("We should use the latest stable", 2026-11-30). Previews, betas and release candidates are never used. How and when an upgrade lands: [`stack.md`](../engineering/stack.md), "Version policy". |
| A-11 | Brain moves to the owner's local delivery pipeline (2026-12-04). Forgejo is the source of truth; `BVLCQ/Brain` on GitHub stays public as a one-way mirror of `main` and the version tags, so the install URL and GitHub Releases keep working. The Hermes reviewer replaces Cursor Bugbot (M-04). [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md); takes effect with P0-09. |
| A-12 | Brain's Forgejo runner runs every PR gate: checks, tests, system tests, the data gate, import parity and a clean Ubuntu arm64 install. GitHub Actions, on the mirror, keeps only post-merge and scheduled jobs: the macOS tests and clean install, the release matrix and the weekly jobs. |
| A-13 | Each merge deploys a bakery-demo preview to Dokku, on the tailnet only, so the owner can check changes from his phone. `DEPLOY` stays off until his `go`. The preview is not a server mode (B-01); the owner's real Brain stays the installed app. |
| A-14 | *(Amended 2026-12-19, the owner: the work list lives in the repository, in the "Tarefas" table of [`docs/plan/ROADMAP-TASKS.md`](../plan/ROADMAP-TASKS.md), so Brain can be built from any Mac with GitHub and App-Builder, and the GitHub mirror keeps it as a backup. A plan task is a row of that table, done when `main` has a commit with its `Task:` trailer. Forgejo issues remain for bugs, exact changes the owner describes, and discussion. The four options and the recommendation move into the task's checklist, or its row cites the ruling that decides.)* The pipeline's rules apply in full to the plan: every task is an issue with four options and a recommendation, every UI change gets four variations before code, and tasks are **batched by scope**, one PR per scope and one commit per task. |
| A-15 | GitHub Issues stay the public intake (the feedback door, user 2). A scheduled sweep copies each new one into a Forgejo issue with a link back, and comments on GitHub when its fix reaches the mirror. |
| A-16 | *(Amended by A-19, 2026-12-19: the two machine-wide `bin/ci` slots are retired; a lane runs its area's tests and `test/static`, and only Forgejo's CI runs the whole suite.)* *(Amended 2026-12-22, the owner, improvement cycle 1 (proposal 2, option A): up to **four** PRs are in flight; migration-only PRs still do not count (A-18, whose "three" reads as this cap). Why: one CI slot behind two lanes serialised the PRs while 17 items stood ready, and the CI runner's second slot arrives first (App-Builder PR #10, `ci_capacity: 2`); the review bar stays — each PR keeps its reviewer and its fix round, within A-17's total.)* **Delivery pace** (2026-12-16, the owner: "aplique todas as recomendações"). Up to **three** PRs are in flight (was two). On a machine, **at most two `bin/ci` run at a time** (a two-slot machine-wide lock; lanes still build in parallel; the owner chose two over one the same evening, since `bin/ci` leaves cores idle in its serial steps and two fill each other's gaps). Before a lane opens its PR, it runs a **pre-review**: a reviewer's pass over its own diff, against [`review-pitfalls.md`](../engineering/review-pitfalls.md), fixing the blockers in the lane. Security-, data- and command-layer work gets the most careful agents; UI and docs work may use lighter effort. Lanes and merges go in the order of how many tasks each unblocks, a review follow-up rides in the next lane of its area, up to three lanes run by day and five between 22:00 and 08:00 (a lane is not a PR), and every agent runs on the most capable model, with high effort also for the owner's data on disk and extensions' runtime (the owner, 23:25: "Aplica"; [`workflow.md`](../engineering/workflow.md) §1). *(Amended 2026-12-25, the owner: "Maybe we shouldnt cap it as the M3 standards and let Claude disconver the optimal path." The counts are sized per machine, not for every machine. The three and the five, and A-17's agent total, were measured on the 16 GB machine that hosts the CI runners and the deployer; on a larger machine the driver finds the optimum itself: it starts from these numbers, adds one lane at a time, and keeps the count at which the load, the CI queue and the usage window all stayed healthy for a whole run. What no machine makes larger: the usage window (A-17) and CI capacity, which a runner gives the Forgejo it is registered to. This is his ruling, and no question is open on it ([`workflow.md`](../engineering/workflow.md) §1).* |
| A-17 | **Token budget, model routing and lighter evidence** (2026-12-17, the owner, after the night run's analysis: "Vamos aplicar essas recomendações"). Ten agents at once used up the 5-hour usage window in 3h50 and killed nine mid-work, so the window, not the lane count, is the bound. (1) **At most about five Opus agents at once in total**, counting lanes, reviewers and fixers; up to five night lanes (A-16) still build, within that total. (2) **Model routing:** builders and fixers run on the most capable model, and so do reviews of security, owner-data, command-layer and extension-runtime work; small PRs (migration-only, docs, follow-ups, test-only) are reviewed by a lighter model (Sonnet); the driver does trivial rebases itself. (3) **Evidence, reduced for this phase:** captured once, after the review approves, by a lighter agent: desktop light plus mobile (390×844) for each screen the PR changes; dark theme only when colours or the theme change; a recording only for multi-step flows (drag, undo, a gate dialog sequence); no "before" capture from a base server; a fix round recaptures only the screens it changed. A PR with no UI carries a terminal transcript. (4) **Pre-flight sizing:** a task too big for one reviewable PR is split into PRs before its lane starts. (5) **Shared registries:** the test registries every lane appends to (catalog parity samples and controls, `owner_guard` samples, the gates `CATALOG`, `route_pages`) are split into one file per area, as a follow-up task after the in-flight Phase 3 write lanes merge; the driver files its issue. This refines A-16 and the evidence rules of A-14 and M-02 for this phase ([`workflow.md`](../engineering/workflow.md) §1, [`live-testing.md`](../engineering/live-testing.md)). *(Amended 2026-12-25, the owner: the agent total follows the machine, as A-16 now says; the usage window stays the bound on every machine.)* |
| A-18 | *(Amended by A-19, 2026-12-19: part (2)'s hourly scheduled runs are retired; the driver is a harness session the Claude app starts about every 4 hours, with the same lock, bound, handoff and report; no schedule starts it, the owner opens each session (A-19, amended).)* **The driver runs short and fresh** (2026-12-17, the owner, around 08:40, after the morning analysis: "Vamos aplicar todos os pontos de melhoria propostos"). (1) **Migration-only PRs do not count toward the three PRs in flight** (A-16): they are small and ship alone by rule. Every other PR keeps the cap. (2) **The driver runs as short, fresh scheduled runs, not one long session.** Every hour a scheduled run starts a new driver from zero, reads the state from the repo and Forgejo, finishes in-flight work, starts lanes, and ends. It starts no new builder after 90 minutes of its run, never ends while its own subagents are running, and leaves every lane pushed and every verdict recorded. A machine-wide lock (`~/.cache/brain/driver.lock`, stale after 3 hours) keeps two drivers from running at once. Why: a 10-hour session re-reads a huge context on every step ([`driver-runs.md`](../engineering/driver-runs.md)). (3) **Hot shared files are split per area** (issue #300, widened): `config/locales/pt-BR.yml` into `config/locales/pt-BR/<area>.yml`; `test/test_helper.rb` loads `test/support/*.rb` by glob; the shared test registries of A-17. This happens after the in-flight Phase 3 write PRs merge. (4) **Flaky tests first:** a lane fixing a flake that hits other lanes' gates goes ahead of new feature lanes. (5) **Driver-made rebases:** the driver may push a rebase it resolved itself after `bin/rails test test/static` plus the touched area's tests (`LANG=en_US.UTF-8`; the runner exports it, never prefix it); Forgejo CI runs the full suite. Conflicts are resolved one block at a time, never with one replacement over a whole file. (6) **Merging:** the driver confirms a PR is mergeable in its own step before `fj merge`, and never chains a merge and a PR opening in one command. This refines A-16 and A-17 ([`workflow.md`](../engineering/workflow.md) §1). |
| A-19 | *(Amended by A-20, 2026-12-28: a lane runs only the test files it wrote or changed.)* *(Amended 2026-12-19, later the same day, the owner: "Deveria ser tudo pelo harness. nada automático." No schedule starts the driver, not even a scheduled task of the Claude app: the owner opens each driver session. Everything else in (1) and (2) stands.)* **The driver runs in the harness, and only Forgejo's CI runs the whole suite** (2026-12-19, the owner, after the 48-hour diagnosis of the background driver). (1) **The driver runs in the harness, not in the background.** The build driver is an interactive Claude app session (the harness), started by a scheduled task of the Claude desktop app about every 4 hours. Each run is a fresh session that reads the state from the repo and Forgejo. Lanes, reviewers and fixers stay parallel subagents of that session. The launchd job `com.brain.driver-hourly` and its `claude -p` runner are retired. Why: in the 24.5 hours it ran in the background, about 11 hours were lost to failures the harness does not have (headless permission denials with no one to approve, subagents killed 10 minutes after the driver's last turn, a stale lock after a usage limit, approvals for reading CI logs), and it merged 0.7 PRs an hour against 2.1 in the harness. What stays from A-18: short, fresh runs; the lock (`~/.cache/brain/driver.lock`); no new builder after 90 minutes; never ending while a subagent runs; the handoff note; every lane pushed and every verdict recorded before ending; the `STATUS:` line in the final report. What goes: the hourly launchd schedule and the headless command-shape constraints, which existed only because nobody could answer an approval prompt. (2) **Only Forgejo's CI runs the whole suite.** A lane no longer runs `bin/ci` before pushing: it runs the tests of the area it changed plus `bin/rails test test/static`, then pushes. The pre-push hook stays as it is (the data gate, the docs coupling, RuboCop on changed files), and the full suite runs once, in Forgejo CI. A-16's two machine-wide `bin/ci` slots are retired. Why: every PR was tested in full twice, and a local `bin/ci` uses every core (`parallelize(workers: :number_of_processors)`), so concurrent gates slowed each other from about 15 minutes to 70–90. This amends A-16 and A-18 ([`driver-runs.md`](../engineering/driver-runs.md), [`workflow.md`](../engineering/workflow.md) §1). |
| A-20 | **Plan → Build → Review → Fix → Deploy, and one run of the tests** (2026-12-28, the owner, after the measure of the build since 2026-12-25). (1) **One review and one fix.** The review and CI read the same head at the same time; one fix round answers both, in one push; the fixed head merges on green CI, with no second review. The driver reads the fix's diff against the blockers itself. A blocker that is still there and would lose or expose the owner's data, or cannot be undone, sends the task back to the work list; anything else becomes an issue. This replaces the "at most 3 full reviews" of 2026-12-23 (#117). (2) **A lane runs only the test files it wrote or changed**, before it pushes: no area, no `test/static`, no sweep, no second zone, no queue. Everything else is CI's, and a red there is an ordinary fix. This amends A-19 (2). (3) **CI runs everything once, on the PR**: one zone, `Etc/GMT+3`, the owner's offset, and the system tests in four processes. (4) **Nothing is tested again on `main`**: `test-main` confirms in seconds that the same commit passed as a PR's head, and the deployer publishes. Only a commit CI never saw as it is runs the gate there. Why: agents spent about 70% of their time waiting for commands, nearly all of it for tests, most of them local and in one queue; each change ran the whole suite four times (two zones on the PR, the same two on `main`), and in 26 of 31 PRs `main` tested the very commit the PR had. The price, accepted: a failure that shows only on a machine in UTC is seen after the merge, by GitHub's macOS job, which still runs both zones ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §5 and §10, [`workflow.md`](../engineering/workflow.md) §1). |

## B. Product shape, install and operations

| ID | Decision |
|---|---|
| B-01 | *(Kept by N-14, 2026-12-29: the owner may reach his own Brain from his own phone. Brain still listens on this machine alone, for one user, with no server mode.)* Brain 3 is local-only. It is one private app for one user, on that user's machine, with no team mode and no server mode. Team features live in a separate **team hub**, and Brain is its client (section I). |
| B-02 | Rails native, with the fewest moving parts: ERB, Turbo, Stimulus, Propshaft and importmap, with POROs where they help. There is no JavaScript build. One process (Puma with Solid Queue) runs under one login service. |
| B-03 | *(Amended by B-16, 2026-12-16: the click only checks for an update; applying one is the owner's "Atualizar agora".)* *(Amended by Q-12, 2026-12-11: Brain is also an installable web app, a PWA, offered by the wizard step "Instalar como app"; no Electron and no native shell.)* Install is one command, using mise. There is no drag-to-install image and no Windows installer wizard. Brain keeps Brain 2's **app icon** (macOS Dock, Linux launcher, Windows desktop through WSL2). Clicking the icon focuses the Brain that is already open, if there is one. Every click also checks for an update in the background and applies it when one is needed. |
| B-04 | *(Amended by N-02, N-09: Hindsight is the official `hindsight` extension, pre-checked in the wizard.)* Memory works out of the box. When the owner picks local memory, the setup wizard does the whole job, showing each step live: it installs the container runtime if it is missing, starts Hindsight, creates the banks, checks health, and offers **Reparar** on failure. *(also Brain 2)* |
| B-05 | *(Confirmed by Q-11, 2026-12-11: WSL2 is the Windows path, made first class; there is no native Windows build. See N-10.)* Windows is supported through WSL2. The wizard explains WSL2 and checks it. *(also Brain 2)* |
| B-06 | *(Amended by N-10: the clean install also runs on Windows with WSL2.)* An install never fails anonymously. Every step is logged, and the failing step is shown with its message. CI runs a clean install on macOS and on Ubuntu. *(also Brain 2)* |
| B-07 | Health checks fix things. Each check shows its level, the cause in plain words and a button that fixes it. The same checks are available as JSON through the CLI and MCP. *(also Brain 2)* |
| B-08 | Updates come from releases, with automatic switch-back when an update fails. |
| B-09 | Brain runs as one process, not several services. |
| B-10 | While Brain 2 is still installed, the new app is called "Brain 3", listens on port 8790 and registers its MCP server as `brain3`. After the switch it takes the name `brain`. |
| B-11 | Brain launches in PT-BR, with every string in locale files. IDs and enum values (`aberta`, `fazendo`, `em-espera`) are data and stay as they are in every language. |
| B-12 | Settings are screens, not config files. Agents can read and change settings through the CLI and MCP. Secrets never show up in views, logs or agent output. |
| B-13 | *(Amended by N-09: a new step, "O que você quer usar"; by Q-12: a new step, "Instalar como app"; and by P-09: the "Chaves e portas" step merged into the memory step, so the wizard has 11 steps.)* The first run is the **setup wizard** ("configuração"). It is not "onboarding": onboarding means teaching the app, which is a separate thing. It keeps Brain 2's steps minus "Conversa". "Sobre você" and the goals step accept files (an onboarding document, one-pagers) for the agent to extract from. Skipping a step that carries information creates a visible task. |
| B-14 | Routine: the owner sets work shifts, each with a start and an end, and can have several per day (people who also work at night). There are no vacations and no lunch time. The time zone is always the machine's current one. |
| B-15 | "Novidades" is written for non-technical readers: one sentence per version, with the full changelog behind a toggle. |
| B-16 | **The icon's click only checks for an update** (Q-36, A, 2026-12-16; amends B-03). An update it finds waits on Configurações › Atualização e Novidades, and Brain changes version only when the owner presses "Atualizar agora" there. `brain open`, which an agent can also run, never applies one. |
| B-17 | **Releases are not signed for now** (2026-12-16; decided by B-18 on 2026-12-17). Updates check each package's SHA-256 against the release's `SHA256SUMS` and travel over https, but no signature vouches for `SHA256SUMS` itself, so whoever controls the GitHub repository or account could publish a package that runs over the owner's data. The owner accepts that risk until the first public release: before it (P8-12), the owner decides signing again. The signature check is built and turns on when a key is configured. |
| B-18 | **Releases are signed in GitHub Actions** (2026-12-17, the owner's answer B to issue #268; decides B-17). The owner generates an Ed25519 key pair. The private half is a secret of `release.yml` on the public mirror, and the workflow signs each release's `SHA256SUMS` with `script/release sign` and uploads `SHA256SUMS.sig`. The public half ships as `config/release_signing_key.pem`, and from then on the installed Brain refuses a release with no valid signature. The owner chose this over signing on his Mac (A, which was recommended), and accepts its risk: whoever takes over the GitHub account, the repository or a workflow can sign too, so the signature guards against a tampered download or mirror, not against a compromised GitHub. It must be on before the first public release (P8-12). |
| B-19 | **One icon is enough** (2026-12-29). Asked whether Brain's window on the computer should open by itself, without going through the other icon, the owner chose "Sim, um ícone só". So the browser keeps his session, and the installed window (the PWA) opens signed in. The installer's icon stays for who uses a tab and to start a stopped Brain (B-03, Q-12). He was told that whoever uses his user account on the computer opens Brain, as the icon already allowed. He then added: "para ligar o Brain se ele parar -> isso precisa funcionar ao abrir pelo PWA também!" So the window starts a stopped Brain too, with one press (P8-03b). |

## C. Data

| ID | Decision |
|---|---|
| C-01 | SQLite is the source of truth. History and provenance live in an append-only events table, and every backup carries a JSONL export of it ([ADR-0001](../adr/0001-active-record-is-the-truth.md)). |
| C-02 | Brain 2's vault folders are no longer the working model. Original files (uploads, snapshots, transcripts) are kept as files, and everything else lives in the database. Any view can be exported to Markdown ([ADR-0006](../adr/0006-originals-in-active-storage.md)). |
| C-03 | No two-way Markdown. The UI and the keyboard replace ticking boxes in files. |
| C-04 | IDs keep the same prefixes and numbering and are never reused. Brain 2 IDs are imported unchanged, and the old forms (`A-0146`, `G1`, `P3`, `P3.2`) are still accepted as input. Messages (`MSG-`) are dropped as a feature. Later, stakeholders, goals and projects can be imported from, or synced with, the team hub. |
| C-05 | Every fact carries its provenance (`[doc]`, `[observado]`, `[declarado]`, `[sem-fonte]`). The date it happened is kept apart from the time it was recorded. |
| C-06 | One writer: every write goes through domain operations. No other code writes those tables, and a test enforces it. |
| C-07 | *(Amended 2026-12-28, Q-111 A: Brain 2's program may run on a temporary copy to compare the goals. The owner: "Já tem o meu Sim. Depois que a importação bater, pode apagar a cópia temporária.")* *(Amended by N-02: the importer is the official `brain2_import` extension.)* Brain 2 data is imported once: ledger, planning, profile, files and config. Before the switch, a check report lists events by type, open items, IDs and files. The Brain 2 folder stays untouched, as an archive. |
| C-08 | Brain 2 and Brain 3 never run on the same data. |
| C-09 | The planning tree lives in the database, behind the structural gate. Each goal exports to Markdown and HTML into a folder chosen for that goal, replacing the earlier `brain-goal.html` there, so people without Brain can read it. |
| C-10 | The profile stays curated: the agent proposes a change and the owner applies it. |
| C-11 | Backup is a snapshot of the database and the files, kept locally and sent to Drive, with a restore button. |
| C-12 | *Dropped:* an ID migration tool. The importer handles old IDs. |

## D. Approvals and autonomy

| ID | Decision |
|---|---|
| D-01 | **Smarter approvals.** The agent acts alone when all three conditions hold: the change stays inside Brain, it can be undone, and the evidence is a hard signal. Hard signals are a tracker card moved to Done, a PR merged, a meeting that happened, or the owner saying so, including in the agent chat. Everything else stays a proposal ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)). |
| D-02 | Rich auto-close: when the agent closes a task, it writes the summary, links the documents, and explains the win and how it moves the organisation's needle. |
| D-03 | "O que o agente fez sozinho" is a daily list of every automatic action, with its evidence and a one-click undo. Each action also appears in the activity drawer. |
| D-04 | Some things still need the owner: anything that leaves the machine; creating, changing or closing goals and projects; deletes and merges (except duplicates, G-08); and anything that rests on a guess. |
| D-05 | *Dropped:* a Brain 2 version of D-01. |
| D-06 | Approvals are not limited to the browser. The owner can approve in the UI, in the CLI, or through an agent over MCP that relays what the owner said. Every approval records how it came in. |
| D-07 | Approving in the agent chat is allowed. Every action has an undo, so no action is irreversible. |
| D-08 | Batch accept in the review queue works for proposals only, never for doors, and still writes one event per item. |
| D-09 | Agent questions (`ASK-####`): the agent asks, the owner answers in the review queue, and the agent applies the answer. Each question carries a dialog thread, so the agent can ask for more context and the owner can answer back. The unattended run is called **Auto-sync**. It can ask questions but never answer them. |
| D-10 | *(Exception P-11, 2026-12-15: Auto-sync removes future focus blocks of closed tasks by itself. Second exception, the owner, 2026-12-28, Q-123: "Criar sozinha". Auto-sync makes the missing folders of open opportunities on his Drive by itself, only under one standing yes he gave in person and can take back at any time; each folder is listed, with its undo. It covers nothing else of that door.)* When nobody is present (Auto-sync), Brain writes no owner events, no approvals, no sends, no publications and no calendar entries. A refused step becomes a question for later. Presence comes from the token, never from an environment variable. |
| D-11 | **An agent acting alone never changes back what the owner decided** (2026-12-22, #69 and #70). Asked "May an agent acting alone change back something you confirmed, discarded or turned off?", the owner answered: "No". It covers every way back: a direct command, `events.undo` and redo, a merge, a proposal's automatic path, the decider's yes; and an unattended run as much as an agent. They propose or ask instead. The owner in person, and a relay with his literal words, are not affected. It amends D-07: every action still has an undo, and what he did only he undoes. The readings are in [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md). |
| D-12 | **No act on a task needs a reason** (2026-12-28; answers Q-38). Asked whether bringing a dropped process back should ask for one, the owner answered "B - Tarefa também não devem precisar de motivo": the process stays with none, and so does a task. Reopening and dropping act at one press, with Desfazer. *Interpretation, which he can overrule:* keeping two similar tasks apart is an act on a task too, so it asks for none either; merging them needs none, and keeps its dialog, which decides more than that; a reason that is given is kept and shown; and acts on other things keep theirs. |
| D-13 | **"Liberar sempre" covers the whole program** (2026-12-28; answers Q-41 with B). A yes to `git status` lets the agent run every `git` command, as the dialog says in words. Tirar takes the rule back, always. |
| D-14 | **What an agent may bring in the owner's name has a limit he sets** (2026-12-28; answers Q-37 with A). The owner's words: "Toggle para tudo que ele precisa, uma sessão exclusiva com todas as opções. Me dê 5 opções no protótipo". A switch for everything, in a section of its own, and the limit on from the start, as the option he took says; which switches start off is in the prototype he picks from, five versions of it (P-01). Built by P4-16. |

## E. The interface

| ID | Decision |
|---|---|
| E-01 | Mouse-first, keyboard-complete. Everything can be done by clicking or by keyboard: the mouse for new users, shortcuts for power users, as in Fizzy and Basecamp. |
| E-02 | A shortcut presses the visible control (Fizzy's `hotkey` controller). A test fails if an action has no key, or if a key has no visible control. |
| E-03 | Shortcuts are discoverable. Holding Shift shows keycaps next to controls, `?` opens the cheat sheet, and keys appear in tooltips and menus. |
| E-04 | The jump menu opens with **⌘K only** (Ctrl+K outside macOS). It goes to any screen, finds any record by ID or title, and runs any action. There is no J and no ⌘J. |
| E-05 | *(Amended by O-09, Q-21, 2026-12-14: every page's number key is a default the owner can change.)* Navigation keys: number keys for the main areas; j/k or the arrows in lists; Enter opens; Esc closes or goes back; single letters act on the focused item; ⌘↵ saves. |
| E-06 | Tab is for focus, which keeps the app accessible. Areas move to the number keys and the sidebar. |
| E-07 | No TUI. Every flow that exists only in the TUI today gets a web screen and keys. |
| E-08 | Início uses the **Cockpit** layout (mockup direction A). The first "Precisa de você" item is expanded, and Planejamento gains a "Fora do plano" section. *(also Brain 2)* |
| E-09 | One review queue holds questions, proposals, focus plans, publications, feedback drafts and duplicate pairs, all in one layout. The top items appear on Início as "Precisa de você". |
| E-10 | An activity drawer in plain language replaces command lines in the UI. *(also Brain 2)* |
| E-11 | Every reversible change gets an undo: a toast with **Desfazer**. |
| E-12 | Live jobs: anything that installs, connects or sends shows its steps resolving to ✓ or to an error the owner can act on. **A job never locks the screen**, so the owner can leave while it runs. |
| E-13 | Live updates: an agent working through MCP or the CLI shows up on screen while it works. |
| E-14 | Visual language: Brain 2's tokens, dark mode and closed type scale, ported as daisyUI themes. Suggested dates show in purple and suggested ICE scores in pink. |
| E-15 | Forms come from one server-side definition. Dates and durations are parsed on the server. Edit forms send only what changed. |
| E-16 | Inbox drop: files or whole folders. The owner chooses to copy or move the original, and Brain checks for duplicate originals. |
| E-17 | Any document opens in a reader with **Original** and **Resumo** tabs. |
| E-18 | There is no static "retrato" panel. Two dated static exports remain: the dashboard snapshot and the opportunity map. |
| E-19 | Quality bars: WCAG 2.2 AA in both themes, visible focus, 24 px targets, reduced motion. No page shows "undefined" or "NaN". Every empty state teaches the next step. Render times are measured against targets. |
| E-20 | *(Amended 2026-12-28, Q-35 B: "Minhas abertas" leaves out the tasks in Depois, so each number equals what it opens.)* Início shows three headline numbers. The full strip lives only on Tarefas, where it works as filters. |
| E-21 | Below 900 px the sidebar moves off-canvas. Keyboard navigation is off on mobile. |
| E-22 | The "Seu dia" brief uses minimal Markdown: sections, lists, and IDs as tags. Agent text is escaped. |

## F. Agents, CLI and MCP

| ID | Decision |
|---|---|
| F-01 | One command layer with three faces. Every action is a named command, and the UI, the MCP server and the CLI all call the same command. A parity test fails the build if a face misses one ([ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md)). |
| F-02 | The CLI (`brain <command>`) serves agents and power users and talks to the running app with a token. Output is JSON by default, in one envelope (`ok`, `data`, `summary`, `breadcrumbs`); `--md` gives a human view; `--help --agent` and `brain commands --json` let agents discover it. The CLI is a tool, never the product's surface. |
| F-03 | MCP tools are grouped by area. Each tool has its actions plus a `describe` call. Connections are read-only by default, and writes are enabled per connection. |
| F-04 | Separate identities: the owner's session, each agent's token and each Auto-sync run sign their own events. |
| F-05 | Brain 2's read tools keep their names and outputs (`brain_overview`, `brain_search`, `brain_project`, `brain_person`, `brain_actions`, …). |
| F-06 | Errors come in one shape. The codes are `usage`, `ambiguous`, `not_found` ("não consta"), `validation`, `duplicate_suspected`, `forbidden_presence`, `gate_required` (with a link to approve) and `door_closed`. |
| F-07 | Skills ship with the app as MCP prompts plus an installable agent skill, generated from one source. |
| F-08 | *(Amended 2026-12-28, Q-70 B: a round may read Slack, Jira, Granola and Google through his connectors, with the known writing tools refused by name; a run with the owner watching comes first, since the protection is not proven yet.)* Auto-sync runs an agent with only Brain's tools and the allowed read connectors, and no shell. Any agent that can be limited this way qualifies. |
| F-09 | Agents are connected from a screen (Claude Code, Cursor, Codex, Hermes). Connecting registers MCP, the CLI and the recall hook, and a "testar agora" button checks the connection. |

## G. Pipeline and agent work

| ID | Decision |
|---|---|
| G-01 | The pipeline ("dump") is ported: scan the inbox, archive, classify, extract, resolve people, write, refresh, report. The app does the mechanical steps and the agent does the judgement. |
| G-02 | Snapshot before use: anything read from outside is stored before it is used. |
| G-03 | *(Amended by N-02: Fontes is Core; each source kind is an extension.)* Connectors (Slack, Jira, Gmail, Drive, Calendar, Granola and others) are read through the agent's own MCP tools. A **Fontes** screen replaces `watch.toml`. |
| G-04 | *(Amended by N-02: the official `git_repos` extension.)* Local git repositories are fetched only, never pulled, merged or pushed. Brain keeps a snapshot of the new commits. |
| G-05 | The daily routine is a set of recurring jobs (services, refresh, agent, focus, memory, backup, brief, update check), each one visible as a job. |
| G-06 | With no agent available, the routine runs every step that needs no LLM and says "agente indisponível". |
| G-07 | Watchers turn hard signals into evidence for D-01: tracker status changes, merged PRs and calendar events that already happened. |
| G-08 | Duplicates are checked when an action is opened. The agent can review duplicates and merge them by itself, using a decision model when one is available. Merges can be undone. |
| G-09 | Due dates are suggested only when there is context to base them on. They stay purple until confirmed. |
| G-10 | Lists (`mine`, `waiting`, `watching`) and blockers (`blocked_by`, `unblocks`) are ported. |
| G-11 | *(Amended by N-11, 2026-12-11: Brain does not transcribe. The owner's agent transcribes audio and video with its own tools and writes the text back; Brain keeps the original and the text. PDF text extraction stays in the Core.)* Media and PDF: on-device transcription on macOS, and an honest "indisponível aqui" elsewhere. |

## H. Memory

| ID | Decision |
|---|---|
| H-01 | *(Amended by N-02: as the official `hindsight` extension, behind the Core's memory contract.)* Hindsight stays, with a personal memory bank. There are two setups: **embed** (no LLM, nothing leaves the machine) and **full** (the owner's own key, with a monthly cost meter). |
| H-02 | The memory bank is **rebuilt** from the imported data. Brain 2's bank is not adopted. |
| H-03 | Brain 3 starts on Hindsight 1.3, verified in Phase 0. |
| H-04 | There are two kinds of bank. Transcripts, Slack, e-mails and other conversations always go to **memory**, where facts are extracted. Playbooks, books, guides and other reference documents always go to **knowledge**, where they are stored as written. |
| H-05 | The recall hook for coding agents is ported. |
| H-06 | *(Amended by P-10, 2026-12-15: memory's cloud providers need no typed consent; choosing them is the consent.)* The egress register and typed consent are ported. Everything that leaves the machine (LLM, embeddings, reranker, decider) is listed, and any cloud use needs consent the owner types. |
| H-07 | *(See N-11: the decider is built in 3.0, local on MLX on Macs with Apple Silicon and hosted elsewhere.)* Each slot (LLM, embeddings, reranker, decider) gets its own provider, local or cloud. The owner also picks the model for each kind of processing (retain, reflect, consolidation, mental models…). |
| H-08 | *Dropped:* team bank, bands and quarantine. They belong to the team hub. |
| H-09 | **Turning memory off leaves its server running** (2026-12-28; answers Q-114 with A). The pages say so, and that what it had queued can still go to the provider it was created with. |

## I. The team hub (Brain as a client)

*(Amended by N-11, 2026-12-11: the team hub client is not in Brain 3's plan. I-01 and I-02 stand. I-03 to I-07 describe
a future `team_hub` extension that arrives, as a pure addition, once the team hub publishes its API; Brain 3 carries no
stub, no door and no recall leg for it.)*

| ID | Decision |
|---|---|
| I-01 | Team mode is out of Brain 3: no team server, no door 8, no "Time" area and no scope chips. |
| I-02 | Brain 2's team-memory plan is retired. *(Brain 2 issue)* |
| I-03 | The team hub becomes a source, like a tracker. Items assigned to the owner become `mine`; the rest become `watching` or a proposal. |
| I-04 | Link, don't sync: a Brain project points to a team project, and team goals live only in the team hub. |
| I-05 | Publishing to the team (status, deliverable done, decision, win) is a door, after approval. |
| I-06 | Brain contributes to team memory **without approval**. It picks facts from the owner's meetings and chats that matter to the team and are not private (decisions, status, blockers, stakeholders, who does what), and sends them in the team hub's contributor format. The deterministic privacy barrier still applies (spec/10). |
| I-07 | Recall order: personal memory first, then team memory through the team hub's API, which checks permissions. Each result is labelled with where it came from. |

## J. Doors (writes to the outside world)

*(Amended by N-02 and N-07, 2026-12-11: the door contract stays in the Core. Foco is the `focus` extension, the Drive
export destination belongs to `google`, and the opportunity folders and one-pagers (J-05, J-08, J-09) are the
`opportunity_drive` extension. Backup and feedback stay in the Core.)*

| ID | Decision |
|---|---|
| J-01 | **Foco** (Google Calendar) is remade. The agent writes the blocks with its own calendar connector. Brain never signs in to Google, and users never create a Google Cloud project or a key (updated 2026-11-30, Q-01: "If the agent can do that for us, then use the agent's connector here too!"; [ADR-0007](../adr/0007-google-through-the-agents-connector.md)). Brain touches only its own events. The plan is weekly and needs approval, and an ICS mode needs no connector. |
| J-02 | *Dropped:* Slack messages (the outbox). The feature was never used. |
| J-03 | Exports (share and publish) come in Markdown and as rich, interactive HTML. They are saved locally and to a chosen Google Drive folder (written by the agent's connector), a new export replaces the older file, and destinations are remembered. |
| J-04 | *(Amended by N-12: the on-demand copy through the agent is dropped.)* Backup to Drive (Brain's own files only), plus restore. The backup carries the owner's setup preferences, not only files. |
| J-05 | Opportunity folders and one-pagers (Drive and Docs). Brain owns the Resumo and keeps it in sync. In the rest of the document, the agent only leaves suggestions based on new context, and never edits. |
| J-06 | *(Superseded by P-07, 2026-12-15: Brain has no feedback screen or door; feedback goes to the owner's Feed my app Back.)* Feedback goes out as GitHub issues and never carries company or user data. Examples are always rewritten with the bakery demo. |
| J-07 | One outbound gateway: every network write leaves through one module, the doors and the automatic team contribution (I-06) included. With every door closed, Brain makes zero outside requests, and a test checks it. |
| J-08 | The opportunity door also **closes** (2026-12-09, Q-08; Brain 2 2.67.0): a delivered opportunity's folder and one-pager get the prefix "[Done] ", and a dropped opportunity's folder goes to the Drive trash. Each needs the owner's approval for that opportunity, in an interactive session only; Auto-sync never closes. When an opportunity's title changes, the folder and one-pager are renamed to follow it, interactively, with no gate of its own (it keeps what Brain created). Nothing is ever deleted for good. |
| J-09 | A Drive file Brain wrote is **updated in place**, never trashed and created again (2026-12-09): its ID, and so its link, stays the same. Replacing an export (J-03) or a backup file (J-04) keeps the file and adds a revision. Docs suggestions use suggest mode, as in Brain 2. |

## K. Planning, portfolio and narratives

| ID | Decision |
|---|---|
| K-01 | *(Amended by N-11: no team hub link in Brain 3.)* Ported: the planning tree, progress (computed, shown beside the declared value), health, lateness and the structural gate. Later it links to the team hub. |
| K-02 | *(Amended by N-02: the official `processes` and `opportunities` extensions.)* Ported: the portfolio. That is processes with hours per month; opportunities with 7 stages plus `em-espera` and `descartada`; ICE suggested then confirmed, with the rubric; promotion behind the gate; areas; and playbook links. Later it links to the team hub. |
| K-03 | *(Amended by N-02: the brief stays in the Core; week, recap and the reports are the official `reports` extension.)* Ported: the narratives. That is the brief, week, recap, map, timeline, decisions, wins, people and record pages. |
| K-04 | *(Amended by O-02, Q-14, 2026-12-14: /ask is a conversation, in Ir para and through the agent.)* Ported: /ask. It goes index, then document, then original, and cites source and provenance. "Não consta" is a valid answer. |
| K-05 | *(Amended by N-02: part of the `opportunities` extension.)* Ported: the opportunity map export, a dated file made to share. |

## L. Brain 2 defects and how Brain 3 answers them

| ID | Decision |
|---|---|
| L-01 | Approvals come from the owner's action in the UI, the CLI or an agent (D-06). |
| L-02 | Presence comes from the token (F-04, D-10). |
| L-03 | Installing must not need a developer (B-03, B-04, B-06). |
| L-04 | *Dropped:* the two apps never share a ledger. |
| L-05 | A deliverable lists only its own files, with one row per document (Original · Resumo). Brain 2 already fixed this in 2.62.0, so port the fixed behaviour. |
| L-06 | No logic is duplicated across languages: one server-side definition (E-15). |
| L-07 | No command lines in the product (E-10). *(also Brain 2)* |
| L-08 | No static mode that looks live (E-18). |
| L-09 | Card titles use sentence case, and uppercase is only for section labels. *(also Brain 2)* |
| L-10 | One process (B-09). |
| L-11 | Any agent that can be restricted can run Auto-sync (F-08). |
| L-12 | *(Amended by N-10 and N-11: nothing in 3.0 is macOS-only except the local decider, which has a hosted twin elsewhere.)* Features that exist only on macOS get an honest answer elsewhere (G-11). |
| L-13 | Updates are release-based (B-08). |
| L-14 | The memory screen's loose ends (Brain 2 fixed them) become test cases for the Memória screen. |
| L-15 | *(See N-11: built in 3.0, P5-08.)* The local decider runs as a visible job, with visible errors (Brain 2 fixed its plist). |
| L-16 | Every flow that exists only in the TUI gets a web screen (E-07). |
| L-17 | No full re-fold on every read (C-01). |
| L-18 | *Dropped:* Brain 2's dead code is not ported. |
| L-19 | ARIA state (for example `aria-expanded`) is covered by system tests. |
| L-20 | How the importer treats unknown Brain 2 ledger keys is documented and tested. |
| L-21 | `waiting` or `watching` items owned by the owner are accepted, with a warning in the UI. |

## M. Engineering

| ID | Decision |
|---|---|
| M-01 | Tests port the intent of Brain 2's 1,767 test methods as domain, model, request, CLI, MCP, system, import-parity and privacy tests. The domain suite runs in under a minute. |
| M-02 | Parity tests cover UI vs MCP vs CLI (F-01) and keyboard vs mouse (E-02). |
| M-03 | The data gate and the public-text guard run in CI from the first code commit, with the private term list. |
| M-04 | *(Amended 2026-12-28, the owner, Q-122: "Pode, e nas próximas." The PR that only repairs a red `main` merges while `main` is red, once it is reviewed and its own checks are green; the driver merges it by hand and tells him. The conditions are in [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §3.)* PR review and merge (rewritten 2026-12-04, A-11): the Hermes reviewer's status, CI and the data gate are `success` on the current head, no owner comment is unanswered, the PR has no `hold` label and `main` is green; then the pipeline's merge check merges. No owner approval ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §3). *Until P0-09 merges:* when Bugbot approves the head and CI is green, merge; when Bugbot is out of credits, merge on green CI and say so in the PR. *(the Bugbot rule also Brain 2, which keeps it)* |
| M-05 | Secrets use Rails' own encryption (credentials plus Active Record encryption), the same on every OS ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)). They never appear in chat, logs or views. |
| M-06 | Agent text is untrusted. It is escaped everywhere, and titles and statuses come from the data, not from the prose. |
| M-07 | Anything in Brain 2 not named here is ported as it is. The maps are in [`docs/reference/v2/`](../reference/v2/). |

## N. Extensions (2026-12-11)

The owner asked for Brain 3 to be modular, like Hermes: a Core plus features that are extensions, with a store, and
users who extend Brain with their own agents. He confirmed every row of the feature map and the five architecture
answers on 2026-12-11 (Q-10). The contract is [`spec/11`](../spec/11-extensions.md), and the reasoning is
[ADR-0010](../adr/0010-extensions.md).

| ID | Decision |
|---|---|
| N-01 | **Brain 3 is a Core plus extensions.** "Extensões" in the product, `extension` in code. A feature is Core when it is part of the trust boundary (presence, gates, `Outbound`, secrets, one writer), when two or more extensions depend on it (tasks, people, originals, events, planning, Fontes, Revisão), or when it is the daily loop of every user. Everything else is an extension. The feature map in spec/11 §2 places every feature. |
| N-02 | *(Amended by N-14, 2026-12-29: a thirteenth, `tailscale`.)* **Official extensions** live in this repository under `extensions/<name>/`, ship in every release and use **only the public extension API** (a static test enforces it). The twelve built for 3.0: `processes`, `opportunities`, `opportunity_drive`, `focus`, `google`, `slack`, `jira`, `granola`, `git_repos`, `reports`, `hindsight`, `brain2_import`. |
| N-03 | **Everything distributed is declarative.** An extension installed from the catalog or from a URL carries a manifest, data schemas, screens assembled from Brain's components, Liquid templates, safe formulas, skills and routines, and **no code that runs inside Brain's process**. Its work in the outside world goes through the owner's agent, or through `Outbound` to `https` hosts it declares. |
| N-04 | *(2026-12-28: the build driver creates the repository, with the automation that checks and merges, on the owner's word: "Você cria tudo e resolve tudo".)* **The catalog is a new public repository, `BVLCQ/brain-extensions`.** One YAML file per extension; the code lives in the author's repository, pinned to an exact commit. A pull request merges **automatically** when validation passes, with no human approval. A `removed.yaml` list is the kill switch, read by every Brain each day. |
| N-05 | **Hard rules, checked by machines, never relaxed by a setting** (spec/11 §6): no code in the process; exact pins and no self-update; capabilities generated from the manifest and shown before install; no network by default; one writer; scoped reads; presence and gates untouched; secrets only through the Core; restricted agents; untrusted text; undo or a reason; no real data in the package; unique names; data kept on disable; the kill switch; a lint for skills; and every distributed extension works on every supported OS. |
| N-06 | **Native local extensions in developer mode.** A user may run their own Ruby extension, which never enters the catalog: developer mode is turned on with a typed "ok"; native code loads only from `<data>/extensions-dev/` and is never installed from a URL, a zip or the catalog; Privacidade and Saúde say the guarantees are suspended while one is on; it adds no gems; a boot error starts Brain in safe mode without it. **Updates keep it:** Brain saves its state, pre-checks it against the new version, brings the new version up on the Core alone (so an extension never causes a switch-back), then turns each extension back on from the saved state; one that fails stays off by itself, with the error and a fix button. |
| N-07 | **Extensions that depend on others** use public contracts only (`exports`): `requires` (hard), `enhances` (optional) and capabilities. Dependencies run one way: the dependent reacts to events, and the extension it depends on never knows it. Each extension owns its data and changes another extension's data only through that extension's commands. Doors belong to the Core: an extension declares its door, and the Core runs it. Turning one on turns on its chain; turning a dependency off turns its dependents off first; removing it is blocked while dependents exist. Routines run in dependency order. |
| N-08 | *(Amended by N-14, 2026-12-29: thirteen official extensions, and the switch waits for the phone's tasks too, P8-13 to P8-18.)* **Brain 3.0 ships all of it:** the Core with its extension points, the twelve official extensions, the declarative runtime, the agent kit, the Extensões store and the catalog. The switch from Brain 2 (Phase 9) waits for all of it. The build order inside 3.0: the Core with its extension points, then the official extensions, then the declarative runtime and the kit (once three official extensions use the API), then the store and the catalog (Phase 7). |
| N-09 | **The setup wizard gains "O que você quer usar"**: the official extensions, one sentence each, with Hindsight and the agent's sources pre-checked; the owner chooses. The Brain 2 importer turns on the extensions that hold imported data. |
| N-10 | **Brain 3 is OS-agnostic** (2026-12-11): it works fully on macOS, Linux and Windows. Every official extension is tested on all three, and a distributed extension may not be tied to one platform. Windows runs through WSL2, made first class, with no native Windows build (B-05, Q-11). |
| N-11 | *(Amended by N-14, 2026-12-29: phone access is in the plan, for 3.0. The rest stands.)* *(Rewritten 2026-12-11, Q-23.)* **Nothing in the plan is deferred.** Media transcription: the owner's agent transcribes with its own tools, and Brain receives the text (G-11). The decider: local on MLX on Macs with Apple Silicon, hosted on every other system, in `hindsight` (H-07, L-15). Memory providers: the Core ships the contract, `hindsight` and the mode `none`; any other provider is a community extension, outside the plan. The team hub client and phone access are outside the plan; each may come later as a new extension that only adds. |
| N-12 | *Dropped:* the on-demand backup copy to Drive through the agent (J-04). Pointing the backup folder at a Google Drive for desktop folder covers it with no credentials. |
| N-13 | **Brain 3 ships complete** (2026-12-11, Q-23). Everything in the plan is built in this implementation, with no placeholder, no "later" leg and no temporary behaviour that a later version replaces. A later version only adds (a new extension or feature) and never changes what shipped. The plan's phase numbers are its order of execution. |
| N-14 | **Brain from the owner's phone, in 3.0, through his own Tailscale** (2026-12-29; amends N-02, N-08, N-11 and the answers to Q-22 and Q-23; B-01 stands). The owner asked whether a user could reach Brain 3, on the PC, from the phone by Tailscale. Told that he had left the phone out of the plan on 2026-12-11, he asked: "O Tailscale pode ser uma extensão oficial? Sem ser CORE do app." Shown the split below, he chose: "Já na 3.0: Entra no plano agora; mostro o desenho das telas antes de construir." **The extension** `tailscale`, the thirteenth official one, is off by default: it checks that Tailscale is installed and connected, turns the safe address on and off, guides the setup and says when something fails; turning it off cuts the access at once. **The Core** keeps who gets in (N-01) and names no vendor: it authorises a phone once with a QR code, lists the authorised devices, takes any one away, and refuses every other. Being in his Tailscale network is not enough. **History** says what was done from the phone. Brain still listens on this machine only, for one user, with no server mode. What a phone may do is still his to choose ([Q-144](../plan/QUESTIONS.md)). The readings are [ADR-0035](../adr/0035-brain-from-the-phone.md), proposed. |

## O. Screens the wireframe raised (2026-12-14)

Drawing every screen raised nine questions (Q-13 to Q-21, [`QUESTIONS.md`](../plan/QUESTIONS.md)). The owner answered
them on 2026-12-14; six took the recommendation, and Q-14, Q-19 and Q-21 did not.

| ID | Decision |
|---|---|
| O-01 | Areas have one editor, Configurações › Perfil › Áreas. The Portfólio's Áreas tab lists them with their numbers and links there (Q-13). |
| O-02 | *(Amended by P-08, 2026-12-15: conversations are kept as sessions the owner can reopen, rename and delete.)* **/ask is a conversation.** Ir para (Cmd+K) › "Perguntar ao Brain" opens a panel where the owner keeps asking follow-ups in the same thread, and every answer labels each part with its leg and source ("Não consta" stays valid). The same conversation is reachable through the agent (MCP) (Q-14, A and D). |
| O-03 | Reports live on a page `/relatorios` under Mais, registered by `reports`: the list, open one, export (Q-15). |
| O-04 | Importing from Brain 2 after the wizard: Configurações › Instância › "Importar do Brain 2", registered by `brain2_import` (Q-16). |
| O-05 | A turned-off extension's records leave search and Ir para; an exact code (`OPP-0003`) opens a page that says the area is off, with "Ligar" (Q-17). |
| O-06 | Turning an extension off counts its pending Revisão items in the dialog ("3 itens esperam você"); they leave the queue and come back when it is turned on (Q-18). |
| O-07 | **Turning an extension back on restores its doors' earlier consent** (Q-19, B). Each door run is still approved item by item on its exact payload (ADR-0003); only the door's switched-on state comes back. |
| O-08 | "Mostrar na pasta" is the label on every system (Q-20). |
| O-09 | **Every page's number key is editable.** Brain sets a default for each page and the owner can change any of them at will (Q-21). The extension-page default is an interpretation in `QUESTIONS.md`. |

## P. The clickable prototype (2026-12-15)

The owner, on 2026-12-15, on the screenshots of P2-01's four variations: "O protótipo precisa ser navegável e
clicável, não apenas screenshots." Asked how far to go, the owner chose every screen (Q-34).

| ID | Decision |
|---|---|
| P-01 | **Every screen is designed in a clickable prototype before it is built.** [`docs/prototipo/`](../prototipo/README.md) holds every screen of the wireframe (74) plus `/styleguide`, navigable on fake bakery data (A-07), with 4 or 5 structurally different versions per screen. The owner picks one version per screen there; the pick is the UI decision for that screen's tasks, recorded in `docs/prototipo/escolhas.js`, in the prototype's pick log and on the screen's issue. A UI task is built only after its screen's pick, and it builds the picked version; screenshots of variations are no longer how a screen is chosen (amends A-14 and ADR-0009 §7's "others wait for the owner's letter"). Work with no screen (models, memory, agents, CLI, MCP, pipeline) goes on meanwhile. Rulings still win: a version never reopens a ruling, it only shapes how the ruled content reads. |

| P-02 | **The owner's picks of 2026-12-15.** The owner picked a version for every screen in the prototype and pasted the list from "Minhas escolhas". 67 picks are final and recorded in [`docs/prototipo/escolhas.js`](../prototipo/escolhas.js), with the owner's words in the prototype's pick log. On ten of them the owner stated an exact change, and the picked version was changed as stated. Five screens get a new round of versions: `pergunta`, `planejamento`, `relatorios`, `wz-memoria` and `wz-plan`. `portoes` waited for an explanation (given in chat the same day; the owner then kept D), because the owner said: "Não entendi o que essa funcionalidade faz… se eu não entendi, o usuário também não vai entender." Later the same day `pergunta` got a round 3 and the owner picked L ("Painel do Claude Code"), and `portoes` is D after the explanation. Every screen now has a pick ([`../prototipo/README.md`](../prototipo/README.md), Pick log). |
| P-03 | **Memory stays on the machine** (Q-28 and Q-32, both A). The owner answered "Confirmo" to: "o Brain só conversa com o servidor de memória que roda no seu computador, nunca com um de fora; cada extensão só alcança os endereços que declara, e nenhum quando está desligada." |
| P-04 | **What the agent does alone** ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)). *(Exceptions to what leaves the machine: P-11, and the missing folders of open opportunities under his standing yes, Q-123, 2026-12-28; both in D-10.)* The owner answered "Aceito": the agent closes a task by itself only on hard evidence, every such change undoes in one click, and goals, projects, deletions and anything that leaves the machine wait for the owner. ADR-0003 stands as accepted by the owner. |
| P-05 | **Originals in a folder you can browse by year and month, as in Brain 2** (amends [ADR-0006](../adr/0006-originals-in-active-storage.md)). The owner's words: "Quero uma pasta navegável por ano e mês, como no Brain 2". "Mostrar na pasta" and "Baixar" stay in the reader. How the files are laid out is in ADR-0006's amendment. |
| P-06 | **Number keys of extensions** ([`keyboard.md`](../design/keyboard.md) § Number keys). The owner answered "Aceito": Core pages keep `1`–`7`, and an extension page gets the next free key of `8`, `9`, `0`, in the order the extensions were turned on. Every key can be changed in Configurações. |
| P-07 | **No feedback screen and no feedback door in Brain.** The owner's words about Configurações › Sugestões: "Não desenvolver essa tela e nem essa funcionalidade, no futuro iremos usar o Feed my app Back (app próprio que gerencia feedbacks de clientes)". This drops P6-07, spec/06 §8 and the Sugestões page, and supersedes J-06. The GitHub App "Brain (BVLCQ)" registered for Q-02 stays, because the Forgejo intake workflow uses it. |
| P-08 | **Questions to Brain are kept as sessions** (amends O-02). The owner's words, on picking the panel over the page: "quero que as sessões fiquem armazenadas para poder voltar nelas. Precisamos permitir que o usuário apague e edite o título de sessões antigas." A conversation with Brain is stored on the machine. The owner can reopen it to keep asking, rename it and delete it. |
| P-09 | **The memory key belongs to the memory step** (the first-run setup, P8-04). The owner's words: "A chave precisa ficar junto à config de memória, que usa o HindSight. Não faz sentido estar em etapa separada, use o mesmo padrão da config pós wizard." The setup's memory step follows the layout picked for Configurações › Memória, and it holds the memory key. |
| P-10 | **Cloud memory needs no typed consent** (amends H-06 for memory). Asked on 2026-12-15 whether to drop the typed "ok" for memory's Completo mode, the owner chose "Sem confirmação nenhuma": choosing a cloud provider for memory (LLM, embeddings, reranker) is the consent. The screen still says, as information, what leaves the machine and to where, and the egress register still lists every call. Other typed "ok"s (developer mode, N-06) are unchanged. |
| P-11 | **Focus blocks of closed tasks: Brain removes the future ones by itself** (resolves spec/06 §3; an exception to D-10). The owner's words: "Só fecha os blocos de datas futuras. Nunca os blocos que já passaram." Asked who removes them, the owner chose "O Brain tira sozinho". So Auto-sync removes, unattended, the future focus blocks of tasks that closed. It touches only events that carry Brain's mark, never a block whose time has started or passed, and each removal is listed in the activity drawer with an undo. D-10's ban on unattended calendar writes holds for everything else. |
| P-12 | **Which tasks count as closed for focus blocks** (completes P-11). Asked on 2026-12-15, the owner chose "Feita, descartada ou unida": a task that is done, dropped or merged as a duplicate. Reopening a task does not bring its block back; the next weekly plan places it again. The owner may also drag a block of a proposed plan to another time and resize it by its edges (the owner's words on the Foco pick: "eu quero poder arrastar o bloco para o local desejado… aumentar ou diminuir como no Google Calendar"); a moved plan gets a new digest and is approved again. |
| P-13 | **Undoing an unattended removal needs no extra approval.** Desfazer on a block Brain removed re-creates the same event in the calendar; the owner chose "Sim, o clique basta": that click is the approval. |
| P-14 | **A deleted /ask conversation is gone for good.** The owner chose "Some de vez após o Desfazer": "Conversa apagada · Desfazer" for a few seconds, then the text is deleted with no copy kept. Backups made before keep it until they rotate out. |
| P-15 | **Agents' conversations show in the owner's list.** The owner chose "Aparecem, marcadas": conversations an agent opens over MCP are listed with the agent's mark; the owner may open, rename and delete them, and an agent may only continue them. |
| P-16 | *(Taken back by P-20, 2026-12-23: there is no recovery key.)* **The backup recovery key is shown in the setup's last step.** The owner chose "Em 'Pronto', no fim": a card shows the key once, with "Copiar" and "Guardei", and the setup ends only after "Guardei". |
| P-17 | **The demo is a separate Brain.** The owner chose "Num Brain à parte": "olhar o demo" opens a throwaway instance with the bakery data; it never mixes with the owner's data, and closing it deletes it. |
| P-18 | **Privacidade lists what Brain sends, not what the memory server sends by itself.** Asked whether the Hindsight server's own cloud calls in Completo mode should appear in the egress register, the owner chose "Não aparecem": the register lists Brain's own calls; Privacidade explains once, in plain words, that in Completo mode the memory server sends texts to the chosen AI provider by itself. |
| P-19 | **Every page has one width, Tarefas'** (2026-12-17; replaces ui-style §5's "maximum readable width per page type"). The owner's words: "Hoje o brain tem 5 max-width diferentes para as páginas. [...] Quero que padronize todos eles com o mesmo tamanho de 'Tarefas'", and "Padronize também, na hora de criar plugins para o Brain". Every page in the shell, the Core's and every extension's (official, declarative or native local), fills the one content column and sets no width of its own; cards, dialogs and fields keep theirs. Extensions inherit it through spec/11 §3 and R10, and the agent kit teaches it (P7-04). |
| P-20 | **The backup has no recovery key** (2026-12-23; answers Q-40 with D, takes back P-16). The owner's words: "yes, drop it." Documents, tasks and decisions in a copy open on any computer; only the providers' keys he pasted are locked. A restore on the same computer opens them; on another one he pastes them again. The setup's last step, "Pronto", shows no key and has no "Guardei": the pick for that screen (`wz-pronto` B) is read without that card. |
| P-21 | **Brain on the phone looks as version A** (2026-12-29; the pick of `celular`, for N-14). Shown four versions in the clickable prototype, the owner chose "Opção A: Uma página em três passos; fica ligado até você desligar." One page takes him from nothing to ready: the phone reads a code, he confirms at the computer that both show the same number, and access stays on until he turns it off. A phone not used for 30 days loses its access by itself. What a phone may do is still [Q-144](../plan/QUESTIONS.md). |
| P-22 | **The edge of fields and boxes is stronger, in both themes; cards and lines stay** (2026-12-31; answers [Q-149](../plan/QUESTIONS.md) with B). Shown four versions in the clickable prototype (`campos`), the owner chose "B, stronger border: I make the borders of fields and checkboxes stronger in both themes; cards stay". It is the one colour of the themes that is not Brain 2's (U1), and it reads 3:1 on every surface (WCAG 2.2 AA, 1.4.11). |
| P-23 | **Bring a file with the mouse: a button and dropping on the box, copies only; the paths stay for moving** (2026-12-31; answers [Q-151](../plan/QUESTIONS.md) with B; E-16 stands). Documentos has "Escolher arquivos", which opens the system's window, and takes the files dropped on its box. A browser hands over what is in a file and never where it is, so these are always copies: Brain keeps one, the original stays where it was, and the page says so. Whoever wants to move the original, or to bring a whole folder, writes the path, as before. |
