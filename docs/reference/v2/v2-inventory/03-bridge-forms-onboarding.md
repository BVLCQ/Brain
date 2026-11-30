> **Status: partial — sections 1 and 2.1–2.9 are written (bridge, routes, guards, allowlist, inbox upload and move-search, agent jobs, update flow, opener, launcher); the forms engine, the onboarding wizard and sections 3–7 are missing (see `appendix/E-forms-map.md`, `appendix/v2-dumps/forms.md`, `spec/09` §4).** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# Brain v2 inventory — slice 03: bridge, forms engine, onboarding wizard, launcher

Source: clean clone `…/v3work/sbf` at commit 0399292 (Brain 2.63.4). All `file:line` references are relative to that
clone. Product strings are quoted verbatim in Portuguese; prose is English. Anything not checked against the source or a
probe is marked **unverified**.

## 1. Scope read

| File | Lines | Bytes | Read in full? |
|---|---:|---:|---|
| `brainlib/serve.py` | 1314 | 56 477 | yes, every line |
| `brainlib/launcher.py` | 510 | 24 949 | yes, every line |
| `brainlib/opener.py` | 127 | 5 147 | yes, every line |
| `brainlib/tui/bridge.py` | 300 | 12 783 | yes, every line |
| `brainlib/forms.py` | 1533 | 89 623 | see the note at the end of this section |
| `brainlib/onboard.py` | 1304 | 70 371 | see the note at the end of this section |
| `brainlib/assets/onboarding.html` | 1565 | 100 148 | structure only (as the slice asks); see note |
| `tests/test_serve.py` | 298 | 14 842 | yes, every line |
| `AGENTS.md` (constitution) | 487 | 33 291 | partially: the head and tail (~18 000 of 33 291 chars) as loaded in my context; the middle sections (Portfólio, PLANNING, pipeline, FRESH, `/ask`, Superfícies, Hindsight, Segurança, Datas, Conectores) were **not** read |
| dumps `bridge.md`, `forms.md`, `forms-export.json`, `setup-config.md` | — | — | `bridge.md` in full; the others as noted below |

Adjacent files consulted only where a slice file calls into them (not owned by this slice, cited where used):
`brainlib/render.py` (`render_shell_html`, `open_dashboard`), `brainlib/linked.py` (`vault_file`), `brainlib/tui/store.py`
(`SYS_OPS`), `brainlib/cli.py` (wiring of `serve`, `open`, `app`), `brainlib/services.py` (`read_status`, `kick`). Coverage of
each is stated where it is cited.

## 2. Feature inventory

### 2.1 The bridge process (`brain serve`)

| Aspect | Behaviour | Where |
|---|---|---|
| Command | `brain serve [--port N] [--open]`; default port **8787**; help text "ponte CLI do painel: 127.0.0.1 + token — o HTML executa as mesmas linhas do TUI" | `cli.py:1823-1826`, `cli.py:1018-1020` |
| Bind | `ThreadingHTTPServer(("127.0.0.1", port))`, `daemon_threads = True`; `--port 0` picks a free port | `serve.py:1283-1285` |
| Nightly | Refuses to start: `BrainError("o noturno nunca serve — a ponte CLI exige o dono presente", 3)` (exit 3) | `serve.py:1277-1278` |
| Token | `BRAIN_SERVE_TOKEN` from the environment if ≥ 16 chars (popped so children do not inherit it), else `secrets.token_urlsafe(24)` | `serve.py:1280-1282` |
| URL | `http://127.0.0.1:<port>/#t=<token>` — the token is a URL *fragment*, so it never reaches the server log | `serve.py:1289` |
| Registration | `register()` writes `vault/logs/serve.json` (mode 0600 from creation, `fchmod` for pre-existing files) = `{"url","port","pid","version"}`. If another live bridge of the same instance is registered, this one does **not** take over and prints `  ⚠ outra ponte desta instância já está no ar: esta não vira a ponte do app (só esta URL)` | `serve.py:1241-1259`, `1294-1295` |
| Start-up output | `✓ ponte CLI no ar (Ctrl+C encerra)\n  <url>\n  file:// continua retrato: comandos só copiam` | `serve.py:1293` |
| Services | `services.kick(inst, reason="open")` on start (wakes the memory services supervisor; owned by another slice) | `serve.py:1291-1292` |
| `--open` | `util.open_url(url)` | `serve.py:1296-1297` |
| Shutdown | SIGINT/SIGTERM → `KeyboardInterrupt` → prints `✓ ponte encerrada`, `server_close()`, `unregister()` (deletes `serve.json` only if its `pid` is ours) | `serve.py:1298-1314`, `1262-1273` |
| Liveness probe | `live_panel_url(inst)`: reads `serve.json`, checks `pid` alive, extracts `t=` from the URL fragment, does an authenticated `GET /api/ping` with a 0.5 s timeout through an opener with **no proxy** (so `http_proxy` never sees the token); anything wrong → deletes the stale file and returns `None` | `serve.py:1203-1238` |
| Stale bridge | `stop_stale(inst)`: if `serve.json.version != __version__` and the bridge is alive, checks `ps -p <pid> -o command=` contains `brain` and ` serve`, sends SIGTERM, waits up to 4 s | `serve.py:1171-1200` |
| Config reload | Every request that needs a `Brain` calls `_brain()`, which re-reads `brain.toml` (`config.reload`) so wizard/panel config writes are seen without a restart; a reload failure only logs `[serve] config não recarregou: …` | `serve.py:1153-1162` |
| Request log | stdout line `[serve] <addr> <request line>`; commands logged as `[serve] brain … → rc=N` (redacted through `bridge.display`); denials as `[serve] NEGADO: brain …` | `serve.py:567-568`, `818`, `823` |

