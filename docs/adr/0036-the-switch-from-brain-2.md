# 0036 — The switch from Brain 2, and the way back

**Status:** accepted (interpretation of B-10, C-07, C-08, H-02, N-02, N-10, spec/09 §4; P9-03a, P9-03b for items 9 to 16, P9-03c for items 17 to 25, and P9-03d for items 26 to 30). The owner may overrule any item; each names its fallback. The options
of each are in [the checklist](../plan/checklists/P9-03.md).

## Context

Brain 2 starts by itself on the owner's computer: services of the system or a line of the crontab, and a bridge that its icon opens. The switch has to
stop them on his yes and be able to put them back at any moment, even after a cut, a restart or a restore. They are another program's files, in folders that are not Brain's, and
the maps of Brain 2 ([`../reference/v2/`](../reference/v2/README.md)) do not settle the name of every one.

## Decision

1. **The disk says what was taken, not the database.** Each switch has a numbered folder in `brain2-switch/`, in Brain's data folder, with a copy of each file and a
   journal. A restore moves `storage/` and `files/` alone (ADR-0025 item 13), so an older database forgets nothing. The folders and the copies are never deleted; an agent's entry is (item 14).
   - *Fallback:* the same in the events, which a restore would take back.
2. **Copy, journal, let go, take away, in that order, each flushed.** Whatever is out of its place is in the journal, and the way back finds each thing in place or
   puts it there. So a job is taken up, or given up for the other one, from any point.
   - *Fallback:* rename each file beside itself; nothing here proves that the system ignores it there.
3. **The extension recognises, the Core acts.** `running` gets the texts the Core read and answers names (N-02); where the address of a program leads, through its links, it asks the Core. A
   service is Brain 2's by the start of its name **and** by the folder inside it, and the system knows it by the `Label` inside the file. A path under another folder that holds Brain 2's program makes it another's. One that has the
   name and says no folder stops the switch, and so does a marked line of the crontab whose folder is not plainly there. A service or a line that only names the folder is his, is told, and stays.
   - *Fallback:* the names alone, which would stop another instance's.
4. **A bridge is closed only when its command leads to the folder**, by its own address or through a link, with the system's polite signal, and never forced. Who they are is asked again once the routines are out, and a signal goes
   only to the program that has, at that moment, that number **and** that command: the system gives a free number to another. A command that leads to no Brain 2 stops the switch. Between the last look and the signal there is still an instant that no tool of the system closes.
   `serve.json`, which holds its token, is not read.
   - *Fallback:* the number in `serve.json`, which the system may have given to another program.
5. **Two jobs, no undo in the drawer.** Each event says why, and names the other job. An undo there would start another program with no gate read.
   - *Fallback:* an undo that opens the gate.
6. **The way back turns this Brain's Auto-sync off first, and the switch does not turn it on.** The step that puts things back makes sure of it itself, each time it runs, since it may be taken up days after the
   step before it, with Auto-sync on again. A round that is at work then is waited for. Between the two there may be nobody at work, and the page says so; there are
   never two.
   - *Fallback:* the switch turns it on, against what the import promised (P9-02).
7. **What Brain 2 wrote since the import is offered before any gate**, by the fingerprint his import was bound to.
   - *Fallback:* a line of the gate alone.
8. **Every tool goes through one runner and every file through one home** (`Brain2::Computer`). The home is the owner's only in an installed Brain. The tests hand both, and a
   command the fake does not know fails them.
   - *Fallback:* none.
9. **An agent's own config says which name Brain has there, and the journal says it for the rest** (`Harness::Named`, `Brain::ServerName`). Our entry is the one that reads that agent's token
   file, whatever its name. So an agent the switch left, one connected after it, an older database and a cut all read true. A new agent gets the name of now, or `brain3` where `brain` is somebody else's.
   - *Fallback:* the constant, changed in a release, for everybody on the same day.
10. **One write of an agent's file takes Brain 2's entry out and gives ours its name**, after the journal has that entry, flushed. The skill follows, written under the new name before it leaves the
    old one. An agent is before or after, and each run judges it anew from its file.
    - *Fallback:* two writes, with a moment in which `brain` is nobody.
11. **Brain 2's entry leaves every agent, connected here or not**, as spec/09 §4 says, and the gate says which are left with no Brain. An agent that read Brain 2 after the switch would answer with facts that stopped on
    that day and say nothing of it.
    - *Fallback:* only those that are connected here; the others named and left.
