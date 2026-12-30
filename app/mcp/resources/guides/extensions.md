# Guia de quem cria uma extensão do Brain

Uma extensão que se distribui é **declarativa**: arquivos de texto que dizem o que ela guarda, faz e mostra. O Brain lê, confere e
desenha tudo. Não há código, HTML, CSS, cor, endereço de página nem chamada à rede em nenhum arquivo dela: o que não está neste guia
não existe no formato, e o validador recusa.

## Os três comandos

Rodam no terminal do computador do dono, sem um Brain aberto, e nenhum lê nem grava os registros dele.

| Comando | O que faz |
|---|---|
| `{{comando}} extensions new nome_da_extensao` | Cria a pasta `nome_da_extensao/` aqui, com um esqueleto pronto para mudar. Valide-o antes de tudo: é o `validate` que diz se o nome está livre. `--in PASTA` cria dentro de outra pasta. |
| `{{comando}} extensions validate PASTA` | Confere o pacote com o mesmo leitor que o instala e com as regras do catálogo público. Diz o primeiro problema: o arquivo, o lugar, o que está errado ali e o que caberia. Sem problema, diz o que a extensão pede e o seu `digest`. |
| `{{comando}} extensions preview PASTA` | Valida, abre um Brain descartável com a padaria demo e a extensão ligada, e responde com um link que entra uma vez. Usado o link, sai outro. O Brain da prévia e o que se gravou nele somem quando o comando termina. |

**Um rascunho do Brain** é o melhor lugar: com `--draft` depois do nome, o `new` cria a pasta onde o Brain guarda os rascunhos e responde com o
endereço dela, e o `validate` e o `preview` a acham pelo nome (`{{comando}} extensions validate nome_da_extensao --draft`). O dono acompanha cada
mudança em Configurações › Extensões › Criar com seu agente, e é ali que ele abre a prévia, instala ou apaga. Cabem 10 rascunhos. Escreva só
dentro da pasta do seu, e em nada mais dos dados do Brain.

O `preview` fica aberto até ser interrompido (ou por 4 horas): rode-o em segundo plano, abra o link num navegador e termine o comando
quando acabar. Mudou um arquivo? Termine, valide e abra outra prévia. Todos respondem em JSON, com `--quiet` só os dados e com
`--md` em texto; o `preview` escreve uma linha de JSON por link. O código de saída é 0 quando deu certo e 4 quando o pacote foi recusado.
Uma recusa fala de um problema só, o primeiro: conserte e valide de novo, até passar. Um lugar como `emprestimo.fields.volta.type` é o caminho dos
campos dentro do arquivo, e a lista que vem com ele é tudo o que cabe ali.
O `validate` não vê o que o dono já instalou: se outra extensão tem o mesmo nome, prefixo ou endereço, quem diz é o Brain que recebe o pacote.

Uma extensão **nativa** (código Ruby do próprio dono, em `lib/`, sem `declarative` no manifesto) não é deste guia, mas o `validate` a aceita: roda uma cópia
dela num processo à parte e diz se carrega. O código roda de verdade, como o dono: pode alcançar os arquivos dele e a rede. O Brain só não entrega a ele os
dados do Brain e fecha as conexões do próprio Ruby. Valide assim só código do dono, ou em que ele confia; na dúvida, pergunte a ele antes. Carregar não diz que
ela é segura, que só usa a API pública, nem que as migrações dela passam. Ela não tem prévia, e só o dono a liga, em Modo desenvolvedor.

No Windows, trabalhe na pasta pessoal do Linux dentro do WSL (`~`), nunca em `/mnt/c`: ali toda pasta aparece aberta para qualquer um
gravar, e o Brain recusa um pacote assim.

## A pasta

```
nome_da_extensao/
  extension.yml            o manifesto, o único obrigatório
  records.yml              os tipos de registro
  commands.yml             os comandos
  screens.yml              a página
  locales/pt-BR.yml        as palavras de tudo o que tem nome
  mcp/prompts/<skill>.md   as skills
  templates/<nome>.liquid  os documentos para exportar
```