### 2.2 HTTP routes

All JSON responses are UTF-8 with `ensure_ascii=False`. Error envelope: `{"ok": false, "error": "<pt-BR text>"}`.
"Token" = header `X-Brain-Token`. Every route except `/favicon.ico` passes the Host check (2.3).

| # | Method + path | Token | Request | Success response | Errors | Side effects / locks | Where |
|---|---|---|---|---|---|---|---|
| 1 | GET `/favicon.ico` | no (no Host check either) | — | 204, empty | — | — | `serve.py:628-633` |
| 2 | GET `/`, `/index.html` | **no** | — | 200 `text/html`: panel asset with `__DATA__` replaced by `{}` — a *shell with no vault data*; the client hydrates from `/api/data` | 403 host | — | `serve.py:634-641`, `render.py:44-46` |
| 3 | GET `/portfolio.html` | no | — | same, portfolio asset | 403 host | — | `serve.py:642-644` |
| 4 | GET `/onboarding` | no | — | 302 `Location: /#onboarding` (the wizard is a mode of the panel since "F8") | 403 host | — | `serve.py:645-652` |
| 5 | GET `/brain.svg`, `/brain-mark.svg`, `/brain-hero.svg` | no | — | 200 `image/svg+xml` (files `launcher.ICON_SVG/ICON_MARK/ICON_HERO`) | 403 host | — | `serve.py:131`, `653-661` |
| 6 | GET `/api/ping` | yes | — | `{"ok":true,"pid":<int>,"version":"2.63.4"}` | 401/403 | — | `serve.py:693-694` |
| 7 | GET `/api/data` | yes | — | `{"ok":true,"model":<render.view_model>}` — the same view model as `brain render` (includes `forms`, `health`, `notes`, `actions`, `portfolio`, …) | 401/403/500 | holds `state.lock` | `serve.py:698-702` |
| 8 | GET `/api/portfolio` | yes | — | `{"ok":true,"model":<render_portfolio.html_payload(view_model)>}` | idem | holds `state.lock` | `serve.py:705-709` |
| 9 | GET `/api/services` | yes | — | `{"ok":true,"state":…,"label":…,"deps":{…},"reason":"",…}`; `state` ∈ ready/starting/failed/paused/skipped with labels `pronto`/`subindo`/`falhou`/`pausado`/`não exigido` (default `skipped` when the status file is missing) | 401/403 | none (reads a status JSON) | `serve.py:695-697`, `services.py:77-89` |
| 10 | GET `/api/file?rel=<vault-relative>` | yes | query `rel` | `{"ok":true,"rel":…,"name":…,"text":…}`; non-UTF-8 file → `{"ok":true,…,"binary":true,"text":""}` | 403 `arquivo fora do vault` (also for "not found"); 413 `arquivo grande demais para o leitor` (> 1 000 000 bytes) | none | `serve.py:738-761`, `linked.py:12-27` |
| 11 | GET `/api/onboard/state` | yes | — | `{"ok":true,"state":<onboard.state>}` (§2.13) | — | holds `state.lock` | `serve.py:662-666` |
| 12 | GET `/api/onboard/job/<id>` | yes | — | `{"ok":true,"job":{…}}` | 404 `{"ok":false,"job":null}` | none | `serve.py:667-670` |
| 13 | GET `/api/agent/job/<id>` | yes | — | `{"ok":true,"job":{"id","action","status","lines":[…],"rc"}}` (keys starting with `_` are stripped) | 404 `{"ok":false,"job":null}` | `agent_lock` | `serve.py:671-676` |
| 14 | GET `/api/update/job/<id>` | yes | — | `{"ok":true,"id","status","lines","exit_code","restarting","diverged","version_before","version_after"}` | 404 `atualização não encontrada` | `update_lock` | `serve.py:677-692` |
| 15 | POST `/api/cmd` | yes | JSON `{"cmd": "brain action close TASK-0001 --how …"}` (leading `brain ` optional), body ≤ 64 KB, command ≤ 4000 chars | 200 `{"ok":<rc==0>,"rc":N,"out":[last 40 stdout lines],"err":"<stderr>","display":"brain …"}` — note HTTP 200 even when the CLI refused | 400 `comando vazio ou grande demais`; 400 `aspas sem fechar`; 403 `{"ok":false,"error":"fora da allowlist da ponte — rode no terminal se for o caso","display":"brain …"}` | runs `./brain <args>` as a subprocess (timeout 120 s) under `state.lock` | `serve.py:799-825` |
| 16 | POST `/api/inbox` | yes | `multipart/form-data`, fields `file` (required), `mode` (`copy`\|`move`, default `copy`), `source_path` (optional); `Content-Length` required, ≤ 50 MB | `{"ok":true,"name":<saved name>,"original":<sent name>,"moved":bool,"moved_from":path\|null,"fallback_copy":bool,"candidates":[{path,mtime,size}],"search":bool,"search_complete":bool}` | see §2.5 | writes `vault/RAW/inbox/<name>`; may delete the original | `serve.py:830-903` |
| 17 | POST `/api/inbox/remove` | yes | JSON `{"inbox_name": "<file in inbox>", "paths": [1..20 absolute paths]}` | `{"ok":true,"removed":[paths],"refused":[{"path","reason"}]}` | 400 `inbox_name inválido`; 400 `paths deve ser uma lista de 1 a 20 caminhos`; 404 `cópia da inbox não encontrada — arraste de novo`; 403 nightly | deletes originals after re-verification | `serve.py:905-932` |
| 18 | POST `/api/agent` | yes | JSON `{"action": "dump"\|"/dump"\|"sys:ai-dump", "arg": "<text ≤1000>"}` | `{"ok":true,"id":<job>,"action":<short>,"status":"running"}` | see §2.6 | starts the headless agent in a thread | `serve.py:934-1045` |
| 19 | POST `/api/update` | yes | empty body | `{"ok":true,"job":<id>}` | 409 `{"ok":false,"error":"atualização já em andamento","job":<active id>}`; 403 nightly | runs `brain update`, then restarts the bridge | `serve.py:1047-1113` |
| 20 | POST `/api/open` | yes | JSON `{"rel": "<vault-relative>"}` | `{"ok":true,"app":"Cursor"}` or `"padrão do sistema"` | 403 `<rel>: arquivo fora do vault ou não encontrado`; 403 `não consegui abrir <name>: <oserror>` | spawns the OS opener | `serve.py:763-774`, `opener.py:116-127` |
| 21 | POST `/api/onboard/<action>` | yes | JSON object ≤ 256 KB; for `upload`: raw bytes ≤ `onboard.UPLOAD_MAX` with header `X-File-Name` (URL-encoded) | `{"ok":true, …action result}` | 400 `{"ok":false,"error":<BrainError text>}`; 400 `JSON inválido`; 411; 413/400 `pedido fora do tamanho aceito` | per action (§2.13); under `state.lock`; **the body is never logged** (carries API keys) — only `[serve] onboarding: <action> → ok\|recusado` | `serve.py:1115-1151` |
| — | any other GET/POST | — | — | — | 404 `rota desconhecida` | — | `serve.py:711`, `799-801` |
| — | internal error | — | — | — | GET: 500 `erro interno — detalhe no terminal do serve` (detail printed to stdout only); POST: 500 `erro interno: <exception text>` and the exception is re-raised | — | `serve.py:712-714`, `826-828` |

