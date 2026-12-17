> **Status: partial — sections 1 and 2.A.1–2.A.7 are written (watch.toml, snapshot, RAW archive, repos, runner and the nightly routine, permissions, media readers); the skills part and sections 3–7 are missing (see `spec/07`).** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# Brain v2 inventory — slice 07: pipeline, agent skills, connectors, nightly runner (the agent contract)

Source: clean clone `sbf` at commit 0399292 (v2.63.4). All `file:line` references are relative to the clone root.
Prose is English; product strings are quoted verbatim in Portuguese. In v3 the agent stops shelling out to `./brain`
and calls typed MCP tools, so this file is written as the **agent contract**: what each skill reads, which commands it
runs in which order, what it writes, and the MCP tool that replaces each command.

## 1. Scope read

| File | Lines | Bytes | Read in full? |
|---|---:|---:|---|
| `brainlib/watch.py` | 704 | 32285 | yes |
| `brainlib/repos.py` | 387 | 19441 | yes |
| `brainlib/runner.py` | 611 | 29760 | yes |
| `brainlib/perms.py` | 235 | 10382 | yes |
| `brainlib/snapshot.py` | 207 | 10170 | yes |
| `brainlib/rawsort.py` | 174 | 7403 | yes |
| `brainlib/video.py` | 289 | 13434 | yes |
| `brainlib/pdf.py` | 276 | 11376 | yes |
| `brainlib/swift.py` | 48 | 1927 | yes |
| `commands/*/SKILL.md` (29 files, 1 049 lines, 78 KB; per-file table in §2.B) | — | — | yes (P4-05, at `cedf8dd`: each ported or dropped, per file in [`../../../plan/checklists/P4-05.md`](../../../plan/checklists/P4-05.md)) |
| `.claude/commands/*.md` (25 files, 5 lines each) | 125 | ~6 100 | yes (P4-05: five-line wrappers passing `$ARGUMENTS` to a skill; the prompts' `pedido` argument) |
| `guides/commands.md` | 1385 | 78404 | GUIDE-COMMANDS-STATUS-PLACEHOLDER |
| `guides/user-guide.md` | 1081 | 68345 | GUIDE-USER-STATUS-PLACEHOLDER |
| `AGENTS.md` (constitution, context) | 487 | 33291 | AGENTS-STATUS-PLACEHOLDER |

Adjacent code consulted only where the slice's behaviour is implemented outside the nine owned modules (the `agent`
sub-commands, `config.is_external_write`, `harvest.begin_agent_window`, `notes.ensure_daily_brief`, the ⚡ job runner)
is cited inline with `file:line` and listed in §1.1 at the end of this section's addendum.

## 2. Feature inventory

Part A covers the nine code modules (connectors, snapshots, RAW, runner, permissions, media). Part B covers the 29
agent skills. Exit codes are those of `util.BrainError(code=…)`; the CLI prints the message and exits with that code.

### 2.A.1 `watch.py` — the observable universe (`config/watch.toml`)

**Rule of the file** (header written into every new file, `watch.py:22-26`):

```
# Universo observável do /update e do noturno.
# Fonte não listada aqui NÃO é puxada — sem exceção.
# Leituras passam pelos MCPs do agente; o resultado cai na inbox via:
#   ./brain snapshot --key <key> --prefix <kind>
# Hash idêntico ao último pull da mesma key = silêncio (nada escrito).
```

The file is owner-owned (in `config/`, outside git). The module edits only `[[source]]` blocks textually; comments,
commented examples and other tables survive (`watch.py:1-6`, block finder `watch.py:57-73`). Every mutation re-parses
the whole resulting TOML before writing (`_commit`, `watch.py:339-354`), writes atomically and preserves the file mode.

#### watch.toml schema

| Field | Type | Required | Validation / meaning | Where |
|---|---|---|---|---|
| `key` | string | yes | `^[a-z0-9][a-z0-9._-]{0,63}$`; unique across the file; it is the connector id in the ledger (`connector.*` event `id`) and the `snapshot:<key>` state slot | `watch.py:20`, `:345-350`, `:379-385` |
| `kind` | string | yes (cannot be unset) | free string — **not** validated against `KINDS`; `KINDS` only feeds UI pickers | `watch.py:382-383`, `:407-408`, `:477-480` |
| `enabled` | bool | no (default true) | accepts `true/1/sim`, `false/0/nao/não` (strings coerced); other value → `enabled inválido: … (use true ou false)` exit 4 | `watch.py:86-99`, `:121-132` |
| `window` | string | no (default `1d` at read time) | `auto` or `^(\d{1,3})([hdw])$` non-zero (`12h`, `1d`, `2w`); else `window inválida: … (use auto, 12h, 1d, 2w…)` exit 4 | `watch.py:34-35`, `:151-159`, `:173` |
| `channel` | string | no | Slack channel/DM for kind `slack` (free text) | `watch.py:27` |
| `jql` | string | no | Jira query for kind `jira` (built by `jira_jql`) | `watch.py:27`, `:551-559` |
| `doc` | string | required for `drive-doc` | Drive URL or id; stored as the bare id (`/d/<id>`, `/folders/<id>`, `?id=<id>`, or `^[A-Za-z0-9_-]{10,}$`); else `doc: cole a URL ou o id do Drive (recebi …)` exit 4 | `watch.py:29-30`, `:142-148`, `:468-474`, `:566-573` |
| `folder` | string | no | same Drive id normalisation as `doc` (kind `drive`) | `watch.py:142-143` |
| `link` | string | no (drive-doc only) | must be an existing `PROC-####` or `OPP-####` in the ledger; else `link: … não existe no ledger (PROC-… ou OPP-…)` exit 4 | `watch.py:574-576` |
| `exclude` | list of strings | no | comma-separated string or list → TOML array; empty dropped | `watch.py:133-138` |
| `note` | string | no | free text | `watch.py:27` |
| `path` | string | required for `github` | folder holding the local clones (`~` expanded) | `repos.py:119-120`, `:327` |
| `fetch` | string | no (github; default true) | false when in `{0,false,nao,não,no,off}` | `repos.py:40`, `:333` |
| `cloud` | string | no (jira) | Atlassian site parsed from a pasted URL (`jira_cloud`) — set by the UI form, not by the CLI | `watch.py:509-515` |
| any other | string | no | name must match `^[a-z][a-z0-9_]{0,31}$` else `campo inválido: … (minúsculas, números e _)` exit 4; value stored as trimmed string; empty values are dropped | `watch.py:21`, `:114-120`, `:139` |

Serialisation order on `add`: `key, kind, enabled, window, channel, jql, doc, link, exclude, note`, then the rest
alphabetically (`watch.py:27`, `:364-366`). Strings are JSON-escaped TOML basic strings (`watch.py:102-111`).

#### Source kinds (`KINDS`, `watch.py:477-480`)

