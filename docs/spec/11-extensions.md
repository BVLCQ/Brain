# 11 — Extensions

Brain 3 is a Core plus extensions (N-01). "Extensões" is the product's word; code and these docs say *extension*.
The decision and its trade-offs are in [ADR-0010](../adr/0010-extensions.md). This file is the contract.

## 1. Shape

| Kind | What it is | Who writes it | Where it runs |
|---|---|---|---|
| **Official** | a Rails engine in `extensions/<name>/` in this repository, shipped in every release | this project, through the normal pipeline | in the process, calling only the public extension API (N-02) |
| **Declarative** | a manifest, schemas, screens built from Brain's components, Liquid templates, safe formulas, skills and routines | anyone, including the user's own agent | interpreted by the Core; no code of the extension runs (N-03) |
| **Native local** | a Rails engine in `<data>/extensions-dev/<name>/` | the user, for themselves | in the process, in developer mode only (N-06, §8) |

The outside work of a declarative extension (reading Slack, writing a Drive doc) is done by the owner's agent with its
own connectors, as for the rest of Brain ([`07`](07-agents-and-pipeline.md) §1). The agent is already outside Brain's
trust boundary, and the Privacidade screen says so.

## 2. The feature map

The owner confirmed every row on 2026-12-11. **C** = Core · **E** = official extension in 3.0 · **outside the plan** ·
**dropped**. Nothing is deferred (N-13).

| Area | Core | Official extensions (3.0) |
|---|---|---|
| Data and trust | one writer and events; codes and legacy IDs; provenance; the command layer with CLI and MCP; presence and tokens; gates, relay and undo; `Outbound` and the egress register; secrets; search and ⌘K; the extension runtime; the Extensões store; the agent kit | — |
| Interface | shell, nav registry, keyboard, themes, mobile; activity drawer and toasts; live jobs; Início; Revisão; questions; "O que o agente fez sozinho"; Configurações and Saúde; the reader and drop zone; timeline; Novidades | — |
| Daily work | tasks; duplicates; people; areas (used by `processes` and `opportunities`); decisions; wins and rich auto-close; planning; local exports (Markdown and interactive HTML, goal export included); profile; shifts; the daily brief; /ask | `reports`: week, recap, person and project reports, the dashboard snapshot |
| Intake | inbox, originals and artifacts; the pipeline; snapshot before use; the Fontes framework; watchers and the autonomy engine; doc links; PDF text | `slack`, `jira` (with the "card in Done" signal), `google` (Gmail, Calendar, Drive and Docs reads through the agent, plus the Drive export destination), `granola`, `git_repos` |
| Agents | connecting agents; skills; Auto-sync; the recall hook; user routines | — |
| Memory | the memory contract (routed recall, labels, "não consta", memory and knowledge banks, the `none` mode); the dossier, in every mode (records only with memory off); /ask and its sessions; `MemorySetup`; the memory runtime's code (`Memory::Runtime`, `Services::Watch`, [ADR-0012](../adr/0012-the-memory-runtime-in-the-core.md)) | `hindsight` (runtime behaviour through the contract: its container's variables and verify checks; LM Studio and `bge-m3`, banks, sync, rebuild, repair, providers per slot, reflect and mental models in full mode, the decider: MLX on Apple Silicon, hosted elsewhere; the cost meter) |
| Portfolio | — | `processes` (PROC-, hours per month, executors); `opportunities` (OPP-, stages, ICE and rubric, matrix, funnel, the opportunity map, promotion); `opportunity_drive` (folders and one-pagers) |
| Doors | the door contract; local backup and restore | `focus` (Google Calendar through the agent, and ICS) |
| Phone (N-14) | who gets in: the phone's own loopback port, pairing, the devices, what a phone may do, its name in History ([ADR-0035](../adr/0035-brain-from-the-phone.md)) | `tailscale` (P8-17, the way there: finds the owner's own Tailscale, turns one address on and off, says what fails, refuses Funnel) |
| Install | installer, icon, login service; the wizard; updates; support bundle and uninstall | `brain2_import` (import, check report, switch and the way back) |

**What a phone way's `look` answers** (P8-16; `Phone::Look`), each key optional. An extension with no `look` has nothing to say, and nothing against it.

- `said`: the first step, done ("ligado, com a sua conta").
- `problem`: `{ title:, text:, step:, hint:, open:, again:, closes: }`. It stops the way at `step`, `"way"` (what is missing on this computer) or `"address"`. `open` is `{ label:, url: }`, a page on `https` or one of Brain's, or `{ label:, program: true }`, the owner's own program, which the class's `open_program` opens on this computer at his press in person (P8-17b); `again` is
  the words of the button that looks again ("Já instalei"). While there is one, the way does not turn on and no phone is authorised. With `closes: true` it also closes a way that is on, at
  the minute's look (`Phone::Way.watch`): Saúde is red, and History keeps the title as the reason, until he turns the way on again. It is for what makes the address unsafe or no longer the one he accepted, never for a program that is off.
- `accept`: `{ title:, text:, what:, label: }`, something he accepts before the address is on. `what` is the very thing (a name that becomes public). Brain keeps it in the event of the way that opened, and asks again only when it is another.
- `notices`: a list of `{ text:, open: }`, worth knowing while it works.

The answer is a Hash, and `{}` when there is nothing to say; `nil` is no answer. `title` and `text` of a problem, the four of an `accept`, the `text` of a notice and the two of an `open` are always there. Anything else, and a `look` that
fails, reads "não deu para saber", with nothing to turn on. The words of an extension that did not ship with Brain stand in the quotation marks that say they are somebody's, and never in a message of Brain's.

It is asked when the page is drawn, except while a code waits, and once more before `turn_on`, so what the page showed a while ago opens nothing (`Phone::Look::Asked`). Pages share one answer for 3 seconds, and wait 5 seconds at most for it;
the press that turns the way on always asks for its own. A `look` that takes longer is one nobody knows, and is asked again after a minute, so it sets a shorter limit of its own. It is asked in a thread of its own, so it finds nothing
of the request there. `look`, `title`, `refuses` and `phone_program` run as the extension, never with the owner's voice, and may write nothing. `turn_on` and `turn_off` run as the extension too, may write, and have no limit from the Core.
`open_program` runs as the extension, writes nothing, and only for the press itself: the Core gives it no word of a `look`, so it opens what the extension finds by itself and nothing that an answer named.

**What a way may ask of Brain** (P8-17): `Brain::Extensions.phone_way("<name>")` answers what Brain keeps of its own way, a `Brain::Extensions::PhoneWay` with `port` (Brain's door now), `computer_ports`, `address`, `sent_to` (the door the
address leads to) and `state` (`:open`; `:resting`, taken back as Brain stopped and asked for again at the start; `:leaving`); and `Brain::Extensions.platform` which of the four systems it runs on (N-10). It keeps nothing of its own.

**Outside the plan** (N-11): other memory providers (community extensions) and the team hub client. Each may
come later as a new extension that only adds. Media transcription is the owner's agent's job, not Brain's (G-11).
**Dropped** (N-12): the on-demand backup copy to Drive through the agent.

The Brain 2 maps in [`../reference/v2/`](../reference/v2/) name Core homes such as `Portfolio::*`,
`Doors::Focus::*`, `Doors::Oppdrive::*` and `Import::V2`. Those homes now live inside their extensions.

## 3. Extension points

One public API serves official, declarative and native local extensions. An extension registers into:

