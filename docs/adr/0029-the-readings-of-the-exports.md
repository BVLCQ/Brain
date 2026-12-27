# 0029 — The readings of the exports

**Status:** accepted (interpretation of J-03, J-09, E-18, K-05, spec/06 §2 and §4, and the owner's pick A of `mapa`,
P6-03). The owner may overrule any item; each names its fallback. Items 1, 2 and 10 are built with P6-03b; 3, 5, 8 and 11 to
15 with P6-03c; 4, 6, 7 and 16 to 21 with P6-03d; 9 and 26 to 31 with P6-04.

## Context

J-03 asks for exports in Markdown and as rich, interactive HTML, saved locally and to a chosen Drive folder through the
agent, each new one replacing the older. The rulings leave open what a kind of export is in the code, what the pick's
format select means beside J-03, what the agent's connector can carry (P0-07 measured that it cannot replace a file's
bytes), what an undo does to a file on Drive, and what a reader without Brain is told when a text names a code. The
options of each choice are in the task's checklist ([`P6-03`](../plan/checklists/P6-03.md)).

## Decision

1. **A kind is a builder class, not a Liquid template.** Spec/11 §7 says Liquid; P4-12 built `export_kind … build:` with a
   class of the extension's own. A kind answers an `Export::Document` (title, day, opening, sections, sources), and the
   Core's two renderers write it, so escaping and the offline rule are kept in one place. The Core's own
   kinds are listed in `Export::Kind::CORE`, whose names no extension may register.
   A package of files alone has no class: its kind is a Liquid template, which Brain reads into the same document
   ([ADR-0030](0030-the-declarative-package.md) item 18).
   - *Fallback:* add Liquid when a kind of an extension with code wants templates the owner can edit.
2. **Both formats, always.** The pick for the map draws a Formato select; J-03 is a ruling, so the select is not built.
   - *Fallback:* the owner amends J-03 and the select comes back.
3. **The remembered destinations ride the export's transaction with no event of their own**; the export's event records
   them. Undoing an export does not forget them: he chose to remember them. The Drive folder is remembered apart from whether the
   last export went there, so one that stayed here does not lose the link.
   - *Fallback:* a `Preference` event for each change, with its undo.
4. **On Drive the Markdown is a Google Doc, created once and rewritten in place** (J-09). The interactive HTML never goes
   through the Drive door on a connector that cannot replace a file's content (P0-07): it goes to a local folder, which a
   Google Drive for desktop folder also is.
   - *Fallback:* none that keeps J-09.
5. **An export is written to Brain's own folder first.** The Drive leg reads that file, and refuses to run if its digest is
   not the approved one. No content is kept in the database.
   - *Fallback:* a column with the content.
