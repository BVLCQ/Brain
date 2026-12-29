# Phase 3 report — The app, writing (and the command layer)

Date: 2026-12-28 · Task: P3-16 · Plan: [`phases/phase-3-app-write.md`](../plan/phases/phase-3-app-write.md) · Checklists:
[`../plan/checklists/`](../plan/checklists/)

Each task's commits on `main` carry its `Task:` trailer; the table names them. Phases 4 to 9 were built beside this one, so the numbers
of §4 are of the app as it is today, and not only of this phase's commands.

## 1. Verdict

**Phase 3 is done once this PR merges, with one of Brain 2's forms still missing.** The owner's day runs in the browser: every write on
the daily pages has its form, its gate, its key and its Desfazer, and is a command an agent can call. The exit criteria hold (§3). What
is left has a row: ten writes of Configurações that are not commands (P3-16b), the edit of a quick note (P3-16c), and three places where
what Brain says of Desfazer is not what Desfazer does (P3-16d).

The parity pass and its review found seven faults an owner would have met, all fixed here (§5). The worst: undoing the close of a task he was doing gave
it back as "A fazer", so the undo lost what it promised to keep.

## 2. What shipped

| Task | What | Commits |
|---|---|---|
| P3-01 | The command catalog, the JSON face, the error codes | `b6a73ae4` |
| P3-02 | Commands of extensions, in the same catalog | `1d292a0a` |
| P3-03 | Forms drawn from a command's declared params | `e5a8db34` |
| P3-04 | The gates in the browser, each yes on exactly what was shown | `e5cb24fa`, `4eb48024` |
| P3-05 | Undo: the toast, ⌘Z, the drawer | `16636e9f` |
| P3-06 | Live jobs: a run, its steps and its card | `e3a68e02`, `f27e78c6` |
| P3-07 | Tarefas | `4f90d059`, `14bbf1d1` |
| P3-08 | Revisão | `513882a3` |
| P3-09 | Planejamento | `b8f5e039` |
| P3-10 | Decisões, Conquistas, Pessoas and the agents' notes | `6f1487b7`, `2077bd31`, `ebaf69ad` |
| P3-11a, b, c | Portfólio: processes, opportunities, document links | `edc16fef`, `192b1ce6`, `aca8a3d7` |
| P3-12, b, c | Documentos: the drop zone, the quick note, the move | `31d31073`, `79942e58`, `50b39aa3`, `3724a8f8`, `6896509e`, `4f52b6cd` |
| P3-13 | Configurações | `941baa77`, `7dc9e9d0`, `97818326`, `d6b0f35e`, `e43c440d` |
| P3-14 | Configurações › Extensões (installed) | `5c401506`, `b7da5daa` |
| P3-15 | "O que o agente fez sozinho" and the whole drawer | `e4d18c1f` |
| P3-16 | The parity suites and this report | this PR |

## 3. Exit criteria

From the phase file: "the owner does a full day on the demo in Brain 3 without Brain 2's panel or TUI. Catalog parity, the presence table
and the keyboard tests are green."

| Criterion | Status | Evidence |
|---|---|---|
| A full day on the demo | **met** | §8, each recipe done in a real browser on 2026-12-28, by keyboard where it has a key |
| Catalog parity | **met** | `catalog_parity_test`: every command served, the Core's and every official extension's, has its route, control, JSON answer and undo |
| Presence table | **met** | `presence_words_test`, `gates_test`, `one_press_pages_test`, `his_yes_matrix_test`: who may do what, reads included |
| Every inverse, there and back | **met** | `undo_round_trip_test`, new here |
| Keys equal to controls | **met** | `keyboard_test` in the browser, `keys_equal_controls_test` on the markup of every page and every form |

## 4. Measurements

Counted on 2026-12-28 with P7-03a (the hard rules of extensions) and P6-06a (the folders on Drive) in; the times are from before them.

| What | Measured |
|---|---|
| Commands of the Core | 126 |
| Commands served with the demo's extensions on | 145: 66 owner acts, 54 facts, 23 reads, 1 autonomous, 1 door |
| Acts a record can have, and those with an undo | 175 and 128; of the other 47, 28 say why they have none and 19 are facts that need none (`run_failed`, `source_read`, `profile_proposed`…) |
| Writes of the owner's pages that are not commands yet | 10 |
| Controls that act or open a form, with neither a key nor a reason | 0; links that only go to another page are not counted |

How long the suites take, one worker, on a laptop with other work running:

| Suite | Runs, assertions | Time |
|---|---|---|
| `catalog_parity_test` | 14, 1,686 | 9 s |
| `undo_round_trip_test` | 1, 50 | 8 s |
| `keys_equal_controls_test` | 3, 177 | 4 s |
| `keyboard_test`, whole | 48, 11,454 | 150 s; pressing every key added no time that shows (33 s before and 30 s after, for the three sweeps it is in) |

