# Lane plan: scope/p1-07-memory-provider (#19, P1-07)

One PR, one commit (`Task: P1-07`, `Refs #19`). No migration, no UI, no `board.json` change. Spec: spec/11 §3–§5,
spec/05 §3–§4, ADR-0010; rulings N-02, N-07 (N-11, N-13 apply).

## Decisions (planner's recommendations, taken)

- **Q1 A.** The public contract plus a minimal Core `Memory::Router` with only the provider legs (memory, then
  knowledge). P5-05 adds the record leg, ranking, abstention, cap and deadlines; it extends this router, it does not
  replace it (N-13: no placeholders, no stub code paths).
- **Q2 B.** Exactly one provider on: turning a provider on turns the active one off in the same transaction (both
  events recorded); dependents of the capability stay on. Turning the last provider off still cascades as today.
  Clearing the old vendor's key is P5-04's.
- **Q3 A.** An import entry is addressed by extension name and declares the Brain 2 event types it accepts; a type
  may appear in more than one entry (`doc.linked`).
- **Q4 A.** `Brain::Extensions.import(name, records, by:)` turns the target extension on (with its dependency chain)
  through `Extension#turn_on` before calling the entry.
- **Q5.** How the Core receives its own Brain 2 records is P1-20's; not built here.

## Files

| File | Change |
|---|---|
| `lib/brain/extensions/points.rb` | real `memory_provider(key, provider:)` and `import_entry(key, to:, types:)`, out of the open-slot list; the class is a constant in the extension's own namespace (reuse `CONSTANT`/`namespace`); types match `\A[a-z_]+\.[a-z_]+\z`, unique within the entry; at most one provider and one entry per extension |
| `lib/brain/extensions/registry.rb` | `memory_provider_of(ext)`, `memory_providers`, `import_entry_of(ext)` |
| `lib/brain/extensions/memory_provider.rb` (new) | the public contract: `BANKS = %w[memory knowledge]`, `Recollection = Data.define(:bank, :code, :label, :excerpt, :score)`, providers answer `recall(question, bank:, limit:)` |
| `lib/brain/extensions/import_record.rb` (new) | frozen Brain 2 envelope in R01-05 `FIELD_ORDER` (`seq ts type id date actor by prov source data`); `data` deep-frozen as `Event.from` does |
| `lib/brain/extensions.rb` | `Brain::Extensions.import(name, records, by:)`: turns the extension on, sets `Current` actor kind/name (`import` / `brain2_import`), refuses undeclared types and unattended presence, calls the entry inside the caller's transaction; a failure raises and rolls back |
| `lib/brain/extensions/loader.rb` | a provider registration requires the `memory.recall` capability in the manifest (as `check_records` does) |
| `app/models/memory/router.rb` (new, Core) | finds the active provider (on and registered); skips the legs when none or `MemorySetup.mode == "none"`; runs memory then knowledge; a raising leg is reported (`Rails.error.report`) and skipped; drops results that are not `Recollection` |
| `app/models/extension/switchable.rb` | the Q2 B swap |
| `config/locales/pt-BR.yml` | refusals: `memory_provider_invalid`, `memory_capability_missing`, `import_entry_invalid`, `import_type_undeclared`, `import_entry_missing` |
| `test/fixtures/files/extensions/caderno/` (new) | test-only provider extension "Caderno de receitas" (bakery demo) whose fake provider answers fixed recollections |
| `test/fixtures/files/extensions/batches/` | `ext.import_entry :batches, to: "Batches::Importer", types: %w[batch.baked]` and `Batches::Importer` calling `Batch.bake` |
| docs | spec/11 §4 rule bullets for both points (and the Q2/Q3 calls); spec/05 §4 one line on the provider legs; phase-1 P1-07 checklist; spec/09 the dispatcher's name |

## Tests (fail before, pass after)

- `test/lib/brain/extensions/registry_test.rb`: registers a provider; refuses a class outside the namespace or
  malformed (U+2028 included); refuses a second provider; registers an import entry; refuses malformed or duplicate
  types and a class outside the namespace.
- `test/lib/brain/extensions/loader_test.rb`: manifest list `batches caderno intruder`; a provider without
  `memory.recall` is refused.
- `test/models/memory/router_test.rb` (new): `caderno` on answers memory then knowledge, each labelled; off or mode
  `none` never calls it; a raising leg is reported and the other survives; a malformed return is dropped.
- `test/models/extension/switchable_test.rb` (over `extension_graph.yml`): turning `recall_lite` on while `hindsight`
  is on turns `hindsight` off in one transaction with both events; `reports` stays on; turning the last provider off
  still cascades to `reports`.
- `test/lib/brain/extensions/import_test.rb` (new): the entry receives frozen `ImportRecord`s; `batches` is turned on
  first; `batch_baked` carries `actor_kind: import`, `actor_name: brain2_import`; undeclared type refused with nothing
  written; unattended refused; a raising entry rolls back; unknown extension or no entry refused; U+2028, U+2029,
  U+0085 in `data` arrive intact; every presence covered.
- `test/static/extensions_public_api_test.rb`: `caderno` and `Batches::Importer` pass the public-API scan.

## Risks

- The router is deliberately partial until P5-05; a slow provider can block recall until deadlines land.
- The swap turns a provider off without a separate confirmation.
- Catch-up after commit must keep working for an extension `import` turns on inside the caller's transaction.
- Tests swap `Brain::Extensions.registry` (loader-test pattern); a new fixture extension changes existing assertions.
- The one-writer and track-event static tests stay green; the router writes nothing.
