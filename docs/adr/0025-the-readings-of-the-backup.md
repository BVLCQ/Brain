# 0025 — The readings of the backup

**Status:** accepted (interpretation of C-11, J-04, N-12, P-16, ADR-0001's amendments, ADR-0004, spec/06 §6, P6-05a). The
owner may overrule any item; each names its fallback. Items 13 to 24 are the
restore's engine (P6-05b); its gate, its page and what stays closed after one come with P6-05c (items 25 to 28), letting the kept
Brain go with P6-05d (item 29), and the declarative
extensions' packages with #372 (item 30).

## Context

C-11 asks for a local copy of the database and the files with a restore button, J-04 for the owner's setup in it, N-12 drops
the copy sent by the agent, and Brain 2's #235 says a copy is written only inside the folder the owner configured. The owner
picked B of `cfg-backup`. The rulings leave open what a copy is on the disk, how its files relate to the database's moment,
who sets the folder, and which copies Brain may delete. The options of each choice are in the task's checklist
([P6-05](../plan/checklists/P6-05.md)).

## Decision

1. **A copy is a folder**, `brain-backup-<date>-<time>` in the machine's zone: `brain.sqlite3`, `arquivos/`,
   `historico.jsonl`, `configuracao.json`, `extensoes/` when there are declarative extensions (item 30), and `manifest.json`. It is built as `.brain-backup-parcial-<mark>-<token>` beside
   its place, flushed as the updater flushes (`Brain::Updater::Durable`), read back, and only then renamed. The manifest is
   a list, not a signature: whoever can write in the folder can change both.
   - *Fallback:* one archive file, if a cloud's client handles thousands of small files badly.
2. **One moment, the database's.** `VACUUM INTO` on the `sqlite3` gem's connection copies the committed rows of one instant.
   The files are then exactly those its rows name. A file added meanwhile is out, with its row. One deleted or moved
   meanwhile makes Brain take the database again, up to three times. A file already missing, or changed by hand, is named in
   the manifest and warned about, and does not stop the copy: a Brain with one lost original still needs its backup. After
   the third time, a file that moved is followed to where its live row says it is and kept under the snapshot's name, so a
   document Brain has is never left out; one that never stops moving ends the job with no copy.
   Brain waits while the statement runs (1.4 s for 205 MB, measured on the owner's kind of Mac).
   - *Fallback:* the online backup in small steps, if a large database makes the wait felt.
3. **Read back before it is announced.** The list is exactly what is on the disk, every size and sha256 matches, the
   database opens and passes `integrity_check`, every table has the rows it had, and the history goes up to where it was.
   Names are compared past case and accent spelling, as a Mac's disk keeps one folder for `Meetings` and `meetings`; each
   file is then proved by its digest.
4. **The folder and the schedule are the owner's in person.** They are written by the page alone, with no command, and the
   model refuses a relayed voice, as it does for Agentes' config folder (ADR-0016 item 12). A folder that uploads is the one
   setting that could send everything out, so an agent that was talked into it must find no way in. Asking for a copy *into*
   that folder is `doors.backup`, which takes no parameter: the owner's, or relayed.
   - *Fallback:* a `settings.backup_update` command for the day, the time and the number, never the folder.
5. **The settings live in `preferences.export_defaults["backup"]`**, with one event and one undo. The folder's address is in
   that event, as a followed repository's is.
   - *Fallback:* a column of their own.
6. **A folder is judged on the disk, when it is saved and before every step.** It exists, is a folder, is not Brain's own (by
   the folder itself, not its spelling), and takes a file. A shortcut is followed once, when the owner saves it; the real
   folder is what is kept and shown, and one that turns into a shortcut later stops the copy. A folder a cloud keeps in step
   is accepted, and the page says that whoever enters that account can read it: any address under macOS's `CloudStorage`,
   or one with a service's own folder name in it (iCloud, Google Drive, Dropbox, OneDrive, Box, Proton Drive, Nextcloud,
   ownCloud, MEGA, pCloud). A name can deceive, and Brain asks no service: a folder called `Box` that goes nowhere is warned
   about for nothing.
   - *Fallback:* the owner says himself whether his folder uploads.