The pages, on the demo (13 tasks), with `test/performance/home_benchmark.rb`: 30 requests after 5 to warm up, development mode, the
machine at a load of 12. Read them as orders of magnitude, as in the Phase 2 report.

| Page | Median | p95 | Queries |
|---|---|---|---|
| Início | 48 ms | 62 ms | 84 |
| Tarefas | 41 ms | 50 ms | 29 |
| Revisão | 41 ms | 73 ms | 24 |
| Planejamento | 54 ms | 72 ms | 76 |

Início was 37–38 ms with 79 queries at the end of Phase 2, and is still inside its targets (p95 ≤ 100 ms, ≤ 90 queries).

## 5. What the parity pass found

| Fault | What it did | State |
|---|---|---|
| Undoing a close, a drop or a merge | a task "Fazendo" or "Aguardando" came back as "A fazer" | fixed |
| A form opened by its key | the focus was on the ✕: what he typed went nowhere, and ↵ threw the form away | fixed |
| Enviar on Documentos' drop zone | no key and no name, so no sweep counted it | fixed: ⌘↵ sends, and the list says so |
| Undoing half of a merge | after a merge, the drawer also offered Desfazer on the line "Descartou" of the duplicate. Pressed there, the duplicate came back alone: the task that stayed kept its date, people and note, and the merge's own Desfazer refused | fixed: only the merge's line offers it, and a drop he makes later keeps its own. A pair an older Brain left so comes back with Desfazer on "Desfez: descartou …", then on the merge's line |
| Undoing a merge after Reabrir | Reabrir on the duplicate, taken back, and then the merge's Desfazer: a task "Fazendo" came back as "A fazer" | fixed, also when he dropped the duplicate again in between and took each line back, the newest first |
| Undoing the first of two merges of one task | A merged into B, reopened, then merged into C: Desfazer on B's line undid C's merge, and B kept what it got | fixed: it is refused and nothing changes |
| Undoing a close that unblocked another task | the other one kept the note "desbloqueada (TASK-… fechada)" while it was blocked again | fixed: the note goes with the close |
| ↵ twice, or held, on Concluir | this PR's own: once the form opened on its first field, the second ↵ closed the task with nothing said | fixed: in a dialog's field, ↵ submits only after another key, a press or some text |
| Reabrir on a unified duplicate | the task that stayed keeps what the merge gave it, and the merge's line still offers a Desfazer, which refuses without saying why. Desfazer on "Reabriu …" and then on the merge's line took both back (clicked on the demo). Merged into a third task after that Reabrir, the first merge could not be undone any more, not even once the second was | fixed in P3-16d |
| Two merges in a chain | A merged into B, then B into C, with the second undone, leaves the first impossible to undo ("o registro mudou depois disso") | fixed in P3-16d |
| Three commands say "irreversible" and offer Desfazer | on `questions.resume`, `memory.update` and `memory.rebuild` the toast cancels the queued run, which the catalog does not say | fixed in P3-16d |

The suites themselves had holes: two official extensions were in no parity check, no read was asked of any presence but the owner, and a
refusal for the wrong reason passed as the right one. The [checklist](../plan/checklists/P3-16.md) lists each one.

## 6. Brain 2's forms

Brain 2 had 65 forms ([`E-forms-map.md`](../reference/v2/E-forms-map.md)). Nine have no form here:

| Form | Why |
|---|---|
| `outbox.draft`, `outbox.approve`, `outbox.cancel` | dropped by J-02: Slack messages, never used |
| `feedback.new`, `feedback.withdraw`, `feedback.retract` | dropped by P-07: no feedback screen or door |
| `publish.request`, `publish.approve` | out of the plan by N-11: they come with the team hub's extension |
| `note.edit` | **missing**, though spec/04 §9 says it has a web page: P3-16c |

Two more changed shape and no ruling names them, so the final report's map has to: `agent.arg` (words added to an agent's skill; today he
asks in Perguntar ao Brain) and `open.set` (which program opens a file; today there is the reader and "Mostrar na pasta"). The other 54 are
there, some under another name (`area.*` and `watch.*` are `settings.area_*` and `settings.source_*`).

## 7. Open items and what is not proven

- P3-16b, P3-16c and P3-16d (the three open faults of §5).
- **The walk proves the states its samples start from.** A task that ends in it is "Fazendo" and blocks another; an undo that only goes
  wrong from some other state would pass. `test/models/task/` holds more of them.
- **The half-undone pair of an older Brain** was put right in a test, not by clicking: Desfazer makes none any more.
- **Extension commands over MCP.** The MCP suite runs every Core command's example and compares it with the JSON face. An extension's
  commands go through the same dispatcher, and are not run there one by one.
