# Lane plan: scope/p1-08-duplicates (#20, P1-08 Duplicates)

One PR, one commit (`Task: P1-08`, `Refs #20`). It carries a migration, so it ships alone. Database: yes
(`duplicate_pairs`, `tasks.duplicate_of_id`). Auth: no token or session change; a presence gate on merge (Q2).
Not a UI change (domain only, no variations); it is a behaviour change, so `docs/board/board.json` changes.

The oracle is Brain 2 at the pin in `test/import/oracle/BRAIN2_COMMIT` (`brainlib/dupes.py`, `cli.py` open /
not-dup / merge, the dupes cases in `test_brain.py`). `docs/reference/v2/v2-inventory/01-ledger-core.md` points
to a "§3.10 algorithm" that was never written: port from `dupes.py` directly.

## Rules to port

- Thresholds: `STRONG` 0.6 refuses on open; `CANDIDATE` 0.3 is the scan threshold. Candidates on open: open tasks
  plus tasks closed (`fechada`, not `descartada`) in the last 30 days, at most 5, sorted by (-score, code).
- Stems: `Folding.fold` the title with `TASK-\d{4,}` stripped, split on `[a-z0-9]+`; drop stopwords (the
  `portfolio.py` list), the `GENERIC` verbs, single characters and all-digit tokens; keep the first 5 characters,
  then map `SYNONYMS` (`git→githu`, `monor/repo→repos`, `reuni/call→encon`, `docs→docum`, `plani→sheet`).
- IDF weight: `w(s) = ln((n+1)/(df+0.5)) + 0.1` over all tasks (closed, dropped and merged included).
- Score: the same non-empty link gives 1.0 and stops. Otherwise the weighted Jaccard of the stems; +0.15 for the
  same deliverable, else +0.10 for the same project; with people on both sides +0.05 if they share anyone, x0.5
  if they share no one; +0.4 when either title cites the other's code; then `round(min(s, 1), 2)` half-to-even
  (`score.to_r.round(2, half: :even).to_f`), summing over sorted stems. Each score carries pt-BR reasons (`why`).
- Pair scan: unjudged pairs of open tasks with score ≥ 0.3, sorted by (-score, a, b).
- Merge (dup → keep): both exist, differ and are open. keep gets the note `unificada com <dup>: <title>` and an
  optional new title; people_add = dup's people plus dup's owner if different, minus keep's; keep takes dup's link
  if it has none; keep takes dup's due if dup's is firm and keep has none, or keep's is only suggested, or dup's is
  earlier; blockers on both sides merge without the pair itself; other open tasks blocked by dup are re-pointed to
  keep with a system note `bloqueio passou de A para B (unificadas)`; dup is dropped with `duplicate_of`.
- Not duplicate: records the judgement on A for B; reason required; note `não é duplicada de B: <reason>`.

## Behaviour

- `Task.open` raises `Brain::Error::DuplicateSuspected` (409 / exit 2) when a candidate scores ≥ 0.6, with
  `candidates: [{code, title, status, list, score, why}]`, and writes nothing. `not_duplicate_of: [codes]` skips
  the listed tasks and records them as judged; unlisted strong hits still refuse.
- `Task.similar(probe)` and `DuplicatePair.unjudged` return scores.
- `task.merge(into:)` / `unmerge`, `task.not_duplicate(other, reason:)` / its inverse, each with its event.
- A merged task shows `descartada` with `duplicate_of`; reopening clears `duplicate_of`.

## Files

- Migrations: `create_duplicate_pairs` (`task_id`, `other_id` FKs to tasks, not null, indexed; `reason` text not
  null; timestamps; unique `[task_id, other_id]`; check `task_id <> other_id`) and `add_duplicate_of_to_tasks`
  (nullable FK, indexed); `db/schema.rb`.
- `app/models/task/similarity.rb` (pure Ruby: constants, stems, weight, `score(a, b) → [score, why]`).
- `app/models/task/duplicable.rb` (`Task.similar`, the open guard, merge/unmerge, not_duplicate and inverse).
- `app/models/duplicate_pair.rb` (a row means judged "different"; `unjudged` returns unsaved instances with
  `score`/`why`).
- `app/models/task.rb` (`open(…, not_duplicate_of: [])`, the `:opened` event records it,
  `belongs_to :duplicate_of, optional: true`), `task/droppable.rb` (`duplicate_of:`), `task/reopenable.rb`,
  `task/blockable.rb` (re-point helper with its system note).
- `config/locales/pt-BR.yml`: refusals, notes and `why.*`; reword Brain 2's `--force` / `brain add` mentions.
- `docs/spec/02-domain-model.md`: the Duplicates (G-08) paragraph gains thresholds, window, `DuplicatePair`,
  merge/unmerge and `not_duplicate`.
- `docs/board/board.json`: `tarefa-nova` refusal rule; `revisao` unjudged-pairs rule; `tarefa` state
  "descartada · unificada em TASK-…"; `atividade` one-step undo of a merge; new flow `duplicata`.

## Tests (fail before, pass after)

- `test/models/task/similarity_test.rb`: stems (stopwords, GENERIC, digits, TASK-ref stripping, synonyms, accents,
  U+2028/U+2029/U+0085), IDF, same link, people bonus and penalty, code citation, half-even rounding; golden
  parity in `test/fixtures/files/dupes_oracle.json` (bakery titles, scores from Brain 2 at the pin) plus a
  live-oracle test that skips without Brain 2 at the pin (the `oracle_test.rb` pattern).
- `test/models/task/duplicable_test.rb`: refusal with candidates and nothing written; `not_duplicate_of` passes
  and records; a partial list still refuses; the 30-day window; merge moves people, link and firm due, merges and
  re-points blockers, drops dup; merge refusals; unmerge restores; not_duplicate reason and inverse; each method x
  each presence.
- `test/models/duplicate_pair_test.rb`, `test/fixtures/duplicate_pairs.yml`.
- Existing P1-04 tests whose titles now collide (`task_test.rb`, `task/dueable_test.rb`): rename or pass
  `not_duplicate_of`. Static `one_writer` and `events_immutable` stay green.

## Risks

Float parity (rounding, set order); fold parity; no project/deliverable until P1-13 (treat as blank; P1-13 wires
them in); Brain 2 counts proposals as judgements (P1-11: leave a seam); undo after later edits (Q3); O(n) open,
O(n²) scan (fine at this scale); the importer (P1-20) must not run the guard; test titles must be bakery titles
(data gate).

## Decision (options comment on #20): A

A `duplicate_pairs` row only when judged "different"; unjudged pairs computed on demand; merges by
`tasks.duplicate_of_id`. Defaults: Q1 A (open + closed ≤ 30 days), Q2 A (merge owner voice only; agent or
unattended gets `gate_required` until P1-15), Q3 A (undo restores only fields still equal to what the merge
wrote), Q4 A (`not_duplicate` allowed unattended as an agent act with `prov`).
