---
name: process
description: "O panorama de um processo (PROC-####) ou o cadastro guiado: área, responsável, recorrência, duração, playbook, dores e maturidade. As horas por mês, o Brain calcula. Use quando o dono perguntar como algo funciona, ou citar um processo que ainda não existe."
argument: "Um termo ou o código do processo."
---

# process — um processo

## Panorama (o processo existe)

1. Achar: `brain_search` com o termo, ou a lista de processos de `portfolio_overview`. Várias possibilidades: mostre e
   pergunte. Nenhuma: vá ao cadastro.
2. Leia o processo em `process`. Os números (horas por mês, lacunas) vêm do Brain: **nunca** os calcule.
3. Na conversa, até 12 linhas:
   - o responsável e quem executa; a recorrência, a duração por execução e as **horas por mês**;
   - as ferramentas e as entradas e saídas; as dores registradas; a maturidade;
   - o playbook: ligado? lido em que data? (o Brain o relê só quando o documento muda);
   - as oportunidades ligadas (código, estágio, ICE) e as lacunas (sem playbook, sem responsável, sem recorrência ou
     duração).
4. O que não consta, não consta. Não deduza recorrência nem duração. O ICE de uma oportunidade se lê pela rubrica
   (`brain://rubric/ice`); sugerir é a triagem do prompt `opportunity`.

## Cadastro guiado (o processo não existe)

1. Resolva as pessoas com `brain_people.resolve` (ambíguo: pergunte; não consta: ofereça `brain_people.add`).
2. A **área** precisa existir. Se não existe, proponha criá-la e espere o ok do dono.
3. Pergunte só o que falta, uma coisa de cada vez: o responsável (uma pessoa), quem executa, a recorrência (o `describe`
   lista as opções; as que acontecem sob demanda ou por evento pedem quantas vezes por mês), a duração por execução
   (`45m`, `1h30m`), as ferramentas, as entradas e saídas, as dores e a maturidade de 1 a 5.
4. Grave como declaração do dono com `brain_portfolio.processes_add`, com o `quote` do que ele disse.
5. O playbook: `brain_portfolio.link`. Vigiado (`watch: true`, só um playbook ou one-pager do Drive), ele entra em Fontes
   e o Brain o relê só quando ele muda: isso é do dono, então pergunte e mande o `quote` do que ele disse; sem as palavras
   dele, ligue sem vigiar. Para tirar o link sem apagar o documento: `brain_portfolio.unlink`; o que o dono ligou, só com
   as palavras dele.

## Quando é você que cadastra (dentro do dump)

`brain_portfolio.processes_add`, com a fonte, que é obrigatória. Só o que o texto afirma; o campo sem base fica vazio (é
uma lacuna, e lacuna é informação).

Aposentar um processo é só do dono, com o motivo.
