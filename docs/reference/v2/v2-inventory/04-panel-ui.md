> **Status: partial — sections 1 and 2.1–2.3 are written (shell and build, boot and helpers, freshness); the page-by-page specification is missing (see `spec/04-ui.md` and the v2 screenshots described there).** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# Brain v2 inventory — slice 04: the HTML panel UI (complete UI specification)

Source: clean clone `sbf` at commit `0399292` (v2.63.4). All `file:line` references are relative to that clone;
`core.js`, `extra.js`, `forms.js`, `dashboard.css`, `onboard.css`, `shell.html` live in `brainlib/assets/src/`.
Product strings are quoted verbatim in Brazilian Portuguese; prose is English.

## 1. Scope read

| File | Lines | Bytes | Read in full? |
|---|---|---|---|
| `brainlib/assets/src/shell.html` | 82 | 3,948 | yes |
| `brainlib/assets/src/core.js` | 2,103 | 163,808 | yes |
| `brainlib/assets/src/extra.js` | 4,768 | 310,515 | yes |
| `brainlib/assets/src/forms.js` | 433 | 32,362 | yes |
| `brainlib/assets/src/dashboard.css` | 852 | 65,430 | yes |
| `brainlib/assets/src/onboard.css` | 241 | 18,370 | yes |
| `scripts/build_assets.py` | 65 | 3,282 | yes |
| `guides/user-guide.md` | 1,081 | 68,345 | yes (all 13 sections; §8 "O painel — um passeio", lines 691-852, is the panel tour) |
| `docs/ui-audit/2026-11-19/README.md` | 29 | 2,476 | yes (the 35 PNG before/after shots were listed, not opened) |
| `AGENTS.md` (constitution) | 487 | 33,291 | yes |

Method: static reading of every file above, plus a headless-Chrome probe of the panel that `brain demo` renders
(`tmp-04/demo/vault/FRESH/dashboard/index.html`, 787,175 bytes, payload 116,437 bytes, 42 routes visited, 0 JS errors,
0 `undefined`/`NaN` in rendered text). Claims confirmed by that probe are tagged **[probe]**; everything else is by reading.

## 2. Feature inventory

### 2.1 Shell, build and delivery

| Item | Fact | Where |
|---|---|---|
| Artifact | One self-contained HTML file per variant: CSS, JS, favicon (base64 SVG) and the JSON view model are all inlined; no external request is needed to open it | `scripts/build_assets.py:30-53` |
| Variants | `dashboard.html` (title `Brain`, `window.PF_ONLY = false`) and `portfolio.html` (title `Brain — Portfólio`, `PF_ONLY = true`) | `scripts/build_assets.py:43,57-58` |
| JS order | one `<script>`: `window.PF_ONLY=…;` + `forms.js` + `extra.js` + `core.js` (tests split on `<script>`) | `scripts/build_assets.py:41-44` |
| CSS order | `dashboard.css` then `onboard.css` (wizard, scoped under `.obw`/`.obnav`) | `scripts/build_assets.py:32-34` |
| Placeholders | `__CSS__`, `__MARK__` (twice: favicon + sidebar logo), `__EXTRA__`, `__CORE__` are replaced at build; `__DATA__` must survive the build; any other `__[A-Z]+__` aborts; sources may not contain `</script` | `scripts/build_assets.py:38-52` |
| Logo crop | `brain.svg` viewBox `0 0 1024 1024` → `96 112 832 832` (drops the Apple icon-grid margin); aborts if the viewBox is not found | `scripts/build_assets.py:20-27` |
| Data injection | `render_html` replaces `__DATA__` with the JSON view model, escaping `<`, `>`, `&`, U+2028, U+2029 as `\uXXXX`; `render_shell_html` injects `{}` (the bridge serves the shell and the panel fetches `/api/model`) | `brainlib/render.py:39-46` |
| CSP | `default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data:; font-src 'self' data:; base-uri 'none'; form-action 'none'` | `shell.html:6` |
| Language | `<html lang="pt-BR">`, viewport `width=device-width, initial-scale=1` | `shell.html:2,5` |

DOM skeleton (`shell.html`), every id is used by JS:

| Region | Elements (id → role) | Line |
|---|---|---|
| Sidebar `aside.side#side` | `.brand` (logo + "Brain"); `#faces` (face carousel); `nav#tabs` (per-face tabs); `button#openpal` "Comandos e busca" `⌘K`; `.foot-row` with `#avatar` (initial, default `V`), `#ownername` (default `—`), `#theme` (title "alternar tema", glyph `☀`); `.sb-status` with `#svc-pill` (hidden), `#verbadge` (`v?`, title "versão e novidades", `aria-haspopup="dialog"`), `#freshbadge` (hidden) | `shell.html:13-29` |
| Main `main.col` | `.toprow`: `#burger` `≡` (title "menu (mostra a barra lateral)"), `#clidot` (title "ponte CLI — clique para abrir/fechar o console (\`)", children `.cdot`, `<small>CLI</small>`, `#conbadge` title "linhas novas no console"); `#view` (the page outlet) | `shell.html:30-37` |
| Palette `#palback` | `.palette[role=dialog][aria-label="Paleta de comandos"]`; input `#palq` placeholder "Buscar ou rodar: tente  TASK, foco, aprovar, ou digite  brain …"; hint `↑↓ · ↵`; `#pallist`; confirm strip `#palconfirm` with `#palcmd`, `#palnote`, buttons `#palcancel` "cancelar" / `#palrun` "executar" | `shell.html:40-53` |
| Console `#console` | header "console" + `#conmode` + close `#conx` `×` (title "fechar"); `<pre id="conout">` | `shell.html:55-58` |
| Toast | single `#toast` div | `shell.html:59` |
| News dialog `#newsback` | `[aria-label="Novidades da versão"]`; `#newstitle` "Novidades"; hint "esc fecha"; `#newsmeta`; `#newslist`; `#newslog` (hidden); `#newshow`; `#newsfb` (`aria-live="polite"`); `#newsact` (`data-brain-update="1"`, two labels: `.only-live` "Atualizar agora" / `.only-portrait` "Copiar comando"); `#newschangelog` "ver changelog"; `#newsclose` "fechar" | `shell.html:61-76` |
| Payload | `<script id="data" type="application/json">` | `shell.html:78` |

### 2.2 Boot, view-model normalisation and shared render helpers (`core.js:1-245`)

