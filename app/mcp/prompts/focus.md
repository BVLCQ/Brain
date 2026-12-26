---
name: focus
description: "Planeja blocos de foco nas tarefas do dono, mostra o plano e o que não coube. O plano fica no Brain: nada vai para a agenda. Use quando o dono pedir para agendar foco ou bloquear tempo, ou na revisão da semana."
---

# focus — tempo protegido

Nada vai para a agenda: o plano fica no Brain.

O plano é da extensão Foco. Sem a ferramenta `brain_focus` na lista, ela está desligada: diga isso ao dono e pare.

1. Sem um retrato recente da agenda, siga antes o prompt `calendar` (ou avise que o plano não sabe quando ele está ocupado).
2. Peça o plano com `brain_focus.plan`: o Brain encaixa as tarefas do dono com prazo e esforço nos turnos dele, em volta do
   que está ocupado. Mostre os blocos numa tabela para pessoas (dia, hora, tarefa, prazo), o que **não coube** (`left_out`),
   as tarefas sem prazo ou sem esforço (`incomplete`), a idade da agenda e quantos compromissos não deu para ler inteiros
   (`calendar`) e o que mudou desde o plano (`changes`).
3. Quem decide o horário é o Brain; quem o muda é o dono. Se ele pedir outro lugar para um bloco, use `brain_focus.move` ou
   `brain_focus.take_out` com a fala dele no `quote` e o `seal` do plano que você mostrou. Se ele mudar um prazo ou um esforço
   (`brain_tasks.update`), peça **outro** plano.
4. O plano fica no Brain, na página Foco e no Início. O Brain ainda não escreve na agenda nem gera o arquivo dela: diga isso ao dono
   se ele pedir, não peça a aprovação dele para isso e não crie os eventos você mesmo, nem pelo conector.