6. **Undoing a Drive export writes the previous version again, as a new revision of the same Doc, behind the same gate**
   (Q-52's default).
   - *Fallback:* the undo restores the local files only and says that Drive keeps the newer version.
7. **An export's record page follows spec/04's anatomy of a record, with the payload card of Revisão's pick A.** The
   prototype has no screen for it.
   - *Fallback:* P6-08 draws it under Portas' pick.
8. **A local folder that a cloud service syncs is accepted, and named** before he confirms, as the backup's is
   ([ADR-0025](0025-the-readings-of-the-backup.md) item 12). **Its limit against J-09, not tried yet:** the file that stands is
   itself moved to `.previous/`, and a new one takes its name. In a Google Drive for desktop folder a link he shared may then
   follow the old file into `.previous/`, and show the old version. His files' safety comes first, so the steps stay; part c's
   hand check settles it on a real Drive folder before P6-04 relies on such a folder.
   - *Fallback:* such a folder is refused.
9. **Auto-sync's exports step came with P6-04** (items 30 and 31). `doors.export` still refuses every unattended run.
   - *Fallback:* the step refreshes every kind.
10. **What an export leaves out.** Its reader has no Brain, so:
    - a code is written in the sources only. In a text, the code of one of the sources gives way to its title; any other
      becomes "um registro interno" and is not named, since it may be a task he only watches;
    - an address (`https://…`) stays as he wrote it, with a code that is part of it: changed, it would lead nowhere;
    - Brain 2's old forms (`A-0146`, `G1`, `P3.2`) stay as written, since they read as a paper size or a room as often as a code;
    - a goal's export has no tasks, and leaves out the win of a task he only watches; no proposal is in it, so no draft is;
      of its decisions, those in force; no person's name and no evidence, which may be a path on his machine;
    - what a reader cannot see in a text (control and reordering characters) is taken out, as in every text Brain hands
      over (`AgentText::Cleaning`).
    - *Fallback:* the texts exactly as written, codes and all; the names and the superseded decisions added to the goal's
      document.
11. **A file in the folder is Brain's only by its bytes.** The place of an export is free, or holds exactly what an export of
    the same kind and record wrote; anything else (edited, there before, a folder, a link, the name in another case) is his,
    and the export or the undo is refused by the file's name with nothing moved. A file he moved or deleted is not brought back.
    Bytes Brain knows are not enough: only the version that stands may be moved, so an older one he put back himself is his too.
    One exception: put back while the change that replaced it is still open, it is one of that change's two versions, so ending
    the change moves it to `.previous/`, its bytes kept.
    - *Fallback:* ask him whether to replace it.
12. **Every replaced version stays in `.previous/`**, not the last one alone, so undos go back one by one. A name holds the start
    of its file's digest. Nothing prunes them, and Brain deletes none, known to its database or not (an older copy may be back, or the folder renamed).
    Each is about 219 KB, almost all of it the page's styles, so a hundred are 22 MB. The answer of each export says where they
    are and that they add up; he may empty the folder, which an undo then says.
    - *Fallback:* keep the last few.
13. **The names say the kind and the code** (`brain-goal-1.md`, `.html`): several goals share the folder, and a title changes.
    In a folder of one goal the names are C-09's (item 26).
    - *Fallback:* the title in the name.
14. **A disk with no hard links (exFAT, FAT, some network drives) is refused as the exports' folder**, as a move's undo refuses
    one: a link is the only way in that cannot write over a file that takes the name meanwhile. So is a folder inside a repository.
    - *Fallback:* a rename there, with the risk said before he confirms.
15. **An export records first and moves the files after; an undo moves them inside its transaction.** Cut between the two, the
    export says `aguardando`, and Brain's own look, every 5 minutes, ends it, or an undo's leftovers. Each change is on record in
    the row (`destinations.local.moving`), flushed, before its first file moves, and the look acts on those alone. One whose
    files cannot go to their place says `falhou`, and the version before goes back. A folder he renames or removes during a cut
    leaves the change open at its old address: the look tries for as long as it is away, says why in the log once for each
    reason, and ends it if the folder comes back there. Exports to another folder do not wait for it.
    - *Fallback:* only the next export or undo ends it.
16. **Asking for Drive and sending there are two acts.** `doors.export` with `drive` (the folder's link) writes the local files
    and asks, and nothing leaves; the export then waits in Revisão, where `doors.export_send` is the door, behind
    `exact_payload`. The task's row puts the gate on `doors.export` itself: one command would then have a gate or none by its
    params, and its dialog would show a text whose file is not written yet, against item 5. "Não enviar" (`doors.export_drop`)
    takes the request back.
    - *Fallback:* one command, with a gate only when Drive is asked for.
17. **One yes is one send.** Spec/06 §2 lets a failed run be retried under the same yes. An export's is not: whatever stopped it,
    the next send is approved again, on a payload that now says what was found (the revision, the trash, a send nothing
    confirms). Only a run that never reached the agent goes on under the yes it had, and only while
    what he was shown is still what would leave. The export's code is in the payload, so no two exports share a yes.
    - *Fallback:* the runner's one retry, under the same yes.
18. **What Brain knows of the Doc is read from its runs, and kept nowhere else.** The register's row is written before the agent
    starts and the attempt when it answered, so a stop between any two steps is seen as what it is. `exports.links` and
    `exports.attempt_id` stay empty. The Doc is one for each kind and record, whichever folder he names later: the folder counts
    only when a Doc is made. After the reply is lost, Brain cannot know whether a first Doc was made: it says so, and asks him to
    look before he sends again.
    The same text exported again asks for a new look, since the Doc may have changed on Drive, where Brain does not see it.
    - *Fallback:* one Doc for each folder.
19. **A Doc that is not as Brain left it is written over only after he was told.** The agent looks first, and writes with the
    revision required. Another revision with the same text is no edit. In the trash or out of reach: nothing is written, and the
    next yes covers both ends, the same Doc if he brought it back, a new one (with a new link, which the warning says) if not.
    - *Fallback:* a Doc he edited is never written over, and he empties it by hand.
20. **The Doc holds the Markdown as plain text, signs and all**, since what is sent must be what he approved and what is read back
    must be comparable. The compare is of the whole text but the line ends at its end. The look, the comments and the suggestions
    are not compared, and the attempt says so (`read_back.not_compared`).
    - *Fallback:* the agent formats it, and only the words are compared.
21. **A text longer than the agent's prompt takes (10,000 characters with the instructions) is refused**. Nothing is cut and
    nothing is sent in parts: he takes the file to Drive himself. Every place that says where the export is (`Export::Drive#told`)
    says that it is held and why, never that it waits for his yes. Once P6-08 gives the export folder its editor, the words may offer a
    Google Drive for desktop folder as well.
    - *Fallback:* sent in parts, each read back.
22. **What the map's file says** (P6-03e, K-05): the totals, one table of the opportunities (area, process, stage, goal, ICE, declared
    hours) and one of the active processes with their computed hours, by `opportunities`' own read model. An opportunity stands once, with its
    active process wherever that one is: the page's columns now do the same, with the area it is of written on it. One table each, with the
    area as its choice, reads better than a section for each area once there are hundreds. The map shows no health, so the file
    has none.
    - *Fallback:* one section for each area.
23. **What it leaves out, it says, with how many:** discarded opportunities (the page's map still draws them), retired processes, and
    an ICE the agent suggested and he has not confirmed ("não confirmado"; one never rated says "sem ICE"). The problem, the suggestion, the people and the sources of an opportunity
    are never in it, and the file says that too.
    - *Fallback:* the discarded ones in the table, with their stage.
24. **On the panel the folder's switch is on and fixed.** The pick draws two free switches, but Drive is sent the text of the file in
    the folder (item 16), so an export with the folder off could only be refused. Drive's switch is off, with the way to
    Portas, while its door is closed.
    - *Fallback:* both free, and the export with the folder off refused in a toast.
25. **An export of an extension that is off keeps its name and its text,** and may still go to Drive or be undone. Whether its record
    changed since is not known then, and nothing is said of it.
    - *Fallback:* its key in place of its name, and "o registro mudou" as a caution.

26. **A goal has a folder of its own, or uses the general one** (P6-04, C-09). In its own the files are `brain-goal.md` and
    `brain-goal.html`, as the pick draws them; in the general one, which every goal shares, they keep the code (`brain-goal-1.md`),
    so nothing he already exported changes its name or its place. The folder is `goals.export_folder`, judged as the general one is, his
    in person, with its undo, and with no gate: it changes where files go, and nothing of the plan.
    - *Fallback:* a subfolder for each goal inside the general one, with C-09's names there too.
27. **One folder, one goal.** A folder another goal uses is refused by that goal's code, since both would write the same names. Where the
    files of a goal that has left still stand, the export is refused by its code too, and nothing moves. A removed goal put back
    after another took its folder uses the general one.
    - *Fallback:* both in one folder, with the code in the names.
28. **A change of folder moves nothing.** The export of before stays in the old folder with its own undo and redo, and the next one
    starts afresh in the new folder. The page says that the last one is "na pasta de antes".
    - *Fallback:* the files move with the folder.
29. **Where an export went is remembered for each record, and read from its own exports** (`Export.last_asked`), with no copy in the
    preferences. A goal never asks for Drive because another did. An agent that relays him may name only a Drive folder he already gave
    for that record, of any kind: a new one is his to give, on the screen. This narrows item 16.
    - *Fallback:* remembered for each kind, as J-03 says it, with any folder in a relay's words.
30. **Auto-sync writes again only what stands** (`export_refreshed`, an autonomous change of the system's, with its undo): a goal he
    exported, where its next export would go, when its text is another by now. It makes none for a goal never exported, one whose
    export he undid, or one whose folder he changed and did not export to yet. A refresh he undid stays undone until the goal
    changes again. A file of his, or a folder that is away, is left as it is, and the round says so by the goal's code. What stands
    is read in the folder, not only in the database. A file he took away is not put back: of the two, the one left is refreshed alone;
    with neither there (an empty folder where a disk was looks the same) nothing is written, and the round says so once for that
    export. His own Exportar writes both again, and files that come back with their disk are refreshed as before.
    - *Fallback:* a goal with a folder is exported by the first round, with no Exportar of his.
31. **A refresh never sends to Drive.** What waited for his yes still waits, with the new text; what was sent asks for nothing more. With the
    Markdown taken away it waits held, as there is nothing to send. While
    a send of that goal is under way, the refresh waits for the next round. Every version it replaces is kept (item 12), at about
    219 KB each ([Q-115](../plan/QUESTIONS.md)).
    - *Fallback:* a request that waits keeps its goal out of the round.
32. **After a restore, a first send says what this Brain may not know.** The Brain that came back is of a copy, and what was sent after that
    copy has no row in it. So while a send would make a new Doc, and no run read one back since the restore, the gate and Revisão say the
    copy's date and that a Doc may be in the folder already. With several restores the date is the oldest copy's. A goal made after the restore
    is not warned about. Brain neither looks for that Doc nor takes one over: the door has no tool that searches a folder, and the
    title alone does not say whose a Doc is.
    - *Fallback:* the door's list gains a search tool, his consent is asked again, and a Doc of that title is offered to him.

## Consequences

- The HTML file carries its own policy: no request leaves it, and no script runs in it but Brain's, by its digest.
- In the Markdown a bare address is not a link in GitHub's reading of it. A program that looks for addresses after the
  escapes are read (remark's does) still links one, to the address as written.
- The page's controls answer the mouse and the browser's own keys. The keys of Brain's pages (E-02) are not in it: its reader
  does not know them.
- A file is dated, and its name does not change from one export to the next (E-18, J-03).
- An official extension never names a Core constant (N-02), so its builder makes the document with
  `Brain::Extensions::Exports`, and the page of its kind asks there for the panel (P6-03e). A builder may still answer its two
  texts whole, as P4-12 built it: Brain cannot tell then whether the record changed since.
