---
name: person
description: "O panorama de uma pessoa: quem é, a história, os fios abertos, o que cada um deve ao outro e a última interação, num cartão de preparo para reunião. Use antes de reuniões e quando o dono perguntar sobre alguém."
argument: "O nome, o apelido ou o id curto da pessoa."
---

# person — alguém

1. `brain_people.resolve` com o nome. Ambíguo: mostre os candidatos e pare. Não consta: ofereça cadastrar
   (`brain_people.add`).
2. `brain_memory.dossier` monta a leitura atual: a ficha, as decisões e as conquistas ligadas, os trechos da memória
   e, no modo completo, a página de leitura atual do assunto, tudo com a fonte. Com a memória desligada, a ficha em
   `brain_person` e as decisões e conquistas ligadas valem.
3. Na conversa, o cartão de preparo:
   - quem é (o papel, a relação, os apelidos);
   - o que **essa pessoa deve** ao dono (`waiting`) e o que **o dono deve** a ela;
   - as decisões que ela tomou (quando, e a fonte);
   - a última interação (o documento mais recente);
   - os fios abertos: o que ficou no ar e não é tarefa.
4. Não invente o tom nem "como ela gosta de ouvir". Se não consta, não consta.
