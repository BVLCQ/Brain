# 0032 — The readings of Foco

**Status:** accepted (interpretation of B-14, D-10, D-11, J-01, P-11, P-12, spec/06 §3 and the owner's pick A of `foco`,
P6-02). The owner may overrule any item; each names its fallback. Items 1 to 11 are built with P6-02a and P6-02b; the
door's own readings are added by P6-02c.

## Context

J-01 asks for a weekly plan the model computes from the owner's shifts, busy time and tasks. Brain 2's `focus.plan` has the
planner's numbers. The rulings leave open what counts as busy, what a plan does when the calendar is old or missing, who may
make a plan or throw one away, and what a change by hand may do. The options are in the task's checklist
([`P6-02`](../plan/checklists/P6-02.md)).

## Decision

1. **The blocks live in the plan's row**, as a list. A plan is approved, applied and undone as a whole.
   - *Fallback:* a `focus_blocks` table, once the public API gives an extension child records.
2. **Brain 2's numbers stay fixed**: at most 3 hours of focus a day, blocks of 30 minutes to 2 hours, 10 minutes free beside a
   commitment or another block, on quarter hours. The 10 minutes hold across midnight and between two shifts that touch.
   Today's blocks that are behind him, of this plan and of the ones it replaced, count in the day's 3 hours, so Recalcular at
   noon does not start the day anew. The page says the numbers (Q-105 asks if he wants to change them).
   - *Fallback:* Q-105's other options.
3. **Seven days from today**, not a calendar week: on a Friday he plans what is ahead.
   - *Fallback:* Monday to Sunday.
4. **Only a task with a due date and an effort is planned.** One without is listed for him to complete, never guessed. One
   that waits for somebody (`aguardando`), is blocked, was put off (Depois) or is somebody else's is not planned. A late task
   goes first.
   - *Fallback:* a guessed effort of one hour, marked as a guess.
5. **Busy is every event of the newest snapshot of each `gcal` source that is on**, unless it is `transparent`, free or
   `cancelled`, or he declined the invitation (his own answer, never another guest's); a whole-day event takes the day. A
   snapshot taken with no source listed counts while it is the newest. An event with no time is left out and counted on the
   page. So is one that repeats and came once, with its rule and not its days: the day it came with is busy, and Brain does
   not work the others out. A list with no name (`[ ]` or `[1]` in a text) is not a calendar: only the connector's own list
   may be empty.
   - *Fallback:* only the main calendar.
6. **A calendar that is missing, old (more than a day) or unreadable never stops the plan, and is never silent**: the page and
   the agent's answer say which, and up to which day the calendar is known.
   - *Fallback:* no plan without a calendar read today.
7. **Nobody present, no plan** (D-10): an `unattended` run neither plans nor changes one; it may read.
8. **An agent plans alone, and the owner's hand is his.** Working the plan out is a computed fact that leaves the machine
   nowhere. Moving or taking out a block is his act, and an agent alone does not replace a plan he changed by hand (D-11): not
   with a new plan, not by undoing his, not by bringing back one that was undone. That holds while the plan's days last; after
   them nothing of his is lost.
   - *Fallback:* only the owner plans.
9. **A move by hand stays inside his shifts, off what is busy and off another block, on quarter hours, never in the past.** It
   is about the plan he saw: when another was worked out meanwhile, even while he drags, it is refused, and the refusal has
   the way to the plan of now. The form is not renewed under his hand, since the block with that number may be another task's.
   It need not keep the planner's 10 minutes, the daily cap or the due date: those are the planner's manners, and he decides.
   - *Fallback:* a move outside a shift is allowed, with a warning.
10. **A plan that is out of date says so and stays.** Recalcular is his; nothing replans by itself.
    - *Fallback:* the plan is worked out again on each change until it is approved.
11. **Dragging is the mouse's and the pen's.** A finger scrolls the week, and Ajustar, a form, is the phone's and the
    keyboard's way to the same command.
    - *Fallback:* a long press drags.

## Consequences

- The public API reads the owner's tasks, his shifts and the last reading of a kind of source; it still writes none of them.
- What he approves in P6-02c is the plan's `digest`, which every change by hand renews.
