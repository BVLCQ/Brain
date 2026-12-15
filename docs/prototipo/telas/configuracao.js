// Configuração: o wizard de primeira vez (B-13, "configuração", nunca "onboarding") e o cartão de falha da instalação.
// Regras: B-03 e Q-12 (instalar como app = PWA do navegador, sem Electron), B-04, B-06 (falha nunca anônima), B-09,
// B-13, B-14 (turnos; fuso sempre o da máquina), C-03, C-10 (o agente propõe o perfil, você aplica), D-09, E-12 (job ao
// vivo nunca trava a tela), F-09, G-03, H-06 (ok digitado para a nuvem), M-05 (segredo só escrita), N-09, N-10, Q-01 (o
// Brain nunca entra no Google; o conector do agente entra), Q-02 (GitHub por código de dispositivo é só para sugestões),
// Q-03 (embeddings locais pelo LM Studio com bge-m3, instalado pelo wizard), U4, U6, U7, U9, L-07 (nenhum comando na tela).
// Spec: docs/spec/08-install-and-operations.md §4; desenho: docs/mockups/wireframe/screens_wizard.py (wz-*, inst-falha).
// Uma moldura só (quadro) em todas as versões de todos os passos: progresso, Voltar, Continuar e "Sair e continuar depois".
// As versões mudam só o conteúdo do passo. As escolhas ficam em wz_cfg e aparecem nos passos seguintes e no Pronto.
(function () {
  "use strict";
  var e = Proto.esc;

  Object.assign(window.DADOS_INICIAIS, {
    // O que o dono escolheu no wizard (instalação nova: nome e "como chamar" vazios de propósito).
    wz_cfg: {
      caminho: null,
      perfil: { nome: "", chamar: "", papel: "", email: "" },
      turnos: [{ dias: "seg–sex", inicio: "08:00", fim: "12:00" }, { dias: "seg–sex", inicio: "13:30", fim: "17:30" }, { dias: "sáb", inicio: "07:00", fim: "11:00" }],
      sobre: { texto: "", faz: "", com: "", agora: "", arquivos: [] },
      agente: { id: null, escrita: false },
      extensoes: { hindsight: true, google: true, slack: true, jira: true, granola: true, git_repos: false, processes: false, opportunities: false, opportunity_drive: false, focus: false, reports: false },
      fontes: { gmail: true, gcal: true, drive: true, slack: true, jira: true, granola: true, github: true },
      alvos: {},
      memoria: { modo: "embed", consentimento: "", llm: "Anthropic" },
      chave_llm: null,
      portas: { focus: false, opportunity_drive: false, backup: true },
      maquina: { sync: ["07:40", "13:00"], iniciar: true },
      app: { escolha: null, ver: null },
      plan: { texto: "", arquivos: [] },
      perfil_proposta: null,
      plano_proposta: null,
      ui: {},
      feitos: {},
      concluido: false
    },
    // Passos pulados que viraram tarefa (U6).
    wz_pendencias: [],
    // Os jobs ao vivo (E-12). estado: parado | rodando | espera | erro | ok
    wz_jobs: {
      detectar: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      conectar: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      google: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      memoria: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      maquina: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      app: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      perfil: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      plano: { estado: "parado", passo: 0, pct: 0, tentativas: 0 },
      falha: { estado: "erro", passo: 1, pct: 0, tentativas: 1 }
    },
    // As extensões oficiais que o wizard oferece (meta.json "order", sem brain2_import, que só vem no caminho Importar).
    wz_catalogo: [
      { id: "hindsight", t: "Memória Hindsight", cat: "Memória", one: "O provedor de memória: runtime local, LM Studio com bge-m3, bancos, sincronização, reparo e custo.", requires: [] },
      { id: "google", t: "Google (pelo seu agente)", cat: "Fontes", one: "Gmail, Agenda, Drive e Docs lidos pelo conector Google do seu agente; o Drive como destino de exportação.", requires: [] },
      { id: "slack", t: "Slack", cat: "Fontes", one: "Canais e conversas do Slack lidos pelo seu agente, dentro da janela que você define.", requires: [] },
      { id: "jira", t: "Jira", cat: "Fontes", one: "Cards do Jira lidos pelo seu agente; um card em Concluído fecha a tarefa ligada (sinal forte).", requires: [] },
      { id: "granola", t: "Granola", cat: "Fontes", one: "Notas e transcrições de reunião do Granola, lidas pelo seu agente.", requires: [] },
      { id: "git_repos", t: "Repositórios Git", cat: "Fontes", one: "Lê repositórios locais (só fetch): um PR mesclado ou commit que cita uma tarefa vira sinal forte.", requires: [] },
      { id: "processes", t: "Processos", cat: "Portfólio", one: "Mapeia os processos recorrentes: dono, frequência, executores e horas por mês (calculadas pelo modelo).", requires: [] },
      { id: "opportunities", t: "Oportunidades", cat: "Portfólio", one: "Funil de oportunidades: estágios, ICE e rubrica, matriz, mapa exportável e promoção a projeto.", requires: [] },
      { id: "opportunity_drive", t: "Pastas de oportunidade no Drive", cat: "Portfólio", one: "Cria e mantém uma pasta e um one-pager no Google Drive para cada oportunidade, pelo seu agente.", requires: ["opportunities", "google"] },
      { id: "focus", t: "Foco", cat: "Agenda", one: "Planeja blocos de foco nos seus turnos e grava na sua agenda pelo agente, ou num arquivo ICS.", requires: [] },
      { id: "reports", t: "Relatórios", cat: "Relatórios", one: "Semana, recap, relatórios de pessoa e de projeto, e o retrato do painel, em Markdown e HTML interativo.", requires: [] }
    ],
    // O que a detecção encontra nesta máquina (fictício).
    wz_agentes: [
      { id: "claude-code", nome: "Claude Code", achado: true, le: ["google", "slack", "jira", "granola"], obs: "logado · lê Google, Slack, Jira e Granola" },
      { id: "codex", nome: "Codex", achado: true, le: ["google"], obs: "logado · lê Google" },
      { id: "cursor", nome: "Cursor", achado: false, le: [], obs: "não encontrado nesta máquina" },
      { id: "hermes", nome: "Hermes", achado: true, le: ["slack"], obs: "logado · lê Slack" },
      { id: "outro", nome: "Outro agente", achado: null, le: [], obs: "qualquer agente com MCP: você copia os detalhes" }
    ],
    // As fontes que cada extensão de fonte traz (G-03: só o que está listado é lido).
    wz_fontes: [
      { id: "gmail", ext: "google", nome: "Gmail", alvo: "caixa principal", exemplo: "E-mail da Sônia-demo: fechamento de setembro conferido" },
      { id: "gcal", ext: "google", nome: "Agenda", alvo: "agenda principal", exemplo: "Reunião de números do ponto novo, qui 10:00" },
      { id: "drive", ext: "google", nome: "Drive", alvo: "pasta Reforma", exemplo: "Orçamento da galeria v2.pdf" },
      { id: "slack", ext: "slack", nome: "Slack", alvo: "canal expansao-demo", exemplo: "Caio-demo: o orçamento sai sexta" },
      { id: "jira", ext: "jira", nome: "Jira", alvo: "projeto FORNO", exemplo: "FORNO-42 Instalar a coifa nova" },
      { id: "granola", ext: "granola", nome: "Granola", alvo: "todas as reuniões", exemplo: "1:1 com Marina-demo" },
      { id: "github", ext: "git_repos", nome: "Repositório", alvo: "forno-site-demo", exemplo: "PR “Cardápio novo no site” mesclado" }
    ],
    // A máquina desta demo (fictício; o app detecta).
    wz_maquina: { so: "macOS 15", fuso: "America/Sao_Paulo (UTC−3)", navegador: "Chrome", disco: "182 GB livres", servico: "launchd", container: "OrbStack" },
    // O que o agente propõe a partir do "Sobre você" e dos planos (fictício).
    wz_perfil_proposta: [
      ["Papel", "Sócio-padeiro da Forno & Farinha"],
      ["Foco agora", "abrir o segundo ponto sem desandar o primeiro"],
      ["Pessoas próximas", "Marina-demo (sócia), Heitor-demo (padeiro-chefe), Sônia-demo (contadora)"],
      ["Como prefere receber", "resumo curto de manhã; decisões em lista"]
    ],
    wz_plano_proposta: [
      { id: "GOAL-1", titulo: "Abrir o segundo ponto da Forno & Farinha", filhos: [["PROJ-1", "Reforma do novo ponto"], ["PROJ-2", "Cardápio do novo ponto"]] },
      { id: "GOAL-2", titulo: "Primeiro ponto sem sustos", filhos: [["PROJ-3", "Padronizar processos"]] },
      { id: "GOAL-3", titulo: "Parceria com produtores locais", filhos: [["PROJ-4", "Acordos com produtores"]] }
    ]
  });

  // ---------------------------------------------------------------- os passos
  var PASSOS = [
    { id: "inicio", tela: "wz-inicio", grupo: "Você", nome: "Boas-vindas", titulo: "Bem-vindo ao Brain", sub: "Seu segundo cérebro para o trabalho. Fica nesta máquina." },
    { id: "voce", tela: "wz-voce", grupo: "Você", nome: "Você e sua rotina", titulo: "Você e sua rotina", sub: "Como o Brain chama você e quando você trabalha." },
    { id: "sobre", tela: "wz-sobre", grupo: "Você", nome: "Sobre você", titulo: "Sobre você", sub: "Conte do seu trabalho ou solte um arquivo. O agente propõe o perfil; você aplica." },
    { id: "agente", tela: "wz-agente", grupo: "Conexões", nome: "Seu agente", titulo: "Seu agente", sub: "Detectar só destaca; quem escolhe é você." },
    { id: "extensoes", tela: "wz-extensoes", grupo: "Conexões", nome: "O que você quer usar", titulo: "O que você quer usar?", sub: "Dá para mudar a qualquer momento em Configurações › Extensões." },
    { id: "conectores", tela: "wz-conectores", grupo: "Conexões", nome: "Conectores e fontes", titulo: "Conectores e fontes", sub: "O que o agente pode ler. Só o que está listado é lido." },
    { id: "memoria", tela: "wz-memoria", grupo: "Conexões", nome: "Memória", titulo: "Memória", sub: "Aparece porque você escolheu a Memória Hindsight." },
    { id: "chaves", tela: "wz-chaves", grupo: "Conexões", nome: "Chaves e portas", titulo: "Chaves e portas", sub: "Chaves só de escrita, o conector Google do agente e as portas para fora." },
    { id: "maquina", tela: "wz-maquina", grupo: "O cérebro", nome: "A máquina", titulo: "A máquina", sub: "Quando o Auto-sync roda e se o Brain liga junto com o sistema." },
    { id: "app", tela: "wz-app", grupo: "O cérebro", nome: "Instalar como app", titulo: "Instalar como app", sub: "Uma janela só do Brain, com ícone próprio. Opcional." },
    { id: "plan", tela: "wz-plan", grupo: "Começando", nome: "Goals e projetos", titulo: "Goals e projetos", sub: "Digite seus objetivos ou solte planos. O agente propõe a árvore; você aprova." },
    { id: "pronto", tela: "wz-pronto", grupo: "Começando", nome: "Pronto", titulo: "Pronto", sub: "O que ficou ligado, o que ficou pendente e as três primeiras coisas a fazer." }
  ];
  // Pular um passo que carrega informação vira uma tarefa visível (U6).
  var PULAR = { sobre: "Completar seu perfil", agente: "Conectar seu agente", memoria: "Configurar a memória", chaves: "Conferir chaves e portas", plan: "Cadastrar seus objetivos e projetos" };
  var DIAS = ["seg–sex", "todo dia", "seg", "ter", "qua", "qui", "sex", "sáb", "dom"];
  var CAT = ["Memória", "Fontes", "Portfólio", "Agenda", "Relatórios"];

  function cfg(s) { return s.wz_cfg; }
  function visiveis(s) { return PASSOS.filter(function (p) { return p.id !== "memoria" || cfg(s).extensoes.hindsight; }); }
  function indice(s, id) { var v = visiveis(s); for (var i = 0; i < v.length; i++) if (v[i].id === id) return i; return -1; }
  function passoDe(id) { return PASSOS.filter(function (p) { return p.id === id; })[0]; }
  function vizinho(s, id, d) {
    var v = visiveis(s), i = indice(s, id);
    if (i < 0) { // passo escondido (Memória sem Hindsight): os vizinhos são os da lista completa
      var j = PASSOS.indexOf(passoDe(id)), k = j + d;
      while (PASSOS[k] && indice(s, PASSOS[k].id) < 0) k += d;
      return PASSOS[k] || null;
    }
    return v[i + d] || null;
  }
  function pegar(o, caminho) { return caminho.split(".").reduce(function (a, k) { return a == null ? a : a[k]; }, o); }
  function por(o, caminho, v) { var ks = caminho.split("."), u = ks.pop(); ks.reduce(function (a, k) { return a[k]; }, o)[u] = v; }
  function ext(s, id) { return !!cfg(s).extensoes[id]; }
  function agente(s) { var id = cfg(s).agente.id; return (s.wz_agentes || []).filter(function (a) { return a.id === id; })[0] || null; }
  function nomeAgente(s) { var a = agente(s); return a ? a.nome : "seu agente"; }
  function conectado(s) { return s.wz_jobs.conectar.estado === "ok"; }
  function catItem(s, id) { return (s.wz_catalogo || []).filter(function (x) { return x.id === id; })[0]; }
  function fontesDisponiveis(s) { return (s.wz_fontes || []).filter(function (f) { return ext(s, f.ext); }); }
  function alvo(s, f) { var a = cfg(s).alvos[f.id]; return a == null ? f.alvo : a; }
  function minutos(h) { var p = String(h || "0:0").split(":"); return Number(p[0]) * 60 + Number(p[1] || 0); }
  function hora(m) { m = (m + 1440) % 1440; return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0"); }
  function primeiroTurno(s) { var t = cfg(s).turnos; if (!t.length) return null; return t.map(function (x) { return minutos(x.inicio); }).sort(function (a, b) { return a - b; })[0]; }
  function syncSugerido(s) { var p = primeiroTurno(s); return p == null ? "07:40" : hora(p - 20); }
  function temSobre(s) { var b = cfg(s).sobre; return !!((b.texto || "").trim() || (b.faz || "").trim() || (b.com || "").trim() || (b.agora || "").trim() || b.arquivos.length); }
  function pendencia(s, passo) { return (s.wz_pendencias || []).filter(function (p) { return p.passo === passo; })[0] || null; }

  // ---------------------------------------------------------------- jobs ao vivo (E-12)
  function passosJob(nome, s) {
    var c = cfg(s), A = nomeAgente(s), M = s.wz_maquina || {};
    if (nome === "detectar") return [
      { t: "Procurar Claude Code, Codex, Cursor e Hermes nesta máquina", ok: "3 de 4 encontrados" },
      { t: "Ler a configuração de cada agente", ok: "configurações lidas",
        falha: { titulo: "Não deu para ler a configuração do Claude Code", causa: "O Claude Code está aberto e segura o arquivo de configuração dele.", conserto: "Feche a janela do Claude Code e clique em Tentar de novo." } },
      { t: "Conferir quais fontes cada agente consegue ler", ok: "Claude Code lê Google, Slack, Jira e Granola" }];
    if (nome === "conectar") return c.agente.id === "outro" ? [
      { t: "Criar o token deste agente", ok: "leitura e relay" + (c.agente.escrita ? " e escrita" : "") },
      { t: "Preparar os detalhes para copiar no seu agente", ok: "endereço e token prontos" },
      { t: "Esperar o primeiro contato do agente", espera: true, ok: "o agente chamou o Brain" },
      { t: "Testar agora", ok: "o agente respondeu pelo Brain" }] : [
      { t: "Criar o token do " + A, ok: "leitura e relay" + (c.agente.escrita ? " e escrita" : "") },
      { t: "Registrar o Brain no " + A, ok: "num bloco marcado; o resto do arquivo fica intacto" },
      { t: "Deixar o Brain e a skill à mão do agente", ok: "prontos" },
      { t: "Instalar o lembrete de memória", ok: "instalado" },
      { t: "Testar agora", ok: "o agente respondeu pelo Brain" }];
    if (nome === "google") return [
      { t: "Perguntar ao " + A + " quais ferramentas do Google ele tem", ok: "Agenda, Drive, Docs e Gmail encontrados" },
      { t: "Guardar o resultado em Saúde", ok: "conferido agora" }];
    if (nome === "memoria") return [
      { t: "Detectar o runtime de containers", ok: (M.container || "OrbStack") + " encontrado e rodando" },
      { t: "Instalar o LM Studio sem janela", ok: "instalado", aviso: "o macOS pede sua senha uma vez, numa janela do sistema" },
      { t: "Baixar o modelo de memória bge-m3", ok: "3,5 GB baixados", baixar: "3,5 GB" },
      { t: "Iniciar o Hindsight", ok: "porta local 8890 livre" },
      { t: "Verificar: guardar, buscar e apagar um teste", ok: "memória pronta" }];
    if (nome === "maquina") return [
      { t: "Ler o fuso da máquina", ok: M.fuso || "" },
      { t: "Registrar o serviço de login do " + (M.so || "sistema"), ok: c.maquina.iniciar ? "o Brain liga junto com o sistema" : "desligado: o Brain só liga pelo ícone" },
      { t: "Conferir o ícone Brain em Aplicativos", ok: "ícone no lugar" },
      { t: "Conferir o runtime de containers", ok: (M.container || "OrbStack") + " rodando" },
      { t: "Agendar o Auto-sync", ok: c.maquina.sync.length ? c.maquina.sync.join(" e ") : "sem horário" }];
    if (nome === "app") return [
      { t: "Deixar o Brain pronto para instalar", ok: "manifesto e ícone" },
      { t: "Clique em Instalar na janela do " + (M.navegador || "navegador"), espera: true, ok: "instalado" },
      { t: "Conferir: a janela abre já com você dentro", ok: "janela aberta, sessão mantida" }];
    if (nome === "perfil") return [
      { t: "Guardar o que você escreveu como original", ok: "SRC-0032" },
      { t: "O agente lê e propõe o seu perfil", ok: "proposta pronta" }];
    if (nome === "plano") return [
      { t: "Guardar os planos como originais", ok: c.plan.arquivos.length ? c.plan.arquivos.length + " arquivo" + (c.plan.arquivos.length > 1 ? "s" : "") : "o texto que você digitou" },
      { t: "O agente lê e monta a árvore", ok: "3 objetivos, 4 projetos" },
      { t: "Conferir códigos e ligações", ok: "sem conflito" }];
    if (nome === "falha") return [
      { t: "Detectar o runtime de containers", ok: (M.container || "OrbStack") + " encontrado" },
      { t: "Iniciar o runtime de containers", ok: (M.container || "OrbStack") + " rodando",
        falha: { titulo: "Não deu para iniciar a memória", causa: "O " + (M.container || "OrbStack") + ", que roda a memória, está instalado mas parado.", conserto: "Ao tentar de novo, abrimos o " + (M.container || "OrbStack") + " para você e retomamos deste passo." } },
      { t: "Iniciar o Hindsight", ok: "porta local 8890 livre" },
      { t: "Verificar: guardar, buscar e apagar um teste", ok: "memória pronta" }];
    return [];
  }

  var timers = {};
  function rodar(nome) {
    if (timers[nome]) return;
    timers[nome] = setTimeout(function () { timers[nome] = null; tick(nome); }, 750);
  }
  function tick(nome) {
    var s = Proto.estado, j = s.wz_jobs[nome]; if (!j || j.estado !== "rodando") return;
    var ps = passosJob(nome, s), p = ps[j.passo], mudou = false;
    if (!p) { j.estado = "ok"; mudou = true; }
    else if (p.baixar && j.pct < 100) { j.pct = Math.min(100, j.pct + 20); }
    else if (p.falha && j.tentativas === 0) { j.estado = "erro"; mudou = true; }
    else if (p.espera && !j.seguiu) { j.estado = "espera"; mudou = true; }
    else { j.passo++; j.pct = 0; j.seguiu = false; if (j.passo >= ps.length) { j.estado = "ok"; mudou = true; } }
    if (j.estado === "ok") aoTerminar(s, nome);
    Proto.salvar();
    redesenhar(nome, mudou);
    if (j.estado === "rodando") rodar(nome);
  }
  function aoTerminar(s, nome) {
    var c = cfg(s);
    if (nome === "perfil" && c.perfil_proposta !== "aplicada") c.perfil_proposta = "pronta";
    if (nome === "plano") c.plano_proposta = "pronta";
    if (nome === "falha") { s.wz_jobs.memoria = { estado: "ok", passo: 5, pct: 0, tentativas: 0 }; }
  }
  // Durante o job só o bloco dele é redesenhado (a página não pula para o topo); nas viradas (erro, espera, ok) a tela toda.
  function redesenhar(nome, cheio) {
    if (typeof document === "undefined" || !document.getElementById) return;
    var el = document.getElementById("wz-job-" + nome);
    if (!cheio && el && el.dataset) { el.outerHTML = WZ.job(nome, el.dataset.estilo, !!el.dataset.sem); return; }
    var r = Proto.rota(); if (!/^(wz-|inst-)/.test(r.tela)) return;
    var y = window.scrollY || 0, ativo = document.activeElement, nomeAtivo = ativo && ativo.name, senhas = {};
    document.querySelectorAll("#tela input[type=password]").forEach(function (i) { if (i.name) senhas[i.name] = i.value; });
    Proto.render();
    window.scrollTo(0, y);
    Object.keys(senhas).forEach(function (k) { var i = document.querySelector('#tela [name="' + k + '"]'); if (i) i.value = senhas[k]; });
    if (nomeAtivo) { var n = document.querySelector('#tela [name="' + nomeAtivo + '"]'); if (n && n.focus) n.focus(); }
  }

  // ---------------------------------------------------------------- as peças comuns
  var WZ = (window.WZ = {
    PASSOS: PASSOS, PULAR: PULAR, DIAS: DIAS, CAT: CAT,
    cfg: cfg, visiveis: visiveis, indice: indice, vizinho: vizinho, ext: ext, agente: agente, nomeAgente: nomeAgente, conectado: conectado,
    catItem: catItem, fontesDisponiveis: fontesDisponiveis, alvo: alvo, minutos: minutos, hora: hora, syncSugerido: syncSugerido,
    temSobre: temSobre, pendencia: pendencia, passosJob: passosJob, pegar: pegar,
    // Trocar o provedor do LLM invalida a chave anterior (spec 05 §3: a chave velha nunca vai para um provedor novo).
    chaveValida: function (s) { var k = cfg(s).chave_llm; return k && k.provedor === cfg(s).memoria.llm ? k : null; },

    // Campo de texto: guarda no estado a cada tecla, sem redesenhar (o que foi digitado não some com outra ação).
    campo: function (el) {
      var s = Proto.estado; if (!s || !el.name) return;
      por(s.wz_cfg, el.name, el.value); Proto.salvar();
      document.querySelectorAll('[data-espelho="' + el.name + '"]').forEach(function (n) { n.textContent = el.value || n.dataset.vazio || ""; });
    },

    // ---- a moldura única de todos os passos
    quadro: function (c, passo, html, opts) {
      opts = opts || {};
      var s = c.estado, v = visiveis(s), i = indice(s, passo), P = passoDe(passo), n = v.length;
      // Um job que ficou rodando (recarregou a página) volta a andar em qualquer passo, não só no dele.
      Object.keys(s.wz_jobs).forEach(function (k) { if (s.wz_jobs[k].estado === "rodando") rodar(k); });
      // Passo escondido (Memória sem Hindsight): fica entre os vizinhos visíveis, sem marcar nenhum como atual.
      var pos = i >= 0 ? i : v.filter(function (p) { return PASSOS.indexOf(p) < PASSOS.indexOf(P); }).length;
      var ant = vizinho(s, passo, -1), pend = pendencia(s, passo);
      var lista = '<ul class="steps steps-vertical">' + v.map(function (p, k) {
        var feito = k < pos, atual = i >= 0 && k === pos, pulado = pendencia(s, p.id);
        var marca = pulado ? "!" : feito ? "✓" : String(k + 1);
        var cls = "step" + (feito || atual ? " step-primary" : "") + (pulado ? " step-warning" : "");
        var rot = '<span class="text-sm' + (atual ? " font-semibold" : feito ? "" : " text-muted") + '">' + e(p.nome) + "</span>";
        return '<li class="' + cls + '" data-content="' + e(marca) + '">' + (atual ? rot : '<a class="cursor-pointer text-left" data-ir="#/' + e(p.tela) + '">' + rot + "</a>") + "</li>";
      }).join("") + "</ul>";
      var compacto = '<div class="lg:hidden flex flex-col gap-1"><p class="text-sm"><span class="font-semibold">' + (i >= 0 ? "Passo " + (pos + 1) + " de " + n : "Passo extra") + "</span> · " + e(P.nome) + "</p>" +
        '<progress class="progress progress-primary w-full" value="' + (i >= 0 ? pos + 1 : pos) + '" max="' + n + '" aria-label="Progresso da configuração"></progress></div>';
      var pular = "";
      if (opts.pular !== false && PULAR[passo]) pular = '<button class="btn btn-ghost btn-sm h-auto min-h-8 py-1 whitespace-normal text-left" data-acao="wz_pular" data-passo="' + e(passo) + '">Pular · vira a tarefa “' + e(PULAR[passo]) + "”</button>";
      if (opts.agoraNao) pular = '<button class="btn btn-ghost btn-sm" data-acao="wz_agora_nao" data-passo="' + e(passo) + '">' + e(opts.agoraNao) + "</button>";
      var cont = '<button class="btn ' + (opts.continuarSecundario ? "btn-soft" : "btn-primary") + '" data-acao="' + e(opts.acao || "wz_continuar") + '" data-passo="' + e(passo) + '">' + e(opts.continuar || "Continuar") + " →</button>";
      return '<div class="min-h-dvh flex flex-col">' +
        '<header class="navbar bg-base-100 border-b border-base-300 px-4 gap-2"><span class="w-6 h-6 rounded-md bg-base-content"></span><span class="font-bold">Brain</span><span class="text-muted text-sm">· Configuração</span>' +
        '<span class="flex-1"></span><a class="link link-hover text-sm" data-ir="#/inicio">Sair e continuar depois</a></header>' +
        '<div class="w-full max-w-6xl mx-auto p-4 lg:p-6 flex-1 grid lg:grid-cols-[13rem_minmax(0,1fr)] gap-4 lg:gap-8">' +
        '<nav class="hidden lg:block" aria-label="Passos da configuração"><p class="text-xs uppercase tracking-wider text-muted mb-2">Configuração</p>' + lista + "</nav>" +
        compacto +
        '<main class="min-w-0 flex flex-col gap-4">' +
        '<header><p class="text-xs uppercase tracking-wider text-muted">' + e(P.grupo) + (i < 0 ? " · passo escondido" : " · passo " + (pos + 1) + " de " + n) + "</p>" +
        '<h1 class="text-xl font-bold mt-1">' + e(opts.titulo || P.titulo) + "</h1>" + (P.sub || opts.sub ? '<p class="text-sm text-muted mt-1">' + e(opts.sub || P.sub) + "</p>" : "") +
        (pend ? '<div role="status" class="alert alert-soft alert-warning mt-3 py-2 text-sm">Você pulou este passo e ele virou a tarefa ' + B.chip(pend.tarefa) + " “" + e(pend.titulo) + "”. Continuar daqui fecha a tarefa.</div>" : "") +
        "</header>" + html +
        '<footer class="flex flex-wrap items-center gap-2 border-t border-base-300 pt-4 mt-2">' +
        (ant ? '<a class="btn btn-ghost" data-ir="#/' + e(ant.tela) + '">← Voltar</a>' : "") +
        '<span class="flex-1"></span>' + pular + (opts.semContinuar ? "" : cont) + "</footer></main></div></div>";
    },

    // ---- peças de formulário
    campoTexto: function (s, nome, rotulo, opts) {
      opts = opts || {};
      var v = pegar(s.wz_cfg, nome);
      var controle = opts.area
        ? '<textarea class="textarea w-full" rows="' + (opts.linhas || 4) + '" name="' + e(nome) + '" placeholder="' + e(opts.placeholder || "") + '" oninput="WZ.campo(this)">' + e(v || "") + "</textarea>"
        : '<input class="input w-full" type="' + e(opts.tipo || "text") + '" name="' + e(nome) + '" value="' + e(v || "") + '" placeholder="' + e(opts.placeholder || "") + '" oninput="WZ.campo(this)"' + (opts.obrigatorio ? " required" : "") + ">";
      return '<fieldset class="fieldset"><legend class="fieldset-legend">' + e(rotulo) + (opts.obrigatorio ? ' <span class="badge badge-ghost badge-xs">obrigatório</span>' : "") + "</legend>" + controle +
        (opts.ajuda ? '<p class="label text-xs whitespace-normal">' + e(opts.ajuda) + "</p>" : "") + "</fieldset>";
    },
    rotulo: function (t) { return '<p class="text-xs uppercase tracking-wider text-muted">' + e(t) + "</p>"; },
    cartao: function (titulo, corpo, extra) {
      return '<section class="card card-border bg-base-100"><div class="card-body gap-3">' + (titulo ? '<div class="flex flex-wrap items-center gap-2"><h2 class="card-title text-base flex-1">' + e(titulo) + "</h2>" + (extra || "") + "</div>" : "") + corpo + "</div></section>";
    },
    // Um arquivo vira original (o mesmo pipeline dos documentos).
    arquivos: function (s, destino, rotulo, exemplo) {
      var lista = pegar(s.wz_cfg, destino + ".arquivos") || [];
      return '<form class="flex flex-col gap-2" data-acao="wz_arquivo" data-destino="' + e(destino) + '">' +
        '<label class="flex flex-col items-center justify-center gap-1 rounded-box border border-dashed border-base-300 bg-base-200 p-4 text-center cursor-pointer">' +
        '<span class="text-sm">' + e(rotulo) + '</span><span class="text-xs text-muted">o arquivo vira um original e passa pelo mesmo caminho dos documentos</span>' +
        '<input type="file" name="arquivo" class="file-input file-input-sm mt-1 max-w-full" onchange="this.form.requestSubmit()"></label>' +
        '<div class="flex flex-wrap items-center gap-2"><button type="button" class="btn btn-ghost btn-xs" data-acao="wz_exemplo" data-destino="' + e(destino) + '" data-nome="' + e(exemplo) + '">Usar o exemplo “' + e(exemplo) + "”</button></div></form>" +
        (lista.length ? '<ul class="flex flex-col gap-1">' + lista.map(function (a, i) {
          return '<li class="flex flex-wrap items-center gap-2 text-sm">' + B.chip(a.src) + "<span>" + e(a.nome) + '</span><span class="text-xs text-muted">' + e(a.tamanho) + '</span><button class="btn btn-ghost btn-xs" data-acao="wz_arquivo_del" data-destino="' + e(destino) + '" data-i="' + i + '" aria-label="Tirar ' + e(a.nome) + '">✕</button></li>';
        }).join("") + "</ul>" : "");
    },

    // ---- um job ao vivo, em três desenhos: "lista" (passos com ✓ / ✗), "steps" (daisyUI steps) e "compacto" (barra)
    job: function (nome, estilo, semAcoes) {
      var s = Proto.estado, j = s.wz_jobs[nome], ps = passosJob(nome, s);
      if (j.estado === "rodando" && !timers[nome]) rodar(nome);
      estilo = estilo || "lista";
      var falhaPasso = j.estado === "erro" ? ps[j.passo] : null;
      function marca(k) {
        if (j.estado === "parado") return "wait";
        if (k < j.passo || j.estado === "ok") return "ok";
        if (k === j.passo) return j.estado === "erro" ? "err" : j.estado === "espera" ? "you" : "run";
        return "wait";
      }
      function detalhe(p, k) {
        var m = marca(k);
        if (m === "ok") return '<span class="text-xs text-muted">' + e(p.ok) + "</span>";
        if (m === "run" && p.baixar) return '<span class="flex items-center gap-2 text-xs text-muted"><progress class="progress progress-primary w-32" value="' + j.pct + '" max="100"></progress>' + j.pct + "% de " + e(p.baixar) + "</span>";
        if (m === "run" && p.aviso) return '<span class="text-xs text-warning">Atenção: ' + e(p.aviso) + "</span>";
        if (m === "run") return '<span class="text-xs text-muted">em andamento…</span>';
        if (m === "err") return '<span class="text-xs text-error">' + e(p.falha.titulo) + "</span>";
        if (m === "you") return '<span class="text-xs text-warning">esperando você</span>';
        return "";
      }
      var corpo;
      if (estilo === "compacto") {
        var n = ps.length, feito = j.estado === "ok" ? n : j.passo + (ps[j.passo] && ps[j.passo].baixar ? j.pct / 100 : 0);
        var atual = ps[Math.min(j.passo, n - 1)] || { t: "" };
        var linha = j.estado === "parado" ? "Ainda não começou · " + n + " passos" : j.estado === "ok" ? "✓ Concluído · " + ps[n - 1].ok : j.estado === "erro" ? "✗ " + atual.falha.titulo : j.estado === "espera" ? "Esperando você: " + atual.t : "Passo " + (j.passo + 1) + " de " + n + ": " + atual.t;
        corpo = '<div class="flex flex-col gap-1"><progress class="progress ' + (j.estado === "erro" ? "progress-error" : j.estado === "ok" ? "progress-success" : "progress-primary") + ' w-full" value="' + Math.round(feito * 100) + '" max="' + n * 100 + '"></progress>' +
          '<p class="text-sm flex items-center gap-2">' + (j.estado === "rodando" ? '<span class="loading loading-spinner loading-xs"></span>' : "") + e(linha) + "</p>" +
          (j.estado === "rodando" && atual.baixar ? '<p class="text-xs text-muted">' + j.pct + "% de " + e(atual.baixar) + "</p>" : "") +
          (j.estado === "rodando" && atual.aviso ? '<p class="text-xs text-warning">Atenção: ' + e(atual.aviso) + "</p>" : "") + "</div>";
      } else if (estilo === "steps") {
        corpo = '<ul class="steps steps-vertical">' + ps.map(function (p, k) {
          var m = marca(k), cls = m === "ok" ? " step-success" : m === "err" ? " step-error" : m === "run" || m === "you" ? " step-primary" : "";
          var c = m === "ok" ? "✓" : m === "err" ? "✗" : String(k + 1);
          return '<li class="step' + cls + '" data-content="' + c + '"><span class="flex flex-col items-start text-left py-1"><span class="text-sm">' + e(p.t) + "</span>" + detalhe(p, k) + "</span></li>";
        }).join("") + "</ul>";
      } else {
        corpo = '<ul class="flex flex-col">' + ps.map(function (p, k) {
          var m = marca(k);
          var icone = m === "ok" ? '<span class="text-success w-5 text-center">✓</span>' : m === "err" ? '<span class="text-error w-5 text-center">✗</span>' : m === "run" ? '<span class="w-5 flex justify-center"><span class="loading loading-spinner loading-xs"></span></span>' : m === "you" ? '<span class="w-5 flex justify-center"><span class="status status-warning"></span></span>' : '<span class="w-5 flex justify-center"><span class="status"></span></span>';
          return '<li class="flex items-start gap-2 py-1.5 border-b border-line-soft last:border-0">' + icone + '<span class="flex flex-col min-w-0"><span class="text-sm' + (m === "wait" ? " text-muted" : "") + '">' + e(p.t) + "</span>" + detalhe(p, k) + "</span></li>";
        }).join("") + "</ul>";
      }
      var acoes = "";
      if (semAcoes) acoes = "";
      else if (falhaPasso) {
        acoes = '<div role="alert" class="alert alert-soft alert-error flex flex-col items-start gap-1"><p class="font-semibold">' + e(falhaPasso.falha.titulo) + '</p><p class="text-sm">' + e(falhaPasso.falha.causa) + " " + e(falhaPasso.falha.conserto) + "</p>" +
          '<button class="btn btn-sm btn-soft btn-error mt-1" data-acao="wz_job" data-nome="' + e(nome) + '">Tentar de novo</button></div>';
      } else if (j.estado === "espera") {
        acoes = '<div class="flex flex-wrap gap-2"><button class="btn btn-sm btn-soft" data-acao="wz_job_seguir" data-nome="' + e(nome) + '">' + (nome === "app" ? "Já cliquei em Instalar" : "O agente já chamou o Brain") + "</button></div>";
      }
      return '<div id="wz-job-' + e(nome) + '" data-estilo="' + e(estilo) + '"' + (semAcoes ? ' data-sem="1"' : "") + ' aria-live="polite" class="flex flex-col gap-2">' + corpo + acoes + "</div>";
    },
    estadoJob: function (s, nome) { return s.wz_jobs[nome].estado; },
    botaoJob: function (s, nome, rotulos) {
      var j = s.wz_jobs[nome];
      if (j.estado === "rodando") return '<button class="btn btn-sm btn-soft" disabled><span class="loading loading-spinner loading-xs"></span>' + e(rotulos.rodando || "Rodando…") + "</button>";
      if (j.estado === "erro" || j.estado === "espera") return "";
      return '<button class="btn btn-sm btn-soft" data-acao="wz_job" data-nome="' + e(nome) + '">' + e(j.estado === "ok" ? rotulos.denovo : rotulos.comecar) + "</button>";
    }
  });

  // ---------------------------------------------------------------- validação (as mesmas frases que o app usaria)
  function falta(s, passo) {
    var c = cfg(s);
    if (passo === "inicio" && !c.caminho) return "Escolha como você quer começar";
    if (passo === "voce") {
      if (!(c.perfil.nome || "").trim()) return "Preencha o seu nome para continuar";
      if (!(c.perfil.chamar || "").trim()) return "Diga como você quer ser chamado";
      if ((c.perfil.email || "").trim() && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(c.perfil.email.trim())) return "Confira o e-mail: falta algo antes ou depois do @";
      if (!c.turnos.length) return "Cadastre pelo menos um turno de trabalho";
    }
    if (passo === "sobre" && !temSobre(s)) return "Escreva sobre você ou solte um arquivo, ou pule este passo";
    if (passo === "agente") {
      if (!c.agente.id) return "Escolha um agente e conecte, ou pule este passo";
      var j = s.wz_jobs.conectar.estado;
      if (j === "parado" || j === "erro") return "Clique em Conectar para ligar o " + nomeAgente(s) + ", ou pule este passo";
    }
    if (passo === "memoria" && ext(s, "hindsight")) {
      if (c.memoria.modo === "completo" && (c.memoria.consentimento || "").trim() !== "ok") return "Para usar o modo completo, digite ok para concordar com o envio";
      if (c.memoria.modo !== "nenhum" && s.wz_jobs.memoria.estado === "parado") return "Clique em Instalar a memória (ela segue enquanto você avança) ou escolha Nenhum";
    }
    if (passo === "chaves" && ext(s, "hindsight") && c.memoria.modo === "completo" && !WZ.chaveValida(s)) return "Guarde a chave do LLM: o modo completo precisa dela";
    if (passo === "maquina" && !c.maquina.sync.length) return "Escolha pelo menos um horário para o Auto-sync";
    if (passo === "plan" && !(c.plan.texto || "").trim() && !c.plan.arquivos.length) return "Escreva um objetivo ou solte um plano, ou pule este passo";
    return null;
  }
  WZ.falta = falta;

  function novaTarefa(s, titulo) {
    var max = 0;
    (s.tarefas || []).forEach(function (t) { var n = parseInt(String(t.id).split("-")[1], 10); if (n > max) max = n; });
    var id = "TASK-" + String(Math.max(max, 12) + 1).padStart(4, "0");
    s.tarefas = s.tarefas || [];
    s.tarefas.unshift({ id: id, titulo: titulo, lista: "minhas", coluna: "a-fazer", prazo: null, esforco: 15, prioridade: "normal", projeto: null, prov: "declarado", fonte: "configuração" });
    (s.atividade = s.atividade || []).push({ hora: "agora", quem: "configuração", o_que: "Criou " + id, detalhe: titulo + " (passo pulado)" });
    return id;
  }
  function fecharPendencia(s, passo) {
    var p = pendencia(s, passo); if (!p) return;
    s.wz_pendencias = s.wz_pendencias.filter(function (x) { return x !== p; });
    var t = (s.tarefas || []).filter(function (x) { return x.id === p.tarefa; })[0];
    if (t) { t.coluna = "feita"; t.fechada = 0; }
  }
  function zerarJob(s, nome) { s.wz_jobs[nome] = { estado: "parado", passo: 0, pct: 0, tentativas: s.wz_jobs[nome].tentativas || 0 }; }

  // ---------------------------------------------------------------- ações
  Proto.acao("wz_continuar", function (s, d) {
    var passo = d.passo, msg = falta(s, passo), c = cfg(s);
    if (msg) return { aviso: msg, tipo: "erro" };
    fecharPendencia(s, passo);
    c.feitos[passo] = true;
    if (passo === "inicio") {
      if (c.caminho === "importar") return { aviso: "Abrindo a importação do Brain 2: ele fica intacto", ir: "#/imp-origem" };
      if (c.caminho === "demo") { s.sessao.pessoa_id = "voce"; return { aviso: "Abrindo a demo da padaria Forno & Farinha (pessoas fictícias)", ir: "#/inicio" }; }
    }
    var prox = vizinho(s, passo, 1);
    var aviso = null;
    if (passo === "agente" && s.wz_jobs.conectar.estado === "rodando") aviso = "A conexão segue enquanto você avança";
    if (passo === "memoria" && s.wz_jobs.memoria.estado === "rodando") aviso = "A memória segue instalando enquanto você avança";
    return { aviso: aviso, ir: prox ? "#/" + prox.tela : "#/wz-pronto" };
  });
  Proto.acao("wz_pular", function (s, d) {
    var titulo = PULAR[d.passo]; if (!titulo) return {};
    var p = pendencia(s, d.passo), id = p ? p.tarefa : null;
    if (!p) { id = novaTarefa(s, titulo); s.wz_pendencias.push({ passo: d.passo, titulo: titulo, tarefa: id }); }
    var prox = vizinho(s, d.passo, 1);
    return { aviso: "Passo pulado: virou a tarefa " + id + " “" + titulo + "”", ir: prox ? "#/" + prox.tela : "#/wz-pronto" };
  });
  Proto.acao("wz_agora_nao", function (s, d) {
    cfg(s).app.escolha = "agora-nao";
    var prox = vizinho(s, d.passo, 1);
    return { aviso: "Tudo bem: o Brain segue no navegador. Dá para instalar depois em Configurações › Aparência", ir: prox ? "#/" + prox.tela : "#/wz-pronto" };
  });
  Proto.acao("wz_caminho", function (s, d) { cfg(s).caminho = d.caminho; return {}; });
  Proto.acao("wz_turno_add", function (s, d) {
    if (!d.inicio || !d.fim) return { aviso: "Diga o início e o fim do turno", tipo: "erro" };
    if (minutos(d.fim) <= minutos(d.inicio) && minutos(d.fim) !== 0) return { aviso: "O turno precisa terminar depois de começar (um turno que passa da meia-noite termina em 00:00)", tipo: "erro" };
    cfg(s).turnos.push({ dias: d.dias || "seg–sex", inicio: d.inicio, fim: d.fim });
    return { aviso: "Turno " + (d.dias || "seg–sex") + " " + d.inicio + "–" + d.fim + " incluído" };
  });
  Proto.acao("wz_turno_del", function (s, d) {
    var t = cfg(s).turnos.splice(Number(d.i), 1)[0];
    return t ? { aviso: "Turno " + t.dias + " " + t.inicio + "–" + t.fim + " tirado" } : {};
  });
  var proximoSrc = function (s) { var c = cfg(s); return "SRC-" + String(32 + c.sobre.arquivos.length + c.plan.arquivos.length).padStart(4, "0"); };
  Proto.acao("wz_arquivo", function (s, d) {
    if (!d.arquivo || !d.arquivo.nome) return { aviso: "Escolha um arquivo", tipo: "erro" };
    var src = proximoSrc(s), kb = Math.max(1, Math.round((d.arquivo.tamanho || 0) / 1024));
    pegar(cfg(s), d.destino).arquivos.push({ nome: d.arquivo.nome, tamanho: kb + " KB", src: src });
    return { aviso: "“" + d.arquivo.nome + "” virou o original " + src };
  });
  Proto.acao("wz_exemplo", function (s, d) {
    var lista = pegar(cfg(s), d.destino).arquivos;
    if (lista.some(function (a) { return a.nome === d.nome; })) return { aviso: "Esse arquivo já está aqui", tipo: "erro" };
    var src = proximoSrc(s);
    lista.push({ nome: d.nome, tamanho: d.destino === "plan" ? "212 KB" : "86 KB", src: src });
    return { aviso: "“" + d.nome + "” virou o original " + src };
  });
  Proto.acao("wz_arquivo_del", function (s, d) {
    var a = pegar(cfg(s), d.destino).arquivos.splice(Number(d.i), 1)[0];
    return a ? { aviso: "“" + a.nome + "” tirado" } : {};
  });
  Proto.acao("wz_job", function (s, d) {
    var nome = d.nome, j = s.wz_jobs[nome], c = cfg(s); if (!j) return {};
    if (nome === "conectar" && !c.agente.id) return { aviso: "Escolha um agente primeiro", tipo: "erro" };
    if (nome === "conectar" && agente(s) && agente(s).achado === false) return { aviso: "O " + agente(s).nome + " não está nesta máquina. Instale e procure de novo", tipo: "erro" };
    if ((nome === "google" || nome === "perfil" || nome === "plano") && !conectado(s)) return { aviso: "Conecte o seu agente primeiro (passo Seu agente)", tipo: "erro" };
    if (nome === "plano" && !(c.plan.texto || "").trim() && !c.plan.arquivos.length) return { aviso: "Escreva um objetivo ou solte um plano primeiro", tipo: "erro" };
    if (nome === "perfil" && !temSobre(s)) return { aviso: "Escreva sobre você ou solte um arquivo primeiro", tipo: "erro" };
    if (j.estado === "rodando") return {};
    if (j.estado === "erro") { j.tentativas++; j.estado = "rodando"; }
    else { s.wz_jobs[nome] = j = { estado: "rodando", passo: 0, pct: 0, tentativas: j.tentativas || 0 }; }
    if (nome === "plano") c.plano_proposta = null;
    if (nome === "perfil") c.perfil_proposta = null;
    rodar(nome);
    return {};
  });
  Proto.acao("wz_job_seguir", function (s, d) {
    var j = s.wz_jobs[d.nome]; if (!j || j.estado !== "espera") return {};
    j.seguiu = true; j.estado = "rodando"; rodar(d.nome);
    return {};
  });
  Proto.acao("wz_agente_escolher", function (s, d) {
    var c = cfg(s), a = (s.wz_agentes || []).filter(function (x) { return x.id === d.id; })[0]; if (!a) return {};
    if (c.agente.id === a.id) return {};
    c.agente.id = a.id; zerarJob(s, "conectar"); zerarJob(s, "google");
    // As fontes que o agente lê viram sugestão no passo seguinte (N-09): marcamos junto.
    a.le.forEach(function (x) { c.extensoes[x] = true; });
    return { aviso: a.nome + " escolhido" + (a.achado === false ? " · ele não está nesta máquina" : "") };
  });
  Proto.acao("wz_alternar", function (s, d) {
    var c = cfg(s), v = !pegar(c, d.chave); por(c, d.chave, v);
    if (d.chave === "agente.escrita") zerarJob(s, "conectar");
    if (d.chave === "maquina.iniciar" && s.wz_jobs.maquina.estado === "ok") zerarJob(s, "maquina");
    return d.aviso ? { aviso: d.aviso + (v ? ": ligado" : ": desligado") } : {};
  });
  Proto.acao("wz_ext", function (s, d) {
    var c = cfg(s), it = catItem(s, d.id); if (!it) return {};
    var liga = !c.extensoes[d.id], extras = [];
    c.extensoes[d.id] = liga;
    if (liga) {
      it.requires.forEach(function (r) { if (!c.extensoes[r]) { c.extensoes[r] = true; extras.push(catItem(s, r).t); } });
      return { aviso: extras.length ? it.t + " precisa de " + extras.join(" e ") + ": marcamos junto" : it.t + " marcada" + (d.id === "hindsight" ? " · o passo Memória apareceu" : "") };
    }
    (s.wz_catalogo || []).forEach(function (o) { if (c.extensoes[o.id] && o.requires.indexOf(d.id) >= 0) { c.extensoes[o.id] = false; extras.push(o.t); } });
    return { aviso: extras.length ? it.t + " desmarcada; " + extras.join(" e ") + " também saiu (depende dela)" : it.t + " desmarcada" + (d.id === "hindsight" ? " · o passo Memória sumiu" : "") };
  });
  Proto.acao("wz_pacote", function (s, d) {
    var c = cfg(s), PAC = {
      essencial: ["hindsight", "google", "slack", "jira", "granola"],
      portfolio: ["hindsight", "google", "slack", "jira", "granola", "processes", "opportunities", "opportunity_drive"],
      tudo: (s.wz_catalogo || []).map(function (x) { return x.id; }),
      minimo: []
    }, lista = PAC[d.pacote]; if (!lista) return {};
    Object.keys(c.extensoes).forEach(function (k) { c.extensoes[k] = lista.indexOf(k) >= 0; });
    return { aviso: { essencial: "Essencial", portfolio: "Gestão do portfólio", tudo: "Tudo", minimo: "Só o básico" }[d.pacote] + ": " + lista.length + " extens" + (lista.length === 1 ? "ão marcada" : "ões marcadas") };
  });
  Proto.acao("wz_fonte", function (s, d) {
    var c = cfg(s); c.fontes[d.id] = !c.fontes[d.id];
    var f = (s.wz_fontes || []).filter(function (x) { return x.id === d.id; })[0];
    return { aviso: (f ? f.nome : d.id) + (c.fontes[d.id] ? ": o agente vai ler" : ": o agente não lê") };
  });
  Proto.acao("wz_modo", function (s, d) {
    var c = cfg(s), antes = c.memoria.modo; if (antes === d.modo) return {};
    c.memoria.modo = d.modo;
    if ((antes === "nenhum") !== (d.modo === "nenhum")) zerarJob(s, "memoria");
    if (d.modo !== "completo") c.memoria.consentimento = "";
    return {};
  });
  Proto.acao("wz_chave", function (s, d) {
    var v = (d.chave || "").trim();
    if (!v) return { aviso: "Cole a chave antes de guardar", tipo: "erro" };
    if (v.length < 12) return { aviso: "Essa chave parece curta demais. Confira se colou inteira", tipo: "erro" };
    // Só escrita (M-05): o valor não fica em lugar nenhum do protótipo; guardamos só que existe.
    cfg(s).chave_llm = { provedor: cfg(s).memoria.llm, quando: B.data(0) };
    return { aviso: "Chave guardada. Ela nunca volta à tela" };
  });
  Proto.acao("wz_chave_trocar", function (s) { cfg(s).chave_llm = null; return { aviso: "Cole a chave nova" }; });
  Proto.acao("wz_porta", function (s, d) {
    var c = cfg(s); c.portas[d.id] = !c.portas[d.id];
    var nome = { focus: "Foco na agenda", opportunity_drive: "Pastas de oportunidade", backup: "Backup" }[d.id] || d.id;
    return { aviso: "Porta " + nome + (c.portas[d.id] ? " ligada: cada envio ainda pede a sua aprovação" : " desligada") };
  });
  Proto.acao("wz_sync_add", function (s, d) {
    var c = cfg(s), h = d.hora; if (!h) return { aviso: "Escolha um horário", tipo: "erro" };
    if (c.maquina.sync.indexOf(h) >= 0) return { aviso: "O Auto-sync já roda às " + h, tipo: "erro" };
    c.maquina.sync.push(h); c.maquina.sync.sort();
    if (s.wz_jobs.maquina.estado === "ok") zerarJob(s, "maquina");
    return { aviso: "Auto-sync também às " + h };
  });
  Proto.acao("wz_sync_del", function (s, d) {
    var c = cfg(s), h = c.maquina.sync.splice(Number(d.i), 1)[0];
    if (s.wz_jobs.maquina.estado === "ok") zerarJob(s, "maquina");
    return h ? { aviso: "Auto-sync das " + h + " tirado" } : {};
  });
  Proto.acao("wz_aba", function (s, d) { cfg(s).ui = cfg(s).ui || {}; cfg(s).ui[d.onde] = d.aba; return {}; });
  Proto.acao("wz_navegador", function (s, d) { cfg(s).app.ver = d.nome; return {}; });
  Proto.acao("wz_app_instalar", function (s, d) {
    var nav = d.fixo ? s.wz_maquina.navegador : cfg(s).app.ver || s.wz_maquina.navegador;
    if (nav === "Firefox" && !d.fixo) return { aviso: "O Firefox não instala apps. O ícone Brain basta: ele abre o Brain numa aba", tipo: "erro" };
    cfg(s).app.escolha = "instalar";
    var j = s.wz_jobs.app; if (j.estado === "rodando" || j.estado === "espera") return {};
    s.wz_jobs.app = { estado: "rodando", passo: 0, pct: 0, tentativas: 0 }; rodar("app");
    return {};
  });
  Proto.acao("wz_perfil_aplicar", function (s) {
    var c = cfg(s); c.perfil_proposta = "aplicada";
    if (!(c.perfil.papel || "").trim()) c.perfil.papel = "Sócio-padeiro";
    (s.atividade = s.atividade || []).push({ hora: "agora", quem: "você", o_que: "Aplicou o perfil proposto", detalhe: "a partir de Sobre você (C-10)" });
    return { aviso: "Perfil aplicado. Dá para mudar em Configurações › Perfil" };
  });
  Proto.acao("wz_perfil_descartar", function (s) { cfg(s).perfil_proposta = "descartada"; zerarJob(s, "perfil"); return { aviso: "Proposta descartada; o seu texto continua guardado" }; });
  Proto.acao("wz_plano_aprovar", function (s) {
    var c = cfg(s); if (c.plano_proposta !== "pronta") return {};
    c.plano_proposta = "aprovada";
    (s.atividade = s.atividade || []).push({ hora: "agora", quem: "você", o_que: "Aprovou a árvore de objetivos", detalhe: "3 objetivos, 4 projetos (portão estrutural)" });
    return { aviso: "Árvore aprovada: 3 objetivos e 4 projetos criados" };
  });
  Proto.acao("wz_plano_descartar", function (s) { cfg(s).plano_proposta = "descartada"; zerarJob(s, "plano"); return { aviso: "Proposta descartada. Ajuste o texto e peça de novo" }; });
  Proto.acao("wz_copiar", function (s, d) {
    return { aviso: d.oque === "diagnostico" ? "Diagnóstico copiado: sem caminhos pessoais e sem segredos" : "Detalhes copiados. Cole na configuração do seu agente" };
  });
  Proto.acao("wz_falha_rever", function (s) { s.wz_jobs.falha = { estado: "erro", passo: 1, pct: 0, tentativas: 1 }; return {}; });
  Proto.acao("wz_concluir", function (s) {
    var c = cfg(s);
    c.concluido = true; c.feitos.pronto = true;
    if ((c.perfil.nome || "").trim()) s.dono = Object.assign({}, s.dono, { nome: c.perfil.nome.trim(), papel: c.perfil.papel || s.dono.papel });
    (s.atividade = s.atividade || []).push({ hora: "agora", quem: "você", o_que: "Concluiu a configuração", detalhe: Object.keys(c.extensoes).filter(function (k) { return c.extensoes[k]; }).length + " extensões ligadas" });
    return { aviso: "Tudo pronto. Bem-vindo ao Brain", ir: "#/inicio" };
  });
})();

// ======================================================================================= 1 · Boas-vindas
// wz-inicio (B-13, N-09): três caminhos: começar do zero, importar do Brain 2 (extensão brain2_import, sempre disponível
// no wizard) ou olhar a demo (só elenco fictício). Escolher marca o caminho; Continuar segue por ele.
(function () {
  var e = Proto.esc;
  var CAMINHOS = [
    { id: "novo", t: "Começar do zero", d: "Perfil, agente, o que usar, fontes. Uns 10 minutos; dá para sair e voltar.", depois: "Os próximos 11 passos, um de cada vez." },
    { id: "importar", t: "Importar do Brain 2", d: "Traz tudo, com relatório de conferência; o Brain 2 fica intacto.", depois: "Você escolhe a pasta do Brain 2 e confere o relatório antes de trocar." },
    { id: "demo", t: "Ver a demo", d: "A padaria Forno & Farinha, para conhecer. Só pessoas fictícias.", depois: "Abre o Brain com dados de exemplo; nada é gravado nos seus dados." }
  ];
  function sel(c, id) { return WZ.cfg(c.estado).caminho === id; }
  function q(c, html) { return WZ.quadro(c, "inicio", html); }

  Proto.tela("wz-inicio", {
    titulo: "Configuração · Boas-vindas",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Três cartões lado a lado", porque: "Os três caminhos com o mesmo peso: quem vem do Brain 2 vê a importação tão rápido quanto quem começa do zero.", render: function (c) {
        return q(c, '<div class="grid md:grid-cols-3 gap-4">' + CAMINHOS.map(function (k, i) {
          var on = sel(c, k.id);
          return '<div class="card card-border bg-base-100 cursor-pointer hover:bg-base-200 ' + (on ? "border-primary border-2" : "") + '" data-acao="wz_caminho" data-caminho="' + e(k.id) + '">' +
            '<div class="card-body gap-2"><div class="flex items-center gap-2"><span class="badge badge-ghost badge-sm">' + (i + 1) + '</span><h2 class="card-title text-base flex-1">' + e(k.t) + "</h2></div>" +
            '<p class="text-sm text-muted flex-1">' + e(k.d) + "</p>" + (k.id === "importar" ? '<p class="text-xs text-muted">vem da extensão de importação, já disponível aqui</p>' : "") +
            '<div class="card-actions"><button class="btn btn-sm ' + (on ? "btn-active" : "btn-soft") + '" aria-pressed="' + on + '">' + (on ? "✓ Escolhido" : "Escolher") + "</button></div></div></div>";
        }).join("") + "</div>");
      } },
      b: { nome: "Lista com o que vem depois", porque: "Cada caminho diz o que acontece em seguida, para escolher sem adivinhar.", render: function (c) {
        return q(c, '<ul class="list bg-base-100 rounded-box border border-base-300">' + CAMINHOS.map(function (k) {
          var on = sel(c, k.id);
          return '<li class="list-row items-start cursor-pointer" data-acao="wz_caminho" data-caminho="' + e(k.id) + '"><input type="radio" class="radio radio-primary radio-sm mt-1" name="caminho" aria-label="' + e(k.t) + '"' + (on ? " checked" : "") + ">" +
            '<div class="flex flex-col gap-1"><p class="font-semibold">' + e(k.t) + '</p><p class="text-sm">' + e(k.d) + '</p><p class="text-xs text-muted">Depois: ' + e(k.depois) + "</p></div></li>";
        }).join("") + "</ul>");
      } },
      c: { nome: "Começar em destaque", porque: "Quase todo mundo começa do zero: esse caminho ocupa a tela, os outros dois ficam logo abaixo.", render: function (c) {
        var k = CAMINHOS[0], on = sel(c, "novo");
        return q(c, '<div class="card card-border bg-base-100 w-full cursor-pointer hover:bg-base-200 ' + (on ? "border-primary border-2" : "") + '" data-acao="wz_caminho" data-caminho="novo"><div class="card-body gap-2 lg:p-8">' +
          '<h2 class="text-lg font-semibold">' + e(k.t) + "</h2>" +
          '<p>' + e(k.d) + '</p><ol class="text-sm text-muted list-decimal ml-5"><li>Você: nome, rotina e o que faz</li><li>Conexões: agente, extensões, fontes, memória, chaves</li><li>O cérebro e o começo: máquina, app, objetivos</li></ol>' +
          '<div class="card-actions"><button class="btn btn-sm ' + (on ? "btn-active" : "btn-soft") + '" aria-pressed="' + on + '">' + (on ? "✓ Escolhido" : "Escolher este caminho") + "</button></div></div></div>" +
          WZ.rotulo("Outros caminhos") + '<div class="grid sm:grid-cols-2 gap-3">' + CAMINHOS.slice(1).map(function (o) {
            var s2 = sel(c, o.id);
            return '<button class="flex flex-col items-start gap-1 rounded-box border p-3 text-left cursor-pointer hover:bg-base-200 ' + (s2 ? "border-primary" : "border-base-300") + '" data-acao="wz_caminho" data-caminho="' + e(o.id) + '"><span class="font-medium">' + e(o.t) + (s2 ? " ✓" : "") + '</span><span class="text-xs text-muted">' + e(o.d) + "</span></button>";
          }).join("") + "</div>");
      } },
      d: { nome: "Uma pergunta só", porque: "Responde “você já usa o Brain 2?” e o caminho certo aparece explicado logo abaixo.", render: function (c) {
        var atual = WZ.cfg(c.estado).caminho, k = CAMINHOS.filter(function (x) { return x.id === atual; })[0];
        var botoes = [["importar", "Sim, quero trazer tudo"], ["novo", "Não, começar do zero"], ["demo", "Só quero olhar a demo"]];
        return q(c, WZ.cartao("Você já usa o Brain 2?", '<div class="join join-vertical sm:join-horizontal">' + botoes.map(function (b) {
          return '<button class="btn join-item ' + (atual === b[0] ? "btn-active" : "") + '" data-acao="wz_caminho" data-caminho="' + e(b[0]) + '" aria-pressed="' + (atual === b[0]) + '">' + e(b[1]) + "</button>";
        }).join("") + "</div>" +
          (k ? '<div class="rounded-box bg-base-200 p-4 flex flex-col gap-1"><p class="font-semibold">' + e(k.t) + '</p><p class="text-sm">' + e(k.d) + '</p><p class="text-xs text-muted">Depois: ' + e(k.depois) + "</p></div>"
             : '<p class="text-sm text-muted">Escolha uma resposta para ver o que acontece em seguida.</p>')));
      } }
    }
  });
})();

