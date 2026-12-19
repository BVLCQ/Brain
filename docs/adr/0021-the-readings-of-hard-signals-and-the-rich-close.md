# 0021 — The readings of hard signals and the rich close

**Status:** accepted (interpretation of D-01, D-02, D-03, G-07, G-10, ADR-0003 and spec/07 §3, P4-09 part A).
The owner may overrule any item, and each one names its fallback.

## Context

D-01 lets the agent act alone on a hard signal, D-02 asks that its close be rich (how, outcome, the documents, the win and
why it matters), D-03 lists every such act with its undo, and G-07 calls whatever finds the signals "watchers". P1-15
built `Evidence` (the closed list of four kinds, each grounded in what it was read from) and the policy that lets an agent
or an Auto-sync run close only with one; P3-15 built "O que o agente fez sozinho". Nothing let a signal reach a command:
an agent alone met `gate_required` on every close (P3-07's checklist). Brain 2 had no watchers; its `action close
--delivery` recorded a delivery beside the close in one batch.

## Decision

1. **The agent finds the signal; Brain grounds it.** In this part the watcher is the agent's reading of the sources it
   already pulls (the `update` and `dump` prompts say what counts: a card in a done status linked to the task, a merged
   PR or a default-branch commit that cites the code, a meeting that happened with its transcript). Brain refuses a kind
   outside the list and a signal without what it was read from (`Evidence.record`). The app-side git watcher, which turns
   new default-branch commits that cite a code into `pr_merged` signals, is part B: it reads the commits P4-07's
   `Repos::Fetch` brings, which is not on `main` yet.
   - *Fallback:* none needed for part A; part B adds the app-side watcher whatever the reading.
2. **The signal travels in the command that it allows**, as `signal` (the kind) with `signal_original`, `signal_quote`,
   `signal_card`, `signal_pr` and `signal_commit` (`Evidence::PARAMS`), on `actions.close` and `plan.set_deliverable`. It
   is recorded with the change in one transaction (`Evidence.recording`): a refused change leaves no signal, and a refused
   signal no change. A command never takes an existing signal by its id, so a signal recorded for one task cannot be
   reused to close another. What only a signal says, given with no kind, is refused rather than dropped.
   - *Fallback:* an `evidence.record` command of its own, and the change naming the signal's id.
3. **An agent's merged PR names the snapshot it saved.** The model takes a PR or a commit by its number alone (local git,
   spec/02), which is what Brain reads itself (G-04) and part B's watcher records. Through a command, an agent alone or an
   Auto-sync run names the original it saved of the repository (`signal_original`, G-02), so what it read is there to
   check; a number alone is its word only, and is refused (`validation`). The owner and a relay may give the number alone.
   - *Fallback:* the number alone from any voice, as the model allows.
4. **The win comes when the agent says there is one.** The rich close records a win when the call gives its title
   (`win`) or its impact (`impact`); its result is the close's outcome, and its evidence is where the signal is and the
   documents, each once. A task that already has a win has it updated instead (D-02's "records or updates"). Brain 2
   recorded one by itself whenever an outcome came with a project, a deliverable or a task it unblocked; the owner's own
   Concluir keeps its two fields and records no win, as it does today.
   - *Fallback:* Brain 2's rule in `Task#close`, for every voice.
5. **The documents are the close's record, not a column.** They are kept in the close's event (`documents`, the
   originals' codes, at most 20, each one Brain holds) and in the win's evidence. "O que o agente fez sozinho" shows the
   closure as the owner's pick A of `sozinho` draws it (how, outcome, the record and the win), with no documents row.
   - *Fallback:* a `documents` row in that closure, read from the event (a UI change, with its evidence).
6. **Undoing the close takes back what it did to the win**, while the win still holds it: the win it recorded is
   withdrawn, the revision it made is revised back, and a win the owner changed since keeps his change. Withdrawing a win
   is a delete, so it is the owner's (D-04: an agent alone meets the gate, an unattended run is refused); its undo puts the
   win back on the same row, under the same code and with the provenance it had, so its earlier events still reach it. Recording a win is therefore undoable from the drawer, like every other fact with an
   inverse, and `deliveries.record` names `events.undo` as its inverse instead of being irreversible. The redo of the reopening closes the task again with its how and outcome; the win comes back from its own
   entry.
   - *Fallback:* the close's undo reopens only, and the win stays until the owner removes it.
7. **A watched task never closes alone** (G-10: `watching` is never auto-closed). An agent's or an Auto-sync run's close
   of a `watching` task is refused, signal or not, with the advice to propose it; the owner and an agent relaying him
   close it.
   - *Fallback:* the watched task closes on a signal like any other.
8. **A deliverable's done mark stays a fact.** Spec/02 has `mark` as a fact anyone records, so an agent marks without a
   signal as before; with one (ADR-0003's example: its PR merged) the mark carries the signal and is listed in "O que o
   agente fez sozinho" with its undo. A signal marks only `feito`.
   - *Fallback:* the done mark becomes an autonomous change, which an agent alone makes only on a signal.

## Consequences

- An agent can now close alone. The mitigations of ADR-0003 hold: every close is listed with its signal and its undo,
  and a signal needs what it was read from; text an agent read can still persuade it, which the undo answers.
- The policy table of D-01 is tested through the command layer (`test/integration/autonomy_signals_test.rb`): the close
  and the done mark × the owner, a relay, an agent alone and Auto-sync × no signal and each kind.
