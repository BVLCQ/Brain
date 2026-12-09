# 12 — v2 defects and how v3 fixes them

Scope: defects found while reading v2 at `0399292` for this package, plus those the v2 history and the open issue/PR document. Each row says how it is
known: **read** (code reading, with `file:line`), **measured** (reproduced on the demo or a copy), **reported** (open issue/PR, owner), **reasoning** (inferred,
to be confirmed). The repository was not modified (the brief forbids it); v2 fixes worth doing during the freeze are marked "hotfix candidate".

| # | Severity | Defect | How known | v3 fix |
|---|---|---|---|---|
| 1 | high | **Approvals rest on trust.** `gates.verify_approval` accepts the words `ok`/`aprovo` or the surface strings `tui`/`painel` from any caller; the only refusal is when `BRAIN_AGENT` or `BRAIN_NIGHTLY` is set, and those are set only for headless runs and TUI-launched agents (`runner.py:188,270`, `tui/bridge.py:111`). In the owner's interactive agent session neither is set, so an agent — or text injected into what it reads — can record an approval with `--quote ok` or `--approval painel` | read (`gates.py:11-49`) | approvals only from the owner's browser session, bound to a hash, recorded with the session; no approving MCP tool; optional chat relay is explicit, marked and off by default (Q5) |
| 2 | high | **Presence is an environment variable.** Night and agent restrictions depend on `BRAIN_NIGHTLY`/`BRAIN_AGENT` surviving in the child process; v2 adds deny rules so the headless agent cannot clear them (`runner.py:31`) | read | presence comes from the token of the call (`spec/01` §4) |
| 3 | high | **Install needs a developer.** Homebrew, Command Line Tools, git, mise, Python, a container runtime and a coding agent before the first screen; the owner's manager could not finish | reported (owner); read (`install.sh`, `install-bootstrap.md`) | release with prebuilt gems and a provisioned Ruby; wizard does the rest with live jobs (`spec/09`) |
| 4 | med | **Any additive event type turns v2's health red.** The fold tolerates an unknown type, but `brain validate` exits 4 (`tipo de evento desconhecido`) and `doctor` shows `✗ ledger` | measured (copy of the demo + one `team.enabled` line) | no new type during dual-run; rollback writes a filtered copy (`spec/02` §1.3, `spec/10` §6) |
| 5 | med | **A deliverable lists every file of its project** (`files_for` resolves through `projects_of`), and each document appears twice (artifact and RAW) | reported (v2 UI notes, real vault at 106 files) | `deliverable` on `artifact.added`; one row per document with Original · Resumo |
| 6 | med | **Logic duplicated across languages, kept honest by parity tests**: form engine (`forms.py` ↔ `forms.js`), natural dates (`dates.py` ↔ `forms.js`), source recipes (`extra.js` ↔ `onboarding.html`), navigation labels (`TABS_*` ↔ `navEntries` ↔ page titles), bridge allowlist ↔ JS emissions | read; the tests that police each drift exist | one command registry, server-side forms and dates, one recipe table, one nav definition |
| 7 | med | **Command lines leak into the product**: "CLI" pill, raw console, "Copiar comando", help text naming `FRESH/todo.md` and "ponte CLI" | measured (demo screenshots) | activity drawer in plain language; static check for command strings |
| 8 | med | **Static "retrato" mode looks live**: opened from `file://`, every gesture copies a command instead of acting; owners read it as broken | reported (v2 UI notes) | no static mode in the app; static exports are dated reports |
| 9 | med | **Kanban card titles render in uppercase** (the `.col h2, .col h3` rule reaches card titles) | measured (Tarefas screenshot) | sentence case; uppercase only for section labels |
| 10 | med | **Wiring is dense**: launchd/cron units for nightly, update check, watchdog, idle unload and decider, plus a bridge daemon with a `serve.json` that can go stale after a kill | read (`services/`, `runner.py`, `serve.py`) | one process, one login service, recurring jobs |
| 11 | med | **Unattended agent only for Claude Code** (`NIGHTLY_SAFE_PRESETS = {"claude"}`); Cursor, Codex, Gemini and Antigravity users get no agent step at night | read (`runner.py:44,260-263`) | any agent that can be restricted to Brain's MCP server and the allowed read tools (P0-7) |
| 12 | med | **macOS-only capabilities without a Linux answer**: on-device transcription (macOS 26+), PDFKit fallback, AppleScript tab reuse, Spotlight move-search, launchd | read (`video.py`, `pdf.py`, `swift.py`, `serve.py`, `runner.py`) | keep native where available; Linux: systemd unit, bounded walk for move-search, honest "indisponível aqui" for transcription with an optional local model later |
| 13 | med | **Updates are `git pull --ff-only` on the instance clone** (autostash, ahead/behind detection); the last release fixed false "local improvements" on a lagging clone | read (`upstream.py`), CHANGELOG 2.63.4 | release-based updates with automatic switch-back (`spec/09` §5) |
| 14 | med | **Memory screen loose ends**: key kept when leaving Local, recall ceiling, Base URL | reported (open issue) | test cases of the Memória port |
| 15 | med | **Local decider under launchd**: invalid plist and an invisible `launchctl` error | reported (open PR) | decider managed by the app as a live job with visible errors |
| 16 | med | **Seven owner flows exist only in the TUI** (`where: tui` forms: plan diff, note edit, agent argument, free answer and resume, memory recall, memory mode, provider), so a panel-only user (the manager) cannot do them | read (`forms.py`) | all have web homes (`appendix/E`) |
| 17 | med | **Every read re-folds the whole ledger** (each CLI call builds state; the bridge renders the view model on every GET); cost grows with the ledger | reasoning (not timed) | projection DB with watermark catch-up; budgets measured on a 20,000-event fixture |
| 18 | low | `progTxt` is defined and never called | read (`core.js:105-111`) | not ported |
| 19 | low | filter dropdown leaves `aria-expanded` true after closing by outside click | read (`core.js`, dropdown helper) | ARIA state covered by system tests |
| 20 | low | unknown top-level ledger keys are dropped silently; unknown `data` keys kept verbatim (by design, undocumented) | measured in memory (`core.py:194-195`) | same behaviour, documented and tested |
| 21 | low | the list invariant is one-directional: `mine ⇒ owner = me`, but `waiting`/`watching` owned by the owner are accepted | measured in memory (`core.py:146+`) | kept (v2 behaviour), with a warning in the UI when the owner assigns `waiting` to himself |

