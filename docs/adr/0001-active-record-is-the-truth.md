# 0001 — Active Record is the truth; events are the history

**Status:** accepted (interpretation of A-01 and C-01). The owner may overrule it.

## Context

Brain 2 keeps an append-only JSONL ledger as the truth and rebuilds everything else by folding it. The first
Brain 3 package kept that design. The owner then ruled:

- that SQLite is the truth (Q2: B);
- that the vault folders and two-way Markdown go away (C-02, C-03);
- that Brain 3 must be "a Rails app, so we can use SQLite as truth and harness the power of Active Record to
  simplify… an app DHH would be proud of" (A-01).

C-01's wording also says "an append-only `events` table keeps provenance and history; every other table is rebuilt
from it". That clause describes event sourcing: every model rebuilt by replaying events. Event sourcing is a second
architecture inside a Rails app. Every model change would need a replay rule, every schema migration a re-fold, and
every read a projection. The A-01 ruling asks for the opposite.

## Decision

1. **Active Record models are the source of truth.** A task is a row in `tasks`, and closing it is
   `task.close(...)`: a model method that changes rows in one transaction. This is the vanilla Rails shape that
   Fizzy uses (`Card::Closeable`, `resource :closure`).
2. **Events are the history, not the truth.** Every domain change records an `Event` in the same transaction,
   through an `Eventable` concern (`track_event`, the Fizzy pattern). An event carries:
   - the action (`task_closed`);
   - the record (polymorphic) and its code (`TASK-0146`);
   - the actor identity and presence (F-04, D-10);
   - provenance (`prov`) and source;
   - the owner's quote when an agent relayed it (D-06);
   - when it happened in the world (`occurred_on`);
   - `particulars` (JSON with before/after values, reason, evidence).

   Events are immutable: SQLite triggers refuse `UPDATE` and `DELETE` on `events`.
3. **Undo is a new event, never an edit of history.** Each reversible action has an inverse model method, so undo
   is `Event#undo`. The inverse action records its own event with `undoes_event_id` (D-07, E-11).
4. **Derived values are computed, never stored as input.** Progress, lateness, health, ICE score and hours/month
   come from model methods or query objects, as in Brain 2.
5. **The JSONL export of `events` is part of every backup (C-01).** It serves audit and portability, not replay.
6. **One writer (C-06)** means: rows change only through the domain methods that also record the event. A static
   test fails on `update_columns`, `update_all`, `insert_all`, `delete_all`, `upsert_all`, `destroy_all` and raw SQL
   writes against domain tables outside `app/models/`. The one-time v2 importer is the only exception, and it is
   listed by name.
7. **Brain 2 history is imported as events** whose action is `v2_<type>`. The original envelope (`seq`, `ts`,
   `type`, `id`, `date`, `actor`, `by`, `prov`, `source`, `data`) sits in `particulars`. The timeline then shows
   the full history (C-07).

## Consequences

- No projection layer, no watermark and no fold at runtime. The import ports Brain 2's fold rules once, into the
  importer, and proves them with the import-parity suite against the Brain 2 oracle.
- "Rebuild from events" is not a feature. Restore is a backup restore (C-11).
- The history is as good as the discipline of calling `track_event`, so every domain method's test asserts its
  event. A test enumerates the domain methods and fails when one records none.
- If the owner wants true event sourcing after all, the events table already holds everything a replay needs from
  the switch on. Superseding this ADR would cost a fold port, not a data migration.
