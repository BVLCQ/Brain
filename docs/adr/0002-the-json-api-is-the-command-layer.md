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
