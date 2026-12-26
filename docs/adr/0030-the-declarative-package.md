# 0030 — The declarative package

**Status:** accepted (interpretation of N-03, F-07, D-11, R1, R10 and R13, spec/11 §4 and §7; P7-01b, continued by P7-01c). The owner
may overrule any item; each names its fallback.

## Context

A distributed extension is declarative (N-03): text files that an agent wrote or a catalog served. Brain reads them at every start,
beside the owner's data, and one kind of file, a skill, is text the owner's agent will follow. So a package is untrusted input twice:
what it does to Brain when it is read, and what it says to an agent once it is on. Tried on this Ruby, `YAML.safe_load` keeps the last
of a repeated key, drops a second document, takes local tags and `.nan`, and a deep nesting ends the stack, which `rescue
StandardError` does not catch.

## Decision

1. **A closed layout, read once.** A package is `extension.yml` and, for now, `mcp/prompts/<skill>.md`. Any other file, a link, a pipe,
   a file another user may change, more than 64 files, 1 MB in all or 64 KB in one refuses it. Each file is opened once, with no link
   followed, and must be the one the walk saw. What was read is what is judged and used; no path is opened again. What a file manager
   leaves behind (`.DS_Store`) is not read and not counted.
   - *Fallback:* each part of the runtime adds its files to the layout, never a kind of file.
2. **YAML as plain data.** The parser's events are walked before any value is built: an anchor, an alias, a tag, a repeated key, a second
   document, a merge, a key that is no text, NaN, more than 16 levels or 5,000 nodes refuses the file. A parser that stops first (libyaml 0.2.6 and later have a limit of their
   own, at 1,000 levels) changes no answer: what came before the place it stopped at is counted by itself.
3. **A manifest claims only what something holds it to.** `declarative` lists what the package brings, and it must be what is in the
   folder. `capabilities`, `exports`, `records`, `doors`, `routines`, `egress` and `outbound` are refused until the part that runs each: a
   package that offered `memory.recall` would turn the real memory off.
4. **Names that are taken are refused before anything is registered**: a loaded extension's or a native's, an area of the Core's commands
   or tools, a constant of the Core's, a root of the Core's texts (`tasks`), a skill's, and the title of an
   extension Brain already has (item 9). A list in a manifest has at most 32 items.
   - *Fallback:* a release that adds a name leaves out a package that had it, and says so on its card.
5. **A skill reaches an agent's folder only by the owner's press on Conectar.** The page names each extension that is on and brings a
   skill, says which is not Brain's, has the whole text of those behind "Ler o texto inteiro", and sends the content's fingerprint with
   the press. A skill that is not the one shown is not written; when the list itself changed, nothing starts. A start, a load, a round,
   an extension turned on and the CLI never write one. Each file says first whose it is. Turned off, the extension's skill shows as
   drift on Saúde, and the next Conectar takes it away. What Brain removes is told by the digest it kept of what it wrote, never by the
   name; a file of the owner's stops the install, which says so. As an MCP prompt, a skill is served while its extension is on (F-07,
   O-05), with the same first line in its text and in the listed description, and Brain's rules always after it: only a prompt of
   Brain's own may be a pointer. What leaves Brain of a skill is one list of fields (`Extension::Skills::SENT`): both pages show it, the
   fingerprint covers it, and what is sent is built from it. A package's skill has no `argument` yet, a second text that a prompt lists;
   it is refused, as no package needs one.
   - *Fallback:* the prompt alone, with nothing written in the agent's folder (Q-73 B).
6. **`<data>/extensions/<name>/`, read after the officials and the natives** (Q-53), once Rails has the locale and the Core's texts,
   against which a package is judged. One that breaks a rule, whatever the error, is left out with its reason, and so is whoever
   requires it; the others load. Nothing is written: the owner's switch stays as it was, and an extension whose package is not loaded is
   off for every reader (`Extension.on`), as is one that took the name of a native whose row is still there, Extensões shows it off and
   Saúde an error, and a repaired package comes back at the next start.
   - *Fallback:* off until he turns it on again.
7. **A refusal is Brain's sentence.** What it repeats of the package is cut at 60 characters, on one line, with nothing invisible, and
   escaped by the page.
8. **A package that brings a skill is turned on by the owner in person, who was shown its text.** Extensões opens the dialog, never the
   bare switch, and his Ligar carries the fingerprint of what it showed, the chain's included; an agent, by itself or relaying, is
   refused, and so is a text that changed since. The undo of a turning off is his too, and needs no new look while the text is the same. A package
   with no skill turns on as every extension does. **This is stricter than D-06**, by which he may also approve through an agent that
   relays him, and than spec/11 §5.6, by which any present voice turns an extension on. The reasons: the agent that would relay his yes is
   the one that will follow the text, and only the page shows it whole. What is his in person alone already: applying an update and the
   uninstall (spec/08), and a restore (spec/06 §6, ADR-0025). The choice is his in Q-75.
   - *Fallback:* a relay with his literal words, as D-06 has it (Q-75 B).
9. **A title is told apart by its letters and digits**, and one that mixes alphabets is refused: a hyphen, or a Cyrillic letter, is not
   enough to pass for an extension Brain has.
   - *Fallback:* the exact title alone, as before.

10. **A text he did not accept is sent to nobody** (Q-74). The event that turned the extension on keeps the fingerprint of the skills he
    was shown, or that there were none. While a package's skills are not the ones of its last such event, whoever turned it on, no prompt
    and no Conectar carries them; the extension stays on, and its card says so and opens the same dialog, where he in person reads and
    accepts (`extension_skills_accepted`, irreversible: he read it, and turning the extension off stops serving it). What an agent has in
    its folder stays as it is until the next Conectar. The fingerprint is of the package's words, not of Brain's around them, so an
    update of Brain asks him nothing again.
    - *Fallback:* the extension goes off whole when its files change (Q-74 B).

## Consequences

- Whoever can write in the data folder can change a package that is on, and its other files are read at the next start; its skill waits
  for the owner (item 10).
- The backup does not carry the folder; a restored Brain says the package is gone.
- P7-01c adds the shared table, `schema_version` and the refusal of unattended writes here.
