# 0013 — The readings of routed recall

**Status:** accepted (interpretation of K-04, I-07, spec/05 §4 and §6, spec/11 §4, P5-05). The owner may overrule any
item; each names its fallback.

## Context

P5-05 ports Brain 2's router, recall hook and `recall_rank` (`route.py`, `recall_context.py`, `recall_rank.py`) onto
Hindsight 1.3 and the memory-provider contract. Brain 2's numbers were tuned for its own server and its own store; some
do not carry over, and some of its behaviour has no counterpart in Brain 3. K-04 makes "Não consta" a valid answer and
asks every part to cite its source; inventing memory is the one error Brain may not make.

## Decision

1. **The abstention threshold is 0.40, on the memory bank's semantic similarity**, not Brain 2's 0.62. Measured again on
   Hindsight 1.3 with `bge-m3` over the P0-05 corpus (`test/vcr_cassettes/hindsight/bank_lifecycle.yml`), the right
   first result scores 0.411, 0.578 and 0.648 on the three recorded questions, so 0.62 would abstain on two of them. But
   wrong documents on the same recordings score up to 0.557 (SRC-0008 for "scheduling deliveries"), and how close a
   question nothing answers lands is not recorded: that the cut abstains for such a question is unproven until the live
   re-measure (P5-01's real-machine checks). A leg whose results carry no score (the knowledge bank's search) keeps the
   server's order and is not cut. *Fallback:* 0.62, Brain 2's, which abstains more often and answers less.
2. **2 s for each provider leg, the legs in sequence**, so a question waits at most about 4 s on the banks. Each wait of a
   call (connect, write, each read) is a socket timeout of at most the time left, and no call starts after the deadline;
   the whole call is not bounded, so a server that drips its answer can stretch one call past it. P0-05 measured warm
   calls at 20–38 ms; the margin is for a cold embedding model. *Fallback:* the legs in parallel, or a whole-call bound
   (a watchdog that closes the socket), or a shorter deadline once a live measure (P5-01's real-machine checks) allows.
3. **A bank result's label, date and supersession come from the record its code names** (`Memory::Source`: an
   original's artifact, a decision, a win), not from the bank, whose date is when Brain sent the document. A code that
   names no standing record is never cited. *Fallback:* the bank's own label and date for a result with no record.
4. **Brain 2's `memory supersede` command and its JSON store are not ported.** Brain 3 reads supersession from the
   decisions (`superseded_by`), the one place it is recorded. *Fallback:* a supersession command over a table of its
   own, if the owner wants to mark memory that no decision covers.
5. **Recall may not abstain on a real server yet.** A real nearest-neighbour search always returns its nearest
   documents. Hindsight's knowledge search gives them no score, so that leg cannot abstain at all; the memory leg cuts
   at 0.40, which a wrong document has passed (item 1). So for a question nothing in the banks answers, recall can
   still cite the nearest documents (`router_test.rb`, "cites the nearest documents for an unrelated question…",
   with the fake Hindsight's `nearest:` mode at the worst recorded wrong score). Every part still cites a standing
   record, but it is a known gap, tracked in the P5-05 checklist. A lexical gate (keep a result only if it shares a word
   with the question) was not taken: it would be a heuristic of Brain's own that drops exactly what semantic search is
   for. *Fallback and follow-up:* measure live (after P5-01) where unrelated questions land and whether the knowledge
   search with reranking returns a score, then set the cut on that; failing that, ask the knowledge bank only for a
   question the memory leg answered or one asking for a document.
6. **The dossier's excerpts are cut at the same threshold**, before they are matched to the documents the records tie
   to the subject, and the bank is asked by the subject's name. A name alone may score low on real `bge-m3`.
   *Fallback:* the linked-code filter alone, with no threshold.
7. **Age only orders results about equally close to the question** (#367). Similarity says whether a document answers;
   age says which of two that answer is still so. Brain 2 multiplied them, so with enough days any lead was gone, and of
   P0-05's recorded answers "scheduling deliveries" cited an unrelated minute (a decision, which never decays) before the
   supplier's note from its 16th day on. Brain 3 takes from the similarity at most 0.05 (`Memory::Ranking::AGE_WEIGHT`), by
   the same half-life and classes: whatever their ages and classes, no result comes before one that is closer by more than
   that. The size is read from all the recorded answers, not from that question: the right document leads the nearest wrong
   one by 0.080, 0.089 and 0.091, and most wrong ones are about 0.01 apart. Three questions are few, so P5-10i's recordings
   measure it again. A class read from a word ("decidimos") may still be wrong, and now costs at most the same 0.05.
   *Fallback:* no age at all in the order (the date is on each result), or Brain 2's product.

## Consequences

- An unrelated question gets nothing from the record leg, but may still get the banks' nearest excerpts (item 5) until
  the follow-up lands; every such part still cites a standing record, labelled from it.
- The recall hook (P5-06) passes shorter deadlines through the same `Brain::Extensions.deadline`.
- The threshold, the deadlines and item 5 are measured again on a live server once P5-01's real-machine checks run.
