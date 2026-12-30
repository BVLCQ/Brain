# 0027 — The readings of the Memória screen

**Status:** accepted (interpretation of L-14, P-10, H-06, H-07, spec/05 §7 and the owner's pick C of `cfg-memoria`,
P5-10a). The owner may overrule any item; each names its fallback.

## Context

P5-10a builds the Memória screen as the owner picked it (`cfg-memoria` C, "Números no topo"): four tiles, the recall
test, Modo, Provedores. The spec's sentence for the screen is "every apply on this screen is a live job", and L-14
turns Brain 2's three loose ends (the key is per provider, the recall ceiling, the Base URL) into test cases. Nothing
says what an *apply* is — the write, the runtime's side, or both — where a pasted key may travel, or what a slot's
"Testar" can honestly ask the pinned Hindsight 1.3, whose `/health` answers `{"status":"healthy","database":"connected"}`
and nothing about the slots.

## Decision

1. **An apply is the owner's act in his request, and the runtime's side is the live job.** The controller calls
   `MemorySetup#configure` — the consent recorded before anything is saved (P-10), the keys replaced, the event
   written, one transaction — and then starts `memory_apply`, whose steps are the runtime's own:
   `repair("recreate")` (the server recreated from the env file, freshly written) and the five verify checks. The
   reason is a secret's path: `Run#arguments` is a persisted row, and a pasted key never becomes a persistent copy
   (review pitfalls 58); it rides the request alone, filtered (`secret`), into its Credential. The kinds are declared
   once, beside the runtime's own (`Memory::Runtime::Kinds`), so there is no second way to run a job; Saúde's fix and
   the repairs start theirs the same way. Nothing applies when memory is `none`, and the refusal says so.
   - *Fallback:* if the owner wants one job of everything, the key's form splits from the choice (the key pasted
     through `settings.credential_set` as today, the choice then free of secrets), and the whole apply becomes a
     run's step.
2. **Each apply is marked as having no undo, and says why before it is applied.** The Trocar dialog says the previous
   provider's key is cleared and does not come back (H-06); `Configurable`'s declarations carry the irreversible
   reasons (`acts :changed, irreversible: "the previous vendor's key is cleared…"`, ADR-0003). The undo is the owner's
   next choice.
3. **A slot's "Testar" asks what the pinned image can answer.** The job `memory_slot_test` runs the probe the slot
   really has: the server's health, then the verify check that exercises the slot — store for the LLM (full mode
   extracts through it), store and recall for embeddings and reranker (embed and rank the probe document, forgotten
   again) — and, for the decider, one judgement on the two demo tasks (`Memory::Decider#check`, the server-health step
   skipped, with the reason in words). A slot the mode does not run is refused with the reason, not started, and a
   second memory job waits for the one under way (`Kinds.running?`), as Saúde's fix keeps. **Q-45** asks whether
   Hindsight should gain a real per-slot probe; the default until the owner answers is this.
   - *Fallback:* B of Q-45 — one pinned endpoint in the hindsight extension, recorded like the verify checks.
4. **The tiles that would wait for the server read in their own frame.** Custo do mês and Servidor render between the
   other two tiles inside one Turbo Frame (`settings_memory_status_path`), so the page never waits, as the cost card
   already does; the frame answers both in one GET, both faces. "No ar" is said only when the health check was
   answered — never promised from a state file (pitfall 27). A tile with nothing to show says so in words: memory off,
   no provider on, no document handed to the banks, nothing that could be read.
5. **The recall test is a read, stateless.** A GET with `?pergunta=` answers in the frame with the router's own answer,
   shown as the /ask panel shows it (the legs in order, each part with its source, up to five, "Não consta"), and the
   JSON face answers exactly what `memory.recall` answers. It writes nothing — no conversation, no event — and the
   owner's question is filtered from the log (`pergunta`, as `question` is). It reaches only what the router already
   reaches, under the purposes it already has: no new outbound purpose, no new host.
