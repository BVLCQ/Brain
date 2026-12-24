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
