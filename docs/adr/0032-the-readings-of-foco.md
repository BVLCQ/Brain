# 0032 — The readings of Foco

**Status:** accepted (interpretation of B-14, D-10, D-11, J-01, P-11, P-12, spec/06 §3 and the owner's pick A of `foco`,
P6-02). The owner may overrule any item; each names its fallback. Items 1 to 11 are built with P6-02a and P6-02b, and the
door's own from P6-02c on.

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
12. **An event is Brain's while it is as Brain wrote it.** The mark is a line of the description, `brain:FOCUS-####` and the event's own
    start, end and title (by a short digest), since the connector sets no private property (docs/reports/google-connector.md). What he touched is his,
    whatever he touched: its time, title or text, but also guests, a repetition, a place, a video call, a colour, reminders, attachments, who sees
    it and whether it is busy. Brain neither changes nor deletes it, and says how many it left. The agent answers each of these, and one it
    leaves out makes the event unknown, not unchanged: nothing is written. One made to last the whole day is one he changed, and
    the others go on. Not looked at, since an event with no guests does nothing with them: what guests may do; nor the zone, since the moment is the same.
    Two events with one mark, one of them as Brain wrote it: that one is Brain's block, and the other, a copy he dragged, is his.
    - *Fallback:* any event with the mark is Brain's, moved or not.
13. **The same yes covers every turn, and taking up a run that stopped** (spec/06 §2): the job looks at the calendar first, always, a read
    that spends nothing, and writes only what is missing, so a file he imported before is not written twice either. New events go in before old ones
    come out, so a run that stops leaves him a block too many, never one too few. One yes asks the agent to write an event once: one that was asked for
    and that no look finds may have gone in and been changed since, so Brain says it does not know and asks him, and the gate of the next yes says it of
    that event. What does not fit in one session of the agent (10,000
    characters) goes in several, each with a part of what he read, and only the last one spends the yes. Before each one Brain asks again whether what
    he approved still stands. An agent that says it did what nobody asked fails the send, with the event's id. A send that ended spends the yes, whatever was
    left to write. The agent holds the send's lock too, so one that outlived its Brain keeps every other send waiting, which says why.
    - *Fallback:* a stopped run writes what is missing by itself, under the same yes.
14. **An event whose time has come stays as it is**, there or not: the past of his calendar is not Brain's to write.
    - *Fallback:* a block that has begun is written too.
15. **Brain's own events are not busy time**, as long as they stand as Brain wrote them (item 12): the next plan is worked out as if they
    were not there, since it takes their place. The mark is not enough: anybody can write one in an invitation, so a plan here must have that
    block, or have had it before he moved it. One with guests, a place or anything else he put in it is his, and busy. The block that is
    going on is the exception, and no block begins over it. The same holds for the events of a file he imported, which carry the mark too.
    - *Fallback:* only the events of the plan being replaced are left out.
16. **The file is his to import.** It has the blocks still ahead, each with an id that stays when he moves the block. Brain asks no yes
    for it, since nothing leaves by Brain, and it keeps no record of it.
    - *Fallback:* the download is an event of the plan.
17. **One yes makes the calendar as the plan is.** It puts in the blocks that are missing and takes out what Brain left there that is not
    this plan's: a block he moved since, an older plan, a second copy it wrote. A copy comes out only while the block itself is there. He reads both lists in the gate, and a third: the blocks Brain already
    put there, which are written again only if they are gone.
    - *Fallback:* what comes out asks for a yes of its own.
18. **What Brain says is there is what it put there and a run read back**, from the sends he approved: no table, and the plan's status does not
    change. The page, the gate and the result say that Brain knows of his calendar only what his agent says, and when it last looked. After a write the agent
    counts the events with the mark, and a count that is not the one expected is told to him. Conferir e repor is the way to
    look again: the same send, with his yes, which writes only what he deleted. Nothing waits in Revisão for it. An event a run did not
    mention is still taken to be there, so Brain never forgets one it has to take out.
    - *Fallback:* an event missing from one reading is taken as gone.
19. **A later yes ends an earlier send that stopped.** Trying the old run again would put back what the later one took out.
    - *Fallback:* each stopped run can always be tried again.
20. **The undo of a send is a send**, with its own yes: his calendar is outside Brain (D-10). Desfazer of the event says so and names
    Tirar da agenda.
    - *Fallback:* Desfazer opens that gate by itself.