Shared JSON-body reader (`_read_json_body`, cap 64 KB): `Transfer-Encoding` present → 411 `use Content-Length — a ponte não lê chunked`; non-integer
`Content-Length` → 400 `Content-Length inválido`; negative → 400 / over cap → 413 `pedido fora do tamanho aceito`; undecodable or non-object
JSON → 400 `JSON inválido` (`serve.py:716-736`).

### 2.3 Security guards (what exists in v2)

| Guard | Exact behaviour | Refusal | Where | Test |
|---|---|---|---|---|
| Loopback bind | Listens on `127.0.0.1` only | — | `serve.py:1283` | — |
| Host header | `Host` minus `:port`, minus `[]`, must equal the literal `127.0.0.1`. `localhost`, `[::1]` and any DNS name are refused. Applied to every route except `/favicon.ico` | 403 `host inesperado — a ponte só serve 127.0.0.1` | `serve.py:609-612` | `tests/test_serve.py::ServeTests::test_host_de_rebinding_403` |
| Origin | Only on token routes, and only **when an `Origin` header is present**: must equal `http://127.0.0.1:<state.port>`; `null` is refused. Absent Origin passes (non-browser clients) | 403 `origin de fora — a ponte só aceita o próprio painel` | `serve.py:613-617` | `…::test_api_rejeita_origin_de_fora` |
| Token | `X-Brain-Token` compared with `secrets.compare_digest` | 401 `token ausente ou inválido — abra a URL que ./brain serve imprimiu` | `serve.py:618-621` | `…::test_sem_token_401`, `…::test_token_errado_401` |
| Response headers | On every response written by the handler: `X-Frame-Options: DENY`; `Content-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; font-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`; `Referrer-Policy: no-referrer`; `Cache-Control: no-store` | — | `serve.py:32-36`, `570-576` | `…::test_painel_nao_e_embebivel` |
| No CORS | No `Access-Control-*` header is ever sent and `OPTIONS` is not implemented, so a cross-origin page can neither read responses nor pass the preflight that the custom `X-Brain-Token` header forces | (stdlib 501) | absence in `serve.py` | — |
| Body limits | JSON 64 KB; `cmd` ≤ 4000 chars; onboarding JSON 256 KB; onboarding upload `onboard.UPLOAD_MAX`; inbox 50 MB; agent `arg` ≤ 1000 chars; `paths` ≤ 20; reader file ≤ 1 000 000 bytes; chunked bodies refused (411) | 400/411/413 | `serve.py:31`, `716-736`, `808`, `847`, `920`, `951`, `752`, `1127` | `…::test_content_length_malicioso_nao_trava`, `…::test_chunked_e_rejeitado_com_411` |
| Socket timeout | 60 s per connection | — | `serve.py:564` | — |
| Vault jail | `/api/file` and `/api/open` resolve through `linked.vault_file`: strips `#fragment`, refuses empty, `chat`, absolute paths and any `..` part, resolves `RAW/…` through `rawsort.resolve` (finds archived RAW), requires an existing regular file whose *resolved* path is inside the resolved vault | 403 `arquivo fora do vault` | `linked.py:12-27`, `serve.py:738-744` | `…::test_arquivo_fora_do_vault_e_recusado` |
| Reader returns raw text | `/api/file` returns the file text unescaped (the client must escape) | — | `serve.py:755-761` | `…::test_leitor_devolve_o_texto_do_vault` |
| Command allowlist | Closed list of `(command, subcommand)` (§2.4); CLI gates (`--quote`, `--approval`) still apply inside the CLI | 403 `fora da allowlist da ponte — rode no terminal se for o caso` | `serve.py:40-67`, `235-247` | `…::test_fora_da_allowlist_403`, `…::test_gate_do_cli_continua_valeando` |
| No shell | Commands are `shlex.split` and executed as an argv list (`subprocess.run`, no shell, `stdin=DEVNULL`) | — | `serve.py:812`, `tui/bridge.py:114-124` | — |
| Serialisation | One `threading.Lock` around every CLI command, `/api/data`, `/api/portfolio`, onboarding actions and inbox writes ("ledger é append-only, não concorrente") | — | `serve.py:121` | — |
| Nightly | The bridge does not start; additionally `/api/inbox`, `/api/inbox/remove`, `/api/agent`, `/api/update` each answer 403 (`o noturno nunca recebe arquivos pelo painel` / `…nunca remove originais pelo painel` / `…nunca executa ações do agente pelo painel` / `…nunca aplica atualização pelo painel`) | 403 | `serve.py:832`, `909`, `936`, `1048`, `1277` | `…::test_noturno_nao_serve` |
| Secret hygiene | Onboarding bodies never logged; displayed/logged command lines pass through `forms.redact_args`; `serve.json` is 0600; the liveness ping bypasses proxies | — | `serve.py:1116`, `1147`, `1224-1225`, `1254-1258`; `tui/bridge.py:92-101` | `…::test_servejson_registra_e_some` |

