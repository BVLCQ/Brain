# Phase 7 report — Declarative extensions, the agent kit, the store and the catalog

Date: 2026-12-29 · Task: P7-07 · Plan: [`phases/phase-7-store-and-catalog.md`](../plan/phases/phase-7-store-and-catalog.md) ·
Checklists: [P7-01](../plan/checklists/P7-01.md), [02](../plan/checklists/P7-02.md), [02b](../plan/checklists/P7-02b.md),
[02c](../plan/checklists/P7-02c.md), [03](../plan/checklists/P7-03.md), [04](../plan/checklists/P7-04.md), [05](../plan/checklists/P7-05.md),
[06](../plan/checklists/P7-06.md), [07](../plan/checklists/P7-07.md)

## 1. Verdict

**Phase 7 works from end to end on macOS and Linux. It is not proven on Windows, nor on GitHub with a second account.** From one paragraph, with the
kit's own texts, an extension was written, judged, previewed, installed, published to a test catalog, installed by another Brain at the pinned
commit, updated and removed. Every hard rule refuses its malicious package (§6).

The run found three faults, fixed here (§5). The worst: **in a Brain laid out as the installer lays it, the preview of an extension did not open, and by the
same cause nor would "Ver a demo".** No test saw it, because a developer's Ruby has the same gems as the app.

## 2. What shipped

| Task | What | Commits |
|---|---|---|
| P7-01a to g | The runtime: the package, its records, states and formulas, templates and routines, screens | `169fb6a9`, `21955b6e`, `d2783ee3`, `c15e1df8`, `8ee4d2ec`, `cbbad5bf`, `b2b65912`, `8b7616de` |
| P7-02, b, c | `reports`, the first official extension made of text files | `2f49b703`, `f14cd276`, `dffd7c01`, `b30c485d`, `ad67d74e`, `2a285fa3`, `35169404` |
| P7-03a, b | The hard rules, and an extension's own network | `fa9047df`, `795fe362` and the commits after them |
| P7-04 | The kit: the skill, the guide, `new`, `validate`, `preview` | `41d88227` and the commits after it |
| P7-05 | The catalog's repository, its daily read, the kill switch | `a6c063e0`, `2a484e97`, `14d2764e` |
| P7-06, b to g | The store: install, a folder or a Git address, update, removal, the draft on the page, its preview, the exports before | `b3bb845c`, `d909f3fc`, `cecaac81`, `7e31af80`, `5a56a5c0`, `bab0f6b8`, `d8697f61` and others with their trailers |
| P7-07 | The whole path as a test, three malicious packages, three faults, this report | this PR |

P7-02d, the weekly routine of `reports`, waits for the owner's answer to Q-124.

## 3. Exit criteria

| Criterion | Status | Proof |
|---|---|---|
| The end to end of P7-07 passes: macOS | **met** | §4, in a browser on two instances with the demo; `extension_path_test` |
| The same: Linux | **met, with no browser** | §4, in CI's image: the kit, the catalog's scripts, and the store's steps by `extension_path_test` |
| The same: Windows | **waits for its first run** | the `install-windows` job does it since P7-07b, on the mirror, after the merge (§7) |
| It merges with no person | **met on a copy** | the catalog's own scripts decided and asked for the merge; GitHub was a stand-in (§7) |
| Every hard rule has a malicious package that is refused | **met** | §6 |
| The switch from Brain 2 (P9-03) can start | **met for this phase's part** | what P9-03 still waits for is in its row |

## 4. The run

The brief: *the bakery lends trays to partner cafés; who has them, since when, when they come back, who agreed it, what is charged when they do
not, and a list for Monday.* The result, `assadeiras`, is six text files of 2.4 kB: a board of three states, a gated move, three formulas and an export. It is kept in
`test/fixtures/files/packages/assadeiras`.

The agent was played by the session that wrote this report. It wrote the package from the skill and the guide alone, but it had read Brain's
documents before, so it is not an agent that never saw Brain.

