# P8-04 — Setup wizard: survey map (`path:line`), read on `origin/main` = `22f0b5aa`

Read-only. Nothing below was changed. Line numbers are of that commit. The no-owner probe (last section) ran in this
worktree's own empty development database, on a free port, and the server was stopped after it.

## The row, the phase, the law

| Where | What is there |
|---|---|
| `docs/plan/ROADMAP-TASKS.md:176` | P8-04, UI, eleven picks, depends on `P8-02 P8-03 P5-01 P4-08 P3-14 P5-04 P5-10a P6-05c`: **all merged**, so the task is ready |
| `docs/plan/ROADMAP-TASKS.md:180` | P8-08 (clean-install CI) → `P8-04` |
| `docs/plan/ROADMAP-TASKS.md:181` | P8-09 (user 2 acceptance, the owner's) → `P8-08` |
| `docs/plan/ROADMAP-TASKS.md:185` | P9-01 (import) → `P1-20 P8-04` |
| `docs/plan/ROADMAP-TASKS.md:15-30` | ids are `P\d+-\d+[a-z]?`; a split part has its own row; "a dependency through its last part" for a task needed whole |
| `docs/plan/phases/phase-8-install.md:17` | the long row; done when "a system test per step; skip → task test" |
| `docs/plan/phases/phase-8-install.md:21` | P8-08: `script/install` → `/up` → "Playwright opens the wizard" |
| `docs/plan/phases/phase-8-install.md:91` | left to P8-04: the failure card and "copiar diagnóstico" from `last-install.txt` |
| `docs/plan/phases/phase-9-import-switch.md:13` | P9-01: the Boas-vindas option comes "through its wizard-step entry, which is when P8-04's wizard shows it" |
| `docs/plan/checklists/P2-11.md:22` | the "Configuração guiada" card on Visão geral is left to P8-04 |
| `docs/plan/checklists/P2-05.md:40` | Início's first-run state is left to P8-04 |
| `docs/plan/checklists/` | **no `P8-04.md`** |
| `docs/plan/QUESTIONS.md:885` | the highest question on `main` is **Q-52**; the highest ADR is `0028` (P6-03's and P7-01's plans each claim the next one) |
| `docs/spec/08-install-and-operations.md:206-232` | the wizard: eleven steps, ids, groups, what the owner does and what Brain does |
| `docs/spec/08-install-and-operations.md:92-93` | the installer's session link "leads to the setup wizard on first run" |
| `docs/spec/08-install-and-operations.md:101-108` | "The wizard shows the same card, with "copiar diagnóstico"", and what the diagnostic leaves out |
| `docs/spec/04-ui.md:34-40` | U3 (live job), U4 (detection highlights), U6 (skip → `mine` task), U7 (conditional rows), U9 (Visão geral links every step) |
| `docs/spec/11-extensions.md:228` | the `wizard step` point: `label`, `template` |
| `docs/engineering/live-testing.md:150-155` | the runner drives `test/evidence/install-wizard.json`: "the first screen, and each step reachable" |
| `docs/adr/0004-secrets-with-rails-encryption.md:26-27` | **stale**: still says the wizard shows a recovery key and ends after "Guardei" (P-20 took it back) |
| `test/static/plan_order_test.rb:67-76` | a dependency is an earlier phase, a lower number, or an earlier letter of the same number |

## First run today

| Where | What is there |
|---|---|
| `config/routes.rb` | no `/configuracao` route: it answers 404 |
| `app/controllers/sessions_controller.rb:6-12` | the launcher's code opens the session and redirects to Atualização or `/`; nothing asks whether an owner exists |
| `app/models/person.rb:36-38` | `Person.owner` is `find_by!(owner: true)` |
| `app/models/task.rb:41`, `app/models/task/listable.rb:21`, `:40-41` | the app's only callers of it: with no owner, **opening a task fails**, and nothing else does |
| `app/models/person.rb:24`, `:32` | the flag never moves, and only one person holds it |
| `app/models/person.rb:44` | `Person.add` takes no `owner:`; only the demo and the Brain 2 writer create an owner |
| `app/models/profile.rb:7`, `:13` | fields `name role email about`; the first edit is `created`, irreversible |
| `app/models/profile.rb:38`, `:64-66` | `revise` is the owner's; `propose` is refused before a profile exists |
| `app/controllers/concerns/authentication.rb:80` | only the preview signs in by itself |

**There is no in-app way to create the owner.** An installed Brain with no import has none, and cannot open a task.

## What each step stands on

| Step | Where | What is there |
|---|---|---|
| `voce` | `app/models/shift.rb:14`, `:28` | `Shift.add(days:, start_time:, end_time:)` with `DAYS` (`seg-sex`, `seg-sab`, `todos`, `1`…`7`) |
| | `app/controllers/configurations/shifts_controller.rb:6`, `:13` | `settings.shift_add`, `settings.shift_remove` |
| | `app/controllers/configurations/profiles_controller.rb:16` | `settings.profile_update` |
| `sobre` | `app/models/original/noteable.rb:13` | `Original.note(text:)`: a text becomes an original |
| | `app/models/original.rb:45` | `Original.capture(io:, filename:, …)`: an uploaded file becomes one |
| | `app/controllers/configurations/profile_proposals_controller.rb`, `profile_proposal_applications_controller.rb` | an agent proposes; the owner applies or discards |
| | `app/models/inbox_dump.rb:59`, `app/models/auto_sync/agent.rb:15-40` | an agent step Brain starts: its own run token, `Harness::Session.run`, Brain's MCP alone, the token revoked in `ensure`. Two copies of one shape; the wizard's is the third |
| | `app/models/harness/restriction.rb:22`, `:26` | 30 minutes; a prompt of at most 10 000 characters |
| `agente` | `app/controllers/configurations/agent_connections_controller.rb:7-11` | Conectar, a live job; the owner's in person (it issues a token) |
| | `app/models/harness/machine.rb:23-25` | `own_home?` is false in the preview: a scratch home |
| | `app/views/configurations/agents/` | `_detail`, `_other`, `_list`, `_rules` |
| `extensoes` | `app/models/extension.rb:26-31` | `Extension.turn_on(name)` writes the official rows and turns the chain on, in one transaction |
| | `app/models/extension/installed_list.rb:6-41`, `app/models/extension/activation.rb:33-69` | the cards by category; the steps, permissions and doors of an activation |
| | `app/controllers/configurations/extensions/activations_controller.rb:42-44` | the one controller with a `return_to`, through `url_from` |
| | `extensions/` | officials on `main`: `brain2_import`, `git_repos`, `google`, `hindsight`, `opportunities`, `processes` |
| `conectores` | `app/models/source.rb:17`, `:20`, `:78`, `:96` | the kinds, which extension reads each, the extensions a source may be offered for, and `Source.add` |
| | `db/schema.rb:747-759` | a source is `kind`, `key`, `window`, `enabled`, `read_tools`: **"what to read" is the `key`**, there is no other target column |
| `memoria` | `app/models/memory_setup.rb:15`, `app/models/memory_setup/configurable.rb:42` | modes `none embed full`; `configure` records the consent before it saves |
| | `app/controllers/configurations/memory_modes_controller.rb:11`, `memory_providers_controller.rb:11`, `memory_keys_controller.rb:8` | `memory.mode_set`, `memory.provider_set`, `settings.credential_set` |
| | `app/models/memory/runtime/kinds.rb:39-48` | the `memory_install` live job: runtime, LM Studio, model, image, server, verify |
| | `app/models/health/fix.rb:164`, `app/models/services/watch.rb:57` | its only callers: **no button starts it today** outside Saúde's repair |
| | `app/views/configurations/memory/` | `_tiles`, `_mode`, `_slots`, `_servidor`, `_bancos`, `_cost`: the layout P-09 asks for |
| `maquina` | `app/models/preference.rb:124`, `:129`, `:141` | Auto-sync on/off and its times |
| | `script/install:683-684`, `:704` | launchd `RunAtLoad` + `KeepAlive`; systemd `WantedBy=default.target` |
| | `script/install:733-740` | a re-run does `launchctl bootstrap`, or `systemctl --user enable` and `restart` |
| | `lib/brain/launcher/service.rb:122-155` | the icon's start: `print` → `kickstart`, else `bootstrap`; systemd `start` |
| | `app/models/health/machine.rb:143-160`, `app/models/health/fix.rb:147-153` | the service's state; a disabled systemd unit is a warning whose safe fix turns it on again |
| `app` | `config/routes.rb:377-382`, `app/views/pwa/` | the manifest and the service worker (P8-03) |
| | `app/views/configurations/appearance/show.html.erb` | the tab `?aba=app` is one paragraph |
| `planejamento` | `app/models/goal.rb:16`, `:30`, `:55` | `Goal.add`, `Goal.addition` (the gate's preview) and `goal.add_project` |
| | `app/models/project.rb:29` | `project.add_deliverable(title:, due:)` |
| | `app/models/plan_change.rb:22-34`, `:48` | the structural gate, and the record of each change with the owner's reason |
| | `app/models/artifact.rb:45` | `Artifact.write`: one per original, the agent's Markdown, untrusted |
| `pronto` | `app/models/configurations/overview.rb:6-15` | Visão geral's lines and levels |
| failure | `app/models/health/machine.rb:167-176`, `app/models/health/support_bundle.rb:15`, `:58-64` | where `last-install.txt` is, and a reader that keeps known fields and replaces the home path |

## The command layer

| Where | What is there |
|---|---|
| `test/integration/catalog_parity_test.rb:57-63` | `OWNER_IN_PERSON`: page writes that are never commands, each with its reason |
| `app/controllers/concerns/commandable.rb:21`, `:24`, `:205` | `RESERVED` (`quote gate`), `FORM_KEYS`, and where a form's keys are dropped before the schema |
| `app/controllers/concerns/commandable.rb:229` | any other undeclared key is refused (`param_unknown`), so a bare `return_to` in a command's form fails |
| `app/controllers/concerns/refused_on_page.rb:21` | a refused settings form goes back where it came from, or to Configurações |
| `app/controllers/configurations/shifts_controller.rb:31` | an accepted one redirects to **its own page** |
| `config/initializers/filter_parameter_logging.rb:6-22` | what never reaches the log; `:secret` and `:_key` are there |
| `app/models/autonomy/policy.rb:18-29` | the table of classes and voices |
| `app/models/run.rb:96`, `:125-126` | `Run.define … in_person:`: an agent, relaying or not, is refused |

## The extension point

| Where | What is there |
|---|---|
| `lib/brain/extensions/points.rb:206-214` | `wizard_step(key, label:, template:)`; "The wizard shows the steps of the extensions the owner chose, in the order they were turned on (P8-04)" |
| `lib/brain/extensions.rb:56-62` | `slots(point)` answers only extensions that are **on** |
| `lib/brain/extensions/registry.rb:51`, `:67-71` | `entries(point)` answers every loaded one, and every engine's views resolve, on or off |
| `extensions/brain2_import/` | registers nothing today, and is off on a fresh install. Through `slots`, Boas-vindas would never show it |
| `test/fixtures/files/extensions/batches/lib/batches/engine.rb:34` | the test extension that registers a wizard step |

## The demo and an isolated second Brain

| Where | What is there |
|---|---|
| `app/models/demo_content.rb:28-33`, `:53-58` | `reset` wipes the database it is connected to, and is refused in production except in the preview |
| `config/environments/production.rb:30-31` | the preview switch also forces TLS, so it cannot serve a local demo |
| `script/release:55` | `db/` ships in the tarball, so an installed Brain has the bakery |
| `config/database.yml:58-74`, `config/storage.yml:9` | in production, `BRAIN_DATA_DIR` moves every database and file. **Development ignores it for the databases**: a demo started from a checkout must run in production mode |
| `lib/brain/instance_credentials.rb:29-38`, `lib/tasks/install.rake:4-17` | a data folder's own `master.key` and credentials |
| `lib/brain/native_extensions/check.rb:30`, `:65-71` | the pattern of an isolated spawn: only named variables, own process group, closed descriptors, deadline kills the group |
| `config/puma.rb:32-73` | in production with a data dir, the start also settles updates, but only from an `app/versions/` release |
| `app/models/health/machine.rb:39-41` | `installed?` is "production and `BRAIN_DATA_DIR`": **a demo would answer true** |
| `app/models/update/apply.rb:22`, `app/models/uninstall.rb:33`, `app/models/backup/restore.rb:25`, `app/models/harness/machine.rb:23-25` | all four stand on `installed?` |
| `app/models/memory/runtime.rb:29-30` | in production the memory profile is the installed Brain's own container and ports: a demo must never reach it |
| `config/initializers/local_security.rb:61`, `app/channels/application_cable/connection.rb:1` | one cookie name; cookies do not separate ports, so a demo on `127.0.0.1` would overwrite the owner's session |
| `config/initializers/local_security.rb:18-22` | a request whose `Origin` is another port is refused |
| `lib/brain/launcher/handoff.rb:24-26` | a one-time code can be written without booting Rails |

## Brain 2

| Where | What is there |
|---|---|
| `docs/reference/v2/v2-dumps/setup-config.md:3-15` | `WEB_STEPS`, the ids and groups; each step's state is **computed by a status function**, never stored as "done" |
| `docs/reference/v2/v2-inventory/03-bridge-forms-onboarding.md:254` | `brain open` opens the wizard when `onboard.needed` |
| `docs/reference/v2/v2-inventory/03-bridge-forms-onboarding.md:103` | "Onboarding bodies never logged" |
| `docs/reference/v2/B-test-files.md:32` | the "do it later" task is idempotent: a double click, a retry or a second tab does not mint two |
| `docs/reference/v2/C-cli-to-v3-map.md:137` | "first run opens the wizard, later the app" |

## The picks

| Screen | Pick | Where in `docs/prototipo/telas/configuracao.js` |
|---|---|---|
| the frame (`quadro`) | — | `docs/prototipo/telas/configuracao.js:337-372`: header with "Sair e continuar depois", vertical steps on a wide window, "Passo N de M" on a phone, footer Voltar · Pular · Continuar |
| validation (`falta`) | — | `:465-494` |
| skip titles (`PULAR`) | — | `:130` |
| `wz-inicio` | A | `:735-743` |
| `wz-voce` | C | `:844-848` |
| `wz-sobre` | C | `:898-904` |
| `wz-agente` | C | `:978-991` |
| `wz-extensoes` | B | `:1042-1050` |
| `wz-conectores` | D | `:1123-1132` |
| `wz-memoria` | F | `:1316-1322` |
| `wz-maquina` | B | `:1416-1420` |
| `wz-app` | B | `:1487-1492` |
| `wz-plan` | G (round 2) | `:1756-1772` |
| `wz-pronto` | B | `:1880-1887` |
| `inst-falha` | C | `:1962-1970`; mapped to P8-02 and P8-07 (`docs/prototipo/README.md:113`), its wizard half left to P8-04 |

The picks themselves: `docs/prototipo/escolhas.js:65-79`. How a builder reads one: `docs/prototipo/README.md:41-60`.

The board (`docs/board/board.json`) has ten wizard screens at `/configuracao/<id>` (lines 2841 to 3180) and the import at
`/configuracao/importar` (line 3240). **It has no `extensoes` screen**, and `test/static/board_test.rb:28-48` holds
`w-app` as `planned` and the numbering in the spec's order.

## What a Brain with no owner looks like today (probed)

A signed-in browser, an empty database, no owner. `/`, `/tarefas`, `/revisao`, `/planejamento`, `/documentos`, `/pessoas`,
`/decisoes`, `/perguntas` and ten Configurações pages (Visão geral, Perfil, Rotina, Agentes, Memória, Fontes, Extensões,
Aparência `?aba=app`, Saúde, Instância) all answered 200. `/portfolio` answered 404 (its extensions are off) and
`/configuracao` 404. So nothing is broken before the owner exists; what fails is opening a task (above, by reading).
