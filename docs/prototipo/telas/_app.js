// A moldura do app como ele está construído hoje (prefixo app): menu lateral, barra do celular, cabeçalho e rodapé, lidos de
// app/views/layouts/shell/, lib/nav.rb e app/assets/tailwind/. A de _shell.js é o desenho de antes da construção; esta serve
// às telas que mudam algo que o dono já usa (cfg-menu.js, tarefas-quadros.js, memoria-servidor.js e documentos-navegar.js). O corte é 900 px, como no app (E-21).
// Traz também a faixa "Só no protótipo" no pé, com as versões pelo nome, e as teclas: cada uma aperta um controle visível.
(function () {
  "use strict";
  var e = Proto.esc, TELAS = ["cfg-menu", "tarefas-quadros", "memoria-servidor", "documentos-navegar"];

  // Heroicons v2 outline 24, o conjunto do app (ui-style.md §9).
  var D = {
    "bars-3": "M3.75 6.75h16.5M3.75 12h16.5m-16.5 5.25h16.5",
    "chevron-left": "M15.75 19.5 8.25 12l7.5-7.5", "chevron-right": "m8.25 4.5 7.5 7.5-7.5 7.5",
    baixo: "m19.5 8.25-7.5 7.5-7.5-7.5", check: "m4.5 12.75 6 6 9-13.5", "x-mark": "M6 18 18 6M6 6l12 12",
    clock: "M12 6v6h4.5m4.5 0a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z",
    busca: "m21 21-5.197-5.197m0 0A7.5 7.5 0 1 0 5.196 5.196a7.5 7.5 0 0 0 10.607 10.607Z",
    lua: "M21.752 15.002A9.72 9.72 0 0 1 18 15.75c-5.385 0-9.75-4.365-9.75-9.75 0-1.33.266-2.597.748-3.752A9.753 9.753 0 0 0 3 11.25C3 16.635 7.365 21 12.75 21a9.753 9.753 0 0 0 9.002-5.998Z",
    ajuda: "M9.879 7.519c1.171-1.025 3.071-1.025 4.242 0 1.172 1.025 1.172 2.687 0 3.712-.203.179-.43.326-.67.442-.745.361-1.45.999-1.45 1.827v.75M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0Zm-9 5.25h.008v.008H12v-.008Z",
    inicio: "m2.25 12 8.954-8.955c.44-.439 1.152-.439 1.591 0L21.75 12M4.5 9.75v10.125c0 .621.504 1.125 1.125 1.125H9.75v-4.875c0-.621.504-1.125 1.125-1.125h2.25c.621 0 1.125.504 1.125 1.125V21h4.125c.621 0 1.125-.504 1.125-1.125V9.75M8.25 21h8.25",
    tarefas: "M9 12.75 11.25 15 15 9.75M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z",
    revisao: "M2.25 13.5h3.86a2.25 2.25 0 0 1 2.012 1.244l.256.512a2.25 2.25 0 0 0 2.013 1.244h3.218a2.25 2.25 0 0 0 2.013-1.244l.256-.512a2.25 2.25 0 0 1 2.013-1.244h3.859m-19.5.338V18a2.25 2.25 0 0 0 2.25 2.25h15A2.25 2.25 0 0 0 21.75 18v-4.162c0-.224-.034-.447-.1-.661L19.24 5.338a2.25 2.25 0 0 0-2.15-1.588H6.911a2.25 2.25 0 0 0-2.15 1.588L2.35 13.177a2.25 2.25 0 0 0-.1.661Z",
    planejamento: "M3 3v1.5M3 21v-6m0 0 2.77-.693a9 9 0 0 1 6.208.682l.108.054a9 9 0 0 0 6.086.71l3.114-.732a48.524 48.524 0 0 1-.005-10.499l-3.11.732a9 9 0 0 1-6.085-.711l-.108-.054a9 9 0 0 0-6.208-.682L3 4.5M3 15V4.5",
    portfolio: "M20.25 14.15v4.25c0 1.094-.787 2.036-1.872 2.18-2.087.277-4.216.42-6.378.42s-4.291-.143-6.378-.42c-1.085-.144-1.872-1.086-1.872-2.18v-4.25m16.5 0a2.18 2.18 0 0 0 .75-1.661V8.706c0-1.081-.768-2.015-1.837-2.175a48.114 48.114 0 0 0-3.413-.387m4.5 8.006c-.194.165-.42.295-.673.38A23.978 23.978 0 0 1 12 15.75c-2.648 0-5.195-.429-7.577-1.22a2.016 2.016 0 0 1-.673-.38m0 0A2.18 2.18 0 0 1 3 12.489V8.706c0-1.081.768-2.015 1.837-2.175a48.111 48.111 0 0 1 3.413-.387m7.5 0V5.25A2.25 2.25 0 0 0 13.5 3h-3a2.25 2.25 0 0 0-2.25 2.25v.894m7.5 0a48.667 48.667 0 0 0-7.5 0M12 12.75h.008v.008H12v-.008Z",
    documentos: "M19.5 14.25v-2.625a3.375 3.375 0 0 0-3.375-3.375h-1.5A1.125 1.125 0 0 1 13.5 7.125v-1.5a3.375 3.375 0 0 0-3.375-3.375H8.25m0 12.75h7.5m-7.5 3H12M10.5 2.25H5.625c-.621 0-1.125.504-1.125 1.125v17.25c0 .621.504 1.125 1.125 1.125h12.75c.621 0 1.125-.504 1.125-1.125V11.25a9 9 0 0 0-9-9Z",
    pessoas: "M15 19.128a9.38 9.38 0 0 0 2.625.372 9.337 9.337 0 0 0 4.121-.952 4.125 4.125 0 0 0-7.533-2.493M15 19.128v-.003c0-1.113-.285-2.16-.786-3.07M15 19.128v.106A12.318 12.318 0 0 1 8.624 21c-2.331 0-4.512-.645-6.374-1.766l-.001-.109a6.375 6.375 0 0 1 11.964-3.07M12 6.375a3.375 3.375 0 1 1-6.75 0 3.375 3.375 0 0 1 6.75 0Zm8.25 2.25a2.625 2.625 0 1 1-5.25 0 2.625 2.625 0 0 1 5.25 0Z",
    decisoes: "M17.593 3.322c1.1.128 1.907 1.077 1.907 2.185V21L12 17.25 4.5 21V5.507c0-1.108.806-2.057 1.907-2.185a48.507 48.507 0 0 1 11.186 0Z",
    conquistas: "M11.48 3.499a.562.562 0 0 1 1.04 0l2.125 5.111a.563.563 0 0 0 .475.345l5.518.442c.499.04.701.663.321.988l-4.204 3.602a.563.563 0 0 0-.182.557l1.285 5.385a.562.562 0 0 1-.84.61l-4.725-2.885a.562.562 0 0 0-.586 0L6.982 20.54a.562.562 0 0 1-.84-.61l1.285-5.386a.562.562 0 0 0-.182-.557l-4.204-3.602a.562.562 0 0 1 .321-.988l5.518-.442a.563.563 0 0 0 .475-.345L11.48 3.5Z",
    encomendas: "M3.75 6A2.25 2.25 0 0 1 6 3.75h2.25A2.25 2.25 0 0 1 10.5 6v2.25a2.25 2.25 0 0 1-2.25 2.25H6a2.25 2.25 0 0 1-2.25-2.25V6ZM3.75 15.75A2.25 2.25 0 0 1 6 13.5h2.25a2.25 2.25 0 0 1 2.25 2.25V18a2.25 2.25 0 0 1-2.25 2.25H6A2.25 2.25 0 0 1 3.75 18v-2.25ZM13.5 6a2.25 2.25 0 0 1 2.25-2.25H18A2.25 2.25 0 0 1 20.25 6v2.25A2.25 2.25 0 0 1 18 10.5h-2.25a2.25 2.25 0 0 1-2.25-2.25V6ZM13.5 15.75a2.25 2.25 0 0 1 2.25-2.25H18a2.25 2.25 0 0 1 2.25 2.25V18A2.25 2.25 0 0 1 18 20.25h-2.25A2.25 2.25 0 0 1 13.5 18v-2.25Z"
  };
  D.linha = D.clock;
  function icone(n, cl) { return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" class="shrink-0 ' + (cl || "size-5") + '"><path d="' + D[n] + '"/></svg>'; }

  // As áreas de lib/nav.rb, com a extensão que a padaria tem ligada. id, nome, tecla, propósito.
  var AREAS = [["inicio", "Início", "1", "O que pede você hoje."], ["tarefas", "Tarefas", "2", "O que você deve, o que te devem e o que você observa."],
    ["revisao", "Revisão", "3", "O que espera uma decisão sua."], ["planejamento", "Planejamento", "4", "Objetivos, projetos e entregáveis."],
    ["portfolio", "Portfólio", "5", "Oportunidades e processos da padaria."], ["documentos", "Documentos", "6", "Os originais e o que saiu deles."],
    ["pessoas", "Pessoas", "7", "Com quem você trabalha."]];
  var MAIS = [["decisoes", "Decisões", "", "O que foi decidido, por quem e por quê."], ["conquistas", "Conquistas", "", "O que saiu pronto e o que mudou com isso."],
    ["linha", "Linha do tempo", "", "Tudo o que aconteceu, em ordem."], ["encomendas", "“Encomendas”", "8", "As encomendas da padaria, por etapa."]];

  var ESTILO = "<style>" +
    ".app-raiz :is(a,button,summary,.btn,.checkbox):focus-visible{outline:2px solid var(--color-primary);outline-offset:2px}" +
    ".app-raiz .menu :is(a,button,summary):focus-visible{outline-offset:-2px}" +
    ".app-raiz .btn-plano{--btn-color:var(--color-base-100);--btn-border:var(--color-base-300)}.app-raiz .btn-plano.btn-active{--btn-color:var(--color-base-300)}" +
    ".app-raiz .input:not(:focus,:focus-within){--input-color:var(--b-field-edge)}.app-raiz .checkbox:not(:checked){border-color:var(--b-field-edge)}.app-raiz input::placeholder{color:var(--b-muted);opacity:1}" +
    ".app-lateral{position:fixed;inset:0 auto 0 0;z-index:50;width:16rem;max-width:88vw;visibility:hidden;transform:translateX(-100%);transition:transform var(--motion-base) var(--motion-ease)}" +
    ".app-raiz[data-aberta] .app-lateral{visibility:visible;transform:none}" +
    ".app-fundo{display:none}.app-raiz[data-aberta] .app-fundo{display:block;position:fixed;inset:0;z-index:45;background:var(--b-backdrop)}" +
    ".app-versoes{left:0}" +
    "@media (min-width:900px){.app-raiz{display:flex}.app-lateral{position:sticky;top:0;bottom:auto;height:100dvh;width:236px;flex:none;visibility:visible;transform:none;z-index:20}.app-raiz[data-aberta] .app-fundo{display:none}.app-estreito{display:none!important}.app-versoes{left:236px}}" +
    "@media (max-width:899.98px){.app-largo{display:none!important}}" +
    "</style>";

  function tecla(k) { return k ? ' aria-keyshortcuts="' + e(k) + '"' : ""; }
  function item(a, ativo, rota) {
    return '<li><a href="' + e(rota(a[0])) + '" data-ir="' + e(rota(a[0])) + '" data-foco="area-' + a[0] + '" class="font-medium' + (a[0] === ativo ? " menu-active" : "") + '"' + (a[0] === ativo ? ' aria-current="page"' : "") + tecla(a[2]) + '><span class="app-largo w-3 font-mono text-2xs text-muted" aria-hidden="true">' + e(a[2]) + '</span><span class="flex-1">' + e(a[1]) + "</span>" +
      (a[0] === "revisao" ? '<span class="badge badge-primary badge-sm text-xs font-bold">4</span>' : "") + "</a></li>";
  }
  function irPara(recuo) {
    return '<li class="mt-2"><button type="button" class="font-medium" aria-haspopup="dialog" aria-keyshortcuts="Meta+K" onclick="B.irPara()">' + (recuo ? '<span class="app-largo w-3" aria-hidden="true"></span>' : "") + '<span class="flex-1 text-left">Ir para…</span><span class="app-largo justify-self-end font-mono text-2xs text-muted" aria-hidden="true">⌘K</span></button></li>';
  }
  function marca() {
    return '<div class="app-estreito flex justify-end px-2 pt-2"><button type="button" class="btn btn-ghost btn-sm btn-circle" aria-label="Fechar o menu" data-foco="fechar" onclick="APP.gaveta(false)">' + icone("x-mark") + "</button></div>" +
      '<div class="flex items-center gap-2 px-4 pt-4 pb-2"><span class="size-6 rounded-field bg-base-content" aria-hidden="true"></span><span class="text-lg font-bold">Brain</span></div>';
  }
  function pe() {
    return '<div class="mt-auto flex flex-col gap-1 border-t border-base-300 p-4 text-xs"><div class="flex items-center gap-2"><span class="flex size-6 flex-none items-center justify-center rounded-full bg-neutral text-2xs text-neutral-content" aria-hidden="true">V</span><span class="flex-1 truncate text-sm font-medium">Você (demo)</span>' +
      '<button type="button" class="btn btn-ghost btn-xs btn-square" aria-label="Trocar o tema" title="Claro ou escuro" onclick="B.trocarTema()">' + icone("lua", "size-4") + "</button></div>" +
      '<span class="flex items-center gap-2"><span class="status status-warning" aria-hidden="true"></span>memória sem provedor ligado</span><span class="flex items-center gap-2"><span class="status status-warning" aria-hidden="true"></span>nenhum agente conectado</span><span class="text-muted">3.0.0 · Novidades</span></div>';
  }

  var APP = (window.APP = {
    AREAS: AREAS, MAIS: MAIS, icone: icone, tecla: tecla, marca: marca, pe: pe, irPara: irPara,
    area: function (id) { return AREAS.concat(MAIS).find(function (a) { return a[0] === id; }); },
    lateral: function (html) { return '<aside class="flex h-full flex-col overflow-y-auto border-r border-base-300 bg-base-100" data-rola>' + html + "</aside>"; },
    // O menu principal, como em layouts/shell/_sidebar.html.erb. `rota(id)` diz para onde cada item vai.
    menuPrincipal: function (ativo, rota) {
      return APP.lateral(marca() + '<nav aria-label="Áreas"><ul class="menu w-full gap-0.5">' + AREAS.map(function (a) { return item(a, ativo, rota); }).join("") +
        '<li class="menu-title mt-2 text-2xs uppercase tracking-wider text-muted">Mais</li>' + MAIS.map(function (a) { return item(a, ativo, rota); }).join("") + irPara(true) +
        item(["configuracoes", "Configurações", "0"], ativo, rota) + "</ul></nav>" + pe());
    },
    cabecalho: function (titulo, sub, acoes) {
      return '<header class="mb-6 flex flex-wrap items-start gap-3"><div class="min-w-64 flex-1"><h1 class="text-xl font-bold">' + e(titulo) + "</h1>" + (sub ? '<p class="mt-1 text-sm text-muted">' + e(sub) + "</p>" : "") + '</div><div class="flex flex-wrap items-center gap-2">' + (acoes || "") +
        '<button type="button" class="btn btn-ghost btn-sm btn-circle" aria-label="Atividade" title="Atividade (`)" onclick="B.atividade()">' + icone("clock") + "</button>" +
        '<button type="button" class="app-largo btn btn-ghost btn-sm btn-circle" aria-label="Atalhos desta página" title="Atalhos desta página (?)" aria-keyshortcuts="?" onclick="APP.atalhos()">' + icone("ajuda") + "</button></div></header>";
    },
    barraDoCelular: function (titulo, opts) {
      opts = opts || {};
      return '<div class="app-estreito flex min-h-12 items-center gap-1 border-b border-base-300 bg-base-100 px-2">' + (opts.antes || '<button type="button" class="btn btn-ghost btn-square btn-sm" aria-label="Abrir o menu" data-foco="abrir" onclick="APP.gaveta(true)">' + icone("bars-3") + "</button>") +
        '<span class="flex-1 truncate px-1 font-bold">' + e(titulo) + "</span>" + (opts.depois || "") + "</div>";
    },
    // A página inteira. o: { tela, alt, lateral, topo, conteudo, fica } — `fica` igual entre dois desenhos mantém a rolagem.
    pagina: function (c, o) {
      return ESTILO + '<div class="app-raiz min-h-dvh bg-base-200" data-fica="' + e(o.fica || "") + '"><div class="app-fundo" onclick="APP.gaveta(false)"></div><div class="app-lateral">' + o.lateral + '</div><div class="flex min-w-0 flex-1 flex-col">' + o.topo +
        '<main class="mx-auto w-full max-w-6xl flex-1 px-4 pt-5 pb-40 min-[900px]:px-6">' + o.conteudo + "</main></div></div>" + versoes(c, o.tela, o.alt) + B.dialogoIrPara() + B.gavetaAtividade() +
        '<dialog id="app-atalhos" class="modal"><div class="modal-box"><h2 class="mb-3 text-lg font-semibold">Atalhos desta página</h2><ul class="flex flex-col gap-2 text-sm"></ul><form method="dialog" class="modal-action"><button class="btn btn-sm btn-plano text-sm">Fechar</button></form></div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
    },
    gaveta: function (abrir) {
      var r = document.querySelector(".app-raiz"); if (!r) return;
      if (abrir) r.dataset.aberta = "1"; else delete r.dataset.aberta;
      var f = document.querySelector('[data-foco="' + (abrir ? "fechar" : "abrir") + '"]'); if (f) f.focus();
    },
    // Lida dos controles que estão na tela, como a do app: nunca diz uma tecla que nada aperta.
    atalhos: function () {
      var d = document.getElementById("app-atalhos"), vistos = {}, nomes = { Escape: "Esc", "Meta+K": "⌘K" };
      d.querySelector("ul").innerHTML = visiveis("[aria-keyshortcuts]").map(function (x) {
        var k = x.getAttribute("aria-keyshortcuts"); if (vistos[k]) return ""; vistos[k] = 1;
        return '<li class="flex items-center gap-3"><kbd class="kbd kbd-sm min-w-10 text-xs">' + e(nomes[k] || k) + "</kbd>" + e(x.getAttribute("aria-label") || (x.querySelector(".flex-1") || x).textContent.trim()) + "</li>";
      }).join("") + '<li class="text-muted">Tab anda pelos controles; ↵ aperta o que está em foco.</li>';
      d.showModal();
    }
  });
  Proto.acao("app_so", function () { return { aviso: "Só no protótipo: este botão não faz parte da escolha" }; });

  // As versões pelo nome, no pé da página; some com ?solo=1. Não é do app.
  function versoes(c, tela, alt) {
    if (c.query.solo) return "";
    var def = Proto.telas[tela], r = Proto.rota(), ks = Proto.chavesDaRodada(def), v = def.alternativas[alt];
    return '<div class="app-versoes fixed right-0 bottom-0 z-30 border-t-2 border-dashed border-base-content/30 bg-base-100 px-3 py-2" role="group" aria-label="Versões do protótipo"><div class="flex flex-wrap items-center gap-1 md:pr-36">' + ks.map(function (k) {
      return '<a class="btn btn-xs text-xs ' + (k === alt ? "btn-primary" : "btn-plano") + '" href="' + e(Proto.hrefVersao(r, k)) + '"' + (k === alt ? ' aria-current="true"' : "") + ' aria-label="Versão ' + k.toUpperCase() + ": " + e(def.alternativas[k].nome) + '"><b>' + k.toUpperCase() + '</b><span class="app-largo font-medium">' + e(def.alternativas[k].nome) + "</span></a>";
    }).join("") + '<span class="app-estreito min-w-0 flex-1 truncate pl-1 text-xs font-semibold">' + e(v.nome) + '</span></div><p class="app-largo mt-1 text-xs text-muted md:pr-36">' + e(v.porque) + '</p><details class="app-estreito text-xs text-muted"><summary class="cursor-pointer py-1">Para que serve e o que custa</summary>' + e(v.porque) + "</details></div>";
  }

  function visiveis(sel) { return Array.prototype.filter.call(document.querySelectorAll("#tela " + sel), function (x) { return x.getClientRects().length && getComputedStyle(x).visibility !== "hidden"; }); }

  // Cada tecla aperta o controle visível que a declara (E-02). a–d, os números, as setas e o Espaço são do protótipo, que
  // troca e escolhe versões; com ?solo=1 os números voltam a ser das áreas, como no app.
  document.addEventListener("keydown", function (ev) {
    var r = Proto.rota(); if (TELAS.indexOf(r.tela) < 0 || ev.defaultPrevented || ev.isComposing || ev.repeat || ev.metaKey || ev.ctrlKey || ev.altKey) return;
    // Com uma janela aberta, só valem as teclas dela, se ela tiver (data-teclas); o Esc é do navegador.
    var janela = document.querySelector("dialog[open]"); if (janela && (ev.key === "Escape" || !janela.hasAttribute("data-teclas"))) return;
    var campo = /^(INPUT|TEXTAREA|SELECT)$/.test(ev.target.tagName || "") && ev.target.type !== "checkbox", aberta = document.querySelector(".app-raiz[data-aberta]");
    if (ev.key === "Escape") {
      if (campo && ev.target.value && !/^(url|password)$/.test(ev.target.type)) { ev.preventDefault(); ev.target.value = ""; ev.target.dispatchEvent(new Event("input", { bubbles: true })); return; }
      if (campo) { ev.target.blur(); return; }
      if (aberta) { ev.preventDefault(); APP.gaveta(false); return; }
    } else if (campo || (!r.query.solo && /^[a-d0-9]$/i.test(ev.key)) || ev.key === "Enter" || ev.key === " " || ev.key === "Tab") return;
    var alvo = visiveis("[aria-keyshortcuts]").find(function (x) { return x.getAttribute("aria-keyshortcuts") === ev.key && (!janela || janela.contains(x)); });
    if (alvo) { ev.preventDefault(); if (alvo.tagName === "INPUT") alvo.focus(); else alvo.click(); }
  });
  // Com o foco dentro da página, o Tab anda pelos controles, como no app, e não vai para "Minhas escolhas" (_escolher.js).
  window.addEventListener("keydown", function (ev) { if (ev.key === "Tab" && ev.target.closest && ev.target.closest(".app-raiz, .app-versoes, dialog")) ev.stopImmediatePropagation(); }, true);

  // O motor redesenha tudo a cada clique: o foco e a rolagem voltam para onde estavam.
  var desenhar = Proto.render;
  Proto.render = function () {
    var antes = document.querySelector && document.querySelector(".app-raiz"), y = window.scrollY, f = document.activeElement, foco = f && f.dataset && f.dataset.foco;
    var fica = antes && antes.dataset.fica, rola = antes && antes.querySelector("[data-rola]"), topo = rola ? rola.scrollTop : 0;
    desenhar.apply(Proto, arguments);
    var agora = document.querySelector && document.querySelector(".app-raiz"); if (!agora) return;
    if (antes) {
      if (fica && fica === agora.dataset.fica) window.scrollTo(0, y);
      var novo = agora.querySelector("[data-rola]"); if (novo) novo.scrollTop = topo;
      var x = foco && document.querySelector('[data-foco="' + foco + '"]'); if (x) x.focus({ preventScroll: true });
    }
    if (window.TQ) { TQ.rolar(); if (!antes || antes.dataset.fica !== agora.dataset.fica) setTimeout(TQ.rolar, 700); }   // na primeira vez, o estilo ainda está chegando
  };
})();
