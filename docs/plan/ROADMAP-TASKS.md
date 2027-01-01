# Tarefas: the work list

This file is Brain's work list (A-14, as amended on 2026-12-19). It lives in the repository so that Brain can be built
from any Mac with the repository and App-Builder, and the GitHub mirror keeps it as a backup. The builder reads it in
**roadmap mode** (the `ai-builder` plugin's `ready`, through the `roadmap:` of Brain's entry in App-Builder's
`apps.yml`). The phase files in [`phases/`](phases/) stay the spec of each task, and [`checklists/`](checklists/) its
acceptance checklist; this table is the graph.

How a row is read:

- **Done** when `main` has a commit with the trailer `Task: <id>`. Nothing else marks a task done: no ticked box, no
  closed issue.
- **In flight** when the branch `task/<id>` exists, or an open PR's title starts with the id.
- **Ready** when every task in "Depende de" is done.
- Ids match `P\d+-\d+[a-z]?`. A struck id (`~~P6-07~~`) is not read: the task was dropped by a ruling.

How to change it:

- **A new plan task** is a new row, in the same PR as its phase file's row. Its "Depende de" lists task ids, each one
  written out (never a range).
- **A task split into PRs** (A-17 (4)) keeps one row for what already merged under the task's own trailer, and each
  part still to build gets a row of its own, the task id plus a letter (`P4-08d`). The part's commits carry
  `Task: P4-08d`, and its PR title starts with `P4-08d`. A task that later tasks need whole is a dependency through its
  last part. A part that merged under a lettered trailer is the row with that letter (`P6-01a`), never the bare id:
  a row is done only by a commit carrying its own id, so a bare row over a lettered trailer reads as open and holds
  back everything that depends on it.
- **Forma:** `code`, `UI` (a screen the owner picked in the prototype, P-01), `migration` (ships alone, A-14), `docs`,
  or `owner` (the owner does it; the builder reports it and works on other rows).
- **Tela:** `Sim — <screen> <pick>` from [`../prototipo/escolhas.js`](../prototipo/escolhas.js), as the prototype's
  [README](../prototipo/README.md) maps screens to tasks; `—` for work with no screen.
- **Decisões:** the rulings the task cites ([`../product/decisions.md`](../product/decisions.md)). A task no ruling
  decides carries its four options and the recommendation in its checklist (A-14, amended). Most tasks have no
  checklist yet: the lane creates `checklists/<id>.md` with that table, or the ruling the row cites, before it builds.
- Bugs and exact changes the owner describes are Forgejo issues, not rows. The builder reads them beside this table.

## Tarefas

