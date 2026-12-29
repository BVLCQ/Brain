# 0002 — The JSON API is the command layer; the CLI and MCP are its clients

**Status:** accepted (interpretation of F-01, F-02 and F-03). **Amended:** the read tools' day bounds follow the window the timeline answers (0 to 90 days back, 0 to 45 ahead), where §2's "0 to 3660" restated Brain 2's declaration: `days_back: 365` was answered with the window's edge, silently (P4-04).

## Context

The owner wants every action reachable from three faces, the UI, the CLI and MCP, all calling the same command,
with a test that fails if one face misses a command (F-01, M-02). The first package designed a custom command
registry: a DSL that generated forms, MCP tools and checks. That is a framework inside the framework, and the
vanilla Rails style ([`STYLE.md`](../../STYLE.md)) avoids it.

The reference apps already show the Rails answer. In Fizzy, controllers respond to HTML and JSON (jbuilder) on the
same actions, and the CLI and MCP server are clients of that JSON API, authenticated with tokens (`docs/api/` and
the OAuth work in Fizzy's repository).

## Decision

1. **Every action is a REST resource action that responds to HTML and JSON.** State changes become resources
   (`resource :closure`, not `post :close`), following STYLE.md. A command is defined once: the route, the
   controller action, and the model method it calls.
2. **The command catalog is generated, not hand-kept.** `GET /commands.json` lists every command with:
   - its name (`tasks.close`) and HTTP method and path;
   - its parameters and their JSON Schema;
   - who may call it (presence);
   - its gate (approval kind);
   - a one-line summary (PT-BR) and an example.

   The catalog is built from the routes plus a small per-action declaration next to the controller action, so the
   description lives with the code.
3. **The CLI (`brain`) is a thin HTTP client of that API.** It sends a bearer token, prints the JSON envelope by
   default, prints Markdown with `--md`, and offers `--help --agent` and `brain commands --json`. Its command list
   is the catalog.
4. **The MCP server is mounted in the app at `/mcp`** (the `mcp` gem, Streamable HTTP, stateless). Tools are grouped
   by area (`brain_tasks`, `brain_planning`, `brain_review`, …). Each tool takes an `action` and its parameters,
   and has a `describe` action that returns the schema from the catalog. A tool call is dispatched **through the
   Rails app itself**, as an internal Rack request with the caller's token, to the same controller action. MCP
   therefore gets the same validations, authorization, presence rules, events, broadcasts and errors as the UI.
   Agents that only speak stdio get the same server through `brain mcp`, a stdio bridge in the CLI.
5. **One JSON envelope everywhere.** A success response is `{ok: true, data, summary, breadcrumbs, warnings}`. An
   error response is `{ok: false, error: {code, message, field?, candidates?, review_url?}}`, using the F-06 codes
   and the matching HTTP status. The CLI exit code is derived from `error.code`.
6. **Parity test.** For every catalog entry, the test checks that:
   - the route exists and its HTML action renders a visible control that triggers it, or the entry is marked
     `ui: false` with a reason;
   - the JSON request succeeds with the demo fixtures;
   - `brain <command> --dry-run` resolves;
   - the MCP `describe` returns the same schema.

## Consequences

- No second domain entry point. A bug fixed in a controller is fixed for agents too.
- Reads keep Brain 2's MCP tool names (F-05) as thin aliases over the same query endpoints.
- Internal Rack dispatch costs one in-process request per tool call. That is acceptable for a single-user local app,
  and Phase 4 measures it.
- The API is local-only (bound to loopback) and does not need versioning in 3.0. If the team hub ever calls Brain,
  that is a new ADR.

## Amendment: how P3-01 built it (2026-12-16)

Interpretations of F-01, F-02, F-06, D-06 and D-07 made while building the catalog. The owner may overrule any of them.

1. **A declaration states what nothing else knows.** The command's name, its kind (`read`, or one of
   [ADR-0003](0003-autonomy-approvals-and-undo.md)'s classes), its gate, its inverse or why it has none, its params, an
   example and whether the HTML face has a control. The verb and path come from the routes, the summary from the locale,
   and **who may call it comes from `Autonomy::Policy`**, the one place that rule lives. The catalog shows the policy's
   row for the kind, so a declaration never lists presences by hand and cannot drift from the model's checks.
2. **The controller refuses only what is certain.** The concern raises the refusals the policy's table makes for the
   voice whatever else the request brings (`forbidden_presence`, `gate_required`). A cell that waits for evidence or a
   decider's yes is left to `track_event`, which knows them, so the rule is never encoded twice.
3. **A `quote` counts only from a token with the `relay` scope** (D-06). Any other token's `quote` is dropped, so a
   write token cannot promote itself to the owner's relay. A token with `relay` but not `write` still cannot change
   anything: a scope is never implied by another.
4. **A token's presence is the token's** (L-02). Until P4-01 mints tokens per harness and per Auto-sync run, the only
   tokens are the environment's, which speak as `agent`; `Brain::BearerAuth` takes an optional `presence` so the
   `unattended` rows of the presence table can be exercised.
5. **The envelope is a layout.** A command's jbuilder writes `data`, `summary` and, when it has them, `breadcrumbs` and
   `warnings`; `layouts/command.json.jbuilder` adds `ok`. A refusal is one template, `commands/error`.
6. **Params are validated with `json_schemer`**, the library the `mcp` gem already ships, against the schema the
   declaration generates; the JSON face refuses an unknown or mistyped param as `usage`, which is how a derived field
   sent as input is caught.
7. **Writes that are not commands yet are counted, not hidden.** The parity test lists the owner's existing writes with
   no JSON face; each Phase 3 task that declares one takes it off the list, and a new write that is neither fails.

## Amendment: how P3-02 built the extension point (2026-12-16)

1. **One door, no second path.** An extension's served command goes through `ExtensionCommandsController`, which
   includes `Commandable` and answers its `declared_command` from the registry, built as the same `Declaration` a Core
   command has (`owner:` the extension, its words from the extension's own locale keys). The scope, the voice, the
   schema with its `maxLength`, the one param source and the bearer's precedence are therefore the concern's, not
   copies of them.
2. **Off is absent.** The catalog lists an extension's commands only while it is on, and the door answers `not_found`
   (F-06's "não consta") for one that is off, whoever asks and before the scope is read: the code table stays closed,
   and the answer matches an off extension's pages (O-05, 404).
3. **The handler acts as its extension, and lends the caller's voice to its own records only.** The extension's class
   runs inside `acting_as(extension)` and `run(command)` in one transaction (`Brain::Extensions.serving`), so N-07's and
   R7's runtime guards judge it (`record_not_owned`, `write_outside_command`, `command_not_exported`), and a Core
   record's `track_event` inside it is judged with the voice `extension`, never the owner's or a relay's: a relayed call
   cannot do an owner act through a handler. Only the command's own records' presence rules see the caller's voice and
   words (`speaking_for`), so the presence table holds for the command itself. Its events name `actor_kind: extension`.
   A `read` command's handler runs with writes prevented: one that writes is refused as `forbidden_presence`.
4. **The snapshot is the Core's.** `commands:snapshot` and its test cover the Core's commands only, so the file does not
   depend on which extensions a machine has on; extensions are tested on the live catalog with the test extension.
5. **Registered is not served.** An official extension's command registered without `with:` stays in the registry for R5
   and out of the catalog; the parity test names each one (`NOT_YET_SERVED`) until its task serves it (P3-11).


## Amendment: how P3-11a gave a served command its page (2026-12-22)

Interpretations of F-01, E-15 and D-04 made while building the `processes` extension's writes. The owner may overrule any
of them. The task was split in two before this lane: P3-11a serves the `processes` extension's commands and P3-11b the
`opportunities`' (`ROADMAP-TASKS.md`); interpretation 5 of the P3-02 amendment above keeps the words it was written
with, and its `P3-11` reads as the task's id before the split.

1. **The page face goes through the same door.** A served command with `ui: true` answers the owner's page at its own
   address: `GET /<extension>/<verb>` draws its form from the declaration (`Form::Definition`, the one form), over an
   extension's page; the form's post is judged by `Commandable` and `Gateable` exactly as a Core command's is (the
   schema, the gate's dialog with its ticket, the Approval `via: ui`), and the handler runs as the extension as on the
   JSON face. There is no second path and no controller of the extension's (N-02).
2. **The page under the dialog is the record's.** A `code` the form's params name, which the extension's record types
   hold, opens the form over that record's page; otherwise over the extension's first page. A direct visit, a refused
   post and the gate's dialog all render that page, so they read the same. *Fallback:* the command names its page.
3. **The toast is the extension's, and offers Desfazer.** The door lands on the record's page (`data.code`) or the
   extension's first page, with `forms.<command>.done` (the extension's locale; its summary when it has none), and the
   Core's toast rule applies unchanged: Desfazer when every event of the request takes an undo.
4. **A refusal answers the form.** On the owner's page a refused post (422) comes back as the same form over the page,
   with what was typed and the refusal beside its field (`Form::Definition#refused`), in the owner's words (pitfall 9);
   the JSON face keeps the whole message with the action in it.
5. **The inverses live in the model.** `Event#undo` reads the record's `acts` (Eventable), so an extension's record type
   declares each verb's class and inverse as a Core model does; the catalog's `inverse:` names the command, and
   `UndoRoundTripTest` (P3-16) walks every pair.


## Amendment: the document links as Core commands over an extension's page (2026-12-22)

Interpretations of F-01, E-15, N-02 and spec/03 §5 made while building P3-11c (`docs.link`, `docs.unlink`, the Arquivos
› Ligar of the `oportunidade` A and `processos` C picks). The owner may overrule any of them; the checklist
(`docs/plan/checklists/P3-11.md`, Part c) carries the options each was chosen from.

1. **A Core command's form can open over an extension's page.** `DocLink` is the Core's (N-01), so its commands are
   Core commands on a Core controller; their `ui:` form is drawn over the record's extension page, read from the page
   registry as `ExtensionPagesController` shows it, and lands back on it. The extensions read the links only through
   `Brain::Extensions::Docs.of(code)` (frozen, nothing while the extension is off) and never touch `DocLink`.
2. **The form's GET names the record in the path** (`GET /documentos/ligar/:target`, `GET /documentos/desligar/:target`
   with `ref` in the query), the shape `extension_commands#form` already has, so every sweep holds a page to it and a
   bare visit is no page at all. *Fallback:* the command names its form routes at registration.
3. **The picker over the originals is bounded.** Arquivos › Ligar offers the newest 200 inbox and processed originals,
   newest first; an older one is found by its code, typed or pasted whole. An address the owner pastes (`http(s)`, or a
   Drive id on its own) is offered as it is when no original answers to it: a watched link takes nothing else.
   *Fallback:* another bound, or none.
4. **The kind's words are the Core's.** A link's kind reaches an extension's page already worded (`kind_label`, from
   one Core list), so no extension repeats the enum's words or names a Core locale path. *Fallback:* each extension
   words the kinds in its own locale.
5. **The MCP action takes the command's verb.** spec/03 §5 named `brain_portfolio.doc_link`; the task row names
   `docs.link` and `docs.unlink`, which the catalog serves as `brain_portfolio.link` and `brain_portfolio.unlink` — the
   prompts, the installed skill and the spec's row say so. *Fallback:* an alias `doc_link`.
6. **The owner's link is his word** (his ruling of 2026-12-22, #70; #71): `docs.link` and `docs.unlink` stay facts at the
   layer, and the model refuses an agent alone, or an unattended run, that would watch a document, change or take off a
   link the owner made, or link back one he took off, `events.undo` included. *Fallback:* only the undo asks for his
   voice, and the plain commands stay open.
7. **Desligar has no key.** One per link row, like the board's Mover: allowlisted, and the toast's Desfazer (⌘Z) links
   the document again.


## Amendment: how P4-03 built the MCP server (2026-12-17)

Interpretations of F-01, F-03 and F-05 made while building `/mcp`. The owner may overrule any of them.

1. **A group per Core area, named by a map.** The catalog's command names use their own areas (`actions.open`,
   `plan.add_deliverable`, `deliveries.record`). The spec's table names the tools `brain_tasks`, `brain_planning` and
   `brain_records`, and `brain_actions` is one of Brain 2's read tools (F-05). So `BrainMcp::Group::TOOLS` maps each Core
   area to its tool, and an area with no row stops `/mcp` from starting. The areas the spec's table does not name keep
   their own: `brain_events` (`undo`), `brain_forms` (`preview`), `brain_commands` (`list`), `brain_probes`,
   `brain_runs` (`show`, `retry`, `resume`, `cancel`).