| Point | What it adds | Rules it inherits |
|---|---|---|
| record type | a model or declarative schema, its code prefix (`OPP-`), state machine, gates and undo | one writer, events, provenance, the code registry (no prefix collisions) |
| command | an action in the catalog | the three faces, catalog parity, presence classes, gate kinds ([`03`](03-api-cli-mcp.md)) |
| nav item and page | an entry in the nav registry and its pages | number keys assigned by the registry, keyboard parity, the route sweep, the one page width (P-19: the page fills the Core's column and sets no width of its own) |
| record tab, Início block, ⌘K action | UI slots on existing screens | the same components and tokens |
| review item kind | an item in Revisão with the common anatomy | E-09; doors are never batch-accepted |
| skill | an MCP prompt and an installable agent skill | F-07; the skill lint (§6, R16) |
| routine | a step in Auto-sync, or its own schedule | D-10, F-08; runs in dependency order |
| source kind | a kind on Fontes, its read tools and the hard signal it feeds | G-03, G-07; the signal list stays closed |
| door | a declared door that the Core runs | [`06`](06-doors.md) §2 |
| export kind | a Markdown and HTML export | [`06`](06-doors.md) §4 |
| memory provider | an implementation of the memory contract | [`05`](05-memory.md); exactly one active |
| health check, settings panel, wizard step | rows on Saúde, Configurações and the wizard | B-07, B-12, B-13 |
| phone way (N-14) | how a phone reaches this Brain: `ext.phone_way :key, with: "Class"`, a class of the extension's own. `turn_on(port:)` sends one `https` address to that port of this computer and answers the address; asked again, it answers the same one; `Brain::Extensions::PhoneWayRefused.new(problem)` says what it only then found to stop it, in the shape of `look`'s `problem` and read as strictly, and the page shows that in place; whatever else it raises goes to the log alone. `turn_off` takes it back, and may be asked again; `refuses`, optional, answers the names of the headers that say a request may not come in; `title`, optional, names its step on Configurações › Celular; `look(port:)`, optional, answers how the way stands, in the extension's own words (below); `phone_program`, optional, answers what its program is called on the phone, which the page of a computer that does not answer names when the extension ships with Brain (P8-18) | one for each extension and one on at a time (`Phone::Way`), turned on by the owner in person. The door closes before `turn_off` is called, and stays closed when that fails. It never says who gets in, and gives no name of a person to the Core ([ADR-0035](../adr/0035-brain-from-the-phone.md)) |
| import entry | how `brain2_import` writes this extension's Brain 2 records | [`09`](09-import-from-v2.md) |
| instance import | what looks at another Brain's folder (`look`) and brings it in (`bring`), and names its keys (`keys`, given each provider's hosts) and hands them over (`key_values`), and has its own program count the goals on a copy (`goals`: the Core makes the copy's folder and runs the script; `state` tells whether his folder changed meanwhile), and says which of this computer's services, crontab lines and processes are that Brain 2's (`running`, given what the Core read and, by a block, where an address leads: it reads and runs nothing), and whether a server an agent has under Brain 2's name is its own (`registered?`, given the entry's program, arguments and folder alone); the Core holds the page, the gates, the jobs, the report and what the switch keeps aside | [`09`](09-import-from-v2.md); one, `brain2_import`'s |

## 4. The manifest

Every extension has an `extension.yml`. The validator generates the capability summary from it, so a summary cannot
disagree with what the extension does.

The one below is what `opportunity_drive` declares once all its parts are built; today's has the folders and the making of the one-pagers (P6-06a, P6-06b, P6-06c), the copies of the documents (P6-06e), the closing of the folders (P6-06f), their new names (P6-06i), and the history of each opportunity in its one-pager (P6-06g).

```yaml
name: opportunity_drive
version: "1.0.0"
requires_brain: ">=3.0 <4"
title: "Pastas de oportunidade no Drive"   # the PT-BR strings live in the extension's locale file
summary: "Cria e mantém uma pasta e um one-pager no Drive para cada oportunidade, pelo seu agente."
category: portfolio
requires:
  opportunities: ">=1.0 <2"
  google: ">=1.0 <2"
enhances: {}
exports: {}                  # nothing other extensions use
reads: [opportunities.opportunity, planning.read, questions]
records: [opportunity_folder]
doors:
  opportunity_drive:
    via: agent
    tools: [drive_folder_create, docs_write]   # only these, on every run (ADR-0007)
    approval:
      sync: on_enable
      close: per_item_exact_payload
      rename_over: per_item_exact_payload
    interactive_only: [rename, rename_back]
    undo: {close: restore_or_strip_prefix, rename: rename_back}
routines:
  - {name: sync_resumo, in: auto_sync}
egress: []                   # https hosts, only when not through the agent
credential: null             # the one host of `egress` that takes a key the owner pastes (R8)
outbound: []                 # Outbound purposes the extension may call (hindsight: [memory.server, memory.server_test, memory.decider])
```

The manifest is read strictly: an unknown key, or a value of the wrong shape, refuses the extension. Two more keys
complete it: `capabilities` (what this extension provides, such as `memory.recall`) and `requires_capability` (§5).
A phone's way (§3) needs no key of its own here: it opens nothing by itself, since the owner turns it on in person and the Core decides who gets in.
`summary` is one line in PT-BR, what the extension does, shown on its card in Extensões (§9); `category` files it
there, one of `memory`, `sources`, `portfolio`, `calendar`, `reports`, `operations`, `install` and `other` (the
default). The permissions the turn-on dialog sums (R3) are generated from `reads`, `records`, `doors`, `routines`,
`egress` and `outbound`, never written by hand.
Each door in `doors` is a mapping whose `approval` lists the actions that need one, each `per_item_exact_payload`
(O-07, R7): any other mode, a door without one, or an empty one refuses the manifest. `via` is where the door runs:
`agent` (the default), whose `tools` list is what the Core's runner allows the agent on every run — at least one, and
only what the door declared ([ADR-0007](../adr/0007-google-through-the-agents-connector.md), P4-12) — or `local`, on
this machine, which declares none. `undo:` lands with the
door runner that runs it (P6-01); until then it refuses the manifest, which is read strictly. An action the door
runs that is
not listed has no gate of its own and follows its ruling: an interactive-only one, declared under `interactive_only:` (the §4 example's `rename`, J-08), or
one declared under `unattended:` ([`ADR-0003`](../adr/0003-autonomy-approvals-and-undo.md) Amendment, Foco's
`remove_closed`, P-11). `unattended:` is a list, and the parser accepts only what a ruling names, by extension and door, of an official
extension (`Manifest::UNATTENDED`): today that one action. It is part of what the owner consents to on the door, so a manifest that adds one
asks his consent again. The extension runs it in its routine by `Brain::Extensions::Calendar.take_out`, which only takes out.
`interactive_only:` is a list too, closed in the same way (`Manifest::INTERACTIVE_ONLY`: `opportunity_drive`'s `rename` and `rename_back`) and part of the same consent; an action in it is in no `approval`. Its command is a `door` with no gate: it goes
at one press of the owner's, or by any words of his an agent relays in an interactive session, never with nobody present, and always with the `digest` of what he was shown (P6-06i). The one standing approval a ruling names is `opportunity_drive`'s `sync: on_enable` (J-05,
[`06`](06-doors.md) door 6), allowed on that extension's door alone and only when the extension is official, loaded
from `extensions/`: a manifest of that name from anywhere else is refused.
`egress` lists the hosts the extension reaches by itself, each once, under its own purpose, `extension.<name>`, which it never writes in
`outbound`; `credential` is one of them (P7-03b, below in "Reaching a host").
`outbound` lists the `Outbound` purposes the extension calls ([`01`](01-architecture.md) §7); each must be on
`Outbound`'s closed list, with no repeats, or the manifest is refused.
Version ranges are checked for their syntax at load; the resolver judges whether they can be met (P1-06).

**The loader.** An official extension is one folder of `extensions/`:

| Path | What it holds |
|---|---|
| `extension.yml` | the manifest; its `name` is the folder's name |
| `lib/<name>/engine.rb` | `<Name>::Engine`, a Rails engine; its `register_points(ext)` registers the extension's points |
| `app/`, `config/locales/` | the engine's models, controllers, views and PT-BR strings |

The engines load before boot, as a gem's would. Then, on boot and on every code reload, the loader reads each manifest
and calls `register_points` with the registry of points (§3) for that extension. An official extension that breaks a
rule stops the boot. The public API is `Brain::Extensions`: the points, `Brain::Extensions::Record` (the base of a
record type, with codes and events), `Brain::Extensions::Event` (the frozen copy of an event a subscriber receives),
`Brain::Extensions::MemoryProvider` (the memory contract, its `Recollection`, `Document` and `Unavailable`),
`Brain::Extensions::ReviewItem` and `Brain::Extensions::HealthFinding` (what a review item kind and a health check
answer), `Brain::Extensions::ImportRecord`
(the frozen Brain 2 record an import entry receives), `Brain::Extensions.request` (the extension's one way to a
host) and `Brain::Extensions::Refused`. An extension reads the Core
through it too: `Brain::Extensions.on?` (whether an extension is on), `Brain::Extensions.find_record` (another
extension's record by its code, as the frozen fields its manifest exports, or nothing while that extension is off; `find_records`, many at once, in one query per type), `Brain::Extensions.histories` (what happened to many of them, the oldest first, as frozen events: only the ones that extension's manifest exports, with
what Brain 2 recorded told as those by the record type's `retell`),
`Brain::Extensions.records` (every record of another extension's type, `processes.process`, the same way, or none
while it is off), `Brain::Extensions.minutes` (a duration as people type it) and `Brain::Extensions.duration` (minutes as people type them back, for a form), `Brain::Extensions.code` (a code in its
current form, from any accepted form, legacy ones included), `Brain::Extensions.one_line?` (whether a text is one line with something written: what a title is), `Brain::Extensions::Areas` (slugs from
any name the Core resolves, and `all`, each area's slug and name) and `Brain::Extensions::People` (slugs from any name
the Core resolves, and `names`, each slug's name, in one query) and `Brain::Extensions::Planning` (a node by its code, with its title and status, `nodes`, many at once in one query per level, and adding one behind
the structural gate, each level with its `PlanChange`), `Brain::Extensions::Lookalikes` (P4-19: `refuse`, which raises `duplicate_suspected` with the candidates when a title is too like one of those the extension gives it, by the Core's
measure of two tasks or by being the same words, and answers which of those named in `judged:` are alike; a param declared `input: :judged` is then a box of the refused form, which sends their codes) and `Brain::Extensions::Exports` (the parts of a document an export kind's
builder answers, and `panel`, what the Core's `exports/panel` partial draws on the page of that kind). Since P6-02b it also reads `Brain::Extensions.now` (the clock, in the
machine's zone), `Brain::Extensions::Tasks` (`to_do`, what the owner can work on now, and `find`, tasks by code),
`Brain::Extensions::Shifts.all` and `Brain::Extensions::Sources.latest_readings(kind)` (the newest snapshot of each source of a
kind that is on, whoever took it), every one frozen. Since P6-02c a door over his calendar is opened through
`Brain::Extensions::Calendar`: `payload`, `mark`, `own?`, `touched?`, `unsure`, `recorded` and `seal` make and recognise its events, `lines` puts them in words
for a page of its own (the gate's lines and destination the Core writes itself, from the payload the ticket binds), `trouble` is what keeps the
door shut, `send_out` takes his yes and starts the Core's run from the extension's own `door` command, only with what that command's `plan`
showed, and `turns` and `last` answer how it went. A relayed yes names the payload's `digest`, a param of the command. A plan may answer its
`trouble` (why it cannot leave now, said before he is asked) and a `warning`, and any but a calendar's its `destination`; a door's plan is
read in words, never as JSON. Since P6-06a a folder on his Drive goes the same way, through `Brain::Extensions::Drive`: `making` and `trashing` answer the
payload, worked out by the Core from what it knows, `folders` and `last` what stands there and how the last send went, `root` and `set_root` the folder the
door works in, which he alone names; `trouble`, `digest` and `send_out` are the ones of the calendar. His yes that stays (P6-06b) is `standing`, `standing_payload`, `let` and `stop`, and its routine calls `make_missing`,
which asks the extension which records may have a folder and does the rest by itself. The folder of a record that ended is closed through `Brain::Extensions::Closings` (P6-06f): `of_each` answers, for the records the extension says ended and how, what his next yes would do, its way back and whether he put it aside, and `put_aside!` and `bring_back!` record that. Its new name after the title changed goes through `Brain::Extensions::Renames` (P6-06i): `of_each` answers, for the titles the extension gives, what his next press would rename, whose the names of now are, and the way back; the names Brain gave need no yes apart, and one somebody else gave does. A record's one-pager (P6-06c) is `Brain::Extensions::OnePagers`: `making` takes the
rows of its two tables and the Detalhamento and answers the payload, laid out and spelled by the Core (`addresses` answers where the one-pagers of the codes it names are), `trashing` the one Brain made, `syncing` the Resumos to keep in step, many at once, `changes` the lines one of them would write, `pages` and `last` what stands there (a page is handed back whole to `syncing`, `trashing`, `question` and `leave!`), `question` the digest of what he is asked of a line that is his, `left` the ones he left as they are, and `leave!` and `bring_back!` record that (P6-06j), and `Brain::Extensions::Docs.of_each` the links of many records; the refusal of a relay's yes carries the text he has to be shown. The copies of a record's documents (P6-06e) are `Brain::Extensions::DriveCopies`: `of_each` takes the originals of many records, by their codes, and answers which may go and what stands of each copy, `making` and `trashing` the payload of one, and `last` how the last send went; which originals are documents is the Core's to say. `brain2_import` alone also calls
`Brain::Extensions::CoreImport`, the Core's own import entry ([`09`](09-import-from-v2.md)); an extension's import entry uses its
`source` (what a Brain 2 path is here), `number` (a value that does not read is blank and named in the report), `on?` (what Brain 2 takes for a yes),
`known` (a person or an area that is not found stops the import by the record and the field) and `refuse_broken`. Since P4-07 part B,
`Brain::Extensions.snapshot` keeps what an extension read from outside as an original (G-02), `git_repos` alone reaches
the followed repositories through `Brain::Extensions::Repositories` (list them, ask whether a folder is forbidden, record
a fetch) until `Repository` moves into it, and a door's extension lists the door's own sources through
`Brain::Extensions::Sources.list_for_door` ([`06`](06-doors.md) §7). A `routine` registers with its class and one of
the extension's own commands, and the Core runs it with `Brain::Extensions.routine(name, key)`, as the extension, inside that
command (ADR-0019 item 7); one declared `in: auto_sync` is a step of the round, after the agent's, in dependency order,
labelled by `runs.kinds.auto_sync.steps.<extension>_<routine>` in its own locale (P4-12, spec/07 §5). A `skill`
registers from one Markdown file of the extension's own, `mcp/prompts/<key>.md` with the frontmatter `Brain::SkillPack`
reads: one source for the MCP prompt the server serves while the extension is on and for the agent skill (F-07, O-05).
`slack`, `jira` and `granola` bring the skill that reads their source, and `google` three: `gmail`, `drive` and `calendar`
(P4-13f). Conectar and `brain skill install` write them while the extension is on; turning one on writes nothing by itself.
A `resource` registers at the extension's own point: an address under `brain://` the Core does not hold, its
description from its own locale, and a class of its own that answers the text — listed and served only while the
extension is on, as `brain://rubric/ice` is by `opportunities` (P4-12). A `source_kind` registers a kind on Fontes
(N-02): its label, a hint of what to read and a sample of what would arrive, from its own locale; whether it is read on
change; whether it is `quiet`, leaving no trace when nothing changed (spec/07 §5); and the hard signal its reads feed, one
of the closed list, or none (G-03, G-07). Its name may hold a hyphen (`drive-doc`). `read_tools` are the tools each agent
starts with, by agent (`"claude-code" => [ … ]`), and a source's own list replaces them. The load refuses an agent Brain
does not know, a tool of Brain's own in any case, a name that is not a connector's whole one (`mcp__<server>__<tool>`), and
a tool whose name does not say that it only reads (`Brain::Extensions::ReadTool`). `write_tools` are the tools the same connector is known to
write with, by their own names and with no server: a round that reads by it is refused each, whether the extension is on or not
(spec/07 §5), and a name that reads, or is one of Brain's own tools, is refused there. An `export_kind` registers a kind of export (spec/06 §4) with its label
and the builder class of its own, which answers a document (`Brain::Extensions::Exports.document`) that the Core dates and writes in both formats, as `opportunities`' map does; the Core
registers its own kinds through the same point
([ADR-0029](../adr/0029-the-readings-of-the-exports.md) item 1). A door is the manifest's alone: the loader registers it with its `via` and tools,
and no engine registers one. A record type's refusals and owner gates are worded from its
extension's own locale scope (`opportunities.refusals`). Each registration keeps the
rules of its point:

- a record type is declared in `records`, and its code prefix (2 to 10 capital letters) is refused when the Core or
  another extension holds it (R13). Its table is the one Active Record builds for an isolated engine's model (the
  engine's prefix, then the class name demodulized and pluralized: `Batches::Equipment` is `batches_equipment`),
  found without loading the model, which matches Active Record for `Ext::Model` only: a model nested in another model, or
  under a module with its own `table_name_prefix`, declares `table:`, as does one that keeps another table (an explicit
  `self.table_name`, an STI subclass). A declared table starts with the extension's name and `_`, so it is the
  extension's own;
- a command has a `<area>.<verb>` name, a locale key for its summary, a kind (`read`, or one of ADR-0003's classes)
  and a gate kind; a command that writes declares its `inverse`, or why it is `irreversible` (R11). It is **served**
  when it also names `with:` (a class of the extension's own), `path:` (`/<extension>/…`, lowercase words, never a
  Core address, a page's or another command's of the same verb), `params:` (the Core's type map, `spec/03` §1),
  `example:` (the params of a valid call, which its schema must accept) and `ui:` (`true`, or the locale key of the
  reason the extension's pages have no control for it); `verb:` is `get` for a read and `post` for a write unless it
  says `patch`, `put` or `delete`. A served command is in the catalog (`owner: <extension>`) while the extension is on;
  a served one that an unattended run may never call, though its class would let it, says `attended: true` (P7-01c);
  a served one an agent may call says in `owner_word:` which decision of the owner's it could take back (D-11,
  `spec/03` §1), which the suite asks of every official extension; what any other says there is only its own claim, so each command
  of its that writes has a switch in Limites dos agentes, off (D-14, ADR-0003's amendment of 2026-12-31); one with `attended: true` is refused to an unattended
  run in the catalog itself (P6-02b); a fact or an owner act the owner may do from his phone says `phone:` (P8-15), true or the params he may give, which a door never
  opens by, and which none of the official ones says (Q-144 A). A phone reads the pages of an extension that is on, with no control of theirs that it would be
  refused, and a view whose words name such a control asks `within_reach?(address, verb)` and says something else (P8-15b);
  the Core checks its scope, its voice and its params exactly as it does a Core command's
  (`Commandable`, no second path), then calls `With.call(params)` as the extension (`acting_as` and `run` in one
  transaction, §5.4), with the checked params as a Hash of text keys. The extension's own records are judged by the
  caller's presence (so the presence table holds for the command), and every other record, the Core's included, with the
  voice `extension` (R7). A `read` command's handler cannot write (`forbidden_presence`), and a result that is not a Hash
  is refused. What it returns is the envelope's `data` on the JSON face. While the extension is off the address is no command: `not_found`, for a token of any scope and for
  the owner. A command with `ui: true` also answers the owner's page (P3-11a): `GET` of its address draws its form from
  its declaration (`Form::Definition`, its words under `forms.<command>` of the extension's locale) over the extension's
  page — the record's page its `code` param names, else the extension's first page — and the form's post goes through
  the same checks and the command's gate (`Gateable`: the dialog over that page, a one-time ticket, the Approval), then
  lands on the record's page (`data.code`) or the extension's first page with the extension's `forms.<command>.done` as
  its toast, offering Desfazer when the events take an undo; a refusal answers the form back (422) with what was typed.
  The `with:` class may answer `form_values(params)`, the record's values its form opens with (an edit's originals).
  A gated command that writes more than its params answers `plan(params)`, and a `structural` one always does (#60): what
  `call` would write with those params and the records it rests on, worked out with nothing written, as a frozen value
  whose `lines` the gate's dialog shows, whose `to_h` the ticket binds, and which `call` itself writes from. What the
  extension's records refuse is refused there, before the owner is asked. Each line is made with
  `Brain::Extensions.line(key, **values)`: a sentence of the extension's locale, whose values are shown between quotation
  marks they cannot end, but a code, a slug or a status given as `Brain::Extensions.word(value)`. The Core shows them under
  a line that says they are the extension's (#72). `plan` runs as the extension, with every write refused by the database,
  and `lines` is a list of those lines, at least one and none blank; `to_h` holds plain values (text, numbers, dates, lists,
  maps) that come out the same each time they are worked out, or no ticket would ever match. Lines and values are
  read once, there, and the ticket binds both. A plan that is missing or
  breaks any of this is refused, and nothing is asked or written (#102). A command registered without `with:` is only in the registry (R5 runs it) and not in the catalog until its
  task serves it. An extension is never named like an area of the Core's commands (`Points::CORE_COMMAND_AREAS`, kept equal to
  the catalog's areas by the parity test: `command_area`); a name that is held anyway raises when the catalog is built (`DuplicateName`); a path is
  held once per verb, and a page never takes a path a GET command holds;
- a nav item has a locale key for its label, a path inside the app that the Core does not hold, and its section: Mais
  by default, or the numbered areas. It never declares a number key. `lib/nav.rb` gives each extension page the next
  free key of `8`, `9` and `0` in the order the extensions were turned on, read from their switches; a page keeps its
  key while others go off, and gets none while all three are taken. Portfólio's page, under the key `portfolio`,
  takes `5`. A key the owner set wins, is never handed out as a default, and never moves (O-09; the Atalhos editor is
  P3-13);
- the interface's other points (P2-12) name what the Core places: a locale key for each label (never one ending in
  `html`, whose value would print unescaped), a template of the extension's own views (`<name>/…`), and, when the
  template shows data, a class of the extension's own (`with:`) that the Core calls. The Core draws the frame from
  its own components (the page header with the one h1, a block's card and title, a tab's link, the settings menu), so
  the extension adds only what goes inside (R10). Each is shown only while its extension is on, in the order the
  extensions were turned on (`Brain::Extensions.slots`):

  | Point | What it takes | Where the Core shows it |
  |---|---|---|
  | page | `path` (no Core address, no other extension's), `title`, `template`, `with` | in the shell at `path`, and a record at `path/<code>` when `with` answers it (a code it does not know is a 404); a turned-off extension's pages are no page. A page may sit under another one's path (`/portfolio/processos` under `/portfolio`): the longest path that holds an address serves it, whatever order the extensions registered in. The route matches the registry in memory without a query, so the owner guard runs first, and the page answers 404 after it while the extension is off: in its place, and in that of a record whose code its record types hold, a page says the area is off, with Ligar (O-05, the owner's pick A of `ext-off`); nothing of the extension runs to say so: its records' table is read by name (`Extension::RecordTable`, the table an isolated engine gives the record type's model), never through the extension's class. An extension's records live at its first page's `path/<code>`, where the jump menu finds them by code and by title while it is on (by title after the screens, at most five per record type, prefiltered in SQL), and only by exact code while it is off, with a result that opens that page |
  | record tab | `on` (a Core record page with tabs: `GOAL`), `label`, `template`, `with` | after the record page's own tabs; a Core tab's name is never taken |
  | Início block | `label`, `template`, `with` | Início's right column, after the goals (pick A of `inicio`); a `with` that answers nil, a `with` that fails and a template that fails each leave it out, the failures reported |
  | ⌘K action | `label`, `path` | last in the jump menu's list (pick B of `jump`) |
  | review item kind | `label`, `filter` (no Core kind's or filter's), `items` | Revisão and Precisa de você, after the Core's kinds, in the one anatomy; its `items` answers `Brain::Extensions::ReviewItem`s (texts as strings, the day a `Date`, each code of one of the extension's own record types, or, for one that keeps none, of those of the extensions it requires), never batch-accepted, opened on the extension's page, where it is decided; a kind that fails, or answers anything else, leaves the queue without its items, and both pages say that it could not be read (§5.4) |
  | settings panel | `label`, `path` (one section right under `/configuracoes`, none of the Core's, nor Atalhos or Extensões, still to come), `template`, `with` | after Configurações' own sections; routed like a page |
  | health check | `label`, `with` | Saúde, after the Core's checks; `with` answers a `Brain::Extensions::HealthFinding` (`ok`, `aviso` or `erro`, and its cause), and one that fails is an `erro` |
  | wizard step | `label`, `template`, `at` (`:extensoes`, the default, or `:inicio`) | the setup wizard (spec/08 §4), at `/configuracao/<key>`, after O que você quer usar while the extension is on; `at: :inicio` is a way to begin on Boas-vindas, shown while the extension is **off** too, whose choice turns it on and opens the step. A key that is a Core step's is refused |
- an event subscription names a class of the extension's own, called with the event once its change commits; a
  failing subscriber is reported and never undoes the Core's write.
- a memory provider names a class of the extension's own that answers `recall(question, bank:, limit:)` with
  `Recollection`s (`bank`, `code`, `label`, `excerpt`, `score`) from the bank asked, `memory` or `knowledge`, in its
  own order: `code` is the Brain code of the document it comes from, and `score` the result's semantic similarity in
  its bank (0 to 1), or nil when the bank gives none (the router keeps a scoreless leg's order and cuts the others at
  its abstention threshold, [`05`](05-memory.md) §4). The
  Core's `Memory::Sync` feeds it through three more verbs ([`05`](05-memory.md) §2, Q-33): `store(documents, bank:)`
  keeps each `Document` (`id`, `bank`, `title`, `content`, `tags`, and its `signature`) and answers each id's queued
  operation, or nil once stored; `status(ids, bank:)` answers `done`, `pending` or `failed` for queued ones;
  `forget(id, bank:)` counts a document the bank lacks as forgotten. A provider whose server runs on this machine also
  answers `check(name, server:)` for the runtime's verify sequence (`MemoryProvider::CHECKS`: `health`, `bank`,
  `store`, `recall`, `forget`, [`05`](05-memory.md) §1, P5-01) against the loopback address the Core's runtime picked,
  and `Brain::Extensions.memory_server_url` gives its client that address. A provider that reads documents in more than one way
  answers `settle_bank(mode, server:, consolidate:)` (P5-13, [`05`](05-memory.md) §2): the memory bank gets the settings of `embed` or
  `full`, read back from the server, or `Unavailable` says why not. The Core says `full` only after the owner's yes to the cost. One
  without it has no modes: it keeps documents one way in every mode, and the Core never asks for a rebuild because of the mode. A provider whose manifest also provides
  `memory.reflect` (P5-07) answers, for the Core's full mode only, `reflect(question)` with a `Reflection` (the text its
  server's LLM wrote), and keeps the mental models the Core's catalog names: `mental_models` and `mental_model(id)`
  answer `MentalModel`s (`id`, `name`, `content`, `refreshed_at`, `refresh_failed`), `keep_mental_model(spec)` creates a
  `MentalModelSpec`'s (`id`, `name`, `source_query`, `tags`) and answers false for one it already holds,
  `forget_mental_model(id)` counts one it lacks as forgotten, and `refresh_mental_model(id)` asks its page written again
  ([`05`](05-memory.md) §6). For the cost meter (P5-09, [`05`](05-memory.md) §7) a provider answers
  `usage(period:, setup:)` with a `UsageLog`: every model call its server recorded for the period (a Range of Times,
  end exclusive) as `Usage` lines (`kind`, `operation`, `model`, `requests`, `input_tokens`, `output_tokens`,
  `recorded`, `price`), folded by kind of call, operation and model, each priced with a `Price` (`input` and `output`
  per million tokens, `request` per call, `source`, `measured_on`) from the extension's own measured catalog, or
  `Price.local` when the `Setup` runs that slot's model on this machine, or nil when no price is known; the log says
  how many days the server keeps (`retention_days`) and whether it is `complete` (every page the server still holds
  was read), and answers `trimmed?(period, now:)` — the period begins before what the server keeps — and
  `whole?(period, now:)`, since an answer counts nothing of what the server deleted. The Core computes every cost from
  the tokens and the price (the `Usage`'s `cost`); a server's own figure is never read, and a line priced per token
  but recorded by calls alone has none. A provider that holds prices may also answer `price(model)`, which the
  rebuild preview estimates with ([`05`](05-memory.md) §2). A provider whose server does not answer raises
  `MemoryProvider::Unavailable`. An extension registers at most one, and its manifest must provide `memory.recall`, or the loader refuses it. Exactly one
  provider is on: turning a provider on turns the one that is on off in the same transaction, both switches recorded
  (the old one's `extension_disabled` names its `replaced_by`); what only requires `memory.recall` stays on, and
  turning the last provider off still turns its dependents off. Clearing the old vendor's key is P5-04's. The Core's
  `Memory::Router` asks the provider that is on ([`05`](05-memory.md) §4);
- an import entry names a class of the extension's own, called with the `ImportRecord`s of the Brain 2 event types it
  declares (`<namespace>.<verb>`, such as `batch.baked`, none repeated). An extension registers at most one, found by
  the extension's name; the same type may appear in more than one extension's entry (`doc.linked`).
  `Brain::Extensions.import(name, records, by:)` refuses a record whose type the entry does not declare and an
  unattended run, writing nothing; otherwise it turns the extension on with its chain (`Extension#turn_on`, as the
  system's step) and calls the entry in the caller's transaction, with every event naming `actor_kind: import` and
  `actor_name: by`. A failing entry raises, and the whole import rolls back ([`09`](09-import-from-v2.md)).

**Reaching a host.** An official extension never names `Outbound`, and `test/static/outbound_only_test.rb` keeps
`Net::HTTP` and its kind out of `extensions/`. It calls `Brain::Extensions.request(extension, purpose, url,
payload_class:, method:, body:, headers:, timeout:)`, which refuses (`Refused`, nothing sent or listed) a purpose the manifest's
`outbound` does not declare (`outbound_undeclared`), an extension that is not loaded (`not_loaded`), and one that is
off or not installed (`extension_off`). A command cannot call out: one that tries, in its `call`, its `plan` or a read, is
refused too (`outbound_in_command`), because the call's row in the egress register would not outlive the transaction it
runs in (#125). A routine, a job or a memory provider makes the call, and a command writes what it brought. Otherwise it hands the call to `Outbound.request`, whose policy, egress row,
refusal (`Outbound::Refused`) and network errors reach the caller unchanged; the extension reads the answer's `code`
and `body`. The first user is the `hindsight` extension's client, with `memory.server` in its `outbound`
([`05`](05-memory.md) §1). Any extension that declares it reaches Brain's own server on this computer; the one server that is not Brain's, and one he is trying, are
reached by the extension that gives the memory and by no other (`not_the_memory`, [`05`](05-memory.md) §1b). So are the providers he chose for the
memory (`memory.llm`, `memory.embeddings`, `memory.reranker`, `memory.decider`, `memory.models_catalog`): no other extension sends them anything, and none has a
slot's key on its call, the local decider's included (`not_the_provider`), since his yes and his keys were given to the memory. On this computer, where nothing
leaves, one that declares such a purpose may still call, with no key. An extension at work calls under its own name only (`identity_taken`), so these rules judge the one that
asks; they are no wall against native code, which shares Brain's process. To reach a provider of its own, an extension declares `egress` and a `credential` (below).

An extension that declares `egress` has a purpose of its own, `extension.<name>`, and the same door out of Brain (P7-03b, `Extension::Network`,
[ADR-0030](../adr/0030-the-declarative-package.md) items 30 to 34). A call under it goes only when all of this holds, asked in this order at every call, a redirect's
next hop included. A call one of these five refuses is listed on Privacidade as not sent, with zero bytes, and so is one whose name leads nowhere; what `Brain::Extensions.request` refuses before it, above, and a header or an
address it cannot take (below), is an error of the extension's and is not listed:

1. the extension is on (`purpose_off`);
2. the address is `https` on port 443, on this machine too (`https_alone`);
3. the host is one of `egress` as it is now, by its whole name (`host_undeclared`);
4. his yes is in force: the last thing he said was yes, to a declaration with this fingerprint, which is of the extension's name and kind, its hosts and the key's host (`network_unasked`, or `native_unasked` for a native, whose screen is another);
5. every address the name leads to is on the internet: none of this machine, of a private, link-local or shared network, or reserved (`private_address`). The name is asked
   once, after the four above, and the connection is made to the address that was judged, through no proxy. The four are asked again once it has answered, which may take five seconds.

No call through `Outbound`, for any purpose, names in its headers another host than its address (`Host`, `Forwarded`, `X-Forwarded-*`…), a proxy, or how the connection works (`Connection`, `Content-Length`,
`Transfer-Encoding`…), in any case or spelling, or says one header twice: `Outbound::Headers` refuses it, and the error never says the value.

`secret: "own"` puts the extension's key in the `Authorization` of that one call, when it goes to the host `credential` names (`credential_host`, `credential_missing`); the extension
never holds the value.

`timeout:` bounds each wait of the call, in seconds: the connection, then each read and
write (Outbound's 30 when nil). The Core runs a recall leg inside `Brain::Extensions.deadline(seconds) { … }`: each
wait of every call made inside it is bounded by the time left, the shorter of the two, and a call made once it has
passed raises `Brain::Extensions::DeadlinePassed` (a `Timeout::Error`) before anything is sent or listed, so a
provider needs no change to honour the Core's deadlines. The waits are bounded, not the whole call: a server that
answers in a slow drip can keep one call past the deadline, by up to the time left per read
([ADR-0013](../adr/0013-the-readings-of-routed-recall.md) item 2).

A key is taken once per point, by whoever registered it first. `test/static/extensions_public_api_test.rb` refuses any
reference from an official extension's code (its `test/` aside) to a Core constant, to another extension's
namespace, or through `constantize`, `const_get`, `send` and the like.

## 5. Dependencies

1. **Contracts, not internals.** An extension uses another only through that one's `exports`: public fields of its
   record types, its events, its commands and its UI slots.
2. **Three kinds.** `requires` (hard: it will not turn on without it); `enhances` (optional: the extra part appears
   only when the other is on, such as the opportunity's "processo" field when `processes` is on); and
   `requires_capability` when several extensions can provide something (`memory.recall`). The validator refuses
   cycles and version ranges that cannot be met.
3. **One way.** The dependent subscribes to events through the Core, and the extension it depends on never knows it.
   For example, `opportunity_drive` reacts to `opportunity.renamed` and `opportunity.status_changed`.
4. **Each owns its data.** References to another extension's records use their codes (`OPP-0012`). Changing another
   extension's data goes through that extension's exported command, whose gates apply, and the event names the
   calling extension as the actor.

   **Identity (P1-17).** An extension acts with its own scoped identity. The Core hands it control through
   `Brain::Extensions.acting_as(name)`: a subscriber always runs that way, and its routines will. Every event it
   records names `actor_kind: extension` and `actor_name: <name>`, under the presence that drove it, and carries no
   quote. The runtime holds it to four rules, each refused with nothing written:

   | Rule | Where it is refused |
   |---|---|
   | it writes only inside a command: `Brain::Extensions.run("<area>.<verb>") { … }`, a command of the catalog whose extension is on (R5) | `Brain::Extensions.authorize_write`, from `track_event` and from every save or destroy of a `Record` (`write_outside_command`) |
   | another extension's command runs only when that one exports it, and another extension's records change only inside that one's command (§5.1) | `run` (`command_not_exported`, `extension_off`, `command_unknown`); `authorize_write` (`record_not_owned`) |
   | it never lowers a Core gate: it speaks as `extension`, never with the owner's, a relay's or the system's voice, so every owner act and the structural gate send it to `gate_required`, and an Auto-sync run to `forbidden_presence` (R7, D-10); the catalog refuses a command named outside the extension (`command_foreign`) and a door without `exact_payload` (`door_gate`) | `Current.voice`, `Autonomy::Policy`, `Points#command` |
   | it never approves (R7) | `Autonomy::Policy`'s approving row, from `Approval.grant` and `withdraw` |

   It reads another extension's records only as `find_record` and `records` show them, and their history as `histories` does: the fields and
   the events that extension exports, and nothing while it is off.

   **A question or an act (issue 464, [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)).** The Core calls an extension's code in two ways.
   `test/static/asked_extensions_test.rb` finds, outside them, a name turned into a class, an official's class called by its name, a call on a class
   held under one of the names it lists, and a template that is not the Core's; a class handed on under another name it does not see:

   - **a question changes nothing**: `Brain::Extensions.asking(name)`. Its class answers in its own voice, with nothing of the request that wanted the answer
     (who is there, by what way, from which phone, the owner's words, a token's scopes, a caller's voice), and every write to the database is refused
     (`question_wrote`), a queued job and a cached value included. Two things stay: the zone, so its days are Brain's, and that nobody is present
     (`unattended`). A template is drawn by `drawing`, the same, but who is there and by what way stay, because the Core's helpers draw
     for a phone or for the computer. The voice is the extension's there too.
   - **an act changes something**: a command, by `Brain::Extensions.run`, under the rules above. A command called from inside a question writes nothing.

   | Where the Core calls it | Which |
   |---|---|
   | page and record page, record tab, Início block, settings panel, wizard step: the class and its template | question |
   | the values an edit form opens with (`form_values`), a command's `plan`, a read command | question |
   | review items, health check, the text of an export, an MCP resource, the portfolio's read tools | question |
   | a record's title in ⌘K, and what `find_record`, `records` and `histories` show another extension | question |
   | a phone way's `title`, `look` and `refuses`, and its `open_program`, which the owner presses and which may open a program, never write; an instance import's `look`, `keys`, `key_values`, `goals` and `state` | question |
   | a command, a routine, a subscriber, an import entry, an instance import's `bring`, a phone way's `turn_on` and `turn_off` | act |
   | the undo of an extension's event | the act of whoever undoes it, judged by each inverse as any undo is |
   | a memory provider's `recall`, `status`, `facts`, `version`, listings, `usage`, `price`, `environment`, `decide`, `reflect`, its reading of mental models, and the checks `health` and `recall` | question |
   | a memory provider's `store`, `forget`, `settle_bank`, its other checks, the bank's archive and restore, and what writes a mental model: they change its server | act |

   The Core holds a memory provider only as `Memory::Provider`, which knows which of its calls is which. A question may go over the network: the call's
   row in the register is written all the same (J-07), and is the only one that is.

   A package has no code of its own (R1): its pages are the Core's templates and classes. When a class or a template asked for a change (it tried to write, or to do what
   is the owner's, in person or by his yes, however what refused it was wrapped), its place in the page says so in one sentence and the rest of the page
   stands, an Início block's card among them; ⌘K shows the record by its code, without its title; and an edit refused while its record cannot be read comes
   back with what he typed alone. Any other fault stays an error, but where one extension must not break what is everybody's: another fault of a block leaves it
   out, a health check says it failed, and a review kind that could not be read, whatever the fault, is said in Revisão and in Precisa de você, with counts of
   the rest, and in `unread` to an agent. This holds an
   honest mistake and an act done by drawing. It is **no wall against code that means harm**, which runs in Brain's own process: it could
   set `Current` itself, open a connection of its own, or write a file; a raw `WITH … INSERT` passes `while_preventing_writes`, which `while_preventing_writes(false)`
   opens again; and a new thread has neither the voice nor the guard. Nor is it a clock: a slow answer still holds the page that asked,
   Início and every page's count of Revisão included; only a phone way's answer is waited for on a thread of its own.
5. **Doors belong to the Core.** The extension declares the door. The Core starts the restricted agent with only
   that door's tools, keeps closing tools out of Auto-sync, writes the egress register, stores the result as data and
   handles failure ([`06`](06-doors.md) §2).
6. **Lifecycle.**

   | The owner | What happens |
   |---|---|
   | turns on an extension | the screen shows the chain of what it needs, turns it on in order with one click, shows the summed permissions and asks each door's consent the first time; turned back on, a door's earlier consent is restored (O-07) |
   | turns off an extension | the dialog counts its pending Revisão items ("3 itens esperam você"), which leave the queue and come back when it is turned on (O-06); its records leave search and the jump menu (O-05) |
   | turns off a dependency | its dependents turn off first, with a warning; all data is kept |
   | turns a dependency back on | dependents stay off until he turns them on; they then catch up on the events they missed |
   | removes a dependency | refused while dependents are installed, or "remover os dois" |
   | updates past a dependent's range | the update waits, and the screen says why (official extensions ship together and never diverge) |

7. **Order.** Routines run in topological order (`google` → `opportunities` → `opportunity_drive`).

**The resolver** (`Brain::Extensions::Resolver`) judges the graph from the manifests alone:

- Each kind of dependency runs one way, so a cycle through `requires`, `enhances` or a required capability's providers
  is refused. Order puts each extension after everything it depends on, ties by name.
- `requires` must be installed and in range. `enhances` names an optional extension, but one that is installed must be
  in range. A `requires_capability` needs an installed provider. `requires_brain` is judged against the running
  Brain. The loader checks the whole graph after loading, so a broken official graph stops the boot.
- **Turning on** (`Extension#turn_on`) turns on, in order, what is still off in the chain: what it requires, and for
  a capability nothing on provides, its one installed provider. With several providers the owner turns one on first.
  What it enhances stays as it is. Each switch records `extension_enabled`, naming the extension that asked for it.
  A chain that brings a memory provider first turns off the provider that is on, with whatever requires it by name
  (§4). Turning on then never acts from the switch alone: the dialog lists the provider that goes off, and what goes
  with it, before the chain, and counts their pending Revisão items, which leave the queue (O-06). Nor does it when the chain
  brings a package's skill (§7): the dialog shows the text whole, and only the owner in person turns it on. Unattended runs
  cannot turn extensions on, and an agent alone does not turn on one the owner turned off, nor a chain that needs it
  (D-11): he does, or the agent relays his words.
  By command (`settings.extension_on`, P3-16b) an agent, with his words or without, turns on only what the dialog has nothing to show
  him of (`Extension::Activation#refuse_unseen`): a skill that is not Brain's, a reading of what he wrote, a host, a routine of
  a package (Brain's own extensions' are not asked about), a doubt of the lint, or an extension that would go off is refused, naming it. So is
  a package that did not come from the catalog and that he never turned on by his own press, whose dialog says that nobody checked it. The
  undo of a turning off turns on, so it refuses the same, judging the package as it is now, whoever turned it off; his own undo works. A door he never consented to stays closed and the answer says so; one he did
  comes back, so an agent alone needs his words for it. The dialog's answer travels under `gate`, which only his session has.
- **Turning off** (`Extension#turn_off`) first turns off whatever is on and would lose something it requires: a
  requirement, or the last provider of its capability. What only enhanced it stays on. Each switch records
  `extension_disabled`, naming the dependency that caused it. Every presence can turn extensions off, so the kill
  switch can run unattended (R15). Nothing is deleted (R14). By command it is `settings.extension_off`, and `settings.native_off` for a
  native, whose code is out only by its own switch. Desfazer on the event that turned a native on is that
  same switch: the boot file, the points and the start again go with the row.
- **Doors** (O-07). A door an extension declares is open only while its extension is on and the owner has consented
  to it (`DoorSetting#open?`, which `Outbound::Policy` reads for a door's purpose; a saved door whose extension is no
  longer loaded is closed, and still turns off and back), which is turning its switch on (`DoorSetting#turn_on`, an owner act: the owner in person or relayed, never an
  agent alone nor an unattended run). `Extension#turn_on(consent:)` takes the consent of the doors of its chain in the
  same transaction, and refuses a door outside the chain (`door_foreign`); one left unconsented stays closed. Turning
  the extension off writes nothing on its doors, so the consent is kept and comes back with it, whoever turns it back
  on; every run through the door is still approved on its exact payload (ADR-0003).
- **The officials ship in the release.** `Extension.turn_on(name)` writes the row of an official extension, and of the
  officials its chain needs, the first time it turns on; Extensões lists every official extension the release loads,
  installed or not.
- **Catch-up.** An extension that is off hears no events. Turned back on, it receives the events it subscribes to
  that were recorded between its last `extension_disabled` and the new `extension_enabled`, in order, once the switch
  commits. A first switch-on catches up on nothing. A memory provider's server gets what changed in memory meanwhile by the job
  of spec/05 §7 (#393).
- **Removal** (`Extension#remove`) is an owner act (D-04; the owner in person or relayed) and is irreversible: the
  extension is installed again from where it came, and its records stayed. It is refused while installed extensions depend on it. `with_dependents: true` (the
  "remover os dois" of the screen) removes them first. Each removal records `extension_removed` and deletes only the
  installed row. Records stay, and offering their export (R14) is the Extensões screen's job (§9, Removing).

## 6. Hard rules

Each rule is checked by a machine: the validator at admission, the loader at every boot, and the runtime on every
call. None depends on a human review, and no setting relaxes them. Native local extensions are the declared exception
to R1 and R5 (§8).

| # | Rule | Enforced by |
|---|---|---|
| R1 | No executable code of a distributed extension runs in Brain: no Ruby, JavaScript, CSS or binaries. Templates are Liquid with autoescape, and formulas run in an evaluator with no access to objects. | validator, loader |
| R2 | Exact commit pin plus a content digest; no self-update. An update is a new catalog pull request. | validator, installer |
| R3 | The capability summary is generated from the manifest and shown before install: what it reads, writes, which hosts it reaches, which routines it runs and when. | validator, the install screen |
| R4 | No network by default. Egress only to declared `https` hosts, after the owner's typed consent, through `Outbound` with the purpose `extension.<name>`. With every extension off, zero outside requests. | `Outbound`, the privacy suite |
| R5 | One writer: an extension writes only through its commands, and the Core records the event. No SQL and no table access. | runtime |
| R6 | Scoped reads. Originals, transcripts, memory and what agents wrote are sensitive scopes, shown prominently. Notes, one-to-ones and private items are never in a distributed extension's scope. | the extension's token |
| R7 | Presence and gates are untouched: an extension never approves, never lowers a Core gate, never declares a door without `exact_payload` (an official door may use a standing approval only where an accepted decision names it, as ADR-0003's door row does for `opportunity_drive`'s sync: "door 6 (approved once, J-05)"), and its unattended routines never perform owner acts (D-10). | the command catalog |
| R8 | Secrets only through the Core: the extension declares a credential, and the Core stores it and injects it only toward the declared host. Changing the host clears the key. The extension never reads the value. | `Credential`, `Outbound` |
| R9 | Restricted agents: an extension's routines run with Brain's tools and the declared read tools, never a shell or a vendor bypass flag. | Auto-sync |
| R10 | Extension text is untrusted and escaped. UI only from Brain's components and tokens, and pages at the Core's one width (P-19); PT-BR strings in the extension's locale; every action gets a key (E-02); no command strings (L-07). | loader, the static suite in the validator |
| R11 | Every writing command declares its undo, or `irreversible` with a reason. | validator |
| R12 | No real data in the package: the public-text guard (J-06) runs on the pinned tree, and examples use the bakery demo. | validator |
| R13 | Unique names and code prefixes; no collision with the Core or another extension; no posing as official. | validator |
| R14 | Turning an extension off never deletes data. Removing one offers an export first. | runtime |
| R15 | Kill switch: an extension listed in `removed.yaml` is turned off on every machine at the next daily check, and Saúde says why. | `Extension::Catalog` |
| R16 | Skill lint: no URLs outside the declared hosts, no shell instructions, no request to ignore the contract. This is partial; R9 is the real limit. | validator |
| R17 | OS-agnostic (N-10): no OS paths, shells or platform switches in a distributed extension; official extensions pass their suites on macOS, Linux and Windows. | validator, CI matrix |

What holds each rule today, by file and test, and what is still to be built, is the table of
[`P7-03.md`](../plan/checklists/P7-03.md). Since P7-03a:

- **R2** A package admitted with a `content_digest` runs only while its files have that fingerprint; changed on the disk, it is left out at the next start with the reason, and the switch stays.
- **R4** `egress` takes names of hosts on the internet alone: no address in numbers, no name of this machine or of a local network, no `xn--`. `outbound` never names another extension's
  purpose, and no `Outbound` URL carries a user or a password. `extension.<name>` is open only with the extension on and his typed yes to its hosts in force (P7-03b, "Reaching a host" above). He gives it, and
  takes it back, in **Ver a rede** on the extension's card; a declaration that changed voids it. With no manifest to read (a native that is off, a package left out of this start) his yes and the key stand, the row or the card says so, and he closes the network and deletes the key there; giving either needs the extension loaded. While it is missing the extension runs, with no network.
- **R6** A package's `reads` is a closed list ([ADR-0030](../adr/0030-the-declarative-package.md) item 27), which no `requires` or `enhances` opens: sources, originals, transcripts, memory and `narratives`, the texts agents wrote (P7-02b), are said first in the dialog, and so are the records of an extension that keep such a text; notes, one-to-ones and private items are refused.
- **R8** A memory slot's key goes only on a call of the extension that gives the memory, and only to the port of the address he chose, too. A redirect to another host, port or scheme takes along `Accept` and `User-Agent` alone, and a header of two lines is refused without repeating it.
  An extension's own key (P7-03b) is pasted by him in person on the same dialog, once his yes is in force, and never shown again. It is stored encrypted under the extension and the host, goes to that host alone, and is
  deleted with the extension, or when the host is another. A restore never brings one from the copy.
- **R13** A title that is Brain's name is refused. One that seems to claim it is Brain's, or a summary that does, is a guess, treated as R16's are (item 29).
- **R16**, **R17** The lint runs at every load. It refuses what it is sure of (an address, a line of a shell, a folder of one system). What it guesses at from a sentence refuses a package he does not
  have yet, and only warns of one he has with the very text he accepted: in Saúde, on its card, and in the dialog that turns it on (item 26).

## 7. The declarative runtime

- **Records** are `ExtensionRecord` rows: a JSON document validated against the extension's schema, with a code from
  the extension's prefix, links to Core records by code, a state machine and gates. They record events like any
  model.
- **Screens** are assembled from Brain's components: list, board, detail, form, matrix and timeline. No custom HTML,
  JavaScript or CSS.
- **Formulas** (hours per month, a score) run in an evaluator with no object access, so the model still computes and
  the LLM still judges.
- **Templates** for exports are Liquid with autoescape, for the extensions of files alone. A kind built in code is a builder class
  ([ADR-0029](../adr/0029-the-readings-of-the-exports.md) item 1). Both answer the same document, and the Core writes it.
- **Skills** are Markdown prompts. They reach Brain through the command layer and the outside world through the agent.
- **Routines** are calls to the extension's own commands, in Auto-sync's round.

**The package** (P7-01b, [ADR-0030](../adr/0030-the-declarative-package.md)). A declarative extension is a folder of text
files in the data folder, `extensions/<name>/`: `extension.yml` (§4) with one more key, `declarative`, which names what the
package brings: its records (`records.yml`), its commands (`commands.yml`), its templates (`templates/<template>.liquid`), its
skills (`mcp/prompts/<skill>.md`), its screens (`screens.yml`), and the words of all but the skills (`locales/pt-BR.yml`).

- Any other file or folder, a link, a pipe, a file another user may change, a folder whose name is not the manifest's, more
  than 64 files, 1 MB in all or 64 KB in one (256 KB for the records and the words, 16 KB for a template) refuses the package. Each file is read once, with no link followed, and what was
  read is what is judged and used.
- One that ships with Brain (P7-02; `reports` is the first) is such a folder in `extensions/`, read by the same rules, with its words out of quotation marks. It breaks the start when it breaks a rule. `declarative.address`
  gives a page another address than the name (`/relatorios`).
- Its YAML is plain data: no anchor, alias, tag, merge, repeated key, second document or number that is none, at most 16
  levels and 5,000 values. An unknown key refuses it, and so does a `capabilities`, `exports`, `doors` or
  `outbound` that nothing yet holds it to.
- `egress` has at most 8 hosts, so he reads them one by one before his yes, and `credential` is one of them (§4). Nothing a package brings makes a call yet: no command, routine or template reaches a host, and
  a skill has no address in it, of a declared host either.
- `requires`, `enhances`, `requires_capability`, `reads` and `routines` have at most 32 items each, and `reads` names only what §6 lists.
- A name is refused when a loaded or a native extension, an area of the Core's commands or tools, a constant or a root of
  the Core's texts has it, or an address of the Core's; so are the title of another extension, compared by letters and digits alone, a title in
  more than one alphabet, and a skill's name already taken. A skill's `argument`, what the owner's request holds, is one line judged as its description is (P7-02b).
- **Records** (P7-01c). `records.yml` has up to 16 types, by name: `prefix`, `schema_version` (from 1), `title` (a required text
  field) and up to 40 `fields`, each with a `type`: `text` (`max`, 500 unless it says, up to 10,000), `integer` (`min`, `max`),
  `money` (`"42.50"`), `boolean`, `date`, `choice` (`options`) or `link` (`to`, a code prefix), and `required`. A prefix or a type
  that is the Core's or another extension's refuses the package. A field may be a `person` too, kept by the slug and chosen by typing (P7-02). An empty value is not kept, and U+2028, U+2029 and U+0085 are.
- **A reading of Brain's** (P7-02, [ADR-0030](../adr/0030-the-declarative-package.md) items 36 and 37). A type with `snapshot` is made by Brain: `by` is the choice, `day` the date Brain fills, and `of` says for each option which reading
  it is (`read`: `week`, `month`, `period`, `project`, `person` or `overview`) and the field that says of what (`from`; a period has its last day in `to`). A `week` or a `month` with `text: true` also takes what an agent wrote of
  those days (`reads: [narratives]`), said as the agent's (P7-02b, items 66 and 69). Its command is `act: generate`, which takes those fields and no other; the title, the day and what was read are
  Brain's, and a `revise` reaches only the rest. The same asked again makes that one again. The record keeps the reading whole, with its sources, whatever becomes of the package.
- **`schema_version`** counts the revisions of a type's fields. An older record is read with today's fields, keeps those that
  left, and has to fit today's to be written; one of a newer version is read only; an undo puts back the version too.
- **Commands** (P7-01c). `commands.yml` has up to 40, by name: `act` (`create`, `generate`, `revise`, `move`, `show`, `list`), `record`, `fields`
  when it takes only some, and `move` for a move. Each is `<extension>.<name>`, at `/<extension>/<name>`, in the catalog and the tool `brain_<extension>`
  while the extension is on, with Brain's sentence, gate and undo. `revise` empties the fields that `clear` lists, and one
  `revise` of a type takes all its required fields. `list` answers up to 50 records or 256 KB (`more`, `next`). None writes
  while nobody is there. A record is written by a command of its own extension alone.
- **States** (P7-01d). A type may have `states` (2 to 20; a record starts in the first) and `moves` (up to 40, by name): `from`, `to` and a `gate`,
  `owner` or `reason`. A move with a gate is an owner act, and `reason` asks why; any other is a fact. Each is a
  command, and no state changes by another way. A record's `moves` are the commands open to it now. A move with a gate is made by the owner on the package's
  page, or by an agent that relays his “ok”, with the reason where it is asked; with no page, by that agent alone. Its undo puts the state back and is the owner's when the move was, when
  the way back has a gate, or when the package is gone. A record in a state the package dropped stays there, readable, and no move leaves it.
- **Computed values** (P7-01d). A type may have up to 20 `computed`, by name: a `type` (`number`, `money`, `boolean`, `date`, `text`) and a
  `formula` over its fields and `state`. Brain works them out at each read (`computed`; `failed` says why one has no answer, `unfit` when the record keeps what today's field would refuse), and
  nothing takes or keeps one. The language: numbers, `'texts'`, `TRUE`, `FALSE`; `+ - * / %`; `= != < <= > >=`; `AND`, `OR`,
  `NOT`, `IF(c, a, b)`, `EMPTY(x)`; `SUM`, `AVG`, `MIN`, `MAX`, `COUNT`; `ROUND(n, places)`, `ABS`, `CONCAT`, `TODAY()`. Up to 2,000
  characters, 200 tokens and 32 levels; exact, and with no way to an object
  ([ADR-0030](../adr/0030-the-declarative-package.md) item 17).
- **Templates** (P7-01e). Up to 8, each a kind of export, `<extension>_<template>`, by the Core's command, folder, undo and Drive
  ([`06`](06-doors.md) §4). A line that starts with `## ` opens a section, `- ` is an item, `| a | b |` a row (the first names the columns), and any
  other is a paragraph; the title is the package's word for the template, and a first line of Brain's says whose it is. All the rest is text: no HTML and no
  Markdown of a template or of a record is read as such in either file.
  - Names: `today`, and `records.<type>`, each record with its `code`, its fields, its `state` and its computed values. A value prints as
    the owner writes it (`1.234,50`, `26/12/2026`, `sim`), a choice and a state by their labels, an empty one as nothing. A `code` prints as the
    record's title, and puts the record among the sources.
  - Tags: `if`, `elsif`, `else`, `unless`, `for … in` (`limit`, `reversed`), `assign` (once each name, outside any other tag) and `comment`. Filters: `size`,
    `sum: "field"`, `sort: "field"`, `where: "field"` (a yes) or `where: "field", value`, and `default: value`. Questions: `==`, `!=`, `<`, `<=`, `>`, `>=`, `and`, `or`, `nil`,
    of two values of one kind; a whole number is the only one written in a template.
  - Anything else refuses the package as it loads, with the file, the line and the word. One export reads at most 5,000 records and 8 MB, of all its
    types, and takes 500,000 steps, 512 KB of the template's text and as much of values (a title counts each time it takes a code's place), 50,000 parts (headings, items,
    cells, those a short row does not have included, and lines of paragraphs), 50 columns in a table, and 5 seconds until the document is there; past any of them the export is
    refused and nothing is written.
  - No page renders a template. Whether the record changed since an export is told by a digest of what it was made from: the template with its words, and the records it reads.
    Another day is no change.
  - While its extension is off there is no such kind. An export keeps the name it had, its text and its undo with the package off, gone or changed.
- **A template of one record** (P7-02) names `record`, and then so does every template of the package: its export takes the code of the record, and its panel is on the record that is open, on the board's page and in the list alike. What Brain
  read for the record comes after the template's text, under a heading of Brain's with the day of it, and its records are the sources. Each heading of a stranger's template has the package's name on it there. It may not print a person.
- **Routines** (P7-01e). `routines` of `extension.yml` lists each with `name`, `in: auto_sync` and `command`, one of the package's own that needs no param and that
  only reads or is `autonomous`; today that is a `list`. It is a step of the round ([`07`](07-agents-and-pipeline.md) §5), run as the extension with nobody there, and
  the step says how many records it saw. It goes with the extension's switch and with Auto-sync's (Q-113).
- **Screens** (P7-01f, P7-01g). `declarative.screens` lists them and `screens.yml` says what goes where, by the names of the package's own fields, computed
  values and commands. A page opens with one of `board`, `timeline` and `list`, has the `detail`, and may have the `form`; `matrix` is refused by name until it is built (Q-54).
  - `board`: `record` (a type with states); `beside` (one value, beside the code), `texts` (up to 3, under the title), `chips` (up to 4 yes-or-no values or choices) and
    `order` (a date). `detail`: `fields` (all, unless it says) and `marks` (up to 3 `revise` commands of one yes-or-no field). `form`: `create` and `edit`, a command each.
  - `pages` (P7-02c, [ADR-0030](../adr/0030-the-declarative-package.md) item 70), at most one command for each of two pages of the Core's: `person` and `project`. The command is a `generate` of the page's own type, whose
    `snapshot` has a reading by that name. The Core draws one button there, fills in who or what the page shows, gives it its key and lands on the record. A package has nothing else on a page of the Core's, and nothing while it is off, gone or not loaded. He is told of
    it before it is there (§9), and a press on a page drawn before the extension was turned off goes back to that page and says so.
  - The Core draws them at `/<extension>` and `/<extension>/<code>`, with a nav item under Mais. A column for each state shows up to 50 cards (fewer with more than
    four states, or past 256 KB) and says how many are left, a link to the column whole (Q-56); the records in a state the package dropped are in a last column, "Outros estados", with no move.
  - Every word of the package or of a record is in quotation marks, escaped, and never an address, an id, a class or a selector: a column is known by its number. What Brain works out is said plainly.
  - Each control is a command of the package: a move is a button on the card and on the record while it is open, dragging a card presses that same
    button, and a gate, a refusal and Desfazer are the Core's. A command the screens name nowhere is in the catalog with no control. A press leaves him where he made it.
  - `timeline`: `record`, `date` (one of its dates), `beside` and `texts`. The newest day comes first, and in a day the last registered; the records with no day, or that kept what is no
    day, come last, as a list under "Sem “the date's name”". `list`: `record` and `texts`, the last registered first. Neither needs a type with states.
  - There a record opens in its own place, at `/<extension>/<code>`: under its line, all the record says, its moves, its yeses and Editar. A code of no record is the page with a notice, and no
    404 (ADR-0030 item 25). A page has 50 records, or fewer past 256 KB, and `?pagina=` goes to the others; an open record is on its own page. `?coluna=` is a column of the board, whole, in the same list.
  - What he half wrote in the form beside the records stays until he sends it, whatever draws this page, the board too: coming back to it by the menu or by Voltar, a record he opens, Voltar and Avançar, a live refresh or a press's answer
    that was under way when the address moved, a record's form saved or given up, another template chosen. The record he has open stays open too, under the dialog of a refused form
    as well, which opens with the focus at its top. When Brain breaks or does not answer an opening or a Voltar, the page stays as it was and a toast says so.
  - When no answer comes to the form that registers a record, on the board too, because he went on before it or Brain did not answer, Brain cannot tell on the page whether it was written. The fields stay
    as he wrote them, and a note in the form says that it was sent, that it may be registered already, and to look at the records before sending it again; the records are asked for again. The note is read
    out, stays through what the fields stay through, and goes with an answer to that form, with Limpar o formulário beside it, or when he empties the fields.
  - An emptied field of the edit form goes as `clear`; a field left as it was is not sent, whatever it keeps: a text with line breaks is edited in a box of several lines, and a value today's
    field does not take is shown whole, and refused beside it until he changes it. A move has no form: a refused one says why in a toast. The package's templates have their export panel on the board (Q-55).
  - Below 1024 px the board fades at the side that has more, as Tarefas' does ([ui-style §5](../design/ui-style.md)).
  - The sample is `samples/encomendas/`, which `demo:reset` puts in the data folder of a checkout, and no release carries (Q-53).
- **Links** name the Core's `TASK`, `DEC`, `WIN`, `SRC`, `GOAL` and `PROJ`, the package's own records, and those of an extension it
  `requires`. The record has to be there when the link is written; `gone` says the links whose record went away since.
- **Words**: a label for each type, field, option, state, move, computed value, template and routine, of up to 60 characters on one line, and no other key. No quotation
  mark and no backtick, in these or in the title, the summary and a skill's description or argument: Brain quotes them.
- Packages load after the officials and the natives, the required ones first. One that breaks a rule, whatever the error, is
  left out with its reason, and so is whoever requires it; Brain starts and the others load. Extensões shows it off with
  the reason and Saúde an error. Nothing is written: the owner's switch stays, and a repaired package comes back at the next
  start. What a reason repeats of the package is cut, on one line, with nothing invisible.
- A package that did not load is off for every reader, whatever its switch says, and one named like a native extension whose
  row is still there never runs.
- A package that brings a skill is turned on only by the owner in person, from the dialog that shows its whole text: no agent
  turns it on, by itself or relaying him (Q-75).
- A skill is an MCP prompt while its extension is on, and says first which extension it is of and that it is not Brain's, with
  Brain's rules after it. In an agent's folder it is written only by the owner's press on Conectar, after the page named each
  extension that brings one, said which is not Brain's and had its text to be read; a skill that is not the one the page
  showed is not written.
- A skill that changed since the owner accepted it, or that came later, goes to no agent, as a prompt or by Conectar, until he
  reads and accepts it in person on the extension's card (`extension_skills_accepted`); the extension stays on meanwhile, and
  what an agent has in its folder stays until the next Conectar (Q-74).
- What a package says it reads is kept by the owner's Ligar. One that says it reads more since has its `generate` refused until he accepts
  that, in person, on its card (`extension_reads_accepted`, P7-02, ADR-0030 item 27); it stays on meanwhile. One turned on before that was
  kept, or by an agent, has nothing accepted. It is no yes to a host of the package's.
- The file says whose it is. `brain skill install` keeps what Conectar wrote and never
  writes one that did not come with Brain; a file of the owner's with the same name stays, and the install says so.

The runtime is built only to the level its first real users need (N-08, the evidence rule). The first official
declarative extension is `reports`.

## 8. Native local extensions (developer mode)

- Configurações › Extensões › Modo desenvolvedor, after a typed "ok". Off by default. Turning it on is the command
  `settings.developer_mode_on` behind the `typed_consent` gate (P3-04): Ligar (`m`) opens the gate's dialog, where the
  owner types "ok", or an agent relays his own "ok" as the quote. It runs `Preference#turn_on_developer_mode(typed:)`,
  an owner act; anyone present turns it off (`settings.developer_mode_off`), an agent with its `prov` and `source`. P3-14 put the switch on Extensões; P8-06
  moves it to its own screen, Modo desenvolvedor (one editor per fact), where Ligar (`m`) opens the same gate, and
  Extensões' card links there (`m`). The native extensions it lets run are on that screen too.
- They load only from `<data>/extensions-dev/`. They are never installed from a URL, a zip or the store.
- While one is on, Privacidade and Saúde say "garantias suspensas: a extensão X tem acesso total".
- One that declares `egress` has its hosts and his yes on its row there, and the same dialog (§4), over this screen and in words of its own: Brain connects it only where he allowed and lists only that, and its code may connect
  by itself and read its key.
- No new gems: only the gems in Brain's own bundle, so the install stays compiler-free (ADR-0008).
- A boot error starts Brain in safe mode without it, with a notice, and so does one that hangs the start (issue 288).
- **How it is built (P8-06).** Native code is required only at a start of the server, before Rails initializes, so Rails
  sets each engine up as it does an official one; which ones comes from the boot file `<data>/extensions-dev.json`
  (`Brain::NativeExtensions::State`: written whole, flushed and renamed, under a lock), not from the database, which
  is not open yet. Each extension's folder is judged first by lstat (`Folder`): no link anywhere, no name that walks
  out, nothing another user can change (the group may write only when it is the user's own private group, as Linux's
  umask 002 leaves it), no device, no Gemfile, gemspec or inline gem. An error or an exit at `require`,
  a rule broken at registration (the extension is taken out of the registry whole), or the process dying while it
  loads (the crash marks `loading` and `booting`) leaves that extension out, records why, and Brain starts without it.
  Why a rule broken at registration is recorded once Rails has set the locale and read the texts, after the natives
  register (`tell_refused`, #375), as the packages of §7 are read then: a refusal's sentence is worded when it is read.
  What an earlier start recorded of that as "Translation missing: en.…", in the boot file or on a row, is said in words
  when it is read (`Brain::NativeExtensions.retold`), or says to turn the extension on again when its values were not
  kept. Nothing else is reworded: a check's words, and a text the extension itself misses in `pt-BR`, stay as they are,
  since turning it on again would say the same.
  **One that hangs** (issue 288, [ADR-0010](../adr/0010-extensions.md), amendment) is bounded from the first `require` until the start is done, by
  `Brain::NativeExtensions::Watchdog`: past 90 seconds the process starts again in its own place, with the command and the environment it began
  with, finds its crash marks and comes up on the Core alone, saying that the extension never finished. It writes to a small process beside it at each tick; when code in C stops every thread of Ruby's, that one hears
  nothing for 10 seconds and kills it, and the service manager starts Brain again. A computer that sleeps meanwhile does not count. The installed service has no other limit: `BRAIN_NATIVE_START_LIMIT` is for a start by hand,
  and for a sound extension that a slow computer turned off there is Tentar de novo, whose check fills the caches. Only a server's start is bounded, since nothing else loads native code: not the CLI, a job of its own process, `db:prepare`, nor the updater's runs.
  After each start the rows follow what really loaded, and the file follows the rows (`Extension::Natives.sync_now`). A
  move that puts code in writes the row first and the file after it; a move that takes code out (turning one off,
  developer mode off) writes the file first and the row after it; so a crash between them leaves a row on whose code
  will not load, never a file that loads code the rows say is off. The boot writes the file only when it has a crash
  mark to clear or code to load, and a disk that refuses the file (ENOSPC, EIO, EACCES) starts Brain on the Core alone
  rather than failing the start, which the service manager would repeat. A `require` that fails after the extension's
  `Engine` class was defined leaves a Railtie Rails still sets up: that extension counts as running (the guarantees
  stay suspended) and Brain starts again once, without it.
- **Turning one on** (the owner in person, on this screen; the system after an update; no command does it, P3-16b) runs a throwaway process of the
  running release (`bin/brain-native-check`, `Brain::NativeExtensions::Check`): it loads the extension, runs its
  migrations (`<name>/db/migrate/`) in one transaction rolled back whole when one fails (a version another migration
  already uses is refused), and runs the smoke check its engine declares (`def self.smoke_check`, truthy to pass, in a
  transaction rolled back after). The process has its own process group, stdin from /dev/null, its output in a file, no
  inherited descriptor, only the environment Brain names, Ruby's sockets that refuse to connect (another program it starts still can), and a deadline
  at which the whole group is killed, with the `RAILS_ENV` of the Brain that runs it. Then Brain starts again to load
  it. One name is checked by one move at a time (a lock per name beside the boot file): another move turning the same
  one on is refused while it runs. Turning one off takes its points out of the registry at once, and Brain starts again
  so its code leaves memory: at once when he pressed it, and once nothing is at work when an agent or an unattended run did
  (`Extension::NativeUnloadJob`, one look for all that went off), so none of them cuts a run of his, a file of his on its way, an update or
  a restore. Until then the guarantees are not back, and developer mode turned off says so. Developer mode turned off turns every native extension off.
- Its tables are its own. One that puts a trigger on a table of the Core is not supported: no copy of that Brain can be
  restored ([`06`](06-doors.md) §6).
- Their pages follow the same layout rules as every page: the Core draws the page header, and the template fills the
  Core's one content column (P-19, [ui-style](../design/ui-style.md) §5), with no width or centring of its own. The Core
  holds a top-level block of a page the extension registers to the column (`[data-extension-page]` in `brain.css`), so a
  template written before the rule still lines up; an empty state keeps its card's width. A width set deeper in the
  template, or a screen the extension draws outside a registered page, is the extension's to fix.
- `brain extensions validate <folder>` runs the throwaway check of an update (`load`, below) on a copy of a native extension's folder, in a process of its own with its limit,
  a scratch home and an empty data folder. It is no sandbox: the code runs as him, and can reach his files and the network; Brain only hands it nothing of its own and closes the sockets of Ruby's library. The command says so first, and to run only
  code of one's own or that one trusts, and its answer says what that does not promise: that the extension is safe, that it keeps to the public API, and that its migrations and its own smoke check pass. The manifest is read before, by the packages'
  reader (§7). Interrupted or killed, the command leaves nothing of the extension running. Nothing of it is loaded by the command or by the Brain that is running, and a folder Brain would not load (a link, a gem, no engine) is refused before
  any of it runs. A warning on private API use or monkeypatching is not built.
- **Updates** (B-08):
  1. Before the update, Brain saves each native extension's state: whether it is on, its settings and the extension
     API version it uses. The code and the data are untouched.
  2. The new version is unpacked beside the current one, and a throwaway process of it loads each native extension,
     with an empty data folder and Ruby's sockets closed. One that fails is named in the update notice; it does not block the update.
  3. The new version starts on the Core alone. The health check and the automatic switch-back judge the Core only,
     so an extension never causes a switch-back or a loop.
  4. With the Core healthy, the extensions are turned back on one by one from the saved state, each with a load check
     and the smoke check it declares.
  5. One that fails stays off by itself, with its state and data kept. Saúde shows the error with "tentar de novo"
     and "pedir ao agente para corrigir".
  6. Extension migrations run after the Core's, inside the same pre-update backup. One that fails is rolled back and
     turns only that extension off.

  The state is saved in the update's job (`native.saved`), the pre-check's answers beside it (`native.precheck`, named on
  Atualização), and the boot file's `on` is emptied into `restore` before the updater starts, so whichever version
  starts next (the new one, or the old one after a switch-back) comes up on the Core alone; the updater's own migration
  and health check run with `BRAIN_CORE_ONLY`. `Extension::NativesJob`, after each start, turns the saved ones back on
  once the update has ended and the Core is sound, one check per job, then starts Brain again once. It skips one that
  failed its pre-check only when that pre-check belongs to this update and checked the version now running: after a
  switch-back the old version checks each one itself. The boot file's `on` is emptied by every update, whether or not
  a native extension was on. Read with step 5: an extension that fails to load and one whose migration fails are each a
  failure isolated to itself, so of the three in P8-06's test only the fine one comes back on.

Official extensions ship in the release and update with it.

## 9. The catalog and the Extensões store

- **Repository:** `BVLCQ/brain-extensions`, public; its README is the author's guide, and `docs/threats.md` says how a pull request
  could cheat and what stops it. A community entry is `catalog/<name>.yaml` with `tier: community`, the author's login and account
  number, `repo` (the author's own), `sha` (40 hex), `subdir`, and what the validator reads from the package at that commit: `digest`,
  `version`, `requires_brain`, title, summary, category and what it asks for, the pages of the Core's it puts a button on (`asks.pages`) included. The file must be byte for byte what the validator writes,
  so nothing is declared by hand. An official entry has `tier: official` and no pin: it installs from the release.
- **Admission, with no approval step:**
  1. The pull request changes exactly one `catalog/<name>.yaml`, whose author opened it.
  2. A job with no secrets (`pull_request`, never `pull_request_target`) fetches the pinned commit and judges the package twice: by the
     catalog's own rules, and by `brain extensions validate` (§10) of the public Brain that `brain.json` pins. What it needs has to be Brain's own or in the catalog.
     A weekly job says when a file of Brain's that those rules came from has changed.
  3. When it is green, a second workflow, with `main`'s own code, judges the same commit again, but for what only Brain says, and merges that commit alone.
     A branch of the catalog's own waits for a person.
  4. A pin bump is a new pull request through the same check, with a higher version.
- **What Brain reads** (`Extension::Catalog`, through the `Outbound` purpose `extensions.catalog`): `removed.yaml` on `main`, and
  `index.json` on the branch `index`, which the catalog makes of its entries and the store shows (P7-06). Once a day, looked at every
  5 minutes so that a day the computer slept through is made up for, and again 3 hours after a failure of either file; Auto-sync's step 9 looks too.
  Only while an extension of others that is a package (§7) is on, or one he has is off because the list names it. With neither,
  nothing is asked (R4), but when he presses **Ler o catálogo agora** or installs one in the store: both files, then. The request names none of his extensions, nor Brain's version. That it is made does tell GitHub, and who
  watches the network, that this address runs Brain and has a package of others, or had one that the list turned off.
- **Why not this repository:** Brain's pull requests go through the owner's private Forgejo (A-11), which outside
  contributors cannot reach.
- **Kill switch** (R15; [ADR-0030](../adr/0030-the-declarative-package.md) items 41 to 44): a package that `removed.yaml` names is turned
  off, with what requires it, and nothing of its is deleted. Its card, Saúde and Atividade say so, with the catalog's reason between
  quotation marks. If it cannot be turned off, Saúde has it as an error, its card says it is still on and keeps its switch, and it is
  tried again every 5 minutes. While it is listed nobody turns it on: not its switch, a chain, an undo or an agent. Once it is not, he may; it never
  comes back on by itself. The list reaches no official extension, which leaves by a release, and no native. It is taken whole or not
  at all: with no answer, or one that is not a whole list, nothing is turned off, the last good list goes on ruling, with no network
  too, and Saúde says so.
- **The store** is Configurações › Extensões: the installed list (P3-14; the owner's pick B of `ext-instaladas`, cards
  by category: each one's switch, state, chain, doors' consent, pending Revisão items and errors, every error with
  the control that fixes it: Tentar de novo, Saúde or Atualização), the dialogs that show first what turning one on
  (pick A of `ext-cadeia`) or off (pick B of `ext-desligar`) does when it does more than switch that one, developer
  mode's switch (§8), **Ver a rede** on the card of an extension with hosts of its own (P7-03b: a dialog with the hosts, his typed yes and the key), **Instalar de uma pasta ou de um endereço Git** (P7-06b, below), **Atualizar** (P7-06c, below) and **Loja**.
  **Remover…** (P7-06e, below) is on the card of each package he installed.
- **Loja** (P7-06; the owner's pick A of `ext-loja`, "Cartões com capacidades"; `/configuracoes/extensoes/loja`): the catalog's extensions as the index was last read, and when; then
  the officials, which ship with Brain and are only turned on. Search and one category at a time. A card has the author's words in quotation
  marks, the author's login, the version and what it asks for, as the validator wrote it. An entry by the name of an official or a native extension is not shown. Opening the page asks nothing of the network: with nothing
  read yet, it says so and offers the press that reads.
- **Installing** (P7-06; pick A of `ext-instalar`, "Quatro quadros"; [ADR-0030](../adr/0030-the-declarative-package.md) items 46 to 49) is the owner's act, in person: no agent, with his words or not, and no run.
  1. The dialog says what it reads, writes, connects to and runs, and its commit and digest, before anything of it comes.
     It says, always, that GitHub gets to know his address and which extension he asked for.
  2. The press has back a fingerprint of all the entry says (what it asks for, its words, version, repository, folder, commit and digest). Brain reads the catalog again, the removed list first: with either file unread, or the entry changed in any of it, gone or removed, nothing is installed.
     What that reading turns off is said, whether or not the install goes on.
  3. Brain asks the repository for that commit alone, over git's own `https` protocol through `Outbound` (`extensions.package`). It runs no `git` and checks nothing out: it reads the pack in
     memory, each object by its digest, and takes only plain files of the package's layout (§7). A redirect, a link, a program, a submodule, more than 32 MB, or 60 seconds for the answer and its reading together, ends it.
     Of a package at the top of its repository, the README, the LICENSE and the files that begin with `.git` beside it are passed over (ADR-0030 item 59): never read nor installed, no part of the digest, and named in the dialog of an offer. Anything else beside it ends it.
  4. The files' digest must be the pinned one, the package passes the judge of every start (§7) and holds together with what is loaded, and it says of itself what the entry says of it: words, version, reads, hosts, key, routines, needs and skills.
  5. It is written whole beside the packages' folder, and takes its place by one rename, last in the transaction of its row and event. One that dies after it leaves a folder with no row, off; pressing again takes it as it is. One install at a time.
  6. It comes off. When nothing is left for him to answer, the same press turns it on when its button said so, with the reads he was shown; with a skill, the dialog that has its text whole follows. Its network stays closed until his typed yes (§6, R4).
  - **Installing again** (ADR-0030 item 49): one that came from the catalog, and whose folder is gone or is not as it was admitted, has **Instalar de novo** on its card, in Instaladas and in Loja, by the same dialog and the same checks. Only the very files he installed come back so; when the catalog has a higher version by then, the card has Atualizar in its place. With its switch on, what it needs has to be on.
    Its switch, its key and its yes to the network stay as they are. It has no Desfazer. While what was admitted is still loaded, only those very files come back; otherwise a newer entry may, and what it asks for more waits for his yes (§6).
  - **Desfazer**, and removing one, take away the row and, loaded or not, the folder Brain installed. Records it wrote stay. A folder that is not as it was admitted is never deleted: it goes whole to `<data>/extensions-set-aside/`,
    which no start reads, and the notice and Instaladas say where. One he put in the packages' folder himself stays there.
  - The page's process has it at once. The process that runs the jobs reads packages at a start, so Brain starts again by itself within 5 minutes, once, when nothing is at work and no update is running; the same for one it left out whose folder is right again. One that was loaded, or went away, may ask for it again.
- **Installing one that nobody checked** (P7-06b; N-04, R3; [ADR-0030](../adr/0030-the-declarative-package.md) items 54 to 58; `/configuracoes/extensoes/de-fora`): on Instaladas he writes the address of a folder of
  this computer, or the `https` address of a public repository, and presses **Ler e mostrar**. It is marked "local, não listada", and the dialog says what that means: nobody checked it, so a problem in it may be told to nobody; the list of the removed
  goes by the name, so it turns this one off too when the catalog removes another of the same name; and it does not update itself. The dialog that turns it on says so again.
  1. His press reads the place once. The texts are judged as an install judges them (step 4 above), and by the catalog's own rules (§10, `validate`), so one the kit passes is one that installs. A name the catalog lists as removed is refused, by the last list read. A refusal
     comes back beside the field, which keeps what he wrote; the log has neither.
  2. What was read waits in `<data>/extensions-offered/`, his alone, for an hour and the last 5. The dialog is made from it: the four boxes, with the types of record it writes by name, where it came from, the commit and the digest. His press has back a fingerprint of all of that, and
     installs those very texts by steps 4 to 6. It asks nothing of anybody: a folder or a repository that changed meanwhile changes nothing.
  - **A folder** is given by its whole address (`~` is his home; on WSL2, `C:\…` and `\\wsl$\…` as Windows writes them). It is read by the reader of §7 and copied: never run in place, changed or deleted. Refused: a link, a folder of the system, of Brain, of its data, or that holds them, and a hidden
    one of his home. One with no `extension.yml` is said to be no package, and nothing of what is in it is said.
  - **A repository** is `https://<name>/<path>` with a public name, and no user, password, port or query. Brain asks, by `extensions.repository` ([`01`](01-architecture.md) §7), which commit it is at, then for that commit, as in step 3. The one folder with an `extension.yml`, at the top or up to two
    below, is the package; with none or more than one, nothing is installed. The name is resolved and judged first, and the connection goes to the address that was judged. No redirect is followed.
  - **What a removed one of the name left** (item 58; the catalog's install too). Its records stay (R14) and are found by the name, so the dialog says how many there are. When the new one comes from the same place as the last one of the name, that is all. From another place, or when Brain does not know
    where that one came from, it says where it came from, that this one will be able to read and change them, and the press needs a box he ticks; without it, nothing is installed. The count and the place are in the fingerprint his press has back. Nothing else of a removed one goes to the next of its name.
  - **What a repository may cost**: 60 seconds for all of it, 32 MB, 50,000 objects; names of 255 bytes; 2,000 folders at one level and 3,000 in all, each looked into once.
  - **Instalar de novo**, on the card of one that broke, reads the place it came from again: the folder as it is now, or the repository at the commit he has. When what is there is another version, it is an update, with that dialog. One of the same name from anywhere else, the catalog included, does not take its place, nor its switch and key.
- **Updating** (P7-06c; Q-74, R3; [ADR-0030](../adr/0030-the-declarative-package.md) items 60 to 62) is his act, in person, and never happens by itself. An extension is updated only from where it came.
  1. On its card, in Instaladas and in Loja, **Atualizar para vX** when the index, as it was last read, has a higher version; **Ler a pasta de novo** or **Procurar versão nova** on one of his own, since nobody knows of a new version before the place is read. The press reads the catalog and the commit of its entry, the folder as it is now, or the
     commit the repository is at now. With the same files, a version of the catalog's that is not higher, a name on the removed list, or another extension there, it says so on the card and nothing changes.
  2. The dialog says from which version to which, and **what it asks for that the one he has does not**, what he wrote or said to somebody first: reads, hosts, key, routines, needs, skills whose text is new or another, types of record, and a button on a page of the Core's that had none of its, which is told and waits for no yes. Before all of it, **what his agents may do without his “ok” from now on**: each move between states that only he made (the gate dropped, or another way to the same place), then new moves, and making, reading or changing records or fields they could not. Or that it asks nothing more. Then what it asks no more, and what becomes of his records: by type, how many he has, and
     whether the type, a field or a state is gone, a field is of another form or came to be required, or new codes begin with other letters (the jump box goes on finding the old ones). Then the four boxes, as for an install. When the version he has is not loaded, it says that what changes is not known, and lists what agents may do with the records he has.
     When it hides something written in his records, **Exportar os registros antes** (Removing, below) is there too, marked (P7-06g; item 76): a type that is gone, a field that is gone or of which its page shows less than it did, or states that are all gone, when a record has something there. A field that only a card still has may be shown in part, which the dialog says apart; and when the page goes and the type stays, it says that, and not each field. A field of another form, or one state gone, hides nothing, and offers nothing.
     When the version he has is not loaded, the dialog says what his records themselves have that the new one does not, by the names they were written with, and the export is offered whenever he has a record. When he had left it on, it says that it is stopped now and works again with this version, and so does the notice after the press.
     It has all his records of it. When it fails, or a record changed while it was made, nothing is updated. With more than 20 MB of records the dialog says that there is no export, and the update goes on being possible, as it is with the box taken off.
  3. The second press has back the fingerprint of all of it, with the version he has, its switch and those counts, and installs those very texts by steps 4 and 5 of an install. For one of the catalog's the catalog is read again, and its entry must be the one that was shown.
  - **It stays on**, or off. Its key and what he had accepted stay for what both versions ask. What is more waits: a read gets nothing and a skill goes to nobody until he accepts them, in the dialog that opens next. Another host, or a key for another, closes its network until his typed yes (§6, R4); a yes, to a read, a network or a skill's text, once dropped, does not come back with a later version.
  - **It is refused**, and the one he has goes on, when it would break an extension that depends on it, or needs one that is off while its own switch is on, loaded or not. The refusal names it.
  - **Records** of the version before are read as they were, and an update deletes none. Those of a type it has no more are kept, for reading alone, and no screen shows them.
  - A failure puts everything back; one cut by a kill is put back by the next start. The folder of the version before is deleted when it is as it was admitted, and set aside when it has something else in it. It has no Desfazer, and Atividade says why.
- **Removing** (P7-06e; N-07, R14; [ADR-0030](../adr/0030-the-declarative-package.md) items 71 to 74) is his act, in person, on the page. One that ships with Brain has no **Remover…**: it is turned off. A native is a folder he takes away himself.
  1. The dialog says what leaves, dependents first and by name; of each, how many records it keeps, by type, the hosts whose key is deleted, the skills that leave his agents' prompts (the copy in an agent's folder goes at the next Conectar), the pages its button leaves, and what becomes of a folder that is not as it was installed. Then that the records stay, and that it has no Desfazer.
     Of a folder he put there himself it says that the folder stays, and the extension with it on the list, off; the notice after says the same.
     Whoever depends on it is counted loaded or not: of a package a start left out, or a native that is off, the manifest in its folder is read. One whose manifest cannot be read is named, since it may depend on this one. Two that were changed by hand to need each other leave together. While there is a dependent, the only button is the one that says how many leave (N-07). When one is a native, nothing is removed, and it says which.
  2. **Exportar os registros antes** comes marked. Each that leaves with records is an export of its own, of the kind `records` ([`06`](06-doors.md) §4): all of them, of every type, state and version, in tables and whole, as JSON. It goes by the rows, so one that is off, broken or not loaded is exported the same, with the internal names, and says so.
     The history of changes is not in it, and it says that. One with more than 20 MB of records is not exported: the dialog names it before the press, and exports the others. Removing goes on being possible, since the records stay.
  3. His press has back a fingerprint of all the dialog said. When any of it is another by then, an export fails, or a record changed while it was exported, nothing is removed, and the sentence says so. What was exported by then stays exported, and is named.
  4. The rows and their events go in one transaction, and then the folders. A note written before the commit, and deleted when nothing of the folder is on the disk, has the next start take away what a crash, or the disk, left behind. The notice says when something stayed.

## 10. The agent kit

Built by P7-04, P7-06d and P7-06f ([checklist](../plan/checklists/P7-04.md), [ADR-0030](../adr/0030-the-declarative-package.md) items 50 to 53, 63 to 65, 75 and 77).

- **The skill `brain-extension`** (`app/mcp/prompts/brain-extension.md`) is a prompt of `/mcp` and a file of the installed skill, as every
  other (F-07). It says how to go from what the owner described to a package: agree, skeleton, files, validate, preview, hand over. It
  names no command line: those are the guide's.
- **The author's guide** (`app/mcp/resources/guides/extensions.md`) is the resource `brain://guides/extensions` and the installed skill's
  `guides/extensions.md`. It has the whole format, every word of each closed list, the limits, the three commands and the one page width
  (P-19): the page fills Brain's column and there is no width to set. `ExtensionsGuideTest` builds its example and holds its lists to the
  readers', so whoever changes a reader changes the guide.
- **`brain extensions new <name> [--in <folder>]`** writes the skeleton (`lib/brain/extension_skeleton/`): a list, a detail and a form of
  one type of record, sound as it is when the name is free, which `validate` tells. It writes over nothing.
- **`brain extensions validate <folder>`** says the first problem: its file, its place, what is wrong there and what would be right (P7-04b), or what the package is: name, version, digest,
  page, commands, what it asks for, what it needs that does not ship with Brain. What another installed extension has already, only the Brain that receives it tells. It is the reader of every start (§7), then the catalog's
  own rules (§9). Nothing of a package runs (a native extension is the exception, and is told: §8), and no Brain has to be running. The sentence is the same wherever the refusal shows: the answer in
  text and in JSON, the draft's page, an install from the catalog, a folder or a Git address, and Saúde.
- **`brain extensions preview <folder>`** validates and opens the demo of [`08`](08-install-and-operations.md) §4 with the package on, on
  a free loopback port. It answers with a link that signs in once, and another each time one is used, and stays until it is ended; the
  demo and its folder go with it, also when it is killed.
- **A draft** is a package in `extensions-drafts/` of the data folder, by its name. `--draft` puts the three commands there: `new` makes it, and
  `validate` and `preview` take its name. The data folder is the one of the Brain the command is of: the installed command's own, and a checkout's `storage/`. The folder is his alone (0700), holds 10, is never read by a start and is in no backup. The agent writes
  and validates a draft with what it has already, on his computer; no command, tool or token reaches one. An unattended run of Brain's has no files, so it reaches none.
- **Configurações › Extensões › Criar com seu agente** (`/configuracoes/extensoes/criar`, `n` on Extensões; the owner's pick A of
  `ext-criar`) has the four steps and the request, to change and copy (`c`). With a draft it is at the last one that changed, by its own address (`?rascunho=`), and lists them when there are more.
  - **Validação**: what the files say at that moment, by the rules of `validate` and what this Brain has installed, with the time. The page asks every 3 seconds
    whether a file, or the preview, changed (by the disk's own marks, opening none, up to 200 entries of a draft, the nearest first), and is drawn again as a live update is: an open dialog, what he wrote and where he is stay.
  - **Abrir prévia** (`p`; P7-06f): the demo of [`08`](08-install-and-operations.md) §4 with the files the page said were sound, and no others: when they changed meanwhile, nothing opens and the page says so. One demo at a time, whichever page opened it; 4 hours at most; and it ends with the Brain that opened it. The card says
    where it stands, with Entrar na prévia (`p`) and Cancelar or Fechar e apagar (`x`), and that the preview is of an earlier state once the draft changed. Without a draft that validates there is none, nor for one that needs an extension that does not ship with Brain. When the draft is gone from the disk, its preview is still there to enter and close.
  - **Instalar como local** (`i`), Atualizar a instalada when the draft is another version of it, or Instalar de novo when it is the same and its installed copy is gone or changed: the dialog and the second press of §9, over this page. What is installed is what the dialog showed.
  - **Publicar no catálogo…** (`u`), once installed: says what becomes public and copies a request for his agent. Brain sends nothing and opens no account.
  - **Pedir outra** (`n`) goes back to the request, and **Apagar o rascunho…** (`d`) deletes the files its dialog was of, for good, and closes its preview; the installed extension stays. With more files than
    those 200 the dialog says that the others go too, changed or not. What the disk did not let go, or a crash left halfway, is back in the list.
  - Opening and closing a preview, installing and deleting are the owner's, on the page: an agent, relaying him or not, is refused.
- Publishing is optional and the owner's to decide: the agent opens the pull request on `brain-extensions` when he asks, and it merges
  when validation is green.

## 11. Tests

- **Where the suites live.** Each official extension's suite is in `test/extensions/<name>/`, so `bin/rails test` runs
  it with the Core's (P1-14). The matrix below runs those folders.
- **The extension matrix.** Each official extension's suite runs with every official extension on, with each of its
  hard dependencies off (it stays off and nothing breaks), and with each `enhances` on and off.
- **Contract snapshots** of every `exports` block. A change shows which extensions depend on it, and CI runs their
  suites. Each official extension's snapshot is `test/snapshots/extension_contracts/<name>.yml`, its exports with the
  keys sorted. `test/static/extension_contracts_test.rb` fails on a change and names whoever requires, enhances or
  needs a capability of the changed extension. `bin/rails extensions:contracts` writes the snapshots again.
- **The hard rules.** Each rule in §6 has a malicious fixture extension that the validator or the runtime refuses.
- **The parity suites** (catalog, presence, keyboard) and the **privacy suite** include every official extension,
  on and off.
- **Platforms.** The official extensions' suites run on macOS, Linux and Windows (N-10).
