# 0003 — Autonomy, approvals and undo

**Status:** accepted (interpretation of D-01 to D-10, G-08, I-06 and L-01); the owner accepted it on 2026-12-15 (P-04). Amended by P-11 (owner, 2026-12-15): one declared unattended door action. See "Amendment" below. Amended by D-12 and D-14 (owner, 2026-12-28): the last section.

## Context

Brain 2 asks the owner to approve almost everything, and the owner ruled that this is too much work (Q5, D-01). The
rulings, together:

- **D-01.** The agent acts alone when the change stays inside Brain, can be undone, and rests on a hard signal.
- **D-04.** These still need the owner: what leaves the machine; structural planning changes; deletes and merges;
  anything resting on a guess.
- **D-06, D-07, L-01.** Approval can come from the UI, the CLI or an agent over MCP that relays the owner, and every
  action has an undo.
- **D-10.** When nobody is present, nothing is approved, sent, published or written to the calendar.
- **G-08.** The agent may merge duplicates by itself, with a decision model.
- **I-06.** Team-memory contributions need no approval.

## Decision

Every action falls into one of four classes. The class is declared on the command and enforced in the model, never
in the prompt.

| Class | Examples | Who may do it | Recorded as |
|---|---|---|---|
| **1. Fact** (inside Brain, additive) | open a task from a transcript, record a decision, add an artifact, ask a question, suggest a due date or an ICE score | owner, agent, Auto-sync | `by: agent`, `prov: observado` or `doc`, `source` required |
| **2. Autonomous change** (inside Brain, reversible, hard signal) | close a task whose tracker card moved to Done; mark a deliverable done when its PR merged; merge two duplicates the decision model judged equal (G-08) | agent, Auto-sync, **only** with an `Evidence` row of a hard-signal kind | event with `evidence_id`; listed in "O que o agente fez sozinho" with one-click undo (D-03) |
| **3. Owner act** (inside Brain, judgement or structure) | close a task without a hard signal; drop or reopen (with no reason needed for a task, D-12); create, change or close a goal or project; accept a proposal; answer a question; apply a profile change; delete | the owner in the UI; or the CLI or an agent **relaying** the owner in an interactive session, with the owner's words as `quote` | `approved_via: ui \| cli \| mcp`; `quote` when relayed; **refused** for an Auto-sync token |
| **4. Door** (leaves the machine) | calendar write, export to Drive, one-pager sync | as class 3, with the exact payload shown and hashed; **refused** for Auto-sync, except door 6 (approved once, J-05) and the one declared unattended action, `focus`'s `remove_closed` (P-11, Amendment below) | approval bound to a payload digest; undo = a compensating action (delete or re-create the event, trash or restore the file) |

Hard signals (D-01, G-07) are these:

- a tracker card in a done status (from a snapshot);
- a merged PR or a commit on the default branch (from local git or a snapshot);
- a calendar event that already happened, with a transcript or notes;
- the owner's own statement, typed in the UI or relayed by an agent with the quote.

Anything else, including the agent's own inference, is a guess. A guess becomes a proposal (`PROP-####`) or a
question (`ASK-####`).

**Undo is mandatory.** Every class 2, 3 and 4 command declares its inverse. A test enumerates the catalog and fails
on a command that lacks one, unless the command is marked `irreversible` with a reason. Doors document what their
compensation cannot restore, for example a reader who already saw a published file.

## Consequences

- Prompt injection remains a risk: text an agent reads could persuade it to relay a fake "ok". The mitigations, none
  of which blocks the owner's ruling, are these:
  1. Auto-sync tokens can never approve.
  2. Relayed approvals record the quote and show up in the activity drawer and the daily list.
  3. Every action can be undone.
  4. Configurações › Limites dos agentes restricts what an agent may bring in the owner's name: a switch for each thing, in a section
     of its own (D-14, P-24). What is built is in the amendment of 2026-12-31 (P4-16), below.
- The policy lives in one place (`Autonomy::Policy` or the model concern that owns it) and is tested as a table:
  command class × presence × evidence kind gives allowed or refused.

## Amendment (P-11, owner, 2026-12-15)

The owner ruled that Brain removes, by itself, the future focus blocks of tasks that closed: "Só fecha os blocos de
datas futuras. Nunca os blocos que já passaram." So class 4 has one more exception for Auto-sync:

1. **A declared unattended door action.** A door's manifest may list actions in `unattended:`. The only one is
   `focus`'s `unattended: [remove_closed]`. `Autonomy::Policy` allows an `unattended` token that action and nothing
   else; plan, approve and apply stay refused. Only the Core door runner may use it.
