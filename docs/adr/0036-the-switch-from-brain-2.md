# 0036 — The switch from Brain 2, and the way back

**Status:** accepted (interpretation of B-10, C-07, C-08, N-02, N-10, spec/09 §4; P9-03a). The owner may overrule any item; each names its fallback. The options
of each are in [the checklist](../plan/checklists/P9-03.md).

## Context

Brain 2 starts by itself on the owner's computer: services of the system or a line of the crontab, and a bridge that its icon opens. The switch has to
stop them on his yes and be able to put them back at any moment, even after a cut, a restart or a restore. They are another program's files, in folders that are not Brain's, and
the maps of Brain 2 ([`../reference/v2/`](../reference/v2/README.md)) do not settle the name of every one.

## Decision

1. **The disk says what was taken, not the database.** Each switch has a numbered folder in `brain2-switch/`, in Brain's data folder, with a copy of each file and a
   journal. A restore moves `storage/` and `files/` alone (ADR-0025 item 13), so an older database forgets nothing. The folders are never deleted.
   - *Fallback:* the same in the events, which a restore would take back.
2. **Copy, journal, let go, take away, in that order, each flushed.** Whatever is out of its place is in the journal, and the way back finds each thing in place or
   puts it there. So a job is taken up, or given up for the other one, from any point.
   - *Fallback:* rename each file beside itself; nothing here proves that the system ignores it there.
3. **The extension recognises, the Core acts.** `running` gets the texts the Core read and answers names (N-02). A service is Brain 2's by the start of its name **and** by the folder inside
   it. One that has the name and does not say its folder stops the switch. One that only names the folder is his, is told, and stays.
   - *Fallback:* the names alone, which would stop another instance's.
4. **A bridge is closed only when its command names the folder**, with the system's polite signal, and never forced. `serve.json`, which holds its token, is not read.
   - *Fallback:* the number in `serve.json`, which the system may have given to another program.
5. **Two jobs, no undo in the drawer.** Each event says why, and names the other job. An undo there would start another program with no gate read.
   - *Fallback:* an undo that opens the gate.
6. **The way back turns this Brain's Auto-sync off first, and the switch does not turn it on.** A round that is at work then is waited for. Between the two there may be nobody at work, and the page says so; there are
   never two.
   - *Fallback:* the switch turns it on, against what the import promised (P9-02).
7. **What Brain 2 wrote since the import is offered before any gate**, by the fingerprint his import was bound to.
   - *Fallback:* a line of the gate alone.
8. **Every tool goes through one runner and every file through one home** (`Brain2::Computer`). The home is the owner's only in an installed Brain. The tests hand both, and a
   command the fake does not know fails them.
   - *Fallback:* none.

## Consequences

- A computer whose `crontab -l` fails with the code it uses for "there is none" is read as having none: the program says which only in words.
- Extended attributes of a service's file are not kept: its bytes and its mode are.
- The next parts (the agents, the names, memory) add their steps to the same two jobs and their entries to the same journal.
