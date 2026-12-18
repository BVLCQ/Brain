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
   - Se o Brain recusa uma parte, o artefato ou qualquer fato, nada fica gravado: o erro diz qual fato (`facts/2/…`).
     Corrija e grave tudo de novo.
7. Depois do artefato e dos fatos do original, marque-o como processado com `brain_inbox.archive`. Um original que não
   vira artefato (repetido, ruído, uma leitura vazia) sai com `brain_inbox.discard`, sempre com o motivo.
8. Só o Brain numera: nunca escreva um código que ele não devolveu.

## Tarefas

- A lista: `mine` se é do dono do Brain, `waiting` se é de outra pessoa que deve a ele, `watching` se é só contexto.
- Ligue o que bloqueia e o que destrava quando o texto ligar uma tarefa a outra, o projeto ou o entregável quando o
  assunto casar, e o esforço quando alguém disse um tempo.
- **O prazo de toda tarefa nova `mine` ou `waiting` é decisão sua.** O texto diz o prazo: prazo firme. Não diz: sugira
  pelo contexto, marcado como sugerido e com o porquê (o método está no prompt `todo`, em *Sugerir prazo*). Sem base
  nenhuma: sem prazo, com o motivo. `watching` não leva prazo.
- **Não feche** uma tarefa porque o texto "parece" resolvê-la: proponha o fecho com `brain_review.propose`, com a
  evidência.

### Duplicadas

Antes de abrir, compare com as abertas pelo título (`brain_tasks.dupes`). O mesmo pedido costuma chegar por reunião,
Slack e Jira, e a mesma coisa não vira duas tarefas:

- é a mesma: não abra; acrescente o que veio de novo na que existe (`brain_tasks.update`), com a fonte;
- é outra: abra (`brain_tasks.open`). Se o Brain recusar por parecida demais e você julgou que é outra, diga isso na
  chamada, com o seu motivo.

No fim, `brain_tasks.dupes` sem título lista os pares abertos que ninguém julgou. Julgue cada par pelo sentido (o Brain
só aponta palavras em comum):

- não são a mesma: `brain_tasks.not_dup`, com o motivo;
- uma já cobre a outra, ou as duas têm pedaços: `brain_review.propose`, dizendo qual sai, qual fica e por quê (fica a
  mais antiga, a mais completa ou a que tem link e projeto).

O Brain não descarta nem une tarefas sozinho: é uma proposta, e o dono decide. Com o sim literal dele nesta conversa:
`brain_review.accept` com o `quote`. O aceite já une ou descarta (ao unir, pessoas, link, o prazo firme mais cedo e os
bloqueios passam para a que fica): não chame mais nada depois. Uma proposta recusada não volta sem evidência nova. Sem o
dono na conversa, só proponha.

## Portfólio

Ao extrair dores, ineficiências ou ideias de melhoria:

- **Oportunidade:** `brain_portfolio.opportunities_add`, com a área, o problema, a sugestão, a proveniência e a fonte. O
  Brain avisa de uma parecida: se é a mesma ideia, some a evidência (`brain_portfolio.opportunities_evidence`); se é
  nova, diga isso na chamada. Você só cria no estágio `ideia`: nunca mova o estágio, nunca grave um ICE como firme
  (sugerir é a triagem do prompt `opportunity`) e nunca promova.
- **Processo citado e sem ficha:** confira com `brain_search` e cadastre com `brain_portfolio.processes_add`, só com o
  que o texto afirma. Recorrência, duração e responsável que não constam ficam vazios: lacuna é informação.
- A área precisa existir. Se não existe, pergunte ao dono; não a invente.
- Um link do Drive sobre uma oportunidade (um documento, uma planilha, uma apresentação citados): `brain_portfolio.doc_link`,
  com o tipo e a fonte. Na dúvida sobre qual oportunidade, pergunte.

## Recibo

Umas 5 linhas por original: o tipo, quantas extrações, as menções, o que pareceu estranho. Termine com quantos originais
restam, as duplicadas propostas e os pares julgados diferentes, e as perguntas abertas (`ASK-####`).