7. **Brain deletes only its own finished copies**: a real folder of the exact name, whose manifest carries this Brain's mark (a
   one-way digest of the app's own secret), holding only what Brain put in it. The copy just made is never one of them.
   - **The rule** (`Backup::Pruning`, the one place it is): *Brain deletes a copy only when every document in it that Brain
     should still have is either whole in Brain today, or in a copy that stays and that was read back just now.* A document
     Brain should still have is one whose row is in today's database, known by its bytes (the row's checksum and size), so one
     that moved folder is the same document, and one the owner deleted holds nothing back. A copy that does not read back, or
     whose bytes a cloud took away, proves nothing for another.
   - **Of a document missing or changed in Brain today, the rule is asked twice**: of the document as it came in, and of the
     last version any copy has of it, known by its row. So what he edited by hand in Brain's folder, and later lost, stays too.
     Older edits of it do not: Brain keeps no history of a file changed behind its back.
   - The newest copies up to the owner's number stay in any case; older ones may stay beyond it, each for a document, and with
     no limit of their own. The page has the count, the space they take and how that ends (the document whole in Brain again, or
     he deletes the copy), and says of each what it stayed for at the last backup, and whether it could be read back.
   - The copy just made was read back as it was made. When it has every document, nothing else is read: 0.3 s for 2,000 files
     (401 MB). One lost document has the copies that list it read, newest first, until one holds: 2.4 s.
   - What a cut deletion left goes back under its name while all its files are there, and is judged again by the next prune.
   - It leaves by a rename, and is read again there, every byte. A note the owner left in it, or a file he changed, puts it
     back under its name. Only the files on its list are then deleted, so a note that came later still stays.
   - It counts as gone when the disk no longer has its folder, never because a call answered. What a disk does not let go
     stays in a hidden folder, which the job, the page and Saúde name, and is tried again every five minutes.
   - A copy whose manifest a cloud took off this disk cannot be told for Brain's own: it counts for nothing and is not
     deleted, and the page says so. One dated ahead of the clock counts for nothing either, and is the first to go.
   - *Fallback:* Brain keeps a list of its own copies' names, so the ones in the cloud count and go too.
8. **The weekly copy is a look every five minutes**: due once the owner's hour passed, since he set it, with none made. One slept
   through is made on waking, once. One that failed is tried again a day later. A folder he changed gets its first copy at the
   next look, not at the next week. The switch is the door `backup` on Portas, off until he turns it on; a copy asked for
   needs no door, as it stays in his folder. Auto-sync's step 7 asks the same question.
9. **What is not in a copy, the page says**: what opens the pasted keys (`master.key`, and the app's own credentials file, which
   only it opens); the agents' tokens, of which the database keeps only the mark that recognises each; the code of the
   native extensions the owner is writing (`extensions-dev/`); and the memory server's index, which Brain rebuilds. The rest is not
   encrypted. Restoring the pasted keys on another computer waits for the recovery key (Q-40, P6-05d).
10. **Saúde warns** when the last copy did not end or misses originals, the weekly one is over eight days old, waits for his
    consent or was turned off by somebody other than the owner, its folder takes none, or a disk kept what Brain deleted.
    All that hold are said, in one row, the worst first. A copy that misses originals is never "ok", there, on the page or in Visão geral. The weekly copy being off by his own
    hand is said, not warned. Who may turn it off is issue #70's to decide.
11. **The consent to the weekly copy is for one folder.** It is the one door that runs with nobody asked, so its gate, its card
    and its toast say that, in words of their own (`Backup::Consent`): every week, into which folder, what Brain sees of a
    service there, that the documents in it are not encrypted, and which copies Brain deletes. The door declares the folder,
    and the switch keeps its fingerprint, as an extension's door does (P6-01c).
    - **The rule** (`DoorSetting#follow_folder`): *it follows him to another folder only when Brain sees no synced service
      there; any move into a synced folder asks again*, an undo, a redo and a move back into one he had said yes to included.
      Brain compares no services and no accounts: it cannot see whose they are.
    - While it asks, the weekly copy stops, and the page, Saúde, Visão geral and Auto-sync say so.
    - A switch turned on before these words has no fingerprint, so it is asked for again, in words that do not say the folder
      changed.
    - *Fallback:* any change of folder asks again.
