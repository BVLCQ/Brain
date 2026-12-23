# 0026 — A PDF is read in a process of its own

**Status:** accepted (interpretation of L-12, N-10 and N-11; #68). It supersedes the budgets of
[ADR-0018](0018-the-readings-of-the-pipeline-tools.md) item 8; that item's reader, pdf-reader, and its answers stay. The owner may
overrule any item; each names its fallback.

## Context

Anybody who can put a file into Brain can put a hostile one, an unattended run included. 688 bytes of PDF took about 1 GB of memory,
and one number of 40 million digits held the interpreter, the web server with it, past every limit. The limits were counted inside the
process that reads: each covered one filter, and the next file found another way. A `Timeout` cannot fire while the interpreter is
held, and `setrlimit` bounds memory on Linux alone: macOS refuses it.

## Decision

1. **The limit is kept from outside the reader, where the file cannot reach it.** `Original::PdfText` starts `bin/brain-pdf-text`, a
   Ruby without Rails, for each PDF, and kills it by its pid past **30 s** or past **256 MB**. The clock starts when it is given the
   file, so a slow start is not the file's fault.
   - *Fallback:* one reader that stays and reads many files, if the start ever costs too much (about 0.1 s now).
2. **Memory is measured by the system, about every 15 ms**: `/proc/<pid>/status` on Linux and WSL2 (Windows' path, N-10), `ps` on macOS.
   It counts what is resident, or what the virtual size grew by since before the file was seen, whichever is more. The second tells of
   a gigabyte asked for at once before it is touched, and of what a full system compressed or swapped away. A reader that cannot be
   measured for 2 s is stopped.
   - **What passes between two looks is not bounded by a rule, only by how fast the machine writes memory.** The files of #68 are
     mostly stopped below 300 MB; on a loaded Mac one may reach some hundreds of megabytes more, for a fraction of a second. With a
     look every 40 to 70 ms, 1 GB came and went unseen.
   - *Fallback:* `ulimit -v` in the keeper as a second limit, on Linux alone.
3. **It gets the file open, and nothing of Brain's**: no environment, no path, no other descriptor. It runs at the priority of
   any other program: a low one doubled the time of an ordinary PDF on a busy machine, and would have refused good ones for it.
4. **Nothing is left alive.** A keeper, a few lines of `sh`, starts the reader and waits at a pipe that Brain holds. When Brain ends the
   read, or is stopped, or is killed, the pipe closes and the keeper kills the reader. The reader itself could not watch it: one long
   number holds it whole.
5. **One PDF at a time.** So what all readers take is what one may take, and one web thread at most waits for a PDF. A second one waits
   2 s and is then told that Brain is reading another.
   - *Fallback:* two at a time, on a machine with the memory for it.
6. **What the file did is kept; what happened to the reader is not.** Damaged, or past its memory, its time or 5 000 000 characters:
   the reason is kept under the file's SHA-256 in `Rails.cache`, as `Health::Report` is, and the PDF is not read again, after a restart
   either. Busy, stopped from outside or not started says nothing of the file, and nothing is kept. That cache may drop an entry, after
   two weeks at the earliest or when it is full. **A lost mark costs one more read inside the same limits**, so it needs no table.
7. **Only the owner asks for it to be read again**, with "Ler de novo" on the document's page. It is no command: an agent would ask
   without end.
8. **No text is cut in silence, and none is empty without a reason.** A text past the limit is not read, where it used to be cut.
   `brain_read` reads first and then says why there is no text. While a PDF cannot be read this time, the agent's own words for it are
   refused: whether it has a text is not known.

## Consequences

- An ordinary PDF costs a start more than before. Capture, the drop zone and the import from Brain 2 read no PDF, so hundreds of
  files at once start no reader; the pipeline reads them one by one as the agent asks.
- A very long document may pass 30 s, as before, and now says so.
- The gem's own bugs stop in a process that is thrown away. Brain hooks nothing of it any more, so its updates need no care here.
