# 0006 — Original files in Active Storage

**Status:** accepted (interpretation of C-02); amended by P-05 (owner, 2026-12-15): the files folder is browsable by year and month, as in Brain 2. See "Amendment" below.

## Context

C-02 rules that original files (uploads, snapshots, transcripts) stay as files on disk and everything else lives in
the database. Brain 2 kept originals in a browsable `RAW/<year>/<month>/<type>/` tree. Brain 3 does not need that
tree as a working model, but it does need originals that are:

- immutable;
- deduplicated (E-16);
- readable in the reader's **Original** tab (E-17);
- included in backups (C-11).

## Decision

1. Every original is an `Original` record. It holds a code (`SRC-####`, new in Brain 3), a kind (`meetings`, `documents`, `slack`, `notes`,
   `connectors`, `github`, `images`, `videos`, `artifacts`, `misc`), the capture time, a sha256 and an attached
   file.
2. The file is stored with **Active Storage on the local Disk service**, rooted at `<data dir>/files`. Brain uses
   no cloud storage service.
3. An original is never modified. Re-ingesting the same bytes is detected by sha256, and the UI offers to link
   instead of duplicating.
4. Text extracted from an original lives in the database, so search and the agent can read it. PDF text and media
   transcripts are extracted text. The agent's structured summary is a separate `Artifact` record that points back
   to the original.
5. Snapshots that agents save (G-02) are originals of kind `connectors`, with a stable `key` and content-hash
   deduplication, as in Brain 2's `snapshot`.
6. "Mostrar na pasta" (the label on every system, O-08) and "Baixar" work from the reader. A Markdown export of any view links to its originals by
   code, not by internal path.

## Consequences

- Vanilla Rails: analysis, previews and streaming come free.
- The files folder is not meant to be browsed by hand, because Active Storage uses opaque keys. That is acceptable
  under C-02, and the reader and exports are the human surfaces.
- The Brain 2 import copies RAW files into Active Storage. It never moves them, so the Brain 2 folder stays an
  untouched archive (C-07).

## Amendment (P-05, owner, 2026-12-15)

The owner, asked in plain words whether the originals' folder could stay internal: "Quero uma pasta navegável por ano
e mês, como no Brain 2". So:

1. Each original is attached with an explicit Active Storage `key`, `<AAAA>/<MM>/<kind>/<file name>`. The year and
   month come from the capture time, and the file name is the original's own, made safe for every OS. When two files
   would share a name, the second one gets ` (2)` before the extension, then ` (3)`, and so on. `<data dir>/files`
   then reads like Brain 2's `RAW/<year>/<month>/<type>/` in Finder, Explorer or a file manager.
2. Everything else in the decision holds: the file stays immutable, sha256 dedupe still finds the original, and the
   reader keeps "Mostrar na pasta" and "Baixar". A Markdown export still links by code.
3. The folder is for looking, not for editing. Brain never watches it, so a file renamed or moved there by hand is a
   broken original. `doctor` (Saúde) reports it, and "Mostrar na pasta" says the file is missing.
4. The Brain 2 import keeps each RAW file's year, month and kind when it copies the file in.
5. **How (P1-22).** Stock Active Storage's Disk service nests each key under two two-character folders
   (`folder_for`), which would give `files/20/26/2026/12/…`. A custom `originals` service subclasses `DiskService`,
   stores at the key's own path and keeps the path-traversal checks. It overrides a private method, so each Rails
   upgrade re-checks it (A-10). The blob key is a separate attribute, `storage_key`, because `originals.key` is the
   snapshot key (§5). The importer writes the same keys on the same service.
6. **Reclassifying moves the file** to the new kind's folder. Any move copies, verifies the sha256, re-points the blob
   and only then deletes the old file. The bytes never change, so the original stays immutable.
7. `Original.missing_files` and `bin/rails originals:check` find a broken original; Saúde shows them (P8-07).

The consequence "the files folder is not meant to be browsed by hand" no longer applies.

### As built in P1-22 (#190)