// ======================================================================================= 2 · Você e sua rotina
// wz-voce (B-14): nome, como chamar, papel, e-mail e turnos (vários por dia, sem férias nem almoço). O fuso vem sempre
// da máquina. Os turnos alimentam Foco, Hoje e o horário sugerido do Auto-sync (passo A máquina).
(function () {
  var e = Proto.esc;
  function campos(s, cols) {
    return '<div class="grid ' + (cols || "sm:grid-cols-2") + ' gap-x-4">' +
      WZ.campoTexto(s, "perfil.nome", "Nome", { obrigatorio: true, placeholder: "Ex.: Você (demo)" }) +
      WZ.campoTexto(s, "perfil.chamar", "Como chamar", { obrigatorio: true, placeholder: "Ex.: Você" }) +
      WZ.campoTexto(s, "perfil.papel", "Papel", { placeholder: "Ex.: Sócio-padeiro" }) +
      WZ.campoTexto(s, "perfil.email", "E-mail", { tipo: "email", placeholder: "voce@example.com" }) + "</div>";
  }
  function fuso(s) { return '<p class="text-xs text-muted">Fuso: ' + e(s.wz_maquina.fuso) + ", sempre o da máquina.</p>"; }
  function lista(s) {
    var t = WZ.cfg(s).turnos;
    if (!t.length) return '<p class="text-sm text-muted">Nenhum turno ainda. Inclua pelo menos um: Foco e Hoje usam os turnos.</p>';
    return '<ul class="flex flex-col">' + t.map(function (x, i) {
      return '<li class="flex items-center gap-2 py-1.5 border-b border-line-soft last:border-0"><span class="badge badge-ghost w-20">' + e(x.dias) + '</span><span class="flex-1 font-mono text-sm">' + e(x.inicio) + "–" + e(x.fim) + "</span>" +
        '<button class="btn btn-ghost btn-xs" data-acao="wz_turno_del" data-i="' + i + '" aria-label="Tirar o turno ' + e(x.dias + " " + x.inicio) + '">✕</button></li>';
    }).join("") + "</ul>";
  }
  function form() {
    return '<form class="flex flex-wrap items-end gap-2" data-acao="wz_turno_add"><label class="flex flex-col text-xs gap-1">Dias<select class="select select-sm w-28" name="dias">' +
      WZ.DIAS.map(function (d) { return "<option>" + e(d) + "</option>"; }).join("") + '</select></label>' +
      '<label class="flex flex-col text-xs gap-1">Começa<input class="input input-sm w-28" type="time" name="inicio" value="19:00"></label>' +
      '<label class="flex flex-col text-xs gap-1">Termina<input class="input input-sm w-28" type="time" name="fim" value="22:00"></label>' +
      '<button class="btn btn-sm btn-soft">+ Turno</button></form>';
  }
  function chips(s) {
    var t = WZ.cfg(s).turnos;
    return '<div class="flex flex-wrap gap-2">' + (t.length ? t.map(function (x, i) {
      return '<span class="badge badge-lg badge-ghost gap-1">' + e(x.dias) + " " + e(x.inicio) + "–" + e(x.fim) + '<button class="btn btn-ghost btn-xs btn-circle" data-acao="wz_turno_del" data-i="' + i + '" aria-label="Tirar">✕</button></span>';
    }).join("") : '<span class="text-sm text-muted">Nenhum turno ainda.</span>') + "</div>";
  }
  var SEMANA = ["seg", "ter", "qua", "qui", "sex", "sáb", "dom"];
  function vale(d, dia) { return d === dia || d === "todo dia" || (d === "seg–sex" && SEMANA.indexOf(dia) < 5); }
  function semana(s) {
    var t = WZ.cfg(s).turnos, ini = 5 * 60, fim = 24 * 60, larg = fim - ini;
    return '<div class="flex flex-col gap-1">' + SEMANA.map(function (dia) {
      var barras = t.filter(function (x) { return vale(x.dias, dia); }).map(function (x) {
        var a = Math.max(WZ.minutos(x.inicio), ini), b = WZ.minutos(x.fim) || fim;
        return '<span class="absolute inset-y-0 rounded bg-primary/70 text-primary-content text-2xs px-1 overflow-hidden whitespace-nowrap" style="left:' + ((a - ini) / larg * 100).toFixed(1) + "%;width:" + Math.max(2, (b - a) / larg * 100).toFixed(1) + '%">' + e(x.inicio) + "</span>";
      }).join("");
      return '<div class="flex items-center gap-2"><span class="w-8 text-xs text-muted">' + e(dia) + '</span><div class="relative flex-1 h-6 rounded bg-base-200">' + barras + "</div></div>";
    }).join("") + '<div class="flex gap-2 text-2xs text-muted"><span class="w-8"></span><div class="flex-1 flex justify-between"><span>05h</span><span>09h</span><span>13h</span><span>17h</span><span>21h</span><span>24h</span></div></div></div>';
  }
  function resumoTurnos(s) {
    var t = WZ.cfg(s).turnos; if (!t.length) return "nenhum turno";
    var g = {}; t.forEach(function (x) { (g[x.dias] = g[x.dias] || []).push(x.inicio + "–" + x.fim); });
    return Object.keys(g).map(function (k) { return k + " " + g[k].join(" · "); }).join("; ");
  }
  function q(c, html) { return WZ.quadro(c, "voce", html); }

  Proto.tela("wz-voce", {
    titulo: "Configuração · Você e sua rotina",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Formulário em duas colunas", porque: "Os quatro campos de uma vez e os turnos numa lista: o jeito mais curto de passar pelo passo.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao(null, campos(s) + fuso(s)) + WZ.cartao("Turnos", lista(s) + form() + '<p class="text-xs text-muted">Vários turnos por dia valem (quem também trabalha à noite). Sem férias e sem almoço.</p>'));
      } },
      b: { nome: "Uma pergunta por bloco", porque: "Três perguntas em linguagem de conversa, uma embaixo da outra, iguais no celular e no computador.", render: function (c) {
        var s = c.estado;
        return q(c, '<div class="flex flex-col gap-4 max-w-2xl">' +
          WZ.cartao("Como você se chama?", '<div class="grid sm:grid-cols-2 gap-x-4">' + WZ.campoTexto(s, "perfil.nome", "Nome", { obrigatorio: true, placeholder: "Ex.: Você (demo)" }) + WZ.campoTexto(s, "perfil.chamar", "Como chamar", { obrigatorio: true, placeholder: "Ex.: Você", ajuda: "é assim que o Brain fala com você no Hoje e nos resumos" }) + "</div>") +
          WZ.cartao("O que você faz?", '<div class="grid sm:grid-cols-2 gap-x-4">' + WZ.campoTexto(s, "perfil.papel", "Papel", { placeholder: "Ex.: Sócio-padeiro" }) + WZ.campoTexto(s, "perfil.email", "E-mail", { tipo: "email", placeholder: "voce@example.com" }) + "</div>") +
          WZ.cartao("Quando você trabalha?", chips(s) + form() + fuso(s)) + "</div>");
      } },
      c: { nome: "Semana desenhada", porque: "Os turnos aparecem numa semana: dá para conferir de olho que o sábado cedo e a noite estão lá antes de o Foco usar.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao(null, campos(s, "sm:grid-cols-2 lg:grid-cols-4") + fuso(s)) +
          WZ.cartao("Sua semana", semana(s) + form() + '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Lista de turnos (' + WZ.cfg(s).turnos.length + ')</summary><div class="collapse-content">' + lista(s) + "</div></details>"));
      } },
      d: { nome: "Cartão de apresentação", porque: "Ao lado do formulário, como o Brain vai chamar você e quando o Auto-sync roda, atualizando enquanto você digita.", render: function (c) {
        var s = c.estado, p = WZ.cfg(s).perfil;
        var previa = '<aside class="card card-border bg-base-200 lg:sticky lg:top-4"><div class="card-body gap-2">' + WZ.rotulo("Assim o Brain fala com você") +
          '<p class="text-lg font-semibold">Bom dia, <span data-espelho="perfil.chamar" data-vazio="…">' + e(p.chamar || "…") + "</span></p>" +
          '<p class="text-sm"><span data-espelho="perfil.nome" data-vazio="(seu nome)">' + e(p.nome || "(seu nome)") + '</span> · <span data-espelho="perfil.papel" data-vazio="(papel)">' + e(p.papel || "(papel)") + "</span></p>" +
          '<p class="text-xs text-muted" data-espelho="perfil.email" data-vazio="sem e-mail">' + e(p.email || "sem e-mail") + "</p>" +
          '<div class="divider my-1"></div><p class="text-sm"><span class="text-muted">Turnos:</span> ' + e(resumoTurnos(s)) + '</p><p class="text-sm"><span class="text-muted">Auto-sync sugerido:</span> ' + e(WZ.syncSugerido(s)) + ", 20 min antes do primeiro turno</p></div></aside>";
        return q(c, '<div class="grid lg:grid-cols-[minmax(0,1fr)_18rem] gap-4 items-start"><div class="flex flex-col gap-4">' + WZ.cartao(null, campos(s, "grid-cols-1") + fuso(s)) + WZ.cartao("Turnos", lista(s) + form()) + "</div>" + previa + "</div>");
      } }
    }
  });
})();

