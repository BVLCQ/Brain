// Início (Cockpit, E-08): responde em 10 segundos o que importa hoje, o que espera uma decisão sua e como estão os
// objetivos. As cinco versões mantêm o Cockpit e as mesmas peças (Seu dia, Precisa de você com o primeiro item aberto,
// Objetivos, os três números E-20, o bloco de Foco da extensão focus, o link do que o agente fez sozinho, D-03);
// muda a hierarquia e onde cada peça fica. Issue: P2-05 (#38).
(function () {
  var e = Proto.esc;

  function numeros(s, compacto) {
    var abertas = s.tarefas.filter(function (t) { return t.lista === "minhas" && t.coluna !== "feita"; });
    var atrasadas = abertas.filter(function (t) { return t.prazo != null && t.prazo < 0; }).length + s.projetos.reduce(function (n, p) { return n + p.entregaveis.filter(function (d) { return d.situacao !== "feito" && d.situacao !== "cancelado" && d.prazo != null && d.prazo < 0; }).length; }, 0);
    var devem = s.tarefas.filter(function (t) { return t.lista === "aguardando" && t.coluna !== "feita"; }).length;
    var itens = [["Minhas abertas", abertas.length, "", "#/tarefas"], ["Atrasadas", atrasadas, atrasadas ? "text-error" : "", "#/tarefas?filtro=atrasadas"], ["Me devem", devem, "", "#/tarefas?filtro=aguardando"]];
    return '<div class="stats ' + (compacto ? "stats-horizontal" : "stats-vertical sm:stats-horizontal") + ' bg-base-100 border border-base-300 w-full">' + itens.map(function (i) {
      return '<a class="stat cursor-pointer hover:bg-base-200" data-ir="' + i[3] + '"><div class="stat-title">' + e(i[0]) + '</div><div class="stat-value text-2xl ' + i[2] + '">' + i[1] + "</div></a>";
    }).join("") + "</div>";
  }

  function seuDia(s, todas) {
    var secoes = todas ? s.brief.secoes : s.brief.secoes.slice(0, 3);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Seu dia</h2><span class="text-xs text-muted">brief de hoje, 08:40 · agente</span></div>' +
      '<p>' + e(s.brief.resumo) + "</p>" + secoes.map(function (sec) {
        return '<div><p class="text-xs uppercase tracking-wider text-muted mb-1">' + e(sec.h) + '</p><ul class="flex flex-col gap-1">' + sec.itens.map(function (it) {
          return '<li class="flex flex-wrap items-center gap-2">' + B.chip(it[0]) + "<span>" + e(it[1]) + '</span><span class="text-xs text-muted">' + e(it[2]) + "</span></li>";
        }).join("") + "</ul></div>";
      }).join("") + "</div></section>";
  }

  function portao(it, voltar) {
    if (it.portao === "responder") {
      return '<form class="flex flex-col gap-2" data-acao="responder" data-id="' + e(it.id) + '">' + it.opcoes.map(function (o, i) {
        return '<label class="label"><input type="radio" class="radio radio-sm" name="resposta" value="' + e(o) + '"' + (i === 0 ? " checked" : "") + "> " + e(o) + "</label>";
      }).join("") + '<div class="flex gap-2"><button class="btn btn-primary btn-sm">Responder</button><a class="btn btn-ghost btn-sm" data-ir="#/pergunta/' + e(it.id) + '">Abrir a conversa</a></div></form>';
    }
    var exato = it.portao === "exato" ? '<p class="text-xs text-muted">' + e(it.porta) + " · você aprova exatamente isto (digest " + e(it.digest) + ")</p>" : "";
    var efeito = it.efeito ? '<p class="text-sm"><span class="text-muted">Se aceitar:</span> ' + e(it.efeito) + "</p>" : "";
    return efeito + exato + '<div class="flex gap-2"><button class="btn btn-primary btn-sm" data-acao="aceitar" data-id="' + e(it.id) + '">Aceitar</button><button class="btn btn-ghost btn-sm" data-acao="rejeitar" data-id="' + e(it.id) + '">Rejeitar</button></div>';
  }

  function precisa(s, opts) {
    opts = opts || {};
    var fila = s.revisao.filter(function (it) { return B.ligada(it.extensao); });
    var cab = '<div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Precisa de você <span class="badge badge-primary badge-sm align-middle">' + fila.length + '</span></h2><a class="link text-sm" data-ir="#/revisao">Revisão</a></div>';
    if (!fila.length) return '<section class="card bg-base-100 border border-base-300"><div class="card-body">' + cab + '<p class="text-success">✓ Nada esperando você. O agente avisa aqui quando algo precisar de uma decisão.</p></div></section>';
    var primeiro = fila[0], resto = fila.slice(1, opts.max || 4);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3">' + cab +
      '<article class="rounded-box border border-primary/40 bg-base-200 p-3 flex flex-col gap-2"><div class="flex flex-wrap items-center gap-2">' + B.chip(primeiro.id) + '<span class="font-semibold">' + e(primeiro.titulo) + "</span>" + B.prov(primeiro.prov) + "</div>" +
      "<p>" + e(primeiro.texto) + "</p>" + (primeiro.evidencia ? '<p class="text-xs text-muted">evidência: ' + B.chip(primeiro.evidencia) + "</p>" : "") + portao(primeiro) + "</article>" +
      (resto.length ? '<ul class="flex flex-col">' + resto.map(function (it) {
        var acao = it.portao === "responder" ? '<a class="btn btn-ghost btn-xs" data-ir="#/pergunta/' + e(it.id) + '">Responder</a>' : '<button class="btn btn-ghost btn-xs" data-acao="aceitar" data-id="' + e(it.id) + '">Aceitar</button>';
        return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(it.id) + '<span class="flex-1 min-w-0">' + e(it.titulo) + "</span>" + acao + "</li>";
      }).join("") + "</ul>" : "") + (fila.length > (opts.max || 4) ? '<a class="link text-sm" data-ir="#/revisao">Ver os ' + fila.length + " itens</a>" : "") + "</div></section>";
  }

  function anel(g) {
    var cor = g.saude === "em-risco" ? "text-warning" : g.saude === "atrasado" ? "text-error" : "text-success";
    return '<div class="radial-progress ' + cor + ' text-xs shrink-0" style="--value:' + g.pct + ';--size:2.75rem;--thickness:4px" role="progressbar" aria-valuenow="' + g.pct + '">' + g.pct + "%</div>";
  }
  function objetivos(s, barras) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Objetivos</h2><a class="link text-sm" data-ir="#/planejamento">Planejamento</a></div>' +
      s.objetivos.map(function (g) {
        var chip = '<span class="badge badge-sm badge-soft ' + (g.saude === "em-risco" ? "badge-warning" : "badge-success") + '">' + (g.saude === "em-risco" ? "em risco" : "em dia") + "</span>";
        if (barras) return '<a class="flex flex-col gap-1 cursor-pointer" data-ir="#/goal/' + e(g.id) + '"><div class="flex items-center gap-2"><span class="flex-1 text-sm font-medium">' + e(g.titulo) + "</span>" + chip + '</div><progress class="progress progress-primary w-full" value="' + g.pct + '" max="100"></progress><span class="text-xs text-muted">' + g.pct + "% · " + e(g.motivo) + "</span></a>";
        return '<a class="flex items-center gap-3 cursor-pointer" data-ir="#/goal/' + e(g.id) + '">' + anel(g) + '<div class="min-w-0"><p class="font-medium">' + e(g.titulo) + '</p><p class="text-xs text-muted">' + chip + " " + e(g.motivo) + "</p></div></a>";
      }).join("") + "</div></section>";
  }

  function foco(s) {
    if (!B.ligada("focus")) return "";
    var f = s.foco, h = f.blocos.reduce(function (n, b) { return n + (b.fim - b.inicio); }, 0);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Foco da semana</h2><a class="link text-sm" data-ir="#/foco">Foco</a></div>' +
      '<p class="text-sm">' + f.blocos.length + " blocos · " + Math.round(h * 60) + " min · " + (f.situacao === "aprovado" ? '<span class="badge badge-sm badge-success badge-soft">aprovado</span>' : '<span class="badge badge-sm badge-warning badge-soft">espera sua aprovação</span>') + "</p>" +
      '<ul class="text-sm flex flex-col gap-1">' + f.blocos.map(function (b) {
        var t = s.tarefas.find(function (x) { return x.id === b.tarefa; }) || {};
        return '<li class="flex gap-2 items-center"><span class="text-xs text-muted w-16">' + e(B.data(b.dia)) + "</span>" + B.chip(b.tarefa) + '<span class="truncate">' + e(t.titulo || "") + "</span></li>";
      }).join("") + "</ul></div></section>";
  }

  function sozinho(s) {
    var n = s.sozinho.filter(function (a) { return !a.desfeito; }).length;
    return '<a class="flex items-center gap-2 text-sm cursor-pointer link link-hover" data-ir="#/sozinho"><span class="status status-info"></span>O agente fez ' + n + " coisa" + (n === 1 ? "" : "s") + " sozinho hoje · ver e desfazer</a>";
  }

  function primeiraVez() {
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">Seu Brain está vazio</h2>' +
      '<p>Conecte o seu agente para ele começar a ler reuniões e documentos, ou importe o que você já tem no Brain 2.</p><div class="flex flex-wrap gap-2"><a class="btn btn-primary" data-ir="#/wz-inicio">Continuar a configuração</a><a class="btn" data-ir="#/imp-origem">Importar do Brain 2</a></div></div></section>';
  }
  function cab(s) { return B.cabecalho("Início", "Hoje, " + B.data(0) + ". O que importa, o que espera você e como estão seus objetivos."); }
  function vazio(c) { return c.estado.sessao.pessoa_id === "primeira-vez"; }

  Proto.tela("inicio", {
    titulo: "Início",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Cockpit em duas colunas", porque: "Seu dia e o que precisa de você à esquerda, onde o olho começa; números, objetivos e foco à direita, para conferir de relance.", render: function (c) {
        var s = c.estado;
        return B.moldura(c, "inicio", cab(s) + (vazio(c) ? primeiraVez() :
          '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4"><div class="flex flex-col gap-4">' + seuDia(s) + precisa(s) + "</div>" +
          '<div class="flex flex-col gap-4">' + numeros(s, false) + objetivos(s) + foco(s) + sozinho(s) + "</div></div>"));
      } },
      b: { nome: "A fila primeiro", porque: "O que espera uma decisão sua vem no topo, em largura total; o resto fica abaixo em três cartões.", render: function (c) {
        var s = c.estado;
        return B.moldura(c, "inicio", cab(s) + (vazio(c) ? primeiraVez() : '<div class="flex flex-col gap-4">' + numeros(s, true) + precisa(s, { max: 6 }) +
          '<div class="grid md:grid-cols-3 gap-4">' + seuDia(s) + objetivos(s) + '<div class="flex flex-col gap-4">' + foco(s) + sozinho(s) + "</div></div></div>"));
      } },
      c: { nome: "Uma coluna, de cima para baixo", porque: "Lê como um jornal: números, seu dia, decisões, objetivos. Igual no celular e no computador.", render: function (c) {
        var s = c.estado;
        return B.moldura(c, "inicio", cab(s) + (vazio(c) ? primeiraVez() : '<div class="flex flex-col gap-4">' + numeros(s, true) + seuDia(s) + precisa(s) + objetivos(s, true) + foco(s) + sozinho(s) + "</div>"), { largura: "max-w-3xl" });
      } },
      d: { nome: "Três painéis do mesmo peso", porque: "Hoje, decisões e objetivos lado a lado: as três perguntas do Início na mesma altura.", render: function (c) {
        var s = c.estado;
        return B.moldura(c, "inicio", cab(s) + (vazio(c) ? primeiraVez() : '<div class="flex flex-col gap-4">' + numeros(s, true) +
          '<div class="grid lg:grid-cols-3 gap-4">' + seuDia(s) + precisa(s, { max: 3 }) + '<div class="flex flex-col gap-4">' + objetivos(s, true) + foco(s) + "</div></div>" + sozinho(s) + "</div>"), { largura: "max-w-7xl" });
      } },
      e: { nome: "Decisão no centro, resumo recolhido", porque: "O resumo do dia vira uma faixa curta que abre; o espaço vai para a decisão aberta.", render: function (c) {
        var s = c.estado;
        var faixa = '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title"><span class="font-semibold">Seu dia:</span> ' + e(s.brief.resumo) + '</summary><div class="collapse-content">' + seuDia(s, true) + "</div></details>";
        return B.moldura(c, "inicio", cab(s) + (vazio(c) ? primeiraVez() : '<div class="flex flex-col gap-4">' + faixa +
          '<div class="grid lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] gap-4">' + precisa(s, { max: 6 }) + '<div class="flex flex-col gap-4">' + numeros(s, false) + objetivos(s, true) + "</div></div>" +
          '<div class="grid md:grid-cols-2 gap-4">' + foco(s) + '<div class="self-center">' + sozinho(s) + "</div></div></div>"));
      } }
    }
  });
})();
