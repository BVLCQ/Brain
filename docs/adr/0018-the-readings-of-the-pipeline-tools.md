# 0018 — The readings of the pipeline tools

**Status:** accepted (interpretation of G-01, G-02, G-11 as amended by N-11, L-12, spec/03 §5 and spec/07 §1–§2, P4-06
parts A and B).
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
   - `offset` is at most 100 000 000. A plain-text file (no extracted text) is read in chunks of a megabyte for each
     slice, keeping only the slice's characters (part B): `total` still needs the whole file's length, so every slice
     reads to the end, with the memory of one chunk and one slice instead of the whole file. A character a chunk cuts
     in two waits for the rest of its bytes, so the characters are those of the file read at once.
     - *Fallback:* a file read whole for each slice, as part A did.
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
   and the transcription in one transaction; part B adds the facts that ride in the same call (item 7) and PDF text
   (item 8).
   - **An original with its artifact that was never archived stays in `inbox.list`**, with `to_archive: true` and the
     count in the summary, so a run cut short between `artifact_write` and `archive` is finished by the next one. The
     list is the originals in the inbox, not only those without an artifact.
     - *Fallback:* the list of originals without an artifact, as part A had it, and a second list of those to archive.
7. **The facts are commands of the catalog, in one list** (spec/07 §1 and §2 step 5; Brain 2's `add` batch).
   `artifact_write` takes `facts`: at most 50 items, each `{command, params}`. Each runs as its own command would: its
   own controller action, judged by its own catalog schema, with the caller's voice, the model's refusals and its own
   events, dispatched inside the request (BrainMcp::InternalDispatch.nested). The caller's presence, scopes and
   transport ride in a Rack env key no HTTP client can reach, so no credential travels again, and the relay's `quote`
   travels in each body.
   - **Which commands:** `actions.open`, `actions.update`, `decisions.add`, `deliveries.record`, `deliveries.revise`
     and `people.alias`, the records an original yields. None has a gate (no fact can carry the owner's yes); no owner
     act, undo or inbox command rides in one.
   - **Order and atomicity:** the transcription and the artifact first, then the facts in their order, all in one
     transaction. The first refusal (a schema's, a presence's, the model's) undoes the whole call: no artifact, no fact,
     no event, no text. Its error keeps the fact's own code and says which fact and field (`facts/2/title`).
   - **Provenance:** a fact without `source` is sourced to the original (`SRC-0042`), where the reader looks for what
     came out of it; one without `prov` takes the call's `prov`. The call's own `source` is the artifact's, not the
     facts'. In the owner's session a fact is his word, sourced as his own call of that command would be (`painel`,
     `declarado`): his pages never assert a provenance.
   - **Undo:** each fact keeps its own event and its own inverse; undoing the artifact does not undo its facts.
   - *Fallback:* a wider list (every core `fact` command without a gate, Brain 2's `add` took every event type but the
     owner's), or the facts written first so the artifact can cite a person or deliverable added in the same call.
**Superseded by [ADR-0026](0026-a-pdf-is-read-in-a-process-of-its-own.md)** for item 8's budgets and its failed reads: a PDF is now
read in a process of its own.

8. **A PDF's text is read by pdf-reader, a pure-Ruby gem** (G-11 as amended by N-11: PDF stays in the Core; N-10;
   L-12). It reads the same text from the same file on macOS, Linux and Windows, in CI too, with nothing to install;
   poppler's `pdftotext` is on no system by default, so it would have left every machine without it on the honest
   answer for a Core feature.
   - The list says `text: pdf` from the file's type or name, without reading it; `extract_text` reads it (pages
     joined by a blank line), once per file while it stays in the process's memory, keyed by the file's SHA-256, a
     failed read included. Nothing is written: `extract_text` is a read.
   - **The read has budgets** (Original::PdfText), since the file is whatever an agent saved and a few kilobytes of
     stacked filters inflate to gigabytes: at most 32 MB on disk; 128 MB decoded by the filters, counted while Zlib
     inflates (a capped inflate, chunk by chunk, for the reading thread alone), and LZW, run-length, ASCII85 and hex
     refused before decoding when what they could make of their input would pass it (hex counts 40 bytes for each it
     takes, the memory the gem's decoder holds, so a hex stream past about 3.3 MB is not read, #57); pages read one by one up to
     2 000; the text cut at 5 000 000 characters; 30 s in all. Past any of them, or on anything the reader raises (a stack too deep, memory included), the PDF is
     unavailable here.
     - *Fallback:* the parse in a child process with `setrlimit`, which macOS does not enforce for memory, so it would
       bound only Linux and WSL2.
   - A PDF with no text in it (a scan) answers with a note to read its pages as images; one the reader cannot open
     (encrypted, damaged, a feature it lacks) answers that its text is "indisponível aqui" (L-12), never an error.
   - A PDF with text keeps its own words: the agent's `text` is refused for it (pitfall 53); a scanned one takes the
     agent's reading of its pages.
   - *Fallback:* poppler's `pdftotext` when present, with the honest answer where it is not; or the text extracted once
     at capture and kept as the original's `extracted_text`.

## Consequences

- An agent reads any text whole, whatever its shape, and can tell from the list what it must do with each original.
- Nothing in the pipeline's commands moves or rewrites a file: the folder stays as capture left it.
- A transcription is part of the original's history, with its own event and undo.