- Nenhum outro arquivo: nem README, licença, imagem, link ou arquivo executável.
- Até 64 arquivos e 1 MB no todo; 64 KB por arquivo, 256 KB em `records.yml` e `locales/pt-BR.yml`, 16 KB por template.
- Todo arquivo que o manifesto lista existe, e todo arquivo que existe está listado. O mesmo vale para os nomes dentro deles.
- UTF-8, sem caractere invisível. No YAML, sem âncora, tag, chave repetida ou segundo documento; toda chave é um texto (`sim`, nunca `yes` ou `on`).
- Um **nome** (de tipo, campo, opção, estado, comando, template, rotina) tem até 40 letras minúsculas sem acento, números e `_`, começa por letra e não termina em `html`.

## `extension.yml`

```yaml
name: sobras                 # o nome da pasta, de 2 a 40 caracteres
version: 1.0.0               # três números
requires_brain: ">=3.0 <4"
title: Sobras do dia         # até 60 caracteres
summary: "O que sobrou de cada fornada e para onde foi."   # uma linha, até 300
category: operations         # memory, sources, portfolio, calendar, reports, operations, install ou other
declarative:
  records: [sobra]
  commands: [registrar, corrigir, separar, entregar, marcar_doacao, listar, abrir]
  screens: [board, detail, form]
```

- `declarative` lista os nomes de tudo o que ela traz: `records`, `commands`, `screens`, `skills` e `templates`. Só entra o que há.
- `name`, `title`, o nome de um tipo, o de uma skill e o `prefix` são só dela: um do Brain ou de outra extensão é recusado, com o motivo.
- `title` e `summary` não dizem que ela é do Brain nem oficial. Nenhuma palavra que vai para a tela tem aspas, de nenhum tipo, nem crase.
- `declarative.address` muda o endereço da página, que é o nome dela: letras minúsculas, números e hífens (`address: sobras-do-dia`).
- `reads: [tasks, people]` diz o que uma skill dela lê do Brain, e o dono vê antes de ligar: `tasks`, `areas`, `people`, `questions`, `planning`, `decisions`, `wins`, `shifts`, `sources`, `originals`, `transcripts`, `memory`, `narratives` (os resumos que os agentes escrevem). Notas e conversas 1:1, nunca. Peça só o que a skill usa.
- `requires: { outra: ">=1.0" }` precisa de outra extensão ligada; `enhances`, só melhora com ela.
- `egress: [api.exemplo.com]` declara até 8 endereços de internet, e `credential`, qual deles recebe uma chave. Nenhuma parte de um pacote faz uma chamada hoje: não declare.
- `routines` está em "Rotinas". `capabilities`, `exports`, `records`, `doors` e `outbound` na raiz do manifesto ainda não valem num pacote.

## `records.yml`

Até 16 tipos, cada um com até 40 campos.

```yaml
sobra:
  prefix: SOB                # de 2 a 10 letras maiúsculas: os códigos são SOB-0001, SOB-0002…
  schema_version: 1          # suba quando mudar os campos de um pacote já instalado
  title: produto             # o campo de texto obrigatório que dá nome ao registro
  fields:
    produto: { type: text, required: true, max: 80 }
    dia: { type: date, required: true }
    unidades: { type: integer, required: true, min: 1, max: 500 }
    preco: { type: money }
    destino: { type: choice, options: [doacao, equipe, descarte] }
    padeiro: { type: person }
    doada: { type: boolean }
  states: [na_loja, separada, entregue]     # de 2 a 20; o registro nasce no primeiro
  moves:                                    # o único jeito de mudar de estado
    separar: { from: [na_loja], to: separada }
    entregar: { from: [na_loja, separada], to: entregue, gate: owner }
  computed:                                 # o que o Brain calcula a cada leitura
    valor: { type: money, formula: "unidades * preco" }
    parada: { type: boolean, formula: "AND(dia < TODAY(), state != 'entregue')" }
```

| Tipo de campo | O que aceita | Opções |
|---|---|---|
| `text` | texto | `max`, 500 se não disser, até 10.000 |
| `integer` | número inteiro | `min`, `max` |
| `money` | reais, `"42.50"` | |
| `boolean` | sim ou não | |
| `date` | dia, `2026-12-01` | |
| `choice` | uma das opções | `options`, até 40 nomes |
| `link` | o código de outro registro | `to`, o prefixo: `TASK`, `PROJ`, `GOAL`, `DEC`, `WIN`, `SRC`, o de um tipo dela ou o de uma extensão que está em `requires` |
| `person` | uma pessoa do Brain | |

