# 09 — Importing a Brain 2 instance, and the switch

SQLite is the truth in Brain 3 (C-01), so a Brain 2 instance is **imported once**. It is not adopted in place,
and the two apps never share data (C-07, C-08). The Brain 2 folder is never modified. It remains a valid Brain 2
instance and is the archive (and the way back) after the switch.

The importer is the official `brain2_import` extension (N-02). Before importing the records of an extension
(`processes`, `opportunities`, `opportunity_drive`, `focus`, `git_repos` and the source kinds), it turns that extension
on, then writes through the extension's import entry ([`11`](11-extensions.md) §3) with `actor_kind: import`. The
dispatcher is `Brain::Extensions.import(name, records, by: "brain2_import")` ([`11`](11-extensions.md) §4). The Core's
own records go through `Brain::Extensions::CoreImport`, the Core's import entry, which writes only into a fresh
database (C-08). The whole instance is read before anything is written, and everything is written in one
transaction: the Core's records, then each extension's (`processes`, then `opportunities`), then the doc links that
name them, then every Brain 2 event as history. The switch (§4) is offered only on a 3.0 that ships the whole of N-08.

## 1. What is read

| Brain 2 part | Path (inside the Brain 2 checkout) | Becomes |
|---|---|---|
| Ledger | `vault/PROCESSED/_ledger/events.jsonl` | the models ([`02`](02-domain-model.md)), plus every event imported as history (`v2_<type>`, the original envelope in `particulars.v2`) |
| Planning | `vault/PLANNING/goals.md`, `log.md` | `Goal` / `Project` / `Deliverable`, `PlanChange` history |
| Profile | `vault/PROFILE/` | `Profile` (the curated text) |
| Originals | `vault/RAW/**` (by year, month and type) | `Original` records with files **copied** into Active Storage ([ADR-0006](../adr/0006-originals-in-active-storage.md); symlinks skipped; still under Active Storage's random keys until the importer writes the `<AAAA>/<MM>/<kind>/` keys of the ADR's Amendment §4, so run `bin/rails originals:move_to_folders` after an import); kind from the type folder; capture date from the path, at noon of the month's first day in the machine's zone (B-14), and every day read back from it is read in that zone |
| Artifacts | `vault/PROCESSED/<year>/<month>/*.md` | `Artifact` records linked to their originals (through `artifact.added.raw`); an artifact with no day of its own takes its original's capture day |
| Notes and narratives | `vault/FRESH/notes/`, inbox notes | `Narrative` and note originals |
| Config | `config/brain.toml`, `config/watch.toml` | settings models: profile and owner, work hours → **shifts** (B-14; a lunch break splits the day in two), sources → `Source` (`enabled` is read as Brain 2's `watch.is_enabled`: a TOML boolean as it is; a string is on only when it says so, so `no`/`off`/`disabled`/`false` and anything unknown are `false`; no `enabled` is on; a window Brain cannot read becomes `1d`, and the report says so; the fields that say what is read become one line, `target`, and the report names each field that did not come; the source comes switched off when one of them may have narrowed what is read, ADR-0019 item 34), memory setup, doors |
| Secrets | `config/.env` | **not read by default**. The import lists the secret *names* it found, and the owner re-enters them, or lets Brain import them encrypted with one explicit click. The values are never shown or logged. |

The following are **not** imported:

- `FRESH/` views, the dashboard HTML and the `FRESH/_index` search index (all derived);
- service units and Brain 2's memory bank. The memory is rebuilt (H-02, [`05`](05-memory.md) §2).

## 2. Rules carried from the Brain 2 ledger

The importer **ports Brain 2's fold rules once**. The oracle is Brain 2's `state.py` and `planning.py` at a pinned
commit; the inventory is [`reference/v2/v2-inventory/01-ledger-core.md`](../reference/v2/v2-inventory/01-ledger-core.md).

- Parse by splitting on `\n` only. Strings may contain U+2028, U+2029, U+0085 and U+000C.
- Every one of the 67 event types has a mapping, listed in [`reference/v2/A-event-types.md`](../reference/v2/A-event-types.md).
- **Unknown top-level keys are dropped. Unknown `data` keys are kept** in `particulars.v2`. This Brain 2 behaviour
  is documented and pinned by a test (L-20).
- Legacy IDs (`A-0146`, `G1`, `P3`, `P3.2`, …) are translated. Each sequence is seeded at Brain 2's maximum plus
  one (C-04).
- `message.*` (MSG) events are kept as history only. There is no messages feature (J-02).
- `ids.migrated` and other meta events are kept as history.
- If a line cannot be read, the **whole import stops**, reporting the line number. There is no partial import.

## 3. The check report (C-07)

Before anything is switched, the import runs into a **fresh** database as a live job and shows a report the owner
can recognise:

- events by type: Brain 2 count against imported count;
- open items: tasks by list and status, late tasks, open proposals and questions;
- goals with their progress and health, computed by Brain 3 beside Brain 2's own numbers when Brain 2's Python is
  available;
- codes: highest per prefix, legacy forms found, conflicts (none expected);
- files: originals copied, skipped (too large, with the limit shown) and missing.

The report never leaves the machine and never goes into the repository. `bin/rails import:check <folder>` imports
into a fresh SQLite database with its own file store, in a folder of its own under `BRAIN_IMPORT_CHECK_DIR` (or the
system's temporary folder), prints the report and writes it there as `relatorio.md`; a folder inside the repository is
refused. The owner can re-run the import, which
replaces the imported database, until it matches. Only then is "Usar o Brain 3" offered.

## 4. The switch

The switch is one confirmed live job:

1. Back up, both locally and as Brain 3's first backup.
2. Stop Brain 2's routine units and its bridge. Keep their files aside so they can be restored.
3. Re-register the agents: the MCP server `brain3` becomes `brain`, and Brain 2's registrations are removed (with
   confirmation).
4. Rename the app from "Brain 3" to "Brain", and take over the agent-facing names (B-10).
5. Rebuild memory (H-02). In full mode the screen first shows the cost estimate described in
   [`05`](05-memory.md) §2.
6. Record the switch in history.

**Going back** is possible after the switch: Configurações › Instância › "Voltar para o Brain 2" restores Brain 2's
units and registrations, and Brain 2 runs on its untouched folder. Anything done in Brain 3 after the switch stays
in Brain 3, and a JSONL export is available.

## 5. Import parity (the safety net)

Tests in `test/import/`:

- **Oracle.** A pinned Brain 2 checkout (Python) dumps its folded state as canonical JSON (people, tasks, decisions,
  wins, proposals, questions, the planning tree with progress and health, the portfolio with hours and ICE, and the
  Drive doc links of opportunities and processes with their suggestions, sync and close state). The
  input is the demo ledger and **generated ledgers** written by Brain 2's own writer:
  - all 67 types;
  - legacy IDs;
  - unicode, including U+2028 inside strings;
  - supersedes, merges, reopen cycles;
  - suggested due dates;
  - lateral opportunity stages.
- **Comparison.** The Brain 3 importer imports the same ledgers, and the test compares Brain 3's state with the
  oracle's JSON. The allowed differences are listed in `test/import/allowed_differences.yml`, each with its reason,
  for example `MSG` history only.
- **Isolated Python.** Whenever Brain invokes Python for the Brain 2 oracle or check report, it runs `python3 -I` with
  an explicit working directory so `cwd` cannot shadow standard-library modules.
- **Owner run.** The owner runs the same comparison on his own data, locally (`bin/rails import:check <folder>`).
  Its output never enters the repository.

## 6. User 1 (A-06)

The owner's main machine is the first real import:

- it happens after the Phase 9 import tasks are green;
- the owner reads the check report;
- he uses Brain 3 daily on the imported copy while Brain 2 keeps running untouched on its own folder;
- he switches when he is satisfied.

In this repository the result is reported as counts and pass or fail only. No content.
