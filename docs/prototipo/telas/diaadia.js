// Dia a dia: Ir para… (E-04, E-02: só Cmd+K / Ctrl+K, nunca J; N-10 OS-agnóstico), a gaveta de atividade (E-10, E-11,
// E-13, L-07: nada de linha de comando), os atalhos (E-01, E-02, E-03, E-05: Shift mostra as teclas, "?" abre a cola lida
// da página), o celular (E-21: abaixo de 900 px a barra lateral vira gaveta e as teclas não carregam; Q-22: é o layout
// estreito, não um app de celular) e os padrões de estado (E-11 toast com Desfazer, E-12 job ao vivo que nunca trava a
// tela, U3, N-06 modo seguro). Fora daqui: Mensagens (J-02), a área Time (I-01) e entrar no Google (Q-01).
// Telas: jump, atividade, atalhos, mobile, estados. Prefixo das ações e dados: dd_.
(function () {
  "use strict";
  var e = Proto.esc;

  Object.assign(window.DADOS_INICIAIS, {
    // Entradas de atividade de extensões e do sistema (o evento registra qual extensão agiu).
    dd_atividade_extra: [
      { id: "X1", hora: "09:04", quem: "Pastas no Drive", ator: "extensao", ext: "opportunity_drive", o_que: "Criou a pasta e o one-pager de OPP-0001", detalhe: "pelo agente, com as ferramentas da porta", desfazer: true },
      { id: "X2", hora: "09:05", quem: "Memória (Hindsight)", ator: "extensao", ext: "hindsight", o_que: "Sincronizou 12 documentos", detalhe: "memória pessoal em dia" },
      { id: "X3", hora: "09:06", quem: "sistema", ator: "sistema", o_que: "Atualização 3.0.1 disponível", detalhe: "aplica ao abrir pelo ícone, sem terminal", rota: "#/cfg-atualizacao" }
    ],
    dd_desfeitos: [],
    dd_estado: { dispensados: [], job: { passo: 0, rodando: false, erro: false, tentou: false, concluido: false }, toast: null }
  });

  var MAC = typeof navigator !== "undefined" && /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent || "");
  var CMDK = MAC ? "⌘K" : "Ctrl+K", CMDENTER = MAC ? "⌘↵" : "Ctrl+↵", CMDZ = MAC ? "⌘Z" : "Ctrl+Z";
  function vazio(c) { return c.estado.sessao.pessoa_id === "primeira-vez"; }
  function norm(t) { return String(t || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, ""); }
  function existe(s, cod) {
    cod = String(cod || ""); var p = cod.split("-")[0], tem = function (l) { return (s[l] || []).some(function (x) { return x.id === cod; }); };
    return { TASK: tem("tarefas"), SRC: tem("documentos"), DEC: tem("decisoes"), WIN: tem("conquistas"), OPP: tem("oportunidades"), GOAL: tem("objetivos"),
      PROJ: (s.projetos || []).some(function (x) { return x.id === cod.split(".")[0]; }), ASK: true, PROP: true, FOCUS: true }[p] || false;
  }
  function chip(s, cod) { return existe(s, cod) ? B.chip(cod) : '<span class="badge badge-sm badge-ghost font-mono">' + e(cod) + "</span>"; }
  function fundoInicio(c) {
    var t = Proto.telas.inicio;
    if (!t) return B.moldura(c, "inicio", B.cabecalho("Início", "Hoje, " + B.data(0) + "."));
    var k = (window.ESCOLHAS || {}).inicio || t.recomendada;
    return (t.alternativas[k] || t.alternativas[Object.keys(t.alternativas)[0]]).render(c);
  }
  // O registro de navegação (o mesmo da barra lateral, telas/_shell.js): áreas, "Mais" e a extensão de cada uma.
  var NAV = [["1", "Início", "inicio", null], ["2", "Tarefas", "tarefas", null], ["3", "Revisão", "revisao", null], ["4", "Planejamento", "planejamento", null],
    ["5", "Portfólio", "portfolio", "opportunities"], ["6", "Documentos", "documentos", null], ["7", "Pessoas", "pessoas", null]];
  var MAIS = [[null, "Decisões", "decisoes", null], [null, "Conquistas", "conquistas", null], [null, "Linha do tempo", "linha", null], [null, "Foco", "foco", "focus"],
    [null, "Relatórios", "relatorios", "reports"], [null, "Encomendas", "encomendas", "encomendas"], [null, "Configurações", "cfg-visao", null]];
  var W = (window.DD = window.DD || {});

  // =====================================================================================================
  // Ir para… (Cmd+K)
  // =====================================================================================================
  function itensJump(s, c) {
    var l = [], vz = vazio(c);
    NAV.concat(MAIS).forEach(function (n) {
      if (B.ligada(n[3])) l.push({ grupo: "pagina", tipo: "página", titulo: n[1], texto: "", rota: "#/" + n[2], prev: "Abre " + n[1] + (n[0] ? " · tecla " + n[0] : "") + "." });
    });
    if (!vz) {
      (s.tarefas || []).forEach(function (t, i) {
        var quem = t.quem ? B.pessoa(t.quem) : "você";
        l.push({ grupo: "registro", tipo: "tarefa", cod: t.id, titulo: t.titulo, recente: t.id === "TASK-0011" || t.id === "TASK-0002", rota: "#/tarefa/" + t.id,
          texto: [t.projeto, quem, t.fonte, t.motivo_prazo].join(" "),
          prev: (t.lista === "aguardando" ? "Aguardando " + quem : t.lista === "observando" ? "Observando" : "Minha · " + (t.coluna || "")) + " · prazo " + B.data(t.prazo) + (t.projeto ? " · " + t.projeto : "") + (t.prov ? " · [" + t.prov + "]" : "") });
      });
      (s.objetivos || []).forEach(function (g) { l.push({ grupo: "registro", tipo: "objetivo", cod: g.id, titulo: g.titulo, texto: g.porque + " " + g.motivo, rota: "#/goal/" + g.id, prev: g.pct + "% · " + (g.saude === "em-risco" ? "em risco" : "em dia") + " · " + g.motivo }); });
      (s.projetos || []).forEach(function (p) { l.push({ grupo: "registro", tipo: "projeto", cod: p.id, titulo: p.titulo, texto: p.entregaveis.map(function (d) { return d.titulo; }).join(" "), rota: "#/goal/" + p.objetivo, prev: p.pct + "% · dono: " + B.pessoa(p.dono) + " · " + p.entregaveis.length + " entregáveis" }); });
      (s.documentos || []).forEach(function (d) { l.push({ grupo: "registro", tipo: "documento", cod: d.id, titulo: d.titulo, recente: d.id === "SRC-0031", texto: d.resumo + " " + d.original, rota: "#/leitor/" + d.id, prev: d.tipo + " · " + B.data(d.data) + " · " + d.resumo }); });
      (s.decisoes || []).forEach(function (d) { l.push({ grupo: "registro", tipo: "decisão", cod: d.id, titulo: d.titulo, texto: d.razao, rota: "#/decisoes", prev: d.situacao + " · " + B.data(d.data) + (d.razao ? " · " + d.razao : "") }); });
      (s.contatos || []).forEach(function (p) { l.push({ grupo: "registro", tipo: "pessoa", titulo: p.nome, texto: p.papel + " " + p.relacao, rota: "#/pessoa/" + p.id, prev: p.papel + " · último contato " + B.relativo(p.ultimo) }); });
      if (B.ligada("opportunities")) (s.oportunidades || []).forEach(function (o) { l.push({ grupo: "registro", tipo: "oportunidade", cod: o.id, titulo: o.titulo, texto: o.problema, rota: "#/oportunidade/" + o.id, prev: o.situacao + " · " + o.problema }); });
    }
    l.push({ grupo: "acao", tipo: "ação", titulo: "Nova tarefa…", texto: "criar tarefa", rota: "#/nova-tarefa", sempre: true, prev: "Abre o mesmo formulário do botão Nova tarefa, com o mesmo portão." });
    l.push({ grupo: "acao", tipo: "ação", titulo: "Perguntar ao Brain", pergunta: true, texto: "", rota: "#/perguntar", sempre: true, prev: "Abre a conversa com o Brain; a resposta traz a fonte de cada parte." });
    l.push({ grupo: "acao", tipo: "ação", titulo: "Configurações › Extensões", texto: "ligar desligar extensões", rota: "#/ext-instaladas", prev: "Abre Configurações na seção Extensões." });
    l.push({ grupo: "acao", tipo: "ação", titulo: "Configurações › Saúde", texto: "saude erro aviso", rota: "#/cfg-saude", prev: "Abre Configurações na seção Saúde." });
    l.push({ grupo: "acao", tipo: "ação", titulo: "Configurações › Aparência", texto: "tema claro escuro", rota: "#/cfg-aparencia", prev: "Abre Configurações na seção Aparência." });
    [["opportunities", "Oportunidades", "Nova oportunidade…", "#/oportunidades"], ["reports", "Relatórios", "Gerar relatório do projeto PROJ-1…", "#/relatorios"], ["focus", "Foco", "Planejar o foco da semana", "#/foco"]].forEach(function (x) {
      if (B.ligada(x[0])) l.push({ grupo: "extensao", tipo: x[1], titulo: x[2], texto: x[1], rota: x[3], prev: "Ação registrada pela extensão " + x[1] + ". Some do Ir para… quando ela está desligada." });
    });
    return l;
  }
  // Ranking como a busca do Brain 2: código exato primeiro, depois título, depois o texto.
  function ranquear(itens, q) {
    var n = norm(q).trim(), out = [];
    itens.forEach(function (it, i) {
      var sc = 0, por = "", x = Object.assign({}, it);
      if (it.grupo === "acao" || it.grupo === "extensao") {
        sc = !n ? 1 : it.sempre ? 2 : norm(it.titulo + " " + it.texto).indexOf(n) >= 0 ? 6 : 0;
        if (it.pergunta) { x.titulo = n ? "Perguntar ao Brain: “" + q.trim() + "”" : "Perguntar ao Brain…"; x.rota = n ? "#/perguntar?q=" + encodeURIComponent(q.trim()) : "#/perguntar"; }
      } else if (!n) { sc = it.grupo === "pagina" ? 3 : it.recente ? 4 : 0; por = it.recente ? "recente" : ""; }
      else {
        var cn = norm(it.cod);
        if (cn && (cn === n || cn.replace(/^[a-z]+-/, "") === n)) { sc = 100; por = "código exato"; }
        else if (cn && n.length >= 3 && cn.indexOf(n) === 0) { sc = 80; por = "código"; }
        else if (norm(it.titulo).indexOf(n) >= 0) { sc = it.grupo === "pagina" ? 45 : 50; por = "no título"; }
        else if (norm(it.texto).indexOf(n) >= 0) { sc = 10; por = "no texto"; }
      }
      if (sc > 0) { x.sc = sc; x.por = por; x.o = i; out.push(x); }
    });
    return out.sort(function (a, b) { return b.sc - a.sc || a.o - b.o; });
  }
  function ehAcao(it) { return it.grupo === "acao" || it.grupo === "extensao"; }
  function tipoBadge(it) { return '<span class="badge badge-sm ' + (it.grupo === "extensao" ? "badge-outline border-dashed" : "badge-ghost") + ' shrink-0">' + e(it.tipo) + "</span>"; }
  function linhaJ(it, i, sel, fim) {
    return '<li><a data-i="' + i + '" class="' + (i === sel ? "menu-active" : "") + '" data-ir="' + e(it.rota) + '" onmouseenter="DD.jumpSel(' + i + ')">' + tipoBadge(it) +
      (it.cod ? '<span class="font-mono text-xs shrink-0">' + e(it.cod) + "</span>" : "") + '<span class="flex-1 min-w-0 truncate">' + e(it.titulo) + "</span>" + (fim || "") + "</a></li>";
  }
  function semResultado(q) { return '<p class="px-4 py-6 text-sm text-muted">Nada com “' + e(q) + "”. Tente o código (TASK-0011) ou uma palavra do título. Ou pergunte ao Brain.</p>"; }
  function secao(titulo, its, base, sel, fim) {
    if (!its.length) return "";
    return '<li class="menu-title text-2xs uppercase tracking-wider">' + e(titulo) + "</li>" + its.map(function (it, k) { return linhaJ(it, base + k, sel, fim ? fim(it) : ""); }).join("");
  }
  var GRUPOS_J = [["registro", "Registros"], ["pagina", "Páginas"], ["acao", "Ações"], ["extensao", "Das extensões"]];
  var VJ = {
    // a: agrupado por tipo
    a: { ordem: function (l) { var o = []; GRUPOS_J.forEach(function (g) { o = o.concat(l.filter(function (it) { return it.grupo === g[0]; })); }); return o; },
      html: function (l, sel) {
        var base = 0;
        return '<ul class="menu w-full flex-nowrap">' + GRUPOS_J.map(function (g) {
          var its = l.filter(function (it) { return it.grupo === g[0]; }), h = secao(g[1], its, base, sel, function (it) { return ehAcao(it) && it === l.filter(ehAcao)[0] ? '<kbd class="kbd kbd-xs">' + CMDENTER + "</kbd>" : ""; }); base += its.length; return h;
        }).join("") + "</ul>";
      } },
    // b: lista única ranqueada
    b: { ordem: function (l) { return l.filter(function (it) { return !ehAcao(it); }).concat(l.filter(ehAcao)); },
      html: function (l, sel) {
        return '<ul class="menu w-full flex-nowrap">' + l.map(function (it, i) {
          return linhaJ(it, i, sel, it.por ? '<span class="text-xs text-muted shrink-0">' + e(it.por) + "</span>" : ehAcao(it) && i === l.findIndex(ehAcao) ? '<kbd class="kbd kbd-xs">' + CMDENTER + "</kbd>" : "");
        }).join("") + "</ul>";
      } },
    // c: dois painéis com prévia
    c: { ordem: function (l) { return l.filter(function (it) { return !ehAcao(it); }).concat(l.filter(ehAcao)); },
      html: function (l, sel) { return '<ul class="menu w-full flex-nowrap">' + l.map(function (it, i) { return linhaJ(it, i, sel); }).join("") + "</ul>"; },
      prev: function (it) {
        if (!it) return '<p class="text-sm text-muted">Nada selecionado.</p>';
        return '<div class="flex flex-col gap-2">' + tipoBadge(it) + (it.cod ? '<p class="font-mono text-xs">' + e(it.cod) + "</p>" : "") + '<p class="font-semibold">' + e(it.titulo) + '</p><p class="text-sm">' + e(it.prev || "") + "</p>" +
          (it.por ? '<p class="text-xs text-muted">achado ' + e(it.por) + "</p>" : "") + '<div class="mt-2"><a class="btn btn-sm btn-primary" data-ir="' + e(it.rota) + '">' + (ehAcao(it) ? "Fazer" : "Abrir") + ' <kbd class="kbd kbd-xs">↵</kbd></a></div></div>';
      } },
    // d: ações primeiro
    d: { ordem: function (l) { return l.filter(ehAcao).concat(l.filter(function (it) { return !ehAcao(it); })); },
      html: function (l, sel) {
        var ac = l.filter(ehAcao), rs = l.filter(function (it) { return !ehAcao(it); });
        return '<div class="p-3 grid grid-cols-1 sm:grid-cols-2 gap-2">' + ac.map(function (it, i) {
          return '<a data-i="' + i + '" class="btn btn-sm justify-start ' + (i === sel ? "btn-primary" : "btn-soft") + (it.grupo === "extensao" ? " border-dashed" : "") + '" data-ir="' + e(it.rota) + '" onmouseenter="DD.jumpSel(' + i + ')"><span class="truncate">' + e(it.titulo) + "</span>" + (i === 0 ? ' <kbd class="kbd kbd-xs">' + CMDENTER + "</kbd>" : "") + "</a>";
        }).join("") + '</div><ul class="menu w-full flex-nowrap"><li class="menu-title text-2xs uppercase tracking-wider">Abrir</li>' + rs.map(function (it, k) { return linhaJ(it, ac.length + k, sel); }).join("") + "</ul>";
      } },
    // e: abas de escopo
    e: { ordem: function (l) { var es = W._escopo || "tudo"; var f = es === "tudo" ? l : l.filter(function (it) { return es === "acao" ? ehAcao(it) : it.grupo === es; }); return f.filter(function (it) { return !ehAcao(it); }).concat(f.filter(ehAcao)); },
      html: function (l, sel, todos) {
        var es = W._escopo || "tudo", n = function (g) { return g === "tudo" ? todos.length : todos.filter(function (it) { return g === "acao" ? ehAcao(it) : it.grupo === g; }).length; };
        return '<div role="tablist" class="tabs tabs-border px-2">' + [["tudo", "Tudo"], ["registro", "Registros"], ["pagina", "Páginas"], ["acao", "Ações"]].map(function (t) {
          return '<a role="tab" class="tab' + (t[0] === es ? " tab-active" : "") + '" onclick="DD.jumpEscopo(\'' + t[0] + '\')">' + e(t[1]) + ' <span class="badge badge-xs ml-1">' + n(t[0]) + "</span></a>";
        }).join("") + '</div><ul class="menu w-full flex-nowrap">' + l.map(function (it, i) { return linhaJ(it, i, sel, it.por ? '<span class="text-xs text-muted">' + e(it.por) + "</span>" : ""); }).join("") + "</ul>";
      } }
  };
  function listaJump(v, q, sel) {
    var todos = ranquear(W._itens || [], q), l = VJ[v].ordem(todos);
    W._vis = l;
    return { l: l, html: l.length ? VJ[v].html(l, sel, todos) : semResultado(q), prev: VJ[v].prev ? VJ[v].prev(l[sel]) : "" };
  }
  W.jumpPintar = function () {
    var v = W._v, q = (document.getElementById("dd-jump-q") || {}).value || "", r = listaJump(v, q, W._sel || 0);
    var a = document.getElementById("dd-jump-lista"); if (a) a.innerHTML = r.html;
    var p = document.getElementById("dd-jump-prev"); if (p) p.innerHTML = r.prev;
  };
  W.jumpDigitar = function () { W._sel = 0; W.jumpPintar(); };
  W.jumpEscopo = function (es) { W._escopo = es; W._sel = 0; W.jumpPintar(); };
  W.jumpSel = function (i) {
    W._sel = i;
    document.querySelectorAll("[data-i]").forEach(function (a) {
      var on = Number(a.dataset.i) === i;
      if (a.classList.contains("btn")) { a.classList.toggle("btn-primary", on); a.classList.toggle("btn-soft", !on); } else a.classList.toggle("menu-active", on);
    });
    var p = document.getElementById("dd-jump-prev"); if (p && VJ[W._v].prev) p.innerHTML = VJ[W._v].prev((W._vis || [])[i]);
  };
  W.jumpTecla = function (ev) {
    var l = W._vis || [], i = W._sel || 0;
    if (ev.key === "ArrowDown" || ev.key === "ArrowUp") { ev.preventDefault(); if (!l.length) return; W.jumpSel(ev.key === "ArrowDown" ? Math.min(i + 1, l.length - 1) : Math.max(i - 1, 0)); var a = document.querySelector('[data-i="' + W._sel + '"]'); if (a) a.scrollIntoView({ block: "nearest" }); }
    else if (ev.key === "Enter" && (ev.metaKey || ev.ctrlKey)) { ev.preventDefault(); var ac = l.find(ehAcao); if (ac) Proto.ir(ac.rota); }
    else if (ev.key === "Enter") { ev.preventDefault(); if (l[i]) Proto.ir(l[i].rota); }
    else if (ev.key === "Escape") { ev.preventDefault(); Proto.ir("#/inicio"); }
  };
  function dialogoJump(c, v, largo) {
    var s = c.estado, q = c.query.q != null ? c.query.q : "orçamento";
    W._v = v; W._itens = itensJump(s, c); W._sel = 0; W._escopo = "tudo";
    var r = listaJump(v, q, 0);
    var lista = '<div id="dd-jump-lista" class="max-h-96 overflow-y-auto">' + r.html + "</div>";
    var corpo = VJ[v].prev ? '<div class="grid md:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)] border-t border-base-300"><div class="border-r border-base-300">' + lista + '</div><div id="dd-jump-prev" class="p-4 hidden md:block">' + r.prev + "</div></div>" : lista;
    var dica = vazio(c) ? '<p class="px-4 py-2 text-xs text-muted border-t border-base-300">Ainda não há registros: quando o agente ler seus documentos, eles aparecem aqui pelo código ou pelo título.</p>' : "";
    return '<dialog class="modal modal-top lg:modal-middle" open><div class="modal-box p-0 ' + (largo ? "max-w-4xl" : "max-w-2xl") + '">' +
      '<div class="flex items-center gap-2 px-3 border-b border-base-300"><input id="dd-jump-q" class="input input-ghost w-full border-0 text-base focus:outline-none" value="' + e(q) + '" placeholder="Ir para uma tela, abrir um código ou fazer algo…" aria-label="Ir para" autocomplete="off" oninput="DD.jumpDigitar()" onkeydown="DD.jumpTecla(event)">' +
      '<kbd class="kbd kbd-sm hidden lg:inline-flex">' + CMDK + "</kbd></div>" + corpo + dica +
      '<div class="flex flex-wrap gap-4 px-4 py-2 border-t border-base-300 text-xs text-muted"><span>↑↓ escolhem</span><span>↵ abre</span><span>' + CMDENTER + " roda a ação</span><span>esc fecha</span>" +
      '<a class="ml-auto link" data-ir="#/inicio">Fechar</a></div></div><a class="modal-backdrop" data-ir="#/inicio">fechar</a></dialog>';
  }
  function jump(v, largo) { return function (c) { return fundoInicio(c) + dialogoJump(c, v, largo); }; }

  Proto.tela("jump", {
    titulo: "Ir para… (" + CMDK + ")",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Agrupado por tipo", porque: "Registros, páginas e ações em blocos separados, como no desenho: você acha pelo tipo do que procura.", render: jump("a") },
      b: { nome: "Uma lista só, ranqueada", porque: "Busca única como a do Brain 2: código exato primeiro, depois título, depois texto, com o motivo de cada resultado; as ações no fim.", render: jump("b") },
      c: { nome: "Dois painéis com prévia", porque: "O resultado escolhido aparece ao lado (prazo, projeto, fonte), para confirmar antes do Enter.", render: jump("c", true) },
      d: { nome: "Ações primeiro", porque: "Para quem abre o Ir para… para fazer algo: criar, perguntar e as ações das extensões em botões no topo; os registros abaixo.", render: jump("d") },
      e: { nome: "Abas de escopo", porque: "Tudo, Registros, Páginas e Ações em abas com a contagem: quando a busca devolve muita coisa, você estreita com um clique.", render: jump("e") }
    }
  });

  // =====================================================================================================
  // Gaveta de atividade (`)
  // =====================================================================================================
  var ATORES = [["", "Todos"], ["voce", "Você"], ["agente", "Agente"], ["autosync", "Auto-sync"], ["extensao", "Extensões"], ["sistema", "Sistema"]];
  function ator(q) { return q === "você" ? "voce" : q === "agente" ? "agente" : q === "Auto-sync" ? "autosync" : "sistema"; }
  function podeDesfazer(o) { return !/^Desfez/.test(o) && /^(Aceitou|Rejeitou|Concluiu|Criou|Fechou|Respondeu|Uniu|Aprovou|Manteve)/.test(o); }
  // Desfazer de verdade: o item decidido volta para a fila (da semente em dados.js ou da fila extra de revisao.js) e o efeito é revertido.
  function devolverItem(s, cod) {
    if (!cod || (s.revisao || []).some(function (x) { return x.id === cod; }) || (s.rv_fila_extra || []).some(function (x) { return x.id === cod; })) return;
    var semente = function (l) { return ((window.DADOS_INICIAIS || {})[l] || []).find(function (x) { return x.id === cod; }); };
    var r = semente("revisao"), x = semente("rv_fila_extra");
    if (r) s.revisao.push(Proto.copiar(r)); else if (x) (s.rv_fila_extra = s.rv_fila_extra || []).push(Proto.copiar(x));
    var tf = function (id) { return (s.tarefas || []).find(function (y) { return y.id === id; }); };
    if (cod === "PROP-0002" && tf("TASK-0002")) tf("TASK-0002").coluna = "bloqueada";
    if (cod === "PROP-0001" && tf("TASK-0003")) { tf("TASK-0003").prazo = null; tf("TASK-0003").prazo_sugerido = false; }
    if (cod === "FOCUS-0001" && s.foco) s.foco.situacao = "proposto";
    if (s.rv_respondidas) delete s.rv_respondidas[cod];
  }
  function codigoDe(t) { return (String(t).match(/\b(TASK|PROP|SRC|GOAL|PROJ|ASK|FOCUS|OPP|DEC|WIN)-[0-9.]*[0-9]/) || [])[0]; }
  function entradas(s) {
    var base = (s.atividade || []).map(function (a, i) {
      return { ref: "a" + i, hora: a.hora, quem: a.quem === "agente" ? "agente · Claude Code" : a.quem, ator: ator(a.quem), o_que: a.o_que, detalhe: a.detalhe, desfeito: !!a.desfeito, pode: podeDesfazer(a.o_que) };
    });
    // As entradas de extensões e do sistema acompanham o histórico: num Brain sem nada acontecido, elas também não existem.
    var extra = base.length ? (s.dd_atividade_extra || []).map(function (x) {
      return { ref: "x" + x.id, hora: x.hora, quem: x.quem, ator: x.ator, ext: x.ext, o_que: x.o_que, detalhe: x.detalhe, rota: x.rota, desfeito: (s.dd_desfeitos || []).indexOf(x.id) >= 0, pode: !!x.desfazer };
    }) : [];
    var chave = function (h) { return h === "agora" ? "99:99" : h; };
    return base.concat(extra).map(function (x, i) { x.o = i; return x; }).sort(function (a, b) { return chave(b.hora) < chave(a.hora) ? -1 : chave(b.hora) > chave(a.hora) ? 1 : b.o - a.o; });
  }
  function nomeExt(id) { var x = (Proto.estado.extensoes || []).find(function (y) { return y.id === id; }); return x ? x.nome : id; }
  function botaoDesfazer(x) {
    if (x.desfeito) return '<span class="badge badge-sm badge-ghost">Desfeito</span>';
    if (!x.pode) return "";
    if (x.ext && !B.ligada(x.ext)) return '<span class="tooltip tooltip-left" data-tip="Religue ' + e(nomeExt(x.ext)) + ' para desfazer"><button class="btn btn-xs" disabled>Desfazer</button></span>';
    return '<button class="btn btn-xs" data-acao="dd_desfazer" data-ref="' + e(x.ref) + '">Desfazer</button>';
  }
  function detalhes(s, x) {
    var cod = codigoDe(x.o_que);
    return '<details class="text-xs"><summary class="cursor-pointer text-muted">detalhes</summary><dl class="grid grid-cols-[auto_1fr] gap-x-3 gap-y-0.5 mt-1"><dt class="text-muted">ator</dt><dd>' + e(x.quem) + (x.ext ? " · extensão" : "") + "</dd>" +
      '<dt class="text-muted">evento</dt><dd>' + e(x.o_que) + '</dd><dt class="text-muted">registro</dt><dd>' + (cod ? chip(s, cod) : "—") + '</dd><dt class="text-muted">hora</dt><dd>' + e(x.hora) + '</dd><dt class="text-muted">via</dt><dd>' + (x.ator === "voce" ? "ui" : x.ator === "agente" ? "mcp" : x.ator === "autosync" ? "auto-sync (sem dono presente)" : x.ator === "extensao" ? "ponto de extensão" : "sistema") + "</dd></dl></details>";
  }
  function entradaHtml(s, x) {
    var cod = codigoDe(x.o_que);
    return '<li class="border-b border-line-soft pb-3 flex flex-col gap-1"><div class="flex items-center gap-2"><span class="text-xs text-muted font-mono">' + e(x.hora) + '</span><span class="text-xs font-medium flex-1">' + e(x.quem) + "</span>" + botaoDesfazer(x) + "</div>" +
      '<p class="font-medium' + (x.desfeito ? " line-through text-muted" : "") + '">' + e(x.o_que) + (cod ? " " + chip(s, cod) : "") + "</p>" + '<p class="text-sm text-muted">' + e(x.detalhe) + (x.rota ? ' · <a class="link" data-ir="' + e(x.rota) + '">abrir</a>' : "") + "</p>" + detalhes(s, x) + "</li>";
  }
  function vazioAtiv(c) {
    return '<div class="flex flex-col gap-2 py-6"><p class="font-medium">Nada aconteceu ainda</p><p class="text-sm text-muted">Quando você, o agente ou o Auto-sync fizerem algo, aparece aqui em português, com Desfazer quando der.</p>' +
      (vazio(c) ? '<div><a class="btn btn-sm btn-primary" data-ir="#/wz-inicio">Continuar a configuração</a></div>' : "") + "</div>";
  }
  function cabAtiv() {
    return '<div class="flex items-center gap-2"><h2 class="text-lg font-semibold flex-1">Atividade</h2><span class="flex items-center gap-1 text-xs text-muted"><span class="status status-success"></span>ao vivo</span>' +
      '<a class="btn btn-ghost btn-sm btn-circle" data-ir="#/inicio" aria-label="Fechar">✕</a></div><p class="text-sm text-muted">O que aconteceu, em português: quem fez, o quê e onde.</p>';
  }
  function gaveta(c, corpo, larg) {
    return fundoInicio(c) + '<dialog class="modal modal-end" open><div class="modal-box h-full max-h-none w-full ' + (larg || "max-w-md") + ' rounded-none flex flex-col gap-3">' + cabAtiv() + corpo +
      '<p class="text-xs text-muted mt-auto pt-2">Até 300 entradas · <kbd class="kbd kbd-xs">`</kbd> abre e fecha · <a class="link" data-ir="#/sozinho">O que o agente fez sozinho hoje</a></p></div><a class="modal-backdrop" data-ir="#/inicio">fechar</a></dialog>';
  }
  // O filtro por quem fez (Você, Agente, Auto-sync, Extensões, Sistema), com a contagem: usado na gaveta (B) e na tabela (D).
  function filtroAtor(c) {
    var todas = vazio(c) ? [] : entradas(c.estado), q = c.query.quem || "", l = q ? todas.filter(function (x) { return x.ator === q; }) : todas;
    var html = todas.length ? '<div class="flex flex-wrap gap-1">' + ATORES.filter(function (a) { return !a[0] || todas.some(function (x) { return x.ator === a[0]; }); }).map(function (a) {
      return '<a class="btn btn-xs ' + (a[0] === q ? "btn-neutral" : "btn-soft") + '" data-ir="#/atividade' + (a[0] ? "?quem=" + a[0] : "") + '">' + e(a[1]) + ' <span class="opacity-70">' + (a[0] ? todas.filter(function (x) { return x.ator === a[0]; }).length : todas.length) + "</span></a>";
    }).join("") + "</div>" : "";
    return { todas: todas, l: l, html: html };
  }
  var NADA_ATOR = '<p class="text-sm text-muted py-4">Nada deste ator. <a class="link" data-ir="#/atividade">Ver tudo</a></p>';
  function listaAtiv(c, l) { return l.length ? '<ul class="flex flex-col gap-3 overflow-y-auto">' + l.map(function (x) { return entradaHtml(c.estado, x); }).join("") + "</ul>" : vazioAtiv(c); }
  var ATV = {
    a: function (c) { return gaveta(c, listaAtiv(c, vazio(c) ? [] : entradas(c.estado))); },
    b: function (c) {
      var f = filtroAtor(c);
      return gaveta(c, f.html + (f.l.length || !f.todas.length ? listaAtiv(c, f.l) : NADA_ATOR));
    },
    c: function (c) {
      var l = vazio(c) ? [] : entradas(c.estado);
      if (!l.length) return gaveta(c, vazioAtiv(c));
      var grupos = []; l.forEach(function (x) { var h = x.hora === "agora" ? "agora" : x.hora.slice(0, 2) + "h"; var g = grupos.find(function (y) { return y.h === h; }); if (!g) grupos.push(g = { h: h, its: [] }); g.its.push(x); });
      return gaveta(c, '<ul class="timeline timeline-vertical timeline-compact overflow-y-auto">' + grupos.map(function (g, i) {
        return "<li>" + (i ? '<hr class="bg-base-300">' : "") + '<div class="timeline-middle"><span class="badge badge-sm">' + e(g.h) + '</span></div><div class="timeline-end mb-4 w-full"><ul class="flex flex-col gap-3">' + g.its.map(function (x) { return entradaHtml(c.estado, x); }).join("") + "</ul></div>" + (i < grupos.length - 1 ? '<hr class="bg-base-300">' : "") + "</li>";
      }).join("") + "</ul>");
    },
    d: function (c) {
      var f = filtroAtor(c), l = f.l, s = c.estado;
      var tabela = l.length ? '<div class="overflow-auto max-h-96"><table class="table table-sm table-pin-rows"><thead><tr><th>Hora</th><th>Quem</th><th>O quê</th><th>Registro</th><th></th></tr></thead><tbody>' + l.map(function (x) {
        var cod = codigoDe(x.o_que);
        return '<tr><td class="font-mono text-xs">' + e(x.hora) + '</td><td class="text-xs">' + e(x.quem) + '</td><td><span class="' + (x.desfeito ? "line-through text-muted" : "") + '">' + e(x.o_que) + '</span><span class="block text-xs text-muted">' + e(x.detalhe) + "</span></td><td>" + (cod ? chip(s, cod) : "") + '</td><td class="text-right">' + botaoDesfazer(x) + "</td></tr>";
      }).join("") + "</tbody></table></div>" : f.todas.length ? NADA_ATOR : vazioAtiv(c);
      return fundoInicio(c) + '<dialog class="modal modal-bottom" open><div class="modal-box w-full max-w-none flex flex-col gap-3">' + cabAtiv() + f.html + tabela + '</div><a class="modal-backdrop" data-ir="#/inicio">fechar</a></dialog>';
    },
    e: function (c) {
      var l = vazio(c) ? [] : entradas(c.estado), s = c.estado;
      if (!l.length) return gaveta(c, vazioAtiv(c), "max-w-3xl");
      var sel = l.find(function (x) { return x.ref === c.query.ev; }) || l[0];
      var esq = '<ul class="menu w-full p-0 gap-0.5">' + l.map(function (x) {
        return '<li><a class="flex flex-col items-start gap-0 ' + (x === sel ? "menu-active" : "") + '" data-ir="#/atividade?ev=' + e(x.ref) + '"><span class="text-xs opacity-70">' + e(x.hora) + " · " + e(x.quem) + '</span><span class="' + (x.desfeito ? "line-through" : "") + '">' + e(x.o_que) + "</span></a></li>";
      }).join("") + "</ul>";
      var cod = codigoDe(sel.o_que);
      var dir = '<div class="flex flex-col gap-2"><p class="text-xs text-muted">' + e(sel.hora) + " · " + e(sel.quem) + '</p><p class="font-semibold">' + e(sel.o_que) + '</p><p class="text-sm">' + e(sel.detalhe) + "</p>" + (cod ? "<p>" + chip(s, cod) + "</p>" : "") +
        '<dl class="grid grid-cols-[auto_1fr] gap-x-3 text-sm"><dt class="text-muted">via</dt><dd>' + (sel.ator === "voce" ? "ui" : sel.ator === "agente" ? "mcp" : sel.ator === "autosync" ? "auto-sync" : sel.ator === "extensao" ? "extensão " + e(nomeExt(sel.ext)) : "sistema") + "</dd></dl><div>" + botaoDesfazer(sel) + "</div></div>";
      return gaveta(c, '<div class="grid sm:grid-cols-[minmax(0,1fr)_minmax(0,1fr)] gap-4 overflow-y-auto"><div class="border-r border-base-300 pr-2">' + esq + "</div>" + dir + "</div>", "max-w-3xl");
    }
  };
  Proto.tela("atividade", {
    titulo: "Gaveta de atividade",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Gaveta em ordem de hora", porque: "A mais recente em cima, cada entrada com quem, o quê, o registro, Desfazer e os detalhes do evento.", render: ATV.a },
      b: { nome: "Gaveta com filtro por quem", porque: "Para confiar no agente e nas rotinas: um clique mostra só o agente, só o Auto-sync ou só as extensões.", render: ATV.b },
      c: { nome: "Linha do tempo por hora", porque: "As entradas agrupadas por hora, para ler a manhã como uma história.", render: ATV.c },
      d: { nome: "Painel de baixo em tabela", porque: "Uma tabela larga que sobe por baixo: hora, quem, o quê e o registro na mesma linha, com a página ainda visível em cima.", render: ATV.d },
      e: { nome: "Lista e detalhe", porque: "A lista à esquerda e o evento escolhido à direita, com a via (ui, mcp, Auto-sync) e o Desfazer.", render: ATV.e }
    }
  });
  Proto.acao("dd_desfazer", function (s, d) {
    var ref = String(d.ref || ""), o_que = "";
    if (ref[0] === "a") {
      var a = (s.atividade || [])[Number(ref.slice(1))]; if (!a || a.desfeito) return {};
      a.desfeito = true; o_que = a.o_que;
      if (/TASK-0006/.test(a.o_que)) { var au = (s.sozinho || []).find(function (x) { return x.id === "AUTO-1"; }); if (au) au.desfeito = true; }
      var m = a.o_que.match(/^Concluiu (TASK-\d+)/);
      if (m) {
        var st = s.dd_estado || {}, toast = st.toast && st.toast.id === m[1] ? st.toast : null, t = (s.tarefas || []).find(function (x) { return x.id === m[1]; });
        if (t) { t.coluna = toast ? toast.coluna : "a-fazer"; delete t.fechada; }
        if (toast) st.toast = null;
      }
      if (/^(Aceitou|Rejeitou|Aprovou|Uniu|Manteve|Respondeu)/.test(a.o_que)) devolverItem(s, codigoDe(a.o_que));
    } else {
      var x = (s.dd_atividade_extra || []).find(function (y) { return "x" + y.id === ref; }); if (!x) return {};
      if (x.ext && !B.ligada(x.ext)) return { aviso: "Religue " + nomeExt(x.ext) + " para desfazer esta ação.", tipo: "erro" };
      s.dd_desfeitos = (s.dd_desfeitos || []).concat([x.id]); o_que = x.o_que;
    }
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Desfez: " + o_que, detalhe: "voltou ao estado anterior" });
    return { aviso: "Desfeito" };
  });

  // =====================================================================================================
  // Atalhos: Shift mostra as teclas; "?" abre a cola, lida da própria página
  // =====================================================================================================
  // Uma fonte só: os botões da página e a cola saem desta lista. [tecla, rótulo, grupo, alvo, extensão, região]
  function controles(s) {
    var foco = (s.tarefas || []).find(function (t) { return t.id === "TASK-0011" && t.coluna !== "feita"; }) || (s.tarefas || []).find(function (t) { return t.lista === "minhas" && t.coluna !== "feita"; });
    var l = [[CMDK, "Ir para…", "global", { js: "B.irPara()" }, null, "Cabeçalho"], ["`", "Atividade", "global", { ir: "#/atividade" }, null, "Cabeçalho"], ["?", "Atalhos desta página", "global", { ir: "#/atalhos?cola=1" }, null, "Cabeçalho"],
      ["n", "Nova tarefa", "pagina", { ir: "#/nova-tarefa" }, null, "Cabeçalho"]];
    if (foco) l = l.concat([["Enter", "Abrir", "pagina", { ir: "#/tarefa/" + foco.id }, null, "Cartão em foco"], ["d", "Concluir", "pagina", { acao: "concluir_tarefa", id: foco.id }, null, "Cartão em foco"],
      ["e", "Editar", "pagina", { ir: "#/tarefa/" + foco.id }, null, "Cartão em foco"], ["m", "Para mim", "pagina", { acao: "dd_para_mim", id: foco.id }, null, "Cartão em foco"],
      ["f", "Planejar foco desta tarefa", "pagina", { ir: "#/foco" }, "focus", "Cartão em foco"]]);
    return { foco: foco, l: l.filter(function (k) { return B.ligada(k[4]); }) };
  }
  // Teclas sem botão próprio, com o motivo (a exceção que a regra E-02 permite).
  var EXCECOES = [["j / k", "próximo / anterior cartão", "a navegação da lista não tem botão; o cartão em foco fica marcado"], ["setas", "mudar de coluna", "idem"],
    ["1–7", "áreas", "os números estão no menu lateral"], [CMDZ, "desfazer", "o Desfazer aparece no aviso depois de cada ação"]];
  function botaoTecla(k, mostrar, primario) {
    var a = k[3], attr = a.ir ? ' data-ir="' + e(a.ir) + '"' : a.acao ? ' data-acao="' + e(a.acao) + '" data-id="' + e(a.id) + '"' : ' onclick="' + e(a.js) + '"';
    return '<button class="btn btn-sm relative ' + (primario ? "btn-primary" : k[4] ? "btn-soft border-dashed" : "btn-soft") + '" aria-keyshortcuts="' + e(k[0]) + '" data-dd-rotulo="' + e(k[1]) + '" data-dd-grupo="' + e(k[2]) + '" data-dd-regiao="' + e(k[5]) + '"' + attr + ">" + e(k[1]) +
      '<kbd data-dd-cap class="kbd kbd-xs absolute -top-2 -right-2 pointer-events-none' + (mostrar ? "" : " hidden") + '">' + e(k[0]) + "</kbd></button>";
  }
  function paginaTarefas(c, mostrar) {
    var s = c.estado, C = controles(s), por = function (r) { return C.l.filter(function (k) { return k[5] === r; }); };
    var cab = '<header class="flex flex-wrap items-start gap-3 mb-4"><div class="flex-1 min-w-0"><h1 class="text-xl font-bold">Tarefas</h1><p class="text-sm text-muted mt-1">O que você deve, o que te devem e o que você observa.</p></div><div class="flex flex-wrap gap-2">' +
      por("Cabeçalho").map(function (k) { return botaoTecla(k, mostrar, k[0] === "n"); }).join("") + "</div></header>";
    var col = function (nome, its) {
      return '<section class="flex flex-col gap-2 min-w-60 flex-1"><p class="text-xs uppercase tracking-wider text-muted">' + e(nome) + " · " + its.length + "</p>" + (its.length ? its.map(function (t) {
        var focado = C.foco && t.id === C.foco.id;
        return '<article class="card bg-base-100 border ' + (focado ? "border-primary" : "border-base-300") + '"><div class="card-body p-3 gap-2"><div class="flex items-center gap-2">' + chip(s, t.id) + (focado ? '<span class="text-xs text-muted">em foco</span>' : "") + "</div><p>" + e(t.titulo) + "</p>" +
          (focado ? '<div class="flex flex-wrap gap-2 pt-1">' + por("Cartão em foco").map(function (k) { return botaoTecla(k, mostrar, false); }).join("") + "</div>" : "") + "</div></article>";
      }).join("") : '<p class="text-sm text-muted">Nada aqui. Nova tarefa (n).</p>') + "</section>";
    };
    var minhas = (s.tarefas || []).filter(function (t) { return t.lista === "minhas"; });
    return cab + '<div class="flex gap-4 overflow-x-auto pb-2">' + col("A fazer", minhas.filter(function (t) { return t.coluna === "a-fazer"; })) + col("Fazendo", minhas.filter(function (t) { return t.coluna === "fazendo"; })) +
      col("Bloqueada", minhas.filter(function (t) { return t.coluna === "bloqueada"; })) + "</div>";
  }
  function linhaCola(k, i) { return '<li class="flex items-center gap-3 py-1" data-dd-linha="' + e((k[0] + " " + k[1]).toLowerCase()) + '"><kbd class="kbd kbd-sm min-w-12 justify-center">' + e(k[0]) + '</kbd><span class="flex-1">' + e(k[1]) + "</span>" + (k[4] ? '<span class="badge badge-xs badge-outline border-dashed">' + e(nomeExt(k[4])) + "</span>" : "") + "</li>"; }
  function blocoCola(titulo, its, id) { return '<section><p class="text-xs uppercase tracking-wider text-muted mb-1">' + e(titulo) + '</p><ul id="' + id + '" class="flex flex-col">' + its.map(linhaCola).join("") + "</ul></section>"; }
  function excecoes() { return '<details class="text-xs mt-2"><summary class="cursor-pointer text-muted">Teclas sem botão, com o motivo</summary><ul class="mt-1 flex flex-col gap-1">' + EXCECOES.map(function (x) { return '<li><kbd class="kbd kbd-xs">' + e(x[0]) + "</kbd> " + e(x[1]) + ' <span class="text-muted">· ' + e(x[2]) + "</span></li>"; }).join("") + "</ul></details>"; }
  function cola(s, porRegiao) {
    var C = controles(s), glob = C.l.filter(function (k) { return k[2] === "global"; }), pag = C.l.filter(function (k) { return k[2] === "pagina"; });
    if (porRegiao) return ["Cabeçalho", "Cartão em foco"].map(function (r) { var its = C.l.filter(function (k) { return k[5] === r; }); return its.length ? blocoCola(r, its, "dd-cola-" + (r === "Cabeçalho" ? "cab" : "card")) : ""; }).join("") + excecoes();
    return '<div class="grid gap-6 sm:grid-cols-2">' + blocoCola("Globais", glob, "dd-cola-global") + blocoCola("Tarefas", pag, "dd-cola-pagina") + "</div>" + excecoes();
  }
  function rodapeCola() { return '<p class="text-xs text-muted">Lida desta página: só aparece tecla que tem botão na tela. No celular, as teclas não carregam (E-21).</p>'; }
  function dicaShift() { return '<p class="hidden lg:block text-xs text-muted mt-4">Segure <kbd class="kbd kbd-xs">Shift</kbd> para ver a tecla de cada botão · <kbd class="kbd kbd-xs">?</kbd> abre a cola</p>'; }
  function aberta(c, padrao) { return c.query.cola != null ? c.query.cola === "1" : padrao; }
  function fechar(id) { return '<a class="btn btn-ghost btn-sm btn-circle" data-ir="#/atalhos?cola=0" aria-label="Fechar">✕</a>'; }
  var ATL = {
    a: function (c) {
      var s = c.estado, pg = B.moldura(c, "tarefas", paginaTarefas(c, false) + dicaShift());
      if (!aberta(c, true)) return pg;
      return pg + '<dialog class="modal" open><div class="modal-box max-w-2xl flex flex-col gap-4"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Atalhos desta página</h2>' + fechar() + "</div>" + cola(s) + rodapeCola() +
        '</div><a class="modal-backdrop" data-ir="#/atalhos?cola=0">fechar</a></dialog>';
    },
    b: function (c) {
      var s = c.estado, shift = c.query.shift !== "0";
      var barra = '<div class="sticky bottom-0 mt-6 flex flex-wrap items-center gap-3 rounded-box border border-base-300 bg-base-100 px-3 py-2 text-sm"><span class="flex-1">' + (shift ? "Shift pressionado: cada botão mostra a sua tecla, sem mexer o layout." : "Segure Shift para ver as teclas.") + "</span>" +
        '<a class="btn btn-xs" data-ir="#/atalhos?shift=' + (shift ? "0" : "1") + '">' + (shift ? "Soltar Shift" : "Segurar Shift") + '</a><a class="btn btn-xs btn-soft" data-ir="#/atalhos?cola=1&shift=' + (shift ? "1" : "0") + '">Cola (?)</a></div>';
      var pg = B.moldura(c, "tarefas", paginaTarefas(c, shift) + barra);
      if (!aberta(c, false)) return pg;
      return pg + '<dialog class="modal" open><div class="modal-box max-w-2xl flex flex-col gap-4"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Atalhos desta página</h2>' + fechar() + "</div>" + cola(s) + rodapeCola() + '</div><a class="modal-backdrop" data-ir="#/atalhos?cola=0">fechar</a></dialog>';
    },
    c: function (c) {
      var s = c.estado, ab = aberta(c, true);
      var painel = '<aside class="card bg-base-100 border border-base-300 lg:sticky lg:top-4"><div class="card-body gap-3 p-4"><div class="flex items-center"><h2 class="font-semibold flex-1">Atalhos desta página</h2>' + fechar() + "</div>" + cola(s, true) +
        '<section><p class="text-xs uppercase tracking-wider text-muted mb-1">Em qualquer página</p><ul class="flex flex-col">' + [[CMDK, "Ir para…"], ["`", "Atividade"], ["?", "Esta cola"]].map(function (k) { return linhaCola(k); }).join("") + "</ul></section>" + rodapeCola() + "</div></aside>";
      return B.moldura(c, "tarefas", ab ? '<div class="grid gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] items-start"><div>' + paginaTarefas(c, false) + dicaShift() + "</div>" + painel + "</div>" : paginaTarefas(c, false) + dicaShift(), { largura: "max-w-7xl" });
    },
    d: function (c) {
      var s = c.estado, pg = B.moldura(c, "tarefas", paginaTarefas(c, false) + dicaShift());
      if (!aberta(c, true)) return pg;
      var C = controles(s), todas = C.l.concat(EXCECOES.map(function (x) { return [x[0], x[1], "excecao", {}, null, ""]; }));
      return pg + '<dialog class="modal modal-top lg:modal-middle" open><div class="modal-box p-0 max-w-xl"><input class="input input-ghost w-full border-0 border-b border-base-300 rounded-none text-base" placeholder="Procurar uma tecla ou uma ação…" aria-label="Procurar atalho" autocomplete="off" oninput="DD.colaFiltrar(this.value)">' +
        '<ul id="dd-cola-busca" class="flex flex-col px-4 py-2 max-h-80 overflow-y-auto">' + todas.map(linhaCola).join("") + "</ul>" +
        '<div class="flex items-center gap-2 px-4 py-2 border-t border-base-300">' + rodapeCola() + '<a class="btn btn-ghost btn-xs ml-auto" data-ir="#/atalhos?cola=0">Fechar</a></div></div><a class="modal-backdrop" data-ir="#/atalhos?cola=0">fechar</a></dialog>';
    },
    e: function (c) {
      var s = c.estado, C = controles(s), ab = aberta(c, false);
      var barra = '<div class="hidden lg:flex fixed bottom-0 inset-x-0 lg:left-60 z-20 flex-wrap items-center gap-3 border-t border-base-300 bg-base-100 px-4 py-2 text-sm">' +
        (C.foco ? '<span class="text-xs text-muted">' + e(C.foco.id) + " em foco:</span>" + C.l.filter(function (k) { return k[5] === "Cartão em foco"; }).map(function (k) { return '<span><kbd class="kbd kbd-xs">' + e(k[0]) + "</kbd> " + e(k[1]) + "</span>"; }).join("") : '<span class="text-xs text-muted">Nenhum cartão em foco.</span>') +
        '<a class="btn btn-xs ml-auto" data-ir="#/atalhos?cola=1">Todas (?)</a></div>';
      var pg = B.moldura(c, "tarefas", paginaTarefas(c, false) + '<p class="lg:hidden text-sm text-muted mt-4">No celular as teclas não carregam; todos os botões continuam lá.</p><div class="h-12"></div>') + barra;
      if (!ab) return pg;
      return pg + '<dialog class="modal modal-bottom" open><div class="modal-box flex flex-col gap-4"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Atalhos desta página</h2>' + fechar() + "</div>" + cola(s) + rodapeCola() + '</div><a class="modal-backdrop" data-ir="#/atalhos?cola=0">fechar</a></dialog>';
    }
  };
  Proto.tela("atalhos", {
    titulo: "Atalhos: Shift e “?”",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Cola em diálogo, duas colunas", porque: "Como no desenho: o “?” abre por cima da página, globais de um lado e as teclas de Tarefas do outro.", render: ATL.a },
      b: { nome: "Teclas na própria página", porque: "Mostra o estado do Shift segurado: cada botão com a sua tecla no canto, sem mexer o layout; a cola é o segundo passo.", render: ATL.b },
      c: { nome: "Painel ao lado da página", porque: "A cola fica ao lado dos botões e organizada por onde eles estão (cabeçalho, cartão em foco): você vê a tecla e o botão ao mesmo tempo.", render: ATL.c },
      d: { nome: "Cola com busca", porque: "Digite “concluir” ou “d” e ache a tecla na hora, como no Ir para…; serve quando a página tem muitas ações.", render: ATL.d },
      e: { nome: "Barra de contexto embaixo", porque: "Uma linha fixa mostra só as teclas do cartão em foco; a cola inteira sobe por baixo com o “?”.", render: ATL.e }
    }
  });
  Proto.acao("dd_para_mim", function (s, d) {
    var t = (s.tarefas || []).find(function (x) { return x.id === d.id; }); if (!t) return {};
    if (t.lista === "minhas") return { aviso: t.id + " já é sua" };
    t.lista = "minhas"; t.coluna = "a-fazer";
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Pegou " + t.id + " para si", detalhe: t.titulo });
    return { aviso: t.id + " agora é sua" };
  });
  // A cola montada a partir do DOM (aria-keyshortcuts): nunca diverge dos botões da tela.
  W.colaDoDom = function () {
    var alvos = { global: document.getElementById("dd-cola-global"), pagina: document.getElementById("dd-cola-pagina"), cab: document.getElementById("dd-cola-cab"), card: document.getElementById("dd-cola-card") };
    var linhas = { global: [], pagina: [], cab: [], card: [] };
    document.querySelectorAll("#tela [aria-keyshortcuts]").forEach(function (b) {
      var k = [b.getAttribute("aria-keyshortcuts"), b.dataset.ddRotulo || b.textContent.trim(), b.dataset.ddGrupo, {}, null, b.dataset.ddRegiao];
      linhas[k[2]] && linhas[k[2]].push(k);
      linhas[k[5] === "Cabeçalho" ? "cab" : "card"].push(k);
    });
    Object.keys(alvos).forEach(function (n) { if (alvos[n] && linhas[n].length) alvos[n].innerHTML = linhas[n].map(linhaCola).join(""); });
  };
  W.colaFiltrar = function (q) {
    var n = norm(q).trim();
    document.querySelectorAll("#dd-cola-busca [data-dd-linha]").forEach(function (li) { li.classList.toggle("hidden", !!n && norm(li.dataset.ddLinha).indexOf(n) < 0); });
  };

  // =====================================================================================================
  // Celular (janela estreita, 390 px)
  // =====================================================================================================
  function primeiraFila(s) { return (s.revisao || []).filter(function (it) { return B.ligada(it.extensao); }); }
  function corpoCelular(c) {
    var s = c.estado;
    if (vazio(c)) return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><h2 class="font-semibold">Seu Brain está vazio</h2><p class="text-sm">Conecte o seu agente para ele começar a ler reuniões e documentos.</p><a class="btn btn-primary btn-sm" data-ir="#/wz-inicio">Continuar a configuração</a></div></section>';
    var f = primeiraFila(s), it = f[0];
    var precisa = '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><div class="flex items-center"><h2 class="font-semibold flex-1">Precisa de você <span class="badge badge-primary badge-sm">' + f.length + '</span></h2><a class="link text-sm" data-ir="#/revisao">Revisão</a></div>' +
      (!it ? '<p class="text-sm text-success">✓ Nada esperando você.</p>' : '<div class="flex flex-wrap items-center gap-2">' + chip(s, it.id) + '<span class="font-medium">' + e(it.titulo) + "</span></div><p class=\"text-sm\">" + e(it.texto) + "</p>" +
        '<div class="flex gap-2">' + (it.portao === "responder" ? '<a class="btn btn-primary btn-sm" data-ir="#/pergunta/' + e(it.id) + '">Responder</a>' : it.portao === "exato" ? '<a class="btn btn-primary btn-sm" data-ir="#/revisao?item=' + e(it.id) + '">Ver o payload</a>' :
          '<button class="btn btn-primary btn-sm" data-acao="aceitar" data-id="' + e(it.id) + '">Aceitar</button><button class="btn btn-ghost btn-sm" data-acao="rejeitar" data-id="' + e(it.id) + '">Rejeitar</button>') + "</div>") + "</div></section>";
    var abertas = (s.tarefas || []).filter(function (t) { return t.lista === "minhas" && t.coluna !== "feita"; });
    var atras = abertas.filter(function (t) { return t.prazo != null && t.prazo < 0; }).length + (s.projetos || []).reduce(function (k, p) { return k + p.entregaveis.filter(function (d) { return d.situacao !== "feito" && d.situacao !== "cancelado" && d.prazo != null && d.prazo < 0; }).length; }, 0), devem = (s.tarefas || []).filter(function (t) { return t.lista === "aguardando"; }).length;
    var nums = '<div class="stats stats-horizontal bg-base-100 border border-base-300 w-full">' + [["Abertas", abertas.length, "#/tarefas"], ["Atrasadas", atras, "#/tarefas?filtro=atrasadas"], ["Me devem", devem, "#/tarefas?filtro=aguardando"]].map(function (n) {
      return '<a class="stat px-3 py-2 cursor-pointer" data-ir="' + n[2] + '"><div class="stat-title text-xs">' + e(n[0]) + '</div><div class="stat-value text-xl">' + n[1] + "</div></a>";
    }).join("") + "</div>";
    var foco = B.ligada("focus") && s.foco ? '<a class="card bg-base-100 border border-base-300 cursor-pointer" data-ir="#/foco"><div class="card-body p-4 gap-1"><h2 class="font-semibold">Foco da semana</h2><p class="text-sm">' + s.foco.blocos.length + " blocos propostos · " + (s.foco.situacao === "aprovado" ? "aprovado" : "espera sua aprovação") + "</p></div></a>" : "";
    var objs = '<section class="card bg-base-100 border border-base-300"><div class="card-body p-4 gap-2"><h2 class="font-semibold">Objetivos</h2>' + (s.objetivos || []).map(function (g) {
      return '<a class="flex flex-col gap-1 cursor-pointer" data-ir="#/goal/' + e(g.id) + '"><span class="text-sm">' + e(g.titulo) + '</span><progress class="progress progress-primary w-full" value="' + g.pct + '" max="100"></progress></a>';
    }).join("") + "</div></section>";
    var n = (s.sozinho || []).filter(function (a) { return !a.desfeito; }).length;
    return precisa + nums + foco + objs + '<a class="text-sm link link-hover" data-ir="#/sozinho">O agente fez ' + n + " coisa" + (n === 1 ? "" : "s") + " sozinho hoje · ver e desfazer</a>";
  }
  function areas(lista) { return lista.filter(function (n) { return B.ligada(n[3]); }); }
  function contagem(id) { return id === "revisao" ? B.contar("revisao") : id === "documentos" ? B.contar("documentos", function (d) { return d.novo; }) : 0; }
  function telefone(c, topo, corpo, baixo, sobre) {
    return '<div class="min-h-dvh bg-base-200 px-3 py-6 flex flex-col items-center gap-4">' +
      '<div class="w-full max-w-sm flex flex-col gap-1"><div class="flex items-center gap-2"><h1 class="text-xl font-bold flex-1">Celular (janela estreita)</h1><a class="btn btn-ghost btn-sm" data-ir="#/inicio">Voltar ao Início</a></div>' +
      '<p class="text-sm text-muted">Abaixo de 900 px a barra lateral sai da tela e as teclas não carregam (E-21). O Brain é de computador: isto é o layout para janelas pequenas, não um app de celular (Q-22).</p></div>' +
      '<div class="relative w-full max-w-sm h-[46rem] overflow-hidden rounded-box border-4 border-base-300 bg-base-200 flex flex-col shadow">' + topo +
      '<div class="flex-1 overflow-y-auto p-3 flex flex-col gap-3">' + corpo + "</div>" + (baixo || "") + (sobre || buscaCelular(c)) + "</div></div>" + B.dialogoIrPara();
  }
  function barraTopo(c, esquerda, direita) {
    return '<div class="navbar min-h-12 bg-base-100 border-b border-base-300 px-2 gap-1">' + (esquerda || "") + '<span class="font-bold flex-1 px-1">Início</span>' + (direita || "") + "</div>";
  }
  function irParaBtn() { return '<a class="btn btn-ghost btn-sm" data-ir="#/mobile?busca=1">Ir para…</a>'; }
  function buscaCelular(c) {
    if (c.query.busca !== "1") return "";
    var recentes = [["Revisão", "#/revisao"], ["Tarefas", "#/tarefas"], ["TASK-0011 · Pedir três orçamentos de exaustão", "#/tarefa/TASK-0011"], ["SRC-0031 · Reunião de números do ponto novo", "#/leitor/SRC-0031"]];
    return folha("Ir para…", '<p class="px-4 text-xs uppercase tracking-wider text-muted mt-2">Recentes</p><ul class="menu w-full">' + recentes.filter(function (r, i) { return i < 2 || !vazio(c); }).map(function (r) { return '<li><a data-ir="' + e(r[1]) + '">' + e(r[0]) + "</a></li>"; }).join("") + "</ul>" +
      '<p class="px-4 text-xs uppercase tracking-wider text-muted">Áreas</p>' + menuLista(NAV.concat(MAIS)) + '<div class="p-3"><a class="btn btn-sm w-full" data-ir="#/perguntar">Perguntar ao Brain</a></div>', "#/mobile");
  }
  function folha(titulo, conteudo, fecharRota, lado) {
    var pos = lado ? "inset-y-0 left-0 w-64" : "inset-x-0 bottom-0 max-h-[75%] rounded-t-box";
    return '<a class="absolute inset-0 bg-base-content/30" data-ir="' + e(fecharRota) + '" aria-label="Fechar"></a><div class="absolute ' + pos + ' bg-base-100 border-base-300 overflow-y-auto flex flex-col">' +
      (titulo ? '<div class="flex items-center px-4 pt-3"><p class="font-semibold flex-1">' + e(titulo) + '</p><a class="btn btn-ghost btn-sm btn-circle" data-ir="' + e(fecharRota) + '" aria-label="Fechar">✕</a></div>' : "") + conteudo + "</div>";
  }
  function menuLista(lista, ativo) {
    return '<ul class="menu w-full">' + areas(lista).map(function (n) {
      var k = contagem(n[2]);
      return '<li><a class="' + (n[2] === ativo ? "menu-active" : "") + '" data-ir="#/' + e(n[2]) + '"><span class="flex-1">' + e(n[1]) + "</span>" + (k ? '<span class="badge badge-sm badge-primary">' + k + "</span>" : "") + "</a></li>";
    }).join("") + "</ul>";
  }
  var CEL = {
    a: function (c) {
      var aberto = c.query.menu === "1";
      return telefone(c, barraTopo(c, '<a class="btn btn-ghost btn-square btn-sm" data-ir="#/mobile?menu=1" aria-label="Abrir o menu">☰</a>', irParaBtn()), corpoCelular(c), "",
        aberto ? folha(null, '<div class="flex justify-end px-2 pt-2"><a class="btn btn-ghost btn-sm btn-circle" data-ir="#/mobile" aria-label="Fechar o menu">✕</a></div>' + B.menu("inicio"), "#/mobile", true) : "");
    },
    b: function (c) {
      var mais = c.query.mais === "1", principais = areas(NAV).slice(0, 4);
      var baixo = '<nav class="grid grid-cols-5 bg-base-100 border-t border-base-300 text-2xs">' + principais.map(function (n) {
        var k = contagem(n[2]);
        return '<a class="flex flex-col items-center gap-0.5 py-2 cursor-pointer ' + (n[2] === "inicio" ? "text-primary font-semibold" : "") + '" data-ir="#/' + e(n[2]) + '"><span class="indicator">' + (k ? '<span class="indicator-item badge badge-xs badge-primary">' + k + "</span>" : "") + '<span class="w-5 h-5 rounded-full border border-current"></span></span>' + e(n[1]) + "</a>";
      }).join("") + '<a class="flex flex-col items-center gap-0.5 py-2 cursor-pointer" data-ir="#/mobile?mais=1"><span class="w-5 h-5 rounded-full border border-current"></span>Mais</a></nav>';
      return telefone(c, barraTopo(c, "", irParaBtn()), corpoCelular(c), baixo, mais ? folha("Mais", menuLista(areas(NAV).slice(4).concat(MAIS)), "#/mobile") : "");
    },
    c: function (c) {
      var abas = '<div class="bg-base-100 border-b border-base-300 overflow-x-auto"><div role="tablist" class="tabs tabs-border flex-nowrap w-max">' + areas(NAV.concat(MAIS)).map(function (n) {
        var k = contagem(n[2]);
        return '<a role="tab" class="tab whitespace-nowrap' + (n[2] === "inicio" ? " tab-active" : "") + '" data-ir="#/' + e(n[2]) + '">' + e(n[1]) + (k ? ' <span class="badge badge-xs badge-primary ml-1">' + k + "</span>" : "") + "</a>";
      }).join("") + "</div></div>";
      return telefone(c, barraTopo(c, "", irParaBtn()) + abas, corpoCelular(c));
    },
    d: function (c) {
      var topo = '<div class="bg-base-100 border-b border-base-300 p-2"><a class="input input-sm w-full flex items-center gap-2 cursor-pointer text-muted" data-ir="#/mobile?busca=1">Ir para uma área, um código ou uma ação…</a></div>';
      return telefone(c, barraTopo(c, "", "") + topo, corpoCelular(c));
    },
    e: function (c) {
      var grade = '<section class="grid grid-cols-2 gap-2">' + areas(NAV).filter(function (n) { return n[2] !== "inicio"; }).map(function (n) {
        var k = contagem(n[2]);
        return '<a class="card card-sm bg-base-100 border border-base-300 cursor-pointer" data-ir="#/' + e(n[2]) + '"><div class="card-body p-3 flex-row items-center"><span class="flex-1 font-medium">' + e(n[1]) + "</span>" + (k ? '<span class="badge badge-sm badge-primary">' + k + "</span>" : "") + "</div></a>";
      }).join("") + "</section>" + '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm font-medium">Mais</summary><div class="collapse-content p-0">' + menuLista(MAIS) + "</div></details>";
      return telefone(c, barraTopo(c, "", irParaBtn()), grade + corpoCelular(c));
    }
  };
  Proto.tela("mobile", {
    titulo: "Celular (390 px)",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Gaveta pelo ☰", porque: "É a regra E-21: a mesma barra lateral, do mesmo registro de navegação, entra como gaveta; a tela fica toda para o Início.", render: CEL.a },
      b: { nome: "Barra embaixo", porque: "Início, Tarefas, Revisão e Planejamento a um toque do polegar; o resto em “Mais”.", render: CEL.b },
      c: { nome: "Abas no topo", porque: "Todas as áreas numa faixa que rola de lado, sempre visível; o número da Revisão aparece na aba.", render: CEL.c },
      d: { nome: "Busca primeiro", porque: "Sem menu: uma caixa de Ir para… no topo leva a áreas, recentes e ao Perguntar ao Brain.", render: CEL.d },
      e: { nome: "Início como menu", porque: "As áreas viram cartões com a contagem no topo do Início; o resto do dia logo abaixo.", render: CEL.e }
    }
  });

  // =====================================================================================================
  // Padrões de estado: um slot de banner, job ao vivo, toast com Desfazer, modo seguro, vazio que ensina
  // =====================================================================================================
  var BANNERS = [
    { id: "seguro", nivel: "alert-error", texto: "Modo seguro: a extensão local meu-painel deu erro ao iniciar e ficou desligada.", acao: "Ver erro", ir: "#/ext-dev" },
    { id: "memoria", nivel: "alert-error", ext: "hindsight", texto: "A memória está fora do ar: as respostas vêm só dos registros.", acao: "Reparar", ir: "#/cfg-memoria" },
    { id: "sync", nivel: "alert-warning", texto: "Última sincronização há 3 dias: “não consta” pode ser falso negativo.", acao: "Sincronizar agora", fazer: "dd_job_iniciar" },
    { id: "agente", nivel: "alert-info", texto: "O agente está trabalhando: processando 3 originais…", acao: "Ver", ir: "#/atividade" }
  ];
  var PASSOS = ["Ler a caixa de entrada", "Classificar 3 originais", "Extrair tarefas e decisões", "Atualizar o brief de hoje"];
  function est(s) { return s.dd_estado || { dispensados: [], job: { passo: 0 }, toast: null }; }
  function candidatos(s, c) {
    if (vazio(c)) return [{ id: "config", nivel: "alert-info", texto: "Seu Brain está vazio: termine a configuração para o agente começar a ler.", acao: "Continuar a configuração", ir: "#/wz-inicio" }];
    var fora = est(s).dispensados || [];
    return BANNERS.filter(function (b) { return B.ligada(b.ext) && fora.indexOf(b.id) < 0; });
  }
  function bannerHtml(b, fixo) {
    var botao = b.fazer ? '<button class="btn btn-sm" data-acao="' + e(b.fazer) + '" data-banner="' + e(b.id) + '">' + e(b.acao) + "</button>" : '<a class="btn btn-sm" data-ir="' + e(b.ir) + '">' + e(b.acao) + "</a>";
    return '<div role="alert" class="alert alert-soft ' + b.nivel + ' flex flex-wrap"><span class="flex-1">' + e(b.texto) + "</span>" + botao + (b.id === "config" || fixo ? "" : '<button class="btn btn-ghost btn-sm btn-circle" data-acao="dd_banner_resolver" data-id="' + e(b.id) + '" aria-label="Dispensar">✕</button>') + "</div>";
  }
  function slot(s, c) {
    var l = candidatos(s, c);
    if (!l.length) return '<div class="flex flex-wrap items-center gap-2 text-sm text-muted rounded-box border border-dashed border-base-300 px-3 py-2"><span class="flex-1">Slot de banner vazio: nada pede a sua atenção.</span><button class="btn btn-ghost btn-xs" data-acao="dd_banners_voltar">Trazer os exemplos de volta</button></div>';
    return '<div class="flex flex-col gap-1">' + bannerHtml(l[0]) + (l.length > 1 ? '<p class="text-xs text-muted">Um banner por página: o de maior prioridade vence. Mais ' + (l.length - 1) + " esperando a vez.</p>" : "") + "</div>";
  }
  function filaBanners(s, c) {
    var vivos = candidatos(s, c), fora = est(s).dispensados || [];
    var todos = vazio(c) ? vivos : BANNERS.filter(function (b) { return B.ligada(b.ext); });
    return '<ol class="flex flex-col gap-2">' + todos.map(function (b, i) {
      var vence = vivos[0] === b, resolvido = fora.indexOf(b.id) >= 0;
      return '<li class="flex flex-wrap items-center gap-2 rounded-box border ' + (vence ? "border-primary" : "border-base-300") + ' bg-base-100 px-3 py-2"><span class="badge badge-sm">' + (i + 1) + '</span><span class="flex-1 min-w-0 text-sm' + (resolvido ? " line-through text-muted" : "") + '">' + e(b.texto) + "</span>" +
        (vence ? '<span class="badge badge-sm badge-primary">no slot</span>' : resolvido ? '<span class="badge badge-sm badge-ghost">resolvido</span>' : '<span class="badge badge-sm badge-ghost">esperando</span>') +
        (vence && b.id !== "config" ? '<button class="btn btn-ghost btn-xs" data-acao="dd_banner_resolver" data-id="' + e(b.id) + '">Resolver</button>' : "") + "</li>";
    }).join("") + "</ol>" + ((est(s).dispensados || []).length ? '<button class="btn btn-ghost btn-xs mt-2" data-acao="dd_banners_voltar">Trazer de volta</button>' : "");
  }
  function jobHtml(s) {
    var j = est(s).job || {};
    var cab = '<div class="flex items-center gap-2"><h2 class="font-semibold flex-1">Sincronizar agora</h2>' + (j.rodando ? (j.erro ? '<span class="badge badge-sm badge-error badge-soft">parado num erro</span>' : '<span class="loading loading-spinner loading-xs"></span><span class="text-xs text-muted">rodando</span>') : j.concluido ? '<span class="badge badge-sm badge-success badge-soft">concluído</span>' : "") + "</div>";
    if (!j.rodando && !j.concluido) return '<div id="dd-job" class="flex flex-col gap-2" aria-live="polite">' + cab + '<p class="text-sm text-muted">Nenhum job rodando agora. Um job mostra cada passo no lugar, nunca num diálogo que trava a tela (E-12).</p><div><button class="btn btn-primary btn-sm" data-acao="dd_job_iniciar">Sincronizar agora</button></div></div>';
    var passos = '<ul class="steps steps-vertical text-sm">' + PASSOS.map(function (p, i) {
      if (i < j.passo || j.concluido) return '<li class="step step-success" data-content="✓">' + e(p) + "</li>";
      if (i === j.passo && j.erro) return '<li class="step step-error" data-content="✗"><span class="flex flex-col items-start text-left">' + e(p) + '<span class="text-xs text-muted">A fonte Slack #expansao não respondeu.</span><button class="btn btn-xs mt-1" data-acao="dd_job_tentar">Tentar de novo</button></span></li>';
      if (i === j.passo) return '<li class="step step-primary" data-content="●">' + e(p) + ' <span class="loading loading-dots loading-xs"></span></li>';
      return '<li class="step" data-content="' + (i + 1) + '">' + e(p) + "</li>";
    }).join("") + "</ul>";
    var pe = j.concluido ? '<p class="text-sm">✓ 3 originais lidos: 2 tarefas novas e 1 decisão. Está em Atividade.</p><div class="flex gap-2"><button class="btn btn-sm" data-acao="dd_job_iniciar">Sincronizar de novo</button><a class="btn btn-ghost btn-sm" data-ir="#/atividade">Ver em Atividade</a></div>'
      : '<p class="text-xs text-muted">Você pode sair desta tela: o job continua e o resultado chega em Atividade. <a class="link" data-ir="#/tarefas">Ir para Tarefas enquanto roda</a></p>';
    return '<div id="dd-job" class="flex flex-col gap-2" aria-live="polite">' + cab + passos + pe + "</div>";
  }
  function toastHtml(s) {
    var t = est(s).toast;
    return '<div id="dd-toast" aria-live="polite">' + (t ? '<div class="toast toast-end mb-14 md:mb-12 z-30"><div class="alert shadow flex flex-wrap gap-2"><span>' + e(t.texto) + "</span>" +
      '<button class="btn btn-sm" data-acao="dd_toast_desfazer">Desfazer <kbd class="kbd kbd-xs hidden lg:inline-flex">' + CMDZ + '</kbd></button><button class="btn btn-ghost btn-xs btn-circle" data-acao="dd_toast_fechar" aria-label="Fechar o aviso">✕</button></div></div>' : "") + "</div>";
  }
  function toastDemo(s) {
    var t = (s.tarefas || []).find(function (x) { return x.lista === "minhas" && x.coluna === "fazendo"; }) || (s.tarefas || []).find(function (x) { return x.lista === "minhas" && x.coluna === "a-fazer"; });
    return '<div class="flex flex-col gap-2"><h2 class="font-semibold">Toast com Desfazer</h2><p class="text-sm text-muted">Toda mudança reversível termina num aviso de uma linha com Desfazer (E-11).</p>' +
      (t ? '<div><button class="btn btn-sm" data-acao="dd_toast_demo" data-id="' + e(t.id) + '">Concluir ' + e(t.id) + "</button></div>" : '<p class="text-sm">Nenhuma tarefa aberta para testar. <a class="link" data-ir="#/nova-tarefa">Nova tarefa</a></p>') + "</div>";
  }
  function modoSeguro(s, c) {
    if (vazio(c)) return '<div class="flex flex-col gap-2"><h2 class="font-semibold">Modo seguro</h2><p class="text-sm text-muted">Nenhuma extensão local instalada: o modo seguro só aparece quando uma extensão nativa falha ao iniciar.</p></div>';
    var on = (est(s).dispensados || []).indexOf("seguro") < 0;
    return '<div class="flex flex-col gap-2"><div class="flex items-center gap-2"><h2 class="font-semibold flex-1">Modo seguro</h2>' + (on ? '<span class="badge badge-sm badge-error badge-soft">ligado</span>' : '<span class="badge badge-sm badge-ghost">resolvido</span>') + "</div>" +
      '<p class="text-sm">Uma extensão nativa local deu erro ao iniciar: o Brain subiu sem ela e o resto funciona. Privacidade e Saúde avisam que as garantias ficam suspensas enquanto o modo desenvolvedor está ligado (N-06).</p>' +
      (on ? '<details class="text-sm"><summary class="cursor-pointer link">Ver erro</summary><pre class="bg-base-200 border border-base-300 rounded-box p-2 mt-1 text-xs font-mono whitespace-pre-wrap">meu-painel · boot.rb, linha 12\nNoMethodError: o método painel_lateral não existe</pre></details>' +
        '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="dd_religar">Tentar religar</button><a class="btn btn-ghost btn-sm" data-ir="#/ext-dev">Modo desenvolvedor</a></div>' : "") + "</div>";
  }
  function vazioExemplo() {
    return '<div class="flex flex-col gap-2"><h2 class="font-semibold">Estado vazio</h2><p class="text-sm">Toda lista vazia ensina o próximo passo:</p><div class="rounded-box border border-dashed border-base-300 p-3 text-sm">Nenhuma decisão registrada. Decisões chegam das reuniões processadas ou de você: Nova decisão (n).</div><div><a class="btn btn-ghost btn-sm" data-ir="#/decisoes">Ver Decisões</a></div></div>';
  }
  function cartao(conteudo, extra) { return '<section class="card bg-base-100 border border-base-300 ' + (extra || "") + '"><div class="card-body p-4 gap-3">' + conteudo + "</div></section>"; }
  function cabEstados() { return B.cabecalho("Padrões de estado", "Um slot de banner por página; jobs que nunca travam a tela; toasts com Desfazer; modo seguro."); }
  function agendar() { if (!W._timer && typeof document !== "undefined" && document.getElementById) W._timer = setTimeout(passoJob, 1700); }
  // O job anda sozinho, esteja você nesta tela ou não (E-12): o estado fica salvo e a tela só redesenha o cartão dele.
  function passoJob() {
    W._timer = null;
    var s = Proto.estado, j = s && s.dd_estado && s.dd_estado.job; if (!j || !j.rodando || j.erro) return;
    j.passo++;
    if (j.passo === 1 && !j.tentou) j.erro = true;
    if (j.passo >= PASSOS.length) { j.rodando = false; j.concluido = true; s.atividade.push({ hora: "agora", quem: "agente", o_que: "Sincronizou 3 originais", detalhe: "pedido por você · 2 tarefas novas, 1 decisão" }); }
    Proto.salvar();
    var el = document.getElementById("dd-job"); if (el) el.outerHTML = jobHtml(s);
    if (j.rodando && !j.erro) agendar();
  }
  function pagina(c, corpo, largura) {
    var s = c.estado; if ((est(s).job || {}).rodando) agendar();
    return B.moldura(c, "inicio", cabEstados() + corpo + toastHtml(s), { largura: largura || "max-w-6xl" });
  }
  var EST = {
    a: function (c) {
      var s = c.estado;
      return pagina(c, '<div class="flex flex-col gap-4">' + slot(s, c) + '<div class="grid gap-4 lg:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)]"><div class="flex flex-col gap-4">' + cartao(jobHtml(s)) + cartao(vazioExemplo()) + "</div>" +
        '<div class="flex flex-col gap-4">' + cartao(toastDemo(s)) + cartao(modoSeguro(s, c)) + "</div></div></div>");
    },
    b: function (c) {
      var s = c.estado, item = function (t, regra, html) { return cartao('<div class="flex items-center gap-2"><p class="text-xs uppercase tracking-wider text-muted flex-1">' + e(t) + '</p><span class="badge badge-sm badge-ghost">' + e(regra) + "</span></div>" + html); };
      return pagina(c, '<div class="grid gap-4 md:grid-cols-2">' + item("Banner", "um slot", slot(s, c)) + item("Job ao vivo", "E-12", jobHtml(s)) + item("Toast", "E-11", toastDemo(s)) + item("Modo seguro", "N-06", modoSeguro(s, c)) + item("Vazio", "U3", vazioExemplo()) + "</div>");
    },
    c: function (c) {
      var s = c.estado, on = c.query.padrao || "banner";
      var abas = [["banner", "Banner"], ["job", "Job ao vivo"], ["toast", "Toast"], ["seguro", "Modo seguro"], ["vazio", "Vazio"]];
      var corpo = on === "job" ? jobHtml(s) : on === "toast" ? toastDemo(s) : on === "seguro" ? modoSeguro(s, c) : on === "vazio" ? vazioExemplo() : '<div class="flex flex-col gap-3"><h2 class="font-semibold">O slot de banner</h2>' + slot(s, c) + filaBanners(s, c) + "</div>";
      return pagina(c, '<div role="tablist" class="tabs tabs-border mb-4 overflow-x-auto flex-nowrap">' + abas.map(function (a) { return '<a role="tab" class="tab whitespace-nowrap' + (a[0] === on ? " tab-active" : "") + '" data-ir="#/estados?padrao=' + a[0] + '">' + e(a[1]) + "</a>"; }).join("") + "</div>" + cartao(corpo), "max-w-3xl");
    },
    d: function (c) {
      var s = c.estado;
      return pagina(c, '<div class="grid gap-4 lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)] items-start">' + cartao('<h2 class="font-semibold">Quem fica com o slot</h2><p class="text-sm text-muted">O banner de maior prioridade aparece; os outros esperam. Resolva o de cima para ver o próximo subir.</p>' + slot(s, c) +
        '<p class="text-xs uppercase tracking-wider text-muted mt-2">Fila de prioridade</p>' + filaBanners(s, c)) + '<div class="flex flex-col gap-4">' + cartao(jobHtml(s)) + cartao(toastDemo(s)) + cartao(modoSeguro(s, c)) + cartao(vazioExemplo()) + "</div></div>");
    }
  };
  Proto.tela("estados", {
    titulo: "Banners, jobs e toasts",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Cada padrão no lugar dele", porque: "Uma página como as do app: o banner no slot sob o título, o job no cartão, o toast no canto; você vê como convivem.", render: EST.a },
      b: { nome: "Catálogo de padrões", porque: "Um cartão por padrão, com a regra (E-11, E-12, N-06) e uma demonstração que funciona: bom para conferir um por um.", render: EST.b },
      c: { nome: "Uma aba por padrão", porque: "Cada padrão sozinho na tela, com espaço para a fila de banners e os passos do job.", render: EST.c },
      d: { nome: "A fila do banner em destaque", porque: "Mostra a regra que mais confunde: só um banner por página e quem vence; os outros padrões ficam numa coluna ao lado.", render: EST.d }
    }
  });
  function job(s) { s.dd_estado = s.dd_estado || { dispensados: [], job: {}, toast: null }; return s.dd_estado; }
  Proto.acao("dd_job_iniciar", function (s, d) {
    var st = job(s);
    st.job = { passo: 0, rodando: true, erro: false, tentou: false, concluido: false };
    if (d.banner) st.dispensados = (st.dispensados || []).concat([d.banner]);
    agendar();
    return { aviso: "Sincronizando; você pode continuar usando o Brain" };
  });
  Proto.acao("dd_job_tentar", function (s) { var j = job(s).job; j.erro = false; j.tentou = true; agendar(); return {}; });
  Proto.acao("dd_banner_resolver", function (s, d) { var st = job(s); st.dispensados = (st.dispensados || []).concat([d.id]); return {}; });
  Proto.acao("dd_banners_voltar", function (s) { job(s).dispensados = []; return {}; });
  Proto.acao("dd_religar", function () { return { aviso: "meu-painel ainda falha ao iniciar (boot.rb, linha 12). Corrija o arquivo e tente de novo; o resto do Brain segue funcionando.", tipo: "erro" }; });
  Proto.acao("dd_toast_demo", function (s, d) {
    var t = (s.tarefas || []).find(function (x) { return x.id === d.id; }); if (!t) return { aviso: "Essa tarefa não existe mais", tipo: "erro" };
    var antes = t.coluna, r = Proto.acoes.concluir_tarefa(s, { id: t.id });
    if (r.tipo === "erro") return r;
    job(s).toast = { texto: t.id + " concluída", id: t.id, coluna: antes };
    return {};
  });
  Proto.acao("dd_toast_desfazer", function (s) {
    var st = job(s), t = st.toast; if (!t) return {};
    var x = (s.tarefas || []).find(function (y) { return y.id === t.id; }); if (x) { x.coluna = t.coluna; delete x.fechada; }
    var feito = (s.atividade || []).filter(function (a) { return a.o_que === "Concluiu " + t.id && !a.desfeito; }).pop(); if (feito) feito.desfeito = true;
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Desfez: concluir " + t.id, detalhe: "voltou para " + t.coluna });
    st.toast = null;
    return { aviso: "Desfeito: " + t.id + " voltou para " + t.coluna };
  });
  Proto.acao("dd_toast_fechar", function (s) { job(s).toast = null; return {}; });

  // ---------- teclado das telas deste arquivo (fora de campos de texto; as letras a–e ficam com o motor) ----------
  if (typeof document !== "undefined" && document.addEventListener) {
    var mostrarCaps = function (on) { document.querySelectorAll("#tela [data-dd-cap]").forEach(function (k) { k.classList.toggle("hidden", !on); }); };
    document.addEventListener("keydown", function (ev) {
      var tag = ev.target && ev.target.tagName, r = Proto.rota();
      if (ev.defaultPrevented || tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;
      if (r.tela === "estados" && (ev.metaKey || ev.ctrlKey) && ev.key.toLowerCase() === "z" && est(Proto.estado).toast) { ev.preventDefault(); Proto.fazer("dd_toast_desfazer"); return; }
      if (r.tela !== "atalhos") return;
      if (ev.key === "Shift") mostrarCaps(true);
      else if (ev.key === "?") { ev.preventDefault(); Proto.ir("#/atalhos?cola=" + (aberta({ query: r.query }, ["a", "c", "d"].indexOf(Proto.alternativaDe(Proto.telas.atalhos, r.query)) >= 0) ? "0" : "1")); }
      else if (ev.key === "Escape") Proto.ir("#/atalhos?cola=0");
    });
    document.addEventListener("keyup", function (ev) {
      if (ev.key !== "Shift" || Proto.rota().tela !== "atalhos") return;
      var r = Proto.rota(); if (!(Proto.alternativaDe(Proto.telas.atalhos, r.query) === "b" && r.query.shift !== "0")) mostrarCaps(false);
    });
    // Depois de cada desenho da tela de atalhos, a cola é relida dos botões da página.
    window.addEventListener("hashchange", function () { setTimeout(function () { if (Proto.rota().tela === "atalhos") W.colaDoDom(); }, 0); });
  }
})();
