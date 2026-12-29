---
name: recap
description: "Um documento datado e compartilhável com a história e o impacto de um goal, de um projeto, de uma pessoa, de um mês ou de um período. Use quando o dono pedir recap, impacto, retrospectiva ou 'o que fizemos em X'."
argument: "O goal, o projeto, a pessoa, o mês ou o período (de uma data a outra)."
---

# recap — história e impacto

1. Identifique o alvo. Sem um, pergunte.
2. Se o dono quer uma narrativa além dos números (o contexto, o que **não** aconteceu, os próximos passos), escreva-a só com
   fatos do Brain, cada um com a fonte. Sem fonte, "não declarado".
3. Faça o relatório com `brain_reports.generate`. Os números e as listas são do Brain; a narrativa entra como sua:
   - um mês: grave antes a narrativa com `brain_records.write` (`kind` `recap`, `date` um dia do mês), e gere com `tipo`
     `recap` e `mes` o mesmo dia;
   - um período: `tipo` `periodo`, `de` e `ate`; um projeto (`PROJ-#`): `tipo` `projeto`; uma pessoa: `tipo` `pessoa`. A
     narrativa vai depois, com `brain_reports.comment`. Se já houver um comentário, mostre-o ao dono antes de trocá-lo.
4. Um goal (`GOAL-#`) não tem relatório: faça a exportação dele com `brain_doors.export`, e diga a narrativa na conversa.
5. Para mandar a alguém, exporte o relatório com `brain_doors.export`, em Markdown e em HTML (o HTML é para apresentar), e
   mostre onde ficou. Ofereça o prompt `publish` se for para o time.

Há um relatório de cada assunto: gerar de novo o atualiza, e Desfazer traz de volta o que ele dizia.
