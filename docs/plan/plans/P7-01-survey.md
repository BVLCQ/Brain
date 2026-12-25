# P7-01 survey — what exists on `origin/main` (bd3d5ff5) that the declarative runtime sits on

Read-only map, 2026-12-25. `path:line` are of `bd3d5ff5`. Lines are "where it is", not "what to copy": read each before
building.

## 1. The rulings the row cites

| Ruling | Where | What it decides here |
|---|---|---|
| N-03 | `docs/product/decisions.md:276` | A distributed extension is declarative: manifest, schemas, screens from Brain's components, Liquid templates, safe formulas, skills and routines, and **no code that runs in Brain's process**. Outside work through the agent or `Outbound` to declared `https` hosts. |
| P-19 | `decisions.md:331` | Every page has the one width, Tarefas'. Extensions inherit it through spec/11 §3 and R10. |
| P-01 | prototype README | A UI task builds the owner's pick; where the pick and the spec disagree the spec wins. |
| R1 | `docs/spec/11-extensions.md:383` | No executable code of a distributed extension: no Ruby, JS, CSS or binaries. Liquid with autoescape; formulas in an evaluator with no access to objects. Enforced by validator and loader. |
| R10 | `spec/11:392` | Extension text is untrusted and escaped. UI only from Brain's components and tokens; pages at the one width; PT-BR in the extension's locale; every action gets a key; no command strings. |
| R11 | `spec/11:393` | Every writing command declares its undo, or `irreversible` with a reason. |
| Also binding | R5 (`:387` one writer), R7 (`:389` presence and gates untouched), R13 (`:395` unique names and prefixes), R14 (`:396` turning off keeps data), R17 (`:399` OS-agnostic) | |

The spec section the task implements: **`docs/spec/11-extensions.md` §7 "The declarative runtime" (`:401–415`)**, under §3 (the
points, `:42–292`), §4 (the manifest read strictly, `:62–116`) and §6 (the hard rules, `:375–399`). The phase row:
`docs/plan/phases/phase-7-store-and-catalog.md:15`; the roadmap row: `docs/plan/ROADMAP-TASKS.md:162`
(UI, "Sim — relatorios E, encomendas A", depends on P4-12). No checklist exists (`docs/plan/checklists/` has no P7-01).

## 2. The picks