The token is **not one-time**: it is a per-bridge session secret that lives as long as the process and is handed to the successor process on an
update restart (`BRAIN_SERVE_TOKEN`, `serve.py:94`) so the reloaded page keeps working. The module docstring says the panel keeps it in
`sessionStorage` with a 12 h TTL (`serve.py:9`; the client side belongs to the panel slice — **unverified** here).

### 2.4 `/api/cmd`: allowlist and argument rules

`_allowed_argv(args)` (`serve.py:235-247`): the head must be a key of `ALLOWED`; if the value is a set, `args[1]` must be in it (**nothing after
the subcommand is inspected**); if the value is `None`, a `_rule_*` function must exist and accept the full argv; a missing rule denies.

| Command | Allowed subcommands | Notes |
|---|---|---|
| `action` | open, update, close, reopen, merge, drop | |
| `ask` | answer, drop | |
| `focus` | approve, apply, plan, sync | |
| `outbox` | draft, approve, cancel | |
| `decision` | add, supersede | |
| `person` | add, alias, update, resolve | `resolve` is read-only |
| `process` | add, update, retire | |
| `area` | add, update | |
| `opportunity` | status, score, update, add, promote, evidence | |
| `doc` | link, unlink | |
| `watch` | add, edit, remove | writes `config/watch.toml` (validated by the CLI) |
| `plan` | deliverable, log, add-goal, add-project, add-deliverable, edit | |
| `publish` | request, approve, cancel | |
| `note` | add | |
| `proposal` | accept, reject | |
| `feedback` | add, push, sync, withdraw, retract | door 7 from the panel |
| `files` | set | writes `[open]` in `brain.toml` |
| `delivery`, `progress`, `share`, `render`, `search`, `doctor` | (no subcommand) | each gated by a rule below |

Rule functions (`serve.py:179-232`), all built on `_parse_rule_args` (`serve.py:134-176`: refuses a bare `--`, unknown flags, `--bool=value`, a
value flag at the end with no value, a value that starts with `--` when given as a separate token, non-integer values for int flags):

| Rule | Accepts | Where |
|---|---|---|
| `_rule_doctor` | `doctor` alone, or any combination of `--online`, `--json` | `serve.py:179-180` |
| `_rule_render` | `render` with any subset of `--no-harvest`, `--json` (so `render --open` is denied) | `serve.py:183-184` |
| `_rule_search` | exactly 1 positional; flags `--json` (bool), `--limit <int>` | `serve.py:187-191` |
| `_rule_progress` | bare `progress` (kept only as a test probe) or exactly 2 positionals; flags `--json`, `--note <v>` | `serve.py:194-200` |
| `_rule_delivery` | bare `delivery` (probe) or exactly 1 positional; flags `--json`, `--ref`, `--result`, `--impact`, `--evidence`, `--by`, `--prov`, `--source`, `--date` | `serve.py:203-213` |
| `_rule_share` | bare `share` (probe) or kind ∈ project/goal/status/period/portfolio/opportunity + ≤ 1 positional; flags `--json`, `--format <v>`, `--area <v>` | `serve.py:216-222` |