// ======================================================================================= 3 · Sobre você
// wz-sobre (B-13, C-10, U6): texto livre ou um arquivo (onboarding, CV, descrição de cargo). O arquivo vira um original;
// o agente propõe o perfil e você aplica. Como o agente só conecta no passo 4, a proposta chega quando ele estiver
// conectado (aqui mesmo, se você voltar, ou em Revisão). Pular nunca é silencioso: vira a tarefa "Completar seu perfil".
(function () {
  var e = Proto.esc;
  var DROP = "ou solte um arquivo aqui (CV, descrição de cargo, documento de onboarding)";
  function texto(s, linhas) { return WZ.campoTexto(s, "sobre.texto", "Conte do seu trabalho", { area: true, linhas: linhas || 5, placeholder: "o que você faz, com quem, o que importa agora…" }); }
  function arq(s) { return WZ.arquivos(s, "sobre", DROP, "descricao-de-cargo-socio.pdf"); }
  function proposta(s, estilo) {
    var c = WZ.cfg(s), A = WZ.nomeAgente(s);
    if (!WZ.conectado(s)) return '<div class="alert alert-soft alert-info text-sm">Quando o seu agente estiver conectado (próximo passo), ele lê isto e propõe o seu perfil. Você confere e aplica; nada muda sozinho.</div>';
    if (c.perfil_proposta === "aplicada") return '<div class="alert alert-soft alert-success text-sm">✓ Perfil aplicado. Dá para mudar em Configurações › Perfil.</div>';
    if (c.perfil_proposta === "pronta") return '<div class="rounded-box border border-primary/40 bg-base-200 p-3 flex flex-col gap-2"><p class="font-semibold">O ' + e(A) + " propõe este perfil</p>" +
      '<dl class="grid grid-cols-[8rem_minmax(0,1fr)] gap-x-3 gap-y-1 text-sm">' + s.wz_perfil_proposta.map(function (r) { return '<dt class="text-muted">' + e(r[0]) + "</dt><dd>" + e(r[1]) + "</dd>"; }).join("") + "</dl>" +
      '<div class="flex gap-2"><button class="btn btn-sm btn-soft" data-acao="wz_perfil_aplicar">Aplicar no perfil</button><button class="btn btn-sm btn-ghost" data-acao="wz_perfil_descartar">Descartar</button></div></div>';
    return WZ.job("perfil", estilo || "lista") + '<div>' + WZ.botaoJob(s, "perfil", { comecar: "Pedir a proposta ao " + A, denovo: "Pedir de novo", rodando: "Lendo…" }) + "</div>";
  }
  function q(c, html) { return WZ.quadro(c, "sobre", html); }

  Proto.tela("wz-sobre", {
    titulo: "Configuração · Sobre você",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Texto e arquivo empilhados", porque: "Escreve, ou solta o arquivo logo abaixo; o aviso de que pular vira tarefa fica à vista.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao(null, texto(s) + arq(s) + '<p class="text-xs text-muted">Pular cria uma tarefa visível: “Completar seu perfil”.</p>') + proposta(s));
      } },
      b: { nome: "Escrever ou enviar, em abas", porque: "Quem tem um documento pronto vai direto à aba do arquivo; quem não tem, escreve.", render: function (c) {
        var s = c.estado, ui = WZ.cfg(s).ui || {}, aba = ui.sobre || (WZ.cfg(s).sobre.arquivos.length ? "arquivo" : "escrever");
        return q(c, '<div role="tablist" class="tabs tabs-border">' +
          '<input type="radio" name="wz-sobre-aba" role="tab" class="tab" aria-label="Escrever" data-acao="wz_aba" data-onde="sobre" data-aba="escrever"' + (aba === "escrever" ? " checked" : "") + '><div role="tabpanel" class="tab-content pt-4">' + texto(s, 7) + "</div>" +
          '<input type="radio" name="wz-sobre-aba" role="tab" class="tab" aria-label="Enviar um arquivo" data-acao="wz_aba" data-onde="sobre" data-aba="arquivo"' + (aba === "arquivo" ? " checked" : "") + '><div role="tabpanel" class="tab-content pt-4">' + arq(s) + "</div></div>" +
          WZ.cartao("O que o agente faz com isto", proposta(s)));
      } },
      c: { nome: "Três perguntas guiadas", porque: "Responder três perguntas curtas é mais fácil que encarar uma caixa vazia; o arquivo continua ao lado.", render: function (c) {
        var s = c.estado;
        return q(c, '<div class="grid lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4 items-start">' +
          WZ.cartao(null, WZ.campoTexto(s, "sobre.faz", "O que você faz?", { area: true, linhas: 2, placeholder: "Ex.: cuido da padaria com a minha sócia e toco a abertura do segundo ponto" }) +
            WZ.campoTexto(s, "sobre.com", "Com quem você trabalha?", { area: true, linhas: 2, placeholder: "Ex.: Marina-demo (sócia), Heitor-demo (padeiro-chefe), Sônia-demo (contadora)" }) +
            WZ.campoTexto(s, "sobre.agora", "O que importa agora?", { area: true, linhas: 2, placeholder: "Ex.: abrir o segundo ponto sem desandar o primeiro" })) +
          '<div class="flex flex-col gap-4">' + WZ.cartao("Tem um documento?", arq(s)) + proposta(s, "compacto") + "</div></div>");
      } },
      d: { nome: "O caminho do texto ao lado", porque: "Mostra, enquanto você escreve, o que acontece depois: vira original, o agente propõe, você aplica.", render: function (c) {
        var s = c.estado, b = WZ.cfg(s).sobre, tem = WZ.temSobre(s), conect = WZ.conectado(s), pp = WZ.cfg(s).perfil_proposta;
        var etapas = [["Vira um original", tem ? (b.arquivos.length ? b.arquivos.map(function (a) { return a.src; }).join(", ") : "o texto vira SRC-0032") : "espera o seu texto ou arquivo", tem],
          ["O agente lê e propõe o perfil", conect ? (pp === "pronta" || pp === "aplicada" ? "proposta pronta" : "pronto para pedir") : "depois de conectar o agente (próximo passo)", pp === "pronta" || pp === "aplicada"],
          ["Você confere e aplica", pp === "aplicada" ? "aplicado" : "nada muda sem você", pp === "aplicada"]];
        return q(c, '<div class="grid lg:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] gap-4 items-start">' + WZ.cartao(null, texto(s, 8) + arq(s)) +
          WZ.cartao("O que acontece depois", '<ul class="steps steps-vertical">' + etapas.map(function (x) {
            return '<li class="step' + (x[2] ? " step-primary" : "") + '" data-content="' + (x[2] ? "✓" : "·") + '"><span class="flex flex-col items-start text-left py-1"><span class="text-sm">' + e(x[0]) + '</span><span class="text-xs text-muted">' + e(x[1]) + "</span></span></li>";
          }).join("") + "</ul>" + (conect ? proposta(s) : "")) + "</div>");
      } }
    }
  });
})();

