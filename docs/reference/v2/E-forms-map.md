# Appendix E — the 65 v2 forms and their v3 command

Generated from `appendix/v2-dumps/forms.md` (`brainlib/forms.py`, Brain 2.63.4): **65** forms. Field tables, placeholders, hints and validation of each form are in that dump.

Seven forms exist only in the TUI in v2 (`where: tui`): `plan.log`, `note.edit`, `agent.arg`, `ask.free`, `memory.ask`, `memory.mode`, `memory.provider`. v3 has no TUI, so each gets a web home below; none is dropped.

In v3 a form is not a separate specification: it is the rendered `input` of a command (`spec/01-architecture.md` §5). The rows below say which command each v2 form becomes,
which gate replaces the typed `quote` field, and where the form opens. Rules that carry over for every form:

- every label, placeholder and hint is kept verbatim in `config/locales/pt-BR.yml`, except hints that mention a command line;
- the `quote` / `--approval` field disappears from the form: confirming the dialog **is** the approval, recorded with what was approved (hash) and the surface (`painel`);
- fields that v2 fills from the surface (`auto: surface`) are set by the server from the session, never sent by the browser;
- natural dates (`hoje · amanhã · sex · +3d · 20/10`) and durations (`90m · 2h · 1h30 · 1d`) are parsed on the server by the ports of `dates.py` and `util.py`, with a live preview next to the field;
- person, project, deliverable, goal, area and process fields are typeaheads over the projection, resolving aliases; a new person can be created inline;
- `when` conditions (a field that appears only for a given value of another) are declared on the command input and rendered by one Stimulus controller.