2. **The tool list is the token's.** A token sees the actions it holds the scope for, minus those the catalog's
   `presence` row refuses its voice outright. A `relay` token is judged as a relay, because with the owner's words it
   is one. "Read-only by default" is the list a `read` token sees. A call to an action the list hides is still
   dispatched, so the controller refuses it in the JSON face's own words. Hiding is for the agent's clarity, never the
   guard. The gem asks the same list handler for `tools/list` and to resolve a `tools/call`, and hands it the params
   alone, so `/mcp` tells them apart by the request's method, which the gem's `around_request` hook gives
   (`instrumentation_data[:method]`), kept per thread for the request (issue #297). Anything not marked a call gets the
   token's list: a list whose params carry a `name` is still a list.
3. **The gem checks the call's shape, never its params.** `validate_tool_call_arguments` is off: an enum of the visible
   actions would have answered a hidden one with the gem's English schema error, not the command layer's
   `forbidden_presence`. The params are judged once, by the command's schema, in PT-BR, as on the JSON face.
4. **The internal request is checked before it is sent.** A record in the path must be a code or an id, and the filled
   path must route to the command's own controller action. Each dispatch runs with a fresh `Current`, and the caller's
   is restored after it. The internal request goes through the router alone, not the middleware: no cookie or session
   rides with it, and the bearer decides who speaks.
5. **Extension groups wait for P4-12.** The groups cover the Core's commands. An extension's commands reach agents
   through the JSON face until P4-12 adds their groups. The names those groups would take (`brain_<extension>`) are
   reserved against the Core's groups and the read tools now.
6. **The CLI holds the token and the connection; the bridge frames JSON-RPC.** `Brain::McpBridge` (stdlib) takes the
   token the CLI already resolved and checked (P4-02: file mode and owner, `--token-file`, the address rule), so the
   bridge never reads the config and no check is skipped. `bin/brain` gives it the one HTTP POST it makes
   (`mcp_exchange`), as `brain auth login`'s `verify` does, so `lib/` opens no connection (J-07). The bridge holds the
   address rule again where the token leaves: plain `http` only to this computer.

## Amendment: how P4-05 built the prompts, the resources and the agent skill (2026-12-17)

Interpretations of F-07, J-02 and L-07 made while building them. The owner may overrule any of them.

1. **A prompt may name an action before it is served.** Most of Brain 2's skills need commands later tasks build
   (closing a task, the review queue, the inbox, sources, memory, doors). A prompt names them by the names spec/03's
   table gives, and every prompt is served with a rule: call `describe` first, and when an action is not listed, say so
   to the owner and stop, never reaching it another way. `test/static/prompts_test.rb` lists each such action with the
   task that builds it (`NOT_YET_ACTIONS`), fails on a name that is neither served nor listed, and fails when a listed
   one is served, so the list only shrinks. *Fallback:* each prompt names only the actions served today, and the rest
   of its flow waits for the task that builds them.
2. **One source, two readers.** The prompts, the rules, the skill's head and the extraction templates are Markdown files
   under `app/mcp/`, read by `Brain::SkillPack` (stdlib), so the MCP server and `brain skill install` (which asks Brain
   nothing and needs no token) read the same files. Since P4-13f the skills of the extensions that ship with Brain are such
   files too, in their own folders, and the command asks the running Brain which of them are on (ADR-0019 item 36); with no
   token or no answer it still installs the rest. `brain://contract` cannot be one of them: it is written from the
   catalog, which only the running app has, so the installed skill points to it and to `brain commands --json`.
   *Fallback:* `brain skill install` asks the running Brain for the contract and writes it beside the prompts.
3. **The agent skill folders** are a reading of each agent's documented user-skill folder (`~/.claude/skills`,
   `~/.codex/skills`, `~/.cursor/skills`, `~/.hermes/skills`), with Brain's skill in a folder of its own named like its
   MCP server, `brain3` until the switch (B-10), so it never meets a Brain 2 skill and Desconectar (P4-08) removes only
   Brain's files. The agents matrix (P0-06) did not record them; P4-08's run with each
   real agent confirms them. Without `--agent` the command is refused: detection never chooses (U4). *Fallback:*
   a folder the owner names, and Claude Code as the default agent.
