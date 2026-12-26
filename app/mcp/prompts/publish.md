---
name: publish
description: "Manda uma exportação já feita para o espaço do time (uma pasta do Drive). Cada envio tem a sua aprovação."
argument: "A exportação e o destino."
---

# publish — a porta do espaço do time

1. A exportação já existe (o prompt `share` ou o `recap`).
2. O destino é uma pasta que o dono escolheu para esse tipo de exportação. Se não é, diga isso e pare.
3. **Pare aqui: o envio para o Drive ainda não existe neste Brain.** Diga isso ao dono. `brain_doors.export` grava só na pasta
   do computador dele: nunca o chame para enviar, nem conte uma exportação como enviada.
4. Quando o envio existir: mostre ao dono o conteúdo exato que vai sair e espere o "ok" ou o "publica".
5. Com a resposta literal dele, aprove o envio pela mesma porta, com o `quote`. O Brain envia **esse** conteúdo; se ele
   mudou depois da aprovação, nada sai, e o pedido se refaz.

Numa rodada automática esta porta está fechada.
