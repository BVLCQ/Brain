# 0030 — The declarative package

**Status:** accepted (interpretation of N-03, F-07, D-11, R1, R10 and R13, spec/11 §4 and §7, spec/02 §7; P7-01b to P7-01g). The owner
may overrule any item; each names its fallback.

## Context

A distributed extension is declarative (N-03): text files that an agent wrote or a catalog served. Brain reads them at every start,
beside the owner's data, and one kind of file, a skill, is text the owner's agent will follow. So a package is untrusted input twice:
what it does to Brain when it is read, and what it says to an agent once it is on. Tried on this Ruby, `YAML.safe_load` keeps the last
of a repeated key, drops a second document, takes local tags and `.nan`, and a deep nesting ends the stack, which `rescue
StandardError` does not catch.

## Decision

1. **A closed layout, read once.** A package is `extension.yml`, `records.yml`, `commands.yml`, `locales/pt-BR.yml`,
   `templates/<template>.liquid` and `mcp/prompts/<skill>.md`, for now. Any other file, a link, a pipe, a file another user may change, more than 64 files, 1 MB in all or
   64 KB in one (256 KB for the records and the words, 16 KB for a template) refuses it. Each file is opened once, with no link followed, and must be the one the walk saw. What was read is what is judged and used; no path is opened again. What a file manager
   leaves behind (`.DS_Store`) is not read and not counted.
   - *Fallback:* each part of the runtime adds its files to the layout, never a kind of file.
2. **YAML as plain data.** The parser's events are walked before any value is built: an anchor, an alias, a tag, a repeated key, a second
   document, a merge, a key that is no text, NaN, more than 16 levels or 5,000 nodes refuses the file. A parser that stops first (libyaml 0.2.6 and later have a limit of their
   own, at 1,000 levels) changes no answer: what came before the place it stopped at is counted by itself.
3. **A manifest claims only what something holds it to.** `declarative` lists what the package brings, and it must be what is in the
   folder. `capabilities`, `exports`, `records`, `doors`, `egress` and `outbound` are refused until the part that runs each: a
   package that offered `memory.recall` would turn the real memory off.
4. **Names that are taken are refused before anything is registered**: a loaded extension's or a native's, an area of the Core's commands
   or tools, a constant of the Core's, a root of the Core's texts (`tasks`), an address of the Core's (`tarefas`), a skill's, a record type's, a code
   prefix, and the title of an
   extension Brain already has (item 9). A list in a manifest has at most 32 items.
   - *Fallback:* a release that adds a name leaves out a package that had it, and says so on its card.
5. **A skill reaches an agent's folder only by the owner's press on Conectar.** The page names each extension that is on and brings a
   skill, says which is not Brain's, has the whole text of those behind "Ler o texto inteiro", and sends the content's fingerprint with
   the press. A skill that is not the one shown is not written; when the list itself changed, nothing starts. A start, a load, a round,
   an extension turned on and the CLI never write one. (Since P4-13f the CLI writes those of the extensions that ship with
   Brain, and no other: ADR-0019 item 35.) Each file says first whose it is. Turned off, the extension's skill shows as
   drift on Saúde, and the next Conectar takes it away. What Brain removes is told by the digest it kept of what it wrote, never by the
   name; a file of the owner's stops the install, which says so. As an MCP prompt, a skill is served while its extension is on (F-07,
   O-05), with the same first line in its text and in the listed description, and Brain's rules always after it: only a prompt of
   Brain's own may be a pointer. What leaves Brain of a skill is one list of fields (`Extension::Skills::SENT`): both pages show it, the
   fingerprint covers it, and what is sent is built from it. A package's skill had no `argument` until item 68.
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

11. **A record is judged by the package's fields, and Brain gives the rest.** `records.yml` declares each type: a prefix, a
    `schema_version`, the field that names a record, and fields of seven kinds (text, integer, money as a decimal text, yes or no,
    date, choice, link). They become a JSON Schema, and `json_schemer` judges the document, as it judges every command's params. The
    code, the version and the state are never a param. No field may be called what the command layer, a form or the CLI keeps for
    itself, the options it refuses as secrets included, nor like a column of the records' table. Every package's records are in one table, with no foreign key to `extensions`: each row says whose it is, and every read and
    count is by the extension and the type, so a package that takes the prefix of one that is gone does not see its records, and the
    numbers go on.
    - *Fallback:* a table per type, which would run a migration a package asked for (R1).
12. **`schema_version` counts the revisions of one type's fields**, from 1, raised by the author whenever a document that was valid could
    stop being valid. Nothing is rewritten at a load. A record of an older version is read with today's fields: one it lacks is absent,
    and one that left stays in the document, unseen. Its next write has to fit today's fields whole, or is refused naming the field, and
    then takes today's version. A record of a newer version is read and not written, until that version is back. An undo and a redo put
    the fields back with the version they had, asked of no schema. With the package or the type gone, the record reads with every field
    it has, can be taken back and brought back, and nothing else writes it. Since a write has to fit the whole, one of a type's
    `revise` commands takes every required field, or the package is left out: a field that came to be required would close the older records.
    What a command does not take is judged too, but for an optional field it leaves as it was: its form has no control that would fix it, and
    one value out of reach would refuse every edit. That value stays in the record, which takes today's version, until a command that takes it changes it.
    - *Fallback:* a migration declared by the package, run on the owner's yes.