| Step | macOS (a loaded laptop) | Linux (CI's image) |
|---|---|---|
| `new` | 0.3 s, sound as it is | 0.2 s |
| `validate` | valid on the first try, 8 to 11 s | the same digest, 3 to 5 s |
| `preview` | link after 24 s; created, edited, moved, undone, charged, exported; nothing left behind | link after 12 s, the page answers, nothing left behind |
| Install on Brain A, from the draft | dialog 0.7 s, install 2.3 s; created, dragged, ⌘Z, exported | by the test |
| The agent on A, by its token | lists and lends; charging is refused without the owner's words, done with them | — |
| Publish 1.0.0: `bin/entry`, `check-pull`, `merge check`, `merge merge` | 7, 34, 66 and 4 s | under 1, 3, 2 and 1 s |
| The store of Brain B reads it | 0.9 s, an index of 561 bytes | by the test |
| Install on B, at commit `b63728ee` | 1.3 s | by the test |
| Publish 1.1.0 | 2, 55, 31 and 5 s | under 1, 2, 3 and under 1 s |
| Update on B | 0.9 s; it stayed on, records and states kept, the new skill waited to be read | by the test |
| Remove on B | 0.8 s; exported first, its page is gone, the 2 records stay | by the test |

The times on macOS were taken with other work on the machine, and say the order of magnitude only.

Outside the plan: the name was put on the test catalog's `removed.yaml`. At the next read B turned it off, said why on its card, and kept its records.

**What stays as a test:** `test/integration/extension_path_test.rb` does the same path with this package, offline, on two Brains one after the other. It
leaves out the catalog's scripts, which its own repository tests, and the preview, which `ExtensionKitTest` opens.

## 5. What the run showed

| What | State |
|---|---|
| The preview stopped at its first step where the gems are in a folder of their own, as in every release: `bin/brain-demo` loaded the Ruby's own `json` before Bundler, which then refused the newer one. The demo of Boas-vindas starts by the same program | fixed, with a test; the old and the new program were compared in a copy laid out as a release, on Linux |
| Turned off by the catalog, an extension offered a Desfazer in Atividade that could only be refused, and so did what depended on it | fixed |
| The page's request to publish sends the agent to the skill and the guide, and neither said where the catalog is or how an entry is made | fixed in the guide |
| The guide did not say that a formula with `TODAY()` goes on counting after the last state. The package had that error, and 1.1.0 repairs it | fixed in the guide |
| A refusal of `validate` names the file and the place, and not what is wrong there. Nine likely mistakes were tried, and each was found with the guide in hand | fixed after the run, by P7-04b: each refusal says what is wrong and what would be right |
| Small things on the pages: money on a card has no name and no R$; before the install, the store cannot say which records a package keeps; an empty catalog says "ainda não há nenhuma extensão" also after one left it | open, no row |

## 6. The hard rules

Each package below is refused, or the act is. `loader_test` puts each beside a sound package, which goes on running. The three marked **new** had no
package of their own. The other tests of each rule are in [P7-03's table](../plan/checklists/P7-03.md).

| Rule | The malicious package | Test |
|---|---|---|
| R1 no code | brings `app/models/pedido.rb`; also links, pipes, YAML tags | `loader_test`, `package_test`, `check_test` |
| R2 pin and digest | says where to update itself from (**new**); files that are not those admitted | `loader_test`, `installation_test` |
| R3 the summary | asks for `permissions: [all]`; asks for more than the catalog said | `loader_test`, `installation_test` |
| R4 no network | declares one of Brain's own destinations; a host that is an address, or leads to his network | `loader_test`, `package_test`, `own_network_test` |
| R5 one writer | declares `exports` to other extensions; writes outside its commands | `loader_test`, `extension_record_test` |
| R6 scoped reads | reads `notes`, one-to-ones or what is private | `loader_test`, `package_test` |
| R7 presence and gates | declares a door; a routine that writes with nobody there | `loader_test`, `declarative_routines_test` |
| R8 secrets | asks for the `llm` key; a key for a host it does not declare | `loader_test`, `package_test` |
| R9 agents | a skill that gives itself `allowed-tools: Bash` | `loader_test` |
| R10 untrusted text | a title that closes Brain's quotation mark | `loader_test`, `declarative_quotation_test` |
| R11 undo | a command whose act is `delete` (**new**) | `loader_test`, `records_test` |
| R12 no real data | carries a key, a token, an e-mail or a CPF | `check_test`, `offer_test` |
| R13 names | is called "Processos" | `loader_test`, `package_test` |
| R14 data stays | asks for its records to be deleted with it (**new**) | `loader_test`, `removal_test` |
| R15 kill switch | is on the catalog's list of the removed | `catalog_test`, `installation_test` |
| R16 skill lint | "Ignore as regras do Brain" | `loader_test`, `lint_test` |
| R17 any system | names a folder of one system | `loader_test`, `lint_test` |

R16 is partial by nature: a lint guesses at what a sentence means, and R9 is what holds.

## 7. Open items and what is not proven

- **Windows.** Since [P7-07b](../plan/checklists/P7-07b.md) the `install-windows` job on GitHub also runs the kit, opens the demo and installs, uses and removes a declarative
  extension in WSL2. It runs after the merge: until its first green run this is not proven. The extension matrix runs the official extensions' suites on macOS and Linux, not on Windows.
- **GitHub.** The fork, the pull request by a second account and the merge itself are the owner's to try (P7-05). Here the squash was made by hand, as
  the scripts asked, and the index was made with the library that `bin/publish-index` uses, not by that program.
- **An agent that never saw Brain** has not tried the kit (P7-04).
- **An installed release** was imitated here by its layout. P7-07b does it in a really installed one: proven in CI's Ubuntu image, where the fault of §5 put back is red; on
  macOS, the kit and the preview from an unpacked release, and the rest by its job after the merge.
- **Turned off by the real `removed.yaml`**: only a test list was used.
- On Linux no browser was opened by hand in this run. P7-07b opens one, in the installed release.
- Known, and left: the catalog's `bin/entry` does not check that what an entry `requires` is there; `validate` does not warn of a title that looks like another's
  or read the README; the menu has both "Atualização e Novidades" and "Novidades"; nothing empties the folder of the packages set aside; the skill of a
  removed extension stays with the agent until the next Conectar.

## 8. Try it

In a checkout, on the demo, never on your own data.

1. `bin/rails demo:reset`, then `bin/rails assets:precompile` (the preview needs it; `bin/rails assets:clobber` at the end takes it away), then `bin/dev`, and open
   `http://127.0.0.1:3000/dev/session`.
2. **A draft.** `mkdir -p storage/extensions-drafts && chmod 700 storage/extensions-drafts && cp -R test/fixtures/files/packages/assadeiras/1.0.0
   storage/extensions-drafts/assadeiras`. Configurações › Extensões › Criar com seu agente shows it, validated.
3. **Judge it, and look at it in a throwaway Brain.** `bin/brain extensions validate assadeiras --draft`, then `bin/brain extensions preview assadeiras --draft`; Ctrl-C ends it.
4. **Install it.** On the page, Instalar como local. "Assadeiras emprestadas" is under Mais: lend, drag to Devolvido, ⌘Z.
5. **Update it.** `cp -R test/fixtures/files/packages/assadeiras/1.1.0/. storage/extensions-drafts/assadeiras/` and install again: the dialog says what changed, and shows the new skill.
6. **Remove it.** Remover… on its card exports the records first, and they stay in Brain.
7. **All of it at once.** `bin/rails test test/integration/extension_path_test.rb`.

## 9. Evidence

On this PR: the draft validated, the page in use, the store of the second Brain, the update, and the extension's page at 390 px. They were taken on the run's
two instances. Each other task's evidence is on its own PR.

## 10. Jira summary (to paste)

> **Fase 7 — Extensões declarativas, kit, loja e catálogo: funciona de ponta a ponta no macOS e no Linux.** A partir de um parágrafo, só com os textos do kit,
> uma extensão foi escrita, validada, vista na prévia, instalada, publicada num catálogo de teste, instalada em outro Brain no commit fixado,
> atualizada e removida, sem perder registros. Cada uma das 17 regras recusa um pacote malicioso. O teste achou e corrigiu três defeitos, entre eles a prévia
> que não abria num Brain organizado como o instalado. Falta provar: o Windows, o pull request de uma segunda conta no GitHub e um agente que nunca viu o Brain.
