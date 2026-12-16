# Phase 1 — Domain core

**Goal:** every Brain 2 rule that Brain 3 keeps, as Active Record models that record their own history, proven
against the Brain 2 oracle through the importer, on the extension core every official extension is built on
(N-01, N-02, N-07). When this phase ends, Brain 3 can import any Brain 2 instance and
compute everything the screens and tools need. There is no UI yet beyond what tests need.

Rules for every task:

1. **List the rules before writing code.** Each PR description lists the rules the Brain 2 module enforces, with
   `file:line` ([`../../reference/v2/v2-inventory/01-ledger-core.md`](../../reference/v2/v2-inventory/01-ledger-core.md)
   lists most of them). Then write the tests, then the code.
2. **Port the test cases, not the mechanics.** Each task names the Brain 2 test files whose cases it ports.
3. **PT-BR messages stay identical**, unless a message mentions a command line (L-07) or trips the data gate. In
   that case, change as few words as you can.
4. **The domain suite runs in under a minute** (M-01).
5. **Every domain method records its event.** The static test `every_domain_method_tracks_test` stays green.
6. **Tests are the Done when.** If a task lists **Tests** and no **Done when**, it is done when those tests pass
   in CI. The PR shows that run's real output.

**Dependencies:**

- P1-01 → P1-02 → P1-03 → P1-04;
- then the extension core, P1-05 → P1-06 → P1-07, before the first official extension (P1-14);
- P1-08 … P1-14 in any order, two or three at a time (P1-14 is built as the `processes` and `opportunities`
  extensions on P1-05 and P1-06);
- P1-15 and P1-16 after P1-04; P1-17 after P1-05 and P1-15;
- P1-18 after P1-04 … P1-17;
- P1-19 after P1-18;
- P1-20 after P0-03, P1-19, P1-05 and P1-07;
- P1-21 last; P1-22 (added 2026-12-15, P-05) after P1-10.

---

### P1-01 History, presence and errors

- **Goal:** the spine every model hangs on ([ADR-0001](../../adr/0001-active-record-is-the-truth.md)).
- **Port from:** `core.py` (envelope, `by`, `prov`, `sistema`), `util.BrainError` codes, `core.FACT_TYPES`,
  `core.NIGHT_FORBIDDEN`.
- **Do:**
  - `Current`: presence, actor kind and name, run, quote, and `time`/`today` in the machine's zone, read on every
    request and job (B-14).
  - The `Event` model and the `Eventable` concern (`track_event`, the Fizzy pattern).
  - SQLite triggers that raise on `UPDATE` and `DELETE` of `events`.
  - The `Brain::Error` hierarchy mapping to the F-06 codes.
  - `test/static/one_writer_test.rb` and `events_immutable_test.rb`.
- **Tests:** events are immutable; `track_event` reads presence from `Current`, never from arguments; error codes map
  to HTTP statuses.
- **Done when:** the static and model tests are green, and the domain suite takes under 60 s (it will be tiny).
- **Rulings:** C-01, C-05, C-06, D-10, F-04, F-06 · **Depends on:** P0-01

### P1-02 Codes and legacy IDs

- **Port from:** `ids.py`, the legacy translation in `schema.normalize_event`.
- **Do:**
  - `IdSequence`: one row per prefix, bumped inside the creating transaction, never reused.
  - `Codes.parse`, which accepts `A-0146 D- E- R- M- S- F- G1 P3 P3.2` and returns the current form.
  - `to_param` by code, and route constraints for codes.
- **Tests:** every legacy form; codes never reused after drop, merge or delete; widths and padding.
- **Done when:** the tests are green. (Code-assignment parity against the oracle comes in P1-20.)
- **Rulings:** C-04, C-12 · **Depends on:** P1-01

### P1-03 People, identity and settings models

- **Port from:** `people.py` (resolver, aliases, folding), `config.py` (the settings that become models),
  `schema.py` (`OWNER_ONLY`, `NEVER_AGENT`).
- **Do:**
  - `Person` (exactly one owner) and `PersonAlias`. The resolver returns one person, or raises `ambiguous` with the
    candidates. "eu" means the owner.
  - `AccessToken` (scopes `read`, `write`, `relay`; stored as a digest; revocable).
  - `Credential` (`encrypts :value`; write-only; [ADR-0004](../../adr/0004-secrets-with-rails-encryption.md)).
  - `Profile`, `Shift`, `Preference`, `Source`, `Repository`, `Harness`, `DoorSetting` and `MemorySetup` (schema and
    validations only).
