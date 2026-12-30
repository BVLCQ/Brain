# Phase 5 report — Memory

Date: 2026-12-29 · Task: P5-11 · Plan: [`phases/phase-5-memory.md`](../plan/phases/phase-5-memory.md) · Checklists:
[`../plan/checklists/`](../plan/checklists/)

"Run here" means run for this report, on 2026-12-29, on commit `eff143db`, on a Mac with an M4 Pro, 24 GB and macOS 27.3. No memory
server was asked anything for it: the tests answer from recordings and fakes.

## 1. Verdict

**Phase 5 is built, and its exit is met in part.** Brain installs, feeds, asks, updates and repairs its memory from the app, and what
leaves the machine in each mode is held by tests. Two things keep the exit open:

- **Nobody has seen the install run on a clean machine.** It passes on a fake computer, and its pieces were measured one by one.
- **Recall says "Não consta" to 4 of 12 questions that nothing answers.** To the other 8 it cites a real document that does not answer.
  Where there is an answer, the right document comes first, 13 of 13.

This check also found two parts of full mode that are not there (§7): the switch of the mental models, which nothing in the app can
turn on, and the drawing of facts, which the screen announces and the bank is told not to do.

## 2. What shipped

| Task | What | Commits |
|---|---|---|
| P5-01 | Memory installs, starts, checks and repairs itself, each step on screen | `51237692` |
| P5-02 | The client that talks to Hindsight | `b1de90eb` |
| P5-03 | Two banks, memory and reference documents, fed one way from Brain; nothing unchanged is sent twice | `c5cbe236`, `58d71d1e`, `563f7f87` |
| P5-04 | The modes (none, embed, full), a provider for each part, and the consent | `b96de1a6`, `7b13094b` |
| P5-05 | Recall from the records and both banks, and Perguntar ao Brain as a conversation | `7406e366`, `31992bd5`, `0b61989c`, `649b65a7` |
| P5-06 | The hook that gives Claude Code what Brain remembers | `8c8a1f78` |
| P5-07, b, c | Refletir, the mental models, and "Leitura atual" on a person's and a project's page | `1ef709ec`, `04e4059b`, `361339f5`, `e1ef6d7e`, `1027d556`, `11c72524` |
| P5-08 | The decider of duplicate tasks: hosted, or local on Apple Silicon (local is refused today, §7) | `769b3a7a`, `a21a937a`, `f26643ff` |
| P5-09, b | The month's cost, by operation | `f718f967`, `de6aa0f5`, `f9e22b9a` |
| P5-10a, b, c, f | The Memória screen, its writes as commands, and the local decider's stop | `d1f258fd`, `1b3b9075`, `1da857c3`, `7d67e74d`, `2a9821c0`, `a1abca3b`, `3ab699ac`, `8fdf17eb`, `e870686b`, `2c83e7e7`, `eac323c2`, `18b0e001`, `69a5c579` |
| P5-10e, g, h | Atualizar: a copy first, the new version, and the way back | `f6fbe0c9`, `b76c9650`, `de6e0f62`, `6919fc8b`, `b4c91a79`, `624e2503` |
| P5-10d, i, j | The recall eval, its live recording, and "Não consta" when only the reference bank has something | `4ad22683`, `864a576b`, `44682427`, `9bf64bd8`, `382f84a5` |

Filed bugs of the memory, fixed after: only Atualizar changes the server's version (`80a44761`), a server too old to start has a way out
(`a371abe7`), age no longer beats closeness (`e33aeb5a`), and a question about one thing is not answered with another (`2b49c1b8`).
P5-12 (Intel Macs, `c43ef1bd`) is left to the final report, as its row says.

## 3. Exit criteria