// ======================================================================================= 4 · Seu agente
// wz-agente (F-09, U4): detectar só destaca, quem escolhe é você. A detecção é um job ao vivo (falha na primeira vez com
// o conserto em palavras simples; passa em "Tentar de novo"). Conectar é outro job (token, registro, skill, lembrete de
// memória) e termina em "testar agora". Sem agente o Brain funciona; o processamento de documentos espera. Windows: o
// agente roda no WSL2 (N-10).
(function () {
  var e = Proto.esc;
  function procurou(s) { return s.wz_jobs.detectar.estado === "ok"; }
  function situacao(s, a) {
    if (a.achado === null) return '<span class="badge badge-ghost badge-sm">manual</span>';
    if (!procurou(s)) return '<span class="badge badge-ghost badge-sm">ainda não procurado</span>';
    return a.achado ? '<span class="badge badge-soft badge-success badge-sm">detectado</span>' : '<span class="badge badge-ghost badge-sm">não encontrado</span>';
  }
  function escolhido(s, a) { return WZ.cfg(s).agente.id === a.id; }
  function botaoDetectar(s) { return WZ.botaoJob(s, "detectar", { comecar: "Procurar agentes nesta máquina", denovo: "Procurar de novo", rodando: "Procurando…" }); }
  function cartao(s, a) {
    var on = escolhido(s, a), destaque = procurou(s) && a.achado;
    return '<div class="card card-border bg-base-100 cursor-pointer hover:bg-base-200 ' + (on ? "border-primary border-2" : destaque ? "border-primary/40" : "") + '" data-acao="wz_agente_escolher" data-id="' + e(a.id) + '">' +
      '<div class="card-body p-4 gap-1"><div class="flex items-center gap-2"><span class="font-semibold flex-1">' + e(a.nome) + "</span>" + situacao(s, a) + "</div>" +
      '<p class="text-xs text-muted">' + e(procurou(s) || a.achado === null ? a.obs : "aparece depois da procura") + "</p>" +
      '<div><button class="btn btn-xs ' + (on ? "btn-active" : "btn-ghost") + '" aria-pressed="' + on + '">' + (on ? "✓ Escolhido" : "Escolher") + "</button></div></div></div>";
  }
  function conexao(s, estilo) {
    var c = WZ.cfg(s), a = WZ.agente(s), j = s.wz_jobs.conectar;
    if (!a) return '<p class="text-sm text-muted">Escolha um agente para conectar. Sem agente o Brain funciona; o processamento de documentos espera.</p>';
    var escrita = '<label class="label text-sm"><input type="checkbox" class="checkbox checkbox-sm" data-acao="wz_alternar" data-chave="agente.escrita"' + (c.agente.escrita ? " checked" : "") + "> Deixar o agente escrever no Brain (opcional; ler e propor já vêm ligados)</label>";
    var detalhes = a.id === "outro" ? '<div class="rounded-box bg-base-200 p-3 text-sm flex flex-col gap-1"><p><span class="text-muted">Endereço do Brain:</span> <span class="font-mono">http://127.0.0.1:8790/mcp</span></p><p class="text-muted text-xs">O token aparece uma vez, quando você copia.</p>' +
      '<div><button class="btn btn-xs btn-soft" data-acao="wz_copiar" data-oque="detalhes">Copiar os detalhes</button></div></div>' : "";
    var teste = j.estado === "ok" ? '<div class="alert alert-soft alert-success text-sm">✓ O ' + e(a.nome) + " respondeu pelo Brain: “Brain novo, 0 tarefas abertas, tudo certo.”</div>" : "";
    return '<div class="flex flex-col gap-3">' + (j.estado === "parado" ? escrita : "") + detalhes + WZ.job("conectar", estilo || "lista") + teste +
      "<div>" + WZ.botaoJob(s, "conectar", { comecar: "Conectar o " + a.nome, denovo: "Testar agora de novo", rodando: "Conectando…" }) + "</div></div>";
  }
  var NOTA = '<p class="text-xs text-muted">Sem agente o Brain funciona; o processamento de documentos espera. No Windows, o agente roda dentro do WSL2.</p>';
  function q(c, html) { return WZ.quadro(c, "agente", html); }

  Proto.tela("wz-agente", {
    titulo: "Configuração · Seu agente",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Grade de agentes, conexão embaixo", porque: "Os quatro agentes de relance, com os encontrados destacados; a conexão roda logo abaixo do escolhido.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao("Procurar", WZ.job("detectar", "compacto") + "<div>" + botaoDetectar(s) + "</div>") +
          '<div class="grid sm:grid-cols-2 gap-3">' + s.wz_agentes.map(function (a) { return cartao(s, a); }).join("") + "</div>" +
          WZ.cartao(WZ.agente(s) ? "Conectar o " + WZ.nomeAgente(s) : "Conectar", conexao(s, "lista")) + NOTA);
      } },
      b: { nome: "Lista que se resolve ao vivo", porque: "A procura acontece na própria lista: cada agente ganha o resultado na linha dele, e a escolha é ali mesmo.", render: function (c) {
        var s = c.estado, j = s.wz_jobs.detectar;
        var linhas = '<ul class="list bg-base-100 rounded-box border border-base-300">' + s.wz_agentes.map(function (a) {
          var on = escolhido(s, a);
          var st = j.estado === "rodando" && a.achado !== null ? '<span class="loading loading-spinner loading-xs"></span>' : situacao(s, a);
          return '<li class="list-row items-center cursor-pointer" data-acao="wz_agente_escolher" data-id="' + e(a.id) + '"><input type="radio" class="radio radio-sm" name="wz-agente" aria-label="' + e(a.nome) + '"' + (on ? " checked" : "") + ">" +
            '<div><p class="font-medium">' + e(a.nome) + '</p><p class="text-xs text-muted">' + e(procurou(s) || a.achado === null ? a.obs : "—") + "</p></div>" + st + "</li>";
        }).join("") + "</ul>";
        return q(c, '<div class="flex flex-wrap items-center gap-2">' + botaoDetectar(s) + '<span class="text-xs text-muted">Detectar só destaca; marcar o círculo é com você.</span></div>' +
          (j.estado === "erro" ? WZ.job("detectar", "lista") : '<div class="hidden">' + WZ.job("detectar", "lista") + "</div>") + linhas +
          (WZ.agente(s) ? WZ.cartao("Conectar e testar", conexao(s, "steps")) : "") + NOTA);
      } },
      c: { nome: "Três etapas numeradas", porque: "Procurar, escolher, conectar: uma etapa aberta por vez, na ordem em que você passa por elas.", render: function (c) {
        var s = c.estado, a = WZ.agente(s), atual = !procurou(s) && !a ? 1 : !a ? 2 : 3;
        function etapa(n, titulo, resumo, corpo) {
          var ok = n < atual;
          return '<div class="collapse collapse-arrow bg-base-100 border border-base-300"><input type="radio" name="wz-etapa-agente" aria-label="' + e(titulo) + '"' + (n === atual ? " checked" : "") + ">" +
            '<div class="collapse-title flex items-center gap-2"><span class="badge ' + (ok ? "badge-success badge-soft" : n === atual ? "badge-primary" : "badge-ghost") + '">' + (ok ? "✓" : n) + '</span><span class="font-semibold">' + e(titulo) + '</span><span class="text-xs text-muted ml-auto">' + e(resumo) + "</span></div>" +
            '<div class="collapse-content flex flex-col gap-3">' + corpo + "</div></div>";
        }
        var achados = s.wz_agentes.filter(function (x) { return x.achado; }).length;
        return q(c, '<div class="flex flex-col gap-2">' +
          etapa(1, "Procurar", procurou(s) ? achados + " de 4 encontrados" : s.wz_jobs.detectar.estado === "erro" ? "precisa de você" : "ainda não", WZ.job("detectar", "lista") + "<div>" + botaoDetectar(s) + "</div>") +
          etapa(2, "Escolher", a ? a.nome : "nenhum ainda", '<div class="grid sm:grid-cols-2 gap-3">' + s.wz_agentes.map(function (x) { return cartao(s, x); }).join("") + "</div>") +
          etapa(3, "Conectar e testar", s.wz_jobs.conectar.estado === "ok" ? "conectado" : a ? "falta conectar" : "—", conexao(s, "lista")) + "</div>" + NOTA);
      } },
      d: { nome: "Tabela comparativa", porque: "Uma linha por agente com o que ele é capaz de ler: bom para quem tem mais de um agente e quer escolher pelo que cada um alcança.", render: function (c) {
        var s = c.estado;
        var tabela = '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Agente</th><th>Nesta máquina</th><th>Lê</th><th></th></tr></thead><tbody>' + s.wz_agentes.map(function (a) {
          var on = escolhido(s, a);
          var le = procurou(s) && a.le.length ? a.le.map(function (x) { var it = WZ.catItem(s, x); return '<span class="badge badge-ghost badge-sm">' + e(it ? it.t.replace(" (pelo seu agente)", "") : x) + "</span>"; }).join(" ") : '<span class="text-muted">—</span>';
          return '<tr class="' + (on ? "bg-base-200" : "") + '"><td class="font-medium">' + e(a.nome) + "</td><td>" + situacao(s, a) + '</td><td><div class="flex flex-wrap gap-1">' + le + "</div></td>" +
            '<td><button class="btn btn-xs ' + (on ? "btn-active" : "btn-ghost") + '" data-acao="wz_agente_escolher" data-id="' + e(a.id) + '" aria-pressed="' + on + '">' + (on ? "✓ Escolhido" : "Escolher") + "</button></td></tr>";
        }).join("") + "</tbody></table></div>";
        return q(c, '<div class="flex flex-wrap items-center gap-2">' + botaoDetectar(s) + "</div>" + WZ.job("detectar", "compacto") + WZ.cartao(null, tabela) +
          WZ.cartao("Conectar", conexao(s, "compacto")) + NOTA);
      } }
    }
  });
})();

