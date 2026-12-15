// A moldura comum de todas as telas do Brain no protótipo: menu lateral (gaveta em tela estreita, E-21 (no protótipo o corte é 1024 px, o "lg" do daisyUI)), o diálogo
// "Ir para…" (Cmd+K, E-04), a gaveta de atividade (`, E-10), o cabeçalho de página e os formatos (datas, códigos).
// O menu segue o desenho (docs/mockups/wireframe/lib.py NAV/MORE) e as regras E-05, E-06 (sem carrossel de faces).
// Nada aqui escolhe versão de tela: isso é do motor (_proto.js). As telas chamam B.moldura(ctx, "<id do menu>", html).
(function () {
  "use strict";
  var WD = ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"];
  var hoje = new Date(); hoje.setHours(12, 0, 0, 0);

  // O tema: segue o aparelho, até o dono escolher no menu (como Configurações › Aparência fará no app).
  (function () {
    var t = null; try { t = localStorage.getItem("prototipo:brain:tema"); } catch (e) {}
    if (t === "claro" || t === "escuro") document.documentElement.dataset.theme = t === "escuro" ? "brain-escuro" : "brain";
  })();

  var NAV = [["1", "Início", "inicio", null], ["2", "Tarefas", "tarefas", null], ["3", "Revisão", "revisao", null],
    ["4", "Planejamento", "planejamento", null], ["5", "Portfólio", "portfolio", ["opportunities", "processes"]],
    ["6", "Documentos", "documentos", null], ["7", "Pessoas", "pessoas", null]];
  var MAIS = [["Decisões", "decisoes", null], ["Conquistas", "conquistas", null], ["Linha do tempo", "linha", null],
    ["Foco", "foco", "focus"], ["Relatórios", "relatorios", "reports"], ["Encomendas", "encomendas", "encomendas"]];

  var B = (window.B = {
    data: function (n) { if (n == null) return "sem prazo"; var d = new Date(hoje.getTime() + n * 86400000); return WD[d.getDay()] + " " + String(d.getDate()).padStart(2, "0") + "/" + String(d.getMonth() + 1).padStart(2, "0"); },
    curta: function (n) { var d = new Date(hoje.getTime() + n * 86400000); return String(d.getDate()).padStart(2, "0") + "/" + String(d.getMonth() + 1).padStart(2, "0"); },
    relativo: function (n) {
      if (n == null) return "sem prazo"; if (n === 0) return "hoje"; if (n === 1) return "amanhã"; if (n === -1) return "ontem";
      return n > 0 ? "em " + n + " dias" : "há " + (-n) + " dias";
    },
    // Um código de registro (TASK-0002) como chip que abre o registro.
    rota: function (cod) {
      var p = String(cod).split("-")[0];
      return { TASK: "tarefa", GOAL: "goal", PROJ: "goal", SRC: "leitor", ASK: "pergunta", PROP: "revisao", FOCUS: "foco", OPP: "oportunidade", DEC: "decisoes", WIN: "conquistas" }[p] || null;
    },
    chip: function (cod) {
      var e = Proto.esc, r = B.rota(cod), alvo = r === "goal" ? "goal/" + String(cod).split(".")[0].replace("PROJ", "PROJ") : r + "/" + cod;
      if (r === "goal" && String(cod).indexOf("PROJ") === 0) alvo = "goal/" + B.objetivoDoProjeto(String(cod).split(".")[0]);
      if (r === "revisao" || r === "decisoes" || r === "conquistas") alvo = r;
      return r ? '<a class="badge badge-sm badge-ghost font-mono cursor-pointer" data-ir="#/' + e(alvo) + '">' + e(cod) + "</a>" : '<span class="badge badge-sm badge-ghost font-mono">' + e(cod) + "</span>";
    },
    objetivoDoProjeto: function (proj) { var p = (Proto.estado.projetos || []).find(function (x) { return x.id === proj; }); return p ? p.objetivo : "GOAL-1"; },
    pessoa: function (id) { if (id === "voce") return "Você"; var p = (Proto.estado.contatos || []).find(function (x) { return x.id === id; }); return p ? p.nome : id; },
    iniciais: function (nome) { return String(nome).replace(/-demo/, "").split(/\s+/).map(function (s) { return s[0]; }).join("").slice(0, 2).toUpperCase(); },
    ligada: function (ext) { if (!ext) return true; if (Array.isArray(ext)) return ext.some(function (x) { return B.ligada(x); }); var x = (Proto.estado.extensoes || []).find(function (y) { return y.id === ext; }); return !x || x.ligada; },
    prov: function (p) { return p ? '<span class="text-xs text-muted">[' + Proto.esc(p) + "]</span>" : ""; },
    kbd: function (k) { return '<kbd class="kbd kbd-xs hidden lg:inline-flex">' + Proto.esc(k) + "</kbd>"; },
    contar: function (lista, fn) { return (Proto.estado[lista] || []).filter(fn || function () { return true; }).length; },

    // O cabeçalho de página: título, uma linha de propósito, ações à direita e o botão da atividade.
    cabecalho: function (titulo, sub, acoes) {
      var e = Proto.esc;
      return '<header class="flex flex-wrap items-start gap-3 mb-4"><div class="flex-1 min-w-0"><h1 class="text-xl font-bold">' + e(titulo) + "</h1>" +
        (sub ? '<p class="text-sm text-muted mt-1">' + e(sub) + "</p>" : "") + "</div>" +
        '<div class="flex items-center gap-2">' + (acoes || "") +
        '<button class="btn btn-ghost btn-sm btn-circle" title="Atividade (`)" onclick="B.atividade()">`</button></div></header>';
    },

    menu: function (ativo) {
      var e = Proto.esc, n = { revisao: B.contar("revisao"), documentos: B.contar("documentos", function (d) { return d.novo; }) };
      function item(tecla, nome, id, ext) {
        if (!B.ligada(ext)) return "";
        var on = id === ativo;
        return '<li><a class="' + (on ? "menu-active" : "") + '" data-ir="#/' + e(id) + '">' + (tecla ? '<span class="text-2xs text-muted font-mono w-3">' + e(tecla) + "</span>" : '<span class="w-3"></span>') +
          '<span class="flex-1">' + e(nome) + "</span>" + (n[id] ? '<span class="badge badge-sm badge-primary">' + n[id] + "</span>" : "") + "</a></li>";
      }
      var saude = (Proto.estado.saude || []).filter(function (s) { return s.nivel !== "ok"; }).length +
        ((Proto.estado.c1 && Proto.estado.c1.checks) || []).filter(function (s) { return s.nivel && s.nivel !== "ok"; }).length;
      return '<aside class="w-60 min-h-full bg-base-100 border-r border-base-300 flex flex-col">' +
        '<div class="flex items-center gap-2 px-4 pt-4 pb-2"><span class="w-6 h-6 rounded-md bg-base-content"></span><span class="text-lg font-bold">Brain</span></div>' +
        '<ul class="menu w-full gap-0.5">' + NAV.map(function (r) { return item(r[0], r[1], r[2], r[3]); }).join("") +
        '<li class="menu-title text-2xs uppercase tracking-wider mt-2">Mais</li>' + MAIS.map(function (r) { return item(null, r[0], r[1], r[2]); }).join("") +
        '<li class="mt-2"><a onclick="B.irPara()"><span class="w-3"></span><span class="flex-1">Ir para…</span><kbd class="kbd kbd-xs">⌘K</kbd></a></li>' +
        item(null, "Configurações", "cfg-visao", null) + "</ul>" +
        '<div class="mt-auto border-t border-base-300 p-4 text-xs flex flex-col gap-1">' +
        '<div class="flex items-center gap-2"><span class="avatar avatar-placeholder"><span class="w-6 rounded-full bg-neutral text-neutral-content text-2xs">V</span></span><span class="flex-1 font-medium text-sm">Você (demo)</span>' +
        '<button class="btn btn-ghost btn-xs" title="Claro ou escuro" onclick="B.trocarTema()">☀ ☾</button></div>' +
        '<a class="flex items-center gap-2 cursor-pointer" data-ir="#/cfg-saude"><span class="status ' + (saude ? "status-warning" : "status-success") + '"></span>' + (saude ? saude + (saude === 1 ? " aviso" : " avisos") + " de saúde" : "tudo em ordem") + "</a>" +
        '<span class="flex items-center gap-2"><span class="status status-success"></span>agente: Claude Code</span>' +
        '<a class="text-muted cursor-pointer" data-ir="#/cfg-atualizacao">3.0.0 · Novidades</a></div></aside>';
    },

    // A moldura: menu fixo à esquerda a partir de 900 px; abaixo disso, uma barra no topo com o menu em gaveta.
    moldura: function (ctx, ativo, conteudo, opts) {
      opts = opts || {};
      var largura = opts.largura || "max-w-6xl";
      return '<div class="drawer lg:drawer-open">' +
        '<input id="menu-brain" type="checkbox" class="drawer-toggle">' +
        '<div class="drawer-content flex flex-col min-h-dvh min-w-0">' +
        '<div class="navbar bg-base-100 border-b border-base-300 lg:hidden"><label for="menu-brain" class="btn btn-ghost btn-square" aria-label="Abrir o menu">☰</label>' +
        '<span class="font-bold flex-1">Brain</span><button class="btn btn-ghost btn-sm" onclick="B.irPara()">Ir para…</button></div>' +
        '<main class="w-full ' + largura + ' mx-auto p-4 lg:p-6">' + conteudo + "</main></div>" +
        '<div class="drawer-side z-40"><label for="menu-brain" class="drawer-overlay" aria-label="Fechar o menu"></label>' + B.menu(ativo) + "</div></div>" +
        B.dialogoIrPara() + B.gavetaAtividade();
    },

    // ---------- Ir para… (Cmd+K) ----------
    dialogoIrPara: function () {
      var e = Proto.esc, s = Proto.estado, linhas = [];
      NAV.concat(MAIS.map(function (m) { return [null, m[0], m[1], m[2]]; })).forEach(function (r) { if (B.ligada(r[3])) linhas.push(["página", r[1], "#/" + r[2]]); });
      (s.tarefas || []).forEach(function (t) { linhas.push(["tarefa", t.id + " " + t.titulo, "#/tarefa/" + t.id]); });
      (s.objetivos || []).forEach(function (g) { linhas.push(["objetivo", g.id + " " + g.titulo, "#/goal/" + g.id]); });
      (s.documentos || []).forEach(function (d) { linhas.push(["documento", d.id + " " + d.titulo, "#/leitor/" + d.id]); });
      (s.contatos || []).forEach(function (p) { linhas.push(["pessoa", p.nome + " · " + p.papel, "#/pessoa/" + p.id]); });
      linhas.push(["fazer", "Nova tarefa", "#/nova-tarefa"]); linhas.push(["fazer", "Perguntar ao Brain", "#/perguntar"]);
      return '<dialog id="ir-para" class="modal modal-top lg:modal-middle"><div class="modal-box p-0 max-w-xl">' +
        '<input class="input input-ghost w-full border-0 border-b border-base-300 rounded-none text-base" placeholder="Ir para uma tela, abrir um código ou fazer algo…" oninput="B.filtrar(this)" onkeydown="B.teclaIrPara(event)">' +
        '<ul class="menu w-full max-h-80 overflow-y-auto flex-nowrap" id="ir-para-lista">' + linhas.map(function (l, i) {
          return '<li data-texto="' + e((l[0] + " " + l[1]).toLowerCase()) + '"><a class="' + (i === 0 ? "menu-active" : "") + '" data-ir="' + e(l[2]) + '" onclick="document.getElementById(\'ir-para\').close()"><span class="badge badge-sm badge-ghost w-20">' + e(l[0]) + "</span>" + e(l[1]) + "</a></li>";
        }).join("") + "</ul>" +
        '<div class="flex gap-4 px-4 py-2 border-t border-base-300 text-xs text-muted"><span>↑↓ mover</span><span>↵ abrir</span><span>⌘↵ fazer</span><span>esc fechar</span></div>' +
        '</div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
    },
    irPara: function () { var d = document.getElementById("ir-para"); if (!d) return; d.showModal(); var i = d.querySelector("input"); i.value = ""; B.filtrar(i); i.focus(); },
    filtrar: function (input) {
      var q = input.value.trim().toLowerCase(), primeiro = true;
      document.querySelectorAll("#ir-para-lista li").forEach(function (li) {
        var ok = !q || li.dataset.texto.indexOf(q) >= 0; li.style.display = ok ? "" : "none";
        var a = li.querySelector("a"); a.classList.toggle("menu-active", ok && primeiro); if (ok) primeiro = false;
      });
    },
    teclaIrPara: function (ev) {
      var vis = Array.prototype.filter.call(document.querySelectorAll("#ir-para-lista li"), function (li) { return li.style.display !== "none"; });
      var i = vis.findIndex(function (li) { return li.querySelector("a").classList.contains("menu-active"); });
      if (ev.key === "ArrowDown" || ev.key === "ArrowUp") {
        ev.preventDefault(); if (!vis.length) return;
        var j = ev.key === "ArrowDown" ? Math.min(i + 1, vis.length - 1) : Math.max(i - 1, 0);
        vis.forEach(function (li, k) { li.querySelector("a").classList.toggle("menu-active", k === j); }); vis[j].scrollIntoView({ block: "nearest" });
      } else if (ev.key === "Enter" && i >= 0) { ev.preventDefault(); vis[i].querySelector("a").click(); }
    },

    // ---------- atividade (`) ----------
    gavetaAtividade: function () {
      var e = Proto.esc;
      return '<dialog id="atividade" class="modal modal-end"><div class="modal-box h-full max-h-none w-full max-w-md rounded-none">' +
        '<div class="flex items-center mb-1"><h2 class="text-lg font-semibold flex-1">Atividade</h2><form method="dialog"><button class="btn btn-ghost btn-sm btn-circle" aria-label="Fechar">✕</button></form></div>' +
        '<p class="text-sm text-muted mb-4">O que aconteceu, em português: quem fez, o quê e onde.</p><ul class="flex flex-col gap-3">' +
        (Proto.estado.atividade || []).slice().reverse().map(function (a) {
          return '<li class="border-b border-line-soft pb-3"><p class="text-xs text-muted">' + e(a.hora) + " · " + e(a.quem) + '</p><p class="font-medium">' + e(a.o_que) + '</p><p class="text-sm text-muted">' + e(a.detalhe) + "</p></li>";
        }).join("") + '</ul></div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
    },
    atividade: function () { var d = document.getElementById("atividade"); if (d) d.showModal(); },

    trocarTema: function () {
      var r = document.documentElement, escuro = r.dataset.theme !== "brain-escuro";
      r.dataset.theme = escuro ? "brain-escuro" : "brain";
      try { localStorage.setItem("prototipo:brain:tema", escuro ? "escuro" : "claro"); } catch (e) {}
    }
  });

  // Cmd+K / Ctrl+K abre o Ir para… e ` abre a atividade (as teclas de número ficam com o motor, que as usa para
  // trocar a versão da tela; no app elas vão para as áreas, E-05).
  document.addEventListener("keydown", function (ev) {
    if ((ev.metaKey || ev.ctrlKey) && ev.key.toLowerCase() === "k") { ev.preventDefault(); B.irPara(); return; }
    var tag = ev.target && ev.target.tagName;
    if (ev.key === "`" && tag !== "INPUT" && tag !== "TEXTAREA") { ev.preventDefault(); B.atividade(); }
  });
})();
