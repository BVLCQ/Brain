> **Status: partial — sections 1, 2 and 3.1–3.5 are written (event catalogue, write path, validation, rules R01-01…R01-58); 3.6 onward and sections 4–7 are missing.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# 01 — Ledger and domain core (Brain v2 → v3 inventory)

Source: clean clone at commit `0399292`, Brain `2.63.4` (`brainlib/__init__.__version__`, confirmed by introspection).
All paths are relative to the clone root. Line numbers are those of that commit.
Method: every file in §1 was read in full; constants, the 65 event types and the argparse tree were also dumped
programmatically (`brainlib.schema.TYPES`, `brainlib.cli.build_parser()`); suspected defects marked **[confirmed in memory]**
were reproduced with an in-memory `State` + `schema.validate` + `state.apply` harness (no disk writes, no `Brain()` instance).
Anything not verified is marked **unverified**.

Vocabulary (from `AGENTS.md`): *ledger / livro-razão* = `vault/PROCESSED/_ledger/events.jsonl`; *dono* = owner; *noturno* = nightly
headless run (`BRAIN_NIGHTLY=1`); *porta* = a narrow, gated write to the outside world; *gate* = explicit owner approval.

---

## 1. Scope read

| File | Lines | Read in full | Role |
|---|---:|---|---|
| `AGENTS.md` | 487 | yes | constitution / vocabulary |
| `brainlib/core.py` | 302 | yes | `Brain` façade: read, lock, normalize, ID assignment, append, sweep, audit |
| `brainlib/schema.py` | 548 | yes | 65 event types + validation |
| `brainlib/state.py` | 815 | yes | fold (events → entity state), dataclasses, derived helpers |
| `brainlib/ids.py` | 134 | yes | prefix registry, legacy ID translation |
| `brainlib/migrate_ids.py` | 548 | yes | one-off history rewrite `brain migrate ids` |
| `brainlib/util.py` | 518 | yes | time, text, files, locks, env flags, URL check, macOS browser tab reuse |
| `brainlib/dates.py` | 45 | yes | natural-language due dates (forms) |
| `brainlib/people.py` | 39 | yes | identity resolution, alias collisions |
| `brainlib/dupes.py` | 195 | yes | duplicate-action detection |
| `brainlib/search.py` | 114 | yes | deterministic search |
| `brainlib/gates.py` | 62 | yes | approval-gate verification |
| `brainlib/proposals.py` | 57 | yes | proposals made obsolete by owner actions |
| `brainlib/ask.py` | 113 | yes | `brain ask` (ASK-####) |
| `brainlib/notes.py` | 340 | yes | owner notes (inbox/RAW) + derived notes (FRESH/notes) |
| `brainlib/review.py` | 393 | yes | unified review queue + batch accept |
| `brainlib/cli.py` | 1911 | yes | argparse tree, command handlers, `main` |

Consulted only for cross-references (NOT read in full, statements about them are limited to the cited lines):
`brainlib/outbox.py:30-120`, `brainlib/share.py:300-345`, `brainlib/cli_portfolio.py:44-60,84-110,168-218,318-360,370-388`,
`brainlib/model.py:120-170,222-262,296-330`, `brainlib/harvest.py:24-36,250-260,420-496`, `brainlib/runner.py:176-190,262-272,340-392`,
`brainlib/tui/bridge.py:98-112`, `brainlib/config.py:108-160`, `brainlib/planning.py:32-56,320-356,462-467`, `brainlib/portfolio.py:11-31`,
`.gitignore`. Subparsers registered from `cli_portfolio`, `oppdrive`, `feedback`, `services` were dumped via argparse only.

---

## 2. Feature inventory

### 2.1 The ledger façade (`Brain`, `brainlib/core.py`)

| Capability | Behaviour | Where |
|---|---|---|
| Ledger location | `<vault>/PROCESSED/_ledger/events.jsonl` (`LEDGER_REL`) | `core.py:23,38` |
| `read_events()` | Whole file read as UTF-8, split **only on `"\n"`** (not `splitlines`, because U+2028/`\x85`/`\x0c` may legally sit raw inside JSON strings written with `ensure_ascii=False`); blank lines skipped; a line that is not JSON raises `BrainError("ledger corrompido na linha N: …", code=5)`. Missing file → `[]`. | `core.py:43-56` |
| `state` (lazy, cached per process) | `state.build(read_events())` — no validation at read time | `core.py:58-62` |
| `plan` (lazy, cached) | `planning.load(inst.planning_file)` (`vault/PLANNING/goals.md`) | `core.py:64-68` |
| `reload()` | drops both caches | `core.py:70-71` |
| `owner` | `inst.cfg["owner"]["id"]` | `core.py:73-75`, `config.py:115-116` |
| `record(items, sweep=True)` | Under an exclusive lock: rebuild state from disk, load plan, then for each item *normalize → validate → assign `seq`/`ts` → apply to the working state*; optionally append system `proposal.superseded` events (sweep); flush the whole batch with **one append**; then cache the working state and refresh the SQLite index best-effort. Any `BrainError` in any item aborts the whole batch (nothing written). Empty list → `[]` without locking. Returns the events as written. | `core.py:199-215` |
| `record_one(item)` | `record([item])[0]` | `core.py:268-269` |
| `sweep_proposals()` | Same lock/flush, only the sweep. Does **not** refresh the index. | `core.py:231-241` |
| `validate_all()` / `validate_events(events, plan)` | Replay with full validation; returns list of problem strings (empty = healthy): out-of-order seq (`seq N: fora de ordem (anterior M)`), duplicate id for `new` events (`id duplicado X`), any `BrainError` from `schema.validate`, `KeyError` (`campo ausente` / `referência quebrada`). | `core.py:272-302` |
| Index hook | `index.update(self)` after each `record`; any exception is logged to `vault/logs/index-errors.log` and a warning is printed to stderr: `aviso: índice SQLite não atualizado (…) — rode ./brain index update`. Never fails the write. | `core.py:217-229` |

Write pipeline detail (per item, `core.py:91-144,189-197`):

1. Item must be a JSON object → else `evento deve ser objeto JSON, recebido <type>` (code 4).
2. Top-level keys whose value is `None` or `""` are dropped.
3. `type` must be in `schema.TYPES` → else `tipo de evento desconhecido: '<t>'` (code 4).
4. `data` must be an object → else `<t>: data deve ser objeto JSON` (code 4).
5. `by` defaults to `"agent"`.
6. Nightly refusal (see §3.3): `<t>: proibido no noturno — exige o dono presente (aprovação/envio/publicação)` (code 4).
7. `by == "owner"` → defaults `prov="declarado"`, `source="chat"`, `actor=<owner id>` (only if the owner id is a registered person; else no actor). `by == "system"` → default `prov="sistema"`.
8. No `prov` after defaults → `<t>: proveniência obrigatória para fatos do agente (--prov doc|observado|declarado|sem-fonte)` (code 4). (Applies to *every* agent event, not only "facts".)
9. `by == "agent"` and type in `FACT_TYPES` and no `source` → `<t>: --source obrigatório (artefato/RAW de onde veio)` (code 4).
10. `date` = parsed `date` (first 10 chars, ISO) or today in the instance timezone; stored as `YYYY-MM-DD`.
11. `data` keys whose value is `None` or `""` are dropped (note: `False`, `0`, `[]`, `{}` survive).
12. Legacy IDs are translated (`schema.normalize_event`, §3.6).
13. For `action.opened`/`action.updated`: owner/list rule (`_action_owner`, §3.5).
14. ID assignment (§3.4).
15. Entity types (except `run`, and except `plan.changed`) need an `id` → `<t>: id obrigatório` (code 4).
16. `schema.validate(ev, working, plan)` (§3, §4.2).
17. `seq = working.max_seq() + 1`; `ts = util.iso_now()` (ISO-8601 with offset, seconds precision, instance timezone).
18. Event is rebuilt in `FIELD_ORDER = [seq, ts, type, id, date, actor, by, prov, source, data]`; top-level fields that are `None`/`""` are omitted, `data` is always present. **Unknown top-level keys are silently dropped; unknown `data` keys are kept.**
19. `state.apply(working, ordered)`; appended to the batch.

Flush (`core.py:248-266`): `json.dumps(ev, ensure_ascii=False, separators=(",", ":")) + "\n"` per event, concatenated into one byte payload;
`os.open(O_WRONLY|O_APPEND|O_CREAT, 0o644)`; if the file is non-empty and its last byte is not `\n` (hand-edited file) a `\n` is prepended; a
`while view: os.write` loop; `os.fsync`; close.

Lock (`core.py:78-89`): `fcntl.flock(LOCK_EX)` on `<ledger dir>/events.lock` (opened with mode `"w"`); released in `finally`. On platforms
without `fcntl` there is **no lock** (`core.py:18-21`).

### 2.2 Event catalogue and validation (`brainlib/schema.py`)

65 event types (full table in §4.2). Enumerations (all `schema.py:13-39`):

| Constant | Values |
|---|---|
| `PROV` | `doc`, `observado`, `declarado`, `sem-fonte`, `sistema` |
| `BY` | `owner`, `agent`, `system` |
| `ACTION_LISTS` | `mine`, `waiting`, `watching` |
| `ACTION_STATUS` (settable) | `aberta`, `fazendo`, `aguardando` (terminal `fechada`/`descartada` only via their own events) |
| `PRIORITIES` | `alta`, `normal`, `baixa` |
| `DELIVERABLE_STATUS` | `nao-iniciado`, `em-andamento`, `feito`, `cancelado` |
| `ARTIFACT_KINDS` | `reuniao`, `documento`, `nota`, `conector` |
| `QUESTION_KINDS` | `identidade`, `classificacao`, `permissao`, `confirmacao`, `outro` |
| `FEEDBACK_KINDS` | `sugestao`, `bug` |
| `PROPOSAL_KINDS` | `fechar-acao`, `atualizar-acao`, `descartar-acao`, `unificar-acao`, `mudar-plano`, `reestimar`, `framework`, `outro` |
| `RECURRENCE` | `diaria`, `semanal`, `quinzenal`, `mensal`, `trimestral`, `sob-demanda`, `por-evento` |
| `RECURRENCE_NEEDS_COUNT` | `sob-demanda`, `por-evento` (need `per_month`) |
| `OPP_STATUS` | `ideia`, `triagem`, `em-espera`, `descartada`, `priorizada`, `em-andamento`, `piloto`, `validando`, `entregue` |
| `OPP_REASON_STATUS` | `em-espera`, `descartada` (need `reason`) |
| `OPP_KINDS` / labels | `melhoria-de-processo` "Melhoria de processo", `novo-processo` "Novo processo", `estruturante` "Estruturante" |
| `DOC_KINDS` | `playbook`, `one-pager`, `planilha`, `artefato`, `apresentacao`, `pasta`, `fontes`, `fonte`, `outro` |
| `WATCH_KINDS` | `playbook`, `one-pager` |
| `AREA_ID` | `^[a-z0-9]+(-[a-z0-9]+)*$` (`schema.py:44`) |

Other schema-level helpers: `normalize_event` (legacy ID bridge, `schema.py:137-149`), `require_due_decision` (write-time only,
`schema.py:176-189`), `question_key` (dedupe key, `schema.py:337-339`), `opp_kind_label` (`schema.py:35-37`).

### 2.3 Fold / entity state (`brainlib/state.py`)

`build(events)` applies every event in file order with **no validation**; a `KeyError`/`TypeError` raises
`BrainError("referência quebrada/evento inválido no ledger (seq N, tipo T, id I): … — rode ./brain validate", code=5)` (`state.py:802-815`).
Collections on `State` (`state.py:348-371`): `events`, `people`, `merged_people`, `actions`, `decisions`, `deliveries`, `artifacts`,
`raw_index` (raw path → artifact id), `proposals`, `messages`, `shares`, `focus_plans`, `connectors`, `runs`, `deliverable_events`,
`progress`, `plan_changes`, `areas`, `processes`, `opportunities`, `questions`, `feedbacks`.
Helpers: `max_seq()` (seq of the **last** event, not the max — `state.py:373-374`), `collection(entity)`, `next_id(prefix)`,
`person_name(pid)` (`"—"` when empty, the id itself when unknown), `blocked(action)`, `effective_status(action)`.
Per-event fold: §4.2. Derived fields: §3.9.

### 2.4 IDs (`brainlib/ids.py`)

Prefix registry `PREFIXES` (`ids.py:16-22`): action `TASK`(4) · decision `DEC`(4) · delivery `WIN`(4) · proposal `PROP`(4) · message `MSG`(4) ·
share `PUB`(4) · focus `FOCUS`(4) · process `PROC`(4) · opportunity `OPP`(4) · question `ASK`(4) · feedback `FB`(4) · goal `GOAL`(0 = no padding) ·
project `PROJ`(0). Functions: `normalize(ref)`, `normalize_csv(value)`, `is_id(ref)`, `entity_of(ref)`, `prefix(entity)`, `make(entity, n)`,
`number(ref)`, `old_to_new(old)`. Regexes: `ACTION_ID ^TASK-\d{4,}$`, `LONG_ID`, `GOAL_ID ^GOAL-\d+$`, `PROJ_ID ^PROJ-\d+$`,
`DELIV_ID ^PROJ-\d+\.\d+$`, `PLAN_NODE`, `LINK_ID` (note/link target: `TASK-…|GOAL-#|PROJ-#(.#)`), `ANY_ID`, plus legacy fragments and the
migration regexes `OLD_LONG_RE`, `OLD_PLAN_RE` (`ids.py:32-54,128-129`). Rules in §3.4 and §3.6.

### 2.5 `brain migrate ids` (`brainlib/migrate_ids.py`)

One-off rewrite of a legacy instance to the declarative prefixes; the *only* sanctioned rewrite of the append-only ledger.

- **Dry-run (default)**: builds the plan in memory, writes only a report `vault/reports/migration/ids-<YYYYmmdd-HHMMSS>.md`, prints
  `dry-run (nada foi alterado, só o relatório):` + summary + `Para aplicar: brain migrate ids --apply[ --include-external]`
  (`migrate_ids.py:418-424`). Nothing to migrate → `nada a migrar: a instância já usa os nomes novos (ou ainda não tem IDs)`.
- **`--apply`** (`migrate_ids.py:405-417,466-516`), all under the ledger lock: plan → verify nothing changed since the plan (ledger sha256,
  each target file's sha, `goals.md` sha) → **backup zip** → stage new ledger + final `ids.migrated` event and validate it against the *new*
  `goals.md` → abort if any rename target exists → write files (atomic) → rename files → replace ledger (tmp `.migrating` + fsync +
  `os.replace`) → write marker `PROCESSED/_ledger/MIGRATED-ids` → clear `FRESH/` except `FRESH/notes/` → (outside lock) reload, re-validate,
  write the "aplicada" report, `render.render_all(brain, do_harvest=False)`, print `✓ views regeneradas · relatório: …`; if
  `[memory].engine == "hindsight"` print `→ Hindsight ligado: rode ./brain memory rebuild (o índice ainda guarda os nomes antigos)`.
- With `--apply` and an empty map: prints the "nada a migrar" line **and writes the marker** `{"ts":…, "map":0}`.
- **Refusals**: nightly → `migrate ids: proibido no noturno — a migração precisa do dono presente` (code 4); marker present →
  `esta instância já foi migrada (PROCESSED/_ledger/MIGRATED-ids) — nada a fazer` (code 4) (`migrate_ids.py:364-370`); ledger changed →
  `o ledger mudou desde o dry-run desta execução — nada foi alterado; rode de novo` (5); file changed →
  `<rel> mudou desde o plano da migração — nada foi alterado; rode de novo` (5); corrupted zip → `backup corrompido (<member>) — nada foi migrado` (5);
  staged ledger invalid → `o ledger migrado não passou na validação — nada foi alterado:` + up to 15 problems (5); rename collision →
  `já existe <new>: não posso renomear <old> — nada foi alterado` (4); failure mid-apply → rollback of renames, files and ledger, marker
  removed, `a migração falhou (<e>); tudo foi desfeito. Backup em <path>` (5) or, when the rollback itself fails,
  `a migração falhou (…) e o desfazimento ficou incompleto — …. Restaure pelo backup em <path>` (5).
- **Map** (`build_map`, `migrate_ids.py:118-140`): only IDs that *exist* — ids of ledger events whose entity is in `schema.ID_ENTITIES`, and
  goal/project/deliverable ids parsed from `goals.md` lines. Loose references to never-existing IDs stay untouched.
- **Substitution rules** (`migrate_ids.py:43-114`): word-boundary regexes; `P3.2` before `P3`; URLs (`^https?://`) never touched; keys in
  `PATH_KEYS = {raw, source, plan_file, report, path, file}` get only long IDs + the leading link of a note file name
  (`P1-2026-10-09-note.md`); `SKIP_KEYS = {seq, ts, type, date, by, prov, actor}` untouched; an event `id` that is in the map is replaced,
  otherwise treated as a path (artifact ids).
- **File zones** (`_zone`, `migrate_ids.py:181-196`): `PROCESSED` (not `_ledger`), `reports` (not `reports/migration`), `FRESH/notes`,
  `PLANNING`, `PROFILE`, `RAW notas` (file name matches the note pattern) get every mapped ID; `RAW externo` gets only long IDs unless
  `--include-external` (ambiguous `G#`/`P#` occurrences are counted and up to 200 are listed with ±40 chars of context); `logs/`, the rest of
  `FRESH/`, `.DS_Store` are skipped; `config/watch.toml` is also rewritten. Text extensions only (`TEXT_EXT`, `migrate_ids.py:33`).
- **Hash recomputation** (`_recompute_hashes`, `migrate_ids.py:273-311`): `message.approved/sent.text_sha` when the draft text changed;
  `share.requested/approved.content_sha` when the report file was rewritten and the old hash matched the file; `focus.planned/approved.sha`
  when the old sha equalled `sha(json.dumps(data without plan_file/sha, sort_keys=True))`.
- **Backup** (`make_backup`, `migrate_ids.py:343-360`): `<vault parent>/brain-pre-ids-migration-<stamp>.zip` (whole `vault/` +
  `config/watch.toml`), integrity-tested (`testzip`), sha256 of the zip recorded in the `ids.migrated` event and the marker.
- **Report content** (`report_text`, `migrate_ids.py:315-339`): counts, per-zone table, renames, unified diff of `goals.md`, ambiguous
  occurrences, first 40 map entries.

### 2.6 Utilities (`brainlib/util.py`)

| Function | Behaviour | Lines |
|---|---|---|
| `BrainError(msg, code=1)` | user/validation error; CLI prints `ERRO: <msg>` on stderr and exits with `code` | `util.py:33-38`, `cli.py:1906-1908` |
| `set_timezone(name)` / `tz()` | module-global timezone, default `America/Sao_Paulo`; set from `brain.toml` `timezone` (`config.py:197`) | `util.py:26,41-48` |
| `now()` / `today()` / `iso_now()` | now in instance tz; **`BRAIN_NOW` (ISO) freezes the clock** (naive → instance tz; aware → converted) | `util.py:51-66` |
| `parse_date(v)` | `None`/`""` → `None`; `date` passthrough; else `date.fromisoformat(str(v)[:10])`; invalid → `data inválida: '<v>' (use AAAA-MM-DD)` (**code 1**) | `util.py:69-77` |
| `parse_dt(v)` | ISO datetime, `Z` → `+00:00`, naive → instance tz | `util.py:80-82` |
| `fold(text)` | NFKD, strip combining marks, collapse whitespace, lowercase | `util.py:85-89` |
| `slugify(text, max_len=48)` | fold → non `[a-z0-9]` runs to `-`, trimmed; empty → `"item"` | `util.py:92-94` |
| `owner_slug(name, 32)` | slug of the owner name; no latin letter/digit → `"dono"` | `util.py:97-102` |
| `sha(text, n=16)` | first **16 hex chars** of SHA-256 (UTF-8 with `surrogateescape`) — the approval-binding hash (`text_sha`, `content_sha`, focus `sha`) | `util.py:105-109` |
| `atomic_write(path, text)` | no-op if content identical; tmp file in same dir + `fsync` + `os.replace`; returns whether it wrote | `util.py:112-127` |
| `read_json` / `write_json` | tolerant read (default on missing/invalid); pretty, sorted write via `atomic_write` | `util.py:130-140` |
| `jsonable(obj, esc)` | deep copy escaping every string (surrogates in file names) | `util.py:143-154` |
| `locked_state(path)` | cross-process `flock` on `<path>.lock`, re-entrant per thread | `util.py:157-186` |
| `parse_duration(v, day_minutes=480)` | `90m`, `2h`, `1h30`, `1h30m`, `1d` (=480 min), `45` → minutes; ints pass through; invalid → `duração inválida: '<v>' (ex.: 90m, 2h, 1h30, 1d)` (code 1) | `util.py:189-206` |
| `fmt_duration(min)` | `—`, `1h30`, `2h`, `45min` | `util.py:209-215` |
| `fmt_date(d, with_weekday)` | `dd/mm`, optional PT weekday (`seg ter qua qui sex sáb dom`) | `util.py:218-223` |
| `week_key(d)` / `week_label(key)` | ISO week `YYYY-Www`; `semana N · dd/mm–dd/mm` | `util.py:226-235` |
| `pid_alive(pid)` | `os.kill(pid, 0)`; always `True` on Windows | `util.py:242-253` |
| `is_nightly()` / `is_agent()` | env `BRAIN_NIGHTLY` / `BRAIN_AGENT` ∈ {`1`,`true`,`yes`,`on`} (case-insensitive, trimmed) | `util.py:256-270` |
| `split_csv(v)` | comma split, trims, flattens lists | `util.py:273-281` |
| `relpath(path, root)` | resolved relative path, or the original string if outside | `util.py:284-288` |
| `require_http_url(url, field)` | only `http`/`https`, non-empty host, no whitespace/control chars, parseable port; else `<field>: URL inválida — …` (code 4) | `util.py:378-394` |
| `open_url(url)` / `focus_open_tab(...)` | macOS: reuse an already open Brain tab via AppleScript, else `/usr/bin/open`; elsewhere `webbrowser.open` | `util.py:291-518` |
| `on_macos()`, `on_linux()`, `in_wsl()` | platform seams (`/proc/version` contains "microsoft") | `util.py:431-450` |

### 2.7 Natural-language due dates (`brainlib/dates.py`) — forms only (TUI + panel; the CLI `--due` accepts ISO only)

`parse_due(text, today)` (`dates.py:14-36`): input folded (accent-insensitive); `""` → `None`; `YYYY-MM-DD`; `hoje`; `amanha`/`amanhã`;
`+N` or `+Nd` (1–3 digits); `dd/mm` (current year) or `dd/mm/yyyy`; weekday names `seg|segunda|ter|terca|qua|quarta|qui|quinta|sex|sexta|sab|sabado|dom|domingo`
with optional `-feira` suffix → next occurrence (same weekday → +7 days). Unknown → `ValueError("data não reconhecida: '<text>' (hoje · amanhã · sex · +3d · 20/10 · 2026-10-20)")`.
`describe(text)` → `→ 2026-10-16 (sex 16/10)` or the error text (`dates.py:39-45`). `HELP = "hoje · amanhã · sex · +3d · 20/10 · 2026-10-20"`.
The same rule is duplicated in the panel's `forms.js` (per the module docstring; not verified here).

### 2.8 People (`brainlib/people.py`)

- `resolve(state, text)` (`people.py:13-30`): query folded, leading `@` stripped. (1) exact match against any of `name`, `id`, aliases,
  `email` (folded) → all matching ids. (2) otherwise: every query token (split on non `[a-z0-9@._-]`, trailing `.` removed) must be a
  **prefix** of some token of one single name/alias/id/email of the person → partial candidates. Order = ledger insertion order.
- `alias_collisions(state)` (`people.py:33-39`): folded names/aliases/ids/emails that map to more than one person, sorted.
- CLI resolution `_resolve_people` (`cli.py:43-59`): `eu` (any case/accents) → owner id; exact id; else `resolve`; none →
  `pessoa '<v>' não encontrada — brain person add primeiro` (code 3); several → `'<v>' é ambíguo: a, b — pergunte ao dono` (code 2).

### 2.9 Duplicate actions (`brainlib/dupes.py`) — algorithm in §3.10

- `brain action dupes` (no `--title`): unjudged pairs of **open** actions with score ≥ threshold (default 0.3), best first.
- `brain action dupes --title …`: candidates for an action about to be created (open + closed within 30 days), max 5.
- Creation guard `require_checked` (CLI `action open` and `brain add` only): refuses (code 2) when any candidate ≥ 0.6.
- `brain action not-dup A B --reason` marks a pair as judged; `--force` on `action open` marks the strong hits as judged.

### 2.10 Search (`brainlib/search.py`)

`search(brain, query, limit=20)`: terms = folded query split on whitespace, terms of length 1 dropped; no terms → `[]`.
- If the SQLite index answers (`index.search_index` not `None`): index hits sorted by score desc, merged with live note hits (notes are
  files, not in the ledger): strong note hits (all terms) get `score/1000`; partial note hits only when all index hits are `match: "parcial"`
  or there is nothing at all and >1 term; `reserved = min(len(strong), max(1, limit // 2))` slots are kept for notes; order is
  `index + notes + partial`, or `notes + index + partial` when every index hit is partial (`search.py:42-66`). `limit <= 0` → `[]`.
- Fallback (no index) (`search.py:67-114`): candidates = actions (body: owner name, how, outcome, project title), decisions (deciders,
  context, rationale, project title), deliveries (result, evidence, impact), people (aliases, role, relation, email), goals (why), projects
  (deliverable titles), processes (io, pains, tools, notes), opportunities (problem, suggestion, gain, notes), artifacts (summary + the `.md`
  file body read from the vault), notes (link + text). Score: each matched term counts `3 × occurrences in "<id> <title>"` + `occurrences in body`
  (substring match on folded text). AND first; if nothing and >1 term, OR with `+1000` per distinct matched term and `match: "parcial"`.
  Sort: score desc, then date ascending. Kinds emitted: `ação`, `decisão`, `entrega`, `pessoa`, `goal`, `projeto`, `processo`,
  `oportunidade`, `artefato`, `nota`.
- CLI `brain search` prints `[kind] id · title · date`, the header `(nenhum resultado com todos os termos — mostrando os que casam com algum)`
  when the first hit is partial, and **`não consta`** when empty (`cli.py:746-752`).

### 2.11 Approval gates (`brainlib/gates.py`) — exact rules in §3.7

### 2.12 Obsolete proposals (`brainlib/proposals.py`) — rules in §3.8

### 2.13 Questions (`brainlib/ask.py`, `brain ask …`)

| Command | Behaviour | Event |
|---|---|---|
| `ask add <text> [--option …]* [--context …]* [--kind …] [--run …]` + fact opts | Context = CSV/repeated, each normalized as ID. If an **open** question has the same key (folded text + sorted context) → returns its id, prints `= já aberta: …`, JSON `{"id":…, "created": false}`, no event. Else records with `by` (default `agent`), `prov` (default `observado`), `source` (default **`chat`**). Prints `✓ <line>`. | `question.asked` (`ask.py:21-30,53-58`) |
| `ask answer <id> <answer> --by owner` | `--by owner` must be explicit (parser default `None`) else `ask answer: exige --by owner explícito (quem responde é o dono)` (4); `gates.require_owner_present("ask answer")`; unknown id → `<id> não existe` (3). `free = True` when the question has options and the answer is not one of them (else omitted). | `question.answered` (`ask.py:59-66`) |
| `ask applied <id> --how …` | default `--by agent` → **needs `--prov`** (no default) | `question.applied` (`ask.py:67-70`) |
| `ask drop <id> --reason …` | default `--by owner` (so refused at night unless `--by agent`) | `question.dropped` (`ask.py:71-74,106`) |
| `ask list [--open \| --answered] [--all] [--json]` | default: `aberta` + `respondida`; `--open`: `aberta`; `--answered`: `respondida` (the "passo 0" reserve queue); `--all`: everything. Line: `ID · status · [kind] · text · opções: a \| b · resposta: x (livre) · contexto: …`; empty → `(nenhuma)` | — (`ask.py:75-79`) |

### 2.14 Notes (`brainlib/notes.py`, `brain note …`) — file based, **no ledger event**

Owner notes (inbox → RAW):
- File name `<LINK>-YYYY-MM-DD-note[-N].md`, `LINK` ∈ `TASK-####`, `GOAL-#`, `PROJ-#`, `PROJ-#.#` (legacy `A-####`, `G#`, `P#`, `P#.#` still
  read) or the literal `note` for unlinked notes (`NAME_RE`, `notes.py:22-23`). Same day + same target → suffix `-2`, `-3`… computed against
  inbox **and** RAW (`notes.py:77-90`).
- `note add [--link …] [--text … | stdin]` → `create` (`notes.py:93-120`): refused at night
  (`note add: proibido no noturno — nota é do dono, que precisa estar presente`, 4); empty → `a nota está vazia` (3); > 200 000 chars →
  `nota grande demais (N caracteres; o limite é 200000)` (3); link normalized (`a-146`/`A146`/`TASK146` → `TASK-0146`, `p2.1` → `PROJ-2.1`,
  `g1` → `GOAL-1`) and checked: bad format → `vínculo inválido: '<link>' (use TASK-####, GOAL-#, PROJ-# ou PROJ-#.#)`; unknown action →
  `<link>: ação não encontrada`; unknown plan node → `<link>: não existe em PLANNING/goals.md` (all 3). Writes
  `vault/RAW/inbox/<name>` with `open(…, "x")` (never overwrites; 20 retries, then `não consegui um nome livre para a nota`, 5). Content:
  ```
  ---
  tipo: nota
  vinculo: <LINK>            (only when linked)
  vinculo-tipo: ação|goal|projeto|entregável
  criada: YYYY-MM-DD HH:MM
  ---
  <text>
  ```
  Output: `✓ nota → <rel> (rode /dump para arquivar)` or `{"path": rel}`.
- `note edit <path> [--text … | stdin]` → `update` (`notes.py:131-149`): refused at night (`note edit: proibido no noturno — …`); only a file
  directly inside the inbox, matching `NAME_RE` → else `<rel>: não é uma nota da inbox (só nota ainda não arquivada pode ser editada)` (3);
  keeps the header, replaces/adds `editada: YYYY-MM-DD HH:MM`, rewrites the body. Output `✓ nota editada → <rel>`.
- `note list [--link …] [--json]` → `scan` (inbox `*-note*.md` + `RAW/*/*/**/*-note*.md`), newest first by (`criada`, path); line
  `<criada> · <link or 'avulsa'> · <title> · <path>`; empty → `(nenhuma)`. `Note` fields: `path`, `link`, `created`, `text`, `archived`
  (anything not under `RAW/inbox/`), `edited`; `title` = first non-empty line (80 chars) or file name; `kind`. `criada` missing/invalid →
  file mtime in instance tz (`notes.py:152-192`).
- `editable_today(inst, link)`: today's not-yet-archived note for a link (used by the TUI) (`notes.py:123-128`).

Derived notes (agent narratives in `vault/FRESH/notes/<slug>.md`):
- `note write <slug> [--kind brief|week|nota] [--text … | --file path|- | stdin] [--empty] [--json]` → `write_note` (`notes.py:198-224`):
  **allowed at night**, no ledger event. Slug must be non-empty, contain no `/`, `\`, `..`, be a bare file name and contain a latin
  letter/digit → else `slug inválido para nota derivada: '<slug>'` (3); stored as `slugify(slug)`. Empty body → `a nota está vazia` (3).
  Both `--text` and `--file` → `use apenas um entre --text e --file` (2). File format (plain header, not `---` frontmatter):
  ```
  generated-at: <iso now>
  date: YYYY-MM-DD
  kind: brief|week|nota
  empty: true|false

  <body>
  ```
- `parse_note(path)` (`notes.py:227-271`): tolerates `---` frontmatter, the plain header (only keys `generated-at`, `date`, `kind`, `empty`),
  or no header; kind fallback by slug (`brief` → brief; `week`/`semana` → week; else `nota`); `empty` truthy ∈ {`true`,`1`,`yes`,`sim`};
  returns `slug,name,path,kind,date,generated_at,empty,is_today,body,text`.
- `daily_brief(fresh)` / `ensure_daily_brief(brain, quiet_text="Sem novidades desde a última atualização.")`: guarantees a brief dated today
  without overwriting one the agent already wrote (`notes.py:274-295`); called from `runner.py` (nightly).

### 2.15 Review queue (`brainlib/review.py`, `brain review …`) — semantics in §3.11

### 2.16 CLI (`brainlib/cli.py`)

Entry `main(argv)` (`cli.py:1898-1911`): hidden `--completions [--opts] [words…]` intercepted before parsing (prints `name:description`
lines or the `--options` of the resolved subcommand, `cli.py:1857-1895`); parse; `normalize_ids`; build `Brain()` unless the command sets
`no_brain=True` (`update`, `upstream`, `demo`, `app`); run handler; `BrainError` → `ERRO: <msg>` on stderr, exit `e.code`;
`BrokenPipeError` → 0; handler int return value = exit code.
Exit codes (module docstring, `cli.py:3`): **0 ok · 1 uso · 2 ambíguo · 3 não encontrado · 4 validação · 5 ledger corrompido**
(argparse's own usage errors also exit 2).

Shared options `_fact_opts` (`cli.py:32-40`): `--by owner|agent|system` (default `agent`), `--prov doc|observado|declarado|sem-fonte`
(no `sistema` on the CLI), `--source`, `--date` (world date, default today), `--actor` (person id), `--json`. `_common` copies the truthy
ones onto the event (`cli.py:24-29`). `--json` prints the recorded event(s) with `indent=2, default=str` (`cli.py:17-21`).

Legacy-ID normalization of arguments (`cli.py:1841-1854`): single-value args `id, goal, project, deliverable, ref, link, target, node,
process, by_decision` and CSV args `blocked_by, unblocks, projects`; skipped entirely for the `person` and `area` commands (their `id`
is a slug).

Commands **defined in `cli.py`** and the events they record (all flags/choices/defaults: Appendix A, machine-generated):

| Command | What it does / output / refusals | Event(s) recorded |
|---|---|---|
| `init [--owner-name] [--owner-id] [--alias]* [--email]` | Seeds the vault from `template/` (never overwrites), installs the pre-push hook, fixes the git fetch refspec, creates `config/brain.toml`, `watch.toml`, `.env` (chmod 600) from `.example` replacing `id = "eu"` / `name = "Dono do cérebro"`; owner id = slug of `--owner-id` or of the name; syncs agent permissions. Prints `✓ instância pronta` + created list, or a stderr warning `⚠ nada semeado: arquivos essenciais ausentes …`. (`cli.py:69-116`) | `person.added` (`by: owner`, `relation: "dono do cérebro"`) if the owner is not yet a person |
| `person add <name> [--id] [--alias]* [--role] [--relation] [--email]` | `✓ pessoa <id> · <name>` | `person.added` (`cli.py:121-125`) |
| `person alias <id> <aliases…>` | `✓ <id> +aliases: …` | `person.updated {aliases_add}` (`cli.py:126-129`) |
| `person update <id> [--name --role --relation --email]` | `✓ <id> atualizado` | `person.updated` (`cli.py:130-133`) |
| `person merge <id> --into <id> [--reason]` | `✓ <id> fundida em <into>` | `person.merged {into, reason}` (`cli.py:134-137`) |
| `person resolve <text> [--json]` | TSV `id\tname\trole`; none → `não encontrado: <text>` exit **3**; several → exit **2** | — (`cli.py:138-151`) |
| `person list [--json]` | `id name · role · aliases: …`; empty `(ninguém)` | — |
| `action open <title> …` | Owner = resolved `--owner` or the Brain owner; list = `--list` or (`mine` if owner is the Brain owner else `waiting`); effort parsed with `parse_duration`; people resolved; `require_due_decision`; without `--force`: `require_checked` (refuse ≥0.6) then prints to stderr `↳ parecidas (confira se não é a mesma): ID title (0.42) · …` for candidates ≥0.3; with `--force`: `data.not_dup` = ids of the ≥0.6 hits. Output `✓ <action line>`. (`cli.py:177-200`) | `action.opened` |
| `action update <id> …` | Builds `data` from flags; `--due-suggested` adds `due_suggested: true` + `due_reason`; `--confirm-due` → `due_confirmed: true`; `--park`/`--unpark` → `parked: true/false`; `--people` → `people_add`; `--clear-due` → drops `due`, sets `clear: ["due"]`; empty values (`None`, `""`, `[]`) dropped. (`cli.py:201-224`) | `action.updated` |
| `action close <id> [--how] [--outcome] [--delivery] [--delivery-title] [--evidence]` | `how` default `"concluída"`. Adds a `system` note to every open action blocked by this one (`desbloqueada (<id> fechada)` or `<id> fechada; ainda bloqueada por X, Y`) and to every open action listed in this action's `unblocks` that does not list it in `blocked_by` (`<id> (que a destravava) foi fechada`). A delivery is recorded when `--delivery`, or when `--outcome` is given and the action has a project, deliverable or `unblocks`. Output lists each side effect; if any focus plan exists appends `(blocos de foco futuros desta ação saem no próximo brain focus sync)`. Unknown id → `<id> não existe` (3). (`cli.py:335-369`) | `action.closed` + N × `action.updated {note}` (`by: system`) + optional `delivery.recorded {title, ref, result, evidence}` + swept `proposal.superseded` — **one atomic batch** |
| `action drop <id> --reason [--duplicate-of]` / `action reopen <id> --reason` | `✓ <action line>` | `action.dropped {reason, duplicate_of}` / `action.reopened {reason}` (`cli.py:227-233`) |
| `action dupes [--title --project --deliverable --people --link --threshold --json]` | see §2.9; empty → `(nenhum par parecido)` / `(nenhuma parecida)` | — (`cli.py:275-287`) |
| `action not-dup <id> <other> --reason` | `✓ A × B: par julgado como ações diferentes (não volta na varredura)` | `action.updated {not_dup_add: [other], note: "não é duplicada de <other>: <reason>"}` (`cli.py:236-240`) |
| `action merge <id> --into <keep> [--title] [--reason]` | Requires `--by owner` else `action merge: unificar é decisão do dono (--by owner, depois do "ok" dele); o agente propõe com brain proposal add --kind unificar-acao` (4); both must exist and differ (`…informe duas ações existentes e diferentes (ID --into ID)`, 3) and be open (`…precisam estar abertas`, 4). Transfers to the kept action: note `unificada com <dup>: <title>`, optional new title, `people_add` = dup's people + dup's owner (if different) not already there, `link` if the kept one has none, `due` when the dup's due is **firm** and (kept has none, or kept's is only suggested, or dup's is earlier), merged `blocked_by`/`unblocks` (minus the two ids, deduped). Every other open action blocked by the dup is re-pointed to the kept one (`by: system`, note `bloqueio passou de A para B (unificadas)`). (`cli.py:290-332`) | `action.updated` (keep) + N × `action.updated` (system) + `action.dropped {reason or "unificada em <keep>", duplicate_of}` + swept `proposal.superseded` — one batch |
| `action show <id> [--json]` | action line + history lines `date · type · note`; unknown → 3 | — |
| `action list [--list --project --owner --undated --all --json]` | open only unless `--all`; `--undated` = open, no due, not `watching`; sorted by (due or "9999", id); empty `(nenhuma)` | — (`cli.py:256-272`) |
| `decision add <title> --decided-by …+ [--project --context --rationale --supersedes]` | `✓ DEC-#### · title · decidido por names · date` | `decision.made` (`cli.py:373-379`) |
| `decision supersede <id> [--by-decision] --reason` | `✓ <id> substituída` | `decision.superseded {by, reason}` |
| `decision list [--project] [--json]` | newest first | — |
| `delivery <title> [--ref --result --evidence --impact]` | `✓ WIN-#### · entrega: title` | `delivery.recorded` (`cli.py:395-399`) |
| `artifact <path> --kind … --title … [--raw --people --projects --summary --link --deliverable]` | A valid `--deliverable` auto-adds its project to `projects`. `✓ artefato <id> (kind) · <deliverable>` | `artifact.added` (`cli.py:402-413`) |
| `proposal add --kind … --summary … [--target --into --evidence --issue-title --issue-body --issue-body-file]` | `framework` kind requires title + body (`proposta framework: --issue-title e --issue-body (ou --issue-body-file) obrigatórios — …`, 2), body must follow the `framework` template (`issues.require`) and pass `feedback.public_text_guard`; issue flags on another kind → `--issue-title/--issue-body só valem em --kind framework` (2). (`cli.py:417-435`) | `proposal.opened` |
| `proposal accept <id> --quote …` | `gates.verify_approval(quote, what="proposal accept <id>")`; records the acceptance **only** (no side effect on the target); for `framework` kind then calls `feedback.from_proposal` (creates/publishes the FB) and prints `→ FB-#### (status) url`. (`cli.py:436-455`) | `proposal.accepted {quote}` (`by: owner`) (+ feedback events, other slice) |
| `proposal reject <id> --quote …` | quote must be non-empty (`proposal reject <id>: --quote vazio — informe o motivo`, 4); **no** `verify_approval`/owner-presence check | `proposal.rejected {quote}` (`by: owner`) |
| `proposal list [--all] [--json]` | First runs `sweep_proposals()` and prints each on stderr `↳ proposta <id> <outcome>: <reason>`; then open ones (or all). Empty `(nenhuma aberta)` | swept `proposal.superseded` (`cli.py:456-461`) |
| `review list [--kind …] [--json]` / `review accept <ids…> --quote …` | §3.11 | per accepted proposal: `proposal.accepted` + effects |
| `plan show [--json]` | goals/projects with progress and health; PLANNING warnings `⚠ …` | — |
| `plan deliverable <id> --status … [--evidence]` | Updates the checkbox in `goals.md` (`planning.set_deliverable`, done date only for `feito`), then records; if the ledger refuses, `goals.md` is restored; appends to `PLANNING/log.md`: `<today> · <id> estado → <status> · factual (sem mudança de estrutura) · evidência: <e or —>`. Output `✓ <id> → <status>` (+ ` (goals.md já estava assim)`). (`cli.py:510-528`) | `deliverable.updated {status, evidence}` |
| `plan log --diff --reason --approval [--evidence]` | `verify_approval(what="plan log")`; log line `<today> · <diff> · <reason> · evidência: … · aprovado: "<approval>"`; `✓ mudança registrada em PLANNING/log.md e no ledger` | `plan.changed` (`by: owner`) (`cli.py:533-539`) |
| `plan add-goal <title> [--horizon --why --reason --evidence --approval]` | **Gate**. Night → `plan add-goal: proibido no noturno — a árvore é do dono, que precisa estar presente` (4); `verify_approval`; writes `goals.md`; reason default `--why` or `"novo goal"`; ledger refusal restores `goals.md`. `✓ GOAL-# criado em PLANNING/goals.md (aprovado, registrado em PLANNING/log.md e no ledger)` (`cli.py:570-592,605-611`) | `plan.changed {diff: "GOAL-# goal criado: <title>", reason, evidence, approval}` |
| `plan add-project <goal> <title> [--owner --reason --evidence --approval]` | **Gate**. Night refusal; goal must exist (`goal <g> não existe em PLANNING/goals.md`, 3); `verify_approval`; reason default `novo projeto sob <goal>`. (`cli.py:542-567,598-604`) | `plan.changed {diff: "PROJ-# projeto criado sob <goal>: <title>", …}` |
| `plan add-deliverable <project> <title> [--due --weight=1]` | **No gate**, but refused at night; project must exist (3); writes `goals.md`; log line `<today> · <id> entregável criado sob <project>: <title> · sem gate (não é goal nem projeto)`; `✓ PROJ-#.# criado em PLANNING/goals.md` (`cli.py:612-629`) | **none** |
| `plan edit <id> [--title --status --horizon --why --owner --due --weight --reason --evidence --approval]` | Night refusal; node must exist (3); nothing given → `plan edit: nada para mudar (…)` (3); goal/project → `verify_approval(what="plan edit goal|project")`; deliverable → no gate; no effective change → `<id>: nada mudou (goals.md já estava assim)`. (`cli.py:632-672`) | goal/project: `plan.changed {diff: "<id> editado · field: old → new; …"}`; deliverable: **none** (log line only) |
| `progress <node> <pct> [--note]` | `✓ <node> progresso declarado: <pct>%` | `progress.declared` hard-coded `by: owner` (`cli.py:682-685`) |
| `add [file \| --file path \| stdin]` | Batch of events as a JSON object or list. Refusals (all "nada gravado", code 4 unless noted): unreadable file (`add: não consegui ler <src>: …`, 1); invalid JSON; not an object/list of objects; any `deliverable.updated` (`add: deliverable.updated não entra por lote — use brain plan deliverable …`); any `OWNER_ONLY` type (`add: <types> não entra por lote — use o comando da porta; nada gravado`). Then per item `require_due_decision` (default `by: agent`) and `dupes.require_checked` against the pre-batch state; then one atomic `record`. Output `✓ <type> <id>` per event. (`cli.py:688-717`) | whatever the batch contains (+ sweep) |
| `validate` | Prints `⚠ PLANNING: …` warnings, `✗ <problem>` lines (exit **4** if any), `⚠ alias ambíguo '<alias>': a, b`, `✓ ledger íntegro (N eventos)` (`cli.py:720-731`) | — |
| `status [--json]` | `minhas abertas N (atrasadas N, 7d N) · aguardando outros N · conquistas 30d N · propostas N · rascunhos N · inbox N`; JSON adds `events` (`cli.py:734-743`) | — |
| `search <query> [--limit 20] [--json]` | §2.10 | — |
| `query actions|decisions|person|entity|sql …` | structured reads on the SQLite index (builds it on first use); `não consta` when empty (`cli.py:755-791`) | — |
| `index rebuild|update|status` | `✓/⚠ índice: <detail> · N eventos · last_seq N` | — |
| `render [--no-harvest] [--open [execucao\|portfolio]] [--json]` | harvest owner edits + regenerate all views | (harvest events, other slice) |
| `sync [--json]` | harvest only; `✓ <type> <id> (edição do dono)` or `nenhuma edição do dono para colher` | (harvest events) |
| `open [execucao\|portfolio] [--setup]` | guided setup when needed, else render + open panel; bridge down → code 5 | — |
| `files set --mode auto\|ide\|brain [--ide]` | `✓ abertura gravada: …` / `abertura já estava assim` | — (config) |
| `route <query> [--json]` | question routing | — |
| `agent allow <rule> [--scope tui\|runner]` / `agent permissions [--check]` | night refusal for `allow` (`agent allow: proibido no noturno — liberar permissão é decisão do dono, presente`) | — (config) |
| `migrate ids [--apply] [--include-external]` | §2.5 | `ids.migrated` (written directly, not via `record`) |
| thin dispatchers | `focus`, `outbox`, `share`, `publish`, `snapshot`, `repos`, `note`, `raw`, `seed`, `pdf`, `video`, `doctor`, `memory`, `harness`, `mcp`, `nightly`, `schedule`, `backup`, `watch`, `tui`, `setup`, `serve`, `update`, `app`, `upstream`, `demo` delegate to their modules (`cli.py:840-1035,1835-1837`) | other slices |

Commands registered from other modules (`cli.py:1306-1311`) and the events they record (from a grep of event literals; details belong to
their slices): `area add|update` → `area.added|updated` (default `--by owner`); `process add|update|retire` → `process.*`;
`opportunity add|update|status|score|evidence|promote` → `opportunity.added|updated|status|scored|evidence|promoted` (+ `plan.changed`,
`opportunity.status em-andamento` on promote; `status` defaults `--by owner`; `score` defaults `by` to `agent` with `--suggest` else `owner`);
`doc link|unlink` → `doc.linked|unlinked`; `oppdrive synced|record|suggested` → `doc.synced|linked|suggested`; `feedback …` → `feedback.*`
(+ `question.asked` at night); `ask …` (§2.13); `outbox …` → `message.*`; `publish …` → `share.*`; `focus …` → `focus.*`;
`snapshot`/`repos` → `connector.pulled|failed`; `watch remove` → `connector.forgotten`; `nightly` → `run.completed` (id `nightly`, `by: system`)
and possibly `action.opened`; onboarding → `onboarding.finished`, `person.*`, `action.*`, `question.answered|applied`.

Action line format used by all action commands (`_action_line`, `cli.py:159-172`):
`ID · <effective status> · title · dono: <name> · prazo YYYY-MM-DD (sugerido) · esforço 1h30 · depois (adiada) · PROJ-# · <list if not mine>`.

---

## 3. Rules and invariants

Numbering `R01-NN`. "Test" names a test that pins the rule (`tests/<file>::<Class>::<test>`); `—` = no test found.
**[confirmed in memory]** = reproduced with the in-memory harness described in the header (2026-11-28 frozen clock).
"Write-time only" = enforced in `Brain._normalize`/CLI and therefore **not** re-checked by `brain validate` (replay).

### 3.1 Write pipeline invariants

| ID | Rule | Enforced at | Test |
|---|---|---|---|
| R01-01 | Every ledger write goes through `Brain.record` (normalize → validate → seq/ts → fold → single append). The only other writers of `events.jsonl` are `migrate_ids` (full rewrite + a hand-built `ids.migrated` line). | `core.py:189-215`; `migrate_ids.py:427-436,474,488` | `test_review_core.py::LedgerAppendTests::test_batch_is_one_append` |
| R01-02 | A batch is all-or-nothing: any `BrainError` in any item (or in a swept event) aborts before anything is written. Each item is validated against a working state that already contains the earlier items of the same batch. | `core.py:203-211` | `test_review_core.py::LedgerAppendTests::test_batch_is_one_append`, `test_review_cli.py::AddBatchTests::test_bad_inputs_are_clean_errors` |
| R01-03 | The batch is flushed as **one** `O_APPEND` payload followed by `fsync`. If the existing file does not end in `\n`, a `\n` is prepended so the new event never glues to a hand-edited last line. | `core.py:248-266` | `test_review_core.py::LedgerAppendTests::test_last_line_without_newline_is_not_glued` |
| R01-04 | Events are separated by `\n` only; U+2028, U+0085, `\x0c` etc. live raw inside JSON strings and must not split a line (reader uses `split("\n")`, never `splitlines`). | `core.py:47-49` | `test_review_core.py::LedgerAppendTests::test_unicode_line_separators_in_text_do_not_split_events` |
| R01-05 | Line format: `json.dumps(ev, ensure_ascii=False, separators=(",", ":"))`; top-level keys in `FIELD_ORDER` (`seq, ts, type, id, date, actor, by, prov, source, data`), absent when empty, `data` always present; `data` keeps caller insertion order (fields added by the core, e.g. `owner`, come last). | `core.py:32,194-195,252` | — (shape asserted indirectly in `LedgerAppendTests`) |
| R01-06 | `seq` = seq of the **last** event + 1 (first event = 1); `ts` = now in the instance timezone, ISO-8601 with offset, seconds precision. All events of a batch get consecutive `seq`; `ts` may repeat. | `core.py:192-193`; `state.py:373-374`; `util.py:65-66` | `test_brain.py::UtilTests::test_today_frozen` |
| R01-07 | Empty values are dropped before validation: top-level keys and first-level `data` keys whose value is `None` or `""`. `False`, `0`, `[]`, `{}` are kept (so `changed: false`, `ok: false`, `pct: 0`, `blocked_by: []` are valid and meaningful). Consequence: a field can never be *cleared* by sending `""` — see the `clear` list (action) and D-18. | `core.py:94,119` | `test_brain.py::LedgerTests::test_clear_due` |
| R01-08 | Unknown top-level keys are silently dropped; unknown `data` keys are stored verbatim (no schema for optional fields). **[confirmed in memory]** | `core.py:194-195` | — |
| R01-09 | `type` must be one of the 65 `schema.TYPES`; the item must be a JSON object and `data` an object. | `core.py:92-100` | `test_brain.py::SchemaCoverageTests::test_unknown_type`, `test_review_core.py::MalformedInputTests::test_shapes` |
| R01-10 | Events of an entity type need an `id` after assignment — except `run.completed`, `plan.changed` and the entity-less types (`onboarding.finished`, `ids.migrated`). | `core.py:142-143` | — |
| R01-11 | `date` (world date) defaults to today in the instance timezone; only the first 10 chars are parsed (ISO); invalid → `data inválida: '<v>' (use AAAA-MM-DD)` with **code 1** (not 4). | `core.py:118`; `util.py:69-77` | — |
| R01-12 | Read–validate–append runs under an exclusive `flock` on `PROCESSED/_ledger/events.lock`; the state is rebuilt from disk inside the lock on every `record`, so a stale in-process cache can never produce a write. Readers take no lock. | `core.py:78-89,203-205` | — |
| R01-13 | After a successful append the in-process caches are replaced by the working state and the SQLite index is refreshed best-effort; an index failure is logged (`vault/logs/index-errors.log`) and warned on stderr but never fails the write. | `core.py:212-229` | `test_core_robustness.py::IndexUpdateFailureTests::test_record_one_succeeds_and_logs_on_index_error`, `…::test_record_one_survives_unwritable_logs_dir` |
| R01-14 | Reading never validates: `state.build` only folds. A `KeyError`/`TypeError` while folding becomes `BrainError(code=5)` naming seq, type and id. Non-JSON line → `ledger corrompido na linha N: …` (code 5). | `state.py:802-815`; `core.py:52-55` | `test_core_robustness.py::BrokenLedgerFoldTests::*` |
| R01-15 | `brain validate` replays every event through `schema.validate` against the **current** `goals.md`, flags non-increasing `seq` and duplicate ids of creating events, and keeps folding after a problem. | `core.py:272-302`; `cli.py:720-731` | `test_core_robustness.py::BrokenLedgerFoldTests::test_cmd_validate_reports_broken_ref_and_exits_4_without_traceback` |
| R01-16 | With `sweep=True` (default) the proposals made obsolete by the batch are closed in the *same* append (`proposal.superseded`, `by: system`). | `core.py:209-210,243-246` | `test_brain.py::ProposalSweepTests::test_closing_target_supersedes_in_same_batch` |
| R01-17 | An artifact's id is its vault-relative path: absolute paths are made relative to the vault, a leading `vault/` is stripped, and anything that normalizes to outside the vault is refused (`caminho fora do vault: '<p>'`, code 4; empty → `caminho obrigatório`). The same normalization is applied to `data.raw`; `data.path` is consumed as the id. | `core.py:137-141,178-187` | `test_review_core.py::MalformedInputTests::test_artifact_path_cannot_escape_vault` |
| R01-18 | Write-time-only rules (never replayed): nightly refusals (§3.3), `by`/`prov`/`source`/`actor` defaults and requirements (§3.2), the owner/list rule (§3.5), ID assignment (§3.4), `require_due_decision` and `dupes.require_checked` (CLI `action open` and `brain add` only). | `core.py:91-144`; `schema.py:176-189`; `dupes.py:174-190` | `test_brain.py::LedgerTests::test_agent_must_decide_due_on_cli_open_and_add` |
| R01-19 | `brain add` (batch door) refuses, before recording anything: any `deliverable.updated` and any `OWNER_ONLY` type, whatever the `by`. | `cli.py:702-712` | `test_review_cli.py::AddBatchTests::test_gate_events_refused_even_with_by_owner`, `…::test_deliverable_updated_refused` |

### 3.2 Provenance, `by` and `actor`

| ID | Rule | Enforced at | Test |
|---|---|---|---|
| R01-20 | `by` defaults to `agent`. Must be one of `owner \| agent \| system` (`<t>: by inválido ('<v>') — use owner\|agent\|system`). | `core.py:101`; `schema.py:200` | `test_review_core.py::MalformedInputTests::test_shapes` |
| R01-21 | `by: owner` → defaults `prov: declarado`, `source: chat`, `actor: <owner id>` (actor only when the owner id is a registered person). Explicit values win. | `core.py:107-110` | `test_brain.py::LedgerTests::test_ids_and_close_cascade` |
| R01-22 | `by: system` → default `prov: sistema`; no default `source`/`actor`. | `core.py:111-112` | — |
| R01-23 | `by: agent` has **no** default `prov`: missing → `<t>: proveniência obrigatória para fatos do agente (--prov doc\|observado\|declarado\|sem-fonte)` (code 4), for every event type. | `core.py:113-115` | `test_brain.py::LedgerTests::test_agent_needs_source` |
| R01-24 | `by: agent` on a `FACT_TYPES` event needs `source`: `<t>: --source obrigatório (artefato/RAW de onde veio)`. `FACT_TYPES` = `action.opened`, `action.closed`, `decision.made`, `delivery.recorded`, `artifact.added`, `deliverable.updated`, `proposal.opened`, `process.added`, `opportunity.added`, `opportunity.evidence`, `question.asked`, `feedback.added`. | `core.py:24-26,116-117` | `test_brain.py::LedgerTests::test_agent_needs_source` |
| R01-25 | `prov` ∈ `doc, observado, declarado, sem-fonte, sistema` (`<t>: prov inválida ('<v>') — use ['declarado', 'doc', 'observado', 'sem-fonte', 'sistema']`). The schema lets any author use `sistema`; the CLI flag offers only the first four. | `schema.py:13,201`; `cli.py:35` | — |
| R01-26 | `actor`, when present, must be a registered person (`actor: pessoa '<id>' não registrada — resolva com `brain person resolve` ou registre com `brain person add` antes`). | `schema.py:210-211,157-159` | `test_brain.py::LedgerTests::test_reject_unknown_person` |
| R01-27 | Author restrictions by type (schema level, replayed): see table below. | `schema.py:123-128,206-209` and per-type branches | `test_review_core.py::OwnerGateTests::test_approvals_need_owner` |
| R01-28 | `id`, when present, must be a string (`<t>: id deve ser texto (<v>)`); every `LIST_FIELDS` member present in `data` must be a list (`<t>: data.<f> deve ser lista`). | `schema.py:202,204-205` | `test_review_core.py::MalformedInputTests::test_shapes` |

Author matrix (R01-27) — who may sign what:

| Constraint | Applies to | Refusal (code 4) | Where |
|---|---|---|---|
| owner only (`OWNER_ONLY`) | `proposal.accepted`, `proposal.rejected`, `message.approved`, `focus.approved`, `plan.changed`, `opportunity.promoted`, `feedback.approved` | `<t>: aprovação/gate é do dono (by=owner), com a fala literal dele` | `schema.py:123-124,206-207` |
| never agent (`NEVER_AGENT`) | `feedback.pushed` (owner or system), `feedback.approved` (owner) | `<t>: não é ato do agente (by=owner)` | `schema.py:128,208-209` |
| system only | `proposal.superseded`; `ids.migrated` | `proposal.superseded: só o sistema grava`; `ids.migrated: só o sistema grava, com o mapa` | `schema.py:320-324` |
| owner only | `question.answered` | `question.answered: só o dono responde (by=owner)` | `schema.py:358` |
| agent or system | `question.asked`; `question.applied` | `question.asked: só o agente pergunta (by=agent)`; `question.applied: quem registra o efeito é o agente` | `schema.py:345,363` |
| owner only, `action.updated` only | `data.parked` (bool); `data.due_confirmed` | `<t>: parked (true/false) é só do dono (by=owner) em action.updated — adiar de propósito é decisão dele`; `<t>: due_confirmed é só do dono (by=owner) e só vale com prazo sugerido pendente` | `schema.py:243-248` |
| agent only | `data.due_suggested`; `data.ice_suggested` | `<t>: só o agente sugere prazo (by=agent); prazo do dono é declaração, sem due_suggested`; `<t>: só o agente sugere ICE (by=agent); ICE do dono é declaração, sem ice_suggested` | `schema.py:239-242,493-494` |
| owner only | opportunity status other than `ideia` (`opportunity.added`, `opportunity.status`); firm ICE (`opportunity.added`, `opportunity.scored`) | `agente só cria oportunidade em status 'ideia'`; `agente só pode gravar status 'ideia' — mover oportunidade é do dono`; `agente só grava ICE como sugestão (ice_suggested)` | `schema.py:501-506,512-513,520-521` |
| owner only | `feedback.retracted` with `mode: correct`; agent may `withdraw`/retract only its own item (`retract` also needs `evidence`) | `<id>: retract --correct exige o dono (by=owner)`; `<id>: agente só pode retirar rascunho criado por agente`; `<id>: agente só pode retratar issue criada ou publicada por ele`; `<id>: retract por agente exige evidence` | `schema.py:412-413,422-428` |
| CLI-level only (not in schema) | `action merge` needs `--by owner`; `ask answer` needs an explicit `--by owner`; `progress` is hard-coded `by: owner`; `proposal accept/reject`, `plan log/add-goal/add-project/edit`, `review accept` hard-code `by: owner` | see §2.16 / §2.13 | `cli.py:292-294,444,535,558,583,660,683`; `ask.py:60-61`; `review.py:284` |

**Structural weakness (D-01):** `by` is self-declared by the caller. Nothing authenticates that an `owner` or `system` event really came
from the owner or from the code; the only real barriers are `BRAIN_NIGHTLY` (ledger) and `BRAIN_AGENT` (approval gates only).

### 3.3 Nightly refusals (`BRAIN_NIGHTLY`)

| ID | Rule | Enforced at | Test |
|---|---|---|---|
| R01-30 | Nightly mode is on when env `BRAIN_NIGHTLY` (trimmed, case-insensitive) ∈ `1, true, yes, on`; `util.is_nightly()` is the single reader (no ad-hoc `os.environ` reads elsewhere). | `util.py:256-265` | `test_nightly_flag.py::IsNightlyTest::*`, `…::SingleReaderGuardTest::test_no_ad_hoc_read_outside_util` |
| R01-31 | At night the ledger refuses **any** event with `by: owner`, whatever the type. | `core.py:103-106` | `test_nightly_flag.py::EveryGateHonoursTruthyValuesTest::test_ledger_refuses_owner_event`, `test_brain.py::NightlyGateTests::test_forbids_approval` |
| R01-32 | At night the ledger refuses the 14 `NIGHT_FORBIDDEN` types **whatever the `by`**: `question.answered`, `message.approved`, `message.sent`, `share.approved`, `share.published`, `focus.approved`, `plan.changed`, `proposal.accepted`, `proposal.rejected`, `opportunity.promoted`, `ids.migrated`, `feedback.pushed`, `feedback.approved`, `feedback.retracted`. | `core.py:29-31,103-104` | `test_review_core.py::NightlyTests::test_structural_gates_refused_at_night_whatever_the_by` |
| R01-33 | At night `focus.applied` is refused when `data.mode == "google"` (the `ics` mode is allowed). | `core.py:102-104` | `test_review_ports.py::FocusPortTests::test_nightly_apply_google_touches_nothing_in_calendar` |
| R01-34 | One message for all three: `<t>: proibido no noturno — exige o dono presente (aprovação/envio/publicação)` (code 4). The check runs before prov/source checks and before validation. | `core.py:105-106` | as above |
| R01-35 | Nightly refusals that live outside the ledger (this slice): `note add` / `note edit`; `plan add-goal`, `plan add-project`, `plan add-deliverable`, `plan edit`; `agent allow`; `migrate ids`; every `gates.verify_approval` / `require_owner_present` call (`proposal accept`, `review accept`, `plan log`, `ask answer`, …). Exact strings in §2. | `notes.py:94-95,133-134`; `cli.py:547-548,575-576,612-613,635-636,999-1000`; `migrate_ids.py:365-366`; `gates.py:19-34` | `test_brain.py::NoteTests::test_rejects_unknown_link_empty_text_and_nightly`, `…::PlanAddTests::test_nightly_refuses`, `…::PlanAddTests::test_edit_nightly_refuses`, `…::AgentAllowTests::test_cli_and_nightly`, `…::MigrateIdsTests::test_refuses_nightly_and_is_a_noop_on_a_new_instance`, `test_review_queue.py::ReviewQueueTests::test_nightly_refuses_batch_accept_without_recording` |
| R01-36 | Allowed at night: every `agent`/`system` event not listed above — notably `question.asked`, `proposal.opened`, the sweep's `proposal.superseded`, `action.*` by agent, `artifact.added`, `connector.*`, `run.completed`, `feedback.added/failed/synced`, `doc.*`, `opportunity.added` (idea) — plus `note write` (derived notes, no event). | `core.py:103-106`; `notes.py:198-200` | `test_brain.py::ProposalSweepTests::test_nightly_may_supersede`, `…::AskTests::test_cli_and_nightly` |
| R01-37 | `BRAIN_AGENT` (set for headless agent children by the runner and the TUI bridge) is **not** read by the ledger. It only makes `gates.require_owner_present` refuse: `<what>: o agente não pode aprovar no lugar do dono (BRAIN_AGENT)` · `… o noturno … (BRAIN_NIGHTLY)` · `… o agente no noturno … (BRAIN_AGENT/BRAIN_NIGHTLY)` (code 4). | `gates.py:19-34`; `runner.py:188,270`; `tui/bridge.py:111` | `test_open_gates.py::OpenGatesUnitTests::*`, `…::OpenGatesCliTests::*` |

### 3.4 ID assignment

| ID | Rule | Enforced at | Test |
|---|---|---|---|
| R01-40 | For the 11 prefixed entities the id is assigned by the ledger at record time; any `id` supplied by the caller on a creating event is **overwritten**. Creating events: `action.opened` (`TASK`), `decision.made` (`DEC`), `delivery.recorded` (`WIN`), `proposal.opened` (`PROP`), `message.drafted` (`MSG`), `share.requested` (`PUB`), `focus.planned` (`FOCUS`), `process.added` (`PROC`), `opportunity.added` (`OPP`), `question.asked` (`ASK`), `feedback.added` (`FB`). | `core.py:125-126`; `schema.py:52-105` | `test_brain.py::LedgerTests::test_ids_and_close_cascade` |
| R01-41 | Next number = `max(existing numbers of that collection) + 1`, or 1; rendered `PREFIX-%04d` (grows to 5+ digits after 9999; all regexes use `\d{4,}`). There is no stored counter: the number is derived from the folded state, one counter per prefix. Inside a batch, ids are consecutive because each item is folded before the next is numbered. | `state.py:384-387` | `test_brain.py::IdsTests::test_legacy_input_is_stored_in_the_new_format_and_sequence_continues` |
| R01-42 | Numbers are never reused because entities never leave their collection: closing, dropping, retiring, superseding, cancelling or withdrawing only changes status. A dropped `TASK-0007` keeps the number forever; the next action is `max+1`, gaps are never refilled. A legacy `A-0146` counts as `TASK-0146` (the fold normalizes on read). | `state.py:453-454,517-524`; no delete path exists for prefixed entities | `test_brain.py::IdsTests::test_ledger_still_in_old_names_is_readable_and_continues_in_the_new_ones` |
| R01-43 | Person id = `slugify(given id or name, 32)`; while taken, suffix `-2`, `-3`, …. Names without latin letters/digits slug to `item` (only the *owner* gets the `dono` fallback, via `owner_slug`). **Exception to "never reused": a merged person is popped from `people`, so its id becomes available again (D-09).** | `core.py:127-132`; `util.py:92-102`; `state.py:419` | `test_brain.py::LedgerTests::test_merge_duplicate_person`, `test_review_cli.py::InitTests::test_owner_slug_fallbacks` |
| R01-44 | Area id = `slugify(given id or name, 32)`, must match `^[a-z0-9]+(-[a-z0-9]+)*$` and must not exist (no auto-suffix): `area: id inválido '<id>' (slug minúsculo-com-hífens)` / `área '<id>' já existe — use area.updated`. | `core.py:133-134`; `schema.py:450-452` | `test_brain.py::PortfolioStateTests::test_area_and_ids` |
| R01-45 | `doc.*` events: id is forced to `data.target` (`PROC-…`/`OPP-…`). Artifact: id = vault-relative path (R01-17). Connector: id = caller's stable key. Run: caller's id (`nightly`), optional. `deliverable.updated` / `progress.declared`: id must be a node of `goals.md` (`GOAL-#`, `PROJ-#`, `PROJ-#.#` are numbered by `planning.py`, other slice). | `core.py:135-141`; `schema.py:282-283,325-326` | — |
| R01-46 | Canonical formats: `TASK/DEC/WIN/PROP/MSG/PUB/FOCUS/PROC/OPP/ASK/FB-\d{4,}`; `GOAL-\d+`; `PROJ-\d+`; `PROJ-\d+\.\d+` (no zero padding for plan nodes). | `ids.py:16-39` | `test_brain.py::IdsTests::test_normalize_translates_legacy_and_keeps_new` |
| R01-47 | Duplicate ids of creating events are impossible on write and reported on replay (`id duplicado <id>`); `person.added` on an existing id → `pessoa '<id>' já existe — use person.updated (alias)` (unreachable through `record`, which suffixes first). | `core.py:289-292`; `schema.py:219-220` | — |
| R01-48 | `ids.number(ref)` → first run of digits after a `-` (`PROJ-3.2` → 3); non-string → `ID inválido (esperava texto): <v>`; no number → `ID sem número reconhecível: '<v>'` (both **code 2**). Unused by production code (D-27). | `ids.py:115-124` | `test_eng_core_hygiene.py::TestRubricAndIdsGuards::test_ids_number_guards` |

### 3.5 Action owner / list rule (`Brain._action_owner`, write-time only)

`me` = the Brain owner id (`[owner].id`). `"eu"` (accent/case-folded) in `data.owner` is replaced by `me` first (`core.py:152-153`).

| ID | Event | Input | Result | Where |
|---|---|---|---|---|
| R01-50 | `action.opened` | no `list`, no owner or owner = `me` | list stays implicit (`mine` on fold), `data.owner = me` | `core.py:155-166` |
| R01-51 | `action.opened` | no `list`, owner ≠ `me` | `data.list = "waiting"` is written | `core.py:156-158` |
| R01-52 | `action.opened` | `list: mine`, owner ≠ `me` | refused: `action.opened: lista mine é sua (<me>), mas o dono é <owner> — o que outra pessoa deve a você é lista waiting` (4) | `core.py:161-164` |
| R01-53 | `action.opened` | `list: mine`, no owner | `data.owner = me` | `core.py:165` |
| R01-54 | `action.opened` | `list: waiting\|watching`, no owner | not filled → schema refuses `action.opened: campo obrigatório ausente: data.owner` **[confirmed in memory]** | `schema.py:198-199` |
| R01-55 | `action.updated` | `list: mine`, owner ≠ `me` | refused: `action.updated: lista mine é sua (<me>), mas o dono é <owner> — …` (4) | `core.py:168-171` |
| R01-56 | `action.updated` | `list: mine`, no owner, current owner ≠ `me` | `data.owner = me` is added to the event | `core.py:172-173` |
| R01-57 | `action.updated` | no `list`, owner ≠ `me`, current list = `mine` | refused: `action.updated: <id> está na lista mine (sua); para dar a <owner> mude a lista junto: --list waiting` (4) | `core.py:174-176` |
| R01-58 | any | `list: waiting\|watching` with owner = `me`, or moving `mine → waiting` without a new owner | accepted: the invariant is one-directional (`mine ⇒ owner = me`), `waiting`/`watching` may be owned by anyone, including `me` **[confirmed in memory]** | `core.py:146-176` |

Tests: `test_brain.py::MineIsAlwaysTheBrainOwnerTests::test_mine_fills_the_owner_and_eu_means_the_brain_owner`,
`…::test_mine_with_someone_else_is_refused_and_someone_else_defaults_to_waiting`,
`…::test_updating_the_list_to_mine_fills_the_owner_and_handing_off_needs_waiting`, `…::test_cli_accepts_eu_in_owner_and_people`.
The CLI pre-computes the same default (`cli.py:178-179`) and also accepts `eu` in every person argument (`cli.py:46-48`).
Not covered by the rule: `person.merged` of the Brain owner re-points `mine` actions to another person (D-10).

<!-- CONTINUE -->
