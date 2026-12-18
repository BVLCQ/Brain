# 0018 — The readings of the pipeline tools

**Status:** accepted (interpretation of G-01, G-02, G-11 as amended by N-11, spec/03 §5 and spec/07 §2, P4-06 part A).
The owner may overrule any item, and each one names its fallback.

## Context

Spec/03 §5 names `brain_inbox`'s actions (`list`, `snapshot_save`, `archive`, `extract_text`, `artifact_write`), and
spec/07 §2 walks the agent through them. Brain 2's tools were shell commands over files in the vault: `snapshot --key`,
`raw archive` (a move of the file into `RAW/<Y>/<M>/<type>/`), `artifact`, `add --file` (a batch of ledger events), and
readers that cut a long one-line transcript at its first line (2.66.0). Brain 3's originals are rows with their files
already in a year and month folder from capture (ADR-0006), and its commands are the JSON API (ADR-0002).

## Decision

1. **`archive` marks an original processed.** Brain 2's `raw archive` moved the file; Brain 3's file is in its folder
   from capture, so nothing moves on disk. The command is `inbox.archive`, the model's `Original#process`, refused
   without an artifact (spec/02 §4). `inbox.discard` takes an original out without one, with a reason.
   - *Fallback:* the name `process` (`brain_inbox.process`), as spec/02 calls the method.
2. **The list says whether there is text, not the text.** spec/07 §2 says each original "comes with" its extracted text.
   The list gives the text's source (`extracted`, `file`, or none) and, without text, a note of what to do (look at the
   image, transcribe the audio or video); `extract_text` reads the text in slices. A list carrying whole texts grows as
   long as its longest transcript, the shape 2.66.0 broke on.
   - *Fallback:* the first slice of each text in the list.
3. **Slices count characters**, never bytes or lines: `offset` and `limit` (at most 100 000), with `total` and
   `next_offset` (empty at the end). The text is given exactly as stored, line separators and controls included, so the
   slices joined are the text; the JSON escapes what a terminal would act on.
   - *Fallback:* none needed for a one-line text; a line-based reader is what 2.66.0 fixed.
   - `offset` is at most 100 000 000. A file-backed text (no extracted text) is read whole for each slice, since `total`
     needs its length; at 32 MB at most that is a known cost, and reading only up to `offset + limit` is a part B
     follow-up.
4. **The snapshot's key is `source_key`.** The CLI refuses `--key` as a secret's flag (spec/03 §4), so a param named
   `key` could never be passed from the CLI.
   - *Fallback:* another name the CLI accepts.
5. **The agent's transcription is the original's text.** `artifact_write` takes `text`, kept as the original's
   `extracted_text` (where the reader, search, the memory and `extract_text` already read), recorded as
   `original_transcribed`, in the artifact's transaction. Only for an original Brain has no text for: one whose file
   Brain reads itself (plain text) is refused (`text_readable`), so the agent's words never stand in for the source's.
   A second, different text is refused, never replaced in silence; the same text again records nothing. Its undo takes
   the text away, and that undo's undo brings it back.
   - *Fallback:* a text file attached beside the original.
6. **"Atomic with the facts" is built in two parts** (A-17 split). Part A writes the artifact, its people, its plan nodes
   and the transcription in one transaction. The facts that ride in the same call (spec/07 §1 and §2 step 5: tasks,
   decisions, wins…, Brain 2's `add` batch) are part B, with PDF text extraction; until then the agent writes them with
   their own tools, as the `dump` prompt says.
   - *Fallback:* none: part B is planned on issue #70.
   - Also part B: an original with its artifact that was never archived leaves `inbox.list` (which lists the originals
     without an artifact) while its status stays `inbox`; part B lists it with a flag that says to archive it.

## Consequences

- An agent reads any text whole, whatever its shape, and can tell from the list what it must do with each original.
- Nothing in the pipeline's commands moves or rewrites a file: the folder stays as capture left it.
- A transcription is part of the original's history, with its own event and undo.