// ======================================================================================= 5 · O que você quer usar
// wz-extensoes (N-09, U7): as extensões oficiais, uma frase cada (meta.json). Hindsight e as fontes que o seu agente lê
// já vêm marcadas. Marcar uma com dependências marca a cadeia junto, com aviso; desmarcar uma dependência tira quem
// depende dela. Marcar Hindsight faz aparecer o passo Memória; sem ele, o passo some. A importação do Brain 2 só aparece
// no caminho Importar. Espaço marca (caixa de seleção de verdade).
(function () {
  var e = Proto.esc;
  function sugerida(s, id) {
    if (id === "hindsight") return true;
    var a = WZ.agente(s);
    return (a ? a.le : ["google", "slack", "jira", "granola"]).indexOf(id) >= 0;
  }
  function selo(s, it) { return sugerida(s, it.id) ? '<span class="badge badge-soft badge-primary badge-sm">' + (it.id === "hindsight" ? "sugerida" : "sugerida · seu agente lê") + "</span>" : ""; }
  function precisa(s, it) { return it.requires.length ? '<p class="text-xs text-warning">precisa de ' + e(it.requires.map(function (r) { return WZ.catItem(s, r).t; }).join(" e ")) + " (marca junto)</p>" : ""; }
  function caixa(s, it) { return '<input type="checkbox" class="checkbox checkbox-sm" data-acao="wz_ext" data-id="' + e(it.id) + '" aria-label="' + e(it.t) + '"' + (WZ.ext(s, it.id) ? " checked" : "") + ">"; }
  function conta(s) {
    var n = s.wz_catalogo.filter(function (x) { return WZ.ext(s, x.id); }).length;
    return '<p class="text-sm"><span class="font-semibold">' + n + " de " + s.wz_catalogo.length + "</span> marcadas · os próximos passos mostram só o que elas precisam" + (WZ.ext(s, "hindsight") ? " (inclusive o passo Memória)" : "; sem Hindsight, o passo Memória some") + ".</p>";
  }
  var NOTA = '<p class="text-xs text-muted">A importação do Brain 2 aparece só no caminho “Importar do Brain 2”, no começo.</p>';
  function q(c, html) { return WZ.quadro(c, "extensoes", html); }

  Proto.tela("wz-extensoes", {
    titulo: "Configuração · O que você quer usar",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Lista por categoria", porque: "Uma linha por extensão com a frase dela, agrupadas como em Configurações › Extensões; dá para passar tudo com o teclado.", render: function (c) {
        var s = c.estado;
        return q(c, conta(s) + WZ.cartao(null, WZ.CAT.map(function (cat) {
          return '<div class="flex flex-col">' + WZ.rotulo(cat) + s.wz_catalogo.filter(function (x) { return x.cat === cat; }).map(function (it) {
            return '<label class="flex items-start gap-3 py-2 border-b border-line-soft last:border-0 cursor-pointer">' + caixa(s, it) + '<span class="flex-1 min-w-0"><span class="flex flex-wrap items-center gap-2"><span class="font-medium">' + e(it.t) + "</span>" + selo(s, it) + '</span><span class="block text-sm text-muted">' + e(it.one) + "</span>" + precisa(s, it) + "</span></label>";
          }).join("") + "</div>";
        }).join("")) + NOTA);
      } },
      b: { nome: "Cartões em grade", porque: "Cada extensão num cartão com chave liga/desliga: bom para ver de longe o que está ligado.", render: function (c) {
        var s = c.estado;
        return q(c, conta(s) + '<div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-3">' + s.wz_catalogo.map(function (it) {
          var on = WZ.ext(s, it.id);
          return '<div class="card card-border bg-base-100 ' + (on ? "border-primary/60" : "") + '"><div class="card-body p-4 gap-2"><div class="flex items-center gap-2"><span class="badge badge-ghost badge-sm">' + e(it.cat) + '</span><span class="flex-1"></span>' +
            '<input type="checkbox" class="toggle toggle-sm toggle-primary" data-acao="wz_ext" data-id="' + e(it.id) + '" aria-label="' + e(it.t) + '"' + (on ? " checked" : "") + "></div>" +
            '<p class="font-semibold">' + e(it.t) + '</p><p class="text-sm text-muted">' + e(it.one) + "</p>" + selo(s, it) + precisa(s, it) + "</div></div>";
        }).join("") + "</div>" + NOTA);
      } },
      c: { nome: "Pacotes prontos e ajuste fino", porque: "Escolhe um ponto de partida num clique e só depois mexe uma a uma, se quiser.", render: function (c) {
        var s = c.estado;
        var PAC = [["essencial", "Essencial", "Memória e as fontes que o seu agente lê."], ["portfolio", "Gestão do portfólio", "Essencial + Processos, Oportunidades e as pastas no Drive."], ["tudo", "Tudo", "As 11 extensões oficiais."], ["minimo", "Só o básico", "Nenhuma extensão: tarefas, decisões e documentos."]];
        return q(c, '<div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-3">' + PAC.map(function (p) {
          return '<button class="flex flex-col items-start gap-1 rounded-box border border-base-300 bg-base-100 p-3 text-left cursor-pointer hover:bg-base-200" data-acao="wz_pacote" data-pacote="' + e(p[0]) + '"><span class="font-semibold">' + e(p[1]) + '</span><span class="text-xs text-muted">' + e(p[2]) + "</span></button>";
        }).join("") + "</div>" + conta(s) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300" open><summary class="collapse-title font-semibold">Ajuste fino</summary><div class="collapse-content">' +
          '<ul class="flex flex-col">' + s.wz_catalogo.map(function (it) {
            return '<li><label class="flex items-center gap-3 py-1.5 cursor-pointer">' + caixa(s, it) + '<span class="font-medium">' + e(it.t) + '</span><span class="text-xs text-muted truncate hidden sm:inline">' + e(it.one) + "</span></label></li>";
          }).join("") + "</ul></div></details>" + NOTA);
      } },
      d: { nome: "Vai usar e disponíveis", porque: "Duas colunas: o que você vai usar e o que fica de fora, movendo uma por vez; o resultado fica explícito.", render: function (c) {
        var s = c.estado;
        function col(titulo, lista, rot) {
          return WZ.cartao(titulo + " (" + lista.length + ")", lista.length ? '<ul class="flex flex-col">' + lista.map(function (it) {
            return '<li class="flex items-start gap-2 py-2 border-b border-line-soft last:border-0"><div class="flex-1 min-w-0"><p class="font-medium">' + e(it.t) + '</p><p class="text-xs text-muted">' + e(it.one) + "</p>" + precisa(s, it) + "</div>" +
              '<button class="btn btn-xs btn-ghost" data-acao="wz_ext" data-id="' + e(it.id) + '">' + rot + "</button></li>";
          }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma.</p>');
        }
        var on = s.wz_catalogo.filter(function (x) { return WZ.ext(s, x.id); }), off = s.wz_catalogo.filter(function (x) { return !WZ.ext(s, x.id); });
        return q(c, '<div class="grid md:grid-cols-2 gap-4 items-start">' + col("Vai usar", on, "Tirar") + col("Disponíveis", off, "Usar →") + "</div>" + NOTA);
      } }
    }
  });
})();

// ======================================================================================= 6 · Conectores e fontes
// wz-conectores (G-03, N-02): o que o agente pode ler, entre os tipos de fonte das extensões escolhidas no passo anterior.
// Cada fonte vira uma linha em Fontes. Só o que está listado é lido. O Brain não lê nada sozinho: quem lê é o agente.
(function () {
  var e = Proto.esc;
  var FONTES_EXT = ["google", "slack", "jira", "granola", "git_repos"];
  function lista(s) { return WZ.fontesDisponiveis(s); }
  function on(s, f) { return !!WZ.cfg(s).fontes[f.id]; }
  function caixa(s, f) { return '<input type="checkbox" class="checkbox checkbox-sm" data-acao="wz_fonte" data-id="' + e(f.id) + '" aria-label="' + e(f.nome) + '"' + (on(s, f) ? " checked" : "") + ">"; }
  function alvoInput(s, f) { return '<input class="input input-sm w-full" name="alvos.' + e(f.id) + '" value="' + e(WZ.alvo(s, f)) + '" oninput="WZ.campo(this)" aria-label="O que ler em ' + e(f.nome) + '">'; }
  function deExt(s, f) { var it = WZ.catItem(s, f.ext); return '<span class="badge badge-ghost badge-sm">vem de ' + e(it ? it.t.replace(" (pelo seu agente)", "") : f.ext) + "</span>"; }
  function fora(s) {
    var faltam = FONTES_EXT.filter(function (x) { return !WZ.ext(s, x); }).map(function (x) { return WZ.catItem(s, x).t.replace(" (pelo seu agente)", ""); });
    return faltam.length ? '<p class="text-xs text-muted">Fora da lista porque você não marcou no passo anterior: ' + e(faltam.join(", ")) + '. <a class="link" data-ir="#/wz-extensoes">Voltar e marcar</a></p>' : "";
  }
  function vazio(s) { return lista(s).length ? "" : '<div class="alert alert-soft alert-info text-sm">Nenhuma fonte: você não marcou extensões de fonte no passo anterior. Sem fontes, você solta reuniões e documentos à mão em Documentos.</div>'; }
  function conta(s) { var n = lista(s).filter(function (f) { return on(s, f); }).length; return '<p class="text-sm"><span class="font-semibold">' + n + "</span> fonte" + (n === 1 ? "" : "s") + " para o " + e(WZ.nomeAgente(s)) + " ler · cada uma vira uma linha em Fontes.</p>"; }
  function q(c, html) { return WZ.quadro(c, "conectores", html); }

  Proto.tela("wz-conectores", {
    titulo: "Configuração · Conectores e fontes",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Lista com caixas", porque: "Uma linha por fonte, com o que ler editável na própria linha e de qual extensão ela veio.", render: function (c) {
        var s = c.estado;
        return q(c, conta(s) + vazio(s) + (lista(s).length ? WZ.cartao(null, '<ul class="flex flex-col">' + lista(s).map(function (f) {
          return '<li class="grid grid-cols-[auto_6rem_minmax(0,1fr)] sm:grid-cols-[auto_7rem_minmax(0,1fr)_auto] items-center gap-3 py-2 border-b border-line-soft last:border-0">' + caixa(s, f) + '<span class="font-medium">' + e(f.nome) + "</span>" + alvoInput(s, f) + '<span class="hidden sm:inline">' + deExt(s, f) + "</span></li>";
        }).join("") + "</ul>") : "") + fora(s) + '<p class="text-xs text-muted">Só o que está listado é lido.</p>');
      } },
      b: { nome: "Agrupado por extensão", porque: "Um cartão por extensão escolhida no passo anterior, com as fontes dela dentro: o Google traz três de uma vez.", render: function (c) {
        var s = c.estado;
        var grupos = FONTES_EXT.filter(function (x) { return WZ.ext(s, x); });
        return q(c, conta(s) + vazio(s) + '<div class="grid md:grid-cols-2 gap-4 items-start">' + grupos.map(function (x) {
          var it = WZ.catItem(s, x);
          return WZ.cartao(it.t, '<ul class="flex flex-col gap-2">' + lista(s).filter(function (f) { return f.ext === x; }).map(function (f) {
            return '<li class="flex flex-col gap-1"><label class="flex items-center gap-2 cursor-pointer">' + caixa(s, f) + '<span class="font-medium">' + e(f.nome) + "</span></label>" + alvoInput(s, f) + "</li>";
          }).join("") + "</ul>");
        }).join("") + "</div>" + fora(s));
      } },
      c: { nome: "Tabela do que é lido", porque: "Fonte, o que ler e se está ligada, em colunas: a mesma forma da tela Fontes que você vai usar depois.", render: function (c) {
        var s = c.estado;
        return q(c, conta(s) + vazio(s) + (lista(s).length ? WZ.cartao(null, '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Ler</th><th>Fonte</th><th>O quê</th><th>Extensão</th></tr></thead><tbody>' + lista(s).map(function (f) {
          return "<tr><td>" + caixa(s, f) + '</td><td class="font-medium">' + e(f.nome) + '</td><td class="min-w-48">' + alvoInput(s, f) + "</td><td>" + deExt(s, f) + "</td></tr>";
        }).join("") + "</tbody></table></div>") : "") + fora(s));
      } },
      d: { nome: "Com a prévia do que chega", porque: "Cada fonte mostra um exemplo do que o agente traria: decidir o que ler fica concreto, não técnico.", render: function (c) {
        var s = c.estado;
        return q(c, conta(s) + vazio(s) + '<div class="flex flex-col gap-3">' + lista(s).map(function (f) {
          var ligada = on(s, f);
          return '<div class="card card-border bg-base-100 ' + (ligada ? "" : "opacity-60") + '"><div class="card-body p-4 gap-2 sm:flex-row sm:items-center">' +
            '<label class="flex items-center gap-2 sm:w-40 cursor-pointer">' + caixa(s, f) + '<span class="font-medium">' + e(f.nome) + "</span></label>" +
            '<div class="flex-1 min-w-0 flex flex-col gap-1">' + alvoInput(s, f) + '<p class="text-xs text-muted">' + (ligada ? "Chegaria assim: “" + e(f.exemplo) + "”" : "Não lido.") + "</p></div>" + deExt(s, f) + "</div></div>";
        }).join("") + "</div>" + fora(s) + '<p class="text-xs text-muted">Só o que está listado é lido. Quem lê é o seu agente, com as ferramentas dele.</p>');
      } }
    }
  });
})();