| Tarefa | Fatia | Título | Forma | Tela | Depende de | Decisões |
|---|---|---|---|---|---|---|
| P0-01 | 0 | Repository, Rails skeleton, CI and the gates | code | — | — | A-07, A-10, M-03, M-04, A-08 |
| P0-02 | 0 | Evidence toolchain | code | — | P0-01 | A-07 |
| P0-03 | 0 | The Brain 2 oracle | code | — | P0-01 | C-07, L-20, M-01, M-07 |
| P0-04 | 0 | Install spike (measured, not assumed) | code | — | P0-01 | B-03, B-05, B-06, L-03 |
| P0-05 | 0 | Memory runtime and Hindsight 1.3 | code | — | P0-01 | B-04, H-01, H-03, H-04 |
| P0-06 | 0 | MCP, CLI and the agents matrix | code | — | P0-01 | F-01, F-02, F-03, F-08, H-05, L-11 |
| P0-07 | 0 | Google through the agent's connector | code | — | P0-06 | J-01, J-03, J-04, J-05 |
| P0-08 | 0 | Phase report | docs | — | P0-01 P0-02 P0-03 P0-04 P0-05 P0-06 P0-07 | — |
| P0-09 | 0 | Move to the local delivery pipeline | code | — | P0-01 P0-02 | A-07, A-11 … A-15, B-06, M-03, M-04 |
| P1-01 | 1 | History, presence and errors | code | — | P0-01 | C-01, C-05, C-06, D-10, F-04, F-06 |
| P1-02 | 1 | Codes and legacy IDs | code | — | P1-01 | C-04, C-12 |
| P1-03 | 1 | People, identity and settings models | code | — | P1-02 | B-12, B-14, F-04, M-05 |
| P1-04 | 1 | Tasks | code | — | P1-03 | D-07, E-11, G-09, G-10, L-21 |
| P1-05 | 1 | Loader, manifest and registry | code | — | P1-04 | N-01, N-02 |
| P1-06 | 1 | Dependencies and lifecycle | code | — | P1-05 | N-07, R14 |
| P1-07 | 1 | The memory-provider and import-entry points | code | — | P1-06 | N-02, N-07 |
| P1-08 | 1 | Duplicates | code | — | P1-04 | G-08 |
| P1-09 | 1 | Decisions, wins and narratives | code | — | P1-04 | C-05, D-02, E-22, K-03 |
| P1-10 | 1 | Originals and artifacts | code | — | P1-04 | C-02, E-16, E-17, G-02, H-04, L-05 |
| P1-11 | 1 | Review: proposals and questions | code | — | P1-04 | D-08, D-09, E-09 |
| P1-12 | 1 | Search | code | — | P1-04 | E-04, K-04 |
| P1-13 | 1 | Planning | code | — | P1-04 | C-09, D-04, E-08, K-01 |
| P1-14 | 1 | Portfolio, as the `processes` and `opportunities` extensions | code | — | P1-13 P1-05 P1-06 | K-02, N-02, N-07 |
| P1-15 | 1 | Autonomy: evidence, approvals, policy and undo | code | — | P1-04 | D-01 … D-10, E-11, L-01, L-02 |
| P1-16 | 1 | Outbound gateway and the egress register | code | — | P1-03 | H-06, J-07 |
| P1-17 | 1 | Extension identity | code | — | P1-05 P1-15 | N-05, R5, R7, D-10 |
| P1-18 | 1 | Queries | code | — | P1-04 P1-05 P1-06 P1-07 P1-08 P1-09 P1-10 P1-11 P1-12 P1-13 P1-14 | E-08, E-20, K-01, K-02, K-03 |
| P1-19 | 1 | The bakery demo | code | — | P1-18 | A-07, M-01 |
| P1-20 | 1 | Importer and import parity | code | — | P0-03 P1-19 P1-05 P1-07 | C-04, C-07, C-08, J-02, L-20, N-02 |
| P1-21 | 1 | Phase report and the owner's first look (OWNER) | owner | — | P1-20 | A-06, A-07 |
| P1-22 | 1 | Originals in a folder by year and month (P-05) | code | — | P1-10 P1-20 | P-05, C-02, E-16, A-10 |
| P2-01 | 2 | Design system | UI | Sim — estilos C | P1-19 | E-14, E-19, U1, U2, U15 |
| P2-02 | 2 | Owner session and local security | code | — | P1-03 | L-01, L-02 |
| P2-03 | 2 | Shell | UI | Sim — mobile A | P2-01 P2-02 | E-05, E-10, E-21, U9, B-11, L-07, M-06 |
| P2-04 | 2 | Keyboard foundation | UI | Sim — jump B, atalhos A | P2-03 | E-01 … E-06, U10 |
| P2-05 | 2 | Início (Cockpit) | UI | Sim — inicio A | P2-04 P1-18 | E-08, E-20, E-22, M-06, U13 |
| P2-06 | 2 | Tarefas | UI | Sim — tarefas A, tarefa A, nova-tarefa A | P2-05 | E-20, G-10, L-09 |
| P2-07 | 2 | Revisão | UI | Sim — revisao A, pergunta L | P2-05 | D-09, E-09 |
| P2-08 | 2 | Planejamento | UI | Sim — planejamento F, goal B | P2-05 | E-08, K-01, L-05 |
| P2-09 | 2 | Documentos and the reader | UI | Sim — documentos B, leitor C | P2-05 P1-22 | E-16, E-17, O-08 |
| P2-10 | 2 | Pessoas, Decisões, Conquistas, Linha do tempo | UI | Sim — pessoas C, pessoa D, decisoes C, conquistas D, linha D | P2-05 | K-03 |
| P2-11 | 2 | Configurações (read) | UI | Sim — cfg-visao C, cfg-perfil B, cfg-instancia D, cfg-aparencia C | P2-03 | B-07, B-12, M-05 |
| P2-12 | 2 | UI extension points | code | — | P1-05 P2-03 P2-04 P2-07 P2-11 | N-01, E-02, E-08, E-09, O-09 |
| P2-13 | 2 | Portfólio (in the `processes` and `opportunities` extensions) | UI | Sim — portfolio A, oportunidades A, oportunidade A, matriz D, processos C, mapa A, areas B | P2-05 P2-12 | K-02, U15, O-01 |
| P2-14 | 2 | Live updates | code | — | P2-06 | E-13 |
| P2-15 | 2 | Quality and performance pass | code | — | P2-01 P2-02 P2-03 P2-04 P2-05 P2-06 P2-07 P2-08 P2-09 P2-10 P2-11 P2-12 P2-13 P2-14 | E-19, L-19 |
| P2-16 | 2 | The number cards: stronger edge and shadow under the mouse, wherever a card sits on the page's own colour, and in Tarefas more than one chosen at a time (issue 442; [checklist](checklists/P2-16.md)) | UI | Sim — tarefas-quadros A, with the cards alone | P2-15 | P-29, E-02 |
| P2-17 | 2 | Configurações' menu in the place of the main one, with "<" back to the page he was on (issue 441) ([checklist](checklists/P2-17.md)) | UI | Sim — cfg-menu A | P2-15 | P-28, E-02 |
| P3-01 | 3 | Command catalog and the JSON face | code | — | P2-15 | F-01, F-02, F-06, D-07 |
| P3-02 | 3 | The command extension point | code | — | P1-06 P3-01 | N-07, F-01 |
| P3-03 | 3 | Forms | UI | Sim — tarefas A, tarefa A, nova-tarefa A | P3-01 | E-15, L-06, U11 |
| P3-04 | 3 | Gates in the UI | UI | Sim — portoes D | P3-03 | D-04, D-06, U14 |
| P3-05 | 3 | Undo | UI | Sim — estados A | P3-01 | D-07, E-11 |
| P3-06 | 3 | Live jobs | UI | Sim — estados A | P3-01 | E-12, U3 |
| P3-07 | 3 | Tarefas writes | UI | Sim — tarefas A, tarefa A, nova-tarefa A | P3-04 | G-09, G-10, L-21 |
| P3-08 | 3 | Revisão writes | UI | Sim — revisao A, pergunta L | P3-04 | D-08, D-09, G-08 |
| P3-09 | 3 | Planejamento writes | UI | Sim — planejamento F, goal B | P3-04 | C-09, D-04, K-01 |
| P3-10 | 3 | Records writes | UI | Sim — pessoas C, pessoa D, decisoes C, conquistas D, linha D | P3-04 | K-03 |
| P3-11a | 3 | [Portfólio writes, part a: processes](checklists/P3-11.md) (in the `processes` extension: add, update, retire behind the reason gate and reinstate, each with its undo; the extensions' commands get their forms and gates through the Core's one door) (part b is P3-11b) | UI | Sim — processos C | P3-04 P3-02 | K-02 |
| P3-11b | 3 | [Portfólio writes, part b: opportunities](checklists/P3-11.md) (in the `opportunities` extension: add, update, status with laterals needing a reason, score suggest or confirm, promote through the structural gate) and doc link and unlink | UI | Sim — portfolio A, oportunidades A, oportunidade A, matriz D, mapa A, areas B | P3-11a | K-02 |
| P3-11c | 3 | [Portfólio writes, part c: doc links](checklists/P3-11.md) (`docs.link`, `docs.unlink` on both faces, the public read of a record's links, the Arquivos › Ligar of `oportunidade` A; the `areas` B screen's writes, if any — O-01 says none) | UI | Sim — oportunidade A, areas B | P3-11b | K-02 |
| P3-12 | 3 | Documentos writes, part A: the drop zone that copies — files and folders (recursive), the symlink skip, the refused places and keys, the sha256-verified copy, the duplicate dialog, the origin kept on each original ([checklist](checklists/P3-12.md); part B is P3-12b, the move P3-12c) | UI | Sim — documentos B, leitor C | P3-04 | E-16 |
| P3-12b | 3 | Documentos writes, part B: the quick note (`n`), the discard with a reason and its undo, Marcar como visto one or all with the "Novos, ainda não vistos" block (P2-09), the origin beside each inbox row ([checklist](checklists/P3-12.md)) | UI | Sim — documentos B, leitor C | P3-12 P3-04 | E-16 |
| P3-12c | 3 | Documentos writes, part C: the drop zone's move — copy or move at drop time, the move confirmed on the exact files, each taken from its place only after its copy is stored, with its move-back undo ([checklist](checklists/P3-12.md)) | UI | Sim — documentos B, leitor C | P3-12 P3-04 | E-16 |
| P3-12d | 3 | Documentos writes, part D: a file brought with the mouse — "Escolher arquivos" and dropping on the box, copies only ([checklist](checklists/P3-12d.md)) | UI | Sim — documentos B, Q-151 B (P-23) | P3-12c | E-16, P-23 |
| P3-13 | 3 | Configurações writes | UI | Sim — cfg-visao C, cfg-perfil B, cfg-instancia D, cfg-aparencia C | P3-04 | B-12, B-14, C-10, G-03, M-05, O-01, O-09 |
| P3-14 | 3 | Configurações › Extensões (installed) | UI | Sim — ext-instaladas B, ext-cadeia A, ext-desligar B, ext-off A | P1-06 P2-12 | N-05, N-09, O-05, O-06, O-07 |
| P3-15 | 3 | "O que o agente fez sozinho" and the drawer | UI | Sim — atividade D, sozinho A | P3-05 | D-03, E-10 |
| P3-16 | 3 | Parity suites and the report ([checklist](checklists/P3-16.md); the writes that were not commands are P3-16b and P3-16e, a note's edit P3-16c, what Desfazer says P3-16d) | code | — | P3-01 P3-02 P3-03 P3-04 P3-05 P3-06 P3-07 P3-08 P3-09 P3-10 P3-11a P3-11b P3-11c P3-12 P3-12b P3-12c P3-12d P3-13 P3-14 P3-15 | E-02, F-01, M-02 |
| P3-16b | 3 | The switches of the extensions and of the native ones as commands: four of the last ten writes of the owner's pages; the other six are P3-16e ([checklist](checklists/P3-16.md)) | code | — | P3-16 | F-01, M-02 |
| P3-16c | 3 | Editing a quick note still in the inbox: Brain 2's `note.edit`, which spec/04 §9 says has a web page and has none ([checklist](checklists/P3-16.md)) | UI | Sim — documentos B (the note's own form, on the note) | P3-16 | E-07, E-11 |
| P3-16d | 3 | What Desfazer says and what it does: `questions.resume`, `memory.update` and `memory.rebuild` say irreversible while the toast cancels the queued run, and Reabrir on a unified duplicate leaves the merge's Desfazer refusing without saying why, for good once it is merged into a third task; A merged into B, then B into C, with the second undone, leaves the first impossible to undo ("o registro mudou depois disso") ([checklist](checklists/P3-16.md)) | code | — | P3-16 | E-11, D-07 |
| P3-16e | 3 | The other six writes of the owner's pages as commands, or his in person by a rule: Procurar atualização and Atualizar agora, Checar de novo and Saúde's fixes, the support bundle; the list of writes that are no command ends ([checklist](checklists/P3-16.md)) | code | — | P3-16b | F-01, M-02, B-07, B-16 |
| P3-17 | 3 | Finding a document in Brain: browsing every original, past the newest 200, by one search with filters that add up (P-26, P-31) ([checklist](checklists/P3-17.md)) | UI | Sim — documentos-navegar B | P3-12 | P-26, P-31, P-05 |
| P4-01 | 4 | Tokens, presence and relay | code | — | P3-01 | D-06, D-07, D-10, F-03, F-04, L-02 |
| P4-02 | 4 | The `brain` CLI | code | — | P4-01 | F-02, F-06 |
| P4-03 | 4 | The MCP server | code | — | P4-01 | F-01, F-03 |
| P4-04 | 4 | Brain 2's read tools, part 1: the Core's ([checklist](checklists/P4-04.md); `brain_query` is P4-04a, the portfolio's P4-04b) | code | — | P4-03 | F-05 |
| P4-04a | 4 | Brain 2's read tools, part a: `brain_query` ([checklist](checklists/P4-04.md)) | code | — | P4-04 | F-05 |
| P4-04b | 4 | Brain 2's read tools, part b: the portfolio's, with its gaps ([checklist](checklists/P4-04.md)) | code | — | P4-04 P2-15 | F-05 |
| P4-05 | 4 | Prompts, resources and the agent skill | code | — | P4-03 | F-07, J-02, L-07 |
| P4-06 | 4 | Pipeline tools and extractors | code | — | P4-03 | G-01, G-02, G-11, L-12 |
| P4-07 | 4 | Sources and repositories, part A: Fontes' rules and `brain_sources` (part B is P4-07b) | UI | Sim — cfg-fontes C, cfg-repos B | P4-06 P1-05 | G-03, G-04, N-02 |
| P4-07b | 4 | Sources and repositories, part B: the `git_repos` fetch, `brain_sources.repos_fetch`, the opportunity door's two sources | UI | Sim — cfg-repos B | P4-07 | G-03, G-04, N-02 |
| P4-08 | 4 | Connecting agents, parts a–c: registration, the migration, Conectar and Agentes (part d is P4-08d) | UI | Sim — cfg-agentes C | P4-05 P3-06 | F-09, U4 |
| P4-08d | 4 | Connecting agents, part d: Saúde's daily drift check | UI | Sim — cfg-saude D | P4-08 | F-09, U4 |
| P4-09 | 4 | Watchers and rich auto-close, part A: hard signals and the rich close (part B is P4-09b) | code | — | P4-06 P1-15 | D-01, D-02, D-03, G-07 |
| P4-09b | 4 | Watchers, part B: the app-side git watcher and a deliverable's rich closure in "fez sozinho" | UI | Sim — sozinho A | P4-09 P4-07b | D-01, D-02, D-03, G-07 |
| P4-10 | 4 | [The questions loop](checklists/P4-10.md) | UI | Sim — revisao A, pergunta L | P4-03 P4-08 | D-09 |
| P4-11a | 4 | [Auto-sync, part a: the routine, its settings and Rotina's card](checklists/P4-11.md) (part b is P4-11b) | UI | Sim — cfg-rotina B | P4-08 P4-10 | D-10, F-08, G-05, G-06, L-11 |
| P4-11b | 4 | Auto-sync, part b: what the agent step reports, Saúde's words, and "Pedir ao agente agora" | UI | Sim — cfg-saude D, documentos B | P4-11a | D-10, F-08, G-05, G-06 |
| P4-11c | 4 | Auto-sync, part c: the restricted agent step as one class for the round, the inbox's dump and the setup's draft (`Harness::AgentStep`; cut from P8-04b, [plan](plans/P8-04.md) §4) | code | — | P4-11b | F-08, L-11, D-10 |
| P4-12 | 4 | [Agent and service extension points](checklists/P4-12.md) | code | — | P3-02 P4-03 P4-05 P4-11b | N-07, F-03, F-07, G-03 |
| P4-13a | 4 | Source extensions, part a: what a source reads, its column (`sources.target`), alone; nothing uses it before part d ([checklist](checklists/P4-13.md); parts b to f are the rows P4-13b to P4-13f) | migration | — | P4-07 P4-09 P4-12 P4-07b P4-09b | G-03 |
| P4-13b | 4 | Source extensions, part b: the source-kind contract, `google`'s four kinds and `git_repos`' `github` ([checklist](checklists/P4-13.md)) | UI | Sim — cfg-fontes C | P4-13a | G-03, G-07, N-02 |
| P4-13c | 4 | Source extensions, part c: `slack`, `jira` and `granola`, and the Core's own list of kinds gone ([checklist](checklists/P4-13.md)) | UI | Sim — cfg-fontes C, sozinho A | P4-13b | G-03, G-07, N-02 |
| P4-13d | 4 | Source extensions, part d: what a source reads — on Fontes, in the setup, in the agent's list and in the import ([checklist](checklists/P4-13.md)) | UI | Sim — cfg-fontes C | P4-13a P4-13c | G-03 |
| P4-13e | 4 | Source extensions, part e: the read tools of the round's agent, on Q-70's answer B: the known writing tools refused by name; built with the fake agent and off, until P4-13i ([checklist](checklists/P4-13.md)) | code | — | P4-13c | F-08, G-03, L-11 |
| P4-13f | 4 | Source extensions, part f: each source's skill, and `brain skill install` by what is on ([checklist](checklists/P4-13.md)) | code | — | P4-13d | F-07, G-07, N-02 |
| P4-13h | 4 | The doors he approves and the check on Conexões see his connector: `--setting-sources=` in the place of the strict flag, the other writing tools refused by name, and an answer with none of Google's tools is no answer; what runs with nobody there waits for P4-13i ([checklist](checklists/P4-13.md)) | UI | Sim — cfg-conexoes C | P4-13e | N-07, F-08, D-10 |
| P4-13i | 4 | OWNER: the check on Conexões, one door and one round reading by his connectors, with him watching, which show the two unproven points of Q-70, and then turning it on; to try there: `deniedMcpServers` / `allowedMcpServers` in the `--settings` Brain passes, which would let in Google's connectors alone ([checklist](checklists/P4-13.md)) | owner | — | P4-13e P4-13h | F-08, D-10 |
| P4-14 | 4 | The extension matrix in CI ([checklist](checklists/P4-14.md)) | code | — | P3-02 P1-07 P4-12 | N-07, N-10 |
| P4-15 | 4 | End to end and the report ([checklist](checklists/P4-15.md)) | code | — | P4-01 P4-02 P4-03 P4-04 P4-04a P4-04b P4-05 P4-06 P4-07 P4-08 P4-09 P4-10 P4-12 P4-13a P4-13b P4-13c P4-13d P4-13e P4-13f P4-13h P4-14 P4-07b P4-08d P4-09b P4-11b P4-16 P4-16b | G-01 |
| P4-16 | 4 | Limites do que um agente traz em seu nome: a switch for each thing, in a section of its own (version A, P-24): the policy, the refusal and the page with its switches ([checklist](checklists/P4-16.md)) | UI | — | P4-08d | D-14, D-06, P-01, P-24 |
| P4-16b | 4 | Limites dos agentes, the rest of version A: search (which finds what has no switch too), "Mudadas por você" with Voltar and Voltar ao começo, and what was refused in the last seven days with Permitir and Fazer no Brain, counted on Visão geral and Agentes ([checklist](checklists/P4-16.md), what b holds) | UI | — | P4-16 | D-14, D-06, P-01, P-24 |
| P4-17 | 4 | A day typed with no year: a due looks ahead, the day a thing was done looks back, and whoever sees no page is told the year taken ([checklist](checklists/P4-17.md)) | code | — | P4-15 | E-15, L-06 |
| P4-18 | 4 | The day a decision was made: `decisions.add` takes it, and a decision inside an artifact takes the day of the artifact ([checklist](checklists/P4-18.md)) | code | — | P4-15 P4-17 | C-05, K-03 |
| P4-19 | 4 | An opportunity like another still open is refused with its candidates, and the owner's form asks him and goes on ([checklist](checklists/P4-19.md); an agent taking back what it opened is Q-154) | UI | — | P4-15 | G-08, N-02 |
| P5-01 | 5 | The runtime contract | code | — | P3-06 P0-05 P1-05 | B-04, B-10, H-03 |
| P5-02 | 5 | Client | code | — | P1-16 | J-07 |
| P5-03 | 5 | Banks, routing and sync | code | — | P5-02 | H-01, H-02, H-04 |
| P5-04 | 5 | Setups, providers and consent | UI | Sim — cfg-memoria C | P5-03 | H-06, H-07, M-05, P-10 |
| P5-05 | 5 | Recall | UI | Sim — perguntar B | P5-03 P1-07 P2-04 P4-03 | I-07, K-04, O-02 |
| P5-06 | 5 | Recall hook ([checklist](checklists/P5-06.md)) | code | — | P5-05 P4-08 | H-05 |
| P5-07 | 5 | Dossier, reflect, mental models, part A: the backend, commands and contract (part B is P5-07b and P5-07c) | code | — | P5-05 | H-01 |
| P5-07b | 5 | Dossier, reflect, mental models, part B: the screens, 1: Refletir in the /ask panel ([checklist](checklists/P5-07b.md); part 2 is P5-07c) | UI | Sim — perguntar B | P5-07 | H-01 |
| P5-07c | 5 | Dossier, reflect, mental models, part B: the screens, 2: a person's and a project's "Leitura atual" ([checklist](checklists/P5-07b.md)) | UI | Sim — pessoa D, planejamento F, goal B (pessoas C read, unchanged) | P5-07b | H-01 |
| P5-08 | 5 | The decider | code | — | P5-04 P1-08 P5-01 P3-06 | G-08, H-07, L-15, N-10, N-11 |
| P5-09 | 5 | [The cost meter](checklists/P5-09.md) (part b is P5-09b) | UI | Sim — cfg-memoria C | P5-04 P5-08 | H-01, H-07 |
| P5-09b | 5 | The cost meter, part b: Brain's own usage record, the decider's tokens in it (its migration ships alone, first) ([checklist](checklists/P5-09.md)) | code | — | P5-09 | H-01, H-07 |
| P5-10a | 5 | The Memória screen, part a: Modo, Provedores, the tiles and the recall test, with the three L-14 cases as tests ([checklist](checklists/P5-10.md); parts b, c and d are the rows P5-10b, P5-10c and P5-10d) | UI | Sim — cfg-memoria C | P5-01 … P5-09, P5-07c | L-14, P-10, H-06, H-07 |
| P5-10b | 5 | The Memória screen, part b: Bancos, Servidor (without Atualizar) and Custo, and the screen's new writes as commands (`memory.sync`, `memory.rebuild`, `memory.repair`) ([checklist](checklists/P5-10.md); Atualizar is P5-10e; the three writes P5-10a left are P5-10f) | UI | Sim — cfg-memoria C | P5-10a | L-14 |
| P5-10c | 5 | The local decider's stop when the owner turns it off or picks another, and its port repair ([checklist](checklists/P5-10.md)) | model | — | P5-08, P5-10a | ADR-0020 |
| P5-10d | 5 | The eval: the gold set on the demo, run in CI on recorded responses ([checklist](checklists/P5-10.md)) | test | — | P5-05, P5-10a | — |
| P5-10e | 5 | The memory server's update, the client leg: the Hindsight client exports a bank, reads an operation to its end, streams the archive through the bridge's `into:`, deletes a bank, upserts an anchor and restores an archive into a fresh target as the pinned image's code takes it — the provider and the memory contract with them, the fake's tiny valid ZIP, §1.3's cassettes (recorded live on 2026-12-25, on `bin/memory-dev` at its picked port) ([checklist](checklists/P5-10.md); the job is P5-10g) | model | — | P5-10b | — |
| P5-10g | 5 | The memory server's update, the job (`memory_update`: the memory bank's archive and the knowledge bank's listing kept in the data folder first, the pin pulled, the server recreated on it, both banks verified by document id; a failure after the recreate takes the way back — the previous image, then the memory bank restored from the archive into a fresh bank through an anchor; `Memory::Update`, the runtime's `image:`, the starter and its refusals) ([checklist](checklists/P5-10.md)) | model | — | P5-10e | — |
| P5-10f | 5 | The Memória screen: the three writes P5-10a left, as commands (`memory.mode_set`, `memory.provider_set` with the pasted key, `memory.slot_test`) — thin declarations over writes that exist and are tested as pages ([checklist](checklists/P5-10.md)) | UI | Sim — cfg-memoria C | P5-10b | L-14 |
| P5-10h | 5 | The memory server's update, part 2: the command's birth, the button, the gate and the evidence (`memory.update`, `ui: true`, `gate: :confirm` binding the two images and the counts; Atualizar on the Servidor card with the key `u` (`a` is every gate's Aceitar, keyboard.md §1); the snapshots, the gates table, the one-press matrix, the sweeps, the system tests, the evidence scenario, spec/05 §7, ADR-0027's amendment) ([checklist](checklists/P5-10.md)) | UI | Sim — cfg-memoria C | P5-10g | ADR-0003, ADR-0027 |
| P5-10i | 5 | The eval, live: `bin/rails memory:eval` against a development Hindsight, and the recordings P5-10d lacks (the 10 questions of P0-05 whose answers were not kept, and some that nothing answers); recording needs `bge-m3` loaded in LM Studio by the owner ([checklist](checklists/P5-10.md)) | test | — | P5-10d | — |
| P5-10j | 5 | Recall says "Não consta" when the banks hold no answer: the knowledge bank is asked only when the memory leg answered or the question asks for a document, the same in the router, the CLI, the MCP tool, the hook, the recall test and /ask ([checklist](checklists/P5-10.md)) | model | — | P5-10i | K-04, ADR-0013 |
| P5-11 | 5 | Report ([checklist](checklists/P5-11.md)) | docs | — | P5-10b P5-10c P5-10d P5-10e P5-10f P5-10h P5-10g | — |
| P5-12 | 5 | Memória on an Intel Mac, where LM Studio does not exist: the setup and Configurações offer only what works there, and say why ([checklist](checklists/P5-12.md)) | UI | Sim — cfg-memoria C, wz-memoria F | P5-04 P5-10a | N-10, H-07 |
| P5-13 | 5 | Full mode, in full: the bank draws facts, observations and consolidation as its mode says, after his yes to the cost ([checklist](checklists/P5-13.md)) | UI | Sim — cfg-memoria C | P5-07c P5-10b | H-01, H-02, H-07, D-10 |
| P5-13b | 5 | Full mode, in full: the switch of the mental models on Memória ([checklist](checklists/P5-13.md)) | UI | Sim — cfg-memoria C | P5-13 | H-01, D-10 |
| P5-14 | 5 | A memory server outside the computer: chosen on Memória, tested before it is used, said before anything goes, and the way back to the one on this computer (P-25, P-30) ([checklist](checklists/P5-14.md)) | UI | Sim — memoria-servidor A | P5-10b | P-25, P-30, P-10, H-06 |
| P6-01a | 6 | Google through the agent, part A: the `google` extension — the probe that reads the agent's Google tools' inputs (not the connector's name), the owner's tool list per door (calendar, drive, docs), availability with reason and the Conexões screen ([checklist](checklists/P6-01.md); part B is P6-01b) | UI | Sim — cfg-conexoes C | P0-07 P4-08 P4-11b P4-12 | J-01, J-03, J-05, F-08 |
| P6-01b | 6 | Google through the agent, part B: the door run end to end — the approved payload handed over exactly, the result stored as data, the Drive read-back compared with the payload, `falhou` with a retry, a refused tool recorded (its table ships alone, first) ([checklist](checklists/P6-01.md); part C is P6-01c) | code | — | P6-01a P4-12 | J-01, J-03, J-05, F-08 |
| P6-01c | 6 | Google through the agent, part C: the egress register for door runs and the consent fingerprint ([checklist](checklists/P6-01.md)) | code | — | P6-01a P6-01b P4-12 | J-01, J-03, J-05, F-08 |
| P6-02a | 6 | Foco (the `focus` extension), part a: the `focus_plans` table, alone (`FOCUS-####`: the plan's days, its blocks, what it left out, what it was worked out from, the digest, the plan it replaced) ([checklist](checklists/P6-02.md); parts b to f are the rows P6-02b to P6-02f) | migration | — | P4-12 | B-14, J-01 |
| P6-02b | 6 | Foco, part b: the planner and its page, with nothing leaving the machine — the plan worked out from shifts, busy time and tasks, moved and resized by the owner, Início's block, the public API's readers, `FOCUS` out of the Core's codes ([checklist](checklists/P6-02.md)) | UI | Sim — foco A | P6-02a P4-12 P4-13b | B-14, D-10, P-12, P-19 |
| P6-02c | 6 | Foco, part c: the calendar door in the Core — events handed over only with Brain's mark, a turn that looks and one that acts, each with its own tools, the live job that never makes a second copy, the public API an extension opens its door by, and the doors read from the manifests ([checklist](checklists/P6-02.md)) | code | — | P6-01a P6-01b P6-02b | J-01, D-10, N-07 |
| P6-02d | 6 | Foco, part d: the calendar's file (ICS) with no agent, and Brain's own events are not busy time ([checklist](checklists/P6-02.md)) | UI | Sim — foco A | P6-02c | J-01 |
| P6-02e | 6 | Foco, part e: the plan goes to his calendar and comes out of it — the approval bound to the digest, a move that asks again, what stands there, the review item, the prompts ([checklist](checklists/P6-02.md)) | UI | Sim — foco A | P6-02d | J-01, D-10, P-12 |
| P6-02f | 6 | Foco, part f: Auto-sync takes the future blocks of closed tasks out of the calendar — the manifest's `unattended:`, a read run then a delete run, each removal with its undo, the Sincronização card ([checklist](checklists/P6-02.md)) | UI | Sim — foco A | P4-11b P6-02e | P-11, P-12, P-13, D-10 |
| P6-03a | 6 | Exports, part a: the `exports` table, alone (`PUB-####`: kind, formats, destinations, payload digest, status, links, the replaced earlier version, the approval and the door attempt; nothing uses it before part c, beyond the restore's count) ([checklist](checklists/P6-03.md); parts b to e are the rows P6-03b to P6-03e) | migration | — | P6-01a | E-18, J-03, K-05 |
| P6-03b | 6 | Exports, part b: what an export says — `Export::Document`, Markdown and the rich interactive offline HTML (the compiled CSS in both themes, escaped data, inline JS, no network), the goal's document | code | — | — | E-18, J-03 |
| P6-03c | 6 | Exports, part c: the local destination — the `Export` record and its event, `Export::Folder`, `Export::Writer` (stage, replace, `.previous/`, undo), `Export::Defaults`, the command `doors.export` (local) | code | — | P6-03a P6-03b | J-03 |
| P6-03d | 6 | Exports, part d: Drive through the agent — the `exact_payload` gate on `doors.export`, the Markdown as a Doc created once and rewritten in place (J-09), the read-back, the record page with Tentar de novo (`doors.export_send` again, on a new yes), the review item. **Not to be taken for working before the hand check of its [checklist](checklists/P6-03.md):** a real send probably cannot see his claude.ai connectors, since a door run starts with `--strict-mcp-config` (Q-70) | code | — | P6-03c | J-03, J-09 |
| P6-03e | 6 | Exports, part e: the opportunity map kind (`opportunities` registers `export_kind :map`) and its panel on the map page | UI | Sim — mapa a | P6-03c | K-05 |
| P6-04 | 6 | Goal export folders ([checklist](checklists/P6-04.md)) | UI | Sim — planejamento F, goal B | P6-03a P6-03b P6-03c P6-03d | C-09 |
| P6-05a | 6 | Backup and restore, part a: the copy, weekly and on demand | UI | Sim — cfg-backup B | P6-01a | C-11, J-04, N-12 |
| P6-05b | 6 | Backup and restore, part b: the restore's engine, the switch and its way back, reached from nowhere yet | code | — | P6-05a | C-11 |
| P6-05c | 6 | Backup and restore, part c: the restore itself, with its gate, its page and the way back | UI | Sim — cfg-backup B | P6-05b | C-11, J-04, N-12 |
| P6-05d | 6 | Backup and restore, part d: letting the kept Brain go | UI | Sim — cfg-backup B | P6-05c | C-11 |
| P6-06a | 6 | Opportunity folders, part a: the `opportunity_drive` extension (`requires` `opportunities` and `google`), its door, the root folder, and one folder at a time ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-01a P1-14 P4-12 | J-05, N-02, N-07 |
| P6-06b | 6 | Opportunity folders, part b: the standing yes of J-05, and the folders Auto-sync makes under it | UI | Sim — drive-pastas B | P6-06a | J-05, N-07 |
| P6-06c | 6 | One-pagers, part c: the document, made once, and the door's own two sources | UI | Sim — drive-pastas B | P6-06b | J-05, N-07 |
| P6-06d | 6 | One-pagers, part d: the Resumo in sync, and the question when the two disagree | UI | Sim — drive-pastas B | P6-06c | J-05 |
| P6-06e | 6 | One-pagers, part e: Fontes, the copies of the documents ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06d | J-05 |
| P6-06f | 6 | Opportunity folders, part f: closing, "Agora não" and what waits in Revisão ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06e | J-05, J-08 |
| P6-06g | 6 | One-pagers, part g: Evolução da solução and the way from one one-pager to another ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06d | J-05 |
| P6-06h | 6 | One-pagers, part h: the suggestions in the Detalhamento, in the Docs API's suggest mode ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06e | J-05 |
| P6-06i | 6 | Opportunity folders, part i: the rename after a title change ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06f | J-05, J-08 |
| P6-06j | 6 | One-pagers, part j: "deixar como está" for a line of the Resumo that is his ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06i | J-05 |
| P6-06k | 6 | One-pagers, part k: `upgrade`, the rows a one-pager made before does not have, on Q-126's default ([checklist](checklists/P6-06.md)) | UI | Sim — drive-pastas B | P6-06g | J-05 |
| ~~P6-07~~ | 6 | ~~Feedback as GitHub issues~~ (dropped by P-07) | — | — | — | P-07 |
| P6-08 | 6 | Portas and Privacidade, with the editor of the export defaults (the default local folder) ([checklist](checklists/P6-08.md)) | UI | Sim — cfg-portas D, cfg-privacidade B | P6-01a P6-01b P6-01c P6-02a P6-02b P6-02c P6-02d P6-02e P6-02f P6-03a P6-03b P6-03c P6-03d P6-03e P6-04 P6-05a P6-05b P6-05c P6-05d P6-06a P6-06b P6-06c P6-06d P6-06e P6-06f P6-06i | H-06, J-07 |
| P6-08b | 6 | Portas, part b: each door's own register of runs ([checklist](checklists/P6-08.md)) | UI | Sim — cfg-portas D | P6-08 | H-06, D-07 |
| P6-08c | 6 | Portas, part c: the end of the Core's `exports` switch ([checklist](checklists/P6-08.md)) | UI | Sim — cfg-portas D | P6-08b | H-06, D-07 |
| P6-09 | 6 | Report ([checklist](checklists/P6-09.md)) | docs | — | P6-06g P6-06h P6-06i P6-06j P6-06k P6-08 P6-08b P6-08c | — |
| P6-10 | 6 | What phase 6's report found: the switches Agenda and Drive that no send goes by, the Docs door's words, the retry nothing calls, and Foco's promise of a round ([checklist](checklists/P6-10.md)) | UI | Sim — cfg-portas D | P6-09 | H-06, O-07, J-09 |
| P6-10b | 6 | The column `doors_attempts.retry_of_id` out, with its index and foreign key, alone: nothing writes or reads it since P6-10 ([checklist](checklists/P6-10.md)) | migration | — | P6-10 | A-14 |
| P7-01a | 7 | Declarative runtime, part a: the `extension_records` table, alone (one table for every declarative extension: the extension's name, the record type, the code, the schema version, the JSON document, the state; nothing uses it before part c, beyond the restore's count) ([checklist](checklists/P7-01.md); parts b to g are the rows P7-01b to P7-01g) | migration | — | P4-12 | N-03, R1, R14 |
| P7-01b | 7 | Declarative runtime, part b: the package — read once and judged (no code, no link, strict YAML, no name of Brain's), loaded beside the officials, a broken one left out with its reason, and its skills, each an MCP prompt and an installable skill (F-07) that Conectar writes; ADR-0030 | code | — | P7-01a | N-03, F-07, R1, R10, R13 |
| P7-01c | 7 | Declarative runtime, part c: the record — `records.yml` and its schema (fields, links by code, `schema_version`), `ExtensionRecord` (codes, events, undo of a create), the package's own texts, `commands.yml`, the restore's count | code | — | P7-01b | N-03, R1, R5, R10, R13 |
| P7-01d | 7 | Declarative runtime, part d: the state machine and its gates, the object-free formula evaluator | code | — | P7-01c | N-03, R1, R7, R11 |
| P7-01e | 7 | Declarative runtime, part e: Liquid templates with autoescape, the export kind, the routines | code | — | P7-01d | N-03, R1, R7, R11 |
| P7-01f | 7 | Declarative runtime, part f: the screens (board, detail, form), the commands served from a package, the sample `encomendas` on the demo | UI | Sim — encomendas A | P7-01e | N-03, R10, R11, P-19 |
| P7-01g | 7 | Declarative runtime, part g: the `list` and `timeline` components, right before their first user (P7-02) | UI | Sim — relatorios E | P7-01f | N-03, R10, P-19 |
| P7-02 | 7 | `reports` as the first declarative extension: the page and its five kinds (part b is P7-02b; [checklist](checklists/P7-02.md)) | UI | Sim — relatorios E, encomendas A | P7-01a P7-01b P7-01c P7-01d P7-01e P7-01f P7-01g P6-03a P6-03b P6-03c | K-03, N-02, O-03 |
| P7-02b | 7 | `reports`, part b: the `week` and `recap` prompts and notes, and a period ([checklist](checklists/P7-02b.md)) | UI | Sim — relatorios E | P7-02 | K-03, N-02, O-03 |
| P7-02c | 7 | `reports`, part c: Relatório on a person's and on a project's page ([checklist](checklists/P7-02c.md)) | UI | Sim — relatorios E | P7-02b | K-03, N-02, O-03 |
| P7-02d | 7 | `reports`, part d: the weekly routine, as the owner answers Q-124 (until then, none) | UI | Sim — relatorios E | P7-02b | K-03, D-10, Q-124 |
| P7-03a | 7 | Hard-rule enforcement, part a: each rule with what holds it ([checklist](checklists/P7-03.md)); the fingerprint, the reads, the lint and the title of a package judged at load; no key or header of his past its host; zero requests with every extension off, proven over pages, commands, jobs and schedule | code | — | P7-01a P7-01b P7-01c P7-01d P7-01e P7-01f | N-05, J-07, H-06 |
| P7-03b | 7 | Hard-rule enforcement, part b: an extension's own egress — the declared hosts, his typed consent bound to that declaration, addresses judged after the name is resolved — and its own credential | code | — | P7-03a | J-07, H-06, R4, R8 |
| P7-04 | 7 | The agent kit ([checklist](checklists/P7-04.md)) | UI | Sim — ext-criar A | P7-03a | N-03, F-07 |
| P7-05 | 7 | The catalog repository ([checklist](checklists/P7-05.md)) | code | — | P7-03a | N-04, R2, R15 |
| P7-06 | 7 | The store: the catalog, its search and categories, and installing from it at the pinned commit ([checklist](checklists/P7-06.md)) | UI | Sim — ext-loja A, ext-instalar A | P7-05 P3-14 | N-04, R2, R3 |
| P7-06b | 7 | The store, part b: installing a declarative extension from a local folder or a Git URL, marked "local, não listada" ([checklist](checklists/P7-06.md)) | UI | Sim — ext-loja A, ext-instalar A | P7-06 | N-04, R3, R14 |
| P7-06c | 7 | The store, part c: updating to a new pin, from the catalog, the folder or the Git address it came from (it stays on, and its changed skill waits for the owner's yes: built in P7-01b, Q-74) ([checklist](checklists/P7-06.md)) | UI | Sim — ext-loja A, ext-instalar A | P7-06b | N-04, R3, R14, R15 |
| P7-06e | 7 | The store, part e: removing an extension on the page, with what depends on it when he says so, and the export of its records offered first ([checklist](checklists/P7-06.md)) | UI | Sim — ext-instaladas B, ext-loja A | P7-06c | N-04, N-07, R14 |
| P7-06g | 7 | The store, part g: the export of an extension's records offered before an update that drops a type of record, or hides something in one ([checklist](checklists/P7-06.md)) | UI | Sim — ext-instaladas B, ext-loja A | P7-06e | N-04, R14 |
| P7-06d | 7 | The store, part d: Criar com seu agente follows the agent's draft, from its validation to its install as a local extension ([checklist](checklists/P7-04.md)) | UI | Sim — ext-criar A | P7-04 P7-06b | N-03, F-07 |
| P7-06f | 7 | The store, part f: Abrir prévia at a draft on Criar com seu agente, by the demo of Boas-vindas with the draft on ([checklist](checklists/P7-04.md)) | UI | Sim — ext-criar A | P7-06d | N-03, P-17 |
| P7-04b | 7 | The agent kit, part b: a refusal of `validate` says what is wrong at the place it names, and what would be right ([checklist](checklists/P7-04b.md); found by P7-07's run, [report](../reports/phase-7.md) §5) | code | — | P7-04 | N-03 |
| P7-07 | 7 | End to end and the report ([checklist](checklists/P7-07.md)) | code | — | P7-01a P7-01b P7-01c P7-01d P7-01e P7-01f P7-01g P7-02 P7-02b P7-02c P7-03a P7-03b P7-04 P7-05 P7-06 P7-06b P7-06c P7-06d P7-06e P7-06f P7-06g | N-08, N-10 |
| P7-07b | 7 | The kit, the demo and a declarative extension in a really installed release, on the three systems: steps of the Install workflow, WSL2 included ([checklist](checklists/P7-07b.md)) | code | — | P7-07 | N-08, N-10 |
| P8-01 | 8 | Release build | code | — | P0-04 | B-08 |
| P8-02 | 8 | The installer | UI | Sim — inst-falha C | P8-01 | B-03, B-05, B-06, B-09, B-10 |
| P8-03 | 8 | App icon and `brain open` | code | — | P8-02 | B-03, Q-12 |
| P8-03b | 8 | [The installed window starts a stopped Brain](checklists/P8-03b.md): "Ligar o Brain" on "O Brain está parado", on macOS, Linux and Windows | code | — | P8-03 | B-19, B-03, Q-12 |
| P8-03c | 8 | [The clean installs press the window's address](checklists/P8-03b.md): each job stops Brain and starts it by the address | code | — | P8-03b | B-19, B-06 |
| P8-04a | 8 | Setup wizard: the frame, first run, Boas-vindas and Você e sua rotina ([checklist](checklists/P8-04.md); the other steps are the rows P8-04b to P8-04l) | UI | Sim — wz-inicio A, wz-voce C | P8-02 P8-03 P5-01 P4-08 P3-14 P5-04 P5-10a P6-05c | B-13, B-14, N-13 |
| P8-04b | 8 | Setup wizard: Sobre você, and a skipped step becomes a task; "Configuração guiada" on Visão geral and Início's banner | UI | Sim — wz-sobre C | P8-04a P4-11c | B-13, C-10, U6, U9 |
| P8-04c | 8 | Setup wizard: Seu agente and O que você quer usar | UI | Sim — wz-agente C, wz-extensoes B | P8-04b | B-13, N-09, U4, U7 |
| P8-04d | 8 | Setup wizard: Conectores e fontes | UI | Sim — wz-conectores D | P8-04c | B-13, G-03 |
| P8-04e | 8 | Setup wizard: Memória, and the failure card | UI | Sim — wz-memoria F, inst-falha C | P8-04c | B-04, B-06, P-09, P-10 |
| P8-04f | 8 | Setup wizard: A máquina, and starting with the system | UI | Sim — wz-maquina B | P8-04a | B-13, N-10, U7 |
| P8-04g | 8 | Setup wizard: Instalar como app, here and on Aparência | UI | Sim — wz-app B | P8-04a | B-03, Q-12 |
| P8-04h | 8 | Setup wizard: Goals e projetos by hand, the tree approved whole | UI | Sim — wz-plan G | P8-04b | B-13, D-04, D-06 |
| P8-04i | 8 | Setup wizard: Goals e projetos described or from a file | UI | Sim — wz-plan G | P8-04h | B-13 |
| P8-04j | 8 | Setup wizard: the demo's engine, a separate throwaway Brain, reached from nowhere | code | — | P8-04a | P-17, A-07 |
| P8-04k | 8 | Setup wizard: Pronto | UI | Sim — wz-pronto B | P8-04d P8-04e P8-04f P8-04g P8-04i P8-04j | B-13, P-20, U9 |
| P8-04l | 8 | Setup wizard: Ver a demo, the card, the way in and the band | UI | Sim — wz-inicio A | P8-04j | P-17, A-07 |
| P8-05 | 8 | Updates and Novidades | UI | Sim — cfg-atualizacao B | P8-03 | B-08, B-15 |
| P8-06 | 8 | Native local extensions (developer mode) | UI | Sim — ext-dev D | P1-06 P8-05 | N-06, B-08 |
| P8-07 | 8 | Health that fixes, support and uninstall | UI | Sim — cfg-saude D, inst-falha C | P8-02 P1-22 | B-07 |
| P8-08 | 8 | [Clean-install CI](checklists/P8-08.md) | code | — | P8-04a | B-06 |
| P8-09 | 8 | OWNER: user 2 acceptance | owner | — | P8-04k P8-04l P8-08 | A-06, L-03 |
| P8-10 | 8 | Report | docs | — | P8-09 | — |
| P8-11 | 8 | [Intel macOS release](checklists/P8-11.md) | code | — | P8-01 P8-02 | B-08 |
| P8-12a | 8 | Signed releases: `release.yml` signs, and `script/release-key` makes the owner's key ([checklist](checklists/P8-12.md)) | code | — | P8-01 P8-05 | B-08, B-18 |
| P8-12 | 8 | First release run ([checklist](checklists/P8-12.md)) | code | — | P8-01 P8-12a | B-08, B-18 |
| P8-13 | 8 | The phone, part 1: the tables — `devices` (a phone, its pairing and when it was taken away) and `events.device_id` ([checklist](checklists/P8-13.md)) | migration | — | P8-03 P4-12 | N-14, C-06 |
| P8-14 | 8 | The phone, part 2: the Core's door, closed — the second loopback port, which answers nothing, and the extension point `phone_way` ([checklist](checklists/P8-14.md); ADR-0035) | code | — | P8-13 | N-14, B-01, N-01, N-02 |
| P8-14b | 8 | The phone, part 2b: the Core's door, open to his phone — the exact address, the list, pairing and the device's session ([checklist](checklists/P8-14.md); ADR-0035) | code | — | P8-14 | N-14, B-01, N-01, N-02 |
| P8-15 | 8 | The phone, part 3: the rule — what it may do, by a word on each command and page, and "Faça no computador" for all else ([checklist](checklists/P8-15.md)) | code | — | P8-14b | N-14, Q-144, D-10, D-11, L-02 |
| P8-15b | 8 | The phone, part 3b: what shows — the controls that are not there, "feito, Desfazer", and its name in History ([checklist](checklists/P8-15.md)) | code | — | P8-15 | N-14, Q-144, P-21, D-07 |
| P8-16 | 8 | The phone, part 4: Configurações › Celular — authorise with a QR, the devices, taking one away ([checklist](checklists/P8-16.md)) | UI | Sim — celular A | P8-15b | N-14, P-01, E-02, L-07 |
| P8-17 | 8 | The phone, part 5: the official extension `tailscale` — its checks, the address on and off, its failures, Funnel refused ([checklist](checklists/P8-17.md)) | UI | Sim — celular A | P8-16 P8-07 | N-14, N-02, N-10, L-07 |
| P8-17b | 8 | The phone, part 5b: the address goes down when Brain stops and up when it starts, and "Abrir o Tailscale" ([checklist](checklists/P8-17.md)) | UI | Sim — celular A | P8-17 | N-14, N-10, L-07 |
| P8-18 | 8 | The phone, part 6: what the phone sees, proven at real widths — pairing, the first page, a refusal, the computer off, access taken away, installing the window ([checklist](checklists/P8-18.md)) | UI | Sim — celular A | P8-16 P8-04g | N-14, E-21, Q-12, L-07 |
| P8-19 | 8 | OWNER: his own phone, through his own Tailscale | owner | — | P8-17 P8-18 | N-14, A-06 |
| P8-20 | 8 | Uninstall takes, or names, all that Brain left outside its folders: the memory server and what it registered in his agents ([checklist](checklists/P8-20.md)) | UI | Sim — cfg-instancia D | P8-07 | N-08, B-07, B-04, B-10, H-01 |
| P8-21 | 8 | Passing from one signing key to another after a release; it goes before the first release, which must know the way ([checklist](checklists/P8-21.md)) | code | — | P8-12a | B-18 |
| P8-22 | 8 | An update brings the login service's own file, and takes it back when the version fails; it goes before the first public release, whose copies would lack it for ever ([checklist](checklists/P8-22.md)) | code | — | P8-05 P8-03b | B-08, B-09, N-10 |
| P8-22b | 8 | Atualização says, before and after the press, what an update does to the login service's file; it goes before the first public release too ([checklist](checklists/P8-22.md)) | code | — | P8-22 | B-08, B-15, N-10 |
| P9-01a | 9 | Import in the app: the folder read and never written, what is in it, and an import bound to what was seen ([checklist](checklists/P9-01.md)) | code | — | P1-20 | C-07, C-08, N-02 |
| P9-01b | 9 | Import in the app: the ways in, the gate, the live job into a Brain with no records, the report ([checklist](checklists/P9-01.md)) | UI | Sim — imp-origem A, imp-relatorio D | P9-01a P8-04a | C-07, C-08, O-04 |
| P9-01c | 9 | Import in the app: into a Brain that has records, and the import again, with the way back ([checklist](checklists/P9-01.md)) | UI | Sim — imp-origem A, imp-relatorio D | P9-01b P6-05c | C-07, C-08 |
| P9-01d | 9 | Import in the app: Brain 2's own numbers for the goals in the report (Q-111 A: on a temporary copy, deleted once the import matches; his yes is given, [checklist](checklists/P9-01.md)) | UI | Sim — imp-relatorio D | P9-01b | C-07 |
| P9-02 | 9 | Settings and secrets ([checklist](checklists/P9-02.md)) | code | — | P9-01b | B-12, M-05 |
| P9-03a | 9 | The switch, part 1: a copy, Brain 2's routines and bridge set aside, the History, and "Voltar para o Brain 2" ([checklist](checklists/P9-03.md)) | UI | Sim — imp-origem A, imp-relatorio D, imp-troca A | P9-02 P5-13 P7-07 P8-13 P8-14 P8-14b P8-15 P8-15b P8-16 P8-17 P8-18 | B-10, C-07, N-08, N-14 |
| P9-03b | 9 | The switch, part 2: the agents (`brain3` → `brain`), Brain 2's own registration kept aside, both ways, and the steps that came later offered to who already switched ([checklist](checklists/P9-03.md)) | UI | Sim — imp-troca A | P9-03a | B-10, C-07 |
| P9-03c | 9 | The switch, part 3: the names — the app, the icon, the command, the installed window and the phone's address ([checklist](checklists/P9-03.md)) | UI | Sim — imp-troca A | P9-03b | B-10, N-10, N-14 |
| P9-03d | 9 | The switch, part 4: memory made again, with the cost preview in full mode, and the drill of the whole, there and back ([checklist](checklists/P9-03.md)) | UI | Sim — imp-troca A | P9-03c | H-02, N-08 |
| P9-04 | 9 | OWNER: user 1 | owner | — | P9-03a P9-03b P9-03c P9-03d | A-06 |
| P9-05 | 9 | Report | docs | — | P9-04 | — |
| P10-01a | 10 | Hardening: the dependency audit, the CSP and Trusted Types review, and rate limits on `/mcp` and `/hooks/recall` ([checklist](checklists/P10-01.md)) | code | — | P9-03d | M-06 |
| P10-01b | 10 | Hardening: the importer, the natural-date parser and the agent-text renderer under generated input ([checklist](checklists/P10-01.md)) | code | — | P9-03d | M-06 |
| P10-02a | 10 | Accessibility: every page and dialog reviewed against WCAG 2.2 AA in both themes, with the report and the fixes ([checklist](checklists/P10-02.md)) | code | — | P9-03d | E-01, E-19 |
| P10-02b | 10 | Accessibility: the daily loop driven by the keyboard alone and by the mouse alone, and what that shows ([checklist](checklists/P10-02.md)) | code | — | P10-02a | E-01, E-19 |
| P10-02c | 10 | Accessibility: a switch in Atalhos for the keys of one letter ([checklist](checklists/P10-02.md), part c) | code | — | P10-02a | E-05, E-19 |
| P10-02d | 10 | Accessibility: the edge of fields and boxes at 3:1 in both themes ([checklist](checklists/P10-02.md), part d) | UI | `campos` B (P-22) | P10-02a | E-19, U1, P-22 |
| P10-03 | 10 | User guide ([checklist](checklists/P10-03.md)) | docs | — | P9-03d | L-07, U5 |
| P10-04a | 10 | Performance at scale, on generated data: Brain measured at 1,000, 5,000 and 20,000 tasks, and what grew with the total fixed ([checklist](checklists/P10-04.md)) | code | — | P9-03d | E-19 |
| P10-04b | 10 | Performance at scale, at the owner's own counts, with the same command ([checklist](checklists/P10-04.md)) | code | — | P9-04 P10-04a | E-19 |
| P10-05 | 10 | OWNER: retire Brain 2 locally | owner | — | P9-04 | A-04, A-05 |
| P10-06 | 10 | Final report | docs | — | P0-08 P0-09 P1-17 P1-21 P3-12d P3-16 P4-15 P5-11 P5-13 P5-13b P7-04b P7-07b P6-09 P8-06 P8-07 P8-10 P8-19 P10-01a P10-01b P10-02a P10-02b P10-02c P10-02d P10-03 P10-04a P10-04b P10-05 | M-07 |

## Reconciliation with the Forgejo issues (2026-12-19)

The rows above were moved from the Forgejo issues of `apps/brain` (their `plan-task` and `plan-depends` markers) and
the phase files, and checked against the `Task:` trailers on `main`. Where an issue's state and the trailers disagreed,
the table reads as below. The issues stay as they are; none is closed or edited by this move.

| Id | Issue | Issue state | Trailer on `main` | How the table reads it |
|---|---|---|---|---|
| P4-07 | #71 | open | yes (part A, `2f76dd2d`) | done as part A; part B is the row P4-07b |
| P4-08 | #72 | open | yes (parts a–c) | done as parts a–c; part d is the row P4-08d |
| P4-09 | #73 | open | yes (part A, `7a7b6e30`) | done as part A; part B is the row P4-09b, after P4-07b's fetch |
| P5-07 | #86 | open | yes (part A, `e1ef6d7e`; B1 `1027d556`; B2 `11c72524`) | done as parts A, B1 and B2; the rows P5-07b and P5-07c carry the screens, both on `main` |
| P5-08 | #87 | open | yes (parts 1 and 2) | done: what is left is the owner's real-machine checks, and the server probe is a precondition of the PR that fills the decider's lock (phase 5, P5-08 part 2) |
| P6-07 | #97 | closed | no | dropped by P-07; the row is struck and not read |
| P0-01 … P0-06 | none | — | yes | done; they predate the issues |
| P8-11, P8-12 | none | — | no | open; added to the phase file after the issues were opened. P8-12 asks the owner for the signing key (B-18) |
