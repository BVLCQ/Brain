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

