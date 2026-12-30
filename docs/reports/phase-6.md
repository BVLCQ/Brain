# Phase 6 report — Doors

Date: 2026-12-29 · Task: P6-09 · Plan: [`phases/phase-6-doors.md`](../plan/phases/phase-6-doors.md) · Checklists:
[`../plan/checklists/`](../plan/checklists/)

"Run here" means run for this report, on 2026-12-29, on commit `fe322f90`. No agent, no Google connector and no memory server was asked
anything for it.

## 1. Verdict

**The manual run on your real Google account has not been done, so phase 6 is built but its exit is not met.** No door of this Brain has ever
written to a real Google account: every proof below is against a fake agent and a fake Drive, Docs and calendar. §2 is the list of runs to make.

What stands: every act your agent carries goes from its button to the exact payload you read, is in the register before the agent starts, and has a
Desfazer or says why it has none. By your rulings two have no gate each time: a rename (J-08) and the folders under one yes that stays (J-05). On 2026-12-12 throwaway probes, not Brain's own runner, showed that Claude Code's connector can do most of
what is asked of it ([`google-connector.md`](google-connector.md) §1). Two things are known to be in doubt:

- **The one-pager's tables.** Google's guide says a table and its cells cannot go in one request, and Brain sends them in one
  ([ADR-0034](../adr/0034-the-readings-of-the-one-pagers.md), Consequences). That is run 5.
- **What goes with nobody present.** Auto-sync's rounds cannot see the connector until P4-13i, which is yours (`app/models/doors/agent_run.rb:15`).
  So "Deixar o Auto-sync criar" (Pastas no Drive) and the removal of closed tasks' blocks do nothing today. That is run 14.

## 2. The runs to make on your real account

**Where.** Runs 1 and 15 are in the Brain you installed, once it is of this version (3.0.0 has neither). The others are in a development checkout with the demo, prepared as steps 2 and 9 of
[P4-13i](../plan/checklists/P4-13.md) say (three files change, none is committed), so only the bakery's data goes to Google. In your Drive, make
an empty folder, "Teste do Brain", shared with nobody. In Extensões, turn on Google, Foco and Pastas no Drive.

**The consents, once.** Turning on is a yes to the declaration of that day, and Brain asks again ("Autorizar de novo", in Portas) when it changes. The
only released version, 3.0.0 (`CHANGELOG.md`), has none of these doors. If you used a `main` since, a yes from before these dates is void:
**Docs** 2026-12-26 (`4f0b8344`), **Foco na agenda** 2026-12-27 (`799eff8f`), **Pastas de oportunidade** 2026-12-29 (`fe322f90`; "Deixar o Auto-sync criar" ends with
it). **Backup** asks again if its folder changes. P6-10 changed what Docs and Foco say of themselves, not what they declare, so
neither asks again. It took the switches Agenda and Drive out: a yes given to one opens nothing.

**If a run fails**, stop there and write down: its number, the code and the sentence of "Ver a execução", what the door's Registro in Portas says, and
what Google shows. No titles, ids or text of yours. Except where the table says so, what you see in Brain is what your agent told it: open Google too.