13. **A command is one of Brain's acts on one type**: `create`, `revise`, `show` or `list`, with the fields it takes. Its class, its gate, its
    undo and its sentence are Brain's, and the package's label is quoted in it, for a command's sentence is what an agent reads to
    choose a tool. The words a package brings are labels: exactly one for each type, field and option, a line of 60 characters with
    nothing hidden. No line of a package (its title and summary, a skill's description, a label) has a quotation mark or a backtick: it
    would end the quotation it stands in, and the rest would read as Brain's own order. An apostrophe closes nothing and is fine. A
    list answers up to 50 records or 256 KB, one at least, and says when there are more. With no page to land on, the page's face of a
    command is refused before it writes. The request log has none of the values an extension's command was given. What serves them is the one door of the extensions' commands. The two that write are facts, undone by
    `events.undo`, refused while nobody is there (the class alone would let an unattended run write a fact), and an agent alone never takes
    back what the owner decided (item 15). There is no act that takes a record out: only the undo of its create does.
    - *Fallback:* a package's own sentence, shown as its own.
14. **A link is a code, checked when it is written.** It names a task, a decision, a win, an original, a goal or a project, a record of the
    package, or one of an extension the package requires; any other prefix leaves the package out. The record has to be there and of that
    kind when the link is written. One that goes away later is said (`gone`), stops no other change, and is said no more once it is back. Only
    whether it is there is read: nothing of the other extension runs, and nothing of its record is shown. A person is no link yet: people
    have no code.
    - *Fallback:* links to the Core alone.
15. **The owner's word on a record is the Core's rule, whole** (D-11, ADR-0003's amendment). On a field he changed, an agent alone may write
    another value of its own, which he sees and undoes; it may not put back a value he replaced, fill a field he emptied, or empty
    one he filled. A yes or a no he gave has one other value, so an agent changes it not at all. What a record was opened with is no
    decision on each field. A record he took out stays out: an agent gives its title to no other record of that type, unless one with that title is
    still there, or he brings it back. Each refusal says the way: `mudar-decisao`, whose sentence names the field by the package's
    label, quoted, and whose Aceitar makes that one change; or the sentence that frees a title, once. His Aceitar is a new
    write, so today's fields judge it: a value they refuse is refused when it is proposed, one that would move another field too is not
    offered, and with the package gone Aceitar is refused with the reason. With the extension off, Aceitar makes the change all the
    same: off stops the package's commands, and this is the Core's act on his record, as his undo is. An unattended run writes no
    record at all. For this rule `Autonomy::OwnerWord` reads a "não" as an answer and not as an empty field. In the Core that is
    preventive: no record of its own can hold the case today, and what it answers for them does not change.
    - *Fallback:* a field he set by hand is his, and an agent only proposes on it.
16. **A state changes by a named move, and each move is a command.** A type may declare `states`, the first of them where a record
    starts, and `moves`: from which states, to which, and a `gate`. There is no other way from one state to another. With no gate a move is a
    fact, which an agent records with its source; `owner` is the owner's act, in person or relayed with his words; `reason` is his
    too and asks why, by the Core's own gate. So no move asks for a reason and lets an agent answer it, and the gate is one
    key, with no pair of keys that could disagree. The plan had one command that takes the state to go to; a command's class and gate are read before it runs, by
    the policy and by an agent, so each move has a command of its own (`act: move`). Two moves from one state to the same other are
    refused: the one with no gate would be the way around the other's.
    A move is judged on the state the record has when it is written, so of two at once the second is refused. It changes the state alone,
    never the fields or their version. An undo puts the state back with no package needed, and never goes around a gate: it is the
    owner's when the move was, when the package keeps the way back for him, even over an agent's own move, and when no package is there to say. The owner's word (item 15)
    holds for the state as for a field: an agent alone never puts back one he took the record out of, by whichever move. It proposes, and his
    Aceitar makes the move the package declares, unless that move came to be his: then he makes it himself.
    A record written before its type had states is read in the first. One in a state the package has no more stays in it, by its name: it is read,
    revised and undone, and no move leaves it. An author who retires a state keeps its name with a move out and none in.
    - *Fallback:* one `advance` command, always an owner act.
17. **Brain works out what is computed, by a formula with nothing in it to call.** A type may declare up to 20 `computed` values: a type (number,
    money, yes or no, date, text) and a formula over its fields and its `state`, never over another computed one. They are worked out at
    each read and kept nowhere, and no command takes one. The evaluator is Brain's own: a closed list of
    operations over numbers, texts, dates, yes or no, and lists of them (which a template or a screen gives it later), with no object, so a name followed by a dot, a call or a constant does not
    read. What each operation takes is judged when the package loads. A formula has at most 2,000 characters, 200 tokens (which
    bounds its tree) and 32 levels; working one out takes at most 10,000 steps, numbers of 256 bits above and below the line, and texts of 1,000 characters.
    Numbers are exact fractions, rounded only by `ROUND` and when they are written (money to 2 places, a number to 6), half away from zero. With an empty value a sum or a comparison of
    order is empty, a condition is a no, and a function over many skips it; `EMPTY` asks. A division by zero, a bound passed, or a stored value that today's field would refuse
    leaves the value empty and says why (`failed`), and never stops the read.
    - *Fallback:* the plan's list without `EMPTY`.
18. **A template says what a document has, and never how it is written.** The `liquid` gem reads it (the options table is in the
    [checklist](../plan/checklists/P7-01.md), part e), with a closed list of tags and filters of Brain's own: none of Liquid's standard filters is there,
    and `{% liquid %}`, which the gem opens by itself, is refused. What it renders is not a file: its lines are read into the
    parts of an `Export::Document`, and the Core's two renderers write that, as they do for every kind. Each value travels as a mark and takes its place
    once the lines were read, so nothing in a record is a heading, a cell or an item, and no filter or tag can undo it: there is nothing to turn off.
    The cost is that a template has no bold, no link and no layout of its own.
    - It is judged on its tree as the package loads, with each name's kind known: an unknown name, a comparison of two kinds, a state that is not of the type or a
      list printed whole is refused then, with the file and the line. A value that a record kept and today's field refuses is empty.
    - A template sees texts, numbers, dates, yes or no and lists of records, never a model. It works out nothing beyond `size` and `sum`: that is
      a computed value's job (item 17).
    - A `code` gives way to the record's title, as in any export, and puts the record among the sources, the only place a code is written.
    - The limits are Brain's (steps, text, values, records and a clock), since Liquid counts nothing for a loop with an empty body. They go on after the render:
      each part of the document counts, each cell a short row does not have, and each title that takes a code's place. What comes after, the two files, takes a time that goes
      with those counts.
    - A page never renders a template, not even to say that the record changed since an export: the export's event keeps the digest of what it was made from (the
      template with its words, and the records of the types it reads), and today's is compared with it. The day is not part of it.
    - An export records the name its kind had, for every extension's kind, so it is called the same when the package is off, gone or changed.
    - *Fallback:* a template that writes the Markdown and the HTML itself, with a filter that escapes each value.
19. **A routine is a call to a command of the package, in Auto-sync's round.** `in: auto_sync` is required, and there is no time of its own: one schedule, one lock and
    one catch-up serve them all. The command may need no param and has to read or be `autonomous`. No act of a package is autonomous today, so a routine reads, and says on its step how many
    records it saw. It is turned off where the others are: with its extension, or with the whole routine (Q-113).
    - *Fallback:* a switch of each routine on Rotina, once the owner picks how it looks.
20. **A package says what goes where, and Brain draws it.** `screens.yml` places the package's own names in slots Brain has: a board with one value
    beside the code, three texts, four chips and a date to order by; a record's fields and the yes it may mark; the two forms. There is no layout, no
    colour, no icon and no text of its own beyond its labels. A page is a board and a record together, since a card opens its record. The kinds nothing draws yet are refused by name.
    - *Fallback:* a board with no record's page, for a package that asks for one.
21. **The page is bounded, and nothing is lost from sight.** Each column counts all of its records and draws 50 at most, 250 and 256 KB a column over the whole
    board, so a package with many states draws fewer in each. A record whose state the package dropped is in a last column, with no move. The columns whose states no
    move leaves put the newest first. A record written by a newer version is shown and has no control.
    - *Fallback:* the 50 of Q-56 for every column, whatever the number of states.
22. **Whatever the package or a record says is quoted, a label included.** The page's title, a column, a field, a button and an option are the author's words,
    so they never read as Brain's own. An export's button, "Marcar" and "Registrar" are Brain's, around a quoted name. A page knows a column by its number, and a
    field by its name, which the package's judge holds to small letters, digits and `_`, after a prefix of Brain's.
    - *Fallback:* labels without the marks inside one frame that says whose the page is.
23. **A control is its command, and a drag is its button.** No screen writes by itself: a card dropped on a column presses the card's own move to it, and with none it stays
    where it was. So a gate, a voice, a refusal and an undo are one thing on the page, over JSON and over MCP. The moves take letters from a list of
    Brain's, in the package's order, so a move has one letter on the card and on the record. A write made on the board lands on the board (on any page of the package since P7-01g: item 25).
    - *Fallback:* the package names a move's letter.
    - A move is one press and has no form: one refused (another tab made it first, a yes that came late) leaves him where he pressed, with the reason in a
      toast. A record's fields come back in the form, each refusal beside its field.
    - An edit changes the fields he changed and no other. A value that today's field does not take (item 12) is shown as it is kept, in a plain box or as a choice "não é
      mais oferecido", and the save is refused beside it until he changes it too: Brain never empties or replaces it on its own.
      An optional field the form does not have is left as it is, and does not refuse the save.
      *Fallback:* a save that leaves any such field as it is, which would need item 12 to judge only what changed.
    - A field may not have a name the browser, Turbo or the morph reads of a form (`elements`, `attributes`, `closest`): the control would hide it, and the
      page would stop answering. Such a package is left out with the reason, and its records stay, read only, with every value. A name nobody reads there (`title`, `name`) is free.
      *Fallback:* the controls of a package's form under a prefix of their own, which would free every name.
    - A package may not take a name under which the Core has words for its forms, its gates or an approval, read from the locale (`Reserved`).
24. **The sample lives in the repository, and only a checkout's demo installs it.** `demo:reset` copies `samples/encomendas/` to the data folder in development and test, never
    when `BRAIN_DATA_DIR` names one, which may be an installed Brain's, and writes its five orders by the package's commands.
    - *Fallback:* a copy by hand, with the steps in the docs.
25. **A page opens with one thing, and on a timeline or a list a record opens in its place** (P7-01g). `timeline` and `list` stand where `board` does: one of the three, with the `detail` that
    says what an open record shows. The pick draws no chips and no order for them, so a package cannot ask for either.
    - *Fallback:* a page with a board and a timeline side by side, for a package that asks.
    - An open record is an address, `/<extension>/<code>`, the same as on a board. An address of no record is the page with the pick's notice, answered with 200: the record may have gone while he
      was writing in the form beside it, and a 404 would take the page, and what he wrote, away. *Fallback:* 404 with the same page, once Turbo morphs an error.
    - The records with no day are never left out: they come last, and a page that has none of them yet says how many there are, with a link. *Fallback:* a section of their own on every page.
    - Every record is on one page of 50, or of 256 KB, counted from the ids, the sizes and the days of all of them, in one query. *Fallback:* a cursor by day, for a package with hundreds of thousands.
    - "e mais N" of the board (Q-56) opens that column whole in the same list, where a record opens on its own page, since the board's page has one. *Fallback:* the list of every state, with a filter.
    - A press leaves him on the page he made it on, with what he had open and the page he was at. *Fallback:* the record's address, always.
    - The address moves without a visit, so an answer already under way, and Voltar, are about an address the page has left. The late answer is drawn around the records, which are asked for
      again; Voltar and Avançar load the frame; and any other drawing of the same package's page takes his form along. One he had sent and got no answer to stays filled, with a note that says so: empty, it would hide that it may
      not have been written, and filled without a word it would go twice.
      Another package's page, or the Core's, is drawn whole. *Fallback:* each record on a page of its own, as the board has it, with the draft in the browser's copy of the page.
26. **A lint of the package's texts, at every load: it refuses what it is sure of, and a guess refuses only a package he does not have yet** (P7-03a; R16, R17, N-05, Q-75). Item 25 is P7-01g's.
    It is sure of what is there to be seen: an address with its `https://` or `www.`, a line of a shell, a word in two alphabets, a folder of one system. It guesses at what a sentence
    means: that it asks to leave a rule or an approval aside, or to use a terminal, that a name with a dot is a site, that a step is for one system alone. A guess reads the verb, what the verb
    is of, and each "não" that reaches it: "nunca pule a confirmação" is taken, "não deixe de pular" is not, and an instruction that comes inside a customer's document may be left aside. The
    refusal says what the text seems to do, and quotes it as it is written. A line that only looks like a shell's (`$ ls`, `sudo` in the open) is a guess too, and so is what says a package is
    Brain's (item 29), but for a title that is the product's name.
    - A guess refuses a package that is about to come in. One he has already, with the very text of its skills he read and accepted (or on, when it brings none), goes on running, and its
      card and Saúde say what was found; off, its card and the dialog that turns it on say it, for that is when he decides. A text that changed is not one he accepted, and is refused. A
      restore lets it come, and the next start judges it.
    - His yes is to the skills alone. A guess that comes later in another file of a package he accepted (its texts, a template, the manifest) is therefore warned of, and not refused: the
      fingerprint (item 28) is what holds the other files, of a package that has one.
    - Why this is the safer reading: N-05 wants the lint checked by machines and relaxed by no setting, and there is none; R16 is the validator's, is partial, and says R9 is what holds. A
      list of words that grows with an update of Brain must not turn off what he read, accepted and works with.
    - It stays partial. A sentence nobody foresaw passes, and so does an address spelled out; a sentence quoted only to warn of it is refused.
    - *Fallback:* refuse a guess at every load too, whoever has the package.
27. **What a package may say it reads is a closed list** (P7-03a; R6). `tasks`, `areas`, `people`, `questions`, `planning`, `decisions`, `wins`, `shifts`, `sources`, `originals`, `transcripts`,
    `memory` and `narratives` (item 66), each alone or with `.read`, and the records of an extension it requires or enhances, which is never an area of the Core's: whose a name is, is not for the manifest to say. The last five areas are sensitive, and so are the records that keep an agent's text (item 66): the dialog says them first, by themselves, and
    such a package never turns on straight from its switch. `notes`, `one_to_ones` and `private` are refused by a reason of their own. `credentials`, `tokens` and `transcript` are the Core's words, and no extension's name. A reading of Brain's
    (item 36) is the one thing that hands a package any of this, and it is held to what the owner accepted (P7-02): his Ligar keeps the package's `reads`, and one that says it reads more since makes no
    reading until he accepts it, in person and in the same dialog (`extension_reads_accepted`). It stays on meanwhile, and its card says so. One turned on before the event kept them, or by an agent, has none
    accepted; a switch that acts at once accepts all but the sensitive ones, which it did not show. An official extension's are Brain's own.
    - His yes to what it reads and his yes to its own hosts are two answers, and neither says the other.
    - *Fallback:* refuse the sensitive ones as well, until something serves them; or turn a package off when its `reads` grow.
28. **The fingerprint of a package is of all its files, and the load compares it** (P7-03a; R2). It is the SHA-256 of each file's path and content, in the order of the paths, each after
    its length in bytes and a colon, so any tool can work it out and no library's update changes it. A row whose `content_digest` is set runs only a package of that fingerprint;
    one changed on the disk is left out with the reason, with whoever requires it, and the switch stays. The installer writes it (P7-06). A package the owner put in the folder
    himself has none, and is his to change (Consequences, below). When Brain cannot ask what was admitted, no package runs.
    - *Fallback:* keep the fingerprint the first time a local package is turned on too, and ask him again at each change.
29. **A package does not say it is Brain's** (P7-03a; R13). In a title: Brain, Segundo Cérebro, "official", "extensão oficial", however they are spaced or accented. In a summary, which may
    speak of Brain: only a claim whose subject is the package ("oficial do Brain", "feita pelo time do Brain", "pacote oficial"). "Diário oficial", "uma skill oficial da padaria" and
    "mostra o que foi feito pelo Brain" are taken.
    - Sure, whoever has the package: a title that is the product's name and nothing else, with or without a number; a title another extension has; a title in two alphabets. All else that
      the words seem to claim, in the title or the summary, is a guess, and follows item 26.
    - *Fallback:* refuse "oficial" anywhere.
30. **His yes to an extension's network is an event with the fingerprint of what he read** (P7-03b; R4). The fingerprint is of the extension's name and kind, its hosts in order and the key's host, and nothing else: a
    new version that asks for the same is the same question. It is in force when the last word is yes and the declaration of now has that fingerprint, worked out at every call and kept
    in no column. It is the extension's own, so it goes when the extension is removed, and it stays while the extension is off, when it opens nothing. A declaration that goes back to what he read is
    what he read.
    - *Fallback:* the whole package in the fingerprint, asking him again at each version.
31. **Only he, on the page, opens a network or gives a key; anybody closes one** (P7-03b). There is no command, in the CLI or MCP either, and an agent that quotes him is refused: a skill of the package may be what
    asks the agent, as in item 8. It is asked apart from turning the extension on, which goes on with no network until then, and such a package never turns on straight from its switch.
    - *Fallback:* the hosts in the turn-on dialog, with one typed yes for both.
32. **A public name that leads to a private network is refused, whatever else it leads to** (P7-03b). The name is asked once, after every other question, and the connection goes to the address judged, so a
    second answer changes nothing. No proxy of the environment is used, for it would ask the name again. A computer whose VPN or DNS filter answers every name with an address of its own has these calls refused, and the
    refusal says so. The other questions are asked again after the name has answered. The key is read after them. The request's headers name no other host either, whoever calls and for whatever purpose (`Outbound::Headers`).
    - *Fallback:* judge the address the connection has once it is open.
33. **One key, for one host** (P7-03b; R8). `credential` names the host; the key's name in the database has the extension and the host, so for another host there is no key, before any cleaning. It is deleted when he
    gives his next yes, at the next start, or with the extension. A package that cannot be read has said nothing, and its key waits. It goes as `Authorization: Bearer`, over whatever the caller put there.
    - *Fallback:* a key for each host, and the header's name in the manifest.
34. **A skill has no address, not even of a declared host** (P7-03b; tighter than R16). What an agent opens because a skill told it to does not go through `Outbound`: his yes is not asked, and no register has it.
    - *Fallback:* take the declared hosts in a skill once his yes is in force.
35. **A native's network is asked and kept the same way, and said in words of its own** (P7-03b; N-05). Its code runs inside Brain, so his yes rules only what goes through Brain: it may connect by itself, and read its
    key. The dialog, the gate he types in and what each act answers say so, and it is reached from Modo desenvolvedor, whose own gate says it too. A sentence true of a package is never shown for a native.
    Off, its manifest is not loaded, but what he gave it stands: its row says so, and he closes the network and deletes the key from there. So for a package left out of this start. Closing has no undo: only a new typed yes opens.
    - *Fallback:* take no `egress` from a native, which then connects by itself alone, with nothing listed.
36. **A type may be a reading of Brain's, and the package says which, never how** (P7-02). `snapshot` in `records.yml` names the choice whose options are readings, the date Brain fills, and for
    each option one of five readings (`week`, `month`, `project`, `person`, `overview`) with the field that says of what. Brain works it out from the Core's own models, titles it and dates it. The act
    that makes one is `generate`, and takes the asking alone: a title, a day, a number, or a field that kind does not ask for is refused by its name. The list of readings is closed and is the Core's; what
    each one reads is in the manifest's `reads`, or the package is refused.
    - *Fallback:* formulas over the Core's records, which are a query language in a stranger's hands; or a report an agent writes, whose numbers would be nobody's.
    - It holds what a goal's report holds: no proposal, nothing of what he only watches, a suggested date said as one. A project's health is said by its level, without its reasons. A list stops at 100 lines and says how many it left out.
      *Fallback:* the whole list, in a record of any size.
37. **A record keeps the reading whole, and there is one for each kind and subject.** It is in the document, under a name no field may have, so it is read with the package off, updated or gone, and the backup and
    the undo have it. The same asked again is that record made again, and Desfazer brings back what it said; when nothing changed, nothing is written. What Brain read is no word of the owner's, so an
    agent may make his again; a reading he undid is, and an agent does not bring that very one back, on that day or another, only one that says something else. On his comment the Core's rule holds (item 15). *Fallback:* another record at each press.
    - Two weeks are one by their Monday, two months by their first day, two people by the one that is left after a merge. A report made of a person before they were merged stays under the name it had, and a new one is
      another record. *Fallback:* the merge moves the reports too.
    - One the owner undid is a report like another, and nobody is kept from making it again but by the Core's own rule on a title he ended (D-11). *Fallback:* the rule not applied to a title Brain wrote.
38. **A template that names `record` is of the one record that is open.** Its export takes the code, as a goal's does, its panel is on the record, and what Brain read for the record comes after the template's text, with its
    sources, whether the template asks for it or not: the file says itself whose each part is. Brain's part opens with a heading of Brain's, "Calculado pelo Brain", and the day of the numbers; above it, each heading of a
    stranger's template is in quotation marks with the package's name, since it may be Brain's own words. The file says when it was exported and not that it shows that day. The templates of a package are all of one record or all of the records there are, since the panel is
    on the record in one case and on the page in the other. *Fallback:* a key in the manifest that says of what a template is.
39. **An official extension may be files alone**, in `extensions/<name>/`, judged by the same reader and the same rules, with no doubt of the lint's let by (item 26). Its words are Brain's, so they have no quotation marks; what somebody wrote in a record keeps
    them. One that breaks a rule stops the start, as an official engine does, since it came with the release. Its name, its prefixes and its address are taken before any package of the data folder is read.
    *Fallback:* the first start copies it to the data folder, where he could change it.
40. **A page's address may be another than the package's name, and a field may be a person.** `declarative.address` is one word of small letters, digits and hyphens that nobody has; the commands stay at
    `/<name>/…`. A `person` is kept by the slug, chosen by typing, drawn by the name and a link to the page; after a merge it reads as the one that is left. A template may not print one, since an export goes to
    whoever he sends it to. *Fallback:* a redirect from the one address to the other; a person written as text.
41. **The catalog is read only while there is a package it could act on** (P7-05; N-04 with R4). N-04 says every Brain reads the list each day; R4, that with every extension off nothing is asked outside. With no package of others on, the
    list has nothing to turn off, so it is not read. J-07 does not decide it: it speaks of the doors, and the catalog is none; it asks only that the read go through the one gateway, which it does. The read goes on while a package he
    has is off because the list names it: only the next list can let him turn it on. There this goes past the letter of R4: all may be off, and Brain still asks, once a day.
    - *Fallback:* read it every day on every Brain, and say in R4 that this one request is outside its promise.
42. **The list reaches packages alone, by their exact name, wherever they came from** (P7-05; R15). An official leaves by a release of Brain's and a native is distributed by nobody: a list that names them, by mistake or by a stolen
    account, turns none off. One that names every package of the community is obeyed: nothing is deleted, and a limit would keep on the very ones a real removal must reach. A package he copied from a folder has the same name, and goes off too.
    - *Fallback:* only what was installed from the catalog, known by its pin (P7-06).
43. **While a package is listed nobody turns it on, and afterwards only he does** (P7-05; N-05: no setting relaxes a hard rule). Neither his switch, a chain, an undo nor an agent. The last good list is held at every look, with no
    network, so one that a restore put back on goes off again. Once it is not listed, it stays off until somebody turns it on by the usual rules.
    - *Fallback:* a typed yes of his that keeps one on, for him alone.
44. **A list is taken whole or not at all, and its reason is the catalog's word** (P7-05). An answer that is late, cut, too large, moved, an error page or not of the format turns nothing off and leaves the last good list. An item with no name refuses the
    whole list; a reason that cannot be shown (more than a line, hidden characters, a quotation mark) is left out, and the package goes off all the same. A silent catalog is a warning only when the last list is over 3 days old.
    - *Fallback:* take the items that can be read and pass over the rest.
45. **An entry is written by the validator, and the merge trusts no earlier job** (P7-05; N-04, R2, R3). The file must be what the validator writes of the pinned commit, so what a person reads before installing is never typed. The workflow that merges
    judges the commit again with `main`'s code, since the author can change the first job. The entry's author is a GitHub account's number, and its repository that account's own.
    - *Fallback:* accept organizations' repositories, by a file in them that names the account.
46. **A package is fetched without `git`** (P7-06; N-04, R2). Brain speaks git's protocol itself, through `Outbound`, and reads the answer in memory. A clone would run the machine's `git` with its hooks, filters, submodules and settings,
    and write a stranger's names on the disk before anything judged them; GitHub's archive would be another host, with another format to guard, and does not carry git's digests. The cost is a reader of packs of its own, held to what git
    really writes by its tests.
    - *Fallback:* the archive of the commit, from `codeload.github.com`.
47. **Installing reads the catalog again, and an install without its list does not happen** (P7-06; R15). The day's list may be older than a removal. So the press asks GitHub three times: the list, the index and the commit. He cannot install while the catalog
    is out of reach.
    - *Fallback:* go by the last good list when it is under a day old.
48. **"Instalar e ligar" is one press only when the dialog showed all there is to answer** (P7-06; R3, R6, Q-74). The reads were shown, so his press accepts them, the sensitive ones among them. A skill's text was not, as the catalog has only its name: the
    package comes off and the next dialog shows it whole. The network is asked apart, always. What the package writes is said as "its own records", since the entry does not say which.
    - *Fallback:* every install comes off, and turning on is always a second act.
49. **What Brain did not put in a package's folder is never deleted, and one that broke is installed again in its place** (P7-06; N-04, R14). A folder is as it was admitted, by its fingerprint, or it has something of somebody's in it. The first is deleted with
    its row; the second goes whole to `<data>/extensions-set-aside/`, and Instaladas says so. Installing again keeps the switch, the key and the yes to the network, as the reason on its card promises, so it has no undo: what it would take away was there before it.
    - *Fallback:* a changed folder stays in its place, and he moves it himself before installing again.
50. **`validate` asks the start's reader first, then the catalog's rules** (P7-04; N-03, R2, R12, R13). The folder is judged alone, with only what ships with Brain beside it, by the code that loads a package at every start; then by the rules the public
    catalog adds (`Declarative::Publishable`): private text, characters nobody sees in any file, a summary, the shape of a version, names that read as an official's. A package kept local is held to them too, so the answer does not change on the day he publishes it.
    What it cannot know is said beside the answer: an extension it needs that does not ship with Brain, and a file manager's files, which Brain passes over and the catalog refuses. Nor does it see what he installed: whether another extension
    of his has the name, the prefix or the address is asked by the Brain that receives the package, and the answer says so.
    - *Fallback:* a flag that asks for the catalog's rules, with a local package held to the start's alone.
51. **It judges in a process of its own, with no data folder** (P7-04; R1, R9). The process gets no variable of the terminal's but where Ruby's libraries are, an empty data folder that goes with it, and `BRAIN_CORE_ONLY`. So it needs no Brain running, and nothing of the owner's is in its reach.
    - *Fallback:* ask the Brain that is running, by the API.
52. **A preview is the demo of P-17 with one more step** (P7-04; P-17, spec/08 §4). The texts that were judged are copied into the demo's folder, never the folder again, and are turned on there as the owner would: whoever asked for the preview is who sees it. It is the one package a
    demo turns on; the official extensions it requires are turned on with it, as in any Brain. A demo reads packages only then, and it still reaches no host. The command holds the demo's standard input, so the demo ends with it, killed or not.
    - *Fallback:* a demo opened from the page, which outlives the command that asked for it.
53. **He hands the request to his agent; Brain starts none** (P7-04; the pick A of `ext-criar`, R9). A run of Brain's has no shell and no files, and a package is files. So the page writes the request and copies it, and the agent he talks to has the skill.
    - *Fallback:* a run with a folder of its own to write in.
54. **What he accepts of a package nobody checked is the texts Brain holds, not the place they came from** (P7-06b; N-04, R3). In the catalog an entry vouches for what a package asks. Here nothing does, so the dialog is made from the files. They are read once, judged, and wait in
    `<data>/extensions-offered/` (one file each, 0600 in a 0700 folder, an hour, the last 5). The press has back the fingerprint of all that was shown, is held to the files again, and installs those texts without a look at the place. An offer stays after its install, so a press that died is taken up by
    pressing again.
    - *Fallback:* nothing is kept; the press reads the place again and is refused when the digest is another.
55. **A folder of his is read as a stranger's, and only where a package could be** (P7-06b; R9, L-07). The bounded reader of every package, with two differences: it does not ask whose the files are, since they are copied and on Windows' disk they are anybody's; and it opens no file that is Brain's by another name
    (a hard link to a database). The places refused are those of a repository (G-04), and all of Brain's data. The address is kept in the event of the install, to read it again, and is on no list or activity entry.
    - *Fallback:* only folders inside one he names in Configurações.
56. **A Git address is any public `https` name he writes, under a purpose of its own** (P7-06b; R4, Q-132). `extensions.package` stays with `github.com`, so nothing the catalog says could lead Brain elsewhere. `extensions.repository` asks for his presence on the page, and has its name judged as a package's hosts are
    (item 32). Brain asks for `HEAD` by git's protocol and pins the commit it says. A repository that does not answer at `<address>.git` is not found, and a private one is not either: Brain sends no key. The package is looked for in up to two folders below the top, each tree once. The answer is held by size and by time whatever it says, its headers too (`Outbound::Bounded`), and so are the names and the folders it is looked for in.
    - *Fallback:* a short list of hosts.
57. **The same name from another place is another extension** (P7-06b; N-04, R14). One is installed again only from where it came: the catalog, that folder or that address. A stranger's package by the name of one he has would otherwise come with its switch, its key and his yes to the network. For the same reason
    a name the catalog has too is installed with a word that this one is not it. What it asks for more than before waits for his yes, as in item 49.
    - *Fallback:* the switch goes off and the key goes when the place is another.
58. **What outlives a removal is found again by name, so he is told whose it was** (P7-06b; R14, N-04). `ExtensionRecord.of` goes by the names of the extension and of the type, and a removal keeps the records. The next extension of the name, from anywhere, would read and change them while its dialog said
    "à parte dos seus". With no row and records kept, an install, the catalog's too, compares its place with that of the last extension that had the name (the installs of the row the last event of the name is about, so one he put in the folder himself, after one of the catalog's, is unknown). The same place: he is told
    the count. Another, or unknown: the count, the place, and a box he ticks, checked on the server. It is no refusal, since his own extension whose folder moved must come back. What else is under a name after a removal was looked at, one by one:
    - *Does not go to the next one*: the switch, his yes to what it reads, to its skill and to its network are of the row, whose id is never used again; the key goes at the removal; the folder is set aside or gone; doors are of extensions that ship with Brain or are native.
    - *Goes with the records*: an open proposal in Revisão about one of them, which he alone accepts; the link another extension's record has to one of them; the numbers of its codes, which go on. None of them is read by the new one but through the records.
    - *Stays and gives nothing*: the number key he gave its page, which opens the new one's; the names of its routines and exports in the history; its skill in the agents' folders until the next Conectar (item 10), whose new text waits for his yes by content. Records of extensions are in neither the search nor the memory.
    - *Left as it was*: a package he puts in the packages' folder by hand and turns on goes through no install, so no dialog says it.
    - *Fallback:* the records are kept under the row's id, and a new install finds none until he hands them over.
