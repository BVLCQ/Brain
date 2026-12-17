# Contrato do Brain

Brain é o segundo cérebro do dono, neste computador. As ferramentas são agrupadas por área: cada uma recebe action e params, e a action describe lista as ações que esta conexão pode chamar, com os parâmetros de cada uma. Cite sempre a fonte e a proveniência de cada fato ([doc], [observado], [declarado] ou [sem-fonte]). «Não consta» é uma resposta válida; nunca invente. Um fato que você grava leva prov e source. Portas (o que sai do Brain para fora) e a estrutura do plano precisam do dono: repasse-as só com quote, as palavras dele, literais. A conexão é somente leitura até o dono liberar a escrita.

## Como chamar

Cada ferramenta recebe action e params; a action describe lista as ações que a sua conexão pode chamar. Os params são os da ação, com o código do registro que o caminho nomeia. Uma leitura pede o escopo read; o resto, write. Quem repassa as palavras do dono as manda em quote, literais, e só numa ação que grava. Um fato leva prov e source. Uma recusa vem com o código e o motivo, em português.

## brain_commands

### `brain_commands.list`

Lista todos os comandos: método, caminho, parâmetros, quem pode chamar, aprovação e como desfazer.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: nenhum

## brain_events

### `brain_events.undo`

Desfaz um evento pelo inverso que o registro declarou, e grava o desfazer como evento próprio; o desfazer também se desfaz.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `event_id` (o código do registro, no caminho), `reason` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto), `together` (lista)

## brain_forms

### `brain_forms.preview`

Diz o que um prazo ou uma duração digitados significam, como o servidor os lê, sem gravar nada.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `kind` (due | effort, obrigatório), `text` (texto)

## brain_health

### `brain_health.checks`

Lista as checagens de Saúde: nível, causa em palavras simples e o conserto de cada uma.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: nenhum

## brain_memory

### `brain_memory.dossier`

Monta agora o dossiê de uma pessoa, objetivo, projeto ou decisão: a ficha, as decisões e conquistas ligadas e, com a memória ligada, os trechos dos documentos ligados. Cada item traz o código da fonte.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `ref` (texto, obrigatório)

### `brain_memory.recall`

Pergunta ao Brain e devolve as partes que respondem, na ordem das pernas (registros, memória, conhecimento), cada uma com a perna, a proveniência e o código da fonte. Sem nada com fonte, a resposta é «Não consta»: nunca complete com suposição.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `question` (texto, obrigatório)

## brain_people

### `brain_people.add`

Adiciona uma pessoa. O id curto sai do nome se não vier; nome ou id que já existem são recusados.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `name` (texto, obrigatório), `slug` (texto), `aliases` (lista), `role` (texto), `relation` (texto), `email` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

## brain_planning

### `brain_planning.add_deliverable`

Adiciona um entregável a um projeto: título, prazo e peso no progresso.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `project_id` (o código do registro, no caminho), `title` (texto, obrigatório), `due` (texto), `weight` (inteiro), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

## brain_probes

### `brain_probes.create`

Registra um item na sonda de comandos.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `title` (texto, obrigatório), `note` (texto)

### `brain_probes.list`

Lista os itens da sonda de comandos.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: nenhum

## brain_records

### `brain_records.record`

Registra uma conquista: o que foi entregue, o resultado, o impacto e a evidência.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `title` (texto, obrigatório), `ref` (texto), `result` (texto), `impact` (texto), `evidence` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

## brain_review

### `brain_review.accept`

Aceita uma proposta do agente e aplica o efeito dela na tarefa (fechar, descartar, unificar, reestimar). Do dono; um agente só repassa a fala literal dele. Porta não se aceita por aqui.

- escopo write · ato do dono · portão: confirmar
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `proposal_id` (o código do registro, no caminho), `how` (texto), `effort` (texto)

### `brain_review.reject`

Rejeita uma proposta com um motivo; a mesma proposta só volta com evidência nova. Do dono.

- escopo write · ato do dono · portão: com o motivo
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `proposal_id` (o código do registro, no caminho), `reason` (texto)

### `brain_review.answer`

Responde uma pergunta do agente, com uma das opções ou com as palavras do dono (resposta livre). Só o dono responde; o Auto-sync nunca.

- escopo write · ato do dono · portão: confirmar
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `question_id` (o código do registro, no caminho), `answer` (texto, obrigatório)

### `brain_review.drop`