Always denied because absent from `ALLOWED`. `tests/test_serve.py::ServeTests::test_fora_da_allowlist_403` pins seven lines: `brain update`,
`brain serve`, `brain migrate ids --apply`, `brain init`, `brain upstream push`, `brain backup`, and a destructive shell line that is not a
`brain` command at all. By the same absence rule every other top-level command is denied (`memory`, `setup`, `app`, `demo`, `index`, `sync`,
`validate`, `raw`, `snapshot`, `oppdrive`, `tui`, `open`, …) as is every subcommand not listed above for a listed command (the agent-side
records such as `ask add`, `ask applied`, `proposal add`, `feedback revise`). That second sentence is derived from reading the allowlist; the
individual lines were **not** each posted to a live bridge.

Execution path (`tui/bridge.py`):

| Step | Behaviour | Where |
|---|---|---|
| `safe_args` | Re-shapes argv so owner text beginning with `-` is not parsed as an option: option values become `--opt=value` when the value starts with `-`; positionals starting with `-` are moved after a `--`. Introspects argparse private structures; any failure falls back to the original argv | `tui/bridge.py:57-89` |
| `run_brain` | `[sys.executable, FRAMEWORK/brain, *safe_args(args)]`, `cwd = inst.root`, env = current env + `BRAIN_HOME`, **minus `BRAIN_NIGHTLY`**; `stdin=DEVNULL`; timeout (bridge uses 120 s, default 300 s) → `Result(rc=124, err="tempo esgotado (120s)")`; `OSError` → `rc=127`, `não consegui rodar <path>: <e>` | `tui/bridge.py:104-124` |
| `display` | `brain ` + shlex-joined argv after `safe_args` and `redact_args`; any single argument longer than 300 chars is shortened to its first 270 chars + `…(+N caracteres)` (display only) | `tui/bridge.py:37`, `97-101` |
| Response trimming | `out` = last 40 lines of stdout; `err` = whole stderr | `serve.py:824-825` |

### 2.5 Inbox upload and the "move the original" flow

`POST /api/inbox` (`serve.py:830-903`):