2. **What it may touch.** Only events that carry Brain's mark, of a task that closed, whose start is still in the
   future. The removal is a read run then a delete run, and the delete run re-checks the mark and the start time on
   the event it read back. With no agent the step is skipped and says so.
3. **Undo.** Each removal is listed in the activity drawer with Desfazer, which re-creates the block in an
   owner-triggered door run.

D-10 holds for every other unattended calendar write.

## Amendment (P3-06, interpretation, 2026-12-16)

A live job (`Run`, E-12) acts in steps after the command that started it has answered. The interpretation, which the
owner can overrule:

1. **A run speaks with its starter's voice.** The run keeps the presence, actor and quote of whoever started it, and
   its job runs each step with them, so a step's writes answer to this table as the starting command did; the steps'
   journal itself is the system's facts.
2. **Who may act on a run is the class of the command that started it** (`Run.define … as:`): starting, retrying,
   resuming and cancelling are each judged by that class for whoever speaks now. The catalog declares `runs.retry`,
   `runs.resume` and `runs.cancel` as owner acts, and the model narrows each call to the run's own class (a door's run
   refuses the system as well).
3. **Undo.** Undoing a start cancels the run; a retry, a resume and a cancel are irreversible, and each step's effect
   keeps its own undo.

## Amendment (P3-08, interpretation, 2026-12-17)

