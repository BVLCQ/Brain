# Phase 6 — Doors

**Goal:** every narrow write to the outside world works end to end. Each is approved, logged in the egress register
and undoable. Spec: [`../../spec/06-doors.md`](../../spec/06-doors.md). Brain 2 cases: the focus and gcal tests,
`test_oppdrive.py`, `test_feedback.py`, `test_issue24_feedback_retract.py`, `test_publicguard.py`,
`test_eng_publicguard.py`.

**Exit:** every door works on the demo against fakes, and against the owner's real accounts in a manual run. The
privacy suite proves egress per door state × memory mode: with every door closed and memory local, there are zero
outside requests.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P6-01 | Google connection | Conexões › Google per [ADR-0005](../../adr/0005-google-through-user-oauth.md) as settled by P0-07: desktop PKCE on loopback, refresh token as a `Credential`, revoke and re-consent; the Picker for folders | request tests with a fake Google; a manual consent recorded (no data) | J-01, M-05 | P0-07, P3-12 |
| P6-02 | Foco | the planner (shifts, busy time, earliest deadline first, buffer, daily cap); `FocusPlan` and blocks; the week grid; approval bound to the digest; apply to Google (marked events; re-read and check the mark before any change) or ICS; the sync job removes blocks of closed tasks; undo deletes the created blocks | the focus and gcal cases; the "unmarked event untouched" test | B-14, J-01 | P6-01 |
| P6-03 | Exports | kinds: dashboard snapshot, opportunity map, goal, project, person, week, recap; Markdown + **rich interactive offline HTML** (the compiled CSS in both themes, small inline JS, no network); local folder + a Drive folder, remembered per kind; replace with the previous version kept for undo | an export renders offline (a test opens it with the network blocked); replace and undo round-trip | E-18, J-03, K-05 | P6-01 |
| P6-04 | Goal export folders | a per-goal destination (local or Drive); "Exportar goal" writes `brain-goal.md` and `brain-goal.html`, replacing the earlier ones; Auto-sync refreshes local folders only | system test; Auto-sync never writes to Drive | C-09 | P6-03 |
| P6-05 | Backup and restore | `VACUUM INTO` + Active Storage files + `events` as JSONL + settings and preferences + a manifest (path, size, sha256); weekly and on demand; local + Drive (own `brain-backup-*` files only); restore into a new data directory → verify → switch → keep the previous for rollback; recovery key | restore round-trip on the demo; `master.key` never in a backup | C-11, J-04 | P6-01 |
| P6-06 | Opportunity folders and one-pagers | root folder; one subfolder per OPP (`OPP-####: título`); a one-pager Doc with named ranges `brain:*`; `Fontes` holds document originals only; Resumo sync; divergence → a question (o Brain vale / o doc vale); Detalhamento written once; suggestions as anchored comments (per P0-07); refusals (outside the root, a second one-pager); never deletes, renames, moves or shares | Brain 2's oppdrive and one-pager cases against a fake Drive and Docs | J-05 | P6-01 |
| P6-07 | Feedback as GitHub issues | GitHub device-flow login (**OWNER**: create the GitHub OAuth app, Q-02); moulds = `.github/ISSUE_TEMPLATE` (a test compares them); the public-text guard (a port of `publicguard.py`, no override, never echoes a value); the agent rewrites examples with the bakery; draft → approve exact text → publish → daily sync; withdraw; retract | Brain 2's feedback and publicguard cases; a guard test per refusal type | J-06 | P3-03 |
| P6-08 | Portas and Privacidade | Portas: each door's switch, what it does in one sentence, connection state and destinations; Privacidade: the policy and the egress register in plain words; the privacy suite complete | the privacy suite asserts the page lists exactly the allowed destinations | H-06, J-07 | P6-01 … P6-07 |
| P6-09 | Report | `docs/reports/phase-6.md` with the manual runs against real accounts (no data) | merged | — | P6-08 |
