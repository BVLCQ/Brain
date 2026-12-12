# P0-07: Google through the agent's connector

Date: 2026-12-12 · Task: P0-07 · Proves [ADR-0007](../adr/0007-google-through-the-agents-connector.md) ("To prove in
P0-07") · Rulings: J-01, J-03, J-04, J-05, J-09

Brain never signs in to Google. Each Google read and write goes through the agent's own connector, one approved door
run at a time, with only that door's tools allowed. This report records what each connector **can** do, measured on a
real account with throwaway items, so Phase 6 builds on proof and not on a guess.

**Nothing from the owner's account is in this file.** The probes ran with titles that start with `brain-p007-throwaway`.
File, folder, document, event and calendar IDs, the account's name and its calendar's settings were printed in the
terminal only.

## 1. Result in one table

| Agent | Google connector | Calendar | Drive | Docs | Unattended (restricted) |
|---|---|---|---|---|---|
| **Claude Code** `2.1.292` | **yes**: the account's claude.ai connectors (`mcp__claude_ai_Google_Calendar__*`, `mcp__claude_ai_Google_Drive__*`, `mcp__claude_ai_Google_Docs__*`) | ✓ busy time (by a rule, §3), create, change, delete; the description is the mark; ✗ private property | ✓ folders, Markdown and HTML at 40 KB, undo; ✗ binary (three attempts); ✗ replace in place | ✓ all, including suggestions | ✓ for what the table in §3 lists as run in restricted mode, with the gaps named there; a tool outside the list is refused |
| **Hermes Agent** `v0.23.5` | **none**: its connectors are Jira, Slack, Confluence and Granola; the `google` plugin it lists is a model provider | ✗ | ✗ | ✗ | not applicable |
| **Cursor Agent CLI** | **none** configured (`atlas`, `brain`, `cua-driver`, `hindsight`, `hindsight-brain`) | ✗ | ✗ | ✗ | interactive-only already (P0-06) |
| **Codex CLI** | not installed on this host | not tested | not tested | not tested | interactive-only (P0-06) |

So **Claude Code is the only agent on this machine that can run a Google door.** With Hermes (or any agent without a
connector) as the owner's agent, every Google door stays off, and the screen says why (ADR-0007 §5).

## 2. The tools, with exact names

Claude Code's names, as the connector exposes them (the prefix is `mcp__claude_ai_`). `*` marks a required input.

**Calendar** (`Google_Calendar__…`)

| Tool | Inputs |
|---|---|
| `list_calendars` | `pageSize`, `pageToken` |
| `list_events` | `calendarId`, `startTime`, `endTime`, `timeZone`, `fullText`, `eventType`, `eventTypeFilter`, `orderBy`, `pageSize`, `pageToken` |
| `search_events` | `query`\*, `pageSize`, `pageToken` |
| `get_event` | `eventId`\*, `calendarId` |
| `create_event` | `summary`\*, `startTime`\*, `endTime`\*, `calendarId`, `timeZone`, `description`, `visibility`, `availability`, `colorId`, `location`, `allDay`, `attendees`, `attachments`, `eventType`, `googleMeetUrl`, `addGoogleMeetUrl`, `guestPermissions`, `notificationLevel`, `overrideReminders`, `useDefaultReminders`, `recurrenceData`, `workingLocationProperties` |
| `update_event` | `eventId`\*, `calendarId`, and the optional fields of `create_event`, plus `addedAttendees`, `addedAttendeeEmails`, `removedAttendeeEmails`, `addedAttachments`, `removedAttachmentFileUrls` |
| `delete_event` | `eventId`\*, `calendarId`, `notificationLevel` |
| `respond_to_event` | `eventId`\*, `responseStatus`\*, `calendarId`, `notificationLevel`, `responseComment` |
| `suggest_time` | `attendeeEmails`\*, `startTime`\*, `endTime`\*, `durationMinutes`, `preferences`, `timeZone` |

**Drive** (`Google_Drive__…`)

| Tool | Inputs |
|---|---|
| `create_file` | `title`\*, `mimeType`, `contentMimeType`, `textContent`, `content`, `base64Content`, `disableConversionToGoogleType`, `parentId`, `pregeneratedId`, `inheritedPermissionsDisabled` |
| `update_file` | `fileId`\*, `title`, `description`, `parentId`, `starred`, `readOnly`, `readOnlyReason`, `writersCanShare`, `downloadRestriction`, `folderColorRgb`, `inheritedPermissionsDisabled`, `etag`. **No content input.** |
| `copy_file` | `fileId`\*, `parentId`, `title`, `pregeneratedId` |
| `get_file_metadata` | `fileId`\*, `excludeContentSnippets`, `includeExternalityState`, `includeRichMetadata`, `snippetVerbosity` |
| `read_file_content` | `fileId`\*, `includeComments` |
| `download_file_content` | `fileId`\*, `exportMimeType`, `revisionId` |
| `list_file_revisions` | `fileId`\* |
| `search_files` | `query`, `orderBy`, `pageSize`, `pageToken`, `excludeContentSnippets`, `includeRichMetadata`, `includeExternalityState`, `snippetVerbosity` |
| `list_recent_files` | `orderBy`, `pageSize`, `pageToken`, and the snippet options |
| `trash_file` | `fileId`\* |
| `share_file`, `get_file_permissions`, `request_access`, `list_shared_drives`, `get_shared_drive_metadata` | not used by any door |

**Docs** (`Google_Docs__…`)

| Tool | Inputs |
|---|---|
| `read_doc` | `documentId`\*, `commentsIncluded` |
| `update_doc` | `documentId`\*, `requests` (the Docs API's `batchUpdate` requests), `writeControl` (`writeMode`, `requiredRevisionId`) |

There is no tool that deletes a Drive file for good: `trash_file` is the only way out, and it is undone from Drive's
Trash.

## 3. ADR-0007's "To prove", answered

Each write ran interactively, and the ones the doors need ran again in the unattended restricted mode of P0-06
(`--tools "" --permission-mode dontAsk --allowedTools <only that door's tools>`). The "Unattended" table below says,
operation by operation, which ran in which mode, and §7 lists every run.

### Calendar

| Capability | Answer | What was observed |
|---|---|---|
| Read busy time | ✓, by a rule | `list_events` answers with the events of a window. There is no free/busy tool (`suggest_time` needs attendees). **A busy event carries no `availability` and no `transparency` key** in `list_events` or `get_event`; a **free** one carries `availability: AVAILABILITY_FREE` and `transparency: transparent`. Seen with a busy and a free throwaway listed together, in restricted mode: the free one had those two keys and the busy one had neither. So busy time is every event that is not `transparent` and not `cancelled`. The create and update calls echo `availability: AVAILABILITY_BUSY`, which the list does not. The input enum is `AVAILABILITY_BUSY` and `AVAILABILITY_FREE`: `busy` is refused with "Invalid value at 'availability'". The owner's own events came back in some windows; their titles were not printed, and nothing was changed |
| Create an event | ✓ | with `visibility: private`, `notificationLevel: NONE`, no attendees and no Meet link |
| Change an event | ✓ | new `summary` and `endTime` |
| Delete an event | ✓ | `delete_event` answers `status: cancelled`; `get_event` then says the resource "could not be found or has been deleted" |
| Set a private mark | **✗ as `extendedProperties.private`** | no tool has such an input. **✓ as `brain:FOCUS-####` in `description`**: it came back unchanged from `get_event`, and survived an `update_event` that did not mention it. This is the fallback ADR-0007 and spec/06 §3 already name |
| Read the result back | ✓ | `get_event` returns summary, end, description, visibility |

Two things the door must handle:

- **Time zones.** The account's calendar has its own zone. Send `startTime` and `endTime` as ISO 8601 with an offset,
  and the `timeZone` of the event. Both forms the agent chose (with an offset, and without one beside `timeZone`)
  stored the same instant: 03:00 to 03:30 at UTC-3 came back as 06:00 to 06:30 UTC.
- **Unmarked events.** `update_event` and `delete_event` work on any event ID, so the guard is Brain's: the run
  re-reads the event with `get_event` and refuses when the description has no mark.

### Drive

| Capability | Answer | What was observed |
|---|---|---|
| Create a folder | ✓ | `create_file` with `mimeType: application/vnd.google-apps.folder` |
| Upload Markdown, realistic size | ✓ | 400 lines, **36,691 bytes**, stored as asked (`textContent`, `contentMimeType: text/markdown`, `disableConversionToGoogleType: true`), and `get_file_metadata` returned the same size |
| Upload HTML, realistic size | ✓ at 40 KB, and **the agent can write it short** | 400 list items, **41,127 bytes** interactively and **41,128 bytes** in restricted mode (39,928 characters sent; the rest is the UTF-8 of `ã` and `ç`). In another restricted run the same prompt came back as **20,304 bytes**: the model wrote fewer items, and the connector stored what it was given. The expected sizes are known, because the prompt fixed the payload: 36,691 bytes for the Markdown and 41,128 bytes for the HTML with one `<li>` per line. Of five writes, the two Markdown ones matched exactly, the HTML of run 8 matched exactly, the HTML of run 3 was one byte short, and the HTML of run 7 was half |
| Upload a binary (a backup zip) | **✗** | three attempts, none stored the bytes it was given. Interactive: a 6,144-byte file went in as `base64Content` and Drive stored **4,608 bytes**, an exact prefix. Restricted, first try: the model wrote a different, short base64 of its own (1,570 bytes stored). Restricted, second try: the model did not send the payload and asked for it again. The payload passes through the model's output, so a zip cannot be moved this way. The size readback (ADR-0007 §3, step 4) is what showed it |
| Replace a file's content and keep its ID and revision | **✗** | `update_file` has no content input. The only ways to change a file's bytes are `create_file` (a new ID) and `copy_file` (a new ID). J-09 forbids both for an export |
| Read back | ✓ with `download_file_content`; ✗ with `read_file_content` | `download_file_content` returned the text of the `.md` (35.8 KB for the 400-line one), interactively and in restricted mode. `read_file_content` and the metadata's `contentSnippet` came back **empty** for a file written seconds earlier; the snippet fills in later (a search a minute after the write had it) |
| Revisions | ✓ read-only | `list_file_revisions` shows the one revision of a new file; nothing can write a second one |
| Undo | ✓ | `trash_file` on a folder trashes what is in it; `get_file_metadata` then reports the child as trashed |

**The fallback J-09 needs, and what it costs.** The rule that an exported file keeps its ID and link cannot be met
through this connector with `.md` or `.html` files. The two paths ADR-0007 names remain:

1. **A Google Doc rewritten through the Docs tools** (§Docs below): the same document ID, with Docs' own revision
   history. It carries the **Markdown** export. The **interactive HTML** export does not fit in a Doc.
2. **A Google Drive for desktop folder**: Google updates the same file when the local one changes, and Brain needs no
   connector and no credentials. This is the only path for the HTML export and for a backup zip.

### Docs

| Capability | Answer | What was observed |
|---|---|---|
| Create a Doc | ✓ | `Drive create_file` with `mimeType: application/vnd.google-apps.document` and `textContent`. **The Docs tools cannot create**: a Docs door needs one Drive tool |
| Write named ranges `brain:*` | ✓ | `update_doc` with a `createNamedRange` request: `brain:resumo` over one line |
| Rewrite a named range | ✓ | `replaceNamedRangeContent` replaced the line, the document's ID did not change, and `read_doc` still listed the range |
| Leave suggestions | ✓ | `writeControl: {"writeMode": "SUGGEST"}` on `replaceNamedRangeContent` **and** on `insertText`. `read_doc` then reports `suggestionsViewMode: SUGGESTIONS_INLINE` and `suggestedInsertionIds` on the new text: a pending suggestion, not a direct edit |
| Read the result back | ✓ | `read_doc` returns the body, the named ranges and a `revisionId` |
| Refuse a stale write | ✓ | `writeControl.requiredRevisionId` with an old real revision is refused: "does not match the latest revision". A made-up ID is refused too, with a bare "Internal error encountered", so check for both |

### Unattended, in the agent's restricted mode

What ran with `--tools ""` and only the tools named, one row per operation:

| Operation | Interactive | Restricted | Notes |
|---|---|---|---|
| Calendar: `create_event`, `update_event`, `get_event`, `delete_event` | ✓ | ✓ | the four tools of the calendar door |
| Calendar: `list_events` with a busy and a free throwaway in the window | not run (run 1 listed an empty window) | ✓ | the rule of the busy time above |
| Drive: `create_file` (folder, Markdown 36,691 B, HTML 41,128 B) | ✓ | ✓ | |
| Drive: `create_file` binary | ✗ | ✗ | §3 Drive |
| Drive: `get_file_metadata`, `download_file_content`, `list_file_revisions`, `search_files`, `read_file_content` | ✓ | ✓ | `read_file_content` came back empty |
| Drive: `trash_file` | ✓ | ✓ when it is in the list; refused when it is not | the undo of the Drive and Docs doors |
| Docs: `create_file` (a Doc), `read_doc`, `update_doc` (named range, replace, `SUGGEST`, stale revision) | ✓ | ✓ | that the `SUGGEST` edit is a pending suggestion was read back in the interactive follow-up run |
| A tool **outside** the list: `Drive create_file` and `Gmail list_labels` in the calendar run, `Drive trash_file` in a Drive run that did not list it | n/a | refused: "Permission … denied because Claude Code is running in don't ask mode" | `permission_denials` named each one |

**Not run in restricted mode, so open:** an `update_event` or `delete_event` on an event with no mark (the mark check is
Brain's, and a door run that skips it would change it), and a run with the owner's Google Drive for desktop folder.

The restricted mode is the same enforced allowlist P0-06 proved: the agent has no shell and no file tools, and a tool
it was not given cannot be used. **A door that needs `trash_file` for its undo must list it.**

## 4. The minimum tool set for each door, and the fallback

Names are Claude Code's (`mcp__claude_ai_` + the name below). The owner keeps the list (ADR-0007 §4), and `agent
allow` never adds a tool that writes outside the machine.

| Door | Minimum tools | Why each | Fallback when a capability is ✗ |
|---|---|---|---|
| **Calendar** (Foco, apply) | `Google_Calendar__create_event`, `Google_Calendar__update_event`, `Google_Calendar__delete_event`, `Google_Calendar__get_event` | write; change; undo; the readback and the mark check before any change | the private mark goes in the description (`brain:FOCUS-####`); the `.ics` download when no connector exists |
| **Calendar read** (busy snapshot, not a door) | `Google_Calendar__list_events` (`list_calendars` once, to pick the calendar) | the busy time of the plan | none needed; without it the planner uses the shifts alone |
| **Drive** (exports, goal exports) | `Google_Drive__create_file`, `Google_Drive__get_file_metadata`, `Google_Drive__download_file_content`, `Google_Drive__trash_file` | create the folder and the first file; the size and name check; the content check; the undo | **replace in place is ✗**: the Markdown export goes to a Doc (rewritten by the Docs door); the HTML export goes to the local folder or a Drive for desktop folder. Never trash and create again (J-09) |
| **Docs** (one-pagers, Markdown exports on Drive) | `Google_Drive__create_file` (Brain's door code allows `mimeType: application/vnd.google-apps.document` only; the allowlist cannot, because it allows or blocks a whole tool, so a door test must cover it), `Google_Docs__read_doc`, `Google_Docs__update_doc`, `Google_Drive__trash_file` | create; read back and the revision; write, rewrite and suggest; the undo | the one-pager as a local file |
| **Backup to Drive** | none | a binary cannot be sent reliably (§3) and the on-demand copy is dropped (N-12) | the local backup folder, pointed at a Drive for desktop folder (ADR-0007 §6) |

Four rules the doors must carry, all from what the probes showed:

1. **Compare, then say so.** After a Drive write the run reads `get_file_metadata` and compares the size with the
   payload, and reads `download_file_content` to compare the content when it matters. The call succeeded every time,
   and one HTML write stored half the document and one binary stored a prefix. A mismatch leaves the record `falhou`.
2. **Never trust `read_file_content` for a file Brain just wrote.** Read it with `download_file_content`.
3. **Read busy time by the keys that are there.** An event is busy unless it is `transparent` or `cancelled`: its
   `availability` and `transparency` keys are absent when it is busy. A parser that waits for `AVAILABILITY_BUSY` in a
   list finds no busy event.
4. **Undo each file, not only its folder.** After a folder was trashed, `get_file_metadata` reported its children as
   trashed, and `search_files ... trashed = false` still listed one of them. The undo trashes each file the run wrote,
   then the folder, and checks with `get_file_metadata`.

## 5. Plan changes this forces

- **ADR-0007** gets a "Proved in P0-07" section with the results above, and its fallback list for Drive replacement now
  says which path each export takes.
- **spec/06 §4 ("Replace")** said P0-07 would record which path each connector allows. It now says: on Claude Code's
  connector the Drive "Agente" destination serves the Markdown export through a Doc, and the HTML export needs the
  local folder or a Drive for desktop folder.
- **spec/06 §3** keeps its two-way mark (the private property when the tool can set it, the description otherwise). For
  this connector the description is the mark.
- **Conexões › Google (P6-01)** reads busy time from `list_events` by rule 3 above, and detects from the tool list: the capability "replace a file's content" is present only
  if `update_file` lists a content input, and "set a private property" only if `create_event` lists
  `extendedProperties`. Both are absent today, and the screen must say so in plain words, not hide the door.
- **QUESTIONS.md:** no new question. Both fallbacks are ADR-0007's own.

## 6. Cleanup

Every throwaway was removed after its probe. Each calendar event read `cancelled`, and a `get_event` or a new
`list_events` showed it gone. The Drive folders, their files and the Docs are in **Drive's Trash**, because no tool
deletes for good. The last search, `title contains 'brain-p007-throwaway' and trashed = false`, returned no file, after
one file that the search still listed under a trashed folder was trashed by itself (rule 4). **OWNER:** empty Drive's
Trash if the account's retention matters to you.

## 7. How this was run

The probe harness is not committed. It is a script of about sixty lines in the Hermes scratch directory, and its
prompts hold the owner's calendar address, so it stays out of a public repository. It runs `claude -p` with
`--output-format stream-json`, so every tool call, its result and the permission denials are recorded as the agent made
them, not as the agent described them. It prints each call's name, a digest of its input, whether it failed and a
digest of its result. In restricted mode it adds `--tools "" --permission-mode dontAsk --allowedTools <the door's
tools>`. From run 8 on it also prints the length of each long string the agent sent, which is how "39,928 characters
sent, 41,128 bytes stored" is known, and for `list_events` it parses the result and prints key names only. The
figures above (bytes, status fields, error texts) come from that output. Runs 1 to 7 were read before the length
was printed, so their payload sizes are the sizes Drive stored, not the sizes sent.

| Run | Mode | Tools allowed | What it showed |
|---|---|---|---|
| 1 Calendar | interactive | the nine calendar tools | create, change, read back, delete; the description mark; the gone event |
| 2 Calendar | restricted | create, update, get, delete | all four ran; Drive `create_file` and Gmail `list_labels` refused |
| 3 Drive | interactive | the Drive tools | folder, Markdown, HTML, binary (4,608 B of 6,144 B), `update_file` has no content input, revisions, trashing a folder |
| 4 Docs | interactive, and a follow-up | Drive `create_file`, `read_doc`, `update_doc`, `trash_file` | named ranges, rewrite, `SUGGEST` read back as a suggestion, a stale revision refused |
| 5 Docs | restricted | Drive `create_file`, `read_doc`, `update_doc` | the same writes ran; a real stale revision refused with its reason, a made-up one with "Internal error" |
| 6 Drive | restricted | create, search, metadata, read, revisions | `read_file_content` empty; `trash_file` refused (not listed) |
| 7 Drive | restricted | create, metadata, download, revisions, `trash_file` | Markdown 36,691 B, HTML 20,304 B (the model wrote it short), a binary of the model's own, the trash ran |
| 8 Drive | restricted | create, metadata, `trash_file` | HTML 39,928 characters sent, 41,128 B stored; the binary was not sent |
| 9 Calendar | restricted | create, list, get, delete | `busy` refused, `AVAILABILITY_BUSY` accepted; `availability` absent from list and get |
| 10 Calendar | restricted | create, list, delete | busy and free events listed together: the free one has `availability` and `transparency` |

Not probed, by design: `share_file`, `copy_file`, `request_access`, attendees and invitations (no door needs them, and
sending an invitation reaches other people), and Gmail.