## Hotfix candidates for v2 during the freeze

#14 and #15 are in flight upstream. #18 and #19 are trivial. #1 cannot be fixed in v2 without changing the chat approval flow the constitution
describes; the cheapest v2 mitigation is to stop accepting the surface strings `tui`/`painel` from the CLI unless the call comes from the bridge or TUI
process (an internal token), which closes the self-declared surface path while keeping chat relays as they are.

## Post-freeze V2 security & hardening fixes carried to V3 (2026-12-01)

Brain 2 security and UX issues `#213`–`#258` (merged in PRs `#260`, `#262`, `#263` up to `90a776a`, and in open PRs `#259`, `#261`, `#264`, `#265`) are carried into Brain 3's specs and phase tasks:

| V2 issue(s) | Fix / invariant | Where in Brain 3 |
|---|---|---|
| #213, #218, #245 | Only reveal inert files/folders; never execute scripts or arbitrary IDE commands; skip symlinks; never delete unconfirmed paths | [`spec/04`](../../spec/04-ui.md), `P2-10`, `P3-11` |
| #214, #221, #224, #227, #232 | Presence from auth token (never env vars); `permissao` allow-rules only from recorded denials, rejecting shells/interpreters/`Write`/`Edit`/`WebFetch`; `Source`/`Repository` edits require owner | [`spec/01`](../../spec/01-architecture.md), [`spec/07`](../../spec/07-agents-and-pipeline.md), `P1-12`, `P4-01`, `P4-07`, `P4-10` |
| #215, #216 | Unattended/restricted runs never pass vendor bypass flags (`--dangerously-skip-permissions`, `--yolo`, `--full-auto`, `--force`) or inherit unrestricted shell/`WebFetch` | `AGENTS.md`, [`spec/07`](../../spec/07-agents-and-pipeline.md), `P4-11` |
| #217, #222, #223, #241, #248 | Memory setup/provider/`base_url` edits require owner presence; `https` on remote `base_url`; provider switch clears prior key; literal `"ok"` consent verified before persisting; full-mode check verifies active LLM slot key only | `AGENTS.md`, `STYLE.md`, [`spec/05`](../../spec/05-memory.md), `P5-04` |
| #219 | Strict CSP (no inline script) in app; HTML/JSON escaping in offline HTML exports and brief renderer | [`spec/01`](../../spec/01-architecture.md), [`spec/06`](../../spec/06-doors.md), `P2-02`, `P6-03` |
| #220 | `brain_query` enforces read-only SQLite connection (`PRAGMA query_only = ON`), row cap, memory limit and short statement deadline | [`spec/03`](../../spec/03-api-cli-mcp.md), `P4-04` |
| #225 | Feedback uses GitHub App device flow scoped to `BVLCQ/Brain` Issues only (no classic `public_repo` token) | [`spec/06`](../../spec/06-doors.md), `P6-07` |
| #226, #247 | Split/parse `U+2028`, `U+2029`, `U+0085`, `U+000C` safely; parse `watch.toml` `enabled` booleans (`no`/`off`/`disabled`/`false`) strictly | `AGENTS.md`, `STYLE.md`, [`spec/09`](../../spec/09-import-from-v2.md), `P0-03`, `P1-16` |
| #228, #246 | Container env receives only exact `HINDSIGHT_API_*` slot vars (never unrelated tokens); secrets never travel in CLI argv flags | `AGENTS.md`, [ADR-0004](../../adr/0004-secrets-with-rails-encryption.md), [`spec/03`](../../spec/03-api-cli-mcp.md), [`spec/05`](../../spec/05-memory.md), `P4-02`, `P5-01`, `P5-04` |
| #229 | Local decider models/packages pinned by reviewed revision/digest (no floating branch, runtime `pip install` or `trust_remote_code`) | [`spec/05`](../../spec/05-memory.md), `P5-08` |
| #230 | Door and issue approvals bind to full payload (title, body, destination) and digest | [`spec/04`](../../spec/04-ui.md), [`spec/06`](../../spec/06-doors.md), `P3-03`, `P6-07` |
| #231 | `POST /hooks/recall` sanitizes titles/excerpts and wraps them in an untrusted-data envelope | [`spec/05`](../../spec/05-memory.md), `P5-06` |
| #233, #242 | Hooks fail closed on exit 126/127; data gate exempts only the declared demo cast, normalizes NFKC + strips `Cf`, scans 3+ char ledger name parts | `AGENTS.md`, [`workflow.md`](../../engineering/workflow.md), `P0-01` |
| #234 | CLI/terminal readers strip ANSI/ESC control sequences from untrusted text; `agent_text` falls back to plain text on malformed code spans | `AGENTS.md`, `STYLE.md`, [`spec/03`](../../spec/03-api-cli-mcp.md), `P2-05`, `P4-02` |
| #235 | Local backup writes only inside owner-configured backup directory | [`spec/06`](../../spec/06-doors.md), `P6-05` |
| #236 | Release updates verify SHA-256 checksum (and signature when configured) before switching, with automatic rollback | [`spec/08`](../../spec/08-install-and-operations.md), `P7-05` |
| #237 | `Repository#path` validated as an existing git clone/worktree (never `$HOME`, root, data dir) and never writable to unattended agents | [`spec/07`](../../spec/07-agents-and-pipeline.md), `P4-07` |
| #238 | Secrets never logged (`filter_parameters`, 0600 files/logs, one-time session code exchange) | `AGENTS.md`, [`spec/01`](../../spec/01-architecture.md), `P2-02` |
| #239 | Python oracle/importer invocations run `python3 -I` with an explicit working directory | [`spec/09`](../../spec/09-import-from-v2.md), `P0-03`, `P8-01` |
| #240 | Malformed code spans in `Seu dia` fall back to plain text instead of blanking Home | `AGENTS.md`, `STYLE.md`, `P2-05` |
| #243 | Hindsight container/volume ops hold an atomic `File#flock` lock | [`spec/05`](../../spec/05-memory.md), `P5-01`, `P5-09` |
| #244 | Skip symlinks in RAW import, folder drop and memory sync | [`spec/05`](../../spec/05-memory.md), [`spec/09`](../../spec/09-import-from-v2.md), `P1-16`, `P3-11`, `P5-03` |
| #249–#258 | Plain-Portuguese activity drawer, sentence-case cards, Cockpit layout, error-proof Hindsight, WSL2, install log, Health fixes, team-hub separation, M-04 merge | [`decisions.md`](../../product/decisions.md), [`spec/04`](../../spec/04-ui.md), [`spec/05`](../../spec/05-memory.md), [`spec/08`](../../spec/08-install-and-operations.md), [`spec/10`](../../spec/10-team-hub-client.md) |

