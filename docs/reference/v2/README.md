# Brain 2 reference (the oracle's map)

Brain 2 (`github.com/BVLCQ/second-brain-framework`, Python) is the behavioural oracle for everything Brain 3 ports
(M-07). These files map Brain 2's surface so that nothing gets lost: every event type, command path, form, module and
test file, each with its Brain 3 destination.

**Provenance.** They were generated on 2026-11-28 from a full clone of Brain 2 at commit `0399292` (version 2.63.4),
reading code only. No instance data and no secrets were read. They were copied here on 2026-11-30 and passed the
owner-data gate.

**Brain 2 has moved since then.** It reached `c78266e` (2.64.1) on 2026-11-30 (e.g. 17 `/api/` bridge routes vs 16
at `0399292`), and then `90a776a` on 2026-12-01 (PRs `#260`, `#262`, `#263`, plus open PRs `#259`, `#261`, `#264`,
`#265`, resolving security and UX issues `#213`–`#258`), and `cedf8dd` (2.69.2) on 2026-12-08 (PRs `#266`–`#275`, mapped in
`12-v2-defects-and-fixes.md`; Q-08). Re-measure anything you depend on against the commit pinned in
P0-03. When a map and the code disagree, the code wins: fix the map in the same PR.

**The destinations predate the owner's rulings.** The "v3 destination" columns were written before the rulings in
[`../../product/decisions.md`](../../product/decisions.md). Read them through those rulings:

- No JSONL ledger as the truth and no projections ([ADR-0001](../../adr/0001-active-record-is-the-truth.md)).
- No TUI (E-07).
- No outbox (J-02).
- No team server (I-01).
- A CLI exists, as a client of the JSON API ([ADR-0002](../../adr/0002-the-json-api-is-the-command-layer.md)).

Paths inside these files (`spec/…`, `appendix/…`, `plan/…`) refer to the original package layout. The current spec is
[`../../spec/`](../../spec/).

| File | What it maps |
|---|---|
| `A-event-types.md` | the 67 ledger event types → models and history (`v2_<type>` on import) |
| `B-test-files.md` | the 134 test files (1,767 test methods) → port, rewrite or drop |
| `C-cli-to-v3-map.md` | the 213 command paths → web screen, JSON command, MCP action, or dropped |
| `D-module-map.md` | Python modules, panel JS/CSS, services and scripts → destination |
| `E-forms-map.md` | the 65 forms → web forms (E-15) |
| `12-v2-defects-and-fixes.md` | Brain 2 defects and how Brain 3 answers each (section L of the decisions) |
| `verification-report.md` | 38 claims about Brain 2, each measured, read or marked unverified, with sources |
| `v2-dumps/` | machine dumps: events schema, CLI tree, forms (also as JSON), bridge routes, setup and config |
| `v2-inventory/01…10` | reverse-engineering notes per area, with `file:line` rules: ledger core, views, bridge and forms, panel UI, memory, setup and ops, pipeline and agents, doors, tests and plans, TUI and changelog |
