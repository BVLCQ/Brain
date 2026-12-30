# 0013 — The readings of routed recall

**Status:** accepted (interpretation of K-04, I-07, spec/05 §4 and §6, spec/11 §4, P5-05). The owner may overrule any
item; each names its fallback. **Amended** on 2026-12-28 with what P5-10i measured live (items 1, 5 and 7), and with
P5-10j's rule for the knowledge bank (item 5), and on 2026-12-30 with what a "não" denies (item 8, issue 421).

## Context

P5-05 ports Brain 2's router, recall hook and `recall_rank` (`route.py`, `recall_context.py`, `recall_rank.py`) onto
Hindsight 1.3 and the memory-provider contract. Brain 2's numbers were tuned for its own server and its own store; some
do not carry over, and some of its behaviour has no counterpart in Brain 3. K-04 makes "Não consta" a valid answer and
asks every part to cite its source; inventing memory is the one error Brain may not make.

## Decision

1. **The abstention threshold is 0.40, on the memory bank's semantic similarity**, not Brain 2's 0.62. Measured again on
   Hindsight 1.3 with `bge-m3` over the P0-05 corpus (`test/vcr_cassettes/hindsight/bank_lifecycle.yml`), the right
   first result scores 0.411, 0.578 and 0.648 on the three recorded questions, so 0.62 would abstain on two of them. But
   wrong documents on the same recordings score up to 0.557 (SRC-0008 for "scheduling deliveries"), and how close a
   question nothing answers lands is not recorded: that the cut abstains for such a question is unproven until the live
   re-measure (P5-01's real-machine checks). A leg whose results carry no score (the knowledge bank's search) keeps the
   server's order and is not cut. *Fallback:* 0.62, Brain 2's, which abstains more often and answers less.
