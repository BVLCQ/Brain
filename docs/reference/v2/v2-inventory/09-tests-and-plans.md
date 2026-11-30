> **Status: stub — header only; `appendix/B-test-files.md` and `spec/11-testing.md` carry the test plan.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# 09 — Tests and plans (Brain v2 → v3 inventory)

Source: clean clone at commit `0399292`, Brain `2.63.4`. All paths are relative to the clone root; line numbers are those of that commit.
Scope: the `tests/` tree (133 test modules + `demo_cache.py`), the parallel runner, the CI workflow, the team-memory plan and the UI audit.
Method: every test module was parsed with `ast` (module docstring, classes, every `test*` method with its docstring and line) and the
rule-dense modules were read in full (see §1). Nothing was executed from the suite except where §4 says so. Claims carry
`tests/<file>.py::<test>` or `file:line`. Anything not verified is marked **unverified**.

Vocabulary (from `AGENTS.md`): *ledger* = `vault/PROCESSED/_ledger/events.jsonl`; *dono* = owner; *noturno* = nightly headless run
(`BRAIN_NIGHTLY`); *porta* = a narrow, gated write to the outside world; *gate* = explicit owner approval; *ponte* = the local HTTP
bridge (`brain serve`); *painel* = the single-file HTML panel; *colheita* (harvest) = reading owner edits out of FRESH before a render.

<!-- CONTINUE -->
