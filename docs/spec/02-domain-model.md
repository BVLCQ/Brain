# 02 — Domain model

The truth is Active Record over SQLite ([ADR-0001](../adr/0001-active-record-is-the-truth.md)). This file lists the
models, the rules they enforce, and the history every change leaves behind.

The rules come from Brain 2, which is the oracle:

- validation and fold rules, with `file:line`, are in
  [`reference/v2/v2-inventory/01-ledger-core.md`](../reference/v2/v2-inventory/01-ledger-core.md);
- every event type, enum and required field is in
  [`reference/v2/v2-dumps/events.md`](../reference/v2/v2-dumps/events.md).

**Enum values are data** (B-11). Use Brain 2's values verbatim: statuses such as `aberta`, `fazendo` and
`em-espera`, and kinds such as `fechar-acao`. Do not translate or rename them.

## 1. Codes (IDs)

| Prefix | Model | Width |
|---|---|---|
| `TASK-` | Task | `####` |
| `DEC-` | Decision | `####` |
| `WIN-` | Win (delivery) | `####` |
| `PROP-` | Proposal | `####` |
| `ASK-` | Question | `####` |
| `PUB-` | Export / publication | `####` |
| `FOCUS-` | Focus plan | `####` |
| `PROC-` | Process | `####` |
| `OPP-` | Opportunity | `####` |
| `FB-` | Feedback item | `####` |
| `SRC-` | Original (new in Brain 3) | `####` |
| `GOAL-` / `PROJ-` / `PROJ-#.#` | Goal / Project / Deliverable | no padding |
| slug | Person (`marina-demo`), Area (`operacoes`) | — |

Rules:

