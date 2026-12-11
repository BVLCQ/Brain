# Roadmap

There is no calendar estimate (A-03). Progress is measured in tasks: every task below is one issue and one card in the
owner's tracker ([`jira-cards.md`](jira-cards.md)). Tasks ship batched by scope, one PR per scope and one commit per
task (A-14), and every PR title starts with its task IDs. The plan has **130 tasks** in 13 phases.
Phase numbers are identifiers, not an order: Phase 11 is a lane that starts after P1-04, and Phase 12 comes before the
switch (P8-03). Brain 3 is a Core plus extensions ([`../spec/11-extensions.md`](../spec/11-extensions.md), section N of
the decisions).

## Phases

| Phase | Goal | Exit (summary) | Tasks | Depends on |
|---|---|---|---:|---|
| [0 Foundations and proofs](phases/phase-0-foundations.md) | guardrails on day one; the risky unknowns measured | `bin/ci` green; gates live; install, memory, agents and Google proven; oracle ready; Brain on the local pipeline (P0-09) | 9 | — |
| [1 Domain core](phases/phase-1-domain.md) | every kept rule as models with history; import parity | parity green on the demo + 10 seeds; the owner looked at his own import check | 17 | 0; P11-01 and P11-02 for P1-11; P11-10 for P1-16 |
| [2 App, read-only](phases/phase-2-app-read.md) | every page in the browser, read-only | the route sweep is clean in both themes; render targets set | 14 | 1 |
| [3 App, writing](phases/phase-3-app-write.md) | the whole day in the browser; the command catalog | catalog parity, presence and keyboard suites green | 14 | 2 |
| [4 Agents](phases/phase-4-agents.md) | CLI, MCP, pipeline, Auto-sync | a real agent processes the demo inbox; Auto-sync runs restricted and without an agent | 13 | 3 (the read tools: 2) |
| [5 Memory](phases/phase-5-memory.md) | Hindsight (the `hindsight` extension) installed, fed and recalled from the app | "memória pronta" with no terminal; eval green | 10 | 1, P3-05, P11-10 (recall) |
| [6 Doors](phases/phase-6-doors.md) | Foco, exports, backup, one-pagers, feedback | every door works on fakes and in a manual run; the privacy suite is complete | 9 | 3, P4-01, P0-07 |
| [7 Install and operations](phases/phase-7-install.md) | one-command install, wizard, updates, Health | user 2's acceptance run | 9 | P0-04; P7-04 needs 4 and 5 |
| [8 Import and switch](phases/phase-8-import-switch.md) | user 1 on Brain 3, with a way back | the owner switched | 5 | 1, 7, P6-05; the switch needs 12 |
| [9 Team hub client](phases/phase-9-team-hub.md) | Brain as a client of the team hub, as a later extension (N-11) | spec/10 §4 acceptance | 6 | **blocked** on the team hub API (Q-05); P9-01 can run after 4 |
| [10 Close](phases/phase-10-close.md) | hardening, accessibility, guide, scale, retirement | `docs/reports/3.0.md` | 6 | 8 |
| [11 Extension platform](phases/phase-11-extension-platform.md) | the extension points, grown with each subsystem; the official extensions built on them | official extensions on the public API only; the extension matrix green on macOS, Linux and Windows | 11 | P1-04 (a lane; see the phase file) |
| [12 Declarative extensions, kit, store and catalog](phases/phase-12-store-and-catalog.md) | anyone extends Brain with their agent, with no approval step | the P12-07 end to end on the three platforms | 7 | 11; three official extensions merged |

## Lanes and the critical path

```mermaid
flowchart LR
  P0[0 Foundations] --> P1[1 Domain]
  P1 --> P2[2 App read]
  P2 --> P3[3 App write]
  P3 --> P4[4 Agents]
  P1 --> P5[5 Memory]
  P3 --> P6[6 Doors]
  P0 -- P0-04 --> P7a[7 Release + installer + icon]
  P4 --> P7b[7 Wizard + updates + Health]
  P5 --> P7b
  P7a --> P7b
  P6 -- P6-05 backup --> P8[8 Import and switch]
  P7b --> P8
  P8 --> P10[10 Close]
  P4 -. API published .-> P9[9 Team hub client]
  P1 -- P1-04 --> P11[11 Extension platform, a lane]
  P11 --> P12[12 Declarative extensions, kit, store, catalog]
  P12 --> P8
```

- **Critical path:** 0 → 1 → 2 → 3 → 4 → 11 → 12 → 8 (the switch) → 10. The wizard (7) and the importer run
  alongside, so the owner can run `import:check` early.