// ======================================================================================= 7 · Memória (Hindsight)
// wz-memoria (B-04, H-06, N-09, Q-03, U7): aparece só com a extensão hindsight. Modo nenhum, embed (recomendado, nada sai
// da máquina: LM Studio com bge-m3) ou completo (LLM na nuvem com a sua chave; pede ok digitado). A instalação é à prova
// de erro e ao vivo: detectar, instalar, iniciar, verificar; a janela de senha do sistema é anunciada antes. Nenhum
// comando de terminal. A instalação segue enquanto você avança (E-12).
(function () {
  var e = Proto.esc;
  var MODOS = [
    { id: "nenhum", t: "Nenhum", d: "sem memória; a busca usa o banco, os documentos e os originais", sai: "nada", custo: "nenhum", pergunta: "Não, só a busca nos registros e documentos" },
    { id: "embed", t: "Embed", d: "recomendado · nada sai da máquina", sai: "nada: o LM Studio com o bge-m3 roda nesta máquina", custo: "nenhum", pergunta: "Sim, sem nada sair desta máquina" },
    { id: "completo", t: "Completo", d: "um LLM na nuvem resume e liga os fatos · pede ok digitado", sai: "o texto dos seus documentos, para o provedor do LLM, com a sua chave", custo: "medidor mensal, sem teto", pergunta: "Sim, e pode usar um LLM na nuvem para resumir" }
  ];
  var LLMS = ["Anthropic", "OpenAI", "OpenRouter", "Personalizado"];
  function modo(s) { return WZ.cfg(s).memoria.modo; }
  function semHindsight(c) {
    return WZ.quadro(c, "memoria", '<div class="alert alert-soft alert-info flex flex-col items-start gap-2"><p>Este passo aparece só com a Memória Hindsight. Sem ela, a busca usa o banco, os documentos e os originais, e nada é instalado.</p>' +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-sm btn-soft" data-acao="wz_ext" data-id="hindsight">Marcar a Memória Hindsight</button><a class="btn btn-sm btn-ghost" data-ir="#/wz-extensoes">Voltar a O que você quer usar</a></div></div>', { sub: "Escondido: você não marcou a Memória Hindsight." });
  }
  function provedores(s) {
    var c = WZ.cfg(s);
    return '<ul class="flex flex-col text-sm">' +
      '<li class="flex flex-wrap items-center gap-2 py-1.5 border-b border-line-soft"><span class="w-32 text-muted">Embeddings</span><span>LM Studio · bge-m3 (nesta máquina; português, inglês e espanhol)</span></li>' +
      '<li class="flex flex-wrap items-center gap-2 py-1.5 border-b border-line-soft"><span class="w-32 text-muted">Reordenação</span><span>padrão, nesta máquina</span></li>' +
      '<li class="flex flex-wrap items-center gap-2 py-1.5"><span class="w-32 text-muted">LLM</span>' + (modo(s) === "completo"
        ? '<select class="select select-sm w-48" name="memoria.llm" onchange="WZ.campo(this)" aria-label="Provedor do LLM">' + LLMS.map(function (l) { return "<option" + (c.memoria.llm === l ? " selected" : "") + ">" + e(l) + "</option>"; }).join("") + '</select><span class="text-xs text-muted">a chave vem no próximo passo</span>'
        : '<span class="text-muted">não usa (só no modo completo)</span>') + "</li></ul>";
  }
  function consentimento(s) {
    if (modo(s) !== "completo") return "";
    var c = WZ.cfg(s), ok = (c.memoria.consentimento || "").trim() === "ok";
    return '<div class="alert alert-soft alert-warning flex flex-col items-start gap-2"><p><span class="font-semibold">Vai sair da máquina:</span> o texto dos seus documentos, para o provedor <span data-espelho="memoria.llm">' + e(c.memoria.llm) + "</span>, com a sua chave. Custo: medidor mensal, sem teto.</p>" +
      '<label class="flex flex-wrap items-center gap-2 text-sm">Digite <span class="font-mono font-semibold">ok</span> para concordar<input class="input input-sm w-24" name="memoria.consentimento" value="' + e(c.memoria.consentimento || "") + '" oninput="WZ.campo(this)" autocomplete="off" aria-label="Digite ok para concordar"></label>' +
      (ok ? '<span class="text-xs text-success">✓ consentimento registrado (fica em Privacidade)</span>' : "") + "</div>";
  }
  function instalacao(s, estilo) {
    if (modo(s) === "nenhum") return '<p class="text-sm text-muted">Nada para instalar. Dá para ligar a memória depois em Configurações › Memória.</p>';
    var j = s.wz_jobs.memoria.estado;
    return WZ.job("memoria", estilo || "lista") + '<div class="flex flex-wrap items-center gap-2">' + WZ.botaoJob(s, "memoria", { comecar: "Instalar a memória", denovo: "Verificar de novo", rodando: "Instalando…" }) +
      (j === "rodando" ? '<span class="text-xs text-muted">Pode continuar: a instalação segue enquanto você avança.</span>' : "") + "</div>" +
      '<p class="text-xs text-muted">A janela de senha do sistema é anunciada antes de aparecer. Cada passo que falha diz a causa em palavras simples e tem “Tentar de novo”. <a class="link" data-ir="#/inst-falha">Ver como fica uma falha</a></p>';
  }
  function q(c, html) { return WZ.quadro(c, "memoria", html); }

  Proto.tela("wz-memoria", {
    titulo: "Configuração · Memória",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Três modos em cartões", porque: "Os três modos lado a lado com o recomendado marcado; a instalação roda embaixo, ao vivo.", render: function (c) {
        var s = c.estado; if (!WZ.ext(s, "hindsight")) return semHindsight(c);
        return q(c, '<div class="grid sm:grid-cols-3 gap-3">' + MODOS.map(function (m) {
          var on = modo(s) === m.id;
          return '<div class="card card-border bg-base-100 cursor-pointer hover:bg-base-200 ' + (on ? "border-primary border-2" : "") + '" data-acao="wz_modo" data-modo="' + e(m.id) + '"><div class="card-body p-4 gap-1">' +
            '<label class="flex items-center gap-2 font-semibold"><input type="radio" class="radio radio-sm" name="wz-modo"' + (on ? " checked" : "") + "> " + e(m.t) + '</label><p class="text-xs text-muted">' + e(m.d) + "</p></div></div>";
        }).join("") + "</div>" + consentimento(s) + WZ.cartao("Provedores", provedores(s)) + WZ.cartao("Instalação", instalacao(s, "lista")));
      } },
      b: { nome: "Tabela do que sai da máquina", porque: "Compara os modos pelo que importa na decisão: o que sai da máquina e quanto custa.", render: function (c) {
        var s = c.estado; if (!WZ.ext(s, "hindsight")) return semHindsight(c);
        return q(c, WZ.cartao(null, '<div class="overflow-x-auto"><table class="table"><thead><tr><th></th><th>Modo</th><th>Sai da máquina</th><th>Custo</th></tr></thead><tbody>' + MODOS.map(function (m) {
          var on = modo(s) === m.id;
          return '<tr class="cursor-pointer ' + (on ? "bg-base-200" : "") + '" data-acao="wz_modo" data-modo="' + e(m.id) + '"><td><input type="radio" class="radio radio-sm" name="wz-modo" aria-label="' + e(m.t) + '"' + (on ? " checked" : "") + '></td><td class="font-medium">' + e(m.t) + (m.id === "embed" ? ' <span class="badge badge-soft badge-primary badge-sm">recomendado</span>' : "") + '</td><td class="text-sm">' + e(m.sai) + '</td><td class="text-sm">' + e(m.custo) + "</td></tr>";
        }).join("") + "</tbody></table></div>") + consentimento(s) +
          '<div class="grid lg:grid-cols-2 gap-4 items-start">' + WZ.cartao("Provedores", provedores(s)) + WZ.cartao("Instalação", instalacao(s, "compacto")) + "</div>");
      } },
      c: { nome: "Uma pergunta em palavras simples", porque: "Troca “embed” e “completo” por uma pergunta que o dono responde sem conhecer os termos.", render: function (c) {
        var s = c.estado; if (!WZ.ext(s, "hindsight")) return semHindsight(c);
        return q(c, WZ.cartao("Quer que o Brain lembre das suas conversas e documentos?", '<ul class="flex flex-col gap-2">' + MODOS.map(function (m) {
          var on = modo(s) === m.id;
          return '<li><label class="flex items-start gap-3 cursor-pointer rounded-box border p-3 ' + (on ? "border-primary" : "border-base-300") + '" data-acao="wz_modo" data-modo="' + e(m.id) + '"><input type="radio" class="radio radio-sm mt-0.5" name="wz-modo"' + (on ? " checked" : "") + '><span class="flex flex-col"><span class="font-medium">' + e(m.pergunta) + '</span><span class="text-xs text-muted">Modo ' + e(m.t) + " · sai da máquina: " + e(m.sai) + "</span></span></label></li>";
        }).join("") + "</ul>") + consentimento(s) + WZ.cartao("Instalação", instalacao(s, "lista")) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Provedores e modelos</summary><div class="collapse-content">' + provedores(s) + "</div></details>");
      } },
      d: { nome: "Instalação em primeiro plano", porque: "Para quem já sabe o modo: troca num botão e acompanha a instalação grande, passo a passo.", render: function (c) {
        var s = c.estado; if (!WZ.ext(s, "hindsight")) return semHindsight(c);
        return q(c, '<div class="flex flex-wrap items-center gap-3"><span class="text-sm text-muted">Modo</span><div class="join">' + MODOS.map(function (m) {
          var on = modo(s) === m.id;
          return '<button class="btn btn-sm join-item ' + (on ? "btn-active" : "") + '" data-acao="wz_modo" data-modo="' + e(m.id) + '" aria-pressed="' + on + '">' + e(m.t) + "</button>";
        }).join("") + '</div><span class="text-xs text-muted">' + e(MODOS.filter(function (m) { return m.id === modo(s); })[0].d) + "</span></div>" + consentimento(s) +
          WZ.cartao("Instalação ao vivo", instalacao(s, "steps")) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Provedores e modelos</summary><div class="collapse-content">' + provedores(s) + "</div></details>");
      } }
    }
  });
})();

// ======================================================================================= 8 · Chaves e portas
// wz-chaves (M-05, ADR-0004, ADR-0007, Q-01, Q-02, U7): a chave do LLM só aparece no modo de memória completo e é só de
// escrita (nunca volta à tela, a logs ou ao chat). O Brain nunca entra no Google: só confere o conector Google do agente
// (um job). As portas das extensões escolhidas (Foco, Pastas de oportunidade) e o Backup (Core). GitHub por código de
// dispositivo fica para a primeira sugestão enviada (Q-02), não aqui.
(function () {
  var e = Proto.esc;
  function itens(s) {
    var c = WZ.cfg(s), A = WZ.nomeAgente(s), out = [];
    var completo = WZ.ext(s, "hindsight") && c.memoria.modo === "completo", chave = WZ.chaveValida(s);
    if (completo) out.push({ id: "llm", titulo: "Chave do LLM (" + c.memoria.llm + ")", st: chave ? "ok" : "falta",
      resumo: chave ? "definida em " + chave.quando : c.chave_llm ? "o provedor mudou: cole a chave da " + c.memoria.llm : "o modo completo precisa dela",
      corpo: chave ? '<p class="text-sm"><span class="font-mono">••••••••</span> definida em ' + e(chave.quando) + ' · nunca é mostrada de volta</p><div><button class="btn btn-xs btn-ghost" data-acao="wz_chave_trocar">Trocar a chave</button></div>'
        : '<form class="flex flex-wrap items-center gap-2" data-acao="wz_chave"><input class="input input-sm flex-1 min-w-48" type="password" name="chave" autocomplete="off" placeholder="cole a chave da ' + e(c.memoria.llm) + '" aria-label="Chave do LLM"><button class="btn btn-sm btn-soft">Guardar</button></form><p class="text-xs text-muted">Só escrita: depois de guardada, ela nunca volta à tela, a logs ou ao chat.</p>' });
    else out.push({ id: "llm", titulo: "Chave do LLM", st: "info", resumo: "não precisa", corpo: '<p class="text-sm text-muted">' + (WZ.ext(s, "hindsight") ? "A memória está no modo " + e(c.memoria.modo === "embed" ? "Embed" : "Nenhum") + ": nada sai da máquina, nenhuma chave." : "Sem Memória Hindsight, nenhuma chave.") + "</p>" });
    if (WZ.ext(s, "google")) {
      var j = s.wz_jobs.google.estado;
      out.push({ id: "google", titulo: "Conector Google do seu agente", st: j === "ok" ? "ok" : "falta", resumo: j === "ok" ? "Agenda, Drive, Docs e Gmail" : WZ.conectado(s) ? "falta conferir" : "conecte o agente antes",
        corpo: '<p class="text-sm">O Brain nunca entra no Google: ele só confere as ferramentas do conector Google do ' + e(A) + ". Nenhuma senha, nenhuma chave, nenhum projeto no Google.</p>" +
          (WZ.conectado(s) ? WZ.job("google", "lista") + "<div>" + WZ.botaoJob(s, "google", { comecar: "Conferir o conector do " + A, denovo: "Conferir de novo", rodando: "Perguntando ao agente…" }) + "</div>" +
            (j === "ok" ? '<div class="flex flex-wrap gap-1">' + ["Agenda", "Drive", "Docs", "Gmail"].map(function (x) { return '<span class="badge badge-soft badge-success badge-sm">✓ ' + x + "</span>"; }).join("") + '</div><p class="text-xs text-muted">Se faltar uma ferramenta, mostramos como adicionar dentro do agente.</p>' : "")
            : '<p class="text-sm text-muted">Conecte o agente no passo <a class="link" data-ir="#/wz-agente">Seu agente</a> para conferir.</p>') });
    }
    var portas = [];
    if (WZ.ext(s, "focus")) portas.push(["focus", "Foco na agenda", "o agente grava os blocos de foco na sua agenda", "Foco"]);
    if (WZ.ext(s, "opportunity_drive")) portas.push(["opportunity_drive", "Pastas de oportunidade", "o agente cria uma pasta e um one-pager no Drive por oportunidade", "Pastas no Drive"]);
    portas.push(["backup", "Backup", "uma cópia por dia numa pasta desta máquina", "Core"]);
    var ligadas = portas.filter(function (p) { return c.portas[p[0]]; }).length;
    out.push({ id: "portas", titulo: "Portas para fora", st: "ok", resumo: ligadas + " de " + portas.length + " ligadas",
      corpo: '<ul class="flex flex-col">' + portas.map(function (p) {
        return '<li><label class="flex items-center gap-3 py-2 border-b border-line-soft cursor-pointer"><input type="checkbox" class="toggle toggle-sm" data-acao="wz_porta" data-id="' + e(p[0]) + '"' + (c.portas[p[0]] ? " checked" : "") + '><span class="flex-1"><span class="font-medium">' + e(p[1]) + '</span><span class="block text-xs text-muted">' + e(p[2]) + '</span></span><span class="badge badge-ghost badge-sm">' + e(p[3]) + "</span></label></li>";
      }).join("") + '</ul><p class="text-xs text-muted">Porta ligada não envia nada sozinha: cada envio pede a sua aprovação, item por item.</p>' });
    return out;
  }
  var GITHUB = '<p class="text-xs text-muted">GitHub: conecta na primeira vez que você enviar uma sugestão ao Brain, com um código de dispositivo. Não precisa agora.</p>';
  function icone(st) { return st === "ok" ? '<span class="text-success w-5 text-center">✓</span>' : st === "falta" ? '<span class="text-warning w-5 text-center">⚠</span>' : '<span class="text-muted w-5 text-center">·</span>'; }
  function q(c, html) { return WZ.quadro(c, "chaves", html); }

  Proto.tela("wz-chaves", {
    titulo: "Configuração · Chaves e portas",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Seções empilhadas", porque: "Chave, Google e portas em blocos separados, na ordem do desenho; cada um com a sua explicação inteira.", render: function (c) {
        var s = c.estado;
        return q(c, itens(s).map(function (it) { return WZ.cartao(it.titulo, it.corpo); }).join("") + GITHUB);
      } },
      b: { nome: "Lista de verificação", porque: "Cada item com ✓ ou ⚠ na frente: o passo muda conforme o que você escolheu antes, e você vê de relance o que falta.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao(null, '<ul class="flex flex-col">' + itens(s).map(function (it) {
          return '<li class="flex items-start gap-3 py-3 border-b border-line-soft last:border-0">' + icone(it.st) + '<div class="flex-1 min-w-0 flex flex-col gap-2"><div class="flex flex-wrap items-center gap-2"><span class="font-semibold">' + e(it.titulo) + '</span><span class="text-xs text-muted">' + e(it.resumo) + "</span></div>" + it.corpo + "</div></li>";
        }).join("") + "</ul>") + GITHUB);
      } },
      c: { nome: "Uma aba por assunto", porque: "Chaves, Google e portas em abas: a tela fica curta no celular e a aba com ⚠ mostra onde falta algo.", render: function (c) {
        var s = c.estado, lista = itens(s), ui = WZ.cfg(s).ui || {};
        var primeira = lista.filter(function (x) { return x.id === ui.chaves; })[0] || lista.filter(function (x) { return x.st === "falta"; })[0] || lista[0];
        return q(c, '<div role="tablist" class="tabs tabs-border">' + lista.map(function (it) {
          return '<input type="radio" name="wz-chaves-aba" role="tab" class="tab" data-acao="wz_aba" data-onde="chaves" data-aba="' + e(it.id) + '" aria-label="' + e(it.titulo.replace(/ \(.*\)$/, "") + (it.st === "falta" ? " ⚠" : "")) + '"' + (it === primeira ? " checked" : "") + '><div role="tabpanel" class="tab-content pt-4"><div class="flex flex-col gap-3">' + it.corpo + "</div></div>";
        }).join("") + "</div>" + GITHUB);
      } },
      d: { nome: "Primeiro o que falta", porque: "O que precisa de você vem em cima; o que já está resolvido fica recolhido, para conferir se quiser.", render: function (c) {
        var s = c.estado, lista = itens(s), falta = lista.filter(function (x) { return x.st === "falta"; }), resto = lista.filter(function (x) { return x.st !== "falta"; });
        return q(c, (falta.length ? WZ.rotulo("Falta você") + falta.map(function (it) { return WZ.cartao(it.titulo, it.corpo); }).join("") : '<div class="alert alert-soft alert-success text-sm">✓ Nada falta aqui. Confira abaixo, se quiser.</div>') +
          WZ.rotulo("Resolvido") + resto.map(function (it) {
            return '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title"><span class="font-semibold">' + e(it.titulo) + '</span> <span class="text-xs text-muted">· ' + e(it.resumo) + '</span></summary><div class="collapse-content flex flex-col gap-3">' + it.corpo + "</div></details>";
          }).join("") + GITHUB);
      } }
    }
  });
})();