12. **An entry is this Brain 2's when it runs a `brain` asked for `mcp` alone, for this folder**: by the `BRAIN_HOME` in the entry, since one program may serve many folders, else by where the program is. That key is all that is read
    of its `env`. Any other `brain` is left and said, and so, whole, is an agent whose entry or skill of ours was changed by hand.
    - *Fallback:* the name alone, which would take another program's.
13. **Only Brain 2's own entry is kept of an agent's file**, in the journal (0600 in a folder 0700). A copy of the file would hold other programs' tokens. No event, page, error or log has any of it.
    - *Fallback:* none.
14. **An entry is kept exactly while it is not back in its agent.** The way back clears the name first, and its last step reads each agent's file again: an entry that is there leaves the journal, with the values of its
    `env`; one that is not stays. An agent he changed, whose file he closed to writing, or that left this computer holds nothing else: the routines, the crontab and the others are back, the job ends with a warning, and the step and
    the page say that the entry is still kept and what to do. "Voltar para o Brain 2" stays there for it, and does only that: no routine, no line and no Auto-sync is touched twice. A new switch goes on in that same journal, so
    the entry never stays in one that nobody reads. An agent whose file cannot be read stops the job, to be tried again, with everything else back.
    - *Fallback:* the whole way back open until every agent is back, which would say that Brain 2 is not on when it is.
15. **Brain's own entry is known by the token file it reads, with or without a record of the agent.** An older database restored forgets that an agent was connected; its file does not. An entry that reads none of ours is said to be one that
    Brain does not recognise, never somebody else's.
    Every Brain 3 of a computer names the same token file, so the entry says that it is a Brain 3's and the mark beside the token says whose ([ADR-0016](0016-the-readings-of-connecting-agents.md) item 26). An agent that
    another one took, or whose mark and token prove nothing here, is left whole in the switch and in the way back, and said; Conectar here is the way out.
    The way back asks it only of the entry named `brain`: with another's `brain3` alone there, Brain 2's goes back beside it.
    - *Fallback:* left and said, for him to mend by hand.
16. **What is kept goes with the data only by a yes of its own.** Desinstalar with "Apagar também meus dados" says what is kept of Brain 2 and refuses until he ticks that it goes too: an entry whose agent is gone for good has no
    other end, and uninstalling has to stay possible.
    - *Fallback:* no such tick, and his data folder left to delete by hand.
17. **A name is what a person reads or types; the rest is an identifier and stays.** "Brain" is taken by the icon, the messages, the manifest, the program that the browser names, and `brain`. The service's label, the bundle IDs, the
    marks (Windows' registry one included), `brain3.desktop`, the port, the folders, the Compose project and `brain3` in the agents' configs stay: each is how Brain finds its own later, or what he pinned.
    - *Fallback:* rename them all, with a migration of each and its way back.
18. **The journal says the app's name, as it says the agents'** (`names_at`, `Brain::AppName`). The app, the launcher and the CLI read it from the disk; `script/install`, which is shell, asks the release it just installed
    (`brain3 icon install`, `brain3 icon name`). So an install, an update and an older database agree, and an older version's way back, which closes the journal, gives the name back too.
    - *Fallback:* a file of its own with the name, a second truth to keep in step.
19. **Brain 2's icon is set aside, whole.** It is recognised by the mark and by the folder it opens, wherever Brain 2 puts icons, and renamed into the journal's folder under a name no system takes for an app, after the journal has its
    place. Left there, he would have two icons called "Brain", one of which opens a Brain that is stopped, and turns it on.
    - *Fallback:* left, with this app going on as "Brain 3".
20. **While somebody else has the name, this app keeps "Brain 3".** An app called "Brain" of nobody's, of another Brain 2 or one that the system does not let go, in either folder, is left and said. "Completar a troca" gives the name once it is gone.
    - *Fallback:* "Brain" beside the other one.
21. **`brain` is taken only from a link to this Brain 2's program, or from nobody**, with the link's address kept. `brain3` always answers.
    - *Fallback:* `brain3` alone, for ever.
22. **What he took away is not made again**: an icon he deleted (B-19) or, after the switch, the command. The one exception is item 24.
    - *Fallback:* made at each switch, as the installer does.
23. **On the way back the name goes first and Brain 2's things after**, each leaving the journal only once it is in its place. Another in the place, or a system that refuses, holds nothing: it stays kept, is said, and "Voltar para o Brain 2" stays for it, as an agent's entry (item 14).
    What the switch made or renamed of this Brain's own and the system does not let go is owed too, in words of its own, and never counted as Brain 2's.
    - *Fallback:* the whole way back open until each is back.
24. **Brain 2's icon never leaves him with none in silence.** When this Brain has no icon and Brain 2's is about to leave, the switch makes one ("Brain", or "Brain 3" while the name is somebody else's), the gate says so before his yes, the
    journal knows it, and the way back takes it once Brain 2's is there again. With the window that a browser installed there (spec/08 §3, one icon is enough) none is made, and he reads that the window opens this Brain. If his icon goes
    between his yes and the job, Brain 2's stays.
    - *Fallback:* Brain 2's icon left, with this app going on as "Brain 3".
25. **The gate looks at the icon before it promises.** Ours is looked for in the system's Applications as in his, and in each place of a Linux desktop, and takes the name where it is. In a folder that is closed to this Brain it stays
    "Brain 3": the gate, the step and the page say so and why, and the switch is not complete. One he gave a name of his own keeps it.
    - *Fallback:* a second icon in his own folder, beside the one that stays.
26. **The memory's step asks for what is missing, and no more.** The import already asks this Brain's memory for its records, as every record written here does. The step counts what the memory has not, by Brain's own account, and asks the
    usual sync for it; with nothing missing it says so. It clears nothing and sends nothing again. It names no extension: any memory provider is asked the same way (N-02). It waits for nothing, and no state or fault of the memory stops the switch.
    - *Fallback:* a whole rebuild at each switch, which in full mode is a second bill for the same reading.
27. **A yes to the LLM's cost does not cover an import** (Q-145's reasoning; amends ADR-0027 item 29). Given on an almost empty Brain, it would have let the LLM read years of history at a cost nobody had shown. The import ends it in its own
    transaction, and its gate says so. An import and a job that sends the whole memory again refuse each other, and a renewal cut before an import and taken up after it reads by no LLM.
    An ended yes comes back from no saved copy of the memory's account (a renewal's way back, a kept Brain): it is judged where the copy is written back, by this Brain's own row, by the moment the import brought its records, and by a restore since.
    - *Fallback:* the yes covers it, and the import's gate gives the estimate.
