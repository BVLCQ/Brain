# 0002 — The JSON API is the command layer; the CLI and MCP are its clients

**Status:** accepted (interpretation of F-01, F-02 and F-03).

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

