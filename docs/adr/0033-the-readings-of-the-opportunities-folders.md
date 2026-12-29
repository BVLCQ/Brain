# 0033 — The readings of the opportunities' folders

**Status:** accepted (interpretation of J-05, J-08, D-08, H-06, spec/06 §7 and the owner's pick B of `drive-pastas`, P6-06). The
owner may overrule any item; each names its fallback. Items 1 to 10 are built with P6-06a. Items 11 to 16 are P6-06b's,
under the owner's answer A to [Q-123](../plan/QUESTIONS.md) (2026-12-28, "Criar sozinha"). Items 17 to 25 are P6-06f's, the closing.

## Context

The door that keeps the opportunities on Drive may be approved once. J-05's own row does not say so: it says what the folders and one-pagers are, and who
writes what in them. The words are [ADR-0003](0003-autonomy-approvals-and-undo.md)'s, in the row of class 4: "**refused** for Auto-sync, except door 6 (approved once, J-05)", there since its first
version (2026-11-30), which the owner accepted on 2026-12-15 (P-04: "ADR-0003 stands as accepted by the owner"); and [ADR-0007](0007-google-through-the-agents-connector.md) §7's: "the opportunity door is the
only one that acts unattended, because it is approved once (J-05)". P-04 sums the ADR up as "anything that leaves the machine wait for the owner", and D-10 names P-11 alone as its exception. A ruling wins over an ADR, so
whether this door may act with nobody there was asked of him (Q-123), and he said that it may. Items 11 to 15 are the narrow yes he answered with: nothing goes until he, in person, said that these may. "The approval of J-05" below is that one. The pick draws one card for each request, with exactly what
goes and its own button. The rulings leave open what the first part may do before that one approval exists, how Brain tells an
opportunity's folder from any other, and what an undo may take away. Brain does not see his Drive: it knows what his agent says of
it. The options are in the task's checklist ([`P6-06`](../plan/checklists/P6-06.md)).

## Decision

1. **Without the approval of J-05 (item 11), every folder has its own yes**, on its exact payload. The manifest declares `sync: on_enable` since
   P6-06b, so the declaration changed and his consent to the door is asked again.
   - *Fallback:* none is needed; it is the narrower reading.
2. **A folder directly in the root whose name begins with the opportunity's code is its folder**, whoever made it and however the code
   is written (`OPP-1`, `opp-0001`, `[Done] OPP-0001`). Brain uses it and makes no other. With two or more, it makes none and
   picks none.
   - *Fallback:* only the exact name counts.
3. **What stands there is what a look says**, never what the turn that writes says of itself. A folder asked for that no look found
   since is unknown, is not asked for twice under one yes, and the next yes says so first.
   - *Fallback:* believe the turn that writes.
4. **The undo takes only what Brain recorded as it made it**, in the root, with the name Brain gave it and with nothing inside. What nobody
   could count counts as his. It goes to Drive's trash, where Google keeps it for 30 days.
   - *Fallback:* the folder with his files in it, listed in the gate.
5. **A folder he deleted is made again only when he asks; one he moved or renamed is his**, and Brain makes no other while it is there.
   - *Fallback:* a new one in the root.
6. **Only he, in person, names the root**, on the extension's page. An agent that relays him does not, as with the folders of the exports and the backups, and the catalog says so (`in_person`). A new root leaves what was made in
   the old one where it is, and the gate says so before he makes another for the same opportunity.
   - *Fallback:* a relay may, with his words.
7. **The page has an entry of its own under Mais**, at `/portfolio/pastas`, and is no tab of Portfólio: `opportunities` does not know who
   requires it (N-07).
   - *Fallback:* an extension point for tabs of another extension's page.
8. **A card's button opens the Core's gate.** This departs from the words of his pick, "sem passo extra": the card shows exactly what goes, and
   the yes is one press later, in the gate. J-05's yes is on the exact payload, and only the Core's words are bound to it: a page of an
   extension could show one thing and carry a yes to another.
   - *Fallback:* the Core draws the card itself, with the gate's ticket in it.
9. **A folder is offered only while the opportunity is open.** One delivered or dropped gets none, and the page asks him for nothing about
   its folders but the Desfazer of the one Brain made. Closing them is J-08's (items 17 to 25).
   - *Fallback:* offered in every stage.
10. **After a restore or an import, a yes to a new folder says that Brain may not know one**, until an agent sees or makes one, as the exports'
    does. A folder he moved since the copy is not found by its place, and Brain has no other way to know of it. A yes from before is asked again.
    - *Fallback:* only the look decides.
11. **The approval of J-05 is a yes of its own, given on its own sheet**, and not the door's switch, though spec/06 said "approved once, when switched
    on" and the manifest's word is `on_enable`. The door's consent says what the door is; who turns it on to make one folder has not said that folders may
    be made with nobody asked. The sheet says what goes, to which folder, by which agent, how many and when, what never does, and how to stop. Only he gives it, in his session: a
    relay with his words does not, though D-06 lets one approve a door's payload, because this yes is of what he will not be shown.
    - *Fallback:* the door's switch is the yes; or a relay may give it.
12. **It covers the making of a missing folder and nothing else**, and missing is less than what he may ask for: only an opportunity the door never asked a
    folder for nor saw one of, in any root, and whose yes would have nothing to tell him first. What he deleted, moved, renamed or undid is his to ask for.
    - *Fallback:* one he deleted is made again.
13. **It ends for good** when he takes it back, or with another root, another agent, a declaration that changed, the door or the extension turned off, any agent connected or
    disconnected that the doors could choose, or a copy restored. What ended it coming back does not bring it back: a declaration, or the doors' agent, that changes with no event of its own is written
    down by the next round or the schedule's look, every 5 minutes, and one that changed and came back between two looks was never seen to change. The end stops every write, and every look but one: that at what a write already under way left, which only reads. This is narrower than O-07, under which the door's own consent waits while the extension is off: that consent sends nothing by itself.
    - *Fallback:* it waits while the extension is off, and stands again after.
14. **The Core makes the folders, in the round's step 4**, and not the agent of step 3, whose token never holds a door's tools; and not at the end of a dump, which spec/06 also
    names: the sheet can then say when, and he finds one place where it happens.
    - *Fallback:* the dump and the pipeline make them too.
15. **At most five in a round, and one that nobody knows the end of stops them all** until his own press settles it. He is asked in Revisão once for each. The question's answer changes nothing on Drive: the
    button of the opportunity does, by looking first.
    - *Fallback:* the others go on.
16. **`pregeneratedId` is not used.** `create_file` takes one, and a folder asked for twice under one id could not be two. But the ids come from a `generate_ids` tool that the connector's description
    names and its list, as seen on 2026-12-27, does not have. A tool the door declares and the connector lacks keeps the door shut for everyone. The looks before and after stay what keeps a second one from being made.
    - *Fallback:* the tool is declared once the connector lists it, which asks his consent again.
17. **A dropped folder takes two yeses.** Brain does not see his Drive, so it cannot say what is inside before an agent looks, and no agent goes to his Drive without his yes. The first yes lets it look and only
    that; the second is to the trash, on a payload that holds the folder's own name and each thing the look found, at every level.
    - *Fallback:* one yes to "the folder with all that is in it", unread.
18. **What Brain has no record of having made is named first, as possibly his**, and goes only with that second yes (Q-131's default). Of what Brain made, the gate says that whatever somebody wrote in it since goes
    too: the days of change are compared with the last look, not with the day Brain made it.
    - *Fallback:* the other options of Q-131.
19. **What changed between his yes and the act stops it.** The look under the yes compares ids, names, places and days with what he read; the agent that trashes is handed the ids and the days, and is told to compare again. More
    than 50 things, or a list that does not add up in the folder or in one of its subfolders, and Brain does not close it: he does, in Drive. The folder's name and those of what is inside are kept in the look's report and in the payload, the one exception to "never a title".
    - *Fallback:* only the count is compared.
20. **Only the folder is trashed**, never what is in it one by one, so that one restore brings all of it back.
    - *Fallback:* each thing by its id.
21. **The undo of a trash is his hand.** The connector has no tool that restores (seen on 2026-12-28), so spec/06's "undo restores from the trash" cannot be an agent's act. The gate says so before the yes. The page says until when Drive keeps
    it (30 days from the request) and has a button that sends the agent to look whether it is back, and then the folder is known again.
    - *Fallback:* `reopen` restores by itself, once the connector has the tool.
22. **A delivered one takes one yes**, to `[Done] ` before the folder's name and its one-pager's, whatever they are now. Off comes only a mark that was put after Brain asked for it. While the mark is there, the Desfazer of the folder and of the one-pager wait: they go by the name Brain gave.
    A one-pager he took out of the folder, or linked himself, is his. In Brain 3 there is no one-pager without a folder, so J-08's "with no folder, the one-pager alone" has no case.
    - *Fallback:* one yes for each name.
23. **A closing is asked for once under one yes, and only a look says how it ended.** When the folder is out, or the mark is there, and the agent's answer was lost, Brain says that nobody confirmed who did it. It says "já não estava lá" only of what was so before it asked.
    - *Fallback:* the agent's word.
24. **"Agora não" is an act of his, with its undo, and it is bound to what waited.** It leaves the list and Revisão; it stays under "Deixadas para depois". It waits again when a look finds another thing inside, when what would be done is another act, or when the opportunity changes stage. There is no reminder.
    - *Fallback:* it comes back after some days.
    - **A yes is to one ending, too.** The payload of each act of a closing names the last event that moved the stage (`moved`), so a yes from before the opportunity opened again does not count after it ended again: comparing what would be done now would not notice.
25. **What waits is in Revisão as a door**, decided on the opportunity's page in Pastas no Drive. An extension that keeps no records may put there the records its page is about: those of the extensions it requires.
    - *Fallback:* a card on the page alone.
26. **The rename after a title change has no gate of its own** (P6-06i), as J-08 says: "interactively, with no gate of its own (it keeps what Brain created)". Pastas no Drive shows, beside the button, the name each one has, as last known, and the new one. Beside a press with no approval there are the names and one line; how it goes is said once for the page. He presses, or asks his agent in an interactive
    session in any words of his, and the run goes: no approval waits, and none is recorded. The Core works out the ids and the names, and refuses a run of this kind that would change a name Brain did not give. The door's manifest declares the two acts in `interactive_only:`, a closed list as P-11's `unattended:` is.
    An agent alone, Auto-sync and any unattended run are refused, and the yes that stays (item 11) is of folders to make, and covers none.
    - *Fallback:* the rename asks for a yes to the exact names each time, as a closing does.
27. **"What Brain created" ends at a name somebody else gave.** That one is outside J-08, and so is the name of a folder he made and Brain only found, though it be the very one the title gives. The press that finds such a name stops, and changes neither the folder nor the one-pager. The page then shows it, and the next press renames the other alone,
    when that one's name is Brain's. Only his yes to the very name somebody gave puts Brain's over it, and covers that name alone (`opportunity_drive.rename_over`, on its exact payload). Brain knows a name when it gave it or when a look read it;
    one that no look read is read first, at a press with no gate either, for that run has only the tools that read. The name is kept to be shown, as a closing's list is (item 19). One with something nobody sees, or too long to be shown whole, is his to change in Drive.
    - *Fallback:* the title always wins, or a name somebody changed is never offered again.
28. **A press is on what he was shown.** It carries the digest of it, and the payload names the last event that changed the title or the stage, as a closing's does (item 24): when either moved, or a name did, since the page was drawn, the press is refused in words, and so is a run that waited, though the title came back. The same
    holds for his yes over a name somebody gave.
    - *Fallback:* the names alone are compared.
29. **"Desfazer o nome" puts back the names the last change replaced**, with no gate, while the ones Brain gave are still there. When that change renamed the folder and not the one-pager, only the folder goes back: the one-pager's way back from an earlier change is no longer offered. A name somebody gave since stops it, and is only replaced as item 27 says. It goes back one step, and the page then offers the title's name again: the title is still the new one.
    - *Fallback:* the way back is to change the title back.
30. **What is renamed, and what is not.** The folder that is in its place and the one-pager Brain made in it, of an opportunity that is open or delivered. A `[Done] ` stays. A dropped one's folder keeps its name: it goes to the trash. A one-pager he linked or took out is his.
    What waits to be renamed is on Pastas no Drive, and not in Revisão: a name that is behind stops nothing. Atividade records each rename, and the doc link keeps no `renamed_from`: the door's runs have the names.
    - *Fallback:* it waits in Revisão too.

The undo of a folder a round made is on Pastas no Drive, with his yes, as for any other (item 4), and its line in Atividade and in "O que o agente fez sozinho" has a Desfazer that leads there, where he gives it: the sheet of the one yes says that each folder has one, so no line says that there is none. P-13 lets Foco's Desfazer be the yes to put a block back, and gives this door nothing. "O que o agente fez sozinho" lists each folder a round made, beside Foco's removals (D-03): neither rests on a signal, and the list says that he let it.

## Consequences

- No table: what Brain knows is worked out from the door's runs. A restore of an older copy forgets the folders made since; the look
  finds them by name, and they count as folders that were there, which Brain does not undo.
- Brain cannot prove that his agent told the truth. It can only ask twice, with an agent that reads and cannot write, and say so.
- An agent with `update_file` could do more than change a name: move the file, lock it (`readOnly`), change its description, its colour, its star or its properties, turn off the permissions it inherits, and change the rules of download and of sharing by editors. The prompt forbids each that matters by its name. The look after sees a move and the names of the folder and of the one-pager, and none of the others, nor a change to another file that the agent does not tell. So the gate says what Brain asks for, and not that nothing else changes.
- An agent with `trash_file` compares and trashes in two steps, and what enters the folder between them goes unseen.
- The connector may refuse to change a file it did not make. Brain then says that the folder is where it was.
- The door asks for one more tool (`update_file`), so his consent to it is asked again, and the yes that stays ends with it (item 13).
- Only a look that was asked for a folder by its id says that it is nowhere. One that was not says nothing of a folder in the trash.
- The connector may refuse a name too: it usually changes only the files it made. The agent is told to look at `canEdit` first and not to ask for access; Brain says it in plain words, and he changes the name in Drive.
- The door's declaration has one more act with a yes (`rename_over`) and two with none (`interactive_only: [rename, rename_back]`), and no new tool. It changed, and what runs with no yes is what his consent to the door has to be to, so that consent is asked again, and the yes that stays ends with it (item 13).
- What is renamed at a press leaves a row in the egress register and an attempt with no approval, of a kind of its own (`drive_folder_name`): no other run of a folder may have none, but a look and a round's.
- After a rename the Desfazer of the folder and of the one-pager go by the new name, which is Brain's.
