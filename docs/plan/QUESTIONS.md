# Open questions

The owner's rulings are in [`../product/decisions.md`](../product/decisions.md), and they are closed. This file holds
what is still open.

**How the builder uses it.**

- Never block on a question: follow the **default** and keep going.
- Add a new question when a choice belongs to the owner (scope, UX, where data lives, what leaves the machine). Give
the options, a recommendation and the default you follow meanwhile.
- Technical choices inside the rulings are the builder's own, recorded in an ADR when they are expensive to reverse.
- When the owner answers, move the entry to "Answered" with the date and the answer, and fix the docs it touches in the
same PR.

## Open

### Q-11 Windows: WSL2 or native? (2026-12-11)

The owner ruled that Brain 3 must work fully on macOS, Linux and Windows (N-10). Today Windows runs through WSL2 and
native Windows is refused with a guide (B-05).

| Option | Trade-off |
|---|---|
| **A** Keep WSL2 and make it first class: the wizard installs and checks WSL2, the icon and the browser live on the Windows side, and CI runs the suite and the clean install on a Windows runner with WSL2 | one Linux build serves Linux and Windows; the WSL2 install asks for a reboot once ← **recommended** |
| **B** Native Windows | no WSL2, but a third platform build: Ruby and native gems on Windows, a Windows service instead of launchd/systemd, Docker Desktop for Hindsight, Solid Queue's fork mode unavailable |
| **C** Both: WSL2 now, native later | B's cost, later |
| **D** Native only | drops the working WSL2 path |

**Default until the owner answers:** A.

## Interpretations waiting for the owner's nod

These ADRs and spec sections record how the builder read rulings that pulled in different directions. They hold until
the owner says otherwise.

