# P0-06: MCP, CLI and the Agents Matrix

Date: 2026-12-01  
Host: macOS 27.2.1 (arm64), Ruby 4.0.10, Rails 8.1.4.1, `mcp` gem `1.12.0`  
Scope: prove [ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md) (HTML, JSON, CLI and MCP dispatching to the same controller action), measure dispatch overhead, and verify live agent registration, interactive tool calls, unattended restricted mode (F-08), prompt-submit recall hooks (H-05), and session resume (L-11).

---

## 1. Shared command layer & MCP transport (ADR-0002)

### Implementation verified

- **Controller:** `CommandProbesController` (`GET /command_probes`, `POST /command_probes`) answers both HTML (`app/views/command_probes/index.html.erb`) and JSON (`{ ok, data, summary }` / `{ ok: false, error: { code, message } }`), with Bearer authentication (`Brain::BearerAuth`) and write-scope enforcement (`forbidden_presence` on read-only tokens).
- **MCP endpoint (`/mcp`):** `BrainMcp::Endpoint` mounts the official `mcp` gem (`1.12.0`) via `MCP::Server::Transports::StreamableHTTPTransport` with:
  - `stateless: true` (no `Mcp-Session-Id` header issued; survives restarts cleanly);
  - `enable_json_response: true` (direct JSON-RPC responses for stateless requests);
  - `dns_rebinding_protection: true` (rejects non-loopback `Host` and non-loopback `Origin` with `403 Forbidden`);
  - `serve_subscriptions_listen: false`;
  - `token_verifier: Brain::BearerAuth.verifier` (missing or invalid Bearer tokens return `401 Unauthorized`).
- **Internal Rack dispatch (`BrainMcp::InternalDispatch`):** both `brain_probe_list` (`readOnlyHint: true`) and `brain_probe_create` (`readOnlyHint: false`) invoke `Rails.application.routes.call(env)` directly in-process with `HTTP_AUTHORIZATION: Bearer <token>` and `HTTP_X_BRAIN_VIA: mcp`. No extra HTTP hop; controller `before_action` scope checks and validation run identically for JSON API, CLI and MCP.
- **Stdlib-only CLI (`bin/brain`):** runs under `ruby --disable-gems` without loading Rails or Bundler. Implements `probe list`, `probe create`, `--md`, `--quiet`, ANSI/ESC stripping on terminal output, semantic exit codes (`0/1/2/3/4`), and `brain mcp` (newline-delimited JSON-RPC over stdio bridged to `POST /mcp`, preserving `MCP-Protocol-Version` after `initialize`).

### Measured dispatch overhead

Measured on Apple Silicon (`bin/rails runner`, 20 warmup iterations before sampling, `CommandProbeStore` in-memory):

| Path | Samples | p50 | p95 | p99 | Mean | Delta vs direct |
|---|---:|---:|---:|---:|---:|---:|
| Direct Rack -> `CommandProbesController#index` | 200 | 0.966 ms | 2.343 ms | 3.632 ms | 1.156 ms | baseline |
| `/mcp` -> `ProbeListTool` -> `InternalDispatch` | 200 | 1.329 ms | 2.713 ms | 3.321 ms | 1.561 ms | **+0.405 ms** |
| Direct Rack -> `CommandProbesController#create` | 100 | 1.405 ms | 3.110 ms | 3.610 ms | 1.624 ms | baseline |
| `/mcp` -> `ProbeCreateTool` -> `InternalDispatch` | 100 | 1.524 ms | 2.803 ms | 3.356 ms | 1.740 ms | **+0.117 ms** |
| Loopback HTTP `GET /command_probes.json` (Puma) | 100 | 4.581 ms | 7.490 ms | 11.018 ms | 5.050 ms | baseline |
| Loopback HTTP `POST /mcp` (`brain_probe_list`) | 100 | 5.644 ms | 8.138 ms | 11.659 ms | 6.040 ms | **+0.990 ms** |
| Cold CLI `ruby --disable-gems bin/brain probe list` | 15 | 55.161 ms | 62.449 ms | 64.943 ms | 56.013 ms | process spawn |

**Takeaway:** Internal Rack dispatch adds **~0.1–0.4 ms** in-process (~1.0 ms end-to-end over loopback HTTP) over calling the controller directly, well within interactive and unattended budgets. Cold stdlib CLI invocation stays at **~55 ms** p50 with zero Rails boot cost.

---

## 2. Agents matrix

All live probes ran against an ephemeral Rails server on `http://127.0.0.1:3106` using two scoped tokens (write token and read-only token) and isolated scratch configs.

