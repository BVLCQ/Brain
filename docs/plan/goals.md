# One `/goal` per phase

The owner runs Brain 3's build as one standing Hermes goal per phase, **in phase order: 0, 1, 2 … 10** (N-13). Each
block below is **one message**, pasted into a Hermes session opened in the repository's root. Its first line sets the
goal. The `verify:`, `constraints:`, `boundaries:` and `stop when:` lines are the completion contract. Once the goal
starts, send `/goal gate add bin/ci` as a separate message.

- **Once, before the first goal:** `hermes config set goals.max_turns 300`. The default of 20 turns is too few for a
  phase.
- **One goal at a time.** A single builder session owns git, and at most two PRs are in flight (A-14).
- **Verbs:** `/goal show` prints the contract, `/goal status` shows progress, `/goal resume` continues after the turn
  budget or an owner stop, and `/goal clear` ends the goal.
- **Keep this file in step with the plan.** A change to a phase file changes its goal here, in the same PR.

Every goal carries the same standing rules, so each block reads on its own:

- Brain 3 ships complete (N-13). Nothing is a placeholder or deferred.
- The owner's rulings win, and open questions use their stated default.
- Ship one PR per scope, with one commit per task and its `Task:` trailer.
- The pipeline merges. Never merge by hand.
- Use the bakery demo only.
- Never touch the owner's data, ports 8790 and 8787, his Hindsight, his LM Studio models or the delivery platform.

---

## Phase 0: Foundations (what remains)

```text
/goal Finish Phase 0 of Brain 3 (P0-07, P0-08 and what remains of P0-09) exactly as docs/plan/phases/phase-0-foundations.md defines it, working by docs/MASTER-PROMPT.md.
verify: each task's "Done when" is shown with real output from the merged head; every plan task in docs/plan/phases/ has exactly one Forgejo issue in apps/brain with its A-14 options table and its phase-N label, and a second run of the script opens none; docs/reports/google-connector.md answers every "To prove" bullet of ADR-0007 with exact tool names; docs/reports/phase-0.md is merged and lists the OWNER items still open; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md and STYLE.md; read the task, its rulings and its spec before planning. The owner's rulings in docs/product/decisions.md win; open questions in docs/plan/QUESTIONS.md use their default. Brain 3 ships complete (N-13). Ship one PR per scope with one commit per task (`Task: P0-nn`) and at most two PRs in flight. PRs go to origin (Forgejo) and the pipeline merges them: never merge by hand, and never use --no-verify or --force. Nothing from the owner's Google account is committed: print titles and IDs in the terminal only. Use the bakery demo only. Never touch ports 8790 or 8787, the owner's data folders, his Hindsight containers, the LM Studio models or the delivery platform's services.
boundaries: P0-07, P0-08 and P0-09's open items only. First establish which P0-09 "Done when" items already hold, then build the rest, starting with its step 5 (the task-issue script). No product code.
stop when: all three tasks are merged and ticked in the phase file; or OWNER items are the only work left. Those items are: connecting Google inside his agent; the GitHub App "Brain"; turning Bugbot off; the tailnet name in the term list; Q-09. In that case, tell him in PT-BR exactly what to do, in order. If he chooses not to connect Google, record P0-07 with ADR-0007's fallbacks (ICS, a local or Google Drive for desktop folder, the door off) and close it.
```

## Phase 1: Domain core and the extension core

```text
/goal Complete Phase 1 of Brain 3 (P1-01 to P1-21) exactly as docs/plan/phases/phase-1-domain.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/11-extensions.md.
verify: each task's Tests and "Done when" pass in CI on the merged head, with the real test summary line in its PR; the domain suite runs in under 60 s; every_domain_method_tracks_test, one_writer_test, events_immutable_test and the extension public-API static test are green; a test extension registers a record type, a command, a nav item and an event subscription; import parity is green on the demo and the 10 oracle seeds; docs/reports/phase-1.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md and STYLE.md. For each task: list the Brain 2 rules with file:line in the PR, then write the tests (ported cases; every presence: owner, agent, agent relaying the owner, unattended), then the code. The owner's rulings win; open questions use their default. Brain 3 ships complete (N-13). One PR per scope with one commit per task (`Task: P1-nn`); a migration or data-model change ships alone; at most two PRs in flight. PRs go to Forgejo and the pipeline merges them: never merge by hand, and never use --no-verify or --force. Children never commit or push. PT-BR messages stay identical to Brain 2 unless they name a command line (L-07). Official extensions use the public extension API only. Use the bakery demo only. Never read the owner's data, and never touch 8790, 8787, his Hindsight or the platform.
boundaries: P1-01 to P1-21, in the phase file's order: P1-01 → P1-04 as the first scope; the extension core P1-05 → P1-07; P1-08 to P1-14 two or three at a time; then P1-15 to P1-20; P1-21 last. There is no UI in this phase.
stop when: every task is merged and ticked, and the report is merged; or P1-21's OWNER step is the only work left. In that case, ask him in PT-BR to run `bin/rails import:check <a copy of his Brain 2 folder>` and to say what looks wrong, then fold his answer into the report.
```

