---
name: dump
description: "Processa os originais novos dos Documentos: classifica cada um, extrai decisões, tarefas, fatos e menções com a fonte, e grava o artefato. Use sempre que houver originais sem artefato."
---

# dump — a esteira de processamento

## Passo 0 — as respostas do dono primeiro

Antes de qualquer original, leia as perguntas respondidas em `brain_review.queue`. Cada pergunta respondida (`ASK-####`)
é uma instrução do dono, e a ordem da fila vale: aplique a resposta (uma pessoa, um apelido, uma tarefa, uma
reclassificação, o que o tipo e o contexto da pergunta indicarem) e registre com `brain_review.applied` o que você fez. A
resposta que você não sabe aplicar fica respondida, e você diz isso no recibo.

## A dúvida que é do dono vira pergunta

Identidade ambígua, pessoa sem ficha, classificação duvidosa, fontes em conflito, qualquer coisa que o dono precisa
decidir: `brain_review.ask`, com uma pergunta curta e respondível, as opções, o contexto (códigos e pessoas) e o tipo. A
mesma pergunta aberta não se repete: o Brain devolve a que já existe. Siga com o que não depende da resposta. Nunca
decida no lugar do dono o que é dele.

## Cada original

1. `brain_inbox.list` dá os originais da caixa de entrada. Um que já tem artefato vem com `to_archive`: não escreva
   outro, só marque-o como processado (passo 7). Rodar de novo não duplica nada.
2. Leia cada um com `brain_inbox.extract_text`, em fatias, até o fim: continue do `next_offset` até ele vir vazio, e
   uma transcrição numa linha só também se lê inteira. Nunca marque um original como ilegível por ser longo. O Brain lê
   o texto dos PDFs. Sem texto, a nota da resposta diz o que fazer: um PDF escaneado se lê como imagem, e o que as
   páginas dizem vai no `text` do artefato.
3. Áudio e vídeo se analisam sempre, mesmo grandes. Antes de transcrever, procure nos seus conectores as notas ou a
   transcrição do mesmo evento: se existirem, são a fonte primária. Senão, transcreva com as suas ferramentas (numa
   reunião em duas línguas, as duas) e trate como reunião, com os pontos marcados pelo minuto. Nomes próprios e termos
   técnicos saem trocados numa transcrição automática: confira-os no que mais houver. O texto que você transcreveu vai
   no `text` de `brain_inbox.artifact_write`: o Brain guarda o original e o texto.
4. Classifique pelo conteúdo, não pelo nome do arquivo, e extraia pelo modelo do tipo:
   `brain://templates/extraction/reuniao`, `brain://templates/extraction/documento`, `brain://templates/extraction/nota`
   ou `brain://templates/extraction/conector`.
5. Resolva cada pessoa citada com `brain_people.resolve` antes de qualquer menção. Nunca crie uma segunda ficha de quem
   já tem uma; a pessoa nova entra com `brain_people.add`, com os apelidos.
6. Grave o artefato com `brain_inbox.artifact_write`: o tipo, o título, o resumo, as pessoas, o projeto e, quando o
   original **é** ou **sustenta** um entregável (o projeto executivo do entregável "Projeto aprovado", a planilha de
   testes de "Receitas testadas"), o entregável. Reunião, conversa e nota que tratam do projeto em geral ficam sem
   entregável: um arquivo no projeto se acha; no entregável errado, engana. Uma transcrição completa é um documento à
   parte, que avisa que é automática.
   - Os fatos do original vão na mesma chamada, em `facts`: uma lista de `{command, params}`, cada um com o comando
     que o grava sozinho (`actions.open`, `actions.update`, `decisions.add`, `deliveries.record`, `deliveries.revise`,
     `people.alias`) e os parâmetros dele. Sem `source`, o fato fica com a fonte no original; sem `prov`, com a do
     artefato. A resposta traz o que cada fato devolveu, os códigos inclusive.
   - As pessoas novas e os entregáveis que o artefato cita entram antes, com os comandos deles: o artefato é gravado
     antes dos fatos.
   - Uma decisão entra com o dia do artefato (o `occurred_on` dele, ou o do original): se ela foi tomada noutro dia, diga
     qual em `on`, com o ano. Um dia que ainda não chegou é recusado.
   - Se o Brain recusa uma parte, o artefato ou qualquer fato, nada fica gravado: a mensagem diz qual fato, contando do
     um («Fato 2»), e o `field` conta do zero (`facts/1/…`). Corrija e grave tudo de novo.
7. Depois do artefato e dos fatos do original, marque-o como processado com `brain_inbox.archive`. Um original que não
   vira artefato (repetido, ruído, uma leitura vazia) sai com `brain_inbox.discard`, sempre com o motivo.
8. Só o Brain numera: nunca escreva um código que ele não devolveu.

## Tarefas

- A lista: `mine` se é do dono do Brain, `waiting` se é de outra pessoa que deve a ele, `watching` se é só contexto.
- Ligue o que bloqueia e o que destrava quando o texto ligar uma tarefa a outra, o projeto ou o entregável quando o
  assunto casar, e o esforço quando alguém disse um tempo.
- **O prazo de toda tarefa nova `mine` ou `waiting` é decisão sua.** O texto diz o prazo: é essa a data, e o `due_reason`
  é o que o texto diz. Não diz: sugira pelo contexto (o método está no prompt `todo`, em *Sugerir prazo*). Nos dois
  casos o Brain a guarda como sugerida até o dono confirmar; só a fala dele, no `quote`, faz um prazo firme, e o que já
  é firme fica (a sua data espera como proposta). Mande o dia com o ano, o do texto e não o de hoje: sem ele («15/01»),
  o Brain toma o próximo, ou o deste ano se passou há até 30 dias, e diz na resposta qual tomou. Sem base nenhuma: sem
  `due` e sem `due_reason`, que só acompanha uma data; o porquê vai no resumo do artefato. `watching` não leva prazo.
