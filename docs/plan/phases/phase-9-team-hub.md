# Phase 9 — Brain as a client of the team hub

**A later extension** (N-11): the client is built as the `team_hub` extension on the Core's source, door and memory
contracts, outside 3.0.

**Status: blocked** until the team hub publishes its API or MCP contract (QUESTIONS Q-05). Spec:
[`../../spec/10-team-hub-client.md`](../../spec/10-team-hub-client.md). Nothing may be built against a guessed API.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P9-01 | Contract stub and fake server | the contract assumptions of spec/10 §3 as a Ruby interface; a fake team hub Rack app for tests; the privacy barrier's deterministic exclusions (spec/10 §2) as a pure function with table tests | the barrier table test green: one-to-one, DM, note, profile, person record, question, proposal, `notes` original and echo all excluded | I-06 | Phase 4 |
| P9-02 | Source (read) | the team hub as a `Source`: items assigned to the owner → `mine`; the rest → `watching` or a proposal, never `waiting` | tests against the fake, then the real API | I-03 | the published API |
| P9-03 | Link, don't sync | a project points to a team project; the team's status shown beside it | system test | I-04 | P9-02 |
| P9-04 | Publish door | status, deliverable done, decision, win: approved per item, through `Outbound` (`door.team_hub`), undoable | door contract tests | I-05, J-07 | P9-02 |
| P9-05 | Contribution to team memory | automatic, no approval (I-06), through the barrier (P9-01) plus the anti-quote check; every contribution in "fez sozinho" with one-click retract | the spec/10 §4 acceptance list | I-06, D-03 | P9-01, P9-04 |
| P9-06 | Team recall leg | personal first, then team through the hub's API; results labelled `[equipe · <ref>]` | router tests | I-07 | P9-05 |