59. **At the top of a repository, a few files that are no part of the package are passed over by name** (P7-06c; R1, R9). A repository of one package has a README, a licence and `.gitignore` at its top, and the layout refused all of it. Passed over, there alone: `README` and `LICENSE`, bare or as `.md` or `.txt`,
    and files that begin with `.git`. Each a plain file, by that very name. They are not read nor installed, are no part of the digest, and an offer's dialog says which there are. Anything else, a link or a program by one of these names, and the same names in the package's own folder (or in a folder of his) are refused as before. The public catalog passes over the same
    names since 2026-12-29, and takes `.` as the folder.
    - *Fallback:* the layout as it was, and the author moves the package to a folder of its own.
60. **One is updated from where it came, by his two presses, and by nothing else** (P7-06c; N-04, R2, R3). The first press reads the place: the catalog's two files and the commit its entry has; the folder as it is now; or the commit the repository is at now, where Instalar de novo reads the one he has. What was read waits as an
    offer (item 54), and the second press installs those very texts; for one of the catalog's it reads the catalog again (item 47), and the entry has to be the one of the dialog. The catalog's is an update only with a higher version, since the catalog takes a new pin only with one; a lower one would be a way back to a version with a known fault. A folder or a repository of his is taken
    with any number, and the dialog says when it is not higher. The same name in another place is another extension (item 57). Instaladas and Loja show **Atualizar para** by the last reading of the index, with no request. An official is updated with Brain, a native on Modo desenvolvedor, and a package he copied into the packages' folder has no place to be read from.
    What he has comes back by Instalar de novo (item 49) only as the very files he installed, since all he accepted was of them. Another version is an update even when his is gone, changed or not loaded: the dialog then says that what changes is not known, and the press settles his yes to reads, network and skill as any update does.
    - *Fallback:* the day's reading updates by itself those that ask nothing more.