| kind | Picker label (verbatim) | Windowed? | Typical fields | MCP read tools the agent needs (from the skills, §2.B) | Snapshot prefix → RAW type (`rawsort.py:24-28`) |
|---|---|---|---|---|---|
| `gmail` | `gmail · e-mails` | yes | `window`, `note`, query fields via `--set` | Gmail search/list threads + read thread | `gmail` → `connectors` |
| `gcal` | `gcal · agenda` | yes | `window` | Calendar list events | `gcal` → `connectors` |
| `slack` | `slack · canal ou DM` | yes | `channel`, `window`, `exclude` | Slack read channel / read thread / search | `slack` → `slack` |
| `slack-dm` | `slack-dm · DMs e grupos do Slack` | yes | `window`, `exclude` | Slack search (DMs/MPIMs) + read channel | `slack` → `slack` |
| `drive` | `drive · pasta` | yes | `folder`, `window` | Drive list folder / search files (metadata) + export/read file | `drive` → `connectors` (`drive-…-meet-…` text/transcript → `meetings`) |
| `drive-doc` | `drive-doc · doc, planilha ou slides` | **no** (re-read on `modifiedTime` change) | `doc`, `link`, `note` | Drive metadata search (one batched call) + export doc | `drive` → `connectors` |
| `jira` | `jira · épico, board, projeto…` | yes | `jql`, `cloud`, `window` | Jira/Atlassian JQL search + get issue | `jira` → `connectors` |
| `github` | `github · clones git locais` | **no** (exact: git tips) | `path`, `fetch` | none — local `git` via `brain repos pull` | `github` → `github` |
| `granola` | `granola · reuniões e transcrições` | yes | `window` | Granola list meetings + get transcript | `granola` → `meetings` |

`NO_WINDOW = {drive-doc, github}` (`watch.py:481`). `databricks` is a known snapshot prefix (→ `connectors`) with no
entry in `KINDS` (`rawsort.py:25`).

#### Windows (`watch since`, `watch.py:162-185`)

The LLM never computes dates; it asks `brain watch since KEY [--json]`.

| Case | Start of window | `why` string (verbatim) |
|---|---|---|
| fixed window (`12h`, `1d`, `2w`) | now − window | `janela fixa {spec}` |
| `auto`, source has a successful pull | `max(last_ok − 2h, now − 14d)` | `desde o último pull ({last_ok[:16]}), com 2h de sobreposição` |
| `auto`, never pulled | now − 7d | `primeiro pull — 7d para trás` |

Constants `AUTO_FIRST=7d`, `AUTO_MAX=14d`, `AUTO_OVERLAP=2h` (`watch.py:36-38`). Only a successful pull moves
`last_ok`, so consecutive failures widen an `auto` window on their own. Default when `window` is absent is `1d`
(`watch.py:173`). Output JSON: `{key, window, since (ISO seconds), epoch, jql ("%Y/%m/%d %H:%M"), hours, why}`
(`watch.py:184-185`); text form `since=… · epoch=… · jql="…" · {hours}h · {why}` (`watch.py:642`). Refusals:
`fonte '{key}' não está no watch.toml` (exit 3), `fonte '{key}' está desligada no watch.toml` (exit 3).

#### Commands

| Command | Behaviour | Messages (verbatim) | Where |
|---|---|---|---|
| `watch list [--json]` | prints `key\tkind\t{desligada · }field=value · …`; JSON adds resolved `enabled` | empty: `nenhuma fonte em config/watch.toml — \`brain watch add KEY --kind gmail\`` | `watch.py:626-636` |
| `watch add KEY --kind K [--window W] [--note N] [--set f=v]…` | validates key/fields, `check_fields` (drive-doc rules), appends block, creates the file with the header if missing | `✓ fonte {key} adicionada ao watch.toml — o /update passa a puxá-la`; refusals: `key inválida: … (minúsculas, números, '.', '_' e '-'; ex.: slack-time-dados)`, `a fonte precisa de \`kind\` (gmail, slack, gcal, drive, jira…)`, `já existe uma fonte com a key '{key}'` (all exit 4); `use campo=valor (recebi …)` exit 1 | `watch.py:377-392`, `:614-621`, `:682-686` |
| `watch edit KEY [--rename NEW] [--kind] [--window] [--note] [--set f=v]… [--unset f]…` | in-place edit of the block keeping trailing comments on edited lines (`_split_value`); new fields inserted after the last non-blank line of the block | `✓ fonte {key} atualizada` + ` · o histórico de pulls fica na key antiga` on rename; refusals: `` `key` e `kind` são obrigatórios e não podem ser removidos `` (4), `fonte '{key}' não está no watch.toml` (3) | `watch.py:395-428`, `:687-697` |
| `watch remove KEY` | removes the block (and the blank separator line) **and** records `connector.forgotten` so the pull record leaves the Fontes list; works for an "avulsa" key that only exists in the ledger | `✓ fonte {key} removida do watch.toml — o /update deixa de puxá-la (snapshots e ledger ficam; o registro de pulls sai da lista)` / `✓ fonte avulsa {key} tirada da lista (snapshots e ledger ficam; um novo pull a traz de volta)`; `fonte '{key}' não está no watch.toml nem no registro de pulls` (3) | `watch.py:431-465`, `:698-704` |
| `watch since KEY` | see Windows | — | `watch.py:637-642` |
| `watch docs [--revs FILE\|-] [--json]` | batch check of every enabled `drive-doc`: without `--revs` lists `{key, doc, last_rev}` so the agent makes ONE Drive metadata search; with `--revs` classifies each: `mudou` / `nunca-lido` (→ `read`), `inalterado`, `sem-metadado` (→ `missing`), `doc-invalido` (→ `invalid`). Writes nothing | `{n} fonte(s) drive-doc — passe os ids ao Drive (uma busca de metadados) e rode \`brain watch docs --revs <json>\``; `{n} fonte(s) drive-doc · ler {a} · inalteradas {b} · sem metadado {c} · doc inválido {d}`; `entrada não é JSON (…)` (2); `esperava {id: modifiedTime} ou uma lista [{id, modifiedTime}]` (2) | `watch.py:255-302`, `:643-664` |
| `watch folders KEY [--file F] [--margin 3d] [--full] [--json]` | decides which sub-folders of a `drive` folder source to descend: skip only when the call date parsed from the folder name is older than `since − margin` **and** the folder's `modifiedTime` is older than `since`; no date in the name → descend; invalid `modifiedTime` → descend + warning | row reasons: `varredura completa`, `sem data no nome`, `call dentro da janela`, `call anterior à janela`, `pasta modificada desde o último pull`, `modifiedTime inválido — descendo por segurança`; header `{key} · desde … (corte …, margem …) · descer N · pular M`; `esperava uma lista JSON de subpastas [{id, name, modifiedTime?}]` (2); `margem inválida (use 12h, 3d, 1w…)` (4) | `watch.py:188-252`, `:665-681` |

All three mutating commands refuse under `BRAIN_NIGHTLY`: `watch {op}: proibido no noturno — o universo observável é
decisão do dono, presente` (exit 4) (`watch.py:369-374`). Note that `forget` reports itself as op `remove`
(`watch.py:448`).