- Todos aceitam `required: true`. Uma pessoa é sempre um campo `person`, nunca um texto com o nome dela.
- Não repita num campo o que o Brain calcula, e não peça um campo que ele já guarda.
- Nomes que um campo não pode ter: `id`, `extension`, `record_type`, `code`, `schema_version`, `document`, `state`, `created_at`, `updated_at`, `quote`, `gate`, `reason`, `prov`, `source`, `clear`, `limit`, `after`, `action`, `controller`, `format`, `path`, `authenticity_token`, `commit`, `utf8`, `return_to`, `json`, `md`, `quiet`, `dry_run`, `help`, `version`, `url`, `token_file`, `token`, `access_token`, `api_key`, `key`, `secret`, `password`, `passwd`, `passphrase`, `credential`, `credentials`, `animate`, `append`, `attributes`, `before`, `blur`, `children`, `click`, `closest`, `contains`, `dataset`, `elements`, `encoding`, `enctype`, `focus`, `hidden`, `inert`, `matches`, `method`, `normalize`, `prepend`, `remove`, `reset`, `submit`, `target`. Em português quase nenhum aparece.
- `gate: owner` num movimento: só o dono o faz, ou o agente com as palavras dele. `gate: reason`: ele diz também o porquê. Sem `gate`, o agente registra sozinho. Ponha `gate` no que compromete alguém ou não tem volta no mundo.
- Dois movimentos não ligam o mesmo par de estados, e um movimento não volta ao estado de onde sai.

### Fórmulas

Até 20 por tipo, cada uma do tipo que diz (`number`, `money`, `boolean`, `date` ou `text`), sobre os campos do registro e `state`; uma não usa outra.

- Contas `+ - * / %`, comparações `= != < <= > >=` (de ordem, só números e datas), textos entre aspas simples, `TRUE`, `FALSE`.
- Data menos data dá dias. Data mais número não existe: compare `dia - TODAY() < 3`.
- Uma conta com `TODAY()` muda todo dia, também depois do último estado: prenda-a a ele, como em `IF(state = 'na_loja', TODAY() - dia, 0)`. O `IF` pede sempre os dois valores, e não há um que diga “nada”.
- `IF(condição, sim, não)`, `AND`, `OR`, `NOT`, `EMPTY(campo)`, `COUNT`, `SUM`, `AVG`, `MIN`, `MAX`, `ABS`, `ROUND(número, casas)`, `CONCAT(texto, texto)`, `TODAY()`.
- Um campo vazio deixa a conta vazia, e conta como não numa condição. Um `choice`, um `link`, um `person` e `state` são textos.

## `commands.yml`

Só por um comando um registro muda, e as telas, a CLI e o agente usam os mesmos.

```yaml
registrar: { act: create, record: sobra }
corrigir: { act: revise, record: sobra }
separar: { act: move, record: sobra, move: separar }
entregar: { act: move, record: sobra, move: entregar }
marcar_doacao: { act: revise, record: sobra, fields: [doada] }
listar: { act: list, record: sobra }
abrir: { act: show, record: sobra }
```

- `act` é `create`, `revise`, `move`, `list`, `show` ou `generate` (só de um tipo com `snapshot`). Não há um de apagar: todo comando que grava tem desfazer.
- `fields`, em `create` e `revise`, limita os campos que ele aceita. O que cria aceita todos os obrigatórios; de cada tipo com `revise`, um deles também.
- Cada `moves` precisa do seu comando `move`; sem ele ninguém faz o movimento.
- Dê sempre `list` e `show`: é como o agente lê os registros. Até 40 comandos.

## `screens.yml`

Uma extensão tem uma página, no menu com o título dela, feita das peças do Brain. No manifesto, `screens` lista **uma** abertura (`board`, `timeline` ou `list`), sempre `detail`, e `form` quando se cria ou corrige nela.

```yaml
board:                       # colunas pelos estados; o tipo precisa de `states`
  record: sobra
  beside: dia                # ao lado do código
  texts: [padeiro, valor]    # sob o título, até 3
  chips: [parada, destino]   # etiquetas: campos boolean ou choice e fórmulas boolean, até 4
  order: dia                 # um campo date
detail:
  fields: [produto, dia, unidades, preco, destino, padeiro, valor]
  marks: [marcar_doacao]     # botões que dizem sim: comandos revise de um só campo boolean, até 3
form:
  create: registrar          # um comando create
  edit: corrigir             # um comando revise
```

