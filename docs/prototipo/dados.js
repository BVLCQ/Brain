// Os dados de exemplo do protótipo: a padaria fictícia Forno & Farinha (a demo do Brain, A-07), portada de
// docs/mockups/assets/data.js sem o que as regras derrubaram (Mensagens J-02, a área Time I-01, Google direto Q-01).
// Datas são deslocamentos em dias a partir de hoje (B.dia(-1) = ontem), para o protótipo nunca envelhecer.
// Cada arquivo de tela pode acrescentar os dados dele: Object.assign(window.DADOS_INICIAIS, { minha_lista: [...] }).
window.TELA_INICIAL = "inicio";
window.LISTAS_ESVAZIAVEIS = ["tarefas", "revisao", "decisoes", "conquistas", "documentos", "atividade", "oportunidades", "processos"];
window.DADOS_INICIAIS = {
  sessao: { pessoa_id: "voce" },
  // "Ver como": o Brain tem um dono só por instância; os outros papéis do painel simulam estados da instalação.
  pessoas: [
    { id: "voce", nome: "Você (demo)", papel: "dono" },
    { id: "primeira-vez", nome: "Primeira vez (sem dados)", papel: "instalação nova" }
  ],
  dono: { nome: "Você (demo)", papel: "Sócio-padeiro", empresa: "Forno & Farinha" },
  contatos: [
    { id: "marina-demo", nome: "Marina-demo", papel: "Sócia, chef de confeitaria", relacao: "sócia", ultimo: -6 },
    { id: "heitor-demo", nome: "Heitor-demo", papel: "Padeiro-chefe", relacao: "par", ultimo: -7 },
    { id: "sonia-demo", nome: "Sônia-demo", papel: "Contadora (externa)", relacao: "fornecedora", ultimo: -2 },
    { id: "caio-demo", nome: "Caio-demo", papel: "Empreiteiro da reforma (externo)", relacao: "fornecedor", ultimo: -3 }
  ],
  objetivos: [
    { id: "GOAL-1", titulo: "Abrir o segundo ponto da Forno & Farinha", horizonte: 75, pct: 31, saude: "em-risco", motivo: "PROJ-2.2 venceu há 1 dia", porque: "o primeiro ponto esgotou a capacidade; o novo bairro amplia a clientela" },
    { id: "GOAL-2", titulo: "Primeiro ponto sem sustos", horizonte: 90, pct: 40, saude: "em-dia", motivo: "último movimento há 4 dias", porque: "abrir o segundo ponto não pode degradar a operação que paga as contas" },
    { id: "GOAL-3", titulo: "Parceria com produtores locais", horizonte: 60, pct: 0, saude: "em-dia", motivo: "último movimento há 6 dias", porque: "insumos frescos e história pra contar no balcão" }
  ],
  projetos: [
    { id: "PROJ-1", titulo: "Reforma do novo ponto", objetivo: "GOAL-1", dono: "voce", pct: 25, entregaveis: [
      { id: "PROJ-1.1", titulo: "Projeto executivo aprovado", situacao: "feito", prazo: -8, peso: 2 },
      { id: "PROJ-1.2", titulo: "Alvenaria da esquina", situacao: "cancelado", prazo: null, peso: 1 },
      { id: "PROJ-1.3", titulo: "Reforma da galeria", situacao: "nao-iniciado", prazo: 45, peso: 4 },
      { id: "PROJ-1.4", titulo: "Licença de funcionamento", situacao: "nao-iniciado", prazo: 65, peso: 2 }] },
    { id: "PROJ-2", titulo: "Cardápio do novo ponto", objetivo: "GOAL-1", dono: "marina-demo", pct: 40, entregaveis: [
      { id: "PROJ-2.1", titulo: "Testes de receitas", situacao: "feito", prazo: -5, peso: 2 },
      { id: "PROJ-2.2", titulo: "Cardápio e precificação", situacao: "nao-iniciado", prazo: -1, peso: 3 },
      { id: "PROJ-2.3", titulo: "Fornada noturna", situacao: "cancelado", prazo: null, peso: 1 }] },
    { id: "PROJ-3", titulo: "Padronizar processos", objetivo: "GOAL-2", dono: "heitor-demo", pct: 40, entregaveis: [
      { id: "PROJ-3.1", titulo: "Manual de rotinas v1", situacao: "feito", prazo: -4, peso: 2 },
      { id: "PROJ-3.2", titulo: "Treinar a equipe no manual", situacao: "nao-iniciado", prazo: 50, peso: 3 }] },
    { id: "PROJ-4", titulo: "Acordos com produtores", objetivo: "GOAL-3", dono: "voce", pct: 0, entregaveis: [
      { id: "PROJ-4.1", titulo: "Contratos com 3 produtores", situacao: "nao-iniciado", prazo: 30, peso: 3 }] }
  ],
  // lista: minhas | aguardando (alguém me deve) | observando. coluna: a-fazer | fazendo | bloqueada | depois | feita
  tarefas: [
    { id: "TASK-0002", titulo: "Montar cardápio com precificação", lista: "minhas", coluna: "bloqueada", prazo: 4, esforco: 180, prioridade: "alta", projeto: "PROJ-2", bloqueada_por: ["TASK-0007"], prov: "observado", fonte: "SRC-0031" },
    { id: "TASK-0003", titulo: "Comprar bancada fria da confeitaria", lista: "minhas", coluna: "a-fazer", prazo: null, esforco: 60, prioridade: "normal", projeto: null, prov: "declarado", fonte: "chat" },
    { id: "TASK-0004", titulo: "Agendar degustação com os produtores", lista: "minhas", coluna: "a-fazer", prazo: 12, prazo_sugerido: true, motivo_prazo: "antes do entregável PROJ-4.1", esforco: 45, prioridade: "normal", projeto: "PROJ-4", prov: "observado", fonte: "SRC-0029" },
    { id: "TASK-0011", titulo: "Pedir três orçamentos de exaustão", lista: "minhas", coluna: "fazendo", prazo: 2, esforco: 90, prioridade: "normal", projeto: "PROJ-1", prov: "observado", fonte: "SRC-0031" },
    { id: "TASK-0012", titulo: "Revisar contrato de aluguel da galeria", lista: "minhas", coluna: "depois", prazo: 20, esforco: 120, prioridade: "baixa", projeto: "PROJ-1", prov: "declarado", fonte: "chat" },
    { id: "TASK-0001", titulo: "Enviar projeto executivo para a Marina-demo", lista: "minhas", coluna: "feita", prazo: -9, esforco: 90, prioridade: "normal", projeto: "PROJ-1", fechada: -8 },
    { id: "TASK-0010", titulo: "Entrevistar Heitor-demo sobre fermentação natural", lista: "minhas", coluna: "feita", prazo: -7, esforco: 60, prioridade: "normal", projeto: "PROJ-3", fechada: -7 },
    { id: "TASK-0005", titulo: "Entregar fechamento mensal revisado", lista: "aguardando", prazo: 3, quem: "sonia-demo", idade: 6, projeto: null },
    { id: "TASK-0007", titulo: "Aprovar as 8 receitas novas para escala", lista: "aguardando", prazo: 2, quem: "marina-demo", idade: 6, projeto: "PROJ-2" },
    { id: "TASK-0008", titulo: "Revisar orçamento da reforma da galeria", lista: "aguardando", prazo: -1, quem: "caio-demo", idade: 3, projeto: "PROJ-1" },
    { id: "TASK-0009", titulo: "Novo regulamento de exaustão da prefeitura", lista: "observando", prazo: null, projeto: null }
  ],
  decisoes: [
    { id: "DEC-0005", titulo: "Trocar a esquina pelo espaço da galeria", data: -3, por: ["voce", "marina-demo"], projeto: "PROJ-1", situacao: "ativa", razao: "break-even no 9º mês (contra o 14º) e reforma de até 25 mil", substitui: "DEC-0001", prov: "doc" },
    { id: "DEC-0004", titulo: "Contratação temporária só depois da licença", data: -3, por: ["voce"], projeto: "PROJ-1", situacao: "ativa", razao: "", prov: "observado" },
    { id: "DEC-0003", titulo: "Estreia do cardápio: 70% clássicas, 30% novas", data: -6, por: ["marina-demo"], projeto: "PROJ-2", situacao: "ativa", razao: "não assusta o freguês no primeiro mês; o mix troca conforme vender", prov: "observado" },
    { id: "DEC-0002", titulo: "Forno principal do novo ponto será a lenha", data: -8, por: ["voce"], projeto: "PROJ-1", situacao: "ativa", razao: "assinatura da casa; duto orçado dentro da reforma", prov: "doc" },
    { id: "DEC-0001", titulo: "Ponto novo fica na loja da esquina", data: -12, por: ["voce", "marina-demo"], projeto: "PROJ-1", situacao: "substituída", razao: "", prov: "observado" }
  ],
  conquistas: [
    { id: "WIN-0002", titulo: "Fechamento de setembro conferido", data: -2, projeto: null, resultado: "conferido, 2 ajustes", impacto: "livra a abertura de multa" },
    { id: "WIN-0001", titulo: "Manual de rotinas v1 publicado", data: -4, projeto: "PROJ-3", resultado: "14 páginas, 6 rotinas", impacto: "treino da equipe nova sai 3 semanas mais rápido" }
  ],
  // Os originais (SRC-####, ADR-0006) e o que foi extraído deles.
  documentos: [
    { id: "SRC-0031", tipo: "reunião", titulo: "Reunião de números do ponto novo", data: -3, pessoas: ["voce", "marina-demo", "heitor-demo"], projetos: ["PROJ-1"], novo: true,
      resumo: "O time trocou a loja da esquina pelo espaço da galeria: o ponto de equilíbrio cai do 14º para o 9º mês. A contratação temporária só começa depois da licença. Caio-demo deve o orçamento da reforma.",
      original: "Marina-demo: o aluguel da galeria saiu 30% menor que o da esquina.\nHeitor-demo: e o forno a lenha cabe lá com um duto novo.\nVocê: então fechamos a galeria. Caio-demo manda o orçamento até sexta." },
    { id: "SRC-0029", tipo: "reunião", titulo: "1:1 com Marina-demo", data: -6, pessoas: ["voce", "marina-demo"], projetos: ["PROJ-2", "PROJ-4"], novo: true,
      resumo: "Estreia do cardápio com 70% clássicas. Degustação com produtores antes dos contratos.", original: "Marina-demo: vamos estrear com 70% das clássicas, o freguês não pode se assustar." },
    { id: "SRC-0027", tipo: "documento", titulo: "Pesquisa: forno a lenha vs elétrico", data: -8, pessoas: ["voce"], projetos: ["PROJ-1"], novo: false,
      resumo: "O forno a lenha custa 18% mais na instalação e dá a assinatura da casa; o duto entra no orçamento da reforma.", original: "Comparativo de 4 fornecedores, custo de instalação, consumo e manutenção." },
    { id: "SRC-0024", tipo: "reunião", titulo: "Vistoria do imóvel da esquina", data: -12, pessoas: ["voce", "caio-demo"], projetos: ["PROJ-1"], novo: true,
      resumo: "A vistoria apontou infiltração na parede dos fundos da esquina.", original: "Caio-demo: tem infiltração aqui nos fundos, ó. O empreiteiro vai ter que ver isso." }
  ],
  // A fila única de Revisão ("Precisa de você", E-09). portao: confirmar | exato | responder
  revisao: [
    { id: "PROP-0001", tipo: "proposta", portao: "confirmar", titulo: "Dar prazo à compra da bancada fria",
      texto: "A reunião de números fixou o ponto na galeria. A compra da bancada fria (TASK-0003, sem prazo) pode ganhar prazo ligado à reforma (PROJ-1.3)?",
      evidencia: "SRC-0031", prov: "observado", efeito: "TASK-0003 ganha prazo sugerido: antes de PROJ-1.3", lote: true },
    { id: "PROP-0002", tipo: "proposta", portao: "confirmar", titulo: "Destravar “Montar cardápio com precificação”",
      texto: "Marina-demo concluiu “Testes de receitas” (PROJ-2.1). A sua TASK-0002 dependia disso. Destravar?",
      evidencia: "PROJ-2.1", prov: "observado", efeito: "TASK-0002 sai de Bloqueada para A fazer", lote: true },
    { id: "FOCUS-0001", tipo: "foco", extensao: "focus", portao: "exato", titulo: "Plano de foco da semana · 3 blocos",
      texto: "3 blocos (3h15) no seu calendário, só em horários livres. O seu agente escreve os eventos; cada um leva a marca brain_focus.",
      porta: "Porta 1 · Foco", digest: "4b7a0d12" },
    { id: "ASK-0001", tipo: "pergunta", portao: "responder", titulo: "Quem é “o empreiteiro”?",
      texto: "A transcrição da vistoria cita “o empreiteiro” duas vezes. É o Caio-demo ou outra pessoa?",
      opcoes: ["É o Caio-demo", "É outra pessoa (vou dizer quem)"], evidencia: "SRC-0024" }
,
    { id: "TASK-0013", registro: "TASK-0011", tipo: "duplicada", portao: "confirmar", sem_link: true, idade: "há 1 h",
      titulo: "“Orçamento de exaustão da galeria” parece TASK-0011",
      texto: "O agente abriu TASK-0013 a partir do e-mail do Caio-demo. Ela parece “Pedir três orçamentos de exaustão” (0,86 de semelhança).",
      evidencia: "TASK-0011", prov: "observado", efeito: "TASK-0013 entra em TASK-0011; dá para desfazer em Atividade" },
    { id: "OPP-0004", registro: "OPP-0004", tipo: "drive", extensao: "opportunity_drive", portao: "exato", idade: "há 3 h",
      titulo: "Fechar a pasta de “Cardápio digital no balcão”",
      texto: "Você pediu para descartar esta oportunidade. A porta do Drive move a pasta dela para a lixeira (J-08).",
      porta: "Porta 3 · Pastas no Drive", destino: "Google Drive, pelo seu agente", digest: "9c1e77b0",
      payload: ["mover a pasta “OPP-0004 · Cardápio digital no balcão” para a lixeira do Drive", "recuperável por 30 dias na lixeira"] },
    { id: "OPP-0002", registro: "OPP-0002", tipo: "portfolio", extensao: "opportunities", portao: "confirmar", idade: "ontem",
      titulo: "Pontuar “Planilha de pedidos antecipados”",
      texto: "O agente sugere I4 C3 E4: encomendas anotadas em papel se perdem, e a planilha sai em uma tarde.",
      evidencia: "SRC-0029", prov: "observado", efeito: "OPP-0002 ganha ICE 4 · 3 · 4 (sugerido, em rosa até você confirmar)" }
  ],
  // O que o agente fez sozinho hoje (D-03), cada um com evidência e Desfazer.
  sozinho: [
    { id: "AUTO-1", hora: "09:02", o_que: "Fechou TASK-0006 “Conferir a entrega de farinha”", evidencia: "card movido para Feito no quadro da equipe", desfeito: false },
    { id: "AUTO-2", hora: "09:03", o_que: "Marcou PROJ-3.1 “Manual de rotinas v1” como feito", evidencia: "PR mesclado no repositório de processos", desfeito: false }
  ],
  atividade: [
    { hora: "09:00", quem: "Auto-sync", o_que: "Processou 6 itens da caixa de entrada", detalhe: "2 reuniões · 3 mensagens · 1 documento → 4 tarefas, 2 decisões" },
    { hora: "09:01", quem: "Auto-sync", o_que: "Tirou 2 blocos de foco de tarefas já fechadas", detalhe: "só blocos futuros com a marca do Brain · Desfazer disponível" },
    { hora: "09:02", quem: "agente", o_que: "Abriu PROP-0001", detalhe: "fonte: SRC-0031 · [observado]" },
    { hora: "09:02", quem: "agente", o_que: "Fechou TASK-0006 sozinho", detalhe: "evidência: card movido para Feito · Desfazer disponível" },
    { hora: "09:05", quem: "você", o_que: "Aceitou PROP-0003", detalhe: "TASK-0011 ganhou prazo" }
  ],
  brief: {
    resumo: "3 tarefas abertas, 1 bloqueada. O cardápio venceu ontem e depende de uma aprovação da Marina-demo. 7 itens esperam uma decisão sua.",
    secoes: [
      { h: "Hoje", itens: [["TASK-0011", "Pedir três orçamentos de exaustão", "vence em 2 dias"], ["PROJ-2.2", "Cardápio e precificação", "venceu há 1 dia"]] },
      { h: "Aguardando você", itens: [["FOCUS-0001", "Plano de foco", "3 blocos"], ["PROP-0001", "Prazo da bancada fria", "decidir"]] },
      { h: "Me devem", itens: [["TASK-0008", "Orçamento da reforma · Caio-demo", "1 dia de atraso"], ["TASK-0007", "Aprovar receitas · Marina-demo", "vence em 2 dias"]] }
    ]
  },
  foco: { id: "FOCUS-0001", situacao: "proposto",
    blocos: [{ tarefa: "TASK-0004", dia: 1, inicio: 9, fim: 9.75 }, { tarefa: "TASK-0011", dia: 1, inicio: 11.17, fim: 12.67 }, { tarefa: "TASK-0003", dia: 2, inicio: 9, fim: 10 }],
    ocupado: [{ dia: 0, inicio: 10, fim: 11, titulo: "Reunião (demo)" }, { dia: 1, inicio: 10, fim: 11, titulo: "Reunião (demo)" }, { dia: 2, inicio: 14, fim: 15.5, titulo: "Fornecedor (demo)" }, { dia: 3, inicio: 10, fim: 11, titulo: "Reunião (demo)" }, { dia: 4, inicio: 16, fim: 17, titulo: "Fechamento (demo)" }] },
  areas: [{ id: "producao", nome: "Produção", numero: 1 }, { id: "atendimento", nome: "Atendimento", numero: 2 }, { id: "financeiro", nome: "Financeiro", numero: 3 }],
  processos: [
    { id: "PROC-0001", titulo: "Fornada da manhã", area: "producao", dono: "heitor-demo", recorrencia: "diária", minutos: 180, horas_mes: 126, maturidade: 4 },
    { id: "PROC-0002", titulo: "Atendimento no balcão", area: "atendimento", dono: "marina-demo", recorrencia: "diária", minutos: 120, horas_mes: 42, maturidade: 2 },
    { id: "PROC-0003", titulo: "Fechamento mensal", area: "financeiro", dono: "sonia-demo", recorrencia: "mensal", minutos: 240, horas_mes: 4, maturidade: 3 }
  ],
  oportunidades: [
    { id: "OPP-0001", titulo: "Registrar o rendimento de cada fornada", area: "producao", processo: "PROC-0001", tipo: "Melhoria de processo", situacao: "priorizada", i: 4, c: 4, e: 3, quadrante: "ganho rápido", horas: 3, objetivo: "GOAL-2", problema: "o rendimento varia e ninguém sabe por quê" },
    { id: "OPP-0002", titulo: "Planilha de pedidos antecipados", area: "atendimento", processo: "PROC-0002", tipo: "Melhoria de processo", situacao: "ideia", i: 4, c: 3, e: 4, sugerida: true, quadrante: "ganho rápido", problema: "encomendas anotadas em papel se perdem" },
    { id: "OPP-0003", titulo: "Conciliação automática do caixa", area: "financeiro", processo: "PROC-0003", tipo: "Melhoria de processo", situacao: "em-andamento", i: 5, c: 3, e: 3, quadrante: "ganho rápido", horas: 6, objetivo: "GOAL-2", problema: "o fechamento consome uma manhã inteira" },
    { id: "OPP-0004", titulo: "Cardápio digital no balcão", area: "atendimento", processo: null, tipo: "Novo processo", situacao: "triagem", i: 3, c: 4, e: 5, quadrante: "ganho rápido", problema: "o freguês pergunta preço toda hora" },
    { id: "OPP-0005", titulo: "Compra coletiva de insumos", area: "financeiro", processo: null, tipo: "Estruturante", situacao: "em-espera", i: 4, c: 2, e: 2, quadrante: "aposta", problema: "cada ponto compra farinha separado", motivo: "esperando o segundo ponto abrir" },
    { id: "OPP-0006", titulo: "Painel de desperdício", area: "producao", processo: null, tipo: "Melhoria de processo", situacao: "ideia", problema: "sobra de pães no fim do dia sem medição" }
  ],
  etapas_oportunidade: ["ideia", "triagem", "priorizada", "em-andamento", "piloto", "validando", "entregue"],
  // As 13 extensões oficiais (N-13, docs/mockups/wireframe/meta.json) e se estão ligadas nesta instância, mais a
  // Encomendas, uma extensão declarativa feita pelo agente do dono (comunidade).
  extensoes: [
    { id: "hindsight", nome: "Memória Hindsight", ligada: true }, { id: "google", nome: "Google (pelo seu agente)", ligada: true },
    { id: "slack", nome: "Slack", ligada: true }, { id: "jira", nome: "Jira", ligada: false }, { id: "granola", nome: "Granola", ligada: true },
    { id: "git_repos", nome: "Repositórios Git", ligada: true }, { id: "processes", nome: "Processos", ligada: true },
    { id: "opportunities", nome: "Oportunidades", ligada: true }, { id: "opportunity_drive", nome: "Pastas de oportunidade no Drive", ligada: true },
    { id: "focus", nome: "Foco", ligada: true }, { id: "reports", nome: "Relatórios", ligada: true },
    { id: "tailscale", nome: "Celular pelo Tailscale", ligada: true }, { id: "brain2_import", nome: "Importar do Brain 2", ligada: true },
    { id: "encomendas", nome: "Encomendas (feita pelo seu agente)", ligada: true, comunidade: true }
  ],
  saude: [
    { nivel: "ok", titulo: "Banco de dados", detalhe: "1.204 eventos íntegros" },
    { nivel: "ok", titulo: "Memória pessoal", detalhe: "Hindsight no ar · 412 documentos" },
    { nivel: "ok", titulo: "Agente", detalhe: "Claude Code conectado (leitura e escrita por MCP)" },
    { nivel: "aviso", titulo: "Fonte: Slack #expansao", detalhe: "2 leituras seguidas com erro", conserto: "Reconectar" },
    { nivel: "ok", titulo: "Auto-sync", detalhe: "rodou hoje 09:00 · 6 itens processados" }
  ]
};
