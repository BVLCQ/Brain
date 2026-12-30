# 06 — Doors: the only writes to the outside world

A door is a narrow write to a system outside the machine. Each door is approved, logged and undoable. Brain 3 has
these doors:

- Foco (Google Calendar, through the agent): the `focus` extension;
- Exports: local in the Core; the Google Drive destination is the `google` extension;
- Backup: Core;
- Opportunity folders (Google Drive and Docs, through the agent): the `opportunity_drive` extension.

The feedback door is dropped (P-07, §8).

The door contract (§2) and the door runner are Core. An extension declares its door in its manifest, and the Core runs
it (N-07, [`11`](11-extensions.md) §5).

Two Brain 2 doors are gone: Slack messages (J-02) and framework upstream (A-09).

**Brain never signs in to Google** ([ADR-0007](../adr/0007-google-through-the-agents-connector.md)). The agent's
own Google connector does every Google read and write, one approved door run at a time.

## 1. The outbound gateway (J-07)

- `Outbound` is the only code that talks to a non-loopback host ([`01`](01-architecture.md) §7).
- Every call has a purpose, and the policy allows or refuses it before any byte leaves.
- Every call is written to the egress register. Door runs through the agent are written there too: the agent, the
  tools used and the payload digest.
- **With every door closed and memory in a local setup, Brain makes zero outside requests**, bar the one that is not a
  door: the release feed (B-08, [`08`](08-install-and-operations.md) §5). `update.check` (daily, on the icon's click and
  on "Procurar atualização") and `update.download` (after the owner's "Atualizar agora") reach only the feed's host and
  GitHub's asset hosts over https, carry nothing of the owner's, and are in the register like every call. The privacy
  suite proves the rest for each door state and each memory mode.

## 2. The door contract

Every door has the following:

| Part | Rule |
|---|---|
| switch | Configurações › Portas: off by default, with what the door does in one sentence. Turning it on is the owner's consent (an owner act). An extension's door is listed while its extension is on, is open only then, and keeps its consent while it is off (O-07, [`11`](11-extensions.md) §5) |
| on Portas | whose extension it is, where its sends go (the Google services its tools reach, by which agent), whether that agent has the tools by the last probe, and how each send is approved. *Exportações* stands apart from the doors, for its folder, with what Brain sees of where that is (ADR-0025 item 12): it is no door. The switch it had gated nothing and is gone (P6-08c): one saved from before opens nothing, no command, undo or restore turns it on, and its history is still read in words |
| what left | Under a door's facts, its own runs, the newest first, twenty at a time with a link to the older ones (`Doors::Register`): what it took, who asked, which agent, whose yes, and how it ended, each as it is recorded and "não se sabe" where nothing tells. **What was asked for in turns ends as the send did, or as the looks since found, and never as the agent that wrote says** (§3): one send has one ending, on its last turn that wrote, with its hour; before any look, "o agente disse que fez; o Brain ainda não conferiu". One with no answer is at work only while an agent holds its payload. A line leads to the page where that is undone, and undoes nothing itself. An address in the agent's message is shown without its query and fragment. What left by a door of an extension that is off, or gone, is one link away, at the page's foot |
| connection | Google: the agent's connector, with the owner's tool list for each door ([ADR-0007](../adr/0007-google-through-the-agents-connector.md)) |
| approval | `exact_payload` gate. In the UI, confirming the form is the approval. The CLI or an agent can relay it with the owner's `quote` (D-06). Auto-sync never approves (D-10). An action the manifest lists under `interactive_only:` has no gate, as its ruling says (J-08: door 6's rename of what Brain named, §7): the owner's press, or any words of his an agent relays, starts it, with the digest of what he was shown and no approval row, and it is refused to everyone else. Door 6 may be approved once (J-05): by a yes of its own, on a sheet that says what goes with nobody asked, given by him in person on its page (§7). Without it, each folder has its own yes. The one door action Auto-sync may run is `focus`'s declared `remove_closed` (P-11, §3). |
| record | a model with its state machine and events (`PUB-`, `FOCUS-`…) |
| undo | a compensating action, declared and tested (D-07); what it cannot restore is written on the screen |
| route | a door run through the agent (Google), or local (exports to a folder, backup) |

**A Google door run** has four steps:

1. Brain computes the payload and stores it, and the owner approves it.
2. Brain starts the agent with the payload and **only that door's tools** allowed. Presence follows
   [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)'s door row, held by the runner itself and never left to the
   caller: the owner runs it, and so does an agent relaying his literal yes (`ok`, `aprovo`), as it relayed the
   approval; an agent alone is `gate_required`, nobody present and the system's own steps `forbidden_presence` (D-10).
   An approval in force is no voice, whatever run it is, and a run is unattended only where
   §7 allows it.
   The run reaches no Brain, which reads what was done from the answer: its config names no server, no token is minted for it,
   and the hooks are off, so Brain's own adds nothing of his memory. The run
   loads his connectors, and keeps his own settings out by an empty list of setting sources (Q-70 B; ADR-0007, amendment of P4-13h): a turn
   is handed what its own act needs, and the other tools known to write are refused by name. A tool not allowed is denied, which is all that holds
   another server's tool with the name of one the turn was handed. A run with nobody present (§3
   Sync, §7) still has the strict flag, which by the vendor's documentation hides the connector, until P4-13i: its step then says so once, as skipped. An agent that cannot be held
   to the door's tools alone (Hermes, whose toolset is Brain's whole) runs no door. One rule says who runs them
   (`Doors::AgentRun.agent`: the first connected agent that can be held so), Sondar asks that same agent, with its connectors loaded and no tool allowed; an answer
   that names no tool of Google's is no answer, and one of another agent offers and refuses nothing. The gate names the agent, and his yes is to that one: when another would run it, the
   run is refused before it starts and he is asked again. A door that one day records through a
   tool of Brain's needs a token good for that tool alone; §7's closing needs none, since Brain reads what the look found.
3. The agent reports what it did (IDs, links). Brain stores the report as data, never as markup.
4. Where the tools allow it, the agent reads the result back, in the same run, and Brain compares it with the
   payload: a Doc's text (`read_doc`) with the content (P0-07 rule 1: the call succeeded every time, and one write
   stored half the document), and what each kind below says of its own. The run answers `ok` only when every compare
   matches; the read-back text is never stored, only its digest. A false `falhou` is chosen over a false `ok`: a content
   the server normalises, or the agent mangles in its copy of the read-back, fails every time, and ends at the owner's hand.

**His press is of its hour** (ADR-0003, the amendment of 2026-12-30). A send that waited in the queue for more than an hour (Brain was off, the computer
slept, a long job was ahead of it) does not go out: its run ends as failed, saying that it waited and that nothing was sent, or, for one that had done a
step, was cut halfway or was pressed again, to look at what it already did. Tentar de novo sends it, under the same yes.