| Agent | Version / Status on host | HTTP `/mcp` registration | Stdio `bin/brain mcp` registration | Interactive call | Unattended restricted (F-08) | Prompt-submit recall hook (H-05) | Session resume (L-11) |
|---|---|---|---|---|---|---|---|
| **Claude Code** | `2.1.292` (live-tested) | ✓ | ✓ | ✓ (HTTP read+write `PROBE-0005`, stdio read) | **✓** (hard-enforced, proven live) | **✓** (`UserPromptSubmit`, proven live) | **✓** (`--resume <id>`, proven live) |
| **Hermes Agent** | `v0.23.5` (live-tested) | ✓ | ✓ | ✓ (HTTP read+write `PROBE-0006`, stdio read) | **✓** (`mcp-<server>` toolset + `tools.include`, proven live) | **✓** (`pre_llm_call` shell/plugin hook, proven live) | **✓** (`--resume <id>` / `SessionDB`, proven live) |
| **Cursor Agent CLI** | `2026.11.22-e9042b2` (installed; MCP live-tested, inference quota exhausted) | ✓ (`agent mcp list-tools`) | ✓ (`agent mcp list-tools`) | ✗ (not completed live: account weekly usage limit reached) | **✗** (see blockers below) | ✓ (documented: `beforeSubmitPrompt` in `.cursor/hooks.json`; not live-tested due to quota) | ✓ (documented: `--resume <chatId>` / `create-chat`; not live-tested due to quota) |
| **Codex CLI** | Not installed on host (documented from official OpenAI docs) | ✓ (`config.toml` `url` + `bearer_token_env_var`) | ✓ (`config.toml` `command` + `args`) | ✗ (not installed on host) | **✗** (see blockers below) | ✓ (`UserPromptSubmit` in `hooks.json` / `config.toml`; not live-tested) | ✓ (`codex resume` / `codex exec resume`; not live-tested) |

> **Done-when check:** Two agents (**Claude Code** and **Hermes Agent**) are live **✓** across HTTP `/mcp`, stdio `bin/brain mcp`, interactive read/write calls, unattended restricted mode, prompt-submit recall hooks, and session resume.

---

## 3. Per-agent details, exact flags and proof

### 3.1 Claude Code (`claude` 2.1.292) — **Tier 1 (interactive + unattended)**

- **HTTP registration (`--mcp-config` or `~/.claude.json`):**
  ```json
  {
    "mcpServers": {
      "brain": {
        "type": "http",
        "url": "http://127.0.0.1:8790/mcp",
        "headers": { "Authorization": "Bearer <token>" }
      }
    }
  }
  ```
- **Stdio registration (`bin/brain mcp`):**
  ```json
  {
    "mcpServers": {
      "brain": {
        "type": "stdio",
        "command": "brain",
        "args": ["mcp"],
        "env": { "BRAIN_URL": "http://127.0.0.1:8790", "BRAIN_TOKEN": "<token>" }
      }
    }
  }
  ```
- **Unattended restricted mode (✓ — MCP only, no shell, no file edits):**
  ```bash
  claude -p "<prompt>" \
    --output-format json \
    --strict-mcp-config --mcp-config /path/to/brain-mcp.json \
    --tools "" \
    --allowedTools "mcp__brain__brain_probe_list" \
    --permission-mode dontAsk \
    --no-session-persistence
  ```
  - **Live proof:** `brain_probe_list` succeeded; `brain_probe_create` was denied (`permission_denials` recorded `mcp__brain_probe__brain_probe_create`); shell and file tools were absent (`ESCAPE_FILE_ABSENT=true`). Zero bypass flags (`--dangerously-skip-permissions` is never passed).
- **Unattended restricted mode with scoped `brain` CLI (✓):**
  ```bash
  claude -p "<prompt>" \
    --output-format json \
    --strict-mcp-config --mcp-config /path/to/brain-mcp.json \
    --tools "Bash" \
    --allowedTools "Bash(/path/to/bin/brain *)" \
    --permission-mode dontAsk \
    --no-session-persistence
  ```
  - **Live proof:** `bin/brain probe list` executed and returned the live JSON payload; `touch claude-escape2.txt` was blocked in `permission_denials` (`ESCAPE_FILE2_ABSENT=true`).