2. **2 s for each provider leg, the legs in sequence**, so a question waits at most about 4 s on the banks. Each wait of a
   call (connect, write, each read) is a socket timeout of at most the time left, and no call starts after the deadline;
   the whole call is not bounded, so a server that drips its answer can stretch one call past it. P0-05 measured warm
   calls at 20–38 ms; the margin is for a cold embedding model. *Fallback:* the legs in parallel, or a whole-call bound
   (a watchdog that closes the socket), or a shorter deadline once a live measure (P5-01's real-machine checks) allows.
3. **A bank result's label, date and supersession come from the record its code names** (`Memory::Source`: an
   original's artifact, a decision, a win), not from the bank, whose date is when Brain sent the document. A code that
   names no standing record is never cited. *Fallback:* the bank's own label and date for a result with no record.
4. **Brain 2's `memory supersede` command and its JSON store are not ported.** Brain 3 reads supersession from the
   decisions (`superseded_by`), the one place it is recorded. *Fallback:* a supersession command over a table of its
   own, if the owner wants to mark memory that no decision covers.
5. **Recall may not abstain on a real server yet.** A real nearest-neighbour search always returns its nearest
   documents. Hindsight's knowledge search gives them no score, so that leg cannot abstain at all; the memory leg cuts
   at 0.40, which a wrong document has passed (item 1). So for a question nothing in the banks answers, recall can
   still cite the nearest documents (`router_test.rb`, "cites the nearest documents for an unrelated question…",
   with the fake Hindsight's `nearest:` mode at the worst recorded wrong score). Every part still cites a standing
   record, but it is a known gap, tracked in the P5-05 checklist. A lexical gate (keep a result only if it shares a word
   with the question) was not taken: it would be a heuristic of Brain's own that drops exactly what semantic search is
   for. *Fallback and follow-up:* measure live (after P5-01) where unrelated questions land and whether the knowledge
   search with reranking returns a score, then set the cut on that; failing that, ask the knowledge bank only for a
   question the memory leg answered or one asking for a document.
6. **The dossier's excerpts are cut at the same threshold**, before they are matched to the documents the records tie
   to the subject, and the bank is asked by the subject's name. A name alone may score low on real `bge-m3`.
   *Fallback:* the linked-code filter alone, with no threshold.
7. **Age only orders results about equally close to the question** (#367). Similarity says whether a document answers;
   age says which of two that answer is still so. Brain 2 multiplied them, so with enough days any lead was gone, and of
   P0-05's recorded answers "scheduling deliveries" cited an unrelated minute (a decision, which never decays) before the
   supplier's note from its 16th day on. Brain 3 takes from the similarity at most 0.05 (`Memory::Ranking::AGE_WEIGHT`), by
   the same half-life and classes: whatever their ages and classes, no result comes before one that is closer by more than
   that. The size is read from all the recorded answers, not from that question: the right document leads the nearest wrong
   one by 0.080, 0.089 and 0.091, and most wrong ones are about 0.01 apart. Three questions are few, so P5-10i's recordings
   measure it again. A class read from a word ("decidimos") may still be wrong, and now costs at most the same 0.05.
   *Fallback:* no age at all in the order (the date is on each result), or Brain 2's product.
8. **A question that names somebody or something is never answered with somebody else's task** (#368). Brain 2 filled the
   lines left with anyone's overdue tasks, each naming its owner; to "quando vence o orçamento do Caio-demo?" that was one
   unrelated task and never his own, which was not late yet. K-04 has an answer for having none. So:
   - **How a question is made says whether it asks for a list or of one thing**, not which words it has: no list of everyday words
     ends. "O que", "quais", "quem", "algo" or "tem…", and the plurals ("pendências", "tarefas", "prazos"), ask for a list.
   - **A list is anyone's** ("me passa o que está atrasado", "o que falta entregar?"), unless it names a thing on purpose: by a
     preposition ("na reforma", "do aluguel"), or by "quais" or an article when a title of Brain's has that word ("quais contas").
     Any other word is said in passing: it brings the records that have it to the front ("o que falta pagar?") and never empties the list.
   - **A question of one thing** ("o aluguel está atrasado?", "quando vence o IR?") needs a record that has it.
   - **With a thing or a person, only a record that has it is cited:** its title has **every** word said of the thing, whatever its
     length ("IR", "NF 42"), its plural or its act ("pagamento" is of "pagar"), and it is of the person, by its owner or by its title.
     **Else "Não consta".** Somebody unknown ("Fulano") is a thing no record has, and is never read as anyone; in a list too, when the name
     has its capital and comes after an article or a preposition ("o que o Fulano tem pendente?"). In small letters after an article, or with
     nothing before it ("fulano tem algo atrasado?"), it cannot be told from any other word said in passing, and the list is anyone's.
   - **What is left out is left out.** Who or what follows "fora", "tirando", "menos", "exceto", "além de" or "sem ser", and whoever or
     whatever a "não" denies ("que não é meu", "que não seja o gás", "mas não o gás"), is taken from the list. A "não" of the state or of
     something not done yet keeps who is named ("o que a Marina-demo não terminou?"). After any other "não" ("não depende da Marina-demo",
     "não quero saber do gás") the list is anyone's: what may be unwanted is never the whole answer.
   - **Where he works narrows nothing:** "na padaria", "no escritório", or the name his role gives it ("sócio-padeiro na Forno & Farinha"), are read as "na empresa". So is the
     name of one of his areas or of a page of Brain's ("no financeiro"), unless a title has the word, and then it names that. A place that
     goes on to another word ("na loja do centro") is a thing. Of one thing, the place only tells two alike apart ("o aluguel da loja").
   - A slip of one letter in the words that ask ("atrazado") is read as meant. In the thing itself none is ("contratto"), since "contato" is
     no slip of "contrato": it is a thing no record has.
   - "Meu", "minha", "eu" and "para mim" are the owner, unless somebody else is named.
   - A person is found by a whole name of any length, by a first name, or by another word of the name written with its capital. A word in
     small letters that a title has as a common word is the thing ("quando vence a luz?"). One that two people share names both, each on the line
     of their own task, and the banks are asked by neither's names.
   - The state asked decides what may answer: for a date, what is open with one, late or not; for "o que está atrasado…", what is
     late; for "o aluguel está atrasado?", that one with its date; for what is done, closed ones too. A deliverable, a
     project and a goal count as a task does.

   A thing said in other words ("o imposto" of the task "Enviar o IR") is missed, which is said, where half a match would cite another
   thing. A project is still named by most of its words when its state is asked, as people name one.
   *Fallback:* anyone's overdue tasks after the person's, as before.

## Consequences

- An unrelated question gets nothing from the record leg, but may still get the banks' nearest excerpts (item 5) until
  the follow-up lands; every such part still cites a standing record, labelled from it.
- The recall hook (P5-06) passes shorter deadlines through the same `Brain::Extensions.deadline`.
- The threshold, the deadlines and item 5 are measured again on a live server once P5-01's real-machine checks run.

## Amendment (2026-12-28, P5-10i): items 1, 5 and 7 measured on a live server

`bin/rails memory:eval` asked the pinned Hindsight 1.3.0, with `bge-m3`, P0-05's 13 questions and 12 that nothing in the
bank answers, written before any score was seen: some near the bakery and some far from it, in few words or as a whole question,
in three languages. The memory bank held P0-05's nine documents, and the knowledge bank its playbook. The answers are in
`test/vcr_cassettes/hindsight/recall_eval.yml`; two runs in a row gave the same scores, and the three questions recorded on
2026-12-01 score as they did then.

**Item 1, the cut stays at 0.40.** The right document scores from 0.411 to 0.648. The nearest document to a question nothing
answers scores 0.450, 0.432 (three times), 0.416, 0.414, 0.405, 0.401, 0.347, 0.342 and 0.314, and one question got no document,
since the server leaves out what is under about 0.30. The two ranges overlap, so no cut tells them all apart:

| Cut | Right document kept, of 13 | Memory leg answers nothing, of 12 |
|---|---|---|
| 0.35 to 0.40 | 13 | 4 |
| 0.41 | 13 | 6 |
| 0.42 and 0.43 | 11 | 8 |
| 0.44 | 10 | 11 |
| 0.45 to 0.47 | 10 | 12 |
| 0.62 (Brain 2's) | 1 | 12 |

0.41 looks better by two questions, but it stands 0.0006 under a right answer ("coracao manteiga"), on the same 25 questions it
would be chosen by: that is a fit to them, not a measure. From 0.42 on, Brain says "Não consta" of what a document does say.
*Fallback:* 0.45, if the owner prefers silence to a near miss: nothing for all 12, and 3 of the 13 right answers lost.

**Item 5, the gap is the knowledge leg, and it is wider than was thought.** The knowledge search answered every one of the 25
questions with the one document it holds, and gives no score, with `enable_reranking` or without it (the slim image's
reranker is `rrf`). There is nothing to cut on. So with one reference document in the knowledge bank, recall as a whole says "Não consta" to
**none of the 12**, though the memory leg alone does to 4. Every part still cites a standing record. This item's own follow-up is
what is left: ask the knowledge bank only for a question the memory leg answered, or one asking for a document. It changes what the
router answers, so it is not built here: it is P5-10j.

**Item 7, the most age takes is 0.005, not 0.05.** Over the 13 questions the right document leads the nearest wrong one by 0.007,
0.017, 0.024, 0.039, and from 0.076 to 0.161. Asked of the recording again, with the documents from 13 days to five years old:

| Most that age takes | Lost as all the documents age together | Lost when the right one alone is old |
|---|---|---|
| 0.05 | 3, or 0 with one class for all | 3, or 4 with one class for all |
| 0.02 | 2, or 0 | 2 |
| 0.01 | 0 | 1 |
| 0.005 | 0 | 0 |

- **The first column is a guessed class, not the weight alone.** SRC-0001 ("decidimos renegociar") and SRC-0002 ("Decisão registrada")
  are plain originals, and `Ranking.class_of_words` reads both as decisions, which never age. With 0.05, "aprovando receitas" cited
  SRC-0002 first from the 22nd day on, "reunion produccion" SRC-0001 from the 27th and "panaderia artesanal" SRC-0002 from the 43rd.
  With every original aging alike, none of the 13 is lost at any weight up to 0.05.
- **The second column is the weight.** There one class for all changes nothing for the better: SRC-0002 then ages too, and "decisao
  fermentacao paes" is the fourth.
- **0.005 is chosen on the same 13 questions**, 0.0016 under the smallest lead. The gold set has no pair where a newer document should
  win, so what age is good for was not measured, only what it costs.
- **What it does to him:** an outdated version that is slightly closer in its words comes before the newer one, unless it is marked as
  superseded. Its date is shown.

The rule stands: no result comes before one that is closer by more than age may take. *Fallback:* 0.05, with the losses above. *The other way to
get the weight back up:* an original's class is not read from its words, which ends the first column's losses and leaves the second's to weigh.
*For the next recording:* one pair of an old and a new version of the same document, whose question the newer one answers.

Not measured: a bank of hundreds of documents, where the nearest one to any question lies closer. The nine documents say how the scores
spread, not where they end.

## Amendment (2026-12-28, P5-10j): item 5, when the knowledge bank may answer

**The knowledge bank is asked only when the memory leg answered, or when the question asks for a document.** Its search brings its
nearest document to any question and gives no score, so it cannot say by itself that a document answers. "Answered" is after the cut and
after each code was found to name a standing record. A memory leg that failed or ran out of time did not answer either, so
the knowledge bank is not asked. But Brain then says that it could not look, never "Não consta".

- **Not asked is said.** The leg is `unconfirmed`, nothing is sent to the server, and where nothing else answers the words are "Não consta",
  that the reference documents were not looked at, and how to ask for one ("o que diz o manual sobre…"). The hook says nothing, as
  always. With no reference document in Brain the leg is `empty`, since there is nothing to say of it.
- **"Não consta" is said only when every leg that was to be asked ran.** With a bank that failed, ran out of time or is asked nothing now
  (`unavailable`, `held`, `another`, `untold`), the words are that Brain could not look and does not know. A question under 12 characters
  naming nobody, which no bank is sent, gets its own: too short for the memory, write more.
- **What asks for a document** is one of the names of what that bank holds (spec/05 §2), in Portuguese, Spanish or English: documento,
  manual, guia, playbook, livro, apostila, cartilha, procedimento, regulamento. "A guia" is a tax form in Portuguese and is not one. In a question of state ("quais documentos estão
  pendentes?") the word counts only when the answer is said to be in the document ("o que diz o manual sobre o prazo?", "segundo
  o guia…", "o que o nosso manual diz sobre o prazo?"). A guide called by its title alone is not recognized.
- **Known to be taken for one, and not:** "fermentação manual", "livro caixa", "guia de recolhimento", "o documento do Caio-demo chegou?".
  The cost is a reference document cited beside the answer, or in place of "Não consta".

On P5-10i's recordings, the right document still comes first for all 13 questions. "Não consta" goes from 0 to 4 of the 12 that nothing
answers, and their wrong citations from 29 to 25. The options measured are in the
[checklist](../plan/checklists/P5-10.md#p5-10j--recall-that-says-não-consta).

**What stays unsolved:**

- The other 8 of the 12. The memory bank has a wrong document at 0.401 to 0.450 for them, no cut tells those from the right ones (item 1),
  and the playbook then comes with it. In a bank of hundreds of documents the nearest one lies closer, so the memory leg may abstain
  less than 4 in 12, and this rule with it.
- A question that asks for a document gets the nearest one, whether it answers or not.
- **What the rule costs is not measured.** None of the 25 questions has its answer in the playbook. One that only a guide answers, and that does
  not name it, now gets "Não consta" when the memory bank has nothing near it. The next recording needs such questions.

*Fallback:* ask the knowledge bank only for a question that asks for a document. It abstains on the same 4 and cites 21 fewer wrong
documents over the 25 (the playbook, which answers none of them), and no guide answers unless he names one. Or, the other way, ask it always, as before.

## Amendment (2026-12-30, issue 421): item 8, what a "não" denies and what is said to be unknown

Item 8 gave the general list whenever a "não" was not certain, so the answer to "o que não depende da Marina-demo?" had Marina-demo's task in it.
A "não" now changes the answer only when a short, closed list says surely what it denies. Any other "não" is of another sentence ("porque não chega o
alvará", "não vou na loja hoje, …"), and the question is read as before. When the list says that the "não" is about the answer and Brain cannot tell how, the
record leg is `unread`: "não sei se consta", and never "Não consta", which would be false. Where item 8 says otherwise, this stands:

- **A "não" before a word of state, in a list, asks for the others:** "não estão atrasadas", "sem atraso", "não está fora do prazo" and "está no prazo" ask what
  is open and not late, "não está pendente" what is done, "não foi concluído" what is open. Asked of one thing, or as "as tarefas não estão atrasadas?", it only
  asks whether it is. `Unread`: who is not late (they may have another that is), what does not fall due by a day, what is not blocked, what has no date,
  what somebody does not have to do, and what he refuses ("não me mostre o que não está atrasado", "tirando o que não está pendente"). What is asked to be late is
  told as late whatever else is denied ("o que está atrasado e não vence hoje?").
- **"Que não" or "e não" with one of a few verbs leaves out who or what it takes:** depende de, precisa de, envolve, inclui, tem, tem a ver com, faz parte de, diz
  respeito a, é relacionado a. So does a sentence of its own that refuses (não quero, não me fala, não me mostra, não me interessa) before "o que mais". With no
  "mais", Brain cannot tell if he wants it: a list that would have it is `unread`, and any other is told.
- **A code after "tirando" is left out**, with the tasks of that project, goal or deliverable.
- **"Não entregou no prazo" and "fora do prazo" are late. "Não terminou", "precisa entregar" and "tem que fazer"** ask what is open, of a person
  named or, when the question ends there, of him. Said of nobody they ask how a thing is done, and are no question of state; what he has to do for a
  person ("o que tenho que mandar pra Marina-demo") is read as before.
- **Whoever is said to have something is somebody**, after an article ("o que a fulana tem atrasado?") or written as a name. A word in small letters that opens
  the question may be anything ("afinal tem algo atrasado?"), and names somebody or something only when a record has it. Beside a person Brain knows ("da
  Marina-demo e do contador"), a name nothing has takes nothing from the known one's lines, and the answer says that it was not found, in /ask, the CLI and MCP.
- **The thing itself has two slips put right**, which make no other Portuguese word: a consonant doubled where the language doubles none
  ("contratto"), and "ge" for "gue" ("alugel"). They are, only when a title has the word so written and none, open or closed, has it as typed.
- **A page that lists his tasks** ("na tela de Tarefas") **and the place his profile says he works at** ("Trabalho no hospital") narrow nothing.
- **What is parked is in no list, and answers for the one thing he names**, after what is not parked, said to be in "Depois" and never late.

**Known to be missed**, each with its case in `test/models/memory/spoken_questions_test.rb`: other words for a thing ("a nota 42" for "NF 42"), its other
slips, a workplace nobody told Brain of, "no Portfólio" (the leg reads no opportunities), a name in small letters that nothing brings in or that opens the
question, a task closed after its date, a refusal of what is late ("não me mostre o que está atrasado" lists it), and any verb outside the lists ("que não envia nada
pra Marina-demo"), after which who is named is neither asked for nor left out. Each would need a list of words that never ends, or a guess.

*Fallback:* the general list after a "não" that is not certain, as before.