- **Tests:**
  - resolver cases from `test_brain.py` (people sections);
  - a credential value is never readable through `as_json`, `inspect` or logs (`filter_parameters`);
  - several shifts per weekday are allowed (B-14).
- **Rulings:** B-12, B-14, F-04, M-05 · **Depends on:** P1-02

### P1-04 Tasks

- **Port from:** `state.py` (actions), `schema.py` (enums, `LIST_FIELDS`), `dates.py`; the action rules in
  `01-ledger-core.md`.
- **Do:** `Task` with these concerns:
  - `Closeable` (how and outcome), `Droppable` (reason), `Reopenable` (reason);
  - `Blockable` (`TaskBlock`: blocked_by and unblocks); closing a task annotates what it unblocks and never closes it;
  - `Involving` (people), `Notable`, `Parkable` ("Depois");
  - due dates: a firm due, or a suggested due with `due_reason` that only the agent sets; confirming it; any owner due
    is firm;
  - effort and priority.

  List rules (G-10):
  - `mine` is the owner, always;
  - a new task for another person, with no list given, is `waiting`;
  - `waiting` or `watching` owned by the owner is accepted with a warning (L-21).

  Derived values: effective status, late, blocked, age. Every state change has its inverse.
- **Tests:**
  - the action cases from `test_brain.py`, `test_core_robustness.py`, `test_issue22_todo_filter.py` and
    `test_issue176_todo_kpis.py`;
  - every method × every presence.
- **Rulings:** D-07, E-11, G-09, G-10, L-21 · **Depends on:** P1-03

### P1-05 Loader, manifest and registry

- **Spec:** [`spec/11`](../../spec/11-extensions.md), [ADR-0010](../../adr/0010-extensions.md).
- **Do:** `extensions/<name>/` as Rails engines; `extension.yml` (name, version, `requires_brain`, `requires`, `enhances`, capabilities, `exports`, records, doors, routines, egress); the `Extension` model; the public API module and its registry of points ([`spec/11`](../../spec/11-extensions.md) §3); code-prefix registration with collision refusal; a static test that official extensions reference only the public API.
- **Done when:** a test-only extension registers a record type, a command, a nav item and an event subscription; the static test refuses a private reference.
- **Rulings:** N-01, N-02 · **Depends on:** P1-04

### P1-06 Dependencies and lifecycle

- **Spec:** [`spec/11`](../../spec/11-extensions.md), [ADR-0010](../../adr/0010-extensions.md).
- **Do:** the resolver (`requires`, `enhances`, `requires_capability`, version ranges; cycles refused); turn on with the chain; turn off dependents first; removal blocked while dependents exist; data kept on disable; catch-up of missed events on re-enable; topological order for routines; contract snapshots of `exports`.
- **Done when:** table tests over a fake graph, including the `opportunities` → `opportunity_drive` case.
- **Rulings:** N-07, R14 · **Depends on:** P1-05

### P1-07 The memory-provider and import-entry points

