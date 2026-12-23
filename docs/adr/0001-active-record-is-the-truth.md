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

## Amendment (2026-12-22, issue #74): one SQLite library in Brain's process

1. **Only the `sqlite3` gem opens a database inside Brain's process.** It is the library Active Record uses. POSIX file
   locks belong to the process, not to the connection, so a second copy of SQLite that closes the file drops the locks
   the first one holds. The next process that opens and closes the file then folds and deletes the write-ahead log
   under the app, and what the app commits afterwards is lost, with `integrity_check` still answering ok. SQLite lists
   it in "How To Corrupt An SQLite Database File". P4-04a's `brain_query` drove a second library through Fiddle, and it
   lost 20 of 23 committed rows in the reproduction.
2. **What the second library was there for is given up in this process.** `SQLITE_LIMIT_LENGTH` refused a value over
   8 MB before SQLite built it, the 16 MiB total was judged between the cells of a row, and Ruby's lock was free while
   SQLite worked. On the gem's connection a value or a wide row is built whole first, the total is judged between rows,
   and the rest of Brain waits for the statement. The refusals, the 500 rows, the 8 MB marker, the 16 MiB total and the
   three-second deadline stay (spec/03 §5).
3. **A bound that needs another SQLite needs another process**, one killed at its deadline and sharing nothing with the
   server. Issue #75 decides whether `brain_query` gets one.

`test/models/brain2/one_sqlite_test.rb` holds the committed rows through a raw query, a second process and a kill;
`test/static/one_sqlite_library_test.rb` refuses a native SQLite loaded from `app/`, `lib/`, `config/` or `extensions/`.

## Amendment (2026-12-22, issue #89): a live database's files are SQLite's alone

1. **No code in Brain's process opens a live database file as a plain file**: not the main file, not its `-wal`, not its
   `-shm`, for no copy, read, digest or archive. The amendment above has the reason, and it does not need a second SQLite:
   closing any descriptor of a file drops every POSIX lock the process holds on it. Saúde's database fix copied the three
   files with `FileUtils.cp` when SQLite refused its online backup, and 3 of 23 committed rows were left in the
   reproduction. Reading 16 bytes of the main file alone drops its lock, and reading the `-shm` drops the other; the rows
   go once both are gone, so neither is a safe half. Asking for a file's size or `stat` opens nothing and is harmless.
2. **A copy of a live database is made by SQLite**, on the gem's connection: the online backup, which also copies a
   damaged database with its damage, or `VACUUM INTO`, which refuses one. Either is one moment of the database.
3. **A copy SQLite refuses is not made.** What needed it does not run, and the owner reads that it was refused and why.
   A file copied around SQLite is no safety net: it is no single moment of the database, and taking it is what loses
   rows. The fallback saved nothing either: a file whose copy SQLite refuses as unreadable is refused its REINDEX too, so
   the fix had nothing to undo.
4. **The backup and restore of P6-05 follow this** (spec/06 §6). A child process that shares no descriptor would be safe
   from item 1 too, but would still need SQLite to make its copy one moment, so it adds nothing here.

`test/models/health/live_database_test.rb` holds the committed rows through the fix's check, copy, refused copy and
rebuild, a second process and a kill; `test/static/live_database_files_test.rb` refuses the side files' names in what
Brain serves, but for the two files that work with no connection open.