**Folder-name timestamps** (`name_timestamp`, `watch.py:188-208`): `YYYY[/-]MM[/-]DD[ T_]HH[:h.]MM` or
`DD[/-]MM[/-]YYYY…`, local timezone, time optional.

**Jira helpers** used by the UI forms (`watch.py:503-559`): scopes `mine`, `epic`, `project`, `board`, `filter`, `jql`
with labels `meus cards (atribuído, reporter ou observador)`, `épico (os filhos dele)`, `projeto`,
`board (o projeto do board)`, `filtro salvo`, `JQL livre`. `jira_base` turns a pasted key/URL into JQL
(`parent = OPS-123`, `filter = 123`, `project = OPS`, or `(assignee = currentUser() OR reporter = currentUser() OR
watcher = currentUser())`); `jira_jql` appends `AND updated >= -1d` (window mode — the `/update` replaces it with the
`watch since` value) or `AND statusCategory != Done ORDER BY key` (mode `state`). Refusals (exit 4): `escreva a JQL`,
`cole a chave ou a URL`, `épico: não achei uma chave como OPS-123 em …`, `filtro: cole a URL do filtro ou o id numérico
(recebi …)`, `board: cole a URL do board (…/projects/OPS/boards/12) — o id sozinho não diz o projeto`,
`project: cole a chave (OPS) ou a URL do projeto`, `escopo do jira desconhecido: …`.

**Playbook / one-pager sources** (`watch.py:562-611`): `doc link --kind playbook|one-pager --watch` creates or updates
a stable `drive-doc` source keyed `{kind}-{target.lower()}` (e.g. `playbook-proc-0003`, `one-pager-opp-0007`) with
`link = target`, `note = "{kind} de {target}"`; `unlink_playbook` removes the source and forgets the connector.
`broken_links` feeds `doctor` with drive-doc sources whose `link` no longer exists.

**Source status** for UI ordering (`source_status`, `watch.py:484-502`): disabled → `desligada` (bucket 2);
`consecutive_failures > 0` → `{n} falha(s)` (bucket 0); never pulled → `nunca puxada` (bucket 0); windowed source whose
`last_ok` is older than `max(window × 1.5, window + 6h)` → `atrasada` (bucket 0); else healthy (bucket 1). `auto`
windows and `NO_WINDOW` kinds are never `atrasada`.

### 2.A.2 `snapshot.py` — "snapshot before use"

`brain snapshot --key K [--prefix P] [--ext md|json|txt|csv] [--file F | stdin] [--item ID] [--rev R] [--name N]
[--check] [--empty] [--fail MSG]`. The agent reads a source through MCP and hands the raw result here.

| Path through `take` | Condition | Effect | Result / message | Where |
|---|---|---|---|---|
| bad extension | `ext` not `^[A-Za-z0-9]{1,10}(\.[A-Za-z0-9]{1,10})?$` | nothing | `--ext inválida: … (só letras e números, ex.: md, json, txt)` exit 2 | `snapshot.py:29`, `:87-89` |
| rev unchanged | `--rev` equals stored `rev` of the slot | `connector.pulled {changed:false, rev}` (subject to heartbeat rule) | `✓ {label}: revisão {rev} já lida (nada escrito)` — the CLI does not even read stdin in this case | `snapshot.py:103-105`, `:193-194`, `:204-205` |
| empty content | `content.strip()` empty | `connector.failed {error:"conteúdo vazio (o MCP não devolveu nada)"}` | `⚠ {label}: conteúdo vazio — registrado como falha` | `snapshot.py:106-109`, `:198-199` |
| identical hash | `sha(_normalize(content))` equals stored hash | state `rev` refreshed if given; `connector.pulled {changed:false}` | `✓ {label}: sem novidades (hash idêntico — nada escrito)` | `snapshot.py:110-116`, `:206-207` |
| twin (items only) | another `snapshot:*` slot already holds this hash | slot points at the twin's path with `alias`; `connector.pulled {changed:false, alias}` | `✓ {label}: mesmo conteúdo já guardado em {alias} (nada escrito)` | `snapshot.py:41-46`, `:117-123`, `:202-203` |
| new content | otherwise | exclusive-create file in `vault/RAW/inbox/`; state slot updated; `connector.pulled {changed:true, snapshot:<rel path>[, captured_at]}` | `✓ {label}: novidades → {path} (rode /dump)`; optional stderr warning `⚠ prefixo '{slug}' não classifica no RAW — o arquivo vai para a pasta da extensão (documents/, notes/…). Prefixos que classificam: …` | `snapshot.py:124-166`, `:128-130`, `:196-201` |

Other modes: `--check` (requires `--rev`, else `--check pede --rev (a revisão atual do item, ex.: modifiedTime)` exit 2)
prints `inalterado: {label}` or `mudou: {label}`; when unchanged **and** the connector has open failures it records a
healthy pull so the error chip clears (`snapshot.py:172-182`). `--fail MSG` records `connector.failed {error}` and
prints `✓ falha registrada em {key} ({n} seguidas)` + ` — ESCALAR ao dono` when `n >= 2` (`snapshot.py:183-188`).
`--empty` records `connector.pulled {changed:false, empty:true}` and prints `✓ {label}: janela sem novidades (pull
registrado, nada escrito)` (`snapshot.py:189-192`).

**Hash**: `util.sha` of the content with every line starting `_pull:` removed and the result stripped
(`snapshot.py:33-34`, `:110`) — the pull timestamp line the agent writes at the top of a snapshot never changes the hash.

**State slot** in `vault/.state.json` (read-modify-write under `util.locked_state`, `snapshot.py:90-92`):
`snapshot:<key>` or `snapshot:<key>#<item>` → `{hash, at, path[, rev][, captured_at][, alias]}`
(`snapshot.py:37-38`, `:119-120`, `:151-157`).

**File name** (`snapshot.py:125-137`): `slug = slugify(prefix or key.split("-")[0], 16)`; parts = `[slug]` +
`[slugify(key, 40)]` (32 when an item is present; omitted when `with_key=False`, used by repos) +
`[slugify(name or item, 24)]` (48 when `with_key=False`). Without `captured_at`:
`<parts joined by ->-<YYYY-MM-DDTHHMMSS>.<ext>`; with `captured_at`: `<YYYY-MM-DD>-<parts>.<ext>` and the file's
atime/mtime are set to the capture time (`snapshot.py:136`, `:147-149`). Collisions add `-2`, `-3`… before the
extension; the file is opened with mode `"x"` (never follows a planted symlink, never overwrites)
(`snapshot.py:139-146`). A trailing newline is added if missing.

**Heartbeat rule** (`snapshot.py:30`, `:49-59`): an unchanged **item** pull is not written to the ledger when the
connector is healthy and its `last_ok` is younger than 5 minutes — folder sources with hundreds of items do not flood
the ledger. An unchanged pull is always recorded when the connector has open failures.

`captured_at` is an API-only parameter (not a CLI flag): string or datetime, coerced to the instance timezone;
`captured_at inválido: …` exit 2 (`snapshot.py:68-80`).

### 2.A.3 `rawsort.py` — RAW archive by type

