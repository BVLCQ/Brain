# 0017 — The readings of Configurações' writes

**Status:** accepted (interpretation of B-14, G-03, G-04, spec/06 §2, spec/07 §7, ui-style.md §2, P3-13). The owner may
overrule any item; each names its fallback.

## Context

P3-13 builds the writes of Configurações. Its part B covers Rotina, Fontes, Repositórios, Portas and the theme. The
rulings, the owner's picks (`cfg-rotina` B, `cfg-fontes` C, `cfg-repos` B, `cfg-portas` D, `cfg-aparencia` C) and
Brain 2's `watch` do not settle every detail of who may write and what each write keeps. These are the readings taken.

## Decision

1. **The routine, the sources, the repositories and the theme are owner acts.** The owner makes them in person, or an
   agent relays his words. An agent alone is sent to him, and an unattended run is refused. For sources and
   repositories this follows spec/07 §7 and Brain 2's `_forbid_nightly` (`watch.py:400-403`). The routine and the theme
   are his own arrangement, as the profile and the number keys are. *Fallback:* facts an agent alone may record, with
   their source.
2. **Turning a door on is an owner act behind the confirm gate. Turning it off is a fact.** Each command is the other's
   inverse. Both take an agent's provenance (C-05). An agent alone turns a door off with its source, and is met by the
   owner's gate (`gate_required`) when it tries to turn one on. The gate's dialog says each run through the door is still
   approved on its exact payload. *Fallback:* both switches as owner acts, with no provenance.
3. **The theme moved from the browser to the server.**
   - It lives in `Preference#theme`, and the server writes `data-theme` on every page, so the choice holds in every
     browser.
   - The sidebar's switch and Aparência › Tema's cards are two controls of one command, `settings.theme_set`.
   - A theme a browser kept in `localStorage` is dropped. That browser follows `auto` until the owner picks again.

   *Fallback:* the browser's choice wins over the server's until the owner picks on Aparência.
4. **"Preferences" in P3-13's row is the theme, the one preference with a reader now.**
   - Export defaults get their editor with the exports in Phase 6, the one editor beside its one reader.
   - Developer mode is Extensões' (P3-14, P8-06).

   *Fallback:* an editor for export defaults now, with no reader.
5. **Brain 2's `auto` window is not ported.** spec/07 §7 says `<n>[hdw]`. A windowed source with no window looks back a
   week, the first pull's reach. *Fallback:* `auto` as a stored value that the reader turns into a week.
6. **A source restored by undo comes back switched on, and its read history starts over.** The undo adds it again with
   its kind, key, window and tools. *Fallback:* the undo restores its switch and history too, which needs a soft delete.
7. **A repository's folder must be a clone, and is read through its links.**
   - Brain refuses the home folder, the disk's root, Brain's own checkout and data folder, and any folder that holds one
     of them.
   - Each of these is compared after resolving links, so a name that reaches one through a link is refused too.
   - A refusal never shows the path (L-07).

   *Fallback:* Brain 2's lexical checks only.
8. **What was not built from the picks.**
   - The Auto-sync half of the Rotina pick belongs to Auto-sync's own task.
   - Repositórios' signals arrive with the `git_repos` extension.
   - Portas' run register comes with the doors (Phase 6).

   *Fallback:* none. Each arrives with its own task.

## Consequences

- An agent drives every write in Rotina, Fontes, Repositórios, Portas and Aparência through `settings.*`, with the same
  schema as the owner's forms.
- A browser that kept a theme of its own shows the system's theme once, until the owner picks one again.