| Where | Reading | Ruling(s) |
|---|---|---|
| [ADR-0001](../adr/0001-active-record-is-the-truth.md) | Active Record rows are the truth, and the events table is history and provenance, not event sourcing. "Rebuild every table from events" is not a feature. | A-01, C-01 |
| [ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md) | The "command layer" is the REST JSON API with a generated catalog. The CLI and MCP are its clients. There is no custom command framework. | F-01 … F-03 |
| [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md) | Four action classes (fact, autonomous change, owner act, door) and a closed list of hard signals | D-01 … D-10, G-08, I-06 |
| [ADR-0004](../adr/0004-secrets-with-rails-encryption.md) | Secrets are Active Record rows encrypted with the instance's keys, because runtime secrets cannot live in a developer-edited credentials file | M-05, B-12 |
| [ADR-0006](../adr/0006-originals-in-active-storage.md) | Originals live in Active Storage (opaque file names) rather than a browsable folder tree | C-02 |
| [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §2, §3, §4, §5, §7, §10 | The mirror job runs the data gate before it publishes; the second reviewer also covers presence, approvals, secrets, `Outbound` and the data gate; system tests run in the Forgejo job container, never in the pre-push hook; pages ported from mockup A count as picked (E-08), others wait for the owner's letter; Brain is a `rails_apps:` entry (a second stack family, with its own Ruby job image, Dockerfile, framework and risk list), with batch and unattended work off; the preview deploys on every merge (A-13), as the platform has no switch for it | A-11, A-12, A-14, E-08, M-03, M-04 |
| [ADR-0007](../adr/0007-google-through-the-agents-connector.md) §6 | The weekly backup reaches Drive through a Google Drive for desktop folder; the agent sends an on-demand copy only when its connector can upload a binary | J-04 |
| [ADR-0010](../adr/0010-extensions.md) | The list of extension points, the manifest's shape, the slugs (`processes`, `opportunity_drive`…), `extension` as the code name, Liquid for templates and an object-free formula evaluator | N-01 … N-12 |
| [spec/06](../spec/06-doors.md) §3, [spec/07](../spec/07-agents-and-pipeline.md) §5 | Auto-sync no longer removes focus blocks of closed tasks by itself. It lists them, and the owner confirms, because D-10 forbids unattended calendar writes | D-10, J-01 |

## Answered

### Q-01 How does Brain reach Google? (2026-11-30)

**Answer: Brain never signs in to Google.** The agent's own Google connector does every Google read and write,
focus blocks included. The owner's words: "Borrow the agent's Google connector", and "If the agent can do that for
us, then use the agent's connector here too!" See [ADR-0007](../adr/0007-google-through-the-agents-connector.md),
which supersedes ADR-0005.

Why the question existed: any app that calls Google's APIs itself must be registered with Google. Brain 2 met that
rule in two ways:

- for its own calls, each user registered the app in a Google Cloud project of their own, which J-01 forbids;
- for its reads and opportunity Docs, it borrowed the agent's connector.

ADR-0005 proposed one registration by the maintainer instead. The owner chose the borrowed connector for everything,
so there is no OAuth client, no Google review and no maintainer step.

### Q-02 How does Brain sign in to GitHub for the feedback door? (2026-11-30)

**Answer: a GitHub App.** The owner chose: "GitHub App: click, type a code on github.com; the token can touch only
Brain's repo issues."

- `BVLCQ` registers the app "Brain", with device flow on and Issues read and write, installed only on `BVLCQ/Brain`.
- Brain 2's pasted token is not ported. A classic `public_repo` token, which non-collaborators need, can also push code
  to every public repository its owner can write to.

See [`../spec/06-doors.md`](../spec/06-doors.md) §8 and P6-07.

### Q-03 Where do local embeddings run? (2026-11-30)

**Answer: LM Studio, installed and wired by the wizard.** The owner: "Because hindsight embedding model isnt the best
for multi-language (pt-br, en-us, es), we must stick to the LM Studio version."

Hindsight's default embedding model (`bge-small-en-v1.5`) is English-only. LM Studio serves `bge-m3` and uses the
machine's GPU. Two consequences:

- P0-05 proves the unattended install (`llmster`, `lms get`, `lms server start`);
- P0-05 also fixes the keyword-search language, which Hindsight sets to English by default.

### Q-04 License and copyright holder (2026-11-30)

**Answer:** MIT, with the owner's full name and "BVLCQ" as the copyright holder. [`../../LICENSE`](../../LICENSE)
holds the exact line. It is the one place the owner's name may appear, and the data gate allows it there only.

### Q-05 When does the team hub publish its API? (2026-11-30)

**Answer:** build only P9-01 (the contract stub, the fake server and the privacy barrier) and wait.

### Q-06 Should the builder pause between phases? (2026-11-30)

**Answer:** no. The builder continues across phases without waiting and stops only at the owner's checkpoints
([`roadmap.md`](roadmap.md)). The owner can still ask for a pause at any phase report.

### Q-07 How does Brain use the local delivery pipeline? (2026-12-04)

The owner set up a local delivery pipeline (Forgejo, one runner per repository, a Hermes reviewer and merge check,
a GitHub mirror, Dokku). Five questions, answered:

1. **Where the code lives:** Forgejo primary; GitHub `BVLCQ/Brain` stays public as a one-way mirror of `main` and the
   tags; the Hermes reviewer replaces Bugbot, and M-04 is rewritten (A-11).
2. **CI the runner cannot do:** every PR gate runs on Brain's Forgejo runner; GitHub Actions keeps only post-merge jobs
   on the mirror: the macOS clean install, the release matrix, the weekly jobs (A-12).
3. **Dokku:** each merge deploys a bakery-demo preview, on the tailnet only; `DEPLOY` stays off until the owner's `go`
   (A-13).
4. **Plan tasks and the pipeline's issue rules:** apply the brief in full, batching plan tasks by scope too (A-14).
5. **Feedback issues:** GitHub Issues stay the public intake; a sweep copies each new one into Forgejo with a link
   back, and comments on GitHub when its fix reaches the mirror (A-15).

The reading of these answers is [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md); the move is task
P0-09.

### Q-08 What happens to Brain 2's changes after the oracle pin? (2026-12-09)

Brain 2 shipped 2.65.1 to 2.69.2 (PRs `#266`–`#275`, 2026-12-02 to 2026-12-08) after the oracle was pinned at
`90a776a`. Three of them are features, against A-04. Three answers:

1. **Closing opportunities in Drive** (2.67.0): kept in Brain 3, as a door action approved per opportunity,
   interactive only (J-08). 2.67.1's rename after a title change comes with it: interactive only, no gate of its
   own, under the door's standing approval.
2. **The oracle** moves to `cedf8dd` (2.69.2), so import parity covers the two new event types
   (`doc.close_approved`, `doc.closed`).
3. **The freeze** is reconfirmed: Brain 2 takes bug fixes only (A-04).

Every change is mapped in [`12-v2-defects-and-fixes.md`](../reference/v2/12-v2-defects-and-fixes.md).

### Q-09 How does the Dokku preview sign in? (2026-12-09)

A-13 puts a bakery-demo preview on the tailnet after every merge, so the owner can check changes from his phone.
The platform's local Dokku has no identity layer (an untrusted local process can forge a header), and Brain's session
needs a user. The preview holds only the bakery demo, so no owner data is at stake. Options:

- **A ← recommended.** The preview starts with `BRAIN_PREVIEW=1`, which signs the demo owner (`voce`) in on arrival. The
  switch exists only when that variable is set, the image carries no real data, and the preview is reachable only
  on the tailnet. Nothing else about the session changes, and `/dev/session` stays development-only.
- **B.** The preview signs in with a one-time link the deployer posts to the owner channel. More work, and the
  link expires.
- **C.** The preview shows only `/release` and `/up`; the owner checks the UI locally. The phone check of A-13
  is lost.
- **D.** No preview: evidence from the PR only.

The work continues on A until he answers. P2-02 (the owner session) builds the sign-in; P0-09 only needs `/release`.

### Q-10 Brain 3 as a Core plus extensions (2026-12-11)

**Answer:** yes. The owner asked for a Hermes-like model: features as plugins, a store, users extending Brain with their
own agents, and hard rules instead of an approval flow. He confirmed every row of the feature map, the declarative
format for everything distributed, the separate catalog repository with automatic merge, official extensions in this
repository, native local extensions in developer mode that come back on after updates, the dependency model, all of
it in 3.0, the wizard step "O que você quer usar" and the product name "Extensões". Recorded as section N of the
decisions, [ADR-0010](../adr/0010-extensions.md) and [spec/11](../spec/11-extensions.md).