| # | v2 form | v2 surface | v2 command line | v2 gate | v3 command | v3 gate | Opens from | Fields |
|---:|---|---|---|---|---|---|---|---|
| 1 | `goal.new` | both | `plan add-goal {title}` | yes | `plan.add_goal` | structural | Planejamento › Novo goal | title, horizon, why, reason |
| 2 | `project.new` | both | `plan add-project {goal} {title}` | yes | `plan.add_project` | structural | Goal › Novo projeto | title, owner, reason |
| 3 | `deliverable.new` | both | `plan add-deliverable {project} {title}` |  | `plan.add_deliverable` | none | Projeto › Novo entregável | title, due, weight |
| 4 | `goal.edit` | both | `plan edit {id}` | yes | `plan.edit` | structural | Goal › Editar | title, status, horizon, why, reason |
| 5 | `project.edit` | both | `plan edit {id}` | yes | `plan.edit` | structural | Projeto › Editar | title, status, owner, reason |
| 6 | `deliverable.edit` | both | `plan edit {id}` |  | `plan.edit` | none | Entregável › Editar | title, due, weight |
| 7 | `plan.log` | tui | `plan log` | yes | `plan.log_change` | structural | inside the structural dialogs (diff + reason) | diff, reason, ev |
| 8 | `deliverable.done` | both | `plan deliverable {id} --status feito` |  | `plan.set_deliverable` | none | checkbox do entregável (evidência opcional) | ev |
| 9 | `deliverable.state` | both | `plan deliverable {id} --status {st}` |  | `plan.set_deliverable` | none | Entregável › Estado | st, ev |
| 10 | `progress.declare` | both | `progress {id} {pct}` |  | `progress.declare` | none | Goal/Projeto › Declarar progresso | pct, note |
| 11 | `share.export` | both | `share {kind} {?target}` |  | `share.export` | none | Compartilhar › Exportar | kind, target, fmt |
| 12 | `action.new` | both | `action open {title}` |  | `actions.open` | none | Nova tarefa (n) | title, due, effort, goal, project, prio, list, owner, deliv, people, blocked, unblocks, link |
| 13 | `action.edit` | both | `action update {id}` |  | `actions.update` | none | Tarefa › Editar (e) | title, due, effort, prio, goal, project, deliv, blocked, people, list, owner, note |
| 14 | `action.close` | both | `action close {id} --how {how}` |  | `actions.close` | none | Tarefa › Concluir (x) | how, outcome |
| 15 | `action.due` | both | `action update {id}` |  | `actions.update` | none | Tarefa › Prazo (d) | due |
| 16 | `action.drop` | both | `action drop {id} --reason {reason}` |  | `actions.drop` | reason | Tarefa › Descartar | reason |
| 17 | `action.merge` | both | `action merge {id} --into {into} --by owner` |  | `actions.merge` | confirm | Revisão › Unificar | into, reason |
| 18 | `action.reopen` | both | `action reopen {id} --reason {reason}` |  | `actions.reopen` | reason | Tarefa › Reabrir | reason |
| 19 | `note.add` | both | `note add` |  | `notes.add` | none | Nota rápida (N) | text, link |
| 20 | `note.edit` | tui | `note edit {path} --text {text}` |  | `notes.edit` | none | Nota › Editar | text |
| 21 | `proposal.accept` | both | `proposal accept {id} --quote {quote}` | yes | `proposals.accept` | confirm | Revisão › Aceitar | how, effort |
| 22 | `proposal.reject` | both | `proposal reject {id} --quote {quote}` |  | `proposals.reject` | reason | Revisão › Rejeitar |  |
| 23 | `ask.answer` | both | `ask answer {id} {answer} --by owner` |  | `questions.answer` | confirm | Perguntas › Responder | answer |
| 24 | `ask.drop` | both | `ask drop {id} --reason {reason}` |  | `questions.drop` | reason | Perguntas › Descartar | reason |
| 25 | `agent.arg` | tui | `—` |  | `Harness::Runner.start(prompt, argument)` | none | Pedir ao agente (⚡) › complemento | arg |
| 26 | `ask.free` | tui | `note add --text {text}` |  | `questions.answer (free text) → Harness::Runner.resume` | confirm | Perguntas › Resposta livre ao agente | text |
| 27 | `outbox.draft` | both | `outbox draft --to {to} --text {text}` |  | `outbox.draft` | none | Mensagens › Rascunhar | to, text, ref, why, channel |
| 28 | `outbox.approve` | both | `outbox approve {id} --quote {quote}` | yes | `outbox.approve` | exact text | Mensagens › Aprovar |  |
| 29 | `outbox.cancel` | both | `outbox cancel {id}` |  | `outbox.cancel` | none | Mensagens › Cancelar | reason |
| 30 | `focus.plan` | both | `focus plan --days {days}` |  | `focus.plan` | none | Foco › Planejar | days |
| 31 | `focus.approve` | both | `focus approve {id} --quote {quote}` | yes | `focus.approve` | exact plan | Foco › Aprovar |  |
| 32 | `focus.apply` | both | `focus apply {id} --mode {mode}` | yes | `focus.apply` | confirm | Foco › Aplicar | mode |
| 33 | `focus.sync` | both | `focus sync` |  | `focus.sync` | none | Foco › Sincronizar | mode |
| 34 | `publish.request` | both | `publish request {report} --to {to}` |  | `publish.request` | none | Compartilhar › Pedir publicação | report, to |
| 35 | `publish.approve` | both | `publish approve {id} --quote {quote}` | yes | `publish.approve` | exact content | Compartilhar › Aprovar |  |
| 36 | `decision.new` | both | `decision add {title}` |  | `decisions.add` | none | Decisões › Nova | title, by, goal, project, context, why |
| 37 | `decision.supersede` | both | `decision supersede {id} --reason {reason}` |  | `decisions.supersede` | reason | Decisão › Substituir | reason, by_decision |
| 38 | `delivery.new` | both | `delivery {title}` |  | `deliveries.record` | none | Conquistas › Nova | title, ref, result, impact, evidence |
| 39 | `person.new` | both | `person add {name}` |  | `people.add` | none | Pessoas › Nova | name, alias, role, rel, email |
| 40 | `person.edit` | both | `person update {id}` |  | `people.update` | none | Pessoa › Editar | name, role, rel, email |
| 41 | `person.alias` | both | `person alias {id} {*al}` |  | `people.alias` | none | Pessoa › Aliases | al |
| 42 | `person.resolve` | both | `person resolve {text}` |  | `Queries::PersonResolve` | none | typeahead / Pessoas › Quem é? | text |
| 43 | `memory.ask` | tui | `memory {mode} {q} --bank {bank}` |  | `Memory::Recall / Reflect` | none | Perguntar | q, mode, bank, tags |
| 44 | `feedback.new` | both | `feedback add {title} --kind {kind}` | yes | `feedback.add (+approve, push)` | exact text | Sugestões › Nova | kind, title, body, pub, force |
| 45 | `feedback.withdraw` | both | `feedback withdraw {id}` |  | `feedback.withdraw` | reason | Sugestão › Retirar | reason |
| 46 | `feedback.retract` | both | `feedback retract {id}` | yes | `feedback.retract` | exact text (mode correct) | Sugestão › Retratar | mode, reason, body |
| 47 | `process.new` | both | `process add {title} --by owner` |  | `processes.add` | none | Processos › Novo | title, area, owner, executors, recurrence, per_month, duration, tools, io, pain, maturity, note |
| 48 | `process.edit` | both | `process update {id} --by owner` |  | `processes.update` | none | Processo › Editar | title, area, owner, executors, recurrence, per_month, duration, tools, io, pain, maturity, note |
| 49 | `process.retire` | both | `process retire {id} --reason {reason}` |  | `processes.retire` | reason | Processo › Aposentar | reason |
| 50 | `opportunity.new` | both | `opportunity add {title} --by owner` |  | `opportunities.add` | none | Oportunidades › Nova | title, area, process, kind, problem, suggestion, gain, hours, goal, people |
| 51 | `opportunity.edit` | both | `opportunity update {id} --by owner` |  | `opportunities.update` | none | Oportunidade › Editar | title, area, process, kind, problem, suggestion, gain, hours, goal, people |
| 52 | `opportunity.status` | both | `opportunity status {id} {status}` |  | `opportunities.status` | reason (laterals) | Oportunidade › Status | status, reason |
| 53 | `opportunity.score` | both | `opportunity score {id} --impact {impact} --confidence {confidence} --ease {ease}` |  | `opportunities.score` | none | Oportunidade › ICE | impact, confidence, ease |
| 54 | `opportunity.evidence` | both | `opportunity evidence {id} --source {source}` |  | `opportunities.evidence` | none | Oportunidade › Evidência | source |
| 55 | `opportunity.promote` | both | `opportunity promote {id} --level {level}` | yes | `opportunities.promote` | structural | Oportunidade › Promover | level, goal, project, title, reason |
| 56 | `area.new` | both | `area add {slug} --by owner` |  | `areas.add` | none | Áreas › Nova | slug, name, alias, note |
| 57 | `area.edit` | both | `area update {id} --by owner` |  | `areas.update` | none | Área › Editar | name, alias, note |
| 58 | `doc.link` | both | `doc link {target} --kind {kind} --ref {ref} --by owner` |  | `docs.link` | none | Arquivos › Ligar | target, kind, ref, title, watch |
| 59 | `doc.unlink` | both | `doc unlink {target} --ref {ref} --by owner` |  | `docs.unlink` | none | Arquivo › Desligar |  |
| 60 | `watch.add` | both | `watch add {key} --kind {kind}` |  | `watch.add` | none | Fontes › Adicionar | key, note, kind, channel, user, exclude, query, folder, doc, jscope, jref, mode, cloud, path, window, other |
| 61 | `watch.edit` | both | `watch edit {key0}` |  | `watch.edit` | none | Fonte › Editar | key, note, kind, channel, user, exclude, query, folder, doc, jscope, jref, mode, cloud, path, window, enabled, other |
| 62 | `watch.remove` | both | `watch remove {key}` |  | `watch.remove` | confirm | Fonte › Remover |  |
| 63 | `open.set` | both | `files set` |  | `settings.update [open]` | none | Configurações › Abrir arquivos | mode, ide |
| 64 | `memory.mode` | tui | `memory setup --mode {mode}` | yes | `memory.setup` | confirm (+ typed consent for cloud) | Configurações › Memória › Modo | mode, provider, model, embeddings, reranker, key, emb_key, reranker_key |
| 65 | `memory.provider` | tui | `memory providers set {slot} --provider {provider}` |  | `memory.providers.set` | none | Configurações › Memória › Provedores | slot, provider, model, advanced, base_url, key, models, effort, efforts, recall, candidates |
