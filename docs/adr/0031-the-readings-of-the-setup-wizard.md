# 0031 — The readings of the setup wizard

**Status:** accepted (interpretation of B-13, B-14, N-02, N-13, O-04, P-17, P-19, U6, U9, spec/08 §4 and the owner's `wz-*`
picks, P8-04). The owner may overrule any item; each names its fallback.

## Context

Spec/08 §4 lists the wizard's eleven steps and what each does. It does not say when the wizard opens by itself, how it
knows what is done, who may say who the owner is, or how an extension that is off can offer a way to begin. P8-04 is
built as twelve rows, and each needs the same answers. Items 1 to 6 are built by P8-04a, and 9 to 11 by
P8-04b; 7, and the two about the tree of goals, by P8-04h; 8, and the three about the demo's engine, by P8-04j; the three after
the computer's own, about its card, way in and band, by P8-04l; the three about his agent and his extensions by P8-04c; 28 to 32 by P8-04i; 33 to 37 by P8-04d; 38 to 40 by P8-04k.

## Decision

1. **Progress is read, never stored.** A step is settled when the records it writes exist (`Setup#settled?`). The last step
   seen is kept in the session only, and it is the one thing the launcher's new session keeps from the one before, while it is
   a step's key. The steps he is past are marked ✓ or "!", each in words too. *Fallback:* a `setup` column on the preferences.