| Step | Check / action | Refusal (HTTP, text) | Where |
|---|---|---|---|
| 1 | Nightly | 403 `o noturno nunca recebe arquivos pelo painel` | `832-834` |
| 2 | `Transfer-Encoding` present or `Content-Length` absent | 411 `use Content-Length — a ponte não lê chunked` | `835-838` |
| 3 | `Content-Length` not an int or negative | 400 `Content-Length inválido` | `839-846` |
| 4 | `> 50 MB` (`INBOX_UPLOAD_MAX`) — checked before reading the body | 413 `arquivo grande demais (máximo 50 MB)` | `847-849` |
| 5 | `Content-Type` lacks `multipart/form-data` | 400 `Content-Type deve ser multipart/form-data` | `850-853` |
| 6 | Body shorter than declared | 400 `corpo incompleto` | `854-857` |
| 7 | Multipart parse (stdlib `email.parser`, CR/LF stripped from the content type); no `file` part | 400 `multipart/form-data inválido ou campo file ausente` | `263-295`, `858-861` |
| 8 | `mode` not `copy`/`move` | 400 `mode inválido — use copy ou move` | `863-865` |
| 9 | Filename validation `_valid_inbox_filename`: non-empty string, not `.`/`..`/`.keep.md`, no `/` or `\`, no control chars (< 32 or 127), `Path(name).name == name`. A part with parser defects or a backslash anywhere in its raw `Content-Disposition` gets an empty filename (so it fails here) | 400 `nome de arquivo inválido — só caminhos dentro da inbox são aceitos` | `250-260`, `286-287`, `866-868` |
| 10 | Write with `O_CREAT\|O_EXCL`, mode 0644, inside the resolved inbox; a name collision gets `-2`, `-3`, … before the extension (same convention as `rawsort`); a partial write is unlinked | same 400 if the path would leave the inbox | `298-325`, `872-875` |
| 11 | `mode == "move"`: try `source_path` first, else search (below) | — | `876-892` |
| 12 | Log `[serve] inbox: <name> (<mode>)` and answer | — | `900-903` |

Move semantics (`serve.py:328-551`), all under `state.lock`:

| Piece | Behaviour | Where |
|---|---|---|
| `source_path` shortcut | If the client sent a path, `_delete_original_paths([path], bytes, inst)` is tried first (browsers never deliver it, per the code comment) | `328-333`, `877` |
| Search switch | `[serve].move_search` in `brain.toml`: `true` (default) → system index then fallback walk; `false` → no search (`search:false`); `["Dir", …]` → pruned walk of those roots only (each must resolve strictly inside HOME, be a directory, and be outside the instance and vault) | `387-419`, `498-516` |
| System index | macOS only: `mdfind -0 -name <name>` with a 10 s timeout; keeps exact-basename matches inside HOME, at most 500 | `349-384` |
| Fallback walk | When the index returns no verified hit: iterative `os.scandir` of `~/Desktop`, `~/Downloads`, `~/Documents` (those that exist); skips dot-entries, never follows symlinks, prunes `~/Library` at HOME level, skips the instance tree, stops after 250 000 entries and reports `search_complete:false` | `343-346`, `451-491`, `511-514` |
| Candidate verification | `_verify_candidates`: same basename, regular file, not a symlink, inside HOME, outside instance root and vault, **same size and byte-identical content**; sorted by path, at most 20; each `{path, mtime, size}` | `422-448` |
| Decision | exactly 1 verified candidate → deleted automatically (`moved:true`, `moved_from:<path>`); more than 1 → returned in `candidates` for the panel to ask; 0 → nothing. In the last two cases `fallback_copy:true` (the file was copied, not moved) | `885-892` |
| TOCTOU re-check | `_delete_original_paths` re-validates **each path at deletion time**: absolute, not a symlink, resolved inside HOME, outside instance/vault → else refusal `fora do permitido`; regular file whose bytes equal the reference → else `conteúdo não bate com a cópia da inbox`; `OSError` → `erro de acesso`. Then `unlink()` | `530-551` |
| Second step | `POST /api/inbox/remove {inbox_name, paths}`: the reference bytes are re-read **from the inbox copy** (`_inbox_copy_bytes`), never trusted from the client; the copy gone → 404 `cópia da inbox não encontrada — arraste de novo` | `519-527`, `905-932` |

Tests for this flow live in `tests/test_serve_inbox.py` (not an assigned file; see §3).

### 2.6 Agent jobs (`POST /api/agent`, `GET /api/agent/job/<id>`)

| Aspect | Behaviour | Where |
|---|---|---|
| Action lookup | Built from `tui/store.SYS_OPS` entries that have an `agent` key; each is addressable as `dump`, `/dump` or `sys:ai-dump` | `serve.py:954-965` |
| Actions (12) | `/dump` "Processar a inbox", `/update` "Atualizar tudo", `/connect` "Puxar uma fonte", `/brief` "Brief do dia", `/week` "Cockpit da semana", `/gmail` "Ler emails" (arg `filtro ou janela`, optional), `/slack` "Ler Slack" (arg `canal ou pessoa`, **required**), `/drive` "Ler doc do Drive" (arg `termo ou id`, required), `/calendar` "Ler a agenda" (arg `janela`, optional), `/recap` "Recap de goal, projeto ou período" (arg `alvo`, required), `/upgrade` "Reconciliar o framework", `/init` "Primeira entrevista" | probe of `store.SYS_OPS` (scratch `p1.py`) |
| Refusals | 403 nightly; 400 `ação do agente ausente`; 400 `arg deve ser texto`; 400 `arg grande demais` (> 1000); 400 `ação do agente desconhecida: <x>`; 400 `argumento obrigatório para /slack: canal ou pessoa`; 409 `Já existe uma ação do agente em execução.`; 503 `Runner não configurado em [runner] no brain.toml.` | `serve.py:936-996` |
| Single flight | One running agent job per bridge. Before accepting: finished jobs older than 1 h are dropped; a `running` job older than `max(600, timeout_min*60 + 300)` s is marked `error`, `rc=124`, line `expirado: GC da ponte (job preso)` (the thread and child are *not* killed by this) | `serve.py:554-559`, `974-991` |
| Command line | prompt e.g. `/slack #canal 7d`; `bridge.agent_argv(cfg, prompt, run_id)` prefixes `O dono está presente (sessão do TUI) e pediu esta tarefa. Id desta rodada: run-YYYYMMDD-HHMMSS. Dúvida que precisa do dono vira pergunta: ./brain ask add "…" --run <id> --source … (não deixe só no relatório). ` and uses `[runner].command` (with `{prompt}` substituted in each shlex token) or the first available preset (`runner.AUTO_ORDER`); for the `claude` preset it inserts `--model/--effort` from `[tui]`, `--output-format stream-json --verbose`, `--disallowedTools …` and the filtered MCP allowlist | `tui/bridge.py:128-180` |
| Environment | current env + `BRAIN_HOME`, minus `BRAIN_NIGHTLY`, plus `BRAIN_AGENT=1`; `cwd = inst.root`; stdin closed | `tui/bridge.py:104-111`, `250-252` |
| Harvest window | `harvest.begin_agent_window(inst, "panel:<action>")` before, `end_agent_window` after, with the log line `janela da colheita fechada: a próxima regeneração de views absorve edições do agente.` | `serve.py:1023`, `1033-1038` |
| Output | `StreamParser` turns `stream-json` lines into text lines (assistant text blocks; `erro do agente: …` on an error result), records `session_id`, `result`, `permission_denials`; non-JSON lines pass through. The job keeps the last 2000 lines | `tui/bridge.py:205-238`, `serve.py:1014-1020` |
| Timeout | `[runner].timeout_min` (default 45) minutes: line `tempo esgotado (45 min)`, `rc=124`, child killed | `tui/bridge.py:241-279` |
| Completion | `status` = `done` if `rc == 0` else `error`; `record_run` appends one line to `vault/logs/agent-runs.jsonl` (argv with the prompt replaced by `<prompt>`, also redacting any argv token equal to a prompt word longer than 4 chars) | `serve.py:1025-1041`, `tui/bridge.py:282-300` |
| Job shape | `{"id": token_urlsafe(12), "action": "dump", "status": "running"\|"done"\|"error", "lines": [...], "rc": null\|int}` (+ private `_started`) | `serve.py:997-1006` |

### 2.7 Update flow (`POST /api/update`, `GET /api/update/job/<id>`)

