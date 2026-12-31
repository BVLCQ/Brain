# Brain at scale: what P10-04a measured and fixed

Measured on 2026-12-31 on generated data (`demo:scale`, no real record), at 1,000, 5,000 and 20,000 tasks, each with the decisions, documents, people, notes,
conversations, events and extension records that go with so many. P10-04b repeats it at the owner's own counts. The command is in
[`testing.md`](../engineering/testing.md) §7:

```
test/performance/scale/run 1000 5000 20000
```

**How to read the tables.** Each cell is **queries · millions of objects allocated · processor time in ms**. Before is `main` at `631c01cb6`; after is this change.
Production mode, one reading at a time, the best of five by processor time. The Mac was shared with CI and two other lanes, with a load average between 11 and 43, so a wall
time is only given where the drive is what is waited for. A difference of a few milliseconds is noise; queries and objects are not.

## Targets

Phase 2 set them ([`phase-2.md`](phase-2.md) §4).

| Target | Before | After |
|---|---|---|
| Início takes at most 1 s at 1,000 tasks | 502 ms | 43 ms; 95 ms at 20,000 |
| Início sends at most 90 queries, at any volume | **missed**: 159 at 1,000 and 1521 at 20,000 | 44 and 51 |
| Início takes at most 100 ms on the demo alone | not read again | 22 ms (44 queries), on the demo with one task more |
| the search of ⌘K, an import | no target was set | read below |

The budget of 90 had held in the suite because its data had few projects: Início sent five queries for each one.

## The pages

| What | 1,000 tasks | 5,000 | 20,000 |
|---|---|---|---|
| Início | 159 · 2.35 · 502 → **44 · 0.12 · 43** | 450 · 2.60 · 738 → **46 · 0.16 · 58** | 1521 · 3.53 · 2211 → **51 · 0.30 · 95** |
| Tarefas | 27 · 3.02 · 673 → **22 · 0.81 · 199** | 27 · 3.16 · 712 → **22 · 0.82 · 195** | 27 · 3.68 · 708 → **29 · 0.83 · 239** |
| Revisão | 22 · 2.24 · 394 → **17 · 0.04 · 10** | 22 · 2.37 · 502 → **17 · 0.04 · 12** | 22 · 2.90 · 490 → **24 · 0.04 · 13** |
| Planejamento | 41 · 2.31 · 488 → **36 · 0.10 · 35** | 41 · 2.50 · 537 → **36 · 0.16 · 49** | 41 · 3.27 · 607 → **43 · 0.41 · 106** |
| Portfólio | 28 · 2.24 · 388 → **23 · 0.04 · 12** | 28 · 2.39 · 353 → **23 · 0.05 · 14** | 28 · 2.96 · 397 → **30 · 0.11 · 30** |
| Documentos | 44 · 2.29 · 448 → **41 · 0.08 · 30** | 44 · 2.61 · 430 → **41 · 0.27 · 89** | 44 · 3.88 · 668 → **48 · 1.00 · 315** |
| Documentos, "Todos" | 36 · 2.34 · 442 → **34 · 0.11 · 28** | 45 · 2.67 · 451 → **34 · 0.18 · 50** | 45 · 3.71 · 645 → **41 · 0.18 · 59** |
| Pessoas | 33 · 2.47 · 537 → **28 · 0.05 · 16** | 33 · 5.15 · 1107 → **28 · 0.09 · 26** | 33 · 39.23 · 8118 → **35 · 0.24 · 75** |
| one person | 43 · 2.47 · 507 → **38 · 0.05 · 14** | 43 · 5.13 · 1278 → **38 · 0.05 · 14** | 43 · 39.16 · 8260 → **45 · 0.05 · 17** |
| Decisões | 29 · 2.32 · 454 → **24 · 0.12 · 26** | 29 · 2.79 · 440 → **24 · 0.46 · 99** | 29 · 4.59 · 692 → **31 · 1.73 · 432** |
| Linha do tempo | 40 · 2.36 · 440 → **35 · 0.16 · 38** | 40 · 2.76 · 426 → **35 · 0.42 · 101** | 40 · 3.99 · 622 → **42 · 1.13 · 308** |
| Perguntas | 22 · 2.25 · 398 → **17 · 0.05 · 13** | 22 · 2.46 · 364 → **17 · 0.12 · 29** | 22 · 3.27 · 464 → **24 · 0.41 · 106** |
| the activity drawer | 40 · 2.44 · 518 → **35 · 0.23 · 61** | 40 · 2.57 · 512 → **35 · 0.23 · 66** | 40 · 3.11 · 541 → **42 · 0.25 · 70** |
| Configurações | 60 · 4.46 · 835 → **55 · 0.07 · 32** | 60 · 4.71 · 965 → **55 · 0.07 · 41** | 60 · 5.72 · 972 → **62 · 0.07 · 45** |
| Saúde | 25 · 2.24 · 419 → **20 · 0.03 · 10** | 25 · 2.37 · 476 → **20 · 0.03 · 12** | 25 · 2.89 · 485 → **27 · 0.03 · 19** |
| a task with many notes (a thousand at 20,000) | 31 · 2.25 · 406 → **26 · 0.05 · 14** | 31 · 2.46 · 386 → **26 · 0.13 · 26** | 31 · 3.27 · 452 → **33 · 0.41 · 76** |
| ⌘K, a word that is found | 31 · 2.24 · 447 → **26 · 0.04 · 12** | 31 · 2.37 · 338 → **26 · 0.04 · 13** | 31 · 2.90 · 421 → **33 · 0.04 · 15** |
| ⌘K, a word that is not | 269 · 2.30 · 474 → **59 · 0.06 · 27** | 272 · 2.44 · 371 → **59 · 0.06 · 30** | 263 · 2.96 · 476 → **66 · 0.06 · 74** |