**The run's record** (P6-01b). Each run is one `Doors::Attempt`, an immutable row written when the agent has
answered: the door, the payload's kind and digest (the approval's: the prompt is built from the approved payload
alone, so what leaves is what the owner saw), the agent and the tools it ran with, the agent's report and the
harness's refusals as data, the read-back's comparison and the verdict. The payload is a
mapping with a `kind` the runner knows (an export's is `drive_doc`); one it does not know refuses before anything starts.

A failed run leaves the record `falhou`, with the agent's message, and nothing sends it again by itself. What is sent again is a NEW run, never a
silent second write: a send that takes turns goes on under the same yes from what a look finds, and an export asks for another yes
([ADR-0029](../adr/0029-the-readings-of-the-exports.md) item 17). No run is handed a tool that trashes to replace what a failed one left: a Doc is
rewritten in place (J-09). Every run claims its payload before the agent starts: the check of the approval and the run itself hold the payload's lock
together, and that check asks the database again, past the request's query cache, so two presses racing cannot both write. A press that finds the lock
held never waits: it is refused, saying that a send of this content is under way, and records and spends nothing.

**The Google doors are three** (P6-10): Docs, of the `google` extension, by which exports go; Foco's; and Pastas de oportunidade's. The google extension had
two more switches, Agenda (`calendar`) and Drive (`drive`), and no send went by either. They are gone as `exports` is (§1): what was saved of one opens nothing,
is offered nowhere, is no way out and no consent on Privacidade, and is still read in words. Reading Calendar and Drive as sources needs no door.

**A calendar's events** (P6-02c, `Doors::Calendar`) are the payload kind `calendar_events`: what to create and what to take out, each with
its mark; one to create that Brain left there before has its id too, and is written again only when it is gone. One to take out is an event whose id
Brain recorded when it was written (`written`, in the attempt's report): an id that only a look brought is refused. It takes turns under one yes.
The first one always looks (`calendar_look` in the register): it has only the tools that read, and spends nothing. The one with
nobody present (§3 Sync, `calendar_removal`) only deletes, under no yes. One that acts has only the
tools of what it does, and is handed only what the look found still to do, as much as one prompt holds; the last of them spends the yes. The answer's
events are compared one by one with the payload, by their text and by all he can change in an event (guests, repetition, place, video call,
colour, reminders, attachments, who sees it, whether it is busy); Brain keeps their ids, marks and digests, never a title, but for a marked event that the
payload does not have: of that one, its times, and its title while it is the one in the mark, so he can be told which it is. What the agent leaves out is
unknown, so nothing is written; what it says it did beyond what it was asked fails the send, with the ids, and so does an id it says is new
and was read before, in words of its own. Each turn also counts the events with the
mark in those days: a look that counts more than it lists says nothing, and a count after the write that is not the one expected ends the send as a warning. The live job `calendar_send` runs the turns,
and looks again after a write that did not end well. So it is safe to take up again, and after he imported the file. Under one yes no event is asked for twice (`asked`, in the run's arguments):
one that was asked for and no look finds is told to him as unknown, and the next payload marks it `unsure`, a line of the gate. It never
works beside another send, a restore or an update, nor beside an agent that outlived the Brain that started it: the agent inherits the send's lock. An extension opens such a door by its own command (`Brain::Extensions::Calendar`), the
gate's lines and destination are the Core's, written from the payload, and the job asks that command, before each turn that writes,
whether what he approved still stands.

**An opportunity's folder** (P6-06a, `Doors::Folder`) is the payload kind `drive_folder`: one act (`make` or `trash`), the agent, the root's id, the
opportunity's code and the folder's name, with the id of the folder Brain knows, if any, `unsure` when an earlier send asked for it and nothing says whether
it was made, `elsewhere` when Brain made one in the root of before, and `restored` or `imported` when this Brain came back from a
copy, or from Brain 2, after it last knew of a folder, so there may be one he moved that it does not know: he reads these, and the agent is handed none of them. A yes from
before Brain knew one of the last three does not go out. It takes turns under one yes, as a calendar's does: the first and the last only look (`drive_folder_look`), and the one between writes
one thing, with the tools of that act alone. Brain keeps ids and answers to its own questions (is it a folder, is it in the root, does its name begin with the code, is it the name
Brain gave, how many things are inside), never a title. The live job is `folder_send`, with a lock of its own. Once an
agent was sent to write under a yes (its row in the egress register), or at a press that has none (`drive_folder_name`, a name Brain gave: Renaming, below), whatever stops the job says that Brain does not know, never that nothing went, and neither act is asked for again: a folder he took
back from the trash stays.

**An opportunity's one-pager** (P6-06c, `Doors::OnePager`) is the payload kind `one_pager`: one act (`make` or `trash`), the agent, the root's and the folder's ids, the code, the Doc's name and, to make it,
the whole text: the title, the Resumo as rows of key, label and text, and the Detalhamento as lines. It has `doc`, `unsure`, `restored` and `imported` as a folder's payload has its own; to the trash it carries the
digest of the text Brain left (`seal`) in place of the texts. It takes turns under one yes: a look (`one_pager_look`), the creation of an empty Doc, the writing (`one_pager_text`), and a look that decides. Each turn has the tools of its own act
alone, and only the writing is handed the text, as the Docs API's own requests, which Brain works out from the payload (`Doors::OnePager::Layout`) and the agent passes on whole, with the revision it read. The API applies all of them or none. A look brings the text of the
Doc back, and Brain keeps ids and answers to its own questions (is it here, is it called a one-pager, is it empty, is it what Brain left, did anybody comment), and the revision the look read: the turn that puts it in the trash is handed it,
and leaves a Doc of another revision, or with a comment, where it is. The live job is `page_send`, one at a time with a folder's.

**What one yes covers** (#374). A run that ended `ok` spends the approval, and the runner refuses another under it: each
run is approved on its exact payload (O-07), and only after a failed one may another run go under the same yes. Until then the owner may withdraw it (spec/02 §Approval), during a run too: the withdrawal waits for nobody, the run under way ends as it
would and what left stays out, and no new run starts after it. A run that timed out, was stopped, or whose
answer was lost may have written all the same, so whoever starts a new run under the same yes first shows the owner how
the last one ended (`Approval#unsettled_run`: the register's row, with its attempt when the agent answered).

A door whose tools the connector lacks stays off, and
Conexões › Google gives the reason. The egress register's row for a door run — what left (the payload's digest and
kind, never its content), when, through which door, on which agent, with which tools, under which approval and whose
yes — is written before the agent starts, and the attempt names it; the row names no host, for Brain opened no
connection (P6-01c, [ADR-0007](../adr/0007-google-through-the-agents-connector.md)). The consent a door switch
writes carries the declaration's fingerprint (the extension's name, `via`/`tools`/`approval`), hashed canonically — the tools as the set
they are, so a reorder is no change and a tool added or taken out is one; a declaration that changed voids the
consent, a null fingerprint is no consent, and the same switch, asked again, consents again (P6-01c). Of the Core's doors the backup
alone declares: its folder, and the service Brain sees there (§6). A void consent is
asked about wherever a door is consented to: Portas' Autorizar de novo, the extension's activation dialog (the door is
asked about as one never consented, never listed as restored). The undo of a turning off is no consent: it passes no
gate, so the switch comes back with the consent as it was, and one the declaration left behind meanwhile stays void
until the owner authorizes it again. Anyone closes a door, since closed is the safe side, but one whose being open
protects the owner: the weekly backup, which only he closes, in person or relayed (`DoorSetting#protects?`, D-11, #70).

## 3. Foco: Google Calendar (J-01)

- **Plan** (`FocusPlan`, computed by the app, never by the LLM). The planner places open `mine` tasks that have a
  due date and an effort into the owner's **shifts** (B-14), around busy time. It works earliest deadline first, with
  a buffer between meetings and a daily cap. Busy time comes from the latest calendar snapshot the agent took (a
  `gcal` source). The plan shows as a week grid next to the current calendar. An event is busy unless it is
  `transparent` or `cancelled`, or he declined it, or it is Brain's own, a block some plan here has or had, and stands as Brain wrote it (the next plan takes its place;
  the block that is going on stays in the way); a calendar that is missing, old or unreadable is said on the page and in the answer.
  Built with P6-02b ([ADR-0032](../adr/0032-the-readings-of-foco.md)).
- **Change** (P-12). The owner drags a block, pulls its edges or uses Ajustar, inside his shifts and off what is busy.
  Each change gives the plan another digest and has its undo.
- **Approve.** The owner approves the plan as he sees it (its `digest`) and the very events that leave and come out (the payload's): the
  gate shows each one. An agent that relays him names that payload's digest and his literal words. A move after his yes, even
  before the send left, asks for another one. The plan waits in Revisão while his yes would change something and the door can work.
- **Apply** has two modes:
  - **Agente**: a door run with the calendar tools.
    - Each block becomes an event marked as Brain's, carrying the task code. The mark is a line of the description,
      `brain:FOCUS-####` with the event's own start, end and title (a short digest), since the connector sets no private property
      (P0-07).
    - `focus.apply` makes the calendar as the plan: the blocks ahead that are not there go in, and Brain's events that are not the
      plan's come out in the same yes. What stands there is worked out from the sends he approved and from what each run read
      back (`Focus::Standing`), so it needs no table. The page says how much Brain put there, in part included, and when his agent last
      looked, since what he deleted by hand is known only then. The blocks already there go in the payload with their events' ids, so any
      send puts back one he deleted; when there is nothing else to do, the button is Conferir e repor, and nothing waits in Revisão.
    - A plan at the planner's most (3 hours a day, 7 days, blocks of half an hour) goes in, is replaced and comes out, each with one yes (§2).
      What keeps one of the two sends from leaving is said beside the other's button, and does not hide it.
    - A send that stopped before a later yes is not taken up again.
    - What only he can settle is on the page, each event with its day, times and title: the blocks asked for that nobody knows whether went in (and then the
      page does not say that none is there), and every event with Brain's mark that this Brain has no record of writing, which he deletes himself: a file he
      imported, of this plan or an older one, a copy, another Brain's. Those begun or over are counted. A copy of a block that he moved is his, and the block stays.
    - Before deleting any event, the agent re-reads it, and Brain has compared it: one with no mark, or that he moved or
      edited, is never touched (ADR-0032 item 12).
  - **ICS** (P6-02d): the page's link downloads the blocks still ahead as an `.ics` file, and `focus.file` gives an agent the same, with
    no agent run, no door and no API. He imports it himself: Brain does not know whether he did, cannot undo it there, and the page says so.
- **Sync** (P-11, owner, 2026-12-15; P6-02f, `Doors::Calendar::Removal`). Auto-sync removes, by itself, the future blocks of tasks that
  closed: done, dropped or merged (P-12). This is the one unattended calendar write D-10 allows: the manifest declares it
  (`unattended: [remove_closed]`, [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md) Amendment), and the door's consent covers it.
  - It is a run that looks, then runs that delete, then one that looks again, each with only the tools it needs. The one that deletes has
    `get_event` and `delete_event` alone: it lists nothing, so it reads no invitation of anybody's. Only an event this Brain recorded as it wrote it, and
    that the look read back as it was written, is taken out. What he changed stays, and so does a block that begins within the next 30 minutes, the
    longest an agent works; the agent is asked to look at the hour again too.
  - Before each turn that deletes, Brain asks again which tasks are closed, what the hour is, whether he left it on or cancelled the round, whether the
    same agent is at the door and whether another job began: a task reopened meanwhile keeps its block.
  - **The last look decides, not the agent that deletes.** Only a block that a look no longer finds is recorded as out, whatever the turn that
    deletes said. One the agent said it took out and is still there, and a count of Brain's events that is not the one that should be, end the step
    in a warning. When the last look says nothing, Brain does not know, and the next round finds out.
  - **What nobody knows is followed from what was asked for, not from what is still to take out.** The next round looks for each such block, by its id, also
    when its task was reopened or its hour came, and deletes none that is not listed any more. One the agent said it took out and the last look still found
    as Brain wrote it gets a second look, which settles it: gone by then, its line says so and not that Auto-sync took it. The days whose events the agent
    lists stay the same: from today to the last one a send reached.
  - **An agent that never read those events is not asked**: another agent has another connector, maybe on another account. And when a look finds none of
    the events it asked for and no other the door knows, Brain takes it for another account's calendar: it says so and forgets nothing.
  - It never works beside a send, one that waits included, a restore, an import or an update. With the door shut, Foco off, the action turned off,
    no agent, or no block to take out, no agent is asked for anything, and the step says why.
  - Each block that left is an event of its plan (`focus_removed`), in the activity drawer with an undo of its own. Desfazer writes that very
    block again, and that click is the approval (P-13): it is a send, refused once the block's hour came, and the block he put back is not taken out
    again. An agent alone and a run with nobody present cannot undo it.
  - What a round asks for is kept before the agent starts. A round that was cut says that it does not know, and the next one looks first, asks only
    for what is still there, and records what left meanwhile as found gone.
  - With Auto-sync itself off no round comes, so a plan whose old blocks are to leave waits in Revisão, as it does with the action off. A restore is
    refused while a round is at it.
  - The card Sincronização, on Foco's page, has the switch (the setting is Auto-sync's, and this is its one editor), how many blocks are to leave, those
    that left and are still ahead, each with Desfazer, and those nobody knows about. Of these it says that the next round looks only while one can: the
    action, Auto-sync and the door on, and an agent there that has read them. After a look that found none of the events Brain knows, it says that, and
    not that the blocks are there.
  - Until a round has his connector (P4-13i, §2), neither that card nor the door on Portas says that a block leaves in the next one: both say that
    Brain does not free the connector yet and name Atualizar a agenda. Both say it by the constant the runner goes by (`Doors::AgentRun::CONNECTORS_ALONE`).
  - The blocks of a closed task leave the plan's own send and its file too, unless he put them back.
- **Undo** (`focus.remove`, Tirar da agenda; P6-02e) deletes the blocks this plan put there that are still ahead and as Brain wrote them, with
  its own yes. The next `focus.apply` is its undo.

## 4. Exports, share and publish (J-03, K-05, E-18)

- **Kinds** (Brain 2's `share` kinds plus), each registered by its owner ([`11`](11-extensions.md) §3):
  - the goal report: Core;
  - the opportunity map: the `opportunities` extension;
  - the dashboard snapshot and the project, person, week, recap and period reports, with what an agent wrote of the week or the month under a heading that says so: the `reports` extension, as one kind, `reports_report`, of the report whose code
    it is given (P7-02). It says what the report says, of the day it was made, and only when it was exported.
  - all the records of one extension, `records`, by its name: Core (P7-06e, [`11`](11-extensions.md) §9). The owner makes it, in person on the page, before he removes one or updates it to a version that hides some of them (P7-06g). It
    never goes to Drive, and no agent makes one: it has what no command shows them. An agent reads of it that it was made, and its files' names.
- **Formats.** Every export comes as **Markdown and HTML**. The HTML is **rich and interactive**:
  - one self-contained, offline file;
  - the app's own compiled CSS, in both themes;
  - small inline JS for filters, tabs and search, with serialized data HTML/JSON-escaped (never raw-interpolated into `<script>`);
  - no network requests.

  It is written for readers without Brain: no jargon, codes shown only in the sources section, nothing from
  `watching`, no drafts. In a text, the code of one of the sources gives way to its title and any other to "um registro
  interno", except inside an address, which stays whole ([ADR-0029](../adr/0029-the-readings-of-the-exports.md) item 10).
  Both files are made or neither is.
- **Destinations.**
  - The local folder (default `<data>/exports`, changeable).
  - Optionally, a **Google Drive folder**, given by its link and written with the agent's Drive tools.

  The choice is remembered for each export kind (J-03), and for each goal; an agent names no new folder, of the computer or of Drive. The local folder is chosen by the owner in person, and it is none of
  Brain's own, the system's or a repository's; one a cloud service syncs is accepted, and named. Beside every Exportar, as on Portas, the page says when the folder is such a one or when nobody can tell where its files go.
- **Replace.** A new export of the same kind and subject replaces the older file at each destination. The replaced
  version is kept (locally in `.previous/`, on Drive as a file revision), so Desfazer can restore it.
  - **Locally, only a file with the bytes Brain wrote is replaced or taken back.** One he edited, or that was already there, stops
    the export or the undo, with nothing moved ([ADR-0029](../adr/0029-the-readings-of-the-exports.md) items 11 to 15). So does an
    older version he put back. Brain deletes no kept version: each is about 219 KB, they add up, and he empties `.previous/`.
  - **The answer says where the files are** (`folder`, and each file's name), for the agent to tell him.
  - **On Drive the file is updated in place, never trashed and created again** (J-09): its ID, and so its link, must
    stay the same. When the agent's connector cannot rewrite a file's content, the export goes through a Google Drive
    for desktop folder (which is to update the same file; **not tried yet**: the local
    replace moves the old file to `.previous/` and gives its name to a new one, so a shared link may follow the old one,
    ADR-0029 item 8); for the Markdown export only, a Google Doc rewritten through the
    Docs tools also works. The interactive HTML export needs one of the first two. P0-07 recorded it for Claude Code's
    connector ([report](../reports/google-connector.md)): `update_file` cannot change a file's content, so the Markdown
    export on Drive is a Doc rewritten through the Docs tools, and the HTML export goes to the local folder or a Google
    Drive for desktop folder. Conexões › Google detects this from the tool's inputs, never from the agent's name.
- **Approval.** Writing to the local folder needs none; it is the owner's act (`doors.export`), his or relayed: an agent alone is
  sent to his gate, and an unattended run is refused. Writing to Drive passes the door gate (§2).
- **To Drive** (P6-03d, [ADR-0029](../adr/0029-the-readings-of-the-exports.md) items 16 to 21). `doors.export` with `drive`, a folder's
  link, writes the local files and asks: nothing leaves. The export waits in Revisão and on its page (`/exportacoes/PUB-0001`),
  with the exact text, until his yes to it (`doors.export_send`) or his no (`doors.export_drop`). He reads it as the document it
  is, line by line, what else is handed over with it below; an agent that relays him reads the payload's JSON (#402).
  - **What leaves is the export's own file**, compared with its digest, though the record changed since; the page says that it did.
    A relay sends back the `digest` of what it showed him (`doors.export_show`): a yes to an older text is refused.
  - **The run** (`export_send`, one at a time) hands the agent the text, the Doc and the revision Brain last saw. The agent looks
    first, and writes nothing when the Doc is at another revision (`mudou`) or is in the trash or out of reach (`sumiu`). Either is
    said on the item, and only another yes goes on. The first send makes the Doc, and the next ones write in it.
  - **The read-back** compares the whole text and names what it did not compare. The Doc's link is made from its id, never taken
    from the agent's answer.
  - **One yes is one send, and a run goes out under its own yes alone**, never under another given to the same text
    (`Approval.verify`'s `only`). A run that stopped with no answer may have written:
    taken up again it sends nothing and asks for another yes, whose dialog says so. So does an older run, once anything he was shown
    (the text, the place, the last send nothing confirms) is not what would leave now.
  - **What a send may not work beside** (`Export::Drive.busy`): another send, an update, and a restore until it is told, which
    waits for a send too. The Brain a restore brings would not know the Doc, and would make another. A copy, an Auto-sync, the
    memory's work and connecting an agent are no obstacle.
  - **After a restore, a send that would make a new Doc says so first** (ADR-0029 item 32): the copy's date, and that the folder may
    have a Doc this Brain does not know. In a Brain made from Brain 2 it says so of what was sent before the import, from Brain 2 or from
    another Brain that was here; an import is no copy, and is not said to be one.
  - **The page says a text is on Drive only while no send since is unconfirmed.** An export made again, even with the same text, is a
    new look at the Doc: that is how he puts back one he changed or trashed there.
  - **What the door or the agent lacks is said before his yes** (`Doors::AgentRun.refuse_unready`): consent, tools, a connected agent.
  - **Undo.** What left is irreversible (whoever opened it has read it). Undoing the export puts the version before in Revisão, to
    go to the same Doc; until his yes the Doc keeps the newer text, and the page says so. Brain never trashes the Doc.

## 5. Goal export (C-09)

- Every goal can have an **export folder**: a local folder, chosen by the owner in person on its Exportar tab, and a Drive folder
  (by link) written through the agent, remembered for that goal. With none chosen it uses the general folder of §4,
  whose one editor is on Configurações › Portas, *Exportações* (Q-50): his in person, with an undo and no command
  ([ADR-0029](../adr/0029-the-readings-of-the-exports.md) items 26 to 29).
- "Exportar goal" writes `brain-goal.md` and `brain-goal.html` there, replacing the earlier ones (with undo, as in
  §4); in the general folder, which goals share, the names have the code. Two goals never share a folder of their own. On Drive goes
  the Markdown alone, as a Doc; the page goes to a local folder, one that Google Drive for desktop keeps included.
- A change of folder moves nothing: what was exported stays, with its undo.
- Auto-sync refreshes the files of goals that changed, in local folders only, because Drive writes need the owner. It refreshes only
  what he exported and is still in its folder, never putting back a file he took away, says which it did and which it could not, and each has its undo (items 30 and 31).

## 6. Backup and restore (C-11, J-04)

- **Content.**
  - An online SQLite snapshot (`VACUUM INTO`) of the primary database. Not the queue, cache or cable files: they
    hold no fact, and the cable's messages are rendered owner HTML, trimmed after a minute as later broadcasts are
    written ([`01`](01-architecture.md) §8).
  - The Active Storage files.
  - A JSONL export of `events`.
  - The packages of the declarative extensions (`<data>/extensions/`, #372), as text.
  - The settings and preferences. J-04 and B-12 ask for the owner's setup, not only files.
  - A manifest of path, size and sha256.
- **The live database's files are SQLite's alone** (issue #89, [ADR-0001](../adr/0001-active-record-is-the-truth.md)'s
  amendment). Brain backs up while it runs, so P6-05 follows this:
  - The snapshot is made by `VACUUM INTO`, on a connection of the `sqlite3` gem, into a file of its own. The archive,
    the size and the sha256 of the manifest read **that file**, never the live one.
  - No code opens, reads, copies, digests or archives a live `*.sqlite3`, `-wal` or `-shm` as a plain file, so none
    walks `<data>/` or `<data>/storage/` whole: the archive names what goes in (the snapshot, `<data>/files/`,
    `<data>/extensions/`, the rest of the list above).
  - The snapshot counts only once it opens and passes `integrity_check`. When SQLite refuses it (`VACUUM INTO` stops at
    a damaged page) or the check fails, the backup failed and says so. There is no second way to copy, and the older
    copies stay: a failed run prunes none.
  - Restore writes the snapshot into the new data directory before any connection opens it there, and switches with
    Brain stopped. It never writes over, or renames, a database file a running Brain holds open.
- **Secrets.** Encrypted credentials go in, but `master.key` does not
  ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)).
- **When.** Weekly, and on demand, into the owner-configured local backup folder (`<data>/backups` by default). Brain
  keeps the newest N copies, deletes only its own `brain-backup-*` folders, and refuses agent/unattended attempts to
  write backups to arbitrary filesystem paths.
- **As built (P6-05a, [ADR-0025](../adr/0025-the-readings-of-the-backup.md)).**
  - A copy is a live job (`Backup`): database, files, history, setup, list, check, and the rename that gives it its name.
    It is a folder with `brain.sqlite3`, `arquivos/`, `historico.jsonl`, `configuracao.json`, `extensoes/` and `manifest.json`. A cut at
    any point leaves no folder of a copy's name that is not whole, and the older copies as they were.
  - The files are those the snapshot's rows name. One added meanwhile is out, with its row; one that left meanwhile makes
    Brain take the database again.
  - **The declarative extensions' packages** (#372, ADR-0025 item 30) are read as a start of Brain reads them. One that holds a link, a
    stray or a too large file is left out, and the step, the list and the restore's gate name it. A copy with packages is of
    format 2, which a Brain from before them says that it cannot read and leaves alone; one with none is of format 1. While an
    extension has a row and the last copy is without its package, the newest copy with it stays beyond the owner's number, and the page
    says why; at most three that read back stay for packages alone, and the last copy with a package beyond them goes only at the
    backup after the one that names it.
  - Configurações › Backup (the owner's pick B) has the last copy first, then the folder, the day, the time and how many are
    kept (4, 8 or 12), then the copies with "Mostrar na pasta". The folder and the schedule are the owner's in person: no
    command, and the model refuses a relayed voice.
  - `doors.backup` (`brain_doors.backup`) makes one now: the owner's, or relayed. It takes no parameter.
  - Brain deletes a copy only when every document in it that Brain should still have is either whole in Brain today, or in a
    copy that stays and that was read back just now (`Backup::Pruning`). Of one missing or changed today, the last version any
    copy has stays too. The version a quick note had before he edited it (P3-16c) goes in every copy, but is no document Brain should
    have: once he deletes it from the folder, no copy calls it missing and none stays for it. So more may stay than the owner's number, and the page
    says which, what for, the space they take and how it ends. A copy that misses originals is a warning on the page, in Saúde and in Visão geral. What a disk
    does not let go is named, never said to be gone.
  - The weekly copy runs with nobody asked, so its door has words of its own (`Backup::Consent`) and its consent is for
    one folder: it follows the owner only where Brain sees no synced service, and any move into one asks again (ADR-0025
    item 11). Brain never says that a folder goes up to no account (item 12).
  - The weekly copy is due once the owner's hour passed with none made, so one the computer slept through is made on waking.
    Its switch is the door `backup` on Portas.
- **Drive** ([ADR-0007](../adr/0007-google-through-the-agents-connector.md)). To get a backup onto Drive, point the
  backup folder at a Google Drive for desktop folder. Google then uploads each copy, and Brain needs no credentials.
  The on-demand copy sent by the agent is dropped (N-12).
- **Restore** (the owner in person, confirm gate: no command, so no agent and no relayed voice). The owner picks a local
  backup. Brain restores it into a **new** data directory, verifies it, switches to it, and keeps the previous one for
  rollback. The restore also brings back the setup preferences.
- **The engine, as built (P6-05b, [ADR-0025](../adr/0025-the-readings-of-the-backup.md) items 13 to 24).**
  `Backup::Restore.from_copy` and `.back_to` take the owner in person as an argument, and start one live job, the
  file `<data>/restore/job.json`:
  - **Beside the Brain that works** (`Backup::Restore::Preparation`): check, safety, build, migrate. A Brain whose `storage/` or `files/` is a link
    is refused. The chosen copy is read whole and judged, with the room for both what follows; a copy of today's Brain is made and read back; a new data folder is
    made in `<data>/restore/staging-<id>/` and brought to this version. Whatever does not hold ends the job with nothing changed.
    - A folder or a disk that went away is said as that, never as a bad copy.
    - What a cut move left in the owner's folder, before or while the restore waited, is settled in Saúde first: only this Brain can name it.
    - Newer, and refused, is a Brain with a version of the Core that this one lacks (`core`, in the copy's list and in the kept
      Brain's note). An extension's versions say nothing of it, and its tables come along.
  - **In the detached program** (`bin/brain-updater restore`), with the updater's journal, lock and flushes
    ([`08`](08-install-and-operations.md) §5): stop, switch, start, health. It goes on only when SQLite says no process has a
    live database open. It cuts no move of a file of the owner's: from when a restore is
    under way until it is told, none begins and none is undone, in words that say why, and those under way are waited for. Then `storage/` and `files/` change places with the new folder's, by renames, and what was live stays
    whole in `<data>/restore/kept-<id>/`, with a note (`brain.json`) of until when it was his. Brain starts, and has to answer, be this version and be sound; if not, everything goes
    back and today's Brain starts.
  - **The first start after the switch** closes, before Brain answers a request or runs a job, the runs that waited or were
    halfway in the copy (`Backup::Restore.arrive`). Nothing that waits is asked for again until the restore is told.
  - **Then it** (`Backup::SettleRestoreJob`, `Backup::Restore::Outcome`) tells it once in Atividade,
    takes from the kept Brain the account of what the memory server holds and asks for one sync (never while memory is off in
    either Brain, nor to a host the one that was there did not send to), and writes the search index again.
  - **The packages of the declarative extensions** (`Backup::Restore::Packages`, ADR-0025 item 30). Their folder does not switch: of the
    copy's, those with nothing of their name in it are put there once the restore is told, each judged as at an install. What is
    there stays as it is. They come off, the way back included, and Brain starts once more to show them, when nothing is at work. The
    gate says which come, which stay as they are today and which the copy is without, or that a copy from before #372 has none, or
    that Brain cannot open the folder of this computer, and then none comes and all the rest is restored; the page says which came and which did not.
  - The copies newer than the restored one stay until the owner deletes them. The page marks them and says what they take.
    Those made before a restore are outside the owner's number: of the tries that failed the newest stays, and the next backup
    takes the others.
  - An import from Brain 2 into a Brain that has records is the same act from another origin ([`09`](09-import-from-v2.md), P9-01c).
  - The way back is the same, from the kept folder. It never runs beside an update or a step of a backup, nor they beside it.
  - What a cut leaves, and what the next start does, before a database opens:

    | Cut during | On the disk | The next start | What the owner is told |
    |---|---|---|---|
    | check, safety, build, migrate | today's Brain, live and untouched | nothing to settle: Brain never stopped. The five-minute look closes the job once nobody holds its lock, however long it was quiet, and sets the new folder aside | "não foi adiante, e nada mudou" |
    | stop, or before the first rename | today's Brain, whole | sets the new folder aside | the same |
    | the wait for a move of the owner's file, which died | today's Brain, live and untouched | nothing to settle: Brain never stopped | "não foi adiante, e nada mudou"; Saúde names the file |
    | the stop, which cut a move of the owner's file | today's Brain, whole | the program starts it again at once | "não foi adiante, e nada mudou"; Saúde names the file |
    | the renames, up to the journal of the last | some folders moved, each whole | goes back by renames | "não se completou, e o que estava aqui voltou como era" |
    | after the journal of the last rename: start, health | the restored Brain live, today's in `kept-<id>/` | stands | "Este Brain é o de …; o que estava aqui antes continua guardado inteiro" |
    | the way back of one that did not hold | some folders moved, each whole | goes on going back | "não se completou, …" |
    | the first start, before what waited in the copy was closed | the restored Brain live, today's kept | closes it first; when it cannot, does not start, and the program puts today's Brain back | "não se completou, …"; with that program gone, the start's log |
    | between telling it and closing the job | the restored Brain live, today's kept | goes on from there, and tells nothing twice | as after the last rename |
    | once a way back stands, before its source is let go | the kept folder it came from, with no `files/` | sets it aside and deletes it | nothing: that Brain is the one that runs |
    | a folder is gone, or somebody moved one | what there is | refuses with a clean exit, deletes nothing | the icon says so, and names the folders |

  - Saúde has a row while there was a restore, Atividade one line (`restore_applied`, `restore_rolled_back`, `restore_failed`),
    and `brain open` waits for one that switches.
- **The gate and the page, as built (P6-05c, [ADR-0025](../adr/0025-the-readings-of-the-backup.md) items 25 to 27).** "Restaurar…" on each
  copy and "Voltar para a anterior" on each kept Brain, on Configurações › Backup, only on an installed Brain and only for the
  owner in person: no command, no JSON face, no tool.
  - The confirm gate says which copy and from when, whether there is a newer one, how many documents it is without, all that is only
    in today's Brain, changed or comes back (the main records counted, the others by name), what he moved in, what stays off, goes
    off or comes on, which agents to connect again, that today's Brain is kept and how to go back, that Brain restarts, and the
    providers' keys. Its ticket binds all of that (`Backup::Restore::Plan`): any of it changed asks again.
  - What is off today stays off; what is on in both stays on as he has it today; what the copy has off goes off, and he is told
    (`Backup::Restore::Openings`). It is written at the first start, before Brain serves, and the page names each, with why and the
    way to turn it on. The way back is exact. An agent counts as one, whatever tokens it had. The native extensions' boot file and
    the agents' allow rules, which are beside the databases, follow the rows once the restore is told
    (`Backup::Restore::Beside`); no native code runs before that.
  - The page follows the steps through the restart, and says so while the switch waits for a file of his on its way; then it says how it ended, in Saúde's words. A refusal is said beside its copy.
  - A kept Brain takes space until he lets it go; Brain never deletes it by itself.
- **Letting a kept Brain go, as built (P6-05d, [ADR-0025](../adr/0025-the-readings-of-the-backup.md) item 29).** "Apagar de vez…" on each
  kept Brain of Configurações › Backup: the owner in person, one at a time, with no undo, no command, no JSON face and no tool.
  - The gate is the typed one. It says that this cannot be undone, until when that Brain was his, its size and files, and what is lost:
    the records, the history, the settings and keys, and the files that today's Brain does not have or has different
    (`Backup::Restore::LettingGo::Comparison`: every row and, up to 256 MB and 10,000 files, every byte). What was not compared is
    named every time. It says whether the copy made before the switch still has every file of its list, and that today's Brain and the
    copies stay. Its ticket binds that and every entry of the folder: any of it changed asks again (`Backup::Restore::LettingGo::Plan`).
  - Only a folder with a name the engine gives, real at every level, on one disk, with Brain's note or a database of Brain's, and
    with nothing in it that is in use, may go (`Backup::Restore::LettingGo::Proof`). One with a part missing never does here, nor any
    while a restore that could not be undone waits to be looked at. The look changes nothing in the folder.
  - It is refused while a restore is under way or not told yet, and while a backup runs.
  - The folder's name says how far it has come, so a cut at any point leaves it whole and kept, or let go and with its event
    (`restore_kept_deleted`), and doubt never deletes. The erasing holds nothing up: what a disk refuses is said on the page and in
    Saúde, and tried again every five minutes.

## 7. Opportunity folders and one-pagers (J-05, J-08)

**Built so far** (P6-06a, [ADR-0033](../adr/0033-the-readings-of-the-opportunities-folders.md)): the root folder, named by him in person on Pastas no
Drive (`/portfolio/pastas`), and one subfolder for each opportunity he chooses, made and put in the trash each with his yes to exactly that
(`opportunity_drive.make`, `opportunity_drive.remove`). A folder in the root whose name begins with the code is the opportunity's, whoever made it: Brain
uses it, makes no other, and outside a closing (below) never puts it in the trash. The undo takes only the folder Brain made, as it left it and empty.

**The one-pager** (P6-06c, [ADR-0034](../adr/0034-the-readings-of-the-one-pagers.md)): `opportunity_drive.page_make` makes it in a folder that is there, each with his yes to its whole text, and `opportunity_drive.page_remove`
puts in the trash the one Brain made, as it left it.

- **What it says.** The Resumo is Brain's: area, kind and stage; problem, suggestion, Evolução da solução (below), expected gain, priority (a suggested score says so), what it became in the plan and the process it improves, and the files linked to it, by name. Each value is in a named range
  (`brain:<key>`), and so is the title. The Detalhamento comes with the request, in simple Markdown (titles, items, paragraphs); blank, it is the last he approved. A code of Brain's has its title beside it.
- **One.** A Google Doc in the folder that is called a one-pager and has the code, or one linked to the opportunity as its `one-pager` (Brain 2's come so), is its one-pager: Brain makes no other and writes nothing in it. An empty one that Brain created is
  written by his next yes, while no look ever saw a text in it and nobody commented on it: one he emptied is his, and neither a yes nor Desfazer touches it. An empty one of anybody else's is not written in.
  When Brain was sent to write and no look read the text since, an empty one may be one he emptied: only the revision of before the writing says that nothing went in. Otherwise the gate, of the text and of Desfazer, says that nobody knows (`unsettled`).
- **A link of his.** A `one-pager` link counts by the Drive file it certainly points at, however its address is written (`DocLink::Ref`). One that is not on Drive (a path, a page) keeps none from being made, and the page names it.
- **What does not fit** in one request to the agent (24,000 characters with the instructions, or 25,000 as a Windows command line writes it, each quotation mark counting twice) is refused before his yes. Nothing is cut.
- **The Resumo in step** (P6-06d, ADR-0034 items 9 to 11). `opportunity_drive.page_sync` (Atualizar o Resumo) puts what Brain has now in the lines that changed, the title included, each time with his yes to those lines, before and after. It is offered for
  the one Brain created and wrote, and writes only inside the ranges it named that the look finds as it left them (`replaceNamedRangeContent`, by the revision just read). A line somebody edited, moved, unmarked or commented on is his: nothing is written, and the outcome names it and says why. One that reads what Brain has now already is left alone, and the others go.
  All the lines he approved go, or none. When none changed it is Conferir o Resumo, which only looks. After half a writing, or one nobody could check, the outcome says of each line what became of it. This has no Desfazer, and the gate says so. Nothing of it happens by itself (Q-125).
- **A row it lacks** (P6-06k, ADR-0034 items 21 to 24). When a newer Brain gives the Resumo a row that a document made before does not have, the page says which. In the one Brain created and wrote, while the whole text is as Brain left it and nothing is open on the Resumo, Acrescentar ao Resumo (`opportunity_drive.page_add_rows`) puts it in its place, each time with his yes to those very rows. Anywhere else nothing
  is written, and one line says why and what he can do. The place is Brain's to work out, the look has to find each row there and the table no longer nor shorter, and the writing names the revision it read. The look after it compares the text of the body, and what is suggested, with those of before plus these rows; anything else is a failure that says so. From then on the row is kept in step as the others. Until a look saw what became of a writing, only Conferir o Resumo is left. It has no Desfazer, and the gate says so. Nothing of it happens by itself.
- **When the two disagree**, the page names each line that is his, why, and what Brain has for it, and what he can do. Of the problem and the suggestion it asks which counts: he puts Brain's text in the document, or corrects the opportunity. The lines Brain builds from the fields he corrects there. Once a look finds that the two agree, the line is kept in step again,
  unless its mark is gone: that one he keeps by hand. Brain overwrites neither.
- **Suggestions** (P6-06h, ADR-0034 items 18 to 20). `opportunity_drive.page_suggest` (Deixar uma sugestão) leaves a text for the Detalhamento at the end of the one Brain created and wrote, in the Docs API's suggest mode alone, each with his yes to that very text (2,000 characters at most). The look after it tells a suggestion from a text that went straight in, which is a
  failure and is said so. The card lists the ones that wait and what became of the others. With a blank text it is Conferir as sugestões, which only looks. After the write everything that is only suggested must be what was there before plus this text once, and nothing else changed: anything more, or less, is a failure that says so. A text found in the document that no look saw as a suggestion is said to be either taken in by somebody or written straight in. One that was there and that two looks no longer find, in the text or as a suggestion, counts as refused, and that text is not left again, unless a later look finds it there after all. It has no Desfazer: he takes it or refuses it in the document, and while it is there, or once it is in the text, the Desfazer of the one-pager leaves the document.
- **"Deixar como está"** (P6-06j, ADR-0034 item 15; `opportunity_drive.leave_line`, and `opportunity_drive.bring_line_back`, Voltar a perguntar) takes a line that is his off that list, into the ones he left, until its text in Brain, or why it is his, is another. It is his, in person or by his words through an agent,
  which names the line's `digest` from `opportunity_drive.show`; a page that shows what the line no longer is, is refused. Nothing goes to Drive, and the others are kept in step as before.
  The line is not written while his answer stands, also once it is as Brain left it again (its comment resolved, say): then Brain asks once more, and only Voltar a atualizar puts it back in step. The outcome of a look names it as left, and asks nothing. Voltar a perguntar takes the answer back; Desfazer too, and gives back the answer that stood before it, if any.
- **An agent that relays him** sends the text and his words; with no digest, or another's, the refusal brings the whole text that would go (`shows`) and its `digest`, to show him.
- **Its sources.** Once it is seen there, the root and the one-pager are listed on Fontes, which the gate says. One he turned off or took off stays so. Desfazer leaves the one-pager on Fontes, which its gate says.

**`Fontes`** (P6-06e, ADR-0034 items 12 to 14): `opportunity_drive.copy_make` copies one document to the `Fontes` subfolder of a folder that is there, each with his yes to its whole text, and `opportunity_drive.copy_remove` puts in the trash the copy Brain made, as it left it.

- **Which.** The originals linked to the opportunity, and its evidence. Of these, a processed one of the kind `documents` that is no snapshot. The page counts the others and says that they stay in Brain; the Core refuses them whoever asks.
- **What goes.** The file, whole, when it is `.txt`, `.md` or `.csv` and fits in one request to the agent. Any other is listed with why, and he may put it there himself (Q-129). Nothing is cut or converted.
- **One.** `Fontes` is made once, by the first copy. A file in it whose name begins with the original's code, or is its file's name, is its copy: Brain makes no other and never changes it. With two of either, Brain picks none.
- **Read back.** The agent reads the file after it wrote it, and Brain compares the text. When it is another, he is told, and Desfazer takes it out. When nobody could read it whole, that is what is said.
- **Not recorded.** A file that turns up after one was asked for, with no answer that says the agent created it, is named so, with whether its text is the one he approved. Brain never trashes it.
- **An agent that relays him** gets the whole text and its `digest` from the refusal, as for the one-pager.

**Closing** (P6-06f, J-08, ADR-0033 items 17 to 25, `Doors::Folder::Closing`): `opportunity_drive.close`, for an opportunity that ended and whose folder is there, each with his yes to that one, in person or in his words; `opportunity_drive.reopen` is its undo.

- **Delivered:** `[Done] ` goes before the name of the folder and of its one-pager, whatever the names are now. What has the mark already is left alone. `reopen` takes off the marks that Brain asked for.
- **Dropped:** a first yes sends the agent to look, and Brain keeps the folder's name and what it found inside, at every level: id, name, place and day of change. The page and the gate of the second yes say the folder's name, whether Brain made it, and each thing, what Brain has no record of having made first, and which subfolders the agent saw empty. Then the folder goes to
  the trash, whole. A thing that came, left, or changed since he read it stops it, and he reads the new list. With more than 50 things, or a list that does not add up, he does it himself in Drive.
- **Its way back.** Drive keeps the trash for 30 days, and only he restores it: the connector has no tool for it. The gate says so before the yes, the page says until when, and `reopen` then only looks whether it is back.
- **How it ended** is what the look after says. An act whose answer was lost is asked for once under a yes, and is told as one that nobody confirmed.
- **An opportunity that opened again** is not closed, and an approval given before a status change no longer counts, also when the opportunity ends again; one that was closed keeps its mark until `reopen`. With its folder in the trash he is told before he makes another.
- **"Agora não"** (`opportunity_drive.later`, and `opportunity_drive.bring_back`) takes it off the list and off Revisão until what waits is another thing or the opportunity changes stage.
- **Never by itself.** An agent alone and an unattended run are refused, and the yes that stays covers none of these acts. Only the turn that acts is given the tool that does.
- **Fontes of Brain** keeps the one-pager he trashed with the folder: taking a source off is his (ADR-0034 item 8).

**The yes that stays** (P6-06b, `Doors::Folder::StandingYes`): `opportunity_drive.sync`, a gate of its own that he alone opens and presses, in his session. Its sheet says what goes
out with nobody asked, a record an agent wrote with nobody there included, to which folder and who may see it there, by which agent, how many in a round and when, what never happens by itself, and how to stop it. `opportunity_drive.sync_stop` (Parar)
takes it back.

- **What is said of it.** Until a round has his connector (P4-13i, §2), the door wherever it is told of, its page and Configurações each say that a round may not make the folders yet.
- **What it lets.** Step 4 of a round of Auto-sync makes the folders of the open opportunities that have none, at most five in a round, those whose last send is the oldest first; what was
  left says so and comes in the next. Nothing else runs under it: no closing, no renaming, no trash, nothing put inside, nothing shared.
- **Which are missing** is less than what he may ask for: only an opportunity the door never asked a folder for nor saw one of, in any root. One he deleted, moved, renamed or undid waits
  for his own yes, and so does one whose yes would have to say something first (`unsure`, `elsewhere`, `restored`, `imported`).
- **How each goes.** One send of its own (`folder_send`), with its payload (which names the round), its rows in the egress register, its look before, its one write and its look after, its line
  in Atividade and in "O que o agente fez sozinho", whose Desfazer leads to the folder's own on the page, where it asks his yes (`Doors::Folder::WayBack`): "desfeito" once a look did not find it, and where to see it once it is his, or while the extension is off. `Doors::AgentRun.standing` is the one way in, and only from an unattended run of the Core's. A send of a round writes in that round or not at all: taken up again
  later it only looks.
- **What ends it, for good:** Parar; another root; the door or the extension turned off (or on again); an agent connected or disconnected since; another agent, or a declaration that changed; a copy restored. The same terms coming back do
  not bring it back: what changes with no event of its own (the declaration, or which agent the doors have) is written down as `door_setting_folders_ended` by the first round, or the first look of the
  schedule (every 5 minutes), that sees it. It is asked again before each run of the agent, so a round under way stops there. One run goes all the same: the look at what a write already under way left, which only
  reads (`StandingYes.verify`, `look:`), so that a folder that is there is known. The sheet and Parar say that such a folder may still appear.
- **What nobody knows stops the rest.** The round ends asking him, once for each folder, in Revisão, and no round makes another until his own press settles it; the page says so. A round that was cut asks in the next,
  and a folder it made with no line in Atividade yet has it then, once, with the round that made it as its source.
- **Where it is said.** Each sentence of the product that says he approves every send has another for a door with such a yes (`DoorSetting#approved`): Portas, its switch, the dialog that turns the extension on, the
  permissions and the overview. Rotina's list of what Auto-sync may do names it, and where Parar is. `DoorWordsTest` reads every text and every page for one that does
  not. It is a check of known wordings, sentence by sentence: one that says it in other words passes, and is for whoever reads the diff.

Switching the door on lets nothing go by itself: each act waits for his yes to it, and Auto-sync makes the missing folders only under the yes
above. The rest of what parts c to i build has no standing yes yet; ADR-0003's "door 6 (approved once, J-05)" is where theirs would come from. The door works inside one root folder the owner gives:

- **Folders.** One subfolder per opportunity (`OPP-####: título`), containing the one-pager (a Google Doc) and a
  `Fontes` subfolder.
- **`Fontes`** holds copies of document originals only. Meetings, chats, notes, videos and connector snapshots never
  go up. The one-pager mentions them as day plus participants.
- **Resumo: owned by Brain.** Two tables derived from the database, written into named ranges `brain:*`. When Brain
  changes, the lines that changed are rewritten, with his yes. If someone edited a line and it now disagrees with Brain, Brain does not
  overwrite it. Instead it asks which one counts (`o Brain vale` / `o doc vale`), and he applies the answer himself (built: "The Resumo in step", above).
  - Brain compares the named ranges, and never a table exported as Markdown. Whatever reads one back ignores
    Markdown separator rows of any alignment (`---`, `:--`, `--:`, `:-:`, with or without spaces). A separator is never a value, so it never opens a question (Brain 2 2.67.1).
  - **Evolução da solução** (P6-06g, ADR-0034 items 16 and 17; Brain 2 2.69.0) is a Resumo row computed from the opportunity's history: the reworded
    title, each status change with its reason, the project or deliverable that took it over, and the owner's
    notes in Brain 2. Opportunities it cites appear as `ID: Título`, with the address of their one-pager written after it when they have one. When the
    opportunity joined a project after the one-pager was written, the row's first line says the Detalhamento
    describes the earlier idea. One that was dropped has no such first line.
  - The doc's title is a named range too, and follows the opportunity's title.
  - **Upgrade** (P6-06k, on Q-126's default B). A one-pager an earlier Brain 3 wrote gets the rows it lacks in
    place, with their ranges, without touching the Detalhamento, each time with his yes and only while nobody changed its text. One
    from Brain 2 stays as it is, and the page says so. Until a doc is upgraded, sync writes only the ranges it has,
    and does not fail.
- **Detalhamento: owned by the editors.**
  - The agent writes it once, at creation: proposal, procedures, what to do and not do, and a timeline.
  - After that, it **only suggests**, based on new context, and never edits. Suggestions use the Docs API's suggest
    mode (`writeMode: SUGGEST`), as in Brain 2, and go at the end of the document (P6-06h, above).
- **Its own sources.** The door creates the two sources it needs, the root folder and each registered one-pager
  (`drive` and `drive-doc` on Fontes), in any presence, because the owner approved the door when he switched it on.
  It only creates: re-pointing an existing source, or turning a disabled one back on, stays the owner's. Every
  other `Source` change still needs the owner (§7 of [`07`](07-agents-and-pipeline.md)).
- **One one-pager.** Before creating a one-pager, the agent looks in the opportunity's folder for a doc with the
  same name, so a run that failed halfway never leaves a second doc.
- **"Relacionado"** shows each ID once: `Entregável — PROJ-8.4: Título — em PROJ-8: Projeto`.
- **Closing** (J-08): built, above.
- **Renaming after a title change** (J-08; P6-06i, [ADR-0033](../adr/0033-the-readings-of-the-opportunities-folders.md) items 26 to 30). When an opportunity's title changes, Pastas no Drive shows the folder and the
  one-pager Brain made in it with the names they have and the ones the title gives, beside the button. `opportunity_drive.rename` changes them at that press, or when he asks his agent, with no gate of its own: it keeps what Brain
  created. It is interactive only (`interactive_only:` in the manifest): no unattended run does it, nor the yes that stays. It runs with the closing tool, by `Doors::AgentRun.interactive`, and keeps a `[Done] ` already applied.
  - The press carries the digest of what he was shown. When the title, the stage or a name moved since, it is refused in words, and so is a run that waited. A dropped opportunity's folder keeps its name.
  - A name somebody else gave, that of a folder he made and Brain found included, is left alone: the press that finds it changes nothing, he is shown it, the next press renames the other of the two if that one's name is Brain's, and only his yes to that name (`opportunity_drive.rename_over`, on its exact payload) puts Brain's over it. One nobody read is read first, at a press too.
  - `opportunity_drive.rename_back` puts back the names the last change replaced, with no gate, while the ones Brain gave are there.
  - What Brain says of how the door's sends are approved, where he gives his consent, tells of this too (`DoorSetting#approved`).
  - When Drive refuses, since the connector usually changes only the files it made, Brain says so, and he changes the name in Drive.
- **What it never does.** It never deletes for good, moves or shares, and renames only as above. It refuses a folder
  outside the root and a second one-pager. Every ID appears as `ID: Título`, and after an opportunity with a one-pager
  comes the address of it.

## 8. Feedback as GitHub issues (J-06)

> **Dropped (P-07, owner, 2026-12-15).** Brain has no feedback screen and no feedback door; feedback goes to the
> owner's own app, Feed my app Back. The text below is kept as history and is not built.

- Issues go to this repository, `BVLCQ/Brain`.
  - The kind is in the title: `[Sugestão]` or `[Bug]`, never the local `FB-####`.
  - The body follows a mould per kind, and the moulds match `.github/ISSUE_TEMPLATE/` (a test compares them).
- **Login** (Q-02). The owner signs in through the **GitHub App "Brain"**:
  - the app is owned by `BVLCQ`, installed only on this repository, with Issues read and write;
  - Conectar GitHub shows a code, and the owner types it on github.com and approves;
  - GitHub limits the user token to the repositories where the app is installed and to the app's permissions, so it
    can touch only this repository's issues;
  - the token is a `Credential`.

  Brain 2's pasted token is not ported: a classic `public_repo` token can also push code to every public repository
  its owner can write to.
- **Without a connection.** Enviar opens GitHub's new-issue form, prefilled with the guarded text, and the owner
  submits it there. `feedback sync` finds the issue by its title.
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
- Auto-sync never publishes or retracts. That need becomes a question.