Layout: `vault/RAW/<ano>/<mês>/<tipo>/<arquivo>`. Moving is the only operation; content and name never change
(`rawsort.py:1-9`).

Types (`TYPES`, `rawsort.py:21`): `slack, meetings, documents, videos, artifacts, notes, images, connectors, github, misc`.

Classification (`classify`, `rawsort.py:49-71`), first match wins:

| # | Rule | Type |
|---|---|---|
| 1 | name starts with `.` | `misc` |
| 2 | name matches `-YYYY-MM-DD-note(-N)?.md` (notes created by `brain note add`) | `notes` |
| 3 | first `-`-separated token is a snapshot prefix: `slack`→`slack`; `jira`/`gmail`/`gcal`/`drive`/`databricks`→`connectors`; `github`→`github`; `granola`→`meetings`; any type name is also a prefix (`connectors-*.md` → `connectors`) | per table |
| 3a | exception: prefix `drive` **and** `-meet-` in the name **and** extension in `.md .txt .vtt .srt` **and** not a listing (`-pasta-`, `-listagem-`, `-gravacoes-YYYY-MM-DDT`) | `meetings` |
| 4 | `.vtt`, `.srt` | `meetings` |
| 5 | `.mp4 .mov .m4v .mkv .webm .avi .m4a .mp3 .wav .aac .ogg .flac` | `videos` (audio included) |
| 6 | `.html .htm` | `artifacts` |
| 7 | `.png .jpg .jpeg .gif .webp .heic .svg .tiff .bmp` | `images` |
| 8 | `.pdf .doc .docx .ppt .pptx .xls .xlsx .odt .rtf .txt .md .csv .key .pages .numbers` | `documents` |
| 9 | anything else | `misc` |

| Command | Behaviour | Messages | Where |
|---|---|---|---|
| `raw archive [FILES…] [--type T] [--date AAAA-MM-DD] [--json]` | moves named inbox files (or everything in the inbox that is a file and not hidden; `.keep.md` skipped) to `RAW/<Y>/<M>/<type>/`; **year/month come from `--date`, default today** (not from the file); name collision → `stem-2.ext`, `-3`… | per file `✓ {type:<10} {from} → {to}` then `{n} arquivo(s)`; refusals `tipo inválido: {t} (use slack, meetings, …)` (3), `{n}: não é um arquivo da inbox` (3) | `rawsort.py:74-110`, `:155-174` |
| `raw sort [--dry-run] [--json]` | one-off migration of files loose in `RAW/<Y>/<M>/` into type folders; destination exists → skipped with `destino já existe`; writes `vault/logs/raw-sort-<ts>.jsonl` | `·`/`!`/`✓` per file; `(simulação) {n} arquivo(s)` | `rawsort.py:113-136` |
| `raw where PATH` | resolves a `RAW/…` path stored in the ledger to where the file is today: exact path, else search by file name inside the same `RAW/<Y>/<M>/` (or all of RAW when the stored path is an inbox path), never returning an inbox hit; refuses absolute paths and `..` | prints the vault-relative path; `{path}: não consta no RAW` (3) | `rawsort.py:139-152`, `:162-166` |

`KIND_FOLDER` maps `brain artifact --kind` to a folder (`reuniao`/`reunião`→`meetings`, `documento`→`documents`,
`nota`→`notes`; `conector` depends on the prefix) (`rawsort.py:46`).

### 2.A.4 `repos.py` — local git clones (`kind = "github"`)

`brain repos pull KEY [--fetch|--no-fetch] [--full] [--json]` and `brain repos list KEY [--json]`.

| Aspect | Behaviour | Where |
|---|---|---|
| Discovery | `path` itself if it has `.git`; otherwise non-hidden children with `.git`, and one level deeper (`<org>/<repo>`). Repo name = path relative to the root | `repos.py:124-134`, `:285` |
| Read-only guarantee | only `fetch --all --prune --tags --quiet`, `for-each-ref`, `log`, `diff-tree`, `ls-tree`, `show`, `rev-list`, `rev-parse`, `cat-file`, `remote get-url`; never pull/merge/checkout/push; env `GIT_TERMINAL_PROMPT=0`, `GIT_OPTIONAL_LOCKS=0`, `GIT_PAGER=cat`, `-c core.fsmonitor=false` | `repos.py:14-15`, `:54-59`, `:290` |
| Timeouts | 30 s per git call, 120 s for fetch, 120 s for log/diff-tree | `repos.py:38-39`, `:186`, `:203` |
| Fetch failure | not fatal: snapshot uses local data, header says `fetch: falhou (dados locais)`, row warning `fetch falhou: …` | `repos.py:288-293` |
| "New" definition | tips = sorted unique object names of `refs/heads`, `refs/remotes`, `refs/tags`. Same tips as stored → `connector.pulled changed:false`, no file. Otherwise commits reachable from today's tips and not from the stored tips that still exist | `repos.py:137-139`, `:295-304` |
| Full read | first pull, `--full`, or all old tips vanished (force-push): up to 500 commits + file tree (≤1000 entries) + content of docs (`.md .markdown .txt .rst .adoc` or `readme*`, README first; ≤400 lines each, ≤6000 lines total) at the upstream of the current branch (or `HEAD`) | `repos.py:30-37`, `:158-163`, `:226-250`, `:305-308` |
| Incremental read | ≤200 commits; per commit ≤25 files and ≤15 body lines | `repos.py:30-34`, `:270-279` |
| Snapshot | `snapshot.take(key, text, prefix="github", item=<repo>, name=<repo>, with_key=False)` → inbox file `github-<repo slug ≤48>-<ts>.md` → RAW type `github` | `repos.py:313-314` |
| State | `repos:<key>#<repo>` → `{tips:[…], at}` in `.state.json`, under the same lock as the snapshot | `repos.py:46-47`, `:294-321` |
| Credentials | `https://user:token@host` is scrubbed to `https://host` in remote URLs and git error lines | `repos.py:42`, `:69`, `:155` |
| File names | read as bytes with `-z`, decoded with `surrogateescape`, shown escaped (`\udce9`, `\x09`) so a non-UTF-8 name can neither change identity nor break the Markdown | `repos.py:86-110` |
| Failure accounting | folder missing / no repos → `connector.failed` (`pasta não existe: …` / `nenhum repositório git em …`); **all** repos erroring → one `connector.failed` with `repo: error; …` (≤500 chars); a single failing repo among healthy ones only shows in the output | `repos.py:328-344` |

Snapshot format (verbatim skeleton, `repos.py:253-280`):

```
# GitHub · <repo> — commits novos            (or: — leitura completa)

_pull: <ISO now> · desde o último pull · fetch: sim

- repo: <repo> (local: <dirname>)
- remoto: <url or —>
- branch: main · upstream origin/main (atrás 0 / à frente 0)     (or: main · sem upstream)
- commits: 3                                  (+ " (mostrando os 200 mais recentes; há mais)")

## <short> — <subject>
- autor: <name> <email> · data: <ISO> · refs: <decorations>
- arquivos (2): M brainlib/x.py · A docs/y.md
> body line…
```

