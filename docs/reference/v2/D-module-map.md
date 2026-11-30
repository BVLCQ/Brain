# Appendix D — every v2 module and its v3 destination

Line counts measured at `0399292` (`wc -l`). Fates: **port** = same behaviour in Ruby · **rebuild** = same capability, new design · **replace** = a Rails mechanism takes over · **delete** = surface removed by a ruling (its rules are ported where noted).

## Python domain and CLI (`brainlib/*.py`: 70 files, 33,405 lines)

| Module | Lines | Fate | v3 home | Note |
|---|---:|---|---|---|
| `__init__.py` | 16 | port | `lib/brain/version.rb` | version constant |
| `__main__.py` | 3 | delete | `—` | "No CLI" |
| `ask.py` | 113 | port | `Commands::Questions::*` | same idempotency (text + context) |
| `backup.py` | 163 | port | `Doors::Backup, BackupJob` | zip of the vault → Drive folder (`drive.file`) or local folder; keeps `[backup].keep` |
| `cli.py` | 1,911 | delete + port | `commands/* (behaviour), no argparse` | every handler's rules move into its command; exit codes become error codes (`spec/03` §3.2) |
| `cli_portfolio.py` | 533 | delete + port | `Commands::{Areas,Processes,Opportunities,Docs}::*` | same |
| `config.py` | 408 | port | `Brain::Instance, Brain::Config, TomlFile` | same `brain.toml` keys and defaults (`v2-dumps/setup-config.md`); `BRAIN_HOME` resolution |
| `core.py` | 302 | port | `Ledger::Writer, Ledger::Validator` | rule for rule; replaces env flags by presence |
| `dates.py` | 45 | port | `Brain::NaturalDate` | the only copy (v2 keeps a second one in `forms.js`) |
| `decider.py` | 383 | port | `Memory::Decider (+ service unit)` | local decision model server (MLX / vLLM); optional |
| `demo.py` | 399 | port | `Demo.build + test fixtures` | the fictional bakery; one source for demo, fixtures and mockups |
| `doctor.py` | 1,219 | port | `Health::Checks::*` | every check keeps level and message; fixes name buttons, not commands |
| `dossier.py` | 261 | port | `Memory::Dossier` | deterministic "onde estamos com X" |
| `dupes.py` | 195 | port | `Actions::Dupes` | same scoring (stems weighted by rarity) and thresholds |
| `feedback.py` | 762 | port | `Doors::Feedback::*` | GitHub call moves behind `Outbound::Gateway` |
| `focus.py` | 472 | port | `Doors::Focus::{Planner,Ics,Sync}` | same planning algorithm and plan hash |
| `forms.py` | 1,533 | replace | `command `input` DSL + `FormBuilder` + locale` | 65 forms → `appendix/E` |
| `gates.py` | 62 | replace | `Gates::{Gate,Approval}` | typed "ok" becomes a confirmed dialog; literal-answer parsing kept only for the optional chat relay (Q5) |
| `gcal.py` | 133 | port | `Doors::Focus::GoogleCalendar` | scope `calendar.events.owned`; only events with `brain_focus=1` |
| `harness.py` | 451 | port + extend | `Harness::{Presets,Connect,Status}` | writes each agent's MCP entry and recall hook; now registers HTTP MCP with a token |
| `harvest.py` | 546 | port | `Pipeline::Harvest, HarvestJob` | the three accepted edits only |
| `ice_rubric.py` | 267 | port | `Portfolio::Rubric` | single source for UI, tool and guide |
| `ids.py` | 134 | port | `Ledger::Ids, Ledger::LegacyIds` | prefix registry; legacy input accepted forever |
| `index.py` | 587 | replace | `projection tables + FTS5 (`spec/02` §3)` | old table names kept as SQL views for `brain_query` |
| `issues.py` | 139 | port | `Doors::Feedback::Template` | three molds = `.github/ISSUE_TEMPLATE/` |
| `launcher.py` | 510 | rebuild | `installer + login service + app icon` | the app is a URL; the icon opens it |
| `linked.py` | 87 | port | `Queries::LinkedFiles` | one function for every record page |
| `mcp_server.py` | 292 | replace | `Mcp::ServerBuilder, Mcp::ReadTools` | 14 tool names and shapes kept; HTTP + write toolsets added |
| `memory.py` | 1,276 | port | `Memory::{HindsightClient,Documents,Sync,Status,CostMeter}` | document ids and tags byte-identical (adoption) |
| `memory_eval.py` | 158 | port | `Memory::Eval` | gold set at `vault/eval/memory-gold.jsonl` |
| `migrate_ids.py` | 548 | port | `Commands::Ids::Migrate` | optional; dry-run, backup, approval |
| `model.py` | 629 | port | `Queries::* (Overview, Todo, Goals, People, Timeline, Health…)` | the view model, split by screen; parity-tested against v2's JSON |
| `models_catalog.py` | 366 | port | `Memory::Providers::Catalog` | live model lists; purpose `models.catalog` |
| `notes.py` | 340 | port | `Pipeline::Notes, Commands::Notes::*` | same file naming (`<VÍNCULO>-AAAA-MM-DD-note.md`) |
| `onboard.py` | 1,304 | rebuild | `Onboarding::{Steps,State,Jobs} + wizard views` | 11 steps kept; jobs become Solid Queue jobs with live progress |
| `onepager.py` | 502 | port | `Doors::Oppdrive::OnePager` | Docs batchUpdate request builders; named ranges `brain:*` |
| `opener.py` | 127 | port | `Brain::Opener` | `[open]` map; native installs only |
| `oppdrive.py` | 423 | port | `Doors::Oppdrive::*` | the agent writes to Drive; the app plans, records and refuses |
| `outbox.py` | 121 | port | `Doors::Outbox::*` | same state machine and text hash |
| `pdf.py` | 276 | port | `Pipeline::Extractors::Pdf` | pdftotext → PDFKit (macOS) → pure-Ruby reader |
| `people.py` | 39 | port | `People::Resolver` | accent-folded alias match; ambiguity is an error with candidates |
| `perms.py` | 235 | delete + shrink | `Harness::Permissions` | v3 agents need only Brain's MCP server; folder pre-authorisation disappears |
| `planning.py` | 626 | port | `Planning::{GoalsFile,Tree,Progress,PlanLog}` | strict grammar, same writer output byte for byte |
| `portfolio.py` | 186 | port | `Portfolio::{Hours,Matrix,Gaps}` | hours/month, ICE, quadrants |
| `proposals.py` | 57 | port | `Proposals::Sweep` | obsolete proposals superseded inside the write |
| `providers.py` | 1,388 | port | `Memory::Providers::*` | `.env` wire + `[memory]`; the app recreates the container |
| `publicguard.py` | 192 | port | `Doors::PublicGuard` | no override; never echoes the value found |
| `rawsort.py` | 174 | port | `Pipeline::RawArchive` | deterministic type by snapshot prefix, then extension |
| `recall_rank.py` | 468 | port | `Memory::RecallRank` | temporal ranking, provenance, contradiction detection, client side |
| `render.py` | 267 | replace | `HarvestJob + MarkdownViewsJob` | no HTML file is built |
| `render_md.py` | 744 | port | `Pipeline::MarkdownViews` | same files and formats in `FRESH/` (owners and agents read them) |
| `render_portfolio.py` | 256 | port | `Pipeline::MarkdownViews::Portfolio` | same |
| `repos.py` | 387 | port | `Pipeline::Repos` | fetch only; snapshot per changed repo |
| `review.py` | 393 | port | `Queries::ReviewQueue, Commands::Review::AcceptBatch` | 6 sources; doors refused in batch |
| `route.py` | 245 | port | `Memory::Router` | one classifier for the hook, Perguntar and the eval |
| `runner.py` | 611 | replace + port | `DailyRoutineJob, Harness::Runner` | step order kept; scheduling by Solid Queue; unattended agent gets MCP only |
| `schema.py` | 548 | port | `Ledger::Schema` | 65 types + the v3 additions |
| `search.py` | 114 | port | `Queries::Search` | FTS5 with the same accent folding; ranking parity-checked on the demo |
| `seed.py` | 206 | port | `Pipeline::FolderImport` | resumable, keeps original dates |
| `serve.py` | 1,314 | delete | `Rails controllers` | "We dont need to know the underlying commands"; inbox upload and move-search rules ported to `InboxController` |
| `services.py` | 642 | port | `Services::{Required,Ensure,Status}, HindsightWatchdogJob` | container runtime detection and restart |
| `setup.py` | 1,906 | rebuild | `Onboarding::Steps (declarative) + Installer` | terminal questionnaire deleted; step definitions and checks ported |
| `share.py` | 346 | port | `Doors::Publish::{Export,Request}` | self-contained exports; never rewritten |
| `snapshot.py` | 207 | port | `Pipeline::Snapshot` | stable key, hash dedup, `connector.pulled` |
| `state.py` | 815 | port | `Ledger::Fold + State::* reducers` | parity-tested event by event |
| `swift.py` | 48 | port | `Brain::Platform::SwiftHelpers` | macOS only; compiled once, cached |
| `upstream.py` | 1,484 | split | `Updater (update half) · script/data_gate (scan half)` | update becomes release-based; the scan leaves the product (Q26) |
| `util.py` | 518 | port | `Brain::{Text,Time,Files}` | `sha`, accent folding, duration parsing, atomic writes |
| `video.py` | 289 | port | `Pipeline::Extractors::Media` | on-device transcription (macOS 26+); plain refusal elsewhere |
| `watch.py` | 704 | port | `Watch::{File,Validator,Since}` | comment-preserving editor; same validation |