P1-22 built the folder with a few differences from the text above, and left some of it for later tasks. Where the two
disagree, this list and the code are right.

- **The service.** The `local` and `test` services in `config/storage.yml` are `BrowsableDisk`
  (`lib/active_storage/service/browsable_disk_service.rb`), not a separate `originals` service. It overrides the
  private `DiskService#folder_for` only for a key that holds a `/`, so files stored under Active Storage's random keys
  stay where they are until they move. `path_for`'s path-traversal checks are unchanged.
- **The key.** `Original.capture` passes the key to the attachment, so it is the blob's own `key`. There is no
  `storage_key` column. The key is worked out only after the sha256 lookup finds nothing, so dedupe and immutability
  are unchanged (`Original::Browsable`).
- **The name.** What Windows, macOS or Linux refuses in a name (and controls, line separators and bidi marks) becomes
  `-`, spaces collapse, dots and spaces at either end go, a Windows device name (`con`, `nul`, `com1`…) gets a `_`,
  and the name is cut to 200 bytes. An empty name becomes `original`. The year and month are the capture time's in
  the machine's zone.
- **A clash** is a name taken in the folder in any case (macOS and Windows tell no difference), by an original or by a
  file Brain does not know. A file already there with the same bytes is the copy of a move that stopped halfway, and
  is taken over.
- **The one-time move.** `Original.move_to_folders`, run by `bin/rails originals:move_to_folders`, moves every
  original still under a random key: copy, check the copy's sha256, re-point the blob, then delete the old file. A
  copy that does not match is deleted and the original stays where it was. A second run moves nothing. It prints how
  many moved, how many were already in place, and the codes whose file is missing or whose copy did not match.
- **Missing files.** `Original.with_missing_file` lists the originals whose file is not where Brain stored it, and
  `Health::Checks#originals` turns them into a Saúde finding (`erro`, with the codes and file names, in pt-BR). There
  is no `Original.missing_files` and no `bin/rails originals:check`.

Not done yet:

- **The Brain 2 importer** (`app/models/brain2/writer.rb`) still stores RAW files under Active Storage's random keys
  (§4 and the last sentence of §5). Running `originals:move_to_folders` after an import puts them in their folders,
  by the original's kind and capture time.
- **Reclassifying does not move the file yet** (§6). The file stays in the folder of the kind it was captured with.
- **The move runs only from the rake task.** The installer and the update (Phase 8) are to call it, so an owner never
  needs a terminal.
- **No screen shows the Saúde finding yet.** Configurações › Saúde lists the checks in P2-11, and P8-07 adds the fix.
  "Mostrar na pasta" saying the file is missing came with the reader (P2-09, `Original::InFolder`), which also counts a
  link left in the file's place as missing.

## Amendment (P3-16c, interpretation, 2026-12-29)

**A quick note he edits points at a new file; no file is written over.** While the note waits in the inbox and no agent has read it,
`inbox.note_update` stores the new text as a file of its own, in the note's folder, and the original's attachment and sha256 move to it
(`Original::NoteEditable`). The file before stays whole beside it, its blob kept, and Desfazer goes back to it. The event names both
files and copies no text. Everything else is never replaced, as in §3.

- **Which notes.** The `captured` event of a text typed in Brain says so (`typed`), and only such a note is edited. A `.md` file sent in
  the setup has the same kind and origin, so neither tells them apart. A note imported from Brain 2 is not editable: nothing says
  whether it was typed or brought in. A note written before the event said it stays as it is too, and a new one says what changed.
- **What "read" means.** Anything in Brain that rests on the note: its artifact, a signal, a draft of the setup it was handed to, or any
  event whose source has its code. An agent of his that only read it through MCP and wrote nothing leaves no trace, and does not count.
- **The file before.** It goes in the backups while it is on the disk. If he deletes it by hand, no document is missing: nothing points at
  it, and only that edit's Desfazer is refused.

If overruled: an edit is a new original and the old one is discarded, or the files before go once the undo is past.