A full read inserts `## Árvore de arquivos (<ref>, N arquivos)`, `## Documentos (N)` with each doc fenced in four
backticks, then `## Histórico completo (N commits)` (or `## Histórico (N commits mais recentes; teto de 500)`) with
commits as `###`. `how` values: `desde o último pull`, `primeira leitura — repositório inteiro`,
`--full — repositório inteiro`, `pontas antigas sumiram (force-push?) — repositório inteiro`, `repo sem commits`.

CLI lines: `✓ {repo}: leitura completa ({n} commits + árvore + documentos) → {path} (rode /dump)`,
`✓ {repo}: {n} commit(s) novo(s) → {path} (rode /dump)`, `✓ {repo}: sem novidades`, `⚠ {repo}: {erro}`,
`⚠ {key}: todos os repositórios falharam — registrado como falha` (`repos.py:371-387`). Refusals: `fonte '{key}' é
kind=…, não 'github'` (4), `fonte '{key}' precisa de \`path\` (pasta com os clones, ex.: ~/Github/)` (4), `git não
encontrado no PATH` (5), `git {cmd} passou de {n}s` (5), `git {cmd}: {last stderr line}` (5).

### 2.A.5 `runner.py` — nightly routine, agent presets, scheduling

#### The nightly routine (`brain nightly [--skip-agent]`, `runner.py:294-392`)

Every step runs inside `step(name, fn)`: an exception sets `ok = False`, stores `falhou: {e}` for that step and the
routine **continues** (`runner.py:300-309`). Steps in execution order:

