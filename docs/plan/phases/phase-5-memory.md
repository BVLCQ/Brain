# Phase 5 — Memory

**Goal:** Hindsight 1.3 installs, starts, verifies and repairs itself from the app. Two banks (memory and knowledge)
are fed one way from the database, and recall works from the UI, the tools and the coding agents' hook. Spec:
[`../../spec/05-memory.md`](../../spec/05-memory.md). Brain 2 cases: `test_memory_*.py`, `test_providers*.py`,
`test_route.py`, `test_recall_temporal.py`, `test_recall_hook_perms.py`, `test_services.py`.

**Exit:** on a clean machine, choosing local memory in the wizard gets to "memória pronta" with no terminal. Recall
returns labelled, cited results with "não consta" when nothing grounds an answer. The privacy suite passes per memory
mode.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P5-01 | The runtime contract | detect, install, start, verify and repair, as live jobs: OrbStack on macOS, Docker Engine on Linux and WSL2 (prompts announced beforehand, per P0-05); Brain's own Compose project; the pinned Hindsight digest; LM Studio's headless runtime (`llmster`) with `bge-m3`, installed, downloaded and started as live jobs (Q-03); the verify sequence; repairs (start the runtime, re-pull, recreate, roll back the image, free port, start LM Studio's server, download the model again); `Services::Watch` every 5 minutes; `bin/memory-dev` for development: a Hindsight under its own Compose project (`brain-dev`) on a free loopback port that is neither Brain 2's nor the installed Brain's, printing the port; embeddings from the machine's LM Studio server, which it never stops | tests with a fake runtime; a manual run on a clean VM recorded | B-04, B-10, H-03 | P3-05, P0-05 |
| P5-02 | Client | `Memory::Client` over the verified endpoints, through `Outbound` (local purposes); VCR fixtures; a fake Hindsight Rack app for flows | client tests | J-07 | P1-13 |
| P5-03 | Banks, routing and sync | `brain` and `brain-knowledge` banks; routing by kind and the reference flag (H-04); document ids = codes; Brain 2's tag vocabulary; signatures; `Memory::Sync` (pending, deletes, async operations, backoff; debounced after writes); rebuild with a cost preview | sync tests; "unchanged document is never re-sent" | H-01, H-02, H-04 | P5-02 |
| P5-04 | Setups, providers and consent | `none` / `embed` / `full`; a provider per slot (Brain 2's curated list + `custom`); a model and effort per operation (retain, reflect, consolidation, mental models, default); typed consent for cloud slots; credentials reach the container only as in ADR-0004 §4; the local-embeddings engine as decided by P0-05 / Q-03 | privacy suite per mode; consent system test | H-06, H-07, M-05 | P5-03 |
| P5-05 | Recall | the router (record, memory and knowledge legs; the team leg later), ranking (port of `recall_rank`), labels, abstention, the cap, deadlines (re-measured); `brain_memory.recall` and `dossier`; the `/ask` prompt updated | the cases from `test_route.py` and `test_recall_temporal.py` | I-07, K-04 | P5-03 |
| P5-06 | Recall hook | `POST /hooks/recall` with the harness token; the hook script per agent installed by Conectar (P4-08); silent and fast when the app is down | timing test; the cases from `test_recall_hook_perms.py` | H-05 | P5-05, P4-08 |
| P5-07 | Dossier, reflect, mental models | full mode only, as in Brain 2 | Brain 2's cases | H-01 | P5-05 |
| P5-08 | Decider and the cost meter | local (MLX or vLLM where supported) or hosted decider, as a live job with visible errors (L-15); used for duplicate merges (G-08); the monthly cost meter by operation | Brain 2's cases; the decider runs only on supported hardware, with an honest message elsewhere | G-08, H-01, L-15 | P5-04 |
| P5-09 | The Memória screen and the eval | Modo, Provedores, Bancos, Custo do mês, Servidor (update with export first and rollback); the three L-14 cases as tests; the gold-set eval on the demo, run in CI on recorded responses | system tests in both themes; eval green | L-14 | P5-01 … P5-08 |
| P5-10 | Report | `docs/reports/phase-5.md`: verified versions, recall numbers on the eval, the runtime install timings | merged | — | P5-09 |
