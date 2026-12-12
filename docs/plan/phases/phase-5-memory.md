# Phase 5 — Memory

**Goal:** Hindsight 1.3 installs, starts, verifies and repairs itself from the app. Two banks (memory and knowledge)
are fed one way from the database, and recall works from the UI, the tools and the coding agents' hook. Spec:
[`../../spec/05-memory.md`](../../spec/05-memory.md). Brain 2 cases: `test_memory_*.py`, `test_providers*.py`,
`test_route.py`, `test_recall_temporal.py`, `test_recall_hook_perms.py`, `test_services.py`.

**Core and extension (N-02).** The router with its record leg, the labels, the abstention, the dossier and the hook
(P5-05 … P5-07, in part) are Core, behind the memory-provider contract (P1-07). Everything Hindsight-specific is built
inside the official `hindsight` extension, including the decider (P5-08): MLX on Macs with Apple Silicon, a hosted
provider on every other system (N-11).

**Exit:** on a clean machine, choosing local memory in the wizard gets to "memória pronta" with no terminal. Recall
returns labelled, cited results with "não consta" when nothing grounds an answer. The privacy suite passes per memory
mode.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P5-01 | The runtime contract | detect, install, start, verify and repair, as live jobs: OrbStack on macOS, Docker Engine on Linux and WSL2 (prompts announced beforehand, per P0-05); Brain's own Compose project with an atomic `File#flock` container/volume lock and only `HINDSIGHT_API_*` env vars; the pinned Hindsight digest; LM Studio's headless runtime (`llmster`) with `bge-m3`, installed, downloaded and started as live jobs (Q-03); the verify sequence; repairs (start the runtime, re-pull, recreate, roll back the image, free port, start LM Studio's server, download the model again); `Services::Watch` every 5 minutes; `bin/memory-dev` for development: a Hindsight under its own Compose project (`brain-dev`) on a free loopback port that is neither Brain 2's nor the installed Brain's, printing the port; embeddings from the machine's LM Studio server, which it never stops | tests with a fake runtime (including lock contention and env isolation); a manual run on a clean VM recorded | B-04, B-10, H-03 | P3-06, P0-05, P1-05 |
| P5-02 | Client | `Memory::Client` over the verified endpoints, through `Outbound` (local purposes); VCR fixtures; a fake Hindsight Rack app for flows | client tests | J-07 | P1-16 |
| P5-03 | Banks, routing and sync | `brain` and `brain-knowledge` banks; routing by kind and the reference flag (H-04); document ids = codes; Brain 2's tag vocabulary; signatures; `Memory::Sync` (pending, deletes, async operations, backoff; debounced after writes; skips symlinks); rebuild with a cost preview | sync tests; "unchanged document is never re-sent"; symlink skip test | H-01, H-02, H-04 | P5-02 |
| P5-04 | Setups, providers and consent | `none` / `embed` / `full`; a provider per slot (Brain 2's curated list + `custom`; remote `base_url` requires `https`; switching clears prior vendor key); owner presence required; literal `"ok"` typed consent verified **before** persisting; full-mode check verifies active LLM slot key only; only `HINDSIGHT_API_*` vars reach container (ADR-0004 §4); no secrets in argv; local-embeddings engine per P0-05 / Q-03 | privacy suite per mode; consent-order, `https`, key-clear, LLM-key-only and presence tests | H-06, H-07, M-05 | P5-03 |
| P5-05 | Recall | the router (record, memory and knowledge legs), ranking (port of `recall_rank`), labels, abstention, the cap, deadlines (re-measured); `brain_memory.recall` and `dossier`; the `/ask` prompt updated | the cases from `test_route.py` and `test_recall_temporal.py` | I-07, K-04 | P5-03, P1-07 |
| P5-06 | Recall hook | `POST /hooks/recall` with the harness token; sanitizes titles/excerpts and wraps them in an untrusted-data envelope; the hook script per agent installed by Conectar (P4-08); silent and fast when the app is down | timing test; untrusted-envelope test; `test_recall_hook_perms.py` cases | H-05 | P5-05, P4-08 |
| P5-07 | Dossier, reflect, mental models | full mode only, as in Brain 2 | Brain 2's cases | H-01 | P5-05 |
| P5-08 | The decider | the decider slot (H-07) in `hindsight`: on a Mac with Apple Silicon, a local decider on MLX, installed, started, verified and repaired as live jobs like P5-01, a visible job with visible errors (L-15); on Linux, Windows (WSL2) and Intel Macs, a hosted decider from the provider list, through `Outbound` with `https` and the owner's typed consent (the Mac may pick hosted too); it decides duplicate merges (G-08). With no decider (memory `none`, or the owner declined the hosted one), duplicate merges are proposals for the owner: a mode the owner chose, not a placeholder | tests with a fake MLX runtime and a recorded hosted provider; Brain 2's duplicate-merge cases with the decider on and off; the consent-order test; a manual MLX run on Apple Silicon and a hosted run on Linux, recorded | G-08, H-07, L-15, N-10, N-11 | P5-04, P1-08 |
| P5-09 | The cost meter | the monthly cost meter by operation, the decider included, in `hindsight` | Brain 2's cost-meter cases | H-01, H-07 | P5-04, P5-08 |
| P5-10 | The Memória screen and the eval | Modo, Provedores, Bancos, Custo do mês, Servidor (update with export first and rollback); the three L-14 cases as tests; the gold-set eval on the demo, run in CI on recorded responses | system tests in both themes; eval green | L-14 | P5-01 … P5-09 |
| P5-11 | Report | `docs/reports/phase-5.md`: verified versions, recall numbers on the eval, the runtime install timings | merged | — | P5-10 |