| # | Step key (verbatim, as stored in `run.completed.data.steps`) | What runs | Result string | Where |
|---|---|---|---|---|
| 0 | — (not a step) | `perms.try_sync(inst)` — refresh `.claude/settings.local.json` | — | `runner.py:311-312` |
| 1 | `serviços` | `services.ensure(inst, reason="nightly", install=False)` (bring the local services up; never installs) | label | `runner.py:313-314` |
| 2 | `render` | `render.render_all(brain)` — always, no LLM | first line of the render summary | `runner.py:315` |
| 3 | `agente` (skipped with `--skip-agent`) | `harvest.begin_agent_window(inst, "nightly", strict=True)` → `run_agent` → `harvest.end_agent_window`; then `brain.reload()` | `{name} ok` (+ ` (fallback: …)`) or `nenhum agente headless encontrado — inbox espera o primeiro chat do dia` | `runner.py:316-327`, `:266-291` |
| 3b | `fontes MCP` (informational) | when the agent that ran is not `claude` and there are watch sources or `[runner].allow` rules | `{agent} não recebe [runner].allow — a leitura das fontes depende dos conectores do próprio {agent}` | `runner.py:324-326`, `:199-217` |
| 4 | `foco` (only if focus plans exist) | `focus.sync(brain)` | `{n} blocos de ações fechadas removidos` | `runner.py:328-330` |
| 5 | `memória` (only if `[memory].engine == "hindsight"`) | `memory.sync(brain)` | `{sent} enviados, {remaining} pendentes` (+ `, {n} reenviados por retain falho`) | `runner.py:331-334` |
| 6 | `memória autenticação` (same condition) | `providers.auth_state`; when `pending`, opens ONE owner task `Reautenticar a memória ({provider}) — {fix}` (`action.opened`, `by: agent`, `prov: observado`, `source: nightly`, `origin: nightly`, `due_none_reason: "reautenticação pede o dono presente (login/token) — rode o comando do título"`), deduped by exact title among open actions | `autenticada` / `não verificada (servidor fora do ar?)` / `verificação manual` / `não é assinatura` / `pendente — tarefa aberta nas Tarefas` / `pendente — tarefa já aberta nas Tarefas` | `runner.py:335-358` |
| 7 | `backup` (only if `[backup].enabled` and today's ISO weekday == `[backup].weekday`) | `backup.run(brain)` | backup result | `runner.py:359-362` |
| 8 | `brief` | `notes.ensure_daily_brief(brain)` — if `FRESH/notes/brief.md` is not from today, writes a quiet brief `Sem novidades desde a última atualização.` with `empty=True`; never overwrites a brief the agent wrote today | `ok` (agent wrote one) / `sem novidades` | `runner.py:364-371`, `notes.py:290-295` |
| 9 | `atualização` (informational, not a `step`) | `upstream.check_update(inst, force=True)`; all exceptions swallowed ("sem rede no noturno é normal") | `{n} commits disponíveis — brain update` | `runner.py:382-388` |
| 10 | `render final` | `render.render_all(brain, window=<agent window>)`; harvest warnings titled `colheita` are logged and counted in step `colheita`: `{n} alteração(ões) absorvida(s) na janela do agente` | first line of the render summary | `runner.py:373-380`, `:389` |
| 11 | — | ledger event `run.completed` id `nightly`, `by: system`, `data: {ok, steps}`; prints `✓ noturno: step: result · …` (or `⚠ noturno: …`) | — | `runner.py:390-392` |

Logs: `vault/logs/nightly.log` (one header `──── nightly <ISO> ────`, then `✓ step: result` / `✗ step: error` + 3-frame
traceback, `runner.py:232-235`, `:298-309`); `vault/logs/nightly-agent.log` (raw agent stdout+stderr, header
`──── <ISO> · <argv0> ────` per attempt, `runner.py:245-257`); `vault/logs/cron.log` (stdout/stderr of the scheduled
job, `runner.py:545-546`, `:608-609`).

#### Running the agent (`run_agent`, `runner.py:266-291`)

* Environment: the parent environment plus `BRAIN_NIGHTLY=1` and `BRAIN_AGENT=1` (`runner.py:270`). `cwd` = instance
  root; stdin = `/dev/null`; timeout = `[runner].timeout_min × 60` (default 45 min, `config.py:83`).
* Prompt = `NIGHT_PROMPT.format(base=[runner].prompt)`, default base `/update` (`runner.py:55-62`, `:137`). The
  suffix (verbatim): `— MODO NOTURNO: o dono não está presente. Permitido: ler fontes pelas ferramentas MCP de LEITURA
  listadas no config/watch.toml, gravar snapshots (./brain snapshot), processar a inbox (/dump) e registrar fatos com
  ./brain. PROIBIDO: qualquer ferramenta MCP de escrita (enviar mensagem, criar canvas/doc, mover card), aprovações,
  envios, publicações e mudanças de PLANNING. Única exceção: a porta oppdrive (pastas de oportunidade no Drive), se
  ligada — criar pasta/one-pager dentro da raiz, manter o Resumo (tabelas) igual ao Brain só pelos intervalos brain:*
  do plano do \`brain oppdrive sync\` e deixar SUGESTÕES (writeMode SUGGEST) no Detalhamento; nunca editar fora do
  Resumo, apagar, renomear ou mover; siga commands/opportunity/SKILL.md. Na dúvida, não faça — registre uma proposta.`
* Candidates (`agent_candidates`, `runner.py:133-144`): `[runner].command` set → only it (shlex-split, `{prompt}`
  substituted); `agent = "none"` → none; `agent = "auto"` → `AUTO_ORDER = cursor, claude, codex, agy, gemini` filtered
  by binary on PATH; a named agent → it first, then (if `[runner].fallback`, default true) the rest of `AUTO_ORDER`.
* **Only `claude` may run at night** (`NIGHTLY_SAFE_PRESETS`, `runner.py:44`, `:260-263`): every other preset is
  skipped with `preset {name} não tem modo restrito — noturno não sobe com bypass`. If no candidate was attempted the
  step fails with those messages (`runner.py:289-290`). A custom `[runner].command` is **not** subject to this check
  (its name is `command`, not in `PRESETS`).
* Fallback rule: exit code 0 → done. Non-zero **and** the footprint changed (ledger file size or inbox file names,
  `_footprint`, `runner.py:238-242`) → hard failure `{name} saiu com código {rc} depois de começar — {why}
  (vault/logs/nightly-agent.log)` — no fallback after work started. Non-zero with no footprint change → next candidate.
  All failed → `nenhum agente conseguiu rodar: … (vault/logs/nightly-agent.log)`. A timeout raises (it ran for real;
  no fallback) (`runner.py:281-291`).
* `failure_reason` picks the first log line matching the auth regex (`authenticat|not logged in|log ?in required|
  please log ?in|sign ?in|unauthori[sz]ed|\b401\b|api[ _-]?key|credential`), else the last non-empty line, ≤160 chars
  (`runner.py:152`, `:161-165`).

#### Presets and tool allow-lists

| Preset | argv template (`runner.py:46-53`) | Bypass flag stripped when `night=True` (`runner.py:38-43`, `:120`) |
|---|---|---|
| `cursor` | `cursor-agent -p --force --output-format text {prompt}` | `--force` |
| `claude` | `claude -p {prompt} --permission-mode acceptEdits --allowedTools Read Grep Glob "Bash(./brain *)" "Bash(./brain)"` | — |
| `codex` | `codex exec --full-auto {prompt}` | `--full-auto` |
| `agy` | `agy -p {prompt} --dangerously-skip-permissions` | `--dangerously-skip-permissions` |
| `gemini` | `gemini -p {prompt} --yolo` | `--yolo` |

| Constant | Value | Used for | Where |
|---|---|---|---|
| `CLAUDE_TOOLS` | `Bash, Read, Edit, Write, Glob, Grep, NotebookEdit, WebFetch, WebSearch, Task` | the owner's **interactive** session (`.claude/settings.json` `allow`) | `runner.py:25-27`, `perms.py:52` |
| `HEADLESS_TOOLS` | `Read, Grep, Glob, Bash(./brain *), Bash(./brain)` | headless presets (nightly and ⚡ actions): read + `./brain` only; no unrestricted Bash, no Edit/Write/NotebookEdit/WebFetch/WebSearch/Task | `runner.py:28-30` |
| `HEADLESS_ENV_DENIES` | `Bash(env *)`, `Bash(*env -u*)`, `Bash(printenv*)` | the child cannot clear `BRAIN_AGENT` or inspect the env | `runner.py:31-36` |
| `MCP_WRITE_DENY_PATTERNS` | for Slack (`mcp__slack__`, `mcp__claude_ai_Slack__`) × `send post create update delete write reply`; Gmail × `send create delete trash modify update write`; Calendar × `create update delete move patch`; Drive × `create update delete move write share upload`; GitHub × `create update delete push merge write` — as `{server}*{verb}*` | `--disallowedTools` | `runner.py:65-81` |

For the `claude` preset, `preset_argv` (`runner.py:114-130`) inserts `--model [runner].model` (default
`claude-haiku-5-5`, `config.py:85`) right after the binary, inserts `--disallowedTools perms.DENY +
HEADLESS_ENV_DENIES + MCP_WRITE_DENY_PATTERNS` (minus patterns that match an `[oppdrive].tools` entry) before the
variadic `--allowedTools`, and appends `filtered_mcp_allow(cfg, include_tui=False)` = `[runner].allow` +
`[oppdrive].tools` (only when the door is enabled and has a root), dropping any `mcp__` rule that
`config.is_external_write` flags and that is not a door tool (`runner.py:84-101`, `:220-229`).

`probe(name, cfg)` (`runner.py:168-196`): runs the real preset with prompt `Responda apenas: ok`, 60 s timeout, returns
`{name, ok, auth, reason}`; reasons `binário não encontrado no PATH ({name})`, `sem resposta em 60s`, or the
`failure_reason`. `LOGIN_HINT` per agent (`runner.py:154-158`): claude `abra \`claude\` num terminal e rode /login`;
cursor `cursor-agent login`; codex `codex login`; agy `abra \`agy\` num terminal e faça o login`; gemini `abra
\`gemini\` num terminal e escolha o login (ou defina GEMINI_API_KEY)`.

`mcp_gap` warning (`runner.py:199-217`): `o runner ativo é {a}: as regras MCP de leitura ([runner].allow) só valem
para o claude — as {n} fontes do watch.toml só são lidas no noturno se o {a} tiver os mesmos conectores configurados
nele (confira vault/logs/nightly-agent.log) ou com \`runner = claude\``.

#### Scheduling (`brain schedule install|remove|status [--time HH:MM]`, `runner.py:395-611`)

| Platform | Mechanism | Detail | Where |
|---|---|---|---|
| macOS with `launchctl` | per-instance LaunchAgent `~/Library/LaunchAgents/com.segundo-cerebro.nightly.<slug(root name,24)>-<sha1(root)[:8]>.plist` | `ProgramArguments [<root>/brain, nightly]`, `WorkingDirectory`, `EnvironmentVariables.PATH` = installer's PATH, `StartCalendarInterval {Hour, Minute}`, stdout/stderr → `vault/logs/cron.log`, `ProcessType Background`; `launchctl bootout` then `bootstrap gui/<uid>`; migrates an old crontab line and the legacy single-label plist `com.segundo-cerebro.nightly` | `runner.py:415-426`, `:505-557` |
| others | crontab line `M H * * * cd <root> && PATH=<installer PATH> ./brain nightly >> vault/logs/cron.log 2>&1 # segundo-cerebro nightly` | matched by marker + `cd <root> ` | `runner.py:395-412`, `:593-611` |

Default time `09:00` (`[runner].schedule`); `schedule = "off" | "nao-agendar" | "não-agendar"` with no explicit
`--time` turns `install` into a removal: `✓ agendamento desligado (schedule = …)` (`runner.py:453-461`, `:572-588`).
Messages: `✓ noturno agendado às {HH:MM} (launchd: {label})`, `✓ noturno agendado às {HH:MM} (crontab)`,
`✓ agendamento removido`, `launchd: {label} às HH:MM` (+ ` (plist existe, mas não carregado)`),
`não agendado — \`./brain schedule install --time 09:00\``, `↻ agendamento antigo (rótulo único da máquina) migrado
para o rótulo desta instância`. Refusals: `--time inválido: … (use HH:MM, ex.: 09:00)` exit 2; `launchctl bootstrap
falhou: …` exit 3; `crontab não encontrado — agende \`./brain nightly\` no agendador do seu sistema (launchd no macOS:
guides/user-guide.md §Noturno)` exit 3. Why launchd: cron on macOS runs outside the login session and `claude` exits
with "Not logged in"; a LaunchAgent also catches up a run missed while the Mac slept (`runner.py:443-446`).

#### ⚡ agent actions started from the UI (job lifecycle) — `serve.py:934-1045`, `tui/bridge.py:127-300`

| Stage | Behaviour | Where |
|---|---|---|
| Request | `POST /api/agent` `{action, arg?}`; refused in nightly mode (403 `o noturno nunca executa ações do agente pelo painel`); `action` must match a `store.SYS_OPS` entry with an `agent` key (by id `sys:ai-dump`, by `/dump`, or by `dump`); `arg` ≤ 1000 chars; required arg missing → 400 `argumento obrigatório para {/cmd}: {label}` | `serve.py:934-971` |
| Available actions | `/dump` (Processar a inbox), `/update` (Atualizar tudo), `/connect` (Puxar uma fonte), `/brief` (Brief do dia), `/week` (Cockpit da semana), `/gmail` (arg optional: `filtro ou janela`), `/slack` (arg required: `canal ou pessoa`), `/drive` (arg required: `termo ou id`), `/calendar` (arg optional: `janela`), `/recap`, `/upgrade`, `/init` | `tui/store.py:148-185` |
| Concurrency | exactly one running job: 409 `Já existe uma ação do agente em execução.`; finished jobs are GC'd after 1 h; a job "running" longer than `max(600, timeout_min×60+300)` s is flipped to `error`, rc 124, line `expirado: GC da ponte (job preso)` | `serve.py:974-991`, `:554-559` |
| Command | `bridge.agent_argv(cfg, prompt, run_id)`: prompt = `O dono está presente (sessão do TUI) e pediu esta tarefa. Id desta rodada: {run-YYYYMMDD-HHMMSS}. Dúvida que precisa do dono vira pergunta: \`./brain ask add "…" --run {id} --source …\` (não deixe só no relatório). ` + `/cmd arg`. For `claude`: adds `--model`/`--effort` from `[tui]`, `--output-format stream-json --verbose`, `--disallowedTools …`, and `filtered_mcp_allow(include_tui=True)` (so `[tui].agent_allow` applies). **Bypass flags are NOT stripped** here (the raw `PRESETS` list is used). No runner → 503 `Runner não configurado em [runner] no brain.toml.` | `tui/bridge.py:128-180`, `serve.py:992-996` |
| Environment | `BRAIN_HOME=<root>`, `BRAIN_AGENT=1`, and `BRAIN_NIGHTLY` **removed** | `tui/bridge.py:104-111` |
| Execution | background thread; `harvest.begin_agent_window(inst, "panel:<action>")`; stream parsed line by line (`StreamParser`: assistant text blocks become log lines; the `result` event yields `session_id`, final `result`, `permission_denials`); job keeps the last 2000 lines; timeout = `[runner].timeout_min` → line `tempo esgotado ({n} min)`, rc 124, process killed | `serve.py:1008-1043`, `tui/bridge.py:205-279` |
| Run log | one JSON line per run in `vault/logs/agent-runs.jsonl`: `{id, ts, argv (prompt redacted to "<prompt>"), session_id, rc, denials, asks (ASK ids whose run == id), resumed_from}` | `tui/bridge.py:282-300` |
| End | `harvest.end_agent_window`; line `janela da colheita fechada: a próxima regeneração de views absorve edições do agente.`; job `status` = `done` (rc 0) or `error` | `serve.py:1032-1041` |
| Polling | `GET /api/agent/job/<id>` → `{ok, job:{id, action, status, lines, rc}}` (404 when unknown) | `serve.py:671-676` |
| Resume (TUI only) | `claude -p --resume <session_id>` with the updated allow-list; other agents cannot resume → the answered-ASK queue (step 0 of `/dump`/`/update`) takes over | `tui/bridge.py:183-189` |

**ASK on permission denial** (`tui/ask_keys.py:24-63`, `:198-217`): after each ⚡ run in the **TUI**, each unique
denial becomes `brain ask add <text> --kind permissao --run <id> --prov observado --source
logs/agent-runs.jsonl#<id> --by agent --context allow:<rule>[,externo]`. Rule derivation: Bash → `Bash(<first
word>:*)` (first two words when the command starts with `./`, e.g. `Bash(./brain note:*)`); other tools → the tool
name. Non-external: text `O agente não pôde usar {tool}: {detail}. Liberar sempre?` with options `liberar sempre` /
`não liberar`. External write: `O agente tentou usar {tool} ({detail}), que escreve no mundo exterior. Isso não é
liberado por aqui: enviar, postar, criar ou mover passa pelas portas (/outbox, /publish, /focus), cada uma com o seu
gate.` with the single option `entendi`. Answering `liberar sempre` runs `brain agent allow <rule> --scope runner|tui`
(`mcp__*` → `runner`, anything else → `tui`); `safe_rule` re-validates the rule taken from the ASK context and refuses
server-wide or wildcard MCP rules. **The panel path (`serve.py`) records the run but does not call `after_run`** —
denials from a panel-started job only live in `agent-runs.jsonl` (see D07-05).

### 2.A.6 `perms.py` — permission sync for the interactive Claude Code session

| Capability | Behaviour | Where |
|---|---|---|
| Static file `.claude/settings.json` (versioned, generic) | expected content: `permissions.defaultMode = "acceptEdits"`, `allow = CLAUDE_TOOLS`, `deny = DENY`, and a `SessionStart` hook `"$CLAUDE_PROJECT_DIR"/brain agent permissions >/dev/null 2>&1 \|\| true` (a fresh worktree has no git-ignored local file; the session start generates it) | `perms.py:47-60` |
| Hard denies (`DENY`) | `Edit(/vault/PROCESSED/_ledger/**)`; `Edit`/`Read` of `/config/.env`, `/.env`, `Read(**/config/.env)`; `Read` of `~/.ssh/**`, `~/.aws/**`, `~/.config/gh/hosts.yml`, `~/.netrc`, `~/.gnupg/**`; `Bash(*cat *.env*)` and `cat` of the same secret paths; `Bash(git push --force*)`, `-f` variants; `Bash(*--no-verify*)` | `perms.py:29-44` |
| Local file `.claude/settings.local.json` (git-ignored, generated) | `permissions.allow` = `[runner].allow` + `[oppdrive].tools` (door on) + `[tui].agent_allow`, external-write MCP filtered out; `permissions.deny` = the same limits with absolute `//…` paths (ledger dir, both `.env` files, home secrets); `additionalDirectories` = instance root, vault, config dir and every `github` source `path`, de-duplicated by ancestry | `perms.py:63-106` |
| Merge | what Brain manages is tracked under a `brainManaged` key and recomputed each sync (removed rules disappear); anything the owner added by hand is preserved | `perms.py:157-169` |
| Recall hook | when `[memory].recall_hook` is true, adds a `UserPromptSubmit` hook `BRAIN_HOME=… BRAIN_RECALL_ROUTE=embed\|ledger BRAIN_HINDSIGHT_URL=… BRAIN_RECALL_BANKS=… python3 <framework>/services/hooks/recall_context.py` (timeout 5 s); removed when off; other hooks preserved | `perms.py:109-128`, `:170-182` |
| Where it is written | instance root and every `.claude/worktrees/*` (the desktop app opens sessions inside worktrees) | `perms.py:131-136`, `:210-227` |
| `brain agent permissions` | writes; prints `✓ gravado: .claude/settings.local.json — {n} MCP liberadas · {m} pastas (sessões novas do Claude Code leem na abertura)` or `= já em dia: …` | `cli.py:995-998` |
| `brain agent permissions --check` | prints `estático: ok\|missing\|drift · local: ok\|missing\|stale` (+ ` · faltam N: …`); exit 1 unless both `ok` | `perms.py:185-207`, `cli.py:988-994` |
| `brain agent allow RULE [--scope tui\|runner]` | validates (`config.check_allow_rule`), writes the rule into `[tui].agent_allow` or `[runner].allow` of `config/brain.toml` preserving comments, then `perms.try_sync`. Messages: `✓ {rule} liberada em [{table}].{key} (config/brain.toml)` / `= {rule} já estava em […]`. Refused at night: `agent allow: proibido no noturno — liberar permissão é decisão do dono, presente` (4) | `cli.py:999-1005`, `config.py:370-400` |
| Rule validation | accepted shapes: `Bash(<literal prefix>:*)` or `Bash(<literal>)`; `mcp__server[__tool]`; plain tools `Read Edit Write Glob Grep NotebookEdit WebFetch WebSearch Task` (optionally with `(…)`). Refusals (exit 4): `regra de permissão vazia, com quebra de linha ou grande demais` (>300 chars); `Bash(*) ou curinga amplo liberaria qualquer comando — escreva o prefixo literal, ex.: Bash(./brain:*)`; `{rule} escreve no mundo exterior (enviar, postar, criar, mover…): não é liberada por aqui — isso passa pelas portas (/outbox, /publish, /focus), cada uma com o seu gate`; `regra inválida: … — use Bash(prefixo:*), mcp__servidor__ferramenta ou uma ferramenta …` | `config.py:256-275` |
| **Outbound write rule** | `is_external_write(rule)`: true when the rule is in `EXTERNAL_WRITE_TOOLS` (`mcp__slack__slack_send_message`, `mcp__slack__slack_send_message_draft`), or is an `mcp__` rule with no tool part / a wildcard tool (whole server cannot be proven read-only), or any word of the tool name (split on `_ - . *` and camelCase) is in `WRITE_VERBS` (40 verbs: send, post, create, update, delete, remove, move, schedule, add, upload, share, transition, edit, reply, forward, trash, untrash, publish, write, patch, put, respond, invite, archive, label, unlabel, complete, reopen, resolve, save, append, copy, insert, assign, merge, approve, reject, cancel, import, submit) | `config.py:228-253` |

The only way an external-write MCP tool reaches an agent is `[oppdrive].tools`, typed by hand by the owner in
`brain.toml` and honoured only while `[oppdrive].enabled` and `[oppdrive].root` are set (`runner.py:225-229`).

### 2.A.7 `video.py`, `pdf.py`, `swift.py` — media readers for `/dump`

Nothing here writes to the vault: output goes to stdout or a temp dir; `/dump` archives (`video.py:5`, `pdf.py:5`).

| Command | Behaviour | Platform limit | Messages | Where |
|---|---|---|---|---|
| `pdf text FILE [--pages 1-3,5]` | chain `pdftotext -layout` (poppler; one call, pages split on form-feed; per-page calls when `--pages`) → macOS PDFKit via compiled Swift → `pypdf` if importable. Output separates pages with `=== PÁGINA n ===` | portable only with poppler or pypdf installed | `sem leitor de PDF — instale o poppler (\`brew install poppler\` · \`apt install poppler-utils\`) ou, no macOS, as Command Line Tools (\`xcode-select --install\`, dá o \`swift\`)` (3); `falha ao ler PDF (…)` (3); `páginas inválidas: … (ex.: 1-3,5)` (2); `arquivo não encontrado: …` (3); `tempo esgotado (120s) ao rodar … em …` (3); stderr `⚠ páginas sem saída (fora do documento?): …` | `pdf.py:114-204` |
| `pdf render FILE [--pages] [--out DIR] [--dpi 110]` | `pdftoppm -png -r dpi` (page by page with `-singlefile` when `--pages`) → PDFKit Swift. Files `pagina-NNN.png` in a `brain-pdf-*` temp dir (dirs older than 24 h swept) | poppler or macOS | `falha ao renderizar PDF (…)` (3) | `pdf.py:27-58`, `:207-267` |
| `video transcribe FILE [--locales pt-BR,es-MX] [--start s] [--length s] [--out F]` | Swift program using `SpeechAnalyzer`/`SpeechTranscriber` on-device; one process per locale in parallel; with >1 locale, each 60 s bucket takes the locale whose text has the highest rate of that language's marker words (`pt`, `es`, `en` lists). Output lines `[hh:mm:ss] text`. Timeout = `clamp(duration × locales, 600, 7200)` s, duration from `mdls` | **macOS 26+ with Command Line Tools only** | `transcrição/quadros precisam do macOS 26+ com as Command Line Tools (\`xcode-select --install\`) — em outro sistema, use o whisper.cpp ou o ffmpeg e coloque o texto na inbox` (3); `transcrição ({loc}) falhou: …` (3); `transcrição/quadros excedeu {n}s` (3); `✓ transcrição ({n} trechos) → {out}` | `video.py:22-37`, `:145-244`, `:279-286` |
| `video frames FILE [--every 150] [--width 900] [--start] [--end] [--out DIR]` | Swift + AVFoundation: one PNG `frame-SSSSS.png` every N seconds into a `brain-video-*` temp dir; timeout `clamp(frames × 5, 600, 7200)` s | macOS only (AVFoundation/AppKit) | `--every e --width precisam ser maiores que zero` (2); `não consegui extrair os quadros: …` (3) | `video.py:100-140`, `:247-276` |
| `swift.swift_tool(source, name, library)` | compiles the embedded Swift source once with `swiftc -O [-parse-as-library]` into `~/Library/Caches/segundo-cerebro/<name>-<sha256[:12]>` (or `$XDG_CACHE_HOME`), compile timeout 600 s, atomic rename; falls back to the `swift` interpreter for scripts without `@main`; returns `None` off macOS | macOS only | — | `swift.py:12-48` |

Portable v3 alternative: see §6 (M-rows) — poppler/`pdftotext` or a Ruby PDF gem for text, `pdftoppm` for page
images, `ffmpeg` for frames and audio extraction, `whisper.cpp` (local) for transcription, all behind one
`MediaReader` port with a capability probe.

<!-- CONTINUE -->