## Phase 2: The app, read-only

```text
/goal Complete Phase 2 of Brain 3 (P2-01 to P2-15) exactly as docs/plan/phases/phase-2-app-read.md defines it, working by docs/MASTER-PROMPT.md.
verify: the phase's Exit is shown with real output: every page renders the demo in both themes with no undefined or NaN, one h1, axe AA clean, keys equal to controls, and the route sweep clean with a test extension on and off; each UI PR carries Playwright evidence at 1440×900 and 390×844, plus light and dark at desktop; the static suite (no colour literals, the closed type scale, referenced b-* selectors, keys equal controls) is green; docs/reports/phase-2.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, docs/design/ui-style.md and docs/design/keyboard.md. The screen reference is mockup direction A (docs/mockups/a-cockpit.html) plus the wireframe in docs/mockups/wireframe/, which marks what is Core and what each extension adds. A page ported from direction A counts as picked (E-08). Any other UI task posts four variations on its issue and waits for the owner's letter; meanwhile work on the tasks that do not wait. Q-13 to Q-21 use their defaults until he answers. Raw colours go only in themes.css, every user-facing string goes in config/locales/pt-BR.yml, and no command string appears on screen (L-07). Brain 3 ships complete (N-13). One PR per scope, one commit per task, at most two PRs in flight, and the pipeline merges. Use the bakery demo only. Evidence servers run on 3001 and 3002 (or 3201 and 3202). Never touch 8790, 8787 or the platform.
boundaries: P2-01 to P2-15: read-only pages and the UI extension point. Writes belong to Phase 3.
stop when: every task is merged and ticked, and the report is merged; or every remaining task waits for an owner letter. In that case, list in PT-BR the issues waiting for his pick, with links.
```

## Phase 3: The app, writing

```text
/goal Complete Phase 3 of Brain 3 (P3-01 to P3-16) exactly as docs/plan/phases/phase-3-app-write.md defines it, working by docs/MASTER-PROMPT.md.
verify: the phase's Exit is shown with real output: the catalog parity, presence and keyboard suites are green, with a test extension's commands listed only while it is on; every Brain 2 form has a web form; every gate works; every change has an undo or is marked irreversible with a reason; a full day on the demo runs in Brain 3 without Brain 2's panel or TUI, recorded as a Playwright video; docs/reports/phase-3.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md and the design docs. Rows change only in domain methods that record their Event (C-06). Every action is a command in the catalog, with HTML and JSON (ADR-0002). Presence and autonomy follow ADR-0003. A UI task not ported from direction A posts four variations and waits for the owner's letter; P3-14 (Configurações › Extensões) always waits for it. Every PR carries Playwright evidence at both viewports, plus both themes for UI. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo only.
boundaries: P3-01 to P3-16. The CLI and MCP clients belong to Phase 4.
stop when: every task is merged and ticked, and the report is merged; or every remaining task waits for an owner letter. In that case, list them in PT-BR with links.
```

## Phase 4: Agents

