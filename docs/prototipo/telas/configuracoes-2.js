// Configurações, parte 2 (prefixo c2): Conexões, Portas, Privacidade, Backup e restaurar, Atualização e Novidades,
// Sugestões, Aparência e Instância. As 16 seções dividem o mesmo submenu (o mesmo de configuracoes-1.js); as versões
// de cada tela mudam só a estrutura do conteúdo (cartões, tabela, lista e detalhe, passos, grupos), com os mesmos dados.
// Regras: portas J-01..J-09 e spec/06 (1 Foco, 3 Exportações, 4 Backup, 6 Pastas de oportunidade, 7 Sugestões; a 2 e a 5
// do Brain 2 caíram), O-07 (religar uma extensão devolve o estado ligado das portas dela), D-10 (o Auto-sync nunca
// aprova), Q-01/ADR-0007 (o Brain nunca entra no Google: tudo pelo conector do agente), Q-02 (GitHub App "Brain (BVLCQ)"
// com código de dispositivo), J-07/H-06/Q-28 (um gateway Outbound; o servidor de memória é só local), N-06 (extensão
// nativa local: garantias suspensas, atualização a religa uma a uma), N-12 e C-11/J-04 (backup local; o Drive vem por
// uma pasta do Google Drive para desktop), B-08/B-15 (atualização com volta automática; Novidades em uma frase),
// E-12 (job ao vivo que nunca trava a tela), E-19 (vazio que ensina), Q-12 (instalar como app), O-09 (teclas de número
// editáveis), B-09/B-10/C-08/O-04/O-08 (Instância, Brain 2, "Mostrar na pasta"), N-10 (mesmo comportamento por SO).
(function () {
  "use strict";
  var e = Proto.esc;
  var KTEMA = "prototipo:brain:tema";

  // ---------- dados de exemplo (só chaves novas) ----------
  var DEMO = {
    conexoes: {
      agente: "Claude Code",
      google: { sondado: "hoje, 09:12", ferramentas: [
        { nome: "Gmail", tem: true, usada: "fonte gmail", nota: "" },
        { nome: "Agenda", tem: true, usada: "fonte gcal · porta 1 Foco", nota: "" },
        { nome: "Drive", tem: true, usada: "fonte drive · porta 3 (destino Drive) · porta 6", nota: "cria arquivos, mas não reescreve o conteúdo de um arquivo: a exportação HTML vai por uma pasta do Google Drive para desktop" },
        { nome: "Docs", tem: true, usada: "one-pagers da porta 6 · exportação Markdown como Doc", nota: "" }] },
      github: { conectado: true, conta: "voce-demo", desde: -12, codigo: "" }
    },
    portas: [
      { id: "foco", n: 1, nome: "Foco na agenda", faz: "Cria os blocos de foco da semana na sua agenda.", via: "Google, pelo seu agente (Agenda)", google: true,
        aprovacao: "o plano exato, a cada semana", registro: "FOCUS-####", desfazer: "apaga os blocos que ela criou", nao_volta: "um bloco que você editou na agenda não volta ao que era", ext: "focus", ligada: false, grupo: "google" },
      { id: "exportar", n: 3, nome: "Exportações para o Drive", faz: "Grava relatórios e a pasta de cada objetivo também numa pasta do Drive.", via: "Google, pelo seu agente (Drive e Docs)", google: true,
        aprovacao: "o arquivo exato, a cada exportação", registro: "PUB-####", desfazer: "volta a versão anterior (revisão no Drive)", nao_volta: "quem já baixou a versão antiga fica com ela", ext: "google", ligada: false, grupo: "google" },
      { id: "backup", n: 4, nome: "Backup", faz: "Copia o Brain para a pasta de backup, toda semana e quando você pede.", via: "esta máquina (uma pasta do Drive para desktop sobe sozinha)", google: false,
        aprovacao: "nenhuma: não sai da máquina", registro: "brain-backup-*", desfazer: "restaurar troca de pasta e guarda a anterior", nao_volta: "nada: a pasta anterior fica guardada", ext: null, ligada: true, grupo: "local" },
      { id: "pastas", n: 6, nome: "Pastas de oportunidade", faz: "Cria e mantém uma pasta e um one-pager no Drive para cada oportunidade.", via: "Google, pelo seu agente (Drive e Docs)", google: true,
        aprovacao: "uma vez, ao ligar; fechar e renomear pedem você", registro: "aba Drive da OPP-####", desfazer: "tira da lixeira ou tira o prefixo [Done]", nao_volta: "nada é apagado de vez", ext: "opportunity_drive", ligada: true, grupo: "google", raiz: "Forno & Farinha › Oportunidades" },
      { id: "sugestoes", n: 7, nome: "Sugestões", faz: "Abre issues no GitHub público do Brain, sem dado seu.", via: "GitHub App Brain (BVLCQ), só issues de BVLCQ/Brain", google: false,
        aprovacao: "o texto exato de cada issue", registro: "FB-####", desfazer: "comenta e fecha a issue", nao_volta: "quem já leu a issue viu o texto", ext: null, ligada: true, grupo: "github" }
    ],
    historico: [
      { id: "R1", porta: "pastas", quando: "hoje, 08:40", o_que: "One-pager OPP-0001 atualizado (Resumo)", digest: "9c1e44a0", desfeito: false },
      { id: "R2", porta: "backup", quando: "há 9 dias", o_que: "Backup semanal gravado e verificado (48 MB)", digest: "", desfeito: false },
      { id: "R3", porta: "sugestoes", quando: "há 5 dias", o_que: "Issue 142 aberta: [Bug] Ir para não acha tarefa pelo número curto", digest: "51f0b2c3", desfeito: false },
      { id: "R4", porta: "pastas", quando: "há 9 dias", o_que: "Pasta OPP-0003: Conciliação automática do caixa criada", digest: "e07a19d4", desfeito: false }
    ],
    privacidade: {
      memoria_local: true,
      destinos: [
        { id: "memoria", destino: "Servidor de memória (Hindsight)", host: "127.0.0.1:8890", vai: "texto do seu vault, para indexar", sai: false, n30: 214, liberado: "sempre local: o propósito memory.server recusa qualquer host remoto", grupo: "local", ext: "hindsight", proposito: "memory.server", inativo: false },
        { id: "embeddings", destino: "Embeddings no LM Studio", host: "127.0.0.1:1234", vai: "trechos de texto, para virar vetores", sai: false, n30: 1380, liberado: "memória no modo embed, local", grupo: "local", ext: "hindsight", proposito: "memory.embeddings", inativo: false },
        { id: "llm", destino: "Extração por LLM", host: "nenhum enquanto o modo completo estiver desligado", vai: "texto do vault, para extrair fatos", sai: true, n30: 0, liberado: "só no modo de memória completo, com ok digitado", grupo: "consentimento", ext: "hindsight", proposito: "memory.llm", inativo: true },
        { id: "github", destino: "GitHub", host: "api.github.com", vai: "sugestões e bugs, sem dado seu", sai: true, n30: 2, liberado: "porta 7 Sugestões", grupo: "porta", ext: null, proposito: "door.github", inativo: false },
        { id: "atualizacoes", destino: "Atualizações do Brain", host: "github.com/BVLCQ/Brain/releases", vai: "só a pergunta: qual a versão mais nova?", sai: true, n30: 30, liberado: "sempre", grupo: "sempre", ext: null, proposito: "update.check", inativo: false },
        { id: "google", destino: "Google, pelo seu agente", host: "o conector Google do agente", vai: "blocos de foco, exportações, pastas e one-pagers", sai: true, n30: 3, liberado: "portas 1, 3 e 6", grupo: "porta", ext: "google", proposito: "door.agent", inativo: false },
        { id: "agente", destino: "Seu agente (Claude Code)", host: "o provedor do agente", vai: "o que ele ler no Brain para trabalhar", sai: true, n30: -1, liberado: "você escolheu o agente", grupo: "agente", ext: null, proposito: "agent", inativo: false }
      ],
      consentimentos: [
        { id: "CONS-3", o_que: "Porta 7 · Sugestões ligada", quando: -12, como: "ligada por você", porta: "sugestoes" },
        { id: "CONS-2", o_que: "Porta 6 · Pastas de oportunidade ligada", quando: -9, como: "aprovada uma vez, ao ligar (J-05)", porta: "pastas" },
        { id: "CONS-1", o_que: "Memória no modo embed: tudo nesta máquina", quando: -14, como: "ok digitado", porta: "" }
      ],
      chamadas: [
        { id: "C5", quando: "hoje, 09:12", destino: "memoria", o_que: "busca de 3 trechos para Perguntar ao Brain", sai: false },
        { id: "C4", quando: "hoje, 09:01", destino: "github", o_que: "feedback sync leu 2 issues", sai: true },
        { id: "C3", quando: "hoje, 08:40", destino: "google", o_que: "porta 6 · one-pager OPP-0001 · digest 9c1e44a0", sai: true },
        { id: "C2", quando: "hoje, 06:00", destino: "atualizacoes", o_que: "versão mais nova: 3.0.1", sai: true },
        { id: "C1", quando: "ontem, 22:10", destino: "embeddings", o_que: "48 trechos novos viraram vetores", sai: false }
      ]
    },
    dev_local: { nome: "meu-painel", ligada: true, erro: "" },
    backup: { pasta: "~/Library/Application Support/Brain/backups", dia: "domingo", hora: "03:00", manter: 8, seq: 5, restaurado: null,
      copias: [
        { id: "b5", dia: -9, mb: 48, como: "semanal" }, { id: "b4", dia: -13, mb: 48, como: "sob demanda" },
        { id: "b3", dia: -16, mb: 47, como: "semanal" }, { id: "b2", dia: -23, mb: 46, como: "semanal" }, { id: "b1", dia: -30, mb: 45, como: "semanal" }] },
    atualizacao: { atual: "3.0.0", nova: "3.0.1", checado: "hoje, 06:00, pelo Auto-sync",
      versoes: [
        { v: "3.0.1", frase: "O Foco agora respeita os intervalos de almoço dos seus turnos.", mudancas: ["Foco: o planejador pula as pausas declaradas no turno.", "Saúde: a checagem da memória mostra a porta do servidor.", "Ir para: acha uma tarefa pelo número curto."] },
        { v: "3.0.0", frase: "Extensões: ligue só o que você usa.", mudancas: ["12 extensões oficiais, cada uma liga e desliga sem perder dados.", "Portas novas: cada escrita para fora é aprovada, registrada e tem Desfazer.", "Instalar como app, com janela própria."] }] },
    sugestoes: {
      rascunho: { tipo: "Sugestão", titulo: "Foco respeitar intervalos de almoço",
        texto: "Quando o turno tem pausa, o plano de foco coloca bloco no meio dela.\nExemplo: turno das 07:00 às 15:00 com almoço às 11:30.\nQuem reportou: heitor-demo@example.com\nSugestão: pular a pausa ao montar os blocos." },
      guarda: null, seq: 3,
      enviadas: [
        { id: "FB-0003", tipo: "Bug", titulo: "Ir para não acha tarefa pelo número curto", issue: 142, estado: "aberta", dia: -5 },
        { id: "FB-0002", tipo: "Sugestão", titulo: "Atalho para duplicar uma tarefa", issue: 131, estado: "fechada · concluída", dia: -20 }] },
    teclas: { inicio: "1", tarefas: "2", revisao: "3", planejamento: "4", portfolio: "5", documentos: "6", pessoas: "7", foco: "8", relatorios: "9", decisoes: "", conquistas: "", linha: "", "cfg-visao": "" },
    app: { instalado: true, navegador: "Chrome" },
    instancia: { versao: "3.0.0", so: "mac", mcp: "brain", endereco: "http://127.0.0.1:8790", brain2: { trocado: -15, pasta: "~/Library/Application Support/Brain 2", voltou: false }, desinstalado: null },
    jobs: {}
  };
  // A instalação nova (Ver como › Primeira vez): nada conectado, todas as portas desligadas, nada saiu da máquina.
  var NOVO = JSON.parse(JSON.stringify(DEMO));
  NOVO.conexoes.google.sondado = "";
  NOVO.conexoes.google.ferramentas.forEach(function (f) { f.tem = null; });
  NOVO.conexoes.github = { conectado: false, conta: "", desde: 0, codigo: "" };
  NOVO.portas.forEach(function (p) { p.ligada = false; delete p.raiz; });
  NOVO.historico = [];
  NOVO.privacidade.destinos.forEach(function (d) { d.n30 = d.id === "agente" ? -1 : 0; });
  NOVO.privacidade.consentimentos = [];
  NOVO.privacidade.chamadas = [];
  NOVO.dev_local = null;
  NOVO.backup.copias = []; NOVO.backup.seq = 0;
  NOVO.atualizacao.nova = ""; NOVO.atualizacao.checado = "";
  NOVO.sugestoes = { rascunho: { tipo: "Sugestão", titulo: "", texto: "" }, guarda: null, seq: 0, enviadas: [] };
  NOVO.app.instalado = false;
  NOVO.instancia.brain2 = null;
  Object.assign(window.DADOS_INICIAIS, { c2_demo: DEMO, c2_novo: NOVO });

  // ---------- base ----------
  function novo(s) { return !!(s.sessao && s.sessao.pessoa_id === "primeira-vez"); }
  function M(s) { var k = novo(s) ? "c2_novo" : "c2_demo"; if (!s[k]) s[k] = Proto.copiar(window.DADOS_INICIAIS[k]); if (!s[k].jobs) s[k].jobs = {}; return s[k]; }
  function ativ(s, quem, o_que, detalhe) { (s.atividade = s.atividade || []).push({ hora: "agora", quem: quem, o_que: o_que, detalhe: detalhe }); }
  function iso(n) { var d = new Date(); d.setHours(12, 0, 0, 0); d = new Date(d.getTime() + n * 86400000); return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"); }
  function digest(t) { var h = 0; t = String(t); for (var i = 0; i < t.length; i++) h = ((h << 5) - h + t.charCodeAt(i)) | 0; return ("00000000" + (h >>> 0).toString(16)).slice(-8); }
  function portaLigada(m, id) { var p = m.portas.find(function (x) { return x.id === id; }); return !!(p && p.ligada); }
  // O registro de saída (J-07): toda chamada pelo Outbound entra em Privacidade, com destino e propósito.
  function saiu(m, destino, o_que) {
    var pv = m.privacidade, d = pv.destinos.find(function (x) { return x.id === destino; });
    if (d && d.n30 >= 0) d.n30 += 1;
    pv.chamadas.unshift({ id: "C" + (pv.chamadas.length + 10), quando: "agora", destino: destino, o_que: o_que, sai: !!(d && d.sai) });
  }
  function nomeExt(s, ext) { var x = (s.extensoes || []).find(function (y) { return y.id === ext; }); return x ? x.nome : ext; }
  function origem(s, ext) { return ext ? '<span class="badge badge-sm badge-soft badge-info">' + e(nomeExt(s, ext)) + "</span>" : '<span class="badge badge-sm badge-ghost">Core</span>'; }
  function ponto(cor) { return '<span class="status status-' + cor + '"></span>'; }
  function rotulo(t) { return '<p class="text-xs uppercase tracking-wider text-muted">' + e(t) + "</p>"; }
  function cartao(titulo, corpo, extra, direita) {
    return '<section class="card card-border bg-base-100 ' + (extra || "") + '"><div class="card-body gap-3">' +
      (titulo ? '<div class="flex flex-wrap items-center gap-2"><h2 class="card-title text-base flex-1">' + e(titulo) + "</h2>" + (direita || "") + "</div>" : "") + corpo + "</div></section>";
  }
  function kv(linhas) {
    return '<dl class="grid grid-cols-[auto_minmax(0,1fr)] gap-x-4 gap-y-1 text-sm">' + linhas.map(function (l) {
      return '<dt class="text-muted">' + e(l[0]) + "</dt><dd>" + (l[2] ? l[1] : e(l[1])) + "</dd>";
    }).join("") + "</dl>";
  }

  // ---------- o submenu comum das 16 seções ----------
  var SECOES = [["cfg-visao", "Visão geral"], ["cfg-saude", "Saúde"], ["cfg-perfil", "Perfil"], ["cfg-rotina", "Rotina e Auto-sync"],
    ["cfg-agentes", "Agentes"], ["cfg-memoria", "Memória", "hindsight"], ["cfg-fontes", "Fontes"], ["cfg-repos", "Repositórios", "git_repos"],
    ["cfg-conexoes", "Conexões"], ["cfg-portas", "Portas"], ["cfg-privacidade", "Privacidade"], ["cfg-backup", "Backup e restaurar"],
    ["cfg-atualizacao", "Atualização e Novidades"], ["cfg-sugestoes", "Sugestões"], ["cfg-aparencia", "Aparência"], ["cfg-instancia", "Instância"]];
  // O mesmo markup de configuracoes-1.js: menu-sm numa coluna w-56 (lg+) e abas roláveis no celular.
  function submenu(ativo) {
    var vis = SECOES.filter(function (x) { return B.ligada(x[2]); }).concat([null, ["ext-instaladas", "Extensões"]]);
    var lg = vis.map(function (x) {
      return x ? '<li><a class="' + (x[0] === ativo ? "menu-active" : "") + '" href="#/' + e(x[0]) + '" data-ir="#/' + e(x[0]) + '">' + e(x[1]) + "</a></li>" : '<li class="menu-title border-t border-base-300 mt-1 pt-1"></li>';
    }).join("");
    var tel = vis.filter(Boolean).map(function (x) {
      return '<a role="tab" class="tab whitespace-nowrap' + (x[0] === ativo ? " tab-active" : "") + '" href="#/' + e(x[0]) + '" data-ir="#/' + e(x[0]) + '">' + e(x[1]) + "</a>";
    }).join("");
    return '<nav aria-label="Seções de Configurações" class="lg:w-56 shrink-0">' +
      '<div class="lg:hidden overflow-x-auto -mx-4 px-4"><div role="tablist" class="tabs tabs-border tabs-sm flex-nowrap w-max">' + tel + "</div></div>" +
      '<ul class="menu menu-sm hidden lg:flex w-full bg-base-100 border border-base-300 rounded-box lg:sticky lg:top-4">' +
      '<li class="menu-title text-2xs uppercase tracking-wider">Configurações</li>' + lg + "</ul></nav>";
  }
  function secao(c, id, titulo, sub, acoes, corpo) {
    vencidos(c.estado); relogio();
    return B.moldura(c, "cfg-visao", '<div class="flex flex-col lg:flex-row gap-4 lg:gap-6">' + submenu(id) +
      '<div class="flex-1 min-w-0">' + B.cabecalho(titulo, sub, acoes) + corpo + "</div></div>", { largura: "max-w-7xl" });
  }

  // ---------- jobs ao vivo (E-12): passos que resolvem em ✓, sem travar a tela ----------
  function andamento(j) { return j.pronto ? j.passos.length : Math.min(j.passos.length, Math.floor((Date.now() - j.inicio) / (j.ms || 900))); }
  function rodando(s) { return ["c2_demo", "c2_novo"].some(function (k) { var m = s[k]; return m && m.jobs && Object.keys(m.jobs).some(function (x) { return !m.jobs[x].pronto; }); }); }
  function iniciar(s, chave, titulo, passos, fim, dados) {
    var m = M(s), j = m.jobs[chave];
    if (j && !j.pronto) return false;
    m.jobs[chave] = { titulo: titulo, passos: passos, inicio: Date.now(), ms: 900, fim: fim, dados: dados || {}, pronto: false, resultado: "" };
    relogio();
    return true;
  }
  function vencidos(s) {
    var fins = [];
    ["c2_demo", "c2_novo"].forEach(function (k) {
      var m = s[k]; if (!m || !m.jobs) return;
      Object.keys(m.jobs).forEach(function (x) {
        var j = m.jobs[x];
        if (!j.pronto && andamento(j) >= j.passos.length) { j.pronto = true; if (FIM[j.fim]) FIM[j.fim](s, m, j); ativ(s, "Brain", j.titulo + ": pronto", j.resultado || ""); fins.push(j); }
      });
    });
    if (fins.length) Proto.salvar();
    return fins;
  }
  var relogioId = null;
  function relogio() {
    if (relogioId || !Proto.estado || !rodando(Proto.estado)) return;
    relogioId = setTimeout(function () { relogioId = null; tique(); }, 450);
  }
  function tique() {
    var s = Proto.estado; if (!s) return;
    var fins = vencidos(s);
    if (fins.length) {
      var foco = document.activeElement, digitando = foco && /^(INPUT|TEXTAREA|SELECT)$/.test(foco.tagName);
      if (document.querySelector("[data-c2-job]")) {
        if (digitando) patch(s); else { var y = window.scrollY || 0; Proto.render(); window.scrollTo(0, y); }
      }
      fins.forEach(function (j) { Proto.aviso(j.titulo + ": pronto"); });
    } else patch(s);
    relogio();
  }
  function patch(s) {
    Array.prototype.forEach.call(document.querySelectorAll("[data-c2-job]"), function (el) {
      var j = M(s).jobs[el.dataset.c2Job]; if (j) el.innerHTML = jobCorpo(j, el.dataset.c2Job);
    });
  }
  function jobCorpo(j, chave) {
    var i = andamento(j);
    return '<div class="rounded-box border border-base-300 bg-base-100 p-3 flex flex-col gap-2"><div class="flex flex-wrap items-center gap-2"><span class="font-semibold flex-1">' + e(j.titulo) + "</span>" +
      (j.pronto ? '<span class="badge badge-sm badge-soft badge-success">pronto</span><button class="btn btn-ghost btn-xs" data-acao="c2_job_fechar" data-chave="' + e(chave) + '">Fechar</button>' : '<span class="badge badge-sm badge-soft badge-info">rodando</span>') + "</div>" +
      '<ul class="flex flex-col gap-1 text-sm">' + j.passos.map(function (p, k) {
        var nome = typeof p === "string" ? p : p[0], nota = typeof p === "string" ? "" : p[1];
        var ic = k < i ? '<span class="text-success w-4 shrink-0">✓</span>' : k === i ? '<span class="loading loading-spinner loading-xs w-4 shrink-0"></span>' : '<span class="text-muted w-4 shrink-0">·</span>';
        return '<li class="flex flex-wrap items-center gap-2">' + ic + '<span class="' + (k > i ? "text-muted" : "") + '">' + e(nome) + "</span>" + (nota && k < i ? '<span class="text-xs text-warning">' + e(nota) + "</span>" : "") + "</li>";
      }).join("") + "</ul>" +
      (j.pronto ? (j.resultado ? '<p class="text-sm">' + e(j.resultado) + "</p>" : "") : '<p class="text-xs text-muted">Pode sair desta tela: o trabalho continua e avisa em Atividade.</p>') + "</div>";
  }
  function job(s, chave) { var j = M(s).jobs[chave]; return j ? '<div data-c2-job="' + e(chave) + '">' + jobCorpo(j, chave) + "</div>" : ""; }
  function emCurso(s, chave) { var j = M(s).jobs[chave]; return !!(j && !j.pronto); }

  // O que cada job faz ao terminar (roda uma vez; também depois de recarregar a página).
  var FIM = {
    sondar: function (s, m, j) {
      m.conexoes.google.sondado = "agora"; m.conexoes.google.ferramentas.forEach(function (f) { f.tem = true; }); saiu(m, "agente", "sondou as ferramentas do conector Google");
      j.resultado = "Gmail, Agenda, Drive e Docs encontrados. O Drive cria arquivos mas não reescreve conteúdo: a exportação HTML vai por uma pasta do Google Drive para desktop.";
    },
    github: function (s, m, j) {
      m.conexoes.github = { conectado: true, conta: "voce-demo", desde: 0, codigo: "" }; saiu(m, "github", "conexão pelo código de dispositivo");
      j.resultado = "GitHub conectado pelo app Brain (BVLCQ). O token só alcança as issues de BVLCQ/Brain.";
    },
    github_teste: function (s, m, j) { saiu(m, "github", "teste da conexão (só leitura)"); j.resultado = "Tudo certo: o token só alcança as issues de BVLCQ/Brain."; },
    porta_teste: function (s, m, j) { saiu(m, "google", j.titulo.toLowerCase() + " · só leitura"); j.resultado = "As ferramentas desta porta respondem. Nada foi escrito: o teste só lê."; },
    backup: function (s, m, j) {
      var b = m.backup; b.seq += 1;
      b.copias.unshift({ id: "b" + b.seq, dia: 0, mb: 49, como: "sob demanda" });
      var sobra = b.copias.length - b.manter;
      if (sobra > 0) b.copias = b.copias.slice(0, b.manter);
      m.historico.unshift({ id: "R" + (m.historico.length + 10), porta: "backup", quando: "agora", o_que: "Backup sob demanda gravado e verificado (49 MB)", digest: "", desfeito: false });
      j.resultado = "Cópia gravada e verificada (49 MB)." + (sobra > 0 ? " A mais antiga saiu, para manter as " + b.manter + " mais novas (só arquivos brain-backup-*)." : "");
    },
    restaurar: function (s, m, j) {
      m.backup.restaurado = { id: j.dados.id, nome: j.dados.nome, anterior: "dados-ate-" + iso(0) };
      j.resultado = "Restaurado de " + j.dados.nome + ". A pasta anterior ficou guardada como dados-ate-" + iso(0) + ".";
    },
    procurar: function (s, m, j) {
      var a = m.atualizacao; a.checado = "agora, por você"; saiu(m, "atualizacoes", "perguntou a versão mais nova");
      if (a.atual === "3.0.0") { a.nova = "3.0.1"; j.resultado = "A 3.0.1 está disponível."; } else { a.nova = ""; j.resultado = "Você já está na versão mais nova (" + a.atual + ")."; }
    },
    atualizar: function (s, m, j) {
      var a = m.atualizacao; saiu(m, "atualizacoes", "baixou a " + (a.nova || a.atual)); a.atual = a.nova || a.atual; a.nova = "";
      if (m.dev_local && m.dev_local.ligada) { m.dev_local.ligada = false; m.dev_local.erro = "não carrega na " + a.atual + ": usa um nome do Core que mudou"; }
      j.resultado = "Brain " + a.atual + " no ar. As extensões oficiais vieram junto." + (m.dev_local && m.dev_local.erro ? " A extensão local " + m.dev_local.nome + " ficou desligada: veja o erro." : "");
    },
    publicar: function (s, m, j) {
      var g = m.sugestoes, d = j.dados; saiu(m, "github", "abriu a issue de " + d.id + " · digest " + d.digest);
      var n = g.enviadas.reduce(function (x, f) { return Math.max(x, f.issue || 0); }, 142) + 1;
      g.enviadas.unshift({ id: d.id, tipo: d.tipo, titulo: d.titulo, issue: n, estado: "aberta", dia: 0 });
      g.rascunho = { tipo: "Sugestão", titulo: "", texto: "" }; g.guarda = null;
      m.historico.unshift({ id: "R" + (m.historico.length + 10), porta: "sugestoes", quando: "agora", o_que: "Issue aberta: [" + d.tipo + "] " + d.titulo, digest: d.digest, desfeito: false });
      j.resultado = d.id + " virou a issue " + n + " em BVLCQ/Brain. O texto lido de volta bate com o aprovado (digest " + d.digest + ").";
    },
    sync: function (s, m, j) { saiu(m, "github", "feedback sync leu " + m.sugestoes.enviadas.length + " issues"); j.resultado = m.sugestoes.enviadas.length + " issues conferidas no GitHub; nada mudou desde ontem."; },
    app: function (s, m, j) { m.app.instalado = true; j.resultado = "Instalado como app no " + m.app.navegador + ": janela própria, mesmo tema."; },
    pacote: function (s, m, j) { m.instancia.pacote = "brain-suporte-" + iso(0) + ".zip"; j.resultado = "Pacote pronto: brain-suporte-" + iso(0) + ".zip (2,1 MB), sem segredos nem dados pessoais."; }
  };

  function gate(titulo, corpo) {
    return '<section class="card card-border border-warning bg-base-100 mb-4"><div class="card-body gap-3"><h2 class="card-title text-base">' + e(titulo) + "</h2>" + corpo + "</div></section>";
  }
  function semDados(texto, botao) { return '<div class="rounded-box border border-dashed border-base-300 p-4 text-sm flex flex-col gap-2 items-start"><p>' + e(texto) + "</p>" + (botao || "") + "</div>"; }

  // =====================================================================================================
  // Conexões (Q-01, Q-02, ADR-0007, J-06)
  // =====================================================================================================
  function gEstado(m) {
    var g = m.conexoes.google;
    if (!g.sondado) return ["warning", "ainda não sondado"];
    var falta = g.ferramentas.filter(function (f) { return f.tem === false; });
    return falta.length ? ["warning", "falta " + falta.map(function (f) { return f.nome; }).join(", ")] : ["success", "ferramentas encontradas · " + g.sondado];
  }
  function ghEstado(m) { var h = m.conexoes.github; return h.conectado ? ["success", "conectado como " + h.conta] : h.codigo ? ["info", "esperando o código no github.com"] : ["neutral", "não conectado"]; }
  function googleOff() {
    return '<div role="alert" class="alert alert-soft alert-warning text-sm"><span>A extensão Google está desligada: as fontes Google pararam e as portas que dependem dela (1 Foco, o destino Drive da 3 e a 6) estão fora. <a class="link" data-ir="#/ext-instaladas">Ligar em Extensões</a></span></div>';
  }
  function googleIntro(m) { return '<p class="text-sm text-muted">O Brain não guarda login, token nem chave do Google. Cada leitura e escrita vai pelo conector Google do seu agente (' + e(m.conexoes.agente) + ").</p>"; }
  function simNao(t) { return t === true ? '<span class="badge badge-sm badge-soft badge-success">sim</span>' : t === false ? '<span class="badge badge-sm badge-soft badge-warning">não</span>' : '<span class="text-muted">—</span>'; }
  function googleTabela(m) {
    return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Ferramenta</th><th>Na última sondagem</th><th>Usada por</th></tr></thead><tbody>' +
      m.conexoes.google.ferramentas.map(function (f) {
        return "<tr><td class=\"font-medium\">" + e(f.nome) + "</td><td>" + simNao(f.tem) + '</td><td class="text-sm">' + e(f.usada) + (f.nota && f.tem ? '<p class="text-xs text-muted">' + e(f.nota) + "</p>" : "") + "</td></tr>";
      }).join("") + "</tbody></table></div>";
  }
  function googleSemSonda(m) {
    return m.conexoes.google.sondado ? "" : '<p class="text-sm">Sem a lista de ferramentas, as portas que usam o Google ficam desligadas. Confira se o seu agente tem o conector Google em <a class="link" data-ir="#/cfg-agentes">Agentes</a> e sonde.</p>';
  }
  function googleBotao(c) { return '<button class="btn btn-sm' + (M(c.estado).conexoes.google.sondado ? "" : " btn-primary") + '" data-acao="c2_sondar">' + (M(c.estado).conexoes.google.sondado ? "Sondar de novo" : "Sondar as ferramentas") + "</button>"; }
  function googleCorpo(c, tabela) {
    var m = M(c.estado);
    if (!B.ligada("google")) return googleOff();
    return googleIntro(m) + googleSemSonda(m) + (tabela === false ? "" : googleTabela(m)) + '<div class="flex flex-wrap gap-2">' + googleBotao(c) + "</div>" + job(c.estado, "sondar");
  }
  function githubCorpo(c) {
    var s = c.estado, m = M(s), h = m.conexoes.github;
    if (emCurso(s, "github")) return job(s, "github");
    if (h.conectado) {
      return '<p class="text-sm">Conectado pelo app <span class="font-semibold">Brain (BVLCQ)</span> como ' + e(h.conta) + ", " + e(B.relativo(h.desde)) + ". O token só mexe nas issues de BVLCQ/Brain e fica guardado cifrado. Serve para Sugestões (porta 7).</p>" +
        '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="c2_github_testar">Testar</button><button class="btn btn-sm btn-ghost" data-acao="c2_github_desconectar">Desconectar</button></div>' + job(s, "github_teste") + job(s, "github");
    }
    if (h.codigo) {
      return '<ol class="list-decimal pl-5 text-sm flex flex-col gap-1"><li>Abra <span class="font-mono">github.com/login/device</span> no navegador.</li><li>Digite o código <kbd class="kbd kbd-sm font-mono">' + e(h.codigo) + "</kbd></li><li>Aprove o app Brain (BVLCQ): issues, leitura e escrita, só em BVLCQ/Brain.</li></ol>" +
        '<div class="flex flex-wrap gap-2"><button class="btn btn-sm btn-primary" data-acao="c2_github_confirmar">Já digitei o código</button><button class="btn btn-sm btn-ghost" data-acao="c2_github_cancelar">Cancelar</button></div>';
    }
    return '<p class="text-sm">Para mandar Sugestões direto como issues. Você clica, digita um código no github.com e pronto: o token só alcança as issues de BVLCQ/Brain. Sem conexão, Enviar abre o formulário do GitHub preenchido e você envia lá.</p>' +
      '<div><button class="btn btn-sm btn-primary" data-acao="c2_github_conectar">Conectar GitHub</button></div>' + job(s, "github");
  }
  function conexoesSub() { return "o Google pelo seu agente e o GitHub para sugestões"; }

  Proto.tela("cfg-conexoes", {
    titulo: "Configurações › Conexões",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Um cartão por conexão", porque: "São só duas conexões, cada uma com um jeito próprio de entrar: um cartão para cada deixa o código do GitHub e a sondagem do Google com espaço.", render: function (c) {
        var m = M(c.estado), g = gEstado(m), h = ghEstado(m);
        return secao(c, "cfg-conexoes", "Conexões", conexoesSub(), "", '<div class="flex flex-col gap-4">' +
          cartao("Google, pelo seu agente", googleCorpo(c), "", B.ligada("google") ? '<span class="flex items-center gap-2 text-xs">' + ponto(g[0]) + e(g[1]) + "</span>" : "") +
          cartao("GitHub", githubCorpo(c), "", '<span class="flex items-center gap-2 text-xs">' + ponto(h[0]) + e(h[1]) + "</span>") + "</div>");
      } },
      b: { nome: "Tabela única", porque: "Uma linha por conexão com estado e o que ela serve: para conferir tudo de relance e só abrir o que precisa de ação.", render: function (c) {
        var m = M(c.estado), g = gEstado(m), h = ghEstado(m);
        var linhas = (B.ligada("google") ? '<tr><td class="font-medium">Google</td><td>conector do seu agente</td><td><span class="flex items-center gap-2">' + ponto(g[0]) + e(g[1]) + "</span></td><td>fontes gmail, gcal, drive · portas 1, 3 e 6</td><td>" + googleBotao(c) + "</td></tr>" : "") +
          '<tr><td class="font-medium">GitHub</td><td>app Brain (BVLCQ), código de dispositivo</td><td><span class="flex items-center gap-2">' + ponto(h[0]) + e(h[1]) + '</span></td><td>porta 7 Sugestões</td><td>' +
          (m.conexoes.github.conectado ? '<button class="btn btn-sm" data-acao="c2_github_testar">Testar</button>' : m.conexoes.github.codigo ? "" : '<button class="btn btn-sm btn-primary" data-acao="c2_github_conectar">Conectar</button>') + "</td></tr>";
        return secao(c, "cfg-conexoes", "Conexões", conexoesSub(), "", '<div class="flex flex-col gap-4"><div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th>Conexão</th><th>Como entra</th><th>Estado</th><th>Serve para</th><th></th></tr></thead><tbody>' + linhas + "</tbody></table></div>" +
          (B.ligada("google") ? "" : googleOff()) + job(c.estado, "sondar") +
          (m.conexoes.github.codigo || emCurso(c.estado, "github") || m.conexoes.github.conectado ? cartao("GitHub", githubCorpo(c)) : "") +
          (B.ligada("google") ? '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Ferramentas do Google na última sondagem</summary><div class="collapse-content">' + googleIntro(m) + googleSemSonda(m) + googleTabela(m) + "</div></details>" : "") + "</div>");
      } },
      c: { nome: "Lista e detalhe", porque: "À esquerda as conexões com o estado; à direita só a escolhida, inteira: bom quando você vem resolver uma delas.", render: function (c) {
        var m = M(c.estado), ver = c.query.ver === "github" || !B.ligada("google") ? "github" : "google", g = gEstado(m), h = ghEstado(m);
        var itens = (B.ligada("google") ? [["google", "Google, pelo seu agente", g]] : []).concat([["github", "GitHub", h]]);
        var lista = '<ul class="menu w-full md:w-64 bg-base-100 rounded-box border border-base-300 shrink-0">' + itens.map(function (i) {
          return '<li><a class="' + (i[0] === ver ? "menu-active" : "") + '" data-ir="#/cfg-conexoes?ver=' + i[0] + '"><span class="flex flex-col"><span class="font-medium">' + e(i[1]) + '</span><span class="flex items-center gap-2 text-xs">' + ponto(i[2][0]) + e(i[2][1]) + "</span></span></a></li>";
        }).join("") + "</ul>";
        var detalhe = ver === "google" ? cartao("Google, pelo seu agente", googleCorpo(c), "flex-1 min-w-0") : cartao("GitHub", githubCorpo(c), "flex-1 min-w-0");
        return secao(c, "cfg-conexoes", "Conexões", conexoesSub(), "", (B.ligada("google") ? "" : '<div class="mb-4">' + googleOff() + "</div>") + '<div class="flex flex-col md:flex-row gap-4 items-start">' + lista + detalhe + "</div>");
      } },
      d: { nome: "Pelo que cada uma libera", porque: "Organiza pelo efeito: o que o Brain consegue ler e escrever, e qual conexão segura cada coisa. Responde por que uma porta não liga.", render: function (c) {
        var m = M(c.estado), gf = m.conexoes.google.ferramentas, h = m.conexoes.github;
        function tem(n) { var f = gf.find(function (x) { return x.nome === n; }); return B.ligada("google") && f && f.tem === true; }
        function linha(ok, oque, por) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + ponto(ok ? "success" : "warning") + '<span class="flex-1 min-w-0">' + e(oque) + '</span><span class="text-xs text-muted">' + e(por) + "</span></li>"; }
        var ler = '<ul>' + linha(tem("Gmail"), "Ler o Gmail (fonte gmail)", "Google · Gmail") + linha(tem("Agenda"), "Ler a agenda (fonte gcal)", "Google · Agenda") + linha(tem("Drive"), "Ler pastas e documentos do Drive", "Google · Drive") + "</ul>";
        var escrever = '<ul>' + linha(tem("Agenda"), "Porta 1 · blocos de foco na agenda", "Google · Agenda") + linha(tem("Drive") && tem("Docs"), "Porta 3 · exportações no Drive (HTML por pasta do Drive para desktop)", "Google · Drive e Docs") +
          linha(tem("Drive") && tem("Docs"), "Porta 6 · pastas e one-pagers de oportunidade", "Google · Drive e Docs") + linha(h.conectado, "Porta 7 · sugestões como issues" + (h.conectado ? "" : " (sem conexão: pelo formulário do GitHub)"), "GitHub · app Brain (BVLCQ)") + "</ul>";
        return secao(c, "cfg-conexoes", "Conexões", conexoesSub(), "", '<div class="grid lg:grid-cols-2 gap-4">' +
          cartao("O que o Brain consegue ler", ler) + cartao("O que o Brain consegue escrever lá fora", escrever) +
          cartao("Google, pelo seu agente", googleCorpo(c, false)) + cartao("GitHub", githubCorpo(c)) + "</div>");
      } }
    }
  });

  // =====================================================================================================
  // Portas (J-01..J-09, O-07, D-10, N-07)
  // =====================================================================================================
  function portasVis(c) { return M(c.estado).portas.filter(function (p) { return B.ligada(p.ext); }); }
  function chave(p) {
    return '<input type="checkbox" class="toggle toggle-sm toggle-primary" data-acao="c2_porta" data-id="' + e(p.id) + '"' + (p.ligada ? " checked" : "") + ' aria-label="' + e((p.ligada ? "Desligar a porta " : "Ligar a porta ") + p.nome) + '">';
  }
  function nomePorta(p) { return "Porta " + p.n + " · " + p.nome; }
  function contrato(p) {
    return kv([["Faz", p.faz], ["Conexão", p.via], ["Aprovação", p.aprovacao], ["Registro", p.registro], ["Desfazer", p.desfazer], ["Não volta", p.nao_volta]].concat(p.raiz ? [["Pasta raiz", p.raiz]] : []));
  }
  function alertaPorta(c, p) {
    var m = M(c.estado);
    if (p.google && !m.conexoes.google.sondado) return '<p class="text-xs text-warning">Sem as ferramentas do Google sondadas, esta porta não liga. <a class="link" data-ir="#/cfg-conexoes">Sondar em Conexões</a></p>';
    if (p.id === "sugestoes" && !m.conexoes.github.conectado) return '<p class="text-xs text-muted">Sem conexão com o GitHub, Enviar abre o formulário do GitHub preenchido. <a class="link" data-ir="#/cfg-conexoes?ver=github">Conectar</a></p>';
    if (p.id === "foco") return '<p class="text-xs text-muted">O Auto-sync nunca aprova: ele só lista o que mudou e espera você.</p>';
    return "";
  }
  function testar(p) { return p.google && p.ligada ? '<button class="btn btn-ghost btn-xs" data-acao="c2_porta_testar" data-id="' + e(p.id) + '">Testar</button>' : ""; }
  function registros(c, id, max) {
    var h = M(c.estado).historico.filter(function (r) { return !id || r.porta === id; }).slice(0, max || 99);
    if (!h.length) return '<p class="text-sm text-muted">Nada saiu por ' + (id ? "esta porta" : "nenhuma porta") + " ainda. Cada execução aparece aqui, com o digest do que você aprovou e Desfazer.</p>";
    return '<ul class="flex flex-col">' + h.map(function (r) {
      var p = M(c.estado).portas.find(function (x) { return x.id === r.porta; }) || { n: "", nome: "" };
      return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft text-sm">' + (id ? "" : '<span class="badge badge-sm badge-ghost">porta ' + e(p.n) + "</span>") +
        '<span class="flex-1 min-w-0' + (r.desfeito ? " line-through text-muted" : "") + '">' + e(r.o_que) + '</span><span class="text-xs text-muted">' + e(r.quando) + (r.digest ? " · digest " + e(r.digest) : "") + "</span>" +
        (r.desfeito ? '<span class="badge badge-sm badge-ghost">desfeito</span>' : '<button class="btn btn-ghost btn-xs" data-acao="c2_porta_desfazer" data-id="' + e(r.id) + '">Desfazer</button>') + "</li>";
    }).join("") + "</ul>";
  }
  function rodapePortas(c) {
    var m = M(c.estado), escondidas = m.portas.filter(function (p) { return !B.ligada(p.ext); }), ligadas = portasVis(c).filter(function (p) { return p.ligada && p.id !== "backup"; }).length;
    return '<div class="flex flex-col gap-1 text-xs text-muted mt-4">' +
      '<p>' + (ligadas ? ligadas + " porta" + (ligadas > 1 ? "s ligadas levam" : " ligada leva") + " dados para fora. " : "") + "Com todas as portas desligadas e a memória local, o Brain faz zero requisições para fora.</p>" +
      (escondidas.length ? "<p>" + escondidas.length + " porta" + (escondidas.length > 1 ? "s" : "") + " de extensão desligada não aparece" + (escondidas.length > 1 ? "m" : "") + " (" + escondidas.map(function (p) { return e(nomeExt(c.estado, p.ext)); }).join(", ") + "). Ao religar a extensão, a porta volta como estava; cada execução continua pedindo sua aprovação no payload exato (O-07).</p>" : "") +
      "<p>Exportar para a pasta local não é porta: não sai da máquina e não pede aprovação.</p></div>";
  }
  function ligar6(c) {
    if (c.params[0] !== "ligar") return "";
    return gate("Ligar a porta 6 · Pastas de oportunidade", '<form class="flex flex-col gap-3" data-acao="c2_porta_ligar6">' +
      '<label class="flex flex-col gap-1"><span class="text-sm">Pasta raiz no Drive (o link)</span><input class="input w-full" name="raiz" placeholder="link da pasta Forno &amp; Farinha › Oportunidades" required></label>' +
      '<p class="text-sm">Esta é a única porta aprovada uma vez, ao ligar (J-05): depois, o agente cria e sincroniza as pastas e os one-pagers sozinho, com as ferramentas desta porta. Fechar e renomear continuam pedindo você, item a item. Nada é apagado de vez.</p>' +
      '<label class="label text-sm"><input type="checkbox" class="checkbox checkbox-sm" name="concordo" value="sim"> Entendi o que o agente vai fazer sozinho</label>' +
      '<div class="flex gap-2"><button class="btn btn-primary btn-sm">Ligar a porta 6</button><a class="btn btn-ghost btn-sm" data-ir="#/cfg-portas">Cancelar</a></div></form>');
  }
  function portasCab(c, corpo) { return secao(c, "cfg-portas", "Portas", "escritas estreitas para fora: aprovadas, registradas e com Desfazer; todas começam desligadas", "", ligar6(c) + corpo + rodapePortas(c)); }
  function jobsPortas(c) { return portasVis(c).map(function (p) { return job(c.estado, "porta_" + p.id); }).join(""); }

  Proto.tela("cfg-portas", {
    titulo: "Configurações › Portas",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Tabela com interruptores", porque: "Todas as portas numa tabela, com o interruptor na linha: a leitura mais curta de o que está ligado.", render: function (c) {
        var s = c.estado;
        return portasCab(c, '<div class="flex flex-col gap-4"><div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th>Porta</th><th>O que faz</th><th>Aprovação</th><th>Ligada</th><th>Vem de</th></tr></thead><tbody>' +
          portasVis(c).map(function (p) {
            return '<tr><td class="font-medium">' + e(nomePorta(p)) + "</td><td>" + e(p.faz) + alertaPorta(c, p) + "</td><td>" + e(p.aprovacao) + "</td><td>" + chave(p) + "</td><td>" + origem(s, p.ext) + "</td></tr>";
          }).join("") + "</tbody></table></div>" + jobsPortas(c) + cartao("Últimas execuções", registros(c)) + "</div>");
      } },
      b: { nome: "Um cartão por porta", porque: "Cada porta mostra o contrato inteiro (conexão, aprovação, registro, Desfazer e o que não volta) antes de você ligar.", render: function (c) {
        var s = c.estado;
        return portasCab(c, '<div class="grid md:grid-cols-2 gap-4">' + portasVis(c).map(function (p) {
          return cartao(nomePorta(p), contrato(p) + alertaPorta(c, p) + '<div class="flex flex-wrap items-center gap-2">' + origem(s, p.ext) + testar(p) + "</div>" + job(s, "porta_" + p.id) +
            '<div>' + rotulo("Últimas") + registros(c, p.id, 2) + "</div>", "", chave(p));
        }).join("") + "</div>");
      } },
      c: { nome: "Agrupadas por destino", porque: "Agrupa pelo lugar para onde a escrita vai: as três portas do Google dependem das mesmas ferramentas do agente, e isso explica por que ligam ou não.", render: function (c) {
        var s = c.estado, m = M(s), g = gEstado(m), h = ghEstado(m);
        var grupos = [["google", "Google, pelo seu agente", g, "#/cfg-conexoes"], ["github", "GitHub", h, "#/cfg-conexoes?ver=github"], ["local", "Esta máquina", ["success", "não sai daqui"], ""]];
        return portasCab(c, '<div class="flex flex-col gap-4">' + grupos.map(function (gr) {
          var ps = portasVis(c).filter(function (p) { return p.grupo === gr[0]; });
          if (!ps.length) return "";
          return cartao(gr[1], '<ul class="flex flex-col">' + ps.map(function (p) {
            return '<li class="py-3 border-t border-line-soft flex flex-col gap-2"><div class="flex flex-wrap items-center gap-3">' + chave(p) + '<div class="flex-1 min-w-0"><p class="font-medium">' + e(nomePorta(p)) + '</p><p class="text-sm text-muted">' + e(p.faz) + "</p></div>" +
              '<span class="badge badge-sm badge-soft badge-neutral">' + e(p.aprovacao) + "</span>" + origem(s, p.ext) + testar(p) + "</div>" + alertaPorta(c, p) + job(s, "porta_" + p.id) +
              '<details class="text-sm"><summary class="cursor-pointer text-muted">Contrato e últimas execuções</summary><div class="flex flex-col gap-3 pt-2">' + contrato(p) + registros(c, p.id, 3) + "</div></details></li>";
          }).join("") + "</ul>", "", '<span class="flex items-center gap-2 text-xs">' + ponto(gr[2][0]) + e(gr[2][1]) + (gr[3] ? ' <a class="link" data-ir="' + gr[3] + '">Conexões</a>' : "") + "</span>");
        }).join("") + "</div>");
      } },
      d: { nome: "Lista e detalhe", porque: "Escolha uma porta à esquerda e veja tudo dela à direita, com o registro completo: bom para investigar uma execução.", render: function (c) {
        var s = c.estado, ps = portasVis(c), sel = ps.find(function (p) { return p.id === c.query.porta; }) || ps[0];
        var lista = '<ul class="menu w-full md:w-72 bg-base-100 rounded-box border border-base-300 shrink-0">' + ps.map(function (p) {
          return '<li><a class="' + (p === sel ? "menu-active" : "") + '" data-ir="#/cfg-portas?porta=' + e(p.id) + '">' + ponto(p.ligada ? "success" : "neutral") + '<span class="flex-1">' + e(nomePorta(p)) + '</span><span class="text-xs text-muted">' + (p.ligada ? "ligada" : "desligada") + "</span></a></li>";
        }).join("") + "</ul>";
        var det = sel ? cartao(nomePorta(sel), contrato(sel) + alertaPorta(c, sel) + '<div class="flex flex-wrap items-center gap-2">' + origem(s, sel.ext) + testar(sel) + "</div>" + job(s, "porta_" + sel.id) + "<div>" + rotulo("Registro") + registros(c, sel.id) + "</div>", "flex-1 min-w-0", chave(sel)) : "";
        return portasCab(c, '<div class="flex flex-col md:flex-row gap-4 items-start">' + lista + det + "</div>");
      } },
      e: { nome: "Registro primeiro", porque: "Os interruptores ficam numa faixa curta no topo; o espaço vai para o que saiu de verdade, com Desfazer em cada linha.", render: function (c) {
        var s = c.estado;
        var faixa = '<div class="flex flex-wrap gap-2">' + portasVis(c).map(function (p) {
          return '<label class="flex items-center gap-2 rounded-box border border-base-300 bg-base-100 px-3 py-2 text-sm">' + chave(p) + "<span>" + e(nomePorta(p)) + "</span></label>";
        }).join("") + "</div>";
        return portasCab(c, '<div class="flex flex-col gap-4">' + faixa + '<p class="text-xs text-muted">' + portasVis(c).filter(function (p) { return p.ligada; }).map(function (p) { return e("Porta " + p.n + ": " + p.aprovacao); }).join(" · ") + "</p>" + jobsPortas(c) + cartao("O que saiu, porta por porta", registros(c)) + "</div>");
      } }
    }
  });

  // =====================================================================================================
  // Privacidade (J-07, H-06, R4, N-06, Q-28)
  // =====================================================================================================
  function destinosVis(c) { return M(c.estado).privacidade.destinos.filter(function (d) { return B.ligada(d.ext); }); }
  function n30(d) { return d.n30 < 0 ? "—" : String(d.n30); }
  function garantias(c) {
    var dl = M(c.estado).dev_local;
    if (dl && dl.ligada) return '<div role="alert" class="alert alert-soft alert-error text-sm mb-4"><span>Garantias suspensas: a extensão local ' + e(dl.nome) + ' roda com acesso total ao processo (modo desenvolvedor, N-06). <a class="link" data-ir="#/ext-instaladas">Ver em Extensões</a></span></div>';
    return "";
  }
  function resumoPriv(c) {
    var ds = destinosVis(c), fora = ds.filter(function (d) { return d.sai && d.n30 > 0; }), local = ds.filter(function (d) { return !d.sai; });
    var nFora = fora.reduce(function (n, d) { return n + d.n30; }, 0), nLocal = local.reduce(function (n, d) { return n + Math.max(0, d.n30); }, 0);
    return '<p class="text-sm">Nos últimos 30 dias: <span class="font-semibold">' + nFora + " chamada" + (nFora === 1 ? "" : "s") + " para fora</span> em " + fora.length + " destino" + (fora.length === 1 ? "" : "s") + "; " + nLocal + " ficaram nesta máquina. Tudo passa por um gateway só (Outbound), com propósito, e fica registrado.</p>" +
      '<p class="text-xs text-muted">Com todas as portas desligadas e a memória local, o Brain faz zero requisições para fora.</p>';
  }
  function destinoLinha(d, curto) {
    return '<div class="flex flex-col gap-1"><div class="flex flex-wrap items-center gap-2"><span class="font-medium">' + e(d.destino) + "</span>" +
      (d.inativo ? '<span class="badge badge-sm badge-ghost">desligado</span>' : d.sai ? '<span class="badge badge-sm badge-soft badge-warning">sai</span>' : '<span class="badge badge-sm badge-soft badge-success">local</span>') + "</div>" +
      '<p class="text-sm text-muted">' + e(d.vai) + "</p>" + (curto ? "" : '<p class="text-xs text-muted">' + e(d.host) + " · propósito " + e(d.proposito) + " · " + e(d.liberado) + " · " + e(n30(d)) + " em 30 dias</p>") + "</div>";
  }
  function consentimentos(c) {
    var cs = M(c.estado).privacidade.consentimentos;
    if (!cs.length) return '<p class="text-sm text-muted">Nenhum consentimento ainda. Quando você liga uma porta ou um modo de memória que manda texto para fora, ele fica guardado aqui.</p>';
    return '<ul class="flex flex-col">' + cs.map(function (k) {
      return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft text-sm"><span class="flex-1 min-w-0">' + e(k.o_que) + '<span class="block text-xs text-muted">' + e(k.como) + " · " + e(B.relativo(k.quando)) + "</span></span>" +
        (k.porta ? '<button class="btn btn-ghost btn-xs" data-acao="c2_revogar" data-id="' + e(k.id) + '">Revogar</button>' : '<a class="btn btn-ghost btn-xs" data-ir="#/cfg-memoria">Mudar em Memória</a>') + "</li>";
    }).join("") + "</ul>";
  }
  function extRede() {
    return '<p class="text-sm">Extensões não têm rede por padrão. Uma extensão com rede declara os hosts https dela; o resumo de capacidades mostra antes de instalar, e cada chamada passa pelo Outbound depois do seu ok. Nenhuma extensão instalada declara host agora.</p><a class="link text-sm" data-ir="#/ext-instaladas">Ver extensões</a>';
  }
  function chamadas(c, filtro) {
    var m = M(c.estado), cs = m.privacidade.chamadas.filter(function (k) { return !filtro || k.destino === filtro; });
    if (!cs.length) return '<p class="text-sm text-muted">' + (filtro ? "Nenhuma chamada para este destino." : "Nada saiu desta máquina ainda.") + "</p>";
    return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Quando</th><th>Destino</th><th>O quê</th><th></th></tr></thead><tbody>' + cs.map(function (k) {
      var d = m.privacidade.destinos.find(function (x) { return x.id === k.destino; }) || { destino: k.destino, proposito: "" };
      return '<tr><td class="text-xs text-muted whitespace-nowrap">' + e(k.quando) + "</td><td>" + e(d.destino) + '<span class="block text-xs text-muted font-mono">' + e(d.proposito) + "</span></td><td>" + e(k.o_que) + "</td><td>" +
        (k.sai ? '<span class="badge badge-sm badge-soft badge-warning">saiu</span>' : '<span class="badge badge-sm badge-soft badge-success">local</span>') + "</td></tr>";
    }).join("") + "</tbody></table></div>";
  }
  function privCab(c, corpo) {
    var esc = M(c.estado).privacidade.destinos.filter(function (d) { return !B.ligada(d.ext); }).length;
    return secao(c, "cfg-privacidade", "Privacidade", "tudo o que pode sair desta máquina", "", garantias(c) + corpo +
      (esc ? '<p class="text-xs text-muted mt-4">' + esc + " destino" + (esc > 1 ? "s" : "") + " de extensão desligada saiu da lista ativa; o histórico de chamadas fica.</p>" : ""));
  }

  Proto.tela("cfg-privacidade", {
    titulo: "Configurações › Privacidade",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela de destinos", porque: "Uma linha por destino com o que vai, se sai, quantas vezes e quem liberou: o registro completo numa tabela só.", render: function (c) {
        var s = c.estado;
        return privCab(c, '<div class="flex flex-col gap-4">' + resumoPriv(c) + '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th>Destino</th><th>O que vai</th><th>Sai?</th><th>30 dias</th><th>Liberado por</th><th>Vem de</th></tr></thead><tbody>' +
          destinosVis(c).map(function (d) {
            return '<tr><td class="font-medium">' + e(d.destino) + '<span class="block text-xs text-muted">' + e(d.host) + "</span></td><td>" + e(d.vai) + "</td><td>" + (d.inativo ? "desligado" : d.sai ? "sim" : "não") + "</td><td>" + e(n30(d)) + '</td><td class="text-sm">' + e(d.liberado) + "</td><td>" + origem(s, d.ext) + "</td></tr>";
          }).join("") + "</tbody></table></div>" +
          '<div class="grid md:grid-cols-2 gap-4">' + cartao("Consentimentos", consentimentos(c)) + cartao("Extensões e rede", extRede()) + "</div>" +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Últimas chamadas</summary><div class="collapse-content">' + chamadas(c) + "</div></details></div>");
      } },
      b: { nome: "Fica aqui · Sai daqui", porque: "Divide a tela na pergunta que importa: o que nunca sai desta máquina e o que sai, e por quê. Dá para responder em cinco segundos.", render: function (c) {
        var ds = destinosVis(c);
        function col(titulo, lista, vazio) { return cartao(titulo, lista.length ? '<ul class="flex flex-col">' + lista.map(function (d) { return '<li class="py-3 border-t border-line-soft">' + destinoLinha(d) + "</li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">' + e(vazio) + "</p>"); }
        return privCab(c, '<div class="flex flex-col gap-4">' + resumoPriv(c) + '<div class="grid lg:grid-cols-2 gap-4">' +
          col("Fica nesta máquina", ds.filter(function (d) { return !d.sai; }), "Nenhum destino local ligado.") +
          col("Sai da máquina", ds.filter(function (d) { return d.sai; }), "Nada sai desta máquina.") + "</div>" +
          '<div class="grid md:grid-cols-2 gap-4">' + cartao("Consentimentos", consentimentos(c)) + cartao("Extensões e rede", extRede()) + "</div>" +
          cartao("Últimas chamadas", chamadas(c)) + "</div>");
      } },
      c: { nome: "Registro de chamadas", porque: "Começa pelo que de fato saiu, chamada por chamada, com filtro por destino: para conferir uma desconfiança específica.", render: function (c) {
        var m = M(c.estado), ds = destinosVis(c), f = c.query.destino || "";
        var fora = ds.filter(function (d) { return d.sai && d.n30 > 0; }).reduce(function (n, d) { return n + d.n30; }, 0), local = ds.filter(function (d) { return !d.sai; }).reduce(function (n, d) { return n + Math.max(0, d.n30); }, 0);
        var stats = '<div class="stats stats-vertical sm:stats-horizontal bg-base-100 border border-base-300 w-full"><div class="stat"><div class="stat-title">Saíram em 30 dias</div><div class="stat-value text-2xl">' + fora + '</div></div><div class="stat"><div class="stat-title">Ficaram aqui</div><div class="stat-value text-2xl">' + local +
          '</div></div><div class="stat"><div class="stat-title">Consentimentos</div><div class="stat-value text-2xl">' + m.privacidade.consentimentos.length + "</div></div></div>";
        var filtros = '<div class="flex flex-wrap gap-1"><a class="btn btn-xs' + (f ? " btn-ghost" : " btn-active") + '" data-ir="#/cfg-privacidade">Todos</a>' + ds.map(function (d) {
          return '<a class="btn btn-xs' + (f === d.id ? " btn-active" : " btn-ghost") + '" data-ir="#/cfg-privacidade?destino=' + e(d.id) + '">' + e(d.destino) + "</a>";
        }).join("") + "</div>";
        var sel = ds.find(function (d) { return d.id === f; });
        return privCab(c, '<div class="flex flex-col gap-4">' + stats + filtros + (sel ? cartao("", destinoLinha(sel)) : "") + cartao("Chamadas", chamadas(c, f)) +
          '<div class="grid md:grid-cols-2 gap-4">' + cartao("Consentimentos", consentimentos(c)) + cartao("Extensões e rede", extRede()) + "</div></div>");
      } },
      d: { nome: "Pelo que liberou", porque: "Agrupa os destinos pelo que deu a permissão (sempre local, uma porta, um ok digitado, o agente): mostra onde revogar cada coisa.", render: function (c) {
        var ds = destinosVis(c);
        var grupos = [["local", "Sempre local", "não sai, mesmo que você peça"], ["porta", "Por uma porta", "desliga em Portas"], ["consentimento", "Por um ok digitado", "revoga abaixo ou em Memória"], ["sempre", "Sempre", "só a checagem de versão"], ["agente", "Pelo seu agente", "você escolhe o agente em Agentes"]];
        return privCab(c, '<div class="flex flex-col gap-4">' + resumoPriv(c) + grupos.map(function (g) {
          var l = ds.filter(function (d) { return d.grupo === g[0]; });
          if (!l.length) return "";
          return cartao(g[1], '<ul class="flex flex-col">' + l.map(function (d) { return '<li class="py-3 border-t border-line-soft">' + destinoLinha(d) + "</li>"; }).join("") + "</ul>", "", '<span class="text-xs text-muted">' + e(g[2]) + "</span>");
        }).join("") + '<div class="grid md:grid-cols-2 gap-4">' + cartao("Consentimentos guardados", consentimentos(c)) + cartao("Extensões e rede", extRede()) + "</div></div>");
      } }
    }
  });

  // =====================================================================================================
  // Backup e restaurar (C-11, J-04, N-12, spec/06 §6)
  // =====================================================================================================
  function nomeCopia(b) { return "brain-backup-" + iso(b.dia); }
  function botaoBackup(c, primario) { return '<button class="btn btn-sm' + (primario === false ? "" : " btn-primary") + '" data-acao="c2_backup_agora">' + (M(c.estado).backup.copias.length ? "Fazer backup agora" : "Fazer o primeiro backup") + "</button>"; }
  function dicaDrive() { return '<p class="text-xs text-muted">Dica: aponte para uma pasta do Google Drive para desktop e o Google sobe cada cópia, sem o Brain guardar credencial nenhuma.</p>'; }
  function pastaForm(m, cols) {
    var b = m.backup, dias = ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"];
    return '<form class="grid ' + (cols || "md:grid-cols-3") + ' gap-3" data-acao="c2_backup_salvar">' +
      '<label class="flex flex-col gap-1 md:col-span-3"><span class="text-sm">Pasta de backup</span><input class="input w-full font-mono text-sm" name="pasta" value="' + e(b.pasta) + '"></label>' +
      '<div class="md:col-span-3">' + dicaDrive() + "</div>" +
      '<label class="flex flex-col gap-1"><span class="text-sm">Toda semana, no dia</span><select class="select w-full" name="dia">' + dias.map(function (d) { return "<option" + (d === b.dia ? " selected" : "") + ">" + d + "</option>"; }).join("") + "</select></label>" +
      '<label class="flex flex-col gap-1"><span class="text-sm">Às</span><input class="input w-full" type="time" name="hora" value="' + e(b.hora) + '"></label>' +
      '<label class="flex flex-col gap-1"><span class="text-sm">Manter as mais novas</span><select class="select w-full" name="manter">' + [4, 8, 12].map(function (n) { return '<option value="' + n + '"' + (n === b.manter ? " selected" : "") + ">" + n + " cópias</option>"; }).join("") + "</select></label>" +
      '<div class="md:col-span-3"><button class="btn btn-sm">Salvar</button></div></form>';
  }
  function inclui() { return '<p class="text-xs text-muted">Cada cópia leva o banco, os arquivos, os eventos (JSONL), a configuração e as preferências, o manifesto (sha256) e os dados das extensões. As credenciais vão cifradas; a master.key não vai.</p>'; }
  function copiasTabela(c) {
    var b = M(c.estado).backup;
    if (!b.copias.length) return semDados(portaLigada(M(c.estado), "backup") ? "Nenhuma cópia ainda. A primeira sai no próximo " + b.dia + " às " + b.hora + ", ou agora, se você pedir." : "Nenhuma cópia ainda. Faça a primeira agora; para ter uma toda semana, ligue o backup semanal.", botaoBackup(c));
    return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Cópia</th><th>Quando</th><th>Tamanho</th><th>Verificada</th><th></th></tr></thead><tbody>' + b.copias.map(function (k) {
      return '<tr><td class="font-mono text-sm">' + e(nomeCopia(k)) + '</td><td class="whitespace-nowrap">' + e(B.relativo(k.dia)) + ' <span class="text-xs text-muted">' + e(k.como) + "</span></td><td>" + e(k.mb) + ' MB</td><td><span class="badge badge-sm badge-soft badge-success">sim</span></td>' +
        '<td class="text-right whitespace-nowrap"><button class="btn btn-ghost btn-xs" data-acao="c2_mostrar_pasta" data-nome="' + e(nomeCopia(k)) + '">Mostrar na pasta</button><a class="btn btn-xs" data-ir="#/cfg-backup/restaurar/' + e(k.id) + '">Restaurar…</a></td></tr>';
    }).join("") + "</tbody></table></div>";
  }
  function restaurarGate(c) {
    if (c.params[0] !== "restaurar") return "";
    var k = M(c.estado).backup.copias.find(function (x) { return x.id === c.params[1]; });
    if (!k) return gate("Cópia não encontrada", '<p class="text-sm">Esta cópia não está mais na pasta de backup.</p><div><a class="btn btn-sm" data-ir="#/cfg-backup">Voltar</a></div>');
    return gate("Restaurar " + nomeCopia(k) + "?", '<ol class="list-decimal pl-5 text-sm flex flex-col gap-1"><li>O Brain restaura a cópia numa pasta de dados nova.</li><li>Verifica o manifesto (sha256) e a saúde.</li><li>Troca para a pasta restaurada, com a configuração e as preferências de ' + e(B.relativo(k.dia)) + ".</li><li>A pasta atual fica guardada: dá para voltar para ela.</li></ol>" +
      '<p class="text-sm">O que você fez depois de ' + e(B.data(k.dia)) + " fica só na pasta guardada.</p>" +
      '<div class="flex gap-2"><button class="btn btn-warning btn-sm" data-acao="c2_restaurar" data-id="' + e(k.id) + '">Restaurar esta cópia</button><a class="btn btn-ghost btn-sm" data-ir="#/cfg-backup">Cancelar</a></div>');
  }
  function restaurado(c) {
    var r = M(c.estado).backup.restaurado;
    if (!r) return "";
    return '<div role="alert" class="alert alert-soft alert-info text-sm mb-4"><span class="flex-1">Você está nos dados restaurados de ' + e(r.nome) + ". A pasta anterior está guardada como " + e(r.anterior) + '.</span><button class="btn btn-sm" data-acao="c2_restaurar_voltar">Voltar para a anterior</button></div>';
  }
  function semanalOff(c) {
    if (portaLigada(M(c.estado), "backup")) return "";
    return '<div role="alert" class="alert alert-soft alert-warning text-sm mb-4"><span class="flex-1">O backup semanal está desligado (porta 4). Fazer backup agora continua valendo: a cópia não sai desta máquina.</span><button class="btn btn-sm" data-acao="c2_porta" data-id="backup">Ligar o backup semanal</button></div>';
  }
  function proximo(m) { return portaLigada(m, "backup") ? m.backup.dia + ", " + m.backup.hora : "desligado"; }
  function ultimo(m) { var k = m.backup.copias[0]; return k ? k : null; }
  function backupCab(c, corpo, acoes) {
    return secao(c, "cfg-backup", "Backup e restaurar", "semanal e sob demanda, numa pasta desta máquina", acoes === undefined ? botaoBackup(c) : acoes, restaurarGate(c) + semanalOff(c) + restaurado(c) + '<div class="mb-4">' + job(c.estado, "restaurar") + job(c.estado, "backup") + "</div>" + corpo);
  }

  Proto.tela("cfg-backup", {
    titulo: "Configurações › Backup e restaurar",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Formulário e lista", porque: "Onde, quando e quantas no alto; as cópias numa tabela embaixo, cada uma com Restaurar.", render: function (c) {
        var m = M(c.estado);
        return backupCab(c, '<div class="flex flex-col gap-4">' + cartao("Onde e quando", pastaForm(m)) + cartao("Cópias", copiasTabela(c) + inclui()) + "</div>");
      } },
      b: { nome: "Último backup em destaque", porque: "A pergunta de quem abre esta tela é estou protegido?: a resposta vem primeiro, grande; ajustar a pasta fica recolhido.", render: function (c) {
        var m = M(c.estado), u = ultimo(m), b = m.backup;
        var heroi = '<section class="card card-border bg-base-100"><div class="card-body flex-row flex-wrap items-center gap-4"><div class="flex-1 min-w-0">' + rotulo("Último backup") +
          (u ? '<p class="text-2xl font-bold">' + e(B.relativo(u.dia)) + (u.dia < -7 ? ' <span class="badge badge-soft badge-warning align-middle">atrasado</span>' : "") + '</p><p class="text-sm text-muted">' + e(nomeCopia(u)) + " · " + e(u.mb) + " MB · verificado · próximo: " + e(proximo(m)) + "</p>" +
              (u.dia < -7 ? '<p class="text-sm">O de domingo não rodou: a máquina estava desligada. Faça um agora.</p>' : "")
            : '<p class="text-2xl font-bold">Nenhum ainda</p><p class="text-sm text-muted">' + (portaLigada(m, "backup") ? "O primeiro sai no próximo " + e(b.dia) + ", " + e(b.hora) + ", ou agora." : "Faça o primeiro agora.") + "</p>") + "</div>" + botaoBackup(c) + "</div></section>";
        return backupCab(c, '<div class="flex flex-col gap-4">' + heroi +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Onde e quando · <span class="font-mono text-sm text-muted">' + e(b.pasta) + "</span></summary><div class=\"collapse-content\">" + pastaForm(m) + "</div></details>" +
          cartao("Cópias guardadas (" + b.copias.length + " de " + b.manter + ")", copiasTabela(c) + inclui()) + "</div>", "");
      } },
      c: { nome: "Linha do tempo de cópias", porque: "As cópias numa linha do tempo, da mais nova para a mais antiga: escolher para onde voltar fica natural.", render: function (c) {
        var m = M(c.estado), b = m.backup;
        var linha = b.copias.length ? '<ul class="timeline timeline-vertical timeline-compact">' + b.copias.map(function (k, i) {
          return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-middle">' + ponto("success") + '</div><div class="timeline-end timeline-box flex flex-wrap items-center gap-2 w-full"><div class="flex-1 min-w-0"><p class="font-medium">' + e(B.relativo(k.dia)) + " · " + e(k.como) + '</p><p class="text-xs text-muted font-mono">' + e(nomeCopia(k)) + " · " + e(k.mb) + " MB · verificada</p></div>" +
            '<button class="btn btn-ghost btn-xs" data-acao="c2_mostrar_pasta" data-nome="' + e(nomeCopia(k)) + '">Mostrar na pasta</button><a class="btn btn-xs" data-ir="#/cfg-backup/restaurar/' + e(k.id) + '">Restaurar…</a></div>' + (i < b.copias.length - 1 ? "<hr>" : "") + "</li>";
        }).join("") + "</ul>" : copiasTabela(c);
        return backupCab(c, '<div class="grid lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4 items-start">' + cartao("Cópias", linha + inclui()) + cartao("Onde e quando", pastaForm(m, "grid-cols-1")) + "</div>");
      } },
      d: { nome: "Em três passos", porque: "Onde, quando e quantas como três passos numerados, como no assistente de configuração: bom para quem monta o backup pela primeira vez.", render: function (c) {
        var m = M(c.estado), b = m.backup, dias = ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"];
        function passo(n, t, corpo) { return '<li class="flex gap-3"><span class="badge badge-neutral shrink-0">' + n + '</span><div class="flex-1 min-w-0 flex flex-col gap-2"><p class="font-medium">' + e(t) + "</p>" + corpo + "</div></li>"; }
        var form = '<form class="flex flex-col gap-4" data-acao="c2_backup_salvar"><ol class="flex flex-col gap-4">' +
          passo(1, "Onde guardar", '<input class="input w-full font-mono text-sm" name="pasta" value="' + e(b.pasta) + '">' + dicaDrive()) +
          passo(2, "Quando, toda semana", '<div class="flex flex-wrap gap-2"><select class="select w-40" name="dia">' + dias.map(function (d) { return "<option" + (d === b.dia ? " selected" : "") + ">" + d + "</option>"; }).join("") + '</select><input class="input w-32" type="time" name="hora" value="' + e(b.hora) + '"></div>') +
          passo(3, "Quantas cópias manter", '<div class="join">' + [4, 8, 12].map(function (n) { return '<input class="join-item btn btn-sm" type="radio" name="manter" value="' + n + '" aria-label="' + n + '"' + (n === b.manter ? " checked" : "") + ">"; }).join("") + '</div><p class="text-xs text-muted">O Brain apaga só os próprios arquivos brain-backup-*, sempre os mais antigos.</p>') +
          '</ol><div class="flex gap-2"><button class="btn btn-sm">Salvar</button>' + botaoBackup(c, false) + "</div></form>";
        return backupCab(c, '<div class="flex flex-col gap-4">' + cartao("Seu backup", form) + cartao("Restaurar uma cópia", copiasTabela(c) + inclui()) + "</div>", "");
      } }
    }
  });

  // =====================================================================================================
  // Atualização e Novidades (B-08, B-15, N-06)
  // =====================================================================================================
  function passosAtualizar(m) {
    return ["Baixar e verificar o checksum", "Salvar o estado das extensões locais"].concat(m.dev_local ? [["Pré-checar as extensões locais", m.dev_local.nome + ": falhou"]] : [])
      .concat(["Backup e migrações do Core", "Subir só o Core e checar a saúde", "Religar as extensões, uma a uma", "Pronto"]);
  }
  function botoesAtual(c) {
    var a = M(c.estado).atualizacao;
    return '<button class="btn btn-sm" data-acao="c2_procurar">Procurar atualização</button>' + (a.nova ? '<button class="btn btn-sm btn-primary" data-acao="c2_atualizar">Atualizar agora</button>' : "");
  }
  function statusAtual(m) {
    var a = m.atualizacao;
    return '<p class="text-sm">' + (a.nova ? "A " + e(a.nova) + " está disponível." : "Você está na " + e(a.atual) + ".") + ' <span class="text-muted">' + (a.checado ? "Última checagem: " + e(a.checado) + "." : "Ainda não checou.") + "</span></p>" +
      '<p class="text-xs text-muted">O Auto-sync só checa; aplicar é aqui ou pelo ícone do Brain. Se a saúde do Core falhar depois de trocar, o Brain volta sozinho para a ' + e(a.atual) + ".</p>";
  }
  function localErro(c) {
    var dl = M(c.estado).dev_local;
    if (!dl || !dl.erro) return "";
    return '<div role="alert" class="alert alert-soft alert-error text-sm"><span class="flex-1">A extensão local ' + e(dl.nome) + " ficou desligada: " + e(dl.erro) + '. O Core e as outras extensões estão no ar.</span><button class="btn btn-sm" data-acao="c2_religar_local">Tentar religar</button></div>';
  }
  function novidades(m, abertas) {
    var a = m.atualizacao;
    return '<ul class="flex flex-col gap-3">' + a.versoes.map(function (v) {
      var tag = v.v === a.atual ? '<span class="badge badge-sm badge-ghost">instalada</span>' : v.v === a.nova ? '<span class="badge badge-sm badge-soft badge-primary">nova</span>' : "";
      return '<li class="flex flex-col gap-1"><p><span class="font-semibold">' + e(v.v) + "</span> " + tag + " " + e(v.frase) + "</p>" +
        '<details class="text-sm"' + (abertas ? " open" : "") + '><summary class="cursor-pointer text-muted">Changelog completo</summary><ul class="list-disc pl-5 pt-1">' + v.mudancas.map(function (x) { return "<li>" + e(x) + "</li>"; }).join("") + "</ul></details></li>";
    }).join("") + "</ul>";
  }
  function jobsAtual(c) { return job(c.estado, "atualizar") + job(c.estado, "procurar"); }
  function atualCab(c, corpo, acoes) { var a = M(c.estado).atualizacao; return secao(c, "cfg-atualizacao", "Atualização e Novidades", a.nova ? a.atual + " → " + a.nova : "versão " + a.atual, acoes === undefined ? botoesAtual(c) : acoes, corpo); }

  Proto.tela("cfg-atualizacao", {
    titulo: "Configurações › Atualização e Novidades",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Job e Novidades lado a lado", porque: "O andamento da atualização à esquerda e o que muda à direita: você acompanha os passos lendo as novidades.", render: function (c) {
        var m = M(c.estado);
        return atualCab(c, '<div class="grid lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)] gap-4 items-start">' + cartao("Atualização", statusAtual(m) + localErro(c) + jobsAtual(c)) + cartao("Novidades", novidades(m)) + "</div>");
      } },
      b: { nome: "Versão em destaque", porque: "Instalada e disponível em números grandes, com o botão logo ao lado: quem abre quer saber se tem algo novo e atualizar.", render: function (c) {
        var m = M(c.estado), a = m.atualizacao;
        var stats = '<div class="stats stats-vertical sm:stats-horizontal bg-base-100 border border-base-300 w-full"><div class="stat"><div class="stat-title">Instalada</div><div class="stat-value text-2xl">' + e(a.atual) + '</div><div class="stat-desc">' + e(a.checado ? "checada " + a.checado : "ainda não checada") + '</div></div><div class="stat"><div class="stat-title">Disponível</div><div class="stat-value text-2xl">' + e(a.nova || "—") +
          '</div><div class="stat-desc">' + (a.nova ? "uma frase sobre ela abaixo" : "nada novo") + '</div><div class="stat-actions flex gap-2">' + botoesAtual(c) + "</div></div></div>";
        return atualCab(c, '<div class="flex flex-col gap-4">' + stats + localErro(c) + jobsAtual(c) + '<p class="text-xs text-muted">O Auto-sync só checa; aplicar é aqui ou pelo ícone. Se a saúde do Core falhar, o Brain volta sozinho para a versão anterior; as extensões oficiais atualizam junto.</p>' + cartao("Novidades", novidades(m)) + "</div>", "");
      } },
      c: { nome: "Novidades primeiro", porque: "Começa pelo que muda para você, uma frase por versão; o botão aparece numa faixa quando há versão nova.", render: function (c) {
        var m = M(c.estado), a = m.atualizacao;
        var faixa = a.nova ? '<div role="alert" class="alert alert-soft alert-info text-sm"><span class="flex-1">A ' + e(a.nova) + " está disponível: " + e((a.versoes.find(function (v) { return v.v === a.nova; }) || { frase: "" }).frase) + '</span><button class="btn btn-sm btn-primary" data-acao="c2_atualizar">Atualizar agora</button></div>'
          : '<div class="flex flex-wrap items-center gap-2 text-sm"><span class="flex-1">Você está na ' + e(a.atual) + ".</span>" + botoesAtual(c) + "</div>";
        return atualCab(c, '<div class="flex flex-col gap-4">' + faixa + localErro(c) + jobsAtual(c) + cartao("Novidades", novidades(m, true)) + "</div>", "");
      } },
      d: { nome: "O plano antes do clique", porque: "Mostra os passos que a atualização vai fazer antes de você clicar, incluindo a volta automática: tira o medo de atualizar.", render: function (c) {
        var m = M(c.estado), a = m.atualizacao, rodar = emCurso(c.estado, "atualizar") || M(c.estado).jobs.atualizar;
        var plano = rodar ? jobsAtual(c) : '<ul class="steps steps-vertical">' + passosAtualizar(m).map(function (p) { return '<li class="step">' + e(typeof p === "string" ? p : p[0]) + "</li>"; }).join("") + "</ul>" +
          '<p class="text-xs text-muted">A volta automática julga só o Core: uma extensão local que falhe fica desligada sozinha, com o erro e um botão para corrigir.</p>' + job(c.estado, "procurar") +
          '<div class="flex gap-2">' + botoesAtual(c) + "</div>";
        return atualCab(c, '<div class="grid lg:grid-cols-2 gap-4 items-start">' + cartao(a.nova ? "Atualizar para a " + a.nova : "Como uma atualização acontece", statusAtual(m) + localErro(c) + plano) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Novidades</summary><div class="collapse-content">' + novidades(m) + "</div></details></div>", "");
      } }
    }
  });

  // =====================================================================================================
  // Sugestões (J-06, Q-02, spec/06 §8)
  // =====================================================================================================
  var REGRAS = [
    ["CPF", /\b\d{3}\.\d{3}\.\d{3}-\d{2}\b/], ["CNPJ", /\b\d{2}\.\d{3}\.\d{3}\/\d{4}-\d{2}\b/], ["e-mail", /[^\s@]+@[^\s@]+\.[a-z]{2,}/i],
    ["menção com @", /(^|\s)@[a-z0-9-]+/i], ["código interno", /\b(TASK|GOAL|PROJ|SRC|ASK|PROP|DEC|WIN|OPP|PROC|FOCUS|FB)-\d+/],
    ["link fora do github.com", /https?:\/\/(?!(github\.com|example\.|localhost))/i], ["endereço IP", /\b\d{1,3}(\.\d{1,3}){3}\b/],
    ["telefone", /\(?\b\d{2}\)?\s?9?\d{4}-?\d{4}\b/], ["caminho de arquivo", /(~\/|\/Users\/|\/home\/|[A-Z]:\\)/]];
  function guardar(titulo, texto) {
    var linhas = [String(titulo || "")].concat(String(texto || "").split("\n"));
    for (var i = 0; i < linhas.length; i++) {
      for (var r = 0; r < REGRAS.length; r++) if (REGRAS[r][1].test(linhas[i])) return { ok: false, linha: i, tipo: REGRAS[r][0] };
    }
    return { ok: true };
  }
  function ondeLinha(g) { return g.linha === 0 ? "No título" : "Linha " + g.linha; }
  function guardaHtml(m) {
    var g = m.sugestoes.guarda;
    if (!g) return '<p class="text-xs text-muted">O guarda de texto público roda antes de aprovar. Ele recusa dado pessoal ou da empresa, códigos internos, links fora do github.com e menções, e diz só o tipo e a linha, nunca o valor.</p>';
    if (g.ok) return '<div role="alert" class="alert alert-soft alert-success text-sm">✓ Passou no guarda de texto público.</div>';
    return '<div role="alert" class="alert alert-soft alert-error text-sm"><span>' + e(ondeLinha(g)) + ": " + e(g.tipo) + ". Reescreva essa linha, ou peça ao agente para reescrever com a padaria demo.</span></div>";
  }
  function semGithub(m) {
    if (!portaLigada(m, "sugestoes")) return '<p class="text-xs text-muted">A porta 7 (Sugestões) está desligada: você escreve e verifica aqui, mas nada sai até ligar a porta.</p>';
    return m.conexoes.github.conectado ? "" : '<p class="text-xs text-muted">Sem conexão com o GitHub: Enviar abre o formulário de nova issue do GitHub já preenchido com o texto aprovado, e você envia lá. <a class="link" data-ir="#/cfg-conexoes?ver=github">Conectar</a></p>';
  }
  function sugForm(c, opts) {
    opts = opts || {};
    var m = M(c.estado), r = m.sugestoes.rascunho;
    var botoes = opts.so ? opts.so : ["verificar", "reescrever", "salvar", "enviar"];
    var B_ = { verificar: ["Verificar o texto", ""], reescrever: ["Pedir ao agente para reescrever", "btn-ghost"], salvar: ["Salvar rascunho", "btn-ghost"], enviar: ["Aprovar texto exato e enviar", "btn-primary"], ligar7: ["Ligar a porta 7", "btn-primary"] };
    if (!portaLigada(m, "sugestoes")) botoes = botoes.map(function (b) { return b === "enviar" ? "ligar7" : b; });
    return '<form class="flex flex-col gap-3" data-acao="c2_sug"><input type="hidden" name="passo" value="salvar">' +
      '<div class="grid sm:grid-cols-[10rem_minmax(0,1fr)] gap-3"><label class="flex flex-col gap-1"><span class="text-sm">Tipo</span><select class="select w-full" name="tipo">' + ["Sugestão", "Bug"].map(function (t) { return "<option" + (t === r.tipo ? " selected" : "") + ">" + t + "</option>"; }).join("") + "</select></label>" +
      '<label class="flex flex-col gap-1"><span class="text-sm">Título</span><input class="input w-full" name="titulo" value="' + e(r.titulo || "") + '" placeholder="O que você quer que mude"></label></div>' +
      '<label class="flex flex-col gap-1"><span class="text-sm">Texto</span><textarea class="textarea w-full font-mono text-sm" rows="' + (opts.linhas || 6) + '" name="texto" placeholder="O que acontece, o que você esperava e um exemplo com a padaria demo">' + e(r.texto || "") + "</textarea></label>" +
      (opts.semGuarda ? "" : guardaHtml(m)) + '<div class="flex flex-wrap gap-2">' + botoes.map(function (b) {
        return '<button class="btn btn-sm ' + B_[b][1] + '" onclick="this.form.passo.value=\'' + b + '\'">' + e(B_[b][0]) + "</button>";
      }).join("") + "</div>" + semGithub(m) + "</form>";
  }
  function previa(m) {
    var r = m.sugestoes.rascunho, linhas = String(r.texto || "").split("\n"), g = m.sugestoes.guarda;
    if (!r.titulo && !r.texto) return '<p class="text-sm text-muted">Escreva ao lado: aqui aparece exatamente o que vai para o GitHub público, título e corpo.</p>';
    return '<div class="flex flex-col gap-2"><p class="font-semibold">[' + e(r.tipo) + "] " + e(r.titulo || "") + "</p>" +
      '<ol class="font-mono text-sm flex flex-col">' + linhas.map(function (l, i) {
        var ruim = g && !g.ok && g.linha === i + 1;
        return '<li class="flex gap-2' + (ruim ? " text-error" : "") + '"><span class="text-muted w-5 text-right shrink-0">' + (i + 1) + "</span><span>" + (ruim ? "[recusada pelo guarda: " + e(g.tipo) + "]" : e(l)) + "</span></li>";
      }).join("") + '</ol><p class="text-xs text-muted">Vai para BVLCQ/Brain · digest ' + e(digest(r.tipo + r.titulo + r.texto)) + " · você aprova exatamente isto</p></div>";
  }
  function enviadas(c) {
    var m = M(c.estado), l = m.sugestoes.enviadas;
    if (!l.length) return '<p class="text-sm text-muted">Nenhuma sugestão enviada ainda. Cada uma vira uma issue pública em BVLCQ/Brain, e o estado dela volta para cá todo dia.</p>';
    return '<ul class="flex flex-col">' + l.map(function (f) {
      var cor = /aberta/.test(f.estado) ? "badge-info" : /concluída/.test(f.estado) ? "badge-success" : "badge-ghost";
      return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft text-sm"><span class="badge badge-sm badge-ghost font-mono">' + e(f.id) + '</span><span class="flex-1 min-w-0">[' + e(f.tipo) + "] " + e(f.titulo) +
        '<span class="block text-xs text-muted">' + (f.issue ? "issue " + e(f.issue) : "pelo formulário do GitHub, esperando o sync") + " · " + e(B.relativo(f.dia)) + '</span></span><span class="badge badge-sm badge-soft ' + cor + '">' + e(f.estado) + "</span>" +
        (f.estado === "aberta" ? '<button class="btn btn-ghost btn-xs" data-acao="c2_sug_retirar" data-id="' + e(f.id) + '">Fechar a issue</button>' : "") + "</li>";
    }).join("") + "</ul>" + (portaLigada(m, "sugestoes") ? '<div class="flex gap-2 pt-2"><button class="btn btn-ghost btn-xs" data-acao="c2_sug_sync">Sincronizar agora</button></div>' : "") + job(c.estado, "sync");
  }
  function novaBotao() { return '<button class="btn btn-sm" data-acao="c2_sug_nova">Nova sugestão</button>'; }
  function sugCab(c, corpo, acoes) { return secao(c, "cfg-sugestoes", "Sugestões", "vai para o GitHub público do Brain, sem dado seu", acoes === undefined ? novaBotao() : acoes, '<div class="mb-4">' + job(c.estado, "publicar") + "</div>" + corpo); }

  Proto.tela("cfg-sugestoes", {
    titulo: "Configurações › Sugestões",
    recomendada: "e",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Formulário com o guarda embaixo", porque: "Escrever, ver o que o guarda recusou e aprovar, de cima para baixo; as enviadas ficam no fim.", render: function (c) {
        return sugCab(c, '<div class="flex flex-col gap-4">' + cartao("Nova sugestão", sugForm(c)) + cartao("Enviadas", enviadas(c)) + "</div>");
      } },
      b: { nome: "Rascunho e enviadas lado a lado", porque: "Você escreve à esquerda vendo o que já mandou à direita: evita mandar duas vezes a mesma ideia.", render: function (c) {
        return sugCab(c, '<div class="grid lg:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] gap-4 items-start">' + cartao("Rascunho", sugForm(c, { linhas: 8 })) + cartao("Enviadas", enviadas(c)) + "</div>");
      } },
      c: { nome: "Em três passos", porque: "Escrever, passar no guarda e aprovar o texto exato viram três passos visíveis: deixa claro que nada sobe sem o seu ok.", render: function (c) {
        var m = M(c.estado), r = m.sugestoes.rascunho, g = m.sugestoes.guarda, escrito = !!(r.titulo && r.texto);
        var steps = '<ul class="steps w-full"><li class="step' + (escrito ? " step-primary" : "") + '">Escrever</li><li class="step' + (g && g.ok ? " step-primary" : "") + '">Passar no guarda</li><li class="step">Aprovar e enviar</li></ul>';
        return sugCab(c, '<div class="flex flex-col gap-4">' + steps + cartao(!escrito ? "1 · Escreva" : !(g && g.ok) ? "2 · Passe no guarda de texto público" : "3 · Aprove o texto exato",
          sugForm(c, { so: !escrito ? ["salvar", "verificar"] : !(g && g.ok) ? ["verificar", "reescrever", "salvar"] : ["enviar", "verificar", "salvar"] })) + cartao("Enviadas", enviadas(c)) + "</div>");
      } },
      d: { nome: "Lista primeiro", porque: "O que você já mandou e o estado de cada issue vem no topo; escrever uma nova abre embaixo, quando precisar.", render: function (c) {
        var r = M(c.estado).sugestoes.rascunho, aberto = !!(r.titulo || r.texto);
        return sugCab(c, '<div class="flex flex-col gap-4">' + cartao("Enviadas", enviadas(c)) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"' + (aberto ? " open" : "") + '><summary class="collapse-title font-medium">Escrever uma sugestão' + (aberto ? " · rascunho guardado" : "") + '</summary><div class="collapse-content">' + sugForm(c) + "</div></details></div>");
      } },
      e: { nome: "Prévia do que sobe", porque: "Ao lado do formulário, exatamente o título e o corpo que vão ficar públicos, com a linha recusada marcada: você aprova o que está vendo.", render: function (c) {
        var m = M(c.estado);
        return sugCab(c, '<div class="flex flex-col gap-4"><div class="grid lg:grid-cols-2 gap-4 items-start">' + cartao("Rascunho", sugForm(c, { linhas: 8 })) + cartao("O que vai para o GitHub", previa(m)) + "</div>" + cartao("Enviadas", enviadas(c)) + "</div>");
      } }
    }
  });

  // =====================================================================================================
  // Aparência (E-19, U1, Q-12, O-09)
  // =====================================================================================================
  var PAGINAS = [["inicio", "Início", null, "1"], ["tarefas", "Tarefas", null, "2"], ["revisao", "Revisão", null, "3"], ["planejamento", "Planejamento", null, "4"],
    ["portfolio", "Portfólio", "opportunities", "5"], ["documentos", "Documentos", null, "6"], ["pessoas", "Pessoas", null, "7"], ["foco", "Foco", "focus", "8"],
    ["relatorios", "Relatórios", "reports", "9"], ["decisoes", "Decisões", null, ""], ["conquistas", "Conquistas", null, ""], ["linha", "Linha do tempo", null, ""], ["cfg-visao", "Configurações", null, ""]];
  var TECLAS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"];
  function temaAtual() { var t = null; try { t = localStorage.getItem(KTEMA); } catch (x) {} return t === "claro" || t === "escuro" ? t : "auto"; }
  var TEMAS = [["claro", "Claro", "sempre claro"], ["escuro", "Escuro", "sempre escuro"], ["auto", "Automático", "segue o sistema até você escolher"]];
  function mini(tema) {
    return '<div data-theme="' + tema + '" class="flex-1 rounded-box border border-base-300 bg-base-200 p-2 flex gap-2 h-20"><div class="w-1/4 rounded bg-base-100 border border-base-300"></div><div class="flex-1 flex flex-col gap-1"><div class="h-2 w-2/3 rounded bg-base-content opacity-70"></div><div class="h-2 w-1/2 rounded bg-base-content opacity-30"></div><div class="mt-auto h-4 w-12 rounded bg-primary"></div></div></div>';
  }
  function previaTema(id) { return id === "claro" ? mini("brain") : id === "escuro" ? mini("brain-escuro") : '<div class="flex gap-1">' + mini("brain") + mini("brain-escuro") + "</div>"; }
  function temaCartoes() {
    var at = temaAtual();
    return '<div class="grid sm:grid-cols-3 gap-3">' + TEMAS.map(function (t) {
      return '<button class="card card-border bg-base-100 text-left' + (t[0] === at ? " border-primary border-2" : "") + '" data-acao="c2_tema" data-tema="' + t[0] + '" aria-pressed="' + (t[0] === at) + '"><div class="card-body gap-2 p-3"><p class="font-semibold">' + e(t[1]) + (t[0] === at ? ' <span class="badge badge-sm badge-soft badge-primary">atual</span>' : "") + '</p><p class="text-xs text-muted">' + e(t[2]) + "</p>" + previaTema(t[0]) + "</div></button>";
    }).join("") + "</div>";
  }
  function temaJoin() {
    var at = temaAtual();
    return '<div class="join">' + TEMAS.map(function (t) { return '<button class="join-item btn btn-sm' + (t[0] === at ? " btn-active" : "") + '" data-acao="c2_tema" data-tema="' + t[0] + '">' + e(t[1]) + "</button>"; }).join("") + "</div>";
  }
  function notaExt() { return '<p class="text-xs text-muted">Telas de extensões herdam os dois temas: só usam os componentes e os tokens do Brain e não podem trazer CSS próprio.</p>'; }
  function paginasVis() { return PAGINAS.filter(function (p) { return B.ligada(p[2]); }); }
  function teclasForm(c, compacto) {
    var t = M(c.estado).teclas;
    return '<form class="flex flex-col gap-2" data-acao="c2_teclas"><div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Página</th><th>Tecla</th>' + (compacto ? "" : "<th>Padrão</th>") + "</tr></thead><tbody>" + paginasVis().map(function (p) {
      return '<tr><td>' + e(p[1]) + (p[2] ? ' <span class="text-xs text-muted">extensão</span>' : "") + '</td><td><select class="select select-sm w-20" name="k_' + e(p[0]) + '" onchange="this.form.requestSubmit()" aria-label="Tecla de ' + e(p[1]) + '"><option value="">—</option>' +
        TECLAS.map(function (k) { return '<option value="' + k + '"' + (t[p[0]] === k ? " selected" : "") + ">" + k + "</option>"; }).join("") + "</select></td>" + (compacto ? "" : '<td class="text-muted">' + e(p[3] || "—") + "</td>") + "</tr>";
    }).join("") + '</tbody></table></div><div class="flex flex-wrap items-center gap-2"><button class="btn btn-ghost btn-sm" type="button" data-acao="c2_teclas_padrao">Voltar ao padrão</button><span class="text-xs text-muted">Core: 1 a 7; extensões pegam a próxima livre entre 8, 9 e 0.</span></div></form>';
  }
  function teclado(c) {
    var t = M(c.estado).teclas;
    return '<div class="grid grid-cols-5 sm:grid-cols-10 gap-2">' + TECLAS.map(function (k) {
      var p = PAGINAS.find(function (x) { return t[x[0]] === k; });
      var off = p && !B.ligada(p[2]);
      return '<div class="flex flex-col items-center gap-1"><kbd class="kbd">' + k + '</kbd><span class="text-2xs text-center ' + (p && !off ? "" : "text-muted") + '">' + e(p ? p[1] + (off ? " (desligada)" : "") : "livre") + "</span></div>";
    }).join("") + "</div>";
  }
  function appBox(c) {
    var m = M(c.estado), a = m.app;
    return '<div class="flex flex-wrap items-center gap-3"><p class="text-sm flex-1 min-w-0">' + (a.instalado ? "Instalado como app no " + e(a.navegador) + ": janela própria, com o mesmo tema." : "Abra o Brain numa janela própria, fora das abas do navegador. É o mesmo passo do assistente de configuração.") + "</p>" +
      '<button class="btn btn-sm" data-acao="c2_app">' + (a.instalado ? "Instalar de novo…" : "Instalar como app…") + "</button></div>" + job(c.estado, "app");
  }
  function apCab(c, corpo) { return secao(c, "cfg-aparencia", "Aparência", "tema, teclas de número e o app", "", corpo); }

  Proto.tela("cfg-aparencia", {
    titulo: "Configurações › Aparência",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Cartões de tema e tabela de teclas", porque: "Os três temas com uma prévia de verdade, para escolher vendo; as teclas numa tabela simples, página por página.", render: function (c) {
        return apCab(c, '<div class="flex flex-col gap-4">' + cartao("Tema", temaCartoes() + notaExt()) + cartao("Teclas de número", '<p class="text-sm text-muted">Cada página pode ter uma tecla. Troque à vontade; uma tecla só leva a uma página.</p>' + teclasForm(c)) + cartao("App", appBox(c)) + "</div>");
      } },
      b: { nome: "Teclado desenhado", porque: "As teclas de 1 a 0 aparecem como um teclado com a página embaixo de cada uma: mostra de cara quais estão livres.", render: function (c) {
        return apCab(c, '<div class="flex flex-col gap-4">' + cartao("Tema", '<div class="flex flex-wrap items-center gap-3">' + temaJoin() + '<span class="text-xs text-muted">Automático segue o sistema até você escolher.</span></div>' + notaExt()) +
          cartao("Teclas de número", teclado(c) + '<details class="text-sm"><summary class="cursor-pointer text-muted">Trocar as teclas</summary><div class="pt-2">' + teclasForm(c, true) + "</div></details>") + cartao("App", appBox(c)) + "</div>");
      } },
      c: { nome: "Abas: Tema · Teclas · App", porque: "Uma coisa por vez, em abas: a tela fica curta no celular e cada aba cabe sem rolar.", render: function (c) {
        var aba = ["tema", "teclas", "app"].indexOf(c.query.aba) >= 0 ? c.query.aba : "tema";
        var abas = '<div role="tablist" class="tabs tabs-border mb-4">' + [["tema", "Tema"], ["teclas", "Teclas"], ["app", "App"]].map(function (a) {
          return '<a role="tab" class="tab' + (a[0] === aba ? " tab-active" : "") + '" data-ir="#/cfg-aparencia?aba=' + a[0] + '">' + a[1] + "</a>";
        }).join("") + "</div>";
        var corpo = aba === "tema" ? cartao("", temaCartoes() + notaExt()) : aba === "teclas" ? cartao("", teclado(c) + teclasForm(c)) : cartao("", appBox(c));
        return apCab(c, abas + corpo);
      } },
      d: { nome: "Lista de ajustes", porque: "Cada ajuste numa linha, com o controle à direita, como nos ajustes do sistema: tudo à vista, pouco espaço.", render: function (c) {
        var t = M(c.estado).teclas, usadas = PAGINAS.filter(function (p) { return t[p[0]] && B.ligada(p[2]); }).length;
        function linha(nome, desc, ctrl) { return '<li class="flex flex-wrap items-center gap-3 py-3 border-t border-line-soft first:border-t-0"><div class="flex-1 min-w-0"><p class="font-medium">' + e(nome) + '</p><p class="text-xs text-muted">' + e(desc) + "</p></div>" + ctrl + "</li>"; }
        return apCab(c, '<section class="card card-border bg-base-100"><ul class="card-body gap-0">' +
          linha("Tema", "Automático segue o sistema até você escolher. Extensões herdam os dois temas.", temaJoin()) +
          linha("Teclas de número", usadas + " páginas com tecla", '<a class="btn btn-sm" data-ir="#/cfg-aparencia?aba=teclas">Editar</a>') +
          linha("App", M(c.estado).app.instalado ? "instalado, janela própria" : "não instalado", '<button class="btn btn-sm" data-acao="c2_app">Instalar como app…</button>') + "</ul></section>" +
          job(c.estado, "app") + (c.query.aba === "teclas" ? '<div class="mt-4">' + cartao("Teclas de número", teclasForm(c)) + "</div>" : ""));
      } }
    }
  });

  // =====================================================================================================
  // Instância (B-09, B-10, C-08, N-10, O-04, O-08)
  // =====================================================================================================
  var SOS = [
    { id: "mac", nome: "macOS 15 · arm64", pasta: "~/Library/Application Support/Brain", servico: "launchd (com.bvlcq.brain)", icone: "no Dock", cli: "~/.local/bin/brain" },
    { id: "win", nome: "Windows 11 + WSL2", pasta: "~/.local/share/brain, dentro do WSL2", servico: "systemd do usuário, no WSL2", icone: "na área de trabalho do Windows", cli: "brain, no terminal do WSL2" },
    { id: "linux", nome: "Ubuntu 24.04", pasta: "~/.local/share/brain", servico: "systemd do usuário", icone: "no lançador", cli: "~/.local/bin/brain" }];
  var ITENS_DESINSTALAR = [["servico", "O serviço que mantém o Brain no ar"], ["icone", "O ícone do app"], ["cli", "O comando brain no terminal"], ["versoes", "As versões antigas guardadas"], ["agentes", "O registro do Brain nos seus agentes (MCP)"]];
  function soAtual(m) { return SOS.find(function (x) { return x.id === m.instancia.so; }) || SOS[0]; }
  function ficha(m, so) {
    var i = m.instancia;
    so = so || soAtual(m);
    return kv([["Versão", "Brain " + m.atualizacao.atual], ["Sistema", so.nome], ["Pasta de dados", '<span class="font-mono text-sm">' + e(so.pasta) + "</span>", true], ["Serviço", so.servico + " · um processo só"], ["Ícone", so.icone], ["Comando", so.cli], ["Servidor MCP", i.mcp], ["Endereço", i.endereco]]);
  }
  function pacote(c) {
    var m = M(c.estado);
    return '<div class="flex flex-wrap items-center gap-2"><button class="btn btn-sm" data-acao="c2_pacote">Gerar pacote de suporte</button>' + (m.instancia.pacote ? '<button class="btn btn-ghost btn-sm" data-acao="c2_mostrar_pasta" data-nome="' + e(m.instancia.pacote) + '">Mostrar na pasta</button>' : "") +
      '<span class="text-xs text-muted">Logs e checagens, sem segredos nem dados pessoais.</span></div>' + job(c.estado, "pacote");
  }
  function brain2(c) {
    if (!B.ligada("brain2_import")) return "";
    var b = M(c.estado).instancia.brain2;
    var imp = '<a class="btn btn-sm btn-ghost" data-ir="#/imp-origem">Importar do Brain 2</a>';
    if (!b) return '<p class="text-sm">Você não veio do Brain 2 nesta máquina. Se tiver dados lá, dá para importar quando quiser.</p><div>' + imp + "</div>";
    if (b.voltou) return '<div role="alert" class="alert alert-soft alert-info text-sm"><span class="flex-1">O Brain 2 voltou a ser o seu Brain, com a pasta dele. Os dados do Brain 3 estão guardados, parados.</span><button class="btn btn-sm" data-acao="c2_brain3_de_novo">Trocar de novo para o Brain 3</button></div>';
    return '<p class="text-sm">Trocado ' + e(B.relativo(b.trocado)) + " (" + e(B.data(b.trocado)) + "). A pasta do Brain 2 está intacta em <span class=\"font-mono\">" + e(b.pasta) + "</span>.</p>" +
      '<div class="flex flex-wrap gap-2"><a class="btn btn-sm" data-ir="#/cfg-instancia/brain2">Voltar para o Brain 2…</a>' + imp + "</div>";
  }
  function desinstalarTexto() { return '<p class="text-sm">Remove o serviço, o ícone, o comando, as versões e os registros nos agentes, perguntando cada um. Seus dados ficam, a menos que você marque apagar e digite o nome da pasta.</p>'; }
  function desinstalarBotao() { return '<div><a class="btn btn-sm btn-error btn-soft" data-ir="#/cfg-instancia/desinstalar">Desinstalar…</a></div>'; }
  function desinstalado(c) {
    var d = M(c.estado).instancia.desinstalado;
    if (!d) return "";
    return '<div role="alert" class="alert alert-soft alert-warning text-sm mb-4"><span class="flex-1">Simulação: ' + e(d.itens) + " ite" + (d.itens === 1 ? "m removido" : "ns removidos") + ". " + (d.apagou ? "Os dados também seriam apagados." : "Seus dados ficaram na pasta de dados.") + ' No protótipo nada some de verdade.</span><button class="btn btn-sm" data-acao="c2_reinstalar">Desfazer a simulação</button></div>';
  }
  function gatesInst(c) {
    var m = M(c.estado);
    if (c.params[0] === "desinstalar") {
      return gate("Desinstalar o Brain", '<form class="flex flex-col gap-3" data-acao="c2_desinstalar"><p class="text-sm">Marque o que sai. Cada item é perguntado; nada aqui apaga seus dados.</p>' +
        ITENS_DESINSTALAR.map(function (i) { return '<label class="label text-sm"><input type="checkbox" class="checkbox checkbox-sm" name="i_' + i[0] + '" value="sim" checked> ' + e(i[1]) + "</label>"; }).join("") +
        '<div class="rounded-box border border-error p-3 flex flex-col gap-2"><label class="label text-sm"><input type="checkbox" class="checkbox checkbox-sm checkbox-error" name="apagar" value="sim"> Apagar também meus dados</label>' +
        '<label class="flex flex-col gap-1"><span class="text-xs text-muted">Para apagar, digite o nome da pasta de dados: Brain</span><input class="input input-sm w-full sm:w-64" name="confirmacao" autocomplete="off"></label></div>' +
        '<div class="flex gap-2"><button class="btn btn-error btn-sm">Desinstalar</button><a class="btn btn-ghost btn-sm" data-ir="#/cfg-instancia">Cancelar</a></div></form>');
    }
    if (c.params[0] === "brain2" && m.instancia.brain2) {
      return gate("Voltar para o Brain 2?", '<ol class="list-decimal pl-5 text-sm flex flex-col gap-1"><li>O Brain 3 para e sai dos seus agentes.</li><li>O Brain 2 volta a abrir com a pasta dele, intacta. Os dois nunca usam os mesmos dados.</li><li>Os dados do Brain 3 ficam guardados, para trocar de novo quando quiser.</li></ol>' +
        '<p class="text-sm text-muted">O que você fez no Brain 3 desde a troca não vai para o Brain 2.</p><div class="flex gap-2"><button class="btn btn-warning btn-sm" data-acao="c2_voltar_brain2">Voltar para o Brain 2</button><a class="btn btn-ghost btn-sm" data-ir="#/cfg-instancia">Cancelar</a></div>');
    }
    return "";
  }
  function instCab(c, corpo) { return secao(c, "cfg-instancia", "Instância", "onde o Brain mora, suporte e desinstalar", "", gatesInst(c) + desinstalado(c) + corpo); }

  Proto.tela("cfg-instancia", {
    titulo: "Configurações › Instância",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Cartões empilhados", porque: "Esta instalação, o Brain 2 e Desinstalar, um cartão para cada, na ordem em que você costuma precisar.", render: function (c) {
        var m = M(c.estado), b2 = brain2(c);
        return instCab(c, '<div class="flex flex-col gap-4">' + cartao("Esta instalação", ficha(m) + pacote(c)) + (b2 ? cartao("Brain 2", b2) : "") + cartao("Desinstalar", desinstalarTexto() + desinstalarBotao()) + "</div>");
      } },
      b: { nome: "Ficha técnica", porque: "Tudo o que o suporte pergunta numa tabela só, com as ações numa barra embaixo: para copiar e colar num pedido de ajuda.", render: function (c) {
        var m = M(c.estado), so = soAtual(m), i = m.instancia, b2 = brain2(c);
        var linhas = [["Versão", "Brain " + m.atualizacao.atual], ["Sistema", so.nome], ["Pasta de dados", so.pasta], ["Serviço", so.servico + " · um processo só"], ["Ícone", so.icone], ["Comando", so.cli], ["Servidor MCP", i.mcp], ["Endereço", i.endereco]];
        return instCab(c, '<div class="flex flex-col gap-4"><div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><tbody>' + linhas.map(function (l) { return '<tr><th class="w-40 font-normal text-muted">' + e(l[0]) + '</th><td class="font-mono text-sm">' + e(l[1]) + "</td></tr>"; }).join("") + "</tbody></table></div>" +
          pacote(c) + (b2 ? cartao("Brain 2", b2) : "") + '<div class="flex flex-wrap items-center gap-3 border-t border-base-300 pt-4">' + desinstalarBotao() + '<span class="text-xs text-muted">Desinstalar pergunta item a item e não apaga seus dados.</span></div></div>');
      } },
      c: { nome: "Por sistema", porque: "Os caminhos mudam por sistema, o comportamento não: abas para macOS, Windows e Ubuntu ajudam quando você instala em outra máquina.", render: function (c) {
        var m = M(c.estado), atual = soAtual(m), sel = SOS.find(function (x) { return x.id === c.query.so; }) || atual, b2 = brain2(c);
        var abas = '<div role="tablist" class="tabs tabs-border mb-3">' + SOS.map(function (x) { return '<a role="tab" class="tab' + (x === sel ? " tab-active" : "") + '" data-ir="#/cfg-instancia?so=' + x.id + '">' + e(x.nome) + (x === atual ? " · este" : "") + "</a>"; }).join("") + "</div>";
        return instCab(c, '<div class="flex flex-col gap-4">' + cartao("Onde o Brain mora", abas + ficha(m, sel) + (sel === atual ? "" : '<p class="text-xs text-muted">Este computador é ' + e(atual.nome) + ". Em " + e(sel.nome) + " o Brain se comporta igual; mudam só os caminhos.</p>") + pacote(c)) +
          '<div class="grid md:grid-cols-2 gap-4">' + (b2 ? cartao("Brain 2", b2) : "") + cartao("Desinstalar", desinstalarTexto() + desinstalarBotao()) + "</div></div>");
      } },
      d: { nome: "Zona de perigo separada", porque: "O dia a dia (onde mora, pacote de suporte, importar) em cima; voltar para o Brain 2 e desinstalar ficam embaixo, numa zona marcada, longe de um clique distraído.", render: function (c) {
        var m = M(c.estado), b = m.instancia.brain2, temB2 = B.ligada("brain2_import");
        var perigo = '<section class="card card-border border-error bg-base-100"><div class="card-body gap-4"><h2 class="card-title text-base">Zona de perigo</h2>' +
          (temB2 && b && !b.voltou ? '<div class="flex flex-wrap items-center gap-3"><div class="flex-1 min-w-0"><p class="font-medium">Voltar para o Brain 2</p><p class="text-sm text-muted">Trocado ' + e(B.relativo(b.trocado)) + '. A pasta do Brain 2 está intacta.</p></div><a class="btn btn-sm btn-warning btn-soft" data-ir="#/cfg-instancia/brain2">Voltar para o Brain 2…</a></div>' : "") +
          '<div class="flex flex-wrap items-center gap-3"><div class="flex-1 min-w-0"><p class="font-medium">Desinstalar</p><p class="text-sm text-muted">Pergunta item a item. Seus dados ficam, a menos que você marque e digite o nome da pasta.</p></div><a class="btn btn-sm btn-error btn-soft" data-ir="#/cfg-instancia/desinstalar">Desinstalar…</a></div></div></section>';
        var b2 = temB2 ? (b && b.voltou ? brain2(c) : '<div class="flex flex-wrap items-center gap-2 text-sm"><span class="flex-1">' + (b ? "Ainda tem algo no Brain 2? Dá para importar de novo." : "Tem dados no Brain 2? Dá para importar quando quiser.") + '</span><a class="btn btn-sm btn-ghost" data-ir="#/imp-origem">Importar do Brain 2</a></div>') : "";
        return instCab(c, '<div class="flex flex-col gap-4">' + cartao("Esta instalação", ficha(m) + pacote(c) + b2) + perigo + "</div>");
      } }
    }
  });

  // =====================================================================================================
  // Ações (prefixo c2_)
  // =====================================================================================================
  function A(nome, fn) { Proto.acao("c2_" + nome, fn); }
  A("job_fechar", function (s, d) { delete M(s).jobs[d.chave]; return {}; });

  // Conexões
  A("sondar", function (s) {
    if (!B.ligada("google")) return { aviso: "A extensão Google está desligada", tipo: "erro" };
    if (!iniciar(s, "sondar", "Sondar as ferramentas do Google", ["Abrir o agente só com a lista de ferramentas", "Ler as entradas de cada ferramenta do Google", "Ligar cada ferramenta às fontes e às portas"], "sondar")) return { aviso: "A sondagem já está rodando", tipo: "erro" };
    return { aviso: "Sondando pelo seu agente" };
  });
  A("github_conectar", function (s) { M(s).conexoes.github.codigo = "WDJB-MJHT"; return { aviso: "Digite o código no github.com" }; });
  A("github_cancelar", function (s) { M(s).conexoes.github.codigo = ""; return { aviso: "Conexão cancelada" }; });
  A("github_confirmar", function (s) {
    iniciar(s, "github", "Conectar o GitHub", ["Código aceito no github.com", "Token limitado às issues de BVLCQ/Brain", "Guardado cifrado, como credencial"], "github");
    return { aviso: "Esperando o GitHub confirmar" };
  });
  A("github_testar", function (s) {
    if (!iniciar(s, "github_teste", "Testar a conexão com o GitHub", ["Ler a instalação do app Brain (BVLCQ)", "Conferir a permissão: issues, leitura e escrita", "Conferir o alcance: só BVLCQ/Brain"], "github_teste")) return { aviso: "O teste já está rodando", tipo: "erro" };
    return { aviso: "Testando" };
  });
  A("github_desconectar", function (s) {
    var m = M(s); m.conexoes.github = { conectado: false, conta: "", desde: 0, codigo: "" }; delete m.jobs.github_teste;
    ativ(s, "você", "Desconectou o GitHub", "Sugestões passam a abrir o formulário do GitHub");
    return { aviso: "GitHub desconectado; o token foi apagado" };
  });

  // Portas
  A("porta", function (s, d) {
    var m = M(s), p = m.portas.find(function (x) { return x.id === d.id; }); if (!p) return {};
    if (p.ligada) {
      p.ligada = false;
      m.privacidade.consentimentos = m.privacidade.consentimentos.filter(function (k) { return k.porta !== p.id; });
      ativ(s, "você", "Desligou a porta " + p.n, p.nome);
      return { aviso: "Porta " + p.n + " desligada: nada mais sai por ela" };
    }
    if (p.google && !B.ligada("google")) return { aviso: "Esta porta usa o Google pelo agente: ligue a extensão Google antes", tipo: "erro" };
    if (p.google && !m.conexoes.google.sondado) return { aviso: "Sonde as ferramentas do Google em Conexões antes de ligar esta porta", tipo: "erro" };
    if (p.id === "pastas") return { ir: "#/cfg-portas/ligar" };
    ligarPorta(s, m, p);
    return { aviso: p.id === "backup" ? "Porta 4 ligada: backup semanal" : "Porta " + p.n + " ligada · cada execução pede " + p.aprovacao };
  });
  function ligarPorta(s, m, p) {
    p.ligada = true;
    if (p.id !== "backup") m.privacidade.consentimentos.unshift({ id: "CONS-" + (m.privacidade.consentimentos.length + 10), o_que: "Porta " + p.n + " · " + p.nome + " ligada", quando: 0, como: "ligada por você", porta: p.id });
    ativ(s, "você", "Ligou a porta " + p.n, p.nome);
  }
  A("porta_ligar6", function (s, d) {
    var m = M(s), p = m.portas.find(function (x) { return x.id === "pastas"; });
    if (!d.raiz || !d.raiz.trim()) return { aviso: "Cole o link da pasta raiz no Drive", tipo: "erro", ir: "#/cfg-portas/ligar" };
    if (d.concordo !== "sim") return { aviso: "Marque que entendeu o que o agente faz sozinho", tipo: "erro", ir: "#/cfg-portas/ligar" };
    p.ligada = true; p.raiz = d.raiz.trim();
    m.privacidade.consentimentos.unshift({ id: "CONS-" + (m.privacidade.consentimentos.length + 10), o_que: "Porta 6 · Pastas de oportunidade ligada", quando: 0, como: "aprovada uma vez, ao ligar (J-05)", porta: "pastas" });
    ativ(s, "você", "Ligou a porta 6", "pasta raiz: " + p.raiz);
    return { aviso: "Porta 6 ligada: o agente cria e sincroniza as pastas", ir: "#/cfg-portas" };
  });
  A("porta_testar", function (s, d) {
    var p = M(s).portas.find(function (x) { return x.id === d.id; }); if (!p) return {};
    if (!iniciar(s, "porta_" + p.id, "Testar a porta " + p.n, ["Abrir o agente só com as ferramentas desta porta", "Ler a pasta ou a agenda de volta, sem escrever", "Conferir que a marca do Brain é reconhecida"], "porta_teste")) return { aviso: "O teste já está rodando", tipo: "erro" };
    return { aviso: "Testando a porta " + p.n };
  });
  A("porta_desfazer", function (s, d) {
    var r = M(s).historico.find(function (x) { return x.id === d.id; }); if (!r) return {};
    r.desfeito = true; ativ(s, "você", "Desfez uma execução de porta", r.o_que);
    return { aviso: "Desfeito: " + r.o_que };
  });

  // Privacidade
  A("revogar", function (s, d) {
    var m = M(s), k = m.privacidade.consentimentos.find(function (x) { return x.id === d.id; }); if (!k) return {};
    m.privacidade.consentimentos = m.privacidade.consentimentos.filter(function (x) { return x !== k; });
    var p = m.portas.find(function (x) { return x.id === k.porta; }); if (p) p.ligada = false;
    ativ(s, "você", "Revogou um consentimento", k.o_que);
    return { aviso: "Consentimento revogado" + (p ? ": a porta " + p.n + " foi desligada" : "") };
  });

  // Backup
  A("backup_agora", function (s) {
    if (!iniciar(s, "backup", "Backup sob demanda", ["Fotografar o banco (VACUUM INTO)", "Copiar os arquivos", "Exportar os eventos (JSONL)", "Guardar a configuração e as preferências", "Escrever o manifesto (sha256)", "Verificar a cópia"], "backup")) return { aviso: "Um backup já está rodando", tipo: "erro" };
    return { aviso: "Backup começou; pode continuar usando o Brain" };
  });
  A("backup_salvar", function (s, d) {
    var b = M(s).backup;
    if (!d.pasta || !d.pasta.trim()) return { aviso: "Escolha uma pasta de backup", tipo: "erro" };
    b.pasta = d.pasta.trim(); b.dia = d.dia || b.dia; b.hora = d.hora || b.hora; b.manter = Number(d.manter) || b.manter;
    return { aviso: "Salvo: " + (/sábado|domingo/.test(b.dia) ? "todo " : "toda ") + b.dia + " às " + b.hora + ", mantendo as " + b.manter + " mais novas" };
  });
  A("mostrar_pasta", function (s, d) { return { aviso: "Abriria a pasta com " + (d.nome || "o arquivo") + " (no protótipo, só este aviso)" }; });
  A("restaurar", function (s, d) {
    var m = M(s), k = m.backup.copias.find(function (x) { return x.id === d.id; }); if (!k) return {};
    if (!iniciar(s, "restaurar", "Restaurar " + nomeCopia(k), ["Criar uma pasta de dados nova", "Abrir a cópia nela", "Conferir o manifesto (sha256)", "Trocar para a pasta restaurada", "Checar a saúde"], "restaurar", { id: k.id, nome: nomeCopia(k) })) return { aviso: "Uma restauração já está rodando", tipo: "erro" };
    return { aviso: "Restaurando numa pasta nova", ir: "#/cfg-backup" };
  });
  A("restaurar_voltar", function (s) {
    var m = M(s), r = m.backup.restaurado; m.backup.restaurado = null; delete m.jobs.restaurar;
    ativ(s, "você", "Voltou para a pasta de dados anterior", r ? r.anterior : "");
    return { aviso: "De volta à pasta anterior" };
  });

  // Atualização
  A("procurar", function (s) {
    if (!iniciar(s, "procurar", "Procurar atualização", ["Perguntar a versão mais nova (releases)", "Comparar com a instalada"], "procurar")) return { aviso: "Já está procurando", tipo: "erro" };
    return { aviso: "Procurando" };
  });
  A("atualizar", function (s) {
    var m = M(s); if (!m.atualizacao.nova) return { aviso: "Não há versão nova para instalar", tipo: "erro" };
    if (!iniciar(s, "atualizar", "Atualizar para a " + m.atualizacao.nova, passosAtualizar(m), "atualizar")) return { aviso: "A atualização já está rodando", tipo: "erro" };
    return { aviso: "Atualizando; pode continuar usando o Brain" };
  });
  A("religar_local", function (s) {
    var dl = M(s).dev_local; if (!dl) return {};
    dl.ligada = true; dl.erro = "";
    ativ(s, "você", "Religou a extensão local " + dl.nome, "pré-checagem passou");
    return { aviso: dl.nome + " religada" };
  });

  // Sugestões
  A("sug", function (s, d) {
    var m = M(s), g = m.sugestoes, r = g.rascunho;
    r.tipo = d.tipo === "Bug" ? "Bug" : "Sugestão"; r.titulo = String(d.titulo || "").trim(); r.texto = String(d.texto || "");
    if (d.passo === "salvar") { g.guarda = null; return { aviso: "Rascunho salvo" }; }
    if (d.passo === "ligar7") { ligarPorta(s, m, m.portas.find(function (x) { return x.id === "sugestoes"; })); return { aviso: "Porta 7 ligada · rascunho guardado · cada issue pede o texto exato" }; }
    if (!r.titulo || !r.texto.trim()) return { aviso: "Escreva um título e o texto", tipo: "erro" };
    if (d.passo === "reescrever") {
      var g0 = guardar(r.titulo, r.texto);
      if (g0.ok) { g.guarda = g0; return { aviso: "Nada a reescrever: o texto já passa no guarda" }; }
      var ls = r.texto.split("\n");
      if (g0.linha === 0) r.titulo = "Foco respeitar intervalos de almoço"; else ls[g0.linha - 1] = "Quem reportou: o padeiro-chefe da padaria demo.";
      r.texto = ls.join("\n"); g.guarda = guardar(r.titulo, r.texto);
      return { aviso: "O agente reescreveu " + (g0.linha === 0 ? "o título" : "a linha " + g0.linha) + " com a padaria demo" };
    }
    g.guarda = guardar(r.titulo, r.texto);
    if (!g.guarda.ok) return { aviso: ondeLinha(g.guarda) + ": " + g.guarda.tipo + ". Corrija antes de aprovar.", tipo: "erro" };
    if (d.passo === "verificar") return { aviso: "Passou no guarda de texto público" };
    if (!portaLigada(m, "sugestoes")) return { aviso: "A porta 7 (Sugestões) está desligada: ligue para enviar", tipo: "erro" };
    // enviar: aprovar o texto exato
    g.seq += 1; var id = "FB-" + String(g.seq).padStart(4, "0"), dg = digest(r.tipo + r.titulo + r.texto);
    if (!m.conexoes.github.conectado) {
      g.enviadas.unshift({ id: id, tipo: r.tipo, titulo: r.titulo, issue: 0, estado: "esperando o sync", dia: 0 });
      g.rascunho = { tipo: "Sugestão", titulo: "", texto: "" }; g.guarda = null;
      ativ(s, "você", "Aprovou " + id, "abriu o formulário do GitHub preenchido · digest " + dg);
      return { aviso: "Abriria o formulário de nova issue do GitHub, preenchido com o texto aprovado. Envie lá; o sync acha a issue pelo título." };
    }
    if (!iniciar(s, "publicar", "Publicar " + id, ["Texto exato aprovado (digest " + dg + ")", "Abrir a issue em BVLCQ/Brain", "Ler a issue de volta e comparar"], "publicar", { id: id, tipo: r.tipo, titulo: r.titulo, digest: dg })) return { aviso: "Uma publicação já está rodando", tipo: "erro" };
    ativ(s, "você", "Aprovou " + id, "texto exato · digest " + dg);
    return { aviso: id + " aprovado; publicando" };
  });
  A("sug_nova", function (s) { var g = M(s).sugestoes; g.rascunho = { tipo: "Sugestão", titulo: "", texto: "" }; g.guarda = null; return { aviso: "Rascunho em branco" }; });
  A("sug_sync", function (s) {
    if (!portaLigada(M(s), "sugestoes")) return { aviso: "A porta 7 (Sugestões) está desligada", tipo: "erro" };
    if (!iniciar(s, "sync", "Sincronizar as sugestões", ["Ler o estado das issues no GitHub", "Atualizar cada FB-"], "sync")) return { aviso: "Já está sincronizando", tipo: "erro" };
    return { aviso: "Sincronizando" };
  });
  A("sug_retirar", function (s, d) {
    var f = M(s).sugestoes.enviadas.find(function (x) { return x.id === d.id; }); if (!f) return {};
    f.estado = "fechada por você"; ativ(s, "você", "Fechou a issue " + f.issue, "com um comentário de que não vale mais");
    return { aviso: "Issue " + f.issue + " fechada com um comentário" };
  });

  // Aparência
  A("tema", function (s, d) {
    var t = d.tema === "claro" || d.tema === "escuro" ? d.tema : "auto";
    try { if (t === "auto") localStorage.removeItem(KTEMA); else localStorage.setItem(KTEMA, t); } catch (x) {}
    var escuro = t === "escuro" || (t === "auto" && window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches);
    document.documentElement.dataset.theme = escuro ? "brain-escuro" : "brain";
    return { aviso: t === "auto" ? "Automático: segue o sistema" : "Tema " + t };
  });
  A("teclas", function (s, d) {
    var t = M(s).teclas, novo_ = {};
    PAGINAS.forEach(function (p) { var k = "k_" + p[0]; novo_[p[0]] = Object.prototype.hasOwnProperty.call(d, k) ? d[k] : t[p[0]]; });
    for (var i = 0; i < PAGINAS.length; i++) {
      var id = PAGINAS[i][0], k = novo_[id];
      if (!k || k === t[id]) continue;
      var dono = PAGINAS.find(function (p) { return p[0] !== id && novo_[p[0]] === k; });
      if (dono) return { aviso: "A tecla " + k + " já leva a " + dono[1] + (B.ligada(dono[2]) ? "" : " (extensão desligada)") + ". Tire de lá primeiro.", tipo: "erro" };
    }
    var mudou = PAGINAS.filter(function (p) { return novo_[p[0]] !== t[p[0]]; });
    M(s).teclas = novo_;
    return { aviso: mudou.length ? mudou.map(function (p) { return p[1] + ": " + (novo_[p[0]] || "sem tecla"); }).join(" · ") : "Nada mudou" };
  });
  A("teclas_padrao", function (s) { var t = M(s).teclas; PAGINAS.forEach(function (p) { t[p[0]] = p[3]; }); return { aviso: "Teclas de volta ao padrão" }; });
  A("app", function (s) {
    if (!iniciar(s, "app", "Instalar como app", ["Pedir a instalação ao navegador", "Você confirma no navegador", "Janela própria pronta"], "app")) return { aviso: "Já está instalando", tipo: "erro" };
    return { aviso: "Confirme no navegador" };
  });

  // Instância
  A("pacote", function (s) {
    if (!iniciar(s, "pacote", "Pacote de suporte", ["Juntar os logs dos últimos 7 dias e as checagens de saúde", "Tirar segredos e dados pessoais", "Compactar"], "pacote")) return { aviso: "Já está gerando", tipo: "erro" };
    return { aviso: "Gerando o pacote de suporte" };
  });
  A("voltar_brain2", function (s) {
    var b = M(s).instancia.brain2; if (!b) return {};
    b.voltou = true; ativ(s, "você", "Voltou para o Brain 2", "o Brain 3 parou; os dados dele ficaram guardados");
    return { aviso: "Brain 2 de volta (simulação)", ir: "#/cfg-instancia" };
  });
  A("brain3_de_novo", function (s) { var b = M(s).instancia.brain2; if (b) b.voltou = false; return { aviso: "De novo no Brain 3" }; });
  A("desinstalar", function (s, d) {
    var itens = ITENS_DESINSTALAR.filter(function (i) { return d["i_" + i[0]] === "sim"; }).length, apagar = d.apagar === "sim";
    if (apagar && String(d.confirmacao || "").trim() !== "Brain") return { aviso: "Para apagar os dados, digite o nome da pasta: Brain", tipo: "erro", ir: "#/cfg-instancia/desinstalar" };
    if (!itens && !apagar) return { aviso: "Marque pelo menos um item", tipo: "erro", ir: "#/cfg-instancia/desinstalar" };
    M(s).instancia.desinstalado = { itens: itens, apagou: apagar };
    return { aviso: "Desinstalação simulada", ir: "#/cfg-instancia" };
  });
  A("reinstalar", function (s) { M(s).instancia.desinstalado = null; return { aviso: "Simulação desfeita" }; });
})();