- An `IdSequence` row per prefix is bumped inside the creating transaction. A code is never reused, even after a
  drop, merge or delete. The importer seeds each sequence at Brain 2's maximum plus one (C-04).
  - A deliverable's sequence is its project's code: `PROJ-3` numbers `PROJ-3.1`, `PROJ-3.2`….
  - A record created with a code it already has (the importer's Brain 2 codes) claims it: the sequence continues
    after the highest code claimed.
  - The code is never written again after the create (`attr_readonly`): assigning a changed code to a saved record
    raises `ActiveRecord::ReadonlyAttributeError` (Rails 8.1 defaults), and the stored code stays.
- `MSG-` exists only in imported history. Brain 3 has no messages feature (J-02).
- Legacy input forms are accepted everywhere a code is: routes, CLI, MCP, search and the jump menu. They are
  translated on input and never stored: `A-0146` → `TASK-0146`, `D-` → `DEC-`, `E-` → `WIN-`, `R-` → `PROP-`,
  `M-` → `MSG-`, `S-` → `PUB-`, `F-` → `FOCUS-`, `G1` → `GOAL-1`, `P3` → `PROJ-3`, `P3.2` → `PROJ-3.2`.
  - `Codes.parse` (Brain 2's `ids.normalize`) takes any letter case, any zero padding and surrounding whitespace
    (Unicode separators included), and answers the current form, or nothing for a value that is not a code. Unlike
    Brain 2, `GOAL-1.2` is not a code: only a project has deliverables.
  - Records use their code as `to_param` and are found with `find_by_code!`, which takes any form. Routes constrain
    `:id` with `Codes.pattern(prefix)`, which matches the prefix's current and legacy forms and keeps the dot of
    `PROJ-3.2` in the code.
- "eu", in any letter case, resolves to the owner in any person field.

## 2. Provenance and dates (C-05)

Every fact-bearing record carries the following fields:

| Field | Values |
|---|---|
| `prov` | `doc` · `observado` · `declarado` · `sem-fonte` · `sistema` |
| `source` | the original (`SRC-####`) or artifact it came from; `chat` when the owner said it through an agent; `painel` when typed in the UI |
| `occurred_on` | when it happened in the world |
| `created_at` | when it was recorded |

Rules:

- An agent fact without a `source` is refused. These are Brain 2's 12 source-required types, mapped to models.
- An owner declaration is `prov: declarado`.
- Provenance shows as a chip on every record (`[doc]`, `[observado]`…).
- Tasks, decisions and questions are indexed by `source`: a document's page and the list of documents ask what came out of each by its code, and an agent that opens a task, whether one of that source was closed or dropped (P10-04).

## 3. History: `Event` and `Eventable`

Every domain method records exactly one `Event` in its transaction, through `track_event` (the Fizzy pattern):

```
events: id · action (string, "<model>_<verb>", e.g. task_closed) · eventable (polymorphic) · code
        actor_kind (owner | agent | autosync | system | import | extension) · actor_name (harness slug, run id)
        presence (owner | agent | unattended | system) · prov · source · quote (owner's words when relayed)
        occurred_on · particulars (JSON: before/after, reason, evidence_id, approval_id, warnings)
        undoes_event_id (nullable) · device_id (the phone it was done from; empty for all else) · created_at
```

- **Immutable.** SQLite triggers raise on `UPDATE` and `DELETE` of `events`, and a recorded `Event` is read-only.
  `db/schema.rb` carries the triggers (a schema-dumper initializer writes them), so every database built from it has
  them.
- **Presence comes from `Current`.** `track_event(verb, particulars:, prov:, source:, occurred_on:)` takes presence,
  actor kind, actor name and quote from `Current`, which authentication sets, and has no argument for them.
  `occurred_on` defaults to `Current.today`, in the machine's zone (B-14).
- **Provenance defaults** follow Brain 2's `core.py`: the owner declares in the panel (`declarado`, `painel`); an
  agent relaying the owner with a quote declares in the chat (`declarado`, `chat`); the system's own steps are
  `sistema`. An agent or an unattended run must state `prov`.
- **Brain 2's special types are declared by the model that records them.** `facts :opened, …` marks the verbs whose
  agent event needs a `source` (`core.FACT_TYPES`, a `validation` error). `owner_acts :accepted, …` marks the verbs
  refused while nobody is present (`core.NIGHT_FORBIDDEN`, D-10, a `forbidden_presence` error), every verb declared an
  owner act or a door among them; so is any event
  whose actor is the owner. The policy for agents without a quote is P1-15's.
- **Undo** (E-11, D-07) calls the action's inverse model method. The inverse records its own event with
  `undoes_event_id`, so "undone" is derived and never stored.
  - **The undo registry.** Each model declares every verb it records, next to the method, with its class
    ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)) and its inverse:
    `acts :closed, as: :autonomous, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, as: status_before(event), **provenance) }`.
    An autonomous change, an owner act or a door declares its inverse or `irreversible:` with a reason (the
    declaration refuses otherwise); a fact may declare its inverse. `test/static/undo_declared_test.rb` reads every
    `track_event` verb of `app/models` and fails on one without its declaration.
  - **What a removal took comes back as the same record** (issue 391; plan nodes, #386): on its own row, with what it held
    and the provenance it had, so its earlier entries still reach it. The verb says so (`brings_back: true`), and its inverse
    is the only one that runs with the record gone. Any other entry of a record that is gone is not offered, and is refused
    in words (`record_gone`) when asked. `Event::RemovalTest` walks every such verb: artifacts, doc links, goals, projects,
    repositories, shifts, sources and wins.
  - `Event#undo(reason:, **provenance)` runs the inverse on the record as it stands (on its class when the record is
    gone, as for a removed artifact), with `Current.undoing` set, so every event the inverse records points back at
    the undone one. An undone event, an irreversible one (`não se desfaz — <reason>`) and a fact with no inverse are
    refused (`validation`). The inverse answers to the policy for whoever undoes: the owner undoes an agent's close in
    one click; an agent alone cannot reopen it.
  - **The stack rule (P3-05).** An undo writes over the record as it stands, so it never goes on a change the record
    has since changed again: an event is `superseded` when a later event of the same record still holds (no undo of it
    stands) and is a change, or an undo of something older than the event, which takes the record back past it; and
    `Event#undo` refuses it (`validation`), never overwriting the newer data. An undo of the event itself is its undo, and
    an undo of a later change counts through whether that change still holds. An event of an area with no record (a
    Saúde fix) is judged among the events of its own action. Undoing the later change first opens the earlier one. An
    undo is itself undone, and the change it took back stands again: "undone" is *some undo of it still stands*,
    followed down the chain, so the history reads both ways. Whatever the chain (e1, e2, undo e2, undo e1, then the
    undo of either undo), each undo applies only to the newest standing state, and what the history says stands is what
    the record holds. An event of another record never supersedes, nor does one of a verb declared `apart:`, whose events
    each stand for a thing of their own (the blocks of one plan that left the calendar). A verb declared `elsewhere:` has no inverse, for its undo is an act of its own
    on another page, and its line leads there (`Event.undone_elsewhere`; the folders on Drive, J-05). `Event.undo_together` takes what one request recorded
    back as one change, the newest first, all or none; the events of a request do not supersede each other. It asks
    every event before any inverse runs, because an inverse may write outside the database (a moved file goes back),
    where no rollback reaches. One that still fails once a file is back says which are and which are not
    (`Event::Undoable::Halfway`), and asking again ends it.
  - **A part of another record's act has no undo of its own** (`undone_through`, asked of the model). The drop a merge makes on
    the duplicate comes back with the merge, and the reopening its undo makes with that undo: alone, either would leave the two
    tasks half unified. Its line offers no Desfazer, and a call to undo it is refused (`validation`, `part_of_merge`) in words
    that name the merge. It is read from the events (`Task::MergeParts`), so the older ones answer the same: the drop is the
    merge's when it comes right after it, or when it undoes the reopening that took that one back, whatever he did in between.
    A drop he made later is his, with its own Desfazer, and the merge's undo then gives back the status that drop took.
    A merge's undo is of that merge only, by what that merge wrote, and needs the duplicate as it left it.
  - **What counts for a part counts for its act (P3-16d).** Once a merge is undone, the drop it made stands in nobody's way: with A
    merged into B and B into C, undoing the second opens the first. Whether an undo stands is read on the record of the event
    it undid, and not on the other records it wrote on (the duplicate, a note on a blocked task). A change that an undo of something
    older took the record back past stands in nobody's way either (his own drop of a duplicate, once the merge is undone). An undo
    does that only while it is in force: it holds, and no newer undo in force took the record back past it in turn. So when a merge is
    undone and made again, the reopening in between counts for nothing, and what the duplicate had before the merge is closed again.
  - **Another record can be in the way** (`undo_held_up`, asked of the model). Desfazer is not offered on a merge whose
    duplicate he reopened since, or merged into a third task, nor on the undo of a merge whose duplicate changed since. One asked for
    all the same is refused (`validation`, `pair_changed`) naming what to take back first, the newest first, and after that it goes
    (`Task::PairSince`). `Task::MergeOrdersTest` holds it by walks of a fixed seed: what is offered is done, and the newest first leads
    back to the start with no part of a task lost.
  - **The undo of a job's start takes it out of the queue, and no more**: once it began, ended or was canceled, it is refused in words
    that name Cancelar o trabalho (`run_started`).
  - **Who undoes.** Undo is not a class of its own: the inverse's class decides, for whoever undoes (above). The owner
    undoes any event that takes an undo; an agent relaying him likewise; an agent alone undoes what its own facts
    allow, with its provenance, and meets `gate_required` on an inverse that is autonomous or an owner act; an
    unattended run meets its own cell of the inverse's class. **What only the owner may set is undone only by him**
    (#55, [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)): when the value that stands or the value that would
    come back is his to give (a confirmed ICE, a firm due, a stage past `ideia`, a win he took out, a proposal he
    reopened), the inverse asks for his voice, in person or relayed, though it records a fact: `gate_required` for an
    agent alone, `forbidden_presence` for an unattended run, nothing written. An agent alone still undoes its own
    suggestion, unless a confirmed value would come back with it. **What the owner did, only he undoes** (D-11, #70):
    `Event#undo` and `Event.undo_together` refuse an agent alone and an unattended run every event of his
    (`Event#by_owner?`), his undo of something included, all of the events or none, and the refusal names his. Only
    the undo of a consent that it merely withdraws stays open to them (`acts … withdraws: true`: a door, developer
    mode, an extension turned on). An event that is irreversible says why, in PT-BR from the locale
    (`events.undo.irreversible.<action>`, one for every irreversible declaration, which a test enforces).
  - **The owner's last word** (D-11, `Autonomy::OwnerWord`). A verb may declare its `opposite:` and the particular it is
    `about:`; `track_event` then refuses an agent alone and an unattended run the one after the owner did the other,
    about the same thing. A verb that is its own opposite (`updated`) is judged field by field: a value he replaced
    does not come back until he gives it again, nor is a field he filled emptied; a yes or a no he gave is not changed to
    the other, nor emptied. An inverse records its verb too, so
    no undo, of an agent's own older step included, leaves the record as he had refused it. `Eventable#owner_events`
    is what he did to a record, and `owner_words` what each of those decided, read from what the event wrote: a task's
    merge, its undo and a Brain 2 edit hold titles, links, people and blockers (`Task::Decisions::DECIDES`, one answer
    for each event that writes a task's fields). What he had set on a duplicate counts on the task that stays, until
    the merge is undone. The refusal is `gate_required` or `forbidden_presence`, and says to propose, to ask,
    or to relay his words.
  - `particulars.evidence_id` names the hard signal of an autonomous change (`track_event … evidence:`), and
    `Event#evidence` reads it.
- Events feed the activity drawer, the timeline, record histories, "O que o agente fez sozinho" (D-03) and the
  JSONL export in every backup.
- Imported Brain 2 events become events with action `v2_<type>` (the dot becomes an underscore) and
  `actor_kind: import`. The full original envelope is kept in `particulars.v2`.

## 4. Models

### People

- `Person` has: slug, name, role, relation, e-mail, `owner` (exactly one), `merged_into`, `last_interaction_on`.
  Its derived pages show what the owner owes this person, what they owe the owner, and the decisions they made
  together.
- `PersonAlias` has the person, the alias and its folded form. Resolution follows Brain 2's resolver. An ambiguous
  identity raises `ambiguous` with candidates and never guesses. Never create a second record for someone who
  already has one.
  - `Person.resolve` (Brain 2's `people.resolve` behind the CLI's `_resolve_people`): "eu" is the owner; an exact
    slug wins; then an exact folded name, slug, alias or e-mail; then the people one of whose names has, for every
    word of the query, a word starting with it (a leading `@` and trailing dots dropped). One match resolves, none
    raises `not_found`, several raise `ambiguous` with the candidates' slugs (the first 20, and how many there are).
    `Person.candidates_for` lists them.
    An agent asks it with `people.resolve` ([spec/03](03-api-cli-mcp.md) §5).
  - Folding is Brain 2's `util.fold` (`Folding.fold`): compatibility decomposition, no accents, lowercase, every run
    of whitespace (U+0085, U+2028 and U+2029 included) collapsed.
  - Unlike Brain 2, a query with no words left (`...`) matches nobody, not everybody.
  - A merged person resolves to the one who absorbed them (`merged_into`, followed to the end).
  - The owner flag is read-only once created, a unique partial index backs "exactly one", and the owner cannot be
    deleted. The slug `eu` is the owner's word, so no other person may take it.
- **The owner introduces himself** (`Person.introduce`, the setup's Você e sua rotina): only he, in person, and only while there
  is no owner; `person_introduced` has no undo. His slug comes from how he is called, `voce` when that has no Latin letters,
  with a number when someone has it. Asked again, it only renames him: `person_renamed`, with its undo.
- **Editing someone** (`Person#revise`, Brain 2's `person update` and `person alias`): name, role, relation, e-mail and
  the alias list; `person_revised` records before and after, and nothing when nothing changed; its inverse is the
  revision back. Aliases are squished, one per folded form, never one of the person's own names, never `eu`, at most 200
  characters. An alias another person answers to is kept, as Brain 2 kept it: resolving it raises `ambiguous`, the edit
  warns, and Pessoas lists the identities in doubt (`People#in_doubt`, Brain 2's `alias_collisions`). The owner's name,
  role and e-mail are his profile's (C-10), never edited here. A merged person is edited on its survivor: Editar and
  Apelidos open there, and an edit sent to the merged slug is refused (`merged_person`). A new name another person
  answers to is kept with the same warning as a shared alias.
- **Merging people is an owner act, and it is undoable** (`Person::Mergeable`, Brain 2's `state._merge_person`; its
  `merge_plan`, a `Person::Merge`, works out what it writes first, which the gate shows and binds, #102):
  `dup.merge(into:, reason:)` turns the duplicate's name, slug, e-mail and aliases into the survivor's aliases (one the
  survivor already answers to stays behind with the merged row, and an e-mail that fills the survivor's blank e-mail is
  not an alias too), fills the survivor's blank role, relation and e-mail (not the owner's), and moves the duplicate's
  tasks, involvements, deciders, artifact people and led projects to the survivor (a row on a record the survivor
  already sits on goes). The owner is never the duplicate. `person_merged` is recorded on the survivor with exactly
  what moved, each seat by the record it is on (task, decision, document), never by row, since a later merge's undo
  can seat the survivor again on a new row; `unmerge` (`person_unmerged`) puts back what still points at the survivor
  and recreates the rows that went, and each is the other's inverse. A survivor merged into someone else since (Y
  into X, then X into S) holds nothing of the older merge any more, so its undo is refused (`superseded`) until X's
  own merge is undone first, and so is the redo of a taken-back merge into X. Both refusals come before the
  owner's gate, so nobody asks for a ticket the undo would then refuse; an agent alone is told first that the merge is
  the owner's to undo (D-11). An
  extension's own references to a person are not written by the Core (N-02); they reach the survivor through the
  merged row.

### Tasks

- `Task` (`TASK-`) has: title, `list` (`mine` / `waiting` / `watching`), owner (person), status, priority (`alta`,
  `normal`, `baixa`), `due_on`, `due_suggested` + `due_reason` (G-09), `effort_minutes`, `parked` ("Depois"),
  `drop_reason`, `duplicate_of` (G-08), project, deliverable, link, origin, `opened_on`, prov, source. The task keeps
  the prov and source its opening was recorded with.
  - The project and deliverable (`Task::Planned`) are given by record or by any form of their code, on `open` and on
    `edit`. A deliverable brings its project; a project given beside it must be the same one (a validation keeps it
    so). Moving a task to another project, or out of the plan, takes it off a deliverable of another project.
  - Statuses are Brain 2's: `aberta`, `fazendo` and `aguardando` are set by `edit`; `fechada` and `descartada` come
    only from `close` and `drop`, and `reopen` goes back to `aberta`. The undo of a close, a drop or a merge goes back to
    the status the task had, which their events keep (P3-16).
- The concerns are `Task::Closeable` (`has_one :closure`: how, defaulting to "concluída", outcome and `closed_on`),
  `Task::Droppable` (a reason if one is given, and the task it duplicates), `Task::Reopenable` (a reason if one is given;
  forgets the closure, the drop reason and `duplicate_of`, which the history keeps), `Task::Blockable` (`TaskBlock`: blocked_by and unblocks), `Task::Involving` (people, through
  `Involvement`), `Task::Notable` (`TaskNote`, signed with the actor kind), `Task::Parkable`, `Task::Dueable`,
  `Task::Listable`, `Task::Estimable` (effort and priority), from P1-08 `Task::Duplicable`, and from P3-07
  `Task::Movable` (the board's columns, below).
  - One `TaskBlock` row says both sides: the blocked task lists it in `blocked_by`, the blocker in `unblocks`. Unlike
    Brain 2, the two lists cannot disagree. A task never blocks itself (a check constraint backs it).
  - People, owners included, are given by any name the resolver takes ("eu" is the owner); blockers by any form of
    their code.
- **No act on a task requires a reason** (Q-38), whoever may do it: `drop`, `reopen`, `not_duplicate` and `merge` take an
  optional `reason:`, kept in the event and shown when given. A blank one is none, and then no page, note or event speaks
  of a reason. An undo keeps its own word, "desfeito", and the undo of a reopening puts the drop back with the reason it
  had, or with none.
- **Domain methods.** Each records one event (`task_<verb>`) and has its inverse (E-11, D-07):

  | Method | Event | Inverse |
  |---|---|---|
  | `Task.open` | `task_opened` (a fact) | `drop` |
  | `edit` (title, status, priority, effort, link, origin, list, owner) | `task_updated`, with the before and after of what changed; an edit that changes nothing records nothing | `edit` back to the `before` |
  | `close` (with an optional `evidence:`; the rich close's `documents:`, `win:` and `impact:`, P4-09) | `task_closed` (a fact; an autonomous change, ADR-0003 class 2), after the win's own event when it records or updates one | `reopen`, and the win's own undo while the win still holds what the close wrote |
  | `drop` | `task_dropped` (an owner act) | `reopen` |
  | `reopen` | `task_reopened` (an owner act), with the status, closure (how, outcome, `closed_on`), drop reason and duplicate before it | `close` or `drop` back to that before (`restore_before_reopen`) |
  | `park` / `unpark` | `task_parked` / `task_unparked` | each other |
  | `set_due`, `suggest_due`, `confirm_due`, `clear_due` | `task_due_set`, `task_due_suggested`, `task_due_confirmed`, `task_due_cleared`, with the due before and after; `suggest_due` over a firm due records no task event and opens a `mudar-prazo` proposal (#69) | `restore_due(event)` (`task_due_restored`); the owner's voice when the due that stands or the one restored is firm (#55) |
  | `add_blocker` / `remove_blocker` | `task_blocked` / `task_unblocked` | each other |
  | `involve` / `uninvolve` | `task_involved` / `task_uninvolved` | each other |
  | `add_note` / `remove_note` | `task_noted` / `task_note_removed` | each other |
  | `merge(into:)` / `unmerge` (on the duplicate) | `task_merged` / `task_unmerged` on the task that stays, plus `task_dropped` / `task_reopened` on the duplicate | each other |
  | `not_duplicate(other)` / `retract_not_duplicate(other)` | `task_not_duplicate` / `task_not_duplicate_retracted` | each other |
  | `revise(changes)` (P3-03, P3-07: `edit` with the due date, the people and the blockers, as Editar sends them) | `edit`'s, `set_due`'s, `clear_due`'s or, from an agent alone, `suggest_due`'s, and one `involve` / `uninvolve` / `add_blocker` / `remove_blocker` per person or blocker that comes or goes, in one transaction; an empty list takes them all off | each event's own |
  | `move_to(column)` (P3-07, the board's drag; Brain 2's dropPlan) | to `depois` a `park` (and a doing task's `edit` back to `aberta`); out of it an `unpark`; then the column's status by `edit` (`aguardando` for Bloqueada / aguardando); a move to the column the task is in records nothing. Refused for a task off the owner's list, a closed or dropped one, a column that is not `depois`, `aberta`, `fazendo` or `aguardando`, and for `aberta` or `fazendo` while a blocker is open ("segue bloqueada por") | each event's own |

  Who may call each one (every method × every presence):
  - the owner, and an agent relaying the owner, may call all of them except `suggest_due`;
  - an agent alone states its provenance, and a source for `open` and `close`; it may not `park`, `unpark`,
    `set_due`, `confirm_due`, or `clear_due` or `restore_due` a firm due;
  - an unattended run may not `drop`, `reopen`, `park`, `unpark`, `set_due`, `confirm_due`, or `clear_due` or
    `restore_due` a firm due (`forbidden_presence`, D-10);
  - the system may not `park`, `unpark`, `suggest_due`, `confirm_due` or `restore_due` a firm due;
  - `merge` and `unmerge` are the owner's, in person or relayed: an agent alone, an unattended run or the system get
    `gate_required`. An agent alone merges through `merge_or_propose`, on the decider's yes (G-08, P5-08, below);
    `not_duplicate` and its inverse are anyone's, an agent's and an unattended run's with their provenance;
  - whatever this table allows, an agent alone and an unattended run never take back the owner's last word on the same
    matter (D-11, #70): a person, a blocker or a note he put on or took off, a field he edited, a pair whose judgement he
    took back, and the list of a `watching` task.
On top of this table, the autonomy policy (§4, Autonomy): `close` is an autonomous change, so an agent alone or an
  unattended run closes only with an `Evidence` of a hard-signal kind (`gate_required` otherwise: it proposes), and
  never a `watching` task (`validation`, P4-09), nor one the owner kept open (`kept_open_by_owner?`, D-11): once he
  reopened it, or rejected closing it as a proposal, it stays open to an agent alone and an unattended run whatever the
  signal, and they propose; his own close, a relay's with his words, or his acceptance of a proposal is a new word;
  `drop` and `reopen` are owner acts, so an agent alone gets `gate_required`.
- **The rich close** (D-02, P4-09, [ADR-0021](../adr/0021-the-readings-of-hard-signals-and-the-rich-close.md)): `close`
  also takes the documents that show it (`documents:`, originals by any form of their codes, each once, at most 20, kept
  in the event) and the win (`win:`, its title, or `impact:`). With either, it records a `Win` on the task (the title, or
  the task's; the outcome as its result; the impact; the signal's place and the documents as its evidence), or revises
  the task's latest one, before its own event, which names it (`win`, `win_event_id`). Undoing the close takes back that
  win's event too, while it still stands and nothing changed the win since. A win that is the owner's to bring back or to
  change (D-11) is left out: the task closes without it, and the event (`win_refused`) and the answer's warning say why.
- **Due dates (G-09, #69, Q-39).** A due is firm, or a suggestion only the agent makes, which needs its `due_reason`.
  Any due the owner gives, typed or relayed, is firm; any an agent alone or an unattended run gives, on open or on
  edit, is a suggestion. The suggested date sent again stays a suggestion. A firm due is the owner's: an agent alone
  or an unattended run neither replaces nor clears it, by a merge included (#70). Its date waits beside it as a
  `mudar-prazo` proposal, one at a time (another date, or the same with a new reason, takes the older's place, unless
  the owner had put that one back in the queue), and the task keeps his. A date he turned down (took off, replaced, or
  answered as a proposal) does not come back for the same reason, whatever its source, its punctuation, or the way it
  comes (`validation`); another date for that reason may. The owner confirms, naming the date he saw (`due`; refused
  when the suggestion is another by now), a pending suggestion, which turns firm and keeps its reason; a reason
  without a suggestion is refused when a task is opened. `clear_due` is the only way to remove a due: an empty one is
  refused (R01-07). Dates are read on the server by `DueDate.parse` (Brain 2's `dates.parse_due`: an ISO date, `hoje`,
  `amanhã`, `+3d`, `20/10`, `20/10/2027`, or a weekday, which is its next occurrence, a week ahead when it is today).
  A day with no year looks ahead (P4-17, where Brain 2 took this year's): `20/10` is this year's, unless it passed more
  than 30 days ago, when it is next year's. The day a thing was done looks back, by `DueDate.past`: `ontem`, a weekday's
  last occurrence, and `20/10` as the last such day; no word of it names a day to come. A day typed with its year is that
  day in both. The import reads Brain 2's own ISO days and none of this. Efforts are read by `Effort.parse` (`90m`, `2h`, `1h30`, `1d` = 480 minutes, `45`).
- **List rules (G-10).**
  - `mine` is always the owner; `mine` with another person is refused, and a validation keeps it so.
  - A new task with no owner is the owner's; with no list, it is `mine` for the owner and `waiting` for anyone else.
  - Moving a task to `mine` makes the owner its owner; handing a `mine` task to someone else needs the list to change
    with it.
  - `waiting` or `watching` owned by the owner is accepted, with a UI warning (L-21): `list_warnings`, also kept in
    the event's `warnings`.
  - `watching` is never chased and never auto-closed, and only the owner's voice takes a task off it (#70).
- **Duplicates (G-08).** Opening a task compares it with open tasks using Brain 2's similarity scores. A score above
  the threshold is refused with `duplicate_suspected` and candidates, unless the caller lists the judged candidates.
  Pairs not yet judged go to the review queue. The agent may merge a pair alone when the decider agrees, with the
  verdict on the events and undo; otherwise it proposes `unificar-acao`.
  - **The agent's merge** (`dup.merge_or_propose(into: keep, title:, reason:, evidence:)`, P5-08, spec/05 §6). The
    owner's voice merges at once, asking no decider. An agent alone asks `Memory::Decider.same_task?(dup, keep)`,
    which sends only the two codes, titles and people's slugs:
    - yes: the merge below, with `task_merged` and `task_dropped` keeping the verdict (`answer`, `reason`, `provider`,
      `model`); `merged` and `dropped` declare `decided`, so the autonomy policy lets the agent's owner act through
      with the verdict attached, and only then. One-step undo works as for any merge;
    - no: refused (`validation`) with the decider's reason, nothing written;
    - no decider on (memory `none`, decider `off` or not consented), or one down, refused or malformed, or a title of
      the two that is empty or cannot be shown to it whole (a tag, a mark of Brain's, an invisible character in it: then
      it is not asked, #80): one `unificar-acao` proposal for the pair (the open duplicate proposal, if one is open
      already), whose evidence is the agent's plus why the decider did not decide; the error is visible there, in its
      `proposal_opened` event and in Revisão.

What the owner said of the pair comes first, before the decider is asked and again as the merge is written
    (`Task::PairRuling`, D-11). Two tasks he judged different, unmerged or refused to merge are not merged
    (`gate_required`), nor two that would end in one through a third; an agent's `title:` over a title he gave is
    refused. What a merge would write is its plan's (`Task::Merge#acts`), and each change answers to his last word on
    the task as its own command does: one that is his is proposed, with two firm dates that differ, a `watching` task,
    a task he kept open and a date he cleared.

    What is refused whatever the decider says (the voice, a missing or closed task, a task into itself, no provenance)
    is refused before it is asked, and nothing leaves. It is asked before the transaction that writes
    (`judge_duplicate`, #125), so what was sent to it stays in the egress register and the usage record whatever it
    answers (H-06). Inside the transaction the pair is read again: one that cannot be merged any more is refused as
    such, and an answer about titles or people that changed meanwhile, yes or no, is refused with nothing written, for
    the agent to ask again.

    An unattended run, the system or an extension is refused as `merge` refuses them, and no decider is asked.
  - **Scores** (`Task::Similarity`, Brain 2's `dupes.py`, identical to the oracle). Each title becomes stems:
    `Folding.fold` without `TASK-####` references, words of `[a-z0-9]`, without stopwords, generic verbs (`fazer`,
    `ver`, `revisar`…), single characters and numbers, cut to five letters, then mapped through the synonyms (`git` →
    `githu`, `monor`/`repo` → `repos`, `reuni`/`call` → `encon`, `docs` → `docum`, `plani` → `sheet`). A stem weighs
    `ln((n + 1) / (df + 0.5)) + 0.1` over every task's title. The same non-empty link scores 1.0; otherwise the
    weighted Jaccard of the stems, +0.15 for the same deliverable or else +0.10 for the same project, +0.05 when both
    sides have people and share one or ×0.5 when they share none, and +0.4 when one title cites the other's code,
    capped at 1 and rounded to two places half to even. Each score carries its reasons in PT-BR.
  - **On open** (`Task.open`): the open tasks and those closed (not dropped) in the last 30 days are compared, and a
    score of 0.6 or more refuses with `duplicate_suspected` (409, exit 2) and up to five `candidates` (`code`,
    `title`, `status`, `list`, `score`, `why`, best first), writing nothing. `not_duplicate_of: [codes]` skips those
    tasks and records each as judged; a strong candidate left off the list still refuses. `Task.similar(probe)`
    returns the same candidates from 0.3.
  - **A title the owner ended** (`Autonomy::TitleWord`, ADR-0003, D-11, #70). A task he dropped is not opened again
    under the same title by an agent alone or an unattended run: `Task.open_or_propose` makes an `outro` proposal about
    it, and the answer's data is `{proposal, dropped, status}`. Once he accepts, or opens that title himself, the same
    call opens it. The same holds for a task he closed only when it comes from the exact same original. One from the
    same source as a dropped task, or only alike (from 0.3), is opened, with the dropped task's code in `warnings`. An
    agent gives no record such a title by an edit or a merge, and does not rename the one he dropped. A title still in
    use on another record is not ended, and his yes is used up by the next record that takes it. What he decided in
    Brain 2 counts on every type: each declares how its events there read (`brain2_words`).
  - **Judged pairs.** A `DuplicatePair` row (`task`, `other`, `reason`, an empty text when none was given; unique per direction; never a task
    with itself) says the two were judged different, either way round. `DuplicatePair.unjudged` scores the pairs of
    open tasks from 0.3 that no row judges, best first, as unsaved pairs with `score` and `why`: the review queue
    reads it. `not_duplicate(other)` records a pair and the note `não é duplicada de TASK-…`, with `: <reason>` when one
    was given.
    As in Brain 2, a pair a duplicate proposal (`descartar-acao`, `unificar-acao`) of any status names counts as
    judged too. The scan scores only the pairs that can reach its threshold (`Task::Similarity#pairs`, P2-15): with no
    title stem and no link in common, and neither citing the other, a pair scores at most 0.2 (`APART`: the same
    deliverable and a person in common), so from above that it compares only the pairs that share one of the three,
    with the same result as comparing every pair. Each title's stems are read once per scan.
  - **Merge** (`dup.merge(into: keep, title:, reason:)`): both open and different. `merge_plan` works out what it writes
    first, written nowhere (`Task::Merge`, #102), which the gate shows and binds and `merge` writes. `keep` takes the
    new title if given, `dup`'s people and its owner when another, `dup`'s link when it has none, and `dup`'s firm due
    when it has none, has only a suggested one, or `dup`'s is earlier; `dup`'s blockers block `keep`, the blocks between
    the pair go, and each open task `dup` blocked is blocked by `keep` instead, with the system's note
    `bloqueio passou de A para B (unificadas)`. `keep` gets the note `unificada com <dup>: <title>`, and `dup` is dropped with
    `duplicate_of`, which shows it as `descartada` and "unificada em" `keep`. `task_merged` records what changed.
    `unmerge` undoes it and reopens `dup`: a field of `keep` comes back only while it still holds what the merge wrote;
    what was edited since stays, and the event lists it as `kept`. Reopening clears `duplicate_of`.
- Closing a task marks the tasks it unblocks, but never closes them: each open one gets a note from the system,
  `desbloqueada (TASK-0903 fechada)`, or `TASK-0903 fechada; ainda bloqueada por TASK-0904` when another blocker is
  still open. Undoing the close takes that note off again, whatever changed on that task since, for it is
  blocked again. A dropped blocker stops blocking, without a note (Brain 2 annotates only on close).
- Derived values come from model methods, never from input:
  - effective status: `bloqueada` while an open task has an open blocker, else the status;
  - late (`late?`, `days_late`): open, not parked, and due before today;
  - blocked (`blocked?`);
  - age: the days since the task's last event, or since it was opened, while it is open.

  The scopes `active`, `mine`, `late`, `due_within(days)`, `blocked`, `parked` and `closed_since(date)` find the same
  sets for the board's counts and columns.

### Records

- `Decision` (`DEC-`) has: title, date (`decided_on`), project, context, rationale, deciders (people, through
  `Decider`), `superseded_by`, prov, source. The project is given by record or by any form of its code. The date is
  the day it was made (P4-18): `decisions.add` takes it as `on`, read as a day that passed, and a day to come is refused;
  today when none is given, and for a decision inside an artifact, the artifact's own day. The event happened on that day too.
  Nova decisão has no field for it, since the picked design (C of `decisoes`) draws none.
  - **The supersede chain** (`Decision::Supersedable`). A decision is superseded by another, or retired with a reason
    and no successor; either way it is `substituida` (else `ativa`), with `superseded_on` and the reason. The chain
    runs one way: `successors` lists it in order and `in_force` is where it ends. A decision never supersedes itself
    (a check constraint backs it) nor one whose chain already leads to it (a cycle, refused by the method and by a
    validation). A superseded decision is not superseded again: it is reinstated first.
- `Win` (`WIN-`) has: title, date (`delivered_on`), ref (task, deliverable or project), result, evidence, impact,
  prov, source. Rich auto-close (D-02) creates or updates one.
  - The ref is **polymorphic** (`ref_type`, `ref_id`), given as a record or as any form of its code. `Win::REF_TYPES`
    maps a code sequence to its model: `TASK`, `PROJ`, and a project's code for its deliverables (`PROJ-3` numbers
    `PROJ-3.2`). Any other code, a goal's included, is refused.
- `Narrative` holds agent texts: `brief`, `week`, `recap`. Fields are kind, date (`written_on`) and body (minimal
  Markdown, **untrusted**; E-22): stored exactly as written, and escaped where it is shown. An empty body is refused.
  A newer text of a kind replaces the older one where it is read (`Narrative.latest`); both stay. `week` and `recap` are of the
  `reports` extension (K-03, P7-02b): one is written only while an extension that is on shows it, whoever writes, and the last written of those dated in a week
  or a month is on the report of those days, as its writer's ([ADR-0030](../adr/0030-the-declarative-package.md) items 66 and 67).
- **Domain methods.** Each records one event, and its inverse is next to it (E-11, D-07):

  | Method | Event | Inverse |
  |---|---|---|
  | `Decision.make` (deciders required; `supersedes:` other decisions) | `decision_made` (a fact), plus `decision_superseded` on each decision it supersedes | `supersede` (its undo retires it: a decision is never deleted) |
  | `supersede` (reason required; `by:` optional) | `decision_superseded`, with `by` and the reason | `reinstate` |
  | `reinstate` (reason required) | `decision_reinstated`, with what superseded it before | `supersede` |
  | `Win.record` | `win_recorded` (a fact) | `withdraw` (P4-09) |
  | `revise` (title, ref, result, evidence, impact) | `win_revised`, with the before and after of what changed; a revision that changes nothing records nothing | `revise` back to the `before` |
  | `withdraw` (P4-09) | `win_withdrawn` (an owner act: a delete, D-04), with what the win said, the day it was delivered and its provenance; the row goes | `Win.restore`, the same win on its own row and code, with its provenance; the owner's voice, as the withdrawal was his (#55) |
  | `Narrative.write` | `narrative_written` (not a fact: no source needed) | — (a newer text replaces it) |
  | `supersede_with` (Substituir: a new decision, in the old one's project, takes its place; reason required) | `decision_superseded`, then `decision_made` on the new one | each its own (`reinstate`, retire) |

  Every presence may call each one but `withdraw` and its inverse (Brain 2 lets the night record decisions, deliveries
  and notes); an agent alone states its provenance, and a source for `make` and `record`, Brain 2's `decision.made` and `delivery.recorded`.

### Originals and artifacts ([ADR-0006](../adr/0006-originals-in-active-storage.md))

- `Original` (`SRC-`) has:
  - kind (`meetings`, `documents`, `slack`, `notes`, `connectors`, `github`, `images`, `videos`, `artifacts`,
    `misc`);
  - `captured_at`, `sha256` and the attached file;
  - extracted text;
  - for snapshots, `key` and `content_hash`;
  - the `reference` flag (H-04, below);
  - status: `inbox`, `processed` or `descartado` (with a reason).
- **Capture** (`Original.capture`, the inbox drop and `seed folder`):
  - The file goes to Active Storage on the Disk service, at `<data dir>/files` (`BRAIN_DATA_DIR`; `storage/files`
    in a checkout), under the key `<AAAA>/<MM>/<kind>/<file name>`, so the folder reads by year and month as in
    Brain 2 (P-05, [ADR-0006](../adr/0006-originals-in-active-storage.md) § Amendment).
    - The year and month are the capture time's, in the machine's zone. The name is the file's own, made safe for
      every system; a name already taken in the folder, in any case and by any file, gets ` (2)`, ` (3)`… before its
      extension (`Original::Browsable`; the rules are in ADR-0006, "As built in P1-22").
    - The `BrowsableDisk` service stores such a key at that exact path, with no two-character folders
      (`files/2026/12/meetings/ata.md`). Files stored before P1-22 keep Active Storage's random keys until
      `bin/rails originals:move_to_folders` moves them (copy, check the sha256, re-point the blob, delete the old
      file; a second run moves nothing). Brain 2's importer still writes random keys.
    - The folder is for looking, not for editing. A file renamed or moved there by hand is a missing file:
      `Original.with_missing_file` lists it, and Saúde reports it (`Health::Checks#originals`,
      [`08`](08-install-and-operations.md) §6).
  - The kind comes from the file name, as Brain 2's `rawsort.classify` did: the dated note pattern
    (`…-YYYY-MM-DD-note.md`), then the snapshot prefix (`slack`, `jira`, `gmail`, `gcal`, `drive`, `databricks`,
    `github`, `granola`, or a kind's own name; a `drive-…-meet-…` transcript is `meetings`), then the extension. The
    caller may name the kind instead, and `reclassify` corrects it later (its own inverse).
  - **Dedupe (E-16).** Bytes Brain already has find the original that has them. It comes back unchanged, and
    nothing is recorded; the database refuses a second row with the same `sha256`. Its stored file is read first: one
    that is missing, or that a full disk cut, is stored again from the bytes in hand, and one changed by hand is never
    written over, so the call is refused and nothing is said to be stored (`Original::Restorable`, apps/brain #86).
  - **A save that fails leaves no original (#86).** New bytes are written in `files/.entrada/`, flushed, and put in their
    place inside the transaction of their row and event, their folders flushed before it commits (`Original::Shelf`). A
    disk that refuses any of it is refused in words. A rollback takes out the very file the save placed, by its inode
    and with the write lock held, and only while no row names it, so it never takes one that another save of the same
    bytes has put there or used since. A file already there with the same bytes and no row is used as it is, and stays if
    the save fails. A full disk makes SQLite end the transaction itself, and the rollback runs all the same
    (`config/initializers/sqlite_rollback.rb`, #109).
  - **The drop (`Original::Drop`, P3-12, P3-12c).** The owner copies or moves files and folders of his machine, by their
    whole paths. The plan gives each file one real path, and is what the move's gate binds; a link, a special file, a hidden
    name, a key and every folder Brain never reads (`Original::Drop::Reach`: `Repository.forbidden_reason` plus Brain's own
    data) are left out or refused, for the copy as for the move. The copies are made and checked before the transaction, in
    `files/.entrada/`, and at most 50 files and 1 GB come at once. The original's day is the file's, and its origin
    `copiado` or `movido`.
    - **The files his browser sends** (`Original::Drop::Received`, P3-12d, P-23) take the same steps, always as copies. A browser
      gives a name and never a place, so the event keeps none, the origin is `enviado`, and the places are not asked about. The name
      is made one plain name first (the last part, on one line, at most 255 bytes); a hidden one, a key by its name or its first
      bytes, a name of Brain's databases, and a name a move gives halfway are left out and named. The day is the one the browser
      says the file has, or, with none or one to come, the day it came. It is his in person, on the page
      (`documents/uploads#create`): no command, no token, no phone.
    - A moved file leaves its place only after the outermost commit is on the disk, by a checkpoint of SQLite's that was
      not busy (`Original::Shelf::Disk`): renamed in its folder to `saindo-para-o-brain-<mark>`, read again, and deleted
      only if it is still what Brain stored, with no bytes beside it. A file with a resource fork is never moved
      (`forked`). One that changed keeps its place (`left_behind`), or, when another file took its name, the private one
      (`parked`).
    - The captured event keeps `moved_from` and `moved` (the mark, the permissions, the modification time, the disk). Its
      undo writes the file beside its place (`voltando-do-brain-<mark>`) and links it in, so nothing there is ever written
      over; it asks for the owner's voice, and names a file that could not go back (`Original::Return`). It is refused,
      with nothing changed, while the disk in that place is not the one the file left (`Original::Volume`), and, once the
      agent has processed the original, with what to undo first.
    - exFAT and FAT give a file one name only, so an undo cannot take a file back to one: the move's dialog says so before
      he confirms, with the files and their disk, and `move`'s answer lists them (`one_way`). An empty file there, which
      such a disk renumbers when it is renamed, stays in its place and is named (`empty`).
    - One act at a time: the move holds each file's lock from before its commit until the last file has left, and the undo
      from before it looks at the place until it has ended (`Original::MoveLock`). An undo that comes meanwhile is refused
      at once, with nothing touched. The lock's word says who holds it, a move's or an undo's; an undo that finds it taken
      and the word not an undo's (none written yet, or a file that is already gone) is told the file is still leaving,
      never that something is being undone that nobody pressed. All are refused, the move too, from when a restore is
      under way until it is told
      ([`06`](06-doors.md) §6). Every state and act is in the [checklist](../plan/checklists/P3-12.md).
    - Either private name still on the disk with no lock held is a cut move: Saúde names it and settles it
      ([`08`](08-install-and-operations.md) §6).
  - **Immutability.** The file is never replaced, detached or purged, and `sha256`, `key` and `content_hash` are
    never rewritten. The one exception is a quick note he edits before an agent reads it (P3-16c, `Original::NoteEditable`): the
    original points at a new file, with that file's `sha256`, and the one before stays whole on the disk, for Desfazer.
    - A quick note is one whose `captured` event says it was typed in Brain (`typed`). A file sent in the setup, a note Brain 2 kept
      and one written before the event said so are not.
    - It is read, and neither the edit nor its undo changes it any more, once anything rests on it (`Original::NoteLocks`): its
      artifact, a signal read from it, a draft of the setup it was handed to, or an event of any record whose `source` has its
      code in any form, one undone since included.
    - It waits while a run is at work whose kind says that its agent may read the originals (`Run.define …, reads_originals: true`:
      Auto-sync, the inbox, a resumed question, the setup's draft).
- **Snapshots** (`Original.snapshot`, G-02; Brain 2's `snapshot`):
  - The content is hashed without its `_pull:` lines and the blank space around it.
  - A pull whose hash is the key's last pull is silence: nothing is written or recorded, once that pull's file was read
    and is whole. If it is not, the same bytes are stored for it again, and a pull that differs only in its header is
    captured as one of its own (#86).
  - Other content is captured, with the same dedupe, so content seen before under any key finds its original.
  - The kind comes from the prefix (the key's first word by default), and is `connectors` when the prefix names no
    kind (ADR-0006 §5).
  - Empty content and an extension that is not letters and digits are refused. Recording the source's failure
    belongs to Fontes (`brain_sources.report`).
- **Status.**
  - `process` needs the original's artifact.
  - `discard` needs a reason and leaves only the inbox.
  - `return_to_inbox` undoes either.
  - What the owner did to an original (captured, discarded, processed, returned, reclassified, transcribed), in person or
    relayed, only he undoes, and so for his undo of any of these: an agent alone gets `gate_required`, an unattended run
    `forbidden_presence` (his ruling of 2026-12-22, #70). An agent undoes its own.
- **The agent's transcription** (G-11, N-11; `Original::Transcribable`, P4-06). Brain does not transcribe: the agent
  sends the text of an audio or video with its artifact (`write_artifact`, one transaction with `Artifact.write`).
  `transcribe` keeps it as the original's extracted text (`original_transcribed`); a different second text is refused,
  the same one records nothing. `forget_transcription` is its inverse, and its event keeps the text for the way back.
- An owner note is an original of kind `notes` with its text attached.
- `Artifact` is the agent's extraction of an original. It has the original, a kind (`reuniao`, `documento`,
  `nota`, `conector`; `reunião` is accepted and stored as Brain 2 stored it), title, summary (untrusted Markdown),
  people, projects, deliverable and `occurred_on` (the original's capture date by default). Its source is its
  original, and an agent states its provenance.
  - A deliverable code is `PROJ-#.#`, and its project joins the artifact's projects. Legacy codes (`P1.1`) are
    accepted.
  - Plan nodes are held by code (`project_codes`, `deliverable_code`), and writing an artifact refuses a project or
    deliverable the plan does not have (Brain 2's `_plan_node`). A removed node never has artifacts: they are history.
  - Linking an artifact to a deliverable lists it on that deliverable only, one row per document: the artifact with
    its original, Original · Resumo (L-05). A project lists every artifact linked to it, its deliverables' included.
  - `remove` is the inverse of writing, refused while its original is processed. Its own inverse puts the same artifact
    back.
- Memory routing (H-04) comes from the kind and the `reference` flag, never from the LLM:
  - conversations (`meetings`, `slack`, e-mail snapshots, `notes`) go to the **memory** bank, and so does every
    original not marked as reference;
  - reference documents (`documents` marked as a playbook, guide or book, and doc links) go to the **knowledge**
    bank. Only a `documents` original can carry the flag.
- **Idempotency.** An original that already has an artifact is skipped by the pipeline, and a second artifact for it
  is refused (`fonte já processada`).

### Review

- `Proposal` (`PROP-`) has: kind (Brain 2's `schema.PROPOSAL_KINDS`: `fechar-acao`, `atualizar-acao`,
  `descartar-acao`, `unificar-acao`, `mudar-plano`, `reestimar`, `framework`, `outro`, and Brain 3's `mudar-prazo` and `mudar-decisao`), summary, target, into,
  evidence, status (`aberta`, `aceita`, `rejeitada`, `obsoleta`), reason, and for `framework` the public issue title
  and body. Opening one is a fact: an agent names its source.
  - **Target.** The task kinds (`fechar-acao`, `atualizar-acao`, `mudar-prazo`, `descartar-acao`, `unificar-acao`, `reestimar`) aim
    at a task, and a task code given to any kind finds its task. Any other target (a plan node until P1-13) is kept as
    its code (`target_code`). `into`, the task that stays, belongs to the duplicate kinds only: they name two
    different open tasks (a check constraint keeps them apart), and a pair has one open duplicate proposal at a time.
    A `mudar-prazo` carries the date it proposes (`due_on`), which its `proposal_opened` event keeps.
  - **`mudar-decisao`** asks him for one change to what he decided, on any record (D-11, `Proposal::Change`): `event`,
    his event that stands against it, `field` and `value` (blank empties it; a name of a list goes on or comes off).
    The refusal of the act gives them (`propose`). Brain writes the summary, so an agent gives only the evidence, and
    one for an event that is not what stands against that change is refused.
  - An agent alone or an unattended run opens one by `proposals.propose` (`brain_review.propose`, #70): any kind but
    `mudar-prazo`, which the task's edit proposes, and `framework`. The open proposal that already says the same is
    returned (`newly_proposed: false`).
  - **A rejected proposal does not come back for the same reason** (D-11): the same kind about the same target and
    `into` is refused while a rejected one was given the same evidence, whatever the source, the case or the
    punctuation (`Folding.same_words?`, the one comparison, as for a date); with no evidence on either side, the same
    folded summary is, target or no target. New evidence, or a new reason, may. **An agent alone or an unattended run has one open
    proposal of a kind about a task**: asking again finds it, and what it says anew is added to its evidence
    (`proposal_evidenced`, `Proposal::Evidenced`), so he reads one item; past 6,000 characters it waits as it is. Two updates (`atualizar-acao`) with different
    summaries are two matters and two items, and only what he rejected counts as rejected, never what the system closed.
  - **Accept** is the owner's (class 3): his session is his approval, as Brain 2's implicit approval (#21), or an
    agent relays his words. It applies the effect on the task in the same transaction: `fechar-acao` closes it (`how`
    defaults to the summary), `descartar-acao` drops it as a duplicate of `into`, `unificar-acao` merges it into
    `into`, `reestimar` sets the effort given, `mudar-prazo` makes its date the firm one, and
    `mudar-decisao` makes its change, unless he decided that matter again since. The other kinds record the
    acceptance only (a plan change still goes through the structural gate; a `framework` issue through its door). A
    proposal whose task is closed is refused.
  - **Reject** is the owner's too, and needs a reason. **Expire** is anyone's, with a reason, and leaves it
    `obsoleta`. **Reopen**, the owner's, is the inverse of both and of the sweep, never of his own acceptance: an
    accepted proposal's effect is undone by its task's own inverse.
  - **Sweep** (Brain 2's proposals.py). Every task event sweeps, in its transaction, the open proposals about that task
    that the owner settled by acting himself, and `Proposal.sweep` catches up on any left behind. Only what ends the
    matter settles it: what he does to another matter leaves the proposal waiting, since a note of his is no answer to
    a close he has not read. The system records `proposal_superseded` with the reason and the outcome: `fechar-acao` is
    `aceita` when the task closed, `rejeitada` when it was dropped; `atualizar-acao` is `rejeitada` when it closed or
    was dropped first, and otherwise waits for him; `mudar-prazo` is settled by the owner's change of the date alone, a
    merge of his that changes it included, `aceita` when it is that very date and `rejeitada` otherwise; a duplicate
    kind is `aceita` when the duplicate was dropped (merged included), `rejeitada` when it closed or the task that
    stays closed first. An agent's own change settles nothing. `Proposal.settled_by` answers, by the same rule and
    before anything is written, what an act will settle: a merge's plan lists those proposals, each with how it ends,
    and settles no other (#102).
  - `acceptance_plan` works out what accepting does, written nowhere (#102): the effect, the evidence he read, and for
    `unificar-acao` the merge's plan. His ticket binds all of it. A proposal no longer open, or whose task is closed, is refused there, before the owner is asked.
  - Batch accept works only for proposals and writes one event per item (D-08). A door (a `framework` proposal, or
    a `MSG-`, `PUB-`, `FOCUS-` or `FB-` code) is refused as `rejected_door`; a question, a duplicate pair, a
    `reestimar` proposal (accepted alone, with the new effort the owner gives, which `proposals.accept` requires; P3-08)
    or any other code as `rejected_kind`; each other item is accepted alone, so one refusal does not stop the rest. Auto-sync and
    an agent without the owner's words are refused the whole batch.
- `Question` (`ASK-`) has: text, kind (`identidade`, `classificacao`, `permissao`, `confirmacao`, `outro`),
  options, context (codes), run, status (`aberta` → `respondida` → `aplicada`, or `descartada`) and answer.
  - `QuestionMessage` rows form the **dialog thread** (D-09). Each has an author (agent or owner) and a body. Either
    side replies while the question is open or answered; the owner's voice signs as the owner, anyone else as the
    agent. A reply is not an answer, so Auto-sync may reply.
  - Only an agent asks (the agent, Auto-sync or the system), and asking is a fact. An agent's `allow:` context and
    its "liberar sempre" option are dropped (Brain 2 #221).
  - Only the owner answers, in person or relayed (an agent alone gets `gate_required`). Auto-sync can ask but never
    answer. An answer outside the options, or to a question without options, is `free`. Retracting the answer, the
    owner's, is its inverse while it is not applied.
  - Only an agent applies an answered question, saying how. Anyone present drops an open one with a reason (never
    Auto-sync), and reopens it as it was; one he answered is dropped by him alone, or in his words, and an agent alone
    does not take his drop back, nor ask again what he dropped (D-11).
  - Asking again with the same text and context returns the open question: the text folded (no accents, any case and
    spacing), the context sorted and its codes in their current form. A unique partial index backs it.
- **Review queue** (E-09) is a query over open questions, proposals, focus plans, export requests and
  unjudged duplicate pairs, all with one item anatomy.
  - `ReviewQueue` reads the open proposals, the open questions and the unjudged pairs, in that order (Brain 2's
    `review.queue`). A page reads it once: the shell's Revisão badge and Início's Precisa de você share one queue. An export he asked to send to Drive is there until it went (P6-03d). The focus plan is there while his yes would change his calendar and the door can work (P6-02e); it is decided on its page (feedback drafts were dropped with P-07).
  - Each item has: kind (`proposal`, `ask`, `dupe`), code (`DUPE:TASK-…:TASK-…` for a pair), title, why, effect,
    provenance and source, date, and whether it is batch-acceptable or a door. A kind filter keeps the whole queue's
    counts; an unknown kind is a `validation` error.
- **Domain methods.** Each records one event (E-11, D-07):

  | Method | Event | Inverse | Who |
  |---|---|---|---|
  | `Proposal.propose` | `proposal_opened` (a fact) | `expire` | anyone |
  | `accept` (`how:`, `effort:`) | `proposal_accepted`, then the task's own events | the task's inverse | owner, relay |
  | `Proposal.accept_batch` | one `proposal_accepted` per item | as `accept` | owner, relay |
  | `reject` (reason required) | `proposal_rejected` | `reopen` | owner, relay |
  | `expire` (reason required) | `proposal_expired` | `reopen` | anyone |
  | `Proposal.sweep` | `proposal_superseded` (the system), with the reason and the outcome | `reopen` | the system |
  | `reopen` (reason required) | `proposal_reopened`, with what it was | `reject` or `expire`, the owner's voice either way (#55) | owner, relay |
  | `Question.ask` | `question_asked` (a fact), or nothing when the same question is open | `drop` | agent, Auto-sync, system |
  | `reply` | `question_replied`, with the author and the body | — (the thread is kept as it happened) | anyone |
  | `respond` (`answer:`) | `question_answered`, with `free` | `retract_answer` | owner, relay |
  | `retract_answer` (reason required) | `question_answer_retracted`, with the answer before | `respond` | owner, relay |
  | `apply` (`how:` required) | `question_applied` | — (each change it made has its own inverse) | agent, Auto-sync, system |
  | `drop` (reason required) | `question_dropped` | `reopen` | everyone but Auto-sync |
  | `reopen` (reason required) | `question_reopened` | `drop` | everyone but Auto-sync |

### Planning (K-01)

- `Goal` (`GOAL-#`) has: title, status, horizon (`horizon_on`), why, and an export folder (C-09), which `change_export_folder`
  (`goal_export_folder_changed`) sets: the owner's in person, with no gate, and shaping no plan.
- `Project` (`PROJ-#`) has: goal, title, status and owner (a person, optional).
- `Deliverable` (`PROJ-#.#`, numbered in its project's sequence) has: title, due date, weight (a whole number from 1,
  backed by a check constraint), state and done date. The states are Brain 2's: `nao-iniciado`, `em-andamento`,
  `feito` and `cancelado` (`pendente` in earlier drafts of this file was the first two together).
- Codes have no padding (§1). Lists follow the code's number (`code_number`: `PROJ-3.10` after `PROJ-3.9`).
- A goal's and a project's status is `ativo`, `congelado`, `depois` or `finalizado` (closing is `finalizado`). Brain
  2's older names (`fechado`, `fechada`, `ativa`, `congelada`) are read on input and never stored.
- **Progress** (`Progress`) is the summed weight of done deliverables ÷ the summed weight of non-cancelled ones, rounded
  half to even as Python's `round()`; the fraction beside it is by count. With nothing left to count there is no
  percentage. Its label is Brain 2's `format_progress`: `67% (1/2), peso 2/3`, the weight shown only when it differs
  from the count. A goal counts the deliverables of all its projects.
  - A declared percentage (`ProgressDeclaration`: goal or project, `pct` 0–100, note, `declared_on`) is shown beside it
    and never replaces it. The latest one stands (`declared_progress`).
- **Health** (`Health`: level, reason, from) follows Brain 2's `model.project_health`, first rule that holds:
  1. the project is not `ativo`: `congelado`, `depois` or `fechado` (label "finalizado"), "projeto <status>";
  2. every deliverable counted is done: `concluido`, "todos os entregáveis feitos";
  3. a pending deliverable is late: `em-risco`, "PROJ-3.2 venceu há 1d (title)", the one due earliest;
  4. a task of the owner's (whatever its list), in the project, is late: `em-risco`, "TASK-0908 atrasada 2d", the latest;
  5. nothing moved for over 14 days (or ever) while a deliverable is pending or a task is open: `travado`, "sem
     movimento há 15d" or "nenhum movimento registrado";
  6. a pending deliverable is due within 7 days: `atencao`, "PROJ-3.2 vence em 4d" or "vence hoje";
  7. else `em-dia`, "último movimento 10/12" or "sem prazos próximos".

  Movement (`last_activity_on`) is the latest of: the project's tasks (opened, and every event), its decisions, the
  documents that cite it, its wins (on it, its deliverables or its tasks) and its deliverables marked. A goal's health
  is its worst project's, in the order `em-risco`, `travado`, `atencao`, `em-dia`, `concluido`, `congelado`, `depois`,
  `fechado`, with `from` naming that project; with no projects it is `em-dia`.
- **Lateness.** A deliverable is late while pending and due before today (`late?`, `days_late`, `due_in`; the scope
  `Deliverable.late`). A project lists its `late_deliverables` and its `next_due`.
- **"Fora do plano"** (E-08) is `Task.outside_plan`: open `mine` tasks with no project.
- **Structural gate.** Creating, renaming, changing or closing a goal or project is an owner act ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)
  class 3). It records a `PlanChange` with the diff, the reason and the approval.
  - The gate (`PlanChange.gate`) lets through the owner's voice only: his session (`presence: owner`), or an agent
    relaying him with his words as the quote. An agent alone and the system get `gate_required`; nobody present gets
    `forbidden_presence` (D-10). Until P1-15 brings `Approval`, the `PlanChange` keeps the approval itself: the
    presence, the quote and the actor.
  - `PlanChange` has: the node's code (the node may be gone), kind (`added`, `revised`, `removed`), diff (Brain 2's
    text: `PROJ-2 projeto criado sob GOAL-1: …`, `GOAL-1 editado · título: A → B; status: ativo → congelado`), reason
    (Brain 2's default when none is given), evidence, the approval and `changed_on`. `log_line` is Brain 2's
    `PLANNING/log.md` line.
  - Changing a deliverable's factual state, with evidence, is a fact or an autonomous change.
  - Removing a node that has history is refused. A node without history can be removed, and its code is never reused.
    History is a task, decision, win, document or declared progress on the node or inside it, or any event that names
    one of their codes, except the events that shaped the tree (as Brain 2's `plan remove` ignores `plan.changed`) and
    the mark by which a deliverable's addition was undone. A goal goes with its projects and deliverables. A deliverable
    is never removed: cancelling it takes it out of the count.
  - **Undoing on the plan** (issue 386, [ADR-0014](../adr/0014-the-readings-of-planejamento-writes.md) items 13 to 16;
    `PlanNode::Restorable`):
    - Undoing a removal brings back the node and everything that went with it, whole or not at all, with its fields, its
      states, its order and its own codes. Progress and health are computed again. A project's owner merged meanwhile is
      who they were merged into.
    - Undoing an addition takes back what that addition made and nothing else. While any later change of the node, or of
      a project or a deliverable inside it, still stands (added, edited, marked, removed), or anything rests on it (a task,
      a decision, a win, a document), it is refused, and the refusal names each code, who changed it and how: the newest
      five, and how many more. Each way out the refusal names is open: undoing every change it names, or Remover, whose gate
      shows what goes; and, once there is history, for which Remover is refused too, a status that puts it out of sight. A
      mark is history even once it was undone, as any event that names the code is.
    - Undoing the addition of a deliverable cancels it. That mark, and each undo of it (a redo brings the deliverable back,
      and the next undo cancels it again), is no history: only the addition counts, while it stands. The cancelled
      deliverable goes with its goal and comes back with it, cancelled.
    - A wizard's tree is one addition: each line's event names its goal's (`tree`).
    - An event of a record that left with its goal or its project is refused with the code to bring back first.
    - A removal by an older version kept only the codes of what was inside. Its undo brings the node back alone, and the
      drawer says so over its Desfazer, with the codes.
- **Domain methods.** Each records one event, and its inverse is next to it (E-11, D-07):

  | Method | Event | Who | Inverse |
  |---|---|---|---|
  | `Goal.add` (title, horizon, why, reason, evidence) | `goal_added` + `PlanChange` | the gate | `remove` |
  | `goal.add_project` (title, owner, reason, evidence) | `project_added` + `PlanChange` | the gate | `remove` |
  | `revise` (goal: title, status, horizon, why; project: title, status, owner) | `goal_revised` / `project_revised`, the before and after of what changed, + `PlanChange`; nothing changed records nothing | the gate | `revise` back to the `before` |
  | `remove` (reason, evidence) | `goal_removed` / `project_removed`, with what it was and all that was inside it (`inside`, and its codes in `removed`), + `PlanChange` | the gate | putting it back with all of it, each on its own row and code: one `goal_added` / `project_added` that names them (`restored`) |
  | `declare_progress(pct, note:)` | `goal_progress_declared` / `project_progress_declared`, with the computed value beside it | the gate | `retract_progress` |
  | `retract_progress` | `…_progress_retracted`, with what was declared | the gate | `declare_progress` |
  | `project.add_deliverable` (title, due, weight) | `deliverable_added` | anyone present; an agent states its provenance | `mark("cancelado")` |
  | `deliverable.revise` (title, due, weight) | `deliverable_revised`, before and after | anyone present | `revise` back |
  | `deliverable.mark(state, on:, evidence:, signal:)` | `deliverable_marked` (a fact), state and done date before and after; with `signal:` (an `Evidence`, only for `feito`, P4-09) its `evidence_id`, so it is listed in "O que o agente fez sozinho" | anyone, unattended included; an agent names its source | `mark` back to the `before` |

### Portfolio (K-02)

`Area` and `DocLink` are Core; `Process` and `Opportunity` live in the official `processes` and `opportunities`
extensions (§7), in tables prefixed with the extension's name (`processes_processes`, `opportunities_opportunities`).
They keep Core records by their codes: an area and people by their slugs, plan nodes and another extension's records
by their codes (spec/11 §5.4).

- `Area` has a slug (lowercase with hyphens, never changed), a name (the slug unless given), aliases and a note.
  `Area.resolve` takes the slug as it is, or the one area whose slug, name or alias folds to the same text (Brain 2's
  `_area`): several are `ambiguous`, none is `not_found`. `Area.add` records `area_added`; `revise` (name, the whole
  alias list, note) records `area_revised` with before and after, and nothing when nothing changed. An area is never
  removed.
- `Process` (`PROC-`) has: title, area, owner and executors (people), recurrence (`diaria`, `semanal`, `quinzenal`,
  `mensal`, `trimestral`, `sob-demanda`, `por-evento`), executions per month (for the last two, which require it),
  duration in minutes (typed as people type it, `1h30`), tools, inputs and outputs, pains, maturity (1–5), notes,
  status (`ativo`, `aposentado` with a reason), prov and source.
  - **Hours per month** (`hours_per_month`) are Brain 2's `hours_month`: executions per month × the duration in hours
    × the number of executors, at least one, rounded to two places; none while the recurrence or the duration is
    missing. A recurrence's executions are Brain 2's (`diaria` 21, `semanal` 4.33, `quinzenal` 2.17, `mensal` 1,
    `trimestral` ⅓).
  - `Process.add` (a fact: an agent names its source) records `process_added`; `revise` records `process_revised`, and
    is refused on a retired process; `retire(reason:)` and its inverse `reinstate` are the owner's acts (ADR-0003
    class 3: dropping with a reason), recorded as `process_retired` and `process_reinstated`. An agent alone gives
    no other process the title of one he retired (`Autonomy::TitleWord`).
- `Opportunity` (`OPP-`) has:
  - title, area, process (by its code), kind (`melhoria-de-processo`, the default, `novo-processo`, `estruturante`),
    problem, suggestion, gain (text), people, evidence (its sources, each once, and how many times one was seen), prov
    and source;
  - status (`ideia → triagem → priorizada → em-andamento → piloto → validando → entregue`, plus `em-espera` and
    `descartada`, both of which need a reason);
  - ICE impact, confidence and ease, each 1–5, one suggested flag and one reason for the three (Brain 2's
    `ice_suggested` and `ice_reason`), and the score, their product (1–125), computed;
  - gain in hours (`hours_saved`, declared, a number from zero, never estimated);
  - the goal it aims at, and the goal, project and deliverable it was promoted into, with the level.

  The rules (Brain 2's `_validate_portfolio`):
  - Anyone present creates an opportunity in `ideia`; any other stage is the owner's voice (the owner, or an agent
    relaying him): an agent alone gets `gate_required`, nobody present `forbidden_presence`. Every move
    (`change_status`, `opportunity_status_changed`) and its undo are his voice too, back to `ideia` included, since one
    side of each is a stage only he chooses (#55, D-11). A move to where it already is records nothing. One he
    discarded is not added again under its title by an agent alone, nor given that title by a rename; one he delivered is
    done, and may be.
  - **One like another** (`Opportunity::Duplicable`, P4-19, G-08): `opportunities.add` is refused with `duplicate_suspected`
    and up to five `candidates` when its title scores 0.6 or more (the measure of tasks, over the titles alone) against one
    still open, in any area: every stage but `entregue` and `descartada`. `not_duplicate_of: [codes]` leaves those out, and
    the event, the answer and the history on its page keep the ones of them that are alike, for the others were never in
    question. The very same title counts as alike with no telling word in it too ("1:1"), which the measure of tasks, Brain
    2's, does not see. The owner's form names the one alike, opens it in another tab, and shows a box that says it is another idea. The import and
    the demo record through the model, which judges none.
  - `em-andamento` is reached only by **promotion**, and afterwards again only once it was promoted.
  - `rate` (`opportunity_scored`): an agent's or an unattended run's ICE is a suggestion, shown in pink with its
    reason, until the owner confirms it (`confirm_ice`, or his own `rate`); the owner's is confirmed and keeps no
    reason. The undo of a rating (`unrate`) is the owner's voice when the ICE that stands or the one restored is
    confirmed (#55), and an agent's `rate` over a confirmed ICE is refused (D-11), unless he accepted the proposal of
    those very scores since, until #61 shows it beside his as a suggestion (Q-39). Each axis is a whole number in `Opportunity::Rubric::RANGE`, and the refusal points to the
    rubric.
  - **Promotion** (`promote`, `opportunity_promoted`, Brain 2's `opportunity promote`) creates the node at the level
    the owner chooses: a new goal (its why is the problem), a project under a goal (owned by the owner), or a
    deliverable under a project. The level may be read from the target (a goal means a project, a project a
    deliverable), and nothing else goes alongside. It passes the structural gate, every level writes its `PlanChange`
    (a deliverable's too, as Brain 2 wrote its PLANNING/log.md line), and the opportunity moves to `em-andamento`.
    An opportunity is promoted once; the node then stays in the plan.
    `promotion` works out what it writes first, written nowhere (#60): the node's level, title, why (the first 160
    characters of the problem, a new goal's only) and owner, the node it goes under with its title, status and goal, the
    evidence, and the stage it leaves. The gate's dialog shows all of it and says when the problem is cut, the ticket
    binds it, and `promote` writes it, so a change to any of it while the dialog is open brings the gate back, and a
    change to anything else (the ICE, the suggestion, the evidence) does not.
  - `revise` (area, process, kind, problem, suggestion, gain, hours saved, goal, people) records
    `opportunity_revised`; the title changes only through `rename`, which records `opportunity_renamed` for whatever
    follows it (spec/11 §5.3); `add_evidence` records `opportunity_evidenced`.
  - The process link appears only while `processes` is on (`enhances`): `linked_process` is the process's exported
    fields, or nothing while it is off; a link is set only while it is on, and is kept while it is off.
  - The rubric comes from one source (`Opportunity::Rubric`, Brain 2's `ice_rubric.py`): its PT-BR text is in the
    extension's locale file, and the module gives the levels, the dropdown options, `describe`, the impact hint from
    declared hours, a plain structure and the Markdown tables.
- `DocLink` attaches playbooks and documents (kinds `playbook`, `one-pager`, `planilha`, `artefato`, `apresentacao`,
  `pasta`, `fontes`, `fonte`, `outro`) to a process or an opportunity, held by its code and found through the public
  extension API, so its extension must be on, to unlink as to link. What is certainly the same document on a target is
  linked once, however its ref is written, the newer link taking the other's place and the answer naming what left
  (`replaced`); in doubt both links stay (`DocLink::Ref`). The ref is kept as written, at most 2,000 bytes, with something
  to read in it and no control character. Linking and unlinking record `doc_linked` and `doc_unlinked`, each undone by the other, on the link's own row.
  - A **watched** link, a `playbook` or `one-pager` in Drive, is a `drive-doc` source on Fontes keyed by the document's
    id, so the watchers re-read it when it changes and send it to the knowledge bank (spec/07). What Brain reads is the
    owner's, so watching takes his voice, in person or relayed (#71): `gate_required` for an agent alone,
    `forbidden_presence` for an unattended run, and either may link the document unwatched.
  - A source the link put on Fontes records its own `source_added`, whose `link` names the record, and its own
    `source_removed` when the last link that watched it goes. Only a source that nobody but links ever listed goes: one
    the owner or a door ever put there, one he asked back, and one no event explains stay. The link's undo brings its
    source back on its own row, as it last stood, and an undone unlink keeps the day the document was linked. When the
    owner takes a watched source off Fontes, its links stay and watch nothing, and his undo puts both back, the source
    his from then on.
  - What the owner last said of a document on a record is his word (his ruling of 2026-12-22, #70): an agent alone or an
    unattended run neither changes, unlinks nor links it back, by the command, `events.undo` or a redo, whatever it did
    itself since. A document that may be the one he took off counts as that one, so they ask him. His Brain 2 links and unlinks count
    (`v2_doc_linked`, `v2_doc_unlinked`). Each still changes and undoes what it linked itself. The rule lives in
    `DocLink::OwnerWord` ([ADR-0019](../adr/0019-the-readings-of-sources.md) items 15–20).

### Doors' records

- `Focus::Plan` (`FOCUS-`, the `focus` extension's; [ADR-0032](../adr/0032-the-readings-of-foco.md)): status (`proposto`,
  `substituido`, `retirado`), the first and last day, the zone, `blocks` (each its number, task, start, end, and whether the
  owner moved it), `left_out` (task, minutes and `no_room`, `later` or `taken_out`), `basis` (the tasks, shifts, busy time
  and zone it was worked out from), `digest` (of the blocks) and the plan it replaced. One is `proposto` at a time. Its events
  are `focus_planned`, `focus_rearranged` (the owner's hand) and `focus_withdrawn`, each with its undo, and `focus_sent` and
  `focus_cleared` (P6-02e), the sends he approved, each with its payload, taken back by the other command. A block has no row, and the
  status does not say what is in his calendar.
- `Export` (`PUB-`): kind, formats (each file's digest, and `left_out` for one he had taken away when Auto-sync refreshed the other), destinations, payload digest, status (`aguardando`, `feito`, `falhou`,
  `desfeito`), links, and the replaced earlier version (kept for undo). Its events are `export_exported`, `export_refreshed` (Auto-sync's, P6-04), `export_undone`,
  `export_redone`, `export_failed`, and of its way to Drive `export_drive_asked`, `export_drive_dropped` and `export_drive_approved`
  (these three stand beside the others: neither side stops the other's undo). `destinations.drive` holds only the folder and
  whether he asked; what is on the Doc is read from its runs (`Export::Doc`). The folder's address is in the first, and in the command's JSON answer, and no screen shows it.
  `Preference#change_export_folder` (`preference_export_folder_changed`) is the owner's, in person.
- `BackupRun`.
- ~~`FeedbackItem` (`FB-`)~~: dropped by P-07; the `FB-` sequence stays only so imported Brain 2 codes keep their numbers.
- `OpportunityFolder` holds the Drive folder and the one-pager.

### Autonomy, identity and settings

- `Evidence` has a kind (`tracker_done`, `pr_merged`, `meeting_happened`, `owner_said`), a ref (an original or
  snapshot), a quote and details. See [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md).
  - `Evidence.record(kind:, original:, quote:, details:)` records `evidence_recorded` (a fact; its source defaults to
    the original's code). A kind outside the list is a guess and is refused. `tracker_done` and `meeting_happened`
    need their original (the snapshot, the transcript or notes); `pr_merged` an original, or `pr` or `commit` in the
    details (local git); `owner_said` the owner's voice (an agent alone gets `gate_required`, an unattended run
    `forbidden_presence`) and his words, defaulting to the relayed quote. A recorded signal never changes.
  - A command names the signal its change rests on in its own params (`Evidence::PARAMS`: `signal` and its
    `signal_*` details, P4-09), and `Evidence.recording` records it with the change in one transaction; no command takes
    a recorded signal by its id.
- `Approval` has: approvable (polymorphic), presence, via (`ui`, `cli`, `mcp`), quote, payload digest, the command it
  was given through (P3-04: the catalog command's name, relayed approvals included; none for an approval given outside
  a command, and none on approvals recorded before P3-04) and the nonce of the one-time ticket the owner's gate dialog
  carried (unique, so a ticket approves once, two submits racing included; none when relayed). A ticket approves one
  approvable: a batch accept issues one ticket per item, so each item's Approval has its own nonce.
  - `Approval.grant(approvable, via:, payload:)` records `approval_granted`. The owner approves through his session
    (`via: ui`, no words needed); an agent relaying him through the CLI or MCP (`via: cli | mcp`) carries his literal
    answer, `ok` or `aprovo` in any case and spacing (Brain 2's `gates.ACCEPTED_WORDS`). Any other relayed answer is
    `gate_required`, echoed only up to 40 characters; the surfaces' words (`tui`, `painel`) are no longer an
    approval, since the UI's attestation is the owner's own session (Brain 2's defect #1). An agent alone gets
    `gate_required`; an unattended run and the system `forbidden_presence` (D-10).
  - The payload digest is SHA-256 of the exact content (a String) or of its canonical JSON (keys sorted at every
    depth), as Brain 2 bound the focus plan, the shared report and the feedback text. `Approval.verify(approvable,
    payload:)` returns the approval in force for that exact payload, or `gate_required` ("precisa da aprovação do
    dono", or "vale para outro conteúdo" when the payload changed). One approval per item (D-08).
  - `withdraw` (the inverse of granting; an owner act) records `approval_withdrawn`, and a withdrawn approval no longer
    counts. A withdrawal is final: the owner approves again.
  - **One yes is one act, or one send** (#374). `Approval.active` is the one answer to "may a run still start under it?":
    neither withdrawn nor **spent** (`Approval.spent`). The runner (`Approval.verify`), the undo and Atividade all read it.
    A gate's approval is of the act's event, so it was spent as it was given. A door's is spent once a run under it ended
    `ok`, since "each door run is still approved item by item on its exact payload" (O-07): the same payload goes out again
    only under a new yes. A run that failed, or never answered, spends nothing (its retry needs the approval, spec/06 §2).
    The one that stays is J-05's (P6-06b, `Approval.standing`): of the door itself, by the command `opportunity_drive.sync`, and spent by none of its
    sends. It ends when he takes it back, or when what it rests on changes (`Doors::Folder::StandingYes`, spec/06 §7).
  - **A spent approval is not undone**: withdrawing it would bring nothing back. `Event.undo_states` answers `:irreversible`
    for its event and `Event#undo` refuses it (`validation`) with the reason, in every presence and on every face, an
    approval of before this rule included; the toast of a gated act offers the act's undo without it. A door's approval
    keeps its undo while it is in force, a run under way or failed included, and Atividade says beside it that what already
    left stays out. A door's approval is of the door or its draft, never of the act's event (a test holds that no gated
    command is a door until one does so).
- `Autonomy::Policy` is the one table of [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md): the class × who speaks
  × the evidence gives allowed or the refusal code. Who speaks is `Current.voice`: `owner`, `relay` (an agent with
  the owner's quote), `agent`, `unattended`, `system` or `extension`. An extension acting for itself
  (`Current.acting_extension`, P1-17) speaks as `extension` under the owner's, an agent's or the system's presence, and
  as `unattended` in an Auto-sync run (D-10): it never borrows the owner's, a relay's or the system's voice (R7).

  | Class | owner | relay | agent | unattended | system | extension |
  |---|---|---|---|---|---|---|
  | `fact` (1) | yes | yes | yes | yes | yes | yes |
  | `autonomous` (2) | yes | yes | on a hard signal, else `gate_required` | on a hard signal, else `gate_required` | yes | on a hard signal, else `gate_required` |
  | `owner_act` (3) | yes | yes | `gate_required` | `forbidden_presence` | yes | `gate_required` |
  | `door` (4) | yes | yes | `gate_required` | `forbidden_presence` | `forbidden_presence` | `gate_required` |
  | approving | yes | yes | `gate_required` | `forbidden_presence` | `forbidden_presence` | `gate_required` |

  `track_event` asks it for every declared verb, after the presence and provenance checks, so a refusal records
  nothing. The system keeps the steps P1-04 gave it (a cascade's drop or reopen). Turning an extension on stays open
  to every present voice (spec/11 §5.6), and removing one is an owner act (D-04). The limits of what an agent
  brings in his name (D-14; `Autonomy::Limits`, one switch for each thing, ADR-0003's amendment of 2026-12-31) and the `relay` token scope are checked where the token is read (the command layer).
- **"O que o agente fez sozinho"** (D-03) is `Event.done_alone(on: Current.today)`: the events of an agent alone or an
  unattended run that carry an `evidence_id`, and what a round did outside Brain by what the owner let it do (a verb declared `alone: true`: Foco's
  `focus_removed`, P-11, and `door_setting_folder_made`, J-05), recorded that day in the machine's zone, in order, undone or not
  (`Event#undone?`). Início counts those that `Event.undo_states` does not call undone, as the page does.
- `AccessToken` has: harness, name, presence (`agent` or `unattended`), scopes (`read`, `write`, `relay`; at least
  one), digest, last used, expiry, revoked. Only the SHA-256 digest is stored; the token exists once, on the record that
  issued it. Issuing and revoking record `access_token_issued` and `access_token_revoked` (with the scopes, never the
  token). Revoking is irreversible: the agent gets a new token. The token speaks with its own presence and signs its
  events with its harness's slug, or else its name (F-04, L-02, P4-01).
  - The owner issues a token in person (his session, never a relay): on Configurações › Agentes, or on the "Autorizar"
    page `brain auth login` opens (the flow is in [spec/03](03-api-cli-mcp.md)).
  - The system issues an Auto-sync run its token (`AccessToken.issue_run`): presence `unattended`, `read` and `write`,
    never `relay`, and an expiry at most a few hours ahead, which the run's end may bring forward by revoking it.
  - The database holds `presence` to `agent` or `unattended` (a check constraint), so no other voice can come from a
    token.
- `Device` (a phone he let in: N-14, [ADR-0035](../adr/0035-brain-from-the-phone.md) items 6, 7, 10 and 11; P8-13 made the table, and
  P8-14b its acts) has: status (`pareando`, `autorizado`, `retirado`), name, kind (`iphone`, `android`, `outro`), the digest of the pairing code with
  when it ends and how many tries it had, the digest of the session with when it ends, last used, and taken away. Neither the code nor the session is stored.
  - A pairing is a row too, the one he authorises, so it may have no name or kind yet; its code's digest is there only while it is `pareando`.
    The database holds that, the three statuses, one pairing at a time and one phone for each session.
  - **Its acts**: `start_pairing` (a new code, in place of the one that waited), `let_in` (the event `device_authorized`) and `take_away` (`device_taken_away`, with no undo). The first two are the owner's in person; an agent
    may relay the third. A pairing that waits is no fact yet, so neither it nor a wrong try has an event, and the last use is Brain's own bookkeeping.
  - `rename` (`device_renamed`, with its undo) is his in person too (P8-16): the name is what History says did it. With none given a phone is "iPhone", "Android" or "Celular", and "iPhone 2" when that one is taken.
  - A pairing is authorised or refused by its id and its number together, so an older window touches no newer one; the way going off ends the one that waits.
  - Taking a phone away deletes the session's digest. One that a restore shut keeps its own, so it can still be taken away (ADR-0035's amendment).
  - A phone taken away keeps its row, so `events.device_id` still names it. That column is filled as the event is born, or never.
  - After a restore only a phone that got in in both Brains still does ([ADR-0025](../adr/0025-the-readings-of-the-backup.md) item 25). The row of one
    that got in in the copy alone stays, `retirado`. Any other stays as it came: `autorizado` with a session that had ended, in a copy older than the phone's 30 days, or `pareando`,
    in one that caught it pairing. So `session_ends_at` is always judged with the status.
- `AutoSyncRun` has: token, schedule, steps with results, and status.
- `Harness` has: agent kind, config folder (the agent's own login folder, spec/07 §6; empty means the agent's default
  account), MCP registered, CLI installed, skill installed, hook installed, last seen. A test's result lives in its
  `Run`, and drift is computed when Saúde reads the registration, so neither is a column.
- `Source` (the Fontes screen) has: kind, key, window, enabled, last pull, consecutive failures, last error, and `target`:
  what the agent reads there (a channel, folder, project, mailbox or search), in one line of the owner's words. It is
  apart from the key, which stays the identity, and null when he never said (ADR-0019 items 30 to 34).
- `Repository` (a local git repository) has a path and the last commit seen.
- `Run` (live job, E-12, P3-06) has: kind, status (`na-fila`, `rodando`, `falhou`, `concluido`, `cancelado`), attempts,
  the resumable action (`arguments`, which with the kind is all a job needs to take the run up again), the voice of
  whoever started it (presence, actor kind and name, quote), and when it finished. Its steps are `run_steps` rows, one
  per step in order (position and key unique in the run): key, label, state (`a-fazer`, `rodando`, `feito`, `falhou`),
  message, started and finished times.
- Settings:
  - `Profile` is the curated "sobre você" text plus name, role and e-mail, and the one change an agent proposes to it
    (`proposal`: the fields it changes, with its provenance), which waits for the owner to apply or discard it (C-10);
  - `Shift` is an ISO weekday (1 = Monday … 7 = Sunday), a start and an end as wall-clock `HH:MM`, with several per
    day allowed (B-14); a shift that ends before it starts runs past midnight;
  - `MemorySetup` holds the mode, the providers per slot, the models per operation, the consent, and whether the
    owner turned the mental models on (`mental_models`, full mode only, P5-07);
  - `DoorSetting` holds each door's switch and its destinations;
  - `Preference` holds the theme, export defaults and similar, developer mode (N-06): off by default, turned on
    only with the owner's typed "ok" ([`11`](11-extensions.md) §8), and the number keys the owner set on Atalhos
    (`number_keys`: a page's key to its number, or to none for a key he cleared; O-09), whether the keys of one letter
    act (`export_defaults["letter_keys"]`, there only while they are off; WCAG 2.1.4, P10-02c), the
    switches of Limites dos agentes he has another way than they start (`export_defaults["agent_limits"]`, D-14, P4-16), and Auto-sync's settings as he
    sets them on Rotina (`auto_sync`: whether the routine runs by itself, whether it catches up once after the machine
    slept, and its times; spec/07 §5, P4-11a; empty until he sets one). A page an extension registers keeps its entry
    while the extension is off, so the key never moves.

  The time zone is the machine's current one, read on boot and on every request, and never stored as a setting
  (B-14).
- `Credential` holds encrypted secrets ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)): a unique key
  (`llm`, `github`…) and `encrypts :value`. The value never leaves through `as_json`, `inspect` or the logs
  (`filter_attributes`, and `credential.value` in `filter_parameters`). Development and test checkouts use fixed
  keys that protect nothing real; an installed instance reads its own from its credentials.
- `EgressEntry` is the egress register ([`01`](01-architecture.md) §7): purpose, host, classification (`local`,
  `remote`), allowed, bytes out, payload class (`none`, `metadata`, `owner_text`) and when. It never holds the
  content, and a row never changes once written.

### Brain 2's index views (P4-04a)

Brain 2 answered `brain_query`'s SQL from its derived index (`FRESH/_index/brain.sqlite`). Brain holds the same facts
in its own tables, and keeps Brain 2's SQL reads alive with views named after its index tables, created by their
migration and carried in `db/schema.rb`:

| View (Brain 2's table) | Reads | Notes |
|---|---|---|
| `actions` | `tasks` | the owner's slug, the closed day (a closure, or the drop's event), the last activity, and Brain 2's `is_open`, `is_overdue` and `is_blocked`; `is_overdue` is read-time (a view cannot hold a day), while `Brain2::Index` binds the machine's day as Brain 2's queries did |
| `deliveries` | `wins` | whatever the win cites, by its code |
| `aliases` | `person_aliases` | `alias_fold` → the person's slug; Brain 2 also held each person's own folded name, which Brain folds against `people` in the tool |
| `planning` | `goals`, `projects`, `deliverables` | one row per node, with the progress by weight of the deliverables not cancelled |
| `processes` | `processes_processes` | Brain 2's `hours_month` from the runs a month, and the rest as `data` JSON |
| `opportunities` | `opportunities_opportunities` | the ICE the scores make, and `data` JSON |
| `edges` | `deciders`, `involvements`, `task_blocks`, `wins`, `decisions`, `artifact_people`, `artifacts` | Brain 2's relations, from the tables Brain holds them in; an artifact is named by its original's code |

The dumper initializer that writes them into `db/schema.rb` strips Rails' query tag (`/*application='Brain'*/`,
which SQLite stores inside a view's SQL wherever the statement that created it carried one), so the file stays
byte-identical across migrations and schema loads.

Brain 2's other index tables keep no view: `decisions`, `people`, `artifacts`, `proposals`, `questions` and `events`
are Brain's own tables (a SQLite view never shadows one), and answer through `Brain2::Index`'s own queries, in Brain
2's shapes; `meta`, `fts` and `fts_docs` were the derived search index (Brain searches with `Search::Query`), and
`feedbacks` has no Brain records — the importer keeps them as history events.

## 5. Search

An SQLite FTS5 index covers codes, titles, bodies, extracted text and people. It folds accents and follows Brain
2's ranking.

Use what Fizzy uses before writing anything custom. Fizzy runs the `rails-active_search` gem (`~> 0.1.0`) with its
`sqlite` adapter as one FTS5 index:

- the index schema and adapter registration live in `config/search.rb`;
- models join with `has_search`;
- every read and write goes through `ActiveSearch.index(:searchable)`, never straight to the search table.

Fizzy's FTS5 table uses `tokenize='porter'`, which stems English. Portuguese needs accent folding
(`unicode61 remove_diacritics 2`). P1-12 verified that the adapter accepts the tokenizer setting: the migration
passes it as the FTS5 table's last argument, as the gem's README does for `porter`, and `db/schema.rb` keeps it in
its `create_virtual_table` line. No workaround was needed, so there is no ADR. Level 2, not 1, folds letters with
two diacritics too (`ộ` → `o`).

What P1-12 built (Brain 2's `search.py` and `index.py`):

- **Written again** whole after a restore (`Search.rebuild`, [`06`](06-doors.md) §6).
- **What is saved can be found** (issue #112). An entry is written after its record's commit, and one that fails never fails
  the command, so a full disk or a kill may leave a record out. `Search.repair`, once a day and from Saúde, is the same
  rebuild over the records whose entry is missing or differs from what they say now, and takes out those of records that are
  gone. It compares the texts, as no entry keeps a mark of when it was written (half a second for a thousand tasks, with no
  lock; a transaction ends at a hundred records or 2 MB of text). Its kinds are the Core's and those of the extensions that are
  on whose record type includes `Searchable`, read from the registry.
  - A record the index refuses is left with no entry, counted and named by its code; the others are written. A NUL, or bytes
    that are no text, are a space in the index alone.
  - A kind whose own table SQLite cannot read is left out, and the others are written.
  - What is missing of the search's tables is made again (`Search::Table`). A damaged page of the file is beyond Brain: the
    fix says so, and that the way out is a backup.
- **A text that takes another record's words** (`search_names_from`: a task's owner, a decision's deciders) is written again
  when that person is renamed, merged or unmerged, by `Search::NamesJob`, after the command's commit and in batches.
- **Whether it does** is `Search::Standing`, the one other reader of the search's tables, and a real search. It is exact for
  records with no entry and for people's names, and for other old texts over the 200 newest records of the last week.
- **Nothing found is never said alone when it may be Brain's fault** (`Search::Query#doubt`): ⌘K and `brain_search` say how
  many records are out, or that Brain could not tell. A search that failed says that, and never "não consta".
- **The index.** `search_records` holds each document's key (`searchable_type`, `searchable_id`), and
  `search_records_fts` holds its text in three fields: `code`, `title` and `content`.
- **The searchable models.** Each one includes `Searchable` (`has_search index: :searchable, async: false`) and builds its document
  in `search_document`. The index is written inline, after the commit of the domain method that saved the record. An
  index that fails then (a full disk) is logged and never fails the change; the record is found once it is next saved.

  | Model | code | title | content |
  |---|---|---|---|
  | `Task` | its code | title | the owner's name, the closure's how and outcome, origin |
  | `Decision` | its code | title | the deciders' names, context, rationale |
  | `Win` | its code | title | result, evidence, impact |
  | `Person` | the slug | name | aliases, role, relation, e-mail (an alias added or removed reindexes the person) |
  | `Original` | its code | the file name | the extracted text |
  | `Artifact` | its original's code (one document, E-17) | title | summary |

  The plan nodes and the portfolio join the index when P1-13 and P1-14 bring them.
- **The query** (`Search::Query`):
  - The text is folded like a name (`Folding`), one term per word, and one-letter words are dropped.
  - A word that is any accepted form of a code (`A-0146`, `task-146`) is searched as the current code, the form
    the index holds. Legacy codes are never stored (C-04).
  - The adapter quotes anything that is not a plain word, so FTS5 syntax is read as text.
  - Every term must match. When that finds nothing and there are several terms, each term is searched alone (three
    times the limit each) and the results are merged, best first, and marked partial (Brain 2's `match: "parcial"`).
  - The ranking is Brain 2's: bm25 with the title weighed three times the code and the content
    (`Search::RANKING`, passed to FTS5 per query as `rank MATCH`). The limit is 20 by default.
- **Not built yet.** Brain 2 also matched the last term as a prefix (`forn` → `forno`). The adapter quotes `*` as
  text, so a prefix is not matched. The 50-query comparison with Brain 2's results (P1-20) decides whether it is
  needed. `Search::Query` is the hook that comparison calls.

## 6. What the model never accepts as input

The model computes these and never takes them as input: progress, health, lateness, effective status, blocked,
ICE score, hours per month, the focus schedule, codes, sequences, and `created_at` of events. A request that sends
any of them is a `usage` error (F-06). The tool schemas leave them out.

## 7. Models owned by extensions (N-02)

The models above stay as specified. Those in this table live in their extension's engine, and their code prefixes are
registered by it ([`11`](11-extensions.md) §3). The rest are Core.

| Extension | Models | Codes |
|---|---|---|
| `processes` | `Process` | `PROC-` |
| `opportunities` | `Opportunity`, `Opportunity::Rubric` | `OPP-` |
| `opportunity_drive` | none: a folder's state is worked out from the door's runs (`Doors::Folder::Standing`, P6-06a), and so is a one-pager's (`Doors::OnePager::Standing`, P6-06c) | — |
| `focus` | `Focus::Plan` | `FOCUS-` (the extension registers it since P6-02b; the legacy `F-` resolves while it is on) |
| `git_repos` | `Repository` | — |
| `reports` | `ExtensionRecord` of the type `report`, since it is a declarative extension (P7-02); the `week` and `recap` kinds of `Narrative` (the brief stays Core) are written while it is on, and are on its reports (P7-02b) | `REL-` |

`Area` and `DocLink` stay in the Core, because more than one extension uses them (N-01). `MemorySetup` stays in the
Core too, because the Core's router and `Outbound::Policy` read it; `hindsight` sets it up through Core commands.

The Core adds these models:

- `Extension`: name, kind (`official`, `declarative`, `native_local`), source, version, pinned commit and content
  digest, enabled, the saved state used across updates, and the last error.
- `ExtensionRecord`: a declarative extension's record, in the one table `extension_records` that every declarative
  extension shares. It has the extension (its name, with no foreign key: the records stay when the extension is
  removed, [`11`](11-extensions.md) §5), the record type, a code from the extension's prefix, a schema version, a JSON
  document validated against the schema, with its links to other records by code inside it, and the state, for a type
  with a state machine. It records events like any model. Its events are `extension_record_created`, `extension_record_revised`,
  `extension_record_moved` (a move of its state), `extension_record_settled` (a move that is the owner's) and
  `extension_record_removed` (the undo of a create). It is the owner's whatever becomes of its package: with the extension off,
  updated, broken or gone it is kept and read as it was written ([`11`](11-extensions.md) §7, `schema_version`).
- `Conversation` and `ConversationTurn` (P-08, P5-05): the /ask sessions, in the tables `conversations` and
  `conversation_turns`. spec/05 §4 and the P5-05 row are their spec: the owner reopens, renames and deletes a
  session; an agent may only continue one (P-15); events about a conversation carry no question or answer text.
  - `conversations`: the title and the one a rename replaced (`previous_title`, so the rename's Desfazer can put it
    back: the title is often the first question, so it never goes in an event), who opened it (`presence`, `actor_kind`, `actor_name`: the agent's mark in the owner's
    list), `last_asked_at` (the list's order) and `discarded_at`, set while a deletion's Desfazer lasts; after it the
    rows are deleted for good, the turns with them (P-14).
  - `conversation_turns`: the conversation (a foreign key that cascades on delete), the `position` (from 1, unique per
    conversation), the `question`, the `answer` (JSON: each part with its leg, label and source code, or "Não consta")
    and who asked it, since an agent may continue the owner's conversation and the owner an agent's.

## 8. Queries (P1-18)

What each screen counts and lists is a plain Ruby object in `app/models` (E-08, E-20, K-01, K-02, K-03), shaped like
`ReviewQueue`. Each takes the day from `Current.today`, reads the same for every presence, and materialises its
result, so the view never queries. Rows are `Data` objects keyed by Brain 2's names (`model.ModelBuilder.build`,
`render.view_model`, `linked.collect`, the panel's `core.js`); `to_h` gives the keys the live-oracle test
(`test/import/view_model_oracle_test.rb`) compares with Brain 2's view model. Where Brain 3 differs on purpose, the
difference is listed, with its reason, in `test/import/allowed_differences.yml`; P1-20 compares the values.

| Query | Screen | What it answers, and its keys |
|---|---|---|
| `Cockpit` | Início | `numbers` (`mine_open`, the owner's open tasks but the parked ones, as `?filtro=abertas` shows them, Q-35, while `mine_no_due`, `mine_no_effort` and `mine_blocked` of `brain_overview` still count those; `mine_overdue`; `waiting_open`, the open waiting list, whoever owns it) · `needs_you`, the review queue's top 5, the first `expanded` · `agenda` from the late through today + 7 (`date kind id title project overdue_days status`; kinds `ação`, `entregável`) · `recent_wins`, the 7 newest wins and deliverables done in the last 30 days · `goals` (`id title horizon pct health health_label health_reason next`) · `brief`, today's brief |
| `Task::Board` | Tarefas | `columns` `depois aberta fazendo aguardando fechada` (done: 14 days), sorted by due date, `alta` first on the same day · `kpis`, Brain 2's eight (`abertas atrasadas vencem fazendo bloqueadas depois outros feitas`), each counted by `hit?`, the predicate its filter uses · `filters`, the chosen KPIs, which add up (P-29) · `waiting` with `aging_days`, oldest first · `watching`. A card: `id title owner list status open parked blocked due due_in overdue_days aging_days priority project closed` |
| `PlanningTree` | Planejamento | `goals` → `projects` → `deliverables` in code order, with `progress`, `declared`, `health`, `late`, `next_due`, `last_activity` and each deliverable's `file_count` · `outside_plan`, the owner's open tasks in no project (E-08). It asks the database as much for one project as for a hundred (`Project::Movement`) |
| `Goal::Page` | Goal | Brain 2's goal keys (`health health_label health_from health_reason last_activity`…), its `projects`, and `plan_history`, oldest first |
| `Project::Page` | Projeto | `deliverables` (`overdue_days due_in`), `decisions`, `actions` (`mine waiting watching`, then the last 15 `closed`), `people` with their `roles` and `count`, the first 20 `artifacts`, `timeline`, `last_activity`, `health`, `next_due` |
| `People`, `Person::Page` | Pessoas, Pessoa | per person `owes_me` (every open task they own, the watched ones included), `i_owe`, `decisions`, up to 25 `artifacts`, `projects`, `last_interaction` (the latest meeting, or else document), `mentions`; sorted by (last interaction, mentions), newest first. The page adds the lines with their age |
| `Decision::Log` | Decisões | by (date, code), newest first; a superseded row carries `superseded_by`, its successor `supersedes` |
| `Win::Weeks` | Conquistas | 8 ISO `weeks`, newest first, labelled `semana 48 · 23/11–29/11`, each with `deliveries deliverables closed decisions` · `last_30d` · `closed_30d` |
| `Timeline` | Linha do tempo | `past`, the last 90 days, newest first (`date kind id title project who`), whose `kind` is the word a program is served, as Brain 2 said it (`ação fechada`, `entrega`), while the page prints its own (`timelines.show.badges`) · `future`, due within 45 days, the late included (`… overdue`) · `back` · `ahead` |
| `LinkedFiles` | a node's files | one row per document (`id name kind date filename ext deliverable projects tabs`, Resumo · Original); a deliverable sees only its own, a project all of its own, a goal its projects' (L-05) |

The portfolio's queries live in its extensions and use the public API only ([`11`](11-extensions.md) §5):

| Query | Screen | What it answers |
|---|---|---|
| `Opportunities::Portfolio` | Portfólio › Visão geral | `overview` (`opportunities prioritized gain_hours`, plus `processes hours_per_month` while `processes` is on) · `funnel` in Brain 2's stage order · `by_area` · `by_goal` (`""` for none yet) · `by_process` (`""` for none) · `gain_hours_by_area` (the dropped left out) · `ranking` by ICE, the closed and unscored left out |
| `Opportunities::Overview` | Portfólio › Visão geral | the screen over `Portfolio`: `numbers`, `funnel` (the seven stages of the flow) and `laterals`, `by_process` (while `processes` is on), `by_area` (every area), `by_goal` (then those aiming at none), each with the path it opens |
| `Opportunities::Board` | Portfólio › Oportunidades | `columns` (the seven stages, one `marked` by `?etapa=`), `laterals` (em-espera and descartada with the reason of their last move, from the events), filtered by `?area=` |
| `Opportunities::Matrix` | Portfólio › Matriz | `quadrants` (`ganho rápido`, `aposta`, `preencher depois`, `evitar`; 3 or more is high), the highest ICE first · `rubric` · `rows` (the 5 × 5 plane of open scored opportunities, impact 5 to 1 by ease 1 to 5) · `unscored` · `selected` (by code, else the first whose ICE waits for the owner) |
| `Opportunities::Map` | Portfólio › Mapa | `areas` → `opportunities` → their goal; the `processes` layer only while that extension is on |
| `Opportunities::AreaCards` | Portfólio › Áreas | `cards`: every area with its active processes (while `processes` is on) and its opportunities |
| `Opportunities::Opportunity::Page` | an opportunity's page | its area, people, goal, process (while `processes` is on), `axes` against the rubric, `quadrant`, `promoted_into`, the lateral `reason` and its `history` from the events |
| `Processes::Overview` | Processos, Áreas | `by_area` (`area processes hours_per_month`) and the total, active processes only |
| `Processes::ProcessesPage`, `Processes::Process::Page` | Portfólio › Processos, a process's page | the active processes by hours a month, the most first, and the chosen one; a process's people by name, its executors' count and its `history` |

The extensions read another extension's records through `Brain::Extensions.records("processes.process")` (its exported
fields, empty while it is off) and the areas through `Brain::Extensions::Areas.all`.
