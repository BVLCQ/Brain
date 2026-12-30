# 0036 — The switch from Brain 2, and the way back

**Status:** accepted (interpretation of B-10, C-07, C-08, N-02, N-10, spec/09 §4; P9-03a, and P9-03b for items 9 to 16). The owner may overrule any item; each names its fallback. The options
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
    - *Fallback:* left and said, for him to mend by hand.
16. **What is kept goes with the data only by a yes of its own.** Desinstalar with "Apagar também meus dados" says what is kept of Brain 2 and refuses until he ticks that it goes too: an entry whose agent is gone for good has no
    other end, and uninstalling has to stay possible.
    - *Fallback:* no such tick, and his data folder left to delete by hand.

## Consequences

- A computer whose `crontab -l` fails with the code it uses for "there is none" is read as having none: the program says which only in words. On the way back, one that comes empty and was not left empty is never written over: he is told.
- After the way back the page still looks: routines that are gone, or were on and are not, are said. An installed Brain alone looks; a checkout says that it cannot tell.
- Extended attributes of a service's file are not kept: its bytes and its mode are.
- The next parts (the names, memory) add their steps to the same two jobs and their entries to the same journal, as the agents' did: "Completar a troca" offers it to who switched before.
- What he allowed inside an agent goes by the server's name, so what was for `brain`, a server that only read, is of this Brain after the switch, and this one writes too. Brain neither reads nor writes those lists; the gate says it over
  everything else, and the way back's says it too.
- Brain 2's recall hook is in its own folder (`.claude/settings.local.json`), not in an agent's home, so neither job touches it. An agent opened inside that folder goes on with Brain 2, and the gate says so.
- A Claude Code project's own servers (its local scope), and a server he registered by hand under another name, are not looked for.