| # | Run, and what it proves | Press | You should see | Undo or clean up |
|---|---|---|---|---|
| 1 | **The check**: a run of Brain's sees your connector | Conexões › Google › Sondar as ferramentas | the list of Calendar, Drive and Docs tools. If it says it saw none, stop: no other agent run can work | nothing: it asks for a list and hands over no tool |
| 2 | **Backup to a synced folder**, with no agent | Backup › Onde e quando: a folder inside Google Drive for desktop; Fazer backup agora | "Hoje" and one copy in the list; the same folder on drive.google.com, once synced | put the old folder back; delete the copy in Drive |
| 3 | **Export to a synced folder**: the shared link must follow the new version (J-09) | goal's Exportar: that folder, Exportar. Share the HTML's link, change the goal, export again, open the link | the new version. If it opens the old one, J-09 does not hold there (ADR-0029 item 8) | Desfazer; delete the files. **Irreversible:** what somebody opened |
| 4 | **A folder**: the first write, and the trash | Pastas no Drive › Escolher a pasta: the test folder's link. OPP-0004: Criar a pasta, Desfazer, Criar a pasta | one empty folder "OPP-0004: …"; gone to the trash; then one again, never two | Desfazer, after the one-pager's |
| 5 | **A one-pager**: the tables, in one request | OPP-0004: Escrever o one-pager, three lines of Detalhamento | a Doc with two filled tables, each text in its own cell, and the Detalhamento below. If Google refuses, the Doc stays empty and Brain says so | Desfazer, while nobody changed it |
| 6 | **The Resumo in step** | change OPP-0004's Problema in Oportunidades; Atualizar o Resumo. Then edit "Sugestão" in the Doc and Conferir o Resumo | the first line changes and nothing else does; the second is said to be yours, and Deixar como está quiets it | **Irreversible:** the old text; Brain has no Desfazer for it |
| 7 | **A suggestion** stays a suggestion | Deixar uma sugestão; refuse it in the Doc; Conferir as sugestões | it appears under your name, as a suggestion at the end; then "foi recusada" | **No Desfazer:** accept or refuse it in the Doc |
| 8 | **The rows it lacks**: a row put in a table that is there | OPP-0001: with `row("evolucao", …)` taken out of `extensions/opportunity_drive/app/models/opportunity_drive/summary.rb:14`, Criar a pasta and Escrever o one-pager. When it is written, put the line back, and Acrescentar ao Resumo | "Evolução da solução" between "Sugestão" and "Ganho esperado", the rest as it was | **No Desfazer** for the row; Desfazer of the one-pager takes it all |
| 9 | **A copy in Fontes** | Ligar `SRC-0002` to OPP-0004 as fonte; Copiar para Fontes; Desfazer; copy again | the whole text, as a text file, in the subfolder Fontes; then in the trash; then back | Desfazer; trash the subfolder Fontes yourself, or the folder's Desfazer refuses |
| 10 | **The new name** | rename OPP-0004; Mudar o nome; Desfazer o nome. Then rename the folder in Drive, keeping its code, Mudar o nome again, and Trocar pelo nome do Brain once Brain shows yours | both names change, and come back; yours stays until your yes to it | Desfazer o nome |
| 11 | **An export sent as a Doc** | GOAL-1 › Exportar, with Google Drive and the folder's link; Enviar ao Drive. Then each time Exportar again first, or there is no Enviar ao Drive: with the goal changed; with the Doc edited by you; with the Doc in the trash | one Doc; the same link with the new text; then twice nothing written, and why. Look at how Markdown's signs show | **Irreversible:** what was read. Brain never trashes this Doc: you do. After "sumiu", one more send makes a new Doc |
| 12 | **Foco**: blocks written, moved and removed | Planejar semana; Pôr na agenda; Ajustar one block and Atualizar a agenda; Tirar da agenda | private events in your **main** calendar, at the right hours, with `brain:FOCUS-…` in the description; the moved one once, at the new hour; none at the end | Tirar da agenda. A block that has begun stays: delete it yourself |
| 13 | **Closing a folder** | OPP-0002, with a folder, Entregue: Fechar a pasta, Desfazer o fechamento. OPP-0006, with a folder and a file of yours in it, Descartada: Ver o que há dentro, Pôr na lixeira; restore it in Drive; Já restaurei: conferir | "[Done]" put and taken off; the list names your file; the folder goes, and is known again | **Only you** can restore from the trash, for 30 days |
| 14 | **With nobody present**: a closed task's block, and "Deixar o Auto-sync criar" | step 8 of P4-13i, with `CONNECTORS_ALONE = true`, one at a time. The blocks go to your **main** calendar, as in run 12 | that block leaves and no other; the one missing folder is made, once, empty | step 8's own; then step 9 |
| 15 | **Restore**, with no agent | Backup › Fazer backup agora; Restaurar… on that copy; write nothing meanwhile, since it would stay only in the Brain you leave; then Voltar para a anterior | Brain restarts each time; the page tells how each ended; at the end your tasks and documents are today's | Voltar para a anterior is the undo. The Brain you left stays kept and takes space. **Irreversible:** Apagar de vez…, which lets it go |

At the end: Desfazer what is left, trash "Teste do Brain", and close the doors in Portas. The calendar's file (`.ics`) needs no run with an agent: §8 step 1
makes it, and what you import you delete yourself. The weekly copy is run 2 with the door Backup on: it goes by itself within a week.

## 3. What shipped