6. **The L-14 cases are tests, and stay tests.** `test/models/memory/loose_ends_test.rb` holds the three: the key is
   per provider (across two switches, on the owner's path), the recall ceiling is preserved across a change of mode
   and of provider, and a custom provider's Base URL survives saving the mode and the other slots. Each went red under
   its planted fault (the clearing dropped; the endpoint dropped; the probe skipped; the blank question accepted) and
   passes restored.
   - *Fallback:* none — this is the ruling (L-14) read as tests, which is what it says.

## Amendment (P5-10h, interpretation, 2026-12-25)

The memory server's Atualizar (`memory.update`), read against ADR-0003 (presence, the gate, undo) and spec/05 §1 and
§7, on the defaults of Q-47 A, Q-48 A and Q-49 A until the owner answers. The owner may overrule each; it names its
fallback.

7. **The server's update is irreversible, with its reason.** The previous image stays on the machine and the memory
   bank's archive stays in the data folder until the next update; going back would lose what was written to the memory
   since, so it is the owner's restore, not an undo, and nothing in the UI imports after a *successful* update. This is
   ADR-0003's exception ("unless marked `irreversible` with a reason"), applied where the app's own update already
   applied it (B-08, B-16). The job's cancel stays on its card, and a *failed* update restores by itself inside the step
   that failed: that is the act keeping its promise, not an undo.
   *Since P3-16d (ADR-0003's amendment), the command's undo takes the job out of the queue, as the toast always did, and this
   reason is said by the dialog: the update that began is what has no way back.*
   - *Fallback:* Q-48 B — a "Voltar à versão anterior" command of its own, with its gate, refused if anything was
     written since.
8. **The gate binds the plan the owner read, and asks before anything else.** What the ticket carries is the plan, not
   the command's (empty) params: the image the server runs and the pin this Brain brings, the documents Brain keeps per
   bank, the restart, and the restore promise (ADR-0003 #102, "shows, binds and writes one plan"), so an image or a bank
   that changed since the dialog asks again. The refusals — nothing to update, the server never started, the server
   down, a job under way — come before the dialog, in the starter's words (ADR-0003 #60 item 3), and no call that leaves
   the machine runs inside the gate's transaction (Outbound's rule), so the gate asks the server before its own. The
   update brings the file's pin, never `current_image`: the server stays on the image it runs
   until the owner presses Atualizar. A relay cannot start it without the owner's literal words, and the owner's dialog
   is the only thing a ticket is minted from.
   - *Fallback:* Q-47 B — no gate, one press, as the prototype draws it.
9. **The memory bank's restore is into a fresh bank, through an anchor, and the knowledge bank's by a sync.** The
   server restores only into a bank that does not exist and records the operation against one that does, so the way
   back deletes the bank, imports the archive against an anchor of the run's own, reads the operation there and recounts
   by document id; the knowledge bank has no transfer on the server, so its texts (Brain's own) are sent again by the
   knowledge leg of a sync. The bank is deleted only after the previous image is up and healthy and the archive on disk
   is whole; a failed update keeps its archives and says where they are, and when the previous image does not come up
   nothing else runs (Q-49 A: nothing is emptied by itself).
   - *Fallback:* Q-49 C — a repair on Saúde, "Restaurar dos arquivos", the owner presses.

## Amendment (#392 and #393, interpretation, 2026-12-26)

10. **A server keeps its version until he presses Atualizar.** Before, whatever recreated the server (a change of mode or
    provider, a repair, the watch's start after a restart of the computer) also moved it to the version this Brain pins, with
    no copy and nothing said. A change of provider is not a yes to that. So the way he takes is never held: his change is applied to the
    version that is here, and the Servidor card goes on naming both. A version that no longer runs at all is not moved by
    itself either; Atualizar asks for a server that answers, so that one stays with him. A lost `memory-runtime.json` changes
    nothing in this: the container that is here says its version, and one whose version cannot be read is refused, never started over.
    - *Fallback:* the change is refused until he updates, as the setup's step refuses its Instalar.
11. **A key alone is a change of memory** (#393). The server reads its keys only as it is created, so one that leaked or ran out stayed
    in use after the page said the new one was saved. It starts `memory_apply`, which takes memory off the air for a moment, as item 1's changes do.
    With the extension off nothing can apply it, and the server, which goes on by itself, keeps the old one: the page says so, and
    turning the extension on starts the job, for what he changed is his act already, whoever presses the switch.
    - *Fallback:* the key is only saved, and the page says so, with a button beside it that applies it.

## Amendment (#407, interpretation, 2026-12-26)

12. **What leaves is said by what is chosen, never by the mode.** H-01 says of embed "nothing leaves the machine"; H-07 lets each of its
    parts run at a provider outside, and P-10 asks the screen to say "what leaves the machine and to where". So "nada sai" is
    a finding, not embed's description: every sentence about it comes from `MemorySetup::Leaving`. Four readings with it:
    an address on his own network leaves this computer, and is called another computer of his network, not the cloud; a part
    whose provider has no key yet is told as leaving, since the text would go with the first call; what a part sends is on its form
    in every mode, `none` included, because what he chooses there leaves the day the mode is on; and Privacidade's count is
    "do Brain", since the memory server's own sends are not in the register (P-18), which one line there now says.
    - *Fallback:* the cards describe the mode with the default providers, and only "O que sai da máquina" says what is so.
13. **The mode is called "embed", not "embed (local)".** The place was never the mode's, and the prototype's card is just
    "Embed". It is a word on his screen, so it is put to him (Q-110).
    - *Fallback:* Q-110 B or C.
14. **A server is what it was created with, and Brain keeps that.** Item 12 took the words from the choice alone, and a server
    whose apply never reached it went on sending to the provider he had just left while the screen said that nothing leaves. So the
    runtime writes, beside the version and as it does it (#392), each part's provider and outside hosts; between the
    writing and the server answering, both the old and the new are kept, since either may be the one that runs. A difference is told on every
    page, mended by Reparar, and holds what Brain would hand the server: the documents he asked about, and by the same reason his
    questions, which the vectors' provider reads too. A server Brain does not know is told as unknown and is not held: every
    server started before this would stop learning until he pressed a button, for a difference that most of them do not have.
    - *Fallback:* the words and Reparar stay, and the sync goes on as before.

## Amendment (#406, interpretation, 2026-12-26)

15. **A server too old to start is left where it is, and an empty memory starts beside it.** Item 10 left that server with him: Atualizar asked
    for one that answers, Reparar recreated the version that does not. The issue names two ways out, a copy of the files as they
    are or an empty memory. This is the second. The memory is derived (H-02) and Brain still has what it fed it, while a copy of the files opened by
    the new version is the very thing item 10 refuses, over a copy: whether it opens at all would be known only by trying. With new volumes
    nothing is copied, so nothing is half copied, and the old files stay until he removes them. It is the same button, command and
    gate as the update, because it is what he asked for, with a plan that says what is different. It is offered only after a start was
    seen to fail, and tries that start once more first, because the price is real: what only the old server had concluded, and in full
    mode the LLM's cost of reading everything again. Brain has no button that removes the old volumes; it says their names.
    LM Studio off, or a provider that refuses a key, stops any version, so neither is told as the version's fault: the first is looked
    for and started before the version is judged, and the second is the plan's first line. A new version that fails before its checks are over goes back to
    the old one by itself, as the update does, rather than by a button of its own: he pressed for a memory that works, and was
    told the old one would stay as it was. A mark of what was meant is not enough for that: Docker off in the middle left the new,
    empty server under a record that named the old one. So the record follows the container Docker shows, at the cost of one listing at
    each look, which also finds what no job of Brain's put there.
    - *Fallback:* the pin on a copy of the old volumes, and the empty memory only if that does not start.

## Amendment (P5-12, interpretation, 2026-12-29)

16. **On an Intel Mac, only the local embeddings are missing, and only they are off.** LM Studio does not support that processor; OrbStack and
    the Hindsight image do, by their own pages ([checklist](../plan/checklists/P5-12.md)). So embed and full stay, with the vectors of a cloud, asked for
    in the same act as the mode, since the mode alone would run what is not there. An address of his own stays too, in Provedores:
    what serves it is his. The mode before he chooses is `none`: no cloud is chosen for him (P-10).
    - *Fallback:* memory `none` only.
17. **A choice this computer cannot run stops the jobs, never the choice.** A restore brings what he had, and changing it for him would lose
    it for the day the data goes back. So the restore is not refused, the choice stays, no job of the server starts, is retried or is resumed,
    and each page says the two ways out. He may change the other parts meanwhile, or a refusal over the vectors would keep him from the way out.
    - *Fallback:* a restore there turns memory to `none`, and says so.
18. **A local decider that came with such a Brain does not hold him either.** It is refused when asked for, as before (H-07), but standing there
    from another computer it no longer refuses every other change on an Intel Mac. Elsewhere that refusal is as it was.
    - *Fallback:* he turns the decider off first.
19. **Only a Mac known to have an Intel processor is one.** A Ruby built for Intel also runs on Apple Silicon (Rosetta), so macOS is asked, as
    `script/install` does, and such a Mac is Apple Silicon for all of Brain, its updates included. One that does not answer is refused nothing: an
    offer that fails at the install is said there, while a refusal by mistake has no way round.
    - *Fallback:* a Mac that does not answer is treated as Intel.
20. **`memory.mode_set` takes the embeddings' provider and key on any computer.** The form shows them only where they are needed; a command
    that exists on one machine alone would make the contract depend on where it is read.
    - *Fallback:* two commands, the provider first and then the mode.
21. **`none` that nobody chose is told apart by the event.** On an Intel Mac a provider or an imported key saved first leaves the mode at
    `none`, and the setup would call that "Desligada, como você escolheu". The change says in its event that it brought no mode
    (`mode_by_default`), until one does; a row whose events say nothing is his choice. It needs no column.
    - *Fallback:* a column of its own, in a migration.
22. **A line of the standard input names its secret when a command has more than one.** By place, one piped key went to the first secret, so the
    embeddings' key replaced the LLM's, which never comes back. A command with one secret is as it was (spec/03 §4).
    - *Fallback:* one secret in each command: the embeddings' key by `settings.credential_set` alone.

## Amendment (P5-13, interpretation, 2026-12-29)

23. **Entering full mode waits for the yes; leaving it does not.** With the LLM's settings on, Hindsight consolidates whatever the bank has, so putting
    them on at once would spend on what he was not asked about. So the bank goes on as embed's until he confirms the rebuild. Leaving
    full spends nothing, so its settings go at once.
    - *Fallback:* what he writes after the change goes to the LLM at once, and only the old documents wait.
24. **A new bank waits as well** (Q-145, the owner's). The mode's form cannot say what the first read costs, and the rebuild already does.
    - *Fallback:* a bank with nothing in it starts with the LLM.
25. **How each document was read is in its row's signature**, not in a column: an old row truly says embed, which is how every bank was made
    before this, and a restore or an import carries it with no migration. An **older Brain** does not know the mark: to it no signature
    ending in `:full` is the text's, so it sends each document again, whole, and takes the row of the yes (item 29) for a document he
    removed, forgets it, and goes on as before this. Back in this version, the yes is asked again. It never sends more than it did.
    - *Fallback:* a column of `memory_documents`.
26. **The rebuild's yes also covers what only the server knows.** Documents Brain has no record of are counted in the preview, cleared with
    the rest, and bound to the digest. A foreign bank under Brain's name is taken over only by that yes.
    - *Fallback:* they stay, and the LLM consolidates them with his.
27. **The consent is not asked again apart.** What he agreed to in choosing the provider ("para extrair fatos, consolidar e refletir") is what
    is sent now, but nothing was read by the LLM until this version. So the rebuild says again to whom the text goes and what for,
    and its button is a yes to both.
    - *Fallback:* the provider chosen again, for who was in full mode before this version.
28. **The estimate is Brain 2's premises, not a measure**: per piece of 3,000 characters, what extraction and consolidation read and write. The meter
    has the real figure after.
    - *Fallback:* "custo não estimado" until a real month is measured.
29. **The yes is one record, for one LLM** (`Memory::Agreement`, found in review). It was spread over the rows' marks, the preview's digest and
    the job, and none said to whom. Now it is a row beside the documents', and every sender asks it: the provider, its address and the
    models that extract and consolidate, and the job it was given in. Another of these, a **model of the same vendor** too since the
    cost is another, asks again; a new key, another price of the same model or the model of the reflections does not. It covers
    what he writes or sends to Brain after it, as the gate says, and ends with the first text kept whole, or with an import of a Brain 2
    (P9-03d, [ADR-0036](0036-the-switch-from-brain-2.md) item 27: until then it covered an import too), and an ended one comes back from no saved copy of the rows. A restore ends it too when it brings a text that the server's account has not: a yes given on the copy of before an import is no yes to the copy of after it. So he may leave full mode and
    come back with nothing written, and pay nothing.
    - *Fallback:* it ends as he leaves full mode, and coming back always costs a rebuild.
30. **A job does what its plan said.** A renewal keeps the LLM of the plan he confirmed, or none; when that is not what stands as it sends,
    every text goes whole and the page asks for the yes. A rebuild tried again goes on from where it was cut, since what the LLM read
    under that yes is paid; a new one, with a new yes, starts over. Neither sends to a server still made with another LLM.
    - *Fallback:* the renewal is refused, and he starts it again.
31. **What is to leave the bank is a row until it is gone**, the documents of nobody's too, and while there is one the LLM does not consolidate, whoever asks for
    the settings. One the server fails to delete is tried again and said on the page; the rest go on.
    - *Fallback:* the rebuild fails whole at the first it cannot delete.
32. **What an LLM wrote is never told as the record's** (`Memory::Citation`). In full mode the bank answers with facts its LLM drew. Such a fact is
    a way to its document: what is cited is Brain's own text of it, the passage with the most of its words (two at the least, a person's name being none), with the record's label.
    With no such passage it is `[memória]`, with the note to confirm it, no date and never "vale"; to a question for the exact words it is
    no answer.
    - *Fallback:* every fact is `[memória]`, and the document is only linked.
33. **The yes is for keeping them; reflecting and the mental models do not wait for it.** They are asked for, one at a time, and the
    provider he chose is his consent to what they send (P-10, [ADR-0022](0022-the-readings-of-reflect-and-mental-models.md) item 3). The
    sentences now say it.
    - *Fallback:* both are refused until the yes.
