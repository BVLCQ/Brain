# 0015 — The readings of /ask sessions

**Status:** accepted (interpretation of P-08, P-14, P-15 and D-06, spec/05 §4, P5-05). The owner may overrule any item;
each names its fallback.

## Context

P5-05 keeps /ask's conversations on the machine (P-08), lets the owner rename and delete them and an agent only ask
(P-15), and P-14 says a deleted conversation leaves no copy. Events are immutable and go into every backup, the log
outlives the purge, and SQLite keeps the bytes of deleted rows, and the old images of updated ones, in free space and in
the write-ahead log. Some rulings pull against P-14, and some details no ruling settles.

## Decision

1. **A conversation's events keep no relayed quote** (P-14 over D-06). The owner's words, relayed by an agent, would
   repeat the question in an immutable event. The voice is still judged relayed and `via` is still recorded
   (`Eventable.keeps_quotes = false`, for Conversation only). *Fallback:* keep the quote as D-06 asks, and accept that a
   deleted conversation's question may survive in its events and backups.
2. **Desfazer lasts 10 s** ("alguns segundos"), then the conversation is the purge's: a Desfazer after it is refused,
   even if the purge has not run yet. The toast stays until dismissed and says so when pressed late. *Fallback:* a
   longer window, or until the toast is dismissed.
3. **The log filters `question`, `answer`, `title`, `previous_title`, `q` and `quote` by name, everywhere.** So task
   titles, every search's typed text and every relayed quote (the owner's words, which on /ask repeat the question) are
   filtered too, in request lines, params, /mcp's dispatched calls and SQL binds; the events that keep a quote still
   keep it, only the log loses it. At
   debug level, which only development uses, the search's own SQL carries the typed terms inline (the full-text
   query); production logs at info. *Fallback:* filters scoped to /ask's own requests, which leaves other titles in
   the log, and the ⌘K text with them.
4. **The primary database runs with SQLite's `secure_delete` on, in every environment** (`config/database.yml`). A
   purge alone cannot erase the old images that a rename, a follow-up or the discard freed before it, so every delete
   and update on the primary zeroes what it frees, at the cost of extra writes. The queue, cache and cable databases
   keep it off. The purge then truncates the write-ahead log; when a reader holds the log, a job tries again for about
   a minute, and after that the old pages stay in the log until a later checkpoint overwrites them. Backups made before
   keep the text until they rotate out. *Fallback:* secure delete only around /ask's writes, which a test showed
   leaks the title once neighbours share its page; or a `VACUUM` after each purge.
5. **A read token lists the sessions' titles** (`brain_memory.conversations_list`). spec/03 lists it among
   `brain_memory`'s actions, and an agent needs the ids to continue a thread. *Fallback:* the list for write tokens
   only, or ids and dates without titles.
6. **Delete takes the whole conversation, and a rename's Desfazer goes back one step.** No ruling asks for a per-turn
   delete, and the row keeps one previous title, so only the last rename comes back. *Fallback:* a per-turn delete; a
   history of titles.

## Consequences

- No event, log line at info or database page keeps a purged conversation's text; a test reads the database file and
  its log with neighbours on the same pages.
- Every delete on the primary costs a little more I/O.
- The dev log at debug can still show what was typed in ⌘K.