61. **An update says what changes, and his press accepts no more than before** (P7-06c; Q-74, R6, R8, R14). The dialog compares what the two versions say of themselves: what is asked beyond, first; what is asked no more; the types of record that are new, gone or of another form, with how many he has. A code's new letters are said too: old codes keep theirs, and the jump box finds them. It is all in the fingerprint his press has back, with the version he has and its switch. Then:
    - It stays on. Reads it did not have are of nothing until he accepts them, and a skill of another text goes to no agent until he reads it; the dialog that asks for both opens right after. A routine or a type of record is said, and runs or writes from then on, as after an install.
    - First of what is beyond, **what agents may do without his yes from now on**, taken from the package's commands and moves by type: a way between two states that was his alone (its gate dropped, another move by the same way, a new record that begins there, or an undo that nothing keeps for him any more), then other new ways, and making, reading or writing in
      a field no command took before. A field that is new is not said, as nothing of his is in it. With nothing to compare with, all of it is said for the types he has records of.
    - What he had accepted counts for the version that asked for it. A read that is dropped is asked again if it comes back. The same goes for a skill: the update's event keeps the fingerprint he accepted only while the new version's skills are the same, so a later version with the first text again waits for him again. With other hosts, or a key for another, his yes to the network ends by an event, and not only by its fingerprint: a third version with the hosts of the first would bring it back to life. A key that is not asked for goes.
    - Records are not touched. One of a type that is gone is read-only, and no screen shows it; a field that is gone stays in the document; one of another form is read as it is and changed only when the whole of it fits; one written by a newer `schema_version` is read-only.
    - A guess of the lint refuses it, as one about to come in (item 26), even while the version he has goes on with a warning.
    - *Fallback:* the update waits, whole, until he accepts all it asks.
