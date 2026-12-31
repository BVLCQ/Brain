# What Brain is

Brain ("Segundo Cérebro") is a personal second brain for professional work. It runs on its owner's computer and
keeps:

- what the owner must do, what others owe them, and what they only watch;
- decisions and wins, with where each came from;
- goals, projects and deliverables, with progress computed from the work;
- a portfolio of processes and improvement opportunities;
- meetings, notes, documents and conversations, as the originals plus what was extracted from them;
- a memory the owner and their coding agents can ask questions of.

Brain **observes and organises**. It does not work for its owner in the outside world. It does not send messages
in the owner's name or move cards in other tools. The only exception is a few narrow **doors**, each one explicit and
logged, with an undo or a notice that it has none.

Brain 3 rebuilds Brain 2 (a Python CLI with a terminal UI and a single-file HTML panel) as one Rails application. The
reasons for the rebuild were these:

- the wiring had grown too dense (several services, a bridge daemon, command strings everywhere);
- a non-developer could not finish the install;
- the command-line contract had turned into noise.

## Who uses it, and how

- **The owner** uses the web app, mouse-first and keyboard-complete ([`keyboard.md`](../design/keyboard.md)).
- **The owner's coding agents** (Claude Code, Codex, Cursor, Hermes, and others) use the same actions through the
  `brain` CLI and the MCP server. They read the owner's sources (Slack, tracker, mail, calendar, Drive, meeting
  notes) with their own connectors, hand Brain snapshots of what they read, and do the judgement work: classify,
  extract, summarise, propose.
- **Auto-sync** is the routine that runs with nobody present. It does the mechanical steps, and runs an agent
  restricted to Brain's own tools.

## Principles

1. **Private by construction.** The owner's records stay on the machine unless the owner chooses otherwise. Every call
   Brain itself makes goes through one outbound gateway that checks it against the settings and logs it (J-07): the
   chosen memory provider's model list and hosted decider, updates, the extension catalog, packages and repositories,
   the memory installers, and the hosts allowed to an extension. Each door run is logged too. What others send is not in
   that log, and Privacidade says so: the memory server's own calls to the chosen provider (P-18), the coding agent's
   traffic with its maker and through its connectors, git's fetches, the pages an authorised phone opens, what the
   memory's programs download, a native extension's own connections, and a synced folder's copies.
2. **Facts have provenance.** Every fact says where it came from (`doc`, `observado`, `declarado`, `sem-fonte`) and
   when it happened. "Não consta" is a valid answer; inventing memory is the one unforgivable error.
3. **The model computes; the LLM judges.** IDs, progress, lateness, health, scores and schedules are code. The LLM
   extracts, classifies, drafts and judges.
4. **Smart, visible, undoable autonomy.** The agent acts alone only on hard evidence and inside Brain. Everything it
   did alone is listed daily with one-click undo. What Brain sends out or what changes the plan's structure needs the
   owner's yes ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)).
5. **Show the work, not the machinery.** No command lines, ports or tokens on screen. Jobs show their steps live,
   and the activity drawer says what happened in plain Portuguese.
6. **One of everything.** One process, one database, one command layer behind three faces, and one editor per fact.

## Glossary

| Term | Meaning |
|---|---|
| owner | the one person whose Brain this is (single user) |
| task (`TASK-####`) | an action. Its list is one of: `mine` (the owner owes it), `waiting` (someone owes the owner), `watching` (context only, never chased) |
| decision (`DEC-####`), win (`WIN-####`) | records with provenance; a win is a delivery |
| goal (`GOAL-#`), project (`PROJ-#`), deliverable (`PROJ-#.#`) | the planning tree; changing its structure is gated |
| process (`PROC-####`), opportunity (`OPP-####`), area | the portfolio |
| proposal (`PROP-####`) | something the agent suggests and the owner accepts or rejects |
| question (`ASK-####`) | something the agent asks the owner, with a dialog thread |
| focus plan (`FOCUS-####`), publication (`PUB-####`), feedback (`FB-####`) | door records |
| original | an immutable source file: upload, snapshot, transcript, document |
| artifact | the agent's structured extraction of an original |
| event | one immutable line of history: who, what, when, provenance, source |
| door | a narrow, approved, logged write to the outside world, with an undo or a notice that it has none |
| presence | who is on the other end of a request: the owner, an agent in an interactive session, or nobody (Auto-sync) |
| Auto-sync | the unattended routine (Brain 2 called it "noturno") |
| team hub | a separate team product; a Brain client for it is outside Brain 3's plan (N-11; section I of the decisions) |
| device ("aparelho") | a phone the owner authorised, once, at the computer (N-14) |
| harness | a coding agent wired to Brain (CLI, MCP, recall hook) |
| extension ("extensão") | a feature outside the Core: official (in this repository), declarative (from the catalog or the user's agent) or native local (developer mode); see [spec/11](../spec/11-extensions.md) |
| Core | what every extension depends on: the trust boundary, the shared data and the daily loop (N-01) |
| demo | the fictional bakery "Forno & Farinha" and its cast, used for every example, test and screenshot |