12. **Brain says what it sees of a folder, never more.** It knows a synced folder by its address alone. So of one it recognises
    it says to count on the copies going up; of any other, that it does not recognise a service there, cannot be sure, and that
    Mesa and Documentos may go to iCloud or OneDrive, depending on the computer's settings. The same holds for the rest of the
    page: a copy is "conferida ao ser feita", not now, and "parece" kept in the cloud.
    - *Fallback:* ask macOS and each service's own settings where they are.
13. **A restore moves two folders and nothing else** (what item 30 adds, it adds once the switch is told): `storage/` and `files/`, for the ones of a new data folder made beside
    them in `<data>/restore/staging-<id>/`. The keys, the port, the copies and the app's version stay. What was live becomes
    `<data>/restore/kept-<id>/`, whole, and only the owner lets it go. So:
    - a Brain whose `storage/` or `files/` is a link is refused before anything is made or stopped: a rename moves the link and
      not what it points at, and today's Brain could not be kept whole;
    - until when it was the owner's Brain is written by the switch, in the job and in `kept-<id>/brain.json`, with the Core's
      versions it has. What he reads and what stays are judged by that, never by a folder's own date, which moves whenever
      something in it does. With the note gone it has no date, and every copy counts as newer;
    - the sweep takes only `staging-<job>` and `discarded-<job>`, which only the engine makes: what never went live, the shell
      of what did, and the databases of a kept Brain that came back (renamed there once that way back stands). Never a kept
      folder, whatever its shape; Saúde says when one is there and not whole.
    - *Fallback:* the whole data folder by one rename, once nothing the switch needs lives inside it.
14. **It is the updater's program with another cargo** (`bin/brain-updater restore`): its journal, its lock, its flushes, its
    settling at the next start. A cut before the last rename goes back, one after it stands. It holds the updater's lock too,
    so an update and a restore never run together.
    - **A restore under way is dead when nobody holds its lock, and only then.** The first half, in the app, holds one of its own
      (`preparation.lock`) from its first step until the program has the job; the system drops it with the process. However long a
      step takes, or a laptop sleeps in it, nothing closes it. One whose last word did not fit on the disk is closed by the next
      look. An update still goes by its thirty quiet minutes.
15. **Closed means SQLite says so.** Brain is stopped, and then each live database is asked out of WAL, which SQLite grants only
    to a connection that has it alone, in any process. It takes its side files away itself. A connection that never closes
    gives the restore up, and today's Brain starts again.
    - **No file of the owner's leaves its place, or comes back to it, from the moment a restore is under way until it is told**:
      a move, its undo and Saúde's fix are refused, in words that say why, whoever asks (`Original::MoveLock.take_to_move`). What
      they did would be in the history of a Brain he may be about to leave, or of one that is judged and does not stay. Each
      asks once it has its lock, and the restore looks for the locks once it is under way, so one always sees the other.
      Bringing a copy of a file is not refused: his own stays where it is.
    - Those already under way are waited for, for a minute, first by the preparation, which then asks this Brain's rows what
      they left. A file left halfway gives the restore up, whether the move died or ended so: it has a name that only this
      Brain's history explains. The program has no rows, so it gets the list of the locks that were dead by then, and one more,
      in its own wait or once Brain is stopped, gives the restore up with nothing moved. What a move keeps in Brain's own corner (drafts, locks, reports)
      goes and comes back with the Brain it is of, and is in no copy.
    - The preparation needs room for both the copy of today's Brain and the new folder, and asks before it makes either.
    - Meanwhile: a page open in the browser finds nobody and comes back when Brain does, an agent's call is refused by the
      connection, a job under way is stopped as when Brain closes, and stays so in the Brain that is kept.
    - *Fallback:* none is as sure; waiting longer is the only setting.
16. **The way back is the same switch**, from a kept folder. Its databases are copied, so the kept ones are never migrated, and
    its files are the kept folder's own. The restored Brain is kept in its turn.
    - The program that switches, as an update's and the uninstall's, is given its input and output and no other descriptor of the
      server that starts it. Puma, once it has restarted in place, lets its listening port through to what it starts, and the
      Brain the program then starts would have nowhere to listen. A static test asks it of every program Brain starts.
    - A Brain that never answered is said not to have started; only one that answered is said not to have passed the check.
17. **A restored Brain that does not come up goes back by itself only while the program judges it.** Once the program is gone,
    no later start moves aside what the owner wrote on it.
    - *Fallback:* a way back offered by the icon when Brain does not open.