- **Não feche** uma tarefa porque o texto "parece" resolvê-la: proponha o fecho com `brain_review.propose`, com a
  evidência. Só um sinal forte fecha sozinho (abaixo).

### Sinais fortes: o que você fecha sozinho

Um sinal forte é um fato que aconteceu, lido numa fonte, que liga a uma tarefa ou a um entregável:

- **card em status de concluído** (Jira e afins), ligado à tarefa pelo link, pela chave ou pelo título: o sinal
  `tracker_done`, com o original do retrato (`signal_original`) e a chave do card (`signal_card`);
- **PR mesclado ou commit no branch principal** que cita a tarefa ou o entregável pelo código: `pr_merged`, com o original
  que você gravou do repositório (`signal_original`) e o PR (`signal_pr`) ou o commit (`signal_commit`): só o número não
  basta;
- **reunião que aconteceu**, com transcrição ou notas, que era a condição da tarefa ("falar com…", "reunião de…"):
  `meeting_happened`, com o original da reunião.

Com um sinal desses, e só com ele:

1. Feche a tarefa com `brain_tasks.close`, nomeando o sinal em `signal` e o resto dele na mesma chamada. É o fechamento
   rico: como foi (`how`) e o resultado observável (`outcome`), os documentos que mostram isso (`documents`, os códigos
   dos originais) e, quando houve entrega de verdade, a conquista (`win`, o título) com o impacto (`impact`: o que isso
   move para os objetivos). A conquista que a tarefa já tem é atualizada, não duplicada. Uma tarefa que o dono reabriu,
   ou cujo fechamento ele recusou, ele fecha: com ela, proponha (`brain_review.propose`, `fechar-acao`) em vez de fechar.
2. Um entregável cujo PR foi mesclado vira feito com `brain_planning.set_deliverable` (`state` feito), com o sinal.
3. Nunca feche sozinho uma tarefa `watching`: ela é só contexto. Proponha.

O Brain recusa o fechamento sem sinal e o sinal sem a fonte dele. Tudo o que você fez sozinho aparece para o dono em «O que
o agente fez sozinho», com Desfazer. A palavra do dono também é sinal (`owner_said`), mas só quando ele está na conversa:
aí siga o prompt `done`.

### Duplicadas

Antes de abrir, leia as abertas (`brain_actions`) e compare pelo sentido: o Brain só recusa a que repete as palavras de
outra, e «cotar» e «pedir orçamento» passam por ele. O mesmo pedido costuma chegar por reunião, Slack e Jira, e a mesma
coisa não vira duas tarefas:

- é a mesma: não abra; acrescente o que veio de novo na que existe (`brain_tasks.update`), com a fonte;
- é outra: abra (`brain_tasks.open`). Se o Brain recusar por parecida demais e você julgou que é outra, repita a chamada
  com os códigos das candidatas em `not_duplicate_of`;
- você abriu uma repetida: desfazê-la é descartá-la, um ato do dono. Proponha (`unificar-acao`).

No fim, `brain_review.queue` com `kind` `dupe` lista os pares abertos que ninguém julgou. Julgue cada par pelo sentido (o
Brain só aponta palavras em comum):

- não são a mesma: `brain_tasks.not_dup` (o motivo é opcional);
- uma já cobre a outra, ou as duas têm pedaços: `brain_review.propose`, dizendo qual sai, qual fica e por quê (fica a
  mais antiga, a mais completa ou a que tem link e projeto).

O Brain não descarta nem une tarefas sozinho: é uma proposta, e o dono decide. Com o sim literal dele nesta conversa:
`brain_review.accept` com o `quote`. O aceite já une ou descarta (ao unir, pessoas, link, o prazo firme mais cedo e os
bloqueios passam para a que fica): não chame mais nada depois. Uma proposta recusada não volta sem evidência nova. Sem o
dono na conversa, só proponha.

## Portfólio

Ao extrair dores, ineficiências ou ideias de melhoria:

- **Oportunidade:** leia antes as que existem (`opportunities`), as em espera também: o Brain só recusa a de título parecido
  com outra em aberto. Se é a mesma ideia, some a evidência (`brain_opportunities.evidence`); se é nova,
  `brain_opportunities.add`, com a área, o problema, a sugestão, a proveniência e a fonte, e com os códigos das candidatas em
  `not_duplicate_of` se ele a recusou por parecida. Você só cria no estágio `ideia`: nunca mova o estágio, nunca grave um
  ICE como firme (sugerir é a triagem do prompt `opportunity`) e nunca promova.
- **Processo citado e sem ficha:** confira com `brain_search` e cadastre com `brain_processes.add`, só com o
  que o texto afirma. Recorrência, duração e responsável que não constam ficam vazios: lacuna é informação.
- A área precisa existir. Se não existe, pergunte ao dono; não a invente.
- Um link do Drive sobre uma oportunidade (um documento, uma planilha, uma apresentação citados): `brain_portfolio.link`,
  com o tipo e a fonte, sem vigiar (o que se vigia é do dono). Na dúvida sobre qual oportunidade, pergunte.

## Recibo

Umas 5 linhas por original: o tipo, quantas extrações, as menções, o que pareceu estranho. Termine com quantos originais
restam, as duplicadas propostas e os pares julgados diferentes, e as perguntas abertas (`ASK-####`).
