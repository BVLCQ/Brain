# 0033 — The readings of the opportunities' folders

**Status:** accepted (interpretation of J-05, J-08, D-08, H-06, spec/06 §7 and the owner's pick B of `drive-pastas`, P6-06). The
owner may overrule any item; each names its fallback. Items 1 to 10 are built with P6-06a. Items 11 to 16 are P6-06b's
and hold only if the owner answers A to [Q-123](../plan/QUESTIONS.md); until then item 1 stands alone, each folder with its own yes.

## Context

The door that keeps the opportunities on Drive may be approved once. J-05's own row does not say so: it says what the folders and one-pagers are, and who
writes what in them. The words are [ADR-0003](0003-autonomy-approvals-and-undo.md)'s, in the row of class 4: "**refused** for Auto-sync, except door 6 (approved once, J-05)", there since its first
version (2026-11-30), which the owner accepted on 2026-12-15 (P-04: "ADR-0003 stands as accepted by the owner"); and [ADR-0007](0007-google-through-the-agents-connector.md) §7's: "the opportunity door is the
only one that acts unattended, because it is approved once (J-05)". P-04 sums the ADR up as "anything that leaves the machine wait for the owner", and D-10 names P-11 alone as its exception. A ruling wins over an ADR, so
whether this door may act with nobody there is asked of him (Q-123). Items 11 to 15 are the narrow yes that would answer it: nothing goes until he, in person, said that these may. "The approval of J-05" below is that one. The pick draws one card for each request, with exactly what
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
   its folders but the Desfazer of the one Brain made. Closing them is J-08's (P6-06f).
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

The undo of a folder a round made is on Pastas no Drive, with his yes, as for any other (item 4), and its line in Atividade and in "O que o agente fez sozinho" has a Desfazer that leads there, where he gives it: the sheet of the one yes says that each folder has one, so no line says that there is none. P-13 lets Foco's Desfazer be the yes to put a block back, and gives this door nothing. "O que o agente fez sozinho" lists each folder a round made, beside Foco's removals (D-03): neither rests on a signal, and the list says that he let it.

## Consequences

- No table: what Brain knows is worked out from the door's runs. A restore of an older copy forgets the folders made since; the look
  finds them by name, and they count as folders that were there, which Brain does not undo.
- Brain cannot prove that his agent told the truth. It can only ask twice, with an agent that reads and cannot write, and say so.
