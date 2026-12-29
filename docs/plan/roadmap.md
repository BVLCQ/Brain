# Roadmap

There is no calendar estimate (A-03). Progress is measured in tasks: every task below is one row of the work list
([`ROADMAP-TASKS.md`](ROADMAP-TASKS.md), A-14 as amended on 2026-12-19) and one card in the owner's tracker
([`jira-cards.md`](jira-cards.md)). Tasks ship batched by scope, one PR per scope and one commit per
task (A-14), and every PR title starts with its task IDs. The plan has **133 tasks** in 11 phases (a task built in
parts counts once).

**The phase number is the order of execution** (N-13). A task depends only on tasks of its own phase or of an earlier
one, and a static test enforces it. Brain 3 ships complete: nothing is deferred to a later version, and nothing in the
plan is a placeholder that a later task replaces. Brain 3 is a Core plus extensions
([`../spec/11-extensions.md`](../spec/11-extensions.md), section N of the decisions). The extension platform is built
inside the phases that need it: its core in Phase 1, its UI point in Phase 2, its command point and the Extensões
screen in Phase 3, its agent and service points and the extension matrix in Phase 4, developer mode in Phase 8.

## Phases

| Phase | Goal | Exit (summary) | Tasks | Depends on |
|---|---|---|---:|---|
| [0 Foundations and proofs](phases/phase-0-foundations.md) | guardrails on day one; the risky unknowns measured | `bin/ci` green; gates live; install, memory, agents and Google proven; oracle ready; Brain on the local pipeline (P0-09) | 9 | — |
| [1 Domain core](phases/phase-1-domain.md) | every kept rule as models with history, on the extension core; import parity | parity green on the demo + 10 seeds; the owner looked at his own import check | 22 | 0 |
| [2 App, read-only](phases/phase-2-app-read.md) | every page in the browser, read-only; the UI extension point | the route sweep is clean in both themes, with a test extension on and off; render targets set | 15 | 1 |
| [3 App, writing](phases/phase-3-app-write.md) | the whole day in the browser; the command catalog and its extension point; Configurações › Extensões | catalog parity, presence and keyboard suites green | 16 | 2 |
| [4 Agents](phases/phase-4-agents.md) | CLI, MCP, pipeline, Auto-sync; the agent and service extension points; the extension matrix | a real agent processes the demo inbox; Auto-sync runs restricted and without an agent; the matrix is green on macOS, Linux and Windows | 15 | 3 |
| [5 Memory](phases/phase-5-memory.md) | Hindsight (the `hindsight` extension) installed, fed and recalled from the app; the decider | "memória pronta" with no terminal; eval green | 11 | 4 |
| [6 Doors](phases/phase-6-doors.md) | Foco, exports, backup, one-pagers (feedback dropped by P-07) | every door works on fakes and in a manual run; the privacy suite is complete | 8 | 5, P0-07 |
| [7 Declarative extensions, kit, store and catalog](phases/phase-7-store-and-catalog.md) | anyone extends Brain with their agent, with no approval step | the P7-07 end to end on the three platforms | 7 | 6 |
| [8 Install and operations](phases/phase-8-install.md) | one-command install, the installable app, wizard, updates, developer mode, Health, the owner's phone (N-14) | user 2's acceptance run | 19 | 7 |
| [9 Import and switch](phases/phase-9-import-switch.md) | user 1 on Brain 3, with a way back | the owner switched | 5 | 8 |
| [10 Close](phases/phase-10-close.md) | hardening, accessibility, guide, scale, retirement | `docs/reports/3.0.md` | 6 | 9 |

Outside the plan (N-11): the team hub client and other memory providers. Each may come later as a new extension that only
adds. Phone access is in the plan since 2026-12-29 (N-14, P8-13 to P8-19).

## Order of work

```mermaid
flowchart LR
  P0[0 Foundations] --> P1[1 Domain + extension core]
  P1 --> P2[2 App read]
  P2 --> P3[3 App write]
  P3 --> P4[4 Agents]
  P4 --> P5[5 Memory]
  P5 --> P6[6 Doors]
  P6 --> P7[7 Declarative extensions, store, catalog]
  P7 --> P8[8 Install and operations]
  P8 --> P9[9 Import and switch]
  P9 --> P10[10 Close]
```

- One goal per phase, in this order ([`../MASTER-PROMPT.md`](../MASTER-PROMPT.md) §8). Inside a phase, the builder may
  run independent tasks side by side, as the phase file's dependencies allow.
- On the local pipeline (A-14, [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md)):
  - at most four PRs are in flight (A-16);
  - the main builder session forms the scopes and owns git, and its children never commit, push or open PRs;
  - the pipeline's merge check merges, in dependency order.
- Never two agents on the same task.

## The owner's checkpoints

The builder does not wait for the owner between phases (A-08, M-04). It stops only where the owner must act, and
continues with the tasks that do not wait for him meanwhile.

