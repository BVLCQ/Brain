# Open questions

The owner's rulings are in [`../product/decisions.md`](../product/decisions.md), and they are closed. This file holds
what is still open.

**How the builder uses it.**

- Never block on a question: follow the **default** and keep going.
- Add a new question when a choice belongs to the owner (scope, UX, where data lives, what leaves the machine). Give
the options, a recommendation and the default you follow meanwhile.
- Technical choices inside the rulings are the builder's own, recorded in an ADR when they are expensive to reverse.
- When the owner answers, move the entry to "Answered" with the date and the answer, and fix the docs it touches in the
same PR.

## Open

Q-13 to Q-21, raised by drawing every screen ([`../mockups/wireframe/`](../mockups/wireframe/README.md), guide page
A05), were answered on 2026-12-14 and are under "Answered". Q-27 to Q-32 came up building the memory client (P5-02,
[`phases/phase-5-memory.md`](phases/phase-5-memory.md)). On 2026-12-15 the owner asked for every open item to be
resolved with the app-builder skill's guidance; the builder applied its roles rule: the owner decides what and why,
the builder decides how. Q-27, Q-29, Q-30 and
Q-31 are technical, so the builder closed them on the default that P5-02 already built (under "Answered"). Q-28 and
Q-32 decide what can leave the machine, so they were put to the owner in plain words that day; the owner confirmed
both (A) on 2026-12-15, in the prototype's "Minhas escolhas" (P-03). Q-33 came up building its banks and sync (P5-03)
and is technical; work continues on its default. Q-34 (the clickable prototype) was answered the same day. Q-35 came
up in the review of Tarefas (P2-06, PR #210) and was answered on 2026-12-28 (under "Answered"). Q-36 (does the
icon's click apply an update) was answered on 2026-12-16 (under "Answered"). Q-37 came up building Configurações ›
Agentes (P4-08c), and was answered on 2026-12-28 (under "Answered"). Q-40 came up building the
backup (P6-05a) and was answered on 2026-12-23 (under "Answered"). Q-41 came up in the review of the gates (#102, PR
#136), and was answered on 2026-12-28 (under "Answered"), as Q-38 was. Q-44 came up building the extension
matrix in CI (P4-14) and is the owner's: it decides which machine runs the matrix under WSL2, since neither pipeline
has a Windows runner. Q-46 came up building the local decider's stop (P5-10c) and is the owner's: it decides
whether Saúde offers the move back to the decider's own port before he asks. Q-50 to Q-52 came up planning the exports
(P6-03, split into five rows by P6-03a) and are the owner's: they decide where the default folder is changed, where a
Drive folder's link is typed, and what Desfazer does to an export on Drive. Q-53 to Q-56 came up planning the
declarative runtime (P7-01, seven rows since P7-01d) and are the owner's: they decide where an installed
extension lives, which screens are built before anything uses them, where a declarative record is exported from, and
how many cards a board's column shows.
Q-57 to Q-68 came up planning the setup wizard
([`plans/P8-04.md`](plans/P8-04.md) §13, its W1 to W12) and are the owner's; none blocks a row.
Q-70 came up planning the source extensions (P4-13, split
into six rows by P4-13a) and was answered on 2026-12-28 (under "Answered"), so P4-13e no longer waits. Q-93 came up building the three
extensions of P4-13c, is the owner's, and blocks no row: it decides whether the upgrade turns them on for sources he already
has. Q-73 to Q-75 came up building the declarative package (P7-01b) and are the
owner's: they decide whether an extension's skill goes to an agent's folder, what happens when the files of one that
is on change, and who turns on a package that brings one. Q-78 came up building the setup's A máquina (P8-04f), is the
owner's, and blocks no row: it decides whether Brain starts with Windows itself. Q-91 came up building the draft of the plan (P8-04i),
is the owner's, and takes the place of Q-67. Q-99 came up in the polish of the setup (P8-04k), is the owner's, and blocks no row: it
decides whether the plan's step says "Goal" or "Objetivo". Q-103 came up building what a source reads (P4-13d), is the owner's, and
blocks no row: it decides whether you still type a source's short name. Q-105 came up building Foco (P6-02b), is the owner's, and blocks no row: it
decides whether he can change how much focus Brain plans in a day. Q-110 came up making Memória say what leaves (#407), is the
owner's, and blocks no row: it decides what the mode without an LLM is called. Q-114 came up in the same work
and was answered on 2026-12-28 (under "Answered"). Q-113 came up building the routines of the extensions made of
files (P7-01e), is the owner's, and blocks no row: it decides whether each routine has a switch of its own on Rotina. Q-115 came up
building the goals' export folders (P6-04), is the owner's, and blocks no row: it decides how many old versions stay. Q-111 came up
building the import in the app (P9-01) and was answered on 2026-12-28 (under "Answered"), so P9-01d no longer waits.
Q-121 came up building the sources' skills (P4-13f), is the owner's, and blocks no row: it decides whether
turning an extension on also writes its skill in the folder of an agent already connected. Q-122 (may the repair of a red
`main` merge into it) was answered on 2026-12-28 (under "Answered"). Q-123 (may Auto-sync make the folders
of the opportunities on Drive by itself) was answered the same day. Q-125 came up building the one-pagers (P6-06d), is the
owner's, and blocks no row: it decides whether Auto-sync may keep their Resumo up to date by itself. Q-126 came up there too, and
is the owner's: it decides whether Brain may add the missing rows to a one-pager that is already made, built on default B in P6-06k.
Q-129 came up building the copies in Fontes (P6-06e), is the owner's, and blocks no row: it decides what Brain does with the documents its agent cannot copy.
Q-131 came up building the closing of the folders (P6-06f), is the owner's, and blocks no row: it decides what Brain does with a dropped folder that holds things Brain did not make.

Q-132 came up building the install from a Git address (P7-06b), is the owner's, and blocks no row: it decides from which sites that address may be.
Q-144 came up planning the phone (N-14), is the owner's, and blocks no row but the list in P8-15: it decides what a phone may do.
Q-145 came up building full mode (P5-13), is the owner's, and blocks no row: it decides whether the memory's LLM starts to read by itself.
Q-147 came up building the release for Intel Macs (P8-11), is the owner's, and blocks no row: it decides what becomes of them in November 2027.
Q-148 came up building the switch from Brain 2 (P9-03a), is the owner's, and blocks no row: it decides whether Brain 2's memory server stops too.
Q-149 (does the edge of a field get darker) came up in the accessibility review (P10-02a) and was answered on 2026-12-31 (under "Answered").
Q-151 (how is a file brought without typing its path) came up in the walk of the day (P10-02b) and was answered on 2026-12-31 (under "Answered").
Q-152 came up measuring Brain at scale (P10-04a), is the owner's, and blocks no row: it decides whether a very long list is shown whole.
Q-153 came up in the run of a real agent (P4-15), is the owner's, and blocks no row: it decides which words of his, brought by an agent, open a gate.
Q-154 came up in the run of a real agent (P4-15), is the owner's, and blocks no row: it decides whether an agent may take back alone what it opened itself.
On 2026-12-28 the owner was also shown what these built, to say only what he wanted changed, and he changed nothing: Q-44, Q-47,
Q-48, Q-52, Q-59, Q-62, Q-65, Q-66, Q-73, Q-74, Q-75, Q-78, Q-91, Q-93, Q-99, Q-103, Q-105, Q-110, Q-113, Q-115 and Q-121.
Each says so in its entry, and stands as built. The ones he was not shown (Q-33, Q-42, Q-43, Q-45, Q-46, Q-49 to Q-51, Q-53 to Q-58, Q-60,
Q-61, Q-63, Q-64 and Q-68) keep their defaults.

### Q-44 Which machine runs the extension matrix under WSL2? (2026-12-24)

The official extensions' suites must pass on macOS, Linux and Windows (N-10, R17, spec/11 §11), and P4-14 built the
matrix so the same command runs unchanged on all three. Neither pipeline has a Windows runner today: Forgejo's job is a
Linux container and GitHub's post-merge job is `macos-latest`. Nothing was added for it — no runner, no label, no
secret — and the runner itself is ready; the question is only where it executes.

| Option | Trade-off |
|---|---|
| **A** A self-hosted Windows runner on the local pipeline, running the matrix in WSL2 as a third job of its own | the matrix is green on all three platforms every push; one more machine to keep on and patched, and it runs Windows for one suite ← **recommended** |
| **B** A scheduled job on your own PC (Windows + WSL2), filing a Forgejo issue when it is red | no new always-on machine; coverage is daily, not per push, and it uses your PC |
| **C** Windows stays on the release checklist: `script/extension-matrix` runs by hand in WSL2 before each release | nothing new to keep; the platform guarantee rests on a manual step |

**Default until the owner answers:** C — the runner and the hook are ready and nothing platform-bound was added; the
matrix is green on macOS and Linux today, and the PR's scope table says Windows waits, without rounding it up.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-33 Where does memory sync live? (2026-12-15)

The P5-03 card names `Memory::Sync`, and spec/01 §6 lists it under the `hindsight` extension; but an extension's code
may not name a Core model ([spec/11](../spec/11-extensions.md) §4), and sync must read originals, decisions and wins.

| Option | Trade-off |
|---|---|
| **A** The Core's `Memory::Sync` builds the documents (routing, codes as ids, tags, signatures) and keeps the bookkeeping (pending, deletes, queued operations, backoff, debounce, rebuild); it hands them to the provider that is on, whose contract grows `store`, `status` and `forget`; `Hindsight::Provider` maps the two banks to `brain` and `brain-knowledge` | routing stays the Core's and never the vendor's (H-04); any provider gets sync for free; the memory contract grows by three verbs ← **recommended** |
| **B** All of sync in the extension, reading records through a new public read API | the vendor owns all of memory, as the feature map says; a read API for every record type the corpus needs |
| **C** All of sync in the extension, rebuilding the documents from the events it hears | no new read API; the extension keeps a second copy of the domain |
| **D** The Core calls `Hindsight::Client` directly | the smallest change; the Core names a vendor, against N-02 |

**Default until the owner answers:** A. Work continues on the default.

### Q-125 May Auto-sync keep the Resumo of your one-pagers up to date by itself? (2026-12-28)

The one-pager of an opportunity has two parts: the Resumo, which comes from Brain, and the Detalhamento, which is yours. When the opportunity
changes in Brain, the Resumo on your Drive gets old. Brain can rewrite the lines that changed. It writes only in the lines it wrote itself and that
nobody edited, moved or commented on; any other is yours, and Brain leaves it and tells you.

What is open is who starts it. J-05 says that Brain "keeps it in sync". D-10 says that nothing is sent with nobody there, and the yes you gave
in Q-123 covers the missing folders alone.

| Option | Trade-off |
|---|---|
| **A** Your yes each time: the page shows what changed, before and after, and you press | nothing changes in a document of yours without your reading it; a Resumo stays old until you come ← **recommended** |
| **B** One yes that stays, as for the folders: Auto-sync updates those lines in each round, and lists what it changed | the Resumo is always up to date; whoever reads the document sees texts that you did not read first, some written by an agent with nobody there |
| **C** Auto-sync looks and leaves the changes ready, and you press | it also finds what somebody edited there, without your asking; an agent goes to your Drive in each round, and nothing changes until you press |
| **D** Never: once made, the document stays as it is | the simplest to trust; the Resumo gets old, and J-05's "keeps it in sync" is dropped |

**Recommendation: A.** Other people read these documents, and a text that went by itself cannot be unread. **Default until the owner answers: A, built in P6-06d.** If B or C: a row of its own, with a yes
apart from the folders'. If D: the button goes.

### Q-126 May Brain add missing rows to a one-pager that is already made? (2026-12-28)

The Resumo of a one-pager is a table that Brain fills. When a new version of Brain gives it one more row, such as "Evolução da solução",
a one-pager made before does not have it. The ones Brain 2 made have an older table, and this Brain does not know what it last wrote there.

Today Brain writes only in the lines it marked when it made the document. A new row goes in a place with no mark, which the agent finds by
counting, in a document that you and others may have edited. A mistake there puts a row in the wrong place.

| Option | Trade-off |
|---|---|
| **A** No: the ones already made stay as they are | nothing goes wrong in a document of yours; the older ones never get the new rows, unless you put one in the trash and have another made |
| **B** Only in the ones this Brain made and whose text nobody changed, each time with your yes | the document is as Brain left it, so the place is known; the ones Brain 2 made, and any that somebody edited, stay as they are ← **recommended** |
| **C** In any of them, the ones Brain 2 made too, each time with your yes | every one gets the new rows; in an edited document the row may go in the wrong place, and there is no Desfazer |
| **D** Never in the old one: Brain makes a new one beside it, with your yes | nothing changes in what people wrote; there are two one-pagers of the same opportunity, and you choose which one stays |

**Recommendation: B.** It is the only case where Brain can check the place before it writes. **Default until the owner answers: B, built in P6-06k** (ADR-0034 items 21 to 24). If A: the button goes, and the page goes on saying what is lacking. If C or D: P6-06k says at the gate what may go wrong.

### Q-129 What should Brain do with the documents its agent cannot copy to Fontes? (2026-12-28)

Brain copies the documents of an opportunity to the `Fontes` folder on your Drive, each with your yes. The copy is written by your agent, and an agent can
only write text. So a `.txt`, `.md` or `.csv` file goes, if it is not too long (about ten pages). A PDF, a Word or Excel file, and a long text do not.

| Option | Trade-off |
|---|---|
| **A** Brain lists them, says why, and you put them in the folder yourself | what is in `Fontes` is always the real document; you do it by hand for each PDF you want there ← **recommended** |
| **B** Brain writes the text it read from the document, in a file that says it is only the text | nothing for you to do; tables, pictures and layout are lost, and somebody may take it for the document |
| **C** Brain writes a short note with the document's name and date | whoever opens the folder knows it exists, and has to ask you for it |
| **D** `Fontes` holds nothing that Brain copies: you put everything there | one rule for all; you do by hand what the agent can do for the text files |

**Recommendation: A.** **Default until the owner answers: A, built in P6-06e.** If B or C: a second kind of file, with its own words at the gate. If D: the button leaves, and the list stays.

### Q-131 May Brain put in the trash a folder that holds things that are not Brain's? (2026-12-28)

When you drop an opportunity, its folder can go to your Drive's trash, with your yes. By then the folder may hold more than Brain put there: a contract you saved, a photo somebody added. The folder itself may be yours, if it was there before and Brain only used it.
Everything in a folder goes with it. Drive keeps the trash for 30 days, and only you can take something out of it: your agent cannot.

| Option | Trade-off |
|---|---|
| **A** Yes, after you read the folder's name, whether Brain made it, and the name of each thing inside, those that may be yours first; if anything changes after you read, nothing goes | one place to close the opportunity, and nothing goes unread; a hurried yes sends your files along, for 30 days within reach ← **recommended** |
| **B** Only what Brain made goes, and the folder stays with the rest | your files are never touched; dropped opportunities leave half-empty folders behind |
| **C** Nothing goes while there is something of yours inside: Brain says what it is, and you move it first | your files are never touched and no folder is left over; one more step for you each time |
| **D** Brain never trashes a folder with things inside: you do it in Drive | the safest; Brain only reminds you |

**Recommendation: A.** It is what you decided for dropped opportunities (J-08), with the list added. **Default until the owner answers: A, built in P6-06f.** If B or C: the gate's first list decides what goes. If D: the button only looks.

## Interpretations waiting for the owner's nod

None. On 2026-12-15 the four readings that decide what the owner sees or what Brain does alone went to the owner in
plain words, and the owner answered them all that day in the prototype's "Minhas escolhas" and in chat:
ADR-0003 "Aceito" (P-04); `keyboard.md` "Aceito" (P-06); ADR-0006 "uma pasta navegável por ano e mês, como no
Brain 2" (P-05, the ADR is amended); and spec/06 §3, "Só fecha os blocos de datas futuras. Nunca os blocos que já
passaram", then "O Brain tira sozinho" (P-11, an exception to D-10; spec/06 §3 and spec/07 §5 are updated).

## Readings the builder confirmed

These were in the table above. Each one decides only how Brain is built, so, applying the roles rule of the app-builder
skill the owner asked for on 2026-12-15 (the owner decides what and why, the builder decides how), the builder
confirmed them that day.
They stand as accepted ADRs; a ruling still wins over any of them.

| Where | Reading | Ruling(s) |
|---|---|---|
| [ADR-0001](../adr/0001-active-record-is-the-truth.md) | Active Record rows are the truth, and the events table is history and provenance, not event sourcing. "Rebuild every table from events" is not a feature. | A-01, C-01 |
| [ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md) | The "command layer" is the REST JSON API with a generated catalog. The CLI and MCP are its clients. There is no custom command framework. | F-01 … F-03 |
| [ADR-0004](../adr/0004-secrets-with-rails-encryption.md) | Secrets are Active Record rows encrypted with the instance's keys, because runtime secrets cannot live in a developer-edited credentials file | M-05, B-12 |
| [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §2, §3, §4, §5, §7, §10 | The mirror job runs the data gate before it publishes; the second reviewer also covers presence, approvals, secrets, `Outbound`, the data gate and migrations *(the platform retired that route, R11/R29: the Reviewer's checklist covers them, and protected paths merge on green CI and its approval)*; system tests run in the Forgejo job container, never in the pre-push hook; pages ported from mockup A count as picked (E-08), others wait for the owner's letter *(since P-01, 2026-12-15: the owner's pick in the clickable prototype)*; Brain is a `rails_apps:` entry (a second stack family, with its own Ruby job image, Dockerfile, framework and risk list), with batch and unattended work on since the owner's ruling of 2026-12-14 (the Factory's `apps.yml`: `batch: on`, `order: deps`); the preview deploys on every merge (A-13), as the platform has no switch for it | A-11, A-12, A-14, E-08, M-03, M-04 |
| [ADR-0010](../adr/0010-extensions.md) | The list of extension points, the manifest's shape, the slugs (`processes`, `opportunity_drive`…), `extension` as the code name, Liquid for templates and an object-free formula evaluator | N-01 … N-12 |

[ADR-0007](../adr/0007-google-through-the-agents-connector.md) §6 left the table: N-12 had already superseded it (the
on-demand copy is dropped), so there was nothing left to nod to.

## Answered

### Q-151 How does he bring a file, with the mouse, without typing where it is? (2026-12-31)

In Documentos a file comes in by its path, written one per line. Who works with the mouse has to find the file, copy its path from the system's file manager (Option on a Mac, Shift on Windows) and paste it.
There is no button that opens the system's window to choose, and a file dropped on the box is not taken. It was left out in P3-12 until he says: a browser gives Brain what is in the file, and not where it is, so from
there Brain can only keep a copy, and never move the original or refuse a folder of the system's.

| Option | Trade-off |
|---|---|
| **A** As it is: the paths alone | nothing to build, and Mover works; the one step of the day that the mouse alone cannot do |
| **B** A button "Escolher arquivos" and dropping on the box, both for copies only; the paths stay for who wants to move | what everybody expects of the page; Brain keeps a second copy, the original stays where it was, and the page says so ← **recommended** |
| **C** The button alone, without the drop | a little less to build; who drops a file sees the browser open it, and leaves Brain |
| **D** A folder that Brain watches: what he puts there comes in by itself | no page to open; one more thing running, and a file dropped by mistake is in Brain with nobody asked |

**Answer: B (owner, 2026-12-31).** It is P-23, built by P3-12d.

### Q-149 Does the edge of a field get darker, so that everybody sees where to write? (2026-12-30)

The thin line round a text field, a list, a checkbox or a round button is almost the colour of the card behind it: 1.5 to 1 in the light theme and 1.8 to 1 in the dark one.
WCAG 2.2 AA (1.4.11) asks for 3 to 1. The colour is Brain 2's, which U1 keeps, and it is on every form, so changing it is
changing the look.

| Option | Trade-off |
|---|---|
| **A** As it is | the look you know; somebody with low vision may not see where an empty field is, and Brain does not meet AA in this one point |
| **B** Only the edge of fields and boxes gets darker, in both themes, and cards and lines stay | meets AA; every form looks a little firmer ← **recommended** |
| **C** The fields get a light grey fill, with the edge as it is | softer, but the fill alone does not reach 3 to 1, so it helps and does not meet AA |
| **D** Darker edges only for who asks the system for more contrast | nobody else sees a change; who does not know that setting gains nothing, and AA is still not met |

**Answer: B (owner, 2026-12-31):** "B, stronger border", picked in the clickable prototype (`campos`). It is P-22, built by P10-02d.

### Q-123 May Auto-sync make the folders of your opportunities on your Drive by itself? (2026-12-28)

Each open opportunity can have a folder of its own on your Drive, inside the one you pointed Brain at. Today you press a button for
each folder, and say yes to exactly that one. Auto-sync, which works with nobody there, could make the missing ones for you, if you had
said once that it may.

Your rulings do not agree on this. D-10 says that nothing is sent with nobody there, and names one exception, which is another (P-11,
the focus blocks of closed tasks). P-04 says that whatever leaves the machine waits for you. But ADR-0003, which you accepted
with P-04, says that this door alone may be "approved once". So the answer is yours.

| Option | Trade-off |
|---|---|
| **A** Yes, under one yes that you give yourself, on a page that says what will go, and that you can take back at any time. It only makes folders that are missing, at most five each time; each one is listed, with its undo | nothing to press for a new opportunity; a folder with the opportunity's title, which may be one an agent wrote with nobody there, appears on your Drive without your seeing it first, and whoever sees the folder you pointed at sees it too ← **recommended** |
| **B** No: each folder waits for your press, as today | nothing goes without you; one press and one yes for each opportunity |
| **C** Auto-sync prepares them, and one press of yours sends all that wait | you see the whole list before it goes; the folders wait until you come, and one yes covers many, which D-08 does not allow today for what leaves the machine |

**Answer: A (owner, 2026-12-28):** "Criar sozinha", the button that said "Você autoriza uma vez; ela cria as que faltam, e cada
uma tem Desfazer." D-10 and P-04 name this second exception, and AGENTS.md says it beside the first. It covers the folders alone:
putting one in the trash, the one-pagers and every other door still wait for him.

### Q-35 Does Início's "Minhas abertas" count parked tasks? (2026-12-16)

Início's number "Minhas abertas" counts the owner's open tasks with the parked ones (Depois) included, as Brain 2's
Início does (`Cockpit#numbers`). It links to Tarefas filtered by Abertas (`?filtro=abertas`), whose KPI card counts and
shows them without the parked ones, as Brain 2's Tarefas strip does (`Task::Board#hit?`). With a task in Depois, the
number on Início is higher than the cards it opens. The other two numbers (Atrasadas, Me devem) match their filters.

| Option | Trade-off |
|---|---|
| **A** Keep both counts as Brain 2 has them | nothing changes; the number and the page it opens can disagree by the tasks in Depois |
| **B** Início's number leaves parked tasks out, like the Abertas card | the number always equals what it opens; Início no longer counts what Brain 2's Início counts ← **recommended** |
| **C** The Abertas filter keeps parked tasks, and its card counts them | they agree; the Abertas card counts what Brain 2's strip does not, and the filter shows the Depois column |
| **D** Início's number opens Tarefas with no filter | no count changes; the number lands on everything, not on what it counts |

**Default until the owner answers:** A, as built (P2-05 and P2-06): neither count changes.

**Answer: B (owner, 2026-12-28):** "B", to "Não conta, e os dois números batem." E-20 is amended. The number leaves the parked tasks out on
Início, in the JSON and in `brain_overview`.

### Q-37 Which task builds "Aprovações retransmitidas"? (2026-12-18)

ADR-0003 (Consequences, item 4) promises a setting under Configurações › Agentes, on by default, that limits relayed
approvals to an allow-list of command classes. It is one of the mitigations of a prompt injection that persuades an
agent to relay a fake "ok". The owner's pick C of `cfg-agentes` draws it as a card below the list. No plan task builds
it: P4-01 built the relay scope and the quote, and P4-08 builds connecting agents. Until one does, every class the policy
lets a relay reach is open to it, and each relayed act still keeps its quote and its undo.

| Option | Trade-off |
|---|---|
| **A** A task of its own in Phase 4, after P4-08d: the allow-list in `Autonomy::Policy`, on by default, and the card on Agentes | the promised mitigation, soon, apart from connecting agents ← **recommended** |
| **B** A fifth part of P4-08 (P4-08e) | lands with the screen it sits on; P4-08 grows past its split plan |
| **C** With Auto-sync (P4-11), which hardens what agents may do | one task about agents' limits; later than A |
| **D** Drop it: the quote, the drawer and undo are enough | nothing to build; ADR-0003 loses one of its four mitigations |

**Default until the owner answers:** the card is left out of Agentes, and relayed approvals answer to the policy as
they do now.

**Answer: A (owner, 2026-12-28):** "A - Toggle para tudo que ele precisa, uma sessão exclusiva com todas as opções. Me dê 5 opções no
protótipo". Ruling D-14. The task is P4-16: a switch for everything an agent may bring in his name, in a section of its own, with the
limit on from the start. He picked version A of that screen, "Por assunto", on 2026-12-31 (P-24).

### Q-38 Does `processes.reinstate` take the reason gate? (2026-12-22)

ADR-0003 class 3 names dropping **or reopening with a reason** as the gated, undoable owner act, and mandates that its
inverse be declared. The Core's inverse of a reasoned drop, `actions.reopen`, is an owner act behind the `reason` gate.
The P3-11a checklist mapped Trazer de volta (`o`) to Tarefas' Reabrir, and the review of PR #38 read `reinstate` as the
same class of act — yet it shipped gate-less (`opportunities` question aside, this is the `processes` extension's
command), because the Core's owner acts that change nothing but presence (`actions.park`,
`settings.profile_update`) also declare no gate, and the autonomy boundary holds either way: an agent alone gets
`gate_required`, a relay needs the owner's words, and the reason stays in the history only when he gave one.

| Option | Trade-off |
|---|---|
| **A** `gate: :reason`, like `actions.reopen`: the dialog asks the motivo and keeps it in the event | matches ADR-0003's "reopen with a reason" and the checklist's mapping of `o`; one dialog more on a rare act ← **recommended** |
| **B** Gate-less as shipped: the owner's click is his yes, no motivo asked | one step less; the return is recorded without his words, as park and profile_update are |

**Default until the owner answers:** B, as shipped in P3-11a. The question's reading is ADR-0003 class 3 and the
P3-11a checklist's open point 5 (`o` mapped to Reabrir); the autonomy boundary that holds meanwhile — an agent alone is
refused `gate_required` and a relay must carry the owner's words — is tested in
`test/integration/processes_writes_test.rb`.

**Answer: B, and wider (owner, 2026-12-28):** "B - Tarefa também não devem precisar de motivo". Ruling D-12. Bringing a process back stays with no
reason, and no act on a task requires one any more: Reabrir, Descartar and "Manter as duas" act at one press, with Desfazer. A reason
an agent or the CLI gives is kept and shown. Decisions, documents, proposals and questions keep theirs: he spoke of tasks.

### Q-41 How much does "liberar sempre" let the agent do? (2026-12-23)

An agent tries a command, Brain stops it and asks you. When you answer "liberar sempre", Brain writes a rule, and the rule
is wider than what the agent tried: for `git status --short` it is `Bash(git:*)`, which allows every `git` command, `git
push` included. Until now no screen said so. The dialog, the option and the queue say it now, in words; how wide the rule
is has not changed. A tool of a server (`mcp__github__get_issue`) is already only that tool.

| Option | Trade-off |
|---|---|
| **A** For a program with subcommands, the program and its first word: `Bash(git status:*)`, as `./program word` already does | your yes covers what you read; the agent asks again for `git log` ← **recommended** |
| **B** The whole program, as today: `Bash(git:*)` | fewer questions; one yes to `git status` also allows `git push` |
| **C** Only the exact command: `Bash(git status --short)` | the least it can be; almost every new command asks |

**Default until the owner answers:** B, as today, now said in the dialog. The rules already granted stay as they are under
any answer. Each one is listed on the agent's page in Agentes, where Tirar takes it back, always; Desconectar takes them all
(#138). "Desfazer a resposta" takes one back until the agent applies your answer.

**Answer: B (owner, 2026-12-28):** "B", to "Vale para o programa todo, como hoje." Ruling D-13. Nothing changes in what was built.

### Q-70 May an Auto-sync round open its restriction to read your connectors? (2026-12-25)

You ruled that a round's agent has Brain's tools **and** the read connectors allowed on Fontes, with no shell (F-08). Today
it has Brain's tools alone. Brain starts Claude Code with `--strict-mcp-config`, and Claude Code's own help (2.1.345) says
that this flag uses only the servers Brain names, "ignoring all other MCP configurations". Your Slack, Jira, Granola and
Google connectors live in your claude.ai account, not in Brain's file, so a round most likely cannot see them. Naming
their tools would not be enough: the flag itself would have to go, and that flag is part of what protects you.

**The risk of taking it off.** The agent would load every server you have, not only the ones a round needs.

- `dontAsk` refuses each tool that is not allowed, but your own Claude Code settings may already allow one that writes,
  such as sending a Slack message. That permission, given for when you are present, could then count in a run where nobody
  is.
- What a round reads (messages, cards, transcripts) is written by other people, and a text can try to steer the agent. A
  writing tool within reach is what would turn such a text into an act.

**What is unproven.** None of this was run live: the lane that planned it may not use your connectors.

- That the flag hides the claude.ai connectors is read from the help and from one outside measurement. P0-07 saw the
  connectors work in a restricted run whose recorded flags do not include this one
  ([`../reports/google-connector.md`](../reports/google-connector.md) §7).
- That `--setting-sources ""` keeps your own permissions out, and still loads the connectors, is a guess.
- The names of the Slack, Jira, Granola and Gmail tools come from documents, not from a run.

**A possible bug on `main`, unverified.** The door runs (`app/models/doors/agent_run.rb`) and the connection check of
Conexões (`app/models/connections/kinds.rb`) start the agent with the same flag. If it hides the connectors, they may not
see your Google connector either. It was not tried live, and P4-13 does not change it. Whatever you answer here decides
that repair too. It now has a user: sending an export to Drive (P6-03d) is built and tested with a false agent only, and a real
send probably fails for this reason, saying that nothing confirms what it did. Nobody should take it for working before the hand
check in [`checklists/P6-03.md`](checklists/P6-03.md).

| Option | Trade-off |
|---|---|
| **A** Keep today's restriction. A round reads no connector; your agent reads the sources when you are with it | nothing opens. P4-13e waits. A round names the Slack, Jira, Gmail and Calendar sources it did not read, and its agent step fails when it read none of them; **it never says a Drive or Granola source went unread**, and with only those on Fontes the step passes, saying there was no source to read ← **recommended** |
| B Take the flag off only in runs that need a connector, keep your settings out of them (`--setting-sources ""`), and refuse the known writing tools by name | rounds read your sources; it rests on the two unproven points, so one run with you watching comes first; a new writing tool is not on the list of refused ones |
| C Take the flag off, but in a Claude Code folder of Brain's own, where you sign in once and allow nothing | your permissions and other servers are not there at all; one more sign-in for you, and the claude.ai connectors still come whole, the writing tools included, held by `dontAsk` alone |
| D Keep the flag, and name each connector's server in Brain's own file | the strictest that reads; each server needs a sign-in of its own from the agent, outside your claude.ai account, and none was tried; for Google it goes against ADR-0007 |

**Recommendation: A.** Opening what an unattended agent can reach is yours to decide, and what B, C and D stand on has not
been seen working. **Default until the owner answers: A.** The restriction stays exactly as it is, and P4-13e is not built:
its row's Forma is `owner`, which the work list holds, and becomes `code` in the PR that records the answer. The other parts
of P4-13 do not wait.

**Answer: B (owner, 2026-12-28):** "B", to "Sim, bloqueando as ferramentas de escrita conhecidas. Antes, precisa de um teste com você olhando,
porque a proteção ainda não foi provada." F-08 is amended. P4-13e is built on B with the fake agent, and no round reads by a connector
until P4-13i, a run with him watching, has shown both unproven points. It decides the repair of the door runs and of the connection check too.

### Q-111 May Brain run Brain 2's program to compare the goals? (2026-12-26)

The check report shows each goal with its progress and health as Brain 3 works them out. Brain 2 works them out in its own way when it
runs and does not write them in its history, so showing its numbers beside means running its program, which is in the folder you point
to. The rest of the report needs nothing of the kind.

| Option | Trade-off |
|---|---|
| **A** Run it on a temporary copy of the plan and the history, never on your folder, and only after your yes | the two numbers side by side, which is what tells you to trust the switch; it runs a program from that folder, and needs Python ← **recommended** |
| **B** Show only what Brain 2 last wrote in its own pages, with its date | runs nothing; the numbers may be days old and differ for that reason alone |
| **C** Never: Brain 3's numbers alone | the simplest; you compare by eye with Brain 2 open beside |

**Default until the owner answers:** C is what P9-01b ships, and the report says so in words. P9-01d is built on A.

**Answer: A (owner, 2026-12-28):** "A - Já tem o meu Sim. Depois que a importação bater, pode apagar a cópia temporária." C-07 is amended. His yes
stands, so P9-01d asks for none again. The temporary copy is deleted once the import matches.

### Q-114 Should turning memory off also stop its server? (2026-12-26)

When you choose "nenhuma", or turn the memory extension off, Brain stops using the memory server, and the server goes on running
in the background, as it always did. If it was created to use a provider outside (OpenAI's vectors, say), what it had
received and not finished can still go there. Today the pages say exactly that, and nothing stops it.

| Option | Trade-off |
|---|---|
| A leave it running, and say so (today) | coming back is instant; it uses the computer's memory for nothing, and what it had queued can still leave |
| **B** stop it, keeping its data | nothing more leaves and the computer gets its memory back; turning memory on has to start it again first ← **recommended** |
| C ask each time: "parar também o servidor?" | you decide with the case in front of you; one more question on a button that has none |

**Recommendation: B.** **Default until the owner answers: A, with the words that say so, built with #407.** If B: one job that stops
Brain's own container, started by "nenhuma" and by turning the extension off, and the words change with it.

**Answer: A (owner, 2026-12-28):** "A", to "Continua rodando." Ruling H-09. Nothing changes in what was built, and the pages go on saying it.

### Q-122 When `main` is red, may its repair merge? (2026-12-28)

Your rule (M-04) merges a PR only when `main` is green. On 2026-12-28 a security warning came out for a library Brain already used,
and `main` turned red with nobody changing it. Only a change can make it green again, and the rule stops every change. The same
happens when a fault that slipped through a merged PR turns it red.

| Option | Trade-off |
|---|---|
| **A** One exception: the PR that repairs that red, cut from `main`'s tip and holding nothing else, reviewed and with its own checks green | `main` is repaired in one round of tests; the build driver then merges it by hand, past the check that refuses it, and you hear of it afterwards ← **recommended** |
| B No exception: the repair waits for your yes each time | nothing passes the check without you; every other PR waits until you come |
| C While `main` is red, any PR whose own checks are green | nothing waits; a real fault in `main` can hide behind new work |

**Answer: A (owner, 2026-12-28):** "Pode, e nas próximas." M-04 is amended and ADR-0009 §3 says when it holds. The first repair, of the
three nokogiri advisories (Forgejo PR 426), merged with that answer.

### Q-40 What does the backup recovery key open, and how is it made? (2026-12-22)

You ruled where the key is shown: once, in the setup's last step, with "Copiar" and "Guardei" (P-16). ADR-0004 says why it
exists: a copy carries the keys you pasted (the AI provider's, for example) encrypted, and never `master.key`, so on
another computer they do not open without it. Neither says what the key is. Everything else in a copy, your tasks and
documents, is not encrypted and opens without any key. Once you have written a key down it is hard to change what it does,
so P6-05d waits for this answer.

| Option | Trade-off |
|---|---|
| **A** A key of its own, made once. Brain uses it to lock, one time, the secret that opens your pasted keys, puts that locked piece in every copy, and forgets the key | the paper opens the pasted keys and nothing else of this computer; Brain cannot show it again, only make a new one, which serves the copies made from then on ← **recommended** |
| **B** The key is this Brain's own `master.key`, shown once | the least to build; whoever finds the paper holds the key to everything Brain encrypts, sessions included, and it cannot be changed alone |
| **C** A phrase you choose | easier to remember; a weak one can be guessed by whoever has a copy, and the Drive folder is a place copies go |
| **D** No key: after a restore on another computer you paste the providers' keys again | nothing to keep; minutes of work on a rare day; takes back P-16 |

**Answer: D (owner, 2026-12-23):** "yes, drop it." Ruling P-20, which takes back P-16. There is no recovery key: on this
computer a restore opens everything; on another one the owner pastes the providers' keys again, and the Backup page says so.
P6-05d leaves the plan.

### Q-39 May an agent replace a value you confirmed? (2026-12-22)

You confirm an ICE score or a due date, and later an agent, alone, gives the opportunity new scores or suggests another
date. Today its value takes the place of yours, marked as a suggestion until you confirm it, and yours stays only in the
history. An agent may also clear a firm date or set another one. spec/02 allows all of it as written (`rate`,
`suggest_due`, `set_due`, `clear_due`). Issue #55 closed the way around through Desfazer: undoing or redoing what you
confirmed takes your voice. It did not touch these commands, which are yours to rule on.

| Option | Trade-off |
|---|---|
| **A** Your value stays until you change it: an agent's new score or date waits beside it as a suggestion, which you accept or dismiss | nothing you confirmed moves without you, and you still hear the new idea; needs a place to keep and show the waiting suggestion ← **recommended** |
| **B** As today: the agent's value replaces yours as a suggestion, and you confirm it or undo it | nothing to build; the matrix and the late list change before you see it |
| **C** The agent is refused, and told to bring you a proposal (`PROP-…`) in Revisão | the smallest change that protects your word; one more item in the queue for each idea |
| **D** As today, but with a notice in Revisão each time a confirmed value was replaced | you find out soon; your value is still gone until you put it back |

**Answer: A (owner, 2026-12-22).** Asked "May an agent acting alone change back something you confirmed, discarded or
turned off?", he answered "No": his value stays, and an agent's new one waits beside it as a suggestion that he accepts
or dismisses. Built for due dates in #69 (a `mudar-prazo` proposal); the scores are #61. An unattended run is held to the
same, and the owner's own word, in person or relayed, still changes his value in one step.

### Q-36 Does the icon's click apply an update, or only look for one? (2026-12-16)

B-03 says every icon click "checks for an update in the background and applies it when one is needed". Spec/08 §5 says
opening only checks, and applying is "Atualizar agora" (`bin/brain-updater`, P8-05). Applying restarts Brain and changes
its version, and `brain open` is a command an agent can run as well as the owner's click, so applying from it would let an
agent update Brain without the owner (ADR-0003).

| Option | Trade-off |
|---|---|
| **A** The click only checks; a found update waits on Atualização e Novidades, where the owner presses "Atualizar agora" | the owner decides when Brain restarts; never an update he did not see ← **recommended** |
| **B** The click applies, always | what B-03 says, word for word; an agent running `brain open` updates Brain |
| **C** The click applies only when the owner's own click started it (the icon passes a flag the CLI never offers) | B-03's behaviour without an agent's path; the flag is a convention, not a guard |
| **D** The click checks, and when one waits it opens Atualização with "Atualizar agora" in front | one click closer, still the owner's act |

**Answer: A (owner, 2026-12-16).** Ruling B-16, which amends B-03: the click only checks, and a found update waits on
Atualização e Novidades for "Atualizar agora". The same day the owner ruled that releases stay unsigned until the first
public release, when signing is decided again (B-17, P8-12). He decided it on 2026-12-17, answering B on issue #268:
releases are signed in GitHub Actions, with the key as a secret of the release workflow (B-18).

### Q-28 Which `Outbound` purpose do calls to the memory server use? (2026-12-15)

Every call names a purpose from the closed list ([spec/01](../spec/01-architecture.md) §7), and none names the
Hindsight server itself: the `memory.*` purposes are the slots behind it.

| Option | Trade-off |
|---|---|
| **A** One new purpose, `memory.server`, local only: refused to any remote host in every memory mode | the register says exactly what the call is; a remote memory server can never be configured by accident ← **recommended** |
| **B** Reuse a slot's purpose (`memory.embeddings`) | no new purpose; the register mislabels the call, and the slot's consent would open a remote server |
| **C** `extension.hindsight` | fits the extension pattern; that purpose means a declarative extension's `https` hosts (R4) |
| **D** No purpose: loopback calls skip `Outbound` | simplest; the register stops listing every call |

**Answer: A (owner, 2026-12-15, P-03).** Asked in plain words: "o Brain só conversa com o servidor de memória que roda
no seu computador, nunca com um de fora; cada extensão só alcança os endereços que declara, e nenhum quando está
desligada". The owner answered "Confirmo".

**Changed on 2026-12-31 (P-25):** asked again, he chose "Quero poder usar um servidor de memória fora do computador".

### Q-32 How is an extension's access to `Outbound` scoped? (2026-12-15)

| Option | Trade-off |
|---|---|
| **A** The manifest gets an `outbound:` list checked against `Outbound.purpose?`; the bridge allows only a declared purpose, and only while the extension is on | the manifest says what the extension can reach, as R3 asks; a switched-off extension sends nothing ← **recommended** |
| **B** Any purpose; `Outbound`'s policy decides | no manifest change; any extension could use any purpose |
| **C** Each extension gets only `extension.<name>` | one rule for all; cannot express a local memory server |
| **D** An allow-list in Core code | no manifest change; the Core must know every extension |

**Answer: A (owner, 2026-12-15, P-03).** Asked in plain words: "o Brain só conversa com o servidor de memória que roda
no seu computador, nunca com um de fora; cada extensão só alcança os endereços que declara, e nenhum quando está
desligada". The owner answered "Confirmo".

### Q-34 Does every screen get a clickable prototype before it is built? (2026-12-15)

P2-01 (#34) waited for the owner's letter on four screenshots of `/styleguide`. The owner's words, on seeing them:
"O protótipo precisa ser navegável e clicável, não apenas screenshots."

| Option | Trade-off |
|---|---|
| **A** Every screen (the 74 of the wireframe), 4–5 versions each, Phase 2's first; a screen is built only after its pick | the owner designs every screen by using it before any code; the UI tasks wait for their pick ← **recommended** |
| **B** Only Phase 2's screens now, each later phase when it comes | less up front; later screens may change the first ones |
| **C** Only #34 now, and clickable variations instead of screenshots from here on | smallest; no view of the whole app |

**Answer: A (2026-12-15).** Ruling P-01. The prototype is [`../prototipo/`](../prototipo/README.md).

### Q-27 Where does the Hindsight client live? (2026-12-15)

The P5-02 card names a Core `Memory::Client`, but Hindsight is the official `hindsight` extension (N-02, N-13), and an
extension's code may not name `Outbound` ([spec/11](../spec/11-extensions.md) §4).

| Option | Trade-off |
|---|---|
| **A** In the `hindsight` extension (`extensions/hindsight/`), reaching `Outbound` through a new `Brain::Extensions.request` bridge scoped by the manifest | vendor code stays out of the Core, as N-02 asks; one small bridge in the public API ← **recommended** |
| **B** A Core `Memory::Client`, moved into the extension later | matches the card's words; vendor code in the Core, and moving it later changes what shipped |
| **C** A Core client the extension uses through an export | the Core keeps Hindsight's API; the extension becomes a shell |
| **D** The extension calls `Outbound` directly, with an exception in the public-API test | no bridge; the first hole in N-02's static guard |

**Default was:** A.

**Answer: the builder's decision, technical (2026-12-15): A: the client is in the `hindsight` extension
(`extensions/hindsight/app/models/hindsight/client.rb`) and reaches `Outbound` through `Brain::Extensions.request`,
scoped by the manifest.** This is a choice of how, so applying the app-builder skill the owner asked for on 2026-12-15 (no technical question goes to the owner) the builder closed it on the recommendation, which P5-02
(b1de90e) already built. Nothing changes in the code.

### Q-29 How does the client find the server? (2026-12-15)

| Option | Trade-off |
|---|---|
| **A** A `base_url:` on the client, defaulting to the Compose default `http://127.0.0.1:8890`; P5-01 passes the port it picks | one source of truth for the port (the runtime), nothing stored yet ← **recommended** |
| **B** A setting row the client reads | survives restarts; a second place the port lives before P5-01 owns it |
| **C** An environment variable | familiar to developers; invisible to the owner |
| **D** Probe loopback ports for a Hindsight | no configuration; could find Brain 2's or the installed Brain's server |

**Default was:** A.

**Answer: the builder's decision, technical (2026-12-15): A: a `base_url:` on the client, defaulting to
`http://127.0.0.1:8890`; P5-01 passes the port it picks.** This is a choice of how, so applying the app-builder skill the owner asked for on 2026-12-15 (no technical question goes to the owner) the builder closed it on the
recommendation, which P5-02 (b1de90e) already built. Nothing changes in the code.

### Q-30 How strictly do the recorded fixtures match? (2026-12-15)

| Option | Trade-off |
|---|---|
| **A** Keep VCR's strict matcher (method, URI, body); the client builds payloads in the P0-05 cassettes' key order | the cassettes prove the exact bytes the client sends ← **recommended** |
| **B** Match on method and URI only | robust to key order; a wrong body passes |
| **C** A JSON matcher that ignores key order | robust and checks content; custom code in the test helper |
| **D** Record new cassettes from the client | exact by construction; needs a live server and loses the P0-05 record |

**Default was:** A.

**Answer: the builder's decision, technical (2026-12-15): A: VCR's strict matcher on method, URI and body; the client
builds payloads in the P0-05 cassettes' key order.** This is a choice of how, so applying the app-builder skill the owner asked for on 2026-12-15 (no technical question goes to the owner) the builder closed it on the
recommendation, which P5-02 (b1de90e) already built. Nothing changes in the code.

### Q-31 Which endpoints does the client cover? (2026-12-15)

| Option | Trade-off |
|---|---|
| **A** Only the endpoints with a P0-05 cassette | everything proven by a recording; no way back from a failed server update |
| **B** Those, plus `transfer/import?mode=restore` (verified live in P0-05, covered by the fake app) | the update's rollback (spec/05 §7) has its call; one endpoint without a cassette ← **recommended** |
| **C** The whole Hindsight API | nothing to add later; much of it unused and unverified |
| **D** Only what P5-03 needs now (banks, retain, recall, delete) | smallest; P5-10 adds the rest without fixtures in hand |

**Default was:** B.

**Answer: the builder's decision, technical (2026-12-15): B: the endpoints with a P0-05 cassette plus
`transfer/import?mode=restore`, so an update has its rollback call.** This is a choice of how, so applying the app-builder skill the owner asked for on 2026-12-15 (no technical question goes to the owner) the builder closed
it on the recommendation, which P5-02 (b1de90e) already built. Nothing changes in the code.

### Q-01 How does Brain reach Google? (2026-11-30)

**Answer: Brain never signs in to Google.** The agent's own Google connector does every Google read and write,
focus blocks included. The owner's words: "Borrow the agent's Google connector", and "If the agent can do that for
us, then use the agent's connector here too!" See [ADR-0007](../adr/0007-google-through-the-agents-connector.md),
which supersedes ADR-0005.

Why the question existed: any app that calls Google's APIs itself must be registered with Google. Brain 2 met that
rule in two ways:

- for its own calls, each user registered the app in a Google Cloud project of their own, which J-01 forbids;
- for its reads and opportunity Docs, it borrowed the agent's connector.

ADR-0005 proposed one registration by the maintainer instead. The owner chose the borrowed connector for everything,
so there is no OAuth client, no Google review and no maintainer step.

### Q-02 How does Brain sign in to GitHub for the feedback door? (2026-11-30)

**Answer: a GitHub App.** The owner chose: "GitHub App: click, type a code on github.com; the token can touch only
Brain's repo issues."

- `BVLCQ` registers the app "Brain", with device flow on and Issues read and write, installed only on `BVLCQ/Brain`.
- Brain 2's pasted token is not ported. A classic `public_repo` token, which non-collaborators need, can also push code
  to every public repository its owner can write to.

See [`../spec/06-doors.md`](../spec/06-doors.md) §8 and P6-07.

**Feedback dropped on 2026-12-15 (P-07).** Brain no longer files feedback; the app stays registered because the
Forgejo intake workflow uses it.

**Registered on 2026-12-12.** GitHub app names are global and "Brain" was taken, so the app is **"Brain (BVLCQ)"**
(slug `brain-bvlcq`, App ID 6187293, client ID `Iv23linIAsXI6WOyiisD`; both are public identifiers). Device flow is on,
its permissions are Issues read and write (and the metadata read GitHub adds), it has no webhook and no events, and it
is installed only on `BVLCQ/Brain`. Its private key went straight into the Forgejo secrets `BRAIN_APP_ID` and
`BRAIN_APP_PRIVATE_KEY`; its client secret was not kept (device flow does not use one, and GitHub issues a new one on
request).

### Q-03 Where do local embeddings run? (2026-11-30)

**Answer: LM Studio, installed and wired by the wizard.** The owner: "Because hindsight embedding model isnt the best
for multi-language (pt-br, en-us, es), we must stick to the LM Studio version."

Hindsight's default embedding model (`bge-small-en-v1.5`) is English-only. LM Studio serves `bge-m3` and uses the
machine's GPU. Two consequences:

- P0-05 proves the unattended install (`llmster`, `lms get`, `lms server start`);
- P0-05 also fixes the keyword-search language, which Hindsight sets to English by default.

### Q-04 License and copyright holder (2026-11-30)

**Answer:** MIT, with the owner's full name and "BVLCQ" as the copyright holder. [`../../LICENSE`](../../LICENSE)
holds the exact line. It is the one place the owner's name may appear, and the data gate allows it there only.

### Q-05 When does the team hub publish its API? (2026-11-30)

**Answer:** build only the team hub phase's first task (the contract stub, the fake server and the privacy barrier) and
wait. *(Superseded by Q-23 on 2026-12-11: the team hub client is out of Brain 3's plan, and nothing of it is built.)*

### Q-06 Should the builder pause between phases? (2026-11-30)

**Answer:** no. The builder continues across phases without waiting and stops only at the owner's checkpoints
([`roadmap.md`](roadmap.md)). The owner can still ask for a pause at any phase report.

### Q-07 How does Brain use the local delivery pipeline? (2026-12-04)

The owner set up a local delivery pipeline (Forgejo, one runner per repository, a Hermes reviewer and merge check,
a GitHub mirror, Dokku). Five questions, answered:

1. **Where the code lives:** Forgejo primary; GitHub `BVLCQ/Brain` stays public as a one-way mirror of `main` and the
   tags; the Hermes reviewer replaces Bugbot, and M-04 is rewritten (A-11).
2. **CI the runner cannot do:** every PR gate runs on Brain's Forgejo runner; GitHub Actions keeps only post-merge jobs
   on the mirror: the macOS clean install, the release matrix, the weekly jobs (A-12).
3. **Dokku:** each merge deploys a bakery-demo preview, on the tailnet only; `DEPLOY` stays off until the owner's `go`
   (A-13).
4. **Plan tasks and the pipeline's issue rules:** apply the brief in full, batching plan tasks by scope too (A-14).
5. **Feedback issues:** GitHub Issues stay the public intake; a sweep copies each new one into Forgejo with a link
   back, and comments on GitHub when its fix reaches the mirror (A-15).

The reading of these answers is [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md); the move is task
P0-09.

### Q-08 What happens to Brain 2's changes after the oracle pin? (2026-12-09)

Brain 2 shipped 2.65.1 to 2.69.2 (PRs `#266`–`#275`, 2026-12-02 to 2026-12-08) after the oracle was pinned at
`90a776a`. Three of them are features, against A-04. Three answers:

1. **Closing opportunities in Drive** (2.67.0): kept in Brain 3, as a door action approved per opportunity,
   interactive only (J-08). 2.67.1's rename after a title change comes with it: interactive only, no gate of its
   own, under the door's standing approval.
2. **The oracle** moves to `cedf8dd` (2.69.2), so import parity covers the two new event types
   (`doc.close_approved`, `doc.closed`).
3. **The freeze** is reconfirmed: Brain 2 takes bug fixes only (A-04).

Every change is mapped in [`12-v2-defects-and-fixes.md`](../reference/v2/12-v2-defects-and-fixes.md).

### Q-09 How does the Dokku preview sign in? (2026-12-09)

A-13 puts a bakery-demo preview on the tailnet after every merge, so the owner can check changes from his phone.
The platform's local Dokku has no identity layer (an untrusted local process can forge a header), and Brain's session
needs a user. The preview holds only the bakery demo, so no owner data is at stake. Options:

- **A ← recommended.** The preview starts with `BRAIN_PREVIEW=1`, which signs the demo owner (`voce`) in on arrival. The
  switch exists only when that variable is set, the image carries no real data, and the preview is reachable only
  on the tailnet. Nothing else about the session changes, and `/dev/session` stays development-only.
- **B.** The preview signs in with a one-time link the deployer posts to the owner channel. More work, and the
  link expires.
- **C.** The preview shows only `/release` and `/up`; the owner checks the UI locally. The phone check of A-13
  is lost.
- **D.** No preview: evidence from the PR only.

The work continues on A until he answers. P2-02 (the owner session) builds the sign-in; P0-09 only needs `/release`.

**Answer: A (the owner, 2026-12-12).** The default stands: the preview starts with `BRAIN_PREVIEW=1`, which signs the
demo owner in. P2-02 builds it.

### Q-10 Brain 3 as a Core plus extensions (2026-12-11)

**Answer:** yes. The owner asked for a Hermes-like model: features as plugins, a store, users extending Brain with their
own agents, and hard rules instead of an approval flow. He confirmed every row of the feature map, the declarative
format for everything distributed, the separate catalog repository with automatic merge, official extensions in this
repository, native local extensions in developer mode that come back on after updates, the dependency model, all of
it in 3.0, the wizard step "O que você quer usar" and the product name "Extensões". Recorded as section N of the
decisions, [ADR-0010](../adr/0010-extensions.md) and [spec/11](../spec/11-extensions.md).

### Q-11 Windows: WSL2 or native? (2026-12-11)

**Answer:** A, on 2026-12-11. Windows stays on WSL2, made first class: the wizard installs and checks WSL2, the icon
and the browser live on the Windows side, and CI runs the suite and the clean install on a Windows runner with WSL2.
There is no native Windows build. Recorded in B-05 and N-10; [spec/01](../spec/01-architecture.md) and
[spec/08](../spec/08-install-and-operations.md) §8 follow.

### Q-12 Should Brain be an Electron app? (2026-12-11)

The owner asked whether Brain should open as an Electron app instead of a browser tab.

| Option | Trade-off |
|---|---|
| **A** The icon and the browser (B-03), plus an installable web app (PWA) the wizard offers in a step "Instalar como app" | a window of its own at almost no cost, no ruling reopened; varies a little by browser |
| **B** Tauri, on the system web view | a real native window; a build and signing per platform, an older web view on Linux; reopens B-03 |
| **C** Electron | the most uniform window; about 150 MB of Chromium per release, signing, a native Windows build, Node in the toolchain; reopens B-03 |
| **D** The icon and the browser only | no work; keeps the tab-finding problem |

**Answer:** A, on 2026-12-11. The local service stays as it is, because agents, Auto-sync and backups need it with no
window open. The window is Rails' own PWA, installed by the owner from the browser. Recorded in B-03 and B-13;
[spec/08](../spec/08-install-and-operations.md) §3, §4 and §5 and P8-03 and P8-04 follow.

### Q-22 How does the phone reach Brain? (2026-12-11)

Brain listens on `127.0.0.1` only (B-01), so a phone has no way in. The mobile layout (390 px) exists, but nothing
says who uses it.

| Option | Trade-off |
|---|---|
| **A** No phone: the narrow layout serves small windows; phone access is outside the plan | nothing new is exposed ← **recommended** |
| **B** Optional access from the local network, behind a token | the phone works at home; Brain listens beyond loopback, against B-01 |
| **C** Through the owner's own private network (a tailnet), built in | works anywhere; ties the Core to one vendor |
| **D** A read-only summary through the team hub | no exposure; depends on section I |

**Answer:** A, on 2026-12-11 (Q-23). The app is for the desktop, and the narrow layout serves small windows. Phone
access is outside the plan.

*(Changed by the owner on 2026-12-29, N-14: the phone is in the plan for 3.0, through his own Tailscale network, as an official extension. It
is close to C, with the vendor kept out of the Core, and B-01 stands: Brain still listens on this machine only.)*

### Q-23 Nothing deferred: what happens to the "later" items? (2026-12-11)

The owner ruled that Brain 3 ships complete: a later version only adds, and never changes what shipped. He also asked
that the phases follow the order of execution. The plan still had items marked "later" (N-11), temporary behaviours and
a team hub phase with no API to build on.

**Answer**, on 2026-12-11:

| Item | Answer |
|---|---|
| Team hub client | out of Brain 3's plan; it arrives later as a new extension that only adds, with no stub and no team leg in 3.0 |
| Local decider | built now: MLX on a Mac with Apple Silicon, a hosted decider on every other system (P5-08) |
| Media transcription | the owner's agent transcribes with its own tools; Brain receives the text (G-11) |
| Other memory providers | the Core ships the contract, `hindsight` and the mode `none`; other providers are community extensions, outside the plan |
| Phone access | outside the plan (Q-22) *(in the plan since 2026-12-29, N-14)* |

Recorded as N-11 (rewritten) and N-13. The phases are renumbered in the order of execution: the extension platform
folds into Phases 1 to 4 and 8, the store and catalog become Phase 7, install Phase 8, import and switch Phase 9, and
the team hub phase is removed. The plan has 124 tasks in 11 phases, and `test/static/plan_order_test.rb` refuses a task
that depends on a later one, and a phase file that defers work.

### Q-24 Who holds the mirror's deploy key? (2026-12-12)

ADR-0009 §1 has Brain's `mirror.yml` push to GitHub with a write deploy key kept as a Forgejo secret. Forgejo hands
repository secrets to every run in the repository, including a workflow written on a branch, so a branch that adds a
step can read the key before any review. The platform's rails plan (Q1) saw the same thing for its own mirror (R22).

| Option | Trade-off |
|---|---|
| **A** Keep the design: the key is a repository secret, protected by the review that merges workflow changes | works today; the key is only as safe as that review |
| **B** The platform's host deployer pushes, after running Brain's `script/data-gate` on the range in a container with no network (the platform plan's Q1 A); the key never enters Forgejo | the key stays on the host; needs the platform's gated mirror, and Brain drops `mirror.yml` ← **recommended, and chosen** |
| **C** No mirror push: GitHub stays at its last commit | nothing exposed; the install URL, releases and the post-merge macOS jobs go stale |
| **D** Forgejo's built-in push mirror | nothing gates the range, so ADR-0009 §2 fails |

**Answer: B (the owner, 2026-12-12).** The platform's host deployer pushes the mirror, after running Brain's
`script/data-gate` on the exact range in a container with no network. The deploy key stays on the host and never enters
Forgejo, so no workflow run can read it. Brain drops `mirror.yml` and `script/mirror`: the deployer runs Brain's `script/data-gate`
itself, over GitHub's `main` to the commit, and does the push. This is the platform's own Q1 A (`docs/plans/rails-apps.md`,
in the platform repository). **Shipped on the platform on 2026-12-12** (its PRs #130 and #148): the gated mirror for
`main`, Rails apps only. **On since 2026-12-14:** the deployer also pushes Brain's `v*` tags (platform #186), its deploy
key is on GitHub, and Brain's entry turned the mirror on (platform #192); the first push carried 72 commits after the
gate (reports/phase-0.md §16).

### Q-25 Which identity does Forgejo's merge write on `main`? (2026-12-12)

Forgejo's merge commits are written by its `hermes` user, whose address is `hermes@noreply.<the tailnet host>`: a
domain that names the owner's network. The merge check also merges with a merge commit, where ADR-0009 §3 and the
phase file name a rebase merge with the same SHAs on GitHub. The data gate did not refuse this: run over a range with
those merge commits, it answered "clean", because the tailnet's name is not on the private term list and the gate has no
rule that a commit identity must be on a list.

| Option | Trade-off |
|---|---|
| **A** The platform sets that user's name and public address to the GitHub no-reply identity the owner's own commits carry (`NO_REPLY_ADDRESS` in Forgejo's service settings, or the user's profile), and merges by rebase for Brain | the gate passes with no exception; changes the platform's one Forgejo user for every repo ← **recommended, and chosen** |
| **B** The owner adds the tailnet's name to the private term list, so the gate refuses every such range | one list line; the mirror then never publishes while the identity is the bot's, so it needs A or D as well |
| **C** The mirror rewrites the commits | breaks "the same SHAs on GitHub main" |
| **D** Merge by fast-forward only | no merge commit and no new identity; every PR must be rebased first, by the same user, so the committer is the bot again |

**Answer: A (the owner, 2026-12-12).** The platform sets the `hermes` user's name and public address to the GitHub
no-reply identity the owner's own commits carry, and merges Brain by rebase. This changes the platform's one Forgejo user
for every repository, which the owner accepted. What it needs, all on the platform's side: the user's address made
public on Forgejo (it is hidden today, so Forgejo writes `hermes@noreply.<host>`), Brain's merge style set to rebase in
the merge check (a protected path), and the repository's default merge style. It does **not** reach the 24 commits
already on `main`: that is Q-26. Still wanted whatever the answers: the tailnet's name on the term list, and the gate
failing closed on identities outside an allow-list (F-10).

### Q-26 What happens to the 24 commits already on `main` that carry the platform's identity? (2026-12-12)

Q-25's answer changes who writes **future** merges. It does not touch the commits already on Forgejo's `main`: 24 of
its 74 carry `hermes@noreply.<the tailnet host>` as author or committer. The mirror pushes `main`'s whole range, so the
first push would publish that address, and with it the owner's tailnet name, unless something else deals with them.
(Counted with `git log origin/main --format='%ae %ce'` on 2026-12-12.)

| Option | Trade-off |
|---|---|
| **A** Rewrite those commits once on Forgejo's `main` (author and committer to the GitHub no-reply identity), before the mirror's first push | the same SHAs everywhere afterwards; every SHA cited in the reports and PR bodies changes, open PRs are rebased, and it needs a force-push of a protected branch, which the owner or the platform does, never the builder ← **recommended**, because nothing public depends on those SHAs yet and it never gets cheaper |
| **B** Publish a clean start: GitHub's `main` gets one commit with the tree at the cutover, and the mirror pushes only what follows | no rewrite on Forgejo; GitHub's history is shorter, and its SHAs differ from Forgejo's before the cutover for good, so "the same SHAs" holds only from there on |
| **C** Publish them as they are | nothing to do; the tailnet's name becomes public. The term list (an owner item) would make the gate refuse this, so C only works with the name off the list |
| **D** The mirror rewrites the commits' identities on the way out, for this range only (Q-25's option C) | no change on Forgejo; GitHub and Forgejo disagree on the SHAs of that range, and the rewrite step is code that must never leak |

**Default until the owner answers:** the mirror stays off (`MIRROR_ENABLED` unset, `mirror: null` in the platform's
`apps.yml`). Nothing is published.

**Answer: A (the owner, 2026-12-12), done the same day.** The rewrite ran in a fresh clone over `6f1ed12..main`
(GitHub's `main`, which carried none of them, is untouched): the platform address became the owner's GitHub no-reply
identity on author and committer, nothing else. Checked before the push: the same 82 commits, every tree in the same
order, the same messages, dates, names and parent structure, `6f1ed12` still an ancestor, no tailnet name left in any
identity, and the data gate, run the way the mirror runs it, clean on the new range with the tailnet name on the term
list (and exit 4 on the old range). Forgejo's `main` moved from `624b9d4` to `90a5e52` with a lease on the old SHA,
the branch protection lifted for the push only and restored identical. 59 SHAs changed; the old ones are in
[`../reports/q26-sha-map.txt`](../reports/q26-sha-map.txt), and a bundle of the old `main` is kept on the host. No PR was
open.

### Q-13 Where are areas edited when the Portfólio is off? (2026-12-11)

Areas are Core (N-01, [spec/11](../spec/11-extensions.md) §2), but their only screen is the Áreas tab of the Portfólio,
which the `processes` and `opportunities` extensions bring. With them off, areas have no editor, and "one editor per
fact" rules out a second one.

| Option | Trade-off |
|---|---|
| **A** The one editor is Configurações › Perfil › Áreas; the Portfólio tab lists areas with their numbers and links there | always reachable, one editor; one more click from the Portfólio ← **recommended** |
| **B** The editor stays in the Portfólio tab; with it off, areas are edited only through the CLI and MCP | no new screen; the owner loses areas on screen |
| **C** Áreas becomes its own page under Mais | one editor, but a page for a short list |
| **D** Areas move into the extensions | breaks N-01: tasks and people use areas too |

**Default until the owner answers:** A.

**Answer: A (the owner, 2026-12-14).** Configurações › Perfil › Áreas is the one editor; the Portfólio's Áreas tab lists
the areas with their numbers and links there. Ruling O-01.

### Q-14 Where does the owner ask Brain a question (/ask)? (2026-12-11)

`/ask` is Core ([spec/11](../spec/11-extensions.md) §2), and [spec/05](../spec/05-memory.md) §4 defines its legs, but the
area table in [spec/04](../spec/04-ui.md) §4 gives it no place.

| Option | Trade-off |
|---|---|
| **A** Ir para (Cmd+K) › "Perguntar ao Brain": the answer opens in a panel, each part labelled with its leg and source | reachable from every page with no new nav entry ← **recommended** |
| **B** A page `/perguntar` under Mais | a history of questions in one place; one more page |
| **C** A box on Início | visible, but Início is already dense (E-08) |
| **D** Only through the agent (MCP) | no UI work; the owner without an agent cannot ask |

**Default until the owner answers:** A.

**Answer: A and D (the owner, 2026-12-14), and a conversation, not one prompt.** His words: "under A, we need to be able
to chat back to the agent. Not just ONE prompt, but establish a conversation." Ir para (Cmd+K) › "Perguntar ao Brain"
opens a panel that holds a conversation: each follow-up continues the same thread, and every answer still labels each
part with its leg and source ("Não consta" stays valid). The same conversation is reachable through the agent (MCP).
Ruling O-02, amending K-04.

### Q-15 Where does the owner see reports? (2026-12-11)

The `reports` extension makes the week, recap, person and project reports and the dashboard snapshot
([spec/11](../spec/11-extensions.md) §2), but no route shows them.

| Option | Trade-off |
|---|---|
| **A** A page `/relatorios` under Mais, registered by `reports`: the list, open one, export | one obvious home; gone with the extension ← **recommended** |
| **B** A tab in Planejamento | close to goals, but Planejamento is Core and the tab would come and go |
| **C** Only as documents in Documentos | no new page; reports mix with originals |
| **D** Only as exported files | nothing to read inside Brain |

**Default until the owner answers:** A.

**Answer: A (the owner, 2026-12-14).** A page `/relatorios` under Mais, registered by `reports`: the list, open one,
export. Ruling O-03.

### Q-16 How does the owner import from Brain 2 after the wizard? (2026-12-11)

The import starts from the wizard's Boas-vindas ([spec/09](../spec/09-import-from-v2.md)). Nothing says how to run it
later, for example after starting with the demo.

| Option | Trade-off |
|---|---|
| **A** Configurações › Instância › "Importar do Brain 2", registered by `brain2_import` | always reachable while the extension is on ← **recommended** |
| **B** Only by reopening the wizard at Boas-vindas | no new entry; hard to find |
| **C** Only through the CLI | against L-03 (installing and moving in need no developer) |
| **D** Import once only | the demo path then blocks the import |

**Default until the owner answers:** A.

**Answer: A (the owner, 2026-12-14).** Configurações › Instância › "Importar do Brain 2", registered by `brain2_import`.
Ruling O-04.

### Q-17 Do a turned-off extension's records show in search? (2026-12-11)

Turning an extension off keeps its data (spec/11, R14), but nothing says whether Ir para and search still find it.

| Option | Trade-off |
|---|---|
| **A** They leave search; typing an exact code (`OPP-0003`) opens a page that says the area is off, with "Ligar" | search stays clean, nothing seems lost ← **recommended** |
| **B** They stay in search, marked "desligada" | findable, but they lead to pages that cannot open |
| **C** They leave search, and a code gives "não encontrado" | simplest; the owner may think the data is gone |
| **D** The owner chooses per extension | a setting for a rare case |

**Default until the owner answers:** A.

**Answer: A (the owner, 2026-12-14).** A turned-off extension's records leave search and Ir para; typing an exact code
(`OPP-0003`) opens a page that says the area is off, with "Ligar". Ruling O-05.

### Q-18 What happens to an extension's pending Revisão items when it is turned off? (2026-12-11)

| Option | Trade-off |
|---|---|
| **A** The turn-off dialog counts them ("3 itens esperam você"); they leave the queue and come back when it is turned on | nothing decided by accident, nothing lost ← **recommended** |
| **B** Turning off waits until the queue is empty | safe, but the owner cannot turn it off now |
| **C** They stay in the queue, read-only, marked "extensão desligada" | visible, but not actionable |
| **D** They are discarded with a reason | loses work the agent did |

**Default until the owner answers:** A.

**Answer: A (the owner, 2026-12-14).** The turn-off dialog counts the extension's pending Revisão items ("3 itens
esperam você"); they leave the queue and come back when it is turned on. Ruling O-06.

### Q-19 Does a door come back on when its extension is turned back on? (2026-12-11)

| Option | Trade-off |
|---|---|
| **A** No: the door's consent is asked again | consent always matches what the owner sees now (ADR-0003) ← **recommended** |
| **B** Yes: the earlier consent is restored | one click less; an old consent writes again with no fresh look |
| **C** Restored, with a toast that says so | B with a notice |
| **D** Ask once per door whether to remember | a setting for a rare case |

**Default until the owner answers:** A.

**Answer: B (the owner, 2026-12-14).** When an extension is turned back on, its doors' earlier consent is restored. This
does not touch ADR-0003's item-by-item approval: each door run is still approved on its exact payload; only the door's
switched-on state comes back. Ruling O-07, which amends spec/11 §4's "asks each door's consent" for a turn-back-on.

### Q-20 What is "Mostrar no Finder" called on Linux and Windows? (2026-12-11)

[spec/04](../spec/04-ui.md) §4 names the macOS app; N-10 asks for the same product on all three systems.

| Option | Trade-off |
|---|---|
| **A** "Mostrar na pasta" on every system | one string, true everywhere ← **recommended** |
| **B** The label follows the system: Finder, Explorador de Arquivos, gerenciador de arquivos | familiar words; three strings and a platform switch in the view |
| **C** Drop the action | one less thing to support; the owner loses a quick way to the file |
| **D** Keep "Finder" everywhere | wrong on two systems |

**Default until the owner answers:** A.

**Answer: A (the owner, 2026-12-14).** "Mostrar na pasta" on every system. Ruling O-08.

### Q-21 Do extension pages get number keys? (2026-12-11)

The number keys are 1 to 7 ([`keyboard.md`](../design/keyboard.md)); 5 is the Portfólio. Foco, Relatórios and
user-made pages have none.

| Option | Trade-off |
|---|---|
| **A** No: extension pages live under Mais and in Ir para, and never take a number | keys stay stable whatever is on ← **recommended** |
| **B** 8 and 9 go to the first two extension pages, in install order | faster for two pages; keys move when extensions change |
| **C** The owner assigns 8 and 9 | stable and fast; one more setting |
| **D** Each extension declares its key | collisions between extensions |

**Default until the owner answers:** A.

**Answer: the owner's own option (2026-12-14).** His words: "Allow users to edit the assigned number to each page. We
add a default, but the user is free to change at his will." Every page in the nav has a number key; Brain sets the
defaults and the owner can change any of them. Ruling O-09, amending E-05. The default for an extension page is an
interpretation (see "Interpretations waiting for the owner's nod").
### Q-42 Does a revert of a default-branch commit count as a signal? (2026-12-24)

The git watcher (P4-09b) closes what a default-branch commit cites, and a revert's subject usually cites the same code
(“Reverte “TASK-0146”: o panetone voltou”). Today the revert closes the task again — which has nothing to close, since
it is closed — and a reopen is never the watcher's. But a revert that arrives before its commit was ever watched would
close a task the revert was undoing.

| Option | Trade-off |
|---|---|
| **A** A revert closes, as now | one rule, no message reading; a revert can close a task its own commit was undoing |
| **B** A commit the client wrote as a revert (`Revert “…”`, `Reverte “…”`, `Reverte «…»`, `Reverte ‘…’`) is ignored | honest to what the message says; reading intent out of a subject is guesswork, and “revert” has many spellings |
| **C** A revert proposes in Revisão instead | the owner decides; one more card to read for a commit he already reverted |

**Recommendation: B**, checking the subject for the client's own quoted revert — `Revert "…"`, `Reverte "…"`,
`Reverte «…»`, `Reverte ‘…’`, case-insensitive at the head. A subject with the word and no quote — a task called
"Reverter o panetone" — is still a signal. The safe side of D-01 (what the signal means is unclear is no signal), and
the undo the revert asks for is the owner's one-click Desfazer anyway. **Default until the owner answers: B, built
here (P4-09b).**

### Q-43 What does a fetch started from the page owe “O que o agente fez sozinho”? (2026-12-24)

spec/07 §3 says every autonomous action appears there, but the page lists only what an agent or an Auto-sync run did
(`Event.done_alone`). A fetch run from the owner's own session today closes tasks whose closure is absent from the
page that day. Nothing calls the fetch from the page today (`sources.repos_fetch` is `ui: false`, Auto-sync and the
tokens ask for it), so this ships only when a fetch button does.

| Option | Trade-off |
|---|---|
| **A** The closure is listed there, as the extension's act | spec/07 holds to the letter; “done alone” widens past its name |
| **B** The page never starts a fetch itself | the list and its rule stay as they are; the owner asks the agent or waits for the round |
| **C** A fetch from the page only proposes in Revisão | the owner decides each closure; the watcher's whole point (D-01, one click less) is lost |

**Recommendation: A**, listing the extension's closure with its evidence and Desfazer exactly as an agent's — the
origin stays true either way (the event says `extension`, never the owner), and the undo is the point of D-03.
**Default until the owner answers: the code stays as it is today** (B in practice: nothing on the page starts a
fetch), and the answer is taken before a fetch button ships.

### Q-45 What does a slot's "Testar" ask, on the Memória screen? (2026-12-24)

spec/05 §7 gives each provider row a "Testar", and the pick's prototype shows a job — "Chamar o provedor",
"Conferir a resposta". The pinned Hindsight 1.3 answers `/health` with `status` and `database` only: no endpoint asks
one slot's provider a question and answers its word. What Brain can ask today is the server's own verify checks
(health, store, recall, forget) and, for the decider, one judgement on the two demo tasks
(`Memory::Decider#check`). Part a built the first of these (the options table is in the
[checklist](checklists/P5-10.md)); a real per-slot probe would be a change inside the hindsight extension.

| Option | Trade-off |
|---|---|
| **A** Testar asks what exists today: the server's health, then the check that exercises the slot (store for the LLM, store and recall for the vectors and the reranker); the decider gets its own judgement | honest with the pinned image; a failure names the cause; nothing new in the extension |
| **B** Hindsight gains a per-slot probe (one endpoint that calls the configured provider and answers its word) | the row's promise kept to the letter; a server change, a client method, a cassette, and a new capability to pin |
| **C** Testar runs the whole verify sequence, whatever the row | one job for four names; a row whose slot nothing exercised says it was |
| **D** Testar only validates the configuration | no call, no answer; "respondeu" would be a promise |

**Recommendation: A now; B if the owner wants the provider's own word** — one pinned endpoint, recorded like the
verify checks, and the rows' job steps name it. **Default until the owner answers: A, built here (P5-10a).**

### Q-46 Does Saúde offer to move the local decider back to its own port? (2026-12-24)

The stop exists (P5-10c, ADR-0028), so the port repair (`decider_repair_port`) comes back: the stop, then a start
on the next free port, as the memory server's own port repair does. The decider takes a fallback port only when its
own (8870; 18870 in development) was busy at start — usually another program's — and the move back restarts the
server: a few seconds with no decider, during which agent merges become proposals. The question is whether Saúde
offers that move by itself, the way it offers the other decider repairs, when it sees the decider serving on a
fallback port while its own is free again.

| Option | Trade-off |
|---|---|
| **A** Saúde offers it (by `diagnose`, like the other decider repairs) | the owner sees and decides; the offer sits on the card until he acts; the restart is his |
| **B** The kind exists, offered only when the Memória screen's Servidor card lands (P5-10b) | no proactive offer; a repair defined but not surfaced |
| **C** Brain moves it back by itself, as the system | no restart the owner did not ask for — which is exactly what a repair is not |
| **D** Never move back | a decider off its port forever, for nothing |

**Recommendation: A** — an offer is not an act; the card names the cost ("o decisor reinicia"), and the owner
presses. **Default until the owner answers: A, built here (P5-10c).**

### Q-47 Does Atualizar do servidor de memória ask for confirmation before updating? (2026-12-25)

The pick C draws Atualizar as a ghost button with no dialog, and its one line is "Já está na 1.3.0, a versão fixada
desta versão do Brain" — the case with nothing to update. The update itself (P5-10g's job) restarts the owner's memory
server for a few minutes and has no Desfazer (Q-48).

| Option | Trade-off |
|---|---|
| **A** A dialog with the version there, the version this Brain pins, what is kept before, and what happens if it fails | the owner reads two versions before his memory goes off the air; a relay cannot start it without his dialog |
| B No dialog, one press (as the prototype draws); the promise rides the job's card | faster; a relayed "atualiza a memória" restarts the server with nothing read |
| C No dialog, but only while an update is there to make | a control that comes and goes; the "nothing to update" words are lost |

**Recommendation: A.** **Default until the owner answers: A, built in P5-10h** (the command's birth; the refusal for
"nothing to update" comes before the dialog, from the starter).

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-48 After a successful update, does Brain offer a way back? (2026-12-25)

The previous image stays on the machine and the archives stay until the next update. Going back means restoring the
banks as they were at the update — losing what was written to the memory since.

| Option | Trade-off |
|---|---|
| **A** No way back in the UI: the act is irreversible with that reason; the archives stay until the next update | honest and small; a regretted update is undone by hand from the archives, outside Brain |
| B A "Voltar à versão anterior" that rolls back and restores the archive, refused if anything was written since | a real undo while the archives exist; a second command, its gate and its sweeps (~300 lines, another PR) |
| C "Voltar" rolls the image back only | the old image on the new volumes: maybe not up at all, and the banks are not what they were |

**Recommendation: A.** A failed update restores by itself inside its own run; a successful one is not undone.
**Default until the owner answers: A, built in P5-10g** (the job keeps the archives and says where they are; the
command's `irreversible:` reason is P5-10h's).

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-49 When an update fails and the previous image does not come up either, what may Brain do? (2026-12-25)

The new image moves the server's database forward when it starts; if the previous image cannot run on what it left,
the rollback has no healthy server, and the only way back is the previous image on an **empty** database, the banks
restored from the archives. That empties the memory server's own database — the volumes of the compose project.

| Option | Trade-off |
|---|---|
| **A** Brain stops there: the run says the previous image did not come up and where the archives are; nothing is emptied by itself | never destroys what it cannot promise to rebuild; the owner is down until he decides |
| B The failed-update path empties the server's database, starts the previous image and restores from the archives — its own line in the plan, read before the confirm | comes back by itself; destroys the database on an automatic path, in the one moment things already went wrong |
| C Brain offers it on Saúde as a repair the owner presses ("Restaurar dos arquivos") | the owner decides when he sees it; one more repair to build and test |

**Recommendation: A now, C as a later task; B never by itself.** **Default until the owner answers: A, built in
P5-10g** (the step fails with the words of where the archives are, and the memory bank is never deleted without a
healthy previous server and a whole archive).

### Q-50 Where does the owner change the default folder of the exports? (2026-12-25)

`Preference#export_defaults` holds the folder every export goes to when a kind remembers another, and nothing reads it
before the exports: P3-13 deferred its editor to them, and no screen of the prototype draws a card for it
([`checklists/P6-03.md`](checklists/P6-03.md)).

| Option | Trade-off |
|---|---|
| **A** On Configurações › Portas, beside each door's destination, built by P6-08 under its pick (`cfg-portas` D) | one place for every destination; the folder has no editor until P6-08 lands ← **recommended** |
| B A card on Configurações › Visão geral now (`cfg-visao` C) | sooner; a control the pick does not draw, and a second place for destinations |
| C No editor: the folder stays the `exports` folder in the data folder | nothing to build; a folder the owner cannot move to a synced one |
| D The CLI and MCP set it, as a command | an agent alone could point every export at a folder that uploads |

**Recommendation: A.** **Default until the owner answers: A, built by P6-08**, whose row names it; P6-03c ships the
change behind it (`Preference#change_export_folder`, the owner's in person, with its undo) and no route.

### Q-51 Where is a kind's Drive folder link typed, the prototype drawing only a toggle? (2026-12-25)

The map panel (`mapa` a) draws "Google Drive (pelo agente)" as a toggle and no field, while the destination is a
folder the owner chooses by its link (J-03: "a chosen Google Drive folder"), remembered for each kind.

| Option | Trade-off |
|---|---|
| **A** In the export form itself: a field shown only while the Drive toggle is on (the map panel in P6-03e; the goal tab in P6-04), remembered per kind | the destination is chosen where the export is asked for; one field per form ← **recommended** |
| B Only on Portas, by door (P6-08); the forms just toggle | one place; the owner leaves the record to set it, and a kind cannot have a folder of its own |
| C The agent chooses the folder | a write to a place nobody named; the door's exact payload forbids it |

**Recommendation: A.** **Default until the owner answers: A, built in P6-03d** (the model and the command's `drive`
param) **and P6-03e** (the field).

### Q-52 What does Desfazer do to an export that went to Drive? (2026-12-25)

A new export replaces the older file and keeps the previous version for Desfazer (J-03). On Drive the Markdown is a
Doc rewritten in place (J-09), so the undo has to write the previous version back into the same Doc.

| Option | Trade-off |
|---|---|
| **A** The previous version is written again as a new revision of the same Doc, behind the same approval: the owner confirms what goes back, a relay brings his words, Auto-sync never | one rule for every write to Drive; the dialog says what it cannot restore (a reader who already opened the file saw the new version) ← **recommended** |
| B Desfazer restores the local files only and says that Drive keeps the newer version | no second approval; the two copies disagree, and Brain says so |

**Recommendation: A.** **Default until the owner answers: A, built in P6-03d**, behind the `exact_payload` gate again
(spec/06 §2).

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-53 Where does an installed declarative extension live, and does the sample ship? (2026-12-25)

An extension that an agent writes, or that comes from the catalog, is a folder of text files (no code). Brain needs one
place for the installed ones. The runtime's own test is the `encomendas` sample, which the owner called "só um exemplo
de extensão" ([`checklists/P7-01.md`](checklists/P7-01.md)).

| Option | Trade-off |
|---|---|
| **A** In the data folder, `extensions/<name>/`; the sample only on the demo, installed by `demo:reset` as "local, não listada" | the installed extensions are beside the owner's data and survive an update; the sample never reaches a real Brain ← **recommended** |
| B The same place, and the sample also ships in the release as an official extension | an example to turn on in every Brain; a bakery's order book in the list of someone who has no bakery |
| C In the database, as files kept in rows | one thing to back up; Brain reads the packages at boot, before the database is open |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01b** (the place) **and P7-01f** (the sample).

### Q-54 Are the list, timeline and matrix screens built before an extension uses them? (2026-12-25)

A declarative extension's page is assembled from six components: list, board, detail, form, matrix and timeline. The
sample uses three (board, detail, form), and `reports` (P7-02) two more. Nothing planned uses the matrix, and spec/11
§7 says the runtime is "built only to the level its first real users need".

| Option | Trade-off |
|---|---|
| **A** Board, detail and form in P7-01f; list and timeline in P7-01g, right before `reports`; the matrix with the first extension that needs one | each component is shaped by a page that exists; an agent that asks for a matrix is told there is none yet ← **recommended** |
| B All six now | the kit is whole from the first day; one component is drawn for nobody |
| C Only the sample's three; `reports` builds its own two | one PR fewer; the list and the timeline come out shaped for `reports` alone |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01f and P7-01g.**

### Q-55 Where is a declarative extension's record exported from? (2026-12-25)

An extension declares what its export says (a template). The button, the folder, the replace and the Desfazer are the
export engine's (P6-03), which is being built beside the runtime.

| Option | Trade-off |
|---|---|
| **A** P7-01 registers the kind and renders the template; the button is the export engine's, as for every other export | one way to export, with one folder and one Desfazer; no button on the sample's page until the engine serves it ← **recommended** |
| B P7-01 adds a download of its own meanwhile | a button sooner; a second way to export, with no Desfazer, to be taken out later |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01e** (the kind and the template).

### Q-56 How many cards does a column of a declarative board show? (2026-12-25)

A board draws one column per state, and the last one ("retirada", on the sample) only grows.

| Option | Trade-off |
|---|---|
| **A** 50, then "e mais N", which opens the list once P7-01g builds it | the page stays quick and the count stays true; until the list exists the line is a sentence, not a link ← **recommended** |
| B Every card | nothing hidden; a year of orders on one page |
| C 20 | a shorter page; a busy week no longer fits |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01f.**

### Q-57 Where does the setup's progress live? (2026-12-25)

The wizard has to know where the owner stopped and what is still missing.

- **A** Read from what each step wrote: he exists, he has a shift, an agent is connected: the state never disagrees with what Configurações changed later ← **recommended**
- B A `setup` column on the preferences
- C A `setups` table
- D Read from the events

**Default until the owner answers: A, built by P8-04a.** If not A: B or C: a migration row before the steps still to build. D contradicts ADR-0001.

### Q-58 Where is "como chamar" kept? (2026-12-25)

The prototype asks for a name and for how to be called.

- **A** In the owner's own record (`Person.name`), with the full name on the profile and as an alias of his: both are found by the search, and nothing new is stored ← **recommended**
- B A `called` column on the profile
- C Only one name is asked
- D An alias only

**Default until the owner answers: A, built by P8-04a.** If not A: B: a migration row.

### Q-59 Is a shift required to go on? (2026-12-25)

The step asks who the owner is and when he works.

- **A** Yes, one: the pick's own words, "Cadastre pelo menos um turno de trabalho": focus blocks and Auto-sync's suggested time need it ← **recommended**
- B No, and Rotina reminds him
- C Filled in with seg–sex, 9h–18h
- D May be skipped, with a task

**Default until the owner answers: A, built by P8-04a.** If not A: a small change in the step and its tests.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-60 What reminds the owner of a setup he left unfinished? (2026-12-25)

"Sair e continuar depois" goes to Início, and nothing sends him back by force. The app's icon is no reminder: with a tab of
Brain open, macOS only brings that tab forward. So, whatever the answer, every page has "Continuar a configuração" in the foot
of the sidebar while Brain has no owner (P8-04a).

- **A** The tasks of the steps he skipped, a card on Visão geral, and a banner on Início until Brain knows its owner: he is reminded where he works, without being stopped ← **recommended**
- B The banner until every step is settled
- C The wizard opens at every launch until "Pronto"
- D Nothing but the card

**Default until the owner answers: A, built by P8-04b.** If not A: a small change to those three.

### Q-61 How does the import from Brain 2 appear while its extension is off? (2026-12-25)

`brain2_import` is off on a new install, and Boas-vindas has to offer it (O-04).

- **A** The extension registers a way to begin (`wizard_step … at: :inicio`), shown while it is off; choosing it turns it on: one optional word on a point that exists, and no trace of the import before P9-01 ← **recommended**
- B `brain2_import` is on from the install
- C A new extension point
- D The Core draws the card itself

**Default until the owner answers: A, built by P8-04a.** If not A: C: a wider contract. D goes against N-13 and N-02.

### Q-62 Which sources come checked in Conectores e fontes? (2026-12-25)

N-09 checks the extensions; nothing says what they read.

- **A** None; each shows a suggestion of what to read: nothing is read that he did not choose ← **recommended**
- B Every kind of the extensions that are on
- C Only Gmail and Agenda
- D What the agent says it can read

**Default until the owner answers: A, built by P8-04d.** If not A: P8-04d only.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-63 What happens to an extension he unchecks that is already on? (2026-12-25)

He may come back to "O que você quer usar" later.

- **A** The dialog that turns an extension off opens, as on Extensões: he sees what goes off before it does ← **recommended**
- B It goes off with the rest
- C The wizard only turns on
- D A list to confirm at the end

**Default until the owner answers: A, built by P8-04c.** If not A: P8-04c only.

### Q-64 With "Iniciar com o sistema" off, what does the icon do? (2026-12-25)

The step A máquina lets him turn the start at login off.

- **A** It starts Brain for this session, and the choice stays off: the icon always works, and a choice is never undone by using it ← **recommended**
- B It turns the start at login on again
- C Off also stops Brain now
- D No switch: always on

**Default until the owner answers: A, built by P8-04f.** If not A: P8-04f only. D contradicts spec/08 §4.

### Q-65 When does an open demo end? (2026-12-25)

"Ver a demo" opens a separate Brain with the bakery's data (P-17).

- **A** At "Fechar e apagar", or after four hours: a forgotten demo does not stay running ← **recommended**
- B Only at the button
- C When its tab closes
- D After 30 minutes without use

**Default until the owner answers: A, built by P8-04j.** If not A: P8-04j only. C cannot be told from a reload.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-66 How is the plan's tree approved? (2026-12-25)

The tree of goals, projects and deliverables is a structural gate.

- **A** One gate for the whole tree, which shows every line: he approves what he has just written, once ← **recommended**
- B One per goal
- C One per goal and project
- D Each becomes a proposal in Revisão

**Default until the owner answers: A, built by P8-04h.** If not A: P8-04h only.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-67 Where does the agent's draft of the plan wait? (2026-12-25)

He describes his goals or uploads a file, and the agent drafts the tree.

- **A** As the artifact of what he wrote: it survives a closed window, and writes nothing in the tree ← **recommended**
- B A `plan_drafts` table
- C A proposal in Revisão
- D Only on the page

**Default until the owner answers: A, built by P8-04i.** If not A: B: a migration row before P8-04i.

**2026-12-26:** building it showed that A makes a draft he has not approved searchable and part of memory. P8-04i follows Q-91's A.

### Q-68 What does "Copiar diagnóstico" cover in the wizard? (2026-12-25)

When the memory install fails, he can copy a report to ask for help.

- **A** The failed job's steps and the installer's last run, with the home folder written as `~`: enough to help him, and none of his data ← **recommended**
- B Only the failed job
- C The whole support bundle
- D The last lines of the log

**Default until the owner answers: A, built by P8-04e.** If not A: P8-04e only. D could carry his own text.

### Q-73 Does an extension's skill go to the agent's folder? (2026-12-25)

A skill is a text your agent follows. One that comes in an extension was written by somebody else, or by an agent. Brain
can serve it when the agent asks (an MCP prompt), and can also write it in the agent's folder, where the agent finds it
by itself.

| Option | Trade-off |
|---|---|
| **A** Both: written when you press Conectar, after the page names each extension and says which is not Brain's; taken away at the next Conectar after you turn the extension off | the agent finds the skill with no question asked; what is in its folder passed by you ← **recommended** |
| B Only served when the agent asks | nothing of an extension in the agent's folder; an agent that does not read prompts never sees it |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01b.**

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-74 The files of an extension that is on changed. What happens to it? (2026-12-25)

A declarative extension is a folder of texts on your computer. You read what it brings and turned it on; later the
files are not the same.

| Option | Trade-off |
|---|---|
| **A** It stays on, and the text of its skill goes to no agent until you read it and accept it on its card in Extensões | what an agent follows is always a text you said yes to, and nothing else of the extension stops; one more press after each change ← **recommended** |
| B It goes off whole until you turn it on again | the strictest; its pages and records close for a comma changed in a text |
| C It stays on, with the new text at once | no press; an extension can tell your agent something else with nobody asked |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01b** for a skill, the only thing a package brings
today, a skill that came later included. What P7-06 installs over an extension that is on goes by the same rule. A change is
read at the next start, and what an agent already has in its folder stays as it was until you press Conectar again.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-75 Who turns on a package that brings a skill? (2026-12-25)

A skill in a package is a text by somebody else that your agent will follow. You ruled that you may approve on the page, in the
CLI, or through an agent that relays your words (D-06), and an extension is turned on that way today. Here the agent that
would relay your yes is the one that will follow the text, and what you say yes to is a text that only the page shows you whole.

| Option | Trade-off |
|---|---|
| **A** Only you, on the page, after it shows you the text. The same for a text that changed | nobody can say yes for you to a text you did not read; you have to open Extensões. Applying an update, restoring a backup and uninstalling Brain work like this already ← **recommended** |
| B You, or an agent that relays your words | as D-06 has it everywhere else; Brain cannot tell whether the agent showed you the text |
| C Any agent you are present with, as for an extension with no skill | the quickest; a text can reach your agent with no yes of yours |

**Recommendation: A.** **Default until the owner answers: A, built in P7-01b.** An extension that brings no skill is turned on
as before.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-78 On Windows, does Brain start with Windows, or with WSL? (2026-12-25)

"Iniciar o Brain com o sistema" registers Brain in the Linux that WSL2 runs. Windows does not open WSL2 by itself when you log
in: Brain starts when something opens it, the Brain 3 icon included.

| Option | Trade-off |
|---|---|
| **A** With WSL2, as now, and the screen says so | nothing of Brain's is left in Windows but the icon; until you open the icon, no Auto-sync and no backup run ← **recommended** |
| B With Windows: an entry in Windows' own startup list opens WSL2 | Brain is there as on a Mac; one more thing in Windows to install, keep and take out, and WSL2 takes memory from the login on |

**Recommendation: A.** **Default until the owner answers: A, built in P8-04f.** If B: a row of its own, after P8-08 has a
Windows machine to try it on.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-91 Where does the agent's draft of the plan wait, now that an artifact would go to memory? (2026-12-26, replaces Q-67)

He describes his goals or uploads a file, and the agent drafts the tree. Q-67 recommended keeping the draft as the artifact of what he
wrote. But an artifact is searched and goes to memory, so a draft you never approved would be answered back as knowledge; and each
document has only one, so Pedir de novo would have nowhere to go.

- **A** On the job that made it: it survives a closed window, is in no search and no memory, and goes once the tree is made ← **recommended**
- B As the document's artifact, searched and remembered before you approve it
- C A table of drafts, which keeps every one you asked for
- D Only on the page: closing the window loses it

**Default until the owner answers: A, built by P8-04i.** If B or D: P8-04i's `Setup::PlanDraft` only. If C: a migration row first.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-93 Do Slack, Jira and Granola come on by themselves for the sources you already have? (2026-12-26)

Until now you could list a Slack, Jira or Granola source on Fontes, but nothing in Brain read it: the card said "extensão
desligada · fontes paradas", and there was no extension to turn on. Now there is one for each. The sources you have stay as
they are, with the same name and settings.

| Option | Trade-off |
|---|---|
| **A** They stay off, and the card on Fontes has "Ligar Slack" beside the sources | nothing starts that you did not start; one press for each of the three ← **recommended** |
| B The upgrade turns on the extension of each kind you already have a source of | no press; but Brain turns on something you never turned on, and until you name each source's read tools Saúde would ask you for them |
| C They stay off, and Revisão asks you once | you do not have to open Fontes to find out; one more item in Revisão for something you may not want |

Importing from Brain 2 is another case: it turns on the extensions of the sources it brings, as you ruled (N-09).

**Recommendation: A.** **Default until the owner answers: A, built in P4-13c.** If B or C: a small row of its own.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-99 In Goals e projetos, does the setup say "Goal" or "Objetivo"? (2026-12-26)

The legend of the plan's step is your text, "Goal · objetivo grande → Projeto · como chegar lá → Entregável · o que sai pronto". The
fields right under it say "Objetivo", as the rest of Brain does, so the same thing has two names on one page.

| Option | Trade-off |
|---|---|
| **A** As it is: "Goal" in your legend, "Objetivo" in the fields | your text stays to the letter, and the legend itself says that a Goal is an "objetivo grande" ← **recommended** |
| B "Objetivo" in both; the legend becomes "Objetivo · aonde você quer chegar" | one word on the page; your text changes, and the step's name, "Goals e projetos", keeps the other word |
| C "Goal" in both | one word on the page and in the step's name; every other page of Brain still says "objetivo" |

**Recommendation: A.** **Default until the owner answers: A, what is on `main`.** If B or C: a change of words in
`config/locales/pt-BR/setup.yml` and the tests that quote them.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-103 Do you still type a source's short name? (2026-12-26)

A source now says what to read in your words ("o canal dos sócios"), and Fontes shows it by them. It also has a short name, such as
`slack-socios`, which the agent files each reading under. Your picks for Fontes and for the setup draw only the first field.

| Option | Trade-off |
|---|---|
| **A** You type both, one under the other | you choose the name that refusals and Saúde use; one more field, with a rule of its own (no spaces, no accents) ← **recommended** |
| B Brain makes the short name from your words, and you never type it | one field, as in your picks; the name may come out long or odd, and it stays the same when you change the words |
| C As B, but the short name shows filled in, for you to change before you save | one field to type and one to look at |

**Recommendation: A.** **Default until the owner answers: A, built in P4-13d.** If B or C: a small change to Nova fonte and to the
setup's step; the sources you have keep their names.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-105 Do you want to change how much focus Brain plans in a day? (2026-12-26)

Foco works your week out with Brain 2's numbers: at most 3 hours of focus a day, blocks of 30 minutes to 2 hours, and 10 minutes
free beside each commitment. You can move or resize any block, but the next Recalcular uses the same numbers.

| Option | Trade-off |
|---|---|
| **A** They stay as they are, written on the page | nothing to set up, and the numbers you already know; a week that asks for 5 hours a day is adjusted block by block ← **recommended**, until you miss it |
| B "Horas de foco por dia" on Rotina, beside your shifts | the one number people change most; one more field there |
| C A settings panel of Foco's, with the three numbers | everything can change; three settings to understand before the first plan |
| D A number for each shift | the night shift can have less focus than the morning; the most to fill in |

**Recommendation: A.** **Default until the owner answers: A, built in P6-02b.** If B: a small row of its own.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-110 What is the memory mode without an LLM called, now that part of it can run outside? (2026-12-26)

The screen called it "embed (local)" and said "nada sai". You ruled both that this mode sends nothing out (H-01) and that each part
of memory may use a provider here or outside (H-07). With the vectors made by OpenAI, say, the text of your documents does leave, so
the name was not true. The card now says what leaves and to where, in every mode; only the name is left to you.

| Option | Trade-off |
|---|---|
| **A** "embed" | short, the name your prototype uses, and true whatever you choose; the card under it says what leaves ← **recommended** |
| B "embed (local)" while nothing leaves, "embed" when something does | the name itself tells you; but the same mode changes its name when you change a provider |
| C "embed (sem LLM)" | says what sets it apart from the full mode; longer, and "LLM" is one more word to know |

**Recommendation: A.** **Default until the owner answers: A, built with #407.** If B or C: one word in `config/locales/pt-BR.yml`
(B also asks what leaves) and the tests that quote it.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-113 Does each extension's routine have a switch of its own on Rotina? (2026-12-26)

An extension may add a step to Auto-sync: a check it does by itself on each round. Today a step stops when you turn its extension
off, or when you turn Auto-sync off. There is no way to keep the extension and stop only its step.

| Option | Trade-off |
|---|---|
| **A** As it is: the step goes with its extension | one switch for each thing; to stop a step you lose the extension's pages and commands until you turn it on again ← **recommended** |
| B A switch beside each extension's step, on Rotina | you choose step by step; one more setting to keep in mind, and a page that has to be drawn for you to pick |

**Recommendation: A**, since a step of these extensions can only read today, so it costs you nothing to leave it on. **Default until the owner answers: A, built in P7-01e.** If B:
a new control on Rotina, drawn in the prototype first, for the steps of every extension.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-115 How many old versions of a goal's export does Auto-sync keep? (2026-12-27)

When a goal you exported changes, Auto-sync writes its files again. The version it replaces goes to `.previous/`, in the same folder,
so that Desfazer can bring it back. Each is about 219 KB, and Brain deletes none of them. A goal that changes every day adds about
80 MB in a year.

| Option | Trade-off |
|---|---|
| **A** All of them, as for the exports you make yourself | every Desfazer works, however old; the folder grows, and you empty it when you like ← **recommended** |
| B Auto-sync's own versions go after 30 days; yours stay | the folder stops growing; Brain deletes files in your folder by itself, and an old Desfazer says the version is gone |
| C Auto-sync refreshes each goal at most once a day | at most one version a day; the file may be some hours behind the goal |

**Recommendation: A.** **Default until the owner answers: A, built in P6-04.** If B: a small row of its own. If C: a line in
`Export::Refresh`.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-121 When you turn on an extension, does its skill go by itself to the agents already connected? (2026-12-27)

Slack, Jira, Granola and Google each bring a skill: a text, written by Brain, that tells your agent how to read that source. An agent
connected to Brain finds it among Brain's prompts. The copy in the agent's own folder, which it follows without asking
Brain, is written when you press Conectar or run `brain skill install`. In the setup, the step that connects the agent comes
before the one that turns the extensions on, so that copy is usually missing at first.

| Option | Trade-off |
|---|---|
| **A** Only by Conectar or `brain skill install`; Agentes lists the ones the agent does not have yet | nothing is written outside Brain without your press; you disconnect and connect the agent once more, or run the command, after turning one on ← **recommended** |
| B Turning one on writes it in the folder of every connected agent, and turning it off takes it away | nothing left to press; a switch in Brain then changes files in your agents' folders |
| C As A, and Saúde warns while one is missing | harder to miss; one more warning for something that still works through the prompts |

**Recommendation: A.** **Default until the owner answers: A, built in P4-13f.** If B or C: a small row of its own.

**Shown to the owner on 2026-12-28 with what was built; he changed nothing.**

### Q-124 May the week's report be made by itself, while nobody is there? (2026-12-28)

The screen you picked for Relatórios has a card for a weekly routine: every Monday, last week's report is there when you open Brain. Today
a routine of an extension only reads, since Auto-sync never writes what an extension keeps while nobody is there.

| Option | Trade-off |
|---|---|
| **A** Yes, for a report of Brain's own numbers and nothing else: each one is in the activity with Desfazer, and the comment stays yours | the week is ready on Monday; Brain writes one record with nobody there ← **recommended** |
| B No: Início offers it with one press on Monday | nothing is written without you; one press a week |
| C Yes, and an agent writes the comment too | the week comes told in words; a text you did not ask for, under your numbers |

**Recommendation: A.** **Default until the owner answers: no routine; Gerar makes it. P7-02d builds the answer.**

### Q-132 From which sites may you install an extension that nobody checked? (2026-12-28)

Besides the store, you can install an extension from a folder of your computer or from the address of a public Git repository. Brain
reads the files, shows what the extension asks for, says that nobody checked it, and installs only when you press. The site of the address you
write learns your connection's address and which repository you asked for.

| Option | Trade-off |
|---|---|
| **A** Any public `https` address you write | a friend's or a company's own Git site works; Brain connects to a site it does not know, only when you press and never inside your network ← **recommended** |
| B GitHub only | one known site, the same as the store's; whoever publishes elsewhere sends you the folder |
| C GitHub, GitLab and Codeberg | the usual sites; a list somebody has to keep |
| D No address, only a folder | Brain connects to nobody for this; you download the files yourself first |

**Recommendation: A**, since the site is not what makes an extension safe: Brain judges the files the same way, and they run no program. **Default until the owner answers: A, built in P7-06b.** If B or C: a
short list in `Outbound::Policy`. If D: the field takes only a folder.

### Q-144 What may your phone do in Brain? (2026-12-29)

You decided that your phone reaches Brain, once you authorise it at the computer (N-14). What is open is what it may do there. A phone goes
in a pocket, is lent, and gets lost. Until you take its access away, whoever unlocks it does whatever Brain lets a phone do.

In every option the phone reads your pages, History says what was done from it, and some things stay at the computer always: authorising
another phone, the keys, the backup, extensions, and removing Brain.

| Option | Trade-off |
|---|---|
| **A** It reads, creates and finishes: new tasks and notes, a task's date, done, reopened, and answers to your agent's questions. Sending or publishing outside, changing the plan and changing settings say "Faça no computador" | the day is taken care of away from the desk; a lost phone can touch tasks, each with Desfazer, and nothing leaves Brain. A document that waits for your yes waits until you are back ← **recommended** |
| **B** It only reads | the least a lost phone can do; a task you remember in the street has to wait, or goes somewhere else |
| **C** All you do at the computer, but for that list. Sending outside asks for the phone's own lock (face, finger or code) each time | nothing waits for you; what goes out does not come back, read on a small screen, and it is more to build |

**Recommendation: A.** What goes wrong in it comes back with one press. **Default until the owner answers: A, built in P8-15.** If B: the list is empty and the phone's
pages have no buttons that write. If C: a task of its own, before P8-18, for the phone's lock; the list grows.

### Q-145 In full mode, does the memory's LLM wait for your yes before it reads for the first time? (2026-12-29)

In full mode, the LLM you chose reads your documents and draws facts from them, with your key. Brain now shows an estimate of what that costs.
When there are documents already, nothing is read before you see it and say yes. What is open is a memory that starts in full mode, with
nothing in it yet: right after the install, or after a move from Brain 2.

| Option | Trade-off |
|---|---|
| **A** It always waits: Brain keeps your documents whole, and Memória asks for your yes, with the cost | no surprise on the bill; one more press before full mode does what it says ← **recommended** |
| **B** It starts by itself when the memory is empty | full mode works from the first minute; with many documents, the first bill comes without a number before it |
| **C** It starts by itself up to an amount you set, and asks above it | little costs pass, big ones ask; one more setting to keep |
| **D** The form that turns full mode on shows the estimate, and its button is the yes | one press in all; the form takes longer to open, and gets longer to read |

**Recommendation: A.** The yes is asked once, and from then on what you write is read as it comes. **Default until the owner answers: A, built in P5-13.** If B: an empty
bank counts as said yes to. If C: a setting on Memória, by the month's cost. If D: the preview goes into the mode's form.

### Q-147 What becomes of Macs with an Intel processor when GitHub stops lending machines for them? (2026-12-29)

Brain now installs on a Mac with an Intel processor. Each version for them is made on an Intel machine that GitHub lends for free. GitHub turns
the one Brain uses off on **29 November 2027**, with days off from the 1st. It has a newer one, with no end announced, and said in 2025 that it means to stop with
Intel altogether around then. Apple no longer makes these Macs. From that day a version either is made some other way, or does not come out for them.

| Option | Trade-off |
|---|---|
| **A** Go on while GitHub lends one, moving to the newer machine before November 2027. When that ends too, Intel Macs stay on their last version, and a notice in Brain says so months before | nothing to pay or to keep; one day those Macs get no more fixes, security's included ← **recommended** |
| B Keep an Intel Mac of yours to make them | Intel goes on as long as you want; a machine to buy, keep on and update |
| C On Intel Macs, Brain runs inside a container | no Intel machine needed; whoever uses one has to install a container program first, and it is a second way to install to keep working |
| D Stop now: the installer refuses Intel Macs again | one platform less to make and to test; those Macs have no Brain |

**Recommendation: A.** **Default until the owner answers: A's first half, built in P8-11:** Intel versions come out with the others, on the machine that ends in
November 2027. If nobody moves it before that, no version comes out for any system, since a release waits for all four. The move and the notice are a
small row of their own, for the first half of 2027. If D: the platform leaves the release, and the refusal comes back.

### Q-148 When you switch, does Brain 2's memory server stop too? (2026-12-30)

Brain 2's memory runs in a container of its own. The switch stops what Brain 2 does by itself and closes its screen, and leaves this server as it is. When it is on it
takes memory of the computer.

| Option | Trade-off |
|---|---|
| **A** It stays on, and the switch says so before your yes | nothing of the memory is touched, and going back is at once; it goes on using the computer until you turn it off ← **recommended** |
| **B** The switch stops it, and going back starts it | the computer rests; one more thing to put back, and Brain would command a container it did not make |
| **C** The switch asks, with a box in the same window | your choice each time; one more thing to read |
| **D** Brain offers to stop it a month after the switch, if you did not go back | rests in the end; a notice about something you may have forgotten |

**Recommendation: A.** **Default until the owner answers: A, built in P9-03a.** If B or C: a step of the switch, with its way back, in P9-03d, which works on memory.

### Q-152 When a list gets very long, does the page show it whole? (2026-12-31)

With what Brain shows by itself made fast (P10-04a), what is left of a slow page is the page: it draws every item there is, and somebody with years of records
has thousands. Measured with generated data of 20,000 tasks, on this Mac, with the time Brain takes to make the page and its size:

| Page | What it draws whole | At 1,000 tasks | At 20,000 tasks |
|---|---|---|---|
| Decisões, and a decision opened in it | every decision | 26 ms, 249 KB | 432 ms, 4.3 MB |
| Documentos, the news | every document you have not marked as seen | 30 ms, 84 KB | 315 ms, 914 KB |
| Your own page in Pessoas | the code of every decision of yours | 16 ms, 161 KB | 120 ms, 2.5 MB |
| Perguntas | every conversation | 13 ms, 81 KB | 106 ms, 988 KB |
| A task | every note of it | 14 ms, 82 KB | 76 ms, 919 KB |
| An agent that asks for every task, the closed ones too | every task | 89 ms, 733 KB | 1896 ms, 14.7 MB |

The server makes each page in less than half a second even then; the agent's list is the one that takes two. What the browser takes to draw several megabytes is not in these numbers.

| Option | Trade-off |
|---|---|
| **A** As it is | everything is there and the browser's own search finds it; these pages get heavier each year |
| **B** Each of these lists shows its newest 200 and says how many there are, as "Todos" of Documentos does today | always light; an older one opens from the search, ⌘K or a filter ← **recommended** |
| **C** Pages of 50, with "mais antigas" at the end | light as well; more presses, and a list is never seen whole |
| **D** By period: this year, with the years before in a menu | reads well in Decisões; in notes and conversations a year says little |

**Recommendation: B.** **Default until the owner answers: A**, since each of these pages shows today what he approved. If B, C or D: a row of its own, with the same limit in
what an agent asks (`brain_decisions`, `brain_actions` with the closed ones), which would say how many it left out.

### Q-153 When an agent brings your yes, which words count? (2026-12-31)

Where Brain asks for your yes to one thing (accepting a proposal, opening a door), an agent may bring it only as your whole answer, and only `ok` or `aprovo` pass, as in Brain 2.
In the run of P4-15 the answer "ok, pode fechar a das receitas" was refused, and the agent had to ask again for one of the two words. An act with no gate, such as closing a task,
takes any words of yours.

| Option | Trade-off |
|---|---|
| **A** Only `ok` or `aprovo`, alone | nobody reads a yes into a sentence; you sometimes answer twice ← **recommended** |
| **B** An answer that starts with one of them | talks as people do; "ok, mas espere até sexta" would open the gate |
| **C** Also `sim`, `pode` and `confirmo`, each alone | fewer second askings, and still no sentence is read |
| **D** Any words, as the agent understands them | never asked twice; the agent decides what you meant, which is what the gate is there to stop |

**Recommendation: A.** **Default until the owner answers: A, as built.** C is one line in `Approval::WORDS` and its tests.

### Q-154 May an agent take back, alone, what it opened itself? (2026-12-31)

An agent that opens a task or an idea by mistake cannot take it back: dropping a task and moving an idea are yours, so it proposes, and you answer in Revisão. In the run of P4-15 two
probes of the agent (TASK-0014 and OPP-0007 of the demo) were left waiting for you that way. This asks whether it may drop, by itself, a task or an idea that it opened and that nobody
has touched since: not you, not another agent, not a round of Auto-sync. In B, C and D the record is kept as dropped, "O que o agente fez sozinho" lists it, and Desfazer brings it back.

| Option | Trade-off |
|---|---|
| **A** It proposes, and you answer, as today | nothing leaves your lists without you; its slips take a press of yours each |
| **B** It takes it back alone, on any day, while nobody touched it | no slip reaches you; a task you read last week and counted on may be gone from the list, for reading is no touch |
| **C** The same, only on the day it opened it ← **recommended** | slips are nearly always seen in the same conversation, and what stood until the next day stays yours |
| **D** As C, and only what it opened without your words: what you asked it to open stays yours | the safest of the three; a task you asked for and it opened twice still waits for you |

**Recommendation: C.** **Default until the owner answers: A, as today**, and nothing of this is built. It changes what an agent does alone, so the answer goes to ADR-0003 and to Limites dos agentes, with a switch of its own.
