# 0014 — The readings of Planejamento's writes

**Status:** accepted (interpretation of C-09, D-04, K-01, spec/04 §4, P3-09). The owner may overrule any item; each
names its fallback.

## Context

P3-09 builds the plan's writes: a goal and a project are added, edited, closed and removed behind the structural gate
(D-04), a deliverable is edited and its state set, and the owner declares a progress beside the computed one (K-01).
The domain methods were P1's. The rulings, the prototype's pick F of `planejamento`, `C-cli-to-v3-map` and
`E-forms-map` do not settle every detail of the commands, keys and screens. These are the readings taken.

## Decision

1. **Novo objetivo takes `o`, not pick F's `n`.** `n` is already Novo entregável on a project's branch (spec/04 §6,
   keyboard.md, shipped by P3-03), and a page has one control per key. "Reading a pick" gives keys to keyboard.md, which
   now records `o`. *Fallback:* `n` for Novo objetivo, with Novo entregável moved to another key.
2. **One command per action, all in the `plan` area.** `C-cli-to-v3-map`'s single `plan.edit` becomes
   `plan.revise_goal`, `plan.revise_project` and `plan.revise_deliverable`, since a command maps to one action, and its
   `progress.declare` becomes `plan.declare_progress` (with `plan.retract_progress`), so no new area joins
   `CORE_COMMAND_AREAS`. *Fallback:* a `progress` area of its own.
3. **Fechar is its own command** (`plan.close_goal`, `plan.close_project`, POST `…/fechamento`): a revision to
   `finalizado` behind the same gate, with the gate's act worded "Fechar". *Fallback:* closing only through Editar's
   status field.
4. **A declared progress is the owner's act with gate `none`** (E-forms-map row 10). The model enforces the class, so an
   agent alone is refused with `gate_required`, and it records no `PlanChange`, since it shapes no tree. The catalog and
   `brain://contract` still read "um agente: pode, com o sim de quem decide" for an agent alone, here and on every
   structural `plan.*` command, as they do for other owner acts already on `main`: a known mismatch with the model's
   `gate_required`, which #315 (item 2) tracks for every such command. **Corrected since** (issue 315, 2026-12-27): they
   read "só com a aprovação do dono", and a static test compares every such word with the model. *Fallback:* the structural gate on it too.
5. **A node's status on the JSON face takes the four canonical values only** (`ativo`, `congelado`, `depois`,
   `finalizado`). Brain 2's older names stay readable by the model, for the importer, but not by the command's schema.
   *Fallback:* the schema accepts the older names and maps them.
6. **Reabrir puts a done deliverable back to `em-andamento`.** *Fallback:* `nao-iniciado`.
7. **A removed goal's changes show on Planejamento's history card**, since the goal has no page left. A goal's Visão
   shows its own changes and those of every project it has had, a removed one's included. *Fallback:* a page for
   removed nodes.
8. **The export folder is not in the goal's form.** P6-04 chooses it with the export. *Fallback:* a field in Editar
   objetivo.
9. **The structural commands' catalog examples carry a `reason`**, so an agent relaying the owner can run each example
   as it stands (MCP dispatch parity). The schema leaves `reason` optional, and the gate requires it. *Fallback:*
   examples without a reason, and dispatch parity skips the structural commands.
10. **The gate's own approval is not history** (`PlanNode::APPROVAL_ACTIONS`). An approval names the event it approves,
    and so the node's code. Counted as history, a goal added through the gate could never be removed, nor undone from
    its toast. *Fallback:* none that keeps removal working. An approval could stop naming the node's code, which would
    change P3-04's gate.
11. **When the gate opens over a form, the form hides under it**, so the owner reads one dialog: the change and its
    reason. Cancelar leaves both. *Fallback:* the two dialogs stacked, both visible.
12. **`brain_planning.tree` is not built here.** P4-05's `NOT_YET_ACTIONS` attributes it to P3-09, but P3-09's Do line
    asks for the writes and the history only, and no plan task reads the tree as a command. The entry stays in
    `NOT_YET_ACTIONS`, labelled `follow-up #318`, the issue that takes the read command, as P3-08 labelled the Revisão
    actions no task builds. The two actions this task does serve leave the list, and the `goal` prompt now names them:
    `brain_planning.set_deliverable` and `brain_planning.declare_progress`. *Fallback:* a `plan.tree` read command in
    this task. **Built since** (issue 318, 2026-12-27): `plan.tree` is the JSON face of Planejamento's own address, bounded, and it
    left `NOT_YET_ACTIONS` ([spec/03](../spec/03-api-cli-mcp.md) §5).
13. **What a removal took comes back whole, under its own codes** (issue 386, 2026-12-26). C-04 says a code is never
    reused, read here as: it never names two things. A goal whose removal is undone is the same goal, so it takes its own row
    and code again, with its projects and deliverables, as a win he took out already does (`Win.restore`). No other
    record is ever given them. *Fallback:* new codes for all of it, and the toast lists old and new.
14. **The undo of an addition never takes what came after it** (issue 386). Before, it took whatever was inside by then
    and named none of it. Now it is refused, naming what came later. A project he removed from it counts too: its own
    undo needs the goal. A refusal names only ways out that are open, so the mark by which a deliverable's addition was
    undone, and any undo of that mark, is no history: counted, it closed both ways he was told to take. *Fallback:* the
    undo opens the removal's gate, which lists what goes.
15. **A tree made at once is one addition** (issue 386): the event of each line under a goal names the goal's event. A
    project or a deliverable he adds later, even a minute later, is another addition. *Fallback:* none.
16. **An older removal comes back in part, and says so first** (issue 386). Its event holds only the codes of what was
    inside, so its undo brings the goal or the project alone. The drawer says it over Desfazer, and the command's
    text says it to an agent. *Fallback:* that undo is refused.

## Consequences

- An agent drives every write through `brain_planning` (MCP) or `brain plan` (CLI) with the same schema the owner's
  forms use. The structural ones need the owner's relayed words and a reason.
- The prompts that read the tree (`goal`, `map`, `week`, `project`, `todo`) named an action that was not served until item
  12's follow-up (issue 318) built it.
