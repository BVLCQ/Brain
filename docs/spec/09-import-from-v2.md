# 09 — Importing a Brain 2 instance, and the switch

SQLite is the truth in Brain 3 (C-01), so a Brain 2 instance is **imported once**. It is not adopted in place,
and the two apps never share data (C-07, C-08). The Brain 2 folder is never modified. It remains a valid Brain 2
instance and is the archive (and the way back) after the switch.

The importer is the official `brain2_import` extension (N-02). Before importing the records of an extension
(`processes`, `opportunities`, `opportunity_drive`, `focus`, `git_repos` and the source kinds), it turns that extension
on, then writes through the extension's import entry ([`11`](11-extensions.md) §3) with `actor_kind: import`. The
dispatcher is `Brain::Extensions.import(name, records, by: "brain2_import")` ([`11`](11-extensions.md) §4). The Core's
own records go through `Brain::Extensions::CoreImport`, the Core's import entry, which writes only into a fresh
database (C-08). The whole instance is read before anything is written, and everything is written in one
transaction: the Core's records, then each extension's (`processes`, then `opportunities`), then the doc links that
name them, then every Brain 2 event as history. The switch (§4) is offered only on a 3.0 that ships the whole of N-08.

**In the app (P9-01).** The page is Configurações › Instância › Importar do Brain 2, reached from Instância and from Boas-vindas,
and there only while `brain2_import` is on; it is the owner's in person alone, and no command. He types the folder: Brain neither
searches for one nor suggests one. The button looks at it, writes nothing, and opens a gate with what is there: the version, the
events, goals, documents and sources in counts, the extensions that come on, and what stays out with its reason: of the plan,
the config and the events too, each kind with its count and its first five names. His yes binds a
fingerprint of the folder (each part's path, size, times and file number), so another state of it asks again; the job takes it
again before it writes and before it commits.

- **Read only.** Nothing is written in his folder, not even a lock. Its five parts are followed through a link only while it stays
  inside; a link among the documents is left out. An import never opens `config/.env`.
- **His own marks first.** A box he ticked in `FRESH/todo.md`, or a `status` he changed on a sheet of `FRESH/records/`, that Brain 2 has
  not taken into its history does not come. They are told apart by `FRESH/.render-state.json` and the ledger, and the gate names them and
  says to open Brain 2 first; where they cannot be told apart, it says so.
- **Refused, in words:** a folder that is not a Brain 2 or has no history, a line that does not read (with its number), an event that
  makes a record and does not say which, one written as Brain 2 writes none (its data are no object, a linked document has no address, a
  code that numbers a record or a plan node has ten digits or more, after which no other could be numbered; `Ledger#refuse_unfit`; the id of a person, an area, a document or a run is none, however it reads, and numbers nothing), a part that
  leads outside, cannot be read, is no file or has invalid text (named, never quoted), no room on the disk, and, in a Brain that was not installed on this computer, one that already has a record of any kind (never a mix, C-08;
  an installed one replaces, below). A newer Brain 2 is said, and what this Brain does not know is kept as history.
- **One at a time,** and never beside a backup, a restore, an update, a send to Drive or an Auto-sync round, both ways round.
- **All or nothing.** The records, the events and the report are one transaction (Brain 2's own numbers for the goals come after it, §3). The files are named in a journal before they are
  copied, and the ones a crash leaves go when a worker starts or the import is taken up again, which begins it anew.

**Into a Brain that has records (P9-01c).** Nothing is mixed: the imported Brain takes the place of this one, whole, and this one is kept.
It is the restore of [`06`](06-doors.md) §6 with another origin (`Backup::Restore::FromImport`, ADR-0025 item 31), so an installed Brain
alone can do it; a checkout says so and refuses. An import again is the same act.

- **The gate** ("Trocar pelo importado") says that everything here is replaced and how much there is, how to go back, that what is written here
  meanwhile stays in the kept Brain, what was found in the folder, and of each thing that is no record whether it stays, comes or goes: the
  copies' folder and schedule, the memory's settings and keys, the sign-in and the packages stay (the copies' day and number are Brain 2's where he never set them); Auto-sync, the doors and the extensions
  that nothing imported needs go off, by name; the agents are connected again; the other keys, the theme, the shortcuts and whatever else he set here are only in the kept Brain. A sentence is
  there only when there is such a thing.
- **A source reads what it read in Brain 2,** never what the one of the same name reads here. It comes off when it is off here, or on here for another target, and the gate names it.
- **The job:** a copy; then a process of its own makes the empty databases in a folder beside and imports there, while this Brain goes on; then the
  switch. The import's page follows it through the restart, and its report offers "Voltar para a anterior".
- **When it stops,** this Brain never stopped, and the page, Backup and Saúde say why, in the importer's words. At any moment there is one
  whole Brain in place.
- **Memory** says nothing of the server's, from the first start on, until what the other Brain handed it was replaced or forgotten ([`05`](05-memory.md) §3).

## 1. What is read

| Brain 2 part | Path (inside the Brain 2 checkout) | Becomes |
|---|---|---|
| Ledger | `vault/PROCESSED/_ledger/events.jsonl` | the models ([`02`](02-domain-model.md)), plus every event imported as history (`v2_<type>`, the original envelope in `particulars.v2`) |
| Planning | `vault/PLANNING/goals.md`, `log.md` | `Goal` / `Project` / `Deliverable`, `PlanChange` history. What Brain 2's parser passes over (a project outside a goal, a deliverable outside a project, a line or a detail it does not know) is left out and named |
| Profile | `vault/PROFILE/` | `Profile` (the curated text: the `.md` files at its top; any other file there is left out and named) |
| Originals | `vault/RAW/**` (by year, month and type) | `Original` records with files **copied** into Active Storage ([ADR-0006](../adr/0006-originals-in-active-storage.md); symlinks skipped; still under Active Storage's random keys until the importer writes the `<AAAA>/<MM>/<kind>/` keys of the ADR's Amendment §4, so run `bin/rails originals:move_to_folders` after an import); kind from the type folder; capture date from the path, at noon of the month's first day in the machine's zone (B-14), and every day read back from it is read in that zone |
| Artifacts | `vault/PROCESSED/<year>/<month>/*.md` | `Artifact` records linked to their originals (through `artifact.added.raw`); an artifact with no day of its own takes its original's capture day. **The text of the file does not come:** the ledger has its title and summary alone, and Brain 3's artifact has no body. It is the agent's own writing and no rendering (Brain 2's `AGENTS.md`), so the gate and the report name each one |
| Notes and narratives | `vault/FRESH/notes/` | **not imported**: no event names them. The gate counts them and the report names each one |
| Anything else in `vault/` and `config/` | | **not imported**, and named: `vault/reports/`, a loose file, another file under `config/`. Outside those two folders the import looks at nothing, and the report says so |
| Config | `config/brain.toml`, `config/watch.toml` | settings models: profile and owner, work hours → **shifts** (B-14; a lunch break splits the day in two), sources → `Source` (`enabled` is read as Brain 2's `watch.is_enabled`: a TOML boolean as it is; a string is on only when it says so, so `no`/`off`/`disabled`/`false` and anything unknown are `false`; no `enabled` is on; a window Brain cannot read becomes `1d`, and the report says so; the fields that say what is read become one line, `target`, and the report names each field that did not come; the source comes switched off when one of them may have narrowed what is read, ADR-0019 item 34). The hour of the daily run is a time of Auto-sync's, the day and the number of the copies are Backup's, and the folder of the opportunities waits in its door for P6-06: each only where he has chosen nothing here, and **none of them turns anything on**. A door, and the memory's mode and providers, never come. Every other key is left out and named (`brain.toml: memory.engine`), never its value, with what he can do about it ([checklist](../plan/checklists/P9-02.md)) |
| Secrets | `config/.env` | **not by the import**. Its names are listed, and the keys of the memory stored encrypted, when he asks for it on the import's page (below) |

**The keys (P9-02).** Once this Brain has something in it, the import's page has a part for the keys of Brain 2, before or after an
import and without importing anything again. One press reads `config/.env` and opens a gate that says of each name whether it comes and
why not; his yes stores the ones that come where Memória keeps them (`MemorySetup#configure`). With none to bring there is no gate, and the page
lists the names.

- **It is the owner's in person**, and no command: an agent, a relay and an unattended run can neither read the names nor bring a key.
- **Only names leave the reader** (`Brain2Import::Keys`): those Brain knows, which are the memory's
  variables that Brain 2 wrote, Google's and GitHub's. Any other name may be a value, so it is counted and not shown; so is a line
  that does not parse. When the last line of a name does not parse, the name has no value, never the one before; a blank value is no key. A value is
  read inside the act, and is in no page, log, event, run, flash or message.
- **What comes** is a key of the LLM, the embeddings or the reranker whose provider in Brain 2 (`[memory]`) is the slot's here; or one of a
  slot that today's mode does not run and whose provider he has not chosen, and then the provider comes with it, as his choice (P-10): the gate says what would
  leave, and to where, once he turns on a mode that uses it. An address of his own follows Memória's rule.
- **A key comes only when his two files say the same provider.** The reader compares `HINDSIGHT_API_*_PROVIDER` and `*_BASE_URL` of
  `config/.env` with the wire and the hosts of the provider `brain.toml` names, and answers yes or no, never what they say. Where they
  differ, or one of those lines does not read, the key does not come: it would go to another vendor. With none of those lines
  `brain.toml` decides, and the gate says that it alone says whose the key is.
- **What does not** is named with why: a slot that has a key here (never written over), a provider that would start sending, one `brain.toml`
  does not name, one this Brain does not offer, an address of his own that does not come (the LLM's), Google's (ADR-0007), and what this Brain has no
  use for. What it does not know is counted. The hosted decider's never comes, since it takes his typed "ok".
- **His yes binds** the names, what becomes of each, and the state of the file and of `brain.toml`; any change asks again. There is no
  Desfazer, and the gate says so: Brain never gives a stored key back.
- **His file stays as it is**, and the gate says that the keys in it are still in the clear.

The following are **not** imported:

- `FRESH/` views, the dashboard HTML and the `FRESH/_index` search index (all derived; his marks on them that Brain 2 has not taken in are named);
- `vault/logs/`, lock files and the `*.example` files of `config/` (Brain 2's own);
- service units and Brain 2's memory bank. The memory is rebuilt (H-02, [`05`](05-memory.md) §2).

## 2. Rules carried from the Brain 2 ledger

The importer **ports Brain 2's fold rules once**. The oracle is Brain 2's `state.py` and `planning.py` at a pinned
commit; the inventory is [`reference/v2/v2-inventory/01-ledger-core.md`](../reference/v2/v2-inventory/01-ledger-core.md).

- Parse by splitting on `\n` only. Strings may contain U+2028, U+2029, U+0085 and U+000C.
- Every one of the 67 event types has a mapping, listed in [`reference/v2/A-event-types.md`](../reference/v2/A-event-types.md).
- **Unknown top-level keys are dropped**, and the gate and the report name each one. **Unknown `data` keys are kept** in
  `particulars.v2`. This Brain 2 behaviour is documented and pinned by a test (L-20).
- **A value that does not read is never another value** (`Brain2::Value`). It reads by Brain 2's own rules (`2h` is 120 minutes,
  `util.parse_duration`), or the field stays blank and the report names the record and the field. Where a column needs a value: a date is
  the day Brain 2 recorded the event (`ts`), or the day of the import when that does not read either; an area with no name has its slug; a
  plan change with no reason has its own text; a progress that is no number from 0 to 100 is not declared at all. A number past a
  million million is none, nor is a weight of ten digits.
- **What was written beside a field is read on a page.** The note of an `action.*` event is a `TaskNote`, with its author (`by`), its day (the
  time of the import when that does not read, never one to come) and its place among the others, and the task's page says both; its provenance stays with its event. A task's timeline and an opportunity's history show what each `v2_*` event
  says in words (note, reason, how it closed, why it has no date), and a change of the plan its evidence. What has no page is named: why
  two people were merged and what only the older record said, the evidence of a deliverable's state, and his yes written on a promotion. A
  text replaced later and a declaration of progress that another followed are in the history alone, as in Brain 2, and the report says so
  beside its headline, with how many declarations. `test/integration/import_words_test.rb` looks for each word on its page.
- **What stops the import is named by its code and field**, never by what is written there: an unknown person, area, list, priority, status
  or kind, and two open questions that ask the same. An agent reads a run's messages.
- **A type of event that becomes no record** (`"history"` in `Brain2Import::Ledger::TYPES`) is named by its kind, with its count, in the
  gate and in the report. A test takes each type out of a whole ledger and sees whether a record changes.
- Legacy IDs (`A-0146`, `G1`, `P3`, `P3.2`, …) are translated. Each sequence is seeded at Brain 2's maximum plus
  one (C-04).
- `message.*` (MSG) events are kept as history only. There is no messages feature (J-02).
- `ids.migrated` and other meta events are kept as history.
- If a line cannot be read, the **whole import stops**, reporting the line number. There is no partial import.

## 3. The check report (C-07)

Before anything is switched, the import runs into a **fresh** database as a live job and shows a report the owner
can recognise:

- events by type: Brain 2 count against imported count;
- open items: tasks by list and status, late tasks, open proposals and questions;
- goals with their progress and health, computed by Brain 3 beside Brain 2's own numbers when Brain 2's Python is
  available;
- codes: highest per prefix, legacy forms found, conflicts (none expected);
- records by kind: **every** kind an import writes, the extensions' and the links between records too, what the folder holds against what is here. The Core counts
  both sides again from the ledger, the plan and the config (`Brain2::Tally`); an importer is never asked. Tests walk the registry's
  importers, the ledger's event types and the tables an import wrote, so a kind that is not compared fails;
- what changed or stayed out, by its rule and by name: of the plan, the config, and what a record cites that Brain 2 does not have;
- files: originals copied, skipped (too large, with the limit shown) and missing.

The owner puts Brain 2 away on the strength of this report, so nothing of the folder is left out without the gate and the report
naming it. The gate and the report also say that an import has no Desfazer and that another one takes the place of the whole Brain, which is kept (or, in a checkout,
needs an empty one).

In the app the report is kept on the import's own run and stays readable while the extension is on. One sentence says whether it
matches. "Tudo bate" is said only when every event, record, link, open item and file does, no code was used twice, and nothing of his was
left out or changed; with something, it is "Os registros batem; N coisas ficaram de fora ou mudaram", and not green. What Brain 2 did by
itself (its runs, what it fetched, its screens) is named and not counted. The tables are folded under
it, one that differs open and marked, and every list of what stayed out adds up to what was found: found = copied + the same as
another + left out, each with its reason.

**The goals, beside Brain 2's own numbers (P9-01d, Q-111).** Once the records are in, a last step of the job asks Brain 2's own program for
each goal's progress and health. Equal numbers say "ok"; different ones are marked, and make the import one that does not match.

- It runs on a **temporary copy**, never on his folder: the program, the history, the plan and `config/brain.toml`, in
  `tmp/brain2-copies/` of Brain's data folder, his alone (0700) and in no backup. Neither his documents nor `config/.env` is copied.
- It is started as `python3 -I -B`, in the copy, on the day Brain counted its own numbers, with nothing of Brain's in its environment, for
  two minutes and one megabyte of answer at the most. What it prints itself goes nowhere.
- **Two layers keep it in the copy,** and the test tries each without the other (`test/models/brain2/program_lock_test.rb`):
  1. **The system's own lock,** which holds whatever the program calls, a library in C included.
     - **macOS:** `sandbox-exec`. It writes in the copy alone (and `/dev/null`), and nothing outside changes: no content, name, mode or
       time. No network, no other process or program, no signal, and no asking a service of the system to act for it.
     - **Linux:** Landlock and a seccomp filter, taken by the script before any of Brain 2's code is loaded. The first allows writing,
       making, renaming and removing in the copy alone; the second refuses the network, processes, programs and signals, and every change
       of a mode, an owner, a time or an attribute, in the copy too. It needs a kernel with Landlock (5.13 on, and turned on), on x86-64
       or ARM64.
     - **Neither:** the script tries the lock before it loads anything. When a file beside the copy can be made, or the system has no
       lock, nothing of Brain 2 runs, and the report says that and why.
  2. **A guard in Python,** which refuses the same by the calls Python announces, and by the ones it does not that are known: a name told
     from an open folder (`dir_fd`), `ATTACH`, a pipe or a node, a program started with descriptors. A library in C is past it.

  Neither stops it from reading what his account can read; nothing it reads can leave, but for the answer, which holds codes and numbers.
- **His folder is looked at again after it ran:** the names, sizes, times and modes of his documents, the history, the plan, the
  configuration, `brainlib/` and `config/.env`, which is not opened. "A pasta não foi alterada" is said only when they are the same. When
  they are not, whoever changed them, the report's first sentence says so, in red, and the copy stays. What Brain 2 writes for itself
  (logs, locks, its screens) and what the system hides there may change meanwhile, since his may be running.
- **With no numbers the import ends well all the same,** and the report says why: no Python from 3.11 to 3.14, a folder with only the data,
  a system that cannot hold the program, an error, too long, an answer Brain does not understand, a folder that changed meanwhile, a
  full disk. The first sentence then says that the goals were not compared, and is never "Tudo bate" nor green.
- **The copy goes as soon as the import matches,** which is what the first sentence says, with something left out or not. When it does
  not match it stays, and the report says where it is, with one button that deletes it: his act, on record, with no way back. One a cut left goes within minutes, or at the next start, and so does
  the kept one when the extension is turned off, since the page that offers it is gone. A program that outlived its time keeps its copy
  locked until it ends. A link in place of the folder of the copies is never followed.

The report never leaves the machine and never goes into the repository. `bin/rails import:check <folder>` imports
into a fresh SQLite database with its own file store, in a folder of its own under `BRAIN_IMPORT_CHECK_DIR` (or the
system's temporary folder), prints the report and writes it there as `relatorio.md`; a folder inside the repository is
refused. The owner can re-run the import, which
replaces the imported database and keeps the one before, until it matches. Only then is "Usar o Brain 3" offered.

## 4. The switch

"Usar o Brain 3" is one confirmed live job, on the third tab of Importar do Brain 2, offered in an installed Brain once a check report matches
(anything left out is named and does not stop it; records that differ, or a folder that changed under the comparison, do). It is built in four parts
([checklist](../plan/checklists/P9-03.md), [ADR-0036](../adr/0036-the-switch-from-brain-2.md)):

1. Back up this Brain in the owner's backup folder. Without it nothing else happens. (P9-03a)
2. Stop Brain 2's own services, its lines of the crontab and its bridge. Each file is copied into Brain's data folder and flushed, then named in a
   journal, then let go by the system, then taken out of its place. (P9-03a)
3. The agents: in each one connected to this Brain the MCP server `brain3` becomes `brain`, with its skill, and Brain 2's own registration leaves every agent that has it, kept in the
   journal first. (P9-03b)
4. Brain 2's icons leave their place, kept whole beside the journal; the app goes from "Brain 3" to "Brain" in its icon, its messages, the installed window's manifest and the
   program of the window's address; and `brain`, typed, opens this Brain (B-10). (P9-03c)
5. This Brain's memory, made from the records here alone (H-02), is asked for what it still lacks. The switch neither waits for it nor fails for it. In full mode the LLM
   reads nothing of what was imported until the owner's own yes on Memória, over the cost described in [`05`](05-memory.md) §2: the records are kept whole. (P9-03d)
6. Record the switch in history. (P9-03a)

**Before his yes** Brain looks at Brain 2 as it is now. When Brain 2 wrote something since the import, the first press starts nothing: it offers
"Importar de novo", and "Trocar assim mesmo" beside it. The gate names what stops and what stays: a service or a line of the crontab of his own that names the folder, another Brain 2's. What
Brain cannot tell stops the switch, in words: a service or a marked line of Brain 2's that does not say plainly whose it is, a bridge whose command leads to no Brain 2's folder (a link to its program is followed), a crontab or a
process list that does not read. The bridge is looked for again once the routines are out, and only a program with that number and that command is asked to close. While Brain 2 is in its daily round, the switch waits for it. What is written after his yes is said by the step.

**The agents** ([ADR-0036](../adr/0036-the-switch-from-brain-2.md) items 9 to 16). The gate names each one: where the name changes, where Brain 2's entry leaves, which of those is not connected here and is left with no Brain until he
connects it, and which stays as it is and why. A `brain` that is not this Brain 2's is never taken, and an agent whose entry or skill was changed by hand is left whole. It asks him to close them, as an open agent sees the change only when it opens again and may write its old file over; and
it says, over everything else, that what he allowed inside an agent goes by the name: Brain 2's server only read, and this one writes too. An agent whose config file he closed to writing is left. One that changed after his yes waits for the next. Of an agent's file, only Brain 2's entry is kept. Conectar, Testar agora and Desconectar wait for the switch, and it for them.
Who switched before this part has "Completar a troca" on the same page, the same job with a gate that says so, whenever an agent can still go. The page says, read then, which wait and which were left.

**The names** ([ADR-0036](../adr/0036-the-switch-from-brain-2.md) items 17 to 25). Only what a person reads or types changes; the service, the bundle IDs, the marks, the port, the data folder and the
command `brain3` stay. Brain 2's icon is its own by the mark it writes and by the folder it opens, whatever it is called: on a Mac in the system's Applications and in his, on Linux in the menu and on his desktop, whatever its folder is called. It is renamed into the journal's folder, whole. While
an app called "Brain" that is of neither is there, or the system does not let Brain 2's go, this one goes on as "Brain 3" and the page says what to do. `~/.local/bin/brain` becomes this Brain's when it is a link to this
Brain 2's program, whose address is kept, or when no program on the PATH has the name; any other stays, and `brain3` answers. An icon he deleted is not made again, nor a command he took away.
This Brain's own icon takes the name where it is, and the gate, the step and the page say what is true of the one that is there: that it is renamed; that he has none and, as Brain 2's leaves, the switch makes one, which the way back
takes; that none is made because the browser's installed window opens this Brain; that it has a name he gave it; or that it stays "Brain 3", in a folder closed to this Brain or beside somebody else's "Brain", and then the switch is not
complete. If it is gone since his yes, Brain 2's stays in its place. The phone's address is the computer's
name in Tailscale and has none of Brain's: it does not change, and no phone loses access. Under WSL2 the service may not reach Windows; the shortcut then takes the name at its next click. A page
does not ask Windows: it goes by what Windows last said, to the switch, an install or a click.

**The memory** ([ADR-0036](../adr/0036-the-switch-from-brain-2.md) items 26 to 30). Brain 2's bank is never adopted, read, stopped or touched, and its server stays on (Q-148). An import asks this Brain's memory for its records
by itself, so on the day of the switch most of it is there. The step sends only what is missing, never clears and never sends anything again; with nothing missing it says so. It counts what is still to be there, of both banks, and says the LLM's part of the memory bank's alone. A yes to the LLM's cost given **before** an import does not cover what the import brings: the import ends it, and its
gate says so. The switch is no such yes either: its gate says that, its step gives the number of documents and the estimate, and the page keeps "Abrir Memória" while a yes is missing, the memory is off, has no extension, is being rebuilt, or its server takes nothing, with why; one whose extension is broken is said to be unseen. None of
these stops the switch. An import and a rebuild of the memory never run side by side, and the import says so before its gate. After the way back this Brain's memory stays with the rest of what is here, and a rebuild goes on to its end: the gate says so, and that what enters this Brain later is still read by an LLM he said yes to.

**Going back** is possible at any moment, after any step, a cut or a restart, with the importer's extension off and on a restored database: "Voltar para o
Brain 2", on the same page and from a card on Configurações › Instância while something is kept. It is a live job too: this Brain's Auto-sync goes off first, so there are never two, and off again if he turned it on before the job was taken up; then
each file goes back with its bytes and its mode, on if it was on, and the crontab as it was. Then his agents: this Brain is `brain3` again, in those connected since too, and Brain 2's entry is where it was; one the switch changed whose file does not read now stops the job there, to be tried again, and one he changed, closed to writing or that is gone is told and holds nothing. Then the names: the app is "Brain 3" again, its icon first, and Brain 2's command and icons are where they were. A file that took the place of a kept one stays as it is, on or off, and is
named. A crontab that comes empty and was not left so is not written over. The bridge opens with Brain 2, by its icon. Brain 2 runs on its untouched folder. Anything done in this Brain stays in it, and every
backup has the history as JSONL.

**An entry of Brain 2's is kept exactly while it is not back in its agent.** The last step of the way back reads each file again: what is there leaves the journal, what is not stays, and the step and the page say which agent, why and what to
do. While one is kept, "Voltar para o Brain 2" and the card on Instância stay, for that alone: no routine, line or Auto-sync is touched again. A new switch keeps it too. This Brain's own entry is known by the token file it reads and by the mark beside it, so an older
database that forgot the agent changes nothing. An agent whose connection is another Brain 3's of this computer, or cannot be proved to be this one's (its token or the mark that does not read, too), is left whole, there and back, and the gate, the step and the page say so.
Two are not left: in the switch, nothing is said of one that this Brain never connected and that has no entry of Brain 2's; on the way back, where the other's entry is `brain3`, the name `brain` is free and Brain 2's entry goes back beside it. The same goes for an icon and for the command of Brain 2's: kept exactly while another is in their place, or the system does not let them back. What is this
Brain's own and could not be undone (the `brain` or the icon that the switch made, or its icon's name) keeps the way back too, and is said as this Brain's.

**Which one is on** is what the page says first, read from the disk and from this computer and not from what a job came to: Brain 2 turned on again by itself, or a switch that
stopped halfway, is seen there, and after the way back so are routines that are gone or off, and an entry that is still kept. Nothing of this computer is read before the first press, nor ever by a Brain that is not installed.

Both are the owner's in person, at the computer: no command, tool or phone has them. Neither runs beside an import, a backup, a restore, an update, a door's send or a round
of Auto-sync. Desinstalar waits for either, and deletes the data folder with something of Brain 2's kept in it only by a yes of its own, beside what it is.

## 5. Import parity (the safety net)

Tests in `test/import/`:

- **Oracle.** A pinned Brain 2 checkout (Python) dumps its folded state as canonical JSON (people, tasks, decisions,
  wins, proposals, questions, the planning tree with progress and health, the portfolio with hours and ICE, and the
  Drive doc links of opportunities and processes with their suggestions, sync and close state). The
  input is the demo ledger and **generated ledgers** written by Brain 2's own writer:
  - all 67 types;
  - legacy IDs;
  - unicode, including U+2028 inside strings;
  - supersedes, merges, reopen cycles;
  - suggested due dates;
  - lateral opportunity stages.
- **Comparison.** The Brain 3 importer imports the same ledgers, and the test compares Brain 3's state with the
  oracle's JSON. The allowed differences are listed in `test/import/allowed_differences.yml`, each with its reason,
  for example `MSG` history only.
- **Isolated Python.** Whenever Brain invokes Python for the Brain 2 oracle or check report, it runs `python3 -I` with
  an explicit working directory so `cwd` cannot shadow standard-library modules.
- **Owner run.** The owner runs the same comparison on his own data, locally (`bin/rails import:check <folder>`).
  Its output never enters the repository.

## 6. User 1 (A-06)

The owner's main machine is the first real import:

- it happens after the Phase 9 import tasks are green;
- the owner reads the check report;
- he uses Brain 3 daily on the imported copy while Brain 2 keeps running untouched on its own folder;
- he switches when he is satisfied.

In this repository the result is reported as counts and pass or fail only. No content.
