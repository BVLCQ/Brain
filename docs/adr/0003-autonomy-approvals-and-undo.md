# 0003 — Autonomy, approvals and undo

**Status:** accepted (interpretation of D-01 to D-10, G-08, I-06 and L-01); the owner accepted it on 2026-12-15 (P-04). Amended by P-11 (owner, 2026-12-15): one declared unattended door action. See "Amendment" below.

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
| **3. Owner act** (inside Brain, judgement or structure) | close a task without a hard signal; drop or reopen with a reason; create, change or close a goal or project; accept a proposal; answer a question; apply a profile change; delete | the owner in the UI; or the CLI or an agent **relaying** the owner in an interactive session, with the owner's words as `quote` | `approved_via: ui \| cli \| mcp`; `quote` when relayed; **refused** for an Auto-sync token |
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
  4. A setting under Configurações › Agentes (on by default) restricts relayed approvals to an allow-list of command
     classes.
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