62. **The version he has works until the last step** (P7-06c; R2). The new one is judged against everything but the old one. So is whoever depends on it: one whose range or link it would break stops the update, and so does a need that is off while its switch is on, loaded or not (installing again is held to the same). The row, its event, the two folders and what is loaded change in one transaction, and go back together. The
    registry is changed by putting another in its place, so no page finds the extension gone in between. A kill between the renames leaves the old folder set aside, by the fingerprint the row still has: the next start puts it back before it reads any package. Once a step is done, Brain's own copies set aside with the fingerprint of what came in or of what went out are deleted, or a later start would put one over a folder he changed. There is no Desfazer: the old version is not kept, and what the new one wrote may be of a form it does not know.
    - *Fallback:* the version before is kept for a day, and Desfazer brings it back while the new one wrote nothing.
63. **An agent's draft is a folder of the data folder, and gives an agent no new power** (P7-06d; N-03, R9). `extensions-drafts/` is beside the packages' folder, 0700, with 10 drafts at most, found by the extension's name alone and never through a link. The data folder is the one of the Brain the command is of, so a checkout's command never writes in the installed Brain's. The agent writes there with
    its own hands, by `brain extensions new --draft`; no command of the catalog, tool of `/mcp` or scope of a token reads, writes or installs one. A draft is no fact of his: no row, no event, no backup. An offer is read from there and from no other folder of Brain's data.
    - *Fallback:* a command that receives the files, with a scope of its own.