2. **The wizard is a second face of the same commands.** A shift is added by `settings.shift_add`, whose form names the
   step to come back to (`return_to`, a step's address and nothing else). One writer, two places to press, so "one editor
   per fact" holds. Its own pages answer the owner's session alone. *Fallback:* each step links to its settings page.
3. **Its frame is outside the shell**, whose areas are still empty, with the shell's own page width (P-19). It keeps the
   live refresh, the toasts, the theme and the keys. *Fallback:* the shell's column.
4. **First run is a Brain with no owner `Person`, asked when the launcher opens the session.** Início never redirects, or he
   could not leave. While there is no owner, the foot of the sidebar, and of the drawer on a phone, has "Continuar a
   configuração" (`q`) on every page, because the icon is no way back: with a tab of Brain open, macOS only brings it forward.
   Only the import and the demo recorded an owner before P8-04a, so a used Brain may have none, and it opens the wizard
   too. `/configuracao` then resumes at the step he saw last, or at Você e sua rotina, since "Começar do zero" is not true
   there; on an empty Brain, at Boas-vindas. A Brain is in use when it holds one person, task, goal, decision, win or
   original; an area, a shift, a setting, a connected agent or an extension's own record does not say so. Boas-vindas is still
   one Voltar away. A table that cannot be read is no first run (#112). *Fallback:* Início redirects too.
5. **Who the owner is, only he says, in person, and once** (`Person.introduce`). No relay, agent or Auto-sync may, and it is no
   command. It has no undo, since a Brain never goes back to having no owner; how he is called changes later with one. A
   second tab corrects the owner the first one made. A name someone else has is his too, with a code of its own
   (`marina-demo-2`), and one with no Latin letters gets `voce`. *Fallback:* a command a relay may call.
6. **A way to begin comes from an extension that may be off** (`wizard_step … at: :inicio`). Boas-vindas reads the registry,
   choosing changes nothing, and Continuar turns the extension on, through its own dialog when it asks for something. A
   key that is one of the Core's steps is refused. *Fallback:* `brain2_import` comes on by itself.
7. **The tree made in the wizard is one structural approval**, recorded on each goal and project. *Fallback:* one gate per goal.
8. **The demo is another process**, with a data folder of its own, for at most four hours. *Fallback:* only its button closes it.
9. **A skipped step is its open task, the one Pular made**: found by its `link` and by the event that opened it, his own, with
   the button's source. Closing it anywhere ends the skip. A task an agent opened with that link does not count, and neither does
   one he linked by hand: he wrote it for a reason Brain does not know, and only the button said that doing the step closes it. It opens even beside a task with the same words (G-08's refusal is for a task he writes): the button named the task it
   makes. Doing the step means Continuar with something kept: applying a proposal on Perfil alone does not close it.
   *Fallback:* a table of skipped steps.
10. **What he gave a step is on a record of its own**, the events `setup_given`, each naming the originals he sent together. What
   was captured there would miss a document Brain already had, and an event on the document itself would keep its own earlier
   changes from being undone. Only the owner's word writes it. *Fallback:* a table of the originals of each step.
11. **"Pedir a proposta" is Continuar that stays**: one form and one action, with `ask`, so the agent always reads what is on
   the screen. While a proposal waits, the button gives way to it. *Fallback:* a button of its own that reads only what was kept.
12. **Whether Brain is installed as an app is the browser's to say, and Brain keeps nothing of it** (P8-04g). The panel shows what the
    browser said since the page was loaded, and where it says nothing (Safari) the words cover both cases. *Fallback:* a preference that
    he installed it, which goes stale when he takes the app away in the browser.
13. **Opening a demo leaves no trace in the owner's Brain**: it is no live job and records no event, since either would write in
    his database, and "never mixed" is read as his folder being byte for byte the same. The card reads where the demo stands from
    the demo's own folder. *Fallback:* an event, "demonstração aberta", in Atividade.
14. **The demo does nothing outside its folder.** It calls no host, this computer's own included, starts no live job, takes no file,
    turns on no extension but the bakery's own and has no developer mode. It says so in plain words when asked. Its programs find none
    of this computer's but `df` and `ps`, since every Brain on it has one name for its login service. *Fallback:* each page hides
    what the demo refuses.
15. **A demo's folder is deleted by one program, `bin/brain-demo`**, and only when its name, its owner, its mode and the mark
    inside prove it is a demo's and its locks prove nobody uses it. In doubt it stays, in the system's temporary folder, which
    the system empties in its own time. *Fallback:* Saúde lists one that stayed.
16. **The whole tree is a page's act, not a command.** Its gate is declared by the page's controller, outside the catalog, so an agent finds
   no way to it: relaying him, it adds one node at a time, each with his words. The approval rests on the first goal's event, and each goal and project keeps
   who approved it and his reason. No event stands for the tree: its one undo is the toast's, over the goals' own undos.
   *Fallback:* a command `plan.add_tree`, with an event of its own.
17. **A title the plan has already is refused in the wizard**, though Planejamento accepts it: a tree sent again from another tab
   is likelier than two goals with one name. *Fallback:* the gate warns and lets it through.
18. **An agent of his is connected when Conectar left it so, or when a token he made at "Outro agente" is active.** Brain cannot
   see whether he pasted that token, and asking for its first use would hold him at the step. The token's issue records that it came
   from there. One a terminal asked for (`brain auth login`), one of the tokens' card, a run's and a revoked one connect no agent.
   A token from before the origin was recorded does not count either: it cannot be told from a terminal's, and a step that asks once
   more costs less than one that says an agent is connected when none is. The step is settled by any agent of his; the stage's ✓,
   its words and Continuar, which closes the skip's task, speak of the one he picked. *Fallback:* the token counts once it was used.
19. **His choice of extensions is on record** (`setup_extensions_chosen`), with nothing chosen too: only that tells a first visit
   from a later one, since an extension's row may be there for another reason. Its undo turns off what still stands of what it turned
   on. *Fallback:* a first visit is one with no extension on.
20. **"The agent's sources" (N-09) are the source extensions with no routine of their own.** Repositórios git has one: Brain fetches
   the repositories itself, with his own credentials, and the pick leaves it unticked. The plan said every source.
   *Fallback:* it comes ticked too.
21. **Starting with the system is the owner's in person, and a file, not a row** (P8-04f). It changes the computer, and the
    installer reads it with no database, so it is `<data>/login-start`; the history records it and undoes it. Every Brain of a
    machine has the same service name, so Brain changes only a service whose file names its own data folder. *Fallback:* a
    command, with the owner's word.
22. **Once there is a demo, its card has its own buttons, and Continuar goes on with his own Brain.** Escolher and Continuar open one;
    from then on the card says where it stands, with Abrir a demo, Cancelar, Fechar e apagar, Tentar de novo or Abrir outra. The demo
    is beside the setup, and never a step he waits for. *Fallback:* Continuar opens the demo while its card is the chosen one.
23. **The band stays in sight, and asks once before it deletes.** It is the first thing on every page of the demo and stays at the top of
    the window as the page scrolls, under the drawers, the dialogs and the toasts; what he jumps to stops below it. The tab's name says
    "Demonstração" first. "Fechar e apagar" is always at hand and is the page's first Tab stop, and it deletes for good, so it opens a
    line that says so, with "Apagar agora"; and no key presses it. *Fallback:* a band that closes the demo at the first press.
24. **The demo is not an app to install.** It has no manifest and no service worker, and says so where the setup and Aparência offer it:
    the app, and the page "O Brain está parado", would stay on his computer after the demo is gone. *Fallback:* the panel as it is.
25. **Memória is settled once it was installed here, not once a mode was picked** (the plan's §3.2 said picked). A mode with nothing
   installed remembers nothing. The list of steps reads this from the records, and asks the server nothing: a server that
   stopped later is Saúde's to tell. *Fallback:* a saved mode settles it.
26. **In the setup, before the first install, a change of memory starts no job.** Applying it to a server that was never here only
   fails; the install reads what he saved. *Fallback:* the job starts, and its failure says to install.
27. **He may go on whatever became of the install**, as his pick `inst-falha` C has it: under way, not answering, failed, stopped or
   canceled. The notice says memory is not ready, the step stays missing in the list, and the skip's task waits. Only a mode not
   chosen or never installed holds Continuar, as a step he has not done. *Fallback:* a failure holds it too.
28. **The agent's draft of the plan waits on its run** (P8-04i), in the run's arguments, and not as the artifact of what he wrote (Q-67's
    default). An artifact is searched, goes to memory and is one for each original: a draft he never approved would be knowledge,
    and Pedir de novo would have nowhere to go. There is one draft at a time, and it goes once its tree is made. *Fallback:* Q-91.
29. **The agent that drafts the plan has no tool at all, and its answer is the draft.** The profile's draft uses Brain's tools; here a text
    he uploads may be someone else's, and nothing it says can then reach anything: the run has no server and no token, so his own settings
    of the agent cannot open one. Only Claude Code can run so today. *Fallback:* the
    round's restriction, with Brain's tools.
30. **What is not in his words is told apart by Brain, never by the agent.** A title is marked, one he says only
    after a "não" too; a reason or a day is left out, since
    he would be taken to have given it. His words are matched whole and in order, whatever the case, accents and punctuation; a day in
    the forms he may write it, and one with no year is the next. *Fallback:* everything is kept, and marked.
31. **A text is read whole or not at all, up to 7,000 characters**, since a plan drafted from half a file would pass for all of it.
    It is what fits a restricted agent's prompt. *Fallback:* the first part is read, and the draft says so.
32. **Accepting a draft adds it after what he typed, and asks nothing.** It writes nothing, and his lines are never replaced.
    The marks stay on the draft, and the editor names the marked titles once, over the lines: a line in his editor is his.
    *Fallback:* it replaces the editor, after a warning.
33. **Conectores e fontes can be missing, and skipping it leaves a task** (P8-04d). The plan's §3.2 had it always settled; its row asks for
    a skip that becomes the task, as the others do, and only he knows what may be read. It is settled by one source of an extension that is
    on, one he switched off too, and asks nothing while no such extension is on: a task a skip left then stays open, since nothing was listed. *Fallback:* always settled, with no Pular.
34. **What he types is the source's short name**, the one thing a source has today that says what to read. The pick draws "o que ler", in his
    words: since P4-13d (`target`) that field is there too, above the short name (ADR-0019 items 30 and 33). The kind's example is only a placeholder, never a value, since it is the bakery's.
    *Fallback:* the short name leaves the step (Q-103 B).
35. **A kind whose tools Brain does not know may still be listed**, said beside it, in the notice and in the list. "Knows" is the one rule of
    Fontes, Saúde and Visão geral too (ADR-0019 item 26): for any agent that reaches Brain, or, while none does, for any at all.
    No round reads through an agent's connectors yet (Q-70), so which agent does the rounds does not matter, and the step and the
    notice say so.
    *Fallback:* such a kind has no tick until its tools are named.
36. **The connector's check never holds a source.** Its answer may be old, or miss a tool the agent has, so it informs only.
    The check now asks the first connected agent that can answer with no tool; before, one connected earlier that cannot
    made it fail. The run keeps who answered, and the step and Conexões name that agent. What it has is not shown while it
    is not connected. *Fallback:* a kind whose tools were not found has no tick.
37. **What he typed there is kept in the tab, not in Brain** (`kept_form`), and goes when it is listed. A half-typed name is no fact.
    *Fallback:* the browser asks before he leaves.
38. **Nothing marks the setup as finished** (P8-04k). Pronto reads the records each time, so it is right a year later too, and reaching it
    changes nothing. The first run ends when Brain has an owner, as Q-60's default has it. *Fallback:* Pronto records that he
    finished, and Início asks until then.
39. **Pronto says a thing works only when something showed it**, with the day: an agent's last test that ended well, a token's last use, a
    source's reading, the memory server's answer as the page opens. A step that asks nothing has no ✓, since nothing was checked.
    *Fallback:* every step he went through has a ✓.
40. **The three first things are ones he can do.** The pick's "Solte uma reunião" is "Traga", as Documentos takes a file by its place, not only by a drop;
    and on a screen with no keys "Segure Shift" gives way to Início. *Fallback:* the pick's three, everywhere.

## Consequences

- Nothing to migrate, and nothing to repair when Configurações undoes what a step did: the step is missing again.
- A step appears in the frame when its row lands and never before (N-13), so between P8-04a and P8-04k the wizard ended
  early, at Início. P8-04k gave it its end.
