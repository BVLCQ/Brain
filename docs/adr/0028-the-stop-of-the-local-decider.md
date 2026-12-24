# 0028 — The stop of the local decider

**Status:** accepted (a reading of ADR-0020 item 5, spec/05 §6 lines 403–430, P5-10c). The owner may overrule any
item, and each one names its fallback.

## Context

ADR-0020 item 5: Brain never signals the server by a pid, and it had no stop — so nothing stopped the decider when
the owner turned it off or uninstalled Brain, and the port repair was not offered. P5-10c brings the stop (the
owner's act that turns the local decider off or picks another decider), and with it the port repair. A stop that
signals one process too many is the worst thing this piece could do, so every reading below is about identity and
order, not about convenience.

## Decision

1. **Who holds the lock is asked of the kernel at stop time, twice.** `lsof` names who has `decider/server.lock`
   open; `ps` names each process's whole command line; the holder is the process that appears in both, leads its
   process group (the server is spawned in one of its own, `Machine#spawn_detached`), and whose command line names
   Brain's launcher (`config/brain/decider/serve.py`) **and this runtime's model folder, by its full path** — so two
   Brain installs on one machine (the installed one and a checkout, each with its own data folder and lock) never
   take each other's server for their own. Nothing is signalled when the answer is missing (lsof absent or silent),
   foreign, ambiguous, or changed between the first read and the re-read immediately before the signal: each refusal
   is its own PT-BR cause, and the still-running server stays for Saúde. A pid is never read from a file and never
   remembered (ADR-0020 item 5; pitfall 14). The stop is done when the lock is free — a port that answers while
   nobody holds the lock is another program's, and is never touched (spec line 426).
   - *Fallback:* on a machine where `ps`'s table reads past `Memory::Runtime::Machine::PROCESS_TABLE_LIMIT`, the
     holder may be missed; the stop refuses and says so — never a guess. A future `pgrep -f` of the launcher's mark,
     with `ps -p` for the named pids, replaces the full table if the limit ever bites.
2. **Persist, then stop, as the system.** The owner's configure — its consent, keys and event, in his request —
   commits first; only then does `Memory::SetupJobs.stop_decider` start the `decider_stop` run with `prov:
   "sistema"` (after-commit enqueue, so the job reads the saved setup). The choice stands whatever the stop does: a
   failed stop is the run's own recorded failure, and Saúde offers the stop again. The same hook closes the restore
   path (`MemorySetup#keep`, the system's voice during a restore), where a stop a job kept out is a silent skip,
   never a failed restore. One memory/decider job at a time (ADR-0020 item 3): a job under way keeps the stop out,
   said in words where the owner acted.
   - *Fallback:* none for the order — a stop before the persist could leave a server running beside a choice that
     was refused. The busy case could queue instead of skipping; the skip is the reading until the owner says
     otherwise (Q-46's sibling, not asked separately).
3. **The watch reads the configuration.** `Memory::Runtime::Mlx#diagnose` judges by the fact it names: a decider
   still chosen that stopped is a start to offer (as ADR-0020 item 2 had it, once per stop); one no longer chosen
   whose server still holds the lock is a **stop** to offer, never a start; one no longer chosen and lock-free is
   nobody's business. With memory off, the watch's off look still reads this one fact and writes it under the
   state's own `decider` entry, cleared when the fact is gone; Saúde's memory check shows it as a warning with its
   repair, whatever the mode. A stale top-level problem never leaks into an off look (the check reads the decider's
   entry only in the off family).
   - *Fallback:* the failing stop's step writing the state itself — immediate, but a second writer of the watch's
     keys; rejected for drift. The watch's latency (≤ 5 minutes) is the price of one writer.
4. **The port repair comes back, and it is offered.** `decider_repair_port`: stop, then a start on the next free
   port (`start(move: true)`), as the memory server's own port repair does — never a move while the old server
   lives. It is offered by `diagnose` when the decider serves on a port it had to take at start and its own is free
   again (Q-46 asks whether that offer is wanted proactively; the kind exists and is reachable by Saúde either
   way). The undo of any stop is starting the decider again — `decider_repair_start`, or choosing the local one —
   and the run's words say so; the venv, the model and the key stay.
   - *Fallback:* the kind defined but offered only by the Memória screen (P5-10b) — the reading until Q-46 is
     answered is the proactive offer.

## Consequences

- Nothing of ADR-0020 is edited: item 5's "no stop yet" is now false in the world, true in its day.
- Desinstalar (P8-07) needs this same stop, by the lock's holder, before removing the decider folder; its lane
  starts here, not from its own reading of the launcher.
- The stop's job is one step and says the way back in its own words; its record holds no key, no path of the
  owner's beyond what the runtime's events already hold, and no argv.
- `Memory::Runtime::Machine#run` takes an output limit; the process table's read takes a wider one than a failure
  cause, and everything else keeps `OUTPUT_LIMIT`.
- A restore that switches the decider stops its server, as the owner's act does; a restore that keeps it stops
  nothing.
