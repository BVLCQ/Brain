# Appendix C — every v2 command path and its v3 destination

Generated from `appendix/v2-dumps/cli-tree.md` (argparse walk of Brain 2.63.4): **213** command paths, each with exactly one row.
A path with no row would fail the generator. Flags and help text of each path: `cli-tree.md`.

Fates: **command** = a domain command reachable from the UI and/or an MCP tool · **query** = a read model · **job** = runs by itself, with a button where useful ·
**rebuild** = same capability, new mechanism · **absorbed** = now automatic · **moved** = leaves the product, lives in the repository tooling ·
**dropped** = surface removed by an owner ruling (capability kept elsewhere) · **group** = parent node with no behaviour.

| Fate | Count |
|---|---:|
| command | 90 |
| query | 61 |
| group | 35 |
| job | 12 |
| rebuild | 9 |
| absorbed | 2 |
| moved | 2 |
| dropped | 2 |

The common flags of v2 write commands map as: `--by` → presence of the caller · `--prov`, `--source`, `--date`, `--actor` → tool inputs of the same name ·
`--json` → gone (tools always return structured data) · `--quote` / `--approval` → the gate (owner session), never an input an agent can fill.

| # | v2 `brain …` | Fate | v3 command / query / job | UI home (PT-BR) | MCP tool | Note |
|---:|---|---|---|---|---|---|
| 1 | `init` | rebuild | `Instance.seed (first run)` | Assistente › Início | — | seeding the vault from `template/` happens when the wizard creates or adopts an instance; never overwrites |
| 2 | `person` | group |  |  |  |  |
| 3 | `person add` | command | `people.add` | Pessoas › Nova pessoa | `person_add` |  |
| 4 | `person alias` | command | `people.alias` | Pessoa › Aliases | `person_alias` |  |
| 5 | `person update` | command | `people.update` | Pessoa › Editar | `person_update` |  |
| 6 | `person merge` | command | `people.merge` | Pessoa › Unificar (motivo) | `owner_declare` | owner only; agent proposes via question kind `identidade` |
| 7 | `person resolve` | query | `Queries::PersonResolve` | typeahead in every person field | `brain_people_resolve` | ambiguity returns candidates (`ambiguous`) |
| 8 | `person list` | query | `Queries::People` | Pessoas | `brain_person` |  |
| 9 | `action` | group |  |  |  |  |
| 10 | `action open` | command | `actions.open` | Tarefas › Nova (tecla n) | `action_open` | duplicate guard ≥ 0.6 → `duplicate_suspected` |
| 11 | `action update` | command | `actions.update` | Tarefa › editar · arrastar no quadro · prazo | `action_update` | status change by drag is `actions.update`; suggested due vs firm due kept |
| 12 | `action close` | command | `actions.close` | Tarefa › Concluir (como) | `owner_declare` | agent proposes `fechar-acao` |
| 13 | `action drop` | command | `actions.drop` | Tarefa › Descartar (motivo) | `owner_declare` | agent proposes `descartar-acao` |
| 14 | `action reopen` | command | `actions.reopen` | Tarefa › Reabrir (motivo) | `owner_declare` |  |
| 15 | `action dupes` | query | `Queries::ActionDupes` | Revisão › Possíveis duplicadas | `brain_action_dupes` |  |
| 16 | `action not-dup` | command | `actions.not_dup` | Revisão › Não é a mesma | `action_not_dup` |  |
| 17 | `action merge` | command | `actions.merge` | Revisão › Unificar (sai / fica) | — | owner only; agent proposes `unificar-acao` |
| 18 | `action show` | query | `Queries::ActionPage` | /t/TASK-#### (painel lateral) | `brain_actions` |  |
| 19 | `action list` | query | `Queries::Todo` | Tarefas (lista · quadro) | `brain_actions` |  |
| 20 | `decision` | group |  |  |  |  |
| 21 | `decision add` | command | `decisions.add` | Decisões › Nova | `decision_add` |  |
| 22 | `decision supersede` | command | `decisions.supersede` | Decisão › Substituir | `owner_declare` |  |
| 23 | `decision list` | query | `Queries::Decisions` | Decisões | `brain_decisions` |  |
| 24 | `delivery` | command | `deliveries.record` | Conquistas › Nova entrega | `delivery_record` |  |
| 25 | `artifact` | command | `artifacts.add` | — | `artifact_add` | written by `artifact_write` together with the file |
| 26 | `proposal` | group |  |  |  |  |
| 27 | `proposal add` | command | `proposals.add` | — | `proposal_add` | 8 kinds; `framework` carries the issue title and body |
| 28 | `proposal accept` | command | `proposals.accept` | Revisão › Aceitar | — | gate: owner session |
| 29 | `proposal reject` | command | `proposals.reject` | Revisão › Rejeitar (motivo) | — | gate: owner session |
| 30 | `proposal list` | query | `Queries::ReviewQueue` | Revisão | `brain_review_queue` |  |
| 31 | `review` | group |  |  |  |  |
| 32 | `review list` | query | `Queries::ReviewQueue` | Revisão (6 fontes) | `brain_review_queue` |  |
| 33 | `review accept` | command | `review.accept_batch` | Revisão › Aceitar selecionadas | — | one event per item; doors are refused in batch |
| 34 | `plan` | group |  |  |  |  |
| 35 | `plan show` | query | `Queries::PlanTree` | Planejamento | `brain_overview` |  |
| 36 | `plan deliverable` | command | `plan.set_deliverable` | checkbox do entregável | `deliverable_set` | factual state; agent needs evidence |
| 37 | `plan log` | command | `plan.log_change` | (inside the structural forms) | — | structural gate |
| 38 | `plan add-goal` | command | `plan.add_goal` | Planejamento › Novo goal | — | structural gate |
| 39 | `plan add-project` | command | `plan.add_project` | Goal › Novo projeto | — | structural gate |
| 40 | `plan edit` | command | `plan.edit` | Goal/Projeto/Entregável › Editar | — | goal/project: structural gate; deliverable: no gate |
| 41 | `plan add-deliverable` | command | `plan.add_deliverable` | Projeto › Novo entregável | — | owner |
| 42 | `area` | group |  |  |  |  |
| 43 | `area add` | command | `areas.add` | Portfólio › Áreas › Nova | `owner_declare` |  |
| 44 | `area update` | command | `areas.update` | Área › Editar | `owner_declare` |  |
| 45 | `area list` | query | `Queries::Areas` | Portfólio › Visão | `portfolio_overview` |  |
| 46 | `process` | group |  |  |  |  |
| 47 | `process add` | command | `processes.add` | Portfólio › Processos › Novo | `process_add` |  |
| 48 | `process update` | command | `processes.update` | Processo › Editar | `process_update` |  |
| 49 | `process retire` | command | `processes.retire` | Processo › Aposentar (motivo) | `owner_declare` |  |
| 50 | `process show` | query | `Queries::ProcessPage` | /p/PROC-#### | `process` |  |
| 51 | `process list` | query | `Queries::Processes` | Portfólio › Processos | `portfolio_overview` |  |
| 52 | `opportunity` | group |  |  |  |  |
| 53 | `opportunity add` | command | `opportunities.add` | Portfólio › Oportunidades › Nova | `opportunity_add` | agent: always `ideia`, `observado`, with source |
| 54 | `opportunity update` | command | `opportunities.update` | Oportunidade › Editar | `opportunity_update` |  |
| 55 | `opportunity status` | command | `opportunities.status` | Oportunidade › mover status · arrastar no funil | `owner_declare` | laterals need a reason; `em-andamento` only by promotion |
| 56 | `opportunity score` | command | `opportunities.score` | Oportunidade › ICE | `opportunity_score` | agent: suggestion with reason (rosa); owner: firm |
| 57 | `opportunity evidence` | command | `opportunities.evidence` | Oportunidade › Evidências | `opportunity_evidence` |  |
| 58 | `opportunity rubric` | query | `Portfolio::Rubric` | ICE › o que cada nota significa | `brain_ice_rubric` | single source for UI and agents |
| 59 | `opportunity promote` | command | `opportunities.promote` | Oportunidade › Promover (diff + aprovação) | — | structural gate; refused unattended |
| 60 | `opportunity show` | query | `Queries::OpportunityPage` | /o/OPP-#### | `opportunity` |  |
| 61 | `opportunity list` | query | `Queries::Opportunities` | Portfólio › Oportunidades · Matriz | `opportunities` |  |
| 62 | `doc` | group |  |  |  |  |
| 63 | `doc link` | command | `docs.link` | Processo/Oportunidade › Arquivos › Ligar | `doc_link` | `--watch` creates the `drive-doc` source |
| 64 | `doc unlink` | command | `docs.unlink` | Arquivo › Desligar | `doc_unlink` |  |
| 65 | `ask` | group |  |  |  |  |
| 66 | `ask add` | command | `questions.ask` | — | `question_ask` | same text + context returns the open question |
| 67 | `ask answer` | command | `questions.answer` | Perguntas › Responder | — | owner only; never unattended |
| 68 | `ask applied` | command | `questions.applied` | — | `question_applied` |  |
| 69 | `ask drop` | command | `questions.drop` | Perguntas › Descartar | — | owner |
| 70 | `ask list` | query | `Queries::Questions` | Perguntas | `brain_questions` | `--answered` = step 0 of dump/update |
| 71 | `oppdrive` | group |  |  |  |  |
| 72 | `oppdrive status` | query | `Doors::Oppdrive::Status` | Portfólio › Pastas no Drive | `oppdrive_plan` |  |
| 73 | `oppdrive onepager` | query | `Doors::Oppdrive::OnePager` | Oportunidade › Prévia do one-pager | `oppdrive_plan` |  |
| 74 | `oppdrive build` | query | `Doors::Oppdrive::Requests.build` | — | `oppdrive_plan` | returns the batchUpdate requests the agent sends with its Drive connector |
| 75 | `oppdrive restyle` | query | `Doors::Oppdrive::Requests.restyle` | — | `oppdrive_plan` |  |
| 76 | `oppdrive links` | query | `Doors::Oppdrive::Requests.links` | — | `oppdrive_plan` |  |
| 77 | `oppdrive sync` | command | `oppdrive.sync` | — | `oppdrive_plan` | divergence writes an ASK (`o Brain vale / o doc vale`) |
| 78 | `oppdrive synced` | command | `oppdrive.synced` | — | `oppdrive_report` |  |
| 79 | `oppdrive record` | command | `oppdrive.record` | — | `oppdrive_report` | refuses a folder outside the root, a second one-pager, a non-document source |
| 80 | `oppdrive suggested` | command | `oppdrive.suggested` | — | `oppdrive_report` |  |
| 81 | `feedback` | group |  |  |  |  |
| 82 | `feedback add` | command | `feedback.add` | Sugestões › Nova | `feedback_draft` | owner request publishes; agent drafts wait for approval |
| 83 | `feedback template` | query | `Doors::Feedback::Template` | (the form itself) | `brain_feedback_template` |  |
| 84 | `feedback revise` | command | `feedback.revise` | Sugestão › Revisar texto | `feedback_revise` | only before it became an issue |
| 85 | `feedback approve` | command | `feedback.approve` | Sugestão › Aprovar texto exato | — | gate bound to the text hash |
| 86 | `feedback push` | command | `feedback.push` | Sugestão › Publicar · Tentar de novo | — | the app calls GitHub through the outbound gateway |
| 87 | `feedback withdraw` | command | `feedback.withdraw` | Sugestão › Retirar (motivo) | `feedback_revise` | agent: only its own unpublished draft |
| 88 | `feedback retract` | command | `feedback.retract` | Sugestão › Retratar | `feedback_revise` | `withdraw`: agent may, with evidence, on its own item; `correct`: owner's exact ok |
| 89 | `feedback sync` | job | `Doors::Feedback::SyncJob` | Sugestões (estado da issue) | — | runs in the daily routine |
| 90 | `feedback pushed` | command | `feedback.pushed` | Sugestão › Já existe a issue (número/URL) | — | manual repair |
| 91 | `feedback failed` | command | `feedback.failed` | — | — | recorded automatically by the push; no manual surface |
| 92 | `feedback show` | query | `Queries::FeedbackPage` | /f/FB-#### | `brain_review_queue` |  |
| 93 | `feedback list` | query | `Queries::Feedback` | Sugestões | `brain_review_queue` |  |
| 94 | `services` | group |  |  |  |  |
| 95 | `services ensure` | job | `HindsightWatchdogJob + Services.ensure` | Saúde › Religar | — | never installs in an unattended run |
| 96 | `services status` | query | `Services.status` | Saúde · rodapé da barra lateral | `brain_health` |  |
| 97 | `progress` | command | `progress.declare` | Goal/Projeto › Declarar progresso | `owner_declare` | shown beside the computed value, never replaces it |
| 98 | `add` | command | `Ledger batch` | — | `ledger_record` | the batch tool of the pipeline; atomic |
| 99 | `validate` | query | `Ledger::Validate` | Saúde › Validar o livro-razão | `brain_health` |  |
| 100 | `status` | query | `Queries::Status` | Início · Saúde | `brain_status` |  |
| 101 | `search` | query | `Queries::Search (FTS5)` | busca global · paleta (⌘K) | `brain_search` |  |
| 102 | `query` | group |  |  |  |  |
| 103 | `query actions` | query | `Queries::Actions` | Tarefas (filtros) | `brain_query` |  |
| 104 | `query decisions` | query | `Queries::Decisions` | Decisões (filtros) | `brain_query` |  |
| 105 | `query person` | query | `Queries::PersonPage` | /pe/<id> | `brain_query` |  |
| 106 | `query entity` | query | `Queries::Entity` | any record page | `brain_query` |  |
| 107 | `query sql` | query | `Queries::Sql (read-only, ≤500 rows)` | — | `brain_query` | old index table names kept as SQL views |
| 108 | `index` | group |  |  |  |  |
| 109 | `index rebuild` | job | `Ledger::Rebuild` | Saúde › Reconstruir índice | — | the projection DB is the index |
| 110 | `index update` | absorbed | `Ledger::Writer step 7 + catch-up` | — | — | automatic |
| 111 | `index status` | query | `Ledger::Watermark` | Saúde | `brain_health` |  |
| 112 | `open` | rebuild | `launcher` | ícone do app · http://127.0.0.1:<porta> | — | first run opens the wizard, later the app |
| 113 | `render` | job | `HarvestJob + MarkdownViewsJob` | automatic; Saúde › Regenerar views | — | screens are live; Markdown views are still written to `FRESH/` |
| 114 | `files` | group |  |  |  |  |
| 115 | `files set` | command | `settings.update [open]` | Configurações › Instância › Abrir arquivos | — |  |
| 116 | `sync` | job | `HarvestJob` | automatic on file change | — |  |
| 117 | `focus` | group |  |  |  |  |
| 118 | `focus plan` | command | `focus.plan` | Foco › Planejar semana | `focus_plan` | the app computes the schedule |
| 119 | `focus approve` | command | `focus.approve` | Foco › Aprovar plano | — | gate bound to the plan hash |
| 120 | `focus apply` | command | `focus.apply` | Foco › Aplicar (ICS · Google) | — | Google refused unattended |
| 121 | `focus sync` | command | `focus.sync` | Foco › Sincronizar | `focus_sync` |  |
| 122 | `focus show` | query | `Queries::Focus` | Foco | `brain_focus` |  |
| 123 | `outbox` | group |  |  |  |  |
| 124 | `outbox draft` | command | `outbox.draft` | Mensagens › Rascunhar | `outbox_draft` | recipient must be in `[outbound].allow` |
| 125 | `outbox show` | query | `Queries::Outbox` | /m/MSG-#### | `brain_outbox` |  |
| 126 | `outbox approve` | command | `outbox.approve` | Mensagens › Aprovar texto exato | — | gate bound to the text hash |
| 127 | `outbox sent` | command | `outbox.sent` | — | `outbox_report` | only for an approved, unchanged text |
| 128 | `outbox failed` | command | `outbox.failed` | — | `outbox_report` |  |
| 129 | `outbox cancel` | command | `outbox.cancel` | Mensagens › Cancelar | — |  |
| 130 | `outbox list` | query | `Queries::Outbox` | Mensagens | `brain_outbox` |  |
| 131 | `share` | command | `share.export` | Compartilhar › Exportar | `share_export` | dated report in `vault/reports/share/`, never rewritten |
| 132 | `publish` | group |  |  |  |  |
| 133 | `publish request` | command | `publish.request` | Compartilhar › Pedir publicação | `publish_request` | destination must be in `[publish].destinations` |
| 134 | `publish approve` | command | `publish.approve` | Compartilhar › Aprovar publicação | — | gate bound to the content hash |
| 135 | `publish done` | command | `publish.done` | — | `publish_report` |  |
| 136 | `publish cancel` | command | `publish.cancel` | Compartilhar › Cancelar | — |  |
| 137 | `publish list` | query | `Queries::Shares` | Compartilhar | `brain_review_queue` |  |
| 138 | `snapshot` | command | `snapshots.save` | — | `snapshot_save` | stable key; identical hash = silence |
| 139 | `repos` | group |  |  |  |  |
| 140 | `repos pull` | command | `repos.pull` | Fontes › Ler agora | `repos_pull` | `git fetch` only; never pull, merge, checkout or write |
| 141 | `repos list` | query | `Pipeline::Repos.list` | Fontes › Repositórios | `brain_sources` |  |
| 142 | `pdf` | group |  |  |  |  |
| 143 | `pdf text` | query | `Pipeline::Extractors::Pdf.text` | pré-visualização do arquivo | `extract_pdf` | fallback chain kept |
| 144 | `pdf render` | query | `Pipeline::Extractors::Pdf.render` | — | `extract_pdf` |  |
| 145 | `video` | group |  |  |  |  |
| 146 | `video transcribe` | query | `Pipeline::Extractors::Media.transcribe` | Caixa de entrada › Transcrever | `extract_media` | on-device on macOS 26+; elsewhere reports unavailable |
| 147 | `video frames` | query | `Pipeline::Extractors::Media.frames` | — | `extract_media` |  |
| 148 | `note` | group |  |  |  |  |
| 149 | `note add` | command | `notes.add` | Nota rápida (tecla N) · em qualquer ficha | `owner_declare` |  |
| 150 | `note edit` | command | `notes.edit` | Nota › Editar (enquanto na caixa de entrada) | `owner_declare` |  |
| 151 | `note list` | query | `Queries::Notes` | Notas | `brain_inbox` |  |
| 152 | `note write` | command | `notes.write` | — | `note_write` | brief, week, derived notes; allowed unattended |
| 153 | `raw` | group |  |  |  |  |
| 154 | `raw archive` | command | `inbox.archive` | — | `inbox_archive` | move, never edit; collision → suffix `-2` |
| 155 | `raw sort` | job | `Pipeline::RawArchive.sort` | Saúde › Arrumar RAW antigo | — | one-time repair for old vaults |
| 156 | `raw where` | query | `Pipeline::RawArchive.where` | any source link | `brain_read` | old paths resolve to the type folder |
| 157 | `seed` | group |  |  |  |  |
| 158 | `seed folder` | command | `inbox.import_folder` | Assistente › Trazer histórico · Fontes › Importar pasta | — | resumable; keeps the original date |
| 159 | `doctor` | query | `Health::Checks` | Saúde | `brain_health` | every v2 check keeps its level and its fix text, rewritten to name a button |
| 160 | `memory` | group |  |  |  |  |
| 161 | `memory setup` | command | `memory.setup` | Assistente › Memória · Configurações › Memória | — | cloud consent is typed |
| 162 | `memory sync` | job | `MemorySyncJob` | Memória › Sincronizar agora | — |  |
| 163 | `memory rebuild` | command | `memory.rebuild` | Memória › Reconstruir (confirmação) | — | never automatic, never on adoption |
| 164 | `memory status` | query | `Memory::Status` | Memória | `brain_health` |  |
| 165 | `memory cost` | query | `Memory::CostMeter` | Memória › Custo do mês | `brain_health` |  |
| 166 | `memory dossier` | query | `Memory::Dossier` | Projeto/Pessoa/Goal › Onde estamos | `memory_dossier` |  |
| 167 | `memory models` | group |  |  |  |  |
| 168 | `memory models sync` | job | `Memory::MentalModels.sync` | Memória › Modelos | — | full mode |
| 169 | `memory models refresh` | job | `Memory::MentalModels.refresh` | Memória › Modelos › Atualizar | — |  |
| 170 | `memory models list` | query | `Memory::MentalModels` | Memória › Modelos | `memory_dossier` |  |
| 171 | `memory models show` | query | `Memory::MentalModels` | Memória › Modelo | `memory_dossier` |  |
| 172 | `memory providers` | group |  |  |  |  |
| 173 | `memory providers show` | query | `Memory::Providers` | Configurações › Memória › Provedores | `brain_health` | key presence only, never the value |
| 174 | `memory providers set` | command | `memory.providers.set` | Configurações › Memória › Provedores | — | the app recreates the container itself |
| 175 | `memory providers catalog` | query | `Memory::Providers::Catalog` | seletor de modelo | — | purpose `models.catalog` in the egress log |
| 176 | `memory auth` | rebuild | `Memory::Providers::Auth` | Provedores › Entrar com assinatura | — | device-code and token flows driven from the UI |
| 177 | `memory eval` | job | `Memory::Eval` | Memória › Avaliar (conjunto-ouro) | — | developer and support tool |
| 178 | `memory recall` | query | `Memory::Recall` | Perguntar · busca | `memory_recall` | one call per bank, personal first, labelled |
| 179 | `memory reflect` | query | `Memory::Reflect` | Perguntar › Refletir | `memory_reflect` | full mode |
| 180 | `memory supersede` | command | `memory.supersede` | — | `memory_supersede` |  |
| 181 | `route` | query | `Memory::Router` | Perguntar (mostra a perna usada) | `brain_route` | same logic as the hook |
| 182 | `mcp` | rebuild | `Mcp::ServerBuilder at /mcp` | Configurações › Harnesses | — | HTTP; a stdio shim remains |
| 183 | `harness` | group |  |  |  |  |
| 184 | `harness connect` | command | `harness.connect` | Configurações › Harnesses › Conectar | — | writes the agent's MCP entry and recall hook; mints a token |
| 185 | `harness disconnect` | command | `harness.disconnect` | Harness › Desconectar | — | revokes the token |
| 186 | `harness status` | query | `Harness::Status` | Configurações › Harnesses | `brain_health` |  |
| 187 | `nightly` | job | `DailyRoutineJob` | Rotina diária › Rodar agora | — | same step order; catch-up after sleep |
| 188 | `schedule` | command | `settings.update [runner]` | Rotina diária › Horário | — | no launchd or crontab entry |
| 189 | `backup` | job | `BackupJob / backup.run` | Configurações › Backup | — | door 4 |
| 190 | `update` | rebuild | `Updater` | Atualização › Atualizar agora | — | release-based; `--check` is `UpdateCheckJob` |
| 191 | `upstream` | group |  |  |  |  |
| 192 | `upstream scan` | moved | `script/data_gate (CI + pre-push hook of the v3 repo)` | — | — | door 5 becomes the repository's development process (Q26) |
| 193 | `upstream hook` | moved | `script/install_hooks` | — | — | same |
| 194 | `demo` | rebuild | `Demo.build` | Assistente › Ver uma demonstração | — | fictional instance; also the test fixture |
| 195 | `agent` | group |  |  |  |  |
| 196 | `agent allow` | command | `agent.allow` | Pergunta de permissão › Liberar · Harnesses › Permissões | — | never an outside-write tool |
| 197 | `agent permissions` | absorbed | `harness.connect` | Harnesses › Conectar | — | v3 agents need only Brain's MCP server, so there is no folder pre-authorisation |
| 198 | `migrate` | group |  |  |  |  |
| 199 | `migrate ids` | command | `ids.migrate` | Saúde › Migrar IDs antigos (prévia, backup, aprovação) | — | optional: legacy ids stay accepted forever |
| 200 | `watch` | group |  |  |  |  |
| 201 | `watch list` | query | `Watch.list` | Fontes | `brain_sources` |  |
| 202 | `watch add` | command | `watch.add` | Fontes › Adicionar | — | validated before writing |
| 203 | `watch edit` | command | `watch.edit` | Fonte › Editar | — |  |
| 204 | `watch remove` | command | `watch.remove` | Fonte › Remover | — |  |
| 205 | `watch since` | query | `Watch.since` | — | `brain_sources` | the agent never computes dates |
| 206 | `watch docs` | query | `Watch.docs` | — | `brain_sources` | one metadata lookup for all `drive-doc` sources |
| 207 | `watch folders` | query | `Watch.folders` | — | `brain_sources` |  |
| 208 | `tui` | dropped | — | — | — | ruling: "No TUI then, just renderUI" |
| 209 | `setup` | rebuild | `Onboarding` | Assistente (11 passos) | — | terminal questionnaire dropped: "No CLI" |
| 210 | `app` | group |  |  |  |  |
| 211 | `app install` | rebuild | `Installer` | created by the installer | — | app icon on macOS and Linux |
| 212 | `app uninstall` | rebuild | `Installer` | Configurações › Instância › Desinstalar | — |  |
| 213 | `serve` | dropped | — | — | — | the bridge is replaced by the Rails app; no command strings |