21. **Brain takes out only what it recorded as it wrote it.** The id of an event comes from the turn that wrote it, read back as it was asked for and never
    read there before. One that only a look brought is never handed over to be deleted, whatever its mark says: the blocks of a file he
    imported, those of a run cut before it said their ids, a copy he made, another Brain's, those of a Brain brought back from an older copy. The page names each
    of them that is still to come, by its day, times and title, and says only that it has the mark and that this Brain has no record of writing it; he deletes them. Those
    begun or over are counted. The list is what the last look read. To name one that no payload here has, the attempt keeps its times, and its title only while it is the one the
    mark names: another title is his own words. So the most a false answer about his calendar
    can cost is an event Brain made.
    - *Fallback:* an event a look finds exactly as Brain writes them is Brain's to take out; and one that no payload here has is only counted, with nothing of it kept.
22. **The page says "não sabe", not "nenhum", when a cut send asked for blocks and no look found any,** and names each block asked for, an older plan's too, until its time comes.
    - *Fallback:* only the last send's line says that it was cut.

23. **A block is spared when it would begin while the agent may still be at work:** 30 minutes, the longest a session lasts. P-11 spares one that has
    begun, and Brain cannot stop an agent halfway through a turn. That block stays in the calendar. The prompt of the turn that deletes asks for the hour again
    too (ADR-0003 Amendment), but the agent has no clock of Brain's, so the 30 minutes are what holds.
    - *Fallback:* only the hour at the start of the turn counts.
24. **Brain takes out by itself only what item 21 lets it take out with his yes:** an event with the mark alone (P-11's words) is not enough. What he
    changed, a copy, and a file's events stay.
    - *Fallback:* any event exactly as Brain writes them comes out.
25. **A block he put back is his choice, for good.** After Desfazer no later round takes it out, though its task is still closed, and also when he
    reopens the task and closes it again. The plan's own send leaves it too.
    - *Fallback:* closing the task again takes it out.
26. **Desfazer is on each block.** The pick has one link for the card; each block is a removal of its own in the activity drawer, so the card shows the
    same one there. One he put back by hand, in the calendar itself, is recorded once and not taken out again.
    - *Fallback:* one Desfazer for all the blocks of the last round.
27. **The switch is on by default, on Foco's card and nowhere else** (one editor per fact). It is kept with Auto-sync's settings, and Auto-sync itself off means no
    round, so nothing leaves either. A door he had consented to before asks him again, since what it may do has grown.
    - *Fallback:* off until he turns it on.
28. **A plan's send and its file leave out the blocks of closed tasks,** or the next Pôr na agenda would write again what a round took out. The plan
    itself does not change. While the switch and Auto-sync are on, a block of a closed task does not bring the plan to Revisão.
    - *Fallback:* the plan is sent whole.
29. **What nobody knows is said, and a removal is recorded only when a look, after the turn that deletes, does not find the event.** An agent may answer
    before the calendar does, or say it took out what it did not, so its word about itself is not kept as true. One found gone after a round that was cut
    may have been deleted by him meanwhile; its line says that Brain asked, did not see it leave, and later saw that it was gone. It has the same Desfazer.
    **The next round looks for every block whose end nobody knows, whether or not it may come out still:** he may have reopened the task, or the block's
    hour come, and it left all the same. That look deletes nothing. A calendar slow to forget is given a second look: a block the agent said it took out
    and the last look still finds as Brain wrote it is recorded when the next look does not find it, with that same line, since he may have deleted it after the warning.
    An event he restores unchanged while its end is open and its task is closed is taken out again, with a line and a Desfazer: Brain cannot tell it from one
    that never left. The page promises a look only while a round can make it.
    - *Fallback:* only what that very run confirmed is recorded.
30. **Brain forgets a block only by an agent that knew it.** An agent that never read these events in a run of the door is not asked to take them out, and a
    round's look that finds none of them, nor any other event the door knows, is taken for another account's calendar: the step warns and nothing is
    forgotten. When it was he who deleted the last ones by hand, the warning comes back each round until their hour or his next send, whose look is believed. The card says meanwhile that the last look did not find them, and names Atualizar a agenda.
    - *Fallback:* a look is always believed.

## Consequences

- The public API reads the owner's tasks, his shifts and the last reading of a kind of source; it still writes none of them.
- What he approves is the plan's `digest`, which every change by hand renews, and the payload's.