| Screen | Pick | Where | What it draws |
|---|---|---|---|
| `encomendas` | **A** "Quadro por etapa" | `docs/prototipo/telas/registros.js:1472–1484` (render), detail `:1428–1441`, form `:1399–1409`, capabilities `:1410–1415`, header badges `:1416–1419` | Header with two badges ("extensão local, não listada", "declarativa · feita pelo seu agente"), title, one-line purpose. A board of 4 stage columns (count in the column's label), cards: code chip, date/time, items (the title link), client, chips (sinal pago / sem sinal; não retirada / retira hoje), one "advance" button per card (Começar produção / Marcar pronta / Marcar retirada). Below: the inline "Nova encomenda" form (`n`) and the "O que ela pode fazer" card. Detail at `/<code>`: back link, title = items, subtitle = code · client, the advance button; a steps indicator, the chips, a `dl` of fields, "Marcar sinal pago" when unpaid, the capabilities card. |
| `relatorios` | **E** "Gerar primeiro, histórico que abre no lugar" | `registros.js:1354–1379`, actions `:1239–1276` | P7-02's page. For P7-01 it fixes the shape of two runtime components: a **form** with a type `select` that narrows to a selector (project) or a searchable person box, and a **timeline** list of records by date that expands in place with an export form. |

The owner on `encomendas` (pick log, README `:141`): "Entendo que é só um exemplo de extensão e não será desenvolvido." → it is the
**test declarative extension on the demo** of the Done-when, never a product feature.

## 3. What exists (the plumbing, mostly uncalled for declarative packages)

| Piece | `path:line` | State |
|---|---|---|
| Manifest, read strictly | `lib/brain/extensions/manifest.rb:46` (`FIELDS`), `:63–97` | Fixed key list; no `declarative` key. `YAML.safe_load(aliases: false)`. |
| Loader | `lib/brain/extensions/loader.rb:15–46` | `load(root)` reads `*/extension.yml`, **requires `lib/<name>/engine.rb`** (`:59–71`) or refuses `engine_missing`. `load_native(dir)` judges one package. `official?(root)` by realpath of `extensions/`. |
| Registry | `lib/brain/extensions/registry.rb:5` (`POINTS`), `:84` (`code_widths`), `:93` (`record_type_of`, **by model class name**) | A declarative type has no class per type: `record_type_of(name)` cannot tell two declarative types apart. |
| Points | `lib/brain/extensions/points.rb:65` (`record_type`), `:91` (`command`), `:111` (`nav_item`), `:124` (`page`), `:253` (`routine`), `:265` (`skill`), `:308` (`export_kind`) | `own_class?` (`:361`) and `own_template?` (`:370`) accept only the extension's own namespace and views. A declarative package registers Core classes and Core templates. |
| Public API | `lib/brain/extensions.rb:67` (`find_record`), `:78` (`records`), `:96` (`acting_as`), `:109` (`run`), `:153` (`authorize_write`), `:220` (`routine`), `:322` (`exported`) | All key a record type by `attributes[:model].constantize`. |
| Record base | `lib/brain/extensions/record.rb` | Abstract; `Codeable, Eventable, Refusable`; `before_save { authorize_write(self.class) }`. |
| Record table by name | `app/models/extension/record_table.rb` | Reads a type's table with Arel; `holds?(code)` and `count` for the off page and the jump menu. A shared table needs an extension filter. |
| Page serving | `app/models/extension_page.rb`, `app/controllers/extension_pages_controller.rb`, `app/views/extension_pages/show.html.erb`, `off.html.erb`, `config/routes.rb:390–400` | A page's `with.constantize.call(id)` answers the model; the Core draws the header and `[data-extension-page]`. Off pages already say "área desligada" with Ligar. |
| Command serving | `app/models/extension_command.rb` (`call`, `plan`, `form?`, `declaration`), `app/controllers/extension_commands_controller.rb`, `app/views/extension_commands/`, routes `config/routes.rb:387–395` | `with_class.call(params)` inside `serving(entry)`: identity, gates, both faces, `Form::Definition` from the declaration (P3-11a). **A declarative write needs no new write path.** |
| Forms from a declaration | `app/models/form/definition.rb`, `app/views/forms/_field|_combobox|_chip|_dialog.html.erb` | Fields from a command's params; words under `forms.<command>`. Inputs: `none`, `hidden`, `select`, `combobox` with `source:`, … |
| Codes | `app/models/concerns/codeable.rb` (`code_sequence` → `IdSequence.next_code`), `Registry#code_widths` | Per-class `code_prefix`; a shared model needs the prefix per record type. |
| Events and undo | `app/models/concerns/eventable.rb`, `app/models/event/undoable.rb`, `test/static/undo_declared_test.rb`, `test/static/activity_lines_test.rb` | Every action needs `activities.actions.<action>` in a locale; inverses name a command (`inverse: "opportunities.status"`, the same command back) or `events.undo` (61 uses). |
| Capabilities (R3) | `app/models/extension/permissions.rb` | `lines` from the manifest: the one generator. The pick's card must reuse it. |
| Routines | `app/models/auto_sync.rb:30`, `auto_sync/steps.rb:38–46`, `Manifest::ROUTINE_FIELDS` | Steps iterate the registry's routines generically; label key `runs.kinds.auto_sync.steps.<ext>_<routine>` in the extension's locale. |
| Switches | `app/models/extension.rb`, `extension/switchable.rb`, `removable.rb`; `extensions` table `db/schema.rb:329` (`kind` default `official`; fixture `recall_lite` already `kind: declarative`) | On/off/remove exist; `manifest` reads the registry. |
| Data dir | `lib/brain/native_extensions.rb:33–44` (`data_dir` from `BRAIN_DATA_DIR`, default `storage/`), `lib/brain/storage_location.rb` | No `extensions/` folder under `<data>` yet. |
| Demo | `lib/tasks/demo.rake` (`DemoContent.reset`), `app/models/demo_content.rb` | No extension install step. |
| Gems | `Gemfile:76` `json_schemer ~> 2.4` (params' schemas) | No `liquid`; no formula gem. |
| Tests | `test/lib/brain/extensions/*_test.rb` (14 files), `test/extensions/*`, `test/static/*` (44, among them `extensions_public_api_test`, `one_writer_test`, `undo_declared_test`, `page_width_test`, `catalog_parity_test`, `keyboard_allowlist.yml`) | |
| Recent pieces of the area | `git log --oneline -15 -- lib/brain/extensions extensions` → P4-12 (`c7004ac1` P4-14 matrix; P4-12's points), P3-11a/b (served commands), P3-14 (Extensões), P1-17 (identity), P8-06 natives (`eac323c2`, `2c83e7e7`) | |

Recent Task commits on `main`: `6919fc8b` P5-10g … `c7004ac1` P4-14. PR bodies' shape: Summary, Change guide, Verification,
UI evidence table, scope table (`script/evidence/upload`).

## 4. Brain 2 (the oracle)

No counterpart: Brain 2 is a Python CLI whose "modules" are code (`docs/reference/v2/D-module-map.md`); it has no
declarative package, no formula language and no template engine. Its reports (`v2-inventory/04-panel-ui.md`) are P7-02's.
Nothing of P7-01 is kept or dropped from Brain 2; the runtime is new under N-03.

## 5. Reference apps

`~/Github/oss/` had no clones when this was written; the lane did not clone
(read-only, and `sota.md` asks for a pull before big work, which the builder does). To read before building:
Fizzy `app/models/concerns/eventable.rb` (events beside the write), Fizzy's card/board column views (the board's DOM and
`navigable_list` walking), `combobox_controller.js` (the person picker the `relatorios` E form needs — Brain already
ports it as `forms/_combobox`), Writebook `app/models/demo_content.rb` (the sample on the demo). None of the three has a
formula language or a template engine for untrusted authors, so the two gem decisions stand on their own options tables
(plan §7), not on a reference.

## 6. Files the lanes beside this one may also touch (2026-12-25)

`config/locales/pt-BR.yml` (the Memória screen's lane edits `settings.memory.*`; P7-01 adds `extensions.declarative.*`,
`extension_records.*`, `extension_pages.declarative.*` — different sections, same file). `lib/nav.rb`: **no change
expected** (a package's nav item comes from the registry). Shared layout: **no change expected**
(`layouts/shell/_page_header.html.erb` and `extension_pages/show.html.erb` are read, not edited, unless the badges
above the header need a slot). `lib/brain/extensions.rb`, `points.rb`, `registry.rb`, `loader.rb`, `manifest.rb`: P7-01
edits all five; P6-03's engine may touch `points.rb` (`export_kind`) — flag to the driver.
