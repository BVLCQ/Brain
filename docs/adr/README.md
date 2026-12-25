# Architecture decision records

An ADR records one decision: the context it was made in, the decision itself, and its consequences. ADRs are
append-only. Never edit the decision of an accepted ADR. To change it, write a new ADR that supersedes it, and add
a `Superseded by` line to the old one.

| Status | Meaning |
|---|---|
| **accepted (owner)** | The decision restates an owner ruling ([`docs/product/decisions.md`](../product/decisions.md)). |
| **accepted (interpretation)** | The agent's reading of rulings that pulled in different directions. It holds until the owner says otherwise. |
| **proposed** | Waits on a Phase 0 proof or an owner answer. |
| **superseded** | Replaced; the line names the ADR that replaced it. |

Write a new ADR when a choice is expensive to reverse, or when it is the kind of thing a later contributor would
reopen without knowing the reason. Name it `NNNN-kebab-title.md`, use the next free number, and keep it under one
page: Context · Decision · Consequences · Status.

| # | Title | Status |
|---|---|---|
| [0001](0001-active-record-is-the-truth.md) | Active Record is the truth; events are the history | accepted (interpretation of A-01, C-01) |
| [0002](0002-the-json-api-is-the-command-layer.md) | The JSON API is the command layer; the CLI and MCP are its clients | accepted (interpretation of F-01–F-03) |
| [0003](0003-autonomy-approvals-and-undo.md) | Autonomy, approvals and undo | accepted (interpretation of D-01–D-10, G-08, I-06) |
| [0004](0004-secrets-with-rails-encryption.md) | Secrets with Rails' own encryption | accepted (interpretation of M-05, B-12) |
| [0005](0005-google-through-user-oauth.md) | Google through the user's OAuth consent | superseded by 0007 |
| [0006](0006-originals-in-active-storage.md) | Original files in Active Storage | accepted (interpretation of C-02) |
| [0007](0007-google-through-the-agents-connector.md) | Google through the agent's connector | accepted (owner ruling, Q-01) |
| [0008](0008-packaging-and-distribution.md) | Packaging and distribution | accepted (interpretation of B-03, B-05, B-06, L-03) |
| [0009](0009-delivery-through-the-local-pipeline.md) | Delivery through the local Forgejo pipeline | accepted (owner rulings A-11–A-15, Q-07; points 2, 3, 4, 5, 7 and 10 are interpretations) |
| [0010](0010-extensions.md) | Extensions: a Core, official extensions and declarative extensions | accepted (owner rulings N-01–N-12, Q-10; the extension points, manifest shape, slugs and code name are interpretations) |
| [0011](0011-the-terminal-makes-its-own-token.md) | `brain auth login`: the terminal makes its own token | accepted (interpretation of spec/03 §3, P4-01: the login, the 4-hour run token, `via: cli`, relay on by default) |
| [0012](0012-the-memory-runtime-in-the-core.md) | The memory runtime lives in the Core | accepted (interpretation of B-04, N-02, spec/05 §1, P5-01) |
| [0013](0013-the-readings-of-routed-recall.md) | The readings of routed recall | accepted (interpretation of K-04, I-07, spec/05 §4 and §6, P5-05: the 0.40 threshold, the deadlines, labels from the records, no `memory supersede`, the abstention gap, the dossier's cut) |
| [0014](0014-the-readings-of-planejamento-writes.md) | The readings of Planejamento's writes | accepted (interpretation of C-09, D-04, K-01, spec/04 §4, P3-09: Novo objetivo's key, one command per action, Fechar, declared progress, the status enum, Reabrir, removed nodes' history, no export folder, structural examples, approvals are not history, the gate over a form, `brain_planning.tree` left for a later task) |
| [0015](0015-the-readings-of-ask-sessions.md) | The readings of /ask sessions | accepted (interpretation of P-08, P-14, P-15, D-06, P5-05: no relayed quote, the 10 s window, the global log filter, `secure_delete` on the primary, read tokens list titles, whole-conversation delete) |
| [0016](0016-the-readings-of-connecting-agents.md) | The readings of connecting agents | accepted (interpretation of F-09, U4, spec/07 §6, P4-08: stdio with a token file, Brain edits the files itself, the marked block and the JSON entry as its own mark, TOML read line by line, YAML never rewritten whole, no config folder for Cursor, an existing config folder only, no shell profile, what Desconectar removes, Ruby's fsync) |
| [0017](0017-the-readings-of-configuracoes-writes.md) | The readings of Configurações' writes | accepted (interpretation of B-14, G-03, G-04, spec/06 §2, spec/07 §7, P3-13: owner acts, the door switches, the theme on the server, preferences, no `auto` window, a source's undo, a repository's folder through its links, what the picks left to other tasks) |
| [0018](0018-the-readings-of-the-pipeline-tools.md) | The readings of the pipeline tools | accepted (interpretation of G-01, G-02, G-11, N-11, spec/07 §2, P4-06 part A: `archive` marks processed, the list says whether there is text, slices by characters, `source_key`, the transcription as the original's text, the facts in part B) |
| [0019](0019-the-readings-of-sources.md) | The readings of sources | accepted (interpretation of G-03, G-04, N-02, spec/07 §7, P4-07 part A: the window as the first read's reach, a quiet window as a good read, only a read source takes a report, a report as any presence's fact, the error as untrusted text, the sensitive folders; #71: watching a document as listing a source, and whose a source is) |
| [0020](0020-the-readings-of-the-local-decider.md) | The readings of the local decider | accepted (interpretation of N-11, L-15, H-07, G-08, spec/05 §6, P5-08 part 2: an empty lock keeps it refused, the watch restarts it, its jobs keep the watch out, its lock and any answer on its port, no port repair until a stop, downloads outside Outbound) |
| [0021](0021-the-readings-of-hard-signals-and-the-rich-close.md) | The readings of hard signals and the rich close | accepted (interpretation of D-01, D-02, D-03, G-07, G-10, spec/07 §3, P4-09 part A: the agent finds the signal and Brain grounds it, the signal in the command it allows, an agent's merged PR names its snapshot, the win when the agent says so, the documents in the close's record, the undo takes back the win, a watched task never closes alone, the done mark stays a fact) |
| [0022](0022-the-readings-of-reflect-and-mental-models.md) | The readings of reflect and the mental models | accepted (interpretation of H-01, H-07, N-02, spec/05 §6, P5-07 part A: the owner's switch on `MemorySetup`, sync and refresh as owner acts recorded on the setup, reflect as a read, Brain 2's 1.2.0 wire, the Core's catalog, clues not facts, no screen yet) |
| [0023](0023-the-readings-of-the-recall-hook.md) | The readings of the recall hook | accepted (interpretation of H-05, K-04, L-02, spec/05 §5, spec/07 §6, P5-06: the script as a pipe, text or 204, 1 s legs, the token alone, Claude Code first, one script in Brain's folder with the token through a pipe, the prompt judged as a question, the PT-BR envelope, the entry judged by its token file, what Desconectar takes, Saúde's daily read) |
| [0024](0024-the-readings-of-the-cost-meter.md) | The readings of the cost meter | accepted (interpretation of H-01, H-07, spec/05 §2 and §7, P5-09: the server's own record read live and kept 35 days, the prices a measured catalog in the extension, the decider counted from the egress register, the calendar month in the machine's zone, no number in place of one it could not read, the card on its own and `memory.cost` for every presence) |
| [0025](0025-the-readings-of-the-backup.md) | The readings of the backup | accepted (interpretation of C-11, J-04, N-12, P-16, ADR-0004, spec/06 §6, P6-05a: a copy is a folder, one moment and the files its rows name, read back before it is announced, the folder the owner's in person, the mark that says which copies Brain may delete, the weekly look, what is not in a copy, the last whole copy that is never deleted, the consent that is to the folder; P6-05b: a restore is the owner's in person, believes a copy as far as it is checked, moves two folders with every connection closed, stands or goes back whole) |
| [0026](0026-a-pdf-is-read-in-a-process-of-its-own.md) | A PDF is read in a process of its own | accepted (interpretation of L-12, N-10, N-11, #68: killed from outside on time and measured memory, one at a time, nothing of Brain's in it, nothing left alive, not read again until the owner asks; supersedes the budgets of 0018 item 8) |
| [0029](0029-the-readings-of-the-exports.md) | The readings of the exports | accepted (interpretation of J-03, J-09, E-18, K-05, spec/06 §4, P6-03: a kind is a builder class, both formats always, the remembered destinations without an event, the Markdown as a Doc on Drive, Brain's own folder first, the undo as a new revision, the record page, synced folders, Auto-sync's step left to P6-04, what an export leaves out) |
| [0031](0031-the-readings-of-the-setup-wizard.md) | The readings of the setup wizard | accepted (interpretation of B-13, B-14, N-02, N-13, O-04, P-17, P-19, U6, U9, spec/08 §4, P8-04: progress read and never stored, a second face of the same commands, a frame outside the shell, first run as a Brain with no owner, the owner's in-person introduction, a way to begin from an extension that is off, one approval for the tree, the demo as another process) |
