# 0006 — Original files in Active Storage

**Status:** accepted (interpretation of C-02).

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