- **Prompt-submit recall hook (✓):** `--settings` (or `~/.claude/settings.json`) `hooks.UserPromptSubmit` command hook writing plain text to stdout. Live proof: injected `RECALL_CONTEXT: marcador=FORNO_7741`, model returned `FORNO_7741`.
- **Session resume (✓):** `--output-format json` returns `session_id`; subsequent `claude -p ... --resume <session_id>` resumed turn 1 and recalled `FORNADA-AZUL-42`.

### 3.2 Hermes Agent (`hermes` v0.23.5) — **Tier 1 (interactive + unattended)**

- **HTTP registration (`$HERMES_HOME/config.yaml`):**
  ```yaml
  mcp_servers:
    brain:
      url: "http://127.0.0.1:8790/mcp"
      headers:
        Authorization: "Bearer <token>"
  ```
  Verified with `hermes mcp test brain_probe_http` (`Connected (513ms)`, 2 tools discovered) and live read+write tool execution (`PROBE-0006` created on server).
- **Stdio registration (`$HERMES_HOME/config.yaml`):**
  ```yaml
  mcp_servers:
    brain:
      command: "brain"
      args: ["mcp"]
      env:
        BRAIN_URL: "http://127.0.0.1:8790"
        BRAIN_TOKEN: "<token>"
  ```
  Verified with `hermes mcp test brain_probe_stdio` (`Connected (649ms)`, 2 tools discovered) and live read tool execution.
- **Unattended restricted mode (✓ — MCP allowlist only, zero shell/file tools):**
  - Configure a dedicated MCP entry with `tools.include` allowlist (and `resources: false`, `prompts: false`):
    ```yaml
    mcp_servers:
      brain_ro:
        url: "http://127.0.0.1:8790/mcp"
        headers:
          Authorization: "Bearer <read-only-token>"
        tools:
          include: [brain_probe_list]
          resources: false
          prompts: false
    ```
  - Run with toolset allowlist restricted exclusively to `mcp-<server>` (CLI flag `-t mcp-brain_ro` / `--enabled-toolsets mcp-brain_ro`, plus `--ignore-rules` and `--oneshot -Q`):
    ```bash
    hermes chat -Q --oneshot --ignore-rules -t mcp-brain_ro -q "<prompt>"
    ```
  - **Live proof:** `resolve_toolset('mcp-brain_probe_ro')` exposed only `['mcp__brain_probe_ro__brain_probe_list']`. Calling `brain_probe_list` succeeded; `brain_probe_create`, shell, and file tools were not registered at all (`ESCAPE_FILE_ABSENT=True`).
  - **Caveat for Brain 3 runner:** Hermes uses a single multiplexed host gateway per profile (`hermes chat` attaches to it), and shell hooks require explicit consent (`--accept-hooks` / `HERMES_ACCEPT_HOOKS=1`). For restricted CLI invocations (`bin/brain`), pair `terminal` with a `fail_closed: true` `pre_tool_call` shell hook that permits only `bin/brain` commands, or prefer MCP-only (`-t mcp-brain_ro`) so no shell tool is loaded at all.
- **Prompt-submit recall hook (✓):** `hooks.pre_llm_call` in `config.yaml` (or a plugin declaring `provides_hooks: [pre_llm_call]`) returning JSON `{"context": "..."}` on stdout. Appended to the user message without mutating the system prompt cache. Live proof: injected `RECALL_CONTEXT: marcador=FORNO_9931`, model returned `FORNO_9931`.
- **Session resume (✓):** `hermes chat --resume <session_id>` (backed by SQLite session persistence). Live proof: persisted 2 messages in session `20261201_234718_2df272`, turn 2 recalled `FARINHA-DOURADA-58`.

### 3.3 Cursor Agent CLI (`agent` 2026.11.22-e9042b2) — **Interactive MCP ✓, Unattended restricted ✗**

- **HTTP & stdio registration:** Project `.cursor/mcp.json` or `~/.cursor/mcp.json` supports both HTTP (`url` + `headers`) and stdio (`command` + `args` + `env`).
  - **Live proof (no inference required):** `agent mcp list-tools brain_probe` (HTTP) and `agent mcp list-tools brain_probe_stdio` (`bin/brain mcp`) both connected to `http://127.0.0.1:3106/mcp` and enumerated `brain_probe_list ()` and `brain_probe_create (title, note)`.