```text
/goal Complete Phase 4 of Brain 3 (P4-01 to P4-15) exactly as docs/plan/phases/phase-4-agents.md defines it, working by docs/MASTER-PROMPT.md.
verify: the phase's Exit is shown with real output: a real agent processes the demo inbox through MCP (or the CLI), and only those, audio and video included, transcribed by the agent with its own tools; Auto-sync runs end to end, restricted, and also with no agent; the source extensions (slack, jira, granola, google reads) pass with the extension on and off; the extension matrix (P4-14) is green on macOS, Linux and Windows with WSL2; docs/reports/phase-4.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/03 and spec/07. Tests use the fake agent runner and VCR cassettes, with no real network (WebMock always on). Restricted agent runs never pass vendor bypass flags. Brain holds no Google client, token or key (ADR-0007). Brain never transcribes media: the agent does (G-11). Agent text is untrusted: escape it and never mark it html_safe. CLI and log readers strip ANSI and ESC sequences. Official extensions use the public API only. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo only, and never the owner's real agent sessions or data.
boundaries: P4-01 to P4-15.
stop when: every task is merged and ticked, and the report is merged; or an OWNER item blocks every remaining task. In that case, say in PT-BR what he must do.
```

## Phase 5: Memory

```text
/goal Complete Phase 5 of Brain 3 (P5-01 to P5-11) exactly as docs/plan/phases/phase-5-memory.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/05-memory.md.
verify: the phase's Exit is shown with real output: on a clean machine, choosing local memory in the wizard reaches "memória pronta" with no terminal; recall answers from the UI, the tools and the coding agents' hook, each part labelled by leg, with "não consta" when nothing grounds an answer; the decider (P5-08) decides duplicate merges locally on MLX on Apple Silicon and through a hosted provider on Linux and WSL2, and without a decider the merges are proposals; the eval is green; hindsight's suite passes with the extension on and off; docs/reports/phase-5.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md and spec/05. Tests never need Hindsight: they use recorded fixtures. Live memory work uses bin/memory-dev only (Compose project brain-dev, on loopback, at a free port). Never use, stop or kill the owner's Hindsight containers. LM Studio on port 1234 serves embeddings for development only: never stop it, and never load or unload its models. Hosted providers go through Outbound, require https and the owner's typed consent, and switching providers clears the previous vendor's key. Decider models and packages are pinned (never floating branches, runtime installs or trust_remote_code), and keys never pass through argv. Inventing memory is the one unforgivable error. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo only.
boundaries: P5-01 to P5-11.
stop when: every task is merged and ticked, and the report is merged; or an OWNER item blocks every remaining task. In that case, say in PT-BR what he must do.
```

## Phase 6: Doors

```text
/goal Complete Phase 6 of Brain 3 (P6-01 to P6-09) exactly as docs/plan/phases/phase-6-doors.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/06-doors.md.
verify: the phase's Exit is shown with real output: every door works on the demo against fakes; each door is approved on the exact payload, logged in the egress register, and undoable or marked irreversible with a reason; the privacy suite is complete (with every door closed and memory local, zero outside requests); a manual run against the owner's real accounts is recorded, with counts only and no data; docs/reports/phase-6.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/06 and ADR-0007. Every Google read and write goes through the agent's own connector, one approved door run at a time, with only that door's tools allowed; Brain holds no Google credential. Auto-sync never approves, sends, publishes or writes the calendar (D-10). Every door starts off. The P0-07 report sets each door's tools and its fallback. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo only.
boundaries: P6-01 to P6-09.
stop when: every task is merged and ticked, and the report is merged; or OWNER items block every remaining task: the GitHub App "Brain" (device flow on, Issues read and write, installed only on BVLCQ/Brain) for P6-07, or his manual door run. In that case, tell him in PT-BR exactly what to do.
```

## Phase 7: Declarative extensions, the agent kit, the store and the catalog

```text
/goal Complete Phase 7 of Brain 3 (P7-01 to P7-07) exactly as docs/plan/phases/phase-7-store-and-catalog.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/11-extensions.md.
verify: the phase's Exit is shown with real output: the P7-07 end to end passes on macOS, Linux and Windows with WSL2 (an agent writes a declarative extension, validates it, previews it on the demo, installs it locally, and publishes it to the catalog, where it merges with no human); every hard rule has a malicious fixture that is refused; reports runs as the first declarative extension; docs/reports/phase-7.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/11 and ADR-0010. Distributed extensions are declarative only: no executable code, a pinned commit and digest, no real data, and no network except declared https hosts after typed consent. There is no approval flow: the hard rules decide. The catalog's validation job runs with no secrets. The store screen (P7-06) waits for the owner's letter. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo only.
boundaries: P7-01 to P7-07.
stop when: every task is merged and ticked, and the report is merged; or OWNER items block every remaining task: creating the public repo BVLCQ/brain-extensions and allowing its merge workflow (P7-05), or his letter for the store (P7-06). In that case, tell him in PT-BR exactly what to do.
```

