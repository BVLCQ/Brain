# 0026 — A PDF is read in a process of its own

**Status:** accepted (interpretation of L-12, N-10 and N-11; #68). It supersedes the budgets of
[ADR-0018](0018-the-readings-of-the-pipeline-tools.md) item 8; that item's reader, pdf-reader, and its answers stay. The owner may
overrule any item; each names its fallback.

## Context

Anybody who can put a file into Brain can put a hostile one, an unattended run included. 688 bytes of PDF took about 1 GB of memory,
and one number of 40 million digits held the interpreter, the web server with it, past every limit. The limits were counted inside the
process that reads: each covered one filter, and the next file found another way. A `Timeout` cannot fire while the interpreter is
held, and no look from outside bounds what a file takes between two looks: with Brain busy, a look every 5 ms let 1.5 GB through.
The kernel can bound it: macOS refuses `RLIMIT_DATA` and `RLIMIT_RSS` to a process, but accepts `RLIMIT_AS` above its current
virtual size and enforces it, and holds its own high-water mark on what a process touches; Linux holds `RLIMIT_AS` and `RLIMIT_DATA`.

## Decision

1. **The limit is kept from outside the reader, where the file cannot reach it.** `Original::PdfText` starts `bin/brain-pdf-text`, a
   Ruby without Rails, for each PDF; the kernel ends it past its memory and past its seconds of processor (item 2), and Brain's own
   look ends it past the wall's time alone. The clock starts when it is given the file, so a slow start is not the file's fault.
   - *Fallback:* one reader that stays and reads many files, if the start ever costs too much (about 0.1 s now).
2. **The kernel holds the ceiling, before the file is seen.** On macOS the keeper starts the reader under `taskpolicy -m`, the
   system's high-water mark on what it touches, at `memory + 128 MB + 48 MB`; the reader proves the mark by asking to hold more
   than the room Brain sends, and one the mark does not end has none here: it says so, reads nothing, and Brain answers
   `pdf_no_limit`. On Linux, where `taskpolicy` has no place, the reader sets `RLIMIT_AS` and `RLIMIT_DATA` itself, from its own
   virtual size plus the room, and then reads them back: what the kernel holds is finite, and no more than was asked. It proves
   nothing by allocating — a proof inside the reader sits at the edge of this very ceiling, and both of its faces lose (in CI's
   image a bare reader boots at 464 MB of virtual size: the proof fit, and the reader said `none`; where it was refused, the
   reader died short of memory before it said `reading`). The kernel's word about its own ceilings is enough. Its seconds of
   **processor** are the kernel's too (`RLIMIT_CPU`): a busy computer, or one that slept, is no fault of the file, and no clock
   inside it is trusted. Brain's look stays for the wall alone (50 s, so a request still ends in about a minute) and only to say
   `pdf_slow`, which the agent may ask once more: a limit enforced by a poll is only as good as the poller's schedule.
   - *Fallback:* a machine where neither the mark nor `setrlimit` can be held: the reader reads nothing and says so, and the
     owner reads its pages some other way.
3. **It gets the file open, and nothing of Brain's**: no environment, no path, no other descriptor. On macOS the mark starts it at
   the lowest standing (`utility`), where it takes only what nobody else wants; a priority lower than any other program doubled the
   time of an ordinary PDF on a busy machine, and would have refused good ones for it.
4. **Nothing is left alive.** A keeper, a few lines of `sh`, starts the reader and waits at a pipe that Brain holds. When Brain ends the
   read, or is stopped, or is killed, the pipe closes and the keeper kills the reader. The reader itself could not watch it: one long
   number holds it whole.
5. **One PDF at a time.** So what all readers take is what one may take, and one web thread at most waits for a PDF. A second one waits
   half a second and is then told that Brain is reading another.
   - *Fallback:* two at a time, on a machine with the memory for it.
6. **What the file did is kept; what happened to the reader is not.** Damaged, or past its memory, its time or 5 000 000 characters:
   the reason is kept under the file's SHA-256 in `Rails.cache`, as `Health::Report` is, and the PDF is not read again, after a restart
   either. Busy, stopped from outside or not started says nothing of the file, and nothing is kept. That cache may drop an entry, after
   two weeks at the earliest or when it is full. **A lost mark costs one more read inside the same limits**, so it needs no table.
7. **Only the owner asks for it to be read again**, with "Ler de novo" on the document's page. It is no command: an agent would ask
   without end.
8. **No text is cut in silence, and none is empty without a reason.** A text past the limit is not read, where it used to be cut.
   `brain_read` reads first and then says why there is no text. While a PDF cannot be read this time, the agent's own words for it are
   refused: whether it has a text is not known. A numeric token longer than a million characters is the file's shape, and the buffer
   holds it whole before pdf-reader converts it: the file is unreadable, and that answer keeps under its SHA, so no read pays the
   conversion (the 40-million-digit number of #68 cost about 8 s and 420 MB to answer an empty text).

## Consequences

- An ordinary PDF costs a start more than before. Capture, the drop zone and the import from Brain 2 read no PDF, so hundreds of
  files at once start no reader; the pipeline reads them one by one as the agent asks.
- A very long document may pass 30 s, as before, and now says so.
- The gem's own bugs stop in a process that is thrown away. Brain hooks nothing of it any more, so its updates need no care here.

## Amendment (2026-12-24, #184): the wall measures the work from when the reader is at work

Item 1's "the clock starts when it is given the file, so a slow start is not the file's fault", made literal. The wall is
armed when the read starts, and it holds only the start: when the reader says `reading` — its ceiling held — the wall is
armed again, and the work is measured from there. A start that takes seconds on a busy computer (the reader sits at
`utility`, item 3) no longer spends the work's wall, so a read under the system's mark is ended by the mark, never by
Brain's own clock — which is what the macOS runner of #184 saw once (`Interrupted`, `slow`, past a 3-second wall that
the boot and the starved allocation spent together). A start that hangs still ends by the wall; past the wall twice only
while a start takes the whole of it.
