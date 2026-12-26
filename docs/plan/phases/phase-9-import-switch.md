# Phase 9 — Import and switch (user 1)

**Goal:** the owner's real Brain 2 instance is imported once into Brain 3 and checked, and he switches when he is
satisfied, with a way back. Spec: [`../../spec/09-import-from-v2.md`](../../spec/09-import-from-v2.md).

**The importer is the official `brain2_import` extension** (N-02), and it turns on the extensions that hold imported
data. **The switch waits for the whole of 3.0** (N-08): P9-03 needs Phase 7.

**Exit:** the owner runs on Brain 3 every day. His Brain 2 folder is untouched and can be started again.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P9-01a | Import in the app: the reader | the folder of a Brain 2 read and never written, not a lock nor a cache; what is in it in counts, its version and what stays out with the reason; a fingerprint of its state, and an import that stops when the folder is not as it was seen; the point `instance_import` ([`11`](../../spec/11-extensions.md) §3) | the folder is the same, times included, after a look, an import and a refused one; links outside, permissions, both Unicode forms and other versions tried | C-07, C-08, N-02 | P1-20 |
| P9-01b | Import in the app: into a Brain with no records | Boas-vindas → "Importar do Brain 2" (a wizard-step entry of `brain2_import`), and after the wizard Configurações › Instância › "Importar do Brain 2", registered by it too (O-04); he types the folder and reads what was found before his yes; the import as a live job, in one transaction; the **check report** page (events by type; records and open items; goals with Brain's numbers; codes; files copied, repeated, left out with the reason, or missing). A Brain that has records refuses it. The split and the options are in [`../checklists/P9-01.md`](../checklists/P9-01.md) | system test on a fictional Brain 2 folder, started from Boas-vindas and from Configurações › Instância; the folder is the same before and after; the report never leaves the machine | C-07, C-08, O-04 | P9-01a, P8-04a |
| P9-01c | Import in the app: into a Brain that has records, and the import again | the imported Brain is built beside, takes this one's place through the restore's engine after a copy, and this one is kept, with "Voltar para a anterior"; so an import again replaces the imported database | the switch is killed at each step and one whole Brain is always there; nothing of today's is lost | C-07, C-08 | P9-01b, P6-05c |
| P9-01d | Import in the app: Brain 2's own numbers | each goal's progress and health as Brain 2 works them out, beside Brain's (Q-111: its program run on a temporary copy, `python3 -I -B`, explicit cwd) | equal numbers are said equal and different ones are marked; with no Python the report says so | C-07 | P9-01b |
| P9-02 | Settings and secrets | settings mapped (owner, shifts from work hours, sources from `watch.toml`, memory setup, doors; one-pagers keep their links and named ranges, and older layouts are offered the `upgrade`, never a rewrite); secrets: **names listed, never values**; the owner re-enters them, or clicks once to import them encrypted | tests: values never shown or logged; mapping cases | B-12, M-05 | P9-01b |
| P9-03 | The switch and the way back | one confirmed live job: back up; stop Brain 2's units and bridge (kept aside); re-register agents (`brain3` → `brain`); rename the app; rebuild memory (with the cost preview in full mode); history event. "Voltar para o Brain 2" restores the units and registrations | tests with a fake Brain 2 install; a rollback drill on the demo | B-10, C-07, H-02, N-08 | P9-02, P7-07 |
| P9-04 | **OWNER**: user 1 | the owner imports his real instance on his main machine, reads the check report, uses Brain 3 daily while Brain 2 stays untouched, then switches. Only counts and pass or fail go into the repository | the owner switched, or listed what blocks him | A-06 | P9-03 |
| P9-05 | Report | `docs/reports/phase-9.md` | merged | — | P9-04 |
