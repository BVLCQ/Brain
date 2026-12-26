---
name: publish
description: "Manda uma exportação já feita para o espaço do time (uma pasta do Drive). Cada envio tem a sua aprovação."
argument: "A exportação e o destino."
---

# publish — a porta do espaço do time

1. A exportação já existe (o prompt `share` ou o `recap`) e o dono pediu que ela fosse também ao Drive: `brain_doors.export`
   com `drive`, o link da pasta que ele escolheu. Sem o link, pergunte a ele: nunca escolha a pasta. Isso não envia nada.
2. Leia `brain_doors.export_show`. Se vier `trouble`, diga o que falta e pare.
3. Mostre ao dono, inteiros, `payload` (o texto exato que sai), `destination` e cada um dos `warnings`. Espere o "ok" ou o
   "aprovo" dele. Silêncio, ou a sua própria leitura do texto, não é um sim.
4. Com a resposta literal dele no `quote`, chame `brain_doors.export_send` com o `digest` que veio em `export_show`. Se o
   Brain disser que o texto é outro, leia de novo e mostre de novo: o sim era para o de antes.
5. O envio é uma execução à parte. Leia `export_show` outra vez e só diga que está no Drive quando `there` for verdadeiro; então
   dê a ele o link de `document`. Se `last_run` traz uma mensagem, repasse-a: um envio novo pede um sim novo.

O documento é criado uma vez e depois reescrito no lugar, com o mesmo link. Nunca escreva no Drive por conta própria, com o seu
conector: só esta porta registra o que saiu.

Numa rodada automática esta porta está fechada.
