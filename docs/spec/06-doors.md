# 06 — Doors: the only writes to the outside world

A door is a narrow write to a system outside the machine. Each door is approved, logged and undoable. Brain 3 has
these doors:

- Foco (Google Calendar);
- Exports (local and Google Drive);
- Backup;
- Opportunity folders (Google Drive and Docs);
- Feedback (GitHub issues);
- later, the team hub ([`10`](10-team-hub-client.md)).

Two Brain 2 doors are gone: Slack messages (J-02) and framework upstream (A-09).

## 1. The outbound gateway (J-07)

- `Outbound` is the only code that talks to a non-loopback host ([`01`](01-architecture.md) §7).
- Every call has a purpose, and the policy allows or refuses it before any byte leaves.
- Every call is written to the egress register.
- **With every door closed and memory in a local setup, Brain makes zero outside requests.** The privacy suite
  proves this per door state and per memory mode.

## 2. The door contract

Every door has the following:

| Part | Rule |
|---|---|
| switch | Configurações › Portas: off by default, with what the door does in one sentence |
| connection | for Google: Conexões › Google ([ADR-0005](../adr/0005-google-through-user-oauth.md)); for GitHub: device-flow login |
| approval | `exact_payload` gate. In the UI, confirming the form is the approval. The CLI or an agent can relay it with the owner's `quote` (D-06). Auto-sync never approves (D-10). Door 6 is approved once, when switched on (J-05); the team contribution needs no approval (I-06). |
| record | a model with its state machine and events (`PUB-`, `FOCUS-`, `FB-`…) |
| undo | a compensating action, declared and tested (D-07); what it cannot restore is written on the screen |
| purpose | an `Outbound` purpose (`door.google.calendar`, …) |

## 3. Foco: Google Calendar (J-01)

- **Plan** (`FocusPlan`, computed by the app, never by the LLM). The planner places open `mine` tasks that have a
  due date and an effort into the owner's **shifts** (B-14) around busy time. It works earliest deadline first, with
  a buffer between meetings and a daily cap. Busy time comes from Google through the same connection. The plan
  shows as a week grid next to the current calendar.
- **Approve.** The owner approves the plan, and the approval is bound to its digest.
- **Apply** has two modes:
  - **Google**: create Brain's blocks as events marked `extendedProperties.private.brain_focus=1` with the task
    code. Before deleting or changing any event, re-read it and check the mark; an unmarked event is never touched.
  - **ICS**: write an `.ics` file and offer it for download, with no API call.
- **Sync.** Auto-sync removes future blocks of closed tasks. This is authorised by the approved plan.
- **Undo** deletes the blocks the apply created.
- **Scope:** `calendar.events.owned` only.

## 4. Exports, share and publish (J-03, K-05, E-18)

- **Kinds** (Brain 2's `share` kinds plus):
  - the dashboard snapshot;
  - the opportunity map;
  - goal, project, person, week and recap reports.
- **Formats.** Every export comes as **Markdown and HTML**. The HTML is **rich and interactive**: one
  self-contained, offline file with the app's own compiled CSS (both themes), small inline JS for filters, tabs and
  search, and no network requests. It is written for readers without Brain: no jargon, codes shown only in the
  sources section, nothing from `watching`, no drafts.
- **Destinations.** The local folder (default `<data>/exports`, changeable) and, optionally, a **Google Drive
  folder** chosen with the Picker. The choice is remembered per export kind (J-03).
- **Replace.** A new export of the same kind and subject replaces the older file at each destination. The replaced
  version is kept (locally in `.previous/`, on Drive as a file revision) so Desfazer can restore it.
- **Approval.** Writing to the local folder needs none. Writing to Drive passes the door gate (§2).

## 5. Goal export (C-09)

- Every goal can have an **export folder**: a local folder, or a Drive folder through the Picker.
- "Exportar goal" writes `brain-goal.md` and `brain-goal.html` there, replacing the earlier ones (with undo, as in
  §4). The goal page offers the action. Auto-sync refreshes the files of goals that changed, local folders only,
  because Drive writes need the owner.

## 6. Backup and restore (C-11, J-04)

- **Content.** An online SQLite snapshot (`VACUUM INTO`) of the primary database, the Active Storage files, a JSONL
  export of `events`, the settings and preferences (B-12, J-04: the owner's setup, not only files), and a manifest
  of path, size and sha256.
- **Secrets.** Encrypted credentials go in, but `master.key` does not
  ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)).
- **When.** Weekly, and on demand. Brain keeps the newest N copies locally and in the Drive backup folder. It
  deletes only its own `brain-backup-*` files (`drive.file`).
- **Restore** (owner, confirm gate). The owner picks a backup (local or Drive), Brain restores it into a **new**
  data directory, verifies it, switches to it, and keeps the previous one for rollback. The restore also brings back
  the setup preferences.

## 7. Opportunity folders and one-pagers (J-05)

The door is switched on once. Afterwards the agent acts alone in the pipeline and Auto-sync, and reports what it
did. It works inside one root folder the owner picks:

- **Folders.** One subfolder per opportunity (`OPP-####: título`), containing the one-pager (a Google Doc) and a
  `Fontes` subfolder.
- **`Fontes`** holds copies of document originals only. Meetings, chats, notes, videos and connector snapshots never
  go up; the one-pager mentions them as day plus participants.
- **Resumo: owned by Brain.** Two tables derived from the database, written into named ranges `brain:*`. When Brain
  changes, the tables are rewritten. If someone edited a table and it now disagrees with Brain, Brain does not
  overwrite it: it opens a question (`o Brain vale` / `o doc vale`), and the agent applies the answer.
- **Detalhamento: owned by the editors.** The agent writes it once, at creation: proposal, procedures, what to do and
  not do, and a timeline. After that it **only suggests**, based on new context, and never edits. The Docs API
  cannot create suggested edits. If P0-07 confirms this, suggestions are **anchored comments** (Drive API) on the
  relevant text ([ADR-0005](../adr/0005-google-through-user-oauth.md)).
- **What it never does.** It never deletes, renames, moves or shares. It refuses a folder outside the root and a
  second one-pager. Every ID appears as `ID: Título`, and an opportunity with a one-pager becomes a link.

## 8. Feedback as GitHub issues (J-06)

- Issues go to this repository, `BVLCQ/Brain`.
  - The kind is in the title: `[Sugestão]` or `[Bug]`, never the local `FB-####`.
  - The body follows a mould per kind, and the moulds match `.github/ISSUE_TEMPLATE/` (a test compares them).
- **Login.** GitHub's device flow, with an OAuth app the project owns and no token pasted by hand. The token is a
  `Credential`.
- **Public-text guard** (a port of Brain 2's `publicguard.py`, with no override). It refuses:
  - personal or company data (people's names, e-mails, domains, paths, tokens);
  - internal codes (`TASK-…`);
  - images and attachments;
  - links outside github.com, example.* and localhost;
  - @mentions;
  - phone, CPF, CNPJ and IP shapes;
  - opaque IDs.

  A refusal names only the **type and the line**, never the value.
- **The agent rewrites every example with the bakery demo** before the guard runs (J-06).
- **Flow.**
  - draft → approve (exact text) → publish → `feedback sync` reads the issue state daily;
  - `withdraw` removes a draft;
  - `retract` comments and closes an issue the agent itself published, with evidence;
  - correcting the text of a published issue needs the owner.
- Nothing is published or retracted by Auto-sync. That need becomes a question.
