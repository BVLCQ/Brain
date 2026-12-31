// Documentos › Todos os originais: achar um documento entre centenas sem sair do Brain (prefixo dn; palavras do dono, 2026-12-31: "Evita
// duplicidades, mas eu preciso de uma forma fácil de navegar pelos documentos (PELO BRAIN)"). Hoje a aba lista os 200 mais novos, por tipo.
// Rota: #/documentos-navegar/<lugares separados por vírgula>, iguais nas quatro: data-2026, data-2026-12, data-90 (dias), tipo-meetings,
// proj-PROJ-1, proj-sem, pessoa-marina-demo, pessoa-sem, todos, doc-SRC-0001 (só a C) e q-<texto>. A, C e D usam o primeiro; a B soma todos.
// Os originais são inventados aqui, sempre os mesmos, com a gente e as coisas da padaria.
(function () {
  "use strict";
  var e = Proto.esc, TELA = "documentos-navegar", I = APP.icone, PAGINA = 50;
  var MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"], DIAS = ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"];
  var TIPOS = [["meetings", "reunião", "Reuniões"], ["documents", "documento", "Documentos"], ["slack", "Slack", "Slack"], ["notes", "nota", "Notas"], ["connectors", "conector", "Conectores"], ["images", "imagem", "Imagens"], ["videos", "áudio ou vídeo", "Áudios e vídeos"], ["artifacts", "página", "Páginas"], ["misc", "outro", "Outros"]];
  var PROJ = [["PROJ-1", "Reforma do novo ponto"], ["PROJ-2", "Cardápio do novo ponto"], ["PROJ-3", "Padronizar processos"], ["PROJ-4", "Acordos com produtores"], ["sem", "Sem projeto"]];
  var GENTE = [["voce", "Você"], ["marina-demo", "Marina-demo"], ["heitor-demo", "Heitor-demo"], ["sonia-demo", "Sônia-demo"], ["caio-demo", "Caio-demo"], ["sem", "Sem pessoa ligada"]];
  Object.assign(window.DADOS_INICIAIS, { dn_docs: ["cheio"] });
  (window.LISTAS_ESVAZIAVEIS = window.LISTAS_ESVAZIAVEIS || []).push("dn_docs");

  // ---------- os originais inventados ----------
  // tipo, título ({x} sorteia), pessoas, projetos, peso, resumo
  var MOLDES = [
    ["meetings", "1:1 com Marina-demo", "voce marina-demo", "PROJ-2", 5, "Cardápio, degustação e o que falta aprovar."], ["meetings", "Reunião de números · {mesano}", "voce marina-demo sonia-demo", "", 3, "Vendas do mês, perdas e o caixa."],
    ["meetings", "Visita à obra da galeria", "voce caio-demo", "PROJ-1", 4, "O que andou na obra e o que atrasou."], ["meetings", "Degustação: {pao}", "marina-demo heitor-demo", "PROJ-2", 4, "Notas da mesa e o que muda na receita."],
    ["meetings", "Conversa com o produtor de {insumo}", "voce marina-demo", "PROJ-4 PROJ-2", 3, "Preço, entrega e quanto ele consegue por semana."], ["meetings", "Treino da equipe: {rotina}", "heitor-demo", "PROJ-3", 3, "Quem treinou e as dúvidas que ficaram."],
    ["documents", "Nota fiscal · {insumo}", "sonia-demo", "", 10, "Compra do mês, com quantidade e valor."], ["documents", "Orçamento · {obra}", "caio-demo voce", "PROJ-1", 5, "Valor, prazo e o que não está incluído."],
    ["documents", "Ficha técnica · {pao}", "marina-demo heitor-demo", "PROJ-2 PROJ-3", 6, "Ingredientes, tempos e rendimento."], ["documents", "Fechamento de {mesano}", "sonia-demo voce", "", 3, "Receita, despesas e impostos a pagar."],
    ["documents", "Contrato com o produtor de {insumo}", "voce", "PROJ-4", 2, "Prazo, preço e multa."], ["documents", "Manual de rotinas · {rotina}", "heitor-demo", "PROJ-3", 3, "Passo a passo, com horários."],
    ["slack", "#padaria-socios · {diames}", "voce marina-demo", "", 7, "A conversa do dia entre os sócios."], ["slack", "#obra-galeria · {diames}", "voce caio-demo", "PROJ-1", 5, "Fotos, prazos e pendências da obra."], ["slack", "#producao · {diames}", "heitor-demo marina-demo", "PROJ-3", 5, "Fornadas, faltas e trocas de turno."],
    ["notes", "Nota: ideia para {pao}", "voce", "PROJ-2", 3, "Uma ideia anotada no balcão."], ["notes", "Nota: ligar para o produtor de {insumo}", "voce", "PROJ-4", 2, "O que perguntar na ligação."], ["notes", "Nota rápida do balcão", "", "", 2, "O que os fregueses pediram."],
    ["connectors", "E-mail · {obra}", "caio-demo", "PROJ-1", 4, "Troca de e-mails sobre a obra."], ["connectors", "E-mail · impostos de {mesano}", "sonia-demo", "", 3, "As guias do mês e as datas."], ["connectors", "Agenda da semana de {diames}", "voce", "", 3, "Os compromissos da semana."],
    ["images", "Foto · {pao}", "marina-demo", "PROJ-2", 4, "Foto do teste, para o cardápio."], ["images", "Foto da obra · {obra}", "caio-demo", "PROJ-1", 4, "Como estava no dia da visita."], ["images", "Foto do quadro da cozinha", "", "", 2, "O quadro de produção."],
    ["videos", "Áudio · {rotina}", "heitor-demo", "PROJ-3", 2, "Explicação falada, com a transcrição."], ["artifacts", "Página · custos de {pao}", "voce sonia-demo", "PROJ-2", 2, "A conta do custo por unidade."], ["misc", "Planilha solta de {insumo}", "", "", 1, "Arquivo sem tipo conhecido."]
  ];
  var SORTE = { pao: ["pão de fermentação natural", "baguete", "focaccia", "croissant", "broa de milho", "pão de queijo", "brioche", "ciabatta", "pão integral", "panetone", "sonho", "torta de maçã"], insumo: ["farinha", "manteiga", "ovos", "leite", "queijo", "azeite", "chocolate", "frutas", "fermento"], obra: ["exaustão", "duto do forno a lenha", "bancada fria", "elétrica", "piso da cozinha", "vitrine", "fachada", "hidráulica"], rotina: ["abertura da loja", "fornada da manhã", "limpeza do forno", "fermentação", "caixa", "recebimento"] };
  var EXT = { meetings: "vtt", documents: "pdf", slack: "md", notes: "md", connectors: "json", images: "jpg", videos: "m4a", artifacts: "html", misc: "xlsx" };
  function limpo(s) { return String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase(); }
  function dois(n) { return (n < 10 ? "0" : "") + n; }
  var HOJE = new Date(); HOJE.setHours(12, 0, 0, 0);
  function dia(n) { var d = new Date(HOJE.getTime()); d.setDate(d.getDate() - n); return d; }
  var TODOS = (function () {
    var x = 20261231, saco = [], l = [], ds = [], N = 640;
    function sorte(n) { x = (x * 48271) % 0x7fffffff; return Math.floor(x / 0x7fffffff * n); }
    MOLDES.forEach(function (m) { for (var i = 0; i < m[4]; i++) saco.push(m); });
    for (var i = 0; i < N; i++) ds.push(Math.floor(Math.pow(sorte(10000) / 10000, 1.5) * 1060));   // mais novos que antigos
    ds.sort(function (a, b) { return b - a; });
    ds.forEach(function (n, i) {
      var m = saco[sorte(saco.length)], d = dia(n), chegou = dia(sorte(9) ? n : Math.max(0, n - 20 - sorte(20))), cod = "SRC-" + ("000" + (i + 1)).slice(-4), caixa = i >= N - 6;
      var t = m[1].replace(/\{(\w+)\}/g, function (_, k) { return k === "mesano" ? MESES[d.getMonth()] + " de " + d.getFullYear() : k === "diames" ? dois(d.getDate()) + "/" + dois(d.getMonth() + 1) : SORTE[k][sorte(SORTE[k].length)]; });
      var arq = m[0] + "-" + d.getFullYear() + "-" + dois(d.getMonth() + 1) + "-" + dois(d.getDate()) + "-" + limpo(t).replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 40).replace(/-$/, "") + "." + EXT[m[0]];
      var p = caixa ? [] : m[2] ? m[2].split(" ") : [], j = caixa ? [] : m[3] ? m[3].split(" ") : [];
      if (p.length && !caixa && !sorte(6) && p.indexOf("heitor-demo") < 0) p = p.concat("heitor-demo");
      var o = { id: cod, tipo: m[0], t: caixa ? arq : t, arq: arq, d: d, ano: String(d.getFullYear()), mes: d.getFullYear() + "-" + dois(d.getMonth() + 1), dias: n, p: p, j: j, fatos: caixa ? 0 : sorte(6), res: caixa ? "" : m[5], caixa: caixa, pasta: chegou.getFullYear() + "/" + dois(chegou.getMonth() + 1) + "/" + m[0] };
      o.busca = limpo([o.id, o.t, o.arq, tipo(o.tipo)[1]].concat(p.map(function (y) { return nomeDe(GENTE, y); }), j, j.map(function (y) { return nomeDe(PROJ, y); })).join(" "));
      l.push(o);
    });
    return l.reverse();
  })();
  function tipo(k) { return TIPOS.find(function (x) { return x[0] === k; }); }
  function nomeDe(l, k) { return (l.find(function (x) { return x[0] === k; }) || ["", k])[1]; }
  function todos() { var s = Proto.estado; return s.sessao && s.sessao.pessoa_id === "primeira-vez" || !(s.dn_docs || []).length ? [] : TODOS; }
  function achar(id) { return TODOS.find(function (o) { return o.id === id; }); }

  // ---------- lugares ----------
  // Um lugar é uma pasta que não existe no disco: diz se o documento está nele. O mesmo documento está em vários.
  function grupo(k) { return k.split("-")[0]; }
  function valor(k) { return k.slice(k.indexOf("-") + 1); }
  function valido(k) {
    var g = grupo(k), v = valor(k);
    return g === "data" ? /^(\d{2}|\d{4}(-(0[1-9]|1[0-2]))?)$/.test(v) : g === "tipo" ? !!tipo(v) : g === "proj" ? PROJ.some(function (x) { return x[0] === v; }) : g === "pessoa" ? GENTE.some(function (x) { return x[0] === v; }) : false;
  }
  function esta(o, k) {
    var v = valor(k);
    switch (grupo(k)) {
      case "data": return v.length === 2 ? o.dias <= +v : v.length === 4 ? o.ano === v : o.mes === v;
      case "tipo": return o.tipo === v;
      case "proj": return v === "sem" ? !o.j.length : o.j.indexOf(v) >= 0;
      case "pessoa": return v === "sem" ? !o.p.length : o.p.indexOf(v) >= 0;
    }
    return true;
  }
  function maiusc(s) { return s.charAt(0).toUpperCase() + s.slice(1); }
  function nome(k) {
    var v = valor(k);
    switch (grupo(k)) {
      case "data": return v.length === 2 ? "Últimos " + v + " dias" : v.length === 4 ? v : maiusc(MESES[+v.slice(5) - 1]) + " de " + v.slice(0, 4);
      case "tipo": return tipo(v)[2];
      case "proj": return nomeDe(PROJ, v);
      case "pessoa": return nomeDe(GENTE, v);
    }
    return "Todos os originais";
  }
  var RAIZES = [["data", "Por data"], ["tipo", "Por tipo"], ["proj", "Por projeto"], ["pessoa", "Por pessoa"]];
  function anos(l) { return unicos(l.map(function (o) { return o.ano; })); }
  function meses(l, ano) { return unicos(l.filter(function (o) { return o.ano === ano; }).map(function (o) { return o.mes; })); }
  function unicos(l) { return l.filter(function (x, i) { return l.indexOf(x) === i; }); }
  function filhos(raiz, l) { return (raiz === "data" ? anos(l) : { tipo: TIPOS, proj: PROJ, pessoa: GENTE }[raiz].map(function (x) { return x[0]; })).map(function (v) { return raiz + "-" + v; }).filter(function (k) { return conta(l, k); }); }
  function conta(l, k) { var n = 0; l.forEach(function (o) { if (esta(o, k)) n++; }); return n; }
  function palavras(q) { return limpo(q).split(/\s+/).filter(Boolean); }
  function procura(l, q) { var ps = palavras(q); return ps.length ? l.filter(function (o) { return ps.every(function (p) { return o.busca.indexOf(p) >= 0; }); }) : l; }

  // ---------- o que está na tela ----------
  var Q = "", LIM = PAGINA, ULTIMO = null, PAINEL = null, FECHADAS = {}, POR = "proj";
  function lerRota(params) {
    var bruto = (params || Proto.rota().params)[0] || "", ps = bruto ? bruto.split(",") : [];
    if (bruto !== ULTIMO) { LIM = PAGINA; ULTIMO = bruto; var q = ps.find(function (k) { return k.indexOf("q-") === 0; }); if (q) Q = q.slice(2); }
    var ks = ps.filter(valido), doc = ps.find(function (k) { return k.indexOf("doc-") === 0; }), raiz = ps.find(function (k) { return k.indexOf("raiz-") === 0; });
    return { ks: ks, k: ks[0] || null, doc: doc && achar(doc.slice(4)), todos: ps.indexOf("todos") >= 0, vazia: !bruto, raiz: raiz ? raiz.slice(5) : null };
  }
  function rota(ks) { return "#/" + TELA + (ks && ks.length ? "/" + ks.join(",") : ""); }
  function num(n) { return String(n).replace(/\B(?=(\d{3})+$)/g, "."); }
  function plural(n) { return n === 1 ? "1 documento" : num(n) + " documentos"; }
  function data(o) { return DIAS[o.d.getDay()] + " " + dois(o.d.getDate()) + "/" + dois(o.d.getMonth() + 1) + (o.ano === String(HOJE.getFullYear()) ? "" : "/" + o.ano); }

  // ---------- peças ----------
  var ESTILO = "<style>.dn-item{display:flex;width:100%;align-items:center;gap:.5rem;border-radius:var(--radius-field);padding:.25rem .5rem;text-align:left;cursor:pointer}.dn-item[aria-current]{background:var(--color-neutral);color:var(--color-neutral-content);font-weight:600}" +
    ".dn-linha:focus-within{background:var(--color-base-200)}.dn-linha a:focus-visible{outline-offset:1px}@media (hover:hover){.dn-item:hover,.dn-linha:hover{background:var(--color-base-200)}.dn-item[aria-current]:hover{background:var(--color-neutral)}.dn-cartao:hover{border-color:color-mix(in oklab,var(--color-base-content) 50%,transparent)}}" +
    "@media (min-width:900px){.dn-arvore{position:sticky;top:1rem;max-height:calc(100dvh - 7rem);overflow-y:auto}.dn-colunas{height:calc(100dvh - 20rem);min-height:24rem}.dn-colunas>*{overflow-y:auto}}</style>";
  var CORES = { meetings: "badge-soft badge-info", artifacts: "badge-soft badge-info", documents: "badge-neutral", slack: "badge-neutral" };
  function chip(k) { return '<span class="badge badge-sm text-xs whitespace-nowrap ' + (CORES[k] || "badge-neutral") + '">' + e(tipo(k)[1]) + "</span>"; }
  function cod(x) { return '<span class="inline-flex items-center rounded-selector bg-neutral px-1.5 font-mono text-xs font-semibold text-neutral-content whitespace-nowrap">' + e(x) + "</span>"; }
  function noDisco(o, k) { return '<button type="button" class="btn btn-ghost btn-xs text-xs" onclick="DN.pasta(\'' + o.id + "')\"" + (k ? APP.tecla(k) + ' title="Mostrar na pasta (' + k + ')"' : "") + ">Mostrar na pasta</button>"; }
  function campo(rotulo, dica) {
    return '<label class="input input-sm flex w-full items-center gap-2 text-sm">' + I("busca", "size-4 text-muted") + '<input type="search" class="grow" id="dn-q" data-foco="q" value="' + e(Q) + '" placeholder="' + e(dica) + '" aria-label="' + e(rotulo) + '" title="' + e(rotulo) + ' (/)" autocomplete="off" maxlength="200" aria-keyshortcuts="/" oninput="DN.procurar(this)"></label>';
  }
  function linhas(l, vazio, semData) {
    if (!l.length) return vazio;
    var mes = "";
    return '<ul class="rounded-box border border-base-300 bg-base-100" data-lista>' + l.slice(0, LIM).map(function (o) {
      var cab = !semData && o.mes !== mes ? '<li class="border-b border-base-300 bg-base-200 px-3 py-1 first:rounded-t-box text-xs uppercase tracking-wider text-muted">' + e(nome("data-" + o.mes)) + "</li>" : ""; mes = o.mes;
      var ligado = o.p.map(function (p) { return nomeDe(GENTE, p); }).join(", ");
      return cab + '<li class="dn-linha flex flex-wrap items-center gap-x-3 gap-y-1 border-b border-line-soft px-3 py-2 last:border-b-0" data-doc="' + o.id + '"><span class="w-24 flex-none max-[899.98px]:w-full">' + chip(o.tipo) + '</span><span class="flex min-w-0 flex-1 basis-56 flex-col gap-0.5"><span class="flex flex-wrap items-center gap-2">' + cod(o.id) + '<a class="link link-hover min-w-0 text-sm font-medium wrap-anywhere" href="' + rota(["doc-" + o.id]) + '" data-linha data-foco="d-' + o.id + '" onclick="DN.abrir(event,\'' + o.id + "')\">" + e(o.t) + "</a>" + (o.caixa ? '<span class="badge badge-ghost badge-sm text-xs">na caixa de entrada</span>' : "") + "</span>" +
        '<span class="flex flex-wrap items-center gap-1 text-xs text-muted">' + (ligado ? e(ligado) : "ninguém ligado ainda") + o.j.map(function (j) { return " " + cod(j); }).join("") + '</span></span><span class="text-sm whitespace-nowrap">' + e(data(o)) + "</span>" + noDisco(o) + "</li>";
    }).join("") + "</ul>" + (l.length > LIM ? '<div class="mt-3 flex flex-wrap items-center gap-3"><button type="button" class="btn btn-plano btn-sm text-sm" data-foco="mais" onclick="DN.mais()"' + APP.tecla("m") + ' title="Mostrar mais (m)">Mostrar mais ' + Math.min(PAGINA, l.length - LIM) + '</button><span class="text-xs text-muted">Mostrando ' + LIM + " de " + num(l.length) + ", os mais novos primeiro.</span></div>" : "");
  }
  function nada(frase, limpar) { return '<section class="card card-border border-base-300 bg-base-100" data-vazio><div class="card-body items-start gap-2"><p>' + frase + "</p>" + (limpar || "") + "</div></section>"; }
  function limpar(txt, para) { return '<button type="button" class="btn btn-plano btn-sm text-sm" data-foco="limpar" onclick="DN.limpar(' + (para ? "'" + para + "'" : "") + ')"' + APP.tecla("l") + ' title="' + e(txt) + ' (l)">' + e(txt) + "</button>"; }
  // A ficha: onde o documento aparece, e que é um arquivo só.
  function ficha(o, k) {
    var ls = ["data-" + o.mes, "tipo-" + o.tipo].concat((o.j.length ? o.j : ["sem"]).map(function (j) { return "proj-" + j; }), (o.p.length ? o.p : ["sem"]).map(function (p) { return "pessoa-" + p; }));
    return '<div class="flex flex-wrap items-center gap-2">' + chip(o.tipo) + cod(o.id) + '<span class="text-sm text-muted">' + e(data(o)) + '</span></div><h2 class="text-lg font-semibold wrap-anywhere">' + e(o.t) + "</h2>" +
      '<div class="rounded-box border border-base-300 bg-base-200 p-3 text-sm">' + (o.tipo === "images" ? '<div class="mb-2 flex h-28 items-center justify-center rounded-field border border-dashed border-base-content/30 text-xs text-muted">a imagem aparece aqui</div>' : "") + "<p>" + (o.res ? e(o.res) + ' <span class="text-muted">· ' + (!o.fatos ? "nenhum fato tirado daqui" : o.fatos === 1 ? "1 fato tirado daqui" : o.fatos + " fatos tirados daqui") + "</span>" : "O agente ainda não leu. Depois de lido, aparece aqui o resumo, com as pessoas e os projetos.") + "</p></div>" +
      '<div data-aparece><p class="text-sm font-semibold">Aparece em ' + ls.length + " lugares, e é um documento só</p><div class=\"mt-1 flex flex-wrap gap-1\">" + ls.map(function (x) { return '<button type="button" class="btn btn-plano btn-xs text-xs" onclick="DN.ir(\'' + x + "')\">" + e(nome(x)) + "</button>"; }).join("") + "</div></div>" +
      '<p class="text-xs wrap-anywhere text-muted">No computador há um arquivo só, na pasta do mês em que ele chegou: <span class="font-mono">' + e(o.pasta + "/" + o.arq) + "</span></p>" +
      '<div class="flex flex-wrap gap-2"><button type="button" class="btn btn-primary btn-sm text-sm" onclick="DN.leitor()"' + APP.tecla("o") + ' title="Abrir no leitor (o)">Abrir no leitor</button>' + noDisco(o, k).replace("btn-ghost btn-xs text-xs", "btn-plano btn-sm text-sm") + "</div>";
  }
  function umSo(t) { return '<p class="text-xs text-muted">' + (t || "Um documento aparece em cada lugar a que pertence e é um só: nada é copiado. Por isso as somas passam do total.") + "</p>"; }

  // ---------- A: pastas ao lado ----------
  function arvore(l, r) {
    function no(k, rot, n, nivel, extra) { return '<li><a class="dn-item text-sm" style="padding-left:' + (nivel * 0.9 + 0.5) + 'rem" href="' + rota([k]) + '" data-ir="' + rota([k]) + '" data-no data-foco="p-' + k + '"' + (r.k === k || (k === "todos" && !r.k) ? ' aria-current="true"' : "") + (extra || "") + '><span class="min-w-0 flex-1 truncate">' + e(rot) + '</span><span class="text-xs text-muted">' + num(n) + "</span></a>"; }
    return '<ul class="flex flex-col gap-0.5">' + no("todos", "Todos os originais", l.length, 0) + "</li>" + RAIZES.map(function (g) {
      var ab = !FECHADAS[g[0]];
      return '<li class="mt-2"><button type="button" class="dn-item text-xs font-semibold text-muted" data-no data-raiz="' + g[0] + '" data-foco="r-' + g[0] + '" aria-expanded="' + ab + '" onclick="DN.dobrar(\'' + g[0] + "')\">" + I(ab ? "baixo" : "chevron-right", "size-3.5") + '<span class="flex-1">' + e(g[1]) + "</span></button>" + (ab ? "<ul>" + filhos(g[0], l).map(function (k) {
        var dentro = g[0] === "data" && r.k && r.k.indexOf(k) === 0;
        return no(k, nome(k), conta(l, k), 1, g[0] === "data" ? ' aria-expanded="' + !!dentro + '"' : "") + (dentro ? "<ul>" + meses(l, valor(k)).map(function (m) { return no("data-" + m, maiusc(MESES[+m.slice(5) - 1]), conta(l, "data-" + m), 2) + "</li>"; }).join("") + "</ul>" : "") + "</li>";
      }).join("") + "</ul>" : "") + "</li>";
    }).join("") + "</ul>";
  }
  function caminho(k) {
    if (!k) return "Todos os originais";
    var g = RAIZES.find(function (x) { return x[0] === grupo(k); })[1], v = valor(k);
    return e(g) + " › " + (grupo(k) === "data" && v.length > 4 ? e(v.slice(0, 4)) + " › " + e(maiusc(MESES[+v.slice(5) - 1])) : e(nome(k)));
  }
  function listaDe(l, r, ondeVazio) {
    var base = r.k ? l.filter(function (o) { return esta(o, r.k); }) : l, vis = procura(base, Q), fora = palavras(Q).length && r.k && !vis.length ? procura(l, Q).length : 0;
    return '<div class="mb-2 flex min-h-8 flex-wrap items-center gap-2"><p class="text-sm" role="status"><b>' + plural(vis.length) + "</b>" + (Q.trim() ? " com “" + e(Q.trim()) + "”" : "") + "</p>" + (Q.trim() && vis.length ? limpar("Limpar a busca") : "") + "</div>" +
      linhas(vis, nada("Nada com “" + e(Q.trim()) + "” " + (r.k ? "em " + e(nome(r.k)) : "em nenhum documento") + "." + (fora ? " Em todos os originais há " + num(fora) + "." : " Tente uma palavra só, ou parte dela."), '<div class="flex flex-wrap gap-2">' + (fora ? '<button type="button" class="btn btn-primary btn-sm text-sm" data-ir="' + rota(["todos"]) + '">Procurar em todos</button>' : "") + limpar("Limpar a busca") + "</div>"), r.k && valor(r.k).length === 7 && grupo(r.k) === "data");
  }
  function a(l, r) {
    return '<div class="flex items-start gap-6"><nav class="dn-arvore w-full flex-none min-[900px]:w-56 ' + (r.vazia ? "" : "app-largo") + '" aria-label="Pastas" data-rola-arvore>' + arvore(l, r) + '<div class="mt-3 px-2">' + umSo() + '</div></nav><div class="min-w-0 flex-1 ' + (r.vazia ? "app-largo" : "") + '">' +
      '<a class="app-estreito btn btn-ghost btn-sm mb-2 -ml-3 w-fit text-sm" href="' + rota() + '" data-ir="' + rota() + '" data-foco="subir">' + I("chevron-left", "size-4") + 'Pastas</a><div class="mb-3 flex flex-wrap items-center gap-3"><h2 class="min-w-40 flex-1 text-base font-semibold">' + caminho(r.k) + '</h2><div class="w-full sm:w-72">' + campo("Procurar aqui dentro", r.k ? "Procurar em " + nome(r.k) : "Título, pessoa, arquivo ou código") + '</div></div><div data-parte="lista">' + listaDe(l, r) + "</div></div></div>";
  }

  // ---------- B: busca com filtros que somam ----------
  var GRUPOS = [["tipo", "Tipo", "t"], ["pessoa", "Pessoa", "e"], ["proj", "Projeto", "p"], ["data", "Período", "i"]];
  function passa(o, ks, menos) { return GRUPOS.every(function (g) { if (g[0] === menos) return true; var x = ks.filter(function (k) { return grupo(k) === g[0]; }); return !x.length || x.some(function (k) { return esta(o, k); }); }); }
  function comTroca(ks, k) { return ks.indexOf(k) >= 0 ? ks.filter(function (x) { return x !== k; }) : grupo(k) === "data" ? ks.filter(function (x) { return grupo(x) !== "data"; }).concat(k) : ks.concat(k); }
  function filtros(l, r) {
    var achados = procura(l, Q);
    var botoes = GRUPOS.map(function (g) { var n = r.ks.filter(function (k) { return grupo(k) === g[0]; }).length; return '<button type="button" class="btn btn-sm text-sm ' + (PAINEL === g[0] ? "btn-plano btn-active" : "btn-plano") + '" data-foco="g-' + g[0] + '" aria-expanded="' + (PAINEL === g[0]) + '"' + APP.tecla(g[2]) + ' title="' + g[1] + " (" + g[2] + ')" onclick="DN.painel(\'' + g[0] + "')\">" + '<span class="flex-1">' + g[1] + "</span>" + (n ? '<span class="badge badge-primary badge-sm text-xs">' + n + "</span>" : "") + I("baixo", "size-3.5") + "</button>"; }).join("");
    var op = "";
    if (PAINEL) {
      var base = achados.filter(function (o) { return passa(o, r.ks, PAINEL); }), ano = r.ks.find(function (k) { return grupo(k) === "data" && valor(k).length >= 4; }), ks = PAINEL === "data" ? ["data-30", "data-90"].concat(filhos("data", l), ano ? meses(l, valor(ano).slice(0, 4)).map(function (m) { return "data-" + m; }) : []) : filhos(PAINEL, l);
      op = '<div class="mt-2 flex flex-wrap gap-1 rounded-box border border-base-300 bg-base-100 p-3" role="group" aria-label="' + e(nomeDe(GRUPOS, PAINEL)) + '">' + ks.map(function (k) {
        var on = r.ks.indexOf(k) >= 0, n = conta(base, k); return '<button type="button" class="btn btn-sm text-sm ' + (on ? "btn-primary" : "btn-plano") + '" aria-pressed="' + on + '" data-foco="o-' + k + '" data-ir="' + rota(comTroca(r.ks, k)) + '"' + (!n && !on ? " disabled" : "") + ">" + (on ? I("check", "size-3.5") : "") + e(nome(k)) + ' <span class="text-xs font-normal">' + num(n) + "</span></button>";
      }).join("") + '<p class="w-full pt-1 text-xs text-muted">' + (PAINEL === "data" ? "Um período por vez. Escolha um ano para ver os meses." : "Dois daqui mostram o que está em qualquer um. O número já conta os outros filtros.") + "</p></div>";
    }
    return '<div class="grid grid-cols-2 gap-2 sm:flex sm:flex-wrap">' + botoes + "</div>" + op;
  }
  function resultadoB(l, r) {
    var vis = procura(l, Q).filter(function (o) { return passa(o, r.ks); }), algo = r.ks.length || Q.trim();
    var frase = GRUPOS.map(function (g) { return r.ks.filter(function (k) { return grupo(k) === g[0]; }).map(function (k) { return '<button type="button" class="btn btn-plano btn-xs text-xs" data-foco="f-' + k + '" data-ir="' + rota(comTroca(r.ks, k)) + '" aria-label="Tirar ' + e(nome(k)) + '">' + e(nome(k)) + I("x-mark", "size-3") + "</button>"; }).join('<span class="text-sm">ou</span>'); }).filter(Boolean).join('<b class="text-sm">e</b>');
    return '<div class="mt-3 mb-2 flex min-h-8 flex-wrap items-center gap-2"><p class="text-sm" role="status"><b>' + plural(vis.length) + "</b>" + (Q.trim() ? " com “" + e(Q.trim()) + "”" : "") + (frase ? ":" : "") + "</p>" + frase + (algo ? '<span class="ml-auto">' + limpar(r.ks.length && Q.trim() ? "Limpar tudo" : r.ks.length ? "Limpar filtros" : "Limpar a busca", "tudo") + "</span>" : "") + "</div>" +
      linhas(vis, nada("Nenhum documento" + (Q.trim() ? " com “" + e(Q.trim()) + "”" : "") + (r.ks.length ? " está em todos esses filtros. Tire um deles" + (Q.trim() ? ", ou uma palavra." : ".") : ". Tente uma palavra só, ou parte dela.")));
  }
  function b(l, r) { return campo("Procurar em todos os documentos", "Procure por título, pessoa, projeto, arquivo ou código") + '<div class="mt-3" data-parte="filtros">' + filtros(l, r) + '</div><div data-parte="lista">' + resultadoB(l, r) + '</div><div class="mt-3">' + umSo("Um documento com duas pessoas ou dois projetos conta nos dois filtros e aparece uma vez só na lista.") + "</div>"; }

  // ---------- C: colunas, como no Finder ----------
  // A rota é o caminho: raiz-tipo › tipo-meetings › data-2026 › doc-SRC-0001. Em "Por data": raiz-data › data-2026 › data-2026-12 › doc.
  function c3(l, r) {
    var raiz = r.k ? grupo(r.k) : r.raiz || (r.doc ? "data" : null), cs = [], um = r.ks[0], dt = raiz === "data", dois_ = dt ? (um && valor(um).length > 4 ? um : null) : r.ks[1] || null;
    if (dt && um && valor(um).length === 2) um = null;
    if (r.doc && !um) { um = "data-" + r.doc.ano; dois_ = "data-" + r.doc.mes; }
    if (dt && dois_) um = "data-" + valor(dois_).slice(0, 4);
    function linha(t, n, on, ks, foco, seta) { return '<a class="dn-item text-sm" href="' + rota(ks) + '" data-ir="' + rota(ks) + '" data-no data-foco="c-' + foco + '"' + (on ? ' aria-current="true"' : "") + '><span class="min-w-0 flex-1 truncate">' + e(t) + "</span>" + (n == null ? "" : '<span class="text-xs text-muted">' + num(n) + "</span>") + (seta ? I("chevron-right", "size-3.5 text-muted") : "") + "</a>"; }
    cs.push(["Começar por", RAIZES.map(function (g) { return linha(g[1], null, raiz === g[0], ["raiz-" + g[0]], "raiz-" + g[0], true); }).join(""), "w-36"]);
    var base = l, sufixo = um && !dt ? [um] : [];
    if (raiz) cs.push([RAIZES.find(function (g) { return g[0] === raiz; })[1], filhos(raiz, l).map(function (k) { return linha(nome(k), conta(l, k), um === k, [k], k, true); }).join(""), "w-52"]);
    if (raiz && um) {
      base = l.filter(function (o) { return esta(o, um); });
      cs.push([nome(um), (dt ? meses(l, valor(um)).map(function (m) { return "data-" + m; }) : filhos("data", base)).map(function (k) { return linha(dt ? maiusc(MESES[+valor(k).slice(5) - 1]) : nome(k), conta(base, k), dois_ === k, sufixo.concat(k), "s-" + k, true); }).join(""), "w-40"]);
    }
    if (raiz && um && dois_) {
      base = base.filter(function (o) { return esta(o, dois_); });
      cs.push([(dt ? nome(dois_) : nome(um) + " · " + nome(dois_)) + " · " + base.length, base.slice(0, LIM).map(function (o) { return '<a class="dn-item text-sm" href="' + rota(sufixo.concat(dois_, "doc-" + o.id)) + '" data-ir="' + rota(sufixo.concat(dois_, "doc-" + o.id)) + '" data-no data-foco="c-' + o.id + '"' + (r.doc === o ? ' aria-current="true"' : "") + '><span class="flex min-w-0 flex-1 flex-col"><span class="truncate">' + e(o.t) + '</span><span class="text-xs font-normal text-muted">' + e(data(o)) + " · " + e(tipo(o.tipo)[1]) + "</span></span></a>"; }).join("") + (base.length > LIM ? '<button type="button" class="btn btn-plano btn-sm m-2 text-sm" data-foco="mais" onclick="DN.mais()"' + APP.tecla("m") + ">Mostrar mais</button>" : ""), "w-64"]);
    }
    if (r.doc && base.indexOf(r.doc) < 0) r.doc = null;
    var ultima = r.doc ? -1 : cs.length - 1, sobe = r.doc ? sufixo.concat(dois_) : dois_ ? [um] : um ? ["raiz-" + raiz] : null;
    return '<p class="mb-3 text-sm text-muted"><span class="app-largo">Clique para entrar. Com o teclado: ↑ ↓ andam, → entra, ← volta.</span><span class="app-estreito">Toque para entrar.</span></p>' + (sobe || raiz ? '<a class="app-estreito btn btn-ghost btn-sm mb-2 -ml-3 w-fit text-sm" href="' + rota(sobe) + '" data-ir="' + rota(sobe) + '" data-foco="subir">' + I("chevron-left", "size-4") + e(r.doc ? (dt ? nome(dois_) : nome(um) + " · " + nome(dois_)) : dois_ ? nome(um) : um ? cs[1][0] : "Começar por") + "</a>" : "") +
      '<div class="dn-colunas flex overflow-x-auto rounded-box border border-base-300 bg-base-100" data-colunas>' + cs.map(function (x, i) { return '<section class="flex-none border-r border-base-300 p-2 max-[899.98px]:w-full max-[899.98px]:border-r-0 min-[900px]:' + x[2] + (i === ultima ? "" : " app-largo") + '" data-coluna aria-label="' + e(x[0]) + '"><h2 class="truncate px-2 pb-1 text-xs font-semibold text-muted">' + e(x[0]) + "</h2>" + x[1] + "</section>"; }).join("") +
      '<section class="min-w-64 flex-1 p-4 ' + (r.doc ? "" : "app-largo") + '" aria-label="Prévia">' + (r.doc ? '<div class="flex flex-col gap-3">' + ficha(r.doc, "p") + "</div>" : '<p class="text-sm text-muted">Escolha um documento para ver a prévia dele aqui.</p>') + '</section></div><div class="mt-3">' + umSo() + "</div>";
  }

  // ---------- D: projeto ou pessoa primeiro ----------
  function d(l, r) {
    var k = r.k && (grupo(r.k) === "proj" || grupo(r.k) === "pessoa") ? r.k : null, por = k ? grupo(k) : POR;
    if (k) {
      var base = l.filter(function (o) { return esta(o, k); }), t = r.ks.find(function (x) { return grupo(x) === "tipo"; }), ts = filhos("tipo", base);
      var outros = base.filter(function (o) { return (por === "proj" ? o.j : o.p).length > 1; }).length;
      return '<a class="btn btn-ghost btn-sm mb-1 -ml-3 text-sm" href="' + rota() + '" data-ir="' + rota() + '" data-foco="subir"' + APP.tecla("Escape") + ">" + I("chevron-left", "size-4") + (por === "proj" ? "Todos os projetos" : "Todas as pessoas") + '</a><div class="mb-1 flex flex-wrap items-center gap-3"><h2 class="flex min-w-40 flex-1 flex-wrap items-center gap-2 text-lg font-semibold">' + (por === "proj" && valor(k) !== "sem" ? cod(valor(k)) : "") + e(nome(k)) + '</h2><div class="w-full sm:w-72">' + campo("Procurar aqui dentro", "Procurar em " + nome(k)) + "</div></div>" +
        (outros ? '<p class="mb-3 text-xs text-muted">' + (outros === 1 ? "1 destes também está" : num(outros) + " destes também estão") + (por === "proj" ? " em outro projeto" : " com outra pessoa") + ": cada um é um documento só, visto dos dois lados.</p>" : '<div class="mb-3"></div>') +
        '<div class="mb-2 flex flex-wrap gap-1" role="group" aria-label="Filtrar por tipo">' + [["", "Todos", base.length]].concat(ts.map(function (x) { return [x, nome(x), conta(base, x)]; })).map(function (x) { var on = (t || "") === x[0]; return '<button type="button" class="btn btn-xs text-xs ' + (on ? "btn-plano btn-active" : "btn-ghost") + '" aria-pressed="' + on + '" data-foco="t-' + x[0] + '" data-ir="' + rota(x[0] ? [k, x[0]] : [k]) + '">' + e(x[1]) + ' <span class="font-normal">' + num(x[2]) + "</span></button>"; }).join("") + '</div><div data-parte="lista">' + listaDe(t ? l.filter(function (o) { return esta(o, t); }) : l, { k: k }) + "</div>";
    }
    var ks = filhos(por, l);
    return '<div class="mb-3 flex flex-wrap items-center gap-3"><div class="join" role="group" aria-label="Ver por">' + [["proj", "Projetos", "p"], ["pessoa", "Pessoas", "e"]].map(function (g) { return '<button type="button" class="btn join-item btn-sm btn-plano text-sm' + (por === g[0] ? " btn-active" : "") + '" aria-pressed="' + (por === g[0]) + '" data-foco="por-' + g[0] + '" onclick="DN.por(\'' + g[0] + "')\"" + APP.tecla(g[2]) + ' title="' + g[1] + " (" + g[2] + ')">' + g[1] + "</button>"; }).join("") + '</div><div class="w-full sm:w-80">' + campo("Procurar em todos os documentos", "Procurar em todos") + '</div></div><div data-parte="cartoes">' + cartoes(l, ks, por) + "</div>";
  }
  function cartoes(l, ks, por) {
    if (Q.trim()) return listaDe(l, { k: null });
    return '<ul class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">' + ks.map(function (k) {
      var x = l.filter(function (o) { return esta(o, k); }), sem = valor(k) === "sem", ts = filhos("tipo", x).sort(function (m, n) { return conta(x, n) - conta(x, m); }).slice(0, 3);
      return '<li><a class="dn-cartao card flex h-full flex-col gap-2 border bg-base-100 p-4 ' + (sem ? "border-dashed border-base-content/30" : "border-base-300") + '" href="' + rota([k]) + '" data-ir="' + rota([k]) + '" data-linha data-foco="k-' + k + '"><span class="flex flex-wrap items-center gap-2 font-semibold">' + (por === "proj" && !sem ? cod(valor(k)) : "") + e(nome(k)) + '</span><span class="text-2xl font-bold">' + num(x.length) + ' <span class="text-xs font-normal text-muted">' + (x.length === 1 ? "documento" : "documentos") + '</span></span><span class="text-xs text-muted">' + ts.map(function (t) { return e(nome(t)) + " " + conta(x, t); }).join(" · ") + '</span><span class="mt-auto border-t border-line-soft pt-2 text-xs"><span class="text-muted">O mais novo, ' + e(data(x[0])) + ":</span> " + e(x[0].t) + "</span></a></li>";
    }).join("") + '</ul><div class="mt-3">' + umSo() + "</div>";
  }

  // ---------- a página ----------
  var CORPO = { a: a, b: b, c: c3, d: d };
  function pagina(alt) {
    return function (c) {
      var r = lerRota(c.params), l = todos(), nova = '<button type="button" class="btn btn-primary btn-sm text-sm" data-acao="app_so" aria-keyshortcuts="n" title="Nota rápida (n)">Nota rápida</button>';
      var abas = '<nav class="tabs tabs-border mb-4" aria-label="Caixa de entrada ou todos os originais"><a class="tab gap-2" href="' + rota() + '" data-acao="app_so">Caixa de entrada <span class="text-xs">6</span></a><a class="tab tab-active gap-2" aria-current="page" href="' + rota() + '" data-ir="' + rota() + '">Todos os originais <span class="text-xs">' + num(l.length) + "</span></a></nav>";
      var corpo = l.length ? ESTILO + abas + CORPO[alt](l, r) : '<section class="card card-border max-w-2xl border-base-300 bg-base-100"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Nenhum original ainda</h2><p>Os originais chegam quando você traz um arquivo ou uma pasta, quando o agente guarda uma leitura, ou quando você importa o Brain 2.</p></div></section>';
      return APP.pagina(c, { tela: TELA, alt: alt, fica: "documentos-" + (r.k || "") + (r.vazia ? "0" : "1"), topo: APP.barraDoCelular("Documentos"),
        lateral: APP.menuPrincipal("documentos", function (id) { return id === "documentos" ? "#/" + TELA : id === "configuracoes" ? "#/memoria-servidor" : "#/" + id; }),
        conteudo: APP.cabecalho("Documentos", l.length ? "6 na caixa de entrada · " + num(l.length) + " originais. Cada original tem um código SRC e abre no leitor." : "Nada na caixa de entrada.", nova) + corpo + '<dialog id="dn-doc" class="modal" data-teclas aria-label="Documento"><div class="modal-box flex max-w-xl flex-col gap-3"></div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>' });
    };
  }

  // ---------- o que os controles fazem ----------
  function versao() { return Proto.alternativaDe(Proto.telas[TELA], Proto.rota().query); }
  function emCena() { return Proto.rota().tela === TELA; }
  // A busca redesenha só o que está fora do campo: acento em digitação não se perde.
  function partes() {
    var l = todos(), r = lerRota(), alt = versao(), caixa = document.createElement("div"); caixa.innerHTML = CORPO[alt](l, r);
    document.querySelectorAll("#tela [data-parte]").forEach(function (x) { var y = caixa.querySelector('[data-parte="' + x.dataset.parte + '"]'); if (y) x.innerHTML = y.innerHTML; });
  }
  function fechar() { var x = document.getElementById("dn-doc"); if (x && x.open) x.close(); }
  window.DN = {
    procurar: function (campo) { Q = campo.value; LIM = PAGINA; partes(); },
    limpar: function (tudo) { Q = ""; LIM = PAGINA; if (tudo && lerRota().ks.length) Proto.ir(rota()); else Proto.render(); var x = document.getElementById("dn-q"); if (x) x.focus({ preventScroll: true }); },
    mais: function () { LIM += PAGINA; Proto.render(); },
    painel: function (g) { PAINEL = PAINEL === g ? null : g; Proto.render(); },
    dobrar: function (g) { FECHADAS[g] = !FECHADAS[g]; Proto.render(); },
    por: function (g) { POR = g; Proto.render(); },
    abrir: function (ev, id) { ev.preventDefault(); ev.stopPropagation(); var x = document.getElementById("dn-doc"); x.querySelector(".modal-box").innerHTML = ficha(achar(id), "p") + '<form method="dialog" class="flex justify-end"><button class="btn btn-ghost btn-sm text-sm">Fechar</button></form>'; x.showModal(); },
    ir: function (k) { fechar(); Q = ""; if (versao() === "d" && /^(data|tipo)/.test(k)) { Proto.aviso("Nesta versão não há pasta por data nem por tipo"); return; } Proto.ir(rota([k])); },
    pasta: function (id) { var o = achar(id); Proto.aviso("No app, abre a pasta " + o.pasta + " com o arquivo marcado"); },
    leitor: function () { Proto.aviso("No app, abre o leitor, com o original e o resumo"); }
  };

  // As setas e o j/k. No protótipo ← e → trocam de versão; dentro da árvore (A) e das colunas (C) elas são da lista, como no app.
  window.addEventListener("keydown", function (ev) {
    if (!emCena() || ev.metaKey || ev.ctrlKey || ev.altKey || ev.isComposing || document.querySelector("dialog[open]")) return;
    var t = ev.target, seta = { ArrowDown: 1, j: 1, ArrowUp: -1, k: -1 }[ev.key], no = t.closest && t.closest("[data-no]");
    function vai(x) { if (!x) return; ev.preventDefault(); ev.stopImmediatePropagation(); x.focus(); x.scrollIntoView({ block: "nearest", inline: "nearest" }); }
    if (/^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName || "")) { if (ev.key === "ArrowDown") vai(document.querySelector("#tela [data-linha]")); return; }
    if (no) {
      var col = no.closest("[data-coluna]"), l = Array.prototype.slice.call((col || no.closest("nav")).querySelectorAll("[data-no]")), i = l.indexOf(no);
      if (seta) return vai(l[i + seta] || no);
      if (ev.key !== "ArrowRight" && ev.key !== "ArrowLeft") return;
      ev.preventDefault(); ev.stopImmediatePropagation();
      if (col) {
        if (ev.key === "ArrowLeft") { var antes = col.previousElementSibling; if (antes) vai(antes.querySelector("[aria-current]") || antes.querySelector("[data-no]")); return; }
        if (!no.hasAttribute("aria-current")) no.click();
        setTimeout(function () { var eu = document.querySelector('[data-foco="' + no.dataset.foco + '"]'), dep = eu && eu.closest("[data-coluna]").nextElementSibling, x = dep && dep.matches("[data-coluna]") && dep.querySelector("[data-no]"); if (x) x.focus(); }, 60);
      } else if (no.hasAttribute("aria-expanded") && (no.getAttribute("aria-expanded") === "true") !== (ev.key === "ArrowRight")) { if (no.dataset.raiz || ev.key === "ArrowRight") no.click(); }
      return;
    }
    if (seta) { var ls = Array.prototype.slice.call(document.querySelectorAll("#tela [data-linha]")), li = t.closest && t.closest("[data-doc]"), at = ls.indexOf(li ? li.querySelector("[data-linha]") : t); if (!ls.length) { ls = Array.prototype.slice.call(document.querySelectorAll("#tela [data-no]")); at = -1; } vai(ls[at < 0 ? 0 : at + seta] || ls[at]); }
  }, true);
  // As colunas mostram a última; o que está escolhido em cada uma fica à vista.
  var desenhar = Proto.render;
  Proto.render = function () {
    var velho = document.querySelector && document.querySelector("[data-rola-arvore]"), y = velho ? velho.scrollTop : 0;
    desenhar.apply(Proto, arguments); if (!emCena() || !document.querySelector) return;
    var arv = document.querySelector("[data-rola-arvore]"); if (arv) arv.scrollTop = y;
    document.querySelectorAll("[data-coluna]").forEach(function (col) { var x = col.querySelector("[aria-current]"); if (x && (x.offsetTop - col.offsetTop > col.clientHeight - 40)) col.scrollTop = x.offsetTop - col.offsetTop - 80; });
    var cs = document.querySelector("[data-colunas]"); if (cs) cs.scrollLeft = cs.scrollWidth;
  };

  Proto.tela(TELA, {
    titulo: "Documentos · achar um documento",
    recomendada: "a",
    cenas: ["todos", "data-2026", "data-2026-12", "tipo-meetings", "proj-PROJ-1", "proj-sem", "pessoa-marina-demo", "pessoa-marina-demo,proj-PROJ-2,tipo-documents", "raiz-tipo", "data-2026,data-2026-12", "tipo-meetings,data-2026", "tipo-meetings,data-2026,doc-SRC-0619", "doc-SRC-0600", "q-forno de pizza"],
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Pastas ao lado", porque: "Melhor para: navegar como no Finder, sem saber o nome do que procura: por data, tipo, projeto ou pessoa, com uma busca dentro de cada pasta. Custa: a coluna de pastas toma um quinto da largura, e cruzar duas pastas (Marina-demo e notas fiscais) só pela busca.", render: pagina("a") },
      b: { nome: "Busca com filtros que somam", porque: "Melhor para: quem lembra de alguma coisa do documento: cruza pessoa, projeto, tipo e período numa frase só. Custa: é preciso ter o que procurar; para passear pelos documentos, há mais cliques e nenhuma pasta à vista.", render: pagina("b") },
      c: { nome: "Colunas com prévia", porque: "Melhor para: folhear muitos documentos vendo a prévia de cada um, só com as setas, como nas colunas do Finder. Custa: pede tela larga, os títulos ficam cortados, não tem busca, e no celular é uma coluna por vez.", render: pagina("c") },
      d: { nome: "Projeto ou pessoa primeiro", porque: "Melhor para: quem pensa por assunto: abre a reforma ou a Marina-demo e tudo está lá. Custa: o que não tem projeto nem pessoa cai num monte só, e não há como começar por uma data.", render: pagina("d") }
    }
  });
})();
