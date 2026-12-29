# 0034 — The readings of the opportunities' one-pagers

**Status:** accepted (interpretation of J-05, D-08, P-04, P-13, spec/06 §7 and the owner's pick B of `drive-pastas`, P6-06c, P6-06d, P6-06e, P6-06g, P6-06h and P6-06j). The owner may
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
6. **After it is made, the document is his.** With no other yes of his, Brain changes nothing in it; items 9 to 11 say what another yes may change. The undo takes only the one Brain created, in its folder, with the name and the text Brain left, no comment and no suggestion. What the agent could not
   read counts as his. One a look ever saw with a text and that is empty now was emptied by him: Brain writes nothing back in it, and no undo takes it. When a writing was asked for and
   nobody read the text since, an empty one with another revision than before may be his too: his next yes says so first. The trash is asked for by the revision just looked at. A picture he put in, or a change of format alone, is not seen, and the gate says so. It goes to Drive's trash. The folder's undo still wants an empty folder, so the one-pager's comes first.
   - *Fallback:* the undo takes it whatever was written since.
7. **Its codes are written with their titles** (`TASK-0146: Trocar o forno`), what is unknown says "não consta", and a suggested score says it is one: who reads it has no Brain. A file linked to the opportunity goes by its name.
   - *Fallback:* the title alone, as in the exports.
8. **The door lists its two sources** (the root folder and the one-pager) once a one-pager Brain made was seen there, and says so in the gate. One he turned off stays off, and one he took off Fontes does not come back.
   The undo leaves the one-pager on Fontes and its gate says so: taking a source off is his alone.
   - *Fallback:* listed when the root is chosen.
9. **The Resumo is kept in step only where Brain wrote and nobody touched.** J-05 gives Brain the Resumo, and he may write in the document too. So Brain writes only inside a range it named (`brain:<key>`, and
   `brain:titulo`), in the one document it created and wrote, and only while the look finds that range once, alone in the cell beside or under its label, with the very text Brain left there or was sent to put there, and with no open comment and no suggestion on it.
   Any other line is his. It is refused, by name and with the reason. A comment the agent cannot place may be on any line, so then nothing is written. The Detalhamento, and a comment there, stop nothing. Spacing and format are not compared, and the gate says so.
   A line that reads what Brain has now is not sent again, whoever wrote it there: what somebody commented on it stays. The other lines he approved go.
   No row is put in, moved or taken out: a line outside a mark is not Brain's to write. The one exception is a row a newer Brain brought, by items 21 to 24.
   Not everything here is guarded in the same way:
   - *By Brain's code:* the text of each line against the ones Brain knows, and the mark found once; that only the lines he approved are sent, and of those only the ones the look did not find done; one writing for each yes; no writing with no revision, and none once Brain has
     changed since his yes.
   - *By Google:* a writing by a revision that is no longer the Doc's is refused (`requiredRevisionId`), and the requests of one call go in all together or not at all.
   - *Only by the agent's word:* that it read the text as it is, in every tab; that the range is all there is in its cell (`whole`); the label beside it; which line a comment or a suggestion is on, and how many it could not place; and that it sent the requests as they were given.
     A comment or a suggestion made after the look may not change the revision, so then the writing goes, over a line somebody just commented on.
   - *Fallback:* nothing in a document that was made, as item 6 had it before.
10. **Each time with his yes, to those very lines, before and after.** All go, or none: one that is his by now stops them all, and his next yes is to the others. The writing names the revision the look read, so what is typed in between
   keeps it out. While nobody knows whether a writing went in, the gate says both texts, and Desfazer waits for a look; so a one-pager he links meanwhile leaves Conferir o Resumo, which then only looks. Auto-sync does none of it (Q-125); Q-123's yes is to the folders that are missing, and to nothing else.
   It is irreversible in Brain, which writes there only what it has now and keeps no copy of what he had. Google has a version history, but it may merge the revisions of a Doc, so the exact text of before may not be there: the gate says that this has no Desfazer, and shows
   the text of before, to be copied. When a writing went in by half, or nobody could check it, the outcome names the lines that are as he approved, those that are as before, those that are his, and those nobody could read. An opportunity that ended may still have it, since its last stage is what the document lacks.
   - *Fallback:* Q-125's option B, a yes that stays.
11. **When the two disagree, he settles it, and Brain overwrites neither.** The page names each line that is his, why, what Brain has for it, and what he can do. It asks which one counts only of the problem and the suggestion, which Brain has as he wrote them: if Brain's does, he puts that text in the document; if the document's does, he corrects the opportunity.
   The title and the other lines Brain builds from the opportunity's fields, so it cannot always come to say his: he corrects the field, or leaves the line as it is (item 15). A line whose mark is gone is never Brain's again: he keeps it by hand,
   or puts the document in the trash and has another made.
   Once a look finds that the two agree, the line is Brain's again, unless its mark is gone: a line somebody erased whole loses the range, and stays his. Brain keeps no text of his, so it cannot show him what a "Brain's counts" button would erase, and there is none.
   An edit in a line that did not change in Brain is seen at the next look he asks for (Conferir o Resumo), and not before.
   - *Fallback:* spec/06's first wording, where the agent applies his answer over the edited line.

12. **`Fontes` holds the files themselves, and only those the agent can write whole.** What goes through the connector passes through the model, which writes text and nothing else (P0-07). So a `.txt`, `.md` or `.csv` document goes, with his yes to all its text, as the
   same kind of file (`disableConversionToGoogleType`). One of another type, one that does not fit in one request (item 5), and one with characters nobody sees are refused before his yes, each with the reason. Nothing is cut or converted (Q-129).
   - *Fallback:* Q-129's options B or C.
13. **A document is an original of the kind `documents` that was processed and is no snapshot**, linked to the opportunity or in its evidence. J-05 keeps meetings, conversations, notes, videos and snapshots in Brain, and the Core refuses them whoever asks, before his yes and again before the agent
   starts. It also refuses a name, a type or a text that is not that very original's: the extension only says which one. One in the inbox waits, since its kind comes from its file's name alone. An original processed under the wrong kind still goes, if he says yes to its text.
   - *Fallback:* he confirms the kind of each.
14. **One `Fontes`, and one copy of each document.** The first copy makes `Fontes`, under the same yes, whose gate says so. A file there whose name begins with the original's code, or is its file's name, is its copy, whoever put it there. The look after reads the file back, and a text whose size is not the one
   Drive says is no reading. When the agent wrote another text he is told, and Desfazer takes that file out. A file that turns up after one was asked for, and that no answer says the agent created, is not said to have been there before: he is told that nobody confirmed who made it, and whether its text is the one he approved, and Brain does not trash it. Desfazer takes only a file Brain made, with the name and the text it was left with; `Fontes` stays, and so does the original.
   What is known is of that folder: when the opportunity has another, its documents may be copied there, and the copies in the one of before are left as they are.
   - *Fallback:* `Fontes` made with the folder.
15. **He may leave a line that is his as it is, and Brain asks no more about it** (Deixar como está, P6-06j). It takes the line off the card's list, whatever the reason it is his, and it is his word alone: nothing goes to Drive, no run starts, and it is no yes to one.
   What is kept is the digest of what he was asked: the Doc, the line, the text Brain had for it, why it was his, and the look that first found it his. When Brain's text or the reason is another, he is asked again; when both are again the ones he answered, his answer holds, if it is his last on that line.
   A line that was Brain's again in between, or that is in another Doc, is a new question. The press names the digest of what the page showed, so a page left open while the line changed is refused, in words, and leaves nothing. Voltar a perguntar takes his answer back. So does Desfazer, which gives back the answer that stood before, if there was one.
   **A line he left stays his when it is as Brain left it again** (a comment resolved, an edit he took back), if his answer still stood then. J-05 has Brain keep the Resumo in sync, and he took this line out of that in so many words, about this very text; nothing he did in the document says the contrary. So Brain asks once more, Voltar a atualizar or
   Deixar como está, and writes nothing in it, whatever he says yes to beside it, until he says Voltar a atualizar. From then on each change waits for his yes, as for any line. If his answer had ended (Brain's text or the reason had changed, and he had not answered again), the line is Brain's again as item 11 says.
   What he changes in the document in a line he left is not a new question: Brain keeps no text of his, so it cannot tell. The lines that are his stay out of Revisão: one is found only by a look he asked for, and is on the same card. The outcome of a look names a line he left as left, and asks nothing about it.
   - *Fallback:* a change in Brain ends his answer for good, also when the text comes back; and a line that is as Brain left it again is kept in step again, with his yes to each change, and no question.
16. **Evolução da solução is the opportunity's history, and nothing else** (P6-06g). It is a line of the Resumo as any other: Brain works it out, he reads it whole before his yes, and it is kept in step by items 9 to 11. It tells, in the order they were recorded, the title it was mapped with and the ones it was given since,
   each move of its stage with the reason, what it became in the plan, and the notes the owner left in Brain 2 (Brain 3 has none). Other changes of its fields are not in it: the other lines say what they are now. An empty history says "não consta".
   Of several titles given one after the other in one day the last one counts, and one that gave back the title of before is no change; with a move of its stage between two, both are told, as Brain 2 did. One mapped in another stage than the first says which, and why. A reason is told in 180 characters and a note in 220, as Brain 2 did, and of more than twelve moves the first and the last eleven are, with how many are left out:
   item 5 cuts nothing of what he wrote, but nobody can shorten a history, and one too long would keep the opportunity from ever having a one-pager.
   Its first line says what takes care of the opportunity now, and since when; one that was dropped has no such line (Brain 2 kept it), since nothing takes care of it: that the plan took it is told on its day, and Relacionado still names the project. When the plan took it on a later day than Brain wrote the document, it says also that the Detalhamento is the idea of before.
   An extension reads that history through `Brain::Extensions.histories`: the events the owning extension exports, and Brain 2's told as those.
   A document made before the row existed does not have it, and gets it only by items 21 to 24.
   - *Fallback:* the whole history, however long; or only the titles and the plan.
17. **The way from one one-pager to another is its address, written out after the title** (`OPP-0092: Título (https://…)`), the first time a text names that opportunity. Brain 2 made the title itself a link. Here a line that changes is written by the name of its range, and the Docs API gives a link only to a
   place counted in the document: the place would be an agent's word, in a document that he may have edited, which item 9 keeps out. As text, the address is read before his yes, compared with the rest of the line, and a line changes when the other opportunity gains or loses its one-pager. The Detalhamento has it as it was
   when it was written. The address is of the one he linked, or of the one the last look saw in the other opportunity's folder. It gives nobody access: who may open the other document is Drive's to say.
   - *Fallback:* the title as a link, with a place each look counts, checked against where Brain would have it.

18. **A suggestion goes at the end of the document, in one request, in the Docs API's suggest mode** (P6-06h). Google's guide, read on 2026-12-29 (its page is of 2026-09-30), says that with `writeControl.writeMode: SUGGEST` "all updates in the request" are processed as suggestions, and the
   reference of the connector's `update_doc` (of 2026-12-18) has that field, whose default is to edit. P0-07 saw it work. The place is `endOfSegmentLocation`, which is Google's to find: Brain 2 put it at the end of the right subsection, at an index an agent counted, which item 9 keeps out. So the text itself says which subsection it is about. It goes as plain lines, since a
   style needs an index too, and it goes only to the one-pager Brain made and wrote, of an opportunity that goes on. There is no Desfazer: he takes it or refuses it in the document.
   - *Fallback:* the end of the subsection he names, at an index the look reads; or any one-pager of the opportunity, one he linked included.
19. **The look tells a suggestion from an edit, compares the whole document, and is not told what it looks for.** It gives apart the text, everything that is only suggested and everything suggested to go; Brain compares, and keeps digests of each. After a writing, what is suggested must be what was before plus this text, once, spacing apart and wherever the two meet (Google joins
   neighbours), and the text and what is suggested to go must be as they were. Anything else is a failure: an agent that adds a sentence inside the suggestion, or beside it, puts under his account what he did not approve. If somebody else wrote or suggested in between, it is a failure too, whose words say that it may be so. The comparison is made once for each writing, by the first look that reads the
   document, whichever yes that look is under: one an earlier yes sent is said first, and then nothing is written. A text found in the document that no look saw as a suggestion was taken in by somebody or **written straight in**: Brain cannot tell the two, says both, and gives the way back (the document's history of versions). Google may keep a change and lose its suggestion (the guide's
   `ALL_FAILED_UNKNOWN_REASON`), which the connector does not report: this look is what catches it. One yes sends an agent to write once. A change of format, and a comment, are not compared.
   - *Fallback:* the agent's word, without the second look; or his text alone looked for.
20. **What was refused is what was there and is gone, for two looks.** The first look that does not find it, waiting or in the text, only says so, since an agent may leave one out; the next one settles it. That text is then not left again, in this document or in another of the same opportunity. A look goes on asking for the refused ones, and one that is there after all is waiting again. A Doc in
   the trash, or emptied, says nothing of them. One he took in and rewrote before any look counts as refused too: Brain cannot tell the two, and does not insist. One no look ever saw may be left again, by a yes whose gate says that nobody saw it, and so may one that went straight in and that he took out. Brain knows a text by its digest, spacing and the way accents are written apart: the same idea in
   other words is another text, and so is one that names a record whose title changed since, for the title is part of what is written. So `opportunity_drive.show` gives the agent the ones that were left, the ones refused in an earlier one-pager included, and what became of each, and its prompt tells it not to say a refused one again. A copy that was restored does not have the refusals that came after it, and the gate
   says so. Nobody watches the document: what became of a suggestion is known at the next look, which he asks for (Conferir as sugestões) or which comes with the next suggestion.
   - *Fallback:* a press of his that says that one was refused; or a look in each round of Auto-sync.
21. **A row a newer Brain brought goes only in a document that reads whole as Brain left it** (P6-06k, on Q-126's default B). That is the one Brain created and wrote, whose text, the Detalhamento included, has the digest of what Brain wrote there, with every mark in place, and no comment or suggestion on the Resumo, from the top of the document to the end of its tables, the names of the rows included, nor one the agent could not place. Anywhere else nothing is
   written, and the page says why in one line, with what he can do. A suggestion or a comment that is certainly in the Detalhamento stops nothing: it is after the table, and moves no place in it. It compares the text of the body: a change of format, a blank or a picture outside the table, and what is in headers, footers and footnotes, are not seen, and the gate says so. Only rows of the second table go in: a column that is missing in the first would need every cell of it moved.
   - *Fallback:* option A of Q-126, no row at all; a new column, when a version brings one.
22. **Brain works out the place, and the look has to agree.** Google's guide (Tables, read on 2026-12-29; its page is of 2026-09-03) gives an index to the table, to each row and to each cell, so Brain knows where each text begins, counted from the start of the table. The look copies from the Docs API where each marked text, its row and its table begin, and where that table ends: all have to be where Brain
   counts them, in one table. So no row is longer or shorter than what Brain wrote, the last one included: a blank, a line break or a picture, which the texts do not tell, stops it, and the page says to mend it. An empty line above the table moves them all alike and does not matter. `insertTableRow` names the table and the row it goes under, the requests go from the last row to the first, and the writing names the revision that look read, so Google refuses it if the document moved since. Each row gets its mark in the same request.
   Not seen on a real Doc: the same guide says that a table cannot be created and filled in one request, since "index translation" shifts what comes after. It says nothing of a row put in a table that is there. If Google refuses, nothing goes in; if it puts a text elsewhere, the look after it says so.
   - *Fallback:* two requests, the rows first and, after another look, their texts and marks.
23. **It is an act of its own, `page_add_rows`, and his consent is asked again.** What he had said yes to is that Brain updates the lines it wrote and nobody changed; a new row is something else in his document. So the door declares it (`page_add_rows: per_item_exact_payload`, with the tools it had), its words say it, and the yes that lets Auto-sync make folders ends with the
   declaration, as item 18's act already made it end: nothing with that act was released. It has a gate, a button, a line in the history and a reason for having no Desfazer that speak of adding. The look that settles a writing nobody saw is Conferir o Resumo (`page_sync`): it writes nothing.
   - *Fallback:* a parameter of `page_sync`, whose gate shows the exact rows, and which asks for no consent.
24. **After the writing the whole document is what it was, plus these rows.** The first look that can read it judges, whichever yes it is under: the text against the digest of before with the rows in their places, everything only suggested and everything suggested to go against what they were, each mark in its place. Anything more, less or elsewhere is a failure that says which, and that somebody may have written in
   between. A row whose text is right and whose mark is not is his from then on, as in item 9. Until a look judged it, the check is all there is (Conferir o Resumo): no suggestion and no Desfazer, and no second writing. One yes writes once; taken up again it only looks, and says when an earlier look had told already. From then on the rows are lines like the others (item 9). Desfazer has none for the rows alone: he takes the row out in the document, and it is then his. A row he writes himself is not recognised: the page goes on saying that it is lacking, and says so.
   - *Fallback:* the marks of the new rows alone, without the rest of the document.

## Consequences

- **The document's tables and what is in them go in one request, which Google's guide says cannot be done.** Its page on tables (read on 2026-12-29) says to
  insert the table first, read where it begins, and write its cells by a second `batchUpdate`, since the indexes shift. Its page on batches says that requests
  are applied in order, each on what the ones before left, and all or none; and its reference says where a new table begins. Brain works out each index from
  that, in a document that is empty, as Brain 2 does. No real run of this Brain has shown it yet. If Google refuses, nothing is written and he is told.
  - *Fallback:* two requests, with a look between them, under the same yes.
- No table: what Brain knows is worked out from the door's runs (`Doors::OnePager::Standing`), as for the folder.
- The answer of a look carries the text of the document through this computer. Brain compares it and keeps ids and answers to its own questions, never a name or a text.
- The declaration of the door changed (two tools, two acts), so his consent to it is asked again.
- A creation whose answer was lost leaves an empty Doc that Brain does not write in: nothing proves it is Brain's. He puts it in the trash, or writes in it.
- What Brain knows of each line comes from the looks too: they keep, for each, which of Brain's own texts it had, or why it is his, and never his text.
- The name of the file on Drive follows the title only by a rename, with its folder's, at his press (P6-06i, ADR-0033 items 26 to 30). The title in the document follows with the Resumo.
- `Fontes` keeps the folder's own Desfazer from working, also when it is empty: he puts it in the trash himself, or closes the folder once the opportunity is dropped (ADR-0033 item 17).
- The door may leave suggestions (`page_suggest`), with the tools it had: his consent is asked again, and the yes that lets Auto-sync make folders ends, since it is to the declaration (ADR-0033 item 11): the door's page says so.
- The door may add rows (`page_add_rows`), with the tools it had: item 23.
- The text of a suggestion he approved is kept in Brain, in the run that took it. What the document says is not.
- One-pagers of Brain 2 get no new row: this Brain did not write them, and does not know the last text they had (Q-126). The page says that he adds it himself.
