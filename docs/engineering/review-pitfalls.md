# Review pitfalls

The bugs that reviews of Brain's PRs keep finding. They are collected here so a builder avoids them the first time.
Read this before building, and in the PR body's Verification section say which entries the task touched and how
it avoided them.

**Only the driver edits this file** (the owner, 2026-12-23, #117). A builder, a fixer or a reviewer who finds a new
class of bug writes it in the PR body, under `## New pitfalls`: the trap, where it bit, the rule, with no entry number
(two open PRs would take the same number). The driver adds the entries of the merged PRs here in one docs PR, numbers
them there, and opens it when no other open PR touches the file. CI's "Docs coupling" step asks for a `docs/` change
with a change in behaviour: that is the behaviour's own doc (the spec, an ADR, the checklist), never this file.

Each entry names the trap, where it bit (PR), and the rule.

## Commands, params and presence

1. **Validate what the action reads.** The schema judged `request_parameters` while the action read `params`, which
   merges the query and the body (and the query wins). A derived field slipped in through `?progress=1` (#261).
   - Judge exactly what the action will see.
   - Take params from one source: a GET's query, else the body.
   - Refuse anything beside a scope key.
   - Watch Rails' `wrap_parameters`.
2. **A bearer decides the presence on the JSON face.** The owner's cookie plus any token ran as the owner (#261).
   - The cookie is ignored when a bearer is present, and an invalid bearer is 401 with no fallback.
   - CSRF is skipped only for a verified token on a declared action.
3. **Cap every string.** A 2 MB title was stored (#261). Strings get a default `maxLength` (spec/03: 10 000); list params
   a `maxItems` (P3-03); the whole body a cap where a task adds one.
4. **Extension code runs as its extension.** A served handler ran with no extension identity, so the guards against
   writing another extension's rows never fired, and it held the owner's relayed voice (#263).
   - Run it inside `acting_as`.
   - Lend the caller's voice only to the extension's own records; the Core's records get the voice `extension`.
5. **A read cannot write.** A read-scope token reached a handler that wrote (#263). Run a read command under
   `ActiveRecord::Base.while_preventing_writes`.
6. **Registration collisions both ways.** A page and a command could claim the same path, depending on load order, and
   an extension named like a Core command area broke `/commands.json` (#263).
   - Refuse a collision whichever side registers second.
   - Reserve the Core's names.
7. **Standing approvals are official-only, and fail closed.** `official: false` as a keyword bound a truthy hash
   (#252). Normalise with `== true`.
7a. **A form's button is a param too.** Rails' `form.button` sends `name="button"`, which a command's strict schema
   refuses ("O parâmetro button não existe"), and a request test that posts the params by hand never sees it (P3-13).
   - Give a hand-drawn form's button `name: nil`, or use `submit` (its `commit` is one of the browser's keys).
   - Test a hand-drawn form by submitting it in a browser, not only by posting.
7b. **A gate binds what the act writes, not what the record exports.** The promotion's ticket bound the exported fields, so
   an agent swapped the `problem` that becomes the new goal's why behind the owner's open dialog, which never showed it
   (#60).
   - The dialog, the ticket and the act read one value, worked out inside the act's transaction. What must be ready before
     it (`prepare_gated_act`, a move's copies) decides nothing: work the value out again inside, and compare the two.
   - So is the record it is worked out from. One a `before_action` loads before that transaction, or a query the request's
     cache answers, is already old: the rename that came between took the old ticket (#102).
   - What the act sets off is part of what it writes: a merge settled other open proposals that its dialog never named
     (#102). Ask the code that does it what it would do, never a second copy of its rule.
   - Where the owner acts on an open item with no dialog, that item is the gate: it prints the same value.
   - Test each part of it changing while the dialog is open, and something unrelated changing too, which must pass.

7c. **Ask outside, write inside.** An agent's merge asked the decider within the write transaction: its "no" rolled back
   the egress row of the very call, so two titles left the machine and nothing listed it, and the lock was held for as long
   as the provider took (#125).
   - `Outbound.request` refuses a call inside a transaction. Ask first, then open the transaction and check again there
     that what was asked about still stands.

## One writer and history

8. **The change and its Event go in one transaction, in a domain method.** A fixture ran `track_event` and then
   `destroy!` outside a transaction (#263). Fixtures are the pattern authors copy, so hold them to the same rule.
9. **Never show an internal name.** Imported Brain 2 events rendered `v2_opportunity_status` on screen (#238). Map
   every type to a PT-BR verb, with a locale fallback, never `default: entry.verb`.
   - Never word an event by how its name ends. The drawer matched verbs by suffix, so `update_started` read "começou a
     desinstalar" and `update_applied` "aplicou a resposta de" (#273). Each action has its own line
     (`activities.actions.<action>`, an extension's in its own locale), and `test/static/activity_lines_test.rb` holds
     the set; only a Brain 2 event falls back to a generic verb.
   - A line claims only what its event records. `update_failed` read "nada mudou" while a rollback that could not
     finish left the owner's data in the update's folders, and the event never said which (#284). Record the fact that
     decides the words (`rollback`), word each value (`activities.variants.<action>.<particular>.<value>`), and let an
     event without it claim neither.

## The owner's data on disk (installer, updater, storage)

Entries 10–15 come from PR #260's rebuilt update path, which is still on hold for the owner. Until it merges, spec/08 §5
governs the updater; the rules below are what the reviews demanded of any code that moves the owner's data.

10. **Never change live data in place.** An update migrated the live databases, and recovery then had to guess
    (#260). Work on a copy (`VACUUM INTO` or the backup API into staging) and make it live by renames.
11. **fsync before it counts.**
    - A journal said "backup done" while the backup was still in the page cache (#260).
    - fsync the file and its folder before any rename that makes it live, and fsync both parents after the rename.
    - On macOS, `fsync` is not `F_FULLFSYNC`.
12. **Journal the state before you move, including the way back.**
    - A rollback moved folders before writing any state, so a kill mid-rollback looked like "forward" and booted the new
      code on old data (#260).
    - Every multi-step move, rollback included, writes its state before the first rename. Recovery reads the folders on
      disk, not only the journal.
13. **Recovery only renames, and never restores a backup over newer writes** (#260). A backup is an extra copy that
    nothing restores automatically.
14. **Judge liveness by a lock, not by a pid.**
    - Pids are recycled: pid 1 and the current process's own pid fooled the check (#260).
    - A process that holds a flock (the system drops it on death) is judged by the lock alone; a boot id helps only
      when all you have is a pid.
15. **A refused boot must not loop, and must explain itself where the owner can see it.**
    - `abort` (exit 1) made launchd and systemd restart Brain every 5–10 s, and the only explanation was an English log
      line (#260).
    - Exit 0, and say it in PT-BR through the icon and Saúde.
16. **Never run a fix the owner did not ask for over damaged data.** A REINDEX on a database that failed `quick_check`
    was marked "safe" (#248). Anything that touches a damaged database is `safe: false` and keeps a copy first.
17. **Shell traps.**
    - `INT`/`TERM` run the trap before a `$( … )` assignment completes, so what a command printed is lost (#259). Write
      its output to a file and read the file.
    - Record a move before making it (#253).
    - Roll back on every failure path and on every signal.
    - A stop that times out must fail (#248).
18. **Order installer steps so a failure leaves the old version whole.** Moving the databases before a step that can
    fail left the old `current` opening empty files (#248). Do what can fail without the move first (stop, port).
    After the move, every failure path and every signal renames the moved sets back before the failure card
    (spec/08 §2 step 4: stop → port → move → «Preparar o banco de dados» → «Ativar a versão»).
19. **Deletion needs Brain's own mark.**
    - An uninstall could `rm -rf` any folder whose name was typed (#248).
    - Require the files only Brain makes (`master.key`, `credentials.yml.enc`), plus `deletable?` on every path.
15a. **One SQLite library per process.** `brain_query` opened the live database with a second SQLite, loaded through
    Fiddle, to set a limit the gem has no face for (#26). POSIX locks are the process's, so closing one library's
    connection dropped the other's locks, and committed rows were lost with `integrity_check` still ok (#74).
    - Open a database in Brain's process through the `sqlite3` gem alone; what needs another SQLite runs in a process
      of its own (ADR-0001's amendment). `test/static/one_sqlite_library_test.rb` holds it.
    - The same rule covers a plain `File.open`, `cp`, `read`, digest or archive of a live database file: its close drops
      the locks too. Saúde's database fix fell back on `FileUtils.cp` of the three files when SQLite refused the online
      backup, and lost 20 of 23 rows (#89). Even 16 bytes of the main file drop its lock; a read of the `-shm` later
      drops the other, and the rows go. A `stat` or a size is harmless. `test/static/live_database_files_test.rb` holds
      the side files' names; ask of every copy, digest and folder walk whether it can reach `storage/`.
    - A copy SQLite refuses is not made another way: say it was refused and why, and do not run what needed it.
    - A test of data on disk needs a second process and a `kill -9`; one process sees its own rows whatever was lost.

## Processes, files and the network

20. **A child can hold your pipe.** A browser started by `xdg-open` inherited stdout and stderr, so `brain open` hung
    until the browser quit (#236). Give openers `/dev/null` and bound every read by the deadline.
21. **Claim a file by rename, and settle it before you remove what depends on it** (#236, #254).
22. **Tar extraction.** Lexical link checks let a directory escape the release (#260). Resolve link targets by
    `realpath`, check `inside!` for every directory component, and refuse hard links and devices.
23. **Size limits while streaming, not after** (#260). Count bytes as they arrive and abort past the limit.
24. **Judge every redirect hop.** An update redirect could reach any loopback port (8790, Hindsight) (#260). Loopback is
    allowed only to the intended host and port.
25. **A set-but-unreadable key must refuse, not disable the check** (#260).

## UI and live updates

26. **Rows the keys walk need ids from their record.** Morph paired rows by position, so ↵ opened a different record
    (#234). Use `id: dom_id(record)`, unique per page.
    - Unique against the live streams too. A table row of events took `dom_id(event)`, the id of the drawer's live entry,
      so an undo's stream replaced the row with a drawer entry (P3-15). Prefix it: `dom_id(event, :done_alone)`.
27. **No promises in copy.** Empty states said the agent "lê" (reads) a profile that no agent surface returns (#262).
    Describe what exists now: PT-BR, no command strings, no control that is not built.
28. **Esc order:** a dialog first, then the drawer, then back. A stale checked menu must not swallow an Esc (#249,
    #252).
29. **Contrast.** Daisy's `.label` measured 4.49:1 (#257). The axe sweep must stay green in both themes.

## Tests

30. **No wall-clock assertions.** This machine reaches load 65 with parallel lanes (#254, #262). Assert query counts or
    behaviour. If a timeout is unavoidable, the deadline must sit **above** the bound it guards, so a runner that waits
    out its deadline fails (#254).
    ProbeTest's "judged in bounded time" read 2.41 s and 3.55 s while passing alone every time, and failed three full
    gates (#39): assert the mechanism instead — its scan cap, pinned from both sides — and leave real budgets to
    `test/performance/`.
31. **Fakes must model reality.**
    - Stub openers exited without children, so the pipe hang passed (#236).
    - Query counts skipped cached reads, so "0 queries" proved nothing (#238, #240).
32. **No vacuous guards.** "Some pair reached a threshold" counted pairs that never reach the pruning branch (#262).
    Plant a mutant and watch each new test go red.
    - `assert_raises` by class cannot tell two guards that raise the same error apart: with the PDF budget planted out,
      the 30 s limit raised the same `Unreadable` and the bomb test stayed green (#57). Assert the message too.
33. **Time zones.** CI runs in UTC. Pin the zone with MachineZone, and run date tests in the zones testing.md names
    (UTC, `America/Sao_Paulo`, `Pacific/Kiritimati`).
33a. **The browser's locale is the machine's too.** CI's Chromium is en-US, so a time field has 12 hours, and
    "12:00" typed over its preset "08:00 AM" sent 00:00; the Mac's 24-hour field passed (P3-13). Fill a time or date
    field with a `Time` or `Date`, which Capybara sets as the value, never with a string it types.
33b. **A recurring schedule is tested by its computed hour.** The test held `every day at 12:15am`, and Solid Queue read it
    in UTC: in a UTC-3 zone the job ran at 21:15 and lost most of a day's usage each day (#83).
    - Ask Solid Queue for the next runs in a zone that is not UTC, across a change of the clock;
      `test/models/recurring_schedule_test.rb` does, and fails on a daily job it has no hour for.
    - A daily job that loses data when it is missed needs a look of its own: Solid Queue never makes up a missed hour.
33c. **Local times are slow in a forked test worker on macOS.** A forked process reads the zone's file again at every
    local-time conversion, so `Time.iso8601` is 40 times slower in a parallel worker. `FakeHindsight` parsed three dates
    for each of 20,001 rows on each of 40 pages, and `test/extensions` looked hung in parallel while it passed alone.
    - In a loop a test helper runs over many rows, parse with `Time.new(text)`, which keeps the text's own offset, and
      read the request's bounds once, outside the loop.
    - A test that never ends in parallel and passes with `PARALLEL_WORKERS=1` may only be slow: sample it first.

## Delivery

34. **One commit per item, linear history.**
    - Rebase, never merge, onto main; Brain merges by rebase so the mirror keeps the same SHAs.
    - Never `git commit -n` (that is `--no-verify`). A fixup commit carries its task's `Task:` trailer (the commit-msg
      hook needs one) and is squashed into the task's commit.
    - After a rebase of your own PR branch, push with `--force-with-lease`; a bare `--force` stays forbidden.
35. **The PR body closes its issues** with a `Closes #N` line per issue (#262 left #258 open).
36. **Evidence file names are unique across flows.** Two folders with the same file names overwrote each other when the
    driver uploaded #260's evidence (`script/evidence/upload` replaces an attachment of the same name).

## Voices

37. **`Current.set` puts back what was stored, not what a reader computes.** Rails' `set` (`Object#with`) reads each
    old value through its reader after assigning the keys before it, and `Current.actor_kind` falls back to the
    presence; so after `set(presence: "system", actor_kind: nil) { … }` the owner's next event said `system` (P3-06).
    `Current#set` saves and restores the stored attributes; a new reader with a fallback keeps that in mind.

## Picks

38. **The owner's pick is the layout; a reading cannot keep another.** The drawer stayed on the right, with the pick's
    filter left out, under a reading that cited the spec's "on the right" (#284). P-01 makes the pick the UI decision:
    build its layout and its controls, and change the spec to match. Only content, keys, classes and tokens come from
    the rulings, the spec, keyboard.md and ui-style ("Reading a pick", `docs/prototipo/README.md`).

## Processes, files and the network (continued)

Entries keep their numbers, so a new one in an earlier section goes here.

39. **A child's locale is not yours.**
    - An agent started `brain mcp` with no `LANG`, so stdin was read as US-ASCII and `String#strip` raised on "às"
      (P4-03).
    - Force UTF-8 on what a protocol says is UTF-8 (JSON-RPC on stdio), and refuse a line that is not.
    - Test a reader with a non-UTF-8 input encoding.
40. **Let the page settle before you read it whole.** The run page asks for a refresh once its stream first
    confirms; under load that morph was still under way when axe looked, and axe read Turbo's `aria-busy` on `<html>`
    (#292). Wait on the DOM before a whole-page check: the live streams connected, then `html[aria-busy]` gone
    (`assert_page_settled`, which `axe_violations` calls). A settle wait checks an instant, and the audit reads a
    window: a refresh heard after the wait still starts one inside it (#22), so `axe_violations` settles again after
    the audit and drops the flag's own finding only where a watch saw it pass through and the post-settle proved it
    clears — a flag that never clears still fails (the waits sit above the bound a loaded runner guards, pitfall 30).
    - An **act** waits the same way: a control a stream-driven morph can replace settles before it is acted on —
      `assert_page_settled`, then the refreshed control showing its new state, before the `click_button` on Aparência's
      theme card (`settings_writes_b_test`) — else chromedriver dies mid-click on the replaced node with the stale-node
      transport error "Node with given id does not belong to the document" (#45). Acts in a `data-live-keep`/`data-live-stay`
      region (dialogs, the drawer, a toast) need none: the morph keeps those nodes.
    - A test that submits waits for its answer's page, never for a time (`until_answered`; `until_refreshed` for another's
      write). A save was accepted and its page drawn just as Capybara's 2 s ended, and `main` went red (#104). A test about
      what happens before the answer is drawn holds the pieces itself instead.

## Delivery and tests (continued, 2026-12-17)

Entries 41 to 48 come from the night of 2026-12-16.

41. **A process that's gone may still answer `kill(0)`.** In a container whose PID 1 does not reap, a killed child stays
    a zombie (#277, P5-01's `machine_test`, P8-06's `check_test`).
    - Judge liveness through the zombie-aware helpers (`Brain::Updater::Liveness` once P8-06 merges; the launcher's `zombie?` on main).
    - After the grace, send KILL to the group without waiting for the leader.
42. **Probing a port with `TCPServer` lies.** `SO_REUSEADDR` lets `127.0.0.1:P` bind while another process holds
    `0.0.0.0:P` or `[::1]:P` (P5-01 review).
    - Probe with a raw socket that does not set `SO_REUSEADDR`, and probe `::1` too.
43. **An off-move writes the file first, then the row.** A crash between the two must never leave code that loads after
    the owner turned it off (P8-06 review).
    - A boot never writes or raises when nothing needs recovering (entry 15's loop).
44. **CI fixtures set their own modes.** The CI container's umask differs (000 and 002 both showed up in P8-06).
    - A fixture that creates a folder a permission check reads sets explicit modes.
45. **Every reading the owner can overrule is an ADR item with its fallback**, not only PR-body prose (P4-01 review).
46. **Forgejo closes an issue on "closes/fixes/resolves #N" anywhere in a merged PR body.** A migration-only PR writes
    "Part of #N" (#52 was closed by its migration PR).
47. **Parallel lanes pick the same migration timestamp.** Take one later than every one on `origin/main` and check it is
    unique (P4-01 and P3-06 both had `20261216130000`).
    - A view's stored SQL carries Rails' query tag (`/*application='Brain'*/`), so a dump that copies it verbatim grows
      a line per view with every schema load or re-creation; the SchemaViews dumper strips it (#32).
48. **A visit stops the form on its way.** Turbo's `Navigator#startVisit` stops the Drive form submission in flight,
    and `Session#refresh` starts a visit whenever none is under way, so a live refresh (another writer's, or a card's
    catch-up) landing while the owner's Tentar de novo travelled dropped the press (#292). Nothing that starts a visit
    by itself may do so while `formSubmissionUnderWay()` (`helpers/turbo_helpers.js`).
    - Turbo's own states end too early: a submit is `stopped` at its answer's headers, before the page is read. A refresh
      drawn in that gap took a refusal and all he had typed (#104). It is over when its answer is on the page, or when
      none will come. A guard that waits for a page counts every way of having none: no answer, an empty or cut one, and a
      stream (whose type Turbo's `isHTML` takes for a page); each one missed leaves the page deaf to others' writes.
    - Turbo also puts the focus back, a frame after every stream (`withPreservedFocus`): an agent's write arriving as he
      moved from one field to the next sent his typing to the first (#104). Any wait of a library's that ends in an act
      on the page asks whether he acted meanwhile.
    - To test an order, hold the piece that has to come late (the answer's body, one request on the server) and let the
      other one finish; repeating a test until it fails proves neither the cause nor the fix.

## Commands, params and presence (continued)

49. **Tell a protocol's requests apart by their method, never by the params' shape.** The mcp gem hands the tool list
    handler the params alone for both `tools/list` and `tools/call`, and a list whose params carried a `name` was taken
    for a call, so a read token saw every group (#297). Take the method from the transport or the gem's request hook,
    and treat anything not marked as the riskier kind as the safer one (fail closed).

## Routes and controllers

50. **A code with a dot is a format to the router.** `PATCH /planejamento/PROJ-3.2` matched a project's route as
    `PROJ-3` with the format `2`, and answered 406 (P3-09). Draw the dotted code's routes first, and give the others a
    known format only (`format: /json|html/`).
51. **`include A, B` runs B's `included` first.** Ruby inserts the modules right to left, so a concern listed after
    Formable on one line registered its `rescue_from` first, and Formable's handler won (P3-09). Include a concern whose
    handlers must win on a line of its own, after the others.

## The owner's data on disk (continued)

52. **A file an agent names lands where a double-click runs it.** `inbox.snapshot_save` took any extension of letters
    and digits, so an agent, or an unattended run steered by what it read, could write a `.bat`, `.command` or
    `.desktop` into the owner's browsable originals folder (P4-06). Refuse `Original::InFolder::EXECUTABLE_EXTENSIONS`
    on any file name an agent's input shapes.
53. **An agent's text never stands in for the source's.** `artifact_write` kept a transcription for any original without
    extracted text, a plain-text file included, so the agent's words replaced the file's in the reader, search and the
    memory (P4-06). Take an agent's text only for what Brain cannot read itself.

## Hotwire, privacy and undo

54. **A link inside a `turbo-frame` is a frame request.** A plain `link_to` inside `turbo-frame#ask_panel` loaded
    caio-demo's record as a frame request, got no matching frame back, and Turbo wrote "Content missing" into the
    panel (P5-05). Give every link that leaves the frame `data: { turbo_frame: "_top" }` (or the frame a `target`),
    handle refusals inside the frame, and click it in a system test; asserting the link exists is not enough.
55. **A new request parameter that carries the owner's text goes into `filter_parameters` in the same task.** The
    relay call carries `quote`, which was missing from `config/initializers/filter_parameter_logging.rb`, so
    voce's question survived the purge in the Rails log (P5-05). The log test sends a call that carries it.
56. **An undo records what moved by record identity (`task_id`, `decision_id`, …), never by row id.** A merge's undo
    recorded "moved" rows by id. A later merge deleted and recreated a row (new id), so undoing the chain in order
    seated the wrong person (P3-10). The chain test includes a step whose later operation hits the drop-and-recreate
    path, then undoes in order and compares with the world before.
56a. **An inverse is a second way into the act.** `confirm_ice` and `confirm_due` asked for the owner's voice and their
    inverses, declared `as: :fact`, did not: an agent alone took his confirmation away with `events.undo`, and undoing
    his undo confirmed the value with no owner (#55). For every inverse ask what stands now **and** what would come back;
    if only the owner may set either, the inverse asks for his voice. Test the undo and the redo, as an agent alone and
    as an unattended run, against the owner's own act.

## Commands, params and presence (continued)

57. **The contract and the model say the same thing.** `plan.revise_deliverable` lacked `attended: true` while the
    catalog said an unattended run may call it; a GET without `.json` skipped `check_params`. Before the PR, for each
    command new or changed, compare what `command_catalog.json` and `brain://contract` promise with what the model
    does, in every presence (owner, agent, agent relaying the owner, unattended).
58. **A secret or the owner's text never becomes a persistent copy.** `secure_delete` only on the purge left
    sonia-demo's title in the `.db` file; `Current.quote` was written on an immutable Event and in the log of a key
    request. Before the PR, for every field that carries the owner's text or a secret, list where it can be copied
    (Event, log, filtered params, WAL, MCP answer) and test with a known secret.
59. **A dependency bump is a behaviour change to every hook on that dependency.** pdf-reader 2.17.0 (the 2026-12
    advisories) widened `Filter.with` to a third argument and started inflating with a block; `Original::PdfText`'s
    `CappedInflate` skipped its counted path whenever a block was given, so a 129 MB bomb decoded whole under the
    128 MB budget while the gem's folder of unit tests stayed green — the guard lived in `test/integration`.
    Before a bump of a gem the app hooks (prepended modules, `prepend`ed singleton classes, monkey-patched
    globals), `grep` the gem's changelog for signature changes, run the integration suite, and plant the
    hostile input the hook exists for.

## The pre-review (2026-12-22)

Entries 60 to 62 are the three classes cycle 1's reviews kept finding (10 of 24 verdicts were REJECT, #40): first-time
edges a quick probe would have shown, not repeated pitfalls. The pre-review (AGENTS.md, "Before calling work done")
runs the three probes before the push.

60. **Every caller of a changed method.** `Memory::Runtime::Machine#run` built `Process.spawn`'s options as
    `**{ chdir: chdir.to_s }.compact`, which turned a nil `chdir` into `""`, and every existing caller passed none (11
    calls in the tests alone): each program run Brain started raised `Errno::ENOENT`, and `CI / test` was red on that
    head (P4-10; the fix stands at `app/models/memory/runtime/machine.rb:107`, `chdir&.to_s`).
    - Grep the callers of every method whose signature or keyword handling changed, and run each one with the argument
      nil and with it omitted, before the push.
61. **Case-insensitive paths on macOS.** `Harness::AllowRule#judge_bash` compared basenames case-sensitively while
    APFS is case-insensitive, so `/BIN/BASH` passed a denylist that listed `bash` (P4-10; the fix stands at
    `app/models/harness/allow_rule.rb:92`, the basename downcased).
    - Lower-case both sides of any path or basename comparison meant to refuse something, and test the refused name
      in another case.
62. **The PR against its ADR or ruling.** P3-11a's served extension command drifted from ADR-0002's P3-02 amendment
    ("registered is not served", `docs/adr/0002-the-json-api-is-the-command-layer.md:104`), and 7 of the 10 REJECT
    bodies named a docs or checklist mismatch. The PR closed it by writing its reading into the ADR (the P3-11a
    amendment, `:107`).
    - Quote in the PR body the lines of the ADR or ruling the change touches; a reading that takes them a new way
      becomes an ADR item in the same PR (entry 45).

## UI and live updates (continued)

63. **A server-side hook on `receive`/`add` proves the command ran, not that the stream registered.**
    `Channel::Streams#stream_from` posts the pubsub registration to the event loop and sends its confirmation from
    that posted task, and the test adapter `Test < Async` adds a second hop, so a write right after `add` was dropped
    in silence by `SubscriberMap#broadcast` (the flake of #1, found again in PR #2's review).
    - Wait for `confirm_subscription`'s frame before the first write to a stream the test just drove:
      `test/system/live_updates_test.rb:197` does (`queues[:confirmed]`); a hook on `receive` or `add` is no wait.
    - The browser's `turbo-cable-stream-source[connected]` marks that same frame (Action Cable runs the
      subscription's `connected` callback on `confirm_subscription`), so `assert_page_settled` waits the same fact.
64. **A view rebuilding a catalog tag by hand passes the pk where the model keys by code.** `planning/show.html.erb`
    rendered `proj:#{@project.id}` and `people/show.html.erb` `pessoa:#{@person.id}`, while `PlanningTree::ProjectNode`
    keys a project by its code (`app/models/planning_tree.rb:76`) and `People#find` a person by the slug
    (`app/models/people.rb:23`): a real record's dossier never matched its tag, and the system tests stayed green
    because none asserted the tag line (PR #11's evidence capture).
    - The tag comes from the one naming place, `Memory::MentalModels.tag_for` (through `Memory::Dossier#tag`,
      `app/models/memory/dossier.rb:61`), as the model id comes from `id_for`; a view never spells a tag.
    - Every screen that renders one asserts it: `test/system/memory_reading_test.rb:45` (`pessoa:marina-demo`) and
      `:129` (`proj:PROJ-91`).

## Delivery and tests (continued, 2026-12-22)

65. **An evidence scenario written against fixture codes 404s on the demo.** PR #11's scenario, and PR #3's `Retomar
    agora` on a question seeded `aplicada`, named `test/fixtures`' records. Scenarios run against a server after
    `bin/rails demo:reset` ([`live-testing.md`](live-testing.md) §2), whose records are the bakery's (`GOAL-1`…
    `GOAL-3`, `PROJ-1`…`PROJ-5`, the `-demo` slugs, as `test/evidence/p3-09.json` names them), never the fixtures'
    (`PROJ-91`).
    - Write a scenario's URLs and expected texts from the demo seed, and run it once against the evidence server
      before the commit (the builder brief already asks; this entry is the reason).
66. **CI checks out the PR's own head, not a merge ref.** `.forgejo/workflows/ci.yml:44` checks out the event's ref,
    which on this Forgejo is `refs/pull/<n>/head` (`data-gate.yml:43` attests the same sha), so a PR's CI proves its
    head as it stands, not a merge with today's main. After `Gemfile.lock` is bumped on main (`966117f`, rubyzip 3.9.0:
    bundler-audit failed every CI run since GHSA-fmhr-2h97-2qjq), every open PR is rebased onto main, never amended: a
    PR carrying its own lock change conflicts at the rebase-merge and attests a lock main no longer has.
    - After a lock bump on main, rebase the open PRs and let their CI run again; never copy main's lock into a lane
      or run `bundle update` there.
67. **A migration that adds a column to a table whose test pins its column list ships that pin in the migration PR.**
    `test/models/egress_entry_test.rb:7` pins `EgressEntry.column_names` exactly, so the egress columns P6-01c adds
    turn the migration PR's own CI red unless the pin travels with it, and a migration PR merges first (A-14), ahead
    of the code that could otherwise carry the fix.
    - A migration PR that changes a pinned table's columns updates the pin in the same PR; `rg column_names test`
      names the pins before the migration is written.

## Agent text (continued)

68. **A cleaning step can rebuild what the step before it removed.** `Memory::Hook.sanitize` took Brain's marks out first
    and dropped invisible characters last, so a title with a U+200B (or a line break, or another mark) inside the closing
    mark came out with the mark whole, and what followed it stood outside the "data, not instructions" block (#80).
    - Normalise first, remove after, and repeat the removal until nothing changes, with a bound and an answer for a text
      that reaches it (`AgentText::Cleaning.framed`).
    - Tell hidden characters by Unicode's properties (`Brain::Invisible`), never by a list of ranges.
    - A frame around stored text carries something the text cannot know (the hook's seal): a list of forgeries never ends.
    - Every new place that puts a stored text in a prompt or in a sentence of Brain's calls that helper, never its own.
69. **A cleaned text is not the text.** The decider was asked about titles without their tags, so "Comprar <farinha>" and
    "Comprar <sal>" both reached it as "Comprar", and its yes lets an agent merge alone (#80, fix round 1).
    - Whatever decides, compares or answers by a text gets it whole or not at all (`AgentText::Cleaning.whole`), and what
      it does with nil is the careful path: a proposal, the record's code, a note that a part is missing.
    - Cleaning that only drops words is for a display, and says so where the reader would act on it.

## The owner's data on disk (continued, 2026-12-22)

70. **A row is not a file.** Active Storage uploads after the commit, so a full disk left an original with no file, and the
    same bytes sent again were answered as already stored (#86). Put the bytes in place before the row commits
    (`Original.capture`), and read the stored file and compare its sha256 before saying it is there.
    - A rollback takes out only what that save placed, by device and inode, and with SQLite's write lock held: by its key
      alone it deleted the file another save of the same bytes had just put there, whose row then named nothing.
    - A full disk makes SQLite end the transaction by itself, and Rails then ran no `after_rollback` at all (#109). A test
      that raises in the block never sees it: give the database no room (`PRAGMA max_page_count`), and refuse the write
      at the COMMIT too (`RLIMIT_FSIZE`), in a child process (`Original::FullDiskTest`).
71. **The flash is a 4 KB cookie.** Twelve paths overflowed it after the act was done. A list goes to the server and its
    id to the flash (`Original::Drop::Report`).
    - A cookie is whole, and the last answer wins: Rails sent the session back with every answer, so a field's preview that
      left before the save and was answered after it erased the save's toast and its Desfazer (#104). An answer sends the
      session only when its request changed it (`ChangedSessionStore`).
72. **`rescue_from` writes the refusal in the log.** Rails logs the message of every error it handles, so a refusal that
    names the owner's path put it there though the param was filtered. Answer it before it gets that far
    (`Documents::CapturesController`), and look for the path in the whole log, not only in the params' line.
73. **A second name is a second file to a path check.** A hard link to Brain's own database passes every rule about places.
    Compare device and inode, from the stat, before anything opens the file (`Original::Drop::Reach`, #89).

## The owner's word (continued)

74. **Find-or-create, then delete when unused, deletes what someone else made.** A watched document link took the owner's
    own source for its own (`find_or_create_by!`) and destroyed it on unlink, since no other link watched it (#71). A row
    a feature shares with the owner says who made it, over its whole history and not its last event, and in doubt it is
    his.
75. **"The owner's last word" read as "the last event".** An agent's own unlink, on another spelling of the document, hid
    the owner's and opened the way back (PR #99). Read the last event in his voice, compare the record and never its
    spelling (`src-901` is `SRC-0901`), and count the import's events. Four cases of this one rule were found by hand,
    one review at a time: a rule over a history is stated in one place and tested with generated sequences of acts, a
    fixed seed, asserting it after every step (`test/models/doc_link/owner_word_test.rb`).
76. **One "same?" asked by two callers whose safe sides are opposite.** A broad comparison, written to stop an agent from
    getting around the owner's unlink, also decided which link a new one replaces, so a second email took the first off
    the page and nothing said so (PR #107). Before sharing a comparison, ask of each caller what a wrong yes and a wrong
    no cost. When they differ, there are two methods, each named for its safe side, and the broad one is worked out from
    the strict one.
    - An act that takes something's place names what left, in the toast and in the answer.

## The owner's files (2026-12-23)

77. **What cannot be rolled back runs after the commit that counts.** A move deleted the files "after the row", and the row
    was still uncommitted, because the gate's transaction holds the whole action: a kill left neither.
    - Use `ApplicationRecord.current_transaction.after_commit`, once SQLite says the commit is on the disk, and build the
      answer after it (`Gateable#answer_gated_act`). Prove the order with a real SIGKILL.
    - What fails there must not fail the change: it is recorded, and whoever is told "tente de novo" records it twice
      (#109). `AfterCommit` logs it and goes on; a callback beside others on one record wraps itself in
      `AfterCommit.contain`. `Rails.error.report` alone leaves no trace here, because nothing subscribes to it.
78. **Never delete by a name others can write to.** Between the check and the delete the file was rewritten, replaced or
    swapped for a link. Rename it to a private name in the same folder, check it there, then delete it; and put a file in
    place with `File.link`, which refuses a taken name, never with a look and then a write.
79. **A ticket binds what the dialog showed, not what the owner typed.** A folder's path stayed the same while its files
    changed. Bind the resolved list in `gate_payload`, and show all of it: "e mais 20" is a consent to what nobody saw.
80. **A commit makes the act visible before its side effect is done.** An undo that came in between found the owner's file
    still in its place, answered that it was back, and the move then deleted it (PR #53, after three rounds of locks).
    - Take one lock before the commit and keep it until the last side effect; whoever would undo it takes the same lock
      before the first look, not before the first write. Lock something neither side replaces.
    - Write the states of the thing against every act that can meet it, as a table, and test each pair
      (`Original::MoveStatesTest`). Every one of that move's blockers was a pair nobody had tried.
81. **A file is more than its content.** On macOS a font can have no content and all of itself in the resource fork, and
    tags and comments are attributes. Before deleting a file that was "stored", ask what of it was not: leave it, or say it
    before he confirms.
82. **A test that leans on this machine is red on the next.** `/private/var/db` is only on a Mac, `/tmp` is another disk in
    CI (EXDEV), macOS gives names back decomposed (NFD), and root reads and writes everything.
    - A file on a Linux overlay may have another device number than its folder: compare folder with folder
      (`Original::Volume.of`).
    - Hold a rule about places as text, with the machine's own look at them stubbed; make a refusal with a hook
      (`just_before`), never with a mode bit alone; `skip` with the reason only what exists on one system.
83. **An undo that cannot keep its word says so before the act, not after.** A move from a USB stick was confirmed on "o
    Desfazer o devolve", and only the undo said that the disk could not take the file back. Ask, while the dialog is being
    built, whether the inverse will work for this very payload (`gate_warning`), and tell the agent in the command's text.
84. **A path is not a place.** With a disk unplugged, its folder may still be there on another disk, and `mkdir_p` makes the
    rest: the write succeeds, and is hidden when the disk is back. Keep which disk it was (`Original::Volume`), and compare
    before writing there.
85. **A rollback does not reach the disk.** An undo of five moved files put three back, met one that could not be undone,
    rolled its rows back and said "Nada mudou". Ask every item of a batch before the first write outside the database, ask
    again with the write lock held, and for what can still fail in the middle, answer what was done and what was not.

## Gates, numbers and evidence (the driver's entries of #117, 2026-12-24)

86. **The callers' tests are the method's tests.** A changed `Repository#record_fetch` was proven by the files beside
    it; its contract lived in `test/extensions/git_repos/fetch_test.rb`, which no gate ran, and CI went red (PR #181).
    Grep each changed method's name across `test/` and run every file that names it: an extension's suite, a command's
    integration test.
87. **A list recorded in the order it was walked.** A fetch's commits were walked oldest first so the cursor could
    advance, and each chunk's event was written in that order too: a fetch of up to 24 commits wrote its history
    backwards, where the oracle (Brain 2's `repos pull`) and the method's own comment say newest first (PR #181). Walk
    in the order the cursor needs; record in the order the contract names. When a test reds after a change in how a
    fact is ordered, listed or recorded, read the contract first: an expectation rewritten to the new output pins the
    regression, and the PR goes green with it.
88. **A child put inside a flex box becomes a flex item.** A record's code was wrapped in a no-wrap span so it would
    never break; the row's line was an `inline-flex` link, and the span became a second item in it: on a phone the code
    stood beside the sentence, level with its middle; on the desktop it was glued to the last word (PR #181). Before
    wrapping part of a sentence in an element, read the container's `display`, and make the sentence one item inside
    the box. Measure a code's place at 390 and 1440: no word was split and nothing ran past the card, which was all
    the old test looked at.
89. **A gate that can pass with nothing in it.** The extension matrix answered green on an empty plan, whichever plan
    it was: an empty registry, or suites that moved, would have passed having tested nothing (PR #183). A whole-run
    gate fails when it has nothing to run, and says why; only a chosen subset may be empty, and it says so too.
90. **A number taken from the brief, not from `main`.** Three lanes in one day took the question number a brief named
    as the highest, and each collided with a question merged meanwhile (PRs #181, #183, #185). After your last rebase,
    `grep -n '^### Q-' docs/plan/QUESTIONS.md` and take one more than the true highest; a question is named twice, in
    its heading and in the file's intro, so after a renumber `git grep` the tree for the old number. The same for an
    ADR.
91. **A form repeated per row repeats its ids.** Each memory slot built its own form with `id="provider"` and
    `id="slot"`, and the morph pairs a row with its fresh render by id, so the wrong row would be paired (PR #185;
    `live_updates_test` caught it, and it was in no lane's gate). A form repeated per row gives each copy its own
    namespace, and its labels' `for` follow. The three sweeps (`live_updates_test`, `owner_guard_test`,
    `catalog_parity_test`) run with any new page, route or write.
92. **An owner-only page refused with no parameters.** A page that needed a question raised on a blank one, so the
    owner opening it with no question at all was a 422, and the sweep that opens every owner page bare went red
    (PR #185). A page that needs a question shows its resting state when none was asked, and refuses only a question
    that was asked and is blank.
93. **A sentence keyed on the wrong fact.** The recall card said "A memória está desligada" whenever no memory
    provider answered: said with the mode on and only the server down (PR #185). A sentence keys on the fact it names,
    and each state has a test of its own words, on the page, in the JSON summary and in the tile.
94. **Evidence claimed, not shown.** A PR body said a screenshot showed the warning that a previous key never comes
    back; the shot had been taken after the panel closed, and the driver found the claim false on reading it
    (PR #185). A screenshot shows what was on screen when it was taken: say only that, and capture the moment a
    promise is on screen.

## The driver's entries of the run of 2026-12-25

95. **A new table is spoken of outside `test/static`.** A migration-only lane ran `test/static` and stopped, and CI was red
    on `test/integration/one_press_pages_test.rb` (P6-03a, corrected in `22f0b5aa`). A migration that adds a table or a text
    column also runs that file, and declares its columns there.
96. **A new Core constant takes a name from the extensions.** The public-API test compares short names, so the Core's
    `Export` made a test extension's own `Batches::Export` an offence (PR #363). Before adding a top-level constant,
    `grep` it in `extensions/` and in `test/fixtures/files/extensions/`.
97. **A refusal raised inside a view is not that refusal to a plain `rescue`.** Rails wraps it in
    `ActionView::Template::Error`, so a `rescue Brain::Error` around a render outside a controller, or an `assert_raises`,
    never sees it (PR #363). `rescue_from` does, since it also tries the cause. What may refuse is asked before the render.
98. **An escape does not stop an address from being a link.** GitHub's Markdown links `http(s)://…`, `www.…` and e-mails by
    itself, and a backslash inside one becomes part of the address (PR #363). Escape what starts the address, write an
    e-mail as code, and test every kind of address in every place a text goes.
99. **A script's suite that loads Rails cannot see that the script needs Rails.** `script/intake` passed its tests while
    every scheduled run crashed (#365, PR #369). A script the platform runs as plain Ruby has one test that runs it in a
    child Ruby, without Bundler or Rails.
100. **A cached page is on screen before its answer sets the cookie.** Turbo previews a page already visited, so the next
     request may leave before the last answer's `Set-Cookie`. The wizard wrote its step "only when it changed", and
     resumed at the wrong one (PR #370). A "last seen" kept in the session is written on every view.
101. **A link's hover is a GET.** Turbo fetches a page when the pointer rests on its link, so a GET that records "seen"
     records pages nobody opened (PR #370). Such a GET records nothing when the request
     carries `X-Sec-Purpose: prefetch`.
102. **A check repeated inside a transaction may read the request's own old answer.** Rails keeps each `SELECT` for the
     whole request, so "is there an owner yet?" got the answer the shell had read before, and a second tab was refused
     (PR #370). A re-check inside a transaction is `uncached`. Its test is a request, since a model test has no such cache.
103. **A toast hides the last button of a page outside the shell.** It stays at the bottom right until it is dismissed,
     where the wizard's Continuar is. The browser tests pressed the key and never saw it; the evidence did (PR #370). A
     page whose main button ends at that corner leaves room below it, and a test compares the two positions.
104. **A layout of its own is also reached with no shell.** `Accept: */*` leaves `@shell` nil, and the wizard answered 500
     (PR #370). A new layout is tested with a request that names no format.
105. **A comparison read backwards must turn every input.** The gate that deletes a kept Brain turned the restore's
     comparison round, but not its history, openings, keys and files, and said that nothing was lost while a document was
     (PR #371). For the other direction, list every input and what becomes of it. "Nothing is lost" stands only on all of
     them, and what was not compared is named.
106. **A manifest does not vouch for a folder.** The same gate named a safety copy on the word of its list, with its
     database gone (PR #371). Before a copy is given as the reason that a deletion is safe, look for each file of the
     list, and say what was not checked.
107. **A read that changes what it judges.** SQLite, even read-only, can make `-wal` and `-shm` beside the database, which
     would have changed the seal the gate had just taken (PR #371). What is judged by its files is opened with
     `immutable=1`, a test compares the folder before and after, and a log that was there and not read is told.
108. **An event of an earlier act answers for this one.** "Is there an event for this folder?" also finds one that a
     restored database brought back (PR #371).
     An act is undone, or confirmed, only by what names that very act (its own token, in the folder's name and in the
     event), never by the folder alone.
109. **A test helper that skips by the whole path.** It skipped paths with `/tmp` in them, which on Linux is every path of
     the scratch folder, so it would have compared nothing in CI (PR #371). Filter by the path inside the folder, and
     refuse an empty list.
110. **A text looked up in `to_prepare` at a first start.** Rails sets the locale after that block, so the message is
     "Translation missing" (PR #373; the native extensions' case was #375). A test process has
     started already and never sees it: prove it with a real start in a child process.
111. **A mutant that survives because two rules cover the same example.** A sample name that breaks two rules does not
     prove either (PR #373). Pick one that only the rule under test refuses.
112. **A rescue that handles the bad input again.** A pattern raised on a folder's name that was not UTF-8, inside the
     rescue that was to leave that one folder out, and every package was lost (PR #373). Feed the worst input to what runs
     after the failure too.
113. **A consent that lists the fields it shows, not the fields that leave.** The page, the fingerprint and the MCP answer
     each named their own fields, and one was sent that the other two did not have (PR #373). Build what is shown, what
     is fingerprinted and what is sent from one list, and change each field in turn in a test.
114. **A new act is judged outside its own area.** An irreversible act was added in a fix round with no reason in the
     locale, so Atividade had none to show. The extensions' tests and `test/static` were green, and only the whole suite
     saw it (PR #373). A change that declares an act also runs `test/models/event`.
115. **A method put back by hand over a helper that wraps it.** A test saved `Approval.method(:grant)`, replaced it and put
     it back. When a `just_before` test had run first, what it saved was the helper's wrapper, and it went back under
     itself: 42 tests of that process failed, by chance of the order (PR #371, found on #373). A test that replaces a
     method uses `just_before`, and one failure in a pile of the same error is looked for in what ran before it.
116. **A limit that ends before the work does.** A template's render was bounded, and what was built from its output
     was not: a table padded to its header's width, a short code replaced by a long title (P7-01e). Follow the output
     to the file, count what each step adds, and test each bound with the others out of the way.
117. **What the owner removed, put back.** Auto-sync wrote again files the owner had deleted, because the database still called them
     standing (P6-04). Work nobody watches looks in the folder first; a file missing from its place is a removal, not
     a file to write.
118. **Whose thing outside Brain is it.** A calendar event Brain wrote was compared by the fields Brain wrote, so
     guests or a recurrence the owner added were not seen, and removing it would have deleted his meeting. A copy he made
     carried Brain's mark, and the untouched original was taken for the spare (P6-02c, P6-02e). Any change makes it
     his, a field not reported is unknown, and Brain deletes only what it recorded writing.
119. **A fake that is stricter than the prompt.** The fake calendar compared the whole event while the prompt named
     four fields, so every test was green over the fault (P6-02c). A fake of an agent does only what the prompt asks
     of it.
120. **An outside write asked for and never confirmed.** A run cut before the answer came back wrote the same event
     again (P6-02c). Not confirmed is unknown: look, say so and ask the owner; never write it again alone.
121. **A report that says all is well.** The import's "Tudo bate" compared some kinds, and left out others, unread
     values and marks not yet collected (P9-01). A sentence that says everything matches is built from a walk of every
     kind on both sides, and whatever was dropped, blanked or read differently is named.
122. **A value that cannot be read, turned into one that can.** "2h" became 2 minutes, "quase tudo" 0%, a bad date
     today (P9-01). `to_i`, `to_f`, a rescue with a default and an enum's fallback assert something nobody said. Leave
     it blank and name it. `Date.strptime` also accepts text after the date.
123. **A listing read by its first line.** A cut between create and rename can leave two containers, and Brain read
     the first (#406). More than one is unknown. A count that leaves the failed rows out calls an empty copy whole.
124. **Words that follow the setting, not what runs.** Memória said "nada sai" from the mode he chose, while the
     server that ran had been created with another provider (#407). What leaves the machine is said from what the
     running thing was created with, and "I do not know" is a sentence too.
125. **A record kept only on the way out.** The state was written after the old server was gone, so a cut in between
     left nothing to go back to (#406). Write what is about to happen before it happens, find a lost record again from
     the machine, and test a cut at each step.
126. **A yes handed over by its digest.** "Any active approval with this digest" let the twin of a withdrawn yes send
     (the Drive door). The run carries the approval it was given, and no other.
127. **A stranger's words inside Brain's quotes.** A package's title held the closing quotation mark, and what
     followed read as Brain's own voice to an agent (P7-01c). Refuse the marks that wrap it, and test what MCP shows.
128. **`maxlength` on a field that promises to refuse.** It cuts a paste in silence (P4-13d). A limit that says
     "refused, not cut" has no `maxlength`, and its test pastes.
129. **An import that drops part of a filter.** What narrowed the source is gone and it reads more than before
     (P4-13d). Whatever narrows and does not fit arrives switched off.
130. **The flash drawn whole.** Every key of the flash became a toast, and one that carried a link covered the button
     (PR #412). Only `notice` and `alert` are sentences.
131. **A sentence taken off a page and left in a test.** The unit tests were green and one browser test still looked
     for the old words, which cost a full run (PR #413). `grep` each removed sentence in the whole of `test/`, and run
     the test files that name the class or word you changed, not only those you edited.
132. **A new entry, and the tests that list them all.** A run kind, event, door, review item, command or route is
     counted by tests no line of the change touches: `run/alone_test`, `presence_from_token_test`,
     `get_commands_face_test`, `questions_loop_test`, `reviews_helper_test`, the owner guard (PR #401). Run
     `test/models`, `test/integration`, `test/helpers` and `test/controllers` whole.
133. **A process that ends between the question and the signal.** A teardown asked whether the child ran and then
     killed it, and `ESRCH` failed a full run (PR #413). Take "already gone" as the answer it is.
134. **A test of an observer, one frame early.** It measured before the ResizeObserver wrote (`setup_demo_test`). Wait
     for the written value, and fail when it never comes.
135. **A gate that is quieter here than in CI.** The private list of one Mac allowed what CI's data gate refuses, so
     an inline fictional key passed at home (PR #412). Run `script/data-gate` with an empty list too.
136. **A seed that finds the last one's files.** `demo:reset` leaves `storage/exports`, so a second seed that exports
     is refused (P6-03d). Empty it by hand between two captures.
137. **Two test processes on one checkout.** They share `storage/test.sqlite3`, and one fails with a locked database
     (P9-01). To run two parts at once, give each its own worktree at the same commit.
138. **A measure that looks at the first match.** A phone test measured `tbody tr`, which is one row, and the hard row
     was the second: a word past its column was never seen (PR #415). It also asked for 360 px and was laid out at 390.
     Ask the page what was measured, and put the hard case where the measure looks.
139. **A width that is right with this computer's letters.** CI's image has no interface font and draws the page's words
     in Liberation Mono, far wider than a Mac's. A button stood past its column and a table's headings past the phone,
     red only after a full run, and then again in the button's other state (PR #416). Measure a phone's width inside
     `with_wide_letters` too, in every state a cell can have.
140. **A chosen list of related tests, in place of the ones that count everything.** Four failures of PR #417 came
     from tests that no changed word names: the one-press matrix, the locale's reasons of irreversible events, and two
     files that read a clock time without `MachineZone`. A lane runs only the files it wrote or changed (A-20), so read
     a red of the PR's CI in one of these as yours first, and never as a flake.
141. **Whose a secret is, read from another file.** The import read a key in `.env` and its provider in `brain.toml`,
     though `.env` itself said whose it was, so one vendor's key could go to another (P9-02). When the file that holds
     the secret also names its owner, compare the two, and refuse when they disagree.
142. **"Not chosen" tested as "equal to the default".** He changed the copies' day and went back to the default, and
     the import wrote over it (P9-02). A choice that returned to the default is still a choice: test whether it was
     saved.
143. **What a killed run left, taken for the user's.** A temporary file stayed after a kill, and the uninstall kept
     the folder because of it (P4-13f). What a cut run may leave has a name of its own form, and the next run sweeps
     it under the lock.
144. **A live refresh tested with one change.** In the middle of a morph the outgoing and the incoming option are both
     marked, so a guard that read the last marked one was right once and wrong the second time (P7-01f). Test two
     changes in a row, in both directions.
145. **A field whose name hides the form's own.** An `<input name="elements">` replaces `form.elements`, so a refused
     save said nothing (P7-01f). Where a package names the fields, read the form through the prototype's getter and
     refuse the names the page's code reads.
146. **A run that said nothing, taken for a green one.** The copy of the tree used for CI's image kept files a commit
     had moved, Brain refused to start, and the exit code was a `grep`'s (PR #419). A script that runs tests ends red
     when no count of tests came out, and lays the tree anew.
147. **UTC's day in a page's test.** `Date.current` is UTC's and the page shows the machine's, so the test failed
     every evening from 21:00 (PR #420). Ask `Current.today`, and run what you add with `TZ=Etc/GMT+3`.
148. **A forced page size left on.** `Emulation.setDeviceMetricsOverride` outlives the test: after `at_phone_widths`,
     no later test could resize the window (PR #420). A helper that forces the browser gives it back, and a test
     resizes after it.
149. **A name that is the secret.** A base64 key pasted alone in an env file ends in `=` and parses as a name with no
     value, so a list of names only shows it (P9-02). Show the names the code knows, and count the rest.
150. **Nameless models in `descendants`.** A `Class.new(ApplicationRecord)` made by one test stays among
     `ApplicationRecord.descendants` until it is collected, and another test's list of models broke on its `name` (PR
     #422). Leave out those with no name.
151. **A mutant caught by a syntax error.** A mutant that does not parse is caught by every test (P9-02). Read why the
     test failed, and not only that it did.
152. **An answer drawn for the wrong question.** The answer to an earlier press, or one Turbo asked for as the pointer
     passed over a link, arrives after he moved on (P7-01g). Have the answer carry its own address, and draw it only when it
     is to the last thing asked.
153. **A click taken for "he opened this".** A click handler also hears ⌘-click, which opens another tab (P7-01g). Note it on
     the event that says the page is loading it.
154. **A submit cut off by the next click.** Nobody knows whether it was saved, so neither an empty form nor a filled one is
     honest without a word (P7-01g). Keep his text, say so beside it, and make what he is sent to look at fresh.
155. **History read as "the last one before it".** It also claims what he did later, and is wrong again once undos can be
     undone (P3-16). Tie the part to its act by a link, and follow `undoes_event_id`.
156. **A yes that comes back to life.** One that ends by comparing its terms stands again when the terms do (P6-06b). Read
     what ended it from the events since.
157. **An exception makes other sentences false.** Every text that states the rule is wrong once the rule has an exception
     (P6-06b). Search the locales for the sentence, not for the feature.
158. **A gate that checked more than it said.** A `reason` gate also held the relay's quote to the literal yes, and its dialog
     also stopped a held key (Q-38). Before taking one off, list all it checked, and say what becomes of each.
159. **A test's memo that outlives its rollback.** `@folder ||=` inside a transaction that is rolled back says "ready" to the
     next example, and nothing is there (P3-16 with P6-06b). Forget it with the rest.
160. **`\S` in a Ruby heredoc of JavaScript** reaches the browser as `S`, and the check never fails (#427). Quote the heredoc,
     and try the check on a page that must fail.
161. **A scenario only ever run in a checkout.** `install-wizard.json` began on a page an installed Brain answers with a 401
     (P8-08). Run it once where it is meant to run.
162. **What a public job prints is published.** Playwright's error quotes the address it was opening, the one-time code
     included (P8-08). Cut it where the message is made, and search the folder before it is uploaded.
163. **A locale key named `on`** is `true` to YAML, so its text is missing (P6-06b). Quote the key, and assert the sentence.
164. **A skipped job reads as a pass.** Forgejo gives a job that was skipped the status `success`, with "Has been skipped"
     only in its description (#433). A script that lets a status stand for a test run reads the description too.
165. **Two suites that count everything, built side by side.** Each lane was green, and the first run of both together had
     nine reds: a command with no row, an act nobody walks, a page whose package a later page rewrites (P3-16 with P6-06b
     and P7-03b). Who joins them runs those suites on the join.
166. **What is kept, hidden with what declares it.** An extension that is off has no manifest, and the page read "nothing
     asked for" as "nothing given": his yes and the key stood unseen (P7-03b). A page about something stored asks the store.
167. **The host in the URL is not the only host of a request.** `Host` in the caller's headers passes every question asked of
     the address (P7-03b). Refuse it, and its kind, where the host is judged, as a server reads names.
168. **A yes judged before a slow step.** A name took seconds to answer, and he could close the network or delete the key
     meanwhile (P7-03b). Ask again after, from the database and not from the request's query cache.
169. **A name judged and a name connected to are two questions.** The resolver may answer the second time with another address,
     and a proxy in the environment asks again (P7-03b). Give the connection the address that was judged.
170. **A foreign key added to a table with triggers.** On SQLite `add_reference … foreign_key: true` builds the table again,
     and Rails does not copy triggers: `events` would have lost its immutability in silence (P8-13). Use `ADD COLUMN …
     REFERENCES`, and prove "not rebuilt" by the rows written (`total_changes()`), not by the table's root page.
171. **A digest taken from a raw row and again from its model.** A blob in a text column is UTF-8 on one side and binary on the
     other, so what was to be shut stayed open (P8-13). Give both one encoding first.
172. **A mutant red for another reason.** The test was red with the line there too (P8-13, P6-06j). Run it whole and green
     before its mutants, and read why each one failed (151).
173. **What an agent said, read as the outcome.** Where a look follows a write, the ending is the look's, and a later look
     changes it (P6-08b). A row a test writes by hand has to be one the real flow can leave.
174. **"It is on the page" is not "he can read it".** The same field is whole in one place, cut in another and nothing in a
     third (P7-06g). Ask what each place draws of the longest text, of a "no" and of a value of the kind before.
175. **An undo that passes what the switch refuses.** A rule added to turning on holds for the undo of turning off too (P3-16b).
176. **A guard that knows only some of the writers.** `Service#updating?` asked the updater's and the restore's jobs, and
     `script/install` stops Brain too: a press meanwhile brought the old one back (P8-03b). What starts a thing takes one
     lock, and what must keep it stopped holds that lock.
177. **A lock on a descriptor, handed to a child that outlives the shell.** Close it (`9>&-`) for what is left running (P8-03b).
178. **A press that ends the page's refresh.** A link of another scheme cancels `<meta http-equiv="refresh">` in Chromium
     (P8-03b). Open it in a frame.
179. **`:focus` asked while another window has the keyboard.** On Linux the browser's question about an address takes it, and
     `:focus` matches nothing; once the driver was never answered again (P8-03b). A test uses an address Chrome refuses with
     no question (`hcp:`).
180. **A stand-in that one round of a loop kills.** The next round found it dead, on Linux alone, where the check stops Brain by
     its pid (P8-03c). Start it in each round; and a lane whose code asks which system it runs on tries its files in the
     CI's own image once.
181. **A strict cookie after an arrival from another site.** The page that opens from a file, a mail or a program is a
     cross-site arrival, and the redirect after it loses the `Strict` cookie too (spec/01 §8). Arrive from Brain's own page.
182. **A library loaded before Bundler.** `require` at the top of a file that a plain script loads takes the system's copy, and
     Bundler then refuses its own (the catalog, on a clean Linux). Load it after `bundler/setup`.
183. **A hover in the colour of the ground.** A card's edge or fill became the page's own colour, so the hover erased it
     (Revisão). A card on the ground gains edge and shadow ([`ui-style.md`](../design/ui-style.md)).
184. **A job split off without what an earlier step made.** `bin/rails test` builds the CSS and `script/extension-matrix` does
     not, so the matrix in a job of its own had no page to export (`ci-macos.yml`). Run the new job's steps on a clean checkout.
185. **A sample that leans on a switch another test leaves on.** `settings.door_off` turned off a door whose extension was off
     (P6-08c). A sample puts on what it needs, and who changes one runs every file that uses the samples.
186. **A method put over one that a hook has wrapped.** `DiskFixtures::Seam` wraps a method for the whole process. `LoaderTest` took
     its own away and left the class with none: 86 errors, in one order of the tests alone. To save `method(:x)` and define it
     back does the same, since that may be the wrapper. Use `just_before` on it.
187. **Set up before the server listens.** `rails server` loads the app before Puma's launcher, so an initializer that asks for
     Puma's port gets nothing (P8-14). Do it in `after_booted`, and test it by the real command, started twice.
188. **A second Brain on the machine.** A port, a file or a name chosen "beside the first" may be the second's (P8-14, #383).
189. **A line break inside a title.** A title with `\v` became a line of its own in a document, read as his
     note (P6-06g). Among Brain's words, a text of somebody else's is on one line, by `squish`: `\v`, `\f`, U+0085, U+2028 and U+2029 too.
190. **A teardown that deletes by a name its setup never set.** `Dir["#{@scratch}*"]` with `nil` is `Dir["*"]`: twelve files of a
     checkout were deleted. And `remove_entry(ENV["BRAIN_DATA_DIR"])` deletes the folder of whoever runs the tests. Delete what
     the test made, from its own variable; a scratch database goes by `ScratchDatabase`.
191. **"What he approved is there" is not "only what he approved is there".** The look after a writing found the approved text and
     called it a success, with one more sentence beside it (P6-06h). Compare all that the write could change with the look right
     before it, and test it with an agent that does more than it was asked.
192. **An error whose advice hides the error.** "Approve again" led to "it was already there" (P6-06h). A test follows each advice to
     its end.
193. **A look told what to find finds it.** An agent handed the expected text can echo it (P6-06h). Hand it the place, and compare here.
194. **Secrets told apart by their place.** With a second `:secret` param, one piped line went to the first: a key overwritten for good,
     with `ok: true` (P5-12). Each names itself, and what cannot be placed is refused.
195. **A refusal of the whole where he changed a part.** Refusing any setup with local embeddings kept a restored Brain from changing
     anything else (P5-12). Refuse what the act asks for, never what already stood there.
196. **`phone: true` on a command opens params its form never shows.** Finishing a task could rewrite a win (P8-15). Name the params.
     The same holds for any voice that gets a part of what the owner may do.
197. **Pages listed by hand in a test.** A page of an extension with a form was a 500 on the phone, and the list did not have it
     (P8-15). Sweep `RoutePages.all`, with the extensions on.
198. **A placeholder shorter than what comes.** The page moves under his finger, and a phone test fails now and then (P5-12). Give it
     the height of the content.
199. **`host_cpu` is Ruby's processor, not the machine's.** Under Rosetta it says Intel (P5-12). Ask the system before refusing.
200. **A command's text or params changed, and one snapshot left behind.** There are two: `mcp:snapshot` and `commands:snapshot`.
201. **A form's refusal that uses the record a `before_action` loads.** The params are judged before a controller's own callbacks, so a
     text over its limit was a 500 in four forms. `refused_form` loads its record. Test each form with a text too long.
202. **A rescue that turns every domain error into a redirect with a toast.** It also swallows "you may not" (P8-15). A refusal by
     presence gets past it.
203. **A live entry drawn with the voice of the request that wrote it.** What a view hides from that caller is hidden in everyone's
     stream (P8-15).
204. **A command opened to a new voice with all its params.** One that no form shows (`input: :none`) comes along: a phone could rewrite
     a win by closing a task (P8-15). List what that voice may give.
205. **An append placed by where the last piece begins.** Its length may have changed, above all when the comparison ignores blanks
     (P6-06k). Check where the container ends.
206. **A test that reads an hour Brain wrote, with no comma allowed.** Near midnight the end is another day's: "qua 30/12, 00:16". Set the
     clock, at noon and at 23:30.
207. **A cover or a rule switched off for the one form that differs.** That form is where the fault stays (#396).
208. **A library loaded before Bundler.** `require "json"` works in a checkout and stops an installed release, whose gems hold a newer
     one (P7-07).
209. **`mcp:snapshot` run with an extension on in the checkout's database.** The extension's tools enter the snapshot.
210. **An extension's code asked while a page of his is drawn, with his voice.** Its `title` alone let a phone in (P8-16). Each method of a
     point runs in `acting_as`, with writes prevented and nothing of the request.
211. **`**nil`, empty in Ruby 4.** An answer of nothing reads as "nothing against it". Ask for its class before it is spread.
212. **A new way out, and the old sentences that count "nothing left".** Privacidade and Visão geral count by the register of sends. Read
     them again.
213. **`Rails.application.executor.wrap` around code that fails.** It reports the error as not handled, and yours is dropped. Rescue inside.
214. **A secret looked for in `inspect` as text.** Bytes are printed as numbers, so the test passes with the secret there.
215. **`t(x ? ".a" : ".b")`.** The locale test reads only a literal right after `t(`: both keys are hidden from it.
216. **A new page or command, and five lists only their own tests know:** `owner_guard` SAMPLES, `one_press` ELSEWHERE, `restore_coverage`,
     `route_pages`, `phone_reach` REFUSED. `test/privacy` has a sixth, and
     `test/mcp/tool_list_test.rb` a seventh, of what a read token may read.
217. **A yes that is no record of its own** (for whom, for what, by which job). Each sender works it out from traces, and each otherwise. One
     record, asked by all; a retry asks it again.
218. **A setting that makes a server work over what it already holds** (consolidation) is a purchase. It goes on after the yes, and after
     what was to be deleted is gone.
219. **A preview's digest made one way by the page and another by the job.** The job refuses as stale what he has just read. One method, the
     same arguments.
220. **A label found by a document's code, over text an LLM drew from it.** It signs the LLM's words as his. Quote Brain's own text, or say
     it is a hint.
221. **A watchdog that counts its own ticks.** `sleep 1` waits its turn for Ruby's lock, so beside a loop 90 ticks took 106 s and the outer
     limit killed first. Count time, send a beat, and test at the ratio that ships.
222. **An `ensure` that is to end what a command started.** KILL runs none, and an agent's tool call is cut that way: a leash, the end of a pipe.
223. **"Sem rede" said of code that runs as the owner.** Closing Ruby's sockets stops neither `curl` nor a path. Say what it can reach.
224. **A text cleaned before the reason is chosen.** The mark that was the mistake is gone. Decide on the raw text, show the cleaned one.
225. **"The port is ours until we stop."** Puma lets its listeners go before it drains and before `after_stopped`. Keep `listener.dup`, and
     test by binding the port. A queue forked from Puma holds the socket too, so a test may pass by luck.
226. **A `flock` left by closing the file.** A process forked meanwhile has it open, and keeps the lock. `LOCK_UN` in an `ensure`.
227. **A mutex around what a periodic job also does.** The job runs in another process, and takes a change half made for a leftover.
228. **`present?`, `blank?` or `if` on a class or a value of an extension's.** It runs its code, in the voice of whoever is there.
229. **A program found in the terminal's PATH, looked for from the login service.** Its PATH is short, and under WSL2 has no folder of Windows.
230. **An exit code of 0 read as "done".** Read what the program changed.
231. **`Rails.env.local?` as the guard of what a suite must never reach.** Tests start servers in production: a variable they inherit.
232. **An inner `while_preventing_writes(false)`.** It opens the writes a caller had closed. What narrows them passes
     `|| ActiveRecord::Base.current_preventing_writes`.
233. **A hand-kept list of what to clear from `Current`.** It misses the attribute added tomorrow. Clear all of `Current.defaults`, and name
     what stays.
234. **`rescue ReadOnlyError` around code that may queue a job.** Solid Queue wraps it (`EnqueueError`), as a template does. Follow `cause`; the
     queue of the tests hides it.
235. **A failing part that vanishes from a queue or a count.** "Nothing waits" is then false. Say what could not be read.
236. **`include A, B` when the order matters.** B's `included` block runs first. One `include` a line.
237. **A CI job that presses names of pages whose change does not start it.** The rename merges green, and reddens the next PR. Hold the names
     by a static test that runs on every PR.
238. **"Nothing changed" over everything an app keeps.** An idle Brain writes at five-minute marks. Name what is left out, in the log too.
239. **A process looked for by the folder in its command line.** Puma and Solid Queue rename themselves. Compare the pids of before and after.
240. **`CI=true` as the only guard of a script that installs or stops a service.** Some people export it. Ask for what only the job gives.
241. **An open form where only a closed list is sure.** "Any verb after não" read half of his sentences wrong. Name the few words that say it,
     and read the rest as before.
242. **"Não consta" for what was not read.** Nothing told is not nothing found. Say that the question was not understood.
243. **A new reading judged by its own examples.** Run hundreds of ordinary questions on the base and on the head, and defend each one that
     changed.
244. **`Timeout.timeout` around a browser call.** It cuts the driver's connection, and every later call of the test fails with it.
245. **`AbortSignal.timeout` on a `fetch` goes on after the headers, and cuts the body.** A long list on a slow network stopped in the middle and
     looked whole. Limit the silence between pieces, and show a page once all of it is here.
246. **`overflow-wrap: anywhere` lets a flex item shrink to one letter**, and ordinary words break. `break-word` alone lets a long name widen the
     page. Keep `anywhere`, and give the text beside others `flex-basis: auto` or a floor.
247. **A shared rule's `min-width` beats a page's `min-w-40`** when its selector is stronger, with no sign of it.
248. **`innerWidth` grows with what is too wide on a phone's page**, so "right > innerWidth" never fails. Compare with
     `document.documentElement.clientWidth`.
249. **A page frozen by `Page.setWebLifecycleState` stays hidden after `active`.** The next test waits for ever on a click. Open another tab and
     close it.
250. **An assertion's `wait:` is no upper bound.** Selenium holds the call while a page loads. Where the time is the rule, measure it.
251. **A transition of 0.01 ms is still a transition.** axe read a page with the colours it started from. Wait until nothing moves.
252. **An address that changes only after the `#` loads nothing.** A page that reads its hash listens for `hashchange`.
253. **A list of names to keep out of the log has not the param of tomorrow.** Filter by default, and let the declaration say what is a code.
254. **A `git clone` that fails at the checkout leaves a folder that looks like a copy.** Whoever judges by a list checks that the list is
     whole, on the fresh path too.
255. **Rails looks for a handler in an error's causes.** A `rescue_from` of a refusal also catches the fault that wraps one, and hides it.
256. **A static page answered to a Turbo form is drawn as nothing.** Answer a stream that says the refusal on his page.
257. **What one extension declares as a text is a text for all** where names are judged together: say `code: true` where it is a code.
258. **`caches.open(name)` makes the cache when it is not there.** A test that lists the caches while a worker takes the old one away brings it back,
     empty, for good. Wait on `caches.keys()` alone, and open them once it has settled.
259. **A process's number is not the process.** Between the look and the signal the system may give it to another program. Look again just before,
     and match the number and the command.
260. **A program's folder is where its address leads, not what `ps` prints.** A link in `~/.local/bin` hides it: resolve it, and what does not
     resolve is unknown, not somebody else's.
261. **A step that is done does not run again when its job is taken up.** What must hold for a later step (nobody else at work) that step makes
     sure of itself, each time.
262. **A guard whose test has nothing to refuse** (`assert_nil tick` when nothing is due) passes with the guard gone. Make something due first.
263. **`$!` after a shell function in the background is the subshell's number.** The stop missed the server, which kept its port, and the next one
     moved to a port of the owner's. Start the program itself, set every port, and refuse to start while one is taken.
264. **daisyUI's `alert` is a grid of columns**: sentences side by side go in one child.
265. **An undo that calls the row's own method skips what the switch does around it.** Undo by the road the button takes.
266. **A cookie cleared on the redirect makes the next address a stranger's.** Leave a word that says what ended, with no secret in it.
267. **A rule about age reddens the tests that move the clock between the press and the job.** Look for `travel` in the whole test folder.
268. **A test helper that asks this machine what it has** (a program in the `PATH`) passes on the Mac and fails in the CI's container. Hand it, as
     the runner is handed.
269. **A journal closed over what did not go back.** The job ended with a warning and closed the only copy, and the button and the uninstall's guard
     took closed for empty. What closes a record asks what is still only there; what reads it asks what it holds, not whether it is open.
270. **A test title that promises a case its body does not make.** Read the title against the body, clause by clause.
271. **A test helper called `name`, `result` or `time`** replaces Minitest's own method: the worker dies and the run hangs with no `runs,` line.
272. **An evidence step that waits for what was already on the page.** Wait for something only the new state has.
273. **An install cut short is not yet "installed", nor somebody else's.** What asks "is it mine" knows its own half-done states.
274. **The name `brain` with a lowercase word after it is a command line to the static rule.** Say it in quotation marks, and run `test/static` when
     the words are written, not at the end.
275. **An address taken from a default.** A Brain with no recorded port says 8790, the owner's. A drill writes `<data>/port` first.
276. **A gate that promises a change to a thing first looks whether the thing is there.** "The icon takes the name" was said, and answered as done, to
     somebody with no icon.
277. **A recursive delete is many moves.** Killed in the middle, it leaves something with no mark, that nobody knows as ours. Rename it to a hidden name,
     then delete; and a test that cuts a job cuts at `unlink` and `rmdir` too.
278. **PowerShell with `-Command -` reads its input as if typed**: a block of several lines runs only once an empty line follows it.
279. **A permission that ended is ended in every saved copy of it.** The import ended his yes to the LLM's cost in the table, and a state file wrote the
     old row back. Ask of each copy that is restored what it brings back to life.
280. **A state change that must not undo another process's has its condition in the `UPDATE`**, never a read followed by `update!`.
281. **"No fault of X stops this" is about each question asked of X**, the ones of the gate and of the page too, and a class that does not load is a
     `ScriptError`, not a `StandardError`.
282. **A test that stands on another system reads everything inside the stand-in.** A lazy answer (`@names ||= …`) read after `on_a_mac` had ended asked
     the system that runs the tests: green on a Mac, and red on the CI's Linux.
283. **Many writes outside one transaction stop every thread.** The `sqlite3` gem holds the whole process while SQLite waits for the disk, and each
     statement on its own is a flush: 400 rows took 9 s on a Mac that flushes for good, with the server hardly moving, and 0.08 s in one transaction.
284. **What a page read once is what it goes on judging.** `state` was read before a job's file came, `unsettled?` read the file again, and the page then
     asked `nil` for a date.
285. **A measured time has a floor, and no ceiling.** `in 5\d{3} ms` was red in the CI at exactly 6000 ms, for a request held 5.5 s on purpose. Ask only
     that it took as long as it was held for.
286. **An interpolated locale value vouches for anything.** `%{value} GB`, made a pattern, matches almost any text, so a check of quoted words passes on an
     invented one. A pattern counts only with several letters of its own.
287. **A picture in a new folder stops at the data gate.** `script/data-gate` takes images in the folders it names and no others: settle the folder
     before making the pictures.
288. **A count kept in the process is shared by every test of it.** One test's calls had the next refused. What a test process keeps between
     requests is cleared in the global `setup`.
289. **A guard in a controller comes too late for a body's size.** Rails parses JSON before the first callback, and Puma writes a body to the disk
     before Rails is called. A limit on size goes in the middleware or the server, with a probe that brings no token.
290. **"The lock is free" is not "it was cut".** A row read before the lock is asked about may be old: ask the lock, then read the row again, past
     the query cache.
291. **A cap in bytes over limits in characters.** A guard refused at 4 MiB what two commands declare: 5,000,000 characters are 10 MB of "ç". Work
     the cap out from what is declared, at 12 bytes a character, and send the longest text through each door.
292. **A fake breaks where the real thing breaks.** The broken provider raised from `respond_to?`, and a missing library is met inside the call.
     Break it at the call, once for each way a real one does; one that is "off" still answers what the real one answers when off.
293. **`rescue StandardError` misses a missing library.** `LoadError` and `NotImplementedError` are `ScriptError`. At the door to code that is not
     Brain's, rescue both, report, and raise the one error the contract names.
294. **A stand-in that ignores its arguments proves none of them.** A fake `gh` took a key for any repository, and a fake `docker` lost `--all` and
     `--no-trunc` with every test green. It refuses what it does not know, and every target but the real one.
295. **A stand-in shows what somebody imagined, never what is there.** The mirror kept a draft with an old pull request's evidence, which the
     signing command would have taken for a release. Before a one-time command goes to the owner, read the real place it will ask.
296. **An artifact unpacked over a checkout replaces the code the next step runs.** Download into a folder of its own, one the repository lacks.
297. **"Was it released?" asked of finished releases alone.** A publish that stopped half-way leaves a draft and a tag. Ask for each trace of a
     half-done run, and let the refusal say how to clear it.
298. **A file whose arrival changes a rule.** Tests served unsigned releases and passed while the tree had no public key. Run the suite with the
     file and without it.
299. **Strict base64 and a final newline.** `unpack1("m0")` raises on it. Run a workflow's own `run` text in a test: reading the YAML shows nothing.
300. **A form's HTML answer is a redirect, a 201 or a 4xx/5xx.** Turbo draws nothing of a plain 200, and only a browser test sees it.
301. **"Stays as it is" said of a whole list.** Check the sentence against each item of it, and words written for a screen with a Brain behind it
     ("tente de novo") where there is none.
302. **A last page cannot be live.** A refresh, a reload or the way back asks a server that has moved on.
303. **What refuses later is asked first.** When a second program judges the same request, one method judges for both, before the first step that
     has no way back.
304. **A browser asks for some files with no cookie**, the app's manifest at each page: what counts or refuses strangers leaves them out.
305. **A control found again by its command alone may be another row's.** Held Enter undid eleven entries. Compare all that it sends, and when it
     is not certain, focus something that does nothing.
306. **`Array#join` drops the html-safe mark**, so what was escaped is escaped again (`&amp;` in a tab's name). Use `safe_join`, and an `_html` key
     where a translation holds it.
307. **Every page draws frames of its own.** `turbo:frame-render` says nothing of his press: ask the link or the form where its answer goes. And a
     Turbo preview is drawn first: what acts once on `turbo:render` skips `html[data-turbo-preview]`.
308. **A probe that expects nothing is caught by any mutant.** Run the control first: a probe that compared the sides in the wrong order had its
     mutant "fail" for that.
309. **An outline inside a filled button may be the fill's own colour**: 1:1, seen only by the measure.
310. **`focus()` and Tab do not scroll the same way.** Tab brings the caret's line of a text box into view, not the box: a test that calls
     `focus()` never sees its foot covered.
311. **A width forced on a mobile driver does not survive a visit.** Force it after the page has loaded.
312. **Git works in the background after a commit.** Its lock came and went under a test that was copying the folder. The test process turns
     `maintenance.auto` and `gc.auto` off; a program that reads a repository it wrote does too.
313. **A path two installs share proves nothing of whose it is, and neither does a secret that a copy has too.** Desconectar took another Brain's
     connection away twice over: every Brain names the same token file, and a restored one knows the original's token. Ask for something only
     one install can have, here its data folder, and test with a copy made by the real restore.
314. **A made-up secret in a fixture hides whose it is.** With `brain3_x` as the token, no test told his connection from a stranger's. Issue a
     real one.
315. **A new refusal in a method that is also an inverse.** The page worded it, and the undo answered an error page. Follow each new raise to
     every `undo:` that calls the method.
316. **A fallback key can undo a rule made for the first one.** A gate's `a` was chosen so that no opener shares its key; ⌘↵, which took its
     place, sends the very forms that open gates, and two quick presses merged two people unread. When a key is swapped, check again the rules
     that chose the old one.
317. **A click on a title does not always say where Tab starts.** A test that walks with Tab focuses a real control first, and presses Tab a
     known number of times.
318. **AltGr says it is Ctrl and Alt.** A guard that lets every key with Ctrl through lets through the signs many layouts write with AltGr. Ask
     `getModifierState("AltGraph")`.
319. **Text that arrives as bytes is read as UTF-8 by the first regular expression, which raises.** `strip`, `tr`, `split`, `blank?` and
     `unicode_normalize` all do. A form's fields are refused before Brain's code; MCP, a file and a header are not. Scrub first, or read
     bytes (`.b`) and say so.
320. **A pattern that waits for an end hides everything when the end never comes.** `ESC ]` with no BEL took the rest of a text. What is
     removed for the reader's safety stops at the line, and a test puts words after it.
321. **`match.begin` and `text[n]` count characters from the start in a text with accents.** In a loop the time grows with the square, and
     an ASCII example never shows it. Split or scan, and time it with "é" in the text.
322. **A number from a file has any size.** `"9" * 400` is an infinite Float whose `to_i` raises, and a code of nineteen digits leaves its
     sequence with no next number. Bound it at the reader, not at the column.
323. **Looking for something in a folded copy alone.** Folding made a harmless letter into a bracket and hid the tag around it. Look in the
     text as it is and in the copy.
324. **A property about safety judged by the code's own pattern.** "Nothing in the result matches `TAG`" is true of all that `TAG` misses, and
     20,000 inputs said so. Judge by another parser or a plain reading written in the test, and see it fall on the code as it was.
325. **An id that only looks like a code.** `p5511999998888` is a person, and moved the projects' numbering. Ask the record's kind before
     reading its id as a code.
326. **A page's key acts on the selection, and the focus may be on another item.** A box ticked with the mouse, a Tab, a click: the key then
     judged a pair he was not at. A control of one item, or beside a list, names its item (`hotkey_about`), and is quiet when the key
     comes from inside another one. Making a field "not typing" wakes all of them.
327. **A list that takes Space or ↵ for its item takes them from the buttons inside the item too.**
328. **A control that unfolds a box to write in gives it the focus.** Until then what he types are the page's keys: the first letter of an
     answer chose another one.
329. **What a controller rewrites in `connect` is undone by a morph that keeps the element.** Write it again on `turbo:morph-element`.
330. **Stimulus has no default event for `<summary>`.** An action without `click->` never runs there, and nothing says so.
331. **The page a Desfazer goes back to may be the page of the record it took away.**
332. **A system test that changes the page right after a visit may change Turbo's preview**, which the answer replaces. Wait with
     `assert_page_settled` first.
333. **A label that stands inside other sentences.** "vetores (embeddings)" read well in a table and badly in "Sai para…". Before a label
     changes, find the texts that interpolate it and render each with every value it takes.
334. **A ruling's code in a text the owner reads tells him nothing.** It goes in a comment or the commit; a static test refuses it in a locale.
335. **A locale value served as data.** `timeline.kinds` is a badge on a page and the `kind` of MCP answers compared with Brain 2. Before a
     display word changes, look for who serves it. Without the Brain 2 checkout those tests skip, and the run is green.
336. **A budget of queries checked on data with few of the thing that repeats.** Início's 90 held in the suite and was 1,521 with many
     projects. Compare the count at N and at 3N of everything, the rows of the opened record too.
337. **`last&.first == value` is true when nothing is kept yet and the value is nil**: an empty table answered nil from an empty memo. Ask
     `last && last.first == value`.
338. **An index SQLite does not take.** With no statistics a factor common to both sides of an OR, or a second index that also fits, wins.
     Read the plan of the query as the app asks it, status and all, in a test.
339. **A number that every page shows is paid by every page.** Look at the layout's queries first.
340. **An answer kept in the process makes query counts depend on the order of the tests.** A memo on a class outlives the test's
     transaction. Clear it where the count starts, and run the counting tests once warm and once cold before the PR.
341. **An entry that every installation writes the same way does not say whose it is.** Every Brain 3 names the same token file in an agent's
     configuration. Before one is renamed or removed, ask the mark this Brain left, not the entry.
342. **A longer label measured only at the sizes of the evidence.** At 1440 and 390 px it was fine, and at 1280 and 1024 it pushed the next
     number out of sight. A changed label in a narrow column is measured at the widths between, with wide letters too.
343. **An interpolated value vouches for anything in a check of texts.** "%{name}" matches every sentence: ask for some letters of its own.
344. **What a page no longer offers, its refusals may still ask for.** The step hid "Instalar", and Continuar went on saying "Instale". Press
     every control of a state after changing what it shows.
345. **One key that signs two kinds of text.** The release key signs the list of checksums, which a job with a third party's action writes, and
     the papers that pass trust on: whoever took that job over could have had a paper to a key of their own signed. A signer checks that what
     it is given is the kind it signs, and each kind says what it is in its first line.
346. **A walk that answers instead of raising.** With no papers it ends at the key held, with no error, and "it did not raise" was taken for "it
     arrived". Compare where it arrived with where it should.
347. **A list that a tool cuts short.** `gh release list` shows 30: many drafts push the public one off, and "was it released?" answers no. Say
     `--limit`, and let the stand-in in the tests cut it as the tool does.
348. **A numbered name taken for what it held last time.** After a key was lost the count began again, and the stolen key's item had the next
     number. What a thing is comes from its content (the signed paper), not from its number.
349. **A test that watches a call the whole process makes.** Some thirty tests watch `File.rename` or make it fail, and the logger renames too, when
     the test log reaches its 100 MB: one of them went red in CI, in a change that did not touch it. The log is not rotated under tests
     any more; a watch still looks at the path it is given before it judges the call.
350. **The mode does not say that a file can be replaced.** One locked in the Finder has 0644 and refuses the rename, and so may an access list or
     the folder. Before the step that is dear to take back, try the very same rename on a second name of the same file.
351. **One digest over two files.** It cannot say which of them changed, and on a machine where only one counts the page tells of a change that
     does not reach him. Publish one for each, and compare the one that counts.
352. **A default that is the owner's own port.** A program under test with no port recorded fell back to 8790, the installed Brain's, and asked it
     `/up`. A test that starts a program writes its port down first, and refuses to start it without one.
353. **A look for every field, and a page with a `<style>` of its own.** The rule in `brain.css` gave each field a stronger edge, and the page where
     a phone comes in (`layouts/phone`), which loads no stylesheet, kept the faintest one of all. The route sweep leaves it out, so all was green.
     A change to how every field, button or outline looks visits those layouts by hand, and measures them in their own test.
354. **A limit raised in a config file, with its real test under another area's name.** Puma's cap on a body is proven in `phone_port_test.rb`, which
     the lane that raised it for Documentos did not run. Before changing a limit, search the tests for its value in every spelling
     (`1.gigabyte`, `1024 * 1024 * 1024`, `1 GB`), not for the setting's name alone.
355. **A step that was only ever tried with something there already.** `git fetch` of `refs/tags/v*` ends with 1 when no tag matches, so the signing of
     the first release stopped on its own trial, and the test had always made a tag first. Give each step of a release its first time too:
     no version, no key, no file; and keep "there is none" apart from "it did not answer".
356. **Two pieces that meet for the first time on the day.** `script/release` made an annotated tag, and the deployer refuses those, as nobody reads
     their message for the owner's data. Each had its tests, and the first release stopped between them. When one program hands something to
     another of the platform, read what the other one takes, and test the shape it asks for, not only that yours was called.
357. **"Not found" taken from a command that failed.** `gh release view … || true` read an answer that did not come as "there is no release", and
     `gh` itself says "release not found" of some 5xx. With a write after it, a version already out could be written over. Before a step that
     writes, ask for the list and look in it, and let a list that fails stop the step (355 again, one step further on).
358. **A hover the tests cannot see.** The Chromium of CI's container says it has no mouse, so no `@media (hover: hover)` rule applied there, and a
     test of a card under the mouse failed twice while it was blamed on its transition. When a test fails only in CI, ask that browser what it answers
     before blaming the timing. The harness declares a mouse now.
359. **A date in a test that reads the machine's clock.** `cost_meter_test` expected "dezembro de 2026" and went red at midnight, for every pull
     request. A test that names a day travels to it.
360. **A new rule met by a test nobody changed.** A decision may no longer be of a day to come, and `counts_test`, which made one, was in no list of
     files to run. Before pushing a new refusal, search the tests for who does what it refuses; and for a new file, the tests that list the files of
     its folder.
361. **A permission asked of the command alone.** The act is also carried by an undo, an accepted proposal, a batch, a fact nested in another call, a
     job taken up again, an extension that brings its door back. Ask where the act is carried, and sweep each command's example for acts that another
     permission answers for.
362. **"Needs no yes" taken from a declaration that is missing.** It fails open, and so does what a stranger's extension says of itself. What is not
     declared asks.
363. **A relay's words dropped and its provenance kept.** The record then says the owner declared what nobody heard him say. The two go together.
364. **A control for a whole group that acts on what is there when it is pressed.** Send what the page showed, and act on that alone.
365. **A wall made of regular expressions over SQL.** It has to agree with SQLite on every quote, and it did not: `'credentials'` is a table where one
     goes, and there are ways round a table (`sqlite_dbpage`, pragmas). What a statement may read is asked of the database, by its authorizer, from a
     list of what may be read.
366. **A refusal that asks for what no param can carry.** "Repita com…" named a param that the command never declared. For each such sentence, make
     the second call in a test. And one worded for an agent reaches the owner's form with a param's name in it: say it in his words there. Inside an
     extension's command `Current.owner_himself?` is false; who called is in `Brain::Extensions.command_caller`.
367. **A list an agent sends of what it judged.** It may name what nobody asked about, to get past the question. Keep only what the question was
     about.
368. **A press faster than the page.** A link that toggles, written from the page on screen, loses the press made before the next is drawn. Start from
     the address on its way, let the focus follow him, and test two presses with the answers held.
369. **A live refresh that drops a request under way.** The morph takes a Turbo frame's `src` away, and with it what the frame was loading. Keep what
     was asked and its kind of step, and ask again after `turbo:load`. A live region that the server draws empty is also read out at every refresh:
     leave it out of the morph.
370. **A new key that leaves the page.** Esc became "leave" on pages that show a token once and hold half-typed words. List what those pages hold that
     is not saved before the key is added.
371. **An address of our own origin whose path names another host.** `/.//padaria.example` passes a check of the origin, and what is kept of it is
     `//padaria.example`. Check what is kept.
372. **A way to stop that waits for what it stops.** "Voltar" was refused while a sync was sending, and canceling the sync stopped nothing. What only
     ends a sending is never refused for the sending. Test it with the press in the middle of a batch, and count what arrives after.
373. **A consent written from the feature's words and not from its callers.** The page named the questions; the recall hook sent every prompt he
     typed. List each caller of the call that leaves, hooks and page loads among them, and tie the sentence to them with a test.
374. **Another server's words kept as they came.** The detail of an error may carry his key back into a table. Of a server nobody vouches for keep the
     number, and Brain's own words. And `Net::HTTP.start` takes the environment's proxy by default, which reads all of a plain `http` call.
375. **A status line that reads the settings.** It says what he chose, not what is so: the sidebar said "memória ligada" with the server down, and
     Visão geral contradicted Saúde on one page. Read what was last seen, say when nobody saw (a missing, old or leftover note is nobody having
     looked), and answer every page from one model.
376. **One wait over two answers.** The act and then its page took 12 s together under one ceiling of 10. Wait for each by its own event.
377. **A hole closed for one purpose and open for its siblings.** List every purpose that carries the same kind of secret, and judge who is acting,
     never the name that is passed.
378. **A sentence under a table that is not so of every kind of row in it.** "O Brain fez a chamada" was false of a door's row, which his agent
     carried. List the kinds, and try the sentence on each.