18. **The owner in person is an argument** (`Backup::InPerson`), made only while he speaks for himself on his page, good for
    one act, and checked again by whoever takes the job over, the detached program included. There is no command. It keeps
    out every voice Brain hears; a program that already runs as the owner on his computer could write the job's file itself.
    - *Fallback:* none; C-11's restore is his.
19. **A copy is believed as far as it is checked, and no further.** Before today's Brain is copied and before anything is
    stopped: the copy is read back whole; no name in its list or its rows may leave the store, or land in Brain's own corner of
    it; the files of the list and of the rows are the same, one for one, but for the ones the copy says Brain had lost; every
    byte is checked again on its way in, never through a link. A copy whose rows are lies of another kind (a task nobody wrote)
    cannot be told from a true one: the manifest is a list, not a signature.
    - Its triggers act by themselves on his rows, so on the Core's tables they have to be this version's, one for one, once it
      is migrated. An extension's, on tables of its own, are left alone. **An extension that puts a trigger on a table of the
      Core is not supported**: no copy of that Brain can be restored while it is there. A trigger does not say whose it is, so
      the refusal says that an extension may have put it, and names none.
    - A folder or a disk that went away is said as that at every point, never as a copy that is bad: he could delete a good one
      over it. A copy's steps and a restore ask one place why they stopped (`Backup::Trouble`), and its first question is
      whether the folder, on the same disk, is still there.
    - *Fallback:* signed copies, once there is a key to sign with (Q-40).
20. **Another version's copy.** One with a version of the Core that this Brain does not have is refused. An older one is
    migrated in the new folder by this version's own `db:prepare`, in a process of its own; the copy, and a kept Brain, are
    never migrated. The result has to have all of this version's schema and no less history.
    - A database also lists the versions of the native extensions that ran in it, some removed since, and nothing there tells
      one from the other. So a copy's list and a kept Brain's note say which are the Core's (`core`), and only those make one
      newer. A copy from before that goes by the version of Brain that wrote it.
    - The tables of an extension that is not installed here come along, whole and unread, and are there if he installs it
      again. One that is on in only one of the two is off after the first start, which says why. One that is on in both, in a
      newer version here, runs on its older tables until he turns it off and on again.
21. **Only the owner's database travels.** The queue, the cache and the cable start empty after a restore and after a way back,
    so no job that waited runs days late. The way back therefore brings back every record and every file, drafts of a cut drop
    and files no row names included, but not the jobs that were waiting.
    - A run is a row of his database and does travel, in the middle of what it was on that day: the backup that made the copy, a
      round of Auto-sync that waited. The first start closes them all, before Brain answers or runs anything
      (`Backup::Restore.arrive`), as canceled, with a line of their own in Atividade. When it cannot, Brain does not start, and
      today's comes back. Until the restore is told, nothing that waits is asked for again (`Run.requeue_waiting`).
    - *Fallback:* the kept queue comes back too, and its late jobs run.
22. **The memory server is not switched, so the first start after a switch puts it in step** (`Backup::Restore::Outcome`), after
    a way back too:
    - Brain's own account of the server (`memory_documents`: which document it was last handed, in which version) is taken from
      the Brain that was there, whose database is kept. The copy's says what the server held on the copy's day: with it, a
      document handed since would never be forgotten. It is taken by the app and not in the switch, so nothing outside
      `app/models` writes a row (C-06), and the switch only renames.
    - Then the sync is asked for once, by the way a write asks (`Memory::Sync.request_later`). Never while memory is off in
      either Brain, nor when the restored setup would send to a host the one that was there did not. Saúde says it while it is
      pending, and the five-minute look asks again until a sync ends with nothing left, as one job may die with its worker. A run with something left to forget now counts it as pending and is tried again: it was not, so a server that
      was down kept what only had to be forgotten. Each try waits longer than the one before, up to twelve hours.
    - Until it ends, a result that names a record this Brain has not is dropped, as always (`Memory::Source`). One whose
      record is there and changed may still say the newer text.
    - The pages the server's LLM wrote (mental models) are written again only when the owner asks.
    - *Fallback:* empty the account, and everything is sent again, at the owner's cost.
