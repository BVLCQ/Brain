# 0033 — The readings of the opportunities' folders

**Status:** accepted (interpretation of J-05, J-08, D-08, H-06, spec/06 §7 and the owner's pick B of `drive-pastas`, P6-06). The
owner may overrule any item; each names its fallback. All of them are built with P6-06a.

## Context

J-05 lets the door that keeps the opportunities on Drive be approved once. The pick draws one card for each request, with exactly what
goes and its own button. The rulings leave open what the first part may do before that one approval exists, how Brain tells an
opportunity's folder from any other, and what an undo may take away. Brain does not see his Drive: it knows what his agent says of
it. The options are in the task's checklist ([`P6-06`](../plan/checklists/P6-06.md)).

## Decision

1. **Until the approval of J-05 is built (P6-06b), every folder has its own yes**, on its exact payload. The page says that Auto-sync
   makes, closes and deletes none. When the manifest declares `sync: on_enable`, the declaration changes, and his consent to the door is
   asked again.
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

## Consequences

- No table: what Brain knows is worked out from the door's runs. A restore of an older copy forgets the folders made since; the look
  finds them by name, and they count as folders that were there, which Brain does not undo.
- Brain cannot prove that his agent told the truth. It can only ask twice, with an agent that reads and cannot write, and say so.