| Aspect | Behaviour | Where |
|---|---|---|
| Single flight | One update at a time (`update_active`); a second request gets 409 with the active job id | `serve.py:1055-1059` |
| Job shape | `{"id","status":"running"\|"done"\|"error","lines":[≤400],"exit_code":null\|int,"restarting":bool,"diverged":bool,"version_before":<upstream._version(FRAMEWORK)>,"version_after":null\|str}` | `serve.py:1060-1072` |
| Command | `[python, FRAMEWORK/brain, "update"]`, `cwd = inst.root`, `BRAIN_HOME` set, stdout+stderr merged, streamed line by line | `serve.py:70-88` |
| Exit codes | `0` → `status:"done"`, `restarting:true`, `version_after` re-read **from disk** (the running module still holds the old version); `2` → `status:"error"`, `diverged:true`; other → `status:"error"`; an exception in the runner adds `erro inesperado: <e>` and counts as 1 | `serve.py:1083-1102` |
| Restart | 1.2 s after success, a **non-daemon** `threading.Timer` runs `_default_restart`: `httpd.shutdown()` + `server_close()`, `unregister()`, then spawns `brain serve --port <same port>` detached (`start_new_session=True`), stdout/stderr appended to `vault/logs/serve.log`, with `BRAIN_SERVE_TOKEN=<same token>` so the open page stays authenticated | `serve.py:91-112`, `1103-1109` |
| Client contract | Poll the job; when `restarting` is true, wait for the new bridge (client side is in the panel slice; **unverified** here) | — |

### 2.8 Opening and reading vault files (`opener.py`, `/api/file`, `/api/open`, `brain files set`)

| Capability | Behaviour | Where |
|---|---|---|
| Modes | `[open].mode` ∈ `auto` (default) \| `ide` \| `brain`. `prefer_reader(cfg)`: `brain` → always the in-panel reader; `ide` → always the editor; `auto` → the editor if `[open].ide` is set or any of `cursor`, `code`, `zed` is on `PATH`, otherwise the reader | `opener.py:46-59` |
| Setting | `brain files set --mode auto\|ide\|brain [--ide "Cursor"]` → `config.set_keys(inst, "open", {...})`; prints `✓ abertura gravada: mode, ide` or `abertura já estava assim`; invalid mode → `mode é auto, ide ou brain` (exit 4). Form `open.set` ("Como abrir arquivos") emits it | `opener.py:34-43`, `cli.py:827-830`, `forms.py:538-543` |
| App per extension | `app_for(cfg, path)`: `[open]` (wins) merged over legacy `[tui.open]`, keys = extension without dot, lower-cased (`md = "Cursor"`); `mode` and `ide` are not extensions; no mapping → `[open].ide`; nothing → system default | `opener.py:17-31` |
| Launch | macOS `open [-a <app>] <path>`; Linux `<app> <path>` or `xdg-open <path>`; Windows `ShellExecuteW` (no `cmd.exe`, so `&`, pipe and `^` in a filename cannot become a command). Detached (`start_new_session`), all stdio to `/dev/null`, reaped by a daemon thread. Returns the app name or `padrão do sistema` | `opener.py:85-127` |
| Errors | `<rel>: arquivo fora do vault ou não encontrado` (code 4); `não consegui abrir <name>: <e>` (code 4) | `opener.py:81`, `126` |
| Reader (CLI/TUI side) | `read_text(inst, rel, limit=200_000)`: `<rel>: arquivo grande demais para o leitor`, `<rel>: não é texto` | `opener.py:62-70` |
| Reader (bridge side) | `/api/file`: 1 000 000-byte cap, binary flagged instead of refused | `serve.py:746-761` |

### 2.9 Launcher, single instance and entry points (`launcher.py`, `brain open`, `Abrir o Brain.command`)