64. **What the page says of a draft is of the files that were there when it was drawn, with the time** (P7-06d). The judge is `validate`'s, with what this Brain has installed. The disk's marks are taken before and after the reading: when they differ it says only that the files were changing. The page asks for those marks, not for a reading, every 3 seconds while it is on screen.
    - *Fallback:* Conferir de novo, a press of his.
65. **Only he installs or deletes a draft** (P7-06d; N-04). Installing is the offer of item 55 on, with the draft's folder as the place, so a later change of the draft is offered as an update. Installing does not wait for a preview: the page cannot know that he saw the one of his agent's. Deleting has no undo and says so in its dialog. It deletes the files that dialog was of: when the disk's marks of the draft are others by then, nothing goes. Those marks are of 200 entries, the nearest first, so in a draft with more a file past them may have changed and goes too, and the dialog says that there are more. A draft that will not go whole, or that a crash left halfway, is back in the list, under another name when the agent wrote one of its own there meanwhile; only his press deletes. Publishing is explained, and the request copied: Brain sends nothing.
    - *Fallback:* a deleted draft waits a day in a folder set aside.
66. **What an agent wrote of a week or a month is on the report of those days, as the agent's** (P7-02b; K-01, K-03, E-22). An option of `snapshot` that is a `week` or a `month` may say `text: true`: the reading then takes the
    `Narrative` of the kind `week` or `recap` written last among those dated in those days, whichever of the days it is dated, so a correction counts, and the record keeps it with who wrote it, beside what is Brain's and never inside it. On the page and in the files it is under Brain's own heading,
    "Resumo", with a line that says who wrote it and that Brain did not work it out, before the line that says what is Brain's. A heading inside the text is a line of it in a file. The text is kept as it was that day, up to 20,000
    characters, cut at the end of a line, or else of a word, where that keeps most of them, and never inside a character, and says when it was cut. A newer one is taken when he presses Gerar de novo, and Desfazer brings the older back.
    - A record the text names has, on the page and in the files, the title it had when the report was made, kept with the text. A task he only watches, a win of one and a proposal have none: the page has the code alone, which opens the record, and a
      file "um registro interno". A report made before the titles were kept shows every code so, but in a file one its own sources name, until he presses Gerar de novo.
    - The scope is `narratives`, among the sensitive ones: such a text may repeat anything an agent read. So are the records of an extension whose type takes the text (`reports.report`), for a package that reads them. `notes` stays refused, since it is his own notes that it names. An option that does not ask for the text needs nothing new, so no package he has stops loading.
    - *Fallback:* the text in the record's comment, which is whoever writes there last; or drawn from the note at each look, so an old report would change under him.
