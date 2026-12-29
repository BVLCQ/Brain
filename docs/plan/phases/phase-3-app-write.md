# Phase 3 — The app, writing (and the command layer)

**Goal:** the owner runs his whole day in the browser. Every Brain 2 form has a web form, every gate works, every
change can be undone, and every action is a command in the catalog that the CLI and MCP will use in Phase 4
([ADR-0002](../../adr/0002-the-json-api-is-the-command-layer.md)).

Inventories:

- forms: [`../../reference/v2/E-forms-map.md`](../../reference/v2/E-forms-map.md);
- commands: [`../../reference/v2/C-cli-to-v3-map.md`](../../reference/v2/C-cli-to-v3-map.md);
- flows that existed only in the TUI: [`../../reference/v2/v2-inventory/10-tui-changelog.md`](../../reference/v2/v2-inventory/10-tui-changelog.md).

**Exit:** the owner does a full day on the demo in Brain 3 without Brain 2's panel or TUI. Catalog parity, the
presence table and the keyboard tests are green.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P3-01 | Command catalog and the JSON face | per-action declaration (name, params schema, presence, gate, inverse, summary, example); `GET /commands.json`; the jbuilder envelope; the error mapping (F-06 codes → HTTP); presence and gate checks in a controller concern; `catalog_parity_test` and `undo_declared_test` skeletons | contract snapshot of the catalog; every error code produced by a request test ([checklist](../checklists/P3-01.md)) | F-01, F-02, F-06, D-07 | P2-15 |
| P3-02 | The command extension point | an extension's commands enter the catalog with their owner field, so the JSON face, and from Phase 4 the CLI and MCP tool groups, list them only while the extension is on | catalog parity and the presence table list a test extension's commands only while it is on ([checklist](../checklists/P3-02.md)) | N-07, F-01 | P1-06, P3-01 |
| P3-03 | Forms | server-side form definitions from the catalog; natural dates (`hoje · amanhã · sex · +3d · 20/10`) and durations (`90m · 2h · 1h30 · 1d`) parsed on the server with a live preview; edits send only changed fields; `combobox` (people, projects, deliverables, areas) with inline "nova pessoa" | system test per form family (E-forms-map) ([checklist](../checklists/P3-03.md)) | E-15, L-06, U11 | P3-01 |
| P3-04 | Gates in the UI | `confirm`, `exact_payload` (payload, destination, short digest; editing cancels), `structural` (diff + required reason), `reason`, `typed_consent`; approvals recorded `via: ui`; of the live job's commands, `runs.cancel` alone takes `confirm` (Tentar de novo and Continuar stay one key, P3-06) | request test per gated command: refused without the gate, accepted with it ([checklist](../checklists/P3-04.md)) | D-04, D-06, U14 | P3-03 |
| P3-05 | Undo | toast with **Desfazer** and ⌘Z; `Event#undo` through the declared inverse; undo entries in the drawer | system test: change → undo → state equal to before, plus both events in history ([checklist](../checklists/P3-05.md)) | D-07, E-11 | P3-01 |
| P3-06 | Live jobs | `Run` model (steps, states, messages, retry, resume); `live_job` controller over Turbo Streams; never modal; the owner can navigate away and come back | system test: a fake three-step job, one failure, retry to ✓ ([checklist](../checklists/P3-06.md)) | E-12, U3 | P3-01 |
| P3-07 | Tarefas writes | new, edit, close (how and outcome), drop, reopen, due and confirm due, park, effort, priority, people, blockers; drag between columns, where a refused move snaps back with the model's reason; mine-for-other refused; L-21 warning | system flows; presence table rows ([checklist](../checklists/P3-07.md)) | G-09, G-10, L-21 | P3-04 |
| P3-08 | Revisão writes | answer (options or free text), reply in the thread, discard; accept and reject proposals (reject needs a reason); batch accept for proposals only, one event each; duplicates merge or keep; Início's inline answer, approve and reject ("Precisa de você", P2-05) are wired to the same writes | system tests per kind; batch test asserts N events ([checklist](../checklists/P3-08.md)) | D-08, D-09, G-08 | P3-04 |
| P3-09 | Planejamento writes | goal and project create, edit, close and remove (structural gate, diff + reason; remove only without history); deliverable add, edit and state; declared progress; plan history | system flow; structural gate × presence ([checklist](../checklists/P3-09.md)) | C-09, D-04, K-01 | P3-04 |
| P3-10 | Records writes | decisions (add, supersede); wins; people (add, edit, alias, merge; merge is an owner act with undo); notes | system tests ([checklist](../checklists/P3-10.md)) | K-03 | P3-04 |
| P3-11a | Portfólio writes, part a: processes (in the `processes` extension; part b is P3-11b) | the extension's four commands served through the Core's one door (P3-02) on both faces: add and update as facts anyone present may record, with the fields of Brain 2's form; retire behind the `reason` gate and reinstate, the owner's acts; each with its inverse, so the toast's Desfazer takes it back; the owner's pages (pick C of `processos`): Novo processo (n) over Processos, Editar (e) over a process's page, the maturity buttons of the detail, Aposentar (x) opening the reason gate and Trazer de volta (o) on a retired process; a refused form comes back over its page with the refusal beside its field; retiring without its reason is refused on the server, and the gate's dialog asks for it; the Core draws an extension command's form from its declaration over the extension's own page ([checklist](../checklists/P3-11.md)) | request tests per command on both faces × presence (the reason gate refused without a reason, unicode spaces included; the events and their undos; the extension off is 404); system test: create → edit → retire → reinstate with the keys, a refused save, axe in both themes and at a phone's width; the parity test's controls and the gate test's row | K-02 | P3-04, P3-02 |
| P3-11b | Portfólio writes, part b: opportunities, and doc links (in the `opportunities` extension) | opportunities (add, update, status with laterals needing a reason, score suggest or confirm, promote through the structural gate); doc link and unlink | refusals mirrored (`em-andamento` only by promotion) | K-02 | P3-11a |
| P3-11c | Portfólio writes, part c: doc links (split from part b before the lane started: part b's seven commands on both faces are the reviewable size, A-17 (4); the checklist's "Where the doc links go" records it) | `docs.link` and `docs.unlink`, Core commands on both faces; the public read of a record's links the extensions' pages need; the Arquivos › Ligar of the `oportunidade` A pick; the `areas` B screen's writes, if any (O-01 says none: the one editor is Configurações › Perfil › Áreas) | a watched playbook in Drive becomes a `drive-doc` source and is unlinked cleanly | K-02, O-01 | P3-11b |
| P3-12 | Documentos writes, part A: the drop zone that copies | the drop zone for files and folders, recursive (the paths pasted in the zone; reading 1 of the checklist): each file is copied and stays where it is, and a copy that does not verify (the sha256 of the stored bytes is the source's) stores nothing; a symlink is skipped and named; a hidden file (a name starting with `.`), a key and the folders Brain never reads are left out; the duplicate dialog by sha256 (the same bytes are one original: Ligar ao existente, Cancelar o envio; reading 2); the origin kept on each original from this part on (`copiado`; a snapshot `instantaneo`; the rest `enviado`) — shown beside each inbox row in P3-12b; the move is P3-12c ([checklist](../checklists/P3-12.md)) | system test with a synthetic drop; dedupe; symlink skip test | E-16 | P3-04 |
| P3-12b | Documentos writes, part B | quick note (`n`, a text note as an original in the inbox); discard with a reason (the `reason` gate; its undo returns it to the inbox); Marcar como visto one or all, and the "Novos, ainda não vistos" block (P2-09); the origin (sent by the owner, copied or moved; a snapshot from P4-06) shown beside each inbox row (P2-09) | system tests per flow; the reason gate blank-refused on both faces | E-16 | P3-12, P3-04 |
| P3-12c | Documentos writes, part C: the drop zone's move | the zone's second choice, Mover (`inbox.move`, the `confirm` gate): confirmed on the exact files; each file taken from its place only after its copy is stored and the commit is on the disk, a folder never removed; the origin `movido`, with `moved_from` on the captured event; an undo that moves the files back into a free place, never over anything, and that never crosses a move still under way ([checklist](../checklists/P3-12.md)) | system test of a move and its undo; a kill at each step of either loses no file; an undo between the commit and the last file's leaving loses none | E-16 | P3-12, P3-04 |
| P3-13 | Configurações writes | Perfil (apply a proposed change; C-10); Perfil › Áreas, the one editor for areas, which are Core (add, rename, aliases; it works with the portfolio extensions off; O-01); Rotina (shifts); Fontes; Repositórios; Portas (switches; each door's destination arrives with its door in Phase 6); Aparência; Atalhos, the number-key editor (the owner reassigns or clears any page's key, Core pages included; a key he set never moves when extensions come and go; O-09); preferences; secrets are write-only fields; settings writes through the API (B-12) | request tests; "secrets never readable back" test; system tests: an area added in Perfil › Áreas with the portfolio extensions off, and a page's number key changed in Atalhos and used ([checklist](../checklists/P3-13.md)) | B-12, B-14, C-10, G-03, M-05, O-01, O-09 | P3-04 |
| P3-14 | Configurações › Extensões (installed) | the installed list: state, chain, permissions summed, door consent, errors with their fix button; turn on and off; developer mode. Turning off: the dialog counts the extension's pending Revisão items ("3 itens esperam você"), which leave the queue and come back when it is turned on (O-06); its records leave search and ⌘K, and an exact code opens a page that says the area is off, with "Ligar" (O-05). Turning back on restores its doors' earlier consent, each door run still approved on its exact payload (O-07). **UI task: four variations first** | system tests in both themes; keyboard parity; off and back on with a test extension: the counted Revisão items leave and return, its records leave search while an exact code opens the "Ligar" page, and its door's consent comes back | N-05, N-09, O-05, O-06, O-07 | P1-06, P2-12 |
| P3-15 | "O que o agente fez sozinho" and the drawer | `/atividade/hoje` (autonomous actions with evidence, provenance and Desfazer); the Início link; the activity drawer's plain-language line for every command family | system test: each command family produces a line ([checklist](../checklists/P3-15.md)) | D-03, E-10 | P3-05 |
| P3-16 | Parity suites and the report | `catalog_parity_test` over every command; the presence table complete; keys equal to controls on every page; `docs/reports/phase-3.md` with try-it recipes for the daily loop | all green; report merged ([checklist](../checklists/P3-16.md)) | E-02, F-01, M-02 | P3-01 … P3-10, P3-11a, P3-11b, P3-11c, P3-12, P3-12b, P3-12c, P3-13 … P3-15 |
| P3-16b | The extensions' switches as commands | the switches of the extensions and of the native ones, out of `CatalogParityTest::NOT_YET_COMMANDS`: each declared with its class, gate and undo, or moved to `OWNER_IN_PERSON` with the rule that says so; the other six are P3-16e | the four are off the list; parity, presence and round trip green ([checklist](../checklists/P3-16.md)) | F-01, M-02 | P3-16 |
| P3-16c | Editing a quick note | `inbox.note_update` while the note is still in the inbox (Brain 2's `note.edit`): the note's own form, its undo, refused once the agent has read it | a system test edits a note and undoes it; the parity suites green | E-07, E-11 | P3-16 |
| P3-16d | What Desfazer says and what it does | the three commands that queue a run (`questions.resume`, `memory.update`, `memory.rebuild`) declare the undo their toast offers, or the toast stops offering it; Reabrir on a unified duplicate undoes the merge, or the merge's refusal names the reopening, also when it was merged into a third task since; A merged into B and B into C, the second undone, lets the first be undone | the round trip has no exception for the three; a system test of Reabrir on a unified duplicate; a model test of the chain | E-11, D-07 | P3-16 |
| P3-16e | The writes of Atualização and Saúde as commands | the update's check and start, Saúde's check and fixes, the support bundle: each declared with its class, gate and undo, or moved to `OWNER_IN_PERSON` with the rule that says so | the list is empty and gone; parity, presence and round trip green ([checklist](../checklists/P3-16.md)) | F-01, M-02, B-07, B-16 | P3-16b |


**P3-14 checklist** (the rulings are N-05, N-09, O-05, O-06 and O-07; the screens are the owner's picks B of
`ext-instaladas`, A of `ext-cadeia`, B of `ext-desligar` and A of `ext-off`, P-01):

- [x] Configurações › Extensões (`/configuracoes/extensoes`), last in the settings menu, after the extensions' own
  sections, and a line on Visão geral: every official extension the release loads and every one installed, in cards
  by the manifest's new `category`, each with its `summary`, its switch, its state ("desligada junto com …"), its
  chain (precisa de, melhora com, dependem dela), its doors' consent, its pending Revisão items and its errors, each
  with the control that fixes it (Tentar de novo, Abrir Saúde, Abrir Atualização).
- [x] Turning on (`Extension.turn_on`, which writes an official's row and those its chain needs the first time): at
  once from the switch when only it turns on, nothing goes off and no door is asked; otherwise the dialog over the
  list with the chain as steps, the permissions summed from the manifests (R3) and each door asked the first time
  (`consent`, an owner act, `DoorSetting#turn_on`) or restored (O-07). A second memory provider lists the one that goes
  off first, with what requires it, and counts their Revisão items (O-06, #246). The toast says what went off and what
  came back: the doors' consent and the items.
- [x] Turning off: at once when nothing depends on it and nothing waits; otherwise the before-and-after dialog, which
  counts its pending Revisão items ("1 item espera você", O-06) and names the doors whose consent waits for it.
- [x] O-05: while an extension is off, its records leave the jump menu (by title), an exact code answers "a área está
  desligada", and its page and its records' addresses say the area is off, with Ligar (l) and Voltar ao Início (Esc);
  its table is read by name, never through its class (#246). With a drawer open and no dialog over it, Esc closes it and nothing else. While
  it is on, the jump menu finds its records by code and by title at its page's address, after the screens, at most
  five per record type.
- [x] Doors: an extension declares its door in its manifest, approved per item on the exact payload (the manifest
  refuses any other mode but a ruling's standing one), Portas lists it while the extension is on, and it is open
  (`DoorSetting#open?`, which `Outbound::Policy` reads) only while its extension is on and the owner consented;
  turning the extension off writes nothing on it, and a saved door of an unloaded extension still turns off (#246).
- [x] Developer mode's switch (N-06) with a typed "ok" (`Preference#turn_on_developer_mode`, migration
  `preferences.developer_mode`); turning it off is irreversible by undo, as turning it on again takes the typed "ok"
  (ADR-0003, #246); its screen and the native extensions are P8-06's.
- [x] Keyboard: j/k walk the cards and ↵ presses the focused card's switch; Esc cancels a dialog and ⌘↵ confirms it
  (`dialog_controller`, new `mod+enter` and `esc` keys); the off page's Ligar is `l`. `/configuracoes/extensoes` joins
  the keyboard sweep.
- [x] Review follow-ups (#250): a record type's table is built as Active Record builds it, without loading the model
  (uncountable names, nested namespaces), or declared as `table:`; a standing approval is granted only to an official
  extension, loaded from `extensions/`; spec/11 §4 says each action listed in `approval`; a shell menu left checked
  past 900 px takes no Esc; the memory swap dialog's waiting list has its test.
- [x] Tests: the round trip with the test extension (request and system, both themes with axe, mouse and keyboard),
  door consent per presence, developer mode per presence, the list, the dialogs' models, the jump menu, the owner
  guard's samples.
- [x] Live updates (P2-14): each card carries its extension's id (`extension-<name>`), so a morph refresh pairs it with
  its own render and the j selection stays on it; the dialogs are `data-live-keep`, so a refresh leaves them open with
  what the owner ticked; the typed "ok" stays; the list, its dialogs and the area-off page carry the owner's stream.
- [ ] Left to later tasks: the store, install and remove (P7-06), Criar com seu agente (P7-04), the developer-mode
  screen and native extensions (P8-06), each door's destination (Phase 6), undo from the toast (P3-05), and the
  agents' JSON face of these switches (P3-01).
