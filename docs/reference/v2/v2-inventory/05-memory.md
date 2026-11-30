> **Status: stub — scope only; `spec/05-memory.md` carries what was verified.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# Brain v2 inventory — slice 05: memory (Hindsight, providers, recall, harness, MCP server, decider)

Source: clean clone `sbf` at commit `0399292` (Brain v2.63.4). All `file:line` references are relative to that clone.
Paths such as `brainlib/memory.py:607` mean line 607 of that file. "Probe" = a script run from the slice scratch dir
against an in-memory import or a fictional `brain demo` instance; no server, no network, no private instance was touched.
Hindsight server behaviour (what the server does with a payload) is **unverified** everywhere below — only the client side
(what v2 sends and how it reads the answer) was read and, where stated, exercised with a fake client.

## 1. Scope read

| File | Lines | Read in full? | Notes |
|---|---:|---|---|
| `brainlib/memory.py` | 1276 | yes | Hindsight client, corpus, sync/rebuild, status, cost, mental models, supersedes, recall, CLI |
| `brainlib/providers.py` | 1388 | yes | provider registry (4 slots), `.env` wiring, effort, follow-latest, auth state, CLI |
| `brainlib/recall_rank.py` | 468 | yes | client-side rerank: decay, provenance, contradictions, line format |
| `brainlib/route.py` | 245 | yes | deterministic question router + ledger leg |
| `brainlib/dossier.py` | 261 | yes | deterministic dossier |
| `brainlib/memory_eval.py` | 158 | yes | gold-set eval |
| `brainlib/models_catalog.py` | 366 | yes | live model catalogue, lines, effort levels |
| `brainlib/harness.py` | 451 | yes | MCP registration per coding agent, detect/status |
| `brainlib/mcp_server.py` | 292 | yes | stdio JSON-RPC read-only MCP server (14 tools) |
| `brainlib/decider.py` | 383 | yes | local decision-model service installer |
| `services/compose.yaml` | 75 | yes | Hindsight container, digest pin |
| `services/compose.full.yaml` | 27 | yes | `full` override |
| `services/decider-serve.sh` | 6 | yes | |
| `services/decider.service` | 10 | yes | systemd template (unused by code, see D-22) |
| `services/decider_serve.py` | 24 | yes | |
| `services/idle_unload.py` | 312 | yes | LM Studio idle unloader + decider idle stop |
| `services/watchdog.sh` | 19 | yes | |
| `services/com.segundo-cerebro.decider.plist` | 31 | yes | malformed XML, see D-01 |
| `services/com.segundo-cerebro.idle.plist` | 35 | yes | |
| `services/com.segundo-cerebro.updatecheck.plist` | 40 | yes | belongs functionally to the update slice; listed only |
| `services/com.segundo-cerebro.watchdog.plist` | 29 | yes | |
| `services/hooks/recall_context.py` | 223 | yes | Claude Code `UserPromptSubmit` hook |
| `guides/memory.md` | 564 | yes | |
| `guides/mcp.md` | 33 | yes | |
| `guides/plans/memory-setups.md` | 965 | yes | all 11 owner decisions transcribed in §3.1 |
| `guides/plans/state-of-memory.md` | 1042 | skim only (headings + lines 1-40) | header marks it `SUPERSEDED (2026-11-07)` by `memory-setups.md` (`guides/plans/state-of-memory.md:3`) |
| `AGENTS.md` | 487 | yes | constitution; memory sections at `AGENTS.md:376-390`, `:394-399` |

Read outside the slice, only as far as needed to pin behaviour (not owned here): `brainlib/config.py:40-82,160-222`
(`[memory]` defaults, instance paths, `.env` loader), `brainlib/perms.py:109-180` (recall-hook entry in
`.claude/settings.local.json`), `brainlib/cli.py:900-957` (`route`, `harness`, `mcp` dispatch), `brainlib/gates.py:37-62`
(approval), `brainlib/util.py` (sha, fold, atomic write), `brainlib/runner.py:331-340` (nightly memory step),
`.gitignore`. Not read: `brainlib/setup.py` (`configure_memory`, `run_llm_auth`, `compose_up`, `set_env`),
`brainlib/services.py` (`ensure`, `sync_server`), `brainlib/doctor.py`, `brainlib/index.py` — every statement about
them below is marked **unverified** or cites the guide.

<!-- CONTINUE -->
