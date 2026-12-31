// Os oito quadros de número no topo de Tarefas (prefixo tq; issue 442, palavras do dono: "Hover "remove" o contorno, mas deveria
// intensificar ou adicionar uma sombra. Também precisamos permitir "multipla seleção" e não apenas 1 de cada vez.").
// Por que some hoje: tasks/_kpis usa hover:bg-base-200, que é a cor do fundo da página (ui-style.md §5 já proíbe).
// Rota: #/tarefas-quadros/<quadros separados por vírgula>, como o ?filtro= do app. As contas são as de Task::Board#hit?.
// A, B e C somam ("ou"); a D separa situação e prazo e cruza os dois ("e").
(function () {
  "use strict";
  var e = Proto.esc, TELA = "tarefas-quadros", I = APP.icone;
  var KPIS = [["abertas", "Abertas"], ["atrasadas", "Minhas atrasadas"], ["vencem", "Vencem em 7 dias"], ["fazendo", "Fazendo"], ["bloqueadas", "Bloqueadas / aguardando"], ["depois", "Depois"], ["outros", "Aguardando outros"], ["feitas", "Feitas 14d"]];
  var COLUNAS = [["depois", "Depois", "Nada estacionado."], ["aberta", "A fazer", "Nada a fazer agora."], ["fazendo", "Fazendo", "Nada em andamento."], ["aguardando", "Bloqueada / aguardando", "Nada travado."], ["fechada", "Feita (14 dias)", "Nada concluído nos últimos 14 dias."]];
  var PRAZO = ["atrasadas", "vencem"], DENTRO = ["atrasadas", "vencem", "fazendo", "bloqueadas"];
  var VISTA = "quadro", SOMAR = false;

  // As tarefas da demonstração do app, com uma atrasada para o vermelho aparecer. col: a coluna; prazo, feita: dias a partir de hoje.
  Object.assign(window.DADOS_INICIAIS, { tq_tarefas: [
    { id: "TASK-0012", t: "Revisar contrato de aluguel da galeria", col: "depois", prazo: 18, min: "2h", proj: "PROJ-1" },
    { id: "TASK-0004", t: "Agendar degustação com os produtores", col: "aberta", prazo: 10, sug: true, min: "45 min", proj: "PROJ-4" },
    { id: "TASK-0011", t: "Pedir três orçamentos de exaustão", col: "fazendo", prazo: 0, min: "1h30", proj: "PROJ-1" },
    { id: "TASK-0003", t: "Comprar bancada fria da confeitaria", col: "fazendo", prazo: null, min: "1h" },
    { id: "TASK-0013", t: "Confirmar com o fornecedor a entrega do forno a lenha", col: "aguardando", prazo: -2, min: "30 min", proj: "PROJ-1" },
    { id: "TASK-0002", t: "Montar cardápio com precificação", col: "aguardando", prazo: 2, min: "3h", proj: "PROJ-2", alta: true, por: "TASK-0007" },
    { id: "TASK-0001", t: "Enviar projeto executivo para a Marina-demo", col: "fechada", feita: -10, min: "1h30", proj: "PROJ-1" },
    { id: "TASK-0010", t: "Entrevistar Heitor-demo sobre fermentação natural", col: "fechada", feita: -9, min: "1h", proj: "PROJ-3" },
    { id: "TASK-0005", t: "Entregar fechamento mensal revisado", lista: "outros", quem: "Sônia-demo", prazo: 1, idade: 8 },
    { id: "TASK-0007", t: "Aprovar as 8 receitas novas para escala", lista: "outros", quem: "Marina-demo", prazo: 0, idade: 8 },
    { id: "TASK-0008", t: "Revisar orçamento da reforma da galeria", lista: "outros", quem: "Caio-demo", prazo: -3, idade: 5 },
    { id: "TASK-0009", t: "Novo regulamento de exaustão da prefeitura", lista: "observa", quem: "Você (demo)", prazo: null }] });
  (window.LISTAS_ESVAZIAVEIS = window.LISTAS_ESVAZIAVEIS || []).push("tq_tarefas");

  // ---------- as contas ----------
  function todas(s) { return s.sessao && s.sessao.pessoa_id === "primeira-vez" ? [] : s.tq_tarefas || []; }
  function conta(t, k) {
    var minha = !t.lista, ativa = minha && t.col !== "depois" && t.col !== "fechada";
    switch (k) {
      case "abertas": return ativa;
      case "atrasadas": return ativa && t.prazo != null && t.prazo < 0;
      case "vencem": return ativa && t.prazo != null && t.prazo >= 0 && t.prazo <= 7;
      case "fazendo": return ativa && t.col === "fazendo";
      case "bloqueadas": return ativa && t.col === "aguardando";
      case "depois": return minha && t.col === "depois";
      case "outros": return t.lista === "outros";
      case "feitas": return minha && t.col === "fechada";
    }
    return false;
  }
  function algum(t, ks) { return !ks.length || ks.some(function (k) { return conta(t, k); }); }
  function ehPrazo(k) { return PRAZO.indexOf(k) >= 0; }
  function separa(sel) { return { prazo: sel.filter(ehPrazo), situ: sel.filter(function (k) { return !ehPrazo(k); }) }; }
  function passa(t, sel, cruza) { if (!sel.length) return true; if (!cruza) return algum(t, sel); var g = separa(sel); return algum(t, g.situ) && algum(t, g.prazo); }
  function nome(k) { return KPIS.find(function (x) { return x[0] === k; })[1]; }
  function escolhidos(c) { var p = (c.params[0] || "").split(","); return KPIS.map(function (k) { return k[0]; }).filter(function (k) { return p.indexOf(k) >= 0; }); }
  function rota(sel) { return "#/" + TELA + (sel.length ? "/" + KPIS.map(function (k) { return k[0]; }).filter(function (k) { return sel.indexOf(k) >= 0; }).join(",") : ""); }
  function troca(sel, k) { return sel.indexOf(k) >= 0 ? sel.filter(function (x) { return x !== k; }) : sel.concat([k]); }
  function so(sel, k) { return sel.length === 1 && sel[0] === k ? [] : [k]; }
  function plural(n, um, muitos) { return n + " " + (n === 1 ? um : muitos); }
  function juntar(l) { return l.length < 2 ? l.join("") : l.slice(0, -1).join(", ") + " e " + l[l.length - 1]; }

  // ---------- os quadros ----------
  // Parado, com o mouse em cima e escolhido, em cada versão. As cores são só tokens.
  var BASE = "tq-q card flex h-full w-full cursor-pointer flex-col items-start gap-1 p-3 text-left tq-";
  var ESTILO = "<style>" +
    ".tq-q{border:1px solid var(--color-base-300);background:var(--color-base-100);transition:box-shadow var(--motion-fast),border-color var(--motion-fast);--tq-forte:color-mix(in oklab,var(--color-base-content) 50%,transparent);--tq-sombra:0 6px 14px -4px color-mix(in oklab,var(--color-base-content) 28%,transparent)}" +
    '[data-theme="brain-escuro"] .tq-q{--tq-sombra:0 6px 14px -4px var(--b-backdrop)}' +
    ".tq-q[aria-pressed=true]{border-color:var(--color-primary);box-shadow:0 0 0 1px var(--color-primary)}" +
    ".tq-a[aria-pressed=true],.tq-d[aria-pressed=true]{background:color-mix(in oklab,var(--color-primary) 10%,var(--color-base-100))}" +
    ".tq-b[aria-pressed=true]{background:var(--color-primary);color:var(--color-primary-content)}" +
    ".tq-faixa{border:1px solid color-mix(in oklab,var(--color-info) 16%,var(--color-base-100));background:color-mix(in oklab,var(--color-info) 8%,var(--color-base-100))}" +
    "@media (hover:hover){" +
    ".tq-a:hover,.tq-d:hover{border-color:var(--tq-forte);box-shadow:var(--tq-sombra)}" +
    ".tq-b:hover{border-color:var(--tq-forte);box-shadow:0 0 0 1px var(--tq-forte)}" +
    ".tq-c:hover{box-shadow:var(--tq-sombra)}" +
    // No escuro a sombra quase não aparece: na C, a borda clareia junto.
    '[data-theme="brain-escuro"] .tq-c:hover{border-color:var(--tq-forte)}' +
    ".tq-q[aria-pressed=true]:hover{border-color:var(--color-primary);box-shadow:0 0 0 1px var(--color-primary),var(--tq-sombra)}" +
    ".tq-b[aria-pressed=true]:hover{box-shadow:0 0 0 3px color-mix(in oklab,var(--color-primary) 45%,transparent)}" +
    "}</style>";

  function numero(n, on, k, alt, de) {
    return '<span class="text-2xl font-bold' + (k === "atrasadas" && n > 0 && !(alt === "b" && on) ? " text-error" : "") + '">' + n + (de != null ? '<span class="text-xs font-normal text-muted"> de ' + de + "</span>" : "") + "</span>";
  }
  function quadroNumero(alt, l, sel, k) {
    var on = sel.indexOf(k) >= 0, total = l.filter(function (t) { return conta(t, k); }).length, n = total, de = null, fora = false;
    if (alt === "d") {
      var g = separa(sel), outro = ehPrazo(k) ? g.situ : g.prazo;
      if (outro.length) { n = l.filter(function (t) { return conta(t, k) && algum(t, outro); }).length; de = total; fora = !on && n === 0; }
    }
    var marcado = on && (alt === "a" || alt === "d") ? '<span class="absolute right-3 bottom-4 flex size-5 items-center justify-center rounded-full bg-primary text-primary-content">' + I("check", "size-3.5") + "</span>" : "";
    var texto = '<span class="text-xs ' + (alt === "b" && on ? "" : "text-muted") + '">' + e(nome(k)) + "</span>";
    if (fora) return '<div class="card card-border relative flex h-full flex-col gap-1 border-dashed border-base-300 p-3" role="note" data-quadro="' + k + '">' + texto + '<span class="text-sm text-muted">não combina</span></div>';
    var clique = alt === "a" || alt === "d" ? ' data-ir="' + rota(troca(sel, k)) + '"' : alt === "c" ? ' data-ir="' + rota(so(sel, k)) + '"' : ' onclick="TQ.clicar(event,\'' + k + "')\" onkeydown=\"TQ.tecla(event,'" + k + "')\"";
    var botao = '<button type="button" data-quadro="' + k + '" data-foco="q-' + k + '" aria-pressed="' + on + '" class="' + BASE + alt + '"' + clique + ">" + texto + numero(n, on, k, alt, de) + marcado + "</button>";
    if (alt !== "c") return botao;
    return '<div class="relative">' + botao + '<label class="absolute right-0 bottom-0 cursor-pointer p-3"><input type="checkbox" class="checkbox checkbox-primary checkbox-sm block" data-foco="m-' + k + '" aria-label="Somar ' + e(nome(k)) + '"' + (on ? " checked" : "") + " onchange=\"Proto.ir('" + rota(troca(sel, k)) + "')\"></label></div>";
  }
  function quadros(alt, l, sel) {
    function q(k) { return quadroNumero(alt, l, sel, k); }
    if (alt === "d") {
      var bloco = function (t, dica, ks, cl, grade) { return '<div class="flex flex-col ' + cl + '"><p class="mb-1 text-xs text-muted"><b class="font-semibold text-base-content">' + t + "</b> · " + dica + '</p><div class="grid flex-1 gap-2 ' + grade + '">' + ks.map(q).join("") + "</div></div>"; };
      return '<div class="mb-4 grid gap-4 xl:grid-cols-8 xl:gap-2" role="group" aria-label="Filtros">' + bloco("Situação", "em que pé está", KPIS.map(function (k) { return k[0]; }).filter(function (k) { return !ehPrazo(k); }), "xl:col-span-6", "grid-cols-2 sm:grid-cols-3 xl:grid-cols-6") + bloco("Prazo", "cruza com a situação", PRAZO, "xl:col-span-2 xl:border-l xl:border-base-300 xl:pl-2", "grid-cols-2") + "</div>";
    }
    return '<div class="' + (alt === "b" ? "mb-2" : "mb-4") + ' grid grid-cols-2 gap-2 sm:grid-cols-4 xl:grid-cols-8" role="group" aria-label="Filtros">' + KPIS.map(function (k) { return q(k[0]); }).join("") + "</div>" +
      (alt === "b" ? '<div class="mb-4 flex flex-wrap items-center gap-2"><button type="button" class="btn btn-sm text-sm ' + (SOMAR ? "btn-primary" : "btn-plano") + '" aria-pressed="' + SOMAR + '" data-foco="somar" aria-keyshortcuts="s" title="Somar quadros (s)" onclick="TQ.somar()">' + (SOMAR ? I("check", "size-4") : "") + 'Somar quadros</button><span class="text-xs text-muted">' + (SOMAR ? "Ligado: cada clique soma ou tira um quadro." : 'Um clique mostra só um. <span class="app-largo">Com ⇧ ou ⌘ apertado, ou com este botão ligado, o clique soma.</span><span class="app-estreito">Ligue este botão para somar.</span>') + "</span></div>" : "");
  }

  // ---------- a faixa que diz o que está na lista ----------
  function faixa(alt, l, sel) {
    if (!sel.length) return "";
    var cruza = alt === "d", vis = l.filter(function (t) { return passa(t, sel, cruza); }), n = vis.length, g = separa(sel), notas = [];
    function ficha(k) { return '<button type="button" class="btn btn-plano btn-xs text-xs" data-foco="f-' + k + '" data-ir="' + rota(troca(sel, k)) + '" aria-label="Tirar ' + e(nome(k)) + '">' + e(nome(k)) + I("x-mark", "size-3") + "</button>"; }
    function ou(ks) { return ks.map(ficha).join('<span class="text-sm">ou</span>'); }
    var frase = cruza && g.situ.length && g.prazo.length ? ou(g.situ) + '<b class="text-sm">e</b>' + ou(g.prazo) : ou(sel);
    var dentro = sel.indexOf("abertas") >= 0 ? sel.filter(function (k) { return DENTRO.indexOf(k) >= 0 && !(cruza && ehPrazo(k)); }) : [];
    var repetidas = vis.filter(function (t) { return sel.filter(function (k) { return conta(t, k); }).length > 1; }).length;
    if (dentro.length) notas.push("Abertas já inclui " + juntar(dentro.map(nome)) + ": " + (dentro.length > 1 ? "eles não mudam" : "ele não muda") + " a lista.");
    else if (!cruza && repetidas) notas.push(repetidas === 1 ? "Uma está em mais de um quadro e conta uma vez." : repetidas + " estão em mais de um quadro e contam uma vez.");
    if (sel.length === 1 && alt === "a") notas.push("Clique em outro quadro para somar.");
    if (sel.length === 1 && alt === "c") notas.push("Marque a caixinha de outro quadro para somar.");
    if (sel.length === 1 && alt === "d") notas.push(ehPrazo(sel[0]) ? "Uma situação, junto, mostra só o que está nas duas." : "Um prazo, junto, mostra só o que está nos dois.");
    if (sel.length > 1 && !cruza) notas.push("Os quadros somam: aparece o que está em qualquer um.");
    if (cruza && g.situ.length && g.prazo.length) notas.push("Aparece só o que está na situação e no prazo.");
    return '<div class="tq-faixa mb-4 rounded-box px-4 py-2" data-faixa><div class="flex flex-wrap items-center gap-2"><span class="text-sm" role="status">Mostrando <b>' + plural(n, "tarefa", "tarefas") + "</b>:</span>" + frase +
      '<button type="button" class="btn btn-ghost btn-sm ml-auto text-sm" data-foco="limpar" data-ir="' + rota([]) + '" aria-keyshortcuts="l" title="Limpar filtros (l)">Limpar ' + (sel.length > 1 ? "filtros" : "filtro") + "</button></div>" + (notas.length ? '<p class="text-xs text-muted">' + e(notas.join(" ")) + "</p>" : "") + "</div>";
  }

  // ---------- o que fica embaixo ----------
  function cod(x) { return '<span class="inline-flex items-center rounded-selector bg-neutral px-1.5 font-mono text-xs font-semibold text-neutral-content whitespace-nowrap">' + e(x) + "</span>"; }
  function prazo(t) {
    if (t.feita != null) return '<span class="text-muted">feita ' + e(B.data(t.feita)) + "</span>";
    if (t.prazo == null) return '<span class="text-muted">sem prazo</span>';
    if (t.prazo < 0) return '<span class="text-error">venceu ' + e(t.prazo === -1 ? "há 1 dia" : "há " + -t.prazo + " dias") + "</span>";
    if (t.sug) return '<span class="text-sug-date">' + e(B.data(t.prazo)) + " · sugerido</span>";
    return e(B.data(t.prazo)) + (t.col === "depois" ? "" : '<span class="text-muted"> · ' + e(t.prazo === 0 ? "hoje" : t.prazo === 1 ? "em 1 dia" : "em " + t.prazo + " dias") + "</span>");
  }
  var ALTA = '<span class="badge badge-soft badge-error badge-sm text-xs">alta</span>';
  function mini(ic, r) { return '<button type="button" class="btn btn-ghost btn-xs btn-square" data-acao="app_so" aria-label="' + e(r) + '">' + I(ic, "size-4") + "</button>"; }
  function cartao(t) {
    return '<article class="card card-border border-base-300 bg-base-100" data-tarefa="' + t.id + '"><div class="flex flex-col gap-1 p-3"><div class="flex flex-wrap items-center gap-1">' + cod(t.id) + (t.alta ? ALTA : "") + '</div><h3 class="font-semibold leading-snug">' + e(t.t) + '</h3><p class="text-xs">' + prazo(t) + '<span class="text-muted"> · ' + e(t.min) + "</span></p>" + (t.proj ? "<p>" + cod(t.proj) + "</p>" : "") + (t.por ? '<p class="flex flex-wrap items-center gap-1 text-xs text-muted">bloqueada por ' + cod(t.por) + "</p>" : "") +
      '<div class="flex justify-end gap-0.5">' + (t.col === "fechada" ? '<button type="button" class="btn btn-ghost btn-xs text-xs" data-acao="app_so">Reabrir</button>' : (t.col === "depois" ? "" : mini("chevron-left", "Mover para a coluna da esquerda")) + mini("check", "Concluir") + (t.col === "aguardando" ? "" : mini("chevron-right", "Mover para a coluna da direita"))) + "</div></div></article>";
  }
  function quadro(l, filtrado) {
    return '<div class="mb-4 overflow-x-auto" data-tq-quadro tabindex="-1"><div class="grid min-w-[62rem] grid-cols-5 gap-3 xl:min-w-0">' + COLUNAS.map(function (c) {
      var x = l.filter(function (t) { return t.col === c[0]; });
      return '<section class="flex min-w-0 flex-col gap-2 rounded-box border border-base-300 bg-base-200 p-2" data-cheia="' + (x.length ? 1 : 0) + '"><h2 class="flex px-1 text-xs uppercase tracking-wider text-muted"><span class="flex-1">' + e(c[1]) + "</span><span>" + x.length + "</span></h2>" + (x.map(cartao).join("") || '<p class="px-1 py-6 text-center text-xs text-muted">' + (filtrado ? "Nada neste filtro." : e(c[2])) + "</p>") + "</section>";
    }).join("") + "</div></div>";
  }
  function tabela(l) {
    return '<div class="mb-4 overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead class="text-muted"><tr><th>Código</th><th>Tarefa</th><th>Prazo</th><th>Projeto</th><th>Esforço</th></tr></thead>' + COLUNAS.map(function (c) {
      var x = l.filter(function (t) { return t.col === c[0]; }); if (!x.length) return "";
      return '<tbody><tr><th colspan="5" class="bg-base-200 text-xs uppercase tracking-wider text-muted">' + e(c[1]) + " · " + x.length + "</th></tr>" + x.map(function (t) { return '<tr data-tarefa="' + t.id + '"><td>' + cod(t.id) + '</td><td class="min-w-48 text-sm font-semibold">' + e(t.t) + " " + (t.alta ? ALTA : "") + '</td><td class="whitespace-nowrap text-sm">' + prazo(t) + "</td><td>" + (t.proj ? cod(t.proj) : '<span class="text-xs text-muted">fora do plano</span>') + '</td><td class="whitespace-nowrap text-sm text-muted">' + e(t.min) + "</td></tr>"; }).join("") + "</tbody>";
    }).join("") + "</table></div>";
  }
  function deOutros(titulo, sub, l) {
    return '<section class="card card-border border-base-300 bg-base-100"><div class="card-body gap-2"><div class="flex items-center gap-2"><h2 class="text-lg font-semibold">' + e(titulo) + '</h2><span class="badge badge-ghost badge-sm text-xs">' + l.length + "</span></div>" + (sub ? '<p class="text-sm text-muted">' + e(sub) + "</p>" : "") + "<ul>" + l.map(function (t) {
      return '<li class="flex flex-wrap items-center gap-x-2 gap-y-1 border-t border-line-soft py-2" data-tarefa="' + t.id + '">' + cod(t.id) + '<span class="min-w-40 flex-1 text-sm font-medium">' + e(t.t) + '</span><span class="text-xs">' + e(t.quem) + " · " + prazo(t) + (t.idade ? '<span class="text-muted"> · parada há ' + t.idade + " dias</span>" : "") + "</span></li>";
    }).join("") + "</ul></div></section>";
  }
  function embaixo(l, sel, cruza) {
    var vis = l.filter(function (t) { return passa(t, sel, cruza); }), minhas = vis.filter(function (t) { return !t.lista; }), out = vis.filter(function (t) { return t.lista === "outros"; }), obs = sel.length ? [] : vis.filter(function (t) { return t.lista === "observa"; });
    if (!vis.length) return '<section class="card card-border mb-4 border-base-300 bg-base-100"><div class="card-body items-start gap-1"><p>' + (cruza && sel.length > 1 ? "Nenhuma tarefa está nos dois ao mesmo tempo." : "Nada neste filtro.") + '</p><button type="button" class="link text-sm" data-ir="' + rota([]) + '">Ver todas as tarefas</button></div></section>';
    return (minhas.length ? (VISTA === "lista" ? tabela(minhas) : quadro(minhas, sel.length > 0)) : "") + (out.length || obs.length ? '<div class="grid items-start gap-4 md:grid-cols-2">' + (out.length ? deOutros("Aguardando de outros", "o que outros te devem, com a idade", out) : "") + (obs.length ? deOutros("Observando — contexto, não cobra", "", obs) : "") + "</div>" : "");
  }
  function cabecalho() {
    return APP.cabecalho("Tarefas", "O que você deve, o que te devem e o que você observa.", '<button type="button" class="btn btn-primary btn-sm text-sm" data-acao="app_so" aria-keyshortcuts="n" title="Nova tarefa (n)">Nova tarefa</button><div class="join" role="group" aria-label="Vista">' + [["quadro", "Quadro"], ["lista", "Lista"]].map(function (v) {
      return '<button type="button" class="btn join-item btn-sm btn-plano text-sm' + (VISTA === v[0] ? " btn-active" : "") + '" aria-pressed="' + (VISTA === v[0]) + '" data-foco="v-' + v[0] + '" onclick="TQ.ver(\'' + v[0] + "')\">" + v[1] + "</button>";
    }).join("") + "</div>");
  }
  function pagina(alt) {
    return function (c) {
      var l = todas(c.estado), sel = escolhidos(c);
      var corpo = l.length ? ESTILO + quadros(alt, l, sel) + faixa(alt, l, sel) + embaixo(l, sel, alt === "d") :
        '<section class="card card-border max-w-2xl border-base-300 bg-base-100"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Nenhuma tarefa ainda</h2><p>O agente cria tarefas quando lê reuniões e documentos, sempre com a fonte.</p></div></section>';
      return APP.pagina(c, { tela: TELA, alt: alt, fica: "tarefas", topo: APP.barraDoCelular("Tarefas"), conteudo: cabecalho() + corpo,
        lateral: APP.menuPrincipal("tarefas", function (id) { return id === "tarefas" ? "#/" + TELA : id === "configuracoes" ? "#/cfg-menu" : "#/" + id; }) });
    };
  }

  window.TQ = {
    atual: function () { return escolhidos({ params: Proto.rota().params }); },
    // B: um clique escolhe um; com ⇧ ou ⌘, ou com Somar quadros ligado, soma.
    clicar: function (ev, k) { var s = TQ.atual(); Proto.ir(rota(SOMAR || ev.shiftKey || ev.metaKey || ev.ctrlKey ? troca(s, k) : so(s, k))); },
    tecla: function (ev, k) { if ((ev.key === "Enter" || ev.key === " ") && ev.shiftKey) { ev.preventDefault(); if (!ev.repeat) Proto.ir(rota(troca(TQ.atual(), k))); } },
    somar: function () { SOMAR = !SOMAR; Proto.render(); },
    ver: function (v) { VISTA = v; Proto.render(); },
    // Um quadro filtrado abre na primeira coluna com cartões, como no app (o controller strip).
    rolar: function () {
      var q = document.querySelector("[data-tq-quadro]"), x = q && Proto.rota().tela === TELA && TQ.atual().length && q.querySelector('[data-cheia="1"]');
      if (x) q.scrollLeft = x.offsetLeft - q.firstChild.offsetLeft;
    },
    // Tarefas como é hoje, para cfg-menu.js: de lá só se sai e se volta, e os quadros não filtram.
    paginaDeHoje: function () {
      var l = todas(Proto.estado);
      return cabecalho() + '<div class="mb-4 grid grid-cols-2 gap-2 sm:grid-cols-4 xl:grid-cols-8">' + KPIS.map(function (k) {
        var n = l.filter(function (t) { return conta(t, k[0]); }).length;
        return '<div class="card card-border flex flex-col gap-1 border-base-300 bg-base-100 p-3"><span class="text-xs text-muted">' + e(k[1]) + "</span>" + numero(n, false, k[0], "a") + "</div>";
      }).join("") + "</div>" + quadro(l.filter(function (t) { return !t.lista; }), false);
    }
  };

  Proto.tela(TELA, {
    titulo: "Tarefas · os quadros de número",
    recomendada: "a",
    cenas: ["vencem", "vencem,fazendo", "abertas,fazendo", "atrasadas,bloqueadas", "outros,feitas", "vencem,feitas", "abertas,atrasadas,vencem,fazendo,bloqueadas,depois,outros,feitas"],
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Cada clique soma ou tira", porque: "Melhor para: juntar quadros sem aprender nada, igual no mouse e no celular. Os quadros somam (“ou”). Custa: para trocar de um quadro para outro são dois cliques, tirar o primeiro e pôr o segundo.", render: pagina("a") },
      b: { nome: "Um clique troca, ⇧ ou ⌘ soma", porque: "Melhor para: quem quase sempre olha um quadro por vez, como hoje. Os quadros somam (“ou”). Custa: o jeito de somar fica escondido no teclado, e por isso precisa de um botão a mais, o único jeito no celular.", render: pagina("b") },
      c: { nome: "Caixinha em cada quadro", porque: "Melhor para: ter os dois sem tecla: o quadro mostra só ele, a caixinha soma (“ou”). Custa: oito caixinhas sempre na tela, dois alvos no mesmo quadro, e o menor é fácil de errar no celular.", render: pagina("c") },
      d: { nome: "Situação cruza com prazo", porque: "Melhor para: perguntas exatas, como “fazendo e vence em 7 dias” (“e” entre os dois grupos, “ou” dentro de cada um). Custa: os números mudam conforme a escolha, há quadro que não combina, e é preciso entender os grupos.", render: pagina("d") }
    }
  });
})();