## Phase 8: Install, setup and operations

```text
/goal Complete Phase 8 of Brain 3 (P8-01 to P8-10) exactly as docs/plan/phases/phase-8-install.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/08-install-and-operations.md.
verify: the phase's Exit is shown with real output: the clean-install CI is green on Ubuntu arm64, macOS and Windows with WSL2 (Q-11); the installer, the icon and brain open work on all three; the installable app (PWA, Q-12) installs and opens signed in, proved per browser (Safari, Chrome, Edge), and Firefox says plainly that it cannot install; the 12-step wizard, including "O que você quer usar" and "Instalar como app", passes a system test per step; updates switch back by themselves on failure; developer mode's native local extensions keep their state across an update and come back on, and one that fails stays off with its error; Health fixes what it finds; docs/reports/phase-8.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md, spec/08 and ADR-0008. The installer uses no sudo, asks no question of Brain's own, is idempotent, logs every step and never fails anonymously (B-06). There is no Electron and no native shell (Q-12). Windows goes through WSL2 only (Q-11). No screen shows a command line (L-07). The wizard follows the wireframe (docs/mockups/wireframe/, column I); a step that is not a direction-A port posts four variations and waits for the owner's letter. Never touch the installed Brain on 8790 or Brain 2 on 8787. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo only.
boundaries: P8-01 to P8-10.
stop when: every task is merged and ticked, and the report is merged; or P8-09 is the only work left. P8-09 is the owner installing on a second, clean machine as a newcomer would, with no Homebrew and no agent help. In that case, tell him in PT-BR how to run it and what to record.
```

## Phase 9: Import and switch

```text
/goal Complete Phase 9 of Brain 3 (P9-01 to P9-05) exactly as docs/plan/phases/phase-9-import-switch.md defines it, working by docs/MASTER-PROMPT.md and docs/spec/09-import-from-v2.md.
verify: the phase's Exit is shown with real output: the import works from the app (the brain2_import extension) on the demo and on the oracle seeds; settings and secrets import, with values never shown or logged; the switch and the way back are proven on a demo Brain 2; P9-04 records only counts and pass or fail; docs/reports/phase-9.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md, STYLE.md and spec/09. Brain 2 is never modified, and its folder stays the archive and the way back. Never read, copy or commit the owner's real data: every run you make uses the demo or the oracle seeds. Brain 3 ships complete (N-13). One PR per scope, at most two in flight, and the pipeline merges.
boundaries: P9-01 to P9-05.
stop when: every task is merged and ticked, and the report is merged; or P9-04 is the only work left. P9-04 is the owner importing his real instance on his main machine, reading the check report, using Brain 3 daily while Brain 2 stays untouched, then switching. In that case, tell him in PT-BR how to do it and what to send back (counts only).
```

## Phase 10: Close (3.0)

```text
/goal Complete Phase 10 of Brain 3 (P10-01 to P10-06) exactly as docs/plan/phases/phase-10-close.md defines it, working by docs/MASTER-PROMPT.md, and prove 3.0's definition of done in docs/plan/roadmap.md.
verify: hardening, the accessibility pass, the user guide and performance at the owner's scale (on the generated scale fixture, never his data) are each shown with real output; every row of the Brain 2 maps in docs/reference/v2/ has a shipped destination or a drop that cites its ruling; every invariant has its passing test; nothing in the plan is left undone or deferred (N-13); docs/reports/3.0.md is merged; bin/ci is green on main.
constraints: follow docs/MASTER-PROMPT.md, AGENTS.md and STYLE.md. One PR per scope, at most two in flight, and the pipeline merges. Use the bakery demo or the generated scale fixture only.
boundaries: P10-01 to P10-06.
stop when: every task is merged and ticked, and docs/reports/3.0.md is merged; or P10-05 is the only work left. P10-05 is the owner retiring Brain 2 locally: its units stay stopped, its folder is archived, and it stays installable for a period he sets. He also closes the Brain 2 issues that Brain 3 resolved. In that case, tell him in PT-BR what to do.
```