| Criterion | Status | Evidence |
|---|---|---|
| On a clean machine, local memory chosen in the wizard gets to "pronta" with no terminal | **not proven** | On fakes only: `test/system/setup_memory_test.rb` goes from the mode to "A memória está pronta" by the keyboard, and `test/models/memory/runtime_test.rb` installs on a clean Mac and on Linux. Both run here, green. The wizard's step is P8-04e (`87101aed`). The real run is apps/brain issue 295 |
| Recall gives labelled, cited results | **met** | `test/integration/memory_eval_test.rb`, run here: 13 of 13 right first. On the demo each answer of §8 carried its label and its code |
| "Não consta" when nothing grounds an answer | **met in part** | The same eval: 4 of 12 with the banks on, 11 of 11 on the records alone |
| The privacy suite passes per memory mode | **met** | `test/privacy/memory_modes_test.rb`, 8 tests over none, embed, full and the decider, run here, green. It proves what Brain lets out; the container's own calls are not watched |
| The eval is green (the roadmap's word) | **met** | 13 runs, 128 assertions, 0 failures. Green pins today's 4 of 12: it does not mean 12 |

## 4. Versions

Read from the files that pin them. "Seen live" is the day a real one answered.

| Piece | Version | Pinned in | Seen live |
|---|---|---|---|
| Hindsight | 1.3.0, image `1.3.0-slim`, `sha256:d311bdee313f4be08d7f33ab7070ace35ebdec27985a6678acfc6ad186515b44` | `config/brain/hindsight/compose.yaml:18` | 2026-12-01, 12-22, 12-25 and 12-28 |
| LM Studio's runtime (`llmster`) | 0.1.2-1; its install script by SHA-256 `507ba9ae…8ad68b7` | `app/models/memory/runtime/installer.rb:31`; the version is in [`hindsight.md`](hindsight.md) §4 | 2026-12-01, in a container |
| Embedding model | `text-embedding-bge-m3`, by name only: no revision or checksum | `app/models/memory/runtime/lm_studio.rb:9` | 2026-12-28 |
| Reranker | none by default: Hindsight's own `rrf`, which merges its rankings with no model | `config/brain/hindsight/compose.yaml:54` | 2026-12-28 |
| OrbStack (Mac) | 2.2.5, by address and exact size | `app/models/memory/runtime/installer.rb:26` | the copy already on this Mac, 2026-12-01 |
| Docker Engine (Linux, WSL2) | not pinned; its install script is, by SHA-256 `c9e2607b…90e4` | `app/models/memory/runtime/installer.rb:29` | not recorded |
| Local decider | `hs-decide-1-flash` at `75ac8fbc…`; its packages are **not pinned** | `app/models/memory/runtime/mlx.rb:29`, `config/brain/decider/requirements.lock` | never |

## 5. Recall on the eval

25 questions, in three languages, over nine bakery documents and one playbook. The answers were recorded on 2026-12-28 from Hindsight
1.3.0 with `bge-m3` ([ADR-0013](../adr/0013-the-readings-of-routed-recall.md), amendment). Run here, once, against those recordings:

| Asked | Right document first | "Não consta" | Wrong documents cited |
|---|---|---|---|
| 13 questions with an answer in the banks | **13 of 13** (MRR 1.000) | — | 31, beside the right ones |
| 12 that nothing answers | — | **4 of 12** | 25 |
| 29 about the records, no memory bank | 18 of 18 | 11 of 11 | 0 |

- One more records question is a known gap, out of the score (`test/fixtures/files/memory_gold.yml:182`): "como andam os acordos com
  produtores?" names the goal before the project.
- **Why only 4.** The right documents score from 0.411 to 0.648, and the nearest one to a question nothing answers up to 0.450. They overlap,
  so no cut tells them apart. It stays at 0.40; at 0.45 all 12 would get silence, and 3 of the 13 right answers would be lost (ADR-0013 item 1).
- P5-10j took "Não consta" from 0 to 4 and those wrong citations from 29 to 25 ([checklist](../plan/checklists/P5-10.md)).
- **What it does not show:** a change in Hindsight or in the model, which only a new recording shows; and a bank of hundreds of documents.

## 6. How long the install takes

**The whole install was never timed.** What is recorded, all from [`hindsight.md`](hindsight.md), on 2026-12-01:

| Piece | Time | Where |
|---|---|---|
| LM Studio's runtime, installed | 38 s (42 s with its system packages), 3.5 GB on disk | a clean `ubuntu:24.04` arm64 container (§4) |
| Hindsight's first start, empty database, to healthy | 7.16 to 8.53 s | the spike's development Mac (§2) |
| One recall | 19.9 to 37.8 ms | the same (§3) |
| OrbStack downloaded and started | not measured; expected 60 to 120 s | an estimate (§1): the Mac already had it |
| Docker Engine on Ubuntu 24.04 | about 45 to 90 s, not said whether timed or estimated | §1 |
| Hindsight's image (537.7 MB, arm64) and `bge-m3` (634.55 MB) downloaded; anything on Windows with WSL2 | not measured | — |

## 7. Open items and what is not proven

**Found by this check:** the first two are task P5-13, on the plan since this report; the third is in apps/brain issue 421.

- **The mental models cannot be turned on.** `MemorySetup#configure` takes `mental_models:`
  (`app/models/memory_setup/configurable.rb:45`) and only tests pass it: no screen, command or tool does. So the sync and the refresh always
  refuse, and "Leitura atual" has no page to show.
- **Full mode draws no facts.** The bank is always made with `chunks` and no observations
  (`extensions/hindsight/app/models/hindsight/provider.rb:461`), as in embed, and `chunks` calls no LLM ([`hindsight.md`](hindsight.md) §3). spec/05 §2 promises extraction and consolidation, the screen
  says the text goes out "para extrair fatos, consolidar e refletir" (`config/locales/pt-BR.yml:779`), and the rebuild's preview prices it.
  Open since P5-03.
- **A parked task gets "Não consta".** On the demo, "quando vence o contrato de aluguel?" says that no record answers, and `TASK-0012` has that
  date. The records' part of recall skips what is parked (`app/models/memory/record_leg.rb:147`): right for a list of what is late,
  wrong for the one thing he named.

**Not proven:**

- **Clean machines** (apps/brain issue 295): the install on a clean Mac, Ubuntu and WSL2, its password prompts, whether the pinned scripts
  still match, and the 2 s limit of each bank on a live server (1 s for the hook).
- **Full mode was never run on a real server.** Refletir and the mental models follow the shapes of Hindsight 1.2.0 (ADR-0022 item 4), and the
  cost meter never read a real call.
- **The decider never ran for real.** The local one is refused until its packages are pinned; the hosted one was tested on made-up answers.
- **The hook with a real Claude Code.** Hermes, Codex and Cursor have no hook, and no row for one.
- **Questions of state still misread**: apps/brain issue 421.
- **What P5-10j's rule loses.** The next recording needs `bge-m3` loaded in LM Studio by the owner, and should ask what only the
  playbook answers, for a document nobody has, and for one with an old and a new version.

**Brain 2's parity.** The checklists of P5-05 and P5-06 say that the cases of `test_route.py`, `test_recall_temporal.py` and
`test_recall_hook_perms.py` are ported, and the tests that carry them name them; they were not compared again here. For the other memory files of [`B-test-files.md`](../reference/v2/B-test-files.md) no list goes case by case, so their
parity is not counted. Different on purpose: the cut (0.40, was 0.62), what age weighs, when the reference bank is asked, no
`memory supersede` command (ADR-0013). Not here yet: LLMs by subscription (`app/models/memory_setup/catalog.rb:6`).

## 8. Try it

In a checkout, on the bakery demo, never on your own data: `bin/rails demo:reset`, then `bin/dev`, and open
`http://127.0.0.1:3000/dev/session`.

**With no memory server.** The demo has the Hindsight extension off, so the records answer alone. The questions were asked of the demo for
this report, through the app's own addresses and not by clicking.

1. **Ask what is late.** ⌘K, "Perguntar ao Brain", "o que está atrasado?", ⌘↵: `TASK-0008`, with its label, date and owner. "quando vence
   o fechamento mensal?" gives `TASK-0005`.
2. **Ask what nobody wrote down.** "qual é a senha do wifi?": "Não consta".
3. **See the choices.** Configurações › Memória: the modes, what each sends out and to whom, and Testar a recuperação.
4. **Run the eval.** `bin/rails test test/integration/memory_eval_test.rb` prints the numbers of §5.

**With a memory server.** Not tried for this report. It needs OrbStack or Docker running and `bge-m3` loaded in LM Studio by you.

5. `bin/memory-dev` starts a development Hindsight, apart from the installed one, and prints its port.
6. Turn Hindsight on in Configurações › Extensões, sync in Configurações › Memória, and ask again: the banks now answer beside the records.
7. `bin/rails memory:eval` asks the 25 questions live, and empties the development server it asks. `bin/memory-dev down` removes the container.

## 9. Evidence

Each screen's evidence is on its task's PR, from the scenarios in `test/evidence/` (`p5-05-ask`, `P5-07b`, `P5-07c`, `P5-09`, `P5-10a`,
`P5-10b`, `P5-10h`, `P5-10j`, and `P8-04e` for the wizard). Run here: the eval (13 runs, 128 assertions); privacy, runtime, hook, recall and
Hindsight's own tests (139 runs, 1,971 assertions); four tests of the wizard's step in a browser (4 runs, 153 assertions). No failures.

## 10. Jira summary (to paste)

> **Fase 5 — Memória: construída, com a saída cumprida em parte.** O Brain instala, liga, alimenta, atualiza e conserta a própria memória pelo
> app, e cada resposta traz a fonte. Na avaliação gravada, o documento certo vem primeiro em 13 de 13 perguntas. Quando nada responde, o Brain
> diz "Não consta" em 4 de 12; nas outras 8 cita um documento que não responde. Falta provar a instalação numa máquina limpa e o modo completo
> num servidor real. Pendências achadas agora: nada no app liga os modelos mentais, o modo completo ainda não extrai fatos, e uma tarefa
> estacionada recebe "Não consta".