- **Parallel lanes after Phase 1** (one agent per lane, each in its own worktree):
  - **UI:** 2 → 3;
  - **Memory:** 5 (needs `Run` from P3-05 for its screens, and the memory-provider point P11-10, which needs only
    P11-02, for recall);
  - **Install:** P7-01 … P7-03, right after P0-04.

  - **Extensions:** Phase 11 runs as a lane from P1-04 on; each of its tasks follows the subsystem it extends.

  After Phase 3:

  - **Agents:** 4;
  - **Doors:** 6.

- Lanes say what may be built in parallel, not how many PRs are open. On the local pipeline (A-14,
  [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md)):
  - at most two PRs are in flight, one in review and one being built;
  - the main builder session forms the scopes and owns git, and its children never commit, push or open PRs;
  - the pipeline's merge check merges, in dependency order.
- Never two agents on the same task.

## The owner's checkpoints

The builder does not wait for the owner between phases (A-08, M-04). It stops only where the owner must act, and
continues on other lanes meanwhile.

| When | What the owner does | Task |
|---|---|---|
| Phase 0 | done on 2026-11-30: enabled Cursor Bugbot, added the private term list (with its canary) as the `BRAIN_PRIVATE_TERMS` secret, and approved branch protection, which the builder turns on once the skeleton PR merges | P0-01 |
| Phase 0 | connects Google (Calendar and Drive) inside the agent he uses; no Google Cloud (Q-01, ADR-0007) | P0-07 |
| When the platform passes its acceptance | turns Bugbot off; adds the tailnet's name to the private term list and uploads it again; registers the GitHub App "Brain" early (Q-02) for the issue intake; moves any platform service off ports 3000–3002; later says `go` for the Dokku preview (A-13) | P0-09 |
| End of Phase 1 | runs `import:check` on a copy of his Brain 2 folder and says what looks wrong | P1-17 |
| Phase 6 | registers the GitHub App "Brain": device flow on, Issues read and write, installed only on `BVLCQ/Brain` (Q-02) | P6-07 |
| Phase 7 | installs on the second, clean machine as a newcomer (user 2) | P7-08 |
| Phase 8 | imports his real instance, uses it, and switches (user 1) | P8-04 |
| Phase 11 and 12 | picks the letter for the Extensões screens | P11-08, P12-06 |
| Phase 12 | creates `BVLCQ/brain-extensions` (public) and allows its merge workflow | P12-05 |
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
| The import diverges from Brain 2 in a corner the tests do not cover | parity over generated instances written by Brain 2's own writer; the owner's `import:check` at the end of Phase 1 and again in Phase 8 |
| A Ruby install still needs a compiler on some machine | P0-04 measures it first; ADR-0008 picks the packaging; the clean-install CI jobs keep it honest |
| The container runtime cannot install unattended | P0-05 records every prompt; Brain announces each before it appears; failures have a Reparar path; memory `none` keeps the app usable |
| An agent cannot be restricted for Auto-sync | P0-06 matrix; such an agent is refused for Auto-sync with the reason shown; the no-agent fallback runs every non-LLM step |
| The agent's Google connector cannot do a write (a private event mark, a binary upload, named ranges) | P0-07 maps every capability; the mark moves to the event description; otherwise ICS, a local or Google Drive for desktop folder, or the door stays off with the reason |
| LM Studio's headless install fails or opens a window | P0-05 records every prompt; the wizard announces it and offers Reparar; cloud embeddings with the owner's typed consent as the last resort; memory `none` keeps the app usable |
| Prompt injection persuades an agent to relay a fake "ok" | Auto-sync can never approve; relayed approvals record the quote and appear in the drawer and the daily list; everything undoes; relay can be limited per connection (ADR-0003) |
| The UI rebuild loses small behaviours (keys, chips, empty states) | `04-panel-ui.md` and `10-tui-changelog.md` as checklists; the route sweep; evidence in both themes on every PR |
| The mirror publishes something the gate should have stopped | Forgejo's data gate is required before a merge, the `mirror` job gates the range again and fails closed, and GitHub's backstop gate raises the alarm (ADR-0009 §2) |
| The build machine sleeps, or the platform is down | CI, review and merges queue; every lane lives on its branch and PR, and the next sweep resumes it; nothing works around it |
| Brain 2 keeps changing | A-04 freezes Brain 2 to fixes; P0-03 pins the oracle commit; any Brain 2 fix after the pin is recorded in `docs/reference/v2/12-v2-defects-and-fixes.md` with its Brain 3 task |
| The declarative runtime grows into a poor programming language (the inner-platform effect) | built only to what its first users need (`reports`, then the agent-built extension of P12-07); algorithms stay in official native code (ADR-0010) |
| Shipping the store and the catalog before the switch delays it (N-08) | Phase 11 runs as a lane from P1-04; the importer and `import:check` run early, so only the switch waits |
| The extension API churns while official extensions are built on it | contract snapshots of `exports` and of the API surface; the matrix runs dependents' suites on every change |