23. **The search index comes with its rows, and is written again at the first start** (`Search.rebuild`), so an entry missing
    since before the copy (issue #112) is there after a restore. Measured on the generated volume: 1.5 to 2.5 ms of CPU for
    each entry, about three seconds for a Brain of a thousand tasks, in the background and in batches of a hundred, so no save
    waits for it. A save made meanwhile is never undone: each batch reads and writes in one transaction.
    - *Fallback:* leave the copy's index as it came.
24. **The copies newer than the Brain a restore put in place stay until the owner deletes them.** What is only in them has no
    row in that Brain's database, so item 7 alone would let them go one by one. Their names are kept with the restore's event,
    in the database they matter to. They come on top of his number once newer copies fill it; the page marks each one, and says
    the space they take. They never answer for the last version of a document, since after a restore the same id may be another
    document.
    - **The copies made before a restore are outside his number**, so a restore he tries never pushes out one of his. Of the
      tries that did not go on the newest stays, and the next backup takes the older ones by item 7's rule.
    - The copy a restore comes from is held until it ends. No step of a backup runs beside a restore, new, weekly or tried
      again, and no restore starts beside a backup: both look under the same lock.
    - *Fallback:* a button that lets them go, beside the one that lets the kept Brain go (P6-05d).

25. **What is open after a switch** (P6-05c; `Backup::Restore::Side#openings`, `Backup::Restore::Openings`). An opening is what makes
    Brain read, send, run or answer by itself: a door and a yes to its payload, Auto-sync, the weekly copy, a source, a repository,
    an extension, memory with its mental models, developer mode, an agent's access, a permission he gave one for good. One table has them all, with his settings of each,
    and `test/static/restore_coverage_test.rb` fails for an event, a command or a yes-or-no column that is not in it.
    - **Off today: off**, whatever the copy says. **On in both: on, with today's settings** (hours, a source's window, a door's
      consent, memory's providers with their keys as stored, so no key meets another provider). **On today and off in the copy: off**,
      and he is told, with that reason. The copies' folder and hours, and memory's settings, are always today's. What today's Brain
      never set, as on a new computer, comes off and with the copy's settings.
    - **An extension's own network** (P7-03b) is on after when his yes is in force in both, to the same declaration. Its key is always today's, as stored: a copy never brings one, and a copy from before his yes leaves none. When it cannot be left so, its yes is taken back, its key deleted and the extension turned off.
    - **An agent's access is the agent's, not a token's.** It is on while any of its tokens works, however many were revoked as its
      scopes changed or it connected again. Of the tokens, those both Brains know work after; one with none of today's left is told
      apart, to be connected again. Of two terminals of one name with only one left, the gate says that part of it stops.
    - **A phone's access** (P8-13, N-14) is on after when its session works in both. So a copy opened on another computer lets no phone in, one he
      took away since the copy stays out, and one he authorised since is told as going off. The row stays, `retirado`, with its name. This writes the
      row alone, and the restore's own event names it: Tirar o acesso is his act, still there to press on that phone, and his word on it goes along to the kept
      Brain as any other ([ADR-0035](0035-brain-from-the-phone.md)'s amendment).
    - **A record its own model refuses is shut in its row alone**, and named with those that are off: a door or an extension that
      nothing declares any more, or one with something in it that cannot be read. It is never left on, and it never keeps Brain from
      coming up. What no words here know is said by its own name, so the page with the way back always opens
      (`test/integration/restore_matrix_test.rb`: every kind of opening and file, by who has it and whether it is known or readable).
    - **The way back is exact.** The restore's event (`restore_kept_closed`) keeps a mark of each opening as it left them. Going back,
      only one that differs from its mark now was changed since, and goes along; a second restore carries it. What the restore wrote
      itself is therefore never read as his word.
    - It runs at the first start on those databases (`Backup::Restore.arrive`), in one transaction with what closes the runs that
      waited, before a request or a job, by the domain's own methods. When it fails, Brain does not start, and the switch goes
      back. When the Brain that left cannot be read, all of it is off, and he is told that reason.
    - *Fallback:* close whatever is closed in the Brain that leaves, on the way back too.
26. **The gate has no command** (`Configurations::RestoresController::GATES`): its declaration is the controller's, so the catalog, the
    CLI and MCP have none. The ticket binds all the dialog says (ADR-0003), and the last restore's id, since the approval that
    spends it stays in the Brain that leaves.
    - **It says all that goes or changes, or it does not say nothing is missing.** Every table of the two databases is compared, and
      every type the history spoke of since: the main records counted, new, changed and gone since; the others by the name of their
      group. `Plan::LEFT_OUT` has the tables it does not speak of, each with its reason, and the same static test holds the three
      lists to the schema. It also says how many documents the copy is without, and which he had moved into Brain. A change that
      was undone counts as a change.
    - *Fallback:* a typed word, as Desinstalar's.
27. **The page says a kept Brain is there, its space, and Voltar, for each one kept.** What is off is said for 30 days, by its reason,
    or until he turns it on.
28. **What is not in the databases and decides what runs follows the rows of the Brain that is live, there and back**
    (`Backup::Restore::Beside`), once the restore is told and not before, as until then the switch may go back.
    - **The native extensions' boot file** (`extensions-dev.json`): the program that switches empties it once Brain is stopped, so
      neither Brain comes up with native code. Once told it is written from the rows, and those that are on come back as after an
      update: one by one, checked, with the migrations a copy of an older day lacks, and one restart if there is any. A second
      look in the process that waits for that restart does nothing, or it would turn off what has not loaded yet. The restart
      waits while a process has a run in hand, or a file of the owner's is moving.
    - **The agents' allow rules** (`~/.config/brain/agents/<agent>.rules`): one granted since the copy is set aside in a file beside
      it, and comes back with the Brain that granted it. One he took back is in no file, so no copy brings it back, and its
      question in that copy is closed. One granted again leaves the file beside. A line he wrote by hand stays, also when an answer
      granted it later (`rule_held`). What he withdraws on Agentes counts as taken back, by its event, `harness_rules_withdrawn`
      (#138). One the agent's file lost otherwise is not on either, so the gate never says that it comes back. When the file beside will not go
      with Desconectar, its undo or a new Conectar, he is told that a rule may wait there, that it is not in force, and that it
      returns only with the Brain that granted it, in Agentes, with Tirar.
    - **Left as they are, this computer's and not a Brain's:** an agent's token file, server entry, hook and skill (its token decides,
      and Saúde says what drifted); the memory runtime's port and image and the local decider's folder (memory's settings are
      today's, so they fit); the port, `service.env`, the login service, the instance's key.
    - *Fallback:* everything native off after a switch, and he is told.

29. **Letting a kept Brain go** (P6-05d; `Backup::Restore::LettingGo`). "Apagar de vez…" is the owner's in person, on the page, one
    kept Brain at a time. The pick has no such button: item 13's "only the owner lets it go" asks for one.
    - **He types `ok`.** The kept folder is the only whole copy of that Brain, and one key after another would be too little. The gate
      says before the field that it cannot be undone, the date and the size, then what is lost.
      *Fallback:* a plain confirm.
    - **What is lost is its own comparison** (`LettingGo::Comparison`), not the restore's turned round, which asks what *today's* Brain
      would lose. Nothing is called equal that was not found equal, and what is not compared is named, always. Its inputs:

    | What the kept Brain has | What the gate does with it |
    |---|---|
    | the main records (`COUNTED`, and those of extensions) | compared row by row, every column: how many are not in today's, how many are different. As in a restore's gate, a conversation he had deleted and a phone that only asked to come in are none (P8-13) |
    | the other records and groups (`TOGETHER`), what is extracted, the rows of the files | the same, said by the name of their group |
    | the openings: doors and their approvals, extensions, sources, repositories, the agents' accesses, memory's settings, preferences | the same rows, said by name. Whether each would be on is a restore's question, and is not asked |
    | every pasted key, memory's too | compared as stored, encrypted; said as "as chaves coladas" |
    | an agent's permissions for good | an answer in the history, so it counts there; the agent's own file is the computer's, and stays |
    | the history | every event: how many are not in today's. What was recorded and withdrawn lives only there |
    | Brain's own work: runs, probes, the account of memory, the codes' counters | compared, said as one group |
    | a table no list has | compared, said as "registros que esta versão não sabe nomear" |
    | the files: documents, drafts of a cut drop, files no row names | by place, then size, then every byte: how many are not there, how many are different |
    | a file that does not read, a link where today has a file, one outside `files/`, and what is past 256 MB or 10,000 files read (smallest first) | counted as not compared |
    | a column only another version had | said as not compared |
    | the search index, the queue, the cache and the live updates; the tags and comments a computer keeps beside a file | never compared, and named every time |
    | a database without Brain's own tables, an empty file too | said as one that does not read |
    | what SQLite left beside the database | not read; the gate warns of it |

      A file that moved is said to be not *in the same place*, which is what was looked at. *Fallback:* only the records and the files.
    - **The copy the gate names** is the one made before the switch, when its list says it has every document and every file of that list
      is still there. Its bytes are not read again, and the gate says so. Otherwise he is told that Brain knows of no whole copy.
    - **There is no undo**: another copy kept for one would free no space.
    - **What proves the folder**: the name the engine gives (`kept-` and twelve hex digits), equal to one the disk lists; real folders at
      every level, on one disk; the switch's note, or, with the note gone, a database with Brain's tables; no folder or database in it
      that is in use, by its place on the disk and not its spelling. *Fallback:* one with no note does not go.
    - **One that is not whole never goes here**, nor any while a `refused-<id>` mark is there: what is left may be the only copy of
      something, so somebody looks first. *Fallback:* a gate of its own for those.
    - **Looking changes nothing.** The database is read as it lies (SQLite's `immutable`), so no file is made beside it and no date moves.
      What SQLite left beside it is then not read, and the gate says so.
    - **It waits for a restore to be told**, which still reads the kept database, **and for a backup**, as the gate speaks of the copies
      in his folder. *Fallback:* only for the restore.
    - There is no row for a kept Brain: the event, with its approval, is all that is written. The folder's name says how far the act
      came. **Doubt never deletes**:

    | Cut at | The next look (start, five minutes, or the next restore) |
    |---|---|
    | before the first rename | nothing happened |
    | `releasing-`, no event of that very act (kill or rollback) | renamed back to `kept-`, whole |
    | `releasing-`, event there | goes on to `released-` |
    | `released-`, partly erased | goes on erasing, whichever database is live |
    | the disk refuses a file | the page and Saúde say how much is left; tried again |

    - The name `releasing-<id>-<act>` and the event carry the same mark of the act, so an earlier act's event never answers for it.
    - The event is brought to the disk itself before `released-`, so a power loss cannot take it back and leave the erasing. The erasing
      holds no lock: no backup, restore or start waits for it.
30. **A copy carries the packages of the declarative extensions, and a restore adds those that are not there** (issue #372;
    `Backup::Packages`, `Backup::Restore::Packages`). They are the owner's texts, in `<data>/extensions/`, with no row that has them:
    without them a restored Brain had the records and said that the package was gone.
    - **What goes in** is each package whose files hold by the reader of a start (`Declarative::Files`: its closed layout, its sizes, no
      link, nobody else's file), read once and written from what was read. One whose *rules* do not hold goes in too: a typing
      mistake is his text all the same, and what may run is judged where it is put back. One whose files do not hold is left out, and
      named by the step, the list and the restore's gate.
    - **The list** names them (`packages`, `packages_left`) and has each file with its digest, so the check proves them. A path in it is of
      the package's layout, which has no capital, no accent, no `..` and no other folder; anything else is no list of Brain's.
    - **The format.** A copy with packages is of format 2. One with none stays of format 1, so every Brain reads it. This Brain reads
      both, and says of a copy with no `packages` in its list that it is from before them. A Brain from before them says that it
      cannot read a copy of format 2 ("não dá para ler"), counts it for nothing and never deletes it.
    - **The folder does not switch.** `extensions/` is this computer's. Of the copy's packages, those with nothing of their name there are
      written to `<data>/restore/packages-<id>/`, and once the restore is told, as item 28 has it, each is judged as any package
      (`Declarative::Package`) and takes its place by one rename. What is there by then stays, whatever it is; nothing is written through a
      folder that is a link. One that is refused, or that Brain fails to judge or to put
      there whatever the error, is named, and its files stay in the copy: it never keeps the restore from being told. The way back brings and takes away none. The page
      goes on asking after the switch ends, until this is told or ten minutes went by, so it says what came without being
      opened again.
    - **None comes on.** Item 25 goes by what was running, and an extension with no package was not, whatever its row says: it is off after,
      and the gate says that it stays so. The same on the way back: the switch's note says which packages that Brain had (`packages`), so
      one that came since does not run by an old switch, unless he turned it on meanwhile.
    - Brain reads packages at a start, so the five-minute look starts it once more, when no run is in hand and no file is moving.
    - **The pruning** (item 7) holds a package to the documents' rule: while the extension has a row and the copy just made is without its
      package, the newest copy that has it and reads back stays beyond the owner's number, and the page says for which package and how
      that ends (the package back, the extension out of Brain, or he deletes the copy). Never more than three that read back stay for
      packages alone, the newest: a package is a small text its author has too, and a copy may take gigabytes. Those that do not read back
      have the same number of their own, so they never push out a sound one. **What the number leaves out is said before it goes:** the last
      copy with a package stays one backup more, named on the page and in that backup's step, and the next one says that it went.
    - **A folder of packages Brain cannot open** (no permission, a link that goes round) is this computer's trouble. The gate says so and names
      what does not come; the copy is sound, and all the rest of it is restored.
    - What the page keeps of a copy's list is kept with the formats this Brain reads, so a list an older Brain could not read is read
      again after the update.
    - *Fallback:* the switch of the whole folder, which would lose a package he made since the copy.
31. **An import into a Brain that has records is a restore from another origin** (P9-01c; `Backup::Restore::FromImport`). One engine and
    one switch: the copy first, the staging folder, the journal, the kept Brain and the way back are the restore's.
    - **A process of its own makes it**, whose data folder is the staging one: the migrations on empty databases, then the import of P9-01b as it
      is. What to import goes to it by its standard input. It works only in a folder this engine is making, for the owner in person.
      It is judged as any other, and has to have the run of this import with its report.
    - **What he read is what is done:** the folder's fingerprint is compared when the job starts, by the import before it writes and before it
      commits.
    - **What comes on.** Item 25's rule closes what was not running here. An import is his yes to what holds it, so the extensions it turned on
      stay on. A source is Brain 2's, with its target: a yes to read one thing is no yes to read another, so one that is off here, or on here for
      another target, stays off. The backup's schedule is today's, or the import's where he never chose one: not chosen is not the same as equal to
      the default. Auto-sync's times are the import's.
    - **No copy is of its past,** so none is pruned for it.
    - **The memory.** A restored Brain is this one at another day; an imported one shares no event with it. By that they are told apart, and
      then every document the server has from the other is marked and answers nothing until it was replaced (spec/05 §3), on the way back too.
      What this Brain had stored itself, and the other never touched, is its own at once. Until that was looked at, and until he rebuilds the memory
      when the kept database cannot be read, the server is asked nothing: after a restore from a copy too, as it may be of before an import.
    - **The process that makes it stops when it is alone:** the Brain that asked is gone, or its database is (its folder says nothing: the next document makes it again). Every look at the last restore sweeps
      what such a one left, and never while one is at work.
    - **Desinstalar waits** for any restore: it would stop the service and take folders the switch is moving.
    - *Fallback:* the import refuses a Brain that has records, as in P9-01b.

## Consequences

- A copy costs the whole size of the files each time. Four, eight or twelve are kept, and one more while the last ones miss
  originals. An old one is read whole once more before it is deleted.
- A restore reads these folders, and trusts a manifest no further than `Backup::Copy#verify` does.
- Two Brains can share one synced folder: each counts and deletes only its own copies, and shows the other's as such.
- A restored Brain on the same computer keeps its mark. On another computer the mark is new, so the older copies become
  another Brain's there: never deleted by it.

## Amendment (2026-12-23, P-20): no recovery key

The owner answered Q-40 with D, so P6-05d leaves the plan and no copy carries a sealed key. Where this record waits for one:

- item 9: on another computer the pasted keys are pasted again, for good. The page already says so.
- item 19: its fallback, signed copies, has no key to wait for. It would need one of its own.

The row P6-05d of today is another: letting the kept Brain go (item 29).

## Amendment (2026-12-29, P6-08): where a folder stands is read once

Item 12 stands. What Brain sees of a folder is one of three, read in one place (`LocalFolder#whereabouts`) and said alike by the backup's
form and consent, Portas and Privacidade: it goes, by the service its address names; it is Brain's own folder and stays, while the data
folder is where an install puts it; and of any other, Brain cannot tell. The words for the last one name a network folder too. The consent
to the weekly copy binds what it did, so nobody is asked again.
