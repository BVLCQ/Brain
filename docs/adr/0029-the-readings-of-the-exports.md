# 0029 — The readings of the exports

**Status:** accepted (interpretation of J-03, J-09, E-18, K-05, spec/06 §2 and §4, and the owner's pick A of `mapa`,
P6-03). The owner may overrule any item; each names its fallback. Items 1 and 10 are built with P6-03b; 2 to 9 bind the
parts that build them (P6-03c to P6-03e).

## Context

J-03 asks for exports in Markdown and as rich, interactive HTML, saved locally and to a chosen Drive folder through the
agent, each new one replacing the older. The rulings leave open what a kind of export is in the code, what the pick's
format select means beside J-03, what the agent's connector can carry (P0-07 measured that it cannot replace a file's
bytes), what an undo does to a file on Drive, and what a reader without Brain is told when a text names a code. The
options of each choice are in the task's checklist ([`P6-03`](../plan/checklists/P6-03.md)).

## Decision

1. **A kind is a builder class, not a Liquid template.** Spec/11 §7 says Liquid; P4-12 built `export_kind … build:` with a
   class of the extension's own. A kind answers an `Export::Document` (title, day, opening, sections, sources), and the
   Core's two renderers write it, so escaping and the offline rule are kept in one place. The Core's own kinds register
   through the same point.
   - *Fallback:* add Liquid when a kind wants templates the owner can edit.
2. **Both formats, always.** The pick for the map draws a Formato select; J-03 is a ruling, so the select is not built.
   - *Fallback:* the owner amends J-03 and the select comes back.
3. **The remembered destinations ride the export's transaction with no event of their own**; the export's event records
   them. Undoing an export does not forget them: he chose to remember them.
   - *Fallback:* a `Preference` event for each change, with its undo.
4. **On Drive the Markdown is a Google Doc, created once and rewritten in place** (J-09). The interactive HTML never goes
   through the Drive door on a connector that cannot replace a file's content (P0-07): it goes to a local folder, which a
   Google Drive for desktop folder also is.
   - *Fallback:* none that keeps J-09.
5. **An export is written to Brain's own folder first.** The Drive leg reads that file, and refuses to run if its digest is
   not the approved one. No content is kept in the database.
   - *Fallback:* a column with the content.
6. **Undoing a Drive export writes the previous version again, as a new revision of the same Doc, behind the same gate**
   (Q-52's default).
   - *Fallback:* the undo restores the local files only and says that Drive keeps the newer version.
7. **An export's record page follows spec/04's anatomy of a record, with the payload card of Revisão's pick A.** The
   prototype has no screen for it.
   - *Fallback:* P6-08 draws it under Portas' pick.
8. **A local folder that a cloud service syncs is accepted, and named** before he confirms, as the backup's is
   ([ADR-0025](0025-the-readings-of-the-backup.md) item 12).
   - *Fallback:* such a folder is refused.
9. **Auto-sync's exports step stays P6-04's**, which refreshes local folders. P6-03 refuses every unattended export.
   - *Fallback:* P6-03 builds the refresh for every kind.
10. **What an export leaves out.** Its reader has no Brain, so:
    - a code is written in the sources only. In a text, the code of one of the sources gives way to its title; any other
      becomes "um registro interno" and is not named, since it may be a task he only watches;
    - an address (`https://…`) stays as he wrote it, with a code that is part of it: changed, it would lead nowhere;
    - Brain 2's old forms (`A-0146`, `G1`, `P3.2`) stay as written, since they read as a paper size or a room as often as a code;
    - a goal's export has no tasks, and leaves out the win of a task he only watches; no proposal is in it, so no draft is;
      of its decisions, those in force; no person's name and no evidence, which may be a path on his machine;
    - what a reader cannot see in a text (control and reordering characters) is taken out, as in every text Brain hands
      over (`AgentText::Cleaning`).
    - *Fallback:* the texts exactly as written, codes and all; the names and the superseded decisions added to the goal's
      document.

## Consequences

- The HTML file carries its own policy: no request leaves it, and no script runs in it but Brain's, by its digest.
- In the Markdown a bare address is not a link in GitHub's reading of it. A program that looks for addresses after the
  escapes are read (remark's does) still links one, to the address as written.
- The page's controls answer the mouse and the browser's own keys. The keys of Brain's pages (E-02) are not in it: its reader
  does not know them.
- A file is dated, and its name does not change from one export to the next (E-18, J-03).
- An official extension never names a Core constant (N-02), so the first extension's kind needs the document through
  `Brain::Extensions` (P6-03c or P6-03e).