## Brain 2 2.65.1 – 2.69.2 carried to V3 (PRs `#266`–`#275`, 2026-12-02 to 2026-12-08)

Merged after the oracle pin `90a776a`; the oracle now pins `cedf8dd` (Q-08). 2.67.0, 2.68.0 and 2.69.0 are features,
merged before the freeze was reconfirmed (A-04). Read from the CHANGELOG and the code at `cedf8dd`.

| Brain 2 | What changed | Brain 3 |
|---|---|---|
| 2.65.1 (`#266`) | The app icon finds the open tab by process ID, skipping an agent's headless Chrome | [`spec/08`](../../spec/08-install-and-operations.md) §3, `P7-03` |
| 2.66.0 (`#267`) | The unattended agent may write anywhere in the vault except the ledger; shell readers for long single-line transcripts | designed out: the agent writes only through MCP (`artifact_write`), with no shell or file edits (F-08). `P4-06` keeps `extract_text` paginated so long one-line originals read in slices |
| 2.66.1 (`#268`) | A deny rule in the project's `.claude/settings.json` reached headless runs and beat their allowances | [`spec/07`](../../spec/07-agents-and-pipeline.md) §5 (where the agent runs), `P4-11`, agents matrix |
| 2.66.2 (`#269`) | `./brain` runs outside Claude Code's sandbox; the nightly agent step fails when it read no source | [`spec/07`](../../spec/07-agents-and-pipeline.md) §5 (the step reports what it read), `P4-11`, `P7-06` |
| 2.67.0 (`#270`) | Closing in Drive: `[Done] ` rename for delivered, trash for dropped, the owner's ok per opportunity, interactive only; event types `doc.close_approved`, `doc.closed` | J-08; [`spec/06`](../../spec/06-doors.md) §7; [`A-event-types.md`](A-event-types.md) rows 66–67; `P1-16`, `P6-06` |
| 2.67.1 (`#271`) | `:-:` separators read back as data; the door creates its own sources in any presence; one ID in "Relacionado"; rename after a title change; no duplicate one-pager | [`spec/06`](../../spec/06-doors.md) §7, [`spec/07`](../../spec/07-agents-and-pipeline.md) §7, `P6-06` |
| 2.68.0 (`#272`) | `[runner].claude_config_dir`: a separate Claude login for Brain's runs (the doctor names the folder in use and the login hint) | ported as an optional field of an agent registration: the agent's own config folder (`CLAUDE_CONFIG_DIR` for Claude Code), used by every run Brain starts for that agent and by its probe; empty means the agent's default account. `P4-08`, `P4-11` |
| 2.69.0 (`#273`) | One-pager "Evolução da solução" from the ledger; the doc title follows Brain; `upgrade` for docs on the older layout | [`spec/06`](../../spec/06-doors.md) §7, `P6-06`, `P8-02` (imported one-pagers are upgraded, not rewritten) |
| 2.69.1 (`#274`) | `ID: Título` inside Evolução; `upgrade` records the links it wrote | [`spec/06`](../../spec/06-doors.md) §7, `P6-06` |
| 2.69.2 (`#275`) | Cursor gets `--trust` (accepts the folder; not a bypass); `--force` stays out | agents matrix; `P4-08`. Cursor stays interactive-only in Brain 3 |
