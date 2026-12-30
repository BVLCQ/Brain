# 0022 — The readings of reflect and the mental models

**Status:** accepted (interpretation of H-01, H-07, N-02, spec/05 §6, P5-07 part A).
The owner may overrule any item, and each one names its fallback.

## Context

The phase row asks for "reflect and mental models: full mode only, as in Brain 2", done when Brain 2's cases pass. Brain
2 had `brain memory reflect` (a query sent to Hindsight's `/reflect`, its `text` printed) and `brain memory models
sync|refresh|list|show` (Fase 8): a catalog of living pages per active goal, project and the most linked people, each
with the record's state written into its question, created on the server and refreshed only when asked. Both ran in
full mode only, and the models also needed `[memory] mental_models = true`, the owner's own switch, because every page
the server writes spends his LLM key. No screen pick has a place for them yet (`docs/prototipo/escolhas.js`), and no
1.3 recording of these endpoints exists: P0-05 verified the others, and this lane runs no Hindsight.

## Decision

1. **The owner's switch is a column of `MemorySetup`** (`mental_models`, off by default), set through
   `MemorySetup#configure(mental_models:)`, the one owner act that already edits the memory setup: refused outside full
   mode, kept while a change leaves it out, turned off when the mode leaves full. Its control is the Memória screen's
   (P5-10): until then no surface reaches the switch, as none reaches the mode itself. Reads (the list, a page, reflect)
   need full mode, not the switch, as Brain 2's `list`, `show` and `reflect` did.
   - Since P5-13b the control is there: a switch in Memória's Modo, shown in full mode, and the command `memory.mental_models_set`, the
     owner's or his words relayed. Turning it on writes nothing. Turning it off, or leaving full, leaves the pages on the server: they
     show again when full mode is back, until a sync that no longer names them.
   - *Fallback:* no switch, with full mode alone opening the models; or a settings command for it before P5-10.
2. **Sync and refresh are owner acts, recorded on the setup.** Brain 2's owner ran them; here the owner in person or
   relayed may, an agent alone is sent to the gate (`gate_required`) and an unattended run refused, judged before
   anything is sent. They change only the server's derived pages, never a record, so their events
   (`memory_setup_mental_models_synced` with the ids created and removed, `memory_setup_mental_models_refreshed` with
   the ids asked) sit on the `MemorySetup` that holds the owner's switch, and the drawer says what he did; a server that
   fails partway still leaves the event of what was done before (`failed: true`). Both are
   declared irreversible: a deleted model takes the page the server wrote, and a refresh's cost does not come back.
   - *Fallback:* no event, as the memory rebuild (`Memory::Sync#rebuild`), with the egress register as the only trace.
3. **Reflect is a read, for every presence**, as recall is, since it writes nothing in Brain. In full mode the server's
   LLM answers it with the owner's key, so an agent's or an Auto-sync run's reflect spends it, as Brain 2's did; the
   cost meter (P5-09) counts it.
   - It does not wait for the yes to the LLM reading the documents (P5-13), which is for keeping them: before it, the LLM reads what the
     bank has to answer what was asked, and Memória says so. So do the mental models, behind their own switch (ADR-0027 item 33).
   - *Fallback:* reflect as an attended command (`attended: true`), refused to an unattended run.
4. **The wire is Brain 2's, audited on Hindsight 1.2.0**: reflect sends `{query, budget}` and reads `text` (or
   `answer`); a model is created with `{id, name, source_query, tags, trigger}` (`trigger`: delta, no refresh after
   consolidation, at most once a day), a duplicate answers 409 and counts as kept, the list is under `items`, a page is
   `content` with `last_refreshed_at` and `last_refresh_failed_at`, refresh is `POST …/refresh`. Nothing beyond those
   fields is read. The fake Hindsight answers in those shapes; a 1.3 recording is the owner's real-machine check.
   - *Fallback:* the shapes the recording shows, in the client and the fake together.
5. **The catalog is the Core's, from the records**: every active goal and project (`mm-goal-91`, `mm-proj-91`, the
   code in lower case) and the six people with the most links (tasks they own, decisions they took, documents that name
   them), never the owner, never a merged person (`mm-pessoa-<slug>`). The question carries the status and the progress
   the model computed when the model was created, so the LLM never works them out. Sync deletes only `mm-` models
   outside the catalog; a model Brain did not create is never touched.
   - **A known gap, as in Brain 2:** sync never rewrites a model it already holds, so the state written into its
     question is the one at its creation, and a later refresh writes from it.
   - *Fallback:* sync deletes and creates again a model whose question changed, losing its page; or the people ranking
     over the last 60 days only, which Brain 2's plan named and its code did not do.
6. **The answer and the pages are clues, not facts**: labelled `[memória]`, with the page's date, and the note to
   confirm in the document before stating it (Brain 2's R9.4). Reflect gives no source codes: Brain 2 read none, and the
   1.2.0 audit pinned none.
   - *Fallback:* the sources the server's `based_on` names, grounded through `Memory::Source`, once a recording pins it.
7. **No screen in this part.** The /ask panel's "Refletir", a person's or project's "Leitura atual" and the switch on
   Memória wait for a pick or for P5-10; the commands serve agents and the CLI now.
   - *Fallback:* the part B the split plan names.