28. **The switch never carries the money's yes.** The gate says that it is not one, the step says how many documents wait and the estimate, and the page shows "Abrir Memória" for as long as the yes is missing. The estimate and the yes are Memória's, where the exact payload is bound.
    - *Fallback:* a second gate at the end of the switch, the same preview in two places.
29. **On the way back this Brain's memory stays**, as everything done here does, and Brain 2 goes on with its own. A rebuild at work goes to its end, since a step never stops halfway, and what enters this Brain later is still read under a yes that stands, or under the rebuild's own. The gate says each apart, and both when both are so.
    - *Fallback:* the way back ends the yes, and he pays the rest by a new one.
30. **The page reads the memory as it is now**, so who switched before this part is told the same, and "Completar a troca" is not offered for the memory alone: the sync has done it by itself, or it waits for something that a switch cannot give. The memory has nothing in the journal, because nothing of Brain 2's was moved.
    An extension whose provider does not load, or fails at a question, leaves the memory "unseen": both gates, the step and the page say so, and the switch and the way back go on.
    - *Fallback:* offered until the step has run once.

## Consequences

- A computer whose `crontab -l` fails with the code it uses for "there is none" is read as having none: the program says which only in words. On the way back, one that comes empty and was not left empty is never written over: he is told.
- After the way back the page still looks: routines that are gone, or were on and are not, are said. An installed Brain alone looks; a checkout says that it cannot tell.
- Extended attributes of a service's file are not kept: its bytes and its mode are.
- The installed window keeps its `id`, `start_url` and `scope`, so it is the same app. Its name is the browser's to change, some with his yes and some never, and Brain says so instead of asking him to install again.
- macOS may keep a program from another's app in `/Applications` (App Management). That is a refusal like any other: the icon stays, and he is told to take it out himself. No test here has the real system's answer.
- The phone's address has no name of Brain's in it (it is the computer's in Tailscale), so nothing changes there.
- The memory's trouble that the step and the page tell is what Brain's own watch saw last, up to five minutes before: neither asks the server.
- What he allowed inside an agent goes by the server's name, so what was for `brain`, a server that only read, is of this Brain after the switch, and this one writes too. Brain neither reads nor writes those lists; the gate says it over
  everything else, and the way back's says it too.
- Brain 2's recall hook is in its own folder (`.claude/settings.local.json`), not in an agent's home, so neither job touches it. An agent opened inside that folder goes on with Brain 2, and the gate says so.
- A Claude Code project's own servers (its local scope), and a server he registered by hand under another name, are not looked for.
