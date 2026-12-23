# 0025 — The readings of the backup

**Status:** accepted (interpretation of C-11, J-04, N-12, P-16, ADR-0001's amendments, ADR-0004, spec/06 §6, P6-05a). The
owner may overrule any item; each names its fallback. The restore's readings come with P6-05b.

## Context

C-11 asks for a local copy of the database and the files with a restore button, J-04 for the owner's setup in it, N-12 drops
the copy sent by the agent, and Brain 2's #235 says a copy is written only inside the folder the owner configured. The owner
picked B of `cfg-backup`. The rulings leave open what a copy is on the disk, how its files relate to the database's moment,
who sets the folder, and which copies Brain may delete. The options of each choice are in the task's checklist
([P6-05](../plan/checklists/P6-05.md)).

## Decision

1. **A copy is a folder**, `brain-backup-<date>-<time>` in the machine's zone: `brain.sqlite3`, `arquivos/`,
   `historico.jsonl`, `configuracao.json` and `manifest.json`. It is built as `.brain-backup-parcial-<mark>-<token>` beside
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
   - **Its newest whole copy stays while the newer ones miss originals.** When a disk loses documents, that copy is the only
     place they are left. `Backup::Shelf#prune` is the one place that decides it. The newest copy with every original in it
     takes that place, so at most one more than the owner's number is kept.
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
   extensions the owner is writing (`extensions-dev/`); and the memory server's index, which Brain rebuilds. The rest is not
   encrypted. Restoring the pasted keys on another computer waits for the recovery key (Q-40, P6-05c).
10. **Saúde warns** when the last copy did not end or misses originals, the weekly one is over eight days old, waits for his
    consent or was turned off by somebody other than the owner, its folder takes none, or a disk kept what Brain deleted.
    A copy that misses originals is never "ok", there, on the page or in Visão geral. The weekly copy being off by his own
    hand is said, not warned. Who may turn it off is issue #70's to decide.
11. **The consent to the weekly copy is to its folder.** It is the one door that runs with nobody asked, so its gate, its card
    and its toast say that, in words of their own (`Backup::Consent`): every week, into which folder, whether that folder
    goes up to an account, that the documents in it are not encrypted, and that Brain deletes its oldest copies. The door
    declares the folder and the account, and the switch keeps their fingerprint, as an extension's door does (P6-01c).
    - When the owner changes the folder, in person, his consent goes with it, as long as no account he did not say yes to
      gets his documents. Otherwise the weekly copy stops until he authorizes it again, and the page, Saúde and Visão geral
      say so. An undo is judged the same way.
    - A switch turned on before these words has no fingerprint, so it is asked for again.
    - *Fallback:* any change of folder asks again; or none does, and the page's own warning is enough.

## Consequences

- A copy costs the whole size of the files each time. Four, eight or twelve are kept, and one more while the last ones miss
  originals. An old one is read whole once more before it is deleted.
- P6-05b restores from these folders, and trusts a manifest no further than `Backup::Copy#verify` does.
- Two Brains can share one synced folder: each counts and deletes only its own copies, and shows the other's as such.
- A restored Brain on the same computer keeps its mark. On another computer the mark is new, so the older copies become
  another Brain's there: never deleted by it.