4. **The ICE rubric is the extension's.** `brain://rubric/ice` is served from the `opportunities` extension's rubric, its
   single source (L-06), and listed only while the extension is on, until P4-12's extension point lets the extension
   register it itself. *Fallback:* the resource waits for P4-12.

## Amendment: how P4-04 built Brain 2's read tools (2026-12-21)

Interpretations of F-05, F-06 and F-03 made while building them (`BrainMcp::ReadTools`). The owner may overrule any of
them.

1. **They are MCP tools over the query objects, not catalog commands.** Brain 2's `brain_overview`, `brain_search`,
   `brain_project`, `brain_person`, `brain_decisions`, `brain_actions`, `brain_timeline`, `brain_wins` and `brain_read`
   keep their names, descriptions and input schemas, and answer Brain 2's output shapes bare (no envelope), each read
   over the query object the page is built from (`PlanningTree`, `Project::Page`, `People`, `Decision::Log`,
   `Win::Weeks`, `Timeline`, `Search::Query`, `Original::Text`), with the queries Brain 2's shapes needed and Brain
   lacked added to the model (`Counts`, `Task::Row`, `Win::Log`). They are not declared commands, so no group takes
   them, the CLI reaches the same records through the pages' own reads, and `brain://contract` lists them beside the
   groups. `brain_query` (P4-04a) and the portfolio's four tools (P4-04b) follow. *Fallback:* a `read` area of catalog
   commands (`read.overview`, …) in a group, which the CLI could call and the parity suites would hold to a route, a JSON
   face and a `describe` entry.