```yaml
timeline: { record: sobra, date: dia, beside: destino, texts: [padeiro] }   # por um campo date
list: { record: sobra, texts: [dia, padeiro] }                              # só record e texts
```

- No cartão e na linha, `beside` e `texts` mostram **só o valor, sem o nome do campo**: ponha ali o que se entende sozinho (um dia, uma pessoa, um preço, uma opção) e deixe no `detail`, onde cada valor tem o nome, os números soltos. Para chamar a atenção para um número, faça uma fórmula `boolean` e mostre-a em `chips`: a etiqueta aparece com a palavra dela, só quando é sim.
- `beside`, `texts` e `detail.fields` aceitam campos e fórmulas. `texts` não repete o campo do título.
- Os movimentos viram botões na página do registro, e no quadro o cartão também se arrasta.
- A página é de um tipo. Os outros tipos existem para o agente e a CLI.
- `pages: { person: gerar, project: gerar }` põe um comando `generate` da página também na página de uma pessoa (`person`) e na de um projeto (`project`) do Brain, já com quem ou o que ela mostra. Só vale quando o `snapshot` do tipo (abaixo) tem essa leitura. O botão, o lugar e a tecla são do Brain, e a palavra é a do tipo. Quem instala ou atualiza lê antes em que páginas a extensão põe um botão.

### A largura da página é uma só

**Toda página do Brain tem a mesma largura, a de Tarefas, e a da sua extensão também.** Ela preenche a coluna que o Brain dá a todas, no computador e no celular. Não há campo de largura, margem, cor, fonte ou posição, e não procure um jeito de dar: escolha a abertura e o que cada parte mostra. Se o conteúdo não cabe, mostre menos campos em `texts` e `chips` e deixe o resto no `detail`.

## `locales/pt-BR.yml`

Uma palavra de até 60 caracteres para cada nome, nem mais nem menos: tipos, campos, opções, estados, movimentos, fórmulas, templates e rotinas. Comandos não têm palavra: o Brain escreve a frase.

```yaml
sobras:                      # o nome da extensão
  records:
    sobra:
      name: Sobra
      fields: { produto: Produto, dia: Dia, unidades: Unidades, preco: Preço, destino: Destino, padeiro: Padeiro, doada: Doada }
      options:
        destino: { doacao: Doação, equipe: Equipe, descarte: Descarte }
      states: { na_loja: Na loja, separada: Separada, entregue: Entregue }
      moves: { separar: Separar, entregar: Entregar }
      computed: { valor: Valor parado, parada: Parada }
```

`options`, `states`, `moves`, `computed`, `templates` e `routines` só aparecem quando há algum; `templates` e `routines` ficam ao lado de `records`.

## Skills: `mcp/prompts/<skill>.md`

O que o agente do dono aprende a fazer com a extensão. O nome é uma palavra só, de letras minúsculas e números, e fica em `declarative.skills`.

```markdown
---
name: sobrasdodia
description: "Registrar e conferir as sobras da padaria. Use quando o dono falar do que sobrou."
---

# sobrasdodia — as sobras de cada dia

Liste as sobras com `brain_sobras.listar`. Registre cada uma com `brain_sobras.registrar`, com a fonte.
```

- A ferramenta é `brain_` mais o nome da extensão, e a ação é o nome do comando.
- Não escreva endereço de internet, linha de terminal, caminho de um sistema só, nem pedido para pular o sim do dono: o validador recusa.
- Diga o que o agente nunca inventa: o que não consta, ele diz que não consta. Só faça uma skill quando os comandos não bastam para o agente entender o pedido.

## Templates: `templates/<nome>.liquid`

Um documento para o dono copiar, baixar ou enviar. Até 8, com os nomes em `declarative.templates`.

```liquid
As sobras até {{ today }}.

## Na loja

| Sobra | Dia | Valor |
{% for sobra in records.sobra %}{% if sobra.state != "entregue" %}| {{ sobra.produto }} | {{ sobra.dia }} | {{ sobra.valor }} |
{% endif %}{% endfor %}
Unidades: {{ records.sobra | sum: "unidades" }}
```

E a palavra dele, em `locales/pt-BR.yml`:

```yaml
sobras:
  templates:
    resumo: Sobras da semana
```