| Capability | Behaviour | Where |
|---|---|---|
| `brain app install [--dest DIR] [--name NAME]` | Creates a double-click launcher. macOS: `<dest>/<name>.app` bundle (`Contents/MacOS/launcher` shell script 0755, `Contents/Resources/AppIcon.icns`, `Info.plist` with `CFBundleIdentifier = app.segundo-cerebro.painel`, version = `__version__`, `LSMinimumSystemVersion 11.0`, custom key `SegundoCerebroHome = <instance root>`). Linux: `<dest>/<name-lower-dashed>.desktop` (0755) + `<dest>/../segundo-cerebro/launcher.sh` and `icon.png`; marker lines `X-segundo-cerebro-launcher=true`, `X-SegundoCerebroHome=<root>`. Built in a `.tmp` sibling and swapped in | `launcher.py:220-300` |
| Default destination | macOS: `/Applications` if writable, else `~/Applications`; Linux: `$XDG_DATA_HOME/applications` or `~/.local/share/applications` | `launcher.py:123-129` |
| Output | `✓ ícone criado: <target>` / `  aponta para: <root>` / macOS `  abra pelo Launchpad/Spotlight ('<name>') ou arraste para o Dock; mudou a pasta do Brain? reinstale.` / Linux `  procure pelo nome no menu de aplicativos; mudou a pasta do Brain? reinstale.` / `  log da última abertura: <logs>/app.log` | `launcher.py:501-507` |
| Ownership rule | Only touches what it created: `owner_of(target)` returns the instance path recorded in the plist/desktop file, or `None` when the target is not ours. Not ours → `<target> já existe e não é um launcher do Brain — escolha outro --name ou --dest` | `launcher.py:190-205`, `233-235` |
| Another instance owns the app | Interactive TTY: prompt `O app Brain abre outra instância (<path>). Trocar para esta? [s/N] ` (accepts `s`/`sim`) → `↻ o app Brain apontava para <path> — agora aponta para esta instância`. Non-interactive: `⚠ o app Brain já abre outra instância (<path>) — mantido; rode brain app install num terminal para trocar` and nothing changes | `launcher.py:236-241`, `494-500` |
| Env warning | `BRAIN_VAULT`/`BRAIN_CONFIG` set in the installing shell: `⚠ <VAR> está definida nesta sessão e foi ignorada no app — o ícone aponta para <root>` | `launcher.py:242-244` |
| Clean-up of old copies | Default destination only: other launchers of ours named `<name>` or the legacy `Segundo Cérebro` in `/Applications` and `~/Applications` are removed **when they point to this instance**; otherwise `⚠ cópia em <path> abre outra instância (<owner>) — mantida` | `launcher.py:279-299` |
| `brain app uninstall` | Removes the launcher only if ours (`<target> não é um launcher do Brain — não vou apagar`); prints `✓ ícone removido: <path>` or `nenhum ícone instalado nesse destino` | `launcher.py:303-324`, `508-510` |
| Name validation | `nome inválido para o app: '<name>'` when empty, starts with `.`, or contains a slash, backslash, colon, NUL or newline | `launcher.py:179-183` |
| Unsupported OS | `o ícone do painel existe só para macOS e Linux — nos demais, use brain open` (the source wraps `brain open` in backticks) | `launcher.py:117-120` |
| Icon | macOS: full `.icns` 16→1024 rendered from `assets/icon/brain.svg` with `sips` + `iconutil` (sizes ≤ 32 px use `brain-mark.svg`); without those tools a hand-built `.icns` holding the 512 px PNG. Linux: `brain-512.png` | `launcher.py:41-81` |
| Click script | `sh`: extends `PATH` (`~/.local/bin`, Homebrew, system), sets `LANG`/`PYTHONIOENCODING`, exports `BRAIN_HOME`, `cd "$BRAIN_HOME"`, runs `<python> <framework>/brain open` with all output to `vault/logs/app.log`; on failure macOS shows an AppleScript dialog `Não consegui abrir o Brain.` + `Detalhes em:` + log path; Linux `notify-send "Brain" "Não consegui abrir o Brain. Detalhes em: $LOG"` | `launcher.py:85-113` |
| One-click pin | `pin_shortcut()`: macOS appends a `file-tile` to `com.apple.dock persistent-apps` with `defaults write … -array-add` and `killall Dock`; returns `✓ <label> pregado no Dock — a um clique, como qualquer app` or `✓ <label> já está no Dock`. Linux copies the `.desktop` to `~/Desktop`, `gio set … metadata::trusted true`; returns `✓ atalho do <label> na área de trabalho` or `– sem pasta Desktop: o Brain já está no menu de aplicativos (tecla Super)`. Refusals (code 4): `instale o app desta instância primeiro (brain app install) — sem o .app desta instância não há o que pregar no Dock`; `o ícone no Dock abre outra instância (<path>) — instale o app desta instância com brain app install (use --name para manter ambos)`; Linux `instale o launcher desta instância primeiro (brain app install) — depois eu copio pra área de trabalho` (the source wraps the commands in backticks) | `launcher.py:327-459` |
| Status helpers | `is_installed(root)`, `pin_status(root=…)`, `other_owner(root)`, `docked_other(root)`, `find_for_instance(root)` — used by onboarding detection (§2.13) | `launcher.py:154-176`, `375-410`, `462-485` |
| `brain open [execucao\|portfolio] [--setup]` | What the launcher runs. If `--setup` or `onboard.needed(b)` → `render.open_onboarding` (starts the bridge, waits up to 15 s, opens `http://127.0.0.1:8787/#onboarding&t=<token>`, prints `✓ abrindo a configuração guiada do Brain`); bridge did not come up → `a ponte local não subiu, então a configuração guiada não abriu — detalhe em vault/logs/serve.log (ou rode ./brain serve e tente de novo)` (exit 5). Otherwise `render_all` + `open_dashboard` | `cli.py:813-824`, `cli.py:1376-1379`, `render.py:226-238` |
| Single instance | `open_dashboard`: `stop_stale` (kills a bridge of an older version, prints `↻ a ponte do painel era de uma versão anterior — reiniciando`); if a bridge answers the authenticated ping, reuse it; else `ensure_bridge` spawns `brain serve --port 8787` detached (log `vault/logs/serve.log`) and polls `serve.json` every 0.15 s for 3 s. On macOS an already-open browser tab is focused via `util.focus_open_tab` instead of opening a new one (`focus_only` when the bridge was already up; `keep_route` when it was re-spawned and the tab needs the new token). Fallback: the static `file://` snapshot with `retrato file:// — ./brain serve liga os comandos (e o --open passa a abrir o vivo)` | `render.py:187-267` |
| `Abrir o Brain.command` | Repo-root `sh` script for a Finder double click: if the folder has no `.git` (GitHub ZIP) it runs `git init`, sets `origin` to the public framework repo and `git fetch` (network read), then `exec sh install.sh`; without git it goes straight to `install.sh` | `Abrir o Brain.command:1-36` (the first 36 lines as printed; the installer belongs to slice 06) |

<!-- CONTINUE -->