// ======================================================================================= 9 · A máquina
// wz-maquina (B-09, D-09, N-10, Q-11): os horários do Auto-sync (o sugerido sai do primeiro turno do passo 2) e iniciar o
// Brain com o sistema. Confere o serviço de login de cada SO, num job. Mesmo comportamento nos três sistemas; muda só o
// mecanismo por baixo. Windows é sempre pelo WSL2.
(function () {
  var e = Proto.esc;
  function sync(s) {
    var c = WZ.cfg(s), sug = WZ.syncSugerido(s);
    return '<div class="flex flex-wrap items-center gap-2">' + (c.maquina.sync.length ? c.maquina.sync.map(function (h, i) {
      return '<span class="badge badge-lg badge-ghost gap-1 font-mono">' + e(h) + '<button class="btn btn-ghost btn-xs btn-circle" data-acao="wz_sync_del" data-i="' + i + '" aria-label="Tirar ' + e(h) + '">✕</button></span>';
    }).join("") : '<span class="text-sm text-muted">Nenhum horário.</span>') + "</div>" +
      '<form class="flex flex-wrap items-end gap-2" data-acao="wz_sync_add"><label class="flex flex-col text-xs gap-1">Outro horário<input class="input input-sm w-28" type="time" name="hora" value="18:00"></label><button class="btn btn-sm btn-soft">+ Horário</button>' +
      (c.maquina.sync.indexOf(sug) < 0 ? '<button type="button" class="btn btn-sm btn-ghost" data-acao="wz_sync_add" data-hora="' + e(sug) + '">Usar ' + e(sug) + " (20 min antes do primeiro turno)</button>" : "") + "</form>";
  }
  function iniciar(s) {
    return '<label class="flex items-center gap-3 cursor-pointer"><input type="checkbox" class="toggle toggle-sm" data-acao="wz_alternar" data-chave="maquina.iniciar" data-aviso="Iniciar o Brain com o sistema"' + (WZ.cfg(s).maquina.iniciar ? " checked" : "") + '><span><span class="font-medium">Iniciar o Brain com o sistema</span><span class="block text-xs text-muted">o Auto-sync, os backups e o agente precisam do Brain ligado, mesmo sem janela aberta</span></span></label>';
  }
  function conferir(s, estilo) { return WZ.job("maquina", estilo || "lista") + "<div>" + WZ.botaoJob(s, "maquina", { comecar: "Conferir a máquina", denovo: "Conferir de novo", rodando: "Conferindo…" }) + "</div>"; }
  function tabela(s) {
    var linhas = [["Serviço de login", "launchd", "systemd do usuário", "systemd no WSL2"], ["Ícone", "Aplicativos › Brain", "entrada no lançador", "atalho no Windows"], ["App instalado", "Safari, Chrome, Edge", "Chrome, Chromium, Edge", "Edge, Chrome"], ["Container (memória)", "OrbStack", "Docker", "Docker no WSL2"]];
    return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th></th><th>macOS <span class="badge badge-soft badge-primary badge-xs">esta máquina</span></th><th>Linux</th><th>Windows (WSL2)</th></tr></thead><tbody>' + linhas.map(function (l) {
      return '<tr><td class="font-medium">' + e(l[0]) + '</td><td class="bg-base-200">' + e(l[1]) + "</td><td>" + e(l[2]) + "</td><td>" + e(l[3]) + "</td></tr>";
    }).join("") + '</tbody></table></div><p class="text-xs text-muted">Mesmo comportamento nos três sistemas; muda só o mecanismo por baixo.</p>';
  }
  function maquina(s) { var m = s.wz_maquina; return '<p class="text-sm text-muted">' + e(m.so) + " · " + e(m.fuso) + " · " + e(m.disco) + "</p>"; }
  function linhaDoDia(s) {
    var c = WZ.cfg(s), ini = 5 * 60, larg = 19 * 60;
    function x(m) { return Math.max(0, Math.min(100, (m - ini) / larg * 100)).toFixed(1); }
    var turnos = c.turnos.filter(function (t) { return t.dias === "seg–sex" || t.dias === "seg" || t.dias === "todo dia"; });
    return '<div class="flex flex-col gap-1"><p class="text-xs text-muted">Uma segunda-feira, com os seus turnos do passo 2</p><div class="relative h-10 rounded bg-base-200">' +
      turnos.map(function (t) { var a = WZ.minutos(t.inicio), b = WZ.minutos(t.fim) || 1440; return '<span class="absolute top-2 bottom-2 rounded bg-primary/30" style="left:' + x(a) + "%;width:" + (x(b) - x(a)).toFixed(1) + '%"></span>'; }).join("") +
      c.maquina.sync.map(function (h) { return '<span class="absolute inset-y-0 w-0.5 bg-base-content" style="left:' + x(WZ.minutos(h)) + '%"><span class="absolute -top-0.5 left-1 text-2xs font-mono whitespace-nowrap">' + e(h) + "</span></span>"; }).join("") +
      '</div><div class="flex justify-between text-2xs text-muted"><span>05h</span><span>10h</span><span>15h</span><span>20h</span><span>24h</span></div>' +
      '<p class="text-xs text-muted"><span class="inline-block w-3 h-2 rounded bg-primary/30"></span> turno · <span class="inline-block w-0.5 h-2 bg-base-content"></span> Auto-sync</p></div>';
  }
  function q(c, html) { return WZ.quadro(c, "maquina", html); }

  Proto.tela("wz-maquina", {
    titulo: "Configuração · A máquina",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Campos e tabela por sistema", porque: "Os dois ajustes em cima e, embaixo, o que muda em cada sistema: o desenho do wireframe.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao("Auto-sync", sync(s)) + WZ.cartao(null, iniciar(s)) + WZ.cartao("Nos três sistemas", tabela(s)) + WZ.cartao("Conferir esta máquina", maquina(s) + conferir(s, "lista")));
      } },
      b: { nome: "Linha do dia", porque: "Os horários do Auto-sync aparecem sobre os seus turnos: dá para ver que ele roda antes de você começar e na volta do almoço.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao("Quando o Auto-sync roda", linhaDoDia(s) + sync(s)) + '<div class="grid lg:grid-cols-2 gap-4 items-start">' + WZ.cartao(null, iniciar(s)) + WZ.cartao("Conferir esta máquina", maquina(s) + conferir(s, "compacto")) + "</div>" +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Como fica no Linux e no Windows</summary><div class="collapse-content">' + tabela(s) + "</div></details>");
      } },
      c: { nome: "Três cartões do que a máquina faz", porque: "Auto-sync, ligar com o sistema e a conferência, cada um num cartão do mesmo tamanho, sem tabela técnica à vista.", render: function (c) {
        var s = c.estado;
        return q(c, '<div class="grid lg:grid-cols-3 gap-4 items-start">' + WZ.cartao("Auto-sync", '<p class="text-sm text-muted">Lê as fontes e atualiza o Brain sozinho nestes horários.</p>' + sync(s)) +
          WZ.cartao("Ligar com o sistema", iniciar(s)) + WZ.cartao("Conferência", maquina(s) + conferir(s, "steps")) + "</div>");
      } },
      d: { nome: "Conferência primeiro", porque: "A máquina é conferida assim que você chega; os ajustes ficam embaixo, já com o resultado à vista.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao("Esta máquina", maquina(s) + conferir(s, "lista") + tabela(s)) + WZ.cartao("Ajustes", '<div class="flex flex-col gap-4">' + WZ.rotulo("Auto-sync") + sync(s) + '<div class="divider my-0"></div>' + iniciar(s) + "</div>"));
      } }
    }
  });
})();

// ======================================================================================= 10 · Instalar como app
// wz-app (B-03, Q-12, N-10): oferece instalar o Brain como app do navegador (PWA, o que o Rails 8 gera, no mesmo
// 127.0.0.1): janela própria, sem barra de endereço, ícone no Dock / menu Iniciar / lançador. Sem Electron. O ícone Brain
// continua ligando o serviço e aplicando atualizações. O passo detecta o navegador e mostra o caminho dele; Firefox não
// instala apps e o passo diz isso. Pular não cria tarefa (U6: o passo não carrega informação); volta em Aparência.
(function () {
  var e = Proto.esc;
  var NAVS = ["Chrome", "Edge", "Safari", "Firefox"];
  var CAMINHO = {
    Chrome: "Clique em Instalar, no fim da barra de endereço, e confirme na janela do Chrome.",
    Edge: "Menu › Apps › Instalar o Brain, e confirme na janela do Edge.",
    Safari: "Arquivo › Adicionar ao Dock, e confirme na janela do Safari.",
    Firefox: null
  };
  function nav(s) { return WZ.cfg(s).app.ver || s.wz_maquina.navegador; }
  function detectado(s) { return s.wz_maquina.navegador; }
  function janelas() {
    return '<div class="grid sm:grid-cols-2 gap-4">' +
      '<div class="flex flex-col gap-2"><p class="text-xs text-muted">No navegador (hoje)</p><div class="mockup-browser border border-base-300 bg-base-200"><div class="mockup-browser-toolbar"><div class="input text-xs">127.0.0.1:8790</div></div><div class="bg-base-100 p-4 text-sm text-muted h-24">abas, barra de endereço, o Brain entre as outras</div></div></div>' +
      '<div class="flex flex-col gap-2"><p class="text-xs">Como app</p><div class="mockup-window border border-primary bg-base-200"><div class="bg-base-100 p-4 text-sm h-24"><span class="font-semibold">Brain</span> · janela própria, sem barra de endereço, ícone no Dock</div></div></div></div>';
  }
  function instalar(s, estilo, fixo) {
    var n = fixo || nav(s), j = s.wz_jobs.app.estado;
    if (!CAMINHO[n]) return '<div class="alert alert-soft alert-info text-sm">O ' + e(n) + " não instala apps. Tudo bem: o ícone Brain basta, ele abre o Brain numa aba.</div>";
    return '<p class="text-sm">' + e(CAMINHO[n]) + "</p>" + WZ.job("app", estilo || "lista") +
      (j === "ok" ? '<div class="alert alert-soft alert-success text-sm">✓ Instalado. O ícone Brain continua ligando o serviço e aplicando atualizações.</div>'
        : j === "parado" ? '<div><button class="btn btn-sm btn-soft" data-acao="wz_app_instalar"' + (fixo ? ' data-fixo="1"' : "") + '>Instalar o Brain como app</button></div>' : "");
  }
  var NOTA = '<p class="text-xs text-muted">Pular não cria tarefa. Dá para instalar depois em Configurações › Aparência.</p>';
  function q(c, html) { return WZ.quadro(c, "app", html, { agoraNao: "Agora não (não vira tarefa)" }); }

  Proto.tela("wz-app", {
    titulo: "Configuração · Instalar como app",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Antes e depois", porque: "Mostra a diferença entre a aba e a janela própria antes de pedir o clique: decide quem ainda não sabe o que é “app do navegador”.", render: function (c) {
        var s = c.estado;
        return q(c, janelas() + WZ.cartao("Seu navegador: " + nav(s), instalar(s, "lista")) + '<p class="text-xs text-muted">Safari: Arquivo › Adicionar ao Dock. Edge: Apps › Instalar o Brain. Firefox não instala apps: o ícone Brain basta.</p>' + NOTA);
      } },
      b: { nome: "O caminho do seu navegador", porque: "Vai direto ao navegador que você usa, com os passos dele ao vivo; os outros ficam guardados embaixo.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao("Detectamos o " + detectado(s), instalar(s, "steps", detectado(s))) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Usa outro navegador?</summary><div class="collapse-content flex flex-col gap-1 text-sm">' +
          NAVS.filter(function (n) { return n !== detectado(s); }).map(function (n) { return "<p><span class=\"font-medium\">" + e(n) + ":</span> " + e(CAMINHO[n] || "não instala apps; o ícone Brain basta.") + "</p>"; }).join("") + "</div></details>" + NOTA);
      } },
      c: { nome: "Uma aba por navegador", porque: "Cada navegador na sua aba, com o detectado aberta; útil para quem usa dois navegadores.", render: function (c) {
        var s = c.estado, n = nav(s);
        return q(c, '<div role="tablist" class="tabs tabs-box w-fit">' + NAVS.map(function (x) {
          return '<button role="tab" class="tab ' + (x === n ? "tab-active" : "") + '" data-acao="wz_navegador" data-nome="' + e(x) + '">' + e(x) + (x === detectado(s) ? " ·" : "") + "</button>";
        }).join("") + "</div>" + WZ.cartao(n + (n === detectado(s) ? " (o seu)" : ""), instalar(s, "lista")) + NOTA);
      } },
      d: { nome: "Instalar ou seguir no navegador", porque: "Uma decisão só, em dois cartões: instalar agora ou ficar na aba. O resto aparece depois da escolha.", render: function (c) {
        var s = c.estado, esc = WZ.cfg(s).app.escolha;
        return q(c, '<div class="grid sm:grid-cols-2 gap-4">' +
          '<div class="card card-border bg-base-100 ' + (esc === "instalar" ? "border-primary border-2" : "") + '"><div class="card-body gap-2"><h2 class="card-title text-base">Instalar como app</h2><p class="text-sm text-muted">Janela própria, ícone no Dock. O ' + e(detectado(s)) + " instala em dois cliques.</p>" + (esc === "instalar" ? instalar(s, "compacto", detectado(s)) : '<div><button class="btn btn-sm btn-soft" data-acao="wz_app_instalar" data-fixo="1">Instalar o Brain como app</button></div>') + "</div></div>" +
          '<div class="card card-border bg-base-100 ' + (esc === "agora-nao" ? "border-primary border-2" : "") + '"><div class="card-body gap-2"><h2 class="card-title text-base">Seguir no navegador</h2><p class="text-sm text-muted">O Brain abre numa aba, pelo ícone Brain. Nada muda; dá para instalar depois em Aparência.</p><div><button class="btn btn-sm btn-ghost" data-acao="wz_agora_nao" data-passo="app">Seguir no navegador</button></div></div></div></div>');
      } }
    }
  });
})();

// ======================================================================================= 11 · Goals e projetos
// wz-plan (B-13, C-03): digite seus objetivos ou solte arquivos (one-pagers, planos); os arquivos viram originais. O agente
// propõe a árvore e você aprova pelo mesmo portão estrutural do Planejamento. Sem agente conectado, a proposta espera e
// chega em Revisão. Pular vira a tarefa "Cadastrar seus objetivos e projetos".
(function () {
  var e = Proto.esc;
  Proto.acao("wz_plan_add", function (s, d) {
    var t = (d.objetivo || "").trim(); if (!t) return { aviso: "Escreva o objetivo antes de adicionar", tipo: "erro" };
    var p = WZ.cfg(s).plan; p.texto = (p.texto ? p.texto.replace(/\s+$/, "") + "\n" : "") + t;
    return { aviso: "Objetivo adicionado" };
  });
  Proto.acao("wz_plan_del", function (s, d) {
    var p = WZ.cfg(s).plan, linhas = p.texto.split("\n").filter(function (l) { return l.trim(); });
    linhas.splice(Number(d.i), 1); p.texto = linhas.join("\n");
    return { aviso: "Objetivo tirado" };
  });
  function texto(s, linhas) { return WZ.campoTexto(s, "plan.texto", "Objetivos", { area: true, linhas: linhas || 4, placeholder: "Abrir o segundo ponto · Primeiro ponto sem sustos · Parceria com produtores locais" }); }
  function arq(s) { return WZ.arquivos(s, "plan", "ou solte planos aqui (one-pagers, planos)", "plano-segundo-ponto.pdf"); }
  function arvore(s, marca) {
    return '<ul class="flex flex-col gap-2 font-mono text-sm">' + s.wz_plano_proposta.map(function (g) {
      return "<li><span>" + (marca ? "+ " : "") + "</span>" + B.chip(g.id) + " " + e(g.titulo) + '<ul class="ml-6 mt-1 flex flex-col gap-1">' + g.filhos.map(function (p) {
        return "<li>" + (marca ? "+ " : "") + '<span class="badge badge-sm badge-ghost font-mono">' + e(p[0]) + "</span> " + e(p[1]) + "</li>";
      }).join("") + "</ul></li>";
    }).join("") + "</ul>";
  }
  function proposta(s, estilo) {
    var c = WZ.cfg(s), A = WZ.nomeAgente(s), pp = c.plano_proposta;
    if (!WZ.conectado(s)) return '<div class="alert alert-soft alert-info text-sm">O agente ainda não está conectado: a proposta chega em Revisão quando você conectar. O seu texto e os arquivos ficam guardados.</div>';
    if (pp === "aprovada") return '<div class="alert alert-soft alert-success text-sm">✓ Árvore aprovada: 3 objetivos e 4 projetos criados.</div>' + arvore(s, false);
    if (pp === "pronta") return '<div class="rounded-box border border-primary/40 bg-base-200 p-3 flex flex-col gap-3"><p class="font-semibold">O ' + e(A) + " propõe esta árvore</p>" + arvore(s, true) +
      '<p class="text-xs text-muted">Portão estrutural: você aprova exatamente esta árvore, como no Planejamento.</p><div class="flex gap-2"><button class="btn btn-sm btn-soft" data-acao="wz_plano_aprovar">Aprovar árvore</button><button class="btn btn-sm btn-ghost" data-acao="wz_plano_descartar">Descartar</button></div></div>';
    return WZ.job("plano", estilo || "lista") + "<div>" + WZ.botaoJob(s, "plano", { comecar: "Pedir a proposta ao " + A, denovo: "Pedir de novo", rodando: "Montando…" }) + "</div>";
  }
  function q(c, html) { return WZ.quadro(c, "plan", html); }

  Proto.tela("wz-plan", {
    titulo: "Configuração · Goals e projetos",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Texto, arquivos e proposta empilhados", porque: "Escreve, solta os planos e vê a proposta logo abaixo, na ordem em que as coisas acontecem.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao(null, texto(s) + arq(s)) + WZ.cartao("Proposta do agente", proposta(s, "lista")));
      } },
      b: { nome: "O que você diz e a árvore lado a lado", porque: "À esquerda o que você escreveu, à direita a árvore que o agente montou: dá para comparar antes de aprovar.", render: function (c) {
        var s = c.estado;
        return q(c, '<div class="grid lg:grid-cols-2 gap-4 items-start">' + WZ.cartao("O que você diz", texto(s, 6) + arq(s)) + WZ.cartao("A árvore proposta", proposta(s, "steps")) + "</div>");
      } },
      c: { nome: "Objetivo por objetivo", porque: "Um objetivo por vez numa linha curta, como uma lista: ajuda quem trava diante de uma caixa grande.", render: function (c) {
        var s = c.estado, linhas = (WZ.cfg(s).plan.texto || "").split("\n").filter(function (l) { return l.trim(); });
        return q(c, WZ.cartao("Seus objetivos", (linhas.length ? '<ol class="flex flex-col gap-1 list-decimal ml-5">' + linhas.map(function (l, i) {
          return '<li><span class="flex items-center gap-2"><span class="flex-1">' + e(l) + '</span><button class="btn btn-ghost btn-xs" data-acao="wz_plan_del" data-i="' + i + '" aria-label="Tirar">✕</button></span></li>';
        }).join("") + "</ol>" : '<p class="text-sm text-muted">Nenhum ainda. Comece pelo que mais importa neste trimestre.</p>') +
          '<form class="flex flex-wrap gap-2" data-acao="wz_plan_add"><input class="input input-sm flex-1 min-w-48" name="objetivo" placeholder="Ex.: Abrir o segundo ponto da Forno & Farinha" aria-label="Novo objetivo"><button class="btn btn-sm btn-soft">+ Objetivo</button></form>') +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Tem um plano escrito? Solte aqui</summary><div class="collapse-content">' + arq(s) + "</div></details>" +
          WZ.cartao("Proposta do agente", proposta(s, "compacto")));
      } },
      d: { nome: "A árvore em primeiro plano", porque: "O resultado, a árvore de objetivos e projetos, ocupa a tela; o que você escreve fica numa gaveta acima.", render: function (c) {
        var s = c.estado, pp = WZ.cfg(s).plano_proposta;
        var temAlgo = (WZ.cfg(s).plan.texto || "").trim() || WZ.cfg(s).plan.arquivos.length;
        return q(c, '<details class="collapse collapse-arrow bg-base-100 border border-base-300"' + (temAlgo ? "" : " open") + '><summary class="collapse-title font-semibold">O que você diz ' + (temAlgo ? '<span class="badge badge-ghost badge-sm">preenchido</span>' : "") + '</summary><div class="collapse-content flex flex-col gap-3">' + texto(s) + arq(s) + "</div></details>" +
          WZ.cartao("Sua árvore", pp === "pronta" || pp === "aprovada" ? proposta(s) : '<div class="rounded-box border border-dashed border-base-300 p-6 text-center text-sm text-muted">A árvore aparece aqui: objetivos, e os projetos de cada um.</div>' + proposta(s, "compacto")));
      } }
    }
  });
})();

