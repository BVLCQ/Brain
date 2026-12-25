# P6-03 — Exports: survey map (`path:line`), read on `origin/main` = `bd3d5ff5`

Read-only. Nothing below was changed. Line numbers are of that commit.

## The row, the phase, the law

| Where | What is there |
|---|---|
| `docs/plan/ROADMAP-TASKS.md:152` | `\| P6-03 \| 6 \| Exports \| code \| — \| P6-01a \| E-18, J-03, K-05 \|` — no pick, so the task does not wait |
| `docs/plan/ROADMAP-TASKS.md:153` | P6-04 Goal export folders (UI, `Sim — planejamento F, goal B`, depends on P6-03, C-09) |
| `docs/plan/ROADMAP-TASKS.md:160` | P6-08 Portas and Privacidade (`Sim — cfg-portas D, cfg-privacidade B`), depends on P6-03 among others |
| `docs/plan/ROADMAP-TASKS.md:163` | P7-02 `reports` (`Sim — relatorios E, encomendas A`), depends on `P7-01 P6-03` |
| `docs/plan/ROADMAP-TASKS.md:21–30` | how a split is lettered; Forma `migration` ships alone; Tela from `docs/prototipo/escolhas.js` |
| `docs/plan/phases/phase-6-doors.md:22` | P6-03's long row: the engine and its first kinds (goal, the opportunity map), formats, destinations, Drive-as-Doc, kinds registered by extensions (P4-12), replace with undo, the editor of `Preference#export_defaults`; tests: "renders offline … and escapes untrusted strings; replace and undo round-trip" |
| `docs/plan/phases/phase-6-doors.md:23` | P6-04's row (the per-goal folder, "Exportar goal", Auto-sync refreshes local folders only) |
| `docs/plan/checklists/` | `P6-01.md`, `P6-05.md` — **no `P6-03.md`** |
| `docs/plan/checklists/P3-13.md:119,125` | "Each door's destinations arrive with the door (Phase 6)"; "Export defaults get their editor with the exports (P6-03 …): until then nothing reads them." |
| `docs/plan/checklists/P4-12.md:71` | "the kinds of the extensions that are on are what the Core's exports read (P6-03 runs …)" |
| `docs/plan/checklists/P6-01.md:16,112,125` | the Drive destination is `google`'s; the door's own record (P6-03's export) for a `google` door; an export past `PROMPT_MAX` decides |
| `docs/plan/jira-cards.md:142` | "P6-03 \| Exportações em Markdown e HTML interativo \| arquivo abre sem internet; substituir e desfazer" |
| `docs/product/decisions.md:209` | **J-03** (Markdown + rich interactive HTML; local + Drive; replace; destinations remembered) |
| `docs/product/decisions.md:134` | **E-18** (no static "retrato" panel; two dated exports remain) |
| `docs/product/decisions.md:225` | **K-05** (the opportunity map export, in `opportunities`) |
| `docs/product/decisions.md:215` | **J-09** (a Drive file is updated in place; replacing an export adds a revision) |
| `docs/product/decisions.md:92`, `:85`, `:84` | **C-09**, **C-02**, **C-01** |
| `docs/product/decisions.md:285` | **N-12** (the on-demand copy through the agent is dropped; a Drive for desktop folder is only a folder) |
| `docs/spec/06-doors.md:1–16` | the doors; "Exports: local in the Core; the Google Drive destination is the `google` extension" |
| `docs/spec/06-doors.md:33–50` | §2 the door contract (switch, connection, approval `exact_payload`, record `PUB-`, undo, route); the four steps of a Google door run |
| `docs/spec/06-doors.md:114–142` | **§4 Exports, share and publish** — kinds, formats, destinations, replace, approval |
| `docs/spec/06-doors.md:144–149` | §5 Goal export (C-09) — P6-04's |
| `docs/spec/02-domain-model.md:25` | `PUB-` Export / publication `####` |
| `docs/spec/02-domain-model.md:763–764` | the `Export` record's fields |
| `docs/spec/02-domain-model.md:581–584` | export requests join the review queue as their models land |
| `docs/spec/02-domain-model.md:609`, `:660`, `:662` | `Goal` has an export folder; `Goal.add`/`revise` carry it |
| `docs/spec/02-domain-model.md:849` | `Preference` holds export defaults |
| `docs/spec/03-api-cli-mcp.md:297`, `:309–311` | `brain_doors`: `export`; the Core serves `backup` in the `doors` area |
| `docs/spec/04-ui.md:164–169` | record pages (exports among them) |
| `docs/spec/04-ui.md:185`, `:190–200` | the `exact_payload` gate; how a gate works |
| `docs/spec/04-ui.md:132` | Planejamento: "per-goal export (C-09)" |
| `docs/spec/04-ui.md:470` | "A static file mode that looks live \| gone; dated exports say what they are (E-18)" |
| `docs/spec/07-agents-and-pipeline.md:139` | recurring step 6 "exportações: refresh goal exports in local folders (C-09)" — P6-04's |
| `docs/spec/11-extensions.md:27`, `:57`, `:157`, `:410` | local exports are the Core's; an `export kind`; `export_kind`; "Templates for exports are Liquid with autoescape" |
| `docs/spec/01-architecture.md:92` | the hidden `.entrada/` staging convention |
| `docs/adr/0003-autonomy-approvals-and-undo.md:24–29`, `:41–43` | the four classes; the inverse is mandatory |
| `docs/adr/0025-the-readings-of-the-backup.md`, `docs/adr/0027-…` | the ADR shape for readings (items with fallbacks) |
| `docs/plan/QUESTIONS.md` | highest today `### Q-49` (49 questions); the next free is Q-50 **after a re-read** |
| `docs/adr/` | highest `0028-the-stop-of-the-local-decider.md`; the next is 0029 |
| `docs/reports/google-connector.md:103`, `:111–112`, `:120`, `:48`, `:64–65` | no content rewrite keeps a file's ID; a Doc carries the Markdown, the HTML does not fit; a Doc is created through a Drive tool; `create_file`, `read_doc`, `update_doc` inputs |

## What exists in the code

| Where | What is there |
|---|---|
| `lib/brain/extensions/points.rb:306–314` | `export_kind(key, label:, build:)` — a kind's label and **the class of its own that builds it**; "The Core's exports (P6-03) run it, as Markdown and as HTML" |
| `lib/brain/extensions/registry.rb:9` | `export_kind` in `POINTS` |
| `test/lib/brain/extensions/agent_points_test.rb:71–81` | the point's refusals (`point_invalid`, `point_taken`); the builder must be the extension's own class |
| `test/fixtures/files/extensions/batches/lib/batches/engine.rb:22` | a test extension already registers `export_kind :prateleira, build: "Batches::Export"` |
| `app/models/doors.rb:1–8` | the door run's module |
| `app/models/doors/agent_run.rb:22–25` | `Doors::AgentRun.call(door, payload:, token:, harness:, session:, retry_of:, prov:, source:)`; refuses inside a transaction; **no caller in `app/` except the retry** |
| `app/models/doors/attempt.rb:13–30`, `:203` | `STATUSES`, `DRIVE_FILE`, `KINDS` (read-back tools), `REQUIRED`, `RETRY_TOOL`, `#retry`; "Never the payload's content: … the door's own record holds the content" |
| `extensions/google/extension.yml:5`, `:17–44` | "The Drive export destination's engine … lands with P6-03"; the doors `calendar`, `drive`, `docs` and their tools, `per_item_exact_payload` |
| `extensions/google/lib/google/engine.rb:4` | "the export kinds this extension owns land with P6-03" |
| `app/models/connections/probe.rb:4`, `:20–21`, `:165` | capabilities read from the tools' inputs; `replace_file_content` = `update_file` + `content` |
| `config/locales/pt-BR.yml:5244` | the standing note for a connector that cannot rewrite a file in place |
| `config/locales/pt-BR.yml:5294`, `:5299` | the door `exports` ("Exportações para o Drive") and what it does |
| `app/models/gate.rb:18`, `app/models/gate/dialog.rb:57–58`, `app/views/gates/_dialog.html.erb:17` | `exact_payload` is a gate kind and the dialog renders it |
| `app/controllers/concerns/gateable.rb` (211 lines), `commandable.rb:108,123` | the gate's ticket; `ui: false` is JSON-only; the owner-act refusal key |
| `app/models/review_queue.rb:8–10`, `:42` | `KINDS = %w[ proposal ask dupe ]`, `FILTERS`, the gate per kind |
| `app/models/autonomy/policy.rb:13`, `:23`, `:25` | the classes and who may: `owner_act` (agent → `:verdict`), `door` (agent → `:gate_required`), unattended forbidden |
| `app/controllers/configurations/backup_copies_controller.rb:7` | `command "doors.backup", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", params: {}, example: {}` — the `doors` area's one command today |
| `app/mcp/brain_mcp/group.rb:24` | `"doors" => "brain_doors"` |
| `app/mcp/prompts/recap.md:10`, `publish.md:11` | the prompts already tell the agent to call **`brain_doors.export`** |
| `app/views/goals/_export.html.erb:1–13` | the goal page's Exportar tab, a placeholder: "Exportar e escolher a pasta ainda não estão disponíveis nesta versão." |
| `app/views/goals/show.html.erb:36–37`, `app/controllers/goals_controller.rb:5`, `:14–16` | the tab `exportar`; "Exporting is P6-04's" |
| `config/locales/pt-BR.yml:2448–2453` | `planning.goal.export.*` (title, body, folder, no_folder, later) |
| `app/models/goal.rb:10`, `:16–21`, `:48`, `:92`; `db/schema.rb:344–350` | `export_folder` is a column the owner sets with the goal |
| `extensions/opportunities/app/views/opportunities/pages/_map.html.erb:3` | "Exporting the map is P6-03's." |
| `extensions/opportunities/extension.yml:13–25` | `exports`, `reads`, `records: [opportunity]`, `doors: {}` |
| `extensions/opportunities/app/models/opportunities/portfolio.rb:4`, `row.rb:46`, `opportunity.rb:177` | the map's sources, read through `processes`' exported fields |
| `app/models/preference.rb:29–31`, `:34`, `:184–198`, `:236–237` | `acts :backup_changed` (owner act with undo); `export_defaults` a validated Hash; the backup settings written into it |
| `app/models/backup/settings.rb:2`, `:28`; `backup/restore/side.rb:43`, `:108`; `backup/restore/closing.rb:67` | the backup's key in the same bag; how the bag travels through a restore |
| `app/models/backup/folder.rb:1–26`, `:60–63`, `:134–136`, `:152` | the folder judge (second use of the rule `Harness::ConfigFolder` holds): `~`, shortcuts, never inside Brain's folders, proved by writing, `SYNCED` named |
| `app/models/backup/in_person.rb:1–16` | the owner at his own screen, an argument nobody can forget |
| `app/controllers/configurations/backup_controller.rb:1–29`; `app/views/configurations/backup/` | the pattern the defaults editor will follow (no command; a refusal beside the field) |
| `test/integration/catalog_parity_test.rb:17–25`, `:57–63` | `NOT_YET_COMMANDS`; `OWNER_IN_PERSON` holds `configurations/backup#update` |
| `app/models/auto_sync.rb:8–11`, `:35`; `app/models/auto_sync/steps.rb:62–65` | step 6 `exports` raises `Run::Skipped`: "not built yet (P6-03)" — it is P6-04's refresh |
| `app/models/codes.rb:8`, `:13–14` | `"PUB" => 4`; legacy `S-` |
| `config/routes.rb:31–50` | code-constrained routes (`Codes.pattern("GOAL")`) |
| `app/assets/tailwind/themes.css:1–14` | the two themes; light by default, dark by the system's preference with no `data-theme` |
| `app/assets/builds/tailwind.css` | the compiled stylesheet, 210,453 bytes on this checkout (per checkout; built by `bin/rails tailwindcss:build`) |
| `lib/brain/updater/durable.rb:10` | `Durable` (fsync) |
| `app/models/original/shelf.rb`, `lib/brain/updater/restore/moves.rb` | the `.entrada/` staging convention in use |
| `app/models/health/checks.rb` → `Health::Checks.machine.data_dir` | the data folder (`BRAIN_DATA_DIR`, else `storage`: `config/database.yml:58`) |
| `Gemfile` | no `liquid`, no Markdown gem (`sqlite3`, `mcp` …) |
| `app`, `lib` | no `json_escape` use; no ERB outside `app/views`; no `Export` model; **no route with "export"** |
| `test/models/doors/agent_run_test.rb`, `attempt_test.rb` | the runner's tests (a fake harness) |
| `test/snapshots/command_catalog.json`, `mcp_contract.json`, `mcp_resource_contract.md`, `extension_contracts/` | the snapshots a new command regenerates |
| `test/evidence/P6-01c.json` | a scenario's shape (seed line, steps, `expect_text`, `screenshot`) |
| `docs/plan/checklists/P6-05.md:1–16` | the checklist's shape (rulings table, ADR of readings) |

## Brain 2, the oracle

| Where | What it did | What Brain 3 keeps / drops |
|---|---|---|
| `docs/reference/v2/D-module-map.md:71` | `share.py` (346 lines) → `Doors::Publish::{Export,Request}`, "self-contained exports; never rewritten" | keeps self-contained; **drops "never rewritten"** (J-03: replace, keep the previous for undo) |
| `docs/reference/v2/C-cli-to-v3-map.md:156` | `share` → `share.export` ("Exportar para um colega") → v3 `share_export`, "dated report in `vault/reports/share/`" | the served name is `doors.export` (spec/03:297, the prompts on `main`); the folder is `<data>/exports` |
| `docs/reference/v2/v2-dumps/cli-tree.md:1429–1436` | `brain share {kind} [{target}] --format html\|md`; kinds project, goal, status, period, portfolio, opportunity; target `PROJ-#`/`GOAL-#`/a period/`OPP-####` | kinds: goal (Core), the map (`opportunities`), the rest with `reports` (P7-02) |
| `docs/reference/v2/v2-dumps/forms.md:249–261` | the form `share.export`: "Gera um documento autocontido, sem jargão interno, em vault/reports/share/." | the sentence survives in the page ("sem jargão, códigos só na seção de fontes") |
| `docs/reference/v2/v2-inventory/10-tui-changelog.md:518`, `:690` | the `S` key exported from every screen | no global key: the export lives with its record and in the command (E-18) |
| `docs/reference/v2/12-v2-defects-and-fixes.md:16`, `:47` | defect 8 (the static "retrato" looks live); #219 (HTML/JSON escaping in offline exports, pinned to P6-03) | dated exports say what they are; the data is escaped (b's proof) |

## The prototype

| Where | What it draws |
|---|---|
| `docs/prototipo/escolhas.js:36` | `"mapa": "a"` |
| `docs/prototipo/telas/portfolio.js:854–858` | the screen `mapa`, "Mapa de oportunidades (exportação)", recommended `a`, "Mapa em colunas e exportar ao lado" |
| `docs/prototipo/telas/portfolio.js:489–497` | the panel's form (Formato select; Destino toggles; "Exportar mapa"), the "Último … Desfazer" line, the sentence about the file |
| `docs/prototipo/telas/portfolio.js:1139–1152` | `pf_exportar`, `pf_desfazer_exportacao`; the refusals and the toast |
| `docs/prototipo/telas/tarefas.js:659–682`, `:902–914` | the goal tab's export section — **P6-04's** (`goal` b) |
| `docs/prototipo/telas/revisao.js:23`, `:163`, `:940` | the "Payload exato" item: door, destination, digest |
| `docs/prototipo/telas/configuracoes-1.js:42`, `configuracao.js:58` | "exportações" only as Auto-sync's step row and in Google's description; **no card for the export defaults** |

## The reference apps (clones absent from this machine)

`~/Github/oss/` does not exist, so the clones were made shallow in a scratch folder and removed. Read: Fizzy `76610ac` (2026-12-24), the first 45 lines of `app/models/export.rb` and 30 of `app/models/card/exportable.rb`, and its routes.

| App | File | What it is | What Brain does differently |
|---|---|---|---|
| Fizzy | `app/models/export.rb` | an `Export` record with a status (`pending processing completed failed`), `has_one_attached :file`, built by a job into a zip, a mailer | Brain writes **into the owner's folder** (Markdown + HTML), keeps no copy in Active Storage, has no job for the local leg (the Drive leg is the door run's own `Doors::Attempt`) and no mailer; its record is `PUB-####` with the replaced earlier version |
| Fizzy | `app/models/card/exportable.rb` | `Card::Exportable#export_json`: the record says what it exports | Brain's `Goal#export_document` returns an `Export::Document` that two Core renderers turn into Markdown and HTML |
| Fizzy | `config/routes.rb:26` | `resources :exports, only: [ :create, :show ]` | `resources :exports, only: %i[ create show ], path: "exportacoes"` |
| Fizzy | `app/models/account/data_transfer/*`, `user/data_export.rb`, `zip_file.rb`, `export_mailer.rb` | the account's data export (a zip of records) | not comparable: Brain's whole-copy is the backup (P6-05) |
| Once Campfire | `app/models/import/*` | imports only; no export | — |
| Writebook | — | no export in `app/` | — |
