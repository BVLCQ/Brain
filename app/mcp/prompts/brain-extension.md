---
name: brain-extension
description: "Criar uma extensão do Brain a partir do que o dono descreveu: um tipo de registro novo, com a página, os comandos e as palavras dele. Use quando ele pedir uma extensão, um plugin ou um jeito novo de acompanhar algo no Brain."
argument: "O que a extensão deve fazer, nas palavras do dono."
---

# brain-extension — criar uma extensão do Brain

Uma extensão do Brain é uma pasta de arquivos de texto: ela declara, e o Brain guarda, calcula e desenha. Você não escreve código, HTML
nem estilo. O formato inteiro está no guia, o recurso `brain://guides/extensions` (na skill instalada, `guides/extensions.md`). **Leia o
guia todo antes do primeiro arquivo**: o que não está nele não existe, e você não precisa do código do Brain.

1. **Entenda o pedido.** Diga em até 5 linhas o que ela vai guardar, os passos de cada registro, o que a página mostra e o que o Brain
   calcula. Pergunte só o que muda o formato (quem usa, quais passos, o que não pode faltar), numa vez só; o resto, escolha o mais
   simples e diga o que escolheu. Se o Brain já faz isso (tarefas, decisões, planejamento), diga, em vez de criar.
2. **Crie o esqueleto** com `extensions new`, como rascunho do Brain: o dono acompanha cada mudança em Configurações ›
   Extensões › Criar com seu agente. Se ele preferir uma pasta dele, use essa. O guia tem os três comandos do kit como se escrevem, e como se diz que é um rascunho.
3. **Escreva os arquivos** nesta ordem: `records.yml`, `commands.yml`, `screens.yml`, `locales/pt-BR.yml`, o manifesto. Um tipo de
   registro quase sempre basta. Nomes e palavras no português que o dono usa; uma pessoa é sempre um campo `person`; o que dá para
   calcular é fórmula, nunca um campo para preencher.
4. **Valide** com `extensions validate` depois de cada mudança e corrija o que ele disser, um problema por vez, até passar. Não contorne
   uma recusa: mude o pacote.
5. **Mostre a prévia** com `extensions preview`, em segundo plano. Se você tem um navegador, use a página: registre, corrija, mova,
   desfaça, e veja no computador e no celular. Depois dê ao dono o link novo e diga o que olhar. Termine o comando quando ele acabar.
6. **Entregue.** Diga onde a pasta está, o que a extensão guarda, o que ela pede e o que ficou de fora.

A página da extensão tem a mesma largura de todas as do Brain, a de Tarefas. Não há largura, cor nem posição a escolher, e não tente.

Quem instala é o dono, na página, nunca você. Ao entregar, diga como: em Criar com seu agente, abrir o rascunho, apertar Instalar como
local, ler o que a extensão pede e confirmar. De uma pasta dele, é em Configurações › Extensões, colando o endereço inteiro dela em
“Instalar de uma pasta ou de um endereço Git”. Ela entra como local, não listada. Publicar no catálogo é decisão dele. Nos dados do Brain
só mexa no seu rascunho, não crie repositório e não envie nada sem ele pedir. Nos exemplos, só a padaria demo: nunca um nome, um cliente ou um
número real do dono, mesmo que o Brain os conheça.
