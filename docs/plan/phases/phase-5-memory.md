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
| P5-02 | Client | `Hindsight::Client` in the `hindsight` extension (Q-27) over the verified endpoints plus the transfer restore (Q-31), through `Brain::Extensions.request` and `Outbound` with the local-only purpose `memory.server` (Q-28, Q-32); VCR fixtures; a fake Hindsight Rack app for flows | client tests | J-07 | P1-16 |
| P5-03 | Banks, routing and sync | `brain` and `brain-knowledge` banks; routing by kind and the reference flag (H-04); document ids = codes; Brain 2's tag vocabulary; signatures; `Memory::Sync` (pending, deletes, async operations, backoff; debounced after writes; skips symlinks); rebuild with a cost preview; the reader's Memória card (P2-09, `leitor` C): whether the original is in its bank, synced or still pending | sync tests; "unchanged document is never re-sent"; symlink skip test | H-01, H-02, H-04 | P5-02 |
| P5-04 | Setups, providers and consent | `none` / `embed` / `full`; a provider per slot (Brain 2's curated list + `custom`; remote `base_url` requires `https`; switching clears prior vendor key); owner presence required; choosing a cloud provider is the consent, with no typed "ok" (P-10), recorded **before** persisting; full-mode check verifies active LLM slot key only; only `HINDSIGHT_API_*` vars reach container (ADR-0004 §4), through a Core secrets bridge that writes the 0600 `HINDSIGHT_API_*` env file, because an extension never reads a secret (R8; `hindsight` supplies only the variable-to-credential map); update the `Outbound::Policy` comment, which still speaks of typed consent; `MemorySetup` stays Core (spec/02 §7); no secrets in argv; local-embeddings engine per P0-05 / Q-03 | privacy suite per mode; consent-order, `https`, key-clear, LLM-key-only and presence tests | H-06, H-07, M-05, P-10 | P5-03 |
| P5-05 | Recall | the router (record, memory and knowledge legs), ranking (port of `recall_rank`), labels, abstention, the cap, deadlines (re-measured); `brain_memory.recall` and `dossier`; the `/ask` prompt updated; **/ask as a conversation** (O-02): Ir para (⌘K) › "Perguntar ao Brain" opens a panel that holds a thread, each follow-up continues it, and every answer labels each part with its leg and source ("Não consta" stays valid); conversations are kept as sessions the owner can reopen, rename and delete (P-08), in the Core tables `conversations` and `conversation_turns`, with no question or answer text in events (events are immutable and go into every backup); deleting a session: "Conversa apagada · Desfazer" for a few seconds, then the text is gone for good, with no copy kept (P-14; backups made before keep it until they rotate out); routes `/perguntas` and `/perguntas/:id` (spec/04 §4); `brain_memory` gets `ask` (continue by id), `conversations_list`, `conversation_rename`, `conversation_delete` (spec/03); the same conversation through the agent (an MCP tool that continues a thread by its id); agent conversations over MCP: listed in the owner's sessions with the agent's mark; the owner may open, rename and delete them, and an agent may only continue them (P-15); the answer has the three legs of spec/05 §4 (they win over the picked panel's two); the dossier is Core and works in every mode, from the records only with memory off (reflect and mental models stay full-mode, P5-07); per-leg deadlines need per-call timeouts in `Outbound` and in the extension API (`Brain::Extensions.request`), which today use a fixed 30 s | the cases from `test_route.py` and `test_recall_temporal.py`; a system test: a question and a follow-up in one thread, each answer labelled by leg and source; reopen, rename and delete a session; an MCP test that continues the same thread ([checklist](../checklists/P5-05.md)) | I-07, K-04, O-02 | P5-03, P1-07, P2-04, P4-03 |
| P5-06 | Recall hook | `POST /hooks/recall` with the harness token; sanitizes titles/excerpts and wraps them in an untrusted-data envelope; the hook script per agent installed by Conectar (P4-08); silent and fast when the app is down; from P5-05: `test_route.py`'s hook subprocess, envelope and silence cases, and the hook's own shorter leg deadlines through `Memory::Router.new(deadlines:)` | timing test; untrusted-envelope test; `test_recall_hook_perms.py` cases ([checklist](../checklists/P5-06.md)) | H-05 | P5-05, P4-08 |
| P5-07 | Dossier, reflect, mental models | reflect and mental models: full mode only, as in Brain 2; the dossier is not limited to full mode: it is Core, built in P5-05, and works in every mode (records only with memory off) | Brain 2's cases ([checklist](../checklists/P5-07.md)) | H-01 | P5-05 |
| P5-07b | Part B, the screens, 1: Refletir in the /ask panel | the composer's second submit (key `f`), in full mode on a provider that reflects only; a reflection is asked once (`Memory::Reflection`) and kept as a turn of the conversation, `[memória]` with its note, "Não consta" when empty, the server down said; `memory.ask` takes `reflect` so an agent asks the same turn | a system test: Refletir by its button and by `f` answers with the label and the note; the three states, the refusal outside full mode and every presence in the integration tests ([checklist](../checklists/P5-07b.md)) | H-01 | P5-07 |
| P5-07c | Part B, the screens, 2: a person's and a project's "Leitura atual" | the dossier carries its subject's model page in full mode; `pessoa` D shows it after "Onde estamos" with "Da memória" last; `planejamento` F (the chosen project) and `goal` B (its Visão) show theirs in the same pattern, since no project pick exists ([checklist](../checklists/P5-07b.md)) | system tests on the three pages with the fake Hindsight in full mode: the page, not yet written, a failed refresh, memory off, the server down ([checklist](../checklists/P5-07b.md)) | H-01 | P5-07b |
| P5-08 | The decider | the decider slot (H-07) in `hindsight`: on a Mac with Apple Silicon, a local decider on MLX, installed, started, verified and repaired as live jobs like P5-01, a visible job with visible errors (L-15); on Linux, Windows (WSL2) and Intel Macs, a hosted decider from the provider list, through `Outbound` with `https` and the owner's typed consent (the Mac may pick hosted too); it decides duplicate merges (G-08). With no decider (memory `none`, or the owner declined the hosted one), duplicate merges are proposals for the owner: a mode the owner chose, not a placeholder | tests with a fake MLX runtime and a recorded hosted provider; Brain 2's duplicate-merge cases with the decider on and off; the consent-order test; a manual MLX run on Apple Silicon and a hosted run on Linux, recorded | G-08, H-07, L-15, N-10, N-11 | P5-04, P1-08, P5-01, P3-06 |
| P5-09 | The cost meter | the monthly cost meter by operation, the decider included, in `hindsight`: the memory server's own record of the model calls it made (`llm-requests`), priced by the measured catalog (`Hindsight::Prices`, each price with its page and the date read), plus the decider's calls Brain makes itself, counted from the egress register; the model computes every number, and a row without a price says \"custo não estimado\" ([checklist](../checklists/P5-09.md)) | Brain 2's cost-meter cases | H-01, H-07 | P5-04, P5-08 |
| P5-09b | The cost meter, part b: Brain's own usage record | `memory_usages` (the migration ships alone, first): the decider's tokens per call, and the server's record folded into it daily; the meter reads it first, and the server's trace retention goes back to its default ([checklist](../checklists/P5-09.md)) | the hosted decider's row priced; the fold is idempotent and loses nothing when Brain is off | H-01, H-07 | P5-09 |
| P5-10a | The Memória screen, part a ([checklist](../checklists/P5-10.md)) | the screen as the owner picked it (`cfg-memoria` C): the four tiles, the recall test, Modo (the choice as the consent, P-10), Provedores with Trocar (H-06's warning) and Testar; every apply a live job; the three L-14 cases as tests | system tests in both themes and viewports; the L-14 tests red if undone | L-14, P-10, H-06, H-07 | P5-01 … P5-09, P5-07c |
| P5-10b | The Memória screen, part b ([checklist](../checklists/P5-10.md)) | Bancos and Servidor's cards (update with export first and rollback) and the cost card moved under Servidor | system tests in both themes | L-14 | P5-10a |
| P5-10c | The local decider's stop ([checklist](../checklists/P5-10.md)) | stopping the local decider when the owner turns it off or picks another decider (its server holds `decider/server.lock`, P5-08, ADR-0020), and a port repair for it once that stop exists | tests with a fake MLX runtime | ADR-0020 | P5-08, P5-10a |
| P5-10d | The eval ([checklist](../checklists/P5-10.md)) | the gold-set eval on the demo, run in CI on recorded responses | eval green | — | P5-05, P5-10a |
| P5-10e | The memory server's update, the client leg ([checklist](../checklists/P5-10.md)) | the client's calls on the pinned image's shapes: export, the operation read, the streamed download, the delete, the anchor, the restore into a fresh target; the bridge's `into:`; the provider and the memory contract; the fake's tiny valid ZIP; §1.3's cassettes, recorded live on 2026-12-25 | tests on the fake and on the two cassettes of §1.3 | — | P5-10b |
| P5-10g | The memory server's update, the job ([checklist](../checklists/P5-10.md)) | the memory bank's archive and the knowledge bank's listing kept in the data folder first, the pin pulled, the server recreated on it, both banks verified by document id, and on failure the way back: the previous image, then the memory bank restored from the archive into a fresh bank through an anchor (`memory_update`, `Memory::Update`, the runtime's `image:`, the starter) | model tests on the fake runtime machine and the fake Hindsight: every step, each refusal, each half of the delete's proofs, mutants red by name | — | P5-10e |
| P5-10f | The three writes P5-10a left, as commands ([checklist](../checklists/P5-10.md)) | `memory.mode_set`, `memory.provider_set` with the pasted key, `memory.slot_test` | the contract carries them | L-14 | P5-10b |
| P5-10h | The memory server's update, part 2: the command's birth, the button, the gate and the evidence ([checklist](../checklists/P5-10.md)) | `memory.update` (`ui: true`, `gate: :confirm` binding the two images and the counts), Atualizar on the Servidor card with the key `u` (`a` is every gate's Aceitar, keyboard.md §1), the snapshots, the sweeps, the system tests, the evidence scenario, spec/05 §7, ADR-0027's amendment | system tests in both themes; the gates table; the one-press matrix | ADR-0003, ADR-0027 | P5-10g |
| P5-10i | The eval, live ([checklist](../checklists/P5-10.md)) | `bin/rails memory:eval` against a development Hindsight (`bin/memory-dev`), and the recordings P5-10d lacks: the 10 questions of P0-05 whose answers were not kept, and some that nothing answers (ADR-0013 items 1 and 5) | the 13 questions scored in CI on recorded answers; the abstention cut measured on the unanswerable ones | — | P5-10d |
| P5-10j | Recall that says "Não consta" ([checklist](../checklists/P5-10.md)) | the knowledge bank, whose search brings its nearest document to any question and gives no score, is asked only when the memory leg answered or the question asks for a document (ADR-0013 item 5); each surface says when it was not asked, and how to ask it | on P5-10i's recordings, the 13 answerable questions keep their right document first and the 4 the memory bank abstains on get "Não consta"; the eval's limits hold that in CI | K-04 | P5-10i |
| P5-11 | Report | `docs/reports/phase-5.md`: verified versions, recall numbers on the eval, the runtime install timings | merged ([checklist](../checklists/P5-11.md)) | — | P5-10b P5-10c P5-10d P5-10e P5-10f P5-10h P5-10g |
| P5-12 | Memória on an Intel Mac ([checklist](../checklists/P5-12.md)) | LM Studio, which serves the local embeddings, does not support Intel Macs, so `memory_install` stops there at its step. The setup's Memória step and Configurações › Memória offer on an Intel Mac only what works there, and say why the rest is not offered; the write refuses it too, as `refuse_local_decider` does for the local decider. Added on 2026-12-29 (P8-11 found it); the report (P5-11) does not wait for it, and what it built goes in the final report (P10-06) | on a machine that says it is an Intel Mac: neither screen offers local embeddings, both say why in plain words, every way to ask for them is refused (the page, the CLI, the MCP tool) with the same sentence, and nothing of LM Studio downloads; on the other systems nothing changes | N-10, H-07 | P5-04, P5-10a |
| P5-13 | Full mode, in full ([checklist](../checklists/P5-13.md); the switch is P5-13b) | The bank is made with embed's settings in every mode (`chunks`, no observations), so full mode draws no fact, and nothing turns the mental models on (found by P5-11). The bank's settings follow the mode: extraction, observations and consolidation in full, `chunks` in embed; a change of mode puts them on the bank that is there and says what has to be sent again, with its cost, before anything is; the switch of the mental models is on the Memória screen (ADR-0022 item 1), off by default, with what it costs. Added on 2026-12-29 | on the fake Hindsight, each mode's bank has its settings, made new or changed; nothing is sent again without his yes to the cost; the switch opens the sync and the refresh, and leaving full mode closes them; what the screens say of full mode is what the bank does; what only a real server proves is listed | H-01, H-02, H-07, D-10 | P5-07c, P5-10a, P5-10b |
| P5-13b | The switch of the mental models | the part of P5-13 cut out for review: a switch in Memória's Modo (key `m`) and `memory.mental_models_set`, off by default, only in full mode, with what the pages cost and what turning it off leaves ([checklist](../checklists/P5-13.md)). Added on 2026-12-29 | it opens the sync and the refresh, spends nothing by itself, and leaving full mode turns it off and says what happens to the pages | H-01, D-10 | P5-13 |

**P5-01 checklist** (the rulings are B-04, B-10 and H-03; Q-03 for LM Studio; [spec/05](../../spec/05-memory.md) §1
"How it runs"):

- [x] The runtime in the Core (`Memory::Runtime`), as its pieces are the Core's (`Run`, the lock, `Memory::EnvFile`,
  `Outbound`); `hindsight` answers the verify checks through the memory contract (`check(name, server:)`,
  `MemoryProvider::CHECKS`) and talks to the port the runtime picked (`Brain::Extensions.memory_server_url`).
- [x] Live jobs on P3-06's `Run`, owner acts, every step idempotent: `memory_install`, `memory_verify`, and
  `memory_repair_<name>` for `start_runtime`, `start_server`, `pull`, `recreate`, `rollback`, `port`,
  `start_lm_studio` and `model`; defined when the app is prepared (`config/initializers/memory_runtime.rb`); `Run`
  itself unchanged.
- [x] OrbStack 2.2.5 on a Mac (address and exact size, then Apple's signature, OrbStack's team and Gatekeeper), Docker
  Engine on Linux and WSL2 (the script pinned by SHA-256, fed from memory, through polkit's prompt); each prompt
  announced in the step's label, journaled before the command runs.
- [x] Brain's own Compose project (`brain3-memory`): every call names its project, folder and files; Compose's
  environment built from nothing of Brain's; only `HINDSIGHT_API_*` variables reach the container, from the env file
  written just before `up` and removed after; the image the digest compose.yaml pins; the port the default or the next
  free one, never the owner's services'; an atomic `File#flock` (`LOCK_EX | LOCK_NB`) around every container or volume
  change.
- [x] LM Studio's `llmster` with `bge-m3`, installed (pinned script), downloaded (`lms get`) and started (`lms server
  start`) only when the embeddings slot is local; an LM Studio already serving the model is used read only; never
  stopped, unloaded or restarted.
- [x] The verify sequence (health → bank → store → recall → delete) at the picked port; the repairs; the failure causes
  (port busy, runtime stopped, disk full, download interrupted, installer changed or unsigned, no password prompt,
  server unhealthy, LM Studio or the model missing), each a PT-BR sentence, never a command's output.
- [x] `install.runtime` opened in `Outbound::Policy`: the pinned installers' hosts only, `https` only, never loopback.
- [x] `Services::Watch` every 5 minutes (`config/recurring.yml`), as the system: silent when well; restarts Brain's own
  stopped server once per stop; otherwise Saúde's `memory` check, whose fix (not safe) starts the repair it named.
- [x] `bin/memory-dev`: the development profile (`brain-dev`, `compose.dev.yaml`, from port 18890), printing the port;
  reads LM Studio, never starts or stops it; `down` removes only that project's container. A checkout's Brain uses the
  same profile, so it never talks to the installed Brain's server.
- [x] Tests on a fake machine (`FakeRuntimeMachine`): the install on a clean Mac and on Linux, the prompts announced
  first, nothing installed where everything is, lock contention (a real second process), env isolation (planted keys,
  a floating image, a remote Docker socket), the env file's life, ports, rollback, causes, the watch, Saúde's fix, and
  a sweep of every command for another project, a stop, a removal or LM Studio touched; the command runner on real
  processes (exact environment, no inherited descriptor, no shell, a child holding the pipe, the group stopped past
  its deadline).
- [x] Fix round of the review (PR #293): the group's KILL always follows the grace, a port is taken when a bind without
  `SO_REUSEADDR` fails on 127.0.0.1 or ::1, Docker Desktop is started and named, OrbStack copied under a staging name,
  pkexec's refusal and an unstoppable root step named, a remote Docker context refused, the disk image's whole
  deadline, the rollback kept (`rolled_back_from`), an interrupted job no longer keeps the watch out, memory `none` or
  off reads as off on Saúde, `bin/memory-dev` requires `bge-m3` loaded, every test's runtime machine refuses commands
  unless it has a fake, and [ADR-0012](../../adr/0012-the-memory-runtime-in-the-core.md) records why the runtime is the
  Core's.
- [ ] Left to the owner's real-machine checks, issue #295 (P5-01
  real-machine checks): the manual run on a clean macOS VM and a clean Ubuntu or WSL2, recorded, which also confirms
  OrbStack's first-start prompts, `pkexec` from a login service, and whether get.docker.com's and LM Studio's scripts
  still match P0-05's checksums (a mismatch is refused, by design); from P5-05 ([ADR-0013](../../adr/0013-the-readings-of-routed-recall.md)), the recall legs' 2 s
  deadlines measured on a live server (the 0.40 threshold, where a question nothing answers lands and the reranked
  knowledge search were measured in P5-10i, on `bin/memory-dev` with `bge-m3` loaded). The
  Reparar buttons on the Memória screen (P5-10b) and the setup wizard's step (P8-04) start these same jobs.

**P5-02 checklist** (the decisions are Q-27 … Q-32, on their recommended defaults):

- [x] `memory.server` on `Outbound`'s closed list, local only: refused to any remote host in every memory mode.
- [x] `Brain::Extensions.request`, the extension's bridge to `Outbound`, and the manifest's `outbound:` list.
- [x] The official `extensions/hindsight/` (manifest, engine, PT-BR locale, contract snapshot) with
  `Hindsight::Client`: health, version, bank upsert and config, retain (sync and async), stats, recall, document read
  and delete, knowledge banks (create, ingest, search, delete), template export, transfer export and restore;
  `Unavailable`, `Failed`, `nil` for a missing document, ids checked and escaped; `base_url:` defaulting to
  `http://127.0.0.1:8890`.
- [x] Client tests on P0-05's cassettes and on the fake Hindsight; the bridge, manifest, `Outbound` and privacy tests.
- [ ] Left to later tasks: the bank archive's download after a transfer export (P5-10, verified live first); recall
  deadlines under `Outbound`'s 30-second read timeout (done in P5-05: a per-call `timeout:` and a per-leg deadline); the server's own cloud LLM calls in `full` mode (P5-04).

**P5-03 checklist** (the decision is Q-33, on its recommended default):

- [x] The two banks: the Core's `memory` and `knowledge` are `hindsight`'s `brain` (created on first use with embed
  mode's `chunks`, no observations) and `brain-knowledge` (created on first ingest), through `Hindsight::Provider`,
  now the extension's registered memory provider (`capabilities: [memory.recall]`).
- [x] Routing by the original's kind and reference flag (H-04), never by the LLM; a flag that changes moves the document
  between banks.
- [x] Document ids are codes (`SRC-`, `DEC-`, `WIN-`); tags keep Brain 2's vocabulary (`pessoa:`, `proj:`, `goal:`,
  `tipo:decisao`, `tipo:entrega`, `prov:`, `classe:`).
- [x] Signatures (SHA-256 of what is sent), kept per document in the new `memory_documents` table: an unchanged
  document is never re-sent.
- [x] `Memory::Sync`: pending and deletes, queued retains tracked to done or failed, backoff (1 min → 12 h), a server
  that does not answer ends the run; debounced after writes (`Memorable`, 30 s) through `Memory::SyncJob`, which runs
  as the system; stored files opened with `O_NOFOLLOW` inside the storage root, symlinks skipped.
- [x] Rebuild with a cost preview: documents, characters and tokens per bank, the cost in full mode at a given price
  or "custo não estimado"; refused when the corpus changed since the preview, and without the owner.
- [x] The memory contract grows `store`, `status`, `forget`, `Document` and `Unavailable` (spec/11 §4); the router
  and sync share `Memory.provider`.
- [x] Tests: corpus (routing, ids, tags, signatures, unicode, symlink skips), sync on the fake Hindsight (including
  "an unchanged document is never re-sent"), the provider, the fake's `holding` mode for queued operations.
- [ ] Left to later tasks: the step inside Auto-sync (P4, once `AutoSync` exists); the bank settings for full mode
  (P5-04); the base URL from the runtime's port (P5-01);
  ranked, labelled recall (P5-05); the Bancos panel and the rebuild as a live job (P5-10).

**P5-04 checklist** (the rulings are H-06, H-07, M-05 and P-10; P-10: choosing a cloud provider for memory is the
consent, with no typed `ok`):

- [x] `MemorySetup` takes the mode (`none`, `embed`, `full`), a provider per slot from Brain 2's curated list
  (`MemorySetup::Catalog`) plus `custom` with its endpoint and model (new `base_urls` and `slot_models` columns), the
  models per operation and each slot's key, as one owner act (`configure`). Defaults: local embeddings, no reranker.
- [x] A remote `base_url` needs `https`; plain `http` only on this machine or the local network; no user or password
  in the address; a vendor's own provider takes no endpoint of the owner's.
- [x] Switching a slot's provider, or a custom endpoint's host, clears the slot's key unless a new one comes with it.
- [x] The owner (or an agent relaying his words) is present; an agent alone or an unattended run is refused.
- [x] The consent per slot (`memory_setup_consented`, with provider and hosts) is recorded before the setup is saved;
  a refusal saves nothing and a failure rolls back the consent and the keys; a slot that turns local loses it.
- [x] Full mode checks only the LLM slot's key: another slot's key does not open it. No key reaches the events.
- [x] `Memory::EnvFile` writes the 0600 file with `HINDSIGHT_API_*` variables only, filling each slot's key from its
  Credential; `hindsight` supplies only the variable map (`Hindsight::Environment`, with a `Secret` where a key goes);
  Compose gets the file's path, so no secret is in argv.
- [x] `Outbound::Policy`'s comment now says P-10, and a memory slot reaches only its chosen provider's hosts.
- [x] Tests: `MemorySetup` (presence, consent order, rollback, `https`, key clear, LLM-key-only, no key in events),
  `Memory::EnvFile`, `Hindsight::Environment`, `Outbound::Policy`, settings validation, and the privacy suite per mode.
- [ ] Left to later tasks: the Memória screen (cfg-memoria pick C, P5-10); wiring the env file into the runtime's
  start (P5-01); the local-embeddings engine per P0-05 / Q-03 (the catalog only points at LM Studio's `bge-m3` on the
  host); subscription LLMs that sign in inside the container (P5-01); the decider's providers (P5-08); the bank
  settings for full mode.

**P5-08 checklist, part 1** (the rulings are G-08, H-07, L-15, N-10 and N-11; spec/05 §3: P-10 does not cover the
decider, so the hosted one keeps its typed consent; option B on issue #87: part 1 now, part 2 after P5-01 and P3-06):

- [x] `Brain::Platform` (`lib/brain/platform.rb`): Apple Silicon Mac, Intel Mac, Linux or WSL2, from Ruby's build and
  the kernel's release; `Brain::Platform.as(kind)` for tests.
- [x] The decider slot in `MemorySetup::Catalog`: `off` (default), `local` (`hs-decide-1-flash`), and the hosted
  `hindsight` (`inference.hindsight.vectorize.io`), `openai` (`api.openai.com`) and `typesafe` (`api.typesafe.ai`); no
  custom endpoint; no schema change (the slots are JSON columns).
- [x] `MemorySetup#configure` takes the decider: `local` is refused off Apple Silicon, and everywhere until the
  installer ("decisor local chega com o instalador (P5-01)"); a hosted one needs `consent: "ok"` (relayed: the owner's
  own quoted `ok`), recorded as `memory_setup_consented` with `typed: true` before the setup is saved; a missing or
  wrong word saves and records nothing; switching provider asks again and clears the old key; no key in any event; the
  decider key never opens full mode.
- [x] `Outbound::Policy` opens `memory.decider` only with the consent, memory on, to the chosen provider's hosts, over
  `https` only.
- [x] The key seam: `Brain::Extensions.request(…, secret: "decider")`, the Core putting the slot's `Credential` in the
  `Authorization` header; only the purpose's own slot; the extension never reads the value (R8).
- [x] The contract: `MemoryProvider#decide(question)` answering a `Verdict` (answer, reason, provider, model), with
  `Question` and `Subject`, capability `memory.decide`; `hindsight` implements it in `Hindsight::Decider` (the
  systemone wire and the openai wire), declares `memory.decider` in `outbound`, with PT-BR strings in its locale.
- [x] `Memory::Decider` (`available?`, `same_task?`), sending only codes, titles and people's slugs.
- [x] Merges: `Task#merge_or_propose` for the agent (yes merges with the verdict on `task_merged` and `task_dropped`,
  undone in one step; no refuses with the reason; off or down opens one `unificar-acao` proposal per pair, with the
  error in its evidence); `Autonomy::Policy`'s owner act × agent cell is `:verdict`, for verbs that declare `decided`
  (`merged`, `dropped`); unattended merges stay refused.
- [x] Tests: `Brain::Platform`, `MemorySetup` (decider slot, `local` refused on Linux, WSL2 and Intel Mac, the
  consent order, nothing saved without `ok`, key cleared on switch, no key in events), `Outbound::Policy`, the privacy
  suite per mode, `Hindsight::Decider` on a fake `/v1/systemone` (yes, no, malformed, down) and a fake OpenAI answer,
  the bridge's secret, `Memory::Decider`, `Autonomy::Policy`, and Brain 2's merge cases with the decider on and off.
- [ ] Left to part 2: the MLX runtime as live jobs on P3-06's `Run` (install, start, verify, repair: a hash-locked
  venv, the model pinned to a reviewed revision, the key in a 0600 env file, repair steps, `Services::Watch`), and the
  local decider then allowed on Apple Silicon; the manual MLX run on Apple Silicon and the recorded hosted run on Linux
  (which also pin the systemone answer's exact shape); the decider's choice on the Memória screen (P5-10); its cost in
  the meter (P5-09 counts its calls; P5-09b prices its tokens). Part 2's checklist follows.

**P5-08 checklist, part 2** (the local decider on MLX, issue #87; the rulings are G-08, H-07, L-15, N-10 and N-11):

- [x] `Memory::Runtime::Mlx`: Hindsight's `hs-decide-1-flash` on a Mac with Apple Silicon, kept in the data folder's
  `decider/` (venv, model, pip's and Hugging Face's caches, log, key), every command built from nothing (no
  `pip.conf`, index or token of the owner's), refused off Apple Silicon.
- [x] Pinned, never floating: packages from `config/brain/decider/requirements.lock` with `--require-hashes
  --only-binary=:all: --no-deps`; the model at a full commit (`REVISION`); the server package from that revision's
  `serving/` folder, offline; no `trust_remote_code`. A lock that pins nothing, or one loose line, refuses the local
  decider in `MemorySetup#configure` and in every install step, with a plain reason.
- [x] The key: Brain's own, random, in a 0600 env file written whole by rename; the launcher
  (`config/brain/decider/serve.py`) reads it inside the server's process, so it is in no argv, env, event or log.
  `Brain::Extensions.request(…, secret: "decider")` puts it only on a call to the decider's exact loopback address
  (`http://127.0.0.1:<its port>/`), never the hosted vendor's Credential; a key file that cannot be read refuses.
- [x] The server outlives its step (`Machine#spawn_detached`: absolute path, exact env, no shell, its own process group,
  output to a 0600 log, the previous start's kept as one generation), on 8870 (18870 in development) or the next free
  port, never the memory server's or a reserved one. The launcher takes `decider/server.lock` before the key and the
  model, for its whole life, and a second one exits there; whether Brain's server runs is that lock, never a pid
  (pitfall 14). A start beside a held lock waits, then says the decider is still loading, and never spawns a second;
  a port that answers without the lock is another program's, and the start takes the next free one; a server that
  exits as it starts fails at once with its own cause.
- [x] A venv whose Python went away (Homebrew moved a minor) is an install to do again: the marker goes first, then
  `venv --clear`, then every step after it.
- [x] Live jobs (L-15): `decider_install` (Python, venv, packages, model, server, key, start, one real judgement),
  `decider_verify`, and the repairs `decider_repair_start`, `_model`, `_packages`, each an owner act ending in a
  judgement on two demo tasks, with PT-BR steps and failures. No port repair until a stop exists (it would leave the
  old server running, with its copy of the model).
- [x] The watch: after the memory server and its embeddings, the decider not installed (Saúde offers its install) or
  stopped (the watch starts it again, as the system, once per stop: a restart of the Mac stops it). A running decider
  job keeps the watch and Saúde's memory fix out, so two jobs never race on one folder and port.
- [x] `Memory::Decider` counts the local decider once installed, and puts the runtime's address in the Slot;
  `hindsight` speaks the systemone wire to it. `MemorySetup#configure` takes `local` on Apple Silicon with nothing to
  type (nothing leaves), dropping the hosted consent and key.
- [x] Tests on a fake MLX runtime: the install end to end, the pins, the env, the key (0600, unreadable refuses, in no
  argv), the ports, start and repairs, the diagnosis, the watch and Saúde, presence, the bridge's loopback-only key, the
  local wire, and Brain 2's merge case with the local decider on and down.
- [ ] Left to the owner's real-machine checks: resolving and reviewing the lock's exact versions and hashes on an
  Apple Silicon Mac (until then the lock pins nothing and the local decider stays refused, saying so), with the list
  of Pythons (`Mlx::PYTHONS`, 3.12 and 3.13 today) settled against it; the manual MLX run; the recorded hosted run on
  Linux (which pins the systemone answer's exact shape).
- [ ] **A precondition of the PR that fills the lock:** a probe of the server's own (a health or models route, with
  Brain's key), in `Mlx#serving?` and `Memory::Decider` before the key goes out. Today any answer on the recorded port
  counts while Brain's lock is held, and between a restart of the Mac and the watch's start, the Core would send the
  key and two task titles to a program that took the port.
- [ ] Left to later tasks: the Memória screen's choice (P5-10), the decider's tokens in the cost meter (P5-09b; P5-09
  counts its calls), stopping the decider when the owner turns it off (P5-10) or uninstalls Brain (P8-07), and the port
  repair once that stop exists.