// ======================================================================================= 12 · Pronto
// wz-pronto (B-13, U6, U9): lista exatamente o que ficou ligado e o que não; os passos pulados viraram tarefas visíveis;
// os jobs que ainda rodam aparecem como estão. As três primeiras coisas a fazer. "Abrir o Brain" leva ao Início.
(function () {
  var e = Proto.esc;
  function ligadas(s) { return s.wz_catalogo.filter(function (x) { return WZ.ext(s, x.id); }); }
  function desligadas(s) { return s.wz_catalogo.filter(function (x) { return !WZ.ext(s, x.id); }); }
  function estadoJob(s, nome, ok) { var j = s.wz_jobs[nome].estado; return j === "ok" ? ok : j === "rodando" ? "em andamento" : j === "erro" ? "com erro" : j === "espera" ? "esperando você" : "não começou"; }
  function resumo(s) {
    var c = WZ.cfg(s), a = WZ.agente(s), p = c.perfil, fontes = WZ.fontesDisponiveis(s).filter(function (f) { return c.fontes[f.id]; });
    var portas = Object.keys(c.portas).filter(function (k) { return c.portas[k] && (k === "backup" || WZ.ext(s, k)); }).map(function (k) { return { focus: "Foco", opportunity_drive: "Pastas de oportunidade", backup: "Backup" }[k]; });
    var linhas = [
      ["voce", "Você e sua rotina", (p.nome || "sem nome") + (p.papel ? " · " + p.papel : "") + " · " + c.turnos.length + " turno" + (c.turnos.length === 1 ? "" : "s")],
      ["sobre", "Sobre você", WZ.pendencia(s, "sobre") ? "pulado" : c.perfil_proposta === "aplicada" ? "perfil aplicado" : WZ.temSobre(s) ? "guardado; o agente propõe o perfil" : "vazio"],
      ["agente", "Seu agente", WZ.pendencia(s, "agente") ? "pulado" : a ? a.nome + " · " + estadoJob(s, "conectar", "conectado") : "nenhum"],
      ["extensoes", "O que você quer usar", ligadas(s).length + " extensões"],
      ["conectores", "Conectores e fontes", fontes.length ? fontes.map(function (f) { return f.nome; }).join(", ") : "nenhuma fonte"]];
    if (WZ.ext(s, "hindsight")) linhas.push(["memoria", "Memória", WZ.pendencia(s, "memoria") ? "pulado" : c.memoria.modo === "nenhum" ? "nenhum" : (c.memoria.modo === "embed" ? "Embed" : "Completo") + " · " + estadoJob(s, "memoria", "pronta")]);
    linhas.push(["chaves", "Chaves e portas", (WZ.ext(s, "google") ? "Google " + estadoJob(s, "google", "conferido") + " · " : "") + "portas: " + (portas.join(", ") || "nenhuma")]);
    linhas.push(["maquina", "A máquina", "Auto-sync " + (c.maquina.sync.join(", ") || "sem horário") + " · " + (c.maquina.iniciar ? "liga com o sistema" : "só pelo ícone")]);
    linhas.push(["app", "Instalar como app", s.wz_jobs.app.estado === "ok" ? "instalado" : c.app.escolha === "agora-nao" ? "agora não" : estadoJob(s, "app", "instalado")]);
    linhas.push(["plan", "Goals e projetos", WZ.pendencia(s, "plan") ? "pulado" : c.plano_proposta === "aprovada" ? "árvore aprovada" : c.plano_proposta === "pronta" ? "proposta esperando você" : (c.plan.texto || "").trim() || c.plan.arquivos.length ? "guardado; a proposta chega em Revisão" : "vazio"]);
    return linhas;
  }
  function pendencias(s) {
    var c = WZ.cfg(s), out = s.wz_pendencias.map(function (p) { return { t: p.titulo + " (tarefa criada)", chip: p.tarefa, ir: "#/" + WZ.PASSOS.filter(function (x) { return x.id === p.passo; })[0].tela }; });
    if (c.agente.id && s.wz_jobs.conectar.estado !== "ok" && !WZ.pendencia(s, "agente")) out.push({ t: "Terminar de conectar o " + WZ.nomeAgente(s), ir: "#/wz-agente" });
    if (WZ.ext(s, "hindsight") && c.memoria.modo !== "nenhum" && s.wz_jobs.memoria.estado === "rodando") out.push({ t: "Memória instalando: segue sozinha", ir: "#/wz-memoria" });
    if (WZ.ext(s, "focus") && !c.portas.focus) out.push({ t: "Ligar a porta Foco", ir: "#/wz-chaves" });
    if (WZ.ext(s, "opportunity_drive") && !c.portas.opportunity_drive) out.push({ t: "Ligar a porta Pastas de oportunidade", ir: "#/wz-chaves" });
    if (c.plano_proposta === "pronta") out.push({ t: "Aprovar a árvore de objetivos", ir: "#/wz-plan" });
    return out;
  }
  var PRIMEIROS = [["Solte uma reunião em Documentos", "o agente lê e propõe tarefas e decisões", "#/documentos"], ["Veja a Revisão", "o que o agente propôs espera você lá", "#/revisao"], ["Segure Shift", "os atalhos de cada botão aparecem", "#/inicio"]];
  function listaPend(s) {
    var p = pendencias(s);
    return p.length ? '<ul class="flex flex-col gap-1">' + p.map(function (x) { return '<li class="flex flex-wrap items-center gap-2 text-sm"><span class="text-warning">⚠</span>' + (x.chip ? B.chip(x.chip) : "") + '<a class="link link-hover" data-ir="' + e(x.ir) + '">' + e(x.t) + "</a></li>"; }).join("") + "</ul>" : '<p class="text-sm text-success">✓ Nada pendente.</p>';
  }
  function listaExt(lista, on) {
    return lista.length ? '<ul class="flex flex-col gap-1">' + lista.map(function (x) { return '<li class="text-sm flex gap-2"><span class="' + (on ? "text-success" : "text-muted") + '">' + (on ? "✓" : "·") + '</span><span class="' + (on ? "" : "text-muted") + '">' + e(x.t) + "</span></li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma.</p>';
  }
  function primeiros(cartoes) {
    if (cartoes) return '<div class="grid sm:grid-cols-3 gap-3">' + PRIMEIROS.map(function (p, i) {
      return '<a class="card card-border bg-base-100 cursor-pointer hover:bg-base-200" data-ir="' + e(p[2]) + '"><div class="card-body p-4 gap-1"><span class="text-2xl font-bold text-muted">' + (i + 1) + '</span><span class="font-semibold">' + e(p[0]) + '</span><span class="text-xs text-muted">' + e(p[1]) + "</span></div></a>";
    }).join("") + "</div>";
    return '<ol class="flex flex-col gap-2 list-decimal ml-5">' + PRIMEIROS.map(function (p) { return '<li><a class="link link-hover" data-ir="' + e(p[2]) + '">' + e(p[0]) + '</a> <span class="text-xs text-muted">' + e(p[1]) + "</span></li>"; }).join("") + "</ol>";
  }
  function q(c, html) { return WZ.quadro(c, "pronto", html, { continuar: "Abrir o Brain", acao: "wz_concluir" }); }

  Proto.tela("wz-pronto", {
    titulo: "Configuração · Pronto",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Ligado, pendências e primeiros passos", porque: "Três caixas, como no desenho: o que ficou ligado à esquerda, o que falta e por onde começar à direita.", render: function (c) {
        var s = c.estado;
        return q(c, '<div class="grid md:grid-cols-2 gap-4 items-start">' + WZ.cartao("Ligado (" + ligadas(s).length + ")", listaExt(ligadas(s), true) + (desligadas(s).length ? '<p class="text-xs text-muted">Desligadas: ' + e(desligadas(s).map(function (x) { return x.t; }).join(", ")) + "</p>" : "")) +
          '<div class="flex flex-col gap-4">' + WZ.cartao("Pendências", listaPend(s)) + WZ.cartao("Primeiros passos", primeiros(false)) + "</div></div>");
      } },
      b: { nome: "Resumo passo a passo", porque: "Uma linha por passo com o que você escolheu e “Alterar”: confere tudo de uma vez e corrige sem refazer a configuração.", render: function (c) {
        var s = c.estado;
        return q(c, WZ.cartao(null, '<ul class="flex flex-col">' + resumo(s).map(function (l) {
          var pulado = WZ.pendencia(s, l[0]);
          return '<li class="flex flex-wrap items-center gap-2 py-2 border-b border-line-soft last:border-0"><span class="' + (pulado ? "text-warning" : "text-success") + ' w-4">' + (pulado ? "⚠" : "✓") + '</span><span class="font-medium w-44">' + e(l[1]) + '</span><span class="flex-1 min-w-0 text-sm text-muted">' + e(l[2]) + "</span>" +
            '<a class="btn btn-ghost btn-xs" data-ir="#/' + e(WZ.PASSOS.filter(function (p) { return p.id === l[0]; })[0].tela) + '">Alterar</a></li>';
        }).join("") + "</ul>") + '<div class="grid md:grid-cols-2 gap-4 items-start">' + WZ.cartao("Pendências", listaPend(s)) + WZ.cartao("Primeiros passos", primeiros(false)) + "</div>");
      } },
      c: { nome: "Por onde começar", porque: "As três primeiras coisas viram cartões grandes; o que ficou ligado e pendente vira uma faixa curta em cima.", render: function (c) {
        var s = c.estado, p = pendencias(s);
        return q(c, '<div class="flex flex-wrap items-center gap-2">' + ligadas(s).map(function (x) { return '<span class="badge badge-soft badge-success">✓ ' + e(x.t) + "</span>"; }).join("") + "</div>" +
          (p.length ? '<div role="status" class="alert alert-soft alert-warning flex flex-col items-start gap-1"><p class="font-semibold">' + p.length + " pendência" + (p.length === 1 ? "" : "s") + "</p>" + listaPend(s) + "</div>" : '<div class="alert alert-soft alert-success">✓ Nada pendente.</div>') +
          WZ.rotulo("Primeiros passos") + primeiros(true));
      } },
      d: { nome: "Ligado e desligado lado a lado", porque: "Duas colunas exatas, ligado e desligado, para não restar dúvida sobre o que o Brain vai fazer.", render: function (c) {
        var s = c.estado;
        return q(c, '<div class="grid md:grid-cols-2 gap-4 items-start">' + WZ.cartao("Ligado", listaExt(ligadas(s), true)) + WZ.cartao("Desligado", listaExt(desligadas(s), false) + '<p class="text-xs text-muted">Dá para ligar em Configurações › Extensões.</p>') + "</div>" +
          WZ.cartao("Pendências", listaPend(s)) + WZ.cartao("Primeiros passos", primeiros(false)));
      } }
    }
  });
})();

// ======================================================================================= Falha na instalação
// inst-falha (B-06, N-10): toda falha nomeia o passo e a mensagem, diz a causa em palavras simples, tem "Tentar de novo"
// que retoma do passo que falhou e nunca pede para ler log. "Copiar diagnóstico" gera um texto sem caminhos pessoais
// (troca por ~) e sem segredos. "Enviar o relatório" abre Sugestões com o diagnóstico. Nada do que já foi feito se perde.
(function () {
  var e = Proto.esc;
  var CAUSAS = [
    ["porta", "Porta ocupada", "outro programa usa a porta da memória", "Escolher outra porta livre"],
    ["parado", "Runtime parado", "o OrbStack está instalado mas parado", "Abrir o OrbStack e retomar"],
    ["disco", "Sem espaço em disco", "faltam 3,5 GB para o modelo de memória", "Mostrar o que ocupa espaço"],
    ["download", "Download interrompido", "a internet caiu no meio do download", "Continuar o download de onde parou"],
    ["chave", "Chave recusada", "o provedor do LLM não aceitou a chave", "Colar a chave de novo"],
    ["lmstudio", "LM Studio ausente", "o LM Studio sumiu ou o servidor dele está parado", "Instalar ou ligar o LM Studio"]
  ];
  function j(s) { return s.wz_jobs.falha; }
  function falhaInfo(s) { return WZ.passosJob("falha", s)[1].falha; }
  var NADA = "Nada se perdeu: o seu perfil, o agente conectado e as extensões escolhidas continuam salvos. Retomamos deste passo, não do começo.";
  function diagnostico(s) {
    var m = s.wz_maquina;
    return '<details class="collapse collapse-arrow bg-base-200"><summary class="collapse-title text-sm">Ver o diagnóstico que vai junto</summary><div class="collapse-content"><pre class="text-xs whitespace-pre-wrap">' +
      e("Brain 3.0.0 · " + m.so + "\nPasso: Iniciar o runtime de containers (Memória)\nMensagem: o " + m.container + " está instalado mas parado\nPasta de dados: ~/Library/Application Support/Brain\nPorta da memória: 8890 livre · disco: " + m.disco + "\nSem variáveis de ambiente e sem segredos.") + "</pre></div></details>";
  }
  function botoes(s, primario) {
    if (j(s).estado === "rodando") return '<p class="text-sm text-muted flex items-center gap-2"><span class="loading loading-spinner loading-xs"></span>Retomando…</p>';
    return '<div class="flex flex-wrap gap-2"><button class="btn btn-sm ' + (primario ? "btn-primary" : "btn-soft") + '" data-acao="wz_job" data-nome="falha">Tentar de novo</button>' +
      '<button class="btn btn-sm btn-ghost" data-acao="wz_copiar" data-oque="diagnostico">Copiar diagnóstico</button>' +
      '<a class="btn btn-sm btn-ghost" data-ir="#/cfg-sugestoes">Enviar o relatório</a>' +
      '<button class="btn btn-sm btn-ghost" data-acao="wz_pular" data-passo="memoria">Pular memória (vira tarefa)</button></div>';
  }
  function resolvido(s) {
    return '<div role="status" class="alert alert-soft alert-success flex flex-col items-start gap-2"><p class="font-semibold">✓ Resolvido: a memória está pronta.</p><p class="text-sm">Abrimos o ' + e(s.wz_maquina.container) + " e retomamos de onde parou.</p>" +
      '<div class="flex flex-wrap gap-2"><a class="btn btn-sm btn-ghost" data-ir="#/wz-memoria">Ver a Memória</a><button class="btn btn-sm btn-ghost" data-acao="wz_falha_rever">Mostrar a falha de novo (protótipo)</button></div></div>';
  }
  function q(c, html) { return WZ.quadro(c, "memoria", html, { titulo: "Memória", sub: j(c.estado).estado === "ok" ? "Resolvido." : "Um passo falhou.", continuarSecundario: j(c.estado).estado !== "ok", pular: false, acao: "wz_falha_continuar" }); }

  Proto.acao("wz_falha_continuar", function (s) {
    var prox = WZ.vizinho(s, "memoria", 1), ir = prox ? "#/" + prox.tela : "#/wz-pronto";
    if (j(s).estado === "ok") return { ir: ir };
    return { aviso: "Seguimos sem a memória por enquanto: ela aparece em Saúde com “Reparar”", ir: ir };
  });
  Proto.tela("inst-falha", {
    titulo: "Falha na instalação",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Cartão de erro no passo", porque: "O erro fica dentro do passo que falhou, com os passos já feitos marcados: dá para ver até onde chegou.", render: function (c) {
        var s = c.estado, f = falhaInfo(s);
        if (j(s).estado === "ok") return q(c, resolvido(s) + WZ.job("falha", "lista", true));
        return q(c, '<section class="card card-border border-error bg-base-100"><div class="card-body gap-3"><h2 class="card-title text-base text-error">' + e(f.titulo) + "</h2>" + WZ.job("falha", "lista", true) +
          '<p class="text-sm"><span class="font-semibold">Causa:</span> ' + e(f.causa) + " " + e(f.conserto) + '</p><p class="text-xs text-muted">' + e(NADA) + "</p>" + botoes(s, true) + diagnostico(s) + "</div></section>");
      } },
      b: { nome: "Faixa no topo e passos", porque: "Uma faixa vermelha no lugar dos avisos, com “Tentar de novo” nela; os passos ficam embaixo, como em qualquer job.", render: function (c) {
        var s = c.estado, f = falhaInfo(s);
        if (j(s).estado === "ok") return q(c, resolvido(s) + WZ.cartao("Passos", WZ.job("falha", "steps", true)));
        return q(c, '<div role="alert" class="alert alert-error flex flex-wrap items-center gap-3"><span class="flex-1 min-w-48"><span class="font-semibold">' + e(f.titulo) + ".</span> " + e(f.causa) + "</span>" +
          (j(s).estado === "rodando" ? '<span class="loading loading-spinner loading-sm"></span>' : '<button class="btn btn-sm btn-primary" data-acao="wz_job" data-nome="falha">Tentar de novo</button>') + "</div>" +
          WZ.cartao("Passos", WZ.job("falha", "steps", true) + '<p class="text-sm">' + e(f.conserto) + '</p><p class="text-xs text-muted">' + e(NADA) + "</p>") +
          '<div class="flex flex-wrap gap-2"><button class="btn btn-sm btn-ghost" data-acao="wz_copiar" data-oque="diagnostico">Copiar diagnóstico</button><a class="btn btn-sm btn-ghost" data-ir="#/cfg-sugestoes">Enviar o relatório</a><button class="btn btn-sm btn-ghost" data-acao="wz_pular" data-passo="memoria">Pular memória (vira tarefa)</button></div>' + diagnostico(s));
      } },
      c: { nome: "Três perguntas em palavras simples", porque: "Responde o que aconteceu, o que fazemos agora e o que não se perdeu, antes de qualquer detalhe técnico.", render: function (c) {
        var s = c.estado, f = falhaInfo(s);
        if (j(s).estado === "ok") return q(c, resolvido(s));
        return q(c, '<section class="card card-border border-error bg-base-100"><div class="card-body gap-4"><h2 class="card-title text-base">' + e(f.titulo) + "</h2>" +
          '<div class="grid md:grid-cols-3 gap-4"><div>' + WZ.rotulo("O que aconteceu") + '<p class="text-sm mt-1">' + e(f.causa) + "</p></div>" +
          "<div>" + WZ.rotulo("O que fazemos agora") + '<p class="text-sm mt-1">' + e(f.conserto) + "</p></div>" +
          "<div>" + WZ.rotulo("O que não se perdeu") + '<p class="text-sm mt-1">' + e(NADA) + "</p></div></div>" +
          botoes(s, true) + WZ.job("falha", "compacto", true) + diagnostico(s) + "</div></section>");
      } },
      d: { nome: "Com as causas comuns", porque: "A causa desta vez aparece marcada numa lista das seis mais comuns, cada uma com a sua ação: ensina o que pode dar errado.", render: function (c) {
        var s = c.estado, f = falhaInfo(s);
        if (j(s).estado === "ok") return q(c, resolvido(s));
        return q(c, WZ.cartao(f.titulo, '<p class="text-sm">' + e(f.conserto) + '</p><p class="text-xs text-muted">' + e(NADA) + "</p>" + botoes(s, true) + WZ.job("falha", "compacto", true)) +
          WZ.cartao("Causas comuns", '<ul class="flex flex-col">' + CAUSAS.map(function (k) {
            var esta = k[0] === "parado";
            return '<li class="flex flex-wrap items-center gap-2 py-2 border-b border-line-soft last:border-0 ' + (esta ? "bg-base-200 rounded-box px-2" : "") + '"><span class="w-4 ' + (esta ? "text-error" : "text-muted") + '">' + (esta ? "✗" : "·") + '</span><span class="font-medium w-48">' + e(k[1]) + '</span><span class="flex-1 min-w-0 text-sm text-muted">' + e(k[2]) + "</span>" +
              (esta ? '<span class="badge badge-soft badge-error badge-sm">desta vez</span>' : '<span class="text-xs text-muted">' + e(k[3]) + "</span>") + "</li>";
          }).join("") + "</ul>") + diagnostico(s));
      } }
    }
  });
})();
