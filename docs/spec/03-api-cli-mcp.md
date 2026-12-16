# 03 — The command layer: JSON API, CLI and MCP

One command layer with three faces (F-01). The design and its reasons are in
[ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md). This file is the contract.

## 1. Commands are resource actions

- Every state change is a REST action on a resource. A verb that is not CRUD becomes a resource, following
  [`STYLE.md`](../../STYLE.md). For example `POST /tasks/:code/closure`, `DELETE /tasks/:code/closure` (reopen),
  `POST /tasks/:code/drop`, `POST /proposals/:code/acceptance`.
- Every action answers `format.html` (the UI) and `format.json` (the CLI, MCP and tests). The two formats share the
  same strong params, the same presence and gate checks, and the same model call.
- A command name is `<area>.<verb>` (`tasks.close`, `planning.goals.create`, `memory.recall`). It is declared once,
  next to the controller action, with:
  - a one-line summary (from the locale);
  - the params' JSON Schema, generated from the permitted params plus a small type map;
  - the presence classes allowed ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md));
  - the gate kind (`none`, `confirm`, `exact_payload`, `structural`, `reason`, `typed_consent`);
  - the inverse command (for undo), or `irreversible: "<reason>"`;
  - its owner: `core`, or the extension that registered it ([`11`](11-extensions.md) §3);
  - an example.
- `GET /commands.json` returns the full catalog: name, method, path, schema, presence, gate, inverse, summary and
  example. It is the single source for the CLI, the MCP `describe` action and the agent skill.

## 2. JSON shapes

Success:

```json
{ "ok": true,
  "data": { "code": "TASK-0147", "title": "Conferir o forno", "status": "aberta", "list": "mine",
            "due_on": "2026-12-02", "due_suggested": true, "url": "http://127.0.0.1:8790/tarefas/TASK-0147" },
  "summary": "Tarefa TASK-0147 aberta: Conferir o forno (prazo sugerido 02/12).",
  "breadcrumbs": [ { "command": "tasks.close", "hint": "brain tasks close TASK-0147 --how \"…\"" } ],
  "warnings": [ "parecida com TASK-0102 (0,42) — confira se não é a mesma" ] }
```

Error. HTTP status 4xx, and the CLI exit code follows `error.code`:

```json
{ "ok": false,
  "error": { "code": "gate_required", "message": "Mudar a estrutura do plano precisa da sua aprovação.",
             "review_url": "http://127.0.0.1:8790/revisao/PROP-0031" } }
```

| `code` | HTTP | Meaning | Extra fields | CLI exit |
|---|---|---|---|---|
| `usage` | 400 | malformed input, or a derived field sent as input | `field` | 1 |
| `ambiguous` | 409 | several people or records match; ask the owner | `candidates` | 2 |
| `duplicate_suspected` | 409 | a similar open task exists | `candidates`; resend with `not_duplicate_of` after judging | 2 |
| `not_found` | 404 | "não consta" | — | 3 |
| `validation` | 422 | the model refused, with Brain 2's PT-BR message | `field` | 4 |
| `forbidden_presence` | 403 | this token may not do this (for example Auto-sync relaying an approval) | — | 4 |
| `gate_required` | 403 | needs the owner, or an agent relaying the owner with `quote` | `review_url`, `review_code` | 4 |
| `door_closed` | 403 | the door is off or the destination is not allowed | — | 4 |

Messages are PT-BR and come from the locale. Brain 2's texts are kept unless they mention a command line (L-07).

## 3. Authentication and presence

