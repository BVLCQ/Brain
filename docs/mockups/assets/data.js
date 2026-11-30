/* Brain v3 mockups — demo data.
   100% fictional. The personal half is the "Forno & Farinha" bakery instance that
   Brain 2.63.4 builds with `brain demo` (harvested from its rendered payload).
   The team half (team tree, bands, quarantine, feed) is new in v3 and invented here
   on top of the same cast. Dates are offsets from today, so the mock never goes stale. */
(function(){
  const day = 86400000, now = new Date(); now.setHours(12,0,0,0);
  const D = n => new Date(now.getTime() + n*day);
  const iso = d => d.toISOString().slice(0,10);
  const WD = ["dom","seg","ter","qua","qui","sex","sáb"];
  const fmt = d => WD[d.getDay()] + " " + String(d.getDate()).padStart(2,"0") + "/" + String(d.getMonth()+1).padStart(2,"0");
  const short = d => String(d.getDate()).padStart(2,"0") + "/" + String(d.getMonth()+1).padStart(2,"0");

  const people = [
    {id:"voce", name:"Você (demo)", role:"Sócio-padeiro", relation:"dono do cérebro", owner:true, team:true},
    {id:"marina-demo", name:"Marina-demo", role:"Sócia, chef de confeitaria", relation:"sócia", team:true, last:-6},
    {id:"heitor-demo", name:"Heitor-demo", role:"Padeiro-chefe", relation:"par", team:true, last:-7},
    {id:"sonia-demo", name:"Sônia-demo", role:"Contadora (externa)", relation:"fornecedora", team:false, last:-2},
    {id:"caio-demo", name:"Caio-demo", role:"Empreiteiro da reforma (externo)", relation:"fornecedor", team:false, last:-3},
  ];

  const goals = [
    {id:"GOAL-1", title:"Abrir o segundo ponto da Forno & Farinha", horizon:75, pct:31, health:"em-risco", healthLabel:"em risco",
     reason:"PROJ-2.2 venceu há 1d", why:"o primeiro ponto esgotou a capacidade; o novo bairro amplia a clientela", scope:"shared", teamRef:"TGOAL-1"},
    {id:"GOAL-2", title:"Primeiro ponto sem sustos", horizon:90, pct:40, health:"em-dia", healthLabel:"em dia",
     reason:"último movimento há 4d", why:"abrir o segundo ponto não pode degradar a operação que paga as contas", scope:"shared", teamRef:"TGOAL-2"},
    {id:"GOAL-3", title:"Parceria com produtores locais", horizon:60, pct:0, health:"em-dia", healthLabel:"em dia",
     reason:"último movimento há 6d", why:"insumos frescos e história pra contar no balcão", scope:"private"},
  ];
  const projects = [
    {id:"PROJ-1", title:"Reforma do novo ponto", goal:"GOAL-1", owner:"voce", pct:25, scope:"shared", teamRef:"TPROJ-1", deliverables:[
      {id:"PROJ-1.1", title:"Projeto executivo aprovado", status:"feito", due:-8, weight:2},
      {id:"PROJ-1.2", title:"Alvenaria da esquina", status:"cancelado", due:null, weight:1},
      {id:"PROJ-1.3", title:"Reforma da galeria", status:"nao-iniciado", due:45, weight:4},
      {id:"PROJ-1.4", title:"Licença de funcionamento", status:"nao-iniciado", due:65, weight:2}]},
    {id:"PROJ-2", title:"Cardápio do novo ponto", goal:"GOAL-1", owner:"marina-demo", pct:40, scope:"shared", teamRef:"TPROJ-2", deliverables:[
      {id:"PROJ-2.1", title:"Testes de receitas", status:"feito", due:-5, weight:2},
      {id:"PROJ-2.2", title:"Cardápio e precificação", status:"nao-iniciado", due:-1, weight:3},
      {id:"PROJ-2.3", title:"Fornada noturna", status:"cancelado", due:null, weight:1}]},
    {id:"PROJ-3", title:"Padronizar processos", goal:"GOAL-2", owner:"heitor-demo", pct:40, scope:"shared", teamRef:"TPROJ-3", deliverables:[
      {id:"PROJ-3.1", title:"Manual de rotinas v1", status:"feito", due:-4, weight:2},
      {id:"PROJ-3.2", title:"Treinar a equipe no manual", status:"nao-iniciado", due:50, weight:3}]},
    {id:"PROJ-4", title:"Acordos com produtores", goal:"GOAL-3", owner:"voce", pct:0, scope:"private", deliverables:[
      {id:"PROJ-4.1", title:"Contratos com 3 produtores", status:"nao-iniciado", due:30, weight:3}]},
  ];
  const actions = [
    {id:"TASK-0002", title:"Montar cardápio com precificação", list:"mine", col:"bloqueada", due:4, effort:180, priority:"alta", project:"PROJ-2", blockedBy:["TASK-0007"], owner:"voce", prov:"observado", source:"PROCESSED/reuniao-numeros.md"},
    {id:"TASK-0003", title:"Comprar bancada fria da confeitaria", list:"mine", col:"a-fazer", due:null, effort:60, priority:"normal", project:null, owner:"voce", prov:"declarado", source:"chat"},
    {id:"TASK-0004", title:"Agendar degustação com os produtores", list:"mine", col:"a-fazer", due:12, effort:45, priority:"normal", project:"PROJ-4", owner:"voce", prov:"observado", source:"PROCESSED/1a1-marina-demo.md", dueSuggested:true, dueReason:"antes do entregável PROJ-4.1"},
    {id:"TASK-0011", title:"Pedir três orçamentos de exaustão", list:"mine", col:"fazendo", due:2, effort:90, priority:"normal", project:"PROJ-1", owner:"voce", prov:"observado", source:"PROCESSED/reuniao-numeros.md"},
    {id:"TASK-0012", title:"Revisar contrato de aluguel da galeria", list:"mine", col:"depois", due:20, effort:120, priority:"baixa", project:"PROJ-1", owner:"voce", prov:"declarado", source:"chat", parked:true},
    {id:"TASK-0001", title:"Enviar projeto executivo para a Marina-demo", list:"mine", col:"feita", due:-9, effort:90, priority:"normal", project:"PROJ-1", owner:"voce", closed:-8},
    {id:"TASK-0010", title:"Entrevistar Heitor-demo sobre fermentação natural", list:"mine", col:"feita", due:-7, effort:60, priority:"normal", project:"PROJ-3", owner:"voce", closed:-7},
    {id:"TASK-0005", title:"Entregar fechamento mensal revisado", list:"waiting", due:3, owner:"sonia-demo", age:6, project:null},
    {id:"TASK-0007", title:"Aprovar as 8 receitas novas para escala", list:"waiting", due:2, owner:"marina-demo", age:6, project:"PROJ-2"},
    {id:"TASK-0008", title:"Revisar orçamento da reforma da galeria", list:"waiting", due:-1, owner:"caio-demo", age:3, project:"PROJ-1"},
    {id:"TASK-0009", title:"Novo regulamento de exaustão da prefeitura", list:"watching", due:null, owner:"voce", project:null},
  ];
  const decisions = [
    {id:"DEC-0005", title:"Trocar a esquina pelo espaço da galeria", date:-3, by:["voce","marina-demo"], project:"PROJ-1", status:"ativa", rationale:"break-even no 9º mês (contra o 14º) e reforma de até 25 mil", supersedes:"DEC-0001", prov:"doc", scope:"shared"},
    {id:"DEC-0004", title:"Contratação temporária só depois da licença", date:-3, by:["voce"], project:"PROJ-1", status:"ativa", rationale:"", prov:"observado", scope:"shared"},
    {id:"DEC-0003", title:"Estreia do cardápio: 70% clássicas, 30% novas", date:-6, by:["marina-demo"], project:"PROJ-2", status:"ativa", rationale:"não assusta o freguês no primeiro mês; o mix troca conforme vender", prov:"observado", scope:"shared"},
    {id:"DEC-0002", title:"Forno principal do novo ponto será a lenha", date:-8, by:["voce"], project:"PROJ-1", status:"ativa", rationale:"assinatura da casa; duto orçado dentro da reforma", prov:"doc", scope:"shared"},
    {id:"DEC-0001", title:"Ponto novo fica na loja da esquina", date:-12, by:["voce","marina-demo"], project:"PROJ-1", status:"substituída", rationale:"", prov:"observado", scope:"shared"},
  ];
  const wins = [
    {id:"WIN-0002", title:"Fechamento de setembro conferido", date:-2, project:null, result:"conferido, 2 ajustes", impact:"livra a abertura de multa", scope:"private"},
    {id:"WIN-0001", title:"Manual de rotinas v1 publicado", date:-4, project:"PROJ-3", result:"14 páginas, 6 rotinas", impact:"treino da equipe nova sai 3 semanas mais rápido", scope:"shared"},
  ];
  const artifacts = [
    {id:"PROCESSED/reuniao-numeros.md", kind:"reunião", title:"Reunião de números do ponto novo", date:-3, people:["voce","marina-demo","heitor-demo"], projects:["PROJ-1"], band:"B"},
    {id:"PROCESSED/1a1-marina-demo.md", kind:"reunião", title:"1:1 com Marina-demo", date:-6, people:["voce","marina-demo"], projects:["PROJ-2","PROJ-4"], band:"X"},
    {id:"PROCESSED/fornos-pesquisa.md", kind:"documento", title:"Pesquisa: forno a lenha vs elétrico", date:-8, people:["voce"], projects:["PROJ-1"], band:"B"},
    {id:"PROCESSED/vistoria-imovel.md", kind:"reunião", title:"Vistoria do imóvel da esquina", date:-12, people:["voce","caio-demo"], projects:["PROJ-1"], band:"X"},
  ];

  /* Inbox = the one review queue ("Precisa de você"). kind decides the gate. */
  const inbox = [
    {id:"PROP-0001", kind:"proposta", gate:"confirm", title:"Dar prazo à compra da bancada fria",
     text:"A reunião de números fixou o ponto na galeria — a compra da bancada fria (TASK-0003, sem prazo) pode ganhar prazo ligado à reforma (PROJ-1.3)?",
     evidence:"PROCESSED/reuniao-numeros.md", prov:"observado", effect:"TASK-0003 ganha prazo sugerido: antes de PROJ-1.3", batch:true},
    {id:"PROP-0002", kind:"proposta", gate:"confirm", title:"Destravar “Montar cardápio com precificação”",
     text:"Marina-demo concluiu “Testes de receitas” no projeto do time (TPROJ-2). A sua TASK-0002 dependia disso. Destravar?",
     evidence:"time: TPROJ-2 · Marina-demo", prov:"equipe", effect:"TASK-0002 sai de Bloqueada para A fazer", batch:true, fromTeam:true},
    {id:"MSG-0001", kind:"mensagem", gate:"exact", title:"Mensagem para Caio-demo (Slack)",
     text:"Oi Caio-demo! O orçamento da reforma da galeria estava previsto para ontem. Consegue me mandar até amanhã? Ele define o prazo da reforma do lado de cá.",
     to:"Caio-demo", ref:"TASK-0008", why:"cobrar orçamento atrasado", sha:"9f2c41e7", door:"Porta 2 · Mensagens"},
    {id:"FOCUS-0001", kind:"foco", gate:"confirm", title:"Plano de foco da semana · 3 blocos",
     text:"3 blocos (1h45) reservados no seu calendário, só em horários livres. Cada evento leva a marca brain_focus.",
     door:"Porta 1 · Foco", sha:"4b7a0d12"},
    {id:"ASK-0001", kind:"pergunta", gate:"answer", title:"Quem é “o empreiteiro”?",
     text:"A transcrição da vistoria cita “o empreiteiro” duas vezes. É o Caio-demo ou outra pessoa?",
     options:["É o Caio-demo","É outra pessoa (vou dizer quem)"], evidence:"RAW/meetings/vistoria-imovel.md", qkind:"identidade"},
    {id:"TEAM-C-01", kind:"quarentena", gate:"confirm", title:"Fato de time em quarentena · pessoa de fora",
     text:"O orçamento da reforma da galeria está atrasado em um dia; o prazo da obra depende dele.",
     reason:"cita pessoa de fora do time (reescrito sem o nome)", band:"C", project:"TPROJ-1", expires:6, sha:"c81e728d", door:"Porta 8 · Time"},
    {id:"TEAM-C-02", kind:"quarentena", gate:"confirm", title:"Fato de time em quarentena · número confidencial",
     text:"O teto de gasto aprovado para a reforma é de 25 mil.",
     reason:"número/contrato confidencial", band:"C", project:"TPROJ-1", expires:6, sha:"eccbc87e", door:"Porta 8 · Time"},
  ];

  const focus = {id:"FOCUS-0001", status:"proposto",
    blocks:[{action:"TASK-0004", day:1, start:9, end:9.75},{action:"TASK-0011", day:1, start:11.17, end:12.67},{action:"TASK-0003", day:2, start:9, end:10}],
    busy:[{day:0,start:10,end:11,title:"Reunião (demo)"},{day:1,start:10,end:11,title:"Reunião (demo)"},{day:2,start:14,end:15.5,title:"Fornecedor (demo)"},{day:3,start:10,end:11,title:"Reunião (demo)"},{day:4,start:16,end:17,title:"Fechamento (demo)"}]};

  const areas = [{id:"producao",name:"Produção"},{id:"atendimento",name:"Atendimento"},{id:"financeiro",name:"Financeiro"}];
  const processes = [
    {id:"PROC-0001", title:"Fornada da manhã", area:"producao", owner:"heitor-demo", recurrence:"diária", minutes:180, hoursMonth:126, maturity:4, scope:"team"},
    {id:"PROC-0002", title:"Atendimento no balcão", area:"atendimento", owner:"marina-demo", recurrence:"diária", minutes:120, hoursMonth:42, maturity:2, scope:"team"},
    {id:"PROC-0003", title:"Fechamento mensal", area:"financeiro", owner:"sonia-demo", recurrence:"mensal", minutes:240, hoursMonth:4, maturity:3, scope:"private"},
  ];
  const opps = [
    {id:"OPP-0001", title:"Registrar o rendimento de cada fornada", area:"producao", process:"PROC-0001", kind:"Melhoria de processo", status:"priorizada", i:4,c:4,e:3, quadrant:"ganho rápido", hours:3, goal:"GOAL-2", problem:"o rendimento varia e ninguém sabe por quê", scope:"shared"},
    {id:"OPP-0002", title:"Planilha de pedidos antecipados", area:"atendimento", process:"PROC-0002", kind:"Melhoria de processo", status:"ideia", i:4,c:3,e:4, suggested:true, quadrant:"ganho rápido", problem:"encomendas anotadas em papel se perdem", scope:"private"},
    {id:"OPP-0003", title:"Conciliação automática do caixa", area:"financeiro", process:"PROC-0003", kind:"Melhoria de processo", status:"em-andamento", i:5,c:3,e:3, quadrant:"ganho rápido", hours:6, goal:"GOAL-2", problem:"o fechamento consome uma manhã inteira", scope:"private"},
    {id:"OPP-0004", title:"Cardápio digital no balcão", area:"atendimento", process:null, kind:"Novo processo", status:"triagem", i:3,c:4,e:5, quadrant:"ganho rápido", problem:"o freguês pergunta preço toda hora", scope:"shared"},
    {id:"OPP-0005", title:"Compra coletiva de insumos", area:"financeiro", process:null, kind:"Estruturante", status:"em-espera", i:4,c:2,e:2, quadrant:"aposta", problem:"cada ponto compra farinha separado", reason:"esperando o segundo ponto abrir", scope:"private"},
    {id:"OPP-0006", title:"Painel de desperdício", area:"producao", process:null, kind:"Melhoria de processo", status:"ideia", problem:"sobra de pães no fim do dia sem medição", scope:"private"},
  ];
  const oppStages = ["ideia","triagem","priorizada","em-andamento","piloto","validando","entregue"];
  const oppLateral = ["em-espera","descartada"];

  /* ── team half (new in v3) ── */
  const team = {
    id:"expansao", name:"Forno & Farinha · Expansão", server:"time.example.com", role:"membro", coordinator:"marina-demo", connected:true,
    members:["voce","marina-demo","heitor-demo"],
    tree:[
      {id:"TGOAL-1", title:"Abrir o segundo ponto", projects:[
        {id:"TPROJ-1", title:"Reforma do novo ponto", pct:25, lastSignal:0, contributors:2, late:0, linked:"PROJ-1",
         deliverables:[["Projeto executivo aprovado","feito"],["Reforma da galeria","nao-iniciado"],["Licença de funcionamento","nao-iniciado"]]},
        {id:"TPROJ-2", title:"Cardápio do novo ponto", pct:40, lastSignal:1, contributors:2, late:1, linked:"PROJ-2",
         deliverables:[["Testes de receitas","feito"],["Cardápio e precificação","nao-iniciado"]]}]},
      {id:"TGOAL-2", title:"Primeiro ponto sem sustos", projects:[
        {id:"TPROJ-3", title:"Padronizar processos", pct:40, lastSignal:9, contributors:1, late:0, linked:"PROJ-3",
         deliverables:[["Manual de rotinas v1","feito"],["Treinar a equipe no manual","nao-iniciado"]]},
        {id:"TPROJ-4", title:"Conciliação do caixa", pct:10, lastSignal:3, contributors:1, late:0, linked:null,
         deliverables:[["Importar extrato","em-andamento"],["Cruzar com vendas do dia","nao-iniciado"]]}]},
    ],
    /* what this instance sent up */
    shared:[
      {id:"TS-014", band:"A", kind:"entregável", text:"PROJ-1.1 Projeto executivo aprovado → feito", project:"TPROJ-1", when:0, src:"PROJ-1.1"},
      {id:"TS-013", band:"A", kind:"decisão", text:"DEC-0005 Trocar a esquina pelo espaço da galeria", project:"TPROJ-1", when:0, src:"DEC-0005"},
      {id:"TS-012", band:"A", kind:"entrega", text:"WIN-0001 Manual de rotinas v1 publicado", project:"TPROJ-3", when:-1, src:"WIN-0001"},
      {id:"TS-011", band:"B", kind:"fato", text:"O forno principal do novo ponto será a lenha; o duto entra no orçamento da reforma.", project:"TPROJ-1", when:-2, src:"PROCESSED/fornos-pesquisa.md"},
    ],
    /* band B: goes up by itself when the window closes */
    window:[
      {id:"TQ-021", band:"B", kind:"decisão", text:"O time trocou a loja da esquina pelo espaço da galeria: o ponto de equilíbrio estimado caiu do 14º para o 9º mês.", project:"TPROJ-1", src:"PROCESSED/reuniao-numeros.md", why:"reunião com 3 membros do time · confiança alta", closes:"no próximo brief (até 24 h)"},
      {id:"TQ-022", band:"B", kind:"combinado", text:"A contratação temporária só começa depois que a licença de funcionamento sair.", project:"TPROJ-1", src:"PROCESSED/reuniao-numeros.md", why:"reunião com 3 membros do time · confiança alta", closes:"no próximo brief (até 24 h)"},
    ],
    /* band X: shown only as counts, never content */
    never:[["1:1 e DMs (até 2 participantes)",2],["Notas pessoais",7],["Fichas de pessoa e perfil",5],["Ações pessoais fora de projeto vinculado",3],["Perguntas, propostas, mensagens e foco",4],["Material bruto (RAW)",11]],
    feed:[
      {when:0, text:"Marina-demo concluiu “Testes de receitas”", project:"TPROJ-2", effect:"virou a proposta PROP-0002 (destravar TASK-0002)"},
      {when:-1, text:"Decisão do time: estreia do cardápio com 70% clássicas", project:"TPROJ-2", effect:"entrou em Observando, com link"},
      {when:-3, text:"Heitor-demo publicou o Manual de rotinas v1", project:"TPROJ-3", effect:"sem efeito nas suas ações"},
    ],
    stakeholders:[
      {name:"Empreiteiro da reforma", org:"externo", role:"fornecedor", projects:["TPROJ-1"]},
      {name:"Contabilidade", org:"externo", role:"fornecedor", projects:["TPROJ-4"]},
    ],
  };

  /* memory: two banks, one recall per bank, personal first, no cross-bank ranking */
  const memory = {
    mode:"full",
    banks:[
      {id:"brain", label:"Pessoal", where:"nesta máquina", scope:"private", docs:412, facts:1830, sync:"há 2 h", state:"ok"},
      {id:"team-expansao", label:"Time · Expansão", where:"time.example.com", scope:"team", docs:96, facts:340, sync:"há 14 min", state:"ok"},
    ],
    slots:[
      {slot:"LLM (extração)", provider:"Anthropic", model:"claude-haiku", cloud:true},
      {slot:"Embeddings", provider:"Local (LM Studio)", model:"bge-m3", cloud:false},
      {slot:"Reranker", provider:"Local", model:"bge-reranker", cloud:false},
      {slot:"Decisor", provider:"Local", model:"hs-decide-1-flash", cloud:false},
    ],
    cost:{month:"US$ 2,14", ops:[["retain",1.62],["consolidação",0.31],["projeção de time",0.21]]},
    recall:{q:"por que trocamos a esquina pela galeria?", results:[
      {bank:"Pessoal", prov:"doc", ref:"DEC-0005", text:"Trocar a esquina pelo espaço da galeria — break-even no 9º mês (contra o 14º) e reforma de até 25 mil.", src:"PROCESSED/reuniao-numeros.md"},
      {bank:"Pessoal", prov:"observado", ref:"reunião de números", text:"Na reunião de números, o aluguel da galeria saiu 30% menor que o da esquina.", src:"RAW/meetings/reuniao-numeros.md"},
      {bank:"Pessoal", prov:"observado", ref:"vistoria", text:"A vistoria da esquina apontou infiltração na parede dos fundos.", src:"RAW/meetings/vistoria-imovel.md"},
      {bank:"Time · Expansão", prov:"equipe", ref:"TPROJ-1 · Marina-demo", text:"O time decidiu pela galeria porque o ponto de equilíbrio cai do 14º para o 9º mês.", src:"time: TPROJ-1"},
      {bank:"Time · Expansão", prov:"equipe", ref:"TPROJ-1 · Heitor-demo", text:"O forno a lenha cabe na galeria com um duto novo; na esquina não cabia.", src:"time: TPROJ-1"},
    ]},
  };

  /* privacy: everything that can leave this machine goes through one gateway and is listed here */
  const egress = [
    {dest:"Hindsight (banco pessoal)", host:"127.0.0.1:8888", what:"texto do vault, para indexar", leaves:false, calls:214, gate:"sempre local"},
    {dest:"LLM de extração", host:"api.anthropic.com", what:"texto do vault (só no modo completo)", leaves:true, calls:37, gate:"você ligou em Memória · modo completo", mode:"full"},
    {dest:"Embeddings", host:"127.0.0.1:1234", what:"texto do vault", leaves:false, calls:214, gate:"provedor local"},
    {dest:"Time · Expansão", host:"time.example.com", what:"estado de projetos vinculados + fatos reescritos. Nunca material bruto", leaves:true, calls:9, gate:"porta 8 ligada · faixas A e B", team:true},
    {dest:"Google Calendar", host:"googleapis.com", what:"blocos de foco aprovados", leaves:true, calls:0, gate:"porta 1 · aprovação por plano"},
    {dest:"Slack", host:"via seu agente", what:"mensagem com o texto exato que você aprovou", leaves:true, calls:0, gate:"porta 2 · aprovação por mensagem"},
    {dest:"Google Drive", host:"googleapis.com", what:"backup zip · pastas e one-pagers de oportunidade", leaves:true, calls:2, gate:"portas 4 e 6"},
    {dest:"GitHub", host:"api.github.com", what:"sugestões e bugs, sem dado seu", leaves:true, calls:0, gate:"porta 7 · guarda de texto público"},
    {dest:"Seu agente (Claude Code)", host:"provedor do agente", what:"o que o agente ler para trabalhar", leaves:true, calls:null, gate:"você escolheu o agente"},
  ];

  const health = [
    {level:"ok", title:"Livro-razão", detail:"1.204 eventos íntegros · cópia em texto em dia"},
    {level:"ok", title:"Memória pessoal", detail:"Hindsight no ar · 412 documentos"},
    {level:"ok", title:"Agente", detail:"Claude Code conectado (leitura e escrita por MCP)"},
    {level:"warn", title:"Fonte: Slack #expansao", detail:"2 leituras seguidas com erro", fix:"Reconectar"},
    {level:"ok", title:"Rotina diária", detail:"rodou hoje 09:00 · 6 itens processados"},
    {level:"ok", title:"Time · Expansão", detail:"conectado · fila vazia"},
  ];

  const brief = {
    summary:"3 ações abertas, 1 bloqueada. O cardápio venceu ontem e depende de uma aprovação da Marina-demo. 7 itens esperam uma decisão sua.",
    sections:[
      {h:"Hoje", items:[["TASK-0011","Pedir três orçamentos de exaustão","vence em 2 dias"],["PROJ-2.2","Cardápio e precificação","venceu há 1 dia"]]},
      {h:"Aguardando você", items:[["MSG-0001","Mensagem para Caio-demo","aprovar o texto"],["FOCUS-0001","Plano de foco","3 blocos"],["PROP-0001","Prazo da bancada fria","decidir"]]},
      {h:"Me devem", items:[["TASK-0008","Orçamento da reforma · Caio-demo","1 dia de atraso"],["TASK-0007","Aprovar receitas · Marina-demo","vence em 2 dias"]]},
      {h:"Time", items:[["TPROJ-2","Marina-demo concluiu Testes de receitas",""],["TPROJ-3","Padronizar processos","sem sinal há 9 dias"]]},
    ]};

  const activity = [
    {t:"09:00", who:"rotina diária", what:"Processou 6 itens da caixa de entrada", detail:"2 reuniões · 3 mensagens · 1 documento → 4 ações, 2 decisões"},
    {t:"09:01", who:"rotina diária", what:"Subiu 3 itens de estado para o time", detail:"faixa A · TPROJ-1, TPROJ-3"},
    {t:"09:02", who:"agente", what:"Abriu PROP-0001", detail:"fonte: PROCESSED/reuniao-numeros.md · [observado]"},
    {t:"09:02", who:"agente", what:"Rascunhou MSG-0001 para Caio-demo", detail:"espera o seu “ok” no texto exato"},
  ];

  window.DEMO = {D, iso, fmt, short, today:now, people, goals, projects, actions, decisions, wins, artifacts, inbox, focus,
    areas, processes, opps, oppStages, oppLateral, team, memory, egress, health, brief, activity};
})();
