---
name: done
description: "Fecha uma tarefa que o dono disse que acabou: como foi, o resultado e, se foi uma entrega real, a conquista. Use quando o dono disser 'fechei', 'terminei' ou 'completei' algo."
argument: "A tarefa (o código ou o que o dono disse) e como ela terminou."
---

# done — o dono declara que acabou

Isto é `declarado`: o dono disse. Com o código exato, feche direto. Com um texto vago, uma tarefa só que casa se confirma
numa linha; várias se listam; uma tarefa de outra pessoa ou antiga demais sempre se confirma.

1. Feche com `brain_tasks.close`, com como foi e o resultado observável, nas palavras do dono, e o `quote` com o que ele
   disse. A fala dele é o sinal: `signal` `owner_said`.
2. Um resultado observável numa tarefa de projeto, de entregável ou que destrava outra vira conquista na mesma chamada:
   o título em `win` e, quando ele disse, o impacto em `impact`. Os documentos que ele citou vão em `documents`. Sem
   resultado observável e sem projeto, a tarefa é operacional: fecha, sem conquista. Não invente resultado.
3. As tarefas que esta bloqueava recebem a nota de que destravaram; não fecham sozinhas.
4. Os blocos de foco futuros desta tarefa saem da agenda sozinhos.

Mostre o código, como fechou, se nasceu uma conquista e o que destravou.