- **Spec:** [`spec/11`](../../spec/11-extensions.md), [ADR-0010](../../adr/0010-extensions.md).
- **Do:** the memory-provider contract (the provider legs behind the Core's router, exactly one provider active); the import entries `brain2_import` writes through.
- **Done when:** a fake provider answers the router; a test extension's import entry receives its Brain 2 records.
- **Rulings:** N-02, N-07 · **Depends on:** P1-06

### P1-08 Duplicates

- **Port from:** `dupes.py`, the `action.merged` and `not_dup` rules.
- **Do:**
  - similarity scores identical to Brain 2;
  - opening a task near an open one raises `duplicate_suspected` with the candidates, unless the caller lists the
    candidates it judged;
  - `DuplicatePair` (judged or not); `merge` (target and into, undoable) and `not_duplicate`.
- **Tests:** Brain 2's dupes cases; scores equal to the oracle's on the generated corpus (asserted in P1-20).
- **Rulings:** G-08 · **Depends on:** P1-04

### P1-09 Decisions, wins and narratives

- **Port from:** `state.py` (decisions, deliveries), the narratives in `FRESH/notes`.
- **Do:**
  - `Decision`: supersede chain, deciders, project;
  - `Win`: ref to a task, deliverable or project; result, evidence, impact (D-02 writes into it);
  - `Narrative` (`brief`, `week`, `recap`; untrusted body).

  An agent fact without a source is refused.
- **Tests:** supersede chains, including cycles refused; source-required types.
- **Rulings:** C-05, D-02, E-22, K-03 · **Depends on:** P1-04

### P1-10 Originals and artifacts

- **Port from:** `raw archive` / `raw where`, `snapshot`, `seed folder`, `linked.py` (fixed in 2.62.0);
  `test_rawsort_prefix.py`, `test_seed_folder.py`, `test_deliverable_files.py`.
- **Do:**
  - `Original` (`SRC-`), with Active Storage on Disk under the data directory:
    - kind and capture time;
    - sha256 dedupe;
    - status (`inbox`, `processed`, `descartado` with a reason);
    - snapshot `key` with content-hash dedupe.
  - `Artifact`, linked to its original, its people and projects, and an optional deliverable.
  - A deliverable lists **only its own** artifacts, one row per document (L-05).
  - The memory-routing attribute (H-04).
- **Tests:** dedupe; immutability (an original's file is never replaced); per-deliverable linking; snapshot hash
  dedupe ("silêncio").
- **Rulings:** C-02, E-16, E-17, G-02, H-04, L-05 · **Depends on:** P1-04

### P1-11 Review: proposals and questions

- **Port from:** `proposals.py`, `ask.py`, `review.py`; `test_review_core.py`, `test_review_queue.py`,
  `test_issue21_implicit_approval.py`.
- **Do:**
  - `Proposal`: Brain 2's kinds; accept, reject (with a reason) and expire; obsolete ones are swept; a rejected
    proposal is not re-proposed without new evidence.
  - `Question` (`ASK-`) with `QuestionMessage` as the dialog thread (D-09):
    - asking again with the same text and context returns the open question;
    - only the owner answers;
    - unattended may ask, never answer;
    - states: `aberta → respondida → aplicada` (or `descartada`).
  - `ReviewQueue`, a query over every source (E-09).
- **Rulings:** D-08, D-09, E-09 · **Depends on:** P1-04

### P1-12 Search

- **Port from:** `search.py` (accent folding, ranking), `index.py`; `test_index.py`, `test_index_fixes.py`.
- **Do:**
  - `rails-active_search` with its SQLite adapter, as Fizzy uses it ([`../../spec/02-domain-model.md`](../../spec/02-domain-model.md) §5).
  - **Verify that the FTS5 tokenizer can fold accents** (`unicode61 remove_diacritics 2`). If the adapter cannot,
    write the workaround in an ADR.
  - `has_search` on the searchable models; codes and legacy codes searchable.
- **Tests:** accent-insensitive queries; codes; ranking on 50 queries against the oracle's search results (in P1-20).
- **Rulings:** E-04, K-04 · **Depends on:** P1-04

### P1-13 Planning

- **Port from:** `planning.py` (tree, progress, health), the `PLANNING/log.md` semantics, `plan.*` events.
- **Do:**
  - `Goal`, `Project` and `Deliverable` (no padding in their codes).
  - Progress: the weight of done deliverables ÷ the weight of non-cancelled ones. `ProgressDeclaration` is shown
    beside it and never replaces it.
  - Health and lateness, with Brain 2's reasons.
  - `PlanChange`: diff, reason and approval. **Structural changes are refused without an owner approval**, which means
    the owner's session, or a relay with a quote (class 3).
  - Removing a node is allowed only when it has no history, and the code is never reused.
  - The "Fora do plano" query (E-08).
- **Tests:** the planning cases from `test_brain.py`; progress with cancelled items and weights; the health reasons;
  the structural gate × presence.
- **Rulings:** C-09, D-04, E-08, K-01 · **Depends on:** P1-04

### P1-14 Portfolio, as the `processes` and `opportunities` extensions

- **Shape (N-02):** two official extensions on the extension API ([`../../spec/11-extensions.md`](../../spec/11-extensions.md)).
  `Area` and `DocLink` stay in the Core. `opportunities` `enhances` `processes` (the opportunity's process link appears
  only when `processes` is on) and exports the record, its events, `opportunities.update` and the record-tab slot.

- **Port from:** `portfolio.py`, `cli_portfolio.py` rules, `test_ice_rubric.py`, `test_issue23_people_portfolio.py`.
- **Do:**
  - `Area` (slug, aliases).
  - `Process`: hours per month = executions per month × duration × number of executors.
  - `Opportunity`:
    - the status machine; the laterals need a reason;
    - an agent may create only `ideia`;
    - `em-andamento` only through promotion;
    - ICE impact, confidence and ease 1–5, with suggested flags and reasons, and the score computed;
    - gain in hours is declared only, never estimated.
  - `Opportunity::Rubric`, the single source of the rubric.
  - `promote` → `PlanChange` at the chosen level.
  - `DocLink` (watched).
- **Rulings:** K-02, N-02, N-07 · **Depends on:** P1-13, P1-05, P1-06

### P1-15 Autonomy: evidence, approvals, policy and undo

- **Port from:** `gates.py`, the approval bindings (`focus.py` plan sha, `share.py` content hash, `feedback.py`).
- **Do:**
  - `Evidence`, with the hard-signal kinds of [ADR-0003](../../adr/0003-autonomy-approvals-and-undo.md).
  - `Approval`: via `ui`, `cli` or `mcp`; quote; payload digest.
  - `Autonomy::Policy`, a table of command class × presence × evidence → allowed or the refusal code.
  - The undo registry: every class 2, 3 and 4 method declares its inverse or `irreversible: reason`.
  - `Event#undo`, recording `undoes_event_id`.
  - The "fez sozinho" query (D-03).
- **Tests:**
  - the policy, as a table test;
  - the `test_sec_approval_gates.py` and `test_open_gates.py` cases;
  - `test_nightly_flag.py` cases, adapted to presence from the token;
  - `undo_declared_test`.
- **Rulings:** D-01 … D-10, E-11, L-01, L-02 · **Depends on:** P1-04

### P1-16 Outbound gateway and the egress register

- **Do:**
  - `Outbound` with the closed purpose list ([`../../spec/01-architecture.md`](../../spec/01-architecture.md) §7):
    - the policy reads the settings;
    - loopback is classified `local`;
    - every call writes an `EgressEntry` (when, purpose, host, bytes, payload class; never the content).
  - `test/static/outbound_only_test.rb`.
  - The privacy suite's skeleton: with every door off and memory `none`, the whole suite makes zero non-loopback
    requests.
- **Rulings:** H-06, J-07 · **Depends on:** P1-03

### P1-17 Extension identity

- **Spec:** [`spec/11`](../../spec/11-extensions.md), [ADR-0010](../../adr/0010-extensions.md).
- **Do:** each extension acts with its own scoped identity (`actor_kind: extension`); writes only through commands; another extension's data only through its exported commands; it cannot lower a Core gate or approve.
- **Done when:** presence-table rows for the extension actor; a refusal test per rule.
- **Rulings:** N-05, R5, R7, D-10 · **Depends on:** P1-05, P1-15

### P1-18 Queries

- **Port from:** `model.py`, `render.view_model`, `linked.py`, `review.py`; `test_issue176_todo_kpis.py`,
  `test_tarefas_naming.py`.
- **Do:** query objects returning plain data for:
  - the Cockpit: three numbers, "Precisa de você" top 5, today and the next 7 days, recent wins, the goals strip;
  - Tarefas: board columns, the KPI strip, Aguardando with age, Observando;
  - the planning tree page, the project page and the goal page;
  - people pages, decisions, wins and the timeline;
  - linked files per deliverable;
  - the portfolio overview, funnel, matrix and map, served by the portfolio extensions (P1-14).
- **Tests:** view-model parity with the oracle on the same keys (asserted in P1-20). Allowed differences go in
  `test/import/allowed_differences.yml`, each with a reason.
- **Rulings:** E-08, E-20, K-01, K-02, K-03 · **Depends on:** P1-04 … P1-14

### P1-19 The bakery demo

- **Port from:** Brain 2 `demo.py`, the mockup data (`docs/mockups/assets/data.js`), Writebook's `DemoContent`.
- **Do:**
  - `DemoContent.create` builds "Forno & Farinha" (A-07):
    - the owner and the cast;
    - three goals with projects and deliverables;
    - tasks in every list and status;
    - decisions, wins, proposals and questions (one with a thread);
    - processed originals with artifacts, and the portfolio.
  - `bin/rails demo:reset` (idempotent) and `demo:scale[N]` (generated, never committed).
  - Test fixtures are the same cast.
- **Done when:** `demo:reset` twice gives the same counts; the test fixtures load; the domain suite takes under 60 s.
- **Rulings:** A-07, M-01 · **Depends on:** P1-18

### P1-20 Importer and import parity

- **Port from:** the folds in `state.py` and `planning.py` (the oracle), `harvest.py` (to know what **not** to import);
  [`../../spec/09-import-from-v2.md`](../../spec/09-import-from-v2.md).
- **Do:**
  - `Import::V2`, inside the official `brain2_import` extension (N-02), which writes each extension's records through
    its import entry. It reads a Brain 2 instance:
    - the ledger: split on `\n` only; all 67 types mapped (66 and 67 since the `cedf8dd` pin, Q-08); unknown top-level keys dropped; unknown `data` keys kept
      (L-20); legacy IDs; `MSG` as history only;
    - the planning files, the profile and the artifacts;
    - RAW files copied into Active Storage;
    - the config, mapped to settings (work hours → shifts, `watch.toml` → `Source`);
    - every event, imported as `v2_<type>` history.
  - An unreadable line stops the whole import.
  - `bin/rails import:check <folder>` writes the check report to the terminal and a local file, never to the
    repository.
  - The parity tests compare Brain 3's state with the oracle's JSON for the demo and seeds 1–10 (P0-03).
- **Tests:** `test/import/*` (parity, the unknown-keys policy, all-or-nothing, legacy IDs, unicode U+2028/U+2029/U+0085/U+000C, symlink skipping in `RAW/**`, strict `watch.toml` `enabled` booleans).
- **Done when:** parity is green on the demo and seeds 1–10, with allowed differences only.
- **Rulings:** C-04, C-07, C-08, J-02, L-20, N-02 · **Depends on:** P0-03, P1-19, P1-05, P1-07

### P1-21 Phase report and the owner's first look (OWNER)

- **Do:**
  - Write `docs/reports/phase-1.md`: suite times, import time on the scale fixture, deviations, and the ported,
    dropped and replaced counts per Brain 2 test file.
  - **OWNER:** run `bin/rails import:check <a copy of the Brain 2 folder>` on his machine, read the report, and tell
    the agent what looks wrong. Only counts and pass or fail go into the PR.
- **Done when:** merged; the owner's findings are recorded as tasks or questions.
- **Rulings:** A-06, A-07 · **Depends on:** P1-20

### P1-22 Originals in a folder by year and month (P-05)

Added on 2026-12-15, after P1-10 was built with Active Storage's opaque keys, when the owner asked for "uma pasta
navegável por ano e mês, como no Brain 2" ([ADR-0006](../../adr/0006-originals-in-active-storage.md) § Amendment).

- **Do:**
  - `Original.capture` attaches the file with the key `<AAAA>/<MM>/<kind>/<file name>`: year and month of the
    capture time, the file name made safe for every OS, ` (2)`, ` (3)`… before the extension on a clash.
  - **Storage.** Active Storage's Disk service nests every key under two two-character folders (`folder_for`), so the
    stock service would write `files/20/26/2026/12/…`. An `originals` service subclasses `DiskService`, stores the
    file at the key's own path and keeps `path_for`'s path-traversal checks. It overrides a private method, a risk on
    Rails upgrades recorded under A-10 ([`stack.md`](../../engineering/stack.md), Version policy).
  - **Naming.** The blob key is a separate attribute, `storage_key`, because `originals.key` already means the
    snapshot key (ADR-0006 §5).
  - **Importer.** `app/models/brain2/writer.rb` writes the same keys on the same `originals` service, with each RAW
    file's year, month and kind (ADR-0006 Amendment §4); import parity stays green.
  - **Reclassifying** an original moves its file to the new kind's folder.
  - **Moving a file** (the one-time move of the originals already stored, and a reclassification) copies it,
    verifies the copy's sha256, re-points the blob, then deletes the old file. The one-time move is idempotent.
  - **Missing files.** `Original.missing_files` lists an original whose file is gone (renamed or moved by hand), and
    `bin/rails originals:check` prints it. Saúde shows it when P8-07 lands; "Mostrar na pasta" says the file is
    missing (P2-09).
- **Tests:** the key for each kind and a name clash; the real path on disk (`files/2026/12/meetings/ata.md`, no
  two-character folders); dedupe and immutability unchanged; imported RAW files keep year, month and kind; a
  reclassification moves the file; the move on a fixture directory, run twice, and a sha256 mismatch keeps the old
  file; a missing file reported.
- **Rulings:** P-05, C-02, E-16, A-10 · **Depends on:** P1-10, P1-20
