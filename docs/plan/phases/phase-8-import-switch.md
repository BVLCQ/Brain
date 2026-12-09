# Phase 8 — Import and switch (user 1)

**Goal:** the owner's real Brain 2 instance is imported once into Brain 3 and checked, and he switches when he is
satisfied, with a way back. Spec: [`../../spec/09-import-from-v2.md`](../../spec/09-import-from-v2.md).

**Exit:** the owner runs on Brain 3 every day. His Brain 2 folder is untouched and can be started again.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P8-01 | Import in the app | Boas-vindas → "Importar do Brain 2": pick the folder; the import as a live job into a fresh database (symlinks skipped; Brain 2 Python invoked via `python3 -I` with explicit cwd); the **check report** page (events by type; open items; goals with Brain 3's numbers beside Brain 2's when its Python is available; codes; files copied, skipped or missing); re-run replaces the imported database | system test on the Brain 2 demo folder; the report never leaves the machine | C-07, C-08 | P1-16, P7-04 |
| P8-02 | Settings and secrets | settings mapped (owner, shifts from work hours, sources from `watch.toml`, memory setup, doors; one-pagers keep their links and named ranges, and older layouts are offered the `upgrade`, never a rewrite); secrets: **names listed, never values**; the owner re-enters them, or clicks once to import them encrypted | tests: values never shown or logged; mapping cases | B-12, M-05 | P8-01 |
| P8-03 | The switch and the way back | one confirmed live job: back up; stop Brain 2's units and bridge (kept aside); re-register agents (`brain3` → `brain`); rename the app; rebuild memory (with the cost preview in full mode); history event. "Voltar para o Brain 2" restores the units and registrations | tests with a fake Brain 2 install; a rollback drill on the demo | B-10, C-07, H-02 | P8-02 |
| P8-04 | **OWNER**: user 1 | the owner imports his real instance on his main machine, reads the check report, uses Brain 3 daily while Brain 2 stays untouched, then switches. Only counts and pass or fail go into the repository | the owner switched, or listed what blocks him | A-06 | P8-03 |
| P8-05 | Report | `docs/reports/phase-8.md` | merged | — | P8-04 |