## TUI (`brainlib/tui/*.py`: 11 files, 5,771 lines) — deleted ("No TUI then, just renderUI")

| Module | Lines | What must survive elsewhere |
|---|---:|---|
| `tui/app.py` | 2,171 | keyboard-first operation, the three faces and their panels, the agent launcher (⚡), live reload after a write → `spec/04-ui.md` (hotkeys, palette, faces) |
| `tui/rows.py` | 1,204 | row and detail content of every list (which fields, which chips, which order) → checked against the web lists in `v2-inventory/10` A.13 |
| `tui/store.py` | 794 | per-panel list queries → `Queries::*` |
| `tui/modals.py` | 613 | form modal, picker/palette, confirm, agent run, help → dialog, palette, live job panel, help overlay |
| `tui/bridge.py` | 300 | "every write is one visible command" → activity log |
| `tui/portfolio_keys.py` | 264 | portfolio key map → hotkeys on the Portfólio face |
| `tui/ask_keys.py` | 243 | answer a question, free answer, **resume the agent session**, grant a denied permission → Perguntas screen + `Harness::Runner.resume` + `agent.allow` |
| `tui/config_keys.py` | 71 | memory providers and health keys → Configurações |
| `tui/feedback_keys.py` | 39 | register, publish, queue → Sugestões |
| `tui/__init__.py`, `tui/dates.py` | 72 | nothing |

