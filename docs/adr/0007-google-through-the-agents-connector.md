# 0007 — Google through the agent's connector

**Status:** accepted (owner ruling of 2026-11-30, [QUESTIONS](../plan/QUESTIONS.md) Q-01). Supersedes
[0005](0005-google-through-user-oauth.md). **Amended:** §6's on-demand backup copy through the agent is dropped by N-12
(2026-12-11).

## Context

Brain writes to Google for focus blocks (Calendar), exports and backups (Drive) and opportunity one-pagers (Docs), and
it reads calendar busy time. Any app that calls Google's APIs itself must be registered with Google: "Any application
that uses OAuth 2.0 to access Google APIs must have authorization credentials that identify the application to
Google's OAuth 2.0 project" ([Google](https://developers.google.com/identity/protocols/oauth2/native-app)).

Brain 2 met that rule in two ways:

- **Its own calls** (focus blocks in `gcal.py`, the Drive backup in `backup.py`) use a client that each user creates in
  a Google Cloud project of their own. J-01 forbids this: "never ask for GCP setup."
- **Its reads and its opportunity Docs** go through the agent's Google connector (`[oppdrive].tools`). Whoever built
  that connector registered it.

ADR-0005 proposed a third way: one client, registered once by the maintainer and shipped with the app. The owner chose
Brain 2's second way for everything, focus blocks included: "If the agent can do that for us, then use the agent's
connector here too!"

## Decision

1. **Brain never signs in to Google.** It holds no Google client, token or key, and `Outbound` has no Google purpose.
2. **Reads** (busy time, Drive, Docs, Gmail) are snapshots the agent takes with its read connectors, the same as every
   other source ([spec/07](../spec/07-agents-and-pipeline.md) §1).
3. **Writes are door runs**, in four steps:
   1. Brain computes and stores the exact payload, and the owner approves it ([spec/06](../spec/06-doors.md) §2).
   2. Brain starts the agent with that payload and **only that door's tools** allowed.
   3. The agent reports what it did (IDs, links). Brain stores the report as data, never as markup.
   4. Where the tools allow, the agent reads the result back, and Brain compares it with the payload.
4. **The owner keeps the tool list for each door** (calendar, drive, docs), as in Brain 2's `[oppdrive].tools`.
   `agent allow` never adds a tool that writes outside the machine.
5. **Capabilities are detected, not assumed.** Conexões › Google shows what the agent's connector can do for each
   door. A door that lacks the tools it needs stays off, and the screen gives the reason.
6. **Fallbacks without a connector:**
   - Foco: the `.ics` download.
   - Exports: the local folder.
   - Backups: the weekly copy goes to the local backup folder. When the owner points that folder at a Google Drive for
     desktop folder, Google uploads each copy and Brain needs no credentials. On demand, the agent can also send a
     copy if its connector can upload a binary file.
7. **Unattended runs follow D-10.** Auto-sync writes the calendar only through the one declared unattended action:
   `focus`'s `remove_closed` deletes the future, marked focus blocks of closed tasks, each with an undo (P-11,
   [ADR-0003](0003-autonomy-approvals-and-undo.md) Amendment). Apart from that action, the opportunity door is the
   only one that acts unattended, because it is approved once (J-05).

## Consequences

- There is no Google registration, review, token or maintainer dependency. Connecting Google is the owner's step
  inside his agent, never a Cloud project.
- Google features depend on the agent and its connector. A connector that cannot write leaves that door off.
- Each write is an agent run. That is slower, and it needs the agent's restricted mode (P0-06) when nobody is present.
- If a calendar tool cannot set `extendedProperties.private`, the mark goes in the event description
  (`brain:FOCUS-####`). The rule "never touch an unmarked event" then reads that mark.
- The egress register records each door run: the agent, the tools used and the payload digest. The connector's
  traffic belongs to the agent. With every door closed, Brain still makes zero outside requests.

## To prove in P0-07

For each agent the owner uses, with its Google connector:

- **Calendar:** read busy time; create, change and delete an event; set a private mark.
- **Drive:**
  - create a folder;
  - upload Markdown and HTML at a realistic size, and a binary file (a backup zip);
  - replace a file's content and keep its revision, **with the same file ID** (J-09: never trash and create again, the
    link would change). If the connector cannot, record the fallback: a Google Doc rewritten through
    the Docs tools, or a Google Drive for desktop folder.
- **Docs:**
  - create a Doc;
  - write and rewrite named ranges `brain:*`;
  - leave suggestions, as Brain 2 already does (the Docs API supports `writeMode: SUGGEST`, per
    [Google](https://developers.google.com/workspace/docs/api/how-tos/suggestions));
  - read the result back.
- **Unattended:** each of these in the agent's restricted mode, with only that door's tools allowed.

## Proved in P0-07

Full evidence, with the run ledger and which operation ran in which mode: [`google-connector.md`](../reports/google-connector.md).
On Claude Code's connector (the only agent here with one: Hermes and Cursor have none, Codex is not installed):

- **Calendar:** create, change, delete and read back ✓, interactively and in restricted mode. Busy time ✓ by a rule:
  `list_events` omits `availability` and `transparency` for a busy event and sets them (`AVAILABILITY_FREE`,
  `transparent`) for a free one. The private property ✗ (no tool input), so the mark is `brain:FOCUS-####` in the
  description, and it round-trips.
- **Drive:** a folder ✓; Markdown (36,691 bytes) and HTML (about 41 KB) ✓ in both modes, but the agent once wrote the
  HTML at half size and the connector stored it, so every write is compared; a binary ✗ (three attempts, none stored
  what it was given, because the bytes pass through the model); **replacing a file's content with the same ID ✗**
  (`update_file` has no content input). The fallbacks are the ones above: a Doc rewritten through the Docs tools (for
  the Markdown export), or a Google Drive for desktop folder (for the HTML export and backups).
- **Docs:** create (through one Drive tool), write and rewrite named ranges `brain:*`, suggestions (`SUGGEST`), read
  back and a refused stale revision ✓, the writes in both modes.
- **Unattended (restricted mode, only that door's tools):** these ran: the four calendar tools, `list_events`, Drive
  `create_file` (folder, Markdown, HTML), `get_file_metadata`, `download_file_content`, `list_file_revisions`,
  `search_files`, `trash_file` (when listed), and the Docs writes above. A tool outside the list was refused. **Not run
  in restricted mode:** the binary (it fails in both modes) and a change to an unmarked event (the mark check is
  Brain's).

Detection (§5) therefore reads the tool inputs, not the connector's name: "replace content" needs a content input on
`update_file`, and "private mark" needs `extendedProperties` on the calendar tools.

## Amendment (#400, interpretation, 2026-12-27)

With two agents connected, each has a connector and an account of its own. The interpretation, which the owner can overrule:

1. **One rule says which agent runs the doors**: the first connected one that Brain can hold to a door's tools alone
   (`Doors::AgentRun.agent`). Sondar asks that one.
2. **An answer is of the agent that gave it.** One of another agent (it was the first then, or it is not connected now) neither
   offers a door nor refuses it, and Conexões says whose it is and to check again.
3. **The gate names the agent, and the yes is to it.** The payload has the agent (the calendar), or the destination he approved
   does (Drive), so another one never runs under that yes: he is asked again.
4. **Reading his sources is not a door's run.** The agent he talks to reads them, whichever it is, so the setup says whose
   connectors the check saw.
   - *Fallback:* he picks the doors' agent on Agentes, a choice of his own that this rule then reads.