- **Interactive call:** Not completed live during this spike because the host account hit Cursor's weekly usage quota (`ActionRequiredError: Weekly usage limit reached`). Re-verify once quota resets if Cursor is enabled by the owner.
- **Unattended restricted mode (✗ — unsafe for Brain 3 unattended runs):**
  1. **No `--strict-mcp-config` isolation:** Even when pointing at an isolated `--workspace` and setting `CURSOR_CONFIG_DIR` to a blank directory, `agent mcp list` still loaded every server from the user's global `~/.cursor/mcp.json`.
  2. **Headless `-p` enables write + shell by default:** `agent --help` documents `-p, --print` as *"Has access to all tools, including write and shell"*, and there is no CLI flag to remove built-in tools (unlike Claude's `--tools ""` or Hermes's `-t mcp-<server>`). Deny rules in `.cursor/cli.json` are a denylist (fail-open for new/unlisted tools) rather than an allowlist, and `--force`/`--yolo` is forbidden by Brain's security rules.
  - **Decision:** Cursor stays **interactive-only** (`unattended_capable: false`). Brain 3 will not dispatch unattended syncs or door runs to Cursor until Cursor ships an enforced tool allowlist and strict MCP isolation.
- **Prompt-submit hook & session resume:** Cursor documents `beforeSubmitPrompt` in `.cursor/hooks.json` and `--resume <chatId>` / `agent create-chat` in `agent --help`; not live-tested due to quota exhaustion.

### 3.4 Codex CLI (`codex`) — **Not installed on host (Unattended ✗ until proven)**

- **Status:** `codex` binary is not installed on this host, so none of the capabilities were live-tested.
- **Registration (from OpenAI Codex docs):** Supports both streamable HTTP (`[mcp_servers.brain]` with `url` + `bearer_token_env_var` or `codex mcp add brain --url ... --bearer-token-env-var BRAIN_TOKEN`) and stdio (`command` + `args` + `env`) in `~/.codex/config.toml`, plus per-server `enabled_tools` / `disabled_tools` allow/deny lists.
- **Prompt-submit hook & session resume (from docs):** `UserPromptSubmit` hook in `hooks.json` / `config.toml` (stdout plain text or `hookSpecificOutput.additionalContext`), and `codex resume` / `codex exec resume`.
- **Unattended restricted mode (✗ — unverified & architectural gap):**
  - `codex exec --sandbox read-only` blocks filesystem writes, but still exposes built-in shell execution (read-only commands) and OpenAI's sandbox documentation notes that stdio MCP server commands run outside the sandbox. There is no verified flag in our tests that strips built-in shell/file tools down to MCP-only.
  - **Decision:** Keep Codex as **interactive-only** (`unattended_capable: false`) until installed and live-tested against the same no-shell / no-file-edit escape probe.

---

## 4. Implications for Brain 3 (Phases 3–6)

1. **ADR-0002 is confirmed:** Mounting `mcp` `1.12.0` (`StreamableHTTPTransport`, stateless + JSON responses + DNS rebinding protection + Bearer verifier) in Rails and dispatching internally via `Rails.application.routes.call(env)` adds `< 0.5 ms` in-process and enforces one controller/auth/validation path across HTML, JSON, CLI and MCP.
2. **Two verified unattended engines:** Both **Claude Code** (`--strict-mcp-config --tools "" --allowedTools ... --permission-mode dontAsk`) and **Hermes Agent** (`-t mcp-<server>` with `tools.include` allowlist) pass the strict F-08 unattended escape test with zero bypass flags. Claude Code also proved scoped `Bash(bin/brain *)` allowlisting.
3. **Strict separation for Cursor & Codex:** Because Cursor loads global `~/.cursor/mcp.json` even with `CURSOR_CONFIG_DIR` and lacks a built-in tool strip flag, and Codex is not live-verified for no-shell restriction, Brain 3's `AgentAdapter` registry should default `unattended_capable: true` only for Claude Code and Hermes Agent.

## Addendum 2026-12-09: lessons from Brain 2 2.66.1 and 2.69.2 (not yet verified in Brain 3)

- **Project settings leak into headless runs.** Claude Code merges the `.claude/settings.json` of its working
  directory into a `-p` run, and a deny rule there beats the run's allowances (Brain 2 2.66.1, proven there with a
  real `claude` probe). Brain 3 starts restricted runs from a directory it controls and records the effective
  permissions probed in that directory (`spec/07` §5, `P4-11`).
- **Cursor `--trust` is not a bypass.** Headless Cursor stops at "do you trust this directory?" without `--trust`
  (or `--force`). `--trust` only accepts the folder Brain chose; `--force` runs every command and stays forbidden
  (Brain 2 2.69.2). Cursor stays interactive-only here; if Brain ever starts Cursor itself, it passes `--trust` and
  never `--force` (`P4-08`).

