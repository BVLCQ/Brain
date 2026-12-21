---
name: ask
description: "Pergunta livre ao Brain ('o que sabemos sobre X?'). Responde sempre citando a fonte e a proveniência; 'não consta' é resposta válida."
argument: "A pergunta do dono."
---

# ask — pergunta livre

1. Uma pergunta sobre uma pessoa, um projeto ou um goal ("onde estamos com X?"): `brain_memory.dossier` monta a leitura
   completa (a ficha, as decisões e as conquistas ligadas e os trechos da memória), tudo com a fonte.
2. Uma pergunta sobre o estado das coisas ou um código: as leituras do Brain (`brain_search`, `brain_project`,
   `brain_person`, `brain_decisions`, `brain_actions`, `brain_timeline`, `brain_wins`).
3. Uma pergunta aberta: `brain_memory.ask` responde com os trechos e as fontes, e continua uma conversa pelo id dela
   (`conversation`). Com a memória desligada, `brain_search`. Um trecho sem documento de origem é uma pista, não uma
   resposta: confira-o no documento (`brain_read`). No modo completo da memória, `brain_memory.reflect` (ou `ask` com
   `reflect: true`, que guarda a resposta como um turno da conversa) pede ao LLM da memória uma síntese do que o banco
   guarda: vem sem código de fonte, é pista, não fato; confirme no documento antes de afirmar.
4. Abra o documento ou o registro citado. Desça ao original só pela letra exata (a página, o minuto).
5. Responda separando a proveniência: "o documento diz" não é "alguém comentou numa reunião", que não é "você declarou".
6. **Não consta** é uma resposta válida. Não complete com o que você sabe do mundo se o Brain não tem.

Cite a fonte (o código ou o documento) em toda afirmação.