67. **The kinds `week` and `recap` are written only while an extension that is on shows them** (P7-02b; K-03, N-02). `notes.write` keeps them in its one list, so the catalog is the same on or off, and refuses the kind with a sentence that says what to
    turn on. The brief is the Core's. What was written stays with the extension off, and is there when it comes back. With nobody there an agent may still write one, as in Brain 2; the report it goes on is not made then (item 36, Q-124).
    - *Fallback:* the two kinds always taken, and shown nowhere while `reports` is off.
68. **A skill of a package may say what its request holds** (P7-02b; F-07, amends item 5). `recap` is the first to need it: `argument` is one line judged as the description is, read by the same lint, quoted as a stranger's words where a prompt
    lists it, shown with the skill's text before he turns it on, and part of the fingerprint.
    - *Fallback:* the argument told inside the description.
69. **A period is a reading asked with its two ends** (P7-02b; Brain 2's `share period`). `period` takes `from` and `to`, two optional dates of its own, both days in it. The last may not come before the first, and the first may not be still to come.
    The days are typed, so its fields are no other reading's, whose days are chosen from a list. One report for each pair of days.
    - *Fallback:* the week and the month alone.
70. **A package names the pages of the Core that offer its reading, and Brain draws the button** (P7-02c; K-03, N-02, amends item 20). `pages` in `screens.yml` is a closed list of two, `person` and `project`, each with one `generate` command of the page's
    type, whose `snapshot` has a reading of that name (the first option, when two do). One press asks for it of the person or the project on the page and lands on the record, as Gerar on the extension's own page does: the same command,
    refusals and undo. The place, the key and the verb are Brain's; the type's word is the package's, and a stranger's has it and its title in quotation marks, "Gerar “ficha”, da extensão “Fichas”", since nothing else there says whose it is.
    - The owner's own page offers none. A project that is over offers it, since its report says how it stands; so does a person who owes only what he watches, which the report leaves out (item 36) and their page shows. So the Core ends each section of a person's and of a project's report that
      leaves some out with "O que eu só acompanho não entra aqui.", whether there is any or not: said only when there is, it would tell whoever gets the file that he watches something. A report made before has it once it is made again.
    - He is told of the button before it is there: in the dialog of an install, in "O que ela pode fazer", in the store, and in the answer of `brain extensions validate`. It is one of the things an entry of the catalog says it asks for (`asks.pages`), so one whose entry does not say it is not installed (item 47), and the public catalog has to write it.
    - An update that starts to put one, or puts one on another page, says it among what it asks beyond, and it **waits for no yes** (item 61). What waits there is what reaches further by itself: a read, a text agents follow, a host. A button does nothing until he presses it, and its press reads only what he accepted; it is told, as a routine or a new type of record is.
    - A press on a page drawn before the extension was turned off goes back to that page and says it is off. The address is worked out from who or what the button asked of, never taken from the request. Removed or not loaded, nothing knows the command any more, and the answer is the bare "not found".
    - A `create` is not offered: it would open a form with a field filled in, and no extension asks for one yet (the evidence rule).
    - *Fallback:* the button for every extension with such a reading, whether it names the page or not; or none, and the report asked for on `/relatorios` alone.
71. **The export of an extension's records is one of J-03's, and has all of them twice** (P7-06e; J-03, R14). J-03 says what an export is: Markdown and a rich page, in his folder, the one before kept. The pick draws "JSONL"; the ruling wins, as in ADR-0029 item 2. A table for each type is for reading. The records whole, as JSON, are in the same two files, for a table
    folds what a program would need: a field only an older version had, a nested reading. It is built from the rows; the package only lends its words. What nobody sees in a text (a direction mark, U+2028, U+0085) leaves the table and is written as its escape in the JSON, so nothing is lost in silence. A formula is plain text in both. It is made in memory, so past 20 MB it refuses.
    It is his in person, and never goes to Drive: it carries what commands keep from agents (Brain's own readings), and a package's skill could otherwise have an agent take the whole set out.
    - *Fallback:* a third file, `.jsonl`, beside the two.
72. **A removal has no Desfazer, and says so before** (P7-06e; ADR-0003, D-04). What leaves is a stranger's files and his key. Brain keeps neither, and a row brought back without them would be an extension that is listed and is not there. The way back is an install from where it came, which finds the records again. The export is a choice before it and not a condition: the records stay either way (R14).
    - *Fallback:* the folder is set aside for a day, and Desfazer puts it back, off and with no key.
73. **Dependents leave by the press that names them, and are counted by their manifests** (P7-06e; N-07). The resolver knows what is loaded. One that a start left out, over a stray file, still needs what it needs; so its manifest is read, for its name and its needs alone. So is the one of a native that is off, in the natives' folder. When a manifest that is there cannot be read, nobody knows: the dialog names it, and his press is on that. It does not stop the removal, or one broken folder would keep every other extension for good.
    Two whose folders were changed by hand to need each other are dependents of each other, and leave together: refused as a cycle, neither could ever leave. The dialog has one button and not two, as the pick has it: the other would only be refused. A native that depends on it stops the removal, since Brain never takes a native's folder.
    - *Fallback:* the dependents go off, and stay.
74. **What was shown is what leaves, and a crash leaves nothing without a button** (P7-06e). The export is outside any transaction, and takes time; so the fingerprint and the records' state are looked at again inside the transaction that removes. The folder goes after the commit, and a process that died between them would leave a folder with no row, listed and off, that no Remover… reaches. A note
    (`extension-leaving-<name>.json`, with the digest) is written before the commit and deleted when nothing of the folder is left. A start reads it before the packages, and touches nothing in the packages' folder when the row is there. The folder leaves its place whole and is then deleted, and a copy half deleted has no fingerprint of Brain's any more; so the note names it before the first file goes. Without that it would pass for a folder he had changed, and be kept for good with a false reason.
    - *Fallback:* Saúde lists the folder, with a control that deletes it.
75. **The page's preview of a draft is the demo of Boas-vindas with the draft in it** (P7-06f; N-03, P-17, beside item 65). So it is one at a time with that demo, ends by itself after 4 hours, survives a double press and has none of his data, keys, memory or agents, by the rules that are there already.
    What is its own:
    - It opens the files the page said were sound, by their digest, and the texts laid in it are the ones read for that press, never the folder's again. When the draft is another by then, nothing opens and the page says so. A change after it opened is told beside it, and it stays as it was.
    - It ends with the Brain that opened it, stopped, restarted or killed: its program holds the end of a pipe of that process, as the command's preview does (item 52). The bakery's own demo outlives a restart; a stranger's package does not, and the page, the card of Boas-vindas and the band inside say so.
    - It may be open beside a preview of his agent's, which is a demo of the command's: each has a session cookie by its own name, so entering one leaves him in the other.
    - Only he opens, enters or closes it, on the page. Another demo that is open is his to close, there too. Deleting the draft closes its preview, and the dialog says so. One whose draft is gone from the disk keeps its place on the page, to enter and close.
    - An extension that needs one he installed, and not only what ships with Brain, has no preview, and the page names what it lacks.
    - *Fallback:* a preview for each draft, with a limit on how many, or one that outlives a restart.

76. **The export is offered before an update that hides something he wrote, and not only one that drops a type** (P7-06g; R14, J-03, item 61). An update deletes nothing, so the test is what he can no longer see. Counted by what is written in the records:
    - *Hides*: a type that is gone; a field that is gone, or renamed, which is one gone and one new; a field of which its page draws less than it did, so also a page that is gone or is of another type; states that are all gone, since nothing then says which one a record was in.
    - How much a page draws goes by where the field is, from the most to the least: whole, on the record's page (its title and `detail.fields`); beside the code, cut at 120 characters; in a card's texts and chips, that but for a no; and as the timeline's day, a day alone. One that goes down a step counts whatever is written in it, a short text or a number too: the dialog says that it *may* appear in part, and offers the export.
    - *Hides nothing*: a field of another kind in the same place, whose old value is shown as it was written; one state gone, whose records stay in a column of their own under its name; other letters for the codes; an older or a newer form of the fields. The dialog says each of these, and offers no export for them.
    - A type or a field that went with an earlier update offers nothing again: the comparison is with the version he has. When that one is not loaded, nobody can compare. The dialog then says what is in the records and not in the new version, by the names it was written with, and offers the export whenever there is a record.
    - It is all his records of the extension, as before a removal (item 71). It is made before anything changes, and the records are looked at again inside the transaction of the update: one that changed meanwhile stops it, and the files that were written are named. The box is a choice, as item 72 has it: without it, or past 20 MB, the update goes on being possible, because the records stay.
    - *Fallback:* only for a type that is gone; or at every update that touches a type he has records of.
77. **A refusal says where, what is wrong and what would be right, in one sentence, and it is the first problem alone** (P7-04b; N-03, R10, amends item 50). The reason codes are the ones there were; what a place has wrong is a second text (`extensions.refusals.why`), so
    one place and one reason go on saying the same thing everywhere: the command's answer, the draft's page, an install, a folder or a Git address, Saúde. A closed list is said whole, up to 200 characters, and so are the names the package has for that place.
    - Of the package it repeats a name or a value, cut at 40 or 60 characters, on one line, with no mark that closes Brain's quotation and nothing hidden; of a list or a group, only that it is one. A place keeps its end when it is long. The lists of names come from what was already judged as names.
    - A reader stops at the first thing it cannot take, because what comes after is read by what came before (a formula by the fields, a screen by the commands). So one problem is told at a time, and the guide says to repair it and validate again.
    - YAML is refused with its line. A day with no quotation marks, which is no value of a package, has a sentence of its own.
    - *Fallback:* the file and the place alone, with the guide in hand; or every reader made to go on after an error, and a list of all of them.

## Consequences

- A restore of a copy made before an update brings back the row of the version before, while the packages' folder has the new one: that one is left out as not what was admitted. Its card has Instalar de novo for the version of the copy where the place still has it (the catalog's entry, a repository's commit), and an update to what is there now where it does not.
- A package the catalog removed leaves its skill in the agents' folders until the next Conectar (item 10); Saúde's drift says so.
- Whoever can write in the data folder can change a package that is on, and its other files are read at the next start; its skill waits
  for the owner (item 10).
- The backup carries the packages, and a restore puts back those that are not there, judged again and off (#372,
  [ADR-0025](0025-the-readings-of-the-backup.md) item 30). What a restore cannot put back, the restored Brain says is gone.
- A package with no screens is read by its commands alone. While a package is off or gone, its records are in the database, in the
  backup and in the restore's count, and no screen shows them: its address says the area is off, with Ligar. A document's link (K-02) does not name one yet, and the search does not find one.