| When | What the owner does | Task |
|---|---|---|
| Phase 0 | done on 2026-11-30: enabled Cursor Bugbot, added the private term list (with its canary) as the `BRAIN_PRIVATE_TERMS` secret, and approved branch protection, which the builder turns on once the skeleton PR merges | P0-01 |
| Phase 0 | connects Google (Calendar and Drive) inside the agent he uses; no Google Cloud (Q-01, ADR-0007) | P0-07 |
| When the platform passes its acceptance | turns Bugbot off; adds the tailnet's name to the private term list and uploads it again; registers the GitHub App "Brain" early (Q-02) for the issue intake; moves any platform service off ports 3000–3002; answers Q-09 (how the preview signs in; the preview itself needs no `go`, ADR-0009 §7) | P0-09 |
| End of Phase 1 | runs `import:check` on a copy of his Brain 2 folder and says what looks wrong | P1-21 |
| Phase 8 | installs on the second, clean machine as a newcomer (user 2) | P8-09 |
| Phase 8 | answers Q-144 (what a phone may do; `celular` is picked, A, P-21); later, uses his own phone | P8-16, P8-19 |
| Before August 2027 | answers Q-147 (what becomes of Intel Macs when GitHub's machines for them end) | — |
| Phase 9 | imports his real instance, uses it, and switches (user 1) | P9-04 |
| Phases 3 and 7 | picks the letter for the Extensões screens | P3-14, P7-06 |
| Phase 7 | nothing: on 2026-12-28 he told the build driver to create `BVLCQ/brain-extensions` (public) and its merge workflow (N-04) | P7-05 |
| Phase 10 | retires Brain 2 locally; closes Brain 2 issues that Brain 3 resolved | P10-05 |
| Any time | answers open entries in [`QUESTIONS.md`](QUESTIONS.md); overrules any ADR marked *interpretation* | — |

## Definition of done for Brain 3.0

1. Every row of the Brain 2 maps ([`../reference/v2/`](../reference/v2/README.md): 67 event types, 213 command paths,
   modules, 65 forms, 134 test files) has a shipped destination or a drop that cites its ruling.
2. Every invariant has its passing test:
   - the static suite ([`../engineering/testing.md`](../engineering/testing.md) §5);
   - the presence table;
   - catalog parity;
   - keyboard parity;
   - the privacy suite per memory mode × door state.
3. User 2 installs alone on a clean macOS and reaches a working first day within the targets set in P0-04. The
   clean-install jobs are green on macOS, Ubuntu and Windows with WSL2 (N-10).
4. User 1 runs on Brain 3 after an import check he recognised, and can go back to Brain 2.
5. No screen, prompt or guide shows a command line (L-07). The CLI's own help and the agent skill are the exceptions.
6. The domain suite runs in under one minute (M-01). The full suite time is recorded in every phase report.
7. Nothing in the repository, issues, PRs or evidence contains owner or company data (A-07). The data gate has been
   green on every merge.
8. Every feature of the extension feature map ([`../spec/11-extensions.md`](../spec/11-extensions.md) §2) lives in the
   Core or in its official extension, and every hard rule (spec/11 §6) has a malicious fixture that is refused.
9. Every official extension passes its suite on macOS, Linux and Windows, with its dependencies on and off (N-10).

## Risks

| Risk | Mitigation |
|---|---|
| The import diverges from Brain 2 in a corner the tests do not cover | parity over generated instances written by Brain 2's own writer; the owner's `import:check` at the end of Phase 1 and again in Phase 9 |
| A Ruby install still needs a compiler on some machine | P0-04 measures it first; ADR-0008 picks the packaging; the clean-install CI jobs keep it honest |
| The container runtime cannot install unattended | P0-05 records every prompt; Brain announces each before it appears; failures have a Reparar path; memory `none` keeps the app usable |
| An agent cannot be restricted for Auto-sync | P0-06 matrix; such an agent is refused for Auto-sync with the reason shown; the no-agent fallback runs every non-LLM step |
| The agent's Google connector cannot do a write (a private event mark, a binary upload, named ranges) | P0-07 maps every capability; the mark moves to the event description; otherwise ICS, a local or Google Drive for desktop folder, or the door stays off with the reason |
| LM Studio's headless install fails or opens a window | P0-05 records every prompt; the wizard announces it and offers Reparar; cloud embeddings, chosen by the owner (the choice is the consent, P-10), as the last resort; memory `none` keeps the app usable |
| Prompt injection persuades an agent to relay a fake "ok" | Auto-sync can never approve; relayed approvals record the quote and appear in the drawer and the daily list; everything undoes; relay can be limited per connection (ADR-0003) |
| The UI rebuild loses small behaviours (keys, chips, empty states) | `04-panel-ui.md` and `10-tui-changelog.md` as checklists; the route sweep; evidence on every UI PR (A-17 sets how much) |
| The mirror publishes something the gate should have stopped | Forgejo's data gate is required before a merge, the `mirror` job gates the range again and fails closed, and GitHub's backstop gate raises the alarm (ADR-0009 §2) |
| The build machine sleeps, or the platform is down | CI, review and merges queue; every lane lives on its branch and PR, and the next sweep resumes it; nothing works around it |
| Brain 2 keeps changing | A-04 freezes Brain 2 to fixes; P0-03 pins the oracle commit; any Brain 2 fix after the pin is recorded in `docs/reference/v2/12-v2-defects-and-fixes.md` with its Brain 3 task |
| The declarative runtime grows into a poor programming language (the inner-platform effect) | built only to what its first users need (`reports`, then the agent-built extension of P7-07); algorithms stay in official native code (ADR-0010) |
| Shipping the store and the catalog before the switch delays it (N-08) | the extension core is built in Phase 1 and each point with its subsystem; the importer and `import:check` run in Phase 1, so only the switch waits |
| The phone opens a way in that somebody else uses (N-14) | a door of its own on loopback, closed unless the extension is on; each phone authorised at the computer; a list of what it may do; Funnel refused; a test for each attack ADR-0035 names |
| The extension API churns while official extensions are built on it | contract snapshots of `exports` and of the API surface; the matrix runs dependents' suites on every change |
