# Phase 11 — The extension platform

**Goal:** the Core grows its extension points as each subsystem is built, and the official extensions are built on
them (N-01, N-02, N-07). Spec: [`../../spec/11-extensions.md`](../../spec/11-extensions.md);
[ADR-0010](../../adr/0010-extensions.md).

**This phase is a lane, not a block.** Its number is an identifier; its tasks start as early as their dependencies
allow. P11-01 and P11-02 start right after P1-04, before the first official extension (P1-11), and P11-03 after
P1-12. P11-04 follows the shell
(Phase 2), P11-05 the command catalog (Phase 3), P11-10 needs only P11-02, P11-11 follows the agents and
Auto-sync (Phase 4), and P11-06 the updates (P7-05).

**Exit:** the twelve official extensions run on these points only (the static test is green); every official
extension's suite passes with its dependencies on and off, on macOS, Linux and Windows; the parity, presence and
privacy suites cover extensions on and off.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P11-01 | Loader, manifest and registry | `extensions/<name>/` as Rails engines; `extension.yml` (name, version, `requires_brain`, `requires`, `enhances`, capabilities, `exports`, records, doors, routines, egress); the `Extension` model; the public API module and its registry of points ([`spec/11`](../../spec/11-extensions.md) §3); code-prefix registration with collision refusal; a static test that official extensions reference only the public API | a test-only extension registers a record type, a command, a nav item and an event subscription; the static test refuses a private reference | N-01, N-02 | P1-04 |
| P11-02 | Dependencies and lifecycle | the resolver (`requires`, `enhances`, `requires_capability`, version ranges; cycles refused); turn on with the chain; turn off dependents first; removal blocked while dependents exist; data kept on disable; catch-up of missed events on re-enable; topological order for routines; contract snapshots of `exports` | table tests over a fake graph, including the `opportunities` → `opportunity_drive` case | N-07, R14 | P11-01 |
| P11-03 | Extension identity | each extension acts with its own scoped identity (`actor_kind: extension`); writes only through commands; another extension's data only through its exported commands; it cannot lower a Core gate or approve | presence-table rows for the extension actor; a refusal test per rule | N-05, R5, R7, D-10 | P11-01, P1-12 |
| P11-04 | UI extension points | the `lib/nav.rb` registry with extension entries and stable number keys; pages; record tabs; Início blocks; review item kinds; ⌘K actions; settings panels; health checks; wizard steps | the shell, keyboard and route-sweep tests pass with a test extension on and off | N-01, E-02, E-08, E-09 | P11-01, P2-03, P2-04, P2-07, P2-12 |
| P11-05 | The command extension point | an extension's commands enter the catalog with their owner field, so the JSON face, and later the CLI and MCP tool groups, list them only while the extension is on | catalog parity and the presence table list a test extension's commands only while it is on | N-07, F-01 | P11-02, P3-01 |
| P11-10 | The memory-provider and import-entry points | the memory-provider contract (the provider legs behind the Core's router, exactly one provider active); the import entries `brain2_import` writes through | a fake provider answers the router; a test extension's import entry receives its Brain 2 records | N-02, N-07 | P11-02 |
| P11-11 | Agent and service extension points | prompts and skills; routines into Auto-sync in dependency order; source kinds; door declarations consumed by the Core's door runner; export kinds; `describe` and the MCP tool groups for extension commands | Auto-sync runs a test extension's routine in order; its door declaration is registered with its declared tools, and the fake agent runner (P4-11) is handed only those tools; its MCP group appears only while it is on | N-07, F-03, F-07, G-03 | P11-05, P4-03, P4-05, P4-11 |
| P11-06 | Native local extensions (developer mode) | developer mode with typed consent; loading from `<data>/extensions-dev/` only; the "garantias suspensas" notice on Privacidade and Saúde; the no-new-gems check; safe-mode boot; across updates: saved state, the pre-check in a throwaway process of the new version, Core-only health for the switch-back, re-enable one by one with smoke checks, failure isolation, extension migrations after the Core's ([`spec/11`](../../spec/11-extensions.md) §8) | tests with two fake releases and three local extensions (one fine, one that fails to load, one whose migration fails): the update lands, two come back on, the failing one stays off with its error | N-06, B-08 | P11-02, P7-05 |
| P11-07 | The extension matrix in CI | each official extension's suite with all on, with each hard dependency off, and with each `enhances` on and off; on macOS, Linux and Windows (WSL2); contract-snapshot diffs run the dependents' suites | the matrix green on the three platforms | N-07, N-10 | P11-05, P11-10, P11-11 |
| P11-08 | Configurações › Extensões (installed) | the installed list: state, chain, permissions summed, door consent, errors with their fix button; turn on and off; developer mode. **UI task: four variations first** | system tests in both themes; keyboard parity | N-05, N-09 | P11-02, P11-04 |
| P11-09 | Report | `docs/reports/phase-11.md`: the points built, the API surface, the matrix times per platform | merged | — | P11-01 … P11-08, P11-10, P11-11 |
