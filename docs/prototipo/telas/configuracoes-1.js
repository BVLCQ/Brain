// Configurações, parte 1 (prefixo c1): Visão geral, Saúde, Perfil, Rotina e Auto-sync, Agentes, Memória, Fontes e
// Repositórios. As outras sete seções estão em configuracoes-2.js; as duas usam o mesmo submenu (submenu(ativo)).
// Regras: B-12 (configuração é tela), U9 (todo passo do wizard alcançável), B-07 (saúde que conserta), B-04 (memória à
// prova de erro), B-14 (turnos, fuso da máquina), C-10 (perfil curado), O-01 (Áreas só se editam aqui), D-09/D-10
// (Auto-sync pergunta, nunca aprova nem escreve na agenda), F-03/F-08/F-09/U4 (agentes: detectar destaca, você conecta;
// escrita opt-in), ADR-0003 (lista de retransmissão ligada por padrão), E-12 (job ao vivo nunca trava a tela), G-03/G-04/
// G-07 (Fontes e Repositórios, só fetch), H-01..H-07, Q-03 (embeddings no LM Studio), Q-28/Q-29 (servidor de memória só
// em 127.0.0.1), N-06 (garantias suspensas), R15 (kill switch), Q-01 (o Brain nunca entra no Google).
(function () {
  var e = Proto.esc;

  // ---------- dados próprios (c1 = a instância de demonstração; c1_novo = instalação nova, "primeira vez") ----------
  var RETRANS = [
    { id: "aceitar", nome: "Aceitar uma proposta", ok: true }, { id: "responder", nome: "Responder uma pergunta (ASK)", ok: true },
    { id: "concluir", nome: "Concluir uma tarefa sem sinal forte", ok: true }, { id: "reabrir", nome: "Descartar ou reabrir com motivo", ok: true },
    { id: "objetivo", nome: "Criar, mudar ou fechar objetivo e projeto", ok: false }, { id: "perfil", nome: "Aplicar uma mudança no perfil", ok: false },
    { id: "apagar", nome: "Apagar um registro", ok: false }];
  var SLOTS_LOCAIS = [
    { id: "llm", nome: "LLM", provedor: "", modelo: "", onde: "", chave: false },
    { id: "emb", nome: "Embeddings", provedor: "LM Studio", modelo: "bge-m3", onde: "local", chave: false },
    { id: "rerank", nome: "Reranker", provedor: "rrf", modelo: "fusão de rankings, sem modelo", onde: "local", chave: false },
    { id: "decisor", nome: "Decisor", provedor: "MLX", modelo: "qwen-decide", onde: "local", chave: false }];
  Object.assign(window.DADOS_INICIAIS, {
    c1: {
      perfil: { nome: "Você (demo)", chamar: "Você", papel: "Sócio-padeiro", email: "voce@example.com", salvo: "há 12 dias",
        sobre: "Sócio da Forno & Farinha. Cuido da produção e da expansão para o segundo ponto, na galeria. Decido com a Marina-demo o cardápio; a Sônia-demo fecha as contas todo mês." },
      palavras: [
        { termo: "fornada", significado: "lote de pães que sai de uma vez do forno; a da manhã começa às 4h" },
        { termo: "ponto novo", significado: "a loja da galeria, o segundo ponto (GOAL-1)" },
        { termo: "fechamento", significado: "a conferência mensal do caixa com a Sônia-demo" },
        { termo: "clássicas", significado: "as receitas que já vendem no primeiro ponto" }],
      proposta: null,
      turnos: [{ id: "t1", dias: "seg a sex", inicio: "08:00", fim: "12:00" }, { id: "t2", dias: "seg a sex", inicio: "13:30", fim: "17:30" }, { id: "t3", dias: "sáb", inicio: "07:00", fim: "11:00" }],
      autosync: { ligado: true, horarios: ["07:40", "13:00"], recuperar: true },
      rodada: { quando: "hoje 07:40", duracao: "4 min", passos: [
        { n: "1", nome: "serviços", ext: null, estado: "ok", nota: "memória no ar · nenhum reparo" },
        { n: "2", nome: "repositórios", ext: "git_repos", estado: "ok", nota: "3 repositórios · 5 commits novos" },
        { n: "3", nome: "agente (restrito)", ext: null, estado: "ok", nota: "6 originais · leu 7 de 8 fontes" },
        { n: "3+", nome: "rotinas de extensão", ext: "opportunities", dono: "google → opportunities → opportunity_drive", estado: "ok", nota: "ordem do grafo" },
        { n: "4", nome: "foco", ext: "focus", estado: "ok", nota: "o Brain tirou 2 blocos · desfazer" },
        { n: "5", nome: "memória", ext: "hindsight", estado: "ok", nota: "12 documentos enviados" },
        { n: "6", nome: "exportações", ext: null, estado: "ok", nota: "1 objetivo atualizado" },
        { n: "7", nome: "backup", ext: null, estado: "espera", nota: "roda no domingo" },
        { n: "8", nome: "brief", ext: null, estado: "ok", nota: "brief de hoje pronto" },
        { n: "9", nome: "atualização", ext: null, estado: "ok", nota: "3.0.1 disponível · lista de removidas lida" }] },
      agentes: [
        { id: "claude-code", nome: "Claude Code", detectado: true, versao: "2.1.4", estado: "conectado", testado: "hoje 08:12", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: true, restringivel: true, pasta: "", tentativas: 0 },
        { id: "cursor", nome: "Cursor", detectado: true, versao: "1.9", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: false, pasta: "", tentativas: 0 },
        { id: "codex", nome: "Codex", detectado: false, versao: "", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: true, pasta: "", tentativas: 0 },
        { id: "hermes", nome: "Hermes", detectado: false, versao: "", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: true, pasta: "", tentativas: 0 }],
      outro: null,
      retrans: { restrita: true, classes: RETRANS },
      memoria: { modo: "embed", instalada: true, servidor: { versao: "Hindsight 1.3.0", runtime: "OrbStack", estado: "no ar", porta: "127.0.0.1:8890" },
        slots: SLOTS_LOCAIS, consentimento: null, custo: { mes: 0, chamadas: 0 }, teste: null,
        bancos: [{ id: "brain", nome: "memória", desc: "conversas: reuniões, Slack, e-mails e notas; extrai fatos", docs: 412, sync: "há 2 h", pendentes: 0 },
          { id: "brain-knowledge", nome: "conhecimento", desc: "referência guardada como foi escrita, sem extração", docs: 38, sync: "há 2 h", pendentes: 0 }] },
      fontes: [
        { id: "s1", tipo: "granola", ext: "granola", alvo: "reuniões (pasta Reuniões)", janela: "7d", ultima: "hoje 07:40", lidos: 3, falhas: 0, ligada: true, erro: "", ferramentas: [["listar reuniões", true], ["ler transcrição", true]] },
        { id: "s2", tipo: "slack", ext: "slack", alvo: "#expansao", janela: "3d", ultima: "ontem 07:40", lidos: 0, falhas: 2, ligada: true, erro: "o conector do Slack do agente pediu login de novo", ferramentas: [["ler canal", true], ["ler respostas", true], ["buscar mensagens", false]] },
        { id: "s3", tipo: "gmail", ext: "google", alvo: "caixa principal", janela: "7d", ultima: "hoje 07:40", lidos: 9, falhas: 0, ligada: true, erro: "", ferramentas: [["buscar e-mails", true], ["ler e-mail", true]] },
        { id: "s4", tipo: "gcal", ext: "google", alvo: "agenda principal", janela: "14d", ultima: "hoje 07:40", lidos: 6, falhas: 0, ligada: true, erro: "", ferramentas: [["listar eventos", true]] },
        { id: "s5", tipo: "drive", ext: "google", alvo: "pasta Reforma", janela: "7d", ultima: "ontem 07:40", lidos: 1, falhas: 0, ligada: true, erro: "", ferramentas: [["listar pasta", true], ["ler documento", true]] },
        { id: "s6", tipo: "drive-doc", ext: "google", alvo: "Caderno de notas (doc)", janela: "na mudança", ultima: "ontem 18:10", lidos: 1, falhas: 0, ligada: true, erro: "", ferramentas: [["ler documento", true]] },
        { id: "s7", tipo: "jira", ext: "jira", alvo: "projeto FORNO", janela: "7d", ultima: "hoje 07:40", lidos: 2, falhas: 0, ligada: true, erro: "", ferramentas: [["buscar issues", true], ["ler issue", true]] },
        { id: "s8", tipo: "github", ext: "git_repos", alvo: "forno-site-demo", janela: "na mudança", ultima: "hoje 07:40", lidos: 4, falhas: 0, ligada: true, erro: "", ferramentas: [["lido pelo próprio Brain (fetch)", true]] }],
      repos: [
        { id: "r1", nome: "forno-site-demo", caminho: "~/code/forno-site-demo", ramo: "main", ultimo: "hoje 07:40", novos: 4, erro: "", sinais: [{ quando: "ontem", texto: "PR 12 mesclado cita", cod: "TASK-0011" }] },
        { id: "r2", nome: "processos-demo", caminho: "~/code/processos-demo", ramo: "main", ultimo: "hoje 07:40", novos: 1, erro: "", sinais: [{ quando: "hoje 09:03", texto: "PR 7 mesclado: marcou como feito", cod: "PROJ-3.1" }] },
        { id: "r3", nome: "receitas-demo", caminho: "~/Documents/receitas-demo", ramo: "main", ultimo: "há 3 dias", novos: 0, erro: "a pasta não existe mais: foi movida ou apagada", sinais: [] }],
      checado: null,
      // Checagens que não estão em estado.saude (as de lá são a fonte do aviso no menu lateral).
      checks: [
        { id: "bk", grupo: "core", nivel: "aviso", titulo: "Backup", detalhe: "o último foi há 9 dias: a máquina estava desligada no domingo", quando: "há 5 min", conserto: "Fazer backup agora", seguro: true, ir: "#/cfg-backup", irRotulo: "Backup" },
        { id: "rl", grupo: "core", nivel: "ok", titulo: "Relógio e fuso", detalhe: "America/Sao_Paulo, o fuso da máquina", quando: "há 5 min" },
        { id: "sl", grupo: "core", nivel: "ok", titulo: "Serviço de login", detalhe: "launchd (macOS): o Brain abre quando você entra", quando: "há 5 min" },
        { id: "at", grupo: "core", nivel: "ok", titulo: "Atualização", detalhe: "3.0.0 · a 3.0.1 está disponível", quando: "hoje 07:40", ir: "#/cfg-atualizacao", irRotulo: "Ver novidades" },
        { id: "go", grupo: "ext", ext: "google", nivel: "ok", titulo: "Ferramentas Google do agente", detalhe: "agenda, Drive e Docs disponíveis pelo conector do agente", quando: "hoje 07:40" },
        { id: "ox", grupo: "extensoes", nivel: "ok", titulo: "9 extensões oficiais carregadas", detalhe: "todas responderam ao iniciar", quando: "hoje 07:38", ir: "#/ext-instaladas", irRotulo: "Extensões" },
        { id: "df", grupo: "extensoes", nivel: "erro", titulo: "Diário do forno foi desligada", detalhe: "entrou na lista de removidas do catálogo: pedia rede sem declarar (R15)", quando: "hoje 07:40", conserto: "Remover", ir: "#/ext-instaladas", irRotulo: "Detalhes" },
        { id: "mp", grupo: "extensoes", nivel: "erro", titulo: "meu-painel (local) não religou após a atualização", detalhe: "a pré-checagem contra a 3.0.1 falhou; o Core subiu sem ela", quando: "hoje 07:41", conserto: "Tentar de novo", agente: true }],
      dev: { extensao: "meu-painel", ligada: false }
    },
    c1_novo: {
      perfil: { nome: "", chamar: "", papel: "", email: "", sobre: "", salvo: null }, palavras: [], proposta: null, areas: [],
      turnos: [], autosync: { ligado: true, horarios: [], recuperar: true }, rodada: null,
      agentes: [
        { id: "claude-code", nome: "Claude Code", detectado: true, versao: "2.1.4", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: true, pasta: "", tentativas: 0 },
        { id: "cursor", nome: "Cursor", detectado: true, versao: "1.9", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: false, pasta: "", tentativas: 0 },
        { id: "codex", nome: "Codex", detectado: false, versao: "", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: true, pasta: "", tentativas: 0 },
        { id: "hermes", nome: "Hermes", detectado: false, versao: "", estado: "desconectado", testado: "", escopos: { leitura: true, retransmissao: true, escrita: false }, autosync: false, restringivel: true, pasta: "", tentativas: 0 }],
      outro: null,
      retrans: { restrita: true, classes: RETRANS },
      memoria: { modo: "nenhum", instalada: false, servidor: { versao: "Hindsight 1.3.0", runtime: "OrbStack", estado: "não instalado", porta: "127.0.0.1:8890" },
        slots: SLOTS_LOCAIS, consentimento: null, custo: { mes: 0, chamadas: 0 }, teste: null,
        bancos: [{ id: "brain", nome: "memória", desc: "conversas: reuniões, Slack, e-mails e notas; extrai fatos", docs: 0, sync: "nunca", pendentes: 0 },
          { id: "brain-knowledge", nome: "conhecimento", desc: "referência guardada como foi escrita, sem extração", docs: 0, sync: "nunca", pendentes: 0 }] },
      fontes: [], repos: [], checado: null,
      checks: [
        { id: "in", grupo: "core", nivel: "ok", titulo: "Instância e banco", detalhe: "instalação nova · banco vazio · disco 71% livre", quando: "agora" },
        { id: "ag", grupo: "core", nivel: "aviso", titulo: "Agente", detalhe: "nenhum agente conectado: o Brain ainda não lê nada", quando: "agora", ir: "#/cfg-agentes", irRotulo: "Conectar um agente" },
        { id: "as", grupo: "core", nivel: "info", titulo: "Auto-sync", detalhe: "ainda não rodou: precisa de um agente e de um turno", quando: "agora", ir: "#/cfg-rotina", irRotulo: "Rotina" },
        { id: "bk", grupo: "core", nivel: "info", titulo: "Backup", detalhe: "nenhum backup ainda; o primeiro roda no domingo", quando: "agora", conserto: "Fazer backup agora", seguro: true },
        { id: "rl", grupo: "core", nivel: "ok", titulo: "Relógio e fuso", detalhe: "America/Sao_Paulo, o fuso da máquina", quando: "agora" },
        { id: "sl", grupo: "core", nivel: "ok", titulo: "Serviço de login", detalhe: "launchd (macOS): o Brain abre quando você entra", quando: "agora" }],
      dev: { extensao: "", ligada: false }
    }
  });

  // ---------- auxiliares ----------
  function novo(s) { return !!(s.sessao && s.sessao.pessoa_id === "primeira-vez"); }
  function R(s) { return novo(s) ? s.c1_novo : s.c1; }
  function areasDe(s) { return novo(s) ? s.c1_novo.areas : (s.areas || []); }
  function plural(n, um, varios) { return n + " " + (n === 1 ? um : varios); }
  var COR = { ok: "status-success", aviso: "status-warning", erro: "status-error", info: "status-info", falta: "status-warning", off: "status-neutral" };
  function ponto(nivel) { return '<span class="status ' + (COR[nivel] || "status-neutral") + ' shrink-0" aria-hidden="true"></span>'; }
  var NOME_NIVEL = { ok: "em ordem", aviso: "aviso", erro: "erro", info: "informação", falta: "falta configurar", off: "desligado" };
  function selo(nivel) {
    var c = { ok: "badge-success", aviso: "badge-warning", erro: "badge-error", info: "badge-info", falta: "badge-warning", off: "badge-ghost" }[nivel] || "badge-ghost";
    return '<span class="badge badge-sm badge-soft ' + c + '">' + e(NOME_NIVEL[nivel] || nivel) + "</span>";
  }
  function extTag(ext) { return ext ? '<span class="badge badge-sm badge-outline whitespace-nowrap">extensão ' + e(ext) + "</span>" : ""; }
  function rotulo(t) { return '<p class="text-xs uppercase tracking-wider text-muted">' + e(t) + "</p>"; }
  function cartao(corpo, extra) { return '<section class="card bg-base-100 border border-base-300 ' + (extra || "") + '"><div class="card-body gap-3">' + corpo + "</div></section>"; }
  function titulo2(t, direita) { return '<div class="flex flex-wrap items-center gap-2"><h2 class="text-lg font-semibold flex-1">' + e(t) + "</h2>" + (direita || "") + "</div>"; }
  function chave(nome, ligado, acao, dados, rot) {
    var d = Object.keys(dados || {}).map(function (k) { return " data-" + k + '="' + e(dados[k]) + '"'; }).join("");
    return '<label class="label cursor-pointer gap-2"><input type="checkbox" class="toggle toggle-sm toggle-primary" data-acao="' + e(acao) + '"' + d + (ligado ? " checked" : "") + ' aria-label="' + e(rot || nome) + '"><span class="text-sm">' + e(nome) + "</span></label>";
  }
  function semFonte(t) { return '<p class="text-sm text-muted">' + e(t) + "</p>"; }
  // Cmd+Enter salva o formulário (E-05, ⌘↵).
  var CMD_ENTER = ' onkeydown="if((event.metaKey||event.ctrlKey)&&event.key===\'Enter\'){event.preventDefault();this.requestSubmit();}"';

  // ---------- o submenu comum às 16 seções (igual em configuracoes-2.js; Sugestões saiu por decisão do dono) ----------
  var SECOES = [["Visão geral", "cfg-visao"], ["Saúde", "cfg-saude"], ["Perfil", "cfg-perfil"], ["Rotina e Auto-sync", "cfg-rotina"],
    ["Agentes", "cfg-agentes"], ["Memória", "cfg-memoria", "hindsight"], ["Fontes", "cfg-fontes"], ["Repositórios", "cfg-repos", "git_repos"],
    ["Conexões", "cfg-conexoes"], ["Portas", "cfg-portas"], ["Celular", "celular"], ["Privacidade", "cfg-privacidade"], ["Backup e restaurar", "cfg-backup"],
    ["Atualização e Novidades", "cfg-atualizacao"], ["Aparência", "cfg-aparencia"], ["Instância", "cfg-instancia"],
    null, ["Extensões", "ext-instaladas"]];
  function submenu(ativo) {
    var itens = SECOES.filter(function (s) { return !s || B.ligada(s[2]); });
    var lg = itens.map(function (s) {
      return s ? '<li><a class="' + (s[1] === ativo ? "menu-active" : "") + '" href="#/' + e(s[1]) + '" data-ir="#/' + e(s[1]) + '">' + e(s[0]) + "</a></li>" : '<li class="menu-title border-t border-base-300 mt-1 pt-1"></li>';
    }).join("");
    var tel = itens.filter(Boolean).map(function (s) { return '<a role="tab" class="tab whitespace-nowrap' + (s[1] === ativo ? " tab-active" : "") + '" href="#/' + e(s[1]) + '" data-ir="#/' + e(s[1]) + '">' + e(s[0]) + "</a>"; }).join("");
    return '<nav aria-label="Seções de Configurações" class="lg:w-56 shrink-0">' +
      '<div class="lg:hidden overflow-x-auto -mx-4 px-4"><div role="tablist" class="tabs tabs-border tabs-sm flex-nowrap w-max">' + tel + "</div></div>" +
      '<ul class="menu menu-sm hidden lg:flex w-full bg-base-100 border border-base-300 rounded-box lg:sticky lg:top-4">' +
      '<li class="menu-title text-2xs uppercase tracking-wider">Configurações</li>' + lg + "</ul></nav>";
  }
  function cfg(c, ativo, html) {
    return B.moldura(c, "cfg-visao", '<div class="flex flex-col lg:flex-row gap-4 lg:gap-6">' + submenu(ativo) +
      '<div class="flex-1 min-w-0 flex flex-col gap-4">' + html + "</div></div>", { largura: "max-w-7xl" });
  }
  function avisoNovo(c, passo) {
    return novo(c.estado) ? '<div role="alert" class="alert alert-info alert-soft"><span>Instalação nova: esta seção começa vazia. A configuração guiada passa por aqui.</span><a class="btn btn-sm" data-ir="#/' + e(passo || "wz-inicio") + '">Configuração guiada</a></div>' : "";
  }

  // ---------- jobs ao vivo (E-12): passos que resolvem em ✓ ou num erro com ação; nunca travam a tela ----------
  // O progresso fica nesta página (some se ela recarregar); o resultado fica nos dados e na Atividade.
  var JOBS = {};
  function redesenhar() {
    var r = Proto.rota(); if (String(r.tela).indexOf("cfg-") !== 0) return;
    var a = document.activeElement;
    if ((a && /INPUT|TEXTAREA|SELECT/.test(a.tagName)) || document.querySelector("dialog[open]")) { setTimeout(redesenhar, 1200); return; }
    var y = window.scrollY; Proto.render(); window.scrollTo(0, y);
  }
  function job(id, titulo, passos, op) {
    op = op || {};
    var j = JOBS[id] = { titulo: titulo, passos: passos.map(function (n) { return { nome: n, st: "wait", nota: "" }; }), i: 0, fim: false, erro: false };
    j.passos[0].st = "run";
    function tique() {
      setTimeout(function () {
        if (JOBS[id] !== j) return;
        var p = j.passos[j.i];
        if (op.falha === j.i) {
          p.st = "erro"; p.nota = op.erro || "falhou"; j.erro = true; j.fim = true;
          if (op.aoFalhar) op.aoFalhar(Proto.estado);
          Proto.salvar(); redesenhar(); Proto.aviso(titulo + ": " + p.nota, "erro"); return;
        }
        p.st = "ok"; if (op.notas && op.notas[j.i]) p.nota = op.notas[j.i];
        j.i++;
        if (j.i < j.passos.length) { j.passos[j.i].st = "run"; redesenhar(); tique(); return; }
        j.fim = true;
        var msg = op.fim ? op.fim(Proto.estado) : null;
        Proto.estado.atividade = Proto.estado.atividade || [];
        Proto.estado.atividade.push({ hora: "agora", quem: "Brain", o_que: titulo + ": pronto", detalhe: msg || "todos os passos ✓" });
        Proto.salvar(); redesenhar(); if (msg) Proto.aviso(msg);
        setTimeout(function () { if (JOBS[id] === j) { delete JOBS[id]; redesenhar(); } }, 3500);
      }, op.ritmo || 750);
    }
    tique();
  }
  function rodando(id) { return !!(JOBS[id] && !JOBS[id].fim); }
  function jobHtml(id, repetir) {
    var j = JOBS[id]; if (!j) return "";
    var ic = { ok: "✓", erro: "✕", run: "…", wait: "" }, cl = { ok: "step-success", erro: "step-error", run: "step-primary", wait: "" };
    return '<div class="rounded-box border border-base-300 bg-base-200 p-3 flex flex-col gap-2" aria-live="polite"><p class="text-sm font-medium">' + e(j.titulo) +
      (j.fim ? (j.erro ? ' <span class="badge badge-sm badge-error badge-soft">parou</span>' : ' <span class="badge badge-sm badge-success badge-soft">pronto</span>') : ' <span class="loading loading-dots loading-xs align-middle"></span>') + "</p>" +
      '<ul class="steps steps-vertical text-sm">' + j.passos.map(function (p) {
        return '<li class="step ' + cl[p.st] + '" data-content="' + ic[p.st] + '"><span class="text-left">' + e(p.nome) + (p.nota ? ' <span class="text-xs ' + (p.st === "erro" ? "text-error" : "text-muted") + '">· ' + e(p.nota) + "</span>" : "") + "</span></li>";
      }).join("") + "</ul>" +
      (j.erro && repetir ? '<div class="flex gap-2">' + repetir + "</div>" : "") +
      (!j.fim ? '<p class="text-xs text-muted">Pode sair desta tela: o trabalho continua e o resultado aparece em Atividade.</p>' : "") + "</div>";
  }

  // ---------- Saúde: as checagens (estado.saude alimenta o aviso do menu; c1.checks completa) ----------
  var MAPA_SAUDE = {
    "Banco de dados": { titulo: "Instância e banco", ir: "#/cfg-backup", irRotulo: "Backup" },
    "Memória pessoal": { ext: "hindsight", ir: "#/cfg-memoria", irRotulo: "Abrir Memória" },
    "Agente": { ir: "#/cfg-agentes", irRotulo: "Agentes" },
    "Fonte: Slack #expansao": { ext: "slack", ir: "#/cfg-fontes", irRotulo: "Abrir Fontes", seguro: true, fonte: "s2" },
    "Auto-sync": { ir: "#/cfg-rotina", irRotulo: "Rotina" }
  };
  function checagens(s) {
    var r = R(s), linhas = [];
    if (!novo(s)) (s.saude || []).forEach(function (x, i) {
      var m = MAPA_SAUDE[x.titulo] || {};
      linhas.push({ id: "s" + i, base: true, grupo: m.ext ? "ext" : "core", ext: m.ext || null, nivel: x.nivel, titulo: m.titulo || x.titulo, detalhe: x.detalhe,
        quando: "há 5 min", conserto: x.nivel !== "ok" ? (x.conserto || null) : null, seguro: !!m.seguro, ir: m.ir, irRotulo: m.irRotulo, job: m.fonte ? "fonte-" + m.fonte : "saude-s" + i });
    });
    r.checks.forEach(function (x) { var y = Object.assign({}, x); y.job = "saude-" + x.id; linhas.push(y); });
    var ORD = { core: 0, ext: 1, extensoes: 2 };
    return linhas.filter(function (x) { return B.ligada(x.ext); }).map(function (x) { if (r.checado) x.quando = r.checado; return x; })
      .sort(function (a, b) { return ORD[a.grupo] - ORD[b.grupo]; });
  }
  var PESO = { erro: 0, aviso: 1, falta: 1, info: 2, ok: 3 };
  function problemas(lista) { return lista.filter(function (x) { return x.nivel === "erro" || x.nivel === "aviso"; }); }
  function botoesCheck(x, pequeno) {
    var t = pequeno ? "btn-xs" : "btn-sm", h = "";
    if (x.conserto && x.nivel !== "ok") h += '<button class="btn ' + t + (x.nivel === "info" ? "" : " btn-primary") + '" data-acao="c1_saude_consertar" data-id="' + e(x.id) + '"' + (rodando(x.job) ? " disabled" : "") + ">" + e(x.conserto) + "</button>";
    if (x.agente && x.nivel !== "ok") h += '<button class="btn btn-ghost ' + t + '" data-acao="c1_saude_agente" data-id="' + e(x.id) + '">Pedir ao agente para corrigir</button>';
    if (x.ir) h += '<a class="btn btn-ghost ' + t + '" data-ir="' + e(x.ir) + '">' + e(x.irRotulo || "Abrir") + "</a>";
    return h;
  }
  function linhaCheck(x) {
    return '<li class="flex flex-col gap-2 py-3 border-t border-line-soft first:border-t-0"><div class="flex flex-wrap items-start gap-x-3 gap-y-1">' +
      '<span class="pt-1.5">' + ponto(x.nivel) + '</span><div class="flex-1 min-w-48"><p class="font-medium">' + e(x.titulo) + " " + extTag(x.ext) + '</p><p class="text-sm text-muted">' + e(x.detalhe) + '</p><p class="text-xs text-muted">checado ' + e(x.quando) + "</p></div>" +
      '<div class="flex flex-wrap gap-1">' + botoesCheck(x) + "</div></div>" + jobHtml(x.job, '<button class="btn btn-sm" data-acao="c1_saude_consertar" data-id="' + e(x.id) + '">Tentar de novo</button>') + "</li>";
  }
  function bannerDev(s) {
    var r = R(s);
    return r.dev && r.dev.ligada ? '<div role="alert" class="alert alert-error alert-soft"><span><b>Garantias suspensas:</b> a extensão local ' + e(r.dev.extensao) + " está ligada em modo dev e tem acesso total (N-06).</span>" +
      '<a class="btn btn-sm" data-ir="#/ext-instaladas">Ver</a></div>' : "";
  }
  function cabSaude(s) {
    var n = problemas(checagens(s)).length;
    return B.cabecalho("Saúde", n ? plural(n, "checagem precisa", "checagens precisam") + " de você. Cada uma tem o botão que conserta." : "Tudo em ordem. Uma linha por checagem, com o botão que conserta.",
      '<button class="btn btn-primary btn-sm" data-acao="c1_saude_seguro">Corrigir tudo o que é seguro</button>' +
      '<button class="btn btn-sm" data-acao="c1_saude_checar"' + (rodando("saude-checar") ? " disabled" : "") + ">Checar de novo</button>" +
      '<button class="btn btn-ghost btn-sm" data-acao="c1_saude_suporte">Pacote de suporte</button>') + jobHtml("saude-checar");
  }
  var GRUPOS = [["core", "Core · checagens"], ["ext", "Checagens que as extensões registram"], ["extensoes", "Extensões instaladas"]];
  var NOTA_EXT = "Erro de extensão nunca derruba o Core: ela fica desligada sozinha, com “tentar de novo” e “pedir ao agente”.";

  // ---------- Visão geral: o mapa de tudo o que se configura ----------
  function mapa(s) {
    var r = R(s), ch = checagens(s), prob = problemas(ch).length, n = novo(s);
    var ag = r.agentes.filter(function (a) { return a.estado === "conectado"; });
    var m = r.memoria, fAviso = r.fontes.filter(function (f) { return f.falhas >= 2; }).length, rErro = r.repos.filter(function (x) { return x.erro; }).length;
    var bk = r.checks.find(function (x) { return x.id === "bk"; }) || { detalhe: "", nivel: "ok" };
    var ext = s.extensoes || [], lig = ext.filter(function (x) { return x.ligada; }).length;
    var esc = function (a) { return [a.escopos.leitura ? "leitura" : "", a.escopos.retransmissao ? "retransmissão" : "", a.escopos.escrita ? "escrita" : ""].filter(Boolean).join(", "); };
    return [
      { id: "cfg-saude", t: "Saúde", g: "Você e o Brain", nivel: prob ? "aviso" : "ok", linha: prob ? plural(prob, "checagem pede", "checagens pedem") + " atenção · " + ch.length + " ao todo" : "tudo em ordem · " + ch.length + " checagens" },
      { id: "cfg-perfil", t: "Perfil", g: "Você e o Brain", nivel: r.perfil.nome ? "ok" : "falta", linha: r.perfil.nome ? r.perfil.nome + " · " + r.perfil.papel + " · " + plural(areasDe(s).length, "área", "áreas") : "vazio: o agente usa o perfil para entender você", passo: "wz-sobre" },
      { id: "cfg-rotina", t: "Rotina e Auto-sync", g: "Você e o Brain", nivel: r.turnos.length && r.autosync.horarios.length ? (r.autosync.ligado ? "ok" : "off") : "falta", linha: r.turnos.length ? plural(r.turnos.length, "turno", "turnos") + " · Auto-sync " + (r.autosync.ligado ? (r.autosync.horarios.join(" e ") || "sem horário") : "desligado") : "sem turnos: o Auto-sync ainda não tem horário", passo: "wz-voce" },
      { id: "cfg-agentes", t: "Agentes", g: "O que o Brain usa", nivel: ag.length ? "ok" : "falta", linha: ag.length ? ag.map(function (a) { return a.nome; }).join(", ") + " · " + esc(ag[0]) : "nenhum agente conectado", passo: "wz-agente" },
      { id: "cfg-memoria", t: "Memória", g: "O que o Brain usa", ext: "hindsight", nivel: !B.ligada("hindsight") ? "off" : m.instalada ? (m.modo === "nenhum" ? "off" : "ok") : "falta", linha: !B.ligada("hindsight") ? "nenhum provedor · a recuperação usa só os registros" : m.instalada ? "modo " + m.modo + " · servidor " + m.servidor.estado + " nesta máquina · " + (m.bancos[0].docs + m.bancos[1].docs) + " documentos" : "não instalada: a configuração guiada instala", passo: "wz-memoria" },
      { id: "cfg-fontes", t: "Fontes", g: "O que o Brain usa", nivel: !r.fontes.length ? "falta" : fAviso ? "aviso" : "ok", linha: r.fontes.length ? plural(r.fontes.length, "fonte", "fontes") + (fAviso ? " · " + fAviso + " com aviso" : " · todas em dia") + " · só o que está lá é lido" : "nenhuma fonte: o agente não lê nada ainda", passo: "wz-conectores" },
      { id: "cfg-repos", t: "Repositórios", g: "O que o Brain usa", ext: "git_repos", nivel: !B.ligada("git_repos") ? "off" : rErro ? "aviso" : r.repos.length ? "ok" : "falta", linha: !B.ligada("git_repos") ? "extensão desligada · o passo 2 do Auto-sync é pulado" : r.repos.length ? plural(r.repos.length, "repositório", "repositórios") + (rErro ? " · " + rErro + " com erro" : "") + " · só fetch" : "nenhum repositório acompanhado" },
      { id: "cfg-conexoes", t: "Conexões", g: "O que o Brain usa", nivel: "ok", linha: "Google e Slack pelo conector do seu agente" },
      { id: "cfg-portas", t: "Portas", g: "O que sai da máquina", nivel: "ok", linha: "4 disponíveis · 2 ligadas · cada envio passa por você" },
      { id: "cfg-privacidade", t: "Privacidade", g: "O que sai da máquina", nivel: r.dev && r.dev.ligada ? "erro" : "ok", linha: r.dev && r.dev.ligada ? "garantias suspensas: extensão local em modo dev" : "o que sai, para onde e por quê" },
      { id: "cfg-backup", t: "Backup e restaurar", g: "A instância", nivel: bk.nivel === "aviso" ? "aviso" : "ok", linha: bk.detalhe || "semanal e sob demanda" },
      { id: "cfg-atualizacao", t: "Atualização e Novidades", g: "A instância", nivel: "info", linha: "3.0.0 · a 3.0.1 está disponível" },
      { id: "cfg-aparencia", t: "Aparência", g: "A instância", nivel: "ok", linha: "segue o aparelho: claro ou escuro" },
      { id: "cfg-instancia", t: "Instância", g: "A instância", nivel: "ok", linha: (n ? "instalação nova" : (s.dono || {}).empresa || "") + " · versão 3.0.0" },
      { id: "ext-instaladas", t: "Extensões", g: "A instância", nivel: "ok", linha: lig + " de " + ext.length + " oficiais ligadas" + (r.dev && r.dev.extensao ? " · 1 local" : "") }
    ].filter(function (x) { return x.id !== "cfg-repos" || B.ligada("git_repos"); });
  }
  var PASSOS_WZ = [["wz-inicio", "Boas-vindas", null], ["wz-voce", "Você e sua rotina", "cfg-rotina"], ["wz-sobre", "Sobre você", "cfg-perfil"], ["wz-extensoes", "O que você quer usar", "ext-instaladas"],
    ["wz-agente", "Seu agente", "cfg-agentes"], ["wz-conectores", "Fontes pelo agente", "cfg-fontes"], ["wz-memoria", "Memória", "cfg-memoria"], 
    ["wz-maquina", "Esta máquina", "cfg-instancia"], ["wz-app", "Instalar como app", "cfg-instancia"], ["wz-plan", "Objetivos e projetos", null], ["wz-pronto", "Pronto", null]];
  function guiada() {
    return '<a class="card card-sm bg-base-100 border border-dashed border-base-300 hover:border-primary cursor-pointer" data-ir="#/wz-inicio"><div class="card-body gap-1"><span class="font-semibold">Configuração guiada</span><span class="text-sm text-muted">refazer qualquer passo do wizard (U9)</span></div></a>';
  }
  function cabVisao(s) { return B.cabecalho("Configurações", "O que está ligado, o que falta e onde mudar."); }

  Proto.tela("cfg-visao", {
    titulo: "Configurações · Visão geral",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Cartões em grade", porque: "Cada seção é um cartão com o estado numa linha: você bate o olho no que está amarelo e clica.", render: function (c) {
        var s = c.estado;
        return cfg(c, "cfg-visao", cabVisao(s) + avisoNovo(c) + '<div class="grid sm:grid-cols-2 xl:grid-cols-3 gap-3">' + mapa(s).map(function (x) {
          return '<a class="card card-sm bg-base-100 border border-base-300 hover:border-primary cursor-pointer" data-ir="#/' + e(x.id) + '"><div class="card-body gap-1"><div class="flex items-center gap-2">' + ponto(x.nivel) +
            '<span class="font-semibold flex-1">' + e(x.t) + "</span>" + extTag(x.ext) + '</div><p class="text-sm text-muted">' + e(x.linha) + "</p></div></a>";
        }).join("") + guiada() + "</div>");
      } },
      b: { nome: "Lista de uma linha por seção", porque: "Lê como um índice: nome, estado e o atalho, sem cartões; cabe tudo numa tela do notebook.", render: function (c) {
        var s = c.estado;
        return cfg(c, "cfg-visao", cabVisao(s) + avisoNovo(c) + cartao('<ul class="flex flex-col">' + mapa(s).map(function (x) {
          return '<li class="border-t border-line-soft first:border-t-0"><a class="flex flex-wrap items-center gap-x-3 gap-y-1 py-2 cursor-pointer hover:bg-base-200 rounded-field px-2" data-ir="#/' + e(x.id) + '">' + ponto(x.nivel) +
            '<span class="font-medium w-48">' + e(x.t) + '</span><span class="text-sm text-muted flex-1 min-w-48">' + e(x.linha) + "</span>" + extTag(x.ext) + '<span class="text-muted">›</span></a></li>';
        }).join("") + "</ul>") + guiada());
      } },
      c: { nome: "O que falta primeiro", porque: "Você abre a Visão geral para saber o que pede atenção: isso vem no topo; o que está em ordem fica abaixo, recolhido em linhas curtas.", render: function (c) {
        var s = c.estado, todos = mapa(s);
        var falta = todos.filter(function (x) { return PESO[x.nivel] < 2; }), ok = todos.filter(function (x) { return PESO[x.nivel] >= 2; }), off = (s.extensoes || []).filter(function (x) { return !x.ligada; });
        var topo = falta.length ? cartao(titulo2("Pede atenção", '<span class="badge badge-warning badge-soft">' + falta.length + "</span>") + '<ul class="flex flex-col gap-2">' + falta.map(function (x) {
          return '<li class="flex flex-wrap items-center gap-3 rounded-box border border-base-300 bg-base-200 p-3">' + ponto(x.nivel) + '<div class="flex-1 min-w-48"><p class="font-semibold">' + e(x.t) + " " + extTag(x.ext) + '</p><p class="text-sm text-muted">' + e(x.linha) + "</p></div>" +
            '<a class="btn btn-sm btn-primary" data-ir="#/' + e(x.id) + '">Resolver</a>' + (x.passo && novo(s) ? '<a class="btn btn-sm btn-ghost" data-ir="#/' + e(x.passo) + '">Pela configuração guiada</a>' : "") + "</li>";
        }).join("") + "</ul>") : '<div role="status" class="alert alert-success alert-soft"><span>✓ Nada pede atenção. Tudo o que está configurado está em ordem.</span></div>';
        var grupos = {}; ok.forEach(function (x) { (grupos[x.g] = grupos[x.g] || []).push(x); });
        var resto = Object.keys(grupos).map(function (g) {
          return '<div class="flex flex-col gap-1">' + rotulo(g) + '<ul class="flex flex-col">' + grupos[g].map(function (x) {
            return '<li><a class="flex items-center gap-2 py-1 cursor-pointer link-hover" data-ir="#/' + e(x.id) + '">' + ponto(x.nivel) + '<span class="font-medium">' + e(x.t) + '</span><span class="text-sm text-muted truncate">· ' + e(x.linha) + "</span></a></li>";
          }).join("") + "</ul></div>";
        }).join("");
        return cfg(c, "cfg-visao", cabVisao(s) + avisoNovo(c) + topo + cartao(titulo2("Em ordem") + '<div class="grid md:grid-cols-2 gap-4">' + resto + "</div>") +
          (off.length ? cartao(titulo2("Extensões desligadas") + '<p class="text-sm text-muted">As seções delas somem daqui até você ligar de novo.</p><div class="flex flex-wrap gap-2">' + off.map(function (x) { return '<span class="badge badge-ghost">' + e(x.nome) + "</span>"; }).join("") + '</div><a class="link text-sm" data-ir="#/ext-instaladas">Abrir Extensões</a>') : "") + guiada());
      } },
      d: { nome: "Tabela com a origem", porque: "Uma tabela com estado e de onde vem cada seção (Core ou extensão), para quando você quer conferir tudo de uma vez.", render: function (c) {
        var s = c.estado;
        return cfg(c, "cfg-visao", cabVisao(s) + avisoNovo(c) + '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Seção</th><th>Estado</th><th class="hidden md:table-cell">Agora</th><th>Vem de</th><th></th></tr></thead><tbody>' +
          mapa(s).map(function (x) {
            return '<tr class="hover:bg-base-200"><td class="font-medium whitespace-nowrap">' + e(x.t) + "</td><td>" + selo(x.nivel) + '</td><td class="hidden md:table-cell text-muted">' + e(x.linha) + "</td><td>" + (x.ext ? extTag(x.ext) : '<span class="badge badge-sm badge-ghost">Core</span>') +
              '</td><td><a class="btn btn-ghost btn-xs" data-ir="#/' + e(x.id) + '">Abrir</a></td></tr>';
          }).join("") + "</tbody></table></div>" + guiada());
      } },
      e: { nome: "Pelo caminho da configuração guiada", porque: "As seções na ordem do wizard, cada passo com o estado e “refazer”: o caminho que você já fez uma vez, agora alcançável a qualquer hora (U9).", render: function (c) {
        var s = c.estado, m = {}; mapa(s).forEach(function (x) { m[x.id] = x; });
        var lista = PASSOS_WZ.map(function (p) {
          var x = p[2] ? m[p[2]] : null, nivel = x ? x.nivel : "ok";
          return '<li class="step ' + (nivel === "ok" || nivel === "info" ? "step-primary" : "") + '" data-content="' + (nivel === "ok" || nivel === "info" ? "✓" : "!") + '"><div class="flex flex-wrap items-center gap-2 text-left w-full py-1"><span class="font-medium flex-1 min-w-40">' + e(p[1]) +
            (x ? '<span class="block text-xs text-muted font-normal">' + e(x.linha) + "</span>" : "") + "</span>" + (x ? '<a class="btn btn-ghost btn-xs" data-ir="#/' + e(x.id) + '">Abrir ' + e(x.t) + "</a>" : "") + '<a class="btn btn-xs" data-ir="#/' + e(p[0]) + '">Refazer</a></div></li>';
        }).join("");
        var fora = mapa(s).filter(function (x) { return !PASSOS_WZ.some(function (p) { return p[2] === x.id; }); });
        return cfg(c, "cfg-visao", cabVisao(s) + avisoNovo(c) + '<div class="grid xl:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] gap-4">' + cartao(titulo2("O caminho da configuração") + '<ul class="steps steps-vertical">' + lista + "</ul>") +
          cartao(titulo2("Fora do caminho") + '<ul class="flex flex-col">' + fora.map(function (x) {
            return '<li><a class="flex items-center gap-2 py-1.5 cursor-pointer link-hover" data-ir="#/' + e(x.id) + '">' + ponto(x.nivel) + '<span class="font-medium flex-1">' + e(x.t) + "</span>" + selo(x.nivel) + "</a></li>";
          }).join("") + "</ul>") + "</div>");
      } }
    }
  });

  // ---------- Saúde ----------
  function consertarCheck(estado, id) {
    var r = R(estado), lista = checagens(estado), x = lista.find(function (y) { return y.id === id; });
    if (!x) return { aviso: "Checagem não encontrada", tipo: "erro" };
    if (rodando(x.job)) return { aviso: "Já está rodando" };
    if (x.base) {
      var i = Number(id.slice(1)), base = estado.saude[i], m = MAPA_SAUDE[base.titulo] || {};
      if (m.fonte) return reconectarFonte(estado, m.fonte);
      base.nivel = "ok"; base.detalhe = "consertado agora";
      return { aviso: x.titulo + ": consertado" };
    }
    var ch = r.checks.find(function (y) { return y.id === id; });
    if (id === "bk") {
      job(x.job, "Backup", ["Pausar escritas por um instante", "Copiar o banco e os originais", "Conferir a cópia", "Guardar na pasta de backups"], {
        notas: { 1: "18 MB" }, fim: function (s) { var c = R(s).checks.find(function (y) { return y.id === "bk"; }); if (c) { c.nivel = "ok"; c.detalhe = "feito agora · 18 MB · o próximo é no domingo"; c.conserto = null; } return "Backup feito"; } });
      return { aviso: "Backup começou · pode sair desta tela" };
    }
    if (id === "mp") {
      job(x.job, "Religar meu-painel", ["Pré-checar contra a 3.0.1", "Religar só esta extensão", "Verificar se respondeu"], {
        fim: function (s) { var c = s.c1.checks.find(function (y) { return y.id === "mp"; }); if (c) { c.nivel = "ok"; c.titulo = "meu-painel (local) religada"; c.detalhe = "pré-checagem ok · em modo dev"; } s.c1.dev.ligada = true; return "meu-painel religada (garantias suspensas enquanto ela estiver ligada)"; } });
      return { aviso: "Tentando religar meu-painel" };
    }
    if (id === "df") {
      ch.nivel = "ok"; ch.titulo = "Diário do forno removida"; ch.detalhe = "removida a seu pedido; nada do Core mudou"; ch.conserto = null;
      estado.atividade.push({ hora: "agora", quem: "você", o_que: "Removeu a extensão Diário do forno", detalhe: "estava desligada pelo kill switch (R15)" });
      return { aviso: "Diário do forno removida" };
    }
    if (ch) { ch.nivel = "ok"; ch.conserto = null; }
    return { aviso: x.titulo + ": consertado" };
  }
  Proto.acao("c1_saude_consertar", function (estado, d) { return consertarCheck(estado, d.id); });
  Proto.acao("c1_saude_seguro", function (estado) {
    var alvo = checagens(estado).filter(function (x) { return x.seguro && x.conserto && x.nivel !== "ok" && !rodando(x.job); });
    if (!alvo.length) return { aviso: "Nada seguro para corrigir agora: o que sobrou pede uma decisão sua" };
    alvo.forEach(function (x) { consertarCheck(estado, x.id); });
    return { aviso: "Corrigindo " + plural(alvo.length, "item seguro", "itens seguros") + ": " + alvo.map(function (x) { return x.titulo; }).join(", ") };
  });
  Proto.acao("c1_saude_checar", function (estado) {
    job("saude-checar", "Checar tudo de novo", ["Instância, banco e disco", "Agentes e Auto-sync", "Backup, relógio e serviço de login", "Checagens das extensões"], {
      ritmo: 500, fim: function (s) { R(s).checado = "agora"; return "Checagens feitas agora"; } });
    return { aviso: "Checando · pode sair desta tela" };
  });
  Proto.acao("c1_saude_suporte", function (estado) {
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Gerou o pacote de suporte", detalhe: "Downloads/brain-suporte.zip · sem segredos, sem textos dos registros" });
    return { aviso: "Pacote de suporte salvo em Downloads (sem segredos nem textos dos registros)" };
  });
  Proto.acao("c1_saude_agente", function (estado, d) {
    var x = checagens(estado).find(function (y) { return y.id === d.id; });
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Pediu ao agente para corrigir", detalhe: x ? x.titulo : d.id });
    return { aviso: "Pedido enviado ao agente; a resposta chega na Revisão" };
  });

  Proto.tela("cfg-saude", {
    titulo: "Configurações · Saúde",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Lista única por gravidade", porque: "Erros, depois avisos, depois o que está em ordem: uma lista só, lida de cima para baixo.", render: function (c) {
        var s = c.estado, l = checagens(s).sort(function (a, b) { return PESO[a.nivel] - PESO[b.nivel]; });
        return cfg(c, "cfg-saude", cabSaude(s) + bannerDev(s) + cartao('<ul class="flex flex-col">' + l.map(linhaCheck).join("") + "</ul>"));
      } },
      b: { nome: "Agrupada: Core, extensões, instaladas", porque: "Separa o que é do Brain do que vem de uma extensão; quando algo quebra, você sabe de quem é.", render: function (c) {
        var s = c.estado, l = checagens(s);
        return cfg(c, "cfg-saude", cabSaude(s) + bannerDev(s) + GRUPOS.map(function (g) {
          var d = l.filter(function (x) { return x.grupo === g[0]; }); if (!d.length) return "";
          return cartao(rotulo(g[1]) + '<ul class="flex flex-col">' + d.map(linhaCheck).join("") + "</ul>" + (g[0] === "extensoes" ? '<p class="text-xs text-muted">' + e(NOTA_EXT) + "</p>" : ""));
        }).join(""));
      } },
      c: { nome: "Tabela", porque: "Nível, causa, quando foi checado e o conserto em colunas: compacta, boa para conferir tudo de uma vez.", render: function (c) {
        var s = c.estado, l = checagens(s), jobs = l.map(function (x) { return jobHtml(x.job, '<button class="btn btn-sm" data-acao="c1_saude_consertar" data-id="' + e(x.id) + '">Tentar de novo</button>'); }).join("");
        return cfg(c, "cfg-saude", cabSaude(s) + bannerDev(s) + jobs + '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Checagem</th><th>Nível</th><th>Causa</th><th class="hidden md:table-cell">Checado</th><th>Conserto</th></tr></thead><tbody>' +
          l.map(function (x) {
            return '<tr><td class="font-medium">' + e(x.titulo) + (x.ext ? '<div class="mt-1">' + extTag(x.ext) + "</div>" : "") + "</td><td>" + selo(x.nivel) + '</td><td class="text-muted min-w-48">' + e(x.detalhe) + '</td><td class="hidden md:table-cell text-xs text-muted whitespace-nowrap">' + e(x.quando) +
              '</td><td><div class="flex flex-wrap gap-1">' + botoesCheck(x, true) + "</div></td></tr>";
          }).join("") + "</tbody></table></div>" + '<p class="text-xs text-muted">' + e(NOTA_EXT) + "</p>");
      } },
      d: { nome: "Problemas em cartões, o resto recolhido", porque: "Você chega aqui pelo aviso do menu: o que pede conserto aparece grande, com o botão; o que está em ordem cabe numa linha que abre.", render: function (c) {
        var s = c.estado, l = checagens(s), p = l.filter(function (x) { return PESO[x.nivel] < 2 || rodando(x.job) || JOBS[x.job]; }), ok = l.filter(function (x) { return p.indexOf(x) < 0; });
        var cards = p.length ? '<div class="grid md:grid-cols-2 gap-3">' + p.sort(function (a, b) { return PESO[a.nivel] - PESO[b.nivel]; }).map(function (x) {
          return '<article class="card card-sm bg-base-100 border ' + (x.nivel === "erro" ? "border-error/50" : x.nivel === "aviso" ? "border-warning/60" : "border-base-300") + '"><div class="card-body gap-2"><div class="flex items-center gap-2">' + ponto(x.nivel) + '<h2 class="font-semibold flex-1">' + e(x.titulo) + "</h2>" + selo(x.nivel) + "</div>" +
            (x.ext ? "<div>" + extTag(x.ext) + "</div>" : "") + "<p>" + e(x.detalhe) + '</p><p class="text-xs text-muted">checado ' + e(x.quando) + '</p><div class="flex flex-wrap gap-2">' + botoesCheck(x) + "</div>" +
            jobHtml(x.job, '<button class="btn btn-sm" data-acao="c1_saude_consertar" data-id="' + e(x.id) + '">Tentar de novo</button>') + "</div></article>";
        }).join("") + "</div>" : '<div role="status" class="alert alert-success alert-soft"><span>✓ Nenhuma checagem pede conserto.</span></div>';
        var resto = '<details class="collapse collapse-arrow bg-base-100 border border-base-300"' + (p.length ? "" : " open") + '><summary class="collapse-title font-medium">' + plural(ok.length, "checagem em ordem", "checagens em ordem") + '</summary><div class="collapse-content"><ul class="flex flex-col">' +
          ok.map(function (x) { return '<li class="flex flex-wrap items-center gap-2 py-1.5 border-t border-line-soft first:border-t-0">' + ponto(x.nivel) + '<span class="font-medium">' + e(x.titulo) + '</span><span class="text-sm text-muted flex-1 min-w-40">' + e(x.detalhe) + "</span>" + extTag(x.ext) + (x.ir ? '<a class="btn btn-ghost btn-xs" data-ir="' + e(x.ir) + '">' + e(x.irRotulo) + "</a>" : "") + "</li>"; }).join("") + "</ul></div></details>";
        return cfg(c, "cfg-saude", cabSaude(s) + bannerDev(s) + cards + resto + '<p class="text-xs text-muted">' + e(NOTA_EXT) + "</p>");
      } },
      e: { nome: "Lista e detalhe", porque: "À esquerda as checagens; à direita a escolhida, com a causa inteira, o que o conserto faz e o histórico, para quando você quer entender antes de clicar.", render: function (c) {
        var s = c.estado, l = checagens(s).sort(function (a, b) { return PESO[a.nivel] - PESO[b.nivel]; }), sel = l.find(function (x) { return x.id === c.query.linha; }) || l[0];
        var lista = '<ul class="menu w-full bg-base-100 border border-base-300 rounded-box">' + l.map(function (x) {
          return '<li><a class="' + (sel && x.id === sel.id ? "menu-active" : "") + '" data-ir="#/cfg-saude?linha=' + e(x.id) + '">' + ponto(x.nivel) + '<span class="flex-1">' + e(x.titulo) + "</span></a></li>";
        }).join("") + "</ul>";
        var det = sel ? cartao('<div class="flex items-center gap-2">' + ponto(sel.nivel) + '<h2 class="text-lg font-semibold flex-1">' + e(sel.titulo) + "</h2>" + selo(sel.nivel) + "</div>" + (sel.ext ? "<div>" + extTag(sel.ext) + "</div>" : "") +
          rotulo("Causa") + "<p>" + e(sel.detalhe) + "</p>" + rotulo("Quando") + '<p class="text-sm">checado ' + e(sel.quando) + "</p>" +
          (sel.conserto && sel.nivel !== "ok" ? rotulo("O que o conserto faz") + '<p class="text-sm">' + e(sel.seguro ? "Reparo seguro: não apaga nada e pode rodar sozinho em “Corrigir tudo o que é seguro”." : "Pede você: muda algo que só você decide.") + "</p>" : "") +
          '<div class="flex flex-wrap gap-2">' + botoesCheck(sel) + "</div>" + jobHtml(sel.job, '<button class="btn btn-sm" data-acao="c1_saude_consertar" data-id="' + e(sel.id) + '">Tentar de novo</button>') +
          (sel.grupo === "extensoes" ? '<p class="text-xs text-muted">' + e(NOTA_EXT) + "</p>" : "")) : "";
        return cfg(c, "cfg-saude", cabSaude(s) + bannerDev(s) + '<div class="grid md:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)] gap-4 items-start">' + lista + det + "</div>");
      } }
    }
  });

  // ---------- Fontes: a reconexão é usada também pela Saúde (um fato só) ----------
  function reconectarFonte(estado, id) {
    var f = (R(estado).fontes || []).find(function (x) { return x.id === id; }); if (!f) return { aviso: "Fonte não encontrada", tipo: "erro" };
    if (rodando("fonte-" + id)) return { aviso: "Já está rodando" };
    job("fonte-" + id, "Reconectar " + f.tipo + " " + f.alvo, ["Pedir ao agente para checar o conector", "Ler de novo com a janela de " + f.janela, "Guardar o que veio"], {
      notas: { 0: "o conector respondeu", 1: "3 itens novos" },
      fim: function (s) {
        var g = (R(s).fontes || []).find(function (x) { return x.id === id; }); if (g) { g.falhas = 0; g.erro = ""; g.ultima = "agora"; g.lidos = 3; }
        if (!novo(s)) (s.saude || []).forEach(function (x) { var m = MAPA_SAUDE[x.titulo]; if (m && m.fonte === id) { x.nivel = "ok"; x.detalhe = "reconectada agora · leu 3 mensagens"; delete x.conserto; } });
        return "Fonte " + (g ? g.alvo : id) + " lida de novo";
      } });
    return { aviso: "Reconectando " + f.alvo + " · pode sair desta tela" };
  }
  // ---------- Perfil (C-10) e Áreas (O-01) ----------
  // "Palavras da sua rotina": o vocabulário da casa (termo → o que quer dizer aqui), que o agente usa para entender
  // reuniões e mensagens. É a leitura deste protótipo para "routine words"; o desenho não tinha esse bloco.
  function cabPerfil() { return B.cabecalho("Perfil", "Quem é você no trabalho. O agente lê isto para entender você; ele propõe mudanças e você aplica (C-10)."); }
  function formVoce(r) {
    var p = r.perfil;
    function campo(nome, rot, val, tipo, ph) { return '<label class="flex flex-col gap-1"><span class="text-sm font-medium">' + e(rot) + '</span><input class="input w-full" name="' + nome + '" type="' + (tipo || "text") + '" value="' + e(val) + '" placeholder="' + e(ph || "") + '"></label>'; }
    return '<form class="flex flex-col gap-3" data-acao="c1_perfil_salvar"' + CMD_ENTER + '><div class="grid sm:grid-cols-2 gap-3">' +
      campo("nome", "Nome", p.nome, "text", "Seu nome") + campo("chamar", "Como chamar", p.chamar, "text", "Como o agente fala com você") + campo("papel", "Papel", p.papel, "text", "Ex.: Sócio-padeiro") + campo("email", "E-mail", p.email, "email", "voce@example.com") + "</div>" +
      '<label class="flex flex-col gap-1"><span class="text-sm font-medium">Sobre você</span><textarea class="textarea w-full h-28" name="sobre" placeholder="O que você faz, do que cuida, com quem decide.">' + e(p.sobre) + "</textarea></label>" +
      '<div class="flex flex-wrap items-center gap-2"><button class="btn btn-primary btn-sm">Salvar ' + B.kbd("⌘↵") + "</button>" + (p.salvo ? '<span class="text-xs text-muted">salvo ' + e(p.salvo) + "</span>" : "") + "</div></form>" +
      '<form class="flex flex-wrap items-end gap-2 border-t border-line-soft pt-3" data-acao="c1_perfil_propor"><label class="flex flex-col gap-1 flex-1 min-w-48"><span class="text-sm">Propor a partir de um arquivo (CV, descrição de cargo)</span><input type="file" name="arquivo" class="file-input file-input-sm w-full"></label><button class="btn btn-sm"' + (rodando("perfil-propor") ? " disabled" : "") + ">Pedir a proposta ao agente</button></form>" +
      jobHtml("perfil-propor") + proposta(r);
  }
  function proposta(r) {
    var x = r.proposta; if (!x) return "";
    return '<article class="rounded-box border border-primary/40 bg-base-200 p-3 flex flex-col gap-2"><p class="font-semibold">O agente propõe, a partir de ' + e(x.arquivo) + " " + B.prov("doc") + "</p>" +
      '<p class="text-sm"><span class="text-muted">Papel:</span> <del class="text-muted">' + e(r.perfil.papel) + "</del> → " + e(x.papel) + "</p>" +
      '<p class="text-sm"><span class="text-muted">Sobre você ganha:</span> ' + e(x.acrescimo) + "</p>" +
      '<div class="flex gap-2"><button class="btn btn-primary btn-sm" data-acao="c1_perfil_aplicar">Aplicar</button><button class="btn btn-ghost btn-sm" data-acao="c1_perfil_descartar">Descartar</button></div></article>';
  }
  function palavras(r) {
    return '<p class="text-sm text-muted">O vocabulário da casa: o agente usa para entender reuniões e mensagens.</p>' +
      (r.palavras.length ? '<ul class="flex flex-col">' + r.palavras.map(function (p, i) {
        return '<li class="flex items-start gap-2 py-1.5 border-t border-line-soft first:border-t-0"><span class="badge badge-ghost shrink-0">' + e(p.termo) + '</span><span class="text-sm flex-1">' + e(p.significado) + '</span><button class="btn btn-ghost btn-xs" data-acao="c1_palavra_del" data-i="' + i + '" aria-label="Tirar ' + e(p.termo) + '">✕</button></li>';
      }).join("") + "</ul>" : semFonte("Nenhuma palavra ainda. Ex.: “fornada” = o lote de pães da manhã.")) +
      '<form class="grid sm:grid-cols-[minmax(0,1fr)_minmax(0,2fr)_auto] gap-2" data-acao="c1_palavra_add"><input class="input input-sm w-full" name="termo" placeholder="Palavra" aria-label="Palavra"><input class="input input-sm w-full" name="significado" placeholder="O que quer dizer aqui" aria-label="Significado"><button class="btn btn-sm">Acrescentar</button></form>';
  }
  function areasEditor(s) {
    var a = areasDe(s).slice().sort(function (x, y) { return x.numero - y.numero; });
    var proc = B.ligada("processes"), opp = B.ligada("opportunities");
    return '<p class="text-sm text-muted">Este é o único lugar onde as áreas se editam (O-01). O número é a tecla da área no Portfólio.</p>' +
      (a.length ? '<ul class="flex flex-col">' + a.map(function (x, i) {
        var np = (s.processos || []).filter(function (p) { return p.area === x.id; }).length, no = (s.oportunidades || []).filter(function (o) { return o.area === x.id; }).length;
        var uso = [proc ? plural(np, "processo", "processos") : "", opp ? plural(no, "oportunidade", "oportunidades") : ""].filter(Boolean).join(" · ");
        return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft first:border-t-0"><kbd class="kbd kbd-sm">' + x.numero + "</kbd>" +
          '<form class="flex gap-1 flex-1 min-w-40" data-acao="c1_area_renomear" data-id="' + e(x.id) + '"><input class="input input-sm input-ghost w-full font-medium" name="nome" value="' + e(x.nome) + '" aria-label="Nome da área ' + x.numero + '"></form>' +
          (uso ? '<a class="text-xs text-muted link-hover cursor-pointer" data-ir="#/portfolio">' + e(uso) + "</a>" : "") +
          '<div class="join"><button class="btn btn-xs join-item" data-acao="c1_area_mover" data-id="' + e(x.id) + '" data-dir="-1"' + (i === 0 ? " disabled" : "") + ' aria-label="Subir">↑</button><button class="btn btn-xs join-item" data-acao="c1_area_mover" data-id="' + e(x.id) + '" data-dir="1"' + (i === a.length - 1 ? " disabled" : "") + ' aria-label="Descer">↓</button></div>' +
          '<button class="btn btn-ghost btn-xs" data-acao="c1_area_del" data-id="' + e(x.id) + '">Remover</button></li>';
      }).join("") + "</ul>" : semFonte("Nenhuma área ainda. Áreas agrupam processos e oportunidades (Produção, Atendimento…).")) +
      '<form class="flex gap-2" data-acao="c1_area_add"><input class="input input-sm flex-1" name="nome" placeholder="Nova área" aria-label="Nova área"><button class="btn btn-sm">Acrescentar</button></form>';
  }
  function comoAgenteVe(s) {
    var r = R(s), p = r.perfil, a = areasDe(s).slice().sort(function (x, y) { return x.numero - y.numero; });
    if (!p.nome) return semFonte("Ainda vazio: preencha ao lado e o agente passa a saber quem é você.");
    return '<div class="rounded-box bg-base-200 p-3 text-sm flex flex-col gap-2 font-mono"><p>' + e(p.nome) + " (" + e(p.chamar) + ") · " + e(p.papel) + "</p><p>" + e(p.sobre) + "</p>" +
      (r.palavras.length ? "<p>Vocabulário: " + r.palavras.map(function (w) { return e(w.termo) + " = " + e(w.significado); }).join("; ") + "</p>" : "") +
      (a.length ? "<p>Áreas: " + a.map(function (x) { return x.numero + " " + e(x.nome); }).join(", ") + "</p>" : "") + "</div>" +
      '<p class="text-xs text-muted">É isto que o agente recebe no começo de cada conversa. O e-mail não vai.</p>';
  }

  function rP(estado) { return R(estado); }
  Proto.acao("c1_perfil_salvar", function (estado, d) {
    var p = rP(estado).perfil;
    if (!d.nome || !d.nome.trim()) return { aviso: "Diga pelo menos o seu nome", tipo: "erro" };
    if (d.email && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(d.email)) return { aviso: "Esse e-mail não parece certo", tipo: "erro" };
    ["nome", "chamar", "papel", "email", "sobre"].forEach(function (k) { p[k] = String(d[k] || "").trim(); });
    if (!p.chamar) p.chamar = p.nome.split(" ")[0];
    p.salvo = "agora";
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Salvou o perfil", detalhe: p.nome + " · " + p.papel });
    return { aviso: "Perfil salvo" };
  });
  Proto.acao("c1_perfil_propor", function (estado, d) {
    if (!d.arquivo || !d.arquivo.nome) return { aviso: "Escolha um arquivo (CV ou descrição de cargo)", tipo: "erro" };
    var nome = d.arquivo.nome;
    job("perfil-propor", "Proposta de perfil a partir de " + nome, ["Guardar o arquivo como original", "O agente lê e compara com o seu perfil", "Proposta pronta para você"], {
      fim: function (s) { R(s).proposta = { arquivo: nome, papel: "Sócio-padeiro e responsável pela expansão", acrescimo: "Respondo pela abertura do segundo ponto e pelos contratos com produtores locais." }; return "O agente propôs uma mudança no perfil"; } });
    return { aviso: "Arquivo enviado ao agente · pode sair desta tela" };
  });
  Proto.acao("c1_perfil_aplicar", function (estado) {
    var r = rP(estado), x = r.proposta; if (!x) return {};
    r.perfil.papel = x.papel; r.perfil.sobre = (r.perfil.sobre ? r.perfil.sobre + " " : "") + x.acrescimo; r.perfil.salvo = "agora"; r.proposta = null;
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Aplicou a proposta de perfil", detalhe: "a partir de " + x.arquivo });
    return { aviso: "Proposta aplicada ao perfil" };
  });
  Proto.acao("c1_perfil_descartar", function (estado) { rP(estado).proposta = null; return { aviso: "Proposta descartada" }; });
  Proto.acao("c1_palavra_add", function (estado, d) {
    var r = rP(estado), t = String(d.termo || "").trim(), sg = String(d.significado || "").trim();
    if (!t || !sg) return { aviso: "Escreva a palavra e o que ela quer dizer", tipo: "erro" };
    if (r.palavras.some(function (p) { return p.termo.toLowerCase() === t.toLowerCase(); })) return { aviso: "“" + t + "” já está na lista", tipo: "erro" };
    r.palavras.push({ termo: t, significado: sg });
    return { aviso: "“" + t + "” acrescentada" };
  });
  Proto.acao("c1_palavra_del", function (estado, d) { var r = rP(estado), p = r.palavras.splice(Number(d.i), 1)[0]; return { aviso: p ? "“" + p.termo + "” tirada" : "" }; });
  function areasRef(estado) { if (novo(estado)) return estado.c1_novo.areas; estado.areas = estado.areas || []; return estado.areas; }
  function renumerar(lista) { lista.sort(function (x, y) { return x.numero - y.numero; }).forEach(function (x, i) { x.numero = i + 1; }); }
  Proto.acao("c1_area_add", function (estado, d) {
    var l = areasRef(estado), nome = String(d.nome || "").trim();
    if (!nome) return { aviso: "Dê um nome à área", tipo: "erro" };
    if (l.length >= 9) return { aviso: "No máximo 9 áreas: uma por tecla de número", tipo: "erro" };
    if (l.some(function (x) { return x.nome.toLowerCase() === nome.toLowerCase(); })) return { aviso: "Já existe uma área “" + nome + "”", tipo: "erro" };
    var id = nome.toLowerCase().normalize("NFD").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "area";
    while (l.some(function (x) { return x.id === id; })) id += "-2";
    l.push({ id: id, nome: nome, numero: l.length + 1 });
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Criou a área " + nome, detalhe: "tecla " + l.length + " no Portfólio" });
    return { aviso: "Área " + nome + " criada (tecla " + l.length + ")" };
  });
  Proto.acao("c1_area_renomear", function (estado, d) {
    var l = areasRef(estado), x = l.find(function (y) { return y.id === d.id; }), nome = String(d.nome || "").trim();
    if (!x) return {}; if (!nome) return { aviso: "A área precisa de um nome", tipo: "erro" };
    if (l.some(function (y) { return y !== x && y.nome.toLowerCase() === nome.toLowerCase(); })) return { aviso: "Já existe uma área “" + nome + "”", tipo: "erro" };
    var antes = x.nome; x.nome = nome; return { aviso: antes === nome ? "Nada mudou" : "“" + antes + "” agora é “" + nome + "”" };
  });
  Proto.acao("c1_area_mover", function (estado, d) {
    var l = areasRef(estado); renumerar(l);
    var x = l.find(function (y) { return y.id === d.id; }); if (!x) return {};
    var alvo = x.numero + Number(d.dir), y = l.find(function (z) { return z.numero === alvo; }); if (!y) return {};
    y.numero = x.numero; x.numero = alvo;
    return { aviso: x.nome + " agora é a tecla " + x.numero };
  });
  Proto.acao("c1_area_del", function (estado, d) {
    var l = areasRef(estado), i = l.findIndex(function (y) { return y.id === d.id; }); if (i < 0) return {};
    var x = l[i], np = (estado.processos || []).filter(function (p) { return p.area === x.id; }).length, no = (estado.oportunidades || []).filter(function (o) { return o.area === x.id; }).length;
    if (!novo(estado) && (np || no)) return { aviso: x.nome + " ainda tem " + [np ? plural(np, "processo", "processos") : "", no ? plural(no, "oportunidade", "oportunidades") : ""].filter(Boolean).join(" e ") + ". Mova para outra área antes de remover.", tipo: "erro" };
    l.splice(i, 1); renumerar(l);
    return { aviso: "Área " + x.nome + " removida; as teclas foram renumeradas" };
  });

  Proto.tela("cfg-perfil", {
    titulo: "Configurações · Perfil",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Uma página, três blocos", porque: "Você, palavras e áreas um embaixo do outro: tudo à vista, nada escondido em aba.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-perfil", cabPerfil() + avisoNovo(c, "wz-sobre") + cartao(titulo2("Você") + formVoce(r)) + cartao(titulo2("Palavras da sua rotina") + palavras(r)) + cartao(titulo2("Áreas") + areasEditor(s)));
      } },
      b: { nome: "Abas: Você, Palavras, Áreas", porque: "São três coisas diferentes que você mexe em dias diferentes; cada aba fica curta e o Portfólio abre direto em Áreas.", render: function (c) {
        var s = c.estado, r = R(s), aba = ["voce", "palavras", "areas"].indexOf(c.query.aba) >= 0 ? c.query.aba : "voce";
        var abas = [["voce", "Você"], ["palavras", "Palavras (" + r.palavras.length + ")"], ["areas", "Áreas (" + areasDe(s).length + ")"]];
        var corpo = aba === "voce" ? formVoce(r) : aba === "palavras" ? palavras(r) : areasEditor(s);
        return cfg(c, "cfg-perfil", cabPerfil() + avisoNovo(c, "wz-sobre") + '<div role="tablist" class="tabs tabs-box w-max">' + abas.map(function (x) {
          return '<a role="tab" class="tab' + (x[0] === aba ? " tab-active" : "") + '" data-ir="#/cfg-perfil?aba=' + x[0] + '">' + e(x[1]) + "</a>";
        }).join("") + "</div>" + cartao(corpo));
      } },
      c: { nome: "Duas colunas: você à esquerda, áreas à direita", porque: "O texto sobre você ganha a largura; as áreas ficam ao lado, sempre à vista, como uma lista de teclas.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-perfil", cabPerfil() + avisoNovo(c, "wz-sobre") + '<div class="grid xl:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4">' +
          cartao(titulo2("Você") + formVoce(r)) + cartao(titulo2("Palavras da sua rotina") + palavras(r)) + "</div>" + cartao(titulo2("Áreas", '<a class="link text-sm" data-ir="#/portfolio">Portfólio</a>') + areasEditor(s), "xl:sticky xl:top-4") + "</div>");
      } },
      d: { nome: "Com a prévia do que o agente lê", porque: "Ao lado do formulário, o texto exato que o agente recebe: você vê na hora se o perfil diz o que você quer.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-perfil", cabPerfil() + avisoNovo(c, "wz-sobre") + '<div class="grid xl:grid-cols-2 gap-4 items-start"><div class="flex flex-col gap-4">' + cartao(titulo2("Você") + formVoce(r)) + cartao(titulo2("Palavras da sua rotina") + palavras(r)) + "</div>" +
          cartao(titulo2("Como o agente vê você") + comoAgenteVe(s), "xl:sticky xl:top-4") + "</div>" + cartao(titulo2("Áreas") + areasEditor(s)));
      } }
    }
  });

  // ---------- Rotina e Auto-sync (B-14, D-09, D-10, F-08, G-05, G-06) ----------
  var PODE = ["Ler só as fontes listadas em Fontes, cada uma na janela dela", "Guardar originais e criar propostas e perguntas (ASK) para a Revisão",
    "Fechar sozinho só o que tem sinal forte e pode ser desfeito (D-01), sempre com Desfazer", "Sincronizar a memória, fazer o backup, escrever o brief e checar atualização",
    "Tirar da agenda os blocos de foco futuros de tarefas fechadas, só os com a marca do Brain, com Desfazer (P-11)"];
  var NUNCA = ["Aprovar qualquer coisa ou responder uma pergunta (D-09)", "Pôr ou mudar blocos na sua agenda, enviar mensagem ou publicar (D-10)",
    "Adicionar ou mudar fontes e repositórios", "Usar terminal ou editar arquivos (F-08)", "Instalar algo: o passo de serviços só repara"];
  function regras(grande) {
    function lista(t, itens, cl, ic) { return '<div class="flex flex-col gap-2">' + rotulo(t) + '<ul class="flex flex-col gap-1.5">' + itens.map(function (x) { return '<li class="flex gap-2 ' + (grande ? "" : "text-sm") + '"><span class="' + cl + '">' + ic + "</span><span>" + e(x) + "</span></li>"; }).join("") + "</ul></div>"; }
    return '<div class="grid md:grid-cols-2 gap-4">' + lista("O Auto-sync pode", PODE, "text-success", "✓") + lista("O Auto-sync nunca", NUNCA, "text-error", "✕") + "</div>" +
      '<p class="text-xs text-muted">Regras fixas, não são chaves. A presença vem do token: o do Auto-sync é “sem ninguém”. Um passo recusado vira pergunta para depois.</p>';
  }
  function turnosHtml(r) {
    return (r.turnos.length ? '<ul class="flex flex-col">' + r.turnos.map(function (t) {
      return '<li class="flex items-center gap-2 py-1.5 border-t border-line-soft first:border-t-0"><span class="w-24 text-sm">' + e(t.dias) + '</span><span class="font-mono text-sm flex-1">' + e(t.inicio) + "–" + e(t.fim) + (t.fim < t.inicio ? ' <span class="text-xs text-muted">(termina no dia seguinte)</span>' : "") + "</span>" +
        '<button class="btn btn-ghost btn-xs" data-acao="c1_turno_del" data-id="' + e(t.id) + '" aria-label="Tirar o turno">✕</button></li>';
    }).join("") + "</ul>" : semFonte("Nenhum turno. Diga quando você trabalha; pode haver vários por dia.")) +
      '<form class="flex flex-wrap items-end gap-2" data-acao="c1_turno_add"><select class="select select-sm w-32" name="dias" aria-label="Dias">' + ["seg a sex", "seg a sáb", "todos os dias", "sáb", "dom", "seg", "ter", "qua", "qui", "sex"].map(function (d) { return "<option>" + e(d) + "</option>"; }).join("") + "</select>" +
      '<input type="time" class="input input-sm w-28" name="inicio" value="08:00" aria-label="Começa"><input type="time" class="input input-sm w-28" name="fim" value="12:00" aria-label="Termina"><button class="btn btn-sm">Acrescentar turno</button></form>' +
      '<p class="text-xs text-muted">Fuso: o desta máquina, sempre (B-14). Os turnos alimentam o Foco e o “Hoje”.</p>';
  }
  function primeiroTurno(r) { var t = r.turnos.map(function (x) { return x.inicio; }).sort()[0]; if (!t) return null; var h = Number(t.slice(0, 2)), m = Number(t.slice(3)) - 20; if (m < 0) { m += 60; h = (h + 23) % 24; } return String(h).padStart(2, "0") + ":" + String(m).padStart(2, "0"); }
  function autosyncHtml(r) {
    var a = r.autosync, sug = primeiroTurno(r);
    return '<div class="flex flex-wrap gap-4">' + chave("Auto-sync ligado", a.ligado, "c1_autosync_ligar") + chave("Recupera uma vez se a máquina dormiu", a.recuperar, "c1_autosync_recuperar") + "</div>" +
      '<div class="flex flex-wrap items-center gap-2">' + rotulo("Horários") + (a.horarios.length ? a.horarios.map(function (h) {
        return '<span class="badge badge-lg gap-1 font-mono">' + e(h) + '<button class="cursor-pointer" data-acao="c1_horario_del" data-h="' + e(h) + '" aria-label="Tirar ' + e(h) + '">✕</button></span>';
      }).join("") : '<span class="text-sm text-muted">nenhum</span>') + "</div>" +
      '<form class="flex flex-wrap items-end gap-2" data-acao="c1_horario_add"><input type="time" class="input input-sm w-28" name="h" value="' + e(sug || "07:40") + '" aria-label="Novo horário"><button class="btn btn-sm">Acrescentar horário</button>' +
      (sug && a.horarios.indexOf(sug) < 0 ? '<button type="button" class="btn btn-ghost btn-sm" data-acao="c1_horario_add" data-h="' + e(sug) + '">Antes do primeiro turno (' + e(sug) + ")</button>" : "") + "</form>" +
      '<p class="text-sm text-muted">' + (a.ligado && a.horarios.length ? "Próxima rodada: amanhã " + e(a.horarios.slice().sort()[0]) + "." : a.ligado ? "Sem horário: só roda quando você clicar em Sincronizar agora." : "Desligado: nada roda sozinho; Sincronizar agora continua funcionando.") + "</p>";
  }
  var DONO_PASSO = { "git_repos": "git_repos", "opportunities": "google → opportunities → opportunity_drive", "focus": "focus", "hindsight": "hindsight" };
  function passosRodada(s) {
    var r = R(s); if (!r.rodada) return [];
    var temAgente = r.agentes.some(function (a) { return a.estado === "conectado"; });
    return r.rodada.passos.map(function (p) {
      var x = Object.assign({}, p);
      x.dono = p.ext ? (p.dono || DONO_PASSO[p.ext] || p.ext) : "Core";
      if (p.ext && !B.ligada(p.ext)) { x.estado = "pulado"; x.nota = "extensão " + p.ext + " desligada"; }
      if (p.n === "3" && !temAgente) { x.estado = "aviso"; x.nota = "agente indisponível: rodou o que não usa LLM (G-06)"; }
      return x;
    });
  }
  var EST_PASSO = { ok: ["✓", "step-success", "ok"], pergunta: ["?", "step-info", "pergunta para você"], espera: ["…", "", "espera o dia"], pulado: ["–", "", "pulado"], aviso: ["!", "step-warning", "aviso"], erro: ["✕", "step-error", "erro"] };
  function botaoSync() { return '<button class="btn btn-primary btn-sm" data-acao="c1_sync_agora"' + (rodando("autosync") ? " disabled" : "") + ">Sincronizar agora</button>"; }
  function rodadaHtml(s, tabela) {
    var r = R(s), l = passosRodada(s);
    if (!l.length) return jobHtml("autosync") + semFonte("O Auto-sync ainda não rodou. Conecte um agente, diga seus turnos e clique em Sincronizar agora.");
    var cab = '<p class="text-sm text-muted">Última rodada: ' + e(r.rodada.quando) + " · " + e(r.rodada.duracao) + ". Cada passo é isolado: uma falha fica registrada e a rodada continua.</p>";
    if (tabela) return jobHtml("autosync") + cab + '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>#</th><th>Passo</th><th>Dono</th><th>Estado</th><th>Resultado</th></tr></thead><tbody>' + l.map(function (p) {
      return "<tr><td>" + e(p.n) + '</td><td class="font-medium">' + e(p.nome) + "</td><td>" + (p.dono === "Core" ? '<span class="badge badge-sm badge-ghost">Core</span>' : extTag(p.dono)) + "</td><td>" + e(EST_PASSO[p.estado][2]) + '</td><td class="text-muted">' + e(p.nota) + "</td></tr>";
    }).join("") + "</tbody></table></div>";
    return jobHtml("autosync") + cab + '<ul class="steps steps-vertical text-sm">' + l.map(function (p) {
      var st = EST_PASSO[p.estado];
      return '<li class="step ' + st[1] + '" data-content="' + st[0] + '"><div class="flex flex-wrap items-center gap-2 text-left w-full"><span class="font-medium">' + e(p.n) + " " + e(p.nome) + "</span>" +
        (p.dono === "Core" ? '<span class="badge badge-sm badge-ghost">Core</span>' : extTag(p.dono)) + '<span class="text-xs text-muted flex-1">' + e(p.nota) + "</span>" + (p.estado === "pergunta" ? '<a class="link text-xs" data-ir="#/revisao">Revisão</a>' : "") + "</div></li>";
    }).join("") + "</ul>";
  }
  function linhaDoDia(r) {
    var grupos = {}; r.turnos.forEach(function (t) { (grupos[t.dias] = grupos[t.dias] || []).push(t); });
    function min(h) { return Number(h.slice(0, 2)) * 60 + Number(h.slice(3)); }
    function seg(a, b, cl, tit) { return '<span class="absolute inset-y-0 rounded-field ' + cl + '" style="left:' + (a / 14.4).toFixed(2) + "%;width:" + Math.max((b - a) / 14.4, 0.6).toFixed(2) + '%" title="' + e(tit) + '"></span>'; }
    var marcas = r.autosync.ligado ? r.autosync.horarios.map(function (h) { return seg(min(h), min(h) + 8, "bg-primary", "Auto-sync " + h); }).join("") : "";
    var linhas = Object.keys(grupos).map(function (d) {
      var segs = grupos[d].map(function (t) { var a = min(t.inicio), b = min(t.fim); return b > a ? seg(a, b, "bg-success/40", t.inicio + "–" + t.fim) : seg(a, 1440, "bg-success/40", t.inicio + "–24:00") + seg(0, b, "bg-success/40", "00:00–" + t.fim); }).join("");
      return '<div class="flex items-center gap-3"><span class="w-24 text-sm shrink-0">' + e(d) + '</span><div class="relative h-6 flex-1 rounded-field bg-base-200">' + segs + marcas + "</div></div>";
    }).join("");
    return (linhas || semFonte("Sem turnos ainda.")) + '<div class="flex items-center gap-3"><span class="w-24 shrink-0"></span><div class="flex-1 flex justify-between text-2xs text-muted"><span>0h</span><span>6h</span><span>12h</span><span>18h</span><span>24h</span></div></div>' +
      '<div class="flex flex-wrap gap-4 text-xs text-muted"><span class="flex items-center gap-1"><span class="inline-block w-3 h-3 rounded-field bg-success/40"></span>turno</span><span class="flex items-center gap-1"><span class="inline-block w-3 h-3 rounded-field bg-primary"></span>Auto-sync</span></div>';
  }
  function cabRotina() { return B.cabecalho("Rotina e Auto-sync", "Seus turnos e os horários do Auto-sync, a rotina que roda sem ninguém olhando.", botaoSync()); }

  Proto.acao("c1_turno_add", function (estado, d) {
    var r = R(estado); if (!d.inicio || !d.fim) return { aviso: "Diga quando o turno começa e termina", tipo: "erro" };
    if (d.inicio === d.fim) return { aviso: "O turno precisa terminar em outro horário", tipo: "erro" };
    if (r.turnos.some(function (t) { return t.dias === d.dias && t.inicio === d.inicio; })) return { aviso: "Já existe um turno " + d.dias + " às " + d.inicio, tipo: "erro" };
    r.turnos.push({ id: "t" + Date.now(), dias: d.dias, inicio: d.inicio, fim: d.fim });
    r.turnos.sort(function (a, b) { return a.inicio < b.inicio ? -1 : 1; });
    return { aviso: "Turno " + d.dias + " " + d.inicio + "–" + d.fim + " acrescentado" + (d.fim < d.inicio ? " (termina no dia seguinte)" : "") };
  });
  Proto.acao("c1_turno_del", function (estado, d) { var r = R(estado), i = r.turnos.findIndex(function (t) { return t.id === d.id; }); if (i >= 0) r.turnos.splice(i, 1); return { aviso: "Turno tirado" }; });
  Proto.acao("c1_autosync_ligar", function (estado) { var a = R(estado).autosync; a.ligado = !a.ligado; return { aviso: a.ligado ? "Auto-sync ligado" : "Auto-sync desligado: nada roda sozinho" }; });
  Proto.acao("c1_autosync_recuperar", function (estado) { var a = R(estado).autosync; a.recuperar = !a.recuperar; return { aviso: a.recuperar ? "Recupera uma vez se a máquina dormiu" : "Rodadas perdidas não são recuperadas" }; });
  Proto.acao("c1_horario_add", function (estado, d) {
    var a = R(estado).autosync, h = String(d.h || "").trim(); if (!/^\d\d:\d\d$/.test(h)) return { aviso: "Escolha um horário", tipo: "erro" };
    if (a.horarios.indexOf(h) >= 0) return { aviso: h + " já está na lista", tipo: "erro" };
    a.horarios.push(h); a.horarios.sort(); return { aviso: "Auto-sync também às " + h };
  });
  Proto.acao("c1_horario_del", function (estado, d) { var a = R(estado).autosync; a.horarios = a.horarios.filter(function (h) { return h !== d.h; }); return { aviso: "Horário " + d.h + " tirado" }; });
  Proto.acao("c1_sync_agora", function (estado) {
    if (rodando("autosync")) return { aviso: "Já está rodando" };
    var r = R(estado), temAgente = r.agentes.some(function (a) { return a.estado === "conectado"; });
    var base = (r.rodada || window.DADOS_INICIAIS.c1.rodada).passos;
    var notas = {}; base.forEach(function (p, i) {
      notas[i] = p.ext && !B.ligada(p.ext) ? "pulado: extensão " + p.ext + " desligada" : p.n === "3" && !temAgente ? "agente indisponível: rodou o que não usa LLM" : p.n === "7" ? "não é dia: pulado" : "ok";
    });
    job("autosync", "Sincronizar agora", base.map(function (p) { return p.n + " " + p.nome; }), {
      ritmo: 450, notas: notas,
      fim: function (s) {
        var rr = R(s); rr.rodada = JSON.parse(JSON.stringify(window.DADOS_INICIAIS.c1.rodada)); rr.rodada.quando = "agora"; rr.rodada.duracao = "1 min";
        if (novo(s)) rr.rodada.passos.forEach(function (p) { if (p.n === "2" || p.n === "3+" || p.n === "4") { p.estado = "ok"; p.nota = "nada a fazer"; } if (p.n === "3") p.nota = temAgente ? "0 originais: nenhuma fonte ainda" : p.nota; if (p.n === "5") p.nota = "nada para enviar"; if (p.n === "6") p.nota = "nenhum objetivo"; });
        return "Auto-sync rodou agora · " + (temAgente ? "agente leu as fontes" : "agente indisponível");
      } });
    return { aviso: "Sincronizando · pode sair desta tela" };
  });

  Proto.tela("cfg-rotina", {
    titulo: "Configurações · Rotina e Auto-sync",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Duas caixas e a última rodada", porque: "Turnos e Auto-sync lado a lado; abaixo, a última rodada passo a passo com o dono de cada passo.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-rotina", cabRotina() + avisoNovo(c, "wz-voce") + '<div class="grid xl:grid-cols-2 gap-4 items-start">' + cartao(titulo2("Turnos") + turnosHtml(r)) + cartao(titulo2("Auto-sync") + autosyncHtml(r)) + "</div>" +
          cartao(titulo2("Última rodada") + rodadaHtml(s)) + cartao(titulo2("O que o Auto-sync pode e não pode") + regras()));
      } },
      b: { nome: "O seu dia numa linha", porque: "Você pensa no dia em horas: os turnos e os horários do Auto-sync numa régua de 24 h mostram na hora se a rotina roda antes de você chegar.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-rotina", cabRotina() + avisoNovo(c, "wz-voce") + cartao(titulo2("Seu dia") + linhaDoDia(r)) +
          '<div class="grid xl:grid-cols-2 gap-4 items-start">' + cartao(titulo2("Turnos") + turnosHtml(r)) + cartao(titulo2("Auto-sync") + autosyncHtml(r)) + "</div>" +
          '<div class="grid xl:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)] gap-4 items-start">' + cartao(titulo2("Última rodada") + rodadaHtml(s)) + cartao(titulo2("Regras do Auto-sync") + regras()) + "</div>");
      } },
      c: { nome: "Em passos", porque: "Uma coisa por vez: turnos, horários, o que o Auto-sync pode, e a rodada. Bom para a primeira vez e para revisar com calma.", render: function (c) {
        var s = c.estado, r = R(s), p = Math.min(Math.max(Number(c.query.passo) || 1, 1), 4);
        var nomes = ["Turnos", "Horários do Auto-sync", "O que ele pode", "Rodar e conferir"];
        var corpo = p === 1 ? turnosHtml(r) : p === 2 ? autosyncHtml(r) : p === 3 ? regras(true) : '<div class="flex">' + botaoSync() + "</div>" + rodadaHtml(s);
        return cfg(c, "cfg-rotina", B.cabecalho("Rotina e Auto-sync", "Seus turnos e os horários do Auto-sync.") + avisoNovo(c, "wz-voce") + '<ul class="steps w-full">' + nomes.map(function (n, i) {
          return '<li class="step cursor-pointer' + (i < p ? " step-primary" : "") + '" data-ir="#/cfg-rotina?passo=' + (i + 1) + '">' + e(n) + "</li>";
        }).join("") + "</ul>" + cartao(titulo2(p + ". " + nomes[p - 1]) + corpo + '<div class="flex justify-between border-t border-line-soft pt-3">' +
          (p > 1 ? '<a class="btn btn-ghost btn-sm" data-ir="#/cfg-rotina?passo=' + (p - 1) + '">Voltar</a>' : "<span></span>") + (p < 4 ? '<a class="btn btn-sm" data-ir="#/cfg-rotina?passo=' + (p + 1) + '">Seguir</a>' : "") + "</div>"));
      } },
      d: { nome: "Regras primeiro, rodada em tabela", porque: "O que mais importa no Auto-sync é o que ele nunca faz: isso abre a tela; a rodada vem numa tabela compacta.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-rotina", cabRotina() + avisoNovo(c, "wz-voce") + cartao(regras(true), "border-primary/40") + cartao(titulo2("Última rodada") + rodadaHtml(s, true)) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Turnos e horários · ' + plural(r.turnos.length, "turno", "turnos") + " · Auto-sync " + e(r.autosync.ligado ? r.autosync.horarios.join(" e ") || "sem horário" : "desligado") + '</summary><div class="collapse-content grid xl:grid-cols-2 gap-6">' +
          '<div class="flex flex-col gap-3">' + rotulo("Turnos") + turnosHtml(r) + '</div><div class="flex flex-col gap-3">' + rotulo("Auto-sync") + autosyncHtml(r) + "</div></div></details>");
      } }
    }
  });

  // ---------- Agentes (F-03, F-07, F-08, F-09, U4, H-05, ADR-0003) ----------
  function agente(s, id) { return R(s).agentes.find(function (a) { return a.id === id; }); }
  function situacao(a) {
    if (a.estado === "conectado") return { nivel: "ok", t: "conectado" + (a.testado ? " · testado " + a.testado : "") };
    if (a.estado === "falhou") return { nivel: "erro", t: "a conexão parou no teste" };
    if (a.detectado) return { nivel: "info", t: "encontrado nesta máquina" + (a.versao ? " (" + a.versao + ")" : "") + " · não conectado" };
    return { nivel: "off", t: "não instalado nesta máquina" };
  }
  function escoposTxt(a) { return a.estado !== "conectado" ? "—" : ["leitura", a.escopos.retransmissao ? "retransmissão" : "", a.escopos.escrita ? "escrita" : ""].filter(Boolean).join(", "); }
  function botoesAgente(a, t) {
    t = t || "btn-sm";
    var job_ = "agente-" + a.id, ocup = rodando(job_) ? " disabled" : "";
    if (a.estado === "conectado") return '<button class="btn ' + t + '" data-acao="c1_agente_testar" data-id="' + e(a.id) + '"' + ocup + '>Testar agora</button><button class="btn btn-ghost ' + t + '" data-acao="c1_agente_desconectar" data-id="' + e(a.id) + '"' + ocup + ">Desconectar</button>";
    if (!a.detectado) return '<button class="btn ' + t + '" disabled>Conectar</button>';
    return '<button class="btn btn-primary ' + t + '" data-acao="c1_agente_conectar" data-id="' + e(a.id) + '"' + ocup + ">" + (a.estado === "falhou" ? "Tentar de novo" : "Conectar") + "</button>";
  }
  function autosyncAgente(a) {
    if (a.estado !== "conectado") return '<span class="text-xs text-muted">—</span>';
    if (a.autosync) return '<span class="badge badge-sm badge-success badge-soft">roda o Auto-sync</span>';
    if (!a.restringivel) return '<span class="text-xs text-muted" title="O modo sem supervisão dele não se restringe às ferramentas do Brain (F-08)">não pode rodar o Auto-sync</span>';
    return '<button class="btn btn-ghost btn-xs" data-acao="c1_agente_autosync" data-id="' + e(a.id) + '">Usar no Auto-sync</button>';
  }
  function escoposHtml(a) {
    if (a.estado !== "conectado") return '<p class="text-sm text-muted">Ao conectar: leitura e retransmissão. Escrita é opcional e fica desligada (F-03).</p>';
    return '<div class="flex flex-wrap gap-x-4">' + '<label class="label gap-2"><input type="checkbox" class="toggle toggle-sm" checked disabled aria-label="Leitura (sempre)"><span class="text-sm">Leitura (sempre)</span></label>' +
      chave("Retransmitir o que você aprova", a.escopos.retransmissao, "c1_agente_escopo", { id: a.id, escopo: "retransmissao" }) + chave("Escrita", a.escopos.escrita, "c1_agente_escopo", { id: a.id, escopo: "escrita" }) + "</div>";
  }
  function pastaForm(a) {
    if (a.estado !== "conectado") return "";
    return '<form class="flex flex-wrap items-end gap-2" data-acao="c1_agente_pasta" data-id="' + e(a.id) + '"><label class="flex flex-col gap-1 flex-1 min-w-48"><span class="text-sm">Pasta de config própria (opcional)</span><input class="input input-sm w-full" name="pasta" value="' + e(a.pasta) + '" placeholder="vazio = a conta padrão do ' + e(a.nome) + '"></label><button class="btn btn-sm">Salvar</button></form>' +
      '<p class="text-xs text-muted">Use para o Brain rodar com outra conta do agente, por exemplo a que tem o conector do Google. Todo teste e toda rodada usam essa pasta.</p>';
  }
  function jobAgente(a) { return jobHtml("agente-" + a.id, '<button class="btn btn-sm btn-primary" data-acao="c1_agente_conectar" data-id="' + e(a.id) + '">Tentar de novo</button>'); }
  function hookNota() {
    return '<p class="text-xs text-muted">O hook de recall vem do contrato de memória (Core) e usa o provedor ativo' + (B.ligada("hindsight") ? " (Hindsight)." : "; sem Hindsight, ele responde só com os registros.") + " O token nunca vai para um arquivo que o agente sincroniza na nuvem.</p>";
  }
  function retransHtml(s) {
    var t = R(s).retrans;
    return '<p class="text-sm text-muted">Quando um agente retransmite um “ok” seu, ele só pode aprovar o que está marcado aqui. Protege contra texto lido que tente se passar por você (ADR-0003).</p>' +
      chave("Restringir aprovações retransmitidas a esta lista", t.restrita, "c1_retrans_restrita") +
      (t.restrita ? "" : '<div role="alert" class="alert alert-warning alert-soft text-sm"><span>Lista desligada: qualquer aprovação pode chegar por um agente. Cada uma ainda guarda a frase que você disse e pode ser desfeita.</span></div>') +
      '<ul class="grid sm:grid-cols-2 gap-x-4' + (t.restrita ? "" : " opacity-50") + '">' + t.classes.map(function (k) {
        return '<li><label class="label cursor-pointer gap-2 py-1"><input type="checkbox" class="checkbox checkbox-sm" data-acao="c1_retrans_classe" data-id="' + e(k.id) + '"' + (k.ok ? " checked" : "") + (t.restrita ? "" : " disabled") + '><span class="text-sm">' + e(k.nome) + "</span></label></li>";
      }).join("") + '<li><label class="label whitespace-normal items-start gap-2 py-1"><input type="checkbox" class="checkbox checkbox-sm" disabled><span class="text-sm text-muted">Qualquer aprovação pelo Auto-sync (nunca: fixo)</span></label></li></ul>';
  }
  function outroHtml(s) {
    var o = R(s).outro;
    return '<form class="flex flex-wrap items-end gap-2" data-acao="c1_agente_outro"><label class="flex flex-col gap-1 flex-1 min-w-48"><span class="text-sm">Outro agente</span><input class="input input-sm w-full" name="nome" placeholder="Nome do agente" value="' + e(o ? o.nome : "") + '"></label><button class="btn btn-sm">Mostrar os dados para conectar</button></form>' +
      (o ? '<div class="rounded-box bg-base-200 p-3 text-sm flex flex-col gap-2"><p>Para o ' + e(o.nome) + ': copie e cole na configuração de MCP dele.</p>' +
        '<div class="flex flex-wrap items-center gap-2"><span class="text-muted w-28">Servidor MCP</span><code class="font-mono flex-1">http://127.0.0.1:3100/mcp</code><button class="btn btn-xs" data-acao="c1_copiar" data-o-que="o endereço">Copiar</button></div>' +
        '<div class="flex flex-wrap items-center gap-2"><span class="text-muted w-28">Token</span><span class="flex-1">criado só para ele, copiado uma vez; nunca aparece aqui</span><button class="btn btn-xs" data-acao="c1_copiar" data-o-que="um token novo (leitura e retransmissão)">Copiar um token novo</button></div></div>' : "");
  }
  function cabAgentes() { return B.cabecalho("Agentes", "O Brain encontra os agentes desta máquina e destaca; quem conecta é você (U4)."); }

  Proto.acao("c1_agente_conectar", function (estado, d) {
    var a = agente(estado, d.id); if (!a) return {};
    if (!a.detectado) return { aviso: a.nome + " não está instalado nesta máquina", tipo: "erro" };
    if (rodando("agente-" + a.id)) return { aviso: "Já está conectando" };
    var falha = a.id === "cursor" && a.tentativas === 0;
    job("agente-" + a.id, "Conectando " + a.nome, ["Criar o token (leitura e retransmissão)", "Registrar o MCP na config do agente, num bloco marcado", "Deixar a CLI à mão e instalar a skill do Brain", "Instalar o hook de recall", "Testar agora pelo agente"], {
      notas: { 3: B.ligada("hindsight") ? "usa o Hindsight" : "responde só com registros", 4: "respondeu em 1,2 s" },
      falha: falha ? 4 : undefined, erro: "o Cursor está fechado: abra o Cursor e clique em Tentar de novo",
      aoFalhar: function (s) { var x = agente(s, d.id); if (x) { x.tentativas++; x.estado = "falhou"; } },
      fim: function (s) {
        var x = agente(s, d.id); if (!x) return ""; x.estado = "conectado"; x.testado = "agora"; x.tentativas = 0;
        var todos = R(s).agentes; if (x.restringivel && !todos.some(function (y) { return y.autosync; })) x.autosync = true;
        return x.nome + " conectado" + (x.autosync ? " e roda o Auto-sync" : "");
      } });
    return { aviso: "Conectando " + a.nome + " · pode sair desta tela" };
  });
  Proto.acao("c1_agente_testar", function (estado, d) {
    var a = agente(estado, d.id); if (!a) return {};
    job("agente-" + a.id, "Testar " + a.nome, ["Chamar brain_overview pelo registro do agente", "Conferir a resposta"], { notas: { 0: "respondeu em 1,2 s", 1: "leu 3 objetivos e 4 itens da Revisão" }, fim: function (s) { var x = agente(s, d.id); if (x) x.testado = "agora"; return a.nome + " respondeu"; } });
    return { aviso: "Testando " + a.nome };
  });
  Proto.acao("c1_agente_desconectar", function (estado, d) {
    var a = agente(estado, d.id); if (!a) return {};
    var eraAuto = a.autosync; a.estado = "desconectado"; a.autosync = false; a.testado = "";
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Desconectou " + a.nome, detalhe: "bloco do MCP, skill e hook removidos; token revogado" });
    return { aviso: a.nome + " desconectado: bloco, skill e hook removidos, token revogado" + (eraAuto ? ". O Auto-sync fica sem agente até você escolher outro" : "") };
  });
  Proto.acao("c1_agente_escopo", function (estado, d) {
    var a = agente(estado, d.id); if (!a || a.estado !== "conectado") return {};
    a.escopos[d.escopo] = !a.escopos[d.escopo];
    var on = a.escopos[d.escopo];
    return { aviso: d.escopo === "escrita" ? (on ? "Escrita ligada para " + a.nome + ": ele cria e muda registros, sempre com Desfazer" : "Escrita desligada para " + a.nome) : (on ? a.nome + " pode retransmitir o que você aprova" : a.nome + " não retransmite mais aprovações") };
  });
  Proto.acao("c1_agente_autosync", function (estado, d) {
    var a = agente(estado, d.id); if (!a) return {};
    if (!a.restringivel) return { aviso: a.nome + " não pode rodar o Auto-sync: o modo sem supervisão dele não se restringe às ferramentas do Brain (F-08)", tipo: "erro" };
    if (a.estado !== "conectado") return { aviso: "Conecte " + a.nome + " antes", tipo: "erro" };
    R(estado).agentes.forEach(function (x) { x.autosync = x.id === a.id; });
    return { aviso: a.nome + " agora roda o Auto-sync" };
  });
  Proto.acao("c1_agente_pasta", function (estado, d) { var a = agente(estado, d.id); if (!a) return {}; a.pasta = String(d.pasta || "").trim(); return { aviso: a.pasta ? "Pasta de config salva: " + a.pasta : "Usando a conta padrão do " + a.nome }; });
  Proto.acao("c1_agente_outro", function (estado, d) { var n = String(d.nome || "").trim(); if (!n) return { aviso: "Diga o nome do agente", tipo: "erro" }; R(estado).outro = { nome: n }; return { aviso: "Dados para conectar o " + n + " abaixo" }; });
  Proto.acao("c1_copiar", function (estado, d) { return { aviso: "Copiado: " + (d.oQue || "pronto") }; });
  Proto.acao("c1_retrans_restrita", function (estado) { var t = R(estado).retrans; t.restrita = !t.restrita; return t.restrita ? { aviso: "Aprovações retransmitidas só nas classes marcadas" } : { aviso: "Lista desligada: qualquer aprovação pode chegar por um agente", tipo: "erro" }; });
  Proto.acao("c1_retrans_classe", function (estado, d) {
    var t = R(estado).retrans; if (!t.restrita) return {};
    var k = t.classes.find(function (x) { return x.id === d.id; }); if (!k) return {}; k.ok = !k.ok;
    return { aviso: (k.ok ? "Pode chegar por agente: " : "Só por você na tela: ") + k.nome };
  });

  Proto.tela("cfg-agentes", {
    titulo: "Configurações · Agentes",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Tabela de agentes", porque: "Os quatro agentes numa tabela com o que foi detectado, o estado, os escopos e quem roda o Auto-sync; as permissões ficam abaixo.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-agentes", cabAgentes() + avisoNovo(c, "wz-agente") + '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Agente</th><th>Detectado</th><th>Estado</th><th>Escopos</th><th>Auto-sync</th><th></th></tr></thead><tbody>' +
          r.agentes.map(function (a) {
            var st = situacao(a);
            return '<tr class="' + (a.detectado && a.estado !== "conectado" ? "bg-base-200" : "") + '"><td class="font-medium whitespace-nowrap">' + e(a.nome) + "</td><td>" + (a.detectado ? "sim" : '<span class="text-muted">não</span>') + '</td><td><span class="flex items-center gap-2">' + ponto(st.nivel) + e(st.t) + "</span></td><td>" + e(escoposTxt(a)) + "</td><td>" + autosyncAgente(a) +
              '</td><td><div class="flex gap-1">' + botoesAgente(a, "btn-xs") + "</div></td></tr>";
          }).join("") + "</tbody></table></div>" + r.agentes.map(jobAgente).join("") +
          r.agentes.filter(function (a) { return a.estado === "conectado"; }).map(function (a) { return cartao(titulo2("Escopos de " + a.nome) + escoposHtml(a) + pastaForm(a)); }).join("") +
          cartao(titulo2("Aprovações retransmitidas") + retransHtml(s)) + cartao(outroHtml(s) + hookNota()));
      } },
      b: { nome: "Um cartão por agente", porque: "Cada agente com o estado, os botões e as chaves dele no mesmo cartão: o que é de quem fica junto.", render: function (c) {
        var s = c.estado, r = R(s);
        return cfg(c, "cfg-agentes", cabAgentes() + avisoNovo(c, "wz-agente") + '<div class="grid lg:grid-cols-2 gap-3">' + r.agentes.map(function (a) {
          var st = situacao(a);
          return '<article class="card card-sm bg-base-100 border ' + (a.detectado && a.estado !== "conectado" ? "border-primary/50" : "border-base-300") + (a.detectado ? "" : " opacity-70") + '"><div class="card-body gap-2"><div class="flex items-center gap-2">' + ponto(st.nivel) + '<h2 class="font-semibold flex-1">' + e(a.nome) + "</h2>" + autosyncAgente(a) + "</div>" +
            '<p class="text-sm text-muted">' + e(st.t) + "</p>" + escoposHtml(a) + '<div class="flex flex-wrap gap-2">' + botoesAgente(a) + "</div>" + jobAgente(a) + pastaForm(a) + "</div></article>";
        }).join("") + '<article class="card card-sm bg-base-100 border border-dashed border-base-300"><div class="card-body gap-2">' + outroHtml(s) + "</div></article></div>" + hookNota() + cartao(titulo2("Aprovações retransmitidas") + retransHtml(s)));
      } },
      c: { nome: "Lista e detalhe", porque: "Você mexe em um agente por vez: a lista mostra todos com o estado e o detalhe à direita traz o que dá para fazer com o escolhido.", render: function (c) {
        var s = c.estado, r = R(s), sel = agente(s, c.query.agente) || r.agentes.find(function (a) { return a.estado === "conectado"; }) || r.agentes.find(function (a) { return a.detectado; }) || r.agentes[0];
        var lista = '<ul class="menu w-full bg-base-100 border border-base-300 rounded-box">' + r.agentes.map(function (a) {
          var st = situacao(a);
          return '<li><a class="' + (a.id === sel.id ? "menu-active" : "") + '" data-ir="#/cfg-agentes?agente=' + e(a.id) + '">' + ponto(st.nivel) + '<span class="flex-1"><span class="block font-medium">' + e(a.nome) + '</span><span class="block text-xs opacity-70">' + e(a.estado === "conectado" ? "conectado" : a.detectado ? "encontrado · conectar" : "não instalado") + "</span></span></a></li>";
        }).join("") + '<li><a data-ir="#/cfg-agentes?agente=outro"><span class="w-2"></span><span class="flex-1">Outro agente…</span></a></li></ul>';
        var st = situacao(sel);
        var det = c.query.agente === "outro" ? cartao(titulo2("Outro agente") + outroHtml(s) + hookNota()) :
          cartao('<div class="flex flex-wrap items-center gap-2">' + ponto(st.nivel) + '<h2 class="text-lg font-semibold flex-1">' + e(sel.nome) + "</h2>" + autosyncAgente(sel) + '</div><p class="text-sm text-muted">' + e(st.t) + "</p>" +
            (!sel.detectado ? '<p class="text-sm">O Brain não encontrou o ' + e(sel.nome) + " nesta máquina. Depois de instalar, ele aparece aqui sozinho.</p>" : "") +
            '<div class="flex flex-wrap gap-2">' + botoesAgente(sel) + "</div>" + jobAgente(sel) + rotulo("Escopos") + escoposHtml(sel) + pastaForm(sel) + hookNota());
        return cfg(c, "cfg-agentes", cabAgentes() + avisoNovo(c, "wz-agente") + '<div class="grid md:grid-cols-[minmax(0,1fr)_minmax(0,2fr)] gap-4 items-start">' + lista + det + "</div>" + cartao(titulo2("Aprovações retransmitidas") + retransHtml(s)));
      } },
      d: { nome: "Por situação, permissões agrupadas", porque: "Conectados, encontrados e não instalados em blocos separados; todas as chaves de permissão juntas num lugar só.", render: function (c) {
        var s = c.estado, r = R(s);
        var blocos = [["Conectados", function (a) { return a.estado === "conectado"; }], ["Encontrados nesta máquina", function (a) { return a.detectado && a.estado !== "conectado"; }], ["Não instalados", function (a) { return !a.detectado; }]];
        var grupos = blocos.map(function (b) {
          var l = r.agentes.filter(b[1]); if (!l.length) return "";
          return '<div class="flex flex-col gap-1">' + rotulo(b[0] + " · " + l.length) + '<ul class="flex flex-col">' + l.map(function (a) {
            return '<li class="flex flex-col gap-2 py-2 border-t border-line-soft first:border-t-0"><div class="flex flex-wrap items-center gap-2">' + ponto(situacao(a).nivel) + '<span class="font-medium w-32">' + e(a.nome) + '</span><span class="text-sm text-muted flex-1 min-w-40">' + e(situacao(a).t) + "</span>" + autosyncAgente(a) + '<div class="flex gap-1">' + botoesAgente(a, "btn-xs") + "</div></div>" + jobAgente(a) + "</li>";
          }).join("") + "</ul></div>";
        }).join("");
        var con = r.agentes.filter(function (a) { return a.estado === "conectado"; });
        var perm = (con.length ? con.map(function (a) { return '<div class="flex flex-col gap-1">' + rotulo("Escopos · " + a.nome) + escoposHtml(a) + pastaForm(a) + "</div>"; }).join("") : semFonte("Conecte um agente para escolher os escopos dele.")) +
          '<div class="flex flex-col gap-1 border-t border-line-soft pt-3">' + rotulo("Aprovações retransmitidas") + retransHtml(s) + "</div>";
        return cfg(c, "cfg-agentes", cabAgentes() + avisoNovo(c, "wz-agente") + cartao(grupos + '<div class="border-t border-line-soft pt-3">' + outroHtml(s) + "</div>") + cartao(titulo2("Permissões") + perm + hookNota()));
      } },
      e: { nome: "A conexão em passos", porque: "Conectar é o momento que mais importa: os cinco passos aparecem grandes, cada um com ✓ ou o erro e o conserto; o resto fica numa faixa abaixo.", render: function (c) {
        var s = c.estado, r = R(s), sel = agente(s, c.query.agente) || r.agentes.find(function (a) { return a.detectado && a.estado !== "conectado"; }) || r.agentes[0];
        var nomes = ["Criar o token (leitura e retransmissão)", "Registrar o MCP na config do agente, num bloco marcado", "Deixar a CLI à mão e instalar a skill do Brain", "Instalar o hook de recall", "Testar agora pelo agente"];
        var feito = sel.estado === "conectado";
        var passos = JOBS["agente-" + sel.id] ? jobAgente(sel) : '<ul class="steps steps-vertical">' + nomes.map(function (n, i) {
          var ok = feito || (sel.estado === "falhou" && i < 4), err = sel.estado === "falhou" && i === 4;
          return '<li class="step ' + (ok ? "step-success" : err ? "step-error" : "") + '" data-content="' + (ok ? "✓" : err ? "✕" : i + 1) + '"><span class="text-left">' + e(n) + (err ? ' <span class="text-xs text-error">· parou aqui</span>' : "") + "</span></li>";
        }).join("") + "</ul>";
        var faixa = '<div class="flex flex-wrap gap-2">' + r.agentes.map(function (a) {
          return '<a class="btn btn-sm' + (a.id === sel.id ? " btn-active" : "") + (a.detectado ? "" : " btn-ghost") + '" data-ir="#/cfg-agentes?agente=' + e(a.id) + '">' + ponto(situacao(a).nivel) + e(a.nome) + "</a>";
        }).join("") + "</div>";
        return cfg(c, "cfg-agentes", cabAgentes() + avisoNovo(c, "wz-agente") + faixa + cartao(titulo2((feito ? "" : "Conectar ") + sel.nome, autosyncAgente(sel)) + '<p class="text-sm text-muted">' + e(situacao(sel).t) + "</p>" + passos +
          '<div class="flex flex-wrap gap-2">' + botoesAgente(sel) + "</div>" + escoposHtml(sel) + pastaForm(sel) + hookNota()) +
          '<div class="grid xl:grid-cols-2 gap-4 items-start">' + cartao(titulo2("Aprovações retransmitidas") + retransHtml(s)) + cartao(outroHtml(s)) + "</div>");
      } }
    }
  });

  // ---------- Memória (extensão hindsight; H-01..H-07, B-04, Q-03, Q-28/Q-29) ----------
  var PROV = {
    llm: [["", "nenhum", "", ""], ["LM Studio", "qwen3-8b", "local"], ["OpenAI", "gpt-4.1-mini", "nuvem"], ["Anthropic", "claude-haiku", "nuvem"], ["OpenRouter", "à escolha", "nuvem"]],
    emb: [["LM Studio", "bge-m3", "local"], ["OpenAI", "text-embedding-3-small", "nuvem"]],
    rerank: [["rrf", "fusão de rankings, sem modelo", "local"], ["Cohere", "rerank-multilingual", "nuvem"]],
    decisor: [["MLX", "qwen-decide", "local"], ["OpenAI", "gpt-4.1-mini", "nuvem"]]
  };
  function dinheiro(n) { return "US$ " + Number(n || 0).toFixed(2).replace(".", ","); }
  function nuvem(m) { return m.slots.filter(function (x) { return x.onde === "nuvem"; }); }
  // opts.semOk (só a C, regra do dono de 2026-12-15): escolher o modo na nuvem já é o consentimento. Nada de "ok"
  // digitado; o que sai e para onde continua à vista, como informação, e a chave continua pedida.
  function modosHtml(m, opts) {
    var semOk = !!(opts && opts.semOk);
    var ms = [["nenhum", "Nenhum", "nada sai · /ask usa busca, documento e original"], ["embed", "Embed", "nada sai com embeddings locais (LM Studio, bge-m3)"], ["completo", "Completo", semOk ? "o texto vai ao LLM escolhido, com a sua chave" : "o texto vai ao LLM com a sua chave · pede “ok” digitado"]];
    return '<div class="c1-modos flex flex-col gap-3"><div class="grid sm:grid-cols-3 gap-3">' + ms.map(function (x) {
      var on = m.modo === x[0];
      return '<div class="rounded-box border-2 p-3 flex flex-col gap-1 ' + (on ? "border-primary" : "border-base-300") + '"><p class="font-semibold">' + e(x[1]) + (on ? ' <span class="badge badge-sm badge-primary">atual</span>' : "") + '</p><p class="text-sm text-muted flex-1">' + e(x[2]) + "</p>" +
        (on ? "" : x[0] === "completo" ? '<button class="btn btn-sm" onclick="this.closest(\'.c1-modos\').querySelector(\'.c1-completo\').classList.remove(\'hidden\')">Escolher…</button>' : '<button class="btn btn-sm" data-acao="c1_mem_modo" data-modo="' + x[0] + '">Usar ' + e(x[1]) + "</button>") + "</div>";
    }).join("") + "</div>" +
      '<form class="c1-completo hidden rounded-box border border-warning/60 bg-base-200 p-3 flex flex-col gap-2" data-acao="c1_mem_completo"' + (semOk ? ' data-sem-ok="1"' : "") + '><p class="font-medium">Modo completo: o que sai e para onde</p><p class="text-sm">O texto dos seus registros vai ao provedor de LLM escolhido, com a sua chave. O custo do mês aparece aqui, sem teto.</p>' +
      (semOk ? '<p class="text-xs text-muted">Escolher um provedor na nuvem já é o seu de acordo com o envio; fica registrado em Privacidade.</p>' : "") +
      '<div class="grid ' + (semOk ? "sm:grid-cols-2" : "sm:grid-cols-3") + ' gap-2"><select class="select select-sm w-full" name="provedor" aria-label="Provedor do LLM">' + PROV.llm.slice(1).map(function (p) { return "<option>" + e(p[0]) + "</option>"; }).join("") + '</select><input class="input input-sm w-full" type="password" name="chave" placeholder="Chave do provedor (não precisa no LM Studio)" aria-label="Chave">' + (semOk ? "" : '<input class="input input-sm w-full" name="ok" placeholder="Digite ok para concordar" aria-label="Consentimento">') + "</div>" +
      '<div class="flex gap-2"><button class="btn btn-sm btn-warning">Ligar o modo completo</button><button type="button" class="btn btn-ghost btn-sm" onclick="this.closest(\'form\').classList.add(\'hidden\')">Cancelar</button></div></form></div>';
  }
  function slotsHtml(m, opts) {
    var semOk = !!(opts && opts.semOk);
    return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Slot</th><th>Provedor</th><th>Modelo</th><th>Onde</th><th>Chave</th><th></th></tr></thead><tbody>' + m.slots.map(function (x) {
      var opts = PROV[x.id].map(function (p) { return '<option value="' + e(p[0]) + '"' + (p[0] === x.provedor ? " selected" : "") + ">" + e(p[0] || "nenhum") + (p[2] === "nuvem" ? " (nuvem)" : p[2] === "local" ? " (nesta máquina)" : "") + "</option>"; }).join("");
      return '<tr><td class="font-medium">' + e(x.nome) + "</td><td>" + e(x.provedor || "—") + '</td><td class="text-muted">' + e(x.modelo || "—") + "</td><td>" + (x.onde === "nuvem" ? '<span class="badge badge-sm badge-warning badge-soft">nuvem</span>' : x.onde ? "nesta máquina" : "—") + "</td><td>" + (x.chave ? "guardada" : x.onde === "nuvem" ? "ausente" : "—") + "</td>" +
        '<td><div class="flex gap-1 justify-end">' + (x.provedor ? '<button class="btn btn-ghost btn-xs" data-acao="c1_mem_testar_slot" data-slot="' + x.id + '"' + (rodando("slot-" + x.id) ? " disabled" : "") + ">Testar</button>" : "") +
        '<details class="dropdown dropdown-end"><summary class="btn btn-ghost btn-xs">Trocar</summary><form class="dropdown-content z-10 card card-sm bg-base-100 border border-base-300 shadow w-72 p-3 flex flex-col gap-2" data-acao="c1_mem_slot" data-slot="' + x.id + '"' + (semOk ? ' data-sem-ok="1"' : "") + ">" +
        '<select class="select select-sm w-full" name="provedor" aria-label="Provedor">' + opts + '</select><input class="input input-sm w-full" type="password" name="chave" placeholder="Chave (só para nuvem)" aria-label="Chave">' + (semOk ? "" : '<input class="input input-sm w-full" name="ok" placeholder="Para nuvem, digite ok" aria-label="Consentimento">') +
        '<p class="text-xs text-muted">Trocar o host apaga a chave anterior.' + (semOk ? " Na nuvem, o texto vai para esse provedor com a sua chave; escolher é o seu de acordo (fica em Privacidade)." : "") + '</p><button class="btn btn-sm btn-primary">Trocar</button></form></details></div></td></tr>';
    }).join("") + "</tbody></table></div>" + m.slots.map(function (x) { return jobHtml("slot-" + x.id); }).join("") +
      '<p class="text-xs text-muted">Embeddings no LM Studio com bge-m3, que entende português, inglês e espanhol (Q-03). Decisor local em MLX neste Mac com Apple Silicon; sem decisor, duplicadas viram proposta para você.</p>';
  }
  function custoRec(m) { return m.modo === "completo" && nuvem(m).length ? "≈ " + dinheiro(1.8) + " no " + (nuvem(m)[0].provedor) + ", pelos preços medidos" : nuvem(m).length ? "custo não estimado: sem preços medidos do provedor" : "R$ 0: tudo roda nesta máquina; leva uns 20 minutos"; }
  function bancosHtml(m) {
    return '<ul class="flex flex-col">' + m.bancos.map(function (b) {
      return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft first:border-t-0"><span class="font-medium w-28">' + e(b.nome) + '</span><span class="text-sm text-muted flex-1 min-w-48">' + e(b.desc) + '</span><span class="text-sm whitespace-nowrap">' + plural(b.docs, "documento", "documentos") + " · sync " + e(b.sync) + " · " + e(b.pendentes) + " pendentes</span></li>";
    }).join("") + "</ul>" + jobHtml("mem-sync") + jobHtml("mem-reconstruir") +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="c1_mem_sync"' + (rodando("mem-sync") ? " disabled" : "") + '>Sincronizar agora</button><button class="btn btn-ghost btn-sm" onclick="document.getElementById(\'c1-reconstruir\').showModal()"' + (rodando("mem-reconstruir") ? " disabled" : "") + ">Reconstruir…</button></div>" +
      '<dialog id="c1-reconstruir" class="modal"><div class="modal-box flex flex-col gap-3"><h3 class="text-lg font-semibold">Reconstruir os dois bancos?</h3><p>Apaga os bancos e manda tudo de novo: ' + plural(m.bancos[0].docs + m.bancos[1].docs, "documento", "documentos") + ".</p>" +
      '<p class="text-sm"><span class="text-muted">Custo estimado:</span> ' + e(custoRec(m)) + '</p><div class="modal-action"><form method="dialog"><button class="btn btn-ghost btn-sm">Cancelar</button></form><button class="btn btn-primary btn-sm" data-acao="c1_mem_reconstruir">Reconstruir</button></div></div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
  }
  function servidorHtml(m) {
    return '<div class="flex flex-wrap items-center gap-2">' + ponto(m.servidor.estado === "no ar" ? "ok" : "erro") + '<span class="font-medium">' + e(m.servidor.versao) + "</span><span class=\"text-sm text-muted\">· " + e(m.servidor.runtime) + " · " + e(m.servidor.estado) + "</span></div>" +
      '<p class="text-sm"><span class="text-muted">Endereço:</span> <code class="font-mono">' + e(m.servidor.porta) + "</code> · só nesta máquina</p>" +
      '<p class="text-xs text-muted">O servidor de memória é sempre local; um servidor remoto não é permitido (Q-28). Container pelo OrbStack no macOS e pelo Docker no Linux e no WSL2.</p>' + jobHtml("mem-reparar") +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="c1_mem_reparar"' + (rodando("mem-reparar") ? " disabled" : "") + '>Reparar</button><button class="btn btn-ghost btn-sm" data-acao="c1_mem_atualizar">Atualizar</button></div>';
  }
  function custoHtml(m) {
    var c = nuvem(m).length;
    return '<div class="flex items-baseline gap-2"><span class="text-2xl font-semibold">' + e(dinheiro(m.custo.mes)) + '</span><span class="text-sm text-muted">neste mês · ' + plural(m.custo.chamadas, "chamada", "chamadas") + "</span></div>" +
      '<p class="text-sm text-muted">' + e(c ? "Sem teto. Sai para: " + nuvem(m).map(function (x) { return x.nome + " (" + x.provedor + ")"; }).join(", ") + "." : "Nada sai desta máquina: o custo fica em zero.") + "</p>";
  }
  function normal(t) { return String(t || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, ""); }
  function testeHtml(s, m) {
    var t = m.teste;
    return '<form class="flex gap-2" data-acao="c1_mem_recall"><input class="input input-sm flex-1" name="pergunta" placeholder="Pergunte como o agente perguntaria. Ex.: por que a galeria?" value="' + e(t ? t.pergunta : "") + '" aria-label="Pergunta"><button class="btn btn-sm btn-primary">Testar a recuperação</button></form>' +
      (t ? (t.resultados.length ? '<ol class="flex flex-col gap-2">' + t.resultados.map(function (x) {
        return '<li class="rounded-box bg-base-200 p-2 text-sm flex flex-col gap-1"><div class="flex flex-wrap items-center gap-2">' + B.prov(x.prov) + B.chip(x.cod) + '<span class="font-medium flex-1">' + e(x.titulo) + '</span><span class="badge badge-sm badge-ghost">' + e(x.perna) + "</span></div><p class=\"text-muted\">" + e(x.trecho) + "</p></li>";
      }).join("") + "</ol>" : '<p class="rounded-box bg-base-200 p-2 text-sm"><b>Não consta.</b> Nada nos registros nem nos bancos responde a isso, e o Brain não inventa.</p>') : "") +
      '<p class="text-xs text-muted">Primeiro os registros, depois o banco de memória, depois o de conhecimento; cada resultado com a fonte.</p>';
  }
  function memDesligada() {
    return cartao(titulo2("Nenhum provedor de memória") + "<p>O contrato de memória é do Core; quem dá a memória é a extensão hindsight, que está desligada. A recuperação continua pelos registros: busca, documento e original.</p>" +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="c1_mem_ligar_ext">Ligar a extensão hindsight</button><a class="btn btn-ghost btn-sm" data-ir="#/ext-instaladas">Extensões</a></div>');
  }
  var RUNTIME = ["Detectar: OrbStack, LM Studio e bge-m3", "Instalar o que falta (o macOS pode pedir sua senha)", "Iniciar o servidor em 127.0.0.1:8890", "Verificar: guardar, recuperar e apagar um teste"];
  function memNova(m) {
    return cartao(titulo2("Memória ainda não instalada") + '<p class="text-sm">O Brain instala tudo, mostrando cada passo; se algo falhar, aparece o motivo e o botão Reparar. Nenhum comando de terminal.</p>' + jobHtml("mem-instalar") +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="c1_mem_instalar"' + (rodando("mem-instalar") ? " disabled" : "") + '>Instalar a memória (modo embed)</button><a class="btn btn-ghost btn-sm" data-ir="#/wz-memoria">Pela configuração guiada</a></div>');
  }
  function cabMem() { return B.cabecalho("Memória", "A tela da extensão hindsight: modo, provedores por slot, bancos, custo e servidor.", '<span class="badge badge-outline">extensão hindsight</span>'); }
  function memoria(c, corpo) {
    var s = c.estado, m = R(s).memoria;
    if (!B.ligada("hindsight")) return cfg(c, "cfg-memoria", B.cabecalho("Memória", "O contrato de memória do Core, sem provedor.") + memDesligada());
    if (!m.instalada) return cfg(c, "cfg-memoria", cabMem() + memNova(m) + cartao(titulo2("Testar a recuperação") + testeHtml(s, m)));
    return cfg(c, "cfg-memoria", cabMem() + corpo(s, m));
  }

  Proto.acao("c1_mem_ligar_ext", function (estado) { var x = (estado.extensoes || []).find(function (y) { return y.id === "hindsight"; }); if (x) x.ligada = true; return { aviso: "Extensão hindsight ligada" }; });
  Proto.acao("c1_mem_instalar", function (estado) {
    job("mem-instalar", "Instalar a memória", RUNTIME.concat(["Criar os bancos memória e conhecimento"]), {
      notas: { 0: "faltam OrbStack e bge-m3", 1: "instalados", 2: "no ar", 3: "ok" },
      fim: function (s) { var m = R(s).memoria; m.instalada = true; m.modo = "embed"; m.servidor.estado = "no ar"; m.bancos.forEach(function (b) { b.sync = "agora"; }); return "Memória pronta, no modo embed"; } });
    return { aviso: "Instalando · pode sair desta tela" };
  });
  Proto.acao("c1_mem_modo", function (estado, d) {
    var m = R(estado).memoria; m.modo = d.modo;
    if (d.modo !== "completo") m.slots.forEach(function (x) { if (x.id === "llm") { x.provedor = ""; x.modelo = ""; x.onde = ""; x.chave = false; } });
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Mudou o modo da memória", detalhe: "agora: " + d.modo });
    return { aviso: d.modo === "nenhum" ? "Memória no modo nenhum: o /ask usa busca, documento e original" : "Memória no modo embed: nada sai desta máquina" };
  });
  // d.semOk vem da versão C (data-sem-ok): ali escolher o provedor na nuvem já é o consentimento.
  function consentir(d, onde) { return onde !== "nuvem" || !!d.semOk || String(d.ok || "").trim() === "ok"; }
  Proto.acao("c1_mem_completo", function (estado, d) {
    var m = R(estado).memoria, p = PROV.llm.find(function (x) { return x[0] === d.provedor; }); if (!p) return { aviso: "Escolha o provedor do LLM", tipo: "erro" };
    if (p[2] === "nuvem" && !String(d.chave || "").trim()) return { aviso: "O " + p[0] + " precisa da sua chave", tipo: "erro" };
    if (!d.semOk && String(d.ok || "").trim() !== "ok") return { aviso: "Nada foi gravado: digite ok para concordar", tipo: "erro" };
    var llm = m.slots.find(function (x) { return x.id === "llm"; }); llm.provedor = p[0]; llm.modelo = p[1]; llm.onde = p[2]; llm.chave = p[2] === "nuvem";
    m.modo = "completo"; if (p[2] === "nuvem") m.consentimento = { quando: "agora", para: p[0] };
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Ligou o modo completo da memória", detalhe: p[0] + (p[2] === "nuvem" ? (d.semOk ? " · a escolha do modo ficou como consentimento em Privacidade" : " · consentimento “ok” guardado em Privacidade") : " · nesta máquina") });
    return { aviso: "Modo completo ligado com " + p[0] + (p[2] === "nuvem" ? " · o consentimento fica em Privacidade" : "") };
  });
  Proto.acao("c1_mem_slot", function (estado, d) {
    var m = R(estado).memoria, x = m.slots.find(function (y) { return y.id === d.slot; }), p = PROV[d.slot] && PROV[d.slot].find(function (y) { return y[0] === d.provedor; });
    if (!x || !p) return { aviso: "Escolha um provedor", tipo: "erro" };
    if (p[0] === x.provedor) return { aviso: "Nada mudou" };
    if (d.slot === "llm" && !p[0] && m.modo === "completo") return { aviso: "O modo completo precisa de um LLM; volte para o embed antes", tipo: "erro" };
    if (p[2] === "nuvem" && !String(d.chave || "").trim()) return { aviso: "Nuvem precisa da sua chave do " + p[0], tipo: "erro" };
    if (!consentir(d, p[2])) return { aviso: "Nada foi gravado: digite ok para concordar com o envio", tipo: "erro" };
    var tinha = x.chave; x.provedor = p[0]; x.modelo = p[1]; x.onde = p[2]; x.chave = p[2] === "nuvem";
    return { aviso: x.nome + ": " + (p[0] || "nenhum") + (tinha ? " · a chave anterior foi apagada" : "") + (p[2] === "nuvem" ? " · consentimento guardado em Privacidade" : "") };
  });
  Proto.acao("c1_mem_testar_slot", function (estado, d) {
    var x = R(estado).memoria.slots.find(function (y) { return y.id === d.slot; }); if (!x) return {};
    job("slot-" + x.id, "Testar " + x.nome + " (" + x.provedor + ")", ["Chamar o provedor", "Conferir a resposta"], { notas: { 0: x.onde === "nuvem" ? "respondeu em 640 ms" : "respondeu em 90 ms" }, fim: function () { return x.nome + " respondeu"; } });
    return { aviso: "Testando " + x.nome };
  });
  Proto.acao("c1_mem_sync", function (estado) {
    job("mem-sync", "Sincronizar os bancos", ["Ver o que mudou (pela assinatura do conteúdo)", "Enviar 3 documentos novos", "Apagar 1 removido"], {
      fim: function (s) { var m = R(s).memoria; m.bancos[0].docs += 3; m.bancos[0].sync = "agora"; m.bancos[1].sync = "agora"; if (m.modo === "completo" && nuvem(m).length) { m.custo.mes += 0.42; m.custo.chamadas += 6; } return "Bancos sincronizados"; } });
    return { aviso: "Sincronizando · pode sair desta tela" };
  });
  Proto.acao("c1_mem_reconstruir", function (estado) {
    job("mem-reconstruir", "Reconstruir os bancos", ["Limpar os dois bancos", "Mandar tudo de novo para memória", "Mandar tudo de novo para conhecimento", "Verificar"], {
      fim: function (s) { var m = R(s).memoria; m.bancos.forEach(function (b) { b.sync = "agora"; b.pendentes = 0; }); if (m.modo === "completo" && nuvem(m).length) { m.custo.mes += 1.8; m.custo.chamadas += 450; } return "Bancos reconstruídos"; } });
    return { aviso: "Reconstruindo · pode sair desta tela" };
  });
  Proto.acao("c1_mem_reparar", function (estado) {
    job("mem-reparar", "Reparar a memória", RUNTIME.concat(["Reparar: nada a fazer"]), { notas: { 0: "tudo presente", 1: "nada a instalar", 2: "já estava no ar", 3: "ok" }, ritmo: 500, fim: function (s) { R(s).memoria.servidor.estado = "no ar"; return "Memória verificada: tudo em ordem"; } });
    return { aviso: "Verificando a memória" };
  });
  Proto.acao("c1_mem_atualizar", function () { return { aviso: "Já está na 1.3.0, a versão fixada desta versão do Brain" }; });
  Proto.acao("c1_mem_recall", function (estado, d) {
    var m = R(estado).memoria, q = normal(d.pergunta).split(/[^a-z0-9]+/).filter(function (w) { return w.length >= 4; });
    if (!String(d.pergunta || "").trim()) return { aviso: "Escreva uma pergunta", tipo: "erro" };
    var bate = function (t) { var n = normal(t); return q.filter(function (w) { return n.indexOf(w) >= 0; }).length; };
    var res = [];
    (estado.decisoes || []).forEach(function (x) { var p = bate(x.titulo + " " + x.razao); if (p) res.push({ p: p + 1, cod: x.id, titulo: x.titulo, trecho: x.razao || "sem razão registrada", prov: x.prov, perna: "registros" }); });
    if (m.modo !== "nenhum" && m.instalada) (estado.documentos || []).forEach(function (x) { var p = bate(x.titulo + " " + x.resumo); if (p) res.push({ p: p, cod: x.id, titulo: x.titulo, trecho: x.resumo, prov: x.tipo === "reunião" ? "observado" : "doc", perna: x.tipo === "documento" ? "conhecimento" : "memória" }); });
    var ORDEM = { registros: 0, "memória": 1, conhecimento: 2 };
    res.sort(function (a, b) { return ORDEM[a.perna] - ORDEM[b.perna] || b.p - a.p; });
    m.teste = { pergunta: d.pergunta, resultados: res.slice(0, 5) };
    return { aviso: res.length ? plural(Math.min(res.length, 5), "resultado", "resultados") + " com fonte" : "Não consta" };
  });

  Proto.tela("cfg-memoria", {
    titulo: "Configurações · Memória",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Painel único", porque: "Modo, provedores, bancos e servidor numa página só, na ordem em que você decide: o que sai, quem processa, o que está guardado.", render: function (c) {
        return memoria(c, function (s, m) {
          return cartao(rotulo("Modo") + modosHtml(m)) + cartao(rotulo("Provedores por slot") + slotsHtml(m)) +
            '<div class="grid xl:grid-cols-2 gap-4 items-start">' + cartao(rotulo("Bancos") + bancosHtml(m)) + '<div class="flex flex-col gap-4">' + cartao(rotulo("Servidor") + servidorHtml(m)) + cartao(rotulo("Custo do mês") + custoHtml(m)) + "</div></div>" +
            cartao(rotulo("Testar a recuperação") + testeHtml(s, m));
        });
      } },
      b: { nome: "Abas", porque: "Cinco assuntos técnicos, um por aba: você abre só o que veio mexer e o resto não distrai.", render: function (c) {
        return memoria(c, function (s, m) {
          var abas = [["modo", "Modo"], ["provedores", "Provedores"], ["bancos", "Bancos"], ["servidor", "Servidor e custo"], ["testar", "Testar"]], aba = abas.some(function (x) { return x[0] === c.query.aba; }) ? c.query.aba : "modo";
          var corpo = { modo: modosHtml(m), provedores: slotsHtml(m), bancos: bancosHtml(m), servidor: servidorHtml(m) + '<div class="border-t border-line-soft pt-3">' + custoHtml(m) + "</div>", testar: testeHtml(s, m) }[aba];
          return '<div role="tablist" class="tabs tabs-box w-max max-w-full overflow-x-auto">' + abas.map(function (x) { return '<a role="tab" class="tab' + (x[0] === aba ? " tab-active" : "") + '" data-ir="#/cfg-memoria?aba=' + x[0] + '">' + e(x[1]) + "</a>"; }).join("") + "</div>" + cartao(corpo);
        });
      } },
      c: { nome: "Números no topo", porque: "Quatro números respondem se a memória está bem (modo, documentos, custo do mês, servidor); o detalhe fica abaixo para quando precisar.", render: function (c) {
        return memoria(c, function (s, m) {
          var st = [["Modo", m.modo, "#/cfg-memoria?alt=c"], ["Documentos", String(m.bancos[0].docs + m.bancos[1].docs), ""], ["Custo do mês", dinheiro(m.custo.mes), ""], ["Servidor", m.servidor.estado, ""]];
          return '<div class="stats stats-vertical sm:stats-horizontal bg-base-100 border border-base-300 w-full">' + st.map(function (x) { return '<div class="stat"><div class="stat-title">' + e(x[0]) + '</div><div class="stat-value text-2xl">' + e(x[1]) + "</div></div>"; }).join("") + "</div>" +
            cartao(rotulo("Testar a recuperação") + testeHtml(s, m)) + cartao(rotulo("Modo") + modosHtml(m, { semOk: true })) + cartao(rotulo("Provedores por slot") + slotsHtml(m, { semOk: true })) +
            '<div class="grid xl:grid-cols-2 gap-4 items-start">' + cartao(rotulo("Bancos") + bancosHtml(m)) + cartao(rotulo("Servidor") + servidorHtml(m) + '<div class="border-t border-line-soft pt-3">' + custoHtml(m) + "</div>") + "</div>";
        });
      } },
      d: { nome: "Pela cadeia do runtime", porque: "A memória só funciona se cada elo estiver de pé: detectar, instalar, iniciar, verificar. A cadeia vem primeiro, com Reparar ao lado.", render: function (c) {
        return memoria(c, function (s, m) {
          var ok = m.servidor.estado === "no ar";
          var cadeia = JOBS["mem-reparar"] ? jobHtml("mem-reparar") : '<ul class="steps steps-vertical lg:steps-horizontal w-full">' + RUNTIME.map(function (n) { return '<li class="step ' + (ok ? "step-success" : "") + '" data-content="' + (ok ? "✓" : "") + '"><span class="text-sm">' + e(n) + "</span></li>"; }).join("") + "</ul>";
          return cartao(titulo2("Cadeia do runtime", '<button class="btn btn-sm" data-acao="c1_mem_reparar">Reparar</button>') + cadeia + '<p class="text-xs text-muted">Servidor ' + e(m.servidor.versao) + " em " + e(m.servidor.porta) + ", só nesta máquina. Um servidor remoto não é permitido.</p>") +
            '<div class="grid xl:grid-cols-2 gap-4 items-start">' + cartao(rotulo("Modo") + modosHtml(m)) + cartao(rotulo("Custo do mês") + custoHtml(m)) + "</div>" +
            cartao(rotulo("Provedores por slot") + slotsHtml(m)) + cartao(rotulo("Bancos") + bancosHtml(m)) + cartao(rotulo("Testar a recuperação") + testeHtml(s, m));
        });
      } },
      e: { nome: "O teste primeiro", porque: "A pergunta que importa é “a memória lembra?”: você testa na hora; a configuração fica em blocos recolhidos.", render: function (c) {
        return memoria(c, function (s, m) {
          function bloco(t, sub, corpo, aberto) { return '<details class="collapse collapse-arrow bg-base-100 border border-base-300"' + (aberto ? " open" : "") + '><summary class="collapse-title"><span class="font-medium">' + e(t) + '</span> <span class="text-sm text-muted">· ' + e(sub) + '</span></summary><div class="collapse-content flex flex-col gap-3">' + corpo + "</div></details>"; }
          return cartao(titulo2("O que a memória lembra?") + testeHtml(s, m), "border-primary/40") +
            bloco("Modo", m.modo, modosHtml(m)) + bloco("Provedores", m.slots.filter(function (x) { return x.provedor; }).map(function (x) { return x.nome + ": " + x.provedor; }).join(" · "), slotsHtml(m)) +
            bloco("Bancos", (m.bancos[0].docs + m.bancos[1].docs) + " documentos · sync " + m.bancos[0].sync, bancosHtml(m)) + bloco("Servidor e custo", m.servidor.estado + " · " + dinheiro(m.custo.mes) + " no mês", servidorHtml(m) + custoHtml(m));
        });
      } }
    }
  });

  // ---------- Fontes (G-03, G-07, R4; tipos fechados: spec/07 §7) ----------
  // "Pasta de reuniões" e "notas" do pedido viram os tipos que existem: granola (reuniões) e drive-doc (caderno de notas).
  var TIPOS = [["gmail", "google"], ["gcal", "google"], ["drive", "google"], ["drive-doc", "google"], ["slack", "slack"], ["jira", "jira"], ["granola", "granola"], ["github", "git_repos"]];
  var NA_MUDANCA = { "drive-doc": true, github: true };
  function fonteEstado(f) {
    if (!B.ligada(f.ext)) return { nivel: "off", t: "parada: a extensão " + f.ext + " está desligada; volta ao religar" };
    if (!f.ligada) return { nivel: "off", t: "desligada por você" };
    if (f.falhas >= 2) return { nivel: "aviso", t: f.falhas + " falhas seguidas: " + f.erro };
    return { nivel: "ok", t: "ok · " + plural(f.lidos, "item", "itens") + " na última leitura" };
  }
  function tipoChip(f) { return '<span class="badge badge-sm badge-ghost font-mono">' + e(f.tipo) + "</span>"; }
  function botoesFonte(f, t) {
    t = t || "btn-xs"; var st = fonteEstado(f), j = "fonte-" + f.id, oc = rodando(j) ? " disabled" : "";
    if (st.nivel === "off" && !B.ligada(f.ext)) return '<a class="btn btn-ghost ' + t + '" data-ir="#/ext-instaladas">Extensões</a>';
    return (st.nivel === "aviso" ? '<button class="btn btn-primary ' + t + '" data-acao="c1_fonte_reconectar" data-id="' + e(f.id) + '"' + oc + ">Reconectar</button>" : f.ligada ? '<button class="btn ' + t + '" data-acao="c1_fonte_ler" data-id="' + e(f.id) + '"' + oc + ">Ler agora</button>" : "") +
      '<button class="btn btn-ghost ' + t + '" data-acao="c1_fonte_ligar" data-id="' + e(f.id) + '">' + (f.ligada ? "Desligar" : "Ligar") + "</button>";
  }
  function jobFonte(f) { return jobHtml("fonte-" + f.id, '<button class="btn btn-sm" data-acao="c1_fonte_reconectar" data-id="' + e(f.id) + '">Tentar de novo</button>'); }
  function novaFonte() {
    var tipos = TIPOS.filter(function (t) { return B.ligada(t[1]); });
    return '<form class="flex flex-col gap-2" data-acao="c1_fonte_add"><div class="grid sm:grid-cols-[auto_minmax(0,1fr)_auto_auto] gap-2 items-end">' +
      '<label class="flex flex-col gap-1"><span class="text-sm">Tipo</span><select class="select select-sm" name="tipo" id="c1-nova">' + tipos.map(function (t) { return '<option value="' + e(t[0]) + '">' + e(t[0]) + " · " + e(t[1]) + "</option>"; }).join("") + "</select></label>" +
      '<label class="flex flex-col gap-1"><span class="text-sm">O quê</span><input class="input input-sm w-full" name="alvo" placeholder="canal, pasta, projeto, caixa…"></label>' +
      '<label class="flex flex-col gap-1"><span class="text-sm">Janela</span><input class="input input-sm w-24" name="janela" value="7d" aria-describedby="c1-janela"></label><button class="btn btn-sm btn-primary">Acrescentar ' + B.kbd("n") + "</button></div>" +
      '<p class="text-xs text-muted" id="c1-janela">Os tipos são os das extensões de fonte ligadas. Primeira leitura: 7 dias, no máximo 14, com 2 h de sobreposição para não deixar buraco. drive-doc e github: leitura na mudança.</p></form>';
  }
  function regrasFontes() { return '<p class="text-xs text-muted">Só o que está aqui é lido, sem exceção; o Auto-sync não pode acrescentar nem mudar fontes. Duas falhas seguidas viram aviso em Saúde. A leitura usa o conector do seu agente: o Brain nunca entra no Google (Q-01).</p>'; }
  function cabFontes(s) { var n = R(s).fontes.filter(function (f) { return fonteEstado(f).nivel === "aviso"; }).length; return B.cabecalho("Fontes", "Uma linha por fonte que o agente pode ler. Só o que está aqui é lido." + (n ? " " + plural(n, "fonte precisa", "fontes precisam") + " de você." : "")); }
  function semFontes(onde) { return '<div class="rounded-box border border-dashed border-base-300 p-6 text-center flex flex-col gap-2"><p class="font-medium">Nenhuma fonte ainda</p><p class="text-sm text-muted">Sem fonte, o agente não lê nada. Acrescente a primeira ' + (onde || "abaixo") + ', ou deixe a configuração guiada sugerir as do seu agente.</p><a class="link text-sm" data-ir="#/wz-conectores">Configuração guiada</a></div>'; }
  function ferramentasHtml(f) {
    return '<ul class="flex flex-col">' + f.ferramentas.map(function (x, i) {
      return '<li><label class="label cursor-pointer gap-2 py-1"><input type="checkbox" class="checkbox checkbox-sm" data-acao="c1_fonte_ferramenta" data-id="' + e(f.id) + '" data-i="' + i + '"' + (x[1] ? " checked" : "") + (f.tipo === "github" ? " disabled" : "") + '><span class="text-sm">' + e(x[0]) + "</span></label></li>";
    }).join("") + "</ul>";
  }
  function fonteR(estado, id) { return R(estado).fontes.find(function (x) { return x.id === id; }); }
  function janelaOk(tipo, j) {
    if (NA_MUDANCA[tipo]) return "na mudança";
    var m = /^(\d+)([hdw])$/.exec(String(j || "").trim()); if (!m) return null;
    var dias = Number(m[1]) * (m[2] === "h" ? 1 / 24 : m[2] === "w" ? 7 : 1);
    return dias > 0 && dias <= 14 ? m[1] + m[2] : null;
  }

  Proto.acao("c1_fonte_reconectar", function (estado, d) { return reconectarFonte(estado, d.id); });
  Proto.acao("c1_fonte_ler", function (estado, d) {
    var f = fonteR(estado, d.id); if (!f) return {};
    job("fonte-" + f.id, "Ler agora: " + f.alvo, ["Pedir ao agente a leitura (janela " + f.janela + ")", "Guardar os originais", "Extrair para a Revisão"], { notas: { 0: "2 itens novos" }, fim: function (s) { var g = fonteR(s, d.id); if (g) { g.ultima = "agora"; g.lidos = 2; } return f.alvo + " lida agora"; } });
    return { aviso: "Lendo " + f.alvo };
  });
  Proto.acao("c1_fonte_ligar", function (estado, d) { var f = fonteR(estado, d.id); if (!f) return {}; f.ligada = !f.ligada; return { aviso: f.alvo + (f.ligada ? " ligada: entra na próxima leitura" : " desligada: fica guardada e parada") }; });
  Proto.acao("c1_fonte_del", function (estado, d) {
    var l = R(estado).fontes, i = l.findIndex(function (x) { return x.id === d.id; }); if (i < 0) return {};
    var f = l.splice(i, 1)[0]; estado.atividade.push({ hora: "agora", quem: "você", o_que: "Tirou a fonte " + f.alvo, detalhe: "o que já foi lido continua nos registros" });
    return { aviso: f.alvo + " tirada: não é mais lida. O que já foi lido continua" };
  });
  Proto.acao("c1_fonte_add", function (estado, d) {
    var t = TIPOS.find(function (x) { return x[0] === d.tipo; }); if (!t || !B.ligada(t[1])) return { aviso: "Esse tipo não está disponível: a extensão dele está desligada", tipo: "erro" };
    var alvo = String(d.alvo || "").trim(); if (!alvo) return { aviso: "Diga o que ler (canal, pasta, projeto…)", tipo: "erro" };
    var j = janelaOk(d.tipo, d.janela); if (!j) return { aviso: "Janela inválida: use algo como 12h, 3d ou 1w, no máximo 14 dias", tipo: "erro" };
    var l = R(estado).fontes; if (l.some(function (x) { return x.tipo === d.tipo && x.alvo.toLowerCase() === alvo.toLowerCase(); })) return { aviso: "Essa fonte já está na lista", tipo: "erro" };
    var f = { id: "s" + Date.now(), tipo: d.tipo, ext: t[1], alvo: alvo, janela: j, ultima: "nunca", lidos: 0, falhas: 0, ligada: true, erro: "", ferramentas: d.tipo === "github" ? [["lido pelo próprio Brain (fetch)", true]] : [["listar", true], ["ler", true]] };
    l.push(f);
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Acrescentou a fonte " + alvo, detalhe: d.tipo + " · janela " + j });
    return { aviso: d.tipo + " " + alvo + " acrescentada: a primeira leitura pega 7 dias" };
  });
  Proto.acao("c1_fonte_janela", function (estado, d) { var f = fonteR(estado, d.id); if (!f) return {}; var j = janelaOk(f.tipo, d.janela); if (!j) return { aviso: "Janela inválida: no máximo 14 dias (ex.: 12h, 3d, 1w)", tipo: "erro" }; f.janela = j; return { aviso: "Janela de " + f.alvo + ": " + j }; });
  Proto.acao("c1_fonte_ferramenta", function (estado, d) { var f = fonteR(estado, d.id); if (!f) return {}; var x = f.ferramentas[Number(d.i)]; if (!x) return {}; x[1] = !x[1]; return { aviso: (x[1] ? "O agente pode usar: " : "O agente não usa mais: ") + x[0] }; });

  Proto.tela("cfg-fontes", {
    titulo: "Configurações · Fontes",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela", porque: "Uma linha por fonte com janela, última leitura e estado: com oito fontes, a tabela mostra tudo sem rolar e o aviso salta na coluna.", render: function (c) {
        var s = c.estado, l = R(s).fontes;
        return cfg(c, "cfg-fontes", cabFontes(s) + avisoNovo(c, "wz-conectores") + (l.length ? '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Tipo</th><th>Fonte</th><th>Janela</th><th>Última leitura</th><th>Estado</th><th>Vem de</th><th></th></tr></thead><tbody>' +
          l.map(function (f) {
            var st = fonteEstado(f);
            return '<tr class="' + (st.nivel === "off" ? "opacity-60" : "") + '"><td>' + tipoChip(f) + '</td><td class="font-medium">' + e(f.alvo) + "</td><td>" + e(f.janela) + '</td><td class="whitespace-nowrap">' + e(f.ultima) + '</td><td><span class="flex items-start gap-2 min-w-40">' + ponto(st.nivel) + '<span class="text-sm">' + e(st.t) + "</span></span></td><td>" + extTag(f.ext) +
              '</td><td><div class="flex gap-1 justify-end">' + botoesFonte(f) + '<button class="btn btn-ghost btn-xs" data-acao="c1_fonte_del" data-id="' + e(f.id) + '">Tirar</button></div></td></tr>';
          }).join("") + "</tbody></table></div>" + l.map(jobFonte).join("") : semFontes()) + cartao(titulo2("Nova fonte") + novaFonte()) + regrasFontes());
      } },
      b: { nome: "Um cartão por fonte", porque: "Cada fonte com o que ela lê, as ferramentas que o agente pode usar e os botões dela; bom no celular.", render: function (c) {
        var s = c.estado, l = R(s).fontes;
        return cfg(c, "cfg-fontes", cabFontes(s) + avisoNovo(c, "wz-conectores") + (l.length ? '<div class="grid lg:grid-cols-2 gap-3">' + l.map(function (f) {
          var st = fonteEstado(f);
          return '<article class="card card-sm bg-base-100 border ' + (st.nivel === "aviso" ? "border-warning/60" : "border-base-300") + (st.nivel === "off" ? " opacity-70" : "") + '"><div class="card-body gap-2"><div class="flex flex-wrap items-center gap-2">' + ponto(st.nivel) + tipoChip(f) + '<h2 class="font-semibold flex-1">' + e(f.alvo) + "</h2>" + extTag(f.ext) + "</div>" +
            '<p class="text-sm">' + e(st.t) + '</p><p class="text-xs text-muted">janela ' + e(f.janela) + " · última leitura " + e(f.ultima) + "</p>" + rotulo("Ferramentas de leitura") + ferramentasHtml(f) + '<div class="flex flex-wrap gap-1">' + botoesFonte(f, "btn-sm") + "</div>" + jobFonte(f) + "</div></article>";
        }).join("") + "</div>" : semFontes()) + cartao(titulo2("Nova fonte") + novaFonte()) + regrasFontes());
      } },
      c: { nome: "Agrupada pela extensão", porque: "Cada tipo de fonte vem de uma extensão: agrupar mostra de onde vem cada leitura e o que para se você desligar uma.", render: function (c) {
        var s = c.estado, l = R(s).fontes, exts = [];
        l.forEach(function (f) { if (exts.indexOf(f.ext) < 0) exts.push(f.ext); });
        return cfg(c, "cfg-fontes", cabFontes(s) + avisoNovo(c, "wz-conectores") + cartao(titulo2("Nova fonte") + novaFonte()) + (l.length ? exts.map(function (x) {
          var g = l.filter(function (f) { return f.ext === x; });
          return cartao('<div class="flex flex-wrap items-center gap-2">' + extTag(x) + '<span class="text-sm text-muted flex-1">' + plural(g.length, "fonte", "fontes") + "</span>" + (B.ligada(x) ? "" : '<span class="badge badge-sm badge-ghost">desligada · fontes paradas</span>') + "</div>" +
            '<ul class="flex flex-col">' + g.map(function (f) {
              var st = fonteEstado(f);
              return '<li class="flex flex-col gap-2 py-2 border-t border-line-soft first:border-t-0"><div class="flex flex-wrap items-center gap-2">' + ponto(st.nivel) + tipoChip(f) + '<span class="font-medium">' + e(f.alvo) + '</span><span class="text-sm text-muted flex-1 min-w-40">' + e(f.janela) + " · " + e(f.ultima) + (st.nivel === "aviso" || st.nivel === "off" ? " · " + e(st.t) : "") + '</span><div class="flex gap-1">' + botoesFonte(f) + '<button class="btn btn-ghost btn-xs" data-acao="c1_fonte_del" data-id="' + e(f.id) + '">Tirar</button></div></div>' + jobFonte(f) + "</li>";
            }).join("") + "</ul>");
        }).join("") : semFontes("acima")) + regrasFontes());
      } },
      d: { nome: "Lista e detalhe", porque: "Para ajustar uma fonte: à direita a janela, as ferramentas que o agente pode usar e o último erro por inteiro.", render: function (c) {
        var s = c.estado, l = R(s).fontes, sel = l.find(function (f) { return f.id === c.query.fonte; }) || l.slice().sort(function (a, b) { return b.falhas - a.falhas; })[0];
        if (!sel) return cfg(c, "cfg-fontes", cabFontes(s) + avisoNovo(c, "wz-conectores") + semFontes() + cartao(titulo2("Nova fonte") + novaFonte()) + regrasFontes());
        var st = fonteEstado(sel);
        var lista = '<ul class="menu w-full bg-base-100 border border-base-300 rounded-box">' + l.map(function (f) {
          return '<li><a class="' + (f.id === sel.id ? "menu-active" : "") + '" data-ir="#/cfg-fontes?fonte=' + e(f.id) + '">' + ponto(fonteEstado(f).nivel) + '<span class="flex-1 min-w-0"><span class="block truncate">' + e(f.alvo) + '</span><span class="block text-xs opacity-70 font-mono">' + e(f.tipo) + "</span></span></a></li>";
        }).join("") + "</ul>";
        var det = cartao('<div class="flex flex-wrap items-center gap-2">' + ponto(st.nivel) + tipoChip(sel) + '<h2 class="text-lg font-semibold flex-1">' + e(sel.alvo) + "</h2>" + extTag(sel.ext) + "</div><p>" + e(st.t) + "</p>" +
          '<p class="text-sm text-muted">Última leitura ' + e(sel.ultima) + " · " + plural(sel.falhas, "falha seguida", "falhas seguidas") + "</p>" + '<div class="flex flex-wrap gap-1">' + botoesFonte(sel, "btn-sm") + '<button class="btn btn-ghost btn-sm" data-acao="c1_fonte_del" data-id="' + e(sel.id) + '">Tirar da lista</button></div>' + jobFonte(sel) +
          rotulo("Janela") + (NA_MUDANCA[sel.tipo] ? '<p class="text-sm">Na mudança: lida quando o original muda.</p>' : '<form class="flex gap-2" data-acao="c1_fonte_janela" data-id="' + e(sel.id) + '"><input class="input input-sm w-24" name="janela" value="' + e(sel.janela) + '" aria-label="Janela"><button class="btn btn-sm">Salvar</button><span class="text-xs text-muted self-center">ex.: 12h, 3d, 1w · no máximo 14 dias</span></form>') +
          rotulo("Ferramentas de leitura que o agente pode usar") + ferramentasHtml(sel));
        return cfg(c, "cfg-fontes", cabFontes(s) + avisoNovo(c, "wz-conectores") + '<div class="grid md:grid-cols-[minmax(0,1fr)_minmax(0,2fr)] gap-4 items-start">' + lista + det + "</div>" + cartao(titulo2("Nova fonte") + novaFonte()) + regrasFontes());
      } }
    }
  });

  // ---------- Repositórios (extensão git_repos; G-04, G-07) ----------
  function repoR(estado, id) { return R(estado).repos.find(function (x) { return x.id === id; }); }
  function botoesRepo(x, t) {
    t = t || "btn-xs"; var oc = rodando("repo-" + x.id) ? " disabled" : "";
    return (x.erro ? "" : '<button class="btn ' + t + '" data-acao="c1_repo_fetch" data-id="' + e(x.id) + '"' + oc + ">Buscar agora</button>") + '<button class="btn btn-ghost ' + t + '" data-acao="c1_repo_del" data-id="' + e(x.id) + '">Parar de acompanhar</button>';
  }
  function localizar(x) {
    return x.erro ? '<form class="flex flex-wrap items-center gap-2" data-acao="c1_repo_localizar" data-id="' + e(x.id) + '"><span class="text-sm text-error flex-1 min-w-48">' + e(x.erro) + '</span><input class="input input-sm w-64" name="caminho" placeholder="Onde está agora?" aria-label="Novo caminho"><button class="btn btn-sm btn-primary">Localizar</button></form>' : "";
  }
  function sinaisHtml(x) { return x.sinais.length ? '<ul class="flex flex-col gap-1">' + x.sinais.map(function (g) { return '<li class="flex flex-wrap items-center gap-2 text-sm"><span class="text-xs text-muted w-16">' + e(g.quando) + "</span><span>" + e(g.texto) + "</span>" + B.chip(g.cod) + "</li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhum sinal recente.</p>'; }
  function novoRepo() {
    return '<form class="flex flex-col gap-2" data-acao="c1_repo_add"><div class="flex flex-wrap items-end gap-2"><label class="flex flex-col gap-1 flex-1 min-w-48"><span class="text-sm">Caminho do clone ou worktree</span><input class="input input-sm w-full font-mono" name="caminho" id="c1-nova" placeholder="~/code/meu-projeto"></label><button class="btn btn-sm btn-primary">Adicionar repositório ' + B.kbd("n") + "</button></div>" +
      '<p class="text-xs text-muted">Precisa ser um clone ou worktree Git de verdade; nunca a pasta pessoal, a raiz ou a pasta de dados do Brain. No Windows, a pasta do Linux no WSL2.</p></form>';
  }
  function regrasRepos() { return '<p class="text-xs text-muted">Só busca (fetch): nunca puxa, mescla nem envia. Um PR mesclado ou um commit que cita uma tarefa ou um entregável vira sinal forte. A pasta nunca é dada como gravável a um agente sem supervisão.</p>'; }
  function semRepos() { return '<div class="rounded-box border border-dashed border-base-300 p-6 text-center"><p class="font-medium">Nenhum repositório acompanhado</p><p class="text-sm text-muted">Adicione um clone local para o Brain notar PRs mesclados e commits que citam suas tarefas.</p></div>'; }
  function repos(c, corpo) {
    if (!B.ligada("git_repos")) return cfg(c, "cfg-repos", B.cabecalho("Repositórios", "Extensão git_repos desligada.") + cartao("<p>A extensão Repositórios está desligada: esta seção some do menu e o passo 2 do Auto-sync é pulado. Os repositórios ficam guardados e voltam ao religar.</p>" + '<a class="btn btn-sm w-max" data-ir="#/ext-instaladas">Abrir Extensões</a>'));
    var s = c.estado, l = R(s).repos;
    return cfg(c, "cfg-repos", B.cabecalho("Repositórios", "Repositórios Git desta máquina que o Brain acompanha, só com fetch.", '<span class="badge badge-outline">extensão git_repos</span>') + corpo(s, l));
  }
  function bloqueado(caminho) {
    var p = caminho.replace(/\/+$/, "");
    if (!p || p === "~" || p === "/" || /^\/(Users|home)\/[^/]+$/.test(p)) return "nunca a pasta pessoal nem a raiz";
    if (/brain[^/]*\/?(data|dados)?$/i.test(p) || /Application Support\/Brain/i.test(p) || /\.brain\b/.test(p)) return "essa é a pasta de dados do Brain";
    if (/\/(Documents|Documentos|Downloads|Desktop|Mesa)$/i.test(p)) return "não é um clone nem worktree Git";
    return null;
  }
  Proto.acao("c1_repo_add", function (estado, d) {
    var cam = String(d.caminho || "").trim(); if (!cam) return { aviso: "Diga o caminho do repositório", tipo: "erro" };
    var b = bloqueado(cam); if (b) return { aviso: "Recusado: " + b, tipo: "erro" };
    var l = R(estado).repos; if (l.some(function (x) { return x.caminho === cam; })) return { aviso: "Esse repositório já é acompanhado", tipo: "erro" };
    var nome = cam.replace(/\/+$/, "").split("/").pop(), x = { id: "r" + Date.now(), nome: nome, caminho: cam, ramo: "main", ultimo: "nunca", novos: 0, erro: "", sinais: [] };
    l.push(x);
    estado.atividade.push({ hora: "agora", quem: "você", o_que: "Passou a acompanhar " + nome, detalhe: "só fetch · aparece também em Fontes como github" });
    job("repo-" + x.id, "Primeira busca de " + nome, ["Conferir que é um clone Git", "Buscar o ramo padrão (só fetch)", "Guardar o retrato dos commits"], { notas: { 1: "main" }, fim: function (s) { var y = repoR(s, x.id); if (y) { y.ultimo = "agora"; y.novos = 0; } return nome + " acompanhado"; } });
    return { aviso: nome + " adicionado · primeira busca começou" };
  });
  Proto.acao("c1_repo_fetch", function (estado, d) {
    var x = repoR(estado, d.id); if (!x) return {};
    job("repo-" + x.id, "Buscar " + x.nome, ["Buscar novidades (só fetch)", "Guardar o retrato dos commits novos", "Procurar códigos de tarefa e entregável"], {
      notas: { 0: "2 commits novos", 2: "nenhum código citado" }, fim: function (s) { var y = repoR(s, d.id); if (y) { y.ultimo = "agora"; y.novos += 2; } return x.nome + ": 2 commits novos"; } });
    return { aviso: "Buscando " + x.nome };
  });
  Proto.acao("c1_repo_del", function (estado, d) {
    var l = R(estado).repos, i = l.findIndex(function (x) { return x.id === d.id; }); if (i < 0) return {};
    var x = l.splice(i, 1)[0]; return { aviso: "Parou de acompanhar " + x.nome + ". Nada foi apagado do disco" };
  });
  Proto.acao("c1_repo_localizar", function (estado, d) {
    var x = repoR(estado, d.id); if (!x) return {}; var cam = String(d.caminho || "").trim(); if (!cam) return { aviso: "Diga onde a pasta está agora", tipo: "erro" };
    var b = bloqueado(cam); if (b) return { aviso: "Recusado: " + b, tipo: "erro" };
    x.caminho = cam; x.erro = ""; x.ultimo = "agora";
    return { aviso: x.nome + " encontrado em " + cam };
  });

  Proto.tela("cfg-repos", {
    titulo: "Configurações · Repositórios",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela", porque: "Repositório, caminho, ramo e última busca em colunas: o desenho original, direto.", render: function (c) {
        return repos(c, function (s, l) {
          return (l.length ? '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Repositório</th><th>Caminho</th><th>Ramo</th><th>Última busca</th><th></th></tr></thead><tbody>' + l.map(function (x) {
            return '<tr><td class="font-medium">' + ponto(x.erro ? "erro" : "ok") + " " + e(x.nome) + '</td><td class="font-mono text-xs">' + e(x.caminho) + "</td><td>" + e(x.ramo) + '</td><td class="whitespace-nowrap">' + e(x.ultimo) + (x.novos ? " · " + plural(x.novos, "commit novo", "commits novos") : "") + '</td><td><div class="flex gap-1 justify-end">' + botoesRepo(x) + "</div></td></tr>" +
              (x.erro ? '<tr><td colspan="5">' + localizar(x) + "</td></tr>" : "");
          }).join("") + "</tbody></table></div>" + l.map(function (x) { return jobHtml("repo-" + x.id); }).join("") : semRepos()) + cartao(novoRepo()) + regrasRepos();
        });
      } },
      b: { nome: "Cartões com os sinais", porque: "O que importa de um repositório é o que ele mudou nas suas tarefas: cada cartão mostra os sinais recentes com o código que eles citam.", render: function (c) {
        return repos(c, function (s, l) {
          return cartao(titulo2("Adicionar repositório") + novoRepo()) + (l.length ? '<div class="grid lg:grid-cols-2 gap-3">' + l.map(function (x) {
            return '<article class="card card-sm bg-base-100 border ' + (x.erro ? "border-error/50" : "border-base-300") + '"><div class="card-body gap-2"><div class="flex items-center gap-2">' + ponto(x.erro ? "erro" : "ok") + '<h2 class="font-semibold flex-1">' + e(x.nome) + '</h2><span class="badge badge-sm badge-ghost">' + e(x.ramo) + "</span></div>" +
              '<p class="font-mono text-xs text-muted">' + e(x.caminho) + '</p><p class="text-sm">última busca ' + e(x.ultimo) + (x.novos ? " · " + plural(x.novos, "commit novo", "commits novos") : "") + "</p>" + localizar(x) + rotulo("Sinais fortes") + sinaisHtml(x) +
              '<div class="flex flex-wrap gap-1">' + botoesRepo(x, "btn-sm") + "</div>" + jobHtml("repo-" + x.id) + "</div></article>";
          }).join("") + "</div>" : semRepos()) + regrasRepos();
        });
      } },
      c: { nome: "Lista curta e formulário ao lado", porque: "Poucos repositórios cabem numa lista enxuta; adicionar fica sempre à vista, à direita.", render: function (c) {
        return repos(c, function (s, l) {
          return '<div class="grid xl:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start">' + cartao(l.length ? '<ul class="flex flex-col">' + l.map(function (x) {
            return '<li class="flex flex-col gap-2 py-2 border-t border-line-soft first:border-t-0"><div class="flex flex-wrap items-center gap-2">' + ponto(x.erro ? "erro" : "ok") + '<span class="font-medium">' + e(x.nome) + '</span><span class="font-mono text-xs text-muted flex-1 min-w-40 truncate">' + e(x.caminho) + '</span><span class="text-xs text-muted">' + e(x.ultimo) + '</span><div class="flex gap-1">' + botoesRepo(x) + "</div></div>" + localizar(x) + jobHtml("repo-" + x.id) + "</li>";
          }).join("") + "</ul>" : semRepos()) + cartao(titulo2("Adicionar repositório") + novoRepo() + regrasRepos(), "xl:sticky xl:top-4") + "</div>";
        });
      } },
      d: { nome: "Sinais primeiro", porque: "Começa pelo que os repositórios disseram (PRs mesclados que citam tarefas); a lista de repositórios vem depois, compacta.", render: function (c) {
        return repos(c, function (s, l) {
          var sinais = []; l.forEach(function (x) { x.sinais.forEach(function (g) { sinais.push({ r: x.nome, g: g }); }); });
          return cartao(titulo2("Sinais fortes recentes") + (sinais.length ? '<ul class="flex flex-col">' + sinais.map(function (z) { return '<li class="flex flex-wrap items-center gap-2 py-1.5 border-t border-line-soft first:border-t-0"><span class="text-xs text-muted w-16">' + e(z.g.quando) + '</span><span class="badge badge-sm badge-ghost">' + e(z.r) + "</span><span>" + e(z.g.texto) + "</span>" + B.chip(z.g.cod) + "</li>"; }).join("") + "</ul>" : semFonte("Nenhum sinal ainda.")) +
            '<p class="text-xs text-muted">Com sinal forte, o agente fecha sozinho o que pode ser desfeito (D-01); o resto vira proposta na Revisão.</p>') +
            cartao(titulo2("Repositórios", '<span class="text-sm text-muted">' + plural(l.length, "acompanhado", "acompanhados") + "</span>") + (l.length ? '<ul class="flex flex-col">' + l.map(function (x) {
              return '<li class="flex flex-col gap-1 py-2 border-t border-line-soft first:border-t-0"><div class="flex flex-wrap items-center gap-2">' + ponto(x.erro ? "erro" : "ok") + '<span class="font-medium flex-1">' + e(x.nome) + '</span><span class="text-xs text-muted">' + e(x.ultimo) + "</span>" + botoesRepo(x) + "</div>" + localizar(x) + jobHtml("repo-" + x.id) + "</li>";
            }).join("") + "</ul>" : semRepos()) + '<div class="border-t border-line-soft pt-3">' + novoRepo() + "</div>") + regrasRepos();
        });
      } }
    }
  });

  // As ações desta parte não levam a página para o topo (o motor rola ao redesenhar): voltam para onde você estava.
  Object.keys(Proto.acoes).filter(function (k) { return k.indexOf("c1_") === 0; }).forEach(function (k) {
    var fn = Proto.acoes[k];
    Proto.acoes[k] = function (s, d) {
      var y = window.scrollY || 0, r = fn(s, d) || {};
      if (!r.ir && y && window.scrollTo) setTimeout(function () { window.scrollTo(0, y); }, 0);
      return r;
    };
  });

  // Tecla n: nova fonte (Fontes) / adicionar repositório (Repositórios). Fora de campos de texto.
  document.addEventListener("keydown", function (ev) {
    if (ev.key !== "n" || ev.metaKey || ev.ctrlKey || ev.altKey) return;
    var tag = ev.target && ev.target.tagName; if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;
    var t = Proto.rota().tela; if (t !== "cfg-fontes" && t !== "cfg-repos") return;
    var el = document.getElementById("c1-nova"); if (el) { ev.preventDefault(); el.scrollIntoView({ block: "center" }); el.focus(); }
  });
})();
