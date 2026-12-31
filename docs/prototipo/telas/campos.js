// A borda dos campos (prefixo cp; Q-149, WCAG 2.2 AA 1.4.11). Não é uma tela do app: é uma comparação, com os formulários
// do Brain em quatro jeitos. Rota: #/campos/<cena> (tarefa, filtros, config, estados).
// Trocar de versão não redesenha a página: o que foi digitado, o campo em foco e a rolagem ficam, e só a borda muda.
// O contraste escrito sob o nome é medido no navegador, no campo de verdade, nos dois temas (medir()).
// Campos: classes do daisyUI como em app/views/forms/_field.html.erb e _combobox.html.erb, com os ajustes de brain.css.
(function () {
  "use strict";
  var e = Proto.esc, TELA = "campos";
  var CENAS = [["tarefa", "Nova tarefa"], ["filtros", "Filtros"], ["config", "Configurações"], ["estados", "Estados"]];
  var VERSOES = {
    a: { nome: "Como é hoje", porque: "A borda fina e apagada de sempre. Quem enxerga pouco pode não achar um campo vazio." },
    b: { nome: "Borda mais forte", porque: "Só a borda dos campos e das caixas de marcar: escurece no tema claro e clareia no escuro. Cartões e linhas ficam iguais." },
    c: { nome: "Fundo cinza", porque: "O campo ganha um fundo, e a borda fica como é. Ajuda, mas não chega ao mínimo, e lembra um campo desligado." },
    d: { nome: "Forte só para quem pede", porque: "Igual à A, até a pessoa pedir mais contraste ao computador (no Mac: Ajustes, Acessibilidade, Tela, Aumentar contraste). Aí fica igual à B." }
  };
  // O estado da D: começa como o computador de quem olha está.
  var mais = !!(window.matchMedia && matchMedia("(prefers-contrast: more)").matches);

  // ---------- o que muda em cada versão ----------
  // --input-color é a variável da borda do daisyUI. Foco, recusa e desligado continuam com a cor deles.
  var FORTE = '.campos:is([data-campos="b"],[data-campos="d"][data-mais="1"]) ';
  var LINHA = ":is(.input,.select,.textarea,.file-input):not(.input-error,.textarea-error,.cp-foco,:focus,:focus-within,:disabled)";
  var CAIXA = ":is(.checkbox,.radio:not(:checked)):not(.checkbox-error,.radio-primary,:disabled)";
  var ESTILO = "<style>" +
    // Os ajustes de brain.css que o protótipo não carrega: o exemplo do campo vazio, o rótulo e o contorno das teclas.
    ".campos :is(input,textarea):enabled::placeholder{color:var(--b-muted);opacity:1}" +
    ".campos .label{color:var(--b-muted);white-space:normal}" +
    ".campos :is(a,button,summary,.btn,.checkbox,.radio,.toggle):focus-visible{outline:2px solid var(--color-primary);outline-offset:2px}" +
    ".campos .cp-foco{--input-color:var(--color-base-content);outline:2px solid var(--input-color);outline-offset:2px}" +
    FORTE + LINHA + "{--input-color:var(--b-field-edge)}" +
    FORTE + CAIXA + "{border-color:var(--b-field-edge)}" +
    FORTE + LINHA + ".cp-mouse{--input-color:var(--b-muted)}" +
    "@media (hover:hover){" + FORTE + LINHA + ":hover{--input-color:var(--b-muted)}" + FORTE + CAIXA + ":hover{border-color:var(--b-muted)}}" +
    '.campos[data-campos="c"] :is(.input,.select,.textarea,.file-input,.checkbox,.radio):not(:disabled){background-color:var(--color-neutral)}' +
    // As quatro descrições ocupam o mesmo lugar, para a página não andar quando a versão troca.
    ".campos .cp-pilha{display:grid}.campos .cp-pilha>*{grid-area:1/1;visibility:hidden}" +
    ["a", "b", "c", "d"].map(function (k) { return '.campos[data-campos="' + k + '"] .cp-pilha>[data-de="' + k + '"]'; }).join(",") + "{visibility:visible}" +
    "</style>";

  // ---------- peças ----------
  var serie = 0;
  function campo(rotulo, controle, o) {
    o = o || {}; var id = "cp-" + (++serie);
    return '<fieldset class="fieldset min-w-0' + (o.larga ? " sm:col-span-2" : "") + '"><label class="fieldset-legend" for="' + id + '">' + e(rotulo) + (o.obrigatorio ? ' <span class="text-error" aria-hidden="true">*</span>' : "") + "</label>" +
      controle.replace("@id", 'id="' + id + '"') + (o.previa ? '<p class="tf-previa min-h-5 text-xs text-muted" aria-live="polite"></p>' : "") + (o.dica ? '<p class="text-xs text-muted">' + e(o.dica) + "</p>" : "") + (o.erro ? '<p class="text-xs text-error" role="alert">' + e(o.erro) + "</p>" : "") + "</fieldset>";
  }
  function texto(attrs, classe) { return '<input @id class="input w-full ' + (classe || "") + '" autocomplete="off" ' + attrs + ">"; }
  function opcoes(l, atual) { return l.map(function (o) { return '<option value="' + e(o[0]) + '"' + (o[0] === atual ? " selected" : "") + ">" + e(o[1]) + "</option>"; }).join(""); }
  function escolha(l, atual, attrs) { return '<select @id class="select w-full" ' + (attrs || "") + ">" + opcoes(l, atual) + "</select>"; }
  function ficha(nome) { return '<span class="badge badge-soft max-w-full gap-1 py-3"><span class="min-w-0 truncate">' + e(nome) + '</span><button type="button" class="btn btn-ghost btn-xs btn-circle" aria-label="Tirar ' + e(nome) + '" onclick="CP.tirar(this)">✕</button></span>'; }
  // Registros escolhidos digitando: as fichas e a caixa numa borda só, e as opções embaixo.
  function busca(lista, exemplo, varios, escolhidos) {
    return '<div class="relative min-w-0" data-varios="' + (varios ? 1 : 0) + '" data-opcoes="' + e(JSON.stringify(lista)) + '" onfocusout="CP.sair(event,this)"><div class="input flex h-auto min-h-10 w-full flex-wrap items-center gap-1 py-1">' + (escolhidos || []).map(ficha).join("") +
      '<input @id class="min-w-24 flex-1" role="combobox" aria-expanded="false" autocomplete="off" placeholder="' + e(exemplo) + '" oninput="CP.buscar(this)" onfocus="CP.buscar(this)" onkeydown="CP.teclaBusca(event)"></div>' +
      '<ul role="listbox" class="menu absolute z-20 mt-1 max-h-60 w-full flex-nowrap overflow-y-auto rounded-box border border-base-300 bg-base-100 p-1 shadow-lg" hidden></ul></div>';
  }
  function cartao(titulo, corpo, sub) { return '<section class="card card-border bg-base-100"><div class="card-body gap-3"><h2 class="text-lg font-semibold">' + e(titulo) + "</h2>" + (sub ? '<p class="text-xs text-muted">' + e(sub) + "</p>" : "") + corpo + "</div></section>"; }
  function marca(tipo, rotulo, attrs, classe) { return '<label class="label cursor-pointer gap-2 text-sm"><input type="' + (tipo === "radio" ? "radio" : "checkbox") + '" class="' + tipo + " " + tipo + "-sm shrink-0 " + (classe || "") + '" ' + (attrs || "") + "><span>" + e(rotulo) + "</span></label>"; }

  // ---------- as quatro cenas ----------
  function cenaTarefa(s) {
    var pessoas = (s.contatos || []).map(function (p) { return p.nome; });
    var projetos = (s.projetos || []).map(function (p) { return p.id + " · " + p.titulo; });
    var entregas = []; (s.projetos || []).forEach(function (p) { (p.entregaveis || []).forEach(function (d) { entregas.push(d.id + " · " + d.titulo); }); });
    var tarefas = (s.tarefas || []).filter(function (t) { return t.coluna !== "feita"; }).map(function (t) { return t.id + " · " + t.titulo; });
    return '<div class="bg-backdrop rounded-box p-2 sm:p-6"><div class="mx-auto max-w-2xl rounded-box bg-base-100 p-4 shadow-xl sm:p-6"><h2 class="mb-2 text-lg font-semibold">Nova tarefa</h2>' +
      '<form class="flex flex-col gap-3" onsubmit="return CP.criar(event)"><div class="grid gap-x-3 gap-y-2 p-1 sm:grid-cols-2">' +
      campo("Título", texto('required placeholder="O que precisa acontecer"'), { larga: true, obrigatorio: true }) +
      campo("Lista", escolha([["minhas", "Minhas · eu devo"], ["aguardando", "Aguardando · outra pessoa me deve"], ["observando", "Observando · só contexto"]], "minhas")) +
      campo("Dono", busca(pessoas, "Eu, ou o nome da pessoa"), { dica: "Em branco é você. Em Aguardando, quem te deve." }) +
      campo("Prazo", texto('name="prazo" placeholder="hoje · amanhã · sex · 20/10" oninput="CP.previa(this,\'prazo\')"'), { previa: true }) +
      campo("Esforço", texto('name="esforco" value="1h30" placeholder="90m · 2h · 1h30" oninput="CP.previa(this,\'esforco\')"'), { previa: true }) +
      campo("Projeto", busca(projetos, "Digite para buscar", false, projetos.slice(1, 2))) +
      campo("Prioridade", escolha([["normal", "normal"], ["alta", "alta"], ["baixa", "baixa"]], "normal")) +
      campo("Entregável", busca(entregas, "Digite para buscar")) +
      campo("Pessoas", busca(pessoas, "Digite um nome", true, pessoas.slice(0, 1))) +
      campo("Bloqueada por", busca(tarefas, "Código ou título de uma tarefa aberta", true)) +
      campo("Link", texto('placeholder="URL ou arquivo de origem (opcional)"')) +
      '</div><div class="flex justify-end gap-2 border-t border-base-300 pt-3"><button type="reset" class="btn btn-ghost btn-sm">Limpar</button><button class="btn btn-primary btn-sm">Criar tarefa</button></div></form></div></div>';
  }
  function cenaFiltros(s) {
    var LISTA = { minhas: "Minhas", aguardando: "Aguardando", observando: "Observando" };
    var linhas = (s.tarefas || []).map(function (t) {
      return '<tr data-texto="' + e((t.id + " " + t.titulo).toLowerCase()) + '" data-lista="' + e(t.lista) + '" data-projeto="' + e(t.projeto || "") + '" data-atrasada="' + (t.prazo != null && t.prazo < 0 && t.coluna !== "feita" ? 1 : 0) + '"><td class="whitespace-nowrap font-mono text-xs">' + e(t.id) + "</td><td>" + e(t.titulo) + '</td><td class="hidden sm:table-cell">' + e(LISTA[t.lista] || t.lista) + '</td><td class="whitespace-nowrap">' + e(B.data(t.prazo)) + "</td></tr>";
    }).join("");
    return '<h1 class="mb-3 text-xl font-bold">Tarefas</h1><div class="mb-4 flex flex-wrap items-center gap-2" data-filtros oninput="CP.filtrar(this)">' +
      '<input type="search" class="input input-sm w-full sm:w-64" aria-label="Procurar" placeholder="Procurar" data-f="texto">' +
      '<select class="select select-sm w-auto" aria-label="Lista" data-f="lista"><option value="">Todas as listas</option>' + opcoes([["minhas", "Minhas"], ["aguardando", "Aguardando"], ["observando", "Observando"]]) + "</select>" +
      '<select class="select select-sm w-auto max-w-full" aria-label="Projeto" data-f="projeto"><option value="">Todos os projetos</option>' + opcoes((s.projetos || []).map(function (p) { return [p.id, p.titulo]; })) + "</select>" +
      marca("checkbox", "Só as atrasadas", 'data-f="atrasada"') + "</div>" +
      '<section class="card card-border bg-base-100"><div class="card-body p-2">' + (linhas ? '<table class="table table-sm"><thead class="text-muted"><tr><th>Código</th><th>Tarefa</th><th class="hidden sm:table-cell">Lista</th><th>Prazo</th></tr></thead><tbody>' + linhas + "</tbody></table>" : "") +
      '<p class="p-3 text-sm text-muted" data-nada' + (linhas ? " hidden" : "") + ">Nenhuma tarefa aqui.</p></div></section>";
  }
  function cenaConfig() {
    var dias = ["segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo"].map(function (d) { return [d, d]; });
    return '<h1 class="mb-3 text-xl font-bold">Configurações</h1><div class="grid items-start gap-4 lg:grid-cols-2">' +
      cartao("Backup", '<form class="grid gap-x-3 gap-y-2 sm:grid-cols-3" onsubmit="return CP.salvarPasta(event)"><div class="sm:col-span-3">' +
        campo("Pasta", texto('name="pasta" value="/Volumes/Padaria-demo/Backup" aria-invalid="true" spellcheck="false"', "font-mono text-sm input-error"), { erro: "Não achei esta pasta. O disco está ligado?" }) + "</div>" +
        campo("Dia", escolha(dias, "domingo")) + campo("Hora", '<input @id type="time" class="input w-full" value="22:00" required>') + campo("Quantas guardar", escolha([["4", "4 cópias"], ["8", "8 cópias"], ["12", "12 cópias"]], "8")) +
        '<div class="sm:col-span-3"><button class="btn btn-sm">Salvar</button></div></form>') +
      cartao("Auto-sync", '<div class="flex flex-wrap gap-x-6 gap-y-3">' + marca("toggle", "Auto-sync ligado", "checked") + marca("toggle", "Recuperar a rodada perdida") + "</div>" +
        '<form class="flex flex-wrap items-end gap-2" onsubmit="return CP.nada(event)"><label class="flex flex-col gap-1 text-xs text-muted">Novo horário<input type="time" class="input input-sm w-28" value="08:00" required></label><button class="btn btn-sm">Adicionar</button></form>', "As chaves não mudam em nenhuma versão: a borda delas já passa do mínimo.") +
      cartao("Trazer arquivos", '<div class="flex flex-wrap gap-3" role="radiogroup" aria-label="Como trazer">' + marca("radio", "Copiar", 'name="cp-modo" checked') + marca("radio", "Mover", 'name="cp-modo"') + "</div>" +
        '<div><label class="label pb-1 text-xs" for="cp-caminhos">Arquivos ou pastas, um por linha</label><textarea id="cp-caminhos" rows="2" class="textarea textarea-sm w-full" placeholder="/Users/voce/Documentos/reuniao.pdf" spellcheck="false"></textarea></div>') +
      cartao("Desinstalar", '<div class="flex flex-col gap-2">' + marca("checkbox", "O serviço que mantém o Brain no ar", "checked") + marca("checkbox", "O ícone do app", "checked") + marca("checkbox", "As versões antigas guardadas") + marca("checkbox", "Apagar também meus dados", "", "checkbox-error") + "</div>") + "</div>";
  }
  function cenaEstados() {
    var L = [["", "Escolha um tipo"], ["reuniao", "Reunião"], ["documento", "Documento"]];
    return '<h1 class="mb-3 text-xl font-bold">Todos os estados</h1><div class="flex flex-col gap-4">' +
      cartao("O mesmo campo, em cada estado", '<div class="grid gap-x-4 gap-y-2 sm:grid-cols-2 lg:grid-cols-3">' +
        campo("Vazio", texto('placeholder="O que precisa acontecer"')) + campo("Preenchido", texto('value="Pedir três orçamentos de exaustão"')) +
        campo("Com o mouse em cima", texto('value="Pedir três orçamentos de exaustão"', "cp-mouse")) + campo("Escrevendo nele", texto('value="Pedir três orç"', "cp-foco")) +
        campo("Recusado", texto('value="dia 32" aria-invalid="true"', "input-error"), { erro: "Não entendi esta data." }) + campo("Desligado", texto('value="Forno & Farinha" disabled')) + "</div>", "“Com o mouse em cima” e “Escrevendo nele” ficam parados aqui para comparar. Os outros reagem de verdade.") +
      cartao("Cada tipo de campo", '<div class="grid gap-x-4 gap-y-2 sm:grid-cols-2 lg:grid-cols-3">' +
        campo("Lista", escolha(L, "")) + campo("Data", '<input @id type="date" class="input w-full">') + campo("Número", '<input @id type="number" min="0" class="input w-full" placeholder="0">') +
        campo("Texto longo", '<textarea @id rows="3" class="textarea w-full" placeholder="O que saiu disso (opcional)"></textarea>') + campo("Arquivo", '<input @id type="file" class="file-input w-full">') + campo("Lista desligada", escolha(L, "", "disabled")) + "</div>" +
        '<div class="flex flex-wrap gap-x-6 gap-y-2">' + marca("checkbox", "vazia") + marca("checkbox", "marcada", "checked") + marca("checkbox", "desligada", "disabled") + marca("radio", "uma", 'name="cp-r"') + marca("radio", "outra", 'name="cp-r" checked') + marca("radio", "desligada", 'name="cp-r2" disabled') + marca("toggle", "chave") + marca("toggle", "ligada", "checked") + "</div>") +
      '<div class="flex flex-wrap items-center gap-3"><span class="text-sm text-muted">Direto na página, sem cartão:</span><input class="input input-sm w-full sm:w-64" aria-label="Procurar" placeholder="Procurar">' + marca("checkbox", "vazia") + "</div></div>";
  }
  var DESENHO = { tarefa: cenaTarefa, filtros: cenaFiltros, config: cenaConfig, estados: cenaEstados };
  function cenaDe(params) { return DESENHO[params[0]] ? params[0] : "tarefa"; }

  // ---------- a barra da comparação ----------
  function grupo(rotulo, itens, chamada, classe) {
    return '<div class="join" role="group" aria-label="' + e(rotulo) + '">' + itens.map(function (x) { return '<button type="button" class="btn join-item ' + (classe || "btn-sm") + '" data-aperta="' + chamada + ":" + x[0] + '" onclick="CP.' + chamada + "('" + x[0] + "')\">" + x[1] + "</button>"; }).join("") + "</div>";
  }
  function barra(solo) {
    var letras = Object.keys(VERSOES).map(function (k) { return [k, k.toUpperCase() + '<span class="hidden xl:inline font-normal">' + e(VERSOES[k].nome) + "</span>"]; });
    return '<div class="sticky top-0 z-30 -mx-4 mb-3 border-b border-base-300 bg-base-200 px-4 py-2 lg:-mx-6 lg:px-6" onmousedown="event.preventDefault()"><div class="flex flex-wrap items-center gap-2">' +
      (solo ? "" : grupo("Versão", letras, "versao")) + '<span class="flex-1"></span>' + grupo("Tema", [["claro", "Claro"], ["escuro", "Escuro"]], "tema") + "</div>" +
      '<div class="cp-pilha mt-2">' + Object.keys(VERSOES).map(function (k) {
        return '<div data-de="' + k + '"><div class="flex min-h-6 flex-wrap items-center gap-x-3"><p class="text-sm font-semibold">' + k.toUpperCase() + " · " + e(VERSOES[k].nome) + "</p>" +
          (k === "d" ? grupo("Quem usa pediu mais contraste ao computador?", [["0", "não pediu"], ["1", "pediu"]], "pedir", "btn-xs") : "") + '</div><p class="text-xs text-muted" data-medida="' + k + '">medindo o contraste…</p></div>';
      }).join("") + "</div></div>";
  }
  function pagina(alt) {
    return function (c) {
      var cena = cenaDe(c.params); serie = 0;
      return B.moldura(c, "", '<div id="campos-raiz" class="campos" data-campos="' + alt + '" data-mais="' + (mais ? 1 : 0) + '" data-cena="' + cena + '">' + ESTILO + barra(c.query.solo) +
        '<div class="cp-pilha mb-3 text-sm">' + Object.keys(VERSOES).map(function (k) { return '<p data-de="' + k + '">' + e(VERSOES[k].porque) + "</p>"; }).join("") + "</div>" +
        '<div role="tablist" class="tabs tabs-border mb-4">' + CENAS.map(function (x) { return '<a role="tab" class="tab px-2 sm:px-3' + (x[0] === cena ? " tab-active" : "") + '" data-ir="#/campos/' + x[0] + '" href="#/campos/' + x[0] + '">' + e(x[1]) + "</a>"; }).join("") + "</div>" +
        "<div>" + DESENHO[cena](c.estado) + "</div></div>");
    };
  }

  // ---------- o contraste, medido no campo de verdade ----------
  function pixel(cores) {
    var t = document.createElement("canvas"); t.width = t.height = 1; var x = t.getContext("2d", { willReadFrequently: true });
    cores.forEach(function (c) { x.fillStyle = c; x.fillRect(0, 0, 1, 1); });
    return x.getImageData(0, 0, 1, 1).data;
  }
  function luz(p) { var v = [p[0], p[1], p[2]].map(function (n) { n /= 255; return n <= 0.04045 ? n / 12.92 : Math.pow((n + 0.055) / 1.055, 2.4); }); return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; }
  function razao(p, q) { var a = luz(p), b = luz(q); return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05); }
  function num(n) { return (Math.floor(n * 100) / 100).toFixed(2).replace(".", ","); }
  // A borda e o fundo de um campo parado, contra o cartão e contra a página.
  function medirUm(tema, alt, pedido) {
    var d = document.createElement("div"); d.className = "campos"; d.dataset.theme = tema; d.dataset.campos = alt; d.dataset.mais = pedido ? "1" : "0";
    d.style.cssText = "position:absolute;left:-999px;top:0;pointer-events:none"; d.innerHTML = '<input class="input" tabindex="-1" style="transition:none"><i class="bg-base-100"></i><i class="bg-base-200"></i>';
    document.body.appendChild(d);
    var k = getComputedStyle(d.children[0]), fundo = k.backgroundColor, borda = pixel([fundo, k.borderTopColor]);
    var r = [1, 2].map(function (i) { var volta = pixel([getComputedStyle(d.children[i]).backgroundColor]); return { borda: razao(borda, volta), fundo: razao(pixel([fundo]), volta) }; });
    d.remove(); return r;
  }
  function frase(alt, pedido, o) {
    var c = medirUm("brain", alt, pedido), x = medirUm("brain-escuro", alt, pedido);
    return "claro " + num(c[0][o]) + " no cartão, " + num(c[1][o]) + " na página · escuro " + num(x[0][o]) + " e " + num(x[1][o]);
  }
  function medir() {
    Object.keys(VERSOES).forEach(function (k) {
      var alvo = document.querySelector('[data-medida="' + k + '"]'); if (!alvo) return;
      var t = "Contraste da borda (o mínimo é 3): " + frase(k, false, "borda") + ".";
      if (k === "c") t += " Do fundo: " + frase(k, false, "fundo") + ".";
      if (k === "d") t = "Contraste da borda (o mínimo é 3). Não pediu: " + frase(k, false, "borda") + ". Pediu: " + frase(k, true, "borda") + ".";
      alvo.textContent = t;
    });
  }

  // ---------- os controles ----------
  function raiz() { return document.getElementById("campos-raiz"); }
  function pintar() {
    var r = raiz(); if (!r) return;
    r.dataset.mais = mais ? "1" : "0";
    var ligados = ["versao:" + r.dataset.campos, "tema:" + (document.documentElement.dataset.theme === "brain-escuro" ? "escuro" : "claro"), "pedir:" + (mais ? 1 : 0)];
    r.querySelectorAll("[data-aperta]").forEach(function (b) { var on = ligados.indexOf(b.dataset.aperta) >= 0; b.classList.toggle("btn-primary", on); b.setAttribute("aria-pressed", on); });
  }
  function fechar(caixa) { var u = caixa.querySelector("ul"); u.hidden = true; caixa.querySelector("[role=combobox]").setAttribute("aria-expanded", "false"); }
  function erroEm(input, msg) {
    var f = input.closest("fieldset"), p = f.querySelector("[role=alert]"); if (p) p.remove();
    if (msg) { p = document.createElement("p"); p.className = "text-xs text-error"; p.setAttribute("role", "alert"); p.textContent = msg; f.appendChild(p); input.setAttribute("aria-invalid", "true"); input.focus(); } else input.removeAttribute("aria-invalid");
  }
  window.CP = {
    versao: function (k) { location.hash = Proto.hrefVersao(Proto.rota(), k); },
    tema: function (t) { if ((document.documentElement.dataset.theme === "brain-escuro") !== (t === "escuro")) B.trocarTema(); pintar(); },
    pedir: function (v) { mais = v === "1"; pintar(); },
    nada: function (ev) { ev.preventDefault(); Proto.aviso("No protótipo nada é salvo"); return false; },
    previa: function (input, tipo) {
      TF.previa(input, tipo); var p = input.parentNode.querySelector(".tf-previa"), ruim = p.textContent === "não entendi";
      if (!input.value.trim()) p.textContent = "";
      p.classList.toggle("text-error", ruim); p.classList.toggle("text-muted", !ruim); input.setAttribute("aria-invalid", ruim);
    },
    criar: function (ev) {
      var ruim = ev.target.querySelector('[aria-invalid="true"]'); if (ruim) { ev.preventDefault(); ruim.focus(); return false; }
      return CP.nada(ev);
    },
    salvarPasta: function (ev) {
      ev.preventDefault(); var i = ev.target.elements.pasta, falta = /^\/Volumes\//.test(i.value) || !i.value.trim();
      i.classList.toggle("input-error", falta); erroEm(i, falta ? (i.value.trim() ? "Não achei esta pasta. O disco está ligado?" : "Diga onde guardar as cópias.") : "");
      return falta ? false : CP.nada(ev);
    },
    filtrar: function (f) {
      var q = {}; f.querySelectorAll("[data-f]").forEach(function (i) { q[i.dataset.f] = i.type === "checkbox" ? i.checked : i.value.trim().toLowerCase(); });
      var n = 0; raiz().querySelectorAll("tr[data-texto]").forEach(function (l) {
        var ok = l.dataset.texto.indexOf(q.texto) >= 0 && (!q.lista || l.dataset.lista === q.lista) && (!q.projeto || l.dataset.projeto.toLowerCase() === q.projeto) && (!q.atrasada || l.dataset.atrasada === "1");
        l.hidden = !ok; if (ok) n++;
      });
      raiz().querySelector("[data-nada]").hidden = n > 0;
    },
    buscar: function (i) {
      var caixa = i.closest("[data-opcoes]"), u = caixa.querySelector("ul"), q = i.value.trim().toLowerCase();
      var tem = Array.prototype.map.call(caixa.querySelectorAll(".badge .truncate"), function (x) { return x.textContent; });
      var l = JSON.parse(caixa.dataset.opcoes).filter(function (o) { return tem.indexOf(o) < 0 && o.toLowerCase().indexOf(q) >= 0; });
      u.innerHTML = l.length ? l.map(function (o, n) { return '<li role="option" aria-selected="' + (n === 0) + '" class="cursor-pointer rounded-field px-3 py-1.5 text-sm aria-selected:bg-base-300" onmousedown="event.preventDefault();CP.pegar(this)">' + e(o) + "</li>"; }).join("") : '<li class="px-3 py-1.5 text-sm text-muted">Nada com esse nome.</li>';
      u.hidden = false; i.setAttribute("aria-expanded", "true");
    },
    pegar: function (li) {
      var caixa = li.closest("[data-opcoes]"), i = caixa.querySelector("[role=combobox]");
      if (caixa.dataset.varios === "0") caixa.querySelectorAll(".badge").forEach(function (x) { x.remove(); });
      i.insertAdjacentHTML("beforebegin", ficha(li.textContent)); i.value = ""; fechar(caixa);
    },
    tirar: function (b) { var caixa = b.closest("[data-opcoes]"); b.closest(".badge").remove(); caixa.querySelector("[role=combobox]").focus(); },
    sair: function (ev, caixa) { if (!caixa.contains(ev.relatedTarget)) fechar(caixa); },
    teclaBusca: function (ev) {
      var caixa = ev.target.closest("[data-opcoes]"), u = caixa.querySelector("ul"), l = Array.prototype.slice.call(u.querySelectorAll("[role=option]")), n = l.findIndex(function (x) { return x.getAttribute("aria-selected") === "true"; });
      if (ev.key === "Escape") { fechar(caixa); return; }
      if (ev.key === "Enter") { ev.preventDefault(); if (!u.hidden && l[n]) CP.pegar(l[n]); return; }
      if (ev.key !== "ArrowDown" && ev.key !== "ArrowUp") return;
      ev.preventDefault(); if (u.hidden) { CP.buscar(ev.target); return; } if (!l.length) return;
      var m = Math.max(0, Math.min(l.length - 1, n + (ev.key === "ArrowDown" ? 1 : -1)));
      l.forEach(function (x, j) { x.setAttribute("aria-selected", j === m); }); l[m].scrollIntoView({ block: "nearest" });
    }
  };

  // Dentro da comparação o Tab anda pelos campos, como no app, e não vai para "Minhas escolhas" (_escolher.js).
  window.addEventListener("keydown", function (ev) { if (ev.key === "Tab" && ev.target.closest && ev.target.closest(".campos")) ev.stopImmediatePropagation(); }, true);

  var desenhar = Proto.render, estadoDesenhado = null;
  Proto.render = function () {
    var r = Proto.rota(), velha = raiz(), y = window.scrollY, foco = document.activeElement;
    var fica = velha && r.tela === TELA && estadoDesenhado === Proto.estado && velha.dataset.cena === cenaDe(r.params);
    desenhar.apply(Proto, arguments);
    estadoDesenhado = Proto.estado;
    var nova = raiz(); if (!nova) return;
    if (fica) {
      velha.dataset.campos = nova.dataset.campos; nova.replaceWith(velha);
      if (foco && velha.contains(foco)) foco.focus({ preventScroll: true });
      window.scrollTo(0, y);
    } else { velha = null; medir(); }
    pintar();
  };

  Proto.tela(TELA, {
    titulo: "A borda dos campos",
    recomendada: "b",
    cenas: CENAS.map(function (x) { return x[0]; }),
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: Object.keys(VERSOES).reduce(function (o, k) { o[k] = { nome: VERSOES[k].nome, porque: VERSOES[k].porque, render: pagina(k) }; return o; }, {})
  });
})();