| Task | What | Commits |
|---|---|---|
| P6-01a, b, c | The check of the connector, the door run with its read-back, the register and the consent bound to the declaration | `0cffc097`, `c8e530c3`, `c9a2b549` |
| P6-02a to f | Foco: the plan, the page, the calendar's file, the plan put in the calendar and taken out, closed tasks' blocks | `ae3f0c73`, `1a546801`, `7472a787`, `44140b45`, `097902f3`, `799eff8f` |
| P6-03a to e, P6-04 | Exports in Markdown and HTML, to a folder or to a Doc; the opportunity map; each goal's folder | `30e7efba`, `d4013bc8`, `74b43f45`, `4f0b8344`, `02c322e4`, `235596f4` |
| P6-05a to d | Backup, weekly and on demand; restore, the way back, letting the kept Brain go | `ccf13ed2`, `1ded821b`, `7e220c8b`, `cd27376f` |
| P6-06a, b, f, i | Folders: one at a time, by Auto-sync under one yes, closed, renamed | `603f3985`, `cccede35`, `3977e658`, `99f344a6` |
| P6-06c, d, g, h, j, k | One-pagers: made, in step, Evolução, suggestions, lines left as they are, rows they lack | `70f21f38`, `85287d7b`, `3c736bb0`, `e7480d07`, `4cac7cc0`, `fe322f90` |
| P6-06e | Copies in Fontes | `80cb3e84` |
| P6-08, b, c | Portas and Privacidade, each door's Registro, the end of the `exports` switch | `50e35dd1`, `ec0060e2`, `ccb6212f` |

Each is the task's first commit; `git log --grep '^Task: P6-'` lists all. **P6-07** (feedback as GitHub issues) has none: P-07 dropped it, and
`50e35dd1` took its door out. **P6-09** is this report. No other row is without a commit. The connector was handed to doors by P4-13h (`5547f626`).

## 4. Exit criteria

| Criterion | Status | Evidence |
|---|---|---|
| Every door works on the demo against fakes | **Met** | run here, §9: `test/integration/` `door_*`, `focus*`, `opportunity_*`, `export*`, `goal_export`, `map_export`, `backup_pages`, `restore_*`; the scenarios `P6-*` of `test/evidence/` on the demo |
| Every door works on your real accounts, in a manual run | **Not met** | never done: `P4-13.md` part h, `P6-03.md` and `P6-04.md` leave it open; §2 is the list |
| Every door closed and memory local: zero outside requests | **Met**, but the release feed, which spec/06 §1 excepts | `zero_egress_test.rb:21` (every purpose refused, memory none); `memory_modes_test.rb:28` and `:38` (none, and embed made here); `extensions_off_test.rb` (every page, command and job) |
| Egress proved for each door state × memory mode | **Met** | each side is held, and P6-10 crosses the two for a door open and used: below |

**What the privacy suite holds of the doors** (`test/privacy/`). Doors closed, with each memory mode: `memory_modes_test.rb`, which opens none. Doors open, closed
and void, with extensions on and off: `destinations_test.rb:89`, which reads what Privacidade lists. The two crossed (P6-10): `memory_modes_test.rb`, a door open and used in each
memory mode, and no request of Brain's. `Outbound::Policy` reads no door: a door's data leaves by the agent, not by Brain. The suite does not run the five kinds of send
(`extensions_off_test.rb:34`); the tests of the doors do. **What your agent sends once started, no test and no register can see**, and Privacidade says so.

## 5. What fakes stand in for

| Fake | In the place of | So it cannot show |
|---|---|---|
| `test/support/fake_harness_machine.rb` | Claude Code | that it sees the connector, keeps to its tools, copies a long text whole, answers in the form asked, or ends in time |
| `fake_drive.rb`, `fake_doc_body.rb`, `fake_one_pagers.rb`, `fake_copies.rb` | Drive and Docs | that Google takes the requests, or puts each text where Brain worked it out |
| `fake_calendar.rb` | Google Calendar | the hours, the time zone and the visibility as Google keeps them |

## 6. Measurements

How long a door run takes, what it costs, and how often an agent gets it wrong: **not measured**. Recorded by the probes of P0-07, not by this Brain: 40 KB files
went whole, but one HTML was stored half, 20,304 of 41,128 bytes (`google-connector.md`). Brain compares what comes back for this reason. A door's prompt
holds at most 24,000 characters (ADR-0034 item 5); Fontes takes `.txt`, `.md` and `.csv` only (`app/models/doors/copy.rb:27`).