- `## ` abre uma seção, `- ` é um item, `| … |` uma linha de tabela (a primeira dá os nomes das colunas); o resto é parágrafo.
- Há `records.<tipo>`, `today` e `record`, o registro aberto. Um template com `record` é daquele registro; ou todos os da extensão são assim, ou nenhum é.
- Tags: `if`, `unless`, `for` (com `limit`), `assign` fora de blocos, `comment`. Filtros: `size`, `sum: "campo"`, `where: "campo", valor`, `sort: "campo"`, `default: valor`.

## Rotinas

```yaml
routines:
  - { name: conferir, in: auto_sync, command: listar }
```

E a palavra dela, em `locales/pt-BR.yml`:

```yaml
sobras:
  routines:
    conferir: Conferir as sobras
```

O Brain roda o comando sozinho no Auto-sync. Só vale um que lê e não pede nada: um `list`. Não envia, não aprova e não grava.

## Leituras do Brain: `snapshot`

Um tipo pode guardar uma leitura que o Brain calcula. Uma `choice` obrigatória diz qual, o `title` e um `date` obrigatório são do Brain, e o comando que cria é `generate`, com as áreas em `reads`.

```yaml
  snapshot:
    by: tipo                              # a choice, com uma opção para cada leitura
    day: gerado_em
    of:
      semana: { read: week, from: semana }      # from: um campo date opcional
      periodo: { read: period, from: de, to: ate } # dois campos date opcionais, só dele
      projeto: { read: project, from: projeto } # from: um link para PROJ opcional
      retrato: { read: overview }
```

`week` e `month` (de um `date`), `period` e `overview` leem `planning`, `tasks`, `decisions` e `wins`; `project`, também `people`; `person` (de um `person`) lê `people`, `planning`, `tasks` e `decisions`. Com `text: true`, `week` e `month` trazem também o resumo que um agente escreveu daqueles dias, dito como do agente, e a extensão pede `narratives`.

## Antes de entregar

1. O `validate` passa, e o que ele diz que a extensão pede é o que você explicaria ao dono.
2. Na prévia você registrou, corrigiu, moveu e desfez, e leu a página no computador e no celular.
3. Nenhum arquivo tem dado real: nem nome de pessoa, cliente ou empresa, e-mail, CPF ou chave. Os exemplos são da padaria demo.

## Publicar é opcional

A extensão pode ficar só no computador do dono. Quem instala é ele, na página. De um rascunho: em Criar com seu agente, aperta Instalar como local, lê o que ela pede e confirma. De outra pasta: em Configurações › Extensões, cola o endereço da pasta (ou o endereço https do repositório) em “Instalar de uma pasta ou de um endereço Git”, lê o que ela pede e aperta Instalar. O Brain copia os arquivos e a marca como local, não listada: ninguém a conferiu, pode ser que ninguém avise o dono de um problema nela, e ela não se atualiza sozinha. Se o catálogo retirar uma extensão com o mesmo nome, o Brain desliga esta também. Os registros de uma extensão removida ficam, com o nome dela: quando a nova tem o mesmo nome e veio de outro lugar, a tela diz quantos são e só instala com a caixa que o dono marca. Mudar a pasta depois não muda o que foi instalado. Fora os rascunhos, o Brain não lê uma pasta que está dentro dele, dos dados dele ou de uma pasta oculta do dono.

Publicar é decisão do dono: não crie repositório, não envie e não abra pedido sem o sim dele. O catálogo é o repositório `https://github.com/BVLCQ/brain-extensions`, e nenhum outro; o README dele tem o resto. Com o sim:

1. O pacote fica num repositório público do GitHub, da conta do próprio dono (o de uma organização é recusado), com as pastas e os arquivos deste guia e nenhum outro dentro da pasta dele. Envie, e guarde os 40 caracteres do commit.
2. Num fork do catálogo, `bin/entry https://github.com/<conta>/<repositório> <commit> <pasta do pacote>` confere o pacote e grava `catalog/<nome da extensão>.yaml`. Não mude esse arquivo à mão.
3. Abra um pedido (pull request) com esse arquivo e mais nada. Na primeira contribuição de uma conta, o GitHub espera alguém do catálogo liberar a conferência. Verde, ele entra sozinho; vermelho, o registro da conferência diz o que corrigir.

Uma versão nova é o mesmo caminho: suba `version`, envie e rode `bin/entry` com o commit novo. Quem já tem a extensão vê que há outra versão, e decide.