Every page has seven more queries at 20,000 because that data holds a likely duplicate and the smaller ones hold none: a pair's two tasks are read with what
they belong to, in the same seven queries for one pair or many.

## What an agent asks

| What | 1,000 tasks | 5,000 | 20,000 |
|---|---|---|---|
| the review queue (JSON) | 22 · 2.23 · 419 → **16 · 0.03 · 14** | 22 · 2.37 · 430 → **16 · 0.04 · 17** | 36 · 2.92 · 528 → **38 · 0.07 · 21** |
| `brain_overview` | 51 · 0.12 · 57 → **51 · 0.12 · 45** | 51 · 0.19 · 64 → **51 · 0.19 · 54** | 51 · 0.44 · 107 → **51 · 0.44 · 122** |
| `brain_project` | 52 · 0.10 · 45 → **48 · 0.07 · 36** | 55 · 0.21 · 77 → **51 · 0.06 · 28** | 55 · 0.66 · 184 → **51 · 0.06 · 38** |
| `brain_person` | 20 · 0.25 · 58 → **20 · 0.03 · 15** | 20 · 2.78 · 676 → **20 · 0.03 · 14** | 20 · 36.28 · 9482 → **20 · 0.03 · 16** |
| `brain_decisions` | 14 · 0.06 · 20 → **14 · 0.06 · 25** | 14 · 0.20 · 61 → **14 · 0.20 · 64** | 14 · 0.73 · 226 → **14 · 0.73 · 271** |
| `brain_actions` | 24 · 0.29 · 68 → **24 · 0.29 · 80** | 24 · 0.30 · 84 → **24 · 0.30 · 78** | 26 · 0.33 · 78 → **26 · 0.33 · 102** |
| `brain_actions`, the closed ones too | 24 · 0.35 · 81 → **26 · 0.35 · 89** | 24 · 1.66 · 381 → **24 · 1.66 · 415** | 24 · 6.56 · 1985 → **24 · 6.56 · 1896** |
| `brain_search` | 10 · 0.03 · 15 → **10 · 0.03 · 18** | 10 · 0.03 · 29 → **10 · 0.03 · 18** | 10 · 0.03 · 16 → **10 · 0.03 · 21** |
| `/hooks/recall`, a long prompt | 8 · 0.07 · 10 → **11 · 0.07 · 11** | 8 · 0.09 · 22 → **8 · 0.09 · 22** | 9 · 0.15 · 76 → **9 · 0.15 · 72** |

## The writes

None grows with the total but opening a task, which compares its title with every other: that is its job.