2. **A refusal is F-06's, not Brain 2's `erro` dict.** An unknown record is `not_found` ("projeto PROJ-9999 não consta",
   Brain 2's words), a name several people answer to is `ambiguous` with the candidates, and an unknown, missing or
   mistyped param is `usage`, each a tool error. Brain 2's `{"resultado": "não consta"}` for a search that finds nothing
   is a success shape and stays. The params are judged as the command layer judges a command's, with the bounds each
   tool declares (a week count of 1 to 8, a window of 0 to 3660 days, at most 200 hits, a date as AAAA-MM-DD); the
   schemas carry no `required`, as the groups' do not, so the gem never answers in English. Where Brain 2's filter was
   an exact compare (`project`, `owner`), a value nothing is named by answers nothing, never the records without one;
   and a `0` window is the day itself, where Brain 2's `or 30` read a 0 as absent. *Fallback:* Brain 2's own dicts and
   its `or 30`, kept whole.
3. **Every presence that reads may call them, under the write guard.** A token that holds `read` sees them whatever its
   presence; one without `read` sees none and is refused `forbidden_presence`. A call sets `Current` from the token
   (presence, scopes, `via: mcp`) and runs under `ActiveRecord::Base.while_preventing_writes`, and puts `Current` back.
4. **`brain_read` reads an original, never a folder.** The path names a document by its code, by its file's name, or by
   the path Brain 2 kept it at (`RAW/…` through its capture event, `PROCESSED/…` through the artifact written from it);
   a `PLANNING/…` file is no file in Brain (`not_found`). Nothing of the argument reaches a path. *Fallback:* only the
   original's code.
5. **The outputs are held to Brain 2's own, call by call.** `test/import/read_tools_oracle_test.rb` makes Brain 2's
   `mcp_server.call_tool` answer the same calls on its demo and on the seeds, imports the same folder, and compares, but
   for the differences `test/import/allowed_differences.yml` lists with their reasons (a vault path read as the original
   it names, an absent text `""` against null, each engine's search rank, the files' rows, the counts of what Brain does
   not have).

## Amendment: two of the owner's pages that no command serves (P3-16, 2026-12-28)

A reading of F-01 and M-02 made while the parity suite was asked for a reason per write. The owner may overrule it.

1. **"Mostrar na pasta" on an original is his in person**, as it is on a copy of the backup: it opens a window of the system's file
   manager on his screen, which is of no use to an agent and would interrupt him. An agent reads the original by its code.
   *Fallback:* a `documents.reveal` command that takes his relayed word.
2. **Desinstalar has no other face** by a rule that was already there (spec/08 §9, `Uninstall`: an agent, even relaying him, is refused).

## Amendment: the switches of the extensions as commands (P3-16b, interpretation, 2026-12-29)

`settings.extension_on`, `settings.extension_off` and `settings.native_off` are commands, and turning a native on is his in person; the
options are in [the checklist](../plan/checklists/P3-16.md). The readings, which the owner may overrule:

1. **An agent turns an extension on only when the dialog has nothing to show him** (spec/11 §5.6, ADR-0030 items 8 and 31). A skill that is
   not Brain's, a reading of what he wrote, a host, a routine of a package, a doubt of the lint, or an extension that would go off is refused to
   a relay too, and so is a package out of the catalog that he never turned on by his own press: its dialog says that nobody checked it. One he
   did turn on, an agent may turn on again. The undo of a turning off is refused the same, whoever turned it off. What the dialog collects
   travels under the reserved `gate`, which a token never has. *Fallback:* the relay turns it on and the parts wait, closed.
2. **An agent alone does not bring back a door he had consented to**, by turning its extension on or by undoing who turned it off: his words
   do. *Fallback:* O-07 as written, whoever turns it on.
3. **A native extension is turned on by him in person.** spec/11 §8 said "in person or relayed"; its code runs with full access, and what does
   less is already his in person. *Fallback:* an owner act that takes a relay, as before.
4. **A restart that an agent or an unattended run causes waits** for the runs, the files on their way, an update and a restore; his own press does not wait.
   *Fallback:* every restart at once.

## Amendment: the writes of Atualização and Saúde as commands (P3-16e, interpretation, 2026-12-29)

`settings.update_check`, `health.recheck`, `health.fix` and `health.fix_safe` are commands. The readings, which the owner may overrule:

1. **A relay runs only the safe fixes of Saúde** (spec/03 §5), and undoes none of the others. *Fallback:* all of them, as spec/08 §6 reads alone.
2. **The support bundle is his in person**, as what opens on his screen is (P3-16's amendment above). *Fallback:* a command that says only
   what is in it.
3. **An update is started by him in person** by a rule that was already there (B-16, spec/08 §5).
4. **A look for a version under a minute old answers for the next one**, his own press included, and the answer says so: the feed counts the
   questions of an address. One that did not reach the feed answers for none, as he is told to try again. *Fallback:* the feed is asked each time.