- **Eleven acts are undone in their own tests, not in the walk**: an export's, an extension record's, a connected agent's, a focus block's.
  `UndoRoundTripTest::ELSEWHERE` names each file.
- **No agent took part.** The recipes play it, with a token or a console line. The runs with real agents are Phase 4's.
- **The keys were pressed in Chromium**, on macOS and in CI's Linux image. No other browser, and no Windows.
- The volumes of the Phase 2 report (1,000 tasks) were not measured again.

## 8. Try it: the daily loop

In a checkout, on the bakery demo, never on your own data. Run `bin/rails demo:reset` **before** the server starts, because it replaces
the database file; then `bin/dev`, and open `http://127.0.0.1:3000/dev/session`. Hold Shift on any page to see its keys.

1. **Note a task.** `2`, `n`, type "Comprar farinha de centeio", ⌘↵. The task's page opens, and the toast has Desfazer.
2. **Finish one, and change your mind.** Open `/tarefas/TASK-0011`, which is "Fazendo". `d`, say how it went, ⌘↵. Then ⌘Z: it is
   "Fazendo" again.
3. **Set a date in words.** Open `/tarefas/TASK-0003`, `t`, type "sex", ⌘↵.
4. **Clear Revisão.** `3`, then `a`. The first proposal is accepted at once. `a` on the next, which closes a task, opens the confirmation
   with what will change, and `a` accepts it.
5. **Answer a question.** On Revisão, Responder on `ASK-0001`, then `a` for the first answer.
6. **Say how a project is going.** `4`, `g`, "45", ⌘↵. The declared number stands beside the calculated one. ⌘Z takes it back.
7. **Record a decision and a win.** `n` on Decisões, and `n` on Conquistas; a title and ⌘↵ are enough.
8. **Bring in a document.** `6`, `n` for a quick note. For a file, type its path in "Trazer do computador" and press ⌘↵: it is copied, and the
   original stays where it was.
9. **See what happened.** `` ` `` opens Atividade: each line of the day, with its Desfazer, or why it has none.
10. **See what the agent did alone.** Play the agent with this line, then open `/atividade/hoje`: the task it closed, on what evidence, and
    Desfazer.

    ```bash
    bin/rails runner 'Current.set(presence: "agent", actor_name: "claude-code") { Evidence.recording({ kind: "meeting_happened", original: "SRC-0004" }, prov: "doc", source: "SRC-0004") { |signal| Task.find_by_code!("TASK-0008").close(how: "revisado na reunião de números", outcome: "reforma da galeria fechada em 25 mil", evidence: signal, documents: %w[ SRC-0004 ], prov: "doc", source: "SRC-0004") } }'
    ```
11. **See an agent stopped at the gate.** On Configurações › Agentes, create a token with Retransmitir and Escrita, and put it in `TOKEN`. The
    first call answers `gate_required`, because nothing proves the task is done. The second carries your words, and closes it.

    ```bash
    api() { curl -s -X POST -H "Authorization: Bearer $TOKEN" -H "Accept: application/json" -H "Content-Type: application/json" -d "$2" "http://127.0.0.1:3000$1"; }
    api /tarefas/TASK-0003/conclusao '{"how":"entregue","prov":"observado","source":"SRC-0001"}'
    api /tarefas/TASK-0003/conclusao '{"how":"entregue","prov":"observado","source":"SRC-0001","quote":"pode fechar a bancada"}'
    ```
12. **The suites.** `PARALLEL_WORKERS=1 bin/rails test test/integration/catalog_parity_test.rb test/integration/undo_round_trip_test.rb
    test/integration/keys_equal_controls_test.rb test/static/presence_words_test.rb`, then the same with `test/system/keyboard_test.rb`.

## 9. Evidence

Each task's evidence is on its PR. This one's is `test/evidence/P3-16.json`: a form that opens on its first field.

## 10. Jira summary (to paste)

> **Fase 3 — O app, escrevendo: concluída.** O dia inteiro cabe no navegador: criar, concluir e adiar tarefas, limpar a Revisão, responder
> perguntas, declarar progresso, registrar decisões e conquistas, trazer documentos e cuidar do portfólio e das configurações. Cada ação tem
> botão, tecla e Desfazer, e é também um comando que um agente pode chamar, com as mesmas regras: 126 no Brain e mais os das extensões. A
> passada de paridade fez e desfez cada ação e comparou o banco inteiro; achou e corrigiu sete defeitos, entre eles o Desfazer que devolvia
> uma tarefa "Fazendo" como "A fazer". Pendências, cada uma com sua linha no plano: dez ações de Configurações que ainda não são comandos, a
> edição de uma nota rápida e três lugares em que o que o Brain diz do Desfazer não bate com o que ele faz.