## 7. Open items

**Found by this check, and mended by P6-10** ([checklist](../plan/checklists/P6-10.md)). The lines are those of before it:

1. **Two switches do nothing.** Portas offers Agenda and Drive, with what they "do" (`extensions/google/config/locales/pt-BR.yml:23` and `:26`), and no send goes by
   either: Foco and Pastas no Drive have doors of their own, and exports use Docs (`app/models/export/drive.rb:8`). Turned on, Privacidade lists them as ways out.
   *Mended:* both are out, and what was saved of one opens nothing.
2. **The Docs door says it undoes in Drive's trash** (same file, `:29`). It never does: a Doc's run is handed no tool that trashes (`app/models/doors/attempt.rb:83`).
   *Mended:* it says that it deletes no document, and that you do.
3. **A retry nobody can press.** `Doors::Attempt#retry` and the payload `drive_file` are used only by tests (`attempt.rb:25`, `:316` to `:325`). Spec/06 §2 (lines 83 to 90)
   tells of the retry as live, and the row of P6-03d names a command that does not exist, `doors.export_retry`.
   *Mended:* the code, the spec and the row. The empty column goes alone (P6-10b).
4. **Foco promises a round that cannot work yet.** With a closed task's block waiting, its card says that it leaves "na próxima rodada" (`extensions/focus/config/locales/pt-BR.yml:103`), and
   so does its door (`:6`), until a first look has failed (`agent_run.rb:33`). Pastas no Drive says from the start that rounds do not have the connector yet.
   *Mended:* so do both of Foco's, until P4-13i.

**Waiting for you:** the runs of §2; P4-13i; Q-125 (the Resumo by itself), Q-126 (rows it lacks), Q-129 (PDFs in Fontes) and Q-131 (a folder with your things). Each is
built on its default. **Limits, on purpose:** only Claude Code runs a Google door; the HTML never goes to Drive by the agent; one-pagers of Brain 2 get no rows; restore is only for an installed Brain.

## 8. Try it

In a checkout, on the bakery demo: `bin/rails demo:reset`, `bin/dev`, `http://127.0.0.1:3000/dev/session`. No agent is needed and nothing leaves. Walked in a browser for this report.

1. **Plan the week.** Extensões, turn on Foco; `/foco`, Planejar semana: two blocks. `b` downloads them as `focus-0001.ics`.
2. **Export a goal.** `/planejamento/GOAL-1?aba=exportar`, `e`: `brain-goal-1.md` and `.html`, in `storage/exports`. Open the HTML with the network off.
3. **Export the map**, and take it back. `/portfolio?aba=mapa`, `e`, then `u`.
4. **Make a backup.** Configurações › Backup, `b`: one copy, "conferida ao ser feita".
5. **See what a folder would be.** Turn on Pastas no Drive with its consent; `/portfolio/pastas`, choose any Drive folder's link: each opportunity's card says exactly
   what would be made, and that no agent is connected.
6. **See what leaves.** Configurações › Privacidade lists that door among what leaves, and "Registro de saídas" is empty.

## 9. Evidence

Each screen's evidence is on its task's PR. Run here, with no failures: 878 runs, 28,439 assertions, one skipped
(`test/models/export/folder_test.rb:36`, for a disk that keeps a kind of name this one does not). By group: privacy 37; the runner, the kinds of door, exports' models and the
register 311; Foco 123; folders, one-pagers and copies 328; exports 20; backup and restore 59. The recipes of §8 were walked in Chromium on the demo.

## 10. Jira summary (to paste)

> **Fase 6 — Portas: construída, falta a prova na conta real.** O Brain põe o plano de foco na agenda, envia exportações como documento, cuida das pastas e dos
> one-pagers das oportunidades no Drive, e faz e restaura backups. Cada envio mostra o texto exato, espera o sim, fica no registro e tem Desfazer ou diz por que não
> tem. Tudo passa nos testes com um agente e um Google de mentira. Nenhuma porta escreveu ainda numa conta real: o relatório traz 15 testes curtos, do mais seguro ao mais
> delicado. O que roda sem ninguém presente espera a liberação do conector. Achados, já corrigidos: duas chaves em Portas que não serviam para nada, duas frases que prometiam demais e uma
> nova tentativa que nenhum botão chamava.
