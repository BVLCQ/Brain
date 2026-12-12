# 10 — Brain as a client of the team hub

Team features are not part of Brain (B-01, I-01). They belong to a separate product, the **team hub**: a hosted
team system with its own members, goals, projects, processes, stakeholders and team memory. Brain is one of its
clients.

**Outside Brain 3's plan (N-11, N-13).** Nothing in this file is built in Brain 3: no stub, no fake server, no door
and no recall leg. When the team hub publishes its API, the client arrives as a new extension, `team_hub`, that only
adds, built on the Core's public source, door and memory contracts ([`11`](11-extensions.md)). This file keeps the
owner's requirements for that extension (section I of the decisions).

## 1. What Brain does with the team hub

| ID | Capability | Shape |
|---|---|---|
| I-03 | **Read** | The team hub is a source on Fontes, like a tracker. Items assigned to the owner become `mine`. The rest become `watching` or a proposal, never `waiting`, because the team owes the team, not the owner. |
| I-04 | **Link, don't sync** | A Brain project can point to a team project. Team goals live only in the team hub. Brain shows the link and the team's status beside its own project. |
| I-05 | **Publish** | A door ([`06`](06-doors.md) §2), approved per item: status, a deliverable done, a decision, a win. |
| I-06 | **Contribute to team memory** | Automatic, with no approval: facts from the owner's meetings and chats that matter to the team and are not private (decisions, status, blockers, stakeholders, who does what), sent in the team hub's contributor format. |
| I-07 | **Recall** | Personal memory first, then team memory through the team hub's API, which enforces permissions. Each result is labelled `[equipe · <ref>]`. |
| K-01, K-02, C-04 | **Later** | Import or sync stakeholders, goals, projects and portfolio items once the team hub can serve them. The owner said "keep it now, find a way to sync later". |

## 2. The privacy barrier for I-06 (deterministic, before any LLM)

I-06 removes the approval step, so the barrier that remains must be mechanical and tested. Brain 2's team-memory
plan (retired, I-02) supplies the principles that still apply:

1. **Exclusions are decided by code, before any model sees the text.** These never go:
   - one-to-ones and DMs (two participants, or a DM source);
   - the owner's notes, profile and person records;
   - questions, proposals and drafts;
   - originals of kind `notes`;
   - anything tagged private;
   - anything that came *from* the team hub (echo rule: what comes from the team never goes back).
2. **About the work, never about people.** No traits, evaluations, per-person metrics or rankings. "Who does what"
   means assignments, never judgements.
3. **Originals never leave.** Only extracted facts, rewritten, with the source cited by date and participants. The
   fact must not quote more than a short span of the original; an anti-quote check enforces this.
4. **Visible and retractable.** Every contribution is listed in "O que o agente fez sozinho" with **Desfazer**,
   which retracts it in the team hub. Retracting is one action.
5. **Absence is stated as absence.** "sem sinal há N dias", never "parado".

## 3. Contract assumptions to confirm with the team hub

These are written down so they can be checked against the team hub's contract when it exists, not assumed:

- authentication is OAuth for the owner's account, and Brain stores the token as a `Credential`;
- reads cover the owner's assignments and the team's goals, projects and status;
- writes cover publications and contributions, with idempotency keys and retraction;
- recall is one call per bank, returning a source reference per result.

## 4. Acceptance (for the future extension)

These are checked against a fake team hub server in the tests, and then against the real one:

- a meeting with team members produces a contribution;
- a one-to-one, a note and a person record produce **nothing**;
- a contribution is retracted with one click;
- items from the team hub never echo back;
- a publication needs its approval;
- team recall results are labelled and come after the personal results.
