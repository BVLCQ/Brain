# Open questions

The owner's 143 rulings are in [`../product/decisions.md`](../product/decisions.md), and they are closed. This file
holds what is still open.

**How the builder uses it.**

- Never block on a question: follow the **default** and keep going.
- Add a new question when a choice belongs to the owner (scope, UX, where data lives, what leaves the machine). Give
  the options, a recommendation and the default you follow meanwhile.
- Technical choices inside the rulings are the builder's own, recorded in an ADR when they are expensive to reverse.
- When the owner answers, move the entry to "Answered" with the date and the answer, and fix the docs it touches in the
  same PR.

## Open

### Q-01 Who owns Brain's Google OAuth client, and do we pursue verification?

J-01 rules that Brain writes to Google through the user's own consent, with a client the Brain project owns
([ADR-0005](../adr/0005-google-through-user-oauth.md)). Someone must create that client once.

| Option | Effect |
|---|---|
| **A. The maintainer's personal Google account** owns a "Brain" Cloud project, with an External consent screen. Start in *testing*; ask for verification of `calendar.events.owned` once P0-07 says what it needs. | anyone can use Brain; nothing ties it to an employer (A-07) |
| B. A workspace (organisation) account, with an Internal consent screen | no verification needed, but only that organisation's users can consent, and the project is tied to the employer |
| C. No shared client: each user brings their own | rejected by J-01 ("never ask for GCP setup") |

**Recommendation and default: A.** Until verification lands, Foco uses ICS mode for users who are not test users. Asked
in P0-07, which needs the answer.

### Q-02 Who owns the GitHub OAuth app for the feedback door?

J-06 sends feedback as GitHub issues to this repository. Device-flow login needs an OAuth app.

**Recommendation and default:** the repository's owner account creates an OAuth app named "Brain feedback", with
device flow enabled and the `public_repo` scope only. Needed by P6-07.

### Q-03 Local embeddings: inside the Hindsight container, or LM Studio?

The owner wants local memory to "install and wire it automatically, error proof".

| Option | Effect |
|---|---|
| A. Embeddings run inside the Hindsight container | one runtime, nothing else to install; the cost is image size and memory, which P0-05 measures |
| B. LM Studio, installed and wired by the wizard | Brain 2's current path (bge-m3); a second app to install and keep running, with a GUI download |

**Recommendation: A, if P0-05 shows it works at acceptable size and speed; otherwise B, fully automated.** Default
until P0-05 reports: A.

### Q-04 License and copyright holder for the public repository

Brain 2 is MIT, with the maintainer's full name as the copyright holder. A-07 asks for no personal information in the
repository.

**Recommendation and default:** MIT, with "Copyright (c) 2026 BVLCQ" (the account that owns the repository, which is
already public). Needed by P0-01.

### Q-05 When does the team hub publish its API?

Phase 9 is blocked until the team hub publishes an API or MCP contract
([`../spec/10-team-hub-client.md`](../spec/10-team-hub-client.md)). **Default:** build only P9-01 (the contract stub,
the fake server and the privacy barrier) and wait.

### Q-06 Should the builder pause between phases?

A-08 and M-04 let the builder merge its own PRs. **Default:** the builder continues across phases without waiting and
stops only at the owner's checkpoints ([`roadmap.md`](roadmap.md)). The owner can ask for a pause at any phase report.

## Interpretations waiting for the owner's nod

These ADRs record how the builder read rulings that pulled in different directions. They hold until the owner says
otherwise.

| ADR | Reading | Ruling(s) |
|---|---|---|
| [0001](../adr/0001-active-record-is-the-truth.md) | Active Record rows are the truth, and the events table is history and provenance, not event sourcing. "Rebuild every table from events" is not a feature. | A-01, C-01 |
| [0002](../adr/0002-the-json-api-is-the-command-layer.md) | The "command layer" is the REST JSON API with a generated catalog. The CLI and MCP are its clients. There is no custom command framework. | F-01 … F-03 |
| [0003](../adr/0003-autonomy-approvals-and-undo.md) | Four action classes (fact, autonomous change, owner act, door) and a closed list of hard signals | D-01 … D-10, G-08, I-06 |
| [0004](../adr/0004-secrets-with-rails-encryption.md) | Secrets are Active Record rows encrypted with the instance's keys, because runtime secrets cannot live in a developer-edited credentials file | M-05, B-12 |
| [0006](../adr/0006-originals-in-active-storage.md) | Originals live in Active Storage (opaque file names) rather than a browsable folder tree | C-02 |
| [spec/06 §7](../spec/06-doors.md) | J-05 "suggestions" become anchored Drive comments if the Docs API cannot create suggested edits (P0-07 confirms) | J-05 |

## Answered

Nothing yet. The rulings of 2026-11-30 are in [`../product/decisions.md`](../product/decisions.md).