## Panel assets (`brainlib/assets/`)

| File | Lines | Fate | v3 home |
|---|---:|---|---|
| `src/core.js` | 2,103 | rebuild | ERB views + partials; Stimulus `hotkeys`, `palette`, `theme`, `dialog` |
| `src/extra.js` | 4,768 | rebuild | views of every page; Stimulus `kanban`, `week_grid`, `live_job`, `typeahead`, `matrix` |
| `src/forms.js` | 433 | delete | server-rendered forms from the command registry |
| `src/dashboard.css` | 852 | port | `app/assets/stylesheets/` (tokens, components), same design tokens |
| `src/onboard.css` | 241 | port | wizard styles on the same tokens |
| `src/shell.html` | 82 | rebuild | `layouts/application.html.erb` |
| `dashboard.html`, `portfolio.html`, `onboarding.html` | 18,531 | delete (built artefacts) | static exports remain as `share` reports (Q27) |
| `icon/*` | — | keep | same mark |

## Services and scripts

| File | Lines | Fate | v3 home |
|---|---:|---|---|
| `services/compose.yaml`, `compose.full.yaml` | 102 | port | `config/brain/hindsight/compose*.yaml`, same project name, volume and digest so an existing server is adopted |
| `services/hooks/recall_context.py` | 223 | rebuild | a dependency-free hook script that calls `POST /hooks/recall` on the local app (same output contract, same time budget) |
| `services/idle_unload.py` + plist | 347 | replace | `IdleUnloadJob` |
| `services/watchdog.sh` + plist | 48 | replace | `HindsightWatchdogJob` |
| `services/com.segundo-cerebro.updatecheck.plist` | 40 | replace | `UpdateCheckJob` |
| `services/decider*` (plist, service, sh, py) | 71 | port | optional decider service, managed from Memória › Provedores |
| `scripts/build_assets.py` | 65 | delete | Propshaft |
| `scripts/dev/public_gate.py`, `pr_evidence.sh`, `run_tests.py` | 639 | port | `script/data_gate`, `script/pr_evidence`, parallel test runner is Rails' own |
| `scripts/google_auth.py` | 64 | rebuild | OAuth loopback flow inside the app (Configurações › Portas › Google), same two scopes |
| `scripts/installer-pins.json` | 21 | port | `script/pins.json` (checksums of everything the installer downloads) |
| `scripts/zsh/_brain` | 23 | delete | "No CLI" |
| `install.sh` | 12,323 bytes | rebuild | `script/install.sh` (`spec/09`) |
