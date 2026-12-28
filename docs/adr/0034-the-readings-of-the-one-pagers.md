# 0034 — The readings of the opportunities' one-pagers

**Status:** accepted (interpretation of J-05, D-08, P-04, P-13, spec/06 §7 and the owner's pick B of `drive-pastas`, P6-06c). The owner may
overrule any item; each names its fallback. None of them rests on the one yes that stays (Q-123): each document has his yes to exactly that text.

## Context

J-05 has a one-pager for each opportunity: a Resumo that Brain owns and a Detalhamento that is the editors' after it was written once. The connector's
`create_file` makes a Google Doc and `update_doc` writes in it, so a document takes two writes, and Brain sees neither: it knows what his agent says. The rulings
leave open what one yes covers, which document is an opportunity's one-pager, where the Detalhamento waits for his yes, and what an undo may take. The folder's
own readings ([ADR-0033](0033-the-readings-of-the-opportunities-folders.md) items 2 to 5, 9 and 10) hold for the document too, but where an item below says otherwise.

## Decision

1. **Each one-pager has his yes to its whole text**, the Resumo and the Detalhamento, read in the gate as the document will read. An agent that relays him names the
   digest of it. Nothing makes one in a round.
   - *Fallback:* none is needed; it is the narrower reading.
2. **One yes, two writes, each asked for once.** The agent creates the Doc empty; then, in another turn that has no tool to create, it applies the list of requests Brain worked out from the payload.
   The Docs API takes all of a list or none of it, so a Doc is empty or whole. One left empty by a cut is written by his next yes, in the same Doc.
   - *Fallback:* `create_file` with the text in it, and no named ranges, which part d needs.
3. **A Google Doc in the opportunity's folder that is called a one-pager and has the code is its one-pager**, whoever made it. Brain makes no other and writes nothing in it, an empty one
   included, unless the door recorded it as Brain created it. A `one-pager` linked to the opportunity, by him or by Brain 2, is its one-pager too,
   when the link certainly points at a file on Drive. One that points elsewhere (a path of Brain 2's, a page) is named on the page and keeps none from being made: no agent finds it on Drive. With two or more, none is made and none is picked.
   - *Fallback:* only the one Brain created counts.
4. **The Detalhamento is kept nowhere before his yes.** It comes with the request; after it, the run keeps it, and a blank one means the last he approved. A page asked for by its address would leave the text in the log,
   so an agent learns the whole text and its digest from the refusal of a request with no digest, and shows him that.
   - *Fallback:* a draft of its own, in a table.
5. **What does not fit in one request to the agent is refused before his yes**, and nothing is cut. A door's prompt may be 24,000 characters where every other is 10,000, because each line of a document
   costs several more in the API's own requests; Windows takes 32,767 in a command line.
   - *Fallback:* 10,000, which holds a Resumo and about a page.
6. **After it is made, the document is his.** The undo takes only the one Brain created, in its folder, with the name and the text Brain left, no comment and no suggestion. What the agent could not
   read counts as his. One a look ever saw with a text and that is empty now was emptied by him: Brain writes nothing back in it, and no undo takes it. When a writing was asked for and
   nobody read the text since, an empty one with another revision than before may be his too: his next yes says so first. The trash is asked for by the revision just looked at. A picture he put in, or a change of format alone, is not seen, and the gate says so. It goes to Drive's trash. The folder's undo still wants an empty folder, so the one-pager's comes first.
   - *Fallback:* the undo takes it whatever was written since.
7. **Its codes are written with their titles** (`TASK-0146: Trocar o forno`), what is unknown says "não consta", and a suggested score says it is one: who reads it has no Brain. A file linked to the opportunity goes by its name.
   - *Fallback:* the title alone, as in the exports.
8. **The door lists its two sources** (the root folder and the one-pager) once a one-pager Brain made was seen there, and says so in the gate. One he turned off stays off, and one he took off Fontes does not come back.
   The undo leaves the one-pager on Fontes and its gate says so: taking a source off is his alone.
   - *Fallback:* listed when the root is chosen.

## Consequences

- No table: what Brain knows is worked out from the door's runs (`Doors::OnePager::Standing`), as for the folder.
- The answer of a look carries the text of the document through this computer. Brain compares it and keeps ids and answers to its own questions, never a name or a text.
- The declaration of the door changed (two tools, two acts), so his consent to it is asked again.
- A creation whose answer was lost leaves an empty Doc that Brain does not write in: nothing proves it is Brain's. He puts it in the trash, or writes in it.
- Left to the next parts: Evolução da solução, the links between one-pagers, the title and the Resumo in sync, `upgrade` (P6-06d); Fontes and the suggestions (P6-06e).