Revisão and Início open one item in full: what it is, why it is here and what accepting it does (spec/04 §4, "the first
item expanded in full with its gate inline"). The interpretation, which the owner can overrule:

1. **The open item is the `confirm` gate.** It shows what the gate's dialog would show, so its control carries the
   gate's one-time ticket for exactly that call (its payload and its address) and acts in one click: Aceitar a
   proposal, Unir a duplicate pair, an option of a question's page. The approval is recorded as the dialog's would be
   (`via: ui`, the command, the digest, the nonce). A control whose call the page cannot know (a field the owner fills,
   a row's one-line action, a batch) carries no ticket and opens the dialog, which shows it.
2. **A batch approves each item on its own.** A ticket approves one approvable (spec/02), so a batch accept issues one
   ticket per item, each binding its code, and each item's acceptance takes its own approval in its own transaction; an
   item refused takes nothing of the others.
3. **A door is never accepted through `confirm`.** A `framework` proposal, whose acceptance opens an issue in public, is
   refused by `proposals.accept` and by the batch, and its item offers only Rejeitar until its door approves the exact
   payload.
4. **Unir merges the newer task into the older one.** The owner's pick A of `revisao` shows a single Unir, and Brain 2's
   form asked "mesclar em": the newer task (the higher number) leaves, and the older one stays with what only the
   newer had. If overruled: Unir opens the dialog with the choice of which task stays (the JSON face already takes
   `into`).
5. *(Since D-12, keeping a pair asks no reason.)* **Discarding a question and keeping a pair are facts.** D-09 rules who answers, not who discards: `questions.drop`
   is a fact anyone present may do, an agent alone included, never Auto-sync (Brain 2's `ask drop` needed someone
   present; the declaration says `attended`, so the catalog and Auto-sync's tool list leave it out). `actions.not_dup`
   is a fact anyone may do, Auto-sync included, as Brain 2's `action not-dup` was. If overruled: either becomes an
   owner act, which an agent only relays with the owner's words and Auto-sync never does.
6. **A reestimate is accepted alone, with its new effort.** Accepting applies the effect, so a batched reestimate would
   be accepted with no effort and could never be reopened: the batch leaves it out (`rejected_kind`) and says so in its
   dialog, and `proposals.accept` asks the effort. If overruled: the batch takes it and accepting it records the yes
   only, as `atualizar-acao` does.
7. **A proposal whose acceptance changes nothing says so.** `atualizar-acao`, `outro` and `mudar-plano` record the
   owner's yes and change nothing by themselves (spec/02). They keep the one-click Aceitar, and their rule and their
   "Se aceitar" line, in the item, the dialog and the batch, say that accepting only records the yes. If overruled:
   their Aceitar opens the dialog, or they leave the batch.
8. **The thread stays open after the answer.** The owner's pick L of `pergunta` hides the composer once the question is
   answered; D-09 and spec/02 let the agent and the owner keep talking in the thread, so the composer stays while the
   question is open or answered, and goes once the agent applied the answer or it was discarded. If overruled: the
   composer goes once the question is answered, as the pick draws it.

## Amendment (#55, interpretation, 2026-12-22)

`confirm_ice` and `confirm_due` asked for the owner's voice, and their inverses, which record facts, did not. So an agent
alone could take the owner's confirmation away through `events.undo`, and undoing his own undo it could confirm a value
with no owner at all. The interpretation, which the owner can overrule:

1. **Undo never gets around the voice the act needed.** An inverse asks for the owner's voice, in person or relayed,
   when either side of the change is something only he may set: the value that stands now, or the value that would come
   back. An agent alone gets `gate_required`, an unattended run `forbidden_presence`, and nothing is written. The inverse
   stays a fact in the registry; it asks on the values, as only they say whose word is at stake.
2. **Where it applies:** an opportunity's ICE (`unrate`) and stage (`restore_status`: one side of every move is past
   `ideia`), a task's due date (`restore_due`), a win the owner took out (`Win.restore`), a proposal he reopened
   (`restore_before_reopen`), and a file he moved into Brain (`Original#move_back`, P3-12c), whose undo writes in his own
   folders. Since #70 no inverse is asked for what he did himself: `Event#undo` refuses it for all of them, below.
3. **An agent alone still undoes its own suggestion**, unless it replaced a confirmed value: taking it back would confirm
   that value again with nobody confirming.
4. **What it leaves alone.** An inverse that only withdraws a consent stays open to any presence, as the command it
   mirrors is: turning a door or developer mode off, turning an extension off. So do the records anyone may write and
   change by name (a note, a mark on a deliverable, a decision, dropping or reopening a question), but where the owner's
   own word stands (#70, below). And an agent's plain
   `rate` over a confirmed ICE is still allowed until #61 builds the answer to Q-39; a date is #69, below.

## Amendment (#60, interpretation, 2026-12-22)

The promotion's ticket bound the opportunity's exported fields, not its `problem`, which becomes the new goal's why, and
the dialog did not show it: an agent could swap the text behind the owner's open dialog. The interpretation, which the
owner can overrule:

1. **An extension's gate shows, binds and writes one plan.** The command works out what it will write, and the state of
   what it rests on (the target's title and status, the stage the opportunity leaves); the dialog prints that, the ticket
   binds that, and the act writes that. If any of it changed when the owner confirms, the gate comes back with nothing
   written.
2. **What is no part of the plan is not asked about twice.** The ticket no longer binds the record's other exported fields
   (its kind, its area, its ICE): the promotion neither writes nor shows them. If overruled: the ticket binds the whole
   record again, beside the plan, and any edit of it brings the gate back.
3. **A refusal comes before the gate.** An opportunity already promoted, or a target that is gone, is refused as it is,
   ticket or no ticket, since nobody's yes would make it possible.

## Amendment (#102, part 1, interpretation, 2026-12-23)

The Core's own gates had the fault the #60 amendment fixed for extensions: a merge's ticket bound the two codes, while the
merge took the duplicate's link, due date, people and blockers. The interpretation, which the owner can overrule:

1. **A merge's gate shows, binds and writes one plan** (`Task::Merge`), through each of its three commands: Unir, Aceitar an
   `unificar-acao` proposal, and the batch. The plan holds, for both tasks, the title, link, due date, owner, people,
   blockers and blocked tasks as they stand, even one that changes nothing in the result (the duplicate's link when the
   other has its own): the owner decides on both, so a change to either asks again. The duplicate's status and the reason
   it is dropped for are in it too. Notes, effort, priority, list and project are not. The system's notes a merge writes (on
   the task that stays, "unificada com…", and on each task whose blocker moves) are not listed: they hold only values the
   dialog already shows.
2. **A batch is approved as he read it.** If any item changed since the dialog opened, the whole batch asks again and names
   it. If overruled: only the changed item is left out, and the others are accepted.
3. **The proposals a merge settles are part of its plan.** The sweep (spec/02) goes on settling the open proposals about the
   tasks a merge touches; the plan lists each of them and how it ends, by the sweep's own rule, but the one being accepted.
   One opened, closed or changed in between asks again. An `aceita` that made no change says so: "sem aplicar o que ela
   propõe". In a batch, one that an earlier item settles is shown as left out, and one accepted earlier is not listed. The
   other acts that settle proposals (closing, dropping, editing a task) do not list them. If overruled: a merge settles
   them unsaid again, as those do.
4. **The act's transaction starts before the record is read**, not after, for every gated command.
5. **`people.merge`, `plan.add_project` and `questions.resume` still bind their params only**: part 2 of #102.

## Amendment (#69, the owner's ruling of 2026-12-22)

Every date an agent set was firm, and the suggested date sent again became firm with nobody confirming it. The owner ruled
that an agent alone never changes back what he confirmed (Q-39, A). How it is read for a task's date:

1. **Only the owner's word makes a date firm**, in person or relayed. A date from an agent alone, an unattended run or an
   extension is a suggestion and says its reason, whatever the call says of it.
2. **A firm date is his, whoever set it.** Before this, an agent could set one; nothing tells those apart for sure, so in
   doubt the date is the owner's.
3. **An agent's other date waits as a proposal** (`mudar-prazo`), one at a time. It is refused only when it would take the
   date off (`gate_required`, or `forbidden_presence` when nobody is present), and the refusal says what to do instead.
4. **What he turned down does not come back for the same reason**: the suggestion he took off or replaced, and the
   proposal he answered. The same is the same date and the same words, whatever the source, the punctuation, or the way
   it comes, as a proposal, straight on the task, or by the undo of an agent's own older step;
   `Task::Dueable#due_turned_down?` alone decides it. A date he accepted counts only once he himself moves the task off
   it. A new reason, or another date, may be put to him. The rule is about agents alone: his own undo of a merge, or a
   relay's with his words, may bring back a suggestion he had rejected, never as a firm date. If overruled: any date may
   be suggested again.
5. **The system's own steps are not an agent's**: they may still set a date, as before. Nothing does today.

## Amendment (#102, part 2, interpretation, 2026-12-23)

Items 3 and 5 of part 1 left gated acts that bound less than they wrote. The interpretation, which the owner can overrule:

1. **Every gated command says what its ticket binds**: a plan (`Gateable#gate_plan`), something of its own (a move's files, a
   door's declaration), or its params alone, with why that is enough. A test holds each to its answer, extensions included.
2. **A gated act that settles other proposals lists them**, as a merge does. An act with no gate does not: closing or
   editing a task says it in the toast, and Desfazer takes it back.
3. **`people.merge` binds every record that moves**, so a task given to the duplicate while the dialog was open asks again.
   What the survivor already has is no part of it. If overruled: it binds the fields and the counts only.
4. **Resuming an answered question uses the answer it has**, whatever the call carries, and the gate shows that one.
5. **An extension's plan is worked out as the extension, where the database refuses writes.** A plan that is missing, has no
   lines to show or no `to_h` to bind is refused: before, the gate fell back to the params alone.
6. **`review.queue` gives the plan's lines to every token that reads it**, worked out as the owner's act. It holds only text
   of records those tokens read already.
7. **What "liberar sempre" grants is said wherever he can grant it** (PR #136's review): the dialog, the option on the page
   and in Revisão, and the queue. When the agent cannot be resumed the option opens the gate instead of acting at once. How
   wide the rule is was his to say: the whole program (D-13).
8. **Taking an answer back takes its rule back only when nothing else granted it**: another standing answer of his, or a
   rule the agent had before any answer.

## Amendment (#70, the owner's ruling D-11, 2026-12-22)

Each path checked who may do the act, and none that the owner had already decided the opposite. The ruling is D-11. How
it is read for tasks, undo and doors (the other records and the extensions follow in #70's second part):

1. **An undo of what he did is his**, for every record and every inverse, his undo of something included (a redo). It
   is asked in one place (`Event.keep_what_the_owner_did`), before any inverse runs. Several events undone together are
   undone all or none, and the refusal names which are his.
2. **A direct command answers to his last word on the same matter** (`Autonomy::OwnerWord`), not to any event of his on
   the record: his edit of a title stops nobody from closing the task. The verb's declaration says what the matter is.
   For two verbs that undo each other (`opposite:`), it is the one thing both name (`about:` a person, a blocker, a
   note). For an edit, which is its own opposite, each field is a matter, and what takes his word back is a value he
   replaced, or emptying a field he filled. Another value is a change of the agent's own, as before. If overruled: a
   field he edited is his, and an agent only proposes on it.
   What he decided counts by what his event wrote, not by the verb it was written under: his merge, its undo and a
   Brain 2 edit give titles, links, people and blockers as their own commands do. One table answers for each event that
   writes a task's fields (`Task::Decisions::DECIDES`), and a new one without an answer fails its test.
   His word goes with the value. What he had set on a duplicate (a link, a person, a blocker, its owner) is his on the
   task that stays, whoever merged them and through any number of merges, until the merge is undone. A matrix holds it
   all: every field he can decide × every way his word comes in × every way back (`owner_matrix_test.rb`).
3. **What a record was opened with is no decision on each of its fields.** His word starts at what he then changed.
4. **Once the owner reopened a task, or rejected closing it as a proposal, his last word is that it stays open, and an
   agent alone or an unattended run never closes it again, whatever the signal: it proposes.** No reading of a card, a
   link or a key closes anything, so a wrong one cannot either (`Task::Closeable#kept_open_by_owner?`). A close by him,
   by a relay with his words, or his acceptance of a proposal is a new word and ends it; a reopening after that begins
   it again, so new evidence reaches him as a proposal, always. If overruled: a provably different signal closes again
   by itself.
5. **The decider judges whether two tasks are one, never what he said of them.** An agent does not merge two he judged
   different (on opening one included), unmerged, or refused to merge; nor two that would end in one task through a
   third he merged before; nor a pair with a task on `watching`. A merge on the decider's yes writes on either task
   what its plan says (`Task::Merge#acts`), and each change answers to his word as the task's own command does (item
   2): a title, a link, a date, a person, a blocker. One that is his is proposed. An agent's `title:` never takes the
   place of a title he gave. It is read before the decider is asked, so nothing leaves Brain for a pair that is his,
   and again in the transaction that writes. If overruled: an agent's merge may give the task that stays a title of its
   own over one he never changed.
6. **Only his voice takes a task off `watching`**, whoever put it there (G-10).
7. **Closing is still the safe side, so anyone closes a door, but one whose being open protects him.** Of today's doors
   that is the weekly backup alone (`DoorSetting::PROTECTIONS`): closed, he loses his copies. Foco, exports, the
   opportunity folder and an extension's door send something out, so closing them only holds back, and anyone may. The
   same goes for the undo of his turning one on, which only withdraws a consent (`withdraws:`, with developer mode and
   an extension).
8. **A refusal says the way that is open**: propose (`proposals.propose`, built here), ask (`questions.ask`), or relay
   his literal words.

**Whose an extension's event is (the review of part a).** What an extension records keeps the voice it was done in: the
caller's for its own command on its own records, so the owner's edit of an opportunity on his page is his, and a
relay's with his words is his; the extension's own when it acts for itself, which is never his. An event from before
this was written carries no voice: it is read by the presence that drove it, as the owner's when that was his. That is
the safe side, since an agent then proposes. An unattended run's undo that turns the memory off stays allowed: it only
holds back, and Saúde shows it.

**A title he ended, the proposals, the opportunities and the processes (#70, 2026-12-23).** The same ruling, for more
of what he decides:

1. **A title he ended comes back only with his word** (`Autonomy::TitleWord`, the one place that answers it): a task he
   dropped, an opportunity he discarded or recorded as discarded, a process he retired, in Brain 2 too. The title is
   compared without case and punctuation (`Folding.same_words?`). It holds however an agent alone or an unattended run
   gives it: a new record, a rename, an edit, a merge's title, an undo. Nor does an agent rename the record he ended.
2. **The source alone decides nothing.** Another task from the same meeting is opened, and the answer names the one he
   dropped.
3. **His last word on the title counts, for every record under it.** After he ended one, he brings the title back by
   opening or bringing back a record himself, by a relay with his words, or by accepting the proposal to bring it back.
   An older yes does not cover a later drop. What an agent or the system ended is never his "no".
4. **What he says yes to is a fixed sentence**, which the refusal gives the agent word for word; nothing is read into a
   proposal in other words. `actions.open` makes the proposal itself. Once he accepts, the same command works. A score
   he confirmed has such a sentence too, with the numbers, until #61 shows an agent's score beside his (Q-39, A). The
   source stays out of the proposal's reason, so one he refused does not come back with the next pull of a channel.
5. **Done is not a "no".** A task he closed is opened again, and only the exact same original is asked about, since it
   would repeat it. An opportunity he delivered may be added again. If overruled: a delivered one is asked about like a
   discarded one.
6. **A task he merged, or dropped as a duplicate, is the same thing as the other one**: its title is asked about while
   the other one is not done, and is free once it is. Tasks he dropped as duplicates of each other are all dropped, so
   their titles are asked about. If overruled: such a title is always free, and the duplicate may be opened beside the
   one he kept.
7. **A proposal he took out of the queue by his undo** is not proposed again for the same reason.
8. **Every move of an opportunity's stage is his**, back to `ideia` included: one side of each is a stage only he
   chooses. The goal his promotion gave counts as his edit.
9. **A list is judged name by name**: a person of an opportunity, or an alias, that he took off does not come back, and
   one he put on stays.
10. **What he left as it was is no word of his.** Some events keep a record's whole state; only the fields that his
    edit changed are his.

**The Core's records, the plan, the people and the extensions (#70, 2026-12-23).** The same ruling as for the titles
and the opportunities above, for the rest:

1. **A title he ended**, as in the titles above, is also a deliverable he cancelled (within its project), a decision he
   took out of force (within its project, or among those of none) and a win he took out. For a win only the title
   counts: another win of the same task is recorded.
2. **A title that is in use is not ended.** He took away one of two records with the same title: the other was there
   then, or came since, so the title is free, for every type. One that was already done before then does not count,
   since he dropped the new one knowing it. If overruled: the title is asked about whatever else holds it.
3. **His yes to a title is for one record.** The next record to take the title uses it up.
4. **A win never stops a close.** One he took out, or wrote himself, stays as he left it, and the task closes without
   it; the close and the answer say so.
5. **What he decided in Brain 2 is his word on every type** (`brain2_words`): each type says, for each of its Brain 2
   events, the verb of its own that says the same, or why the event holds no word of his. A new type, or a new event,
   without an answer fails its test. A Brain 2 merge of two people keeps only their names, so what it filled is not
   known to be his.
6. **A question he dropped** is not asked again in the same words about the same things; new words, or another context,
   are another question. The artifact he took off an original is not written again. A value he discarded for a field of
   his profile is not proposed again, however it is written and whatever comes with it.
7. **A refusal says only what helps.** Where his last word stands against an edit or an act, it gives the proposal to
   make (`mudar-decisao`, item 11). Where a yes would change nothing (a question, an extension, a decision out of
   force, a document's place), it says to ask him and relay his answer: each is one press of his own.
8. **A mark that ends the matter is his whatever comes after it** (`keeps:`): a deliverable he marked done or cancelled
   takes no other mark from an agent. **An answer of his is applied, never dropped**, by an agent alone.
9. **An extension he turned off stays off for an agent alone, by the direct command as by an undo.** Turning one off
   stays open to anyone, and so does the undo that turns the memory off (`withdraws:`): both only hold back, and Saúde
   shows them.
10. **His merge of two people counts as his edit of the one who stays**: the fields it filled and the names it brought.
    The merge's event keeps the names; one from before this keeps only the fields.
11. **His yes to a change of what he decided is to one change he read whole** (`mudar-decisao`, `Proposal::Change`).
    Brain writes the sentence: the field or the one name, the record, what it is, what it would become, and his event.
    His Aceitar makes the change, by the inverse the verb already declares, so it is his act, with Desfazer, and no yes
    is left for anybody to use, or to withdraw. It is proposed only for the event that stands against that very change,
    and refused at his Aceitar once he decided that matter again. Two matters are two proposals. Considered: a yes that
    waits for the agent, bound to the event, the field, the value and one use. It needs a rule for each, and he could
    not take it back, since an accepted proposal stays accepted.
12. **His ticket holds the evidence too**, for every kind of proposal: evidence added while his page is open asks him
    again (#102's mechanism). In a batch each item prints its sentence whole and carries its own ticket, so none of
    these stays out of it.

## Amendment (#72 and #102, part 3, interpretation, 2026-12-23)

What the owner approves he must be able to read. The interpretation, which he can overrule:

1. **A gate's line is Brain's words with values in it** (`Gate::Line`), and a value is whatever somebody else wrote: an agent,
   an import, an extension, he himself. It is always inside “ ”, which it cannot end. Only a single word Brain gives (a code, a
   slug, a status) is bare.
2. **A title may still hold a line break.** Refusing it would lose words of an import or of an agent, and close only one of
   the ways. If overruled: `Task` refuses it, as an opportunity's title does.
3. **What could deceive is written out, never removed**: breaks, controls, directions, invisible characters, quotation marks,
   runs of blanks, piles of accents. A line break is `↵`, and a `↵` somebody typed is `[↵]`. A value over 500 characters
   shows its start and its end, and "mostrar tudo" opens it whole. Both are said after the quotation, and the ticket binds the
   whole value.
4. **An extension's words are said to be the extension's**: the act, the lines under it, and its items' effect in Revisão.
   Its button's label is still its own.
5. **The rule is for wherever he decides with one press**, a dialog or not: another's text beside a control that acts is
   marked, unless every control beside it can be undone or opens the gate's dialog. So the everyday page stays quiet.
6. **An act already done keeps the sentence it was done with**: the plan's history and the events hold the plain text.

## Amendment (#138, interpretation, 2026-12-23)

**What he consented to he can withdraw, always**, and what he is told of it is true. The interpretation, which he can overrule:

1. **Withdrawing a rule he gave an agent is a fact any presence may record** (`settings.rule_withdraw`), like turning a door off:
   it only takes away.
2. **It has no undo.** An undo passes no gate, and this one would give a permission that acts outside Brain without saying how
   wide it is. The way back is his answer to the agent's next question, through the gate. If overruled: an owner act of its own,
   with a gate that shows `Question::Grant#given`.
3. **An answer from before the withdrawal grants nothing any more**: it keeps no rule alive when another answer is taken back,
   and is not named as where the rule came from. **Undoing a retraction never gives a rule back** (item 2), whoever undoes it:
   the answer comes back, the question's page and the gate of "Responder e retomar" say that it lets the agent do nothing any
   more. Its history stays as it was.
4. **A run already going keeps what it started with.** Brain says so and does not stop it: Cancelar o job is his.

## Amendment (#112, interpretation, 2026-12-23)

A fix of Saúde's is an owner act. The search's is a fact: it writes only what Brain made from the records and changes
nothing anybody wrote, so whoever is there may run it, and the daily job does. If overruled: the job only counts, and he
presses the fix.

## Amendment (D-12, D-13 and D-14, the owner's rulings of 2026-12-28)

1. **No act on a task needs a reason (D-12).** `actions.reopen`, `actions.drop` and `actions.not_dup` lose the `reason` gate and act at one
   press, as `processes.reinstate` does. Who may do each does not change: reopening and dropping stay owner acts, so an agent alone is
   refused `gate_required`, a relay brings the owner's words and an unattended run is refused. With no gate they record no approval
   and list no settled proposal: the toast and Desfazer are what he has there. *Interpretation, which he can overrule:* the rule
   covers every presence, "Manter as duas" included, and the reason stays an optional field for an agent or the CLI. Merging keeps
   its `confirm` gate, which decides more than a reason. *Also an interpretation:* the gate asked a relay's quote to be the literal
   `ok` or `aprovo`, and with no gate any words of his that the agent quotes will do, as for closing or editing a task. If
   overruled: the three acts ask for the literal yes again, from a relay alone. Decisions, documents, proposals and questions keep their reasons.
2. **"Liberar sempre" covers the whole program (D-13)**, as built.
3. **What an agent may bring in his name gets its limit (D-14)**: Consequences, item 4, built by P4-16 (the amendment of 2026-12-31).

## Amendment (D-14 as built, P4-16, 2026-12-31)

`Autonomy::Limits` is the list of the switches: what each is called, the commands it answers for, and how it starts. `Autonomy::Policy` refuses.
`Preference::AgentLimits` keeps what he changed, and only that: how a switch starts is in the code. The interpretations, which the owner can
overrule:

1. **A switch only takes away.** On, a relayed yes allows what the table above allows a relay: a door still asks one yes per send, on the exact
   payload. An agent alone and an unattended run are judged as before, whatever the switches say.
2. **Off, an owner act or a door is refused at once** (`forbidden_presence`, with `limit`, the switch), in words that are final for that act
   and that the agent can pass on. **A fact, or a close, goes on without his words**: it is the agent's own act, recorded with no quote and
   with no provenance given for it, so the agent states `prov` and `source` as it does alone and is refused as it is alone without them.
   It is refused in the words of the switch only where his yes was needed (D-11, a close with no hard signal, a firm date). If overruled:
   the whole call is refused, so an agent that quotes him in order to add a person is refused too.
3. **A yes that reaches an act by another command needs both switches.** An undo answers to `events.undo`'s and to the switch of what it
   takes back, which for a move of a package's record is the one of the command that makes it (and of the one that makes the way back, when
   that is his), so it is his alone with the package gone; an accepted proposal, alone or in a batch, to the one of accepting and to the switch of what accepting does; an answer given
   with `questions.resume`, to the one of answering; an extension turned on again with a door he had opened, to the one of opening a door;
   a revision that ends a goal or a project, to the one of closing it; a memory update that starts an empty memory, to the one of making
   it again from nothing; a job taken up again, to its own command's; a fact inside
   `inbox.artifact_write`, to its own, whatever the call's says. An act that no switch covers is his alone. A yes that an agent relayed to a
   question (`outro`) frees no act whose switch is off now. **The one exception is `opportunities.promote`**: it creates a goal, a project or a
   deliverable with "Criar um objetivo ou projeto" off. To become one is all that promoting is, its row says so, and both start off.
   No exception, but the act itself under another verb: a merge drops the one that leaves, closing is recorded as a revision, and stopping the
   Drive folders withdraws his yes.
   `test/integration/agent_limits_ways_test.rb` runs each command's example as a relay and names any act of his that another switch
   answers for and that is not asked.
4. **What no switch names starts off** (fail closed): a new command of an extension has a switch of its own, under Extensões, named by its
   summary, in quotation marks when the words are a stranger's. A fact goes without a switch only when it says why it takes back nothing
   he decided (`owner_word`, in words), and only Brain's own or an official extension's is taken at its word: every write of any
   other extension has a switch. It is of that installation: the extension removed and installed again starts off again. For Brain's own commands
   `test/integration/agent_limits_catalog_test.rb` goes red first.
5. **Only the owner changes one, in his session at the computer**: no command does, and neither does an agent, a relay or a phone. The change
   is an event with Desfazer.
6. **A refused yes is kept** (`preference_agent_yes_refused`), as the agent's doing and never as his word: which switch, the command, the
   record and up to 200 characters of what the agent said he said, cleaned. The same one is kept once a day, and 100 a day at most.
7. **A restore keeps the switches as they are today**, as it does every other opening (ADR-0025). With nobody to say what today's
   are, what the copy turned on is not taken.
8. **"Liberar sempre" has a switch of its own, off** ("Liberar um comando para o agente, sempre", marked "fora do Brain"). That answer lets the
   agent use the command from then on without asking, outside Brain too, so it is no ordinary answer, which starts on (P-24: on is for what stays
   in Brain). It is asked besides the switch of answering, from `questions.answer` and from `questions.resume`. **This reading is the build
   driver's, not a ruling: the drawing the owner picked did not show him that an answer could do this, and he may overrule it.** If overruled:
   the answer that grants a rule is his alone, with no switch, as authorizing an agent is; or it answers to the switch of any answer.

## Amendment (D-14, the rest of the page, P4-16b, 2026-12-31)

What was refused, and the way back to how the switches start. The interpretations, which the owner can overrule:

1. **Permitir turns the switch on and does nothing else.** What was refused is not kept to be done later: the agent asks again, and that yes is
   judged as any other. If overruled: the refused call is kept whole, with its payload, and becomes something to approve.
2. **What the agent says he said is shown as its claim** ("segundo ele, você disse …"), since a refused yes is no word of his.
3. **A refusal waits until its switch is on, for seven days.** The count is of those that wait, and Atividade keeps them all. One of an act
   that no switch covers is listed and counted, with no Permitir.
4. **Voltar ao começo sends the switches the page showed as changed.** One changed since stays, and the answer says so. It is one act, with one
   Desfazer, which gives back his choices. It also puts back what he had changed of an extension that is off or gone, which the page counts apart
   ("Há mais 1 chave que você mudou…"): kept, it would come back on with the extension.
5. **While the search or "Mudadas por você" hides a switch of a subject, the subject's own switch waits**, and the page says why. The drawing let it
   turn all of them, those he did not see too. If overruled: it acts under a search as it does without one.

## Amendment (P3-16d, interpretation, 2026-12-29)

What the catalog, the CLI, MCP and the toast say of an undo is one thing. The interpretation, which the owner can overrule:

1. **A command that starts a job is undone by `events.undo`, which takes the job out of the queue** (the P3-06 amendment, item 3).
   `questions.resume`, `memory.update` and `memory.rebuild` said `irreversible` while the toast offered Desfazer and did just that. Once
   the job began, the undo is refused, naming Cancelar o job. What has no way back after that (a wiped bank, the server's
   version before, Q-48 A) is said by the gate's dialog before he confirms, and by the command's summary. If overruled: the three are
   irreversible again and their toast has no button, so a press by mistake is taken back on the job's page.
2. **Desfazer on a merge never works around what he did to the duplicate since.** It says which changes to take back first, and then it
   goes. If overruled: the undo of a merge whose duplicate he reopened gives back only what the task that stays had taken.

## Amendment (issue 464, interpretation, 2026-12-30): an extension that is asked is not the owner

An extension's class or template that a page of his asked ran in his request, with his voice. So drawing a panel could do an owner act, with an
event that said he did it. Three rules, which the owner can overrule:

1. **A question changes nothing, and whoever answers it speaks for itself.** What the Core asks an extension runs as the extension, with nothing of the
   request that lends a voice, and every write is refused ([spec/11](../spec/11-extensions.md) §5.4 lists each place). *Fallback:* the voice alone,
   with facts still allowed, which an event would then record as the extension's.
2. **An act keeps its way.** What an extension changes goes by its command (`Brain::Extensions.run`), and the undo of its event is the act of whoever presses
   Desfazer. *Fallback:* none: an undo in the extension's voice would be refused wherever it takes back an owner act.
3. **A refused answer never takes the page.** Its place says, in one sentence, that the extension asked for a change only he makes, and that nothing changed:
   a write, an act of his in person, or one that takes his yes (`gate_required`, the answer to every act of his in an extension's voice). A review kind that
   could not be read is said to be so where its items would be, since an empty queue there would be a false "nothing".
   Any other fault of its code stays what it was. *Fallback:* the page of an error.

## Amendment (interpretation, 2026-12-30): a press on a door is of its hour

A press or a yes that sent a door's run to the queue had no age: with Brain off or the computer asleep, it went out days later, by itself. Two
rules, which the owner can overrule:

1. **A door's run nobody took up within one hour (`Run::PRESS_LASTS`) ends as failed, and nothing leaves.** The hour counts from his last press
   (start, Tentar de novo, Continuar), and for one cut halfway from when it was last at work. Its step says so in words, and says that nothing was
   sent only of one that never began. Tentar de novo is the new press: the same yes still stands, and what he approved is asked again before it
   leaves. *Fallback:* it goes out however late, as before.
2. **Only doors.** Any other job stays inside Brain, or can be done late: it waits as long as it takes. *Fallback:* the same hour for all of them.