- **Owner** uses the session cookie ([`01`](01-architecture.md) §8).
- **Agent and CLI** use `Authorization: Bearer <token>`, on the JSON face only. An action that has not opened itself
  to agents is the owner's, and refuses any token before it reads anything: a read with `forbidden_presence`, and a
  write with the CSRF check's 422, which runs first ([`01`](01-architecture.md) §8). That 422 is Rails's own body
  (`{"status":422,"error":"Unprocessable Content"}` on the JSON face in production, where detailed exceptions are
  off; development shows its debug page), outside the `{ok:false,error}` envelope: it has no `ok` and no
  `error.code`. `validation` answers 422 too, so a client tells them apart by the envelope, never by the status.
  - Tokens are minted per harness on Configurações › Agentes › Conectar, or with `brain auth login`. That command
    opens the browser, the owner clicks "Autorizar", and the token comes back over a loopback redirect.
  - The scopes are `read` (default), `write` (opt-in per connection, F-03) and `relay` (may relay owner acts and
    approvals with `quote`, D-06; on by default for the owner's own harnesses, and the owner can turn it off).
- **Auto-sync** gets a token per run, with presence `unattended`, which expires when the run ends.
- **Relaying the owner** (D-06, D-07). A class-3 or class-4 command called with a `relay` token must carry
  `quote` (the owner's words, verbatim). The approval records `via: cli | mcp` and the quote. Without a quote it
  answers `gate_required`. An `unattended` token always gets `forbidden_presence`.

## 4. The CLI (`brain`)

- It is a Ruby script that ships with the app (`bin/brain`, linked onto `PATH` by the installer). It uses only the
  standard library, so it starts fast without loading Rails.
- It reads the server URL and token from `~/.config/brain/cli.json` (0600). `--url` and `--token` override them for
  development.
- `brain <area> <verb> [args] [--flags]` maps one to one to the catalog. For example
  `brain tasks open "Conferir o forno" --due amanhã`, `brain tasks close TASK-0147 --how "orçamento enviado"`,
  `brain planning goals create … --quote "ok"`.
- Output is JSON by default, in the envelope of §2. `--md` prints a human view. `--quiet` prints `data` only.
- Discovery:
  - `brain commands --json` prints the catalog;
  - `brain <area> --help --agent` prints a compact, agent-oriented description with examples;
  - `brain --version`.
- Extras:
  - `brain mcp` is a stdio MCP bridge, for agents that do not speak HTTP;
  - `brain skill install [--agent claude|codex|cursor|hermes]` writes the agent skill (F-07);
  - `brain open` is what the app icon runs ([`08`](08-install-and-operations.md) §3);
  - `brain health --json` returns the Health checks (B-07).
- The CLI never prints a secret and never accepts secrets as CLI flags (`--key`, etc.). `brain settings credentials set <name>` reads the value from stdin or a 0600 file.
- Before printing untrusted text (briefs, notes, logs, file snippets) in `--md` or terminal views, the CLI strips ANSI/ESC control sequences while keeping tabs, newlines and UTF-8 text.

## 5. MCP

- **Endpoint:** `/mcp`, the `mcp` gem with Streamable HTTP, stateless. Host and Origin are checked, and a bearer
  token is required. The stdio bridge is `brain mcp`.
- **Server name:** `brain`, or `brain3` while Brain 2 is still installed (B-10). The `instructions` text is the
  short contract: cite source and provenance; "não consta" is valid; never invent; facts need `prov` and `source`;
  doors and structure need the owner.
- **Tools are grouped by area** (F-03). Each tool takes `{action, params}`, and `action: "describe"` returns the
  actions with their schemas from the catalog. A tool call is dispatched as an internal Rack request to the same
  controller action, using the caller's token ([ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md)).

| Tool | Actions (examples) |
|---|---|
| `brain_tasks` | `list`, `show`, `open`, `update`, `close`, `reopen`, `drop`, `park`, `confirm_due`, `dupes`, `merge`, `not_duplicate` |
| `brain_records` | decisions (`add`, `supersede`), wins (`record`), narratives (`write_brief`, `write_week`) |
| `brain_people` | `resolve`, `add`, `update`, `alias`, `merge` |
| `brain_planning` | `tree`, `goal_*`, `project_*`, `deliverable_set`, `progress_declare`, `export_goal` |
| `brain_portfolio` | `areas_*`, `processes_*`, `opportunities_*`, `score`, `promote`, `rubric`, `doc_link` |
| `brain_review` | `queue`, `ask`, `reply`, `applied`, `propose`, `accept` (relay), `reject` (relay) |
| `brain_inbox` | `list` (originals without artifact), `snapshot_save`, `archive`, `extract_text` (in slices: offset and limit), `artifact_write` |
| `brain_sources` | `list` (what to read, windows, allowed tools), `report` (pulled or failed), `repos_fetch` |
| `brain_memory` | `recall`, `reflect`, `dossier`, `status`; /ask sessions (P-08): `ask` (a new question, or one that continues a conversation by its id), `conversations_list`, `conversation_rename`, `conversation_delete`. Rename and delete are the owner's: an agent may only continue a conversation (P-15) |
| `brain_doors` | `focus_plan`, `focus_apply`, `export`, `backup`, `opportunity_folder_sync` |
| `brain_settings` | `show`, `update` (B-12), `credentials_set` (write-only) |
| `brain_health` | `checks`, `fix` (safe fixes) |

- **Extensions add tool groups** (`brain_<extension>`), prompts and resources through their extension points. A group
  is listed only while its extension is on. `brain_portfolio` is served by the `processes` and `opportunities`
  extensions, and each door's actions in `brain_doors` come from the extension that owns the door.
- **Brain 2's read tools keep their names and output shapes (F-05):** `brain_overview`, `brain_search`,
  `brain_project`, `brain_person`, `brain_decisions`, `brain_actions`, `brain_timeline`, `brain_wins`,
  `portfolio_overview`, `process`, `opportunity`, `opportunities`, `brain_read`, `brain_query`. They are read-only
  tools over the same query endpoints. `brain_query` runs over a read-only SQLite connection (`readonly: true` / `PRAGMA query_only = ON`) with a row cap,
  a memory limit and a short statement execution deadline (so a runaway or recursive `SELECT` fails cleanly instead of
  hanging `/mcp` or the CLI), over views that keep Brain 2's table names where they can.
- **Read-only by default.** A connection without the `write` scope sees read actions only.
- **Prompts** are the skills (F-07). Each Brain 2 skill (`dump`, `update`, `brief`, `week`, `ask`, `recap`,
  `person`, `project`, `goal`, `todo`, `done`, `process`, `opportunity`, `map`, `timeline`, `slack`, `gmail`,
  `drive`, `calendar`, `connect`, `focus`, `share`, `publish`, …; no `feedback` since P-07) is one Markdown file in
  `app/mcp/prompts/`. Each is rewritten to name tool actions instead of `./brain`. `outbox` is dropped (J-02).
  `init`, `setup`, `backup` and `upgrade` become one-line pointers to their screens. The same files feed
  `brain skill install`.
- **Resources:**
  - `brain://contract` (the short constitution);
  - `brain://templates/extraction/{reuniao,documento,nota,conector}`;
  - `brain://rubric/ice`;

## 6. Live updates from agents (E-13)

A write through the API, the CLI or MCP runs the same model method as the UI. The `after_commit` broadcasts update
the owner's open pages through Turbo Streams, and the activity drawer shows "agente abriu TASK-0147" as it happens.

## 7. Tests (M-02)

- **Catalog parity.** Every command has a route, an HTML control (or `ui: false` with a reason), a JSON success on
  demo fixtures, a CLI resolution (`--dry-run`) and an MCP `describe` entry with the same schema.
- **Contract snapshots.** The JSON Schemas of the catalog are snapshotted, so a change shows up in the diff.
- **Presence table.** Every command × presence (`owner`, `agent` without `relay`, `agent` with `relay` and `quote`,
  `unattended`) gives the allowed or refused result its class says. Its rows for the extension actor (an extension
  acting for itself under each presence, [`11`](11-extensions.md) §5.4) are in
  `test/lib/brain/extensions/identity_test.rb`.
- **Error shapes.** Every error code is produced by at least one request test.
- **Read tools.** Their outputs on the demo match Brain 2's MCP outputs for the same demo data, except where
  allowed differences are listed with a reason.
- **Extensions.** These suites run with every official extension on, and with each one off ([`11`](11-extensions.md)
  §11).