Descarta uma pergunta aberta ou respondida, com um motivo. Qualquer presença, menos o Auto-sync.

- escopo write · fato, com fonte · portão: com o motivo
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: não pode
- Parâmetros: `question_id` (o código do registro, no caminho), `reason` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

### `brain_review.reply`

Escreve no fio de uma pergunta aberta ou respondida: o agente pede contexto, o dono responde de volta. Responder no fio não é responder a pergunta.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `question_id` (o código do registro, no caminho), `body` (texto, obrigatório), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

### `brain_review.retract_answer`

Desfaz a resposta de uma pergunta que o agente ainda não aplicou, com um motivo; a pergunta volta a esperar o dono.

- escopo write · ato do dono · portão: com o motivo
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `question_id` (o código do registro, no caminho), `reason` (texto)

### `brain_review.accept_batch`

Aceita várias propostas de uma vez, cada uma sozinha, com o seu evento e a sua aprovação. Portas, perguntas e duplicadas ficam de fora; uma recusa não para as outras.

- escopo write · ato do dono · portão: confirmar
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `codes` (lista)

## brain_runs

### `brain_runs.cancel`

Cancela um job antes do próximo passo; o passo que está rodando termina antes.

- escopo write · ato do dono · portão: confirmar
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `run_id` (o código do registro, no caminho), `prov` (doc | observado | declarado | sem-fonte), `source` (texto)

### `brain_runs.resume`

Retoma um job interrompido (o Brain parou no meio dele) do passo em que estava.

- escopo write · ato do dono · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `run_id` (o código do registro, no caminho), `prov` (doc | observado | declarado | sem-fonte), `source` (texto)

### `brain_runs.retry`

Tenta de novo o passo em que um job parou num erro; os passos feitos não rodam de novo.

- escopo write · ato do dono · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `run_id` (o código do registro, no caminho), `prov` (doc | observado | declarado | sem-fonte), `source` (texto)

### `brain_runs.show`

Mostra um job ao vivo: cada passo, o estado e, se parou, a mensagem do erro.

- escopo read · leitura · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `id` (o código do registro, no caminho)

## brain_settings

### `brain_settings.developer_mode_off`

Desliga o modo desenvolvedor: as garantias das extensões declarativas voltam. Qualquer presença pode desligar.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: nenhum

### `brain_settings.developer_mode_on`

Liga o modo desenvolvedor (N-06), que deixa rodar extensões nativas locais. Portão de consentimento digitado: o dono digita ok; um agente que o retransmite cita o ok dele.

- escopo write · ato do dono · portão: o dono digita o ok
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: nenhum

## brain_tasks

### `brain_tasks.merge`

Une uma tarefa duplicada na que fica, que leva o que só a outra tinha. Do dono; um agente une com o sim do decisor ou propõe ao dono.

- escopo write · ato do dono · portão: confirmar
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode, com o sim de quem decide; uma rodada automática: não pode
- Parâmetros: `task_id` (o código do registro, no caminho), `into` (texto, obrigatório), `title` (texto), `reason` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

### `brain_tasks.not_dup`

Julga duas tarefas diferentes, com um motivo: o par sai da varredura de duplicadas.

- escopo write · fato, com fonte · portão: com o motivo
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `task_id` (o código do registro, no caminho), `other` (texto, obrigatório), `reason` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

### `brain_tasks.open`

Abre uma tarefa. Prazo e esforço entram como a pessoa digita (sex, +3d, 20/10, 1h30) e o servidor lê; tarefa parecida com outra é recusada.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `title` (texto, obrigatório), `list` (mine | waiting | watching), `owner` (texto), `due` (texto), `effort` (texto), `project` (texto), `priority` (normal | alta | baixa), `deliverable` (texto), `people` (lista), `link` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)

### `brain_tasks.update`

Muda campos de uma tarefa: só o que vem no pedido muda; um campo vazio limpa. O prazo tem o seu próprio registro.

- escopo write · fato, com fonte · sem portão
- Quem pode: o dono: pode; um agente repassando o dono (quote): pode; um agente: pode; uma rodada automática: pode
- Parâmetros: `id` (o código do registro, no caminho), `title` (texto), `list` (mine | waiting | watching), `owner` (texto), `due` (texto), `effort` (texto), `project` (texto), `priority` (normal | alta | baixa), `deliverable` (texto), `link` (texto), `prov` (doc | observado | declarado | sem-fonte | sistema), `source` (texto)
