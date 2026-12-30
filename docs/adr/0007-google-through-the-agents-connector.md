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

## Amendment (P4-13h, interpretation, 2026-12-28)

Brain started the doors and the check with Claude Code's `--strict-mcp-config`, which
[turns the claude.ai connectors off](https://code.claude.com/docs/en/agent-sdk/claude-code-features). P0-07 proved the doors without that
flag. Q-70's answer B decides the repair, which the owner can overrule item by item:

1. **A door he approved, and the check, load his connectors** with `--setting-sources=` in the flag's place, as a round that reads
   ([0019](0019-the-readings-of-sources.md) item 43, with the source of that argument). They keep `--tools ""`, `dontAsk`, no hook, no Brain.
2. **A door's turn is handed what its act needs, and the other tools known to write are refused by name**: each extension's list and the other
   doors' tools (0019 item 42), and what publishes and comes with Claude Code. A
   [refusal beats what is allowed](https://code.claude.com/docs/en/permissions), and it names a tool on any server, so the names of what the
   turn was handed are left out of it. Another server's tool of one of those names is held by the allow-list and `dontAsk` alone. A look is
   refused the tools that write, its own door's too; a Doc's turn is refused the one that trashes (J-09), and a file's has it only to replace what
   a failed attempt left.
3. **The check is refused only what publishes**: a refused tool is taken from what the agent sees, and the check asks what it sees. It has nothing
   allowed, and `dontAsk` [denies what would ask](https://code.claude.com/docs/en/permission-modes). That page also says that what needs no
   approval still runs, and not which of a connector's tools that may be. So the check is not proven unable to call one.
4. **An answer with no tool of Google's, Gmail's included, is no answer.** It fails and says what to do. One kept as good before this is read the
   same way.
5. **What runs with nobody there keeps the strict flag until P4-13i** (D-10, Q-70), held by a constant in the code
   (`Doors::AgentRun::CONNECTORS_ALONE`). Once its agent answered a look and none ended well in the last 7 days, the step is skipped and says
   both that the look failed and that in a round Brain does not free the connector yet. No agent is asked until those days are over.
   - *Fallback:* no agent is asked at all until then.
6. **No artifact is published by any of these runs**: `"enableArtifact": false` in the settings Brain passes, which
   [no other source turns back on](https://code.claude.com/docs/en/settings). It is documented for the Artifact tool. Of the
   `claude-artifacts` server it says nothing, so that one is refused by name too.

The refused names make a door's arguments longer: about 6,300 characters beside the prompt, 5,800 of them the names. That fits every system
Brain runs on. macOS takes 1 MiB in all; Linux takes [128 KiB for each argument](https://man7.org/linux/man-pages/man2/execve.2.html), and WSL2 is
[a Linux kernel](https://learn.microsoft.com/en-us/windows/wsl/compare-versions). Windows' own
[32,767 characters for the whole line](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw)
would count only if the `claude` found under WSL2 were a Windows program.

**Not seen by anyone yet:** a run of Brain's with a real connector, started like this. P4-13i is where the owner sees it, the check first.

## Amendment (P6-10, interpretation, 2026-12-29)

1. **The `google` extension declares one door, `docs`.** Decision 4 names three, calendar, drive and docs, from before the features that send. Foco
   and Pastas de oportunidade came with doors of their own (O-07), each with its list of tools, and no send ever went by `calendar` or `drive`. A
   switch that opens nothing asks a consent for nothing, so both are gone, as `exports` is (spec/06 §1). The owner's list for each door stands.
   - *Fallback:* one is declared again the day a send goes by it, with that send's tools. Declared as it was, a row left on from before would be
     open with nobody asked.
2. **No file's turn trashes to write again.** The amendment of P4-13h (item 2) names a file whose failed attempt is replaced: that payload,
   `drive_file`, and its retry were called by nothing and are gone. A Doc's turn has no tool that trashes (J-09). The `docs` door still lists
   `trash_file`: taking it off would change the declaration, and void the consent the owner gave.