| Item | Behaviour | Where |
|---|---|---|
| Payload read | `RAW_DATA = JSON.parse(#data)`; `SERVE_ORIGIN` = `http:` + hostname `127.0.0.1`; `IS_SHELL` = served and payload is `{}`; `HYDRATED = !IS_SHELL` | `core.js:7-10` |
| `normalizeBrain(m)` | Fills every key so no view reads `undefined` (the portfolio variant ships a subset: `actions, artifacts, decisions, doc_kinds, form_static, forms, generated_at, goals, owner, people, portfolio, projects, today` **[probe]**). Defaults: `owner {id:"eu", name:"Dono"}`; `update {version:"?", news:[], cli_cmd:"", checked_at:"", behind:0, ahead:0, remote_version:""}`; `open {mode:"auto", ide:"", reader:false}`; `freshness` (ages null, `stale {dump,render,memory_sync,inbox:false}`); `daily_brief {exists:false,is_today:false,date:null,generated_at:null,empty:false,text:""}`; `counts`; `review {total:0,counts:{},batch_acceptable:0,ports:0}`; `timeline {past,future,back,ahead}`; `portfolio.matrix` with the 4 quadrant keys `ganho rápido`, `aposta`, `preencher depois`, `evitar`; `onboarding {needed:false}`; `memory_mode ""` | `core.js:11-93` |
| `publishes` | Derived client-side from `shares` when absent: `{id, title: basename(report) or id, to: destination or "—", status, date, link, report, files}` | `core.js:88-91` |
| Indexes | `A` actions, `D` decisions, `P` projects, `G` goals, `PE` people, `ART` artifacts, `DL` deliveries, `DD` deliverables_done (prototype-less maps keyed by `id`) | `core.js:95-97` |
| `esc` | Escapes `& < > " '` | `core.js:99` |
| Dates | `WD = dom seg ter qua qui sex sáb`; `fmtD` → `DD/MM`; `fmtDL` → `DD/MM/AAAA`; `fmtDW` → `sex 27/11` (parsed at `T12:00:00` local); missing → `—` | `core.js:100-103` |
| `dur(min)` | `—` when 0/absent; `45min`; `2h`; `1h05` | `core.js:104` |
| `progTxt(p)` | "sem entregáveis" or `N% · done/total entregáveis` + ` · peso wd/wt` when weights differ from counts. **Defined, never called** (grep: only the definition) | `core.js:105-111` |
| `bar(pct,big)` / `donut(pct,size)` | progress bar (`.bar`, `.bar.big`) / SVG ring 44px default, stroke 5, track `--chip2`, value `--accent`, centre text pct or `—` | `core.js:112-119` |
| `chip(level,label)` | `<span class="chip h-<level>">`; unknown level only `console.warn("[chip] modificador sem estilo mapeado:")` | `core.js:123-126` |
| ID chips / links | `idc` → `<code class="idchip">`; `aL` → `#action/<id>` only if the action is in the model; `dL` → `#decision/<id>`; `pL(id,long)` → `colsHref(id)`; `peL` → `#person/<encodeURIComponent(id)>` showing the person **name**; unknown ids render as plain chip/text | `core.js:127-131` |
| `empty(t)` / `panel(title,body,extra)` | `.empty` box; `<section class="panel">` with optional `<h2>` | `core.js:132-133` |
| Filter dropdown `dd()` | Pill button `.dd-btn[aria-haspopup=listbox][aria-expanded]` + `.dd-pop[role=listbox]` of `.dd-opt[role=option]`; placeholder option has value `""`. Click toggles (only one open); choosing fires bubbling `ddchange` `{value}`; outside click closes. Keys while open: `Esc` close, `↑/↓` move `.hover`, `Enter` picks hover or current. `aria-expanded` is **not** reset to false on outside-click/Esc/choose | `core.js:137-197` |
| Global click delegates in the same handler | `[data-src-grp]` → collapse/expand a source group; `[data-src-sort]` → flip `S_SORT` asc/desc; `[data-src-toggle]` → runs `brain watch edit <key> --set enabled=true|false` | `core.js:148-171` |
| `dueTxt(a)` (deadline text) | closed: "✓ feita DD/MM" / "× descartada DD/MM" (muted); no due: "sem prazo"; parked: weekday+date muted, title "adiada de propósito — não conta como atrasada" (+ "sugerido"); agent-suggested due: `.dsug`, title = `due_reason` or "prazo sugerido pelo agente", "⚠ … sugerido · Nd atrasada" / "· em Nd" / "· hoje"; overdue: `.late` "⚠ sex 27/11 · 1d atrasada"; due within 7 days: `.soon` "· em Nd" / "· hoje"; else plain weekday+date | `core.js:200-209` |
| `card(a)` (action kanban card) | classes `is-late` (overdue and not parked), `is-parked`, `is-blocked`; header: id link, chip `alta` (level `em-risco`) when `priority=="alta"`, chip `info` with `owner_name` when not mine; title; meta: `dueTxt · effort · project id`; blocked line "⛔ TASK-… (owner)" | `core.js:212-221` |
| `actionTable(ids, cols)` | Columns `ID`, `Quem`*, `O quê`, `Prazo`, `Estado`*, `Idade`* (`Nd`), `Projeto`* (* optional); empty → `—`; status chip is `em-risco` for `bloqueada` else `info` | `core.js:222-232` |
| `decisionTable(list)` | `Data · ID · Decisão · Quem decidiu · Projeto · Fonte`; superseded rows get class `sup` and "→ DEC-…"; source cell = `source_label [prov]`; empty "Nenhuma decisão registrada." | `core.js:233-239` |
| `timelineList(items, limit=60)` | Row = `DD/MM · kind · <id link or "Ver" file link when id contains "/"> title (who) · project`; class `k-<kind>`; empty "Sem eventos registrados." | `core.js:240-245` |

### 2.3 Freshness badge and stale banner (`core.js:247-311`)

| Item | Behaviour | Where |
|---|---|---|
| `freshnessSummary(f)` | `anyStale` = any of `stale.dump/render/memory_sync/inbox`; age = max(`last_dump_age_h`, `last_render_age_h`). Label: only-inbox-stale → "dados desatualizados"; no age → "dados desatualizados" / "dados de hoje"; `<24h` → "há Nh" if stale else "dados de hoje"; 1 day → "dados de ontem"; else "há N dias". Tone class `fresh-warn` / `fresh-ok`. Tooltip parts joined by ` · `: "dump: 3h (limite 24h)", "render: …", "memória: …" (when known or stale), "inbox: N (age) (limite ≥N / Nh)" | `core.js:259-294` |
| Banner text | `ageDays ≥ 2` and not inbox-only: "Última atualização há N dias — 'não consta' pode ser falso negativo." else "Dados desatualizados — 'não consta' pode ser falso negativo."; detail "Pendente: dump, render, memória, inbox (N)." | `core.js:290-302` |
| Banner controls | `section.fresh-banner#freshbanner[role=status]`: primary button `[data-brain-update]` ("Atualizar agora" live / "Copiar comando" retrato), "Ver saúde" (`#fresh-health-btn`), "Dispensar hoje" (`#fresh-dismiss-btn`, `aria-label="Dispensar por hoje"`) | `core.js:303-310` |
| Dismissal | `localStorage["brain.freshness.dismissed"] = <today ISO>`; the banner reappears the next day; storage errors are swallowed | `core.js:248-258` |

<!-- CONTINUE -->
