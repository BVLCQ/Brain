# Phase 1 report — Domain core

Date: 2026-12-15 · Task: P1-21 · Plan: [`phases/phase-1-domain.md`](../plan/phases/phase-1-domain.md)

PR numbers: every task merged on Forgejo by rebase, so a task's commit on `main` carries its issue (`Issue: #n`) but not
its PR. A PR number appears only where a review-fix commit names it. This report writes **#n** for an issue and
**FJ#n** for a PR, and leaves the PR cell empty where git does not record it.

## 1. Verdict

**Phase 1 is not done.** 18 of its 20 build tasks are on `main`, the domain suite runs in 8 s, and import parity is
green on the demo and the ten oracle seeds. Three things are missing:

- **P1-15** (autonomy: evidence, approvals, policy and undo) is not merged. Its commit `c718462` sits on the branch
  `scope/p1-15-autonomy` (#27).
- **P1-17** (extension identity) has no commit. It depends on P1-15.
- **`every_domain_method_tracks_test`**, which rule 5 of the phase file asks to "stay green", was never written. No
  test of that name exists on `main` or on P1-15's branch.

The owner's first look (§8) is pending. Only he can run it, on a copy of his own folder, on his own machine.

## 2. What shipped

| Task | What | Commit | Issue | PR |
|---|---|---|---|---|
| P1-01 | `Current`, `Event` and `Eventable`, the immutability triggers, `Brain::Error` | `b846e84` | #13 | |
| P1-02 | `IdSequence`, `Codes.parse` with every legacy form, codes as params | `55bc2a1` | #14 | FJ#155 |
| P1-03 | `Person`, aliases and the resolver, `AccessToken`, `Credential`, the settings models | `1428135` | #15 | |
| P1-04 | `Task` and its concerns, the list rules (G-10, L-21) | `ab814f3` | #16 | |
| P1-05 | Extensions as engines, `extension.yml`, the registry of points | `dd3b746` | #17 | |
| P1-06 | The dependency resolver and the lifecycle | `b5b1e28` | #18 | FJ#163 |
| P1-07 | The memory-provider contract and the import entries | `d6da0c2` | #19 | |
| P1-08 | Brain 2's similarity scores, `DuplicatePair`, merge and not-duplicate | `be1c96b` | #20 | |
| P1-09 | `Decision` with its supersede chain, `Win`, `Narrative` | `23304e1` | #21 | |
| P1-10 | `Original` on Active Storage, `Artifact`, per-deliverable linking | `a08acf9` | #22 | |
| P1-11 | `Proposal`, `Question` with its thread, `ReviewQueue` | `c20b3b5` | #23 | |
| P1-12 | Search on `rails-active_search`, accents folded by FTS5 | `f313c9b` | #24 | FJ#179 |
| P1-13 | `Goal`, `Project`, `Deliverable`, progress, health, `PlanChange` | `70fead0` | #25 | |
| P1-14 | The `processes` and `opportunities` extensions, `Area`, `DocLink` | `cad93dc` | #26 | |
| P1-15 | Autonomy: evidence, approvals, policy and undo | **not merged** (`c718462` on its branch) | #27 | |
| P1-16 | `Outbound`, the egress register, the privacy suite's skeleton | `fe78052` | #28 | |
| P1-17 | Extension identity | **no commit** | | |
| P1-18 | The query objects behind every Phase 2 page | `6470f40` | #30 | |
| P1-19 | The bakery demo, `demo:reset` and `demo:scale[N]` | `ff6c5c0` | #31 | |
| P1-20 | `Import::V2` in `brain2_import`, `import:check`, the parity tests | `9e4fe7c` | #32 | FJ#186 |
| P1-21 | This report | this PR | #33 | |

Two tasks of later phases merged during Phase 1: P2-02 (owner session, `72c8318`, FJ#175) and P5-02 (memory client,
`b1de90e`). P5-02 opened Q-27 to Q-32, which run on their defaults.

## 3. Exit criteria

From the Phase 1 `/goal` in [`MASTER-PROMPT.md`](../MASTER-PROMPT.md) and the roadmap's exit summary.

| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | Each task's Tests and "Done when" pass in CI on the merged head | **not met** | P1-15 and P1-17 are not on `main` (§2) |
| 2 | The domain suite runs in under 60 s | **met** | `test/models`: 8.05 s (§4) |
| 3 | `every_domain_method_tracks_test`, `one_writer_test`, `events_immutable_test` and the public-API static test are green | **partly** | The last three exist in `test/static/` and pass in the full run (§4). `every_domain_method_tracks_test` does not exist |
| 4 | A test extension registers a record type, a command, a nav item and an event subscription | **met** | `test/lib/brain/extensions/registry_test.rb`, "registers each point under its extension"; `loader_test.rb` for delivery |
| 5 | Import parity is green on the demo and the 10 oracle seeds | **met** | `test/import/parity_test.rb`: 12 runs, 0 failures, 0 skips, against the pinned checkout `cedf8dd` (§4) |
| 6 | `docs/reports/phase-1.md` is merged | this PR | |
| 7 | `bin/ci` is green on `main` | **not re-run here** | Each merge passed the required `CI / test`. The system tests run in the push gate and in CI; they were not run for this report |
| 8 | The owner looked at his own import check | **pending** | §8 |

## 4. Acceptance output

The full suite, run by the batch on this branch's head (`09f573a`, which is `main`):

```
1309 runs, 7871 assertions, 0 failures, 0 errors, 0 skips
Finished in 32.86s (minitest); 40.6 s wall clock
```

The domain suite (`bin/rails test test/models`), on the build machine (macOS, arm64):

```
Finished in 8.048511s, 113.0644 runs/s, 458.9669 assertions/s.
910 runs, 3694 assertions, 0 failures, 0 errors, 0 skips
real 0m10.937s
```

With the official extensions' tests (`bin/rails test test/models test/extensions`): 985 runs, 4345 assertions, 0
failures, 11.12 s (13.1 s wall clock).

The import suite (`bin/rails test test/import`), with the Brain 2 checkout at the pin:

```
Finished in 20.909377s, 2.2000 runs/s, 17.4563 assertions/s.
46 runs, 365 assertions, 0 failures, 0 errors, 0 skips
```

Each parity test (the demo and seeds 1 to 10) takes about 1 s.

## 5. Import time on the scale fixture

`bin/rails demo:scale[N]` builds a Brain 3 database, not a Brain 2 folder, so it cannot be imported. The scale ledger
was generated instead by the oracle's own generator, which writes through Brain 2's writer at the pin:
`python3 -I test/import/oracle/generate.py --seed 1 --events N --out <tmp>`. Each import ran through
`bin/rails import:check <tmp>` in `RAILS_ENV=test`, with `BRAIN_IMPORT_CHECK_DIR` pointing at a scratch folder outside
the repository. The generated folders and the check folders are deleted.

| N (events) | Tasks | Decisions | Wins | `import:check` wall clock | Import alone (3 runs) | Report |
|---:|---:|---:|---:|---:|---|---|
| 1,000 | 223 | 232 | 244 | 3.8 s | 3.25, 3.33, 3.92 s | 67 of 67 types ✓; 0 repeated codes |
| 5,000 | 1,259 | 1,238 | 1,200 | 10.8 s | 9.06, 9.26, 9.01 s | 67 of 67 types ✓; 0 repeated codes |

"Import alone" is `Brain2Import::Check#run` timed inside `bin/rails runner`, without the boot (about 1 s). It includes
loading the schema into the fresh database and writing the report. The time grows about linearly: roughly 1.5 ms per
event once the fixed cost is paid.

The generator is the slow part: it re-reads the ledger after every event, so 5,000 events took 6 min 40 s to write.
That is why N stops at 5,000.

## 6. Brain 2 tests: ported, dropped and replaced

**How the counts were made.** A script read every `test "…"` block under `test/` and `extensions/`: 1,060 of them,
since generated tests such as the seed loop count once. For each block it took the comment just above it and its file's
header comment. A block counts for a Brain 2 file when either comment names that file, one of its test classes or one
of its test methods. The Brain 2 side was counted at the pin `cedf8dd` with Python's `ast`.

- **Ported**: Brain 3 tests that cite the file, where the Brain 2 file tests a rule.
- **Replaced**: Brain 3 tests that cite the file, where the Brain 2 file runs panel JavaScript in node, reads built
  assets or drives the TUI (the "Touches" column of [`B-test-files.md`](../reference/v2/B-test-files.md)). The Brain 3
  test checks the same rule on a model, a query or a static check.
- **Dropped**: Brain 2 cases a Brain 3 test or doc drops with a ruling.
- **Named one by one**: Brain 2 test methods named in a Brain 3 comment, by `Class::method` or by name beside the file.

A Brain 3 test that cites two Brain 2 files counts in both rows. 198 distinct Brain 3 tests cite at least one of the
files below.

| Brain 2 file | Task | Brain 2 tests | Ported | Replaced | Dropped | Named one by one | Brain 3 tests |
|---|---|---:|---:|---:|---:|---:|---|
| `test_brain.py` | P1-03, P1-04, P1-08, P1-11, P1-13 | 166 | 84 | 0 | 0 | 17 | `test/models/`: `task_test`, `task/{listable,closeable,dueable,duplicable}_test`, `person/resolvable_test`, `codes_test`, `codeable_test`, `goal_test`, `deliverable_test`, `progress_test`, `planning_presence_test`, `decision_test`, `win_test`, `question_test`, `proposal/sweepable_test` |
| `test_core_robustness.py` | P1-04 | 8 | 0 | 0 | 0 | 0 | **none** |
| `test_issue22_todo_filter.py` | P1-04 | 4 | 0 | 1 | 0 | 0 | `task_test` (the "Feita" column's 14 days) |
| `test_issue176_todo_kpis.py` | P1-04, P1-18 | 4 | 0 | 15 | 0 | 0 | `task/board_test`, `task_test` |
| `test_rawsort_prefix.py` | P1-10 | 5 | 19 | 0 | 0 | 0 | `original/classifiable_test`, `original/snapshottable_test` |
| `test_seed_folder.py` | P1-10 | 7 | 0 | 0 | 0 | 0 | **none** |
| `test_deliverable_files.py` | P1-10 | 9 | 16 | 0 | 0 | 0 | `artifact_test` |
| `test_review_core.py` | P1-11 | 15 | 18 | 0 | 0 | 1 | `proposal_test` |
| `test_review_queue.py` | P1-11 | 6 | 36 | 0 | 0 | 0 | `review_queue_test`, `proposal_test`, `proposal/acceptable_test` |
| `test_issue21_implicit_approval.py` | P1-11 | 6 | 0 | 12 | 0 | 0 | `proposal/acceptable_test` |
| `test_index.py` | P1-12 | 21 | 17 | 0 | 0 | 0 | `search_test` |
| `test_index_fixes.py` | P1-12 | 9 | 17 | 0 | 0 | 0 | `search_test` |
| `test_ice_rubric.py` | P1-14 | 16 | 0 | 8 | 0 | 0 | `test/extensions/opportunities/rubric_test` |
| `test_issue23_people_portfolio.py` | P1-14 | 3 | 0 | 0 | 0 | 0 | **none** |
| `test_sec_approval_gates.py` | P1-15 | 9 | 0 | 0 | 0 | 0 | **none on `main`** (P1-15's branch: `approval_test`) |
| `test_open_gates.py` | P1-15 | 6 | 0 | 0 | 0 | 0 | **none on `main`** (P1-15's branch: `approval_test`) |
| `test_nightly_flag.py` | P1-15 | 8 | 0 | 0 | 0 | 0 | **none on `main`** (P1-15's branch: `autonomy/presence_from_token_test`, `static/no_presence_from_env_test`) |
| `test_tarefas_naming.py` | P1-18 | 3 | 0 | 2 | 0 | 0 | `test/static/tarefas_naming_test` |
| **Total (18 files)** | | **305** | **207** | **38** | **0** | **18** | 198 distinct tests |

Two more Brain 2 files are cited although the phase file does not list them: `test_plan_remove.py` (15 tests; 3 Brain 3
tests in `goal_test` and `deliverable_test`, 2 named one by one) and `test_ci_hardening.py` (27 tests; 16 Brain 3
tests in `test/static/ci_hardening_test.rb`).

`test_brain.py` is mostly outside Phase 1: its sections for the TUI, the panel, memory, focus and the doors belong to
later phases. The Brain 3 tests cite nine of its classes:

| Class | Brain 2 tests | Named one by one |
|---|---:|---:|
| `MineIsAlwaysTheBrainOwnerTests` | 4 | 4 |
| `LedgerTests` | 12 | 5 |
| `PlanAddTests` | 5 | 4 |
| `IdsTests` | 6 | 3 |
| `PlanningTests` | 3 | 1 |
| `PeopleTests` | 1 | 0 |
| `DupesTests` | 4 | 0 |
| `AskTests` | 6 | 0 |
| `ProposalSweepTests` | 8 | 0 |
| **Total** | **49** | **17** |

**What the counts show.**

- **No drop is recorded.** No Brain 3 test or doc says that a Brain 2 case of these files was dropped, or why.
- **Most ports cite the file, not the test.** Only 29 of the citations are in the test's own comment, and only 18
  Brain 2 tests are named one by one, as [`testing.md`](../engineering/testing.md) §3 asks. The rest sit under a
  header comment that names the Brain 2 file. So the 207 and 38 count the Brain 3 tests that cover a file. They do not
  count the Brain 2 cases one by one.
- **Six listed files have no Brain 3 test that names them.** Three are P1-15's, which is not merged. The other three:
  - `test_core_robustness.py`: seeding on `init`, a failing SQLite index and a broken fold (#33, #36, #37 in Brain 2).
    These read as Brain 2 mechanics that ADR-0001 removes, but nothing records that.
  - `test_seed_folder.py`: the `brain seed folder` backfill and `captured_at`. `original_test.rb` and
    `original/snapshottable_test.rb` test `captured_at` without citing the file.
  - `test_issue23_people_portfolio.py`: moving Pessoas to the Portfólio face of the panel. This is navigation, so it
    belongs to Phase 2.

## 7. Deviations

| # | Deviation | Where it is recorded |
|---|---|---|
| 1 | P1-15 is not merged | branch `scope/p1-15-autonomy` (`c718462`), issue #27; this report |
| 2 | P1-17 has no commit | this report |
| 3 | `every_domain_method_tracks_test` does not exist (phase rule 5, testing.md §5) | this report |
| 4 | Nothing in CI fails a domain run over 60 s, although testing.md §2 says one does. The time is measured here instead | `config/ci.rb`, `.forgejo/actions/bin-ci/action.yml`; this report |
| 5 | P1-12's ranking on 50 queries against the oracle "in P1-20" is not in `test/import/` | this report |
| 6 | P1-08's scores are checked on a bakery corpus (a golden file plus a live run of Brain 2 at the pin), not on the generated corpus in P1-20 | `test/models/task/similarity_test.rb`; P1-08's commit message |
| 7 | View-model values are not compared row by row. P1-20 compares their keys and counts, and the full state record by record. Its allowed difference says the row-by-row comparison "is left to the phase report (P1-21)". This report does not do it | `test/import/allowed_differences.yml`, `import-view-model-values` |
| 8 | 29 allowed differences from Brain 2: 15 in the view model (P1-18) and 14 in the imported state (P1-20), each with its reason | `test/import/allowed_differences.yml` |
| 9 | No Brain 2 case of the listed files is recorded as dropped; most ports cite the file, not the test; six files have no Brain 3 test that names them | §6 |
| 10 | P1-08 took Q1 A (open tasks plus those closed in the last 30 days), Q2 A (merge is the owner's voice until P1-15), Q3 A and Q4 A | [`../lanes/scope-p1-08-duplicates.md`](../lanes/scope-p1-08-duplicates.md) |
| 11 | P1-18 took Q1 A (Brain 2's 8 KPI keys) to Q6 A (Brain 2's key names), and left out the Cockpit's link to "fez sozinho" until P1-15 lands | [`../lanes/scope-p1-18-queries.md`](../lanes/scope-p1-18-queries.md) |
| 12 | Q-13 to Q-21 were answered on 2026-12-14 as rulings O-01 to O-09; the spec and plan follow them | `docs/plan/QUESTIONS.md`, "Answered"; `edd5e4b`, FJ#159 |
| 13 | P2-02 and P5-02 merged before Phase 1 ended | §2 |
| 14 | The import time was measured on a generated Brain 2 ledger, not on `demo:scale[N]`, which builds a Brain 3 database | §5 |

## 8. The owner's first look (pending)

Run this on your own machine, from a Brain 3 checkout at `main`, on a **copy** of your Brain 2 folder. Never run it
on the folder Brain 2 is using:

```
cp -Rp "<your Brain 2 folder>" "$TMPDIR/brain2-copy"
bin/rails import:check "$TMPDIR/brain2-copy"
```

The check imports the copy into a fresh database in a temporary folder outside the repository. It prints a report and
writes it beside that database as `relatorio.md`. It never touches Brain 2, this checkout's database or the repository.
It exits 0 when the import went through, and 1 when something stopped it.

**Send back only counts and pass or fail:**

- the exit code;
- per event type, the two counts and the ✓ or ✗;
- the open-item counts, and each goal's progress and health;
- the highest code of each sequence, the legacy-code count and the repeated-code count;
- the file counts;
- the number of records adjusted to Brain 3's rules, **without the list under it**;
- what looks wrong to you, in your own words, without names, titles or text from your data.

Leave out the folder name on the first line of the report and anything quoted from your data.

When he answers, each finding becomes a task in the phase file it belongs to, or an entry in
[`QUESTIONS.md`](../plan/QUESTIONS.md), and this section records only the counts and pass or fail.

A message to send him, in PT-BR:

> Para fechar a Fase 1: numa cópia da pasta do Brain 2 (nunca na pasta em uso), rode
> `bin/rails import:check <cópia>` a partir do Brain 3 em `main`. Me mande só o código de saída, as contagens e os
> ✓/✗ do relatório, e o que pareceu errado, sem nomes, títulos ou textos dos seus dados.

## 9. What is left

| # | Item | Owner |
|---|---|---|
| 1 | Merge P1-15 (#27), then build P1-17 | builder |
| 2 | Write `every_domain_method_tracks_test` | builder |
| 3 | Make the `test` job fail when the domain suite takes over 60 s, as testing.md §2 says | builder |
| 4 | Add the 50-query search ranking against the oracle (P1-12), and decide whether P1-08's scores are also checked on the generated corpus | builder |
| 5 | Compare the view-model values with the oracle row by row, or record why the key, count and state comparisons are enough | builder |
| 6 | Record each Brain 2 case of §6 as ported (with the test it names), dropped (with its ruling) or replaced, starting with the six files that have no Brain 3 test naming them | builder |
| 7 | Run `import:check` on a copy of his Brain 2 folder and send the counts (§8) | owner |