| What | 1,000 tasks | 5,000 | 20,000 |
|---|---|---|---|
| open a task | 29 · 0.12 · 48 → **26 · 0.04 · 36** | 29 · 0.27 · 62 → **26 · 0.06 · 40** | 29 · 0.79 · 160 → **27 · 0.12 · 50** |
| edit a task | 26 · 0.01 · 24 → **29 · 0.01 · 17** | 27 · 0.01 · 25 → **29 · 0.01 · 16** | 25 · 0.01 · 21 → **28 · 0.01 · 10** |
| close a task | 31 · 0.01 · 26 → **27 · 0.01 · 14** | 27 · 0.01 · 22 → **26 · 0.01 · 12** | 26 · 0.01 · 26 → **27 · 0.01 · 10** |
| undo a closing | 39 · 0.01 · 26 → **42 · 0.01 · 12** | 39 · 0.01 · 17 → **44 · 0.01 · 17** | 42 · 0.01 · 24 → **44 · 0.01 · 13** |
| add a decision | 21 · 0.01 · 19 → **21 · 0.01 · 10** | 21 · 0.01 · 17 → **21 · 0.01 · 7** | 20 · 0.01 · 16 → **21 · 0.01 · 7** |
| accept ten proposals at once | 98 · 0.04 · 21 → **80 · 0.04 · 18** | 80 · 0.04 · 23 → **80 · 0.04 · 18** | 80 · 0.04 · 19 → **108 · 0.04 · 14** |
| take a document in | 29 · 0.01 · 13 → **28 · 0.01 · 10** | 28 · 0.01 · 13 → **28 · 0.01 · 9** | 28 · 0.01 · 16 → **28 · 0.01 · 8** |
| purge a conversation | 10 · 0.00 · 3 → **10 · 0.00 · 3** | 10 · 0.00 · 3 → **10 · 0.00 · 3** | 16 · 0.01 · 4 → **10 · 0.00 · 3** |
| move 10 of his files into Brain | – → **280 · 0.11 · 87** | – → **–** | – → **282 · 0.11 · 92** |
| flush a commit to the drive (a moved file's) | 1 · 0.00 · 1 → **1 · 0.00 · 0** | 1 · 0.00 · 1 → **1 · 0.00 · 1** | 1 · 0.00 · 1 → **9 · 0.00 · 0** |

A flush of a commit takes 7 ms of wall time; moving ten files into Brain takes 218 ms, one 72 ms.

## The background and the start

Here a cell is **queries · processor ms · wall ms**, after the change only.

| What | 1,000 tasks | 5,000 | 20,000 |
|---|---|---|---|
| a round of Auto-sync, with no agent connected and most of its steps off | 124 · 64 · 99 | 127 · 62 · 78 | 126 · 75 · 92 |
| a backup | 91 · 268 · 1365 | 91 · 918 · 4144 | 92 · 2790 · 7140 |
| the daily repair of the search index | 135 · 57 · 57 | 500 · 192 · 194 | 1868 · 714 · 720 |
| the search index made again | 9096 · 592 · 942 | 44622 · 2253 · 2777 | 177844 · 9349 · 9953 |
| the daily check of Saúde | 88 · 49 · 56 | 88 · 116 · 126 | 94 · 411 · 429 |
| an export | 44 · 144 · 335 | 44 · 131 · 310 | 44 · 126 · 188 |
| an import of a Brain 2 of as many tasks | 16586 · 2419 · 2797 | 77787 · 10400 · 11082 | 307286 · 36006 · 36917 |

A backup, the index, the check and an import grow in line with the data, which they read whole by design; a round and an export do not grow. `bin/brain` answers its help in 282 ms, and the app loads in 2.3 s at any volume.

## What was slow, and the fix

| What | Why | Fix |
|---|---|---|
| Every page, 0.4 s of processor | the number on Revisão compared every pair of titles, on each page | the last answer is kept beside what it came from (the titles, what is compared of the open tasks, the threshold and the language) and is given only while a new read of them is the same; the pairs already judged are read on every page (`Task::Similarity.of_all`, `DuplicatePair::Scan`) |
| Início | the last movement of each project, asked one project at a time | one read for all (`Project::Movement`) |
| Pessoas, a person, `brain_person` | everything everybody ever did was loaded, for one person too | counts and the newest few in SQL; one person reads only their own |
| `brain_project`, `brain_decisions` | the whole log of decisions, filtered afterwards | filtered in SQL |
| ⌘K with nothing found | the text of each record read by itself | read together |
| Documentos | every original loaded to show the newest 200; the news read on the tab that does not show them | only those rows are read |
| a goal's page | the deliverables of each project, asked one project at a time, for the goal's progress | taken from the tree the page already has (`Goal::Page`) |
| what came out of a document; the merges of a task; the last movement | whole tables read | three indexes, which shipped before the rest (PR 496): `index_tasks_on_source_and_status`, `index_decisions_on_source` and `index_questions_on_source`; and two queries SQLite now answers from an index |

The answers are the same: on the same data of 1,000 tasks, `main` and this change gave identical duplicate pairs, similar tasks, people, goals, wins, documents and planning tree.
Tests hold it by counting. `test/integration/page_growth_test.rb` asks each page of the Core but Configurações and the first setup, and each kind of record's page, with
4 and with 12 more of the rows it lists, and expects the same queries. It does not grow the versions of a document, the messages of a question or what blocks a task.
`test/models/indexed_lookups_test.rb` and `test/models/source_indexes_test.rb` read SQLite's plans.

The numbers above were read with the tasks' index on `source` alone, before PR 496 added the status to it, and before the goal's page was fixed; they were not read again.

## What is left

These grow because the page shows everything, so the fix is a change of screen, asked in [Q-152](../plan/QUESTIONS.md):
Decisões, the news in Documentos, Perguntas, a task with a thousand notes, the owner's own page, and `brain_actions` with the closed ones.

Smaller, and left as they are:

- every page still reads all the titles once, to know whether the kept answer holds: about 10 ms at 20,000 tasks;
- Linha do tempo draws 90 days whole, 308 ms with the 23,316 rows of the generated ones;
- `/hooks/recall` loads the names of all people and projects, 72 ms with 405 people;
- taking a file in reads the names already in its month's folder.

## Not measured

- What a browser takes to draw a page. Only the server's time and the page's size were read.
- A round with an agent connected and its extensions on, and a recall with a memory server on.
- The owner's own mix of records (P10-04b), Linux and Windows.
