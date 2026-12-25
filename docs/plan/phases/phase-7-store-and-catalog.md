# Phase 7 — Declarative extensions, the agent kit, the store and the catalog

**Goal:** anyone extends Brain without touching its code: their agent writes a declarative extension, validates it,
previews it on the demo, installs it locally, and can publish it to the catalog, where it merges with no human
approval and installs from the store (N-03 … N-05, N-08). Spec:
[`../../spec/11-extensions.md`](../../spec/11-extensions.md) §6, §7, §9, §10.

**Starts when** three official extensions use the extension API (the evidence rule; N-08).

**Exit:** the end-to-end in P7-07 passes; every hard rule has a malicious fixture that is refused; the switch from
Brain 2 (P9-03) can start.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P7-01 | Declarative runtime | `ExtensionRecord` with schema validation, codes, links by code, state machines, gates and events; screens from Brain's components (list, board, detail, form, matrix, timeline); an object-free formula evaluator and Liquid templates with autoescape (each new gem justified in the PR, with its options table); skills and routines | a test declarative extension on the demo: records, a board, a formula, an export, a routine | N-03, R1, R10, R11 | P4-12 |
| P7-02 | `reports` as the first declarative extension | week, recap, person and project reports and the dashboard snapshot, written declaratively on the runtime; the page `/relatorios` under Mais that `reports` registers: the list, open one, export (O-03) | Brain 2's narrative and share cases pass on the declarative `reports`; a system test of `/relatorios` (list, open, export), absent with `reports` off | K-03, N-02, O-03 | P7-01, P6-03a, P6-03b, P6-03c |
| P7-03 | Hard-rule enforcement | the validator and the loader implement R1 … R17; the privacy suite proves zero requests with every extension off, egress only to declared hosts after consent, a credential sent only to its host; a malicious fixture per rule | one refused fixture per rule; the privacy suite green per extension state | N-05, J-07, H-06 | P7-01 |
| P7-04 | The agent kit | the `brain-extension` skill (MCP prompt and installable skill); `brain extensions new`, `validate` and `preview` (a throwaway instance with the bakery demo); the author guide, which states the one page width (P-19) and whose skeleton's page fills the Core's column | an agent builds a working declarative extension from a one-paragraph brief, on the demo, with the kit alone | N-03, F-07 | P7-03 |
| P7-05 | The catalog repository | **OWNER**: create `BVLCQ/brain-extensions` (public) and allow its merge workflow. Then: the entry schema; the validation job with no secrets (`pull_request`); the merge workflow (same head, one file); `removed.yaml`; a weekly dead-entry check; the official extensions listed. In Brain: the `extensions.catalog` purpose, the daily read of the catalog and the removed list, the kill switch | a test entry merges by itself when green and is refused when red; a removed entry turns off on a demo instance at the next check | N-04, R2, R15 | P7-03 |
| P7-06 | The store | Configurações › Extensões gains the catalog: browse, search, categories; install at the pinned commit with the capability summary first; install a declarative extension from a local folder or Git URL ("local, não listada"); update to a new pin; remove with an export offered. **UI task: four variations first** | system tests in both themes; an install refused when the pin or digest disagrees | N-04, R3, R14 | P7-05, P3-14 |
| P7-07 | End to end and the report | an agent writes a declarative extension from a brief, validates, previews, installs it locally, publishes it to a test catalog, sees it merge, and installs it from the store on another demo instance, on macOS, Linux and Windows; `docs/reports/phase-7.md` | the run recorded with evidence; report merged | N-08, N-10 | P7-01 … P7-06 |
