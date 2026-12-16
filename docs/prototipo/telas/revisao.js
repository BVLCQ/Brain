// Revisão e o que gira em volta dela. Regras: E-09 (uma fila só, mesma anatomia para todo item), D-08 (lote só para
// propostas, nunca para portas, um evento por item), D-09 (pergunta com fio de conversa; Auto-sync pergunta mas nunca
// responde), D-10 (silêncio e tempo esgotado nunca aprovam), ADR-0003 e D-04/D-06/H-06/R7 (os cinco portões),
// D-01/D-02/D-03/G-07/G-08 (o que o agente fez sozinho, com evidência e Desfazer), K-04/O-02/I-07 (Perguntar ao Brain
// é uma conversa; cada parte da resposta traz a perna e a fonte; "Não consta" é resposta válida), Q-01 (o Brain nunca
// entra no Google: as portas saem pelo agente). Fora daqui: Mensagens (J-02) e a área Time (I-01).
// Telas: revisao, pergunta (pergunta/ASK-0001), portoes, sozinho, perguntar. Prefixo das ações e dados: rv_.
(function () {
  "use strict";
  var e = Proto.esc;

  Object.assign(window.DADOS_INICIAIS, {
    // Itens da fila que vêm de outros registros (duplicadas, G-08) e de extensões (Drive J-08, Portfólio ICE).
    // Cada um só aparece enquanto o registro dele existe e a extensão dele está ligada.
    rv_fila_extra: [
      { id: "TASK-0013", registro: "TASK-0011", tipo: "duplicada", portao: "confirmar", sem_link: true, idade: "há 1 h",
        titulo: "“Orçamento de exaustão da galeria” parece TASK-0011",
        texto: "O agente abriu TASK-0013 a partir do e-mail do Caio-demo. Ela parece “Pedir três orçamentos de exaustão” (0,86 de semelhança).",
        evidencia: "TASK-0011", prov: "observado", efeito: "TASK-0013 entra em TASK-0011; dá para desfazer em Atividade" },
      { id: "OPP-0004", registro: "OPP-0004", tipo: "drive", extensao: "opportunity_drive", portao: "exato", idade: "há 3 h",
        titulo: "Fechar a pasta de “Cardápio digital no balcão”",
        texto: "Você pediu para descartar esta oportunidade. A porta do Drive move a pasta dela para a lixeira (J-08).",
        porta: "Porta 3 · Pastas no Drive", destino: "Google Drive, pelo seu agente", digest: "9c1e77b0",
        payload: ["mover a pasta “OPP-0004 · Cardápio digital no balcão” para a lixeira do Drive", "recuperável por 30 dias na lixeira"] },
      { id: "OPP-0002", registro: "OPP-0002", tipo: "portfolio", extensao: "opportunities", portao: "confirmar", idade: "ontem",
        titulo: "Pontuar “Planilha de pedidos antecipados”",
        texto: "O agente sugere I4 C3 E4: encomendas anotadas em papel se perdem, e a planilha sai em uma tarde.",
        evidencia: "SRC-0029", prov: "observado", efeito: "OPP-0002 ganha ICE 4 · 3 · 4 (sugerido, em rosa até você confirmar)" }
    ],
    rv_conversas: {
      "ASK-0001": [
        { quem: "agente", hora: "ontem 18:12", texto: "Na vistoria, o Caio-demo diz “o empreiteiro vai ter que ver isso”. Ele é o empreiteiro da reforma: falava de si mesmo ou de outra pessoa?" },
        { quem: "voce", hora: "ontem 18:40", texto: "Acho que falava do empreiteiro da obra vizinha, não dele." },
        { quem: "agente", hora: "hoje 08:55", texto: "Então crio uma pessoa nova, “empreiteiro da obra vizinha”, ligada só à SRC-0024? Se souber o nome, escolha “É outra pessoa” e diga quem é." }
      ]
    },
    rv_respondidas: {},
    rv_portoes: { digest: "4b7a0d12", feitos: {} },
    // O fechamento rico (D-02) e o sinal forte (D-01, G-07) de cada ação de dados.js → sozinho.
    rv_sozinho_detalhe: {
      "AUTO-1": { sinal: 0, fonte: "Quadro da equipe", prov: "observado", registro: "TASK-0006",
        como: "o Heitor-demo conferiu a entrega de terça e moveu o card para Feito", resultado: "farinha recebida e conferida, sem faltas", conquista: null },
      "AUTO-2": { sinal: 1, fonte: "Repositórios Git", ext: "git_repos", prov: "observado", registro: "PROJ-3.1",
        como: "o PR do manual foi revisado pela Marina-demo e mesclado", resultado: "Manual de rotinas v1: 14 páginas, 6 rotinas", conquista: "WIN-0001" }
    },
    rv_ask: ["Por que trocamos a esquina pela galeria?"],
    // Perguntar ao Brain › B: as conversas antigas ficam guardadas (o dono, 2026-12-15), mais recentes primeiro.
    // quando = dias a partir de hoje. A conversa aberta continua em rv_ask; o título dela, se você renomeou, em rv_ask_titulo.
    rv_sessoes: [
      { id: "S-4", titulo: "Cardápio travado", perguntas: ["Por que o cardápio está travado?"], quando: -1 },
      { id: "S-3", titulo: "Forno a lenha ou elétrico", perguntas: ["Por que o forno vai ser a lenha?"], quando: -2 },
      { id: "S-2", titulo: "Pendências do Caio-demo", perguntas: ["O que o Caio-demo me deve?", "E o orçamento da reforma, venceu?"], quando: -5 },
      { id: "S-1", titulo: "Custo da farinha", perguntas: ["Quanto custou a farinha em outubro?"], quando: -9 }
    ],
    rv_ask_titulo: null,
    rv_sessao_apagada: null
  });
  // "Ver tudo vazio" também esvazia as sessões guardadas.
  if (window.LISTAS_ESVAZIAVEIS && window.LISTAS_ESVAZIAVEIS.indexOf("rv_sessoes") < 0) window.LISTAS_ESVAZIAVEIS.push("rv_sessoes");

  // ---------- comuns ----------
  function vazio(c) { return c.estado.sessao.pessoa_id === "primeira-vez"; }
  function norm(t) { return String(t || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, ""); }
  function existe(s, cod) {
    cod = String(cod || ""); var p = cod.split("-")[0], tem = function (l) { return (s[l] || []).some(function (x) { return x.id === cod; }); };
    if (p === "TASK") return tem("tarefas");
    if (p === "SRC") return tem("documentos");
    if (p === "DEC") return tem("decisoes");
    if (p === "WIN") return tem("conquistas");
    if (p === "OPP") return tem("oportunidades");
    if (p === "GOAL") return tem("objetivos");
    if (p === "PROJ") return (s.projetos || []).some(function (x) { return x.id === cod.split(".")[0]; });
    return p === "ASK" || p === "PROP" || p === "FOCUS";
  }
  function rotaDe(cod) {
    var p = String(cod).split("-")[0];
    if (p === "TASK") return "#/tarefa/" + cod;
    if (p === "SRC") return "#/leitor/" + cod;
    if (p === "OPP") return "#/oportunidade/" + cod;
    if (p === "GOAL") return "#/goal/" + cod;
    if (p === "PROJ") return "#/goal/" + B.objetivoDoProjeto(String(cod).split(".")[0]);
    if (p === "ASK") return "#/pergunta/" + cod;
    if (p === "DEC") return "#/decisoes";
    if (p === "WIN") return "#/conquistas";
    return "#/revisao";
  }
  // Código como chip: vira link só quando o registro existe (um código apagado ou de fora não leva a uma tela vazia).
  function cod(s, c, semLink) {
    if (!c) return "";
    if (semLink || !existe(s, c)) return '<span class="badge badge-sm badge-ghost font-mono">' + e(c) + "</span>";
    return '<a class="badge badge-sm badge-ghost font-mono cursor-pointer" data-ir="' + e(rotaDe(c)) + '">' + e(c) + "</a>";
  }
  function tituloDe(s, c) {
    var achar = function (l) { return (s[l] || []).find(function (x) { return x.id === c; }); };
    var x = achar("documentos") || achar("tarefas") || achar("decisoes") || achar("oportunidades") || achar("conquistas");
    if (x) return x.titulo;
    var ent = null; (s.projetos || []).forEach(function (p) { (p.entregaveis || []).forEach(function (d) { if (d.id === c) ent = d; }); });
    return ent ? ent.titulo : "";
  }
  function hora(h) { var H = Math.floor(h), m = Math.round((h - H) * 60); if (m === 60) { H++; m = 0; } return String(H).padStart(2, "0") + ":" + String(m).padStart(2, "0"); }
  function cartaoVazio(titulo, texto, acoes) {
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">' + e(titulo) + "</h2><p>" + e(texto) + '</p><div class="flex flex-wrap gap-2">' + (acoes || "") + "</div></div></section>";
  }
  function fundoInicio(c) {
    var t = Proto.telas.inicio;
    if (!t) return B.moldura(c, "inicio", B.cabecalho("Início", "Hoje, " + B.data(0) + "."));
    var k = (window.ESCOLHAS || {}).inicio || t.recomendada;
    // Recortado na largura da tela: se o fundo vazar para o lado, o painel por cima não pode ficar mais largo que o celular.
    return '<div class="overflow-x-clip">' + (t.alternativas[k] || t.alternativas[Object.keys(t.alternativas)[0]]).render(c) + "</div>";
  }

  // ---------- a fila ----------
  var GRUPOS = [["proposta", "Propostas", null], ["pergunta", "Perguntas", null], ["duplicada", "Duplicadas", null],
    ["foco", "Foco", "focus"], ["drive", "Drive", "opportunity_drive"], ["portfolio", "Portfólio", "opportunities"]];
  var ROTULO = { proposta: "proposta", pergunta: "pergunta", duplicada: "duplicadas", foco: "porta · foco", drive: "porta · Drive", portfolio: "ICE sugerido" };
  function todosItens(s) {
    var ids = (s.revisao || []).map(function (it) { return it.id; });
    var extra = (s.rv_fila_extra || []).filter(function (it) { return existe(s, it.registro) && ids.indexOf(it.id) < 0; });
    return (s.revisao || []).concat(extra);
  }
  function fila(s) { return todosItens(s).filter(function (it) { return B.ligada(it.extensao); }); }
  function guardados(s) { return todosItens(s).filter(function (it) { return !B.ligada(it.extensao); }); }
  function visiveis(c) { var f = fila(c.estado); return c.query.tipo ? f.filter(function (it) { return it.tipo === c.query.tipo; }) : f; }
  function atual(c, lista) { return lista.find(function (it) { return it.id === c.query.item; }) || lista[0] || null; }
  function rotaRev(q, extra) {
    var partes = [];
    if (q.tipo) partes.push("tipo=" + encodeURIComponent(q.tipo));
    Object.keys(extra || {}).forEach(function (k) { partes.push(k + "=" + encodeURIComponent(extra[k])); });
    return "#/revisao" + (partes.length ? "?" + partes.join("&") : "");
  }
  function rotaItem(c, it) { return rotaRev(c.query, { item: it.id, manter_rolagem: 1 }); }
  function destino(it) { return it.destino || (it.tipo === "foco" ? "Google Agenda, pelo seu agente" : "fora da máquina, pelo seu agente"); }
  function linhasPayload(s, it) {
    if (it.tipo === "foco") return ((s.foco && s.foco.blocos) || []).map(function (b) {
      var t = (s.tarefas || []).find(function (x) { return x.id === b.tarefa; });
      return B.data(b.dia) + "  " + hora(b.inicio) + "–" + hora(b.fim) + "  " + b.tarefa + (t ? " · " + t.titulo : "");
    });
    return it.payload || [];
  }

  function chips(c) {
    var f = fila(c.estado), on = c.query.tipo || "";
    var lista = [["", "Todas", f.length, null]].concat(GRUPOS.filter(function (g) { return B.ligada(g[2]) && (!g[2] || f.some(function (it) { return it.tipo === g[0]; })); })
      .map(function (g) { return [g[0], g[1], f.filter(function (it) { return it.tipo === g[0]; }).length, g[2]]; }));
    return '<div class="flex flex-wrap gap-1 mb-3" role="group" aria-label="Filtrar por tipo">' + lista.map(function (g) {
      return '<a class="btn btn-xs ' + (g[0] === on ? "btn-neutral" : "btn-soft") + (g[3] ? " border-dashed border-base-300" : "") + '" data-ir="' + e(g[0] ? "#/revisao?tipo=" + g[0] : "#/revisao") + '"' +
        (g[3] ? ' title="tipo registrado por uma extensão"' : "") + ">" + e(g[1]) + ' <span class="opacity-70">' + g[2] + "</span></a>";
    }).join("") + "</div>";
  }
  function codItem(it) { return it.tipo === "pergunta" ? B.chip(it.id) : '<span class="badge badge-sm badge-ghost font-mono">' + e(it.id) + "</span>"; }
  function cabItem(it) {
    var cor = it.portao === "exato" ? "badge-info" : it.tipo === "pergunta" ? "badge-warning" : "badge-neutral";
    return '<div class="flex flex-wrap items-center gap-2"><span class="badge badge-sm badge-soft ' + cor + '">' + e(ROTULO[it.tipo] || it.tipo) + "</span>" + codItem(it) +
      '<span class="font-semibold">' + e(it.titulo) + "</span>" + B.prov(it.prov) + (it.idade ? '<span class="text-xs text-muted ml-auto">' + e(it.idade) + "</span>" : "") + "</div>";
  }
  function rejeitar(it) {
    return '<details class="dropdown" id="rv-rej-' + e(it.id) + '"><summary class="btn btn-ghost btn-sm">Rejeitar ' + B.kbd("x") + "</summary>" +
      '<form class="dropdown-content z-10 card card-sm bg-base-100 border border-base-300 shadow w-72 p-3 flex flex-col gap-2" data-acao="rv_rejeitar" data-id="' + e(it.id) + '">' +
      '<label class="text-xs text-muted" for="rv-motivo-' + e(it.id) + '">Motivo (o agente aprende com ele)</label><input id="rv-motivo-' + e(it.id) + '" name="motivo" class="input input-sm w-full" autocomplete="off">' +
      '<button class="btn btn-sm">Rejeitar com este motivo</button></form></details>';
  }
  function payloadHtml(s, it) {
    return '<div class="flex flex-col gap-1"><p class="text-xs text-muted">' + e(it.porta) + " · destino: " + e(destino(it)) + ' · digest <span class="font-mono">' + e(it.digest) + "</span></p>" +
      '<pre class="bg-base-200 border border-base-300 rounded-box p-3 text-xs font-mono whitespace-pre-wrap">' + linhasPayload(s, it).map(function (l) { return e(l); }).join("\n") + "</pre>" +
      '<p class="text-xs text-muted">Você aprova exatamente isto. Editar cancela a aprovação e cria um rascunho novo. Portas nunca entram em lote.</p></div>';
  }
  function acoesItem(s, it) {
    var abrir = it.evidencia ? '<a class="btn btn-ghost btn-sm" data-ir="' + e(rotaDe(it.evidencia)) + '">Abrir evidência</a>' : "";
    if (it.tipo === "pergunta") {
      return '<form class="flex flex-col gap-2" data-acao="rv_responder" data-id="' + e(it.id) + '">' + (it.opcoes || []).map(function (o, i) {
        return '<label class="label"><input type="radio" class="radio radio-sm" name="resposta" value="' + e(o) + '"' + (i === 0 ? " checked" : "") + "> " + e(o) + "</label>";
      }).join("") + '<input name="detalhe" class="input input-sm w-full max-w-sm" placeholder="Se for outra pessoa, diga quem" autocomplete="off">' +
        '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm">Responder ' + B.kbd("r") + '</button><a class="btn btn-ghost btn-sm" data-ir="#/pergunta/' + e(it.id) + '">Abrir a conversa</a></div></form>';
    }
    if (it.portao === "exato") {
      return '<div class="flex flex-wrap items-start gap-2"><form data-acao="rv_aprovar_porta" data-id="' + e(it.id) + '"><input type="hidden" name="digest" value="' + e(it.digest) + '">' +
        '<button class="btn btn-primary btn-sm">Aprovar este payload</button></form><button class="btn btn-ghost btn-sm" data-acao="rv_editar_porta" data-id="' + e(it.id) + '">Editar ' + B.kbd("e") + "</button>" + rejeitar(it) + "</div>";
    }
    if (it.tipo === "duplicada") {
      return '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="rv_unir" data-id="' + e(it.id) + '">Unir</button><button class="btn btn-ghost btn-sm" data-acao="rv_manter" data-id="' + e(it.id) + '">Manter as duas</button>' + abrir + "</div>";
    }
    if (it.tipo === "portfolio") {
      return '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="rv_aceitar" data-id="' + e(it.id) + '">Confirmar ' + B.kbd("a") + '</button><a class="btn btn-ghost btn-sm" data-ir="' + e(rotaDe(it.registro)) + '">Ajustar</a>' + rejeitar(it) + "</div>";
    }
    return '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="rv_aceitar" data-id="' + e(it.id) + '">Aceitar ' + B.kbd("a") + "</button>" + rejeitar(it) + abrir + "</div>";
  }
  function acaoCurta(c, it) {
    if (it.tipo === "pergunta") return '<a class="btn btn-ghost btn-xs" data-ir="#/pergunta/' + e(it.id) + '">Responder</a>';
    if (it.portao === "exato") return '<a class="btn btn-ghost btn-xs" data-ir="' + e(rotaItem(c, it)) + '">Ver payload</a>';
    if (it.tipo === "duplicada") return '<button class="btn btn-ghost btn-xs" data-acao="rv_unir" data-id="' + e(it.id) + '">Unir</button>';
    return '<button class="btn btn-ghost btn-xs" data-acao="rv_aceitar" data-id="' + e(it.id) + '">' + (it.tipo === "portfolio" ? "Confirmar" : "Aceitar") + "</button>";
  }
  // A anatomia única (spec/04 §5): tipo, código, título, por que está aqui, evidência com proveniência, efeito, ações.
  function anatomia(s, it) {
    var ev = it.evidencia ? '<p class="text-sm"><span class="text-muted">Evidência:</span> ' + cod(s, it.evidencia) + " " + e(tituloDe(s, it.evidencia)) + " " + B.prov(it.prov || "observado") + "</p>" : "";
    var efeito = it.portao === "exato" ? payloadHtml(s, it) : it.efeito ? '<p class="text-sm"><span class="text-muted">Se aceitar:</span> ' + e(it.efeito) + "</p>" : "";
    return '<div class="flex flex-col gap-3">' + cabItem(it) + '<div><p class="text-xs uppercase tracking-wider text-muted mb-1">Por que está aqui</p><p>' + e(it.texto) + "</p></div>" + ev + efeito + acoesItem(s, it) + "</div>";
  }
  function caixa(it) {
    return it.lote ? '<input type="checkbox" class="checkbox checkbox-sm" form="rv-lote" name="sel_' + e(it.id) + '" id="rv-sel-' + e(it.id) + '" aria-label="Selecionar ' + e(it.id) + ' para aceitar em lote">'
      : '<span class="inline-block w-5" title="Só propostas entram em lote (D-08)"></span>';
  }
  function barraLote(lista) {
    var n = lista.filter(function (it) { return it.lote; }).length;
    if (!n) return "";
    return '<div class="flex flex-wrap items-center gap-2 rounded-box border border-base-300 bg-base-100 px-3 py-2 mb-3"><form id="rv-lote" data-acao="rv_lote" class="contents"><button class="btn btn-sm">Aceitar selecionadas</button></form>' +
      '<button class="btn btn-ghost btn-sm" data-acao="rv_lote" data-todos="1">Aceitar todas as propostas (' + n + ")</button>" +
      '<span class="text-xs text-muted">Lote só para propostas (D-08), um evento por item. Portas nunca entram em lote.</span></div>';
  }
  function notaGuardados(s) {
    var g = guardados(s); if (!g.length) return "";
    return '<div class="alert alert-soft alert-info text-sm mt-3"><span>' + g.length + (g.length === 1 ? " item de uma extensão desligada está guardado" : " itens de extensões desligadas estão guardados") +
      (g.length === 1 ? ": volta como estava quando você religar." : ": voltam como estavam quando você religar.") + "</span><a class=\"btn btn-ghost btn-xs\" data-ir=\"#/ext-instaladas\">Extensões</a></div>";
  }
  function teclas() {
    return '<p class="hidden lg:flex flex-wrap gap-3 text-xs text-muted mt-4">' + [["j / k", "navegar"], ["a", "aceitar"], ["x", "rejeitar"], ["r", "responder"], ["Space", "selecionar propostas (no app; no protótipo, Espaço escolhe a versão)"]].map(function (k) {
      return "<span><kbd class=\"kbd kbd-xs\">" + e(k[0]) + "</kbd> " + e(k[1]) + "</span>";
    }).join("") + "<span>Silêncio e tempo esgotado nunca aprovam.</span></p>";
  }
  function cabRev(c) {
    var n = vazio(c) ? 0 : fila(c.estado).length;
    return B.cabecalho("Revisão", n ? n + (n === 1 ? " item espera" : " itens esperam") + " uma decisão sua. O agente só propõe e pergunta; nunca aprova." : "O único lugar de decisões: propostas, perguntas e portas.");
  }
  // Primeira vez, fila vazia, ou um filtro sem itens: cada caso ensina o próximo passo.
  function semItens(c) {
    if (vazio(c)) return cartaoVazio("Sua fila está vazia porque o Brain ainda não leu nada", "Quando o agente processar a primeira reunião ou documento, as propostas e perguntas chegam aqui, uma decisão por item.", '<a class="btn btn-primary btn-sm" data-ir="#/wz-inicio">Continuar a configuração</a>');
    if (!fila(c.estado).length) return cartaoVazio("✓ Nada esperando você", "O agente propõe e pergunta aqui; ele nunca aprova sozinho. O que ele fez sem perguntar fica em “O que o agente fez sozinho”, com Desfazer.", '<a class="btn btn-sm" data-ir="#/sozinho">Ver o que o agente fez sozinho</a>') + notaGuardados(c.estado);
    if (!visiveis(c).length) return chips(c) + cartaoVazio("Nenhum item deste tipo", "Os outros itens da fila continuam lá.", '<a class="btn btn-sm" data-ir="#/revisao">Ver todas</a>');
    return null;
  }
  function paginaRev(c, corpo, largura) { return B.moldura(c, "revisao", cabRev(c) + corpo, { largura: largura || "max-w-6xl" }); }
  // Cada versão começa daqui: sem itens, a mesma página de vazio para todas.
  function seVazia(c) { var nada = semItens(c); return nada ? paginaRev(c, nada, "max-w-4xl") : null; }

  var REV = {
    a: function (c) {
      var vz = seVazia(c); if (vz) return vz;
      var s = c.estado, lista = visiveis(c), at = atual(c, lista);
      return paginaRev(c, chips(c) + barraLote(lista) + '<ul class="flex flex-col gap-2">' + lista.map(function (it) {
        if (it === at) return '<li class="card bg-base-100 border border-primary/40"><div class="card-body gap-3 p-4"><div class="flex gap-3">' + caixa(it) + '<div class="flex-1 min-w-0">' + anatomia(s, it) + "</div></div></div></li>";
        return '<li class="flex flex-wrap items-center gap-2 rounded-box border border-base-300 bg-base-100 px-3 py-2">' + caixa(it) +
          '<a class="flex-1 min-w-0 cursor-pointer flex flex-wrap items-center gap-2" data-ir="' + e(rotaItem(c, it)) + '"><span class="badge badge-sm badge-soft">' + e(ROTULO[it.tipo] || it.tipo) + '</span><span class="font-mono text-xs">' + e(it.id) + '</span><span class="truncate">' + e(it.titulo) + "</span></a>" + acaoCurta(c, it) + "</li>";
      }).join("") + "</ul>" + notaGuardados(s) + teclas(), "max-w-4xl");
    },
    b: function (c) {
      var vz = seVazia(c); if (vz) return vz;
      var s = c.estado, lista = visiveis(c), at = atual(c, lista);
      var esquerda = '<ul class="menu w-full bg-base-100 border border-base-300 rounded-box p-1 gap-0.5">' + lista.map(function (it) {
        return '<li><div class="flex items-center gap-2 ' + (it === at ? "menu-active" : "") + '">' + caixa(it) + '<a class="flex-1 min-w-0 flex flex-col cursor-pointer" data-ir="' + e(rotaItem(c, it)) + '"><span class="text-xs opacity-70">' + e(ROTULO[it.tipo] || it.tipo) + " · " + e(it.id) + '</span><span class="truncate">' + e(it.titulo) + "</span></a></div></li>";
      }).join("") + "</ul>";
      var direita = '<section class="card bg-base-100 border border-base-300"><div class="card-body p-4">' + (at ? anatomia(s, at) : "") + "</div></section>";
      return paginaRev(c, chips(c) + barraLote(lista) + '<div class="grid gap-4 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.5fr)] items-start">' + esquerda + direita + "</div>" + notaGuardados(s) + teclas(), "max-w-7xl");
    },
    c: function (c) {
      var vz = seVazia(c); if (vz) return vz;
      var s = c.estado, lista = visiveis(c), at = atual(c, lista), i = lista.indexOf(at);
      var ant = lista[i - 1], prox = lista[i + 1];
      var nav = '<div class="flex items-center gap-2 mb-3"><span class="text-sm text-muted flex-1">' + (i + 1) + " de " + lista.length + "</span>" +
        '<a class="btn btn-sm' + (ant ? "" : " btn-disabled") + '"' + (ant ? ' data-ir="' + e(rotaItem(c, ant)) + '"' : "") + ">← Anterior " + B.kbd("k") + "</a>" +
        '<a class="btn btn-sm' + (prox ? "" : " btn-disabled") + '"' + (prox ? ' data-ir="' + e(rotaItem(c, prox)) + '"' : "") + ">Próximo " + B.kbd("j") + " →</a></div>";
      var lote = lista.filter(function (it) { return it.lote; }).length;
      var resto = lista.filter(function (it) { return it !== at; }).slice(0, 5);
      return paginaRev(c, chips(c) + nav + '<progress class="progress progress-primary w-full mb-3" value="' + (i + 1) + '" max="' + lista.length + '"></progress>' +
        '<section class="card bg-base-100 border border-base-300"><div class="card-body p-5">' + anatomia(s, at) + "</div></section>" +
        (resto.length ? '<p class="text-xs uppercase tracking-wider text-muted mt-5 mb-1">Depois deste</p><ul class="flex flex-col">' + resto.map(function (it) {
          return '<li><a class="flex gap-2 py-1 text-sm cursor-pointer link-hover" data-ir="' + e(rotaItem(c, it)) + '"><span class="font-mono text-xs text-muted">' + e(it.id) + "</span>" + e(it.titulo) + "</a></li>";
        }).join("") + "</ul>" : "") +
        (lote ? '<div class="flex flex-wrap items-center gap-2 mt-4"><button class="btn btn-ghost btn-sm" data-acao="rv_lote" data-todos="1">Aceitar todas as propostas (' + lote + ')</button><span class="text-xs text-muted">Lote só para propostas (D-08).</span></div>' : "") +
        notaGuardados(s) + teclas(), "max-w-3xl");
    },
    d: function (c) {
      var vz = seVazia(c); if (vz) return vz;
      var s = c.estado, lista = visiveis(c), at = c.query.item ? atual(c, lista) : null;
      var linhas = lista.map(function (it) {
        var linha = '<tr class="' + (it === at ? "bg-base-200" : "") + '"><td>' + caixa(it) + '</td><td><span class="badge badge-sm badge-soft">' + e(ROTULO[it.tipo] || it.tipo) + '</span></td><td class="font-mono text-xs">' + e(it.id) + "</td>" +
          '<td><a class="cursor-pointer link-hover" data-ir="' + e(rotaItem(c, it)) + '">' + e(it.titulo) + '</a></td><td class="text-sm text-muted">' + e(it.portao === "exato" ? "payload exato · " + it.digest : it.efeito || "—") + "</td>" +
          "<td>" + (it.evidencia ? cod(s, it.evidencia) : "") + "</td><td>" + acaoCurta(c, it) + "</td></tr>";
        if (it === at) linha += '<tr><td colspan="7" class="bg-base-200"><div class="p-2">' + anatomia(s, it) + "</div></td></tr>";
        return linha;
      }).join("");
      return paginaRev(c, chips(c) + barraLote(lista) + '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th></th><th>Tipo</th><th>Código</th><th>Título</th><th>Se aceitar</th><th>Evidência</th><th></th></tr></thead><tbody>' + linhas + "</tbody></table></div>" +
        '<p class="text-xs text-muted mt-2">Clique no título para ver o item inteiro, com evidência e ações.</p>' + notaGuardados(s) + teclas(), "max-w-7xl");
    },
    e: function (c) {
      var vz = seVazia(c); if (vz) return vz;
      var s = c.estado, lista = visiveis(c);
      var secoes = [["Propostas", function (it) { return it.tipo === "proposta"; }, "Dá para aceitar em lote."],
        ["Perguntas", function (it) { return it.tipo === "pergunta"; }, "O agente aplica a resposta na próxima rodada."],
        ["Duplicadas", function (it) { return it.tipo === "duplicada"; }, "Unir dá para desfazer."],
        ["Portas", function (it) { return it.portao === "exato"; }, "Uma a uma, com o payload exato. Nunca em lote."],
        ["De extensões", function (it) { return it.tipo === "portfolio"; }, "Mesma anatomia e mesmo portão; extensão nunca aprova sozinha."]];
      return paginaRev(c, chips(c) + secoes.map(function (sec) {
        var its = lista.filter(sec[1]); if (!its.length) return "";
        var loteN = its.filter(function (it) { return it.lote; }).length;
        return '<section class="mb-6"><div class="flex flex-wrap items-center gap-2 mb-2"><h2 class="text-lg font-semibold">' + e(sec[0]) + ' <span class="badge badge-sm">' + its.length + '</span></h2><span class="text-xs text-muted flex-1">' + e(sec[2]) + "</span>" +
          (loteN > 1 ? '<button class="btn btn-sm" data-acao="rv_lote" data-todos="1">Aceitar as ' + loteN + " propostas</button>" : "") + "</div>" +
          '<div class="grid gap-3 md:grid-cols-2">' + its.map(function (it) { return '<article class="card bg-base-100 border border-base-300"><div class="card-body p-4">' + anatomia(s, it) + "</div></article>"; }).join("") + "</div></section>";
      }).join("") + notaGuardados(s) + teclas(), "max-w-6xl");
    }
  };

  Proto.tela("revisao", {
    titulo: "Revisão",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Lista com o item atual aberto", porque: "Você desce a fila com j/k e só o item do cursor abre por inteiro; os outros ficam numa linha com a ação rápida.", render: REV.a },
      b: { nome: "Lista e detalhe lado a lado", porque: "A fila inteira à esquerda e o item escolhido à direita, com evidência e payload: dá para decidir sem perder o lugar na fila.", render: REV.b },
      c: { nome: "Um item por vez", porque: "Para zerar a fila de manhã: uma decisão na tela, anterior e próximo, e o que vem depois logo abaixo.", render: REV.c },
      d: { nome: "Tabela densa", porque: "Todos os itens numa tabela com o efeito de cada um; abre a linha só quando precisa ver a evidência ou o payload.", render: REV.d },
      e: { nome: "Separada por tipo", porque: "Propostas, perguntas, duplicadas e portas em blocos próprios, cada bloco com a regra dele (lote só nas propostas).", render: REV.e }
    }
  });

  // ---------- ações da fila ----------
  function acharItem(s, id) {
    var i = (s.revisao || []).findIndex(function (x) { return x.id === id; });
    if (i >= 0) return { lista: s.revisao, i: i, item: s.revisao[i] };
    var j = (s.rv_fila_extra || []).findIndex(function (x) { return x.id === id; });
    return j >= 0 ? { lista: s.rv_fila_extra, i: j, item: s.rv_fila_extra[j] } : null;
  }
  function tirar(a) { a.lista.splice(a.i, 1); }
  Proto.acao("rv_aceitar", function (s, d) {
    var a = acharItem(s, d.id); if (!a) return {};
    var it = a.item;
    if (it.portao === "exato") return { aviso: "Porta se aprova item a item, com o payload exato: confira o que vai sair e use “Aprovar este payload”.", tipo: "erro" };
    if (it.portao === "responder") return { aviso: "Pergunta se responde: escolha uma opção.", tipo: "erro" };
    if (a.lista === s.revisao) return Proto.acoes.aceitar(s, { id: it.id });
    tirar(a);
    if (it.tipo === "portfolio") { var o = (s.oportunidades || []).find(function (x) { return x.id === it.registro; }); if (o) { o.i = 4; o.c = 3; o.e = 4; o.sugerida = false; } }
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Aceitou " + it.id, detalhe: it.efeito || it.titulo });
    return { aviso: it.id + " aceito · Desfazer em Atividade" };
  });
  Proto.acao("rv_rejeitar", function (s, d) {
    if (!d.motivo || !d.motivo.trim()) return { aviso: "Diga o motivo: rejeitar sempre guarda o porquê, e o agente aprende com ele.", tipo: "erro" };
    var a = acharItem(s, d.id); if (!a) return {};
    tirar(a);
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Rejeitou " + a.item.id, detalhe: "motivo: " + d.motivo.trim() });
    return { aviso: a.item.id + " rejeitado · Desfazer em Atividade" };
  });
  Proto.acao("rv_lote", function (s, d) {
    var abertos = todosItens(s).filter(function (it) { return B.ligada(it.extensao); });
    var ids = d.todos ? abertos.filter(function (it) { return it.lote; }).map(function (it) { return it.id; })
      : Object.keys(d).filter(function (k) { return k.indexOf("sel_") === 0; }).map(function (k) { return k.slice(4); });
    if (!ids.length) return { aviso: "Selecione ao menos uma proposta (Space marca a do cursor).", tipo: "erro" };
    var portas = ids.filter(function (id) { var a = acharItem(s, id); return a && a.item.portao === "exato"; });
    if (portas.length) return { aviso: "Portas nunca entram em lote (D-08): aprove " + portas.join(", ") + " sozinha, com o payload exato.", tipo: "erro" };
    var feitos = 0;
    ids.forEach(function (id) { var a = acharItem(s, id); if (a && a.item.lote) { Proto.acoes.aceitar(s, { id: id }); feitos++; } });
    var ficaram = abertos.filter(function (it) { return it.portao === "exato"; }).map(function (it) { return it.id; });
    return { aviso: feitos + (feitos === 1 ? " proposta aceita" : " propostas aceitas") + ", um evento por item." + (d.todos && ficaram.length ? " " + ficaram.join(" e ") + " ficaram: portas nunca entram em lote." : "") };
  });
  var DIGESTS = ["4b7a0d12", "e19c3f70", "7d02ab58", "c5e8914f", "9c1e77b0", "2f6d4a91"];
  function proximoDigest(d) { return DIGESTS[(DIGESTS.indexOf(d) + 1) % DIGESTS.length]; }
  Proto.acao("rv_aprovar_porta", function (s, d) {
    var a = acharItem(s, d.id); if (!a) return {};
    var it = a.item;
    if (it.portao !== "exato") return { aviso: "Este item não é uma porta.", tipo: "erro" };
    if (d.digest !== it.digest) return { aviso: "O payload mudou depois que você abriu (digest novo " + it.digest + "). Confira de novo e aprove.", tipo: "erro" };
    tirar(a);
    if (it.tipo === "foco" && s.foco) s.foco.situacao = "aprovado";
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Aprovou " + it.id + " (digest " + it.digest + ")", detalhe: "via: ui · " + (it.tipo === "foco" ? "o seu agente escreve os eventos no calendário" : "o seu agente move a pasta no Drive") });
    return { aviso: it.id + " aprovado com o payload exato · o agente executa" };
  });
  Proto.acao("rv_editar_porta", function (s, d) {
    var a = acharItem(s, d.id); if (!a) return {};
    var it = a.item, velho = it.digest;
    it.digest = proximoDigest(velho);
    if (it.tipo === "foco" && s.foco && s.foco.blocos && s.foco.blocos[2]) { var b = s.foco.blocos[2]; b.inicio = b.inicio >= 15 ? 9 : b.inicio + 1; b.fim = b.inicio + 1; }
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Editou o rascunho de " + it.id, detalhe: "a aprovação do digest " + velho + " não vale mais · digest novo " + it.digest });
    return { aviso: "Rascunho novo (digest " + it.digest + "): confira o payload e aprove de novo" };
  });
  Proto.acao("rv_unir", function (s, d) {
    var a = acharItem(s, d.id); if (!a) return {};
    tirar(a);
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Uniu " + a.item.id + " em " + a.item.registro, detalhe: "duplicadas · dá para desfazer" });
    return { aviso: a.item.id + " unida em " + a.item.registro + " · Desfazer em Atividade" };
  });
  Proto.acao("rv_manter", function (s, d) {
    var a = acharItem(s, d.id); if (!a) return {};
    tirar(a);
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Manteve " + a.item.id + " e " + a.item.registro + " separadas", detalhe: "não são a mesma tarefa" });
    return { aviso: "As duas tarefas continuam separadas" };
  });

  // ---------- pergunta com conversa (D-09) ----------
  var REPLICAS = ["Anotado. Quando você escolher uma opção, eu aplico na próxima rodada e gravo como apliquei.",
    "Entendi. Se ajudar, o trecho exato da SRC-0024 está em Evidência, com as menções marcadas.",
    "Certo. Não vou adivinhar: nenhum registro muda até você responder."];
  Proto.acao("rv_mensagem", function (s, d) {
    if (!d.texto || !d.texto.trim()) return { aviso: "Escreva a mensagem para o agente", tipo: "erro" };
    s.rv_conversas = s.rv_conversas || {};
    var fio = s.rv_conversas[d.id] = s.rv_conversas[d.id] || [];
    fio.push({ quem: "voce", hora: "agora", texto: d.texto.trim() });
    var n = fio.filter(function (m) { return m.quem === "agente"; }).length;
    fio.push({ quem: "agente", hora: "agora", texto: REPLICAS[n % REPLICAS.length] });
    return { aviso: "Mensagem enviada; o agente respondeu" };
  });
  Proto.acao("rv_responder", function (s, d) {
    if (!d.resposta) return { aviso: "Escolha uma resposta", tipo: "erro" };
    var det = (d.detalhe || "").trim();
    if (/outra pessoa/i.test(d.resposta) && !det) return { aviso: "Diga quem é: escreva o nome no campo da resposta.", tipo: "erro" };
    var a = acharItem(s, d.id), item = a ? a.item : null; if (a) tirar(a);
    var texto = d.resposta + (det ? ": " + det : ""), retomou = !!d.retomar;
    s.rv_conversas = s.rv_conversas || {}; s.rv_respondidas = s.rv_respondidas || {};
    s.rv_conversas[d.id] = (s.rv_conversas[d.id] || []).concat([{ quem: "voce", hora: "agora", texto: texto }]);
    s.rv_respondidas[d.id] = { resposta: texto, retomou: retomou, item: item };
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Respondeu " + d.id, detalhe: texto + (retomou ? " · o agente retomou a sessão" : " · o agente aplica na próxima rodada") });
    return { aviso: retomou ? "Resposta enviada; o agente retomou a sessão e aplica agora" : "Resposta registrada; o agente aplica na próxima rodada", ir: d.voltar || null };
  });
  Proto.acao("rv_reabrir", function (s, d) {
    var r = (s.rv_respondidas || {})[d.id]; if (!r) return {};
    if (r.item && !s.revisao.some(function (x) { return x.id === d.id; })) s.revisao.push(r.item);
    delete s.rv_respondidas[d.id];
    (s.rv_conversas[d.id] = s.rv_conversas[d.id] || []).push({ quem: "sistema", hora: "agora", texto: "Você desfez a resposta. A pergunta voltou para a fila." });
    s.atividade.push({ hora: "agora", quem: "você", o_que: "Desfez a resposta de " + d.id, detalhe: "a pergunta voltou para a Revisão" });
    return { aviso: "Resposta desfeita; a pergunta voltou para a fila" };
  });

  function dadosPergunta(c) {
    var s = c.estado, id = c.params[0] || "ASK-0001";
    var item = (s.revisao || []).find(function (x) { return x.id === id; }) || null;
    var resp = (s.rv_respondidas || {})[id] || null;
    return { s: s, id: id, item: item, resp: resp, base: item || (resp && resp.item) || null, fio: (s.rv_conversas || {})[id] || [] };
  }
  function bolhas(p) {
    if (!p.fio.length) return '<p class="text-sm text-muted">Ainda sem conversa. Escreva abaixo se precisar dar mais contexto ao agente.</p>';
    return p.fio.map(function (m) {
      if (m.quem === "sistema") return '<p class="text-xs text-muted text-center my-2">' + e(m.texto) + "</p>";
      var eu = m.quem === "voce";
      return '<div class="chat ' + (eu ? "chat-end" : "chat-start") + '"><div class="chat-header text-xs text-muted">' + (eu ? "Você" : "Agente · Claude Code") + " · " + e(m.hora) + "</div>" +
        '<div class="chat-bubble ' + (eu ? "chat-bubble-primary" : "bg-base-100 text-base-content border border-base-300") + '">' + e(m.texto) + "</div></div>";
    }).join("");
  }
  function opcoesForm(p, voltar) {
    var it = p.item;
    return '<form class="flex flex-col gap-2" data-acao="rv_responder" data-id="' + e(p.id) + '" data-voltar="' + e(voltar || "#/revisao") + '">' + (it.opcoes || []).map(function (o, i) {
      return '<label class="label"><input type="radio" class="radio radio-sm" name="resposta" value="' + e(o) + '"' + (i === 0 ? " checked" : "") + '> <kbd class="kbd kbd-xs hidden lg:inline-flex">' + (i + 1) + "</kbd> " + e(o) + "</label>";
    }).join("") + '<input name="detalhe" class="input input-sm w-full" placeholder="Se for outra pessoa, diga quem" autocomplete="off">' +
      '<label class="label text-sm"><input type="checkbox" class="toggle toggle-sm" name="retomar" value="1" checked> e retomar a sessão do agente</label>' +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm">Responder ' + B.kbd("r") + "</button></div>" +
      '<p class="text-xs text-muted">“Retomar” aparece porque o seu agente (Claude Code) retoma sessão. Auto-sync pode perguntar, mas nunca responde (D-09).</p></form>';
  }
  function compor(p) {
    return '<form class="flex flex-col gap-2" data-acao="rv_mensagem" data-id="' + e(p.id) + '"><label class="text-xs uppercase tracking-wider text-muted" for="rv-msg">Mandar mais contexto ao agente</label>' +
      '<textarea id="rv-msg" name="texto" class="textarea w-full" rows="2" placeholder="Escreva aqui; o agente pode perguntar de volta"></textarea><div><button class="btn btn-sm">Enviar ao agente</button></div></form>';
  }
  function comoAplica() {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><h2 class="font-semibold">Como será aplicada</h2>' +
      '<p class="text-sm">O passo 0 de toda rodada do agente aplica as respostas e grava como aplicou.</p>' +
      '<p class="text-sm text-muted">Perguntas do tipo permissão nascem de uma negação registrada; regras que liberariam shell, escrita de arquivos ou rede à vontade são recusadas.</p></div></section>';
  }
  function evidenciaPergunta(p) {
    var doc = p.base && p.base.evidencia ? (p.s.documentos || []).find(function (x) { return x.id === p.base.evidencia; }) : null;
    if (!doc) return '<section class="card bg-base-100 border border-base-300"><div class="card-body p-4"><h2 class="font-semibold">Evidência</h2><p class="text-sm text-muted">O documento de origem não está mais na caixa de entrada.</p></div></section>';
    var marcar = function (t) { return e(t).replace(/o empreiteiro/gi, function (m) { return '<span class="bg-warning/20 rounded px-0.5 font-medium">' + m + "</span>"; }); };
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><div class="flex flex-wrap items-center gap-2"><h2 class="font-semibold flex-1">Evidência</h2>' + B.chip(doc.id) + B.prov("observado") + "</div>" +
      '<p class="font-medium">' + e(doc.titulo) + ' <span class="text-xs text-muted">' + e(doc.tipo) + " · " + e(B.data(doc.data)) + "</span></p>" +
      '<p class="text-xs uppercase tracking-wider text-muted">Original</p><blockquote class="border-l-2 border-base-300 pl-3 whitespace-pre-line">' + marcar(doc.original) + "</blockquote>" +
      '<p class="text-xs uppercase tracking-wider text-muted">Resumo</p><p class="text-sm">' + marcar(doc.resumo) + "</p>" +
      '<a class="link text-sm" data-ir="#/leitor/' + e(doc.id) + '">Abrir no leitor</a></div></section>';
  }
  function respondida(p) {
    return '<div class="alert alert-soft alert-success flex flex-wrap"><span class="flex-1">Respondida: “' + e(p.resp.resposta) + "” · " + (p.resp.retomou ? "o agente retomou a sessão e aplicou." : "o agente aplica na próxima rodada.") + "</span>" +
      '<button class="btn btn-sm" data-acao="rv_reabrir" data-id="' + e(p.id) + '">Desfazer a resposta</button><a class="btn btn-ghost btn-sm" data-ir="#/revisao">Voltar à Revisão</a></div>';
  }
  function cabPergunta(p) {
    var b = p.base;
    return B.cabecalho(p.id + (b ? " · " + b.titulo : ""), b ? "Pergunta do agente · evidência " + (b.evidencia || "—") + (p.resp ? " · respondida" : " · espera você") : "", '<a class="btn btn-ghost btn-sm" data-ir="#/revisao">Revisão</a>');
  }
  // Sem a pergunta: primeira vez, ou o código não existe (nunca respondida nem na fila).
  function semPergunta(c, p) {
    if (vazio(c)) return B.moldura(c, "revisao", B.cabecalho("Pergunta", "") + cartaoVazio("Nenhuma pergunta ainda", "Quando o agente tiver uma dúvida sobre o que leu, ela chega na Revisão com opções e um fio de conversa.", '<a class="btn btn-primary btn-sm" data-ir="#/wz-inicio">Continuar a configuração</a>'));
    if (!p.base) return B.moldura(c, "revisao", B.cabecalho(p.id, "") + cartaoVazio(p.id + " não está na fila", "Ou já foi respondida antes deste histórico, ou o código não existe.", '<a class="btn btn-sm" data-ir="#/revisao">Voltar à Revisão</a>'));
    return null;
  }
  function blocoPergunta(p, voltar) {
    var b = p.base;
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3 p-4"><div class="flex flex-wrap items-center gap-2">' + B.prov("observado") + '<span class="text-xs text-muted">contexto: ' + e(b.evidencia || "") + " " + e(tituloDe(p.s, b.evidencia)) + "</span></div>" +
      '<p class="text-base">' + e(b.texto) + "</p>" + (p.resp ? respondida(p) : opcoesForm(p, voltar)) + "</div></section>";
  }

  var PERG = {
    a: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="grid gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] items-start"><div class="flex flex-col gap-4">' + blocoPergunta(p) +
        '<section><p class="text-xs uppercase tracking-wider text-muted mb-2">Conversa</p>' + bolhas(p) + "</section>" + (p.resp ? "" : compor(p)) + "</div>" + comoAplica() + "</div>");
    },
    b: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var b = p.base, abre = '<div class="chat chat-start"><div class="chat-header text-xs text-muted">Agente · Claude Code · pergunta</div><div class="chat-bubble bg-base-100 text-base-content border border-base-300">' + e(b.texto) + "</div></div>";
      var rapidas = p.resp ? respondida(p) : '<div class="flex flex-col gap-2 border-t border-base-300 pt-3"><p class="text-xs uppercase tracking-wider text-muted">Responder com uma opção</p>' + opcoesForm(p) + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="flex flex-col gap-3">' + abre + bolhas(p) + rapidas + (p.resp ? "" : compor(p)) +
        '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm font-medium">Como será aplicada</summary><div class="collapse-content text-sm">O passo 0 de toda rodada do agente aplica as respostas e grava como aplicou. Perguntas do tipo permissão nascem de uma negação registrada.</div></details></div>', { largura: "max-w-2xl" });
    },
    c: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var fundo = REV.a({ estado: c.estado, params: [], query: {}, esc: c.esc, P: c.P });
      return fundo + '<dialog class="modal" open><div class="modal-box max-w-2xl flex flex-col gap-3"><div class="flex items-center gap-2"><h2 class="text-lg font-semibold flex-1">' + e(p.id + " · " + p.base.titulo) + '</h2><a class="btn btn-ghost btn-sm btn-circle" data-ir="#/revisao" aria-label="Fechar">✕</a></div>' +
        blocoPergunta(p) + '<details class="collapse collapse-arrow bg-base-200"><summary class="collapse-title text-sm font-medium">Conversa (' + p.fio.length + ')</summary><div class="collapse-content">' + bolhas(p) + "</div></details>" +
        (p.resp ? "" : compor(p)) + '<div class="modal-action"><a class="btn btn-ghost" data-ir="#/revisao">Cancelar</a></div></div><a class="modal-backdrop" data-ir="#/revisao">fechar</a></dialog>';
    },
    d: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="grid gap-4 lg:grid-cols-2 items-start"><div class="flex flex-col gap-4">' + evidenciaPergunta(p) + comoAplica() + "</div>" +
        '<div class="flex flex-col gap-4">' + blocoPergunta(p) + '<section><p class="text-xs uppercase tracking-wider text-muted mb-2">Conversa</p>' + bolhas(p) + "</section>" + (p.resp ? "" : compor(p)) + "</div></div>", { largura: "max-w-7xl" });
    },
    e: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var passo = Math.min(3, Math.max(1, Number(c.query.passo) || 1)), base = "#/pergunta/" + p.id;
      var passos = '<ul class="steps w-full mb-4">' + ["Entender", "Conversar", "Responder"].map(function (n, i) {
        return '<li class="step' + (i + 1 <= passo ? " step-primary" : "") + '"><a class="cursor-pointer" data-ir="' + e(base + "?passo=" + (i + 1)) + '">' + e(n) + "</a></li>";
      }).join("") + "</ul>";
      var corpo = passo === 1 ? '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3 p-4"><p class="text-base">' + e(p.base.texto) + "</p></div></section>" + evidenciaPergunta(p)
        : passo === 2 ? '<section class="flex flex-col gap-3">' + bolhas(p) + (p.resp ? "" : compor(p)) + "</section>"
        : blocoPergunta(p) + comoAplica();
      var nav = '<div class="flex gap-2 mt-4">' + (passo > 1 ? '<a class="btn btn-sm" data-ir="' + e(base + "?passo=" + (passo - 1)) + '">Voltar</a>' : "") + (passo < 3 ? '<a class="btn btn-sm" data-ir="' + e(base + "?passo=" + (passo + 1)) + '">Continuar</a>' : "") + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + passos + '<div class="flex flex-col gap-4">' + corpo + "</div>" + nav, { largura: "max-w-3xl" });
    }
  };

  // ---------- pergunta, rodada 2 ----------
  // O dono escolheu B ("Tudo como conversa") e pediu variações mais harmoniosas, no jeito de uma sessão do Claude Code:
  // o turno do agente, os passos que ele fez recolhidos numa linha cada, a pergunta com opções em letra e a caixa de
  // texto embaixo. As cinco mudam a densidade, onde ficam as opções, como a evidência aparece e como o passado recolhe.
  var LETRAS = "ABCDEFGH";
  var SUMARIO = "list-none [&::-webkit-details-marker]:hidden cursor-pointer";
  function docDe(p) { var ev = p.base && p.base.evidencia; return ev ? (p.s.documentos || []).find(function (x) { return x.id === ev; }) || null : null; }
  function marcar(t) { return e(t).replace(/o empreiteiro/gi, function (m) { return '<span class="bg-warning/20 rounded px-0.5 font-medium">' + m + "</span>"; }); }
  function candidatos(s) { return (s.contatos || []).filter(function (x) { return /empreiteiro/i.test(x.papel || ""); }); }
  function mencoes(doc) { return doc ? (String(doc.original || "").match(/o empreiteiro/gi) || []).length : 0; }
  function ehOutra(o) { return /outra pessoa/i.test(o); }
  function efeitoOpcao(p, o) {
    if (ehOutra(o)) return "cria uma pessoa nova, ligada só à " + (p.base.evidencia || "fonte");
    var c = candidatos(p.s)[0];
    return c ? "liga a menção a " + c.nome + ", " + c.papel.charAt(0).toLowerCase() + c.papel.slice(1) : "liga a menção a essa pessoa";
  }
  // O que o agente fez antes de perguntar, como os passos recolhidos de uma sessão do Claude Code.
  function ccPassos(p) {
    var doc = docDe(p), cand = candidatos(p.s), n = mencoes(doc);
    return [
      { verbo: "Leu", alvo: p.base.evidencia || "", nome: doc ? doc.titulo : "",
        resumo: !doc ? "o documento saiu da caixa de entrada" : n ? n + (n === 1 ? " trecho cita" : " trechos citam") + " “o empreiteiro”" : "nenhum trecho cita “o empreiteiro”",
        corpo: doc ? '<blockquote class="border-l-2 border-base-300 pl-3 whitespace-pre-line">' + marcar(doc.original) + '</blockquote><a class="link link-hover text-xs" data-ir="#/leitor/' + e(doc.id) + '">Abrir no leitor</a>' : "" },
      { verbo: "Buscou em Pessoas", alvo: "empreiteiro", nome: "",
        resumo: cand.length ? cand.length + (cand.length === 1 ? " pessoa com esse papel: " : " pessoas com esse papel: ") + cand.map(function (x) { return x.nome; }).join(", ") : "ninguém com esse papel",
        corpo: cand.length ? '<ul class="flex flex-col gap-1">' + cand.map(function (x) { return '<li><a class="link link-hover" data-ir="#/pessoa/' + e(x.id) + '">' + e(x.nome) + '</a> <span class="text-muted">· ' + e(x.papel) + "</span></li>"; }).join("") + "</ul>" : "" }
    ];
  }
  function ccPasso(x) {
    var l1 = '<span class="flex items-baseline gap-2 min-w-0"><span class="status status-success shrink-0" aria-hidden="true"></span><span class="min-w-0"><span class="font-medium">' + e(x.verbo) + "</span>" +
      (x.alvo ? ' <span class="font-mono text-xs">' + e(x.alvo) + "</span>" : "") + (x.nome ? ' <span class="text-muted">· ' + e(x.nome) + "</span>" : "") + "</span></span>";
    var l2 = '<span class="flex gap-2 pl-4 text-muted"><span class="font-mono" aria-hidden="true">⎿</span><span class="min-w-0">' + e(x.resumo) +
      (x.corpo ? ' <span class="link link-hover text-xs group-open:hidden">ver</span><span class="link link-hover text-xs hidden group-open:inline">recolher</span>' : "") + "</span></span>";
    if (!x.corpo) return '<div class="text-sm flex flex-col gap-0.5">' + l1 + l2 + "</div>";
    return '<details class="group text-sm"><summary class="' + SUMARIO + ' flex flex-col gap-0.5">' + l1 + l2 + '</summary><div class="pl-8 pt-2 flex flex-col gap-2">' + x.corpo + "</div></details>";
  }
  function ccAgente(meta, corpo) {
    return '<div class="flex gap-3"><span class="status status-primary mt-2 shrink-0" aria-hidden="true"></span><div class="flex-1 min-w-0 flex flex-col gap-2">' +
      (meta ? '<p class="text-xs text-muted">' + e(meta) + "</p>" : "") + corpo + "</div></div>";
  }
  // Na janela de fundo base-100 a sua mensagem ganha fundo; sobre a página (bg-base-200), ganha borda.
  function ccVoce(m, sobrePagina) {
    return '<div class="flex gap-3 rounded-box px-3 py-2 ' + (sobrePagina ? "bg-base-100 border border-base-300" : "bg-base-200") + '"><span class="font-mono text-muted" aria-hidden="true">›</span>' +
      '<p class="flex-1 min-w-0 leading-relaxed">' + e(m.texto) + '</p><span class="text-xs text-muted shrink-0 pt-0.5">' + e(m.hora) + "</span></div>";
  }
  function ccMensagens(lista, sobrePagina) {
    return lista.map(function (m) {
      if (m.quem === "sistema") return '<p class="text-xs text-muted pl-5"><span class="font-mono" aria-hidden="true">⎿</span> ' + e(m.texto) + "</p>";
      if (m.quem === "voce") return ccVoce(m, sobrePagina);
      return ccAgente("Agente · " + m.hora, '<p class="leading-relaxed">' + e(m.texto) + "</p>");
    }).join("");
  }
  function ccAbertura(p) {
    return ccAgente("Agente · Claude Code", '<div class="flex flex-col gap-2">' + ccPassos(p).map(ccPasso).join("") + '</div><p class="leading-relaxed">' + e(p.base.texto) + "</p>");
  }
  function ccAtributos(p, o) { return ' data-acao="rv_responder" data-id="' + e(p.id) + '" data-resposta="' + e(o) + '" data-retomar="1"'; }
  function ccFormOutra(p, o, cls) {
    return '<form class="' + cls + '" data-acao="rv_responder" data-id="' + e(p.id) + '"><input type="hidden" name="resposta" value="' + e(o) + '"><input type="hidden" name="retomar" value="1">' +
      '<input name="detalhe" class="input input-sm flex-1 min-w-0" placeholder="Quem é? Ex.: empreiteiro da obra vizinha" autocomplete="off" aria-label="Quem é o empreiteiro">' +
      '<button class="btn btn-sm btn-primary">Responder</button></form>';
  }
  // As opções em linhas: a letra, a resposta e o que ela faz. "Outra pessoa" abre o campo de quem é ali mesmo.
  function ccOpcoesLinhas(p, comEscrever) {
    var ops = p.base.opcoes || [], cls = "w-full flex items-start gap-3 rounded-field px-3 py-2 text-left cursor-pointer hover:bg-base-200";
    var linhas = ops.map(function (o, i) {
      var miolo = '<kbd class="kbd kbd-sm">' + LETRAS[i] + '</kbd><span class="flex-1 min-w-0 flex flex-col"><span>' + e(o) + '</span><span class="text-xs text-muted">' + e(efeitoOpcao(p, o)) + "</span></span>";
      if (ehOutra(o)) return '<li><details class="group"><summary data-cc-op="' + i + '" class="' + SUMARIO + " " + cls + '">' + miolo + "</summary>" + ccFormOutra(p, o, "flex gap-2 pl-12 pr-3 pb-2 pt-1") + "</details></li>";
      return '<li><button type="button" data-cc-op="' + i + '" class="' + cls + '"' + ccAtributos(p, o) + ">" + miolo + "</button></li>";
    });
    if (comEscrever) linhas.push('<li><label for="rv-cc-msg" data-cc-op="' + ops.length + '" class="' + cls + '"><kbd class="kbd kbd-sm">' + LETRAS[ops.length] + '</kbd><span class="flex-1 min-w-0 flex flex-col"><span>Outra coisa</span><span class="text-xs text-muted">escrever para o agente na caixa abaixo</span></span></label></li>');
    return '<ul class="flex flex-col gap-0.5">' + linhas.join("") + "</ul>";
  }
  // A caixa de texto de uma sessão: › no começo, Enter envia, Shift+Enter quebra a linha.
  function ccCaixa(p, opts) {
    opts = opts || {};
    return '<form class="flex items-end gap-2 ' + (opts.cls == null ? "rounded-box border border-base-300 bg-base-100 px-3 py-2 focus-within:border-primary/60" : opts.cls) + '" data-acao="rv_mensagem" data-id="' + e(p.id) + '">' +
      '<span class="font-mono text-muted pb-2" aria-hidden="true">›</span>' +
      '<textarea id="rv-cc-msg" name="texto" rows="1" class="flex-1 min-w-0 resize-none bg-transparent border-0 shadow-none outline-none focus:outline-none py-1.5 leading-relaxed" placeholder="' + e(opts.placeholder || "Escreva ao agente: dê contexto ou pergunte de volta") + '" aria-label="Mensagem ao agente"' +
      " onkeydown=\"if(event.key==='Enter'&&!event.shiftKey){event.preventDefault();this.form.requestSubmit()}\"></textarea>" +
      '<button class="btn btn-sm' + (opts.primario ? " btn-primary" : "") + '">Enviar</button></form>';
  }
  function ccDica(extra) { return '<p class="text-xs text-muted hidden lg:block">Enter envia · Shift+Enter quebra a linha' + (extra ? " · " + e(extra) : "") + "</p>"; }
  function ccNota() { return '<p class="text-xs text-muted">Ao responder, o agente retoma a sessão e aplica na hora, gravando como aplicou. Auto-sync pode perguntar, mas nunca responde (D-09).</p>'; }
  // Depois de responder: o agente fecha o assunto, com Desfazer e o próximo da fila.
  function ccFechamento(p) {
    var r = p.resp, ev = p.base.evidencia || "a fonte", cand = candidatos(p.s)[0];
    var quem = String(r.resposta).split(": ").slice(1).join(": ");
    var feito = /caio-demo/i.test(r.resposta) ? "“o empreiteiro” em " + ev + " agora aponta para " + (cand ? cand.nome : "Caio-demo") : "pessoa nova, “" + (quem || "outra pessoa") + "”, ligada só à " + ev;
    var passo = ccPasso({ verbo: r.retomou ? "Retomou a sessão e aplicou" : "Guardou a resposta", alvo: p.id, nome: "", resumo: r.retomou ? feito : "aplica na próxima rodada: " + feito, corpo: "" });
    return ccAgente("Agente · agora", passo + '<p class="leading-relaxed">' + e(r.retomou ? "Pronto. Apliquei agora e gravei como apliquei em Atividade." : "Anotado. Aplico no passo 0 da próxima rodada e gravo como apliquei.") + "</p>");
  }
  function ccDepois(p, cls) {
    var prox = fila(p.s)[0];
    return '<div class="flex flex-wrap items-center gap-2 ' + (cls || "") + '"><button class="btn btn-sm" data-acao="rv_reabrir" data-id="' + e(p.id) + '">Desfazer a resposta</button>' +
      (prox ? '<a class="btn btn-sm btn-primary" data-ir="' + e(prox.tipo === "pergunta" ? "#/pergunta/" + prox.id : "#/revisao?item=" + prox.id) + '">Próximo da fila: ' + e(prox.id) + "</a>" : "") +
      '<a class="btn btn-ghost btn-sm" data-ir="#/revisao">Voltar à Revisão</a></div>';
  }
  function ccQuemBate(p) {
    var cand = candidatos(p.s);
    return cand.length ? cand.map(function (x) {
      return '<a class="flex items-center gap-2 rounded-box border border-base-300 p-2 cursor-pointer hover:bg-base-200" data-ir="#/pessoa/' + e(x.id) + '"><span class="avatar avatar-placeholder"><span class="w-7 rounded-full bg-neutral text-neutral-content text-2xs">' + e(B.iniciais(x.nome)) + "</span></span>" +
        '<span class="flex flex-col min-w-0"><span class="text-sm font-medium">' + e(x.nome) + '</span><span class="text-xs text-muted truncate">' + e(x.papel) + "</span></span></a>";
    }).join("") : '<p class="text-sm text-muted">Ninguém com esse papel em Pessoas.</p>';
  }
  function ccContexto(p) {
    var doc = docDe(p), rot = function (t) { return '<p class="text-xs uppercase tracking-wider text-muted">' + e(t) + "</p>"; };
    var trecho = doc ? '<div class="flex flex-col gap-2">' + rot("O trecho") + '<div class="flex flex-wrap items-center gap-2">' + cod(p.s, doc.id) + '<span class="text-sm font-medium">' + e(doc.titulo) + "</span></div>" +
      '<blockquote class="border-l-2 border-warning/60 pl-3 whitespace-pre-line text-sm">' + marcar(doc.original) + '</blockquote><p class="text-xs text-muted">' + e(doc.tipo) + " · " + e(B.data(doc.data)) + " " + B.prov("observado") + "</p></div>"
      : '<div class="flex flex-col gap-2">' + rot("O trecho") + '<p class="text-sm text-muted">O documento de origem não está mais na caixa de entrada.</p></div>';
    return trecho + '<div class="flex flex-col gap-2">' + rot("Quem bate") + ccQuemBate(p) + "</div>" +
      '<div class="flex flex-col gap-1">' + rot("Como será aplicada") + '<p class="text-sm">O agente retoma a sessão e aplica na hora, gravando como aplicou. Nenhum registro muda antes da sua resposta.</p></div>';
  }
  // Opções em botões, para as versões mais enxutas; "outra pessoa" abre um campo flutuante.
  function ccOpcoesBotoes(p, tam) {
    return (p.base.opcoes || []).map(function (o, i) {
      var rot = '<span class="font-mono opacity-70">' + LETRAS[i] + "</span> " + e(o);
      if (ehOutra(o)) return '<details class="dropdown"><summary data-cc-op="' + i + '" class="btn ' + tam + ' btn-soft">' + rot + "</summary>" + ccFormOutra(p, o, "dropdown-content z-10 card card-sm bg-base-100 border border-base-300 shadow w-72 p-3 flex flex-col gap-2") + "</details>";
      return '<button type="button" data-cc-op="' + i + '" class="btn ' + tam + ' btn-soft"' + ccAtributos(p, o) + ">" + rot + "</button>";
    }).join("");
  }

  var PERG2 = {
    // F: a janela de uma sessão, tudo na ordem em que aconteceu; a pergunta fecha a conversa e a caixa fica embaixo.
    f: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var pergunta = '<section class="rounded-box border border-base-300"><div class="flex flex-wrap items-center gap-2 px-4 pt-3"><span class="badge badge-sm badge-soft badge-warning">pergunta</span><span class="font-semibold">' + e(p.base.titulo) + "</span></div>" +
        '<div class="p-2">' + ccOpcoesLinhas(p, true) + "</div></section>";
      var janela = '<div class="rounded-box border border-base-300 bg-base-100 overflow-hidden">' +
        '<div class="flex items-center gap-2 px-4 py-2 border-b border-base-300 text-xs text-muted"><span class="status status-success" aria-hidden="true"></span><span class="flex-1 min-w-0 truncate">Claude Code · sessão da ' + e(p.id) + '</span><span class="font-mono">' + e(p.base.evidencia || "") + "</span></div>" +
        '<div class="flex flex-col gap-5 p-4 lg:p-6">' + ccAbertura(p) + ccMensagens(p.fio) + (p.resp ? ccFechamento(p) + ccDepois(p, "pl-5") : pergunta) + "</div>" +
        (p.resp ? "" : '<div class="border-t border-base-300 px-3 py-2 flex flex-col gap-1">' + ccCaixa(p, { cls: "" }) + ccDica("A ou B responde · C escreve aqui") + "</div>") + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="flex flex-col gap-3">' + janela + ccNota() + "</div>", { largura: "max-w-3xl" });
    },
    // G: calma. O que já foi dito recolhe numa linha; a última fala do agente, o trecho e as opções ganham espaço.
    g: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var fio = p.fio, ult = -1;
      fio.forEach(function (m, i) { if (m.quem === "agente") ult = i; });
      var passado = p.resp ? fio.slice(0, -1) : ult >= 0 ? fio.slice(0, ult) : [];
      var trocas = passado.filter(function (m) { return m.quem !== "sistema"; }).length;
      var historico = '<details class="group rounded-box border border-base-300 bg-base-100"><summary class="' + SUMARIO + ' flex items-center gap-3 px-4 py-3 text-sm"><span class="status shrink-0" aria-hidden="true"></span>' +
        '<span class="flex-1 min-w-0 text-muted">Antes: o agente leu a ' + e(p.base.evidencia || "fonte") + (trocas ? " e vocês trocaram " + trocas + (trocas === 1 ? " mensagem" : " mensagens") : "") + '</span><span class="link link-hover text-xs group-open:hidden">mostrar</span><span class="link link-hover text-xs hidden group-open:inline">recolher</span></summary>' +
        '<div class="flex flex-col gap-4 border-t border-base-300 px-4 py-4">' + ccAbertura(p) + ccMensagens(passado) + "</div></details>";
      if (p.resp) {
        return B.moldura(c, "revisao", cabPergunta(p) + '<div class="flex flex-col gap-6">' + historico + ccVoce(fio[fio.length - 1] || { texto: p.resp.resposta, hora: "agora" }, true) + ccFechamento(p) + ccDepois(p, "pl-5") + ccNota() + "</div>", { largura: "max-w-2xl" });
      }
      var fala = ult >= 0 ? fio[ult] : { hora: "", texto: p.base.texto }, doc = docDe(p);
      var trecho = doc ? '<figure class="rounded-box border border-base-300 bg-base-100 p-4 flex flex-col gap-2"><blockquote class="whitespace-pre-line leading-relaxed">' + marcar(doc.original) + "</blockquote>" +
        '<figcaption class="flex flex-wrap items-center gap-2 text-xs text-muted">' + cod(p.s, doc.id) + e(doc.titulo) + " · " + e(B.data(doc.data)) + "</figcaption></figure>" : "";
      var cartoes = '<div class="grid gap-3 lg:grid-cols-2 items-start">' + (p.base.opcoes || []).map(function (o, i) {
        var miolo = '<span class="flex items-center gap-3"><kbd class="kbd kbd-sm">' + LETRAS[i] + '</kbd><span class="font-semibold">' + e(o) + '</span></span><span class="text-sm text-muted">' + e(efeitoOpcao(p, o)) + "</span>";
        if (ehOutra(o)) return '<details class="rounded-box border border-base-300 bg-base-100 hover:border-primary/60 open:border-primary/60"><summary data-cc-op="' + i + '" class="' + SUMARIO + ' p-4 flex flex-col gap-2">' + miolo + "</summary>" + ccFormOutra(p, o, "flex gap-2 px-4 pb-4") + "</details>";
        return '<button type="button" data-cc-op="' + i + '" class="w-full rounded-box border border-base-300 bg-base-100 p-4 flex flex-col gap-2 text-left cursor-pointer hover:border-primary/60"' + ccAtributos(p, o) + ">" + miolo + "</button>";
      }).join("") + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="flex flex-col gap-8">' + historico +
        ccAgente("Agente" + (fala.hora ? " · " + fala.hora : ""), '<p class="text-lg leading-relaxed">' + e(fala.texto) + "</p>" + trecho) + (ult >= 0 ? ccMensagens(fio.slice(ult + 1), true) : "") +
        '<section class="flex flex-col gap-3"><p class="text-xs uppercase tracking-wider text-muted">Sua resposta · ' + e(p.base.titulo) + "</p>" + cartoes + "</section>" +
        '<div class="flex flex-col gap-1">' + ccCaixa(p, { placeholder: "Nenhuma das duas? Escreva ao agente" }) + ccDica() + "</div>" + ccNota() + "</div>", { largura: "max-w-2xl" });
    },
    // H: como o Claude Code pergunta. As opções tomam o lugar da caixa de texto, presas embaixo: um só lugar para agir.
    h: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var doca = p.resp ? '<div class="rounded-box border border-base-300 bg-base-100 p-3">' + ccDepois(p) + "</div>" :
        '<section class="rounded-box border border-base-300 bg-base-100 shadow-sm" aria-label="Pergunta do agente">' +
        '<header class="flex items-start gap-2 px-4 pt-3 pb-1"><span class="status status-warning mt-1.5 shrink-0" aria-hidden="true"></span><p class="flex-1 min-w-0 font-semibold">' + e(p.base.titulo) + '</p><span class="font-mono text-xs text-muted">' + e(p.id) + "</span></header>" +
        '<div class="px-2">' + ccOpcoesLinhas(p, false) + "</div>" +
        '<div class="border-t border-base-300 mt-1 px-3 py-1">' + ccCaixa(p, { cls: "", placeholder: "Ou escreva outra coisa ao agente…" }) + "</div></section>";
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="flex flex-col gap-5 pb-2">' + ccAbertura(p) + ccMensagens(p.fio, true) + (p.resp ? ccFechamento(p) : "") + "</div>" +
        '<div class="sticky bottom-0 z-10 bg-base-200 pt-3 pb-2 flex flex-col gap-1">' + doca + (p.resp ? "" : ccDica("A ou B responde, e o agente retoma a sessão")) + "</div>", { largura: "max-w-3xl" });
    },
    // I: a conversa numa coluna e, ao lado, a prova: o trecho com as menções marcadas, quem bate e como será aplicada.
    i: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var pergunta = '<div class="flex flex-col gap-2 pl-5"><p class="font-semibold">' + e(p.base.titulo) + '</p><div class="flex flex-wrap gap-2">' + ccOpcoesBotoes(p, "btn-sm") + "</div></div>";
      var conversa = '<div class="rounded-box border border-base-300 bg-base-100 flex flex-col min-w-0"><div class="flex flex-col gap-5 p-4 lg:p-5">' + ccAbertura(p) + ccMensagens(p.fio) +
        (p.resp ? ccFechamento(p) + ccDepois(p, "pl-5") : pergunta) + "</div>" + (p.resp ? "" : '<div class="border-t border-base-300 px-3 py-2">' + ccCaixa(p, { cls: "" }) + "</div>") + "</div>";
      var celular = '<details class="lg:hidden rounded-box border border-base-300 bg-base-100 mb-3 group"><summary class="' + SUMARIO + ' flex items-center gap-2 px-4 py-3 text-sm"><span class="flex-1 font-medium">Contexto · ' + e(p.base.evidencia || "") + " e quem bate</span>" +
        '<span class="link link-hover text-xs group-open:hidden">ver</span><span class="link link-hover text-xs hidden group-open:inline">recolher</span></summary><div class="flex flex-col gap-5 px-4 pb-4">' + ccContexto(p) + "</div></details>";
      var lado = '<aside class="hidden lg:flex flex-col gap-5 rounded-box border border-base-300 bg-base-100 p-4 sticky top-4">' + ccContexto(p) + "</aside>";
      return B.moldura(c, "revisao", cabPergunta(p) + celular + '<div class="grid gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] items-start">' + conversa + lado + "</div>" + '<div class="mt-3">' + ccNota() + "</div>", { largura: "max-w-6xl" });
    },
    // J: compacta, uma linha por passo com a hora ao lado; as opções viram botões e a próxima da fila vem logo depois.
    j: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var dia = null;
      var linha = function (hora, marca, corpo) {
        var m = /^(\S+)\s+(\d\d:\d\d)$/.exec(hora || ""), d = m ? m[1] : hora === "agora" ? "hoje" : null, h = m ? m[2] : hora || "";
        var sep = d && d !== dia ? '<li class="pt-2 pb-1 text-2xs uppercase tracking-wider text-muted">' + e(d) + "</li>" : "";
        if (d) dia = d;
        return sep + '<li class="grid grid-cols-[3rem_minmax(0,1fr)] gap-x-2 py-1.5"><span class="font-mono text-xs text-muted pt-0.5">' + e(h) + '</span><div class="flex gap-2 min-w-0">' + marca + '<div class="min-w-0 flex-1 text-sm leading-relaxed">' + corpo + "</div></div></li>";
      };
      var mk = function (cls) { return '<span class="status ' + cls + ' mt-2 shrink-0" aria-hidden="true"></span>'; };
      var eu = '<span class="font-mono text-muted shrink-0" aria-hidden="true">›</span>';
      var linhas = ccPassos(p).map(function (x) {
        return linha("", mk("status-success"), '<span class="font-medium">' + e(x.verbo) + "</span> " + (x.verbo === "Leu" && x.alvo ? cod(p.s, x.alvo) : '<span class="font-mono text-xs">' + e(x.alvo) + "</span>") + ' <span class="text-muted">· ' + e(x.resumo) + "</span>");
      }).concat([linha("", mk("status-primary"), e(p.base.texto))]).concat(p.fio.map(function (m) {
        if (m.quem === "sistema") return linha(m.hora, '<span class="w-2 shrink-0"></span>', '<span class="text-muted">' + e(m.texto) + "</span>");
        return linha(m.hora, m.quem === "voce" ? eu : mk("status-primary"), m.quem === "voce" ? '<span class="font-medium">' + e(m.texto) + "</span>" : e(m.texto));
      }));
      if (p.resp) {
        var r = p.resp;
        linhas.push(linha("agora", mk("status-success"), (r.retomou ? "Retomou a sessão e aplicou a resposta." : "Guardou a resposta; aplica na próxima rodada.") + ' <span class="text-muted">· gravado em Atividade</span>'));
      } else {
        linhas.push(linha("agora", mk("status-warning"), '<span class="font-semibold">' + e(p.base.titulo) + '</span><div class="flex flex-wrap gap-1.5 mt-1.5">' + ccOpcoesBotoes(p, "btn-sm") + "</div>"));
      }
      var caixa = p.resp ? ccDepois(p, "mt-3") : '<form class="flex gap-2 mt-3" data-acao="rv_mensagem" data-id="' + e(p.id) + '"><input name="texto" class="input input-sm flex-1 min-w-0" placeholder="› Escrever ao agente" autocomplete="off" aria-label="Mensagem ao agente"><button class="btn btn-sm">Enviar</button></form>';
      return B.moldura(c, "revisao", cabPergunta(p) + '<div class="rounded-box border border-base-300 bg-base-100 px-3 lg:px-4 py-2"><ol class="flex flex-col">' + linhas.join("") + "</ol></div>" + caixa +
        '<div class="mt-3">' + ccNota() + "</div>", { largura: "max-w-2xl" });
    }
  };

  // ---------- pergunta, rodada 3 ----------
  // O dono escolheu J ("Conversa compacta") como a mais parecida com uma conversa no Claude Code, "mas ainda não está
  // como eu quero", e pediu para olhar outras ferramentas (Claude Code, Antigravity…). Cada versão segue o desenho de
  // uma referência real, sem copiar marca: o terminal do Claude Code (K), o painel do Claude Code no app (L), a
  // visão do agente do Antigravity (M) e a bandeja de perguntas do Cursor com o "trabalhou em…" do Codex (N).
  // O que tiramos da J: hora em cada linha, a caixa em volta da conversa, três cores de marcador.
  var CHIP = "Pessoa";
  // Depois de responder, a última fala do fio é a sua resposta: ela aparece no bloco "Você respondeu", não duas vezes.
  function r3Fio(p) { return p.resp ? p.fio.slice(0, -1) : p.fio; }
  function r3Resumo(p) {
    var doc = docDe(p);
    return (doc ? "Leu 1 documento" : "Procurou o documento") + " e buscou em Pessoas";
  }
  function r3Feito(p) {
    var r = p.resp, ev = p.base.evidencia || "a fonte", cand = candidatos(p.s)[0], quem = String(r.resposta).split(": ").slice(1).join(": ");
    return /caio-demo/i.test(r.resposta) ? "“o empreiteiro” em " + ev + " agora aponta para " + (cand ? cand.nome : "Caio-demo") : "pessoa nova, “" + (quem || "outra pessoa") + "”, ligada só à " + ev;
  }
  function r3Fecho(p) { return p.resp.retomou ? "Pronto. Apliquei agora e gravei como apliquei em Atividade." : "Anotado. Aplico no passo 0 da próxima rodada e gravo como apliquei."; }
  // A sua fala, como no app: à direita, num balão claro sobre a página.
  function r3Voce(texto) { return '<div class="flex justify-end"><p class="max-w-[85%] rounded-box bg-base-100 border border-base-300 px-3 py-2 leading-relaxed break-words">' + e(texto) + "</p></div>"; }
  function r3Prosa(texto) { return '<p class="leading-relaxed break-words">' + e(texto) + "</p>"; }
  // Os passos do agente recolhidos numa linha só; abrindo, cada passo com o resumo e o "ver".
  function r3Recolhido(p, rotulo, cls) {
    return '<details class="group ' + (cls || "") + '"><summary class="' + SUMARIO + ' inline-flex items-center gap-1.5 text-sm text-muted hover:text-base-content">' +
      '<span class="inline-block transition-transform group-open:rotate-90" aria-hidden="true">›</span><span>' + e(rotulo) + "</span></summary>" +
      '<div class="flex flex-col gap-2 pt-2 pl-4">' + ccPassos(p).map(ccPasso).join("") + "</div></details>";
  }
  // A caixa de texto do app: o campo em cima e, embaixo, a barra com anexar, o modo e enviar. Uma só por página (rv-cc-msg).
  function r3Compositor(p, opts) {
    opts = opts || {};
    return '<form class="rounded-box border border-base-300 bg-base-100 focus-within:border-primary/60 ' + (opts.cls || "") + '" data-acao="rv_mensagem" data-id="' + e(p.id) + '">' +
      '<textarea id="rv-cc-msg" name="texto" rows="' + (opts.linhas || 1) + '" class="block w-full resize-none bg-transparent border-0 shadow-none outline-none focus:outline-none px-3 pt-2.5 pb-1 leading-relaxed" placeholder="' + e(opts.placeholder || "Escreva ao agente…") + '" aria-label="Mensagem ao agente"' +
      " onkeydown=\"if(event.key==='Enter'&&!event.shiftKey){event.preventDefault();this.form.requestSubmit()}\"></textarea>" +
      '<div class="flex items-center gap-1 px-2 pb-2"><span class="btn btn-ghost btn-xs btn-square text-muted" aria-hidden="true">+</span>' +
      '<span class="text-xs text-muted truncate min-w-0">' + e(opts.rodape || "Claude Code · " + p.id) + "</span><span class=\"flex-1\"></span>" +
      '<button class="btn btn-primary btn-sm btn-circle" aria-label="Enviar">↑</button></div></form>';
  }

  var PERG3 = {
    // K: o terminal do Claude Code. Tudo em fonte mono; ● marca o que o agente diz e faz, ⎿ o resultado; a pergunta
    // toma o lugar do prompt, com a etiqueta, as opções em linhas e "escrever outra coisa" ali mesmo.
    k: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var ponto = function (cls) { return '<span class="w-4 shrink-0 ' + cls + '" aria-hidden="true">●</span>'; };
      var res = function (html) { return '<div class="flex gap-2 pl-6 text-muted"><span class="shrink-0" aria-hidden="true">⎿</span><div class="min-w-0 flex-1 break-words">' + html + "</div></div>"; };
      var fala = function (t) { return '<div class="flex gap-2">' + ponto("text-base-content") + '<p class="min-w-0 flex-1 break-words">' + e(t) + "</p></div>"; };
      var passos = ccPassos(p).map(function (x) {
        var cab = '<div class="flex gap-2">' + ponto("text-success") + '<p class="min-w-0 flex-1 break-words"><span class="font-semibold">' + e(x.verbo) + "</span>(" + e(x.alvo) + ")</p></div>";
        if (!x.corpo) return '<div class="flex flex-col gap-0.5">' + cab + res(e(x.resumo)) + "</div>";
        return '<details class="group"><summary class="' + SUMARIO + ' flex flex-col gap-0.5">' + cab +
          res(e(x.resumo) + ' <span class="link link-hover group-open:hidden">(ver)</span><span class="link link-hover hidden group-open:inline">(recolher)</span>') + "</summary>" +
          '<div class="pl-12 pt-2 flex flex-col gap-2 font-sans">' + x.corpo + "</div></details>";
      }).join("");
      var linhas = [passos, fala(p.base.texto)].concat(r3Fio(p).map(function (m) {
        if (m.quem === "sistema") return res(e(m.texto));
        if (m.quem === "voce") return '<div class="flex gap-2 rounded-field bg-base-200 px-2 py-1 -mx-2"><span class="w-4 shrink-0 text-muted" aria-hidden="true">›</span><p class="min-w-0 flex-1 break-words">' + e(m.texto) + "</p></div>";
        return fala(m.texto);
      }));
      if (p.resp) {
        linhas.push('<div class="flex flex-col gap-0.5"><div class="flex gap-2">' + ponto("text-base-content") + '<p class="min-w-0 flex-1">Você respondeu à pergunta do agente:</p></div>' + res("· " + e(p.base.titulo) + " → " + e(p.resp.resposta)) + "</div>");
        linhas.push('<div class="flex flex-col gap-0.5"><div class="flex gap-2">' + ponto("text-success") + '<p class="min-w-0 flex-1 break-words"><span class="font-semibold">' + (p.resp.retomou ? "Aplicou" : "Guardou") + "</span>(" + e(p.id) + ")</p></div>" + res(e(r3Feito(p))) + "</div>");
        linhas.push(fala(r3Fecho(p)));
      }
      var ops = p.base.opcoes || [];
      var linhaOp = function (i, rot, desc) {
        return '<span class="w-4 shrink-0 text-primary invisible group-hover/op:visible group-focus-visible/op:visible group-open/op:visible" aria-hidden="true">❯</span>' +
          '<span class="shrink-0">' + LETRAS[i] + '.</span><span class="min-w-0 flex-1 flex flex-col"><span>' + rot + '</span><span class="text-muted">' + desc + "</span></span>";
      };
      var cls = "group/op w-full flex items-start gap-2 rounded-field px-1 py-1 text-left cursor-pointer hover:bg-base-200";
      var doca = p.resp ? '<div class="border-t border-base-300 pt-3 font-sans">' + ccDepois(p) + "</div>" :
        '<section class="border-t border-base-300 pt-3 flex flex-col gap-2" aria-label="Pergunta do agente">' +
        '<p><span class="badge badge-sm badge-soft badge-primary font-mono">☐ ' + e(CHIP) + "</span></p>" +
        '<p class="font-semibold break-words">' + e(p.base.titulo) + "</p>" +
        '<ul class="flex flex-col">' + ops.map(function (o, i) {
          var miolo = linhaOp(i, e(o), e(efeitoOpcao(p, o)));
          if (ehOutra(o)) return '<li><details class="group/op"><summary data-cc-op="' + i + '" class="' + SUMARIO + " " + cls + '">' + miolo + "</summary>" + ccFormOutra(p, o, "flex gap-2 pl-10 pr-1 pb-2 pt-1 font-sans") + "</details></li>";
          return '<li><button type="button" data-cc-op="' + i + '" class="' + cls + '"' + ccAtributos(p, o) + ">" + miolo + "</button></li>";
        }).join("") +
        '<li><label for="rv-cc-msg" data-cc-op="' + ops.length + '" class="' + cls + '">' + linhaOp(ops.length, "Escrever outra coisa", "o agente lê e pode perguntar de volta") + "</label></li></ul>" +
        '<form class="flex items-center gap-2 pl-10" data-acao="rv_mensagem" data-id="' + e(p.id) + '"><input id="rv-cc-msg" name="texto" class="input input-sm flex-1 min-w-0 font-mono" placeholder="escreva aqui e tecle Enter" autocomplete="off" aria-label="Mensagem ao agente"></form>' +
        '<p class="text-xs text-muted hidden lg:block">A ou B responde · C escreve · Enter envia</p></section>';
      var janela = '<div class="rounded-box border border-base-300 bg-base-100 font-mono text-sm leading-relaxed px-4 py-4 lg:px-5 flex flex-col gap-3 min-w-0">' + linhas.join("") + doca + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + janela + '<div class="mt-3">' + ccNota() + "</div>", { largura: "max-w-3xl" });
    },
    // L: o painel do Claude Code no app. Letra comum, a sua fala num balão à direita, o que o agente fez recolhido
    // numa linha, e a pergunta num cartão preso logo acima da caixa de texto.
    l: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var fio = r3Fio(p).map(function (m) {
        if (m.quem === "sistema") return '<p class="text-xs text-muted text-center">' + e(m.texto) + "</p>";
        return m.quem === "voce" ? r3Voce(m.texto) : r3Prosa(m.texto);
      }).join("");
      var conversa = '<div class="flex flex-col gap-5 text-sm pb-3">' + '<div class="flex flex-col gap-2">' + r3Recolhido(p, r3Resumo(p)) + r3Prosa(p.base.texto) + "</div>" + fio +
        (p.resp ? r3Voce(p.resp.resposta) + '<div class="flex flex-col gap-2"><details class="group"><summary class="' + SUMARIO + ' inline-flex items-center gap-1.5 text-sm text-muted hover:text-base-content"><span class="inline-block transition-transform group-open:rotate-90" aria-hidden="true">›</span><span>' + (p.resp.retomou ? "Retomou a sessão e aplicou" : "Guardou a resposta") + "</span></summary>" +
          '<p class="pt-2 pl-4 text-sm text-muted">' + e(r3Feito(p)) + "</p></details>" + r3Prosa(r3Fecho(p)) + "</div>" : "") + "</div>";
      var cartao = p.resp ? '<div class="rounded-box border border-base-300 bg-base-100 p-3">' + ccDepois(p) + "</div>" :
        '<section class="rounded-box border border-base-300 bg-base-100 shadow-sm" aria-label="Pergunta do agente">' +
        '<header class="flex items-center gap-2 px-4 pt-3"><span class="badge badge-sm badge-ghost">' + e(CHIP) + '</span><span class="flex-1"></span><span class="text-xs text-muted">1 de 1</span></header>' +
        '<p class="px-4 pt-2 pb-1 font-semibold">' + e(p.base.titulo) + "</p>" +
        '<div class="px-2">' + ccOpcoesLinhas(p, true) + "</div>" +
        '<footer class="flex items-center gap-2 border-t border-base-300 mt-1 px-4 py-2"><a class="btn btn-ghost btn-xs" data-ir="#/revisao">Pular por agora</a><span class="flex-1"></span><span class="text-xs text-muted hidden lg:inline">A ou B responde · C escreve abaixo</span></footer></section>';
      var doca = '<div class="sticky bottom-0 z-10 bg-base-200 pt-2 pb-2 flex flex-col gap-2">' + cartao +
        (p.resp ? "" : r3Compositor(p, { placeholder: "Ou escreva outra coisa ao agente…", rodape: "Claude Code · pede antes de mudar registros" })) + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + conversa + doca + '<div class="mt-2">' + ccNota() + "</div>", { largura: "max-w-2xl" });
    },
    // M: a visão do agente do Antigravity. A conversa mostra o trabalho como uma tarefa com progresso e pede a
    // decisão num cartão; ao lado, os artefatos (a lista de tarefas e a evidência) para conferir sem ler registro.
    m: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var doc = docDe(p), cand = candidatos(p.s)[0], feito = !!p.resp;
      var itens = [["Ler a " + (p.base.evidencia || "fonte") + " e achar as menções", true], ["Buscar em Pessoas quem tem esse papel", true],
        ["Confirmar com você quem é", feito], ["Ligar a menção à pessoa certa", feito && p.resp.retomou]];
      var lista = '<ul class="flex flex-col gap-1.5 text-sm">' + itens.map(function (t) {
        return '<li class="flex items-start gap-2"><span class="w-4 shrink-0 ' + (t[1] ? "text-success" : "text-muted") + '" aria-hidden="true">' + (t[1] ? "✓" : "○") + '</span><span class="min-w-0 ' + (t[1] ? "text-muted line-through" : "") + '">' + e(t[0]) + "</span></li>";
      }).join("") + "</ul>";
      var rot = function (t, extra) { return '<div class="flex items-center gap-2"><p class="text-xs uppercase tracking-wider text-muted flex-1">' + e(t) + "</p>" + (extra || "") + "</div>"; };
      var artefatos = '<div class="flex flex-col gap-3">' + rot("Tarefas", '<span class="text-xs text-muted">' + itens.filter(function (t) { return t[1]; }).length + " de " + itens.length + "</span>") + lista + "</div>" +
        '<div class="flex flex-col gap-2">' + rot("Evidência", doc ? cod(p.s, doc.id) : "") +
        (doc ? '<blockquote class="border-l-2 border-warning/60 pl-3 whitespace-pre-line text-sm break-words">' + marcar(doc.original) + '</blockquote><p class="text-xs text-muted">' + e(doc.titulo) + " · " + e(B.data(doc.data)) + "</p>" : '<p class="text-sm text-muted">O documento de origem não está mais na caixa de entrada.</p>') + "</div>" +
        '<div class="flex flex-col gap-2">' + rot("Quem bate") + ccQuemBate(p) + "</div>";
      var tarefa = '<section class="rounded-box border border-base-300 bg-base-100">' +
        '<div class="flex items-start gap-3 px-4 py-3"><span class="status ' + (feito ? "status-success" : "status-warning") + ' mt-1.5 shrink-0" aria-hidden="true"></span><div class="min-w-0 flex-1"><p class="font-semibold">Descobrir quem é “o empreiteiro”</p>' +
        '<p class="text-xs text-muted">' + (feito ? "concluída" : "2 de 4 passos · espera você") + "</p></div></div>" +
        '<details class="group border-t border-base-300"><summary class="' + SUMARIO + ' flex items-center gap-1.5 px-4 py-2 text-xs text-muted hover:text-base-content"><span class="inline-block transition-transform group-open:rotate-90" aria-hidden="true">›</span>Progresso</summary>' +
        '<div class="flex flex-col gap-2 px-4 pb-3">' + ccPassos(p).map(ccPasso).join("") + "</div></details></section>";
      var fio = r3Fio(p).map(function (m) {
        if (m.quem === "sistema") return '<p class="text-xs text-muted text-center">' + e(m.texto) + "</p>";
        return m.quem === "voce" ? r3Voce(m.texto) : r3Prosa(m.texto);
      }).join("");
      var ops = p.base.opcoes || [];
      var pedido = feito ? r3Voce(p.resp.resposta) + r3Prosa(r3Fecho(p)) + '<p class="text-sm text-muted">' + e(r3Feito(p)) + "</p>" + ccDepois(p) :
        '<section class="rounded-box border border-primary/40 bg-base-100 p-4 flex flex-col gap-3" aria-label="O agente espera você">' +
        '<div class="flex items-center gap-2"><span class="status status-warning" aria-hidden="true"></span><p class="text-xs uppercase tracking-wider text-muted flex-1">O agente espera você</p></div>' +
        '<p class="font-semibold">' + e(p.base.titulo) + "</p>" +
        '<div class="flex flex-wrap gap-2">' + ops.map(function (o, i) {
          var r = '<span class="font-mono opacity-70">' + LETRAS[i] + "</span> " + e(o);
          if (ehOutra(o)) return '<details class="dropdown"><summary data-cc-op="' + i + '" class="btn btn-sm">' + r + "</summary>" + ccFormOutra(p, o, "dropdown-content z-10 card card-sm bg-base-100 border border-base-300 shadow w-72 max-w-[80vw] p-3 flex flex-col gap-2") + "</details>";
          return '<button type="button" data-cc-op="' + i + '" class="btn btn-sm"' + ccAtributos(p, o) + ">" + r + "</button>";
        }).join("") + '<label for="rv-cc-msg" data-cc-op="' + ops.length + '" class="btn btn-sm btn-ghost"><span class="font-mono opacity-70">' + LETRAS[ops.length] + "</span> Comentar</label></div>" +
        '<p class="text-xs text-muted">' + e(cand ? "A liga a menção a " + cand.nome + "; B cria uma pessoa nova, ligada só à " + (p.base.evidencia || "fonte") + "." : "Escolha uma resposta.") + "</p></section>";
      var conversa = '<div class="flex flex-col gap-4 text-sm min-w-0">' + tarefa + r3Prosa(p.base.texto) + fio + pedido +
        (feito ? "" : r3Compositor(p, { placeholder: "Comente ou pergunte ao agente…", rodape: "Planejar · Claude Code" })) + "</div>";
      var celular = '<details class="lg:hidden rounded-box border border-base-300 bg-base-100 mb-3 group"><summary class="' + SUMARIO + ' flex items-center gap-2 px-4 py-3 text-sm"><span class="flex-1 font-medium">Artefatos · tarefas e evidência</span>' +
        '<span class="link link-hover text-xs group-open:hidden">ver</span><span class="link link-hover text-xs hidden group-open:inline">recolher</span></summary><div class="flex flex-col gap-5 px-4 pb-4">' + artefatos + "</div></details>";
      var lado = '<aside class="hidden lg:flex flex-col gap-5 rounded-box border border-base-300 bg-base-100 p-4 sticky top-4"><p class="font-semibold">Artefatos</p>' + artefatos + "</aside>";
      return B.moldura(c, "revisao", cabPergunta(p) + celular + '<div class="grid gap-5 lg:grid-cols-[minmax(0,1fr)_19rem] items-start">' + conversa + lado + "</div>" + '<div class="mt-3">' + ccNota() + "</div>", { largura: "max-w-6xl" });
    },
    // N: "trabalhou em 2 passos" (Codex) recolhe tudo o que o agente fez numa régua; a pergunta vem numa bandeja
    // presa em cima da caixa de texto (Cursor), com as opções em pílulas.
    n: function (c) {
      var p = dadosPergunta(c), sem = semPergunta(c, p); if (sem) return sem;
      var regua = '<details class="group"><summary class="' + SUMARIO + ' flex items-center gap-2 text-xs text-muted hover:text-base-content"><span class="flex-1 border-t border-base-300"></span>' +
        '<span>Trabalhou em ' + ccPassos(p).length + ' passos</span><span class="inline-block transition-transform group-open:rotate-90" aria-hidden="true">›</span><span class="flex-1 border-t border-base-300"></span></summary>' +
        '<div class="flex flex-col gap-2 pt-3">' + ccPassos(p).map(ccPasso).join("") + "</div></details>";
      var fio = r3Fio(p).map(function (m) {
        if (m.quem === "sistema") return '<p class="text-xs text-muted text-center">' + e(m.texto) + "</p>";
        return m.quem === "voce" ? r3Voce(m.texto) : r3Prosa(m.texto);
      }).join("");
      var conversa = '<div class="flex flex-col gap-5 text-sm pb-3">' + regua + r3Prosa(p.base.texto) + fio +
        (p.resp ? r3Voce(p.resp.resposta) + '<div class="flex items-center gap-2 text-xs text-muted"><span class="flex-1 border-t border-base-300"></span><span>' + (p.resp.retomou ? "Aplicou em 1 passo" : "Guardou a resposta") + '</span><span class="flex-1 border-t border-base-300"></span></div>' +
          r3Prosa(r3Fecho(p)) + '<p class="text-sm text-muted">' + e(r3Feito(p)) + "</p>" + ccDepois(p) : "") + "</div>";
      var ops = p.base.opcoes || [];
      var pilula = "btn btn-sm rounded-full btn-outline border-base-300 font-normal";
      var bandeja = '<section class="rounded-t-box border border-b-0 border-base-300 bg-base-100 px-4 pt-3 pb-3 flex flex-col gap-2" aria-label="Pergunta do agente">' +
        '<div class="flex items-center gap-2 text-xs text-muted"><span class="status status-warning" aria-hidden="true"></span><span class="flex-1">Pergunta · ' + e(CHIP) + '</span><a class="link link-hover" data-ir="#/revisao">Responder depois</a></div>' +
        '<p class="font-semibold">' + e(p.base.titulo) + "</p>" +
        '<div class="flex flex-wrap gap-2">' + ops.map(function (o, i) {
          var r = '<span class="font-mono text-muted">' + LETRAS[i] + "</span> " + e(o);
          if (ehOutra(o)) return '<details class="dropdown dropdown-top"><summary data-cc-op="' + i + '" class="' + pilula + '">' + r + "</summary>" + ccFormOutra(p, o, "dropdown-content z-10 card card-sm bg-base-100 border border-base-300 shadow w-72 max-w-[80vw] p-3 mb-2 flex flex-col gap-2") + "</details>";
          return '<button type="button" data-cc-op="' + i + '" class="' + pilula + '"' + ccAtributos(p, o) + ">" + r + "</button>";
        }).join("") + '<label for="rv-cc-msg" data-cc-op="' + ops.length + '" class="' + pilula + ' btn-ghost"><span class="font-mono text-muted">' + LETRAS[ops.length] + "</span> Outra resposta</label></div>" +
        '<p class="text-xs text-muted">' + ops.map(function (o, i) { return LETRAS[i] + " " + e(efeitoOpcao(p, o)); }).join(" · ") + "</p></section>";
      var doca = p.resp ? "" : '<div class="sticky bottom-0 z-10 bg-base-200 pt-2 pb-2">' + bandeja +
        r3Compositor(p, { cls: "rounded-t-none", placeholder: "Escreva a resposta com as suas palavras…", rodape: "Claude Code · Revisão" }) + "</div>";
      return B.moldura(c, "revisao", cabPergunta(p) + conversa + doca + '<div class="mt-2">' + ccNota() + "</div>", { largura: "max-w-2xl" });
    }
  };

  Proto.tela("pergunta", {
    titulo: "Pergunta com conversa",
    rota_exemplo: "pergunta/ASK-0001",
    recomendada: "l",
    rodada: 3,
    rodada_atual: ["k", "l", "m", "n"],
    alternativas: {
      a: { nome: "Pergunta em cima, conversa embaixo", porque: "As opções logo no topo, para responder em um clique; a conversa e o “como será aplicada” ficam à mão para quando falta contexto.", render: PERG.a },
      b: { nome: "Tudo como conversa", porque: "Lê como um chat com o agente: a pergunta é a primeira mensagem e as opções viram respostas rápidas no fim.", render: PERG.b },
      c: { nome: "Diálogo sobre a Revisão", porque: "Você responde sem sair da fila: fecha e está de volta no item seguinte.", render: PERG.c },
      d: { nome: "Evidência ao lado", porque: "Perguntas de identidade se respondem olhando o trecho: o original com as menções marcadas fica ao lado das opções.", render: PERG.d },
      e: { nome: "Passo a passo", porque: "Entender, conversar e responder em três passos, para perguntas que pedem calma.", render: PERG.e },
      // Rodada 2 (2026-12-15): variações de B, "Tudo como conversa", no jeito de uma sessão do Claude Code.
      f: { nome: "Sessão do Claude Code", porque: "Lê como uma sessão de verdade: o agente mostra o que leu em linhas recolhidas, pergunta com opções A, B e C no fim da conversa, e a caixa de texto fica embaixo.", render: PERG2.f },
      g: { nome: "Conversa arejada", porque: "Mais calma: o que já foi dito recolhe numa linha, e a última fala do agente, o trecho da vistoria e as opções em cartões grandes ganham espaço.", render: PERG2.g },
      h: { nome: "Opções no lugar da caixa de texto", porque: "É como o Claude Code pergunta: as opções tomam o lugar da caixa de texto, presas embaixo, então há um só lugar para agir e a conversa acima fica limpa.", render: PERG2.h },
      i: { nome: "Conversa com a prova ao lado", porque: "A conversa à esquerda e, ao lado, o trecho com as menções marcadas e a pessoa que bate, para responder olhando a prova sem abrir nada.", render: PERG2.i },
      j: { nome: "Conversa compacta", porque: "Para quem responde muitas perguntas: uma linha por passo com a hora ao lado, cada opção num botão e o próximo da fila logo depois de responder.", render: PERG2.j },
      // Rodada 3 (2026-12-15): a partir da J, cada uma seguindo uma ferramenta de verdade.
      k: { nome: "Terminal do Claude Code", porque: "Segue o Claude Code no terminal: tudo em letra de máquina, ● para o que o agente faz e ⎿ para o resultado, e a pergunta toma o lugar do prompt com as opções em linhas.", render: PERG3.k },
      l: { nome: "Painel do Claude Code", porque: "Segue o Claude Code no app: o agente escreve solto, a sua fala num balão à direita, o que ele fez recolhido numa linha e a pergunta num cartão preso acima da caixa de texto.", render: PERG3.l },
      m: { nome: "Tarefa e artefatos", porque: "Segue a visão do agente do Google Antigravity: o trabalho aparece como uma tarefa com progresso, a decisão num cartão e, ao lado, a lista de passos e a evidência para conferir.", render: PERG3.m },
      n: { nome: "Bandeja de pergunta", porque: "Junta o “trabalhou em 2 passos” do Codex, que recolhe tudo numa régua, com a bandeja de perguntas do Cursor, presa em cima da caixa de texto com as opções em pílulas.", render: PERG3.n }
    }
  });

  // ---------- os cinco portões ----------
  var PORTOES = [
    { id: "confirmar", nome: "Confirmar", tec: "confirm", rigor: 1, quando: "Propostas comuns: o efeito fica dentro do Brain e dá para desfazer.", mostra: "título, prévia do efeito, Aceitar", registra: "Approval (via: ui)", tecla: "a" },
    { id: "exato", nome: "Payload exato", tec: "exact_payload", rigor: 4, quando: "Portas: o que sai da máquina (calendário, Drive). A aprovação fica presa ao digest.", mostra: "o payload exato, o destino e o digest", registra: "Approval com o digest", tecla: "Cmd+Enter" },
    { id: "estrutural", nome: "Mudança estrutural", tec: "structural", rigor: 3, quando: "Criar, mudar ou fechar objetivo e projeto, e promover.", mostra: "a diferença no plano e o motivo", registra: "PlanChange com o motivo", tecla: "Cmd+Enter" },
    { id: "motivo", nome: "Motivo", tec: "reason", rigor: 2, quando: "Descartar, reabrir, rejeitar, estágio lateral, substituir.", mostra: "o que muda e um campo de motivo sem preenchimento automático", registra: "o motivo no evento", tecla: "Cmd+Enter" },
    { id: "consentimento", nome: "Consentimento digitado", tec: "typed_consent", rigor: 5, quando: "Modo desenvolvedor (N-06) e saída de dados de extensões (R4). Provedores de memória na nuvem não pedem: escolher já é o consentimento (P-10).", mostra: "o que muda ou o que sai, e para onde; você digita ok", registra: "Consent com o texto digitado", tecla: "Cmd+Enter" }
  ];
  function feito(s, id) { return ((s.rv_portoes || {}).feitos || {})[id]; }
  function registrado(s, id) {
    var f = feito(s, id); if (!f) return "";
    return '<div class="alert alert-soft ' + (f.ok ? "alert-success" : "alert-info") + ' text-sm flex flex-wrap"><span class="flex-1">' + e(f.texto) + '</span><button class="btn btn-ghost btn-xs" data-acao="rv_portao_zerar" data-portao="' + e(id) + '">Ver de novo</button></div>';
  }
  function corpoPortao(s, id) {
    var g = s.rv_portoes || { digest: "4b7a0d12" };
    if (feito(s, id)) return registrado(s, id);
    if (id === "confirmar") return '<p class="font-medium">Dar prazo à compra da bancada fria</p><p class="text-sm"><span class="text-muted">Se aceitar:</span> TASK-0003 ganha prazo sugerido, antes de PROJ-1.3.</p>' +
      '<div class="flex gap-2"><button class="btn btn-primary btn-sm" data-acao="rv_portao" data-portao="confirmar">Aceitar ' + B.kbd("a") + '</button><button class="btn btn-ghost btn-sm" data-acao="rv_portao" data-portao="confirmar" data-cancelar="1">Cancelar</button></div>';
    if (id === "exato") {
      var linhas = linhasPayload(s, { tipo: "foco" }), visto = g.visto || g.digest;
      return '<p class="text-xs text-muted">Porta 1 · Foco · destino: Google Agenda, pelo seu agente · digest <span class="font-mono">' + e(visto) + "</span></p>" +
        '<pre class="bg-base-200 border border-base-300 rounded-box p-3 text-xs font-mono whitespace-pre-wrap">' + (linhas.length ? linhas.map(function (l) { return e(l); }).join("\n") : "nenhum bloco proposto") + "</pre>" +
        '<p class="text-xs text-muted">Editar cancela a aprovação e cria um rascunho novo.</p><div class="flex flex-wrap gap-2"><form data-acao="rv_portao" data-portao="exato"><input type="hidden" name="digest" value="' + e(visto) + '"><button class="btn btn-primary btn-sm">Aprovar este payload</button></form>' +
        '<button class="btn btn-ghost btn-sm" data-acao="rv_portao_editar">Editar ' + B.kbd("e") + '</button><button class="btn btn-ghost btn-sm" data-acao="rv_portao_editar" data-agente="1">Simular: o agente refez o rascunho</button></div>';
    }
    if (id === "estrutural") return '<p class="font-medium">Fechar PROJ-1.2 · Alvenaria da esquina</p><pre class="bg-base-200 border border-base-300 rounded-box p-3 text-xs font-mono whitespace-pre-wrap">− PROJ-1.2 Alvenaria da esquina (peso 1)\n  PROJ-1 progresso: 25% → 29%</pre>' +
      '<form class="flex flex-col gap-2" data-acao="rv_portao" data-portao="estrutural"><label class="text-xs text-muted" for="rv-g-estr">Motivo (obrigatório)</label><input id="rv-g-estr" name="motivo" class="input input-sm w-full" autocomplete="off"><div><button class="btn btn-primary btn-sm">Aplicar mudança</button></div></form>';
    if (id === "motivo") return '<p class="font-medium">Descartar OPP-0004 · Cardápio digital no balcão</p>' +
      '<form class="flex flex-col gap-2" data-acao="rv_portao" data-portao="motivo"><label class="text-xs text-muted" for="rv-g-mot">Motivo</label><input id="rv-g-mot" name="motivo" class="input input-sm w-full" placeholder="sem preenchimento automático" autocomplete="off"><div><button class="btn btn-error btn-sm">Descartar</button></div></form>';
    if (id === "consentimento") return '<p class="font-medium">Ligar o modo desenvolvedor</p><p class="text-sm">Extensões nativas locais rodam código seu nesta máquina, e as garantias das declarativas ficam suspensas enquanto uma delas estiver ligada. Nada é gravado antes de você digitar.</p>' +
      '<form class="flex flex-col gap-2" data-acao="rv_portao" data-portao="consentimento"><label class="text-xs text-muted" for="rv-g-ok">Digite ok para confirmar</label><input id="rv-g-ok" name="texto" class="input input-sm w-40 font-mono" autocomplete="off"><div><button class="btn btn-primary btn-sm">Ligar</button></div></form>';
    return "";
  }
  function corpoRelay(s) {
    if (feito(s, "relay")) return registrado(s, "relay");
    return '<p class="text-sm">Um agente pode retransmitir a sua aprovação (D-06): ela fica registrada com via: mcp e a citação literal.</p>' +
      '<form class="flex flex-col gap-2" data-acao="rv_portao" data-portao="relay"><label class="text-xs text-muted" for="rv-g-cit">O que você disse ao agente</label><input id="rv-g-cit" name="citacao" class="input input-sm w-full" value="pode mandar o plano de foco como está"><div><button class="btn btn-sm">Registrar como o agente</button></div></form>' +
      '<div class="flex flex-wrap items-center gap-2 border-t border-line-soft pt-2"><button class="btn btn-ghost btn-sm" data-acao="rv_portao" data-portao="autosync">Auto-sync tentar aprovar</button><span class="text-xs text-muted">Auto-sync nunca aprova (D-10).</span></div>';
  }
  function cabPortoes() { return B.cabecalho("Os cinco portões", "Todo ato que pede você passa por um destes portões. Uma extensão declara qual usa, mas não baixa um portão do Core (R7).", '<button class="btn btn-ghost btn-sm" data-acao="rv_portao_zerar" data-portao="todos">Ver todos de novo</button>'); }
  function rotaPortao(id, extra) { return "#/portoes?portao=" + id + (extra || ""); }

  var PORT = {
    a: function (c) {
      var s = c.estado;
      var cards = PORTOES.map(function (g, i) {
        return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3 p-4"><div class="flex items-center gap-2"><span class="badge badge-sm">' + (i + 1) + '</span><h2 class="font-semibold flex-1">' + e(g.nome) + '</h2><span class="text-xs text-muted font-mono">' + e(g.tec) + "</span></div>" +
          '<p class="text-xs text-muted">' + e(g.quando) + "</p>" + corpoPortao(s, g.id) + "</div></section>";
      }).join("") + '<section class="card bg-base-200 border border-base-300"><div class="card-body gap-3 p-4"><h2 class="font-semibold">Retransmitido pelo agente</h2>' + corpoRelay(s) + "</div></section>";
      return B.moldura(c, "revisao", cabPortoes() + '<div class="grid gap-4 md:grid-cols-2">' + cards + "</div>");
    },
    b: function (c) {
      var s = c.estado, on = c.query.portao || "confirmar";
      var abas = '<div role="tablist" class="tabs tabs-border mb-4 overflow-x-auto flex-nowrap">' + PORTOES.concat([{ id: "relay", nome: "Retransmitido" }]).map(function (g) {
        return '<a role="tab" class="tab whitespace-nowrap' + (g.id === on ? " tab-active" : "") + '" data-ir="' + e(rotaPortao(g.id)) + '">' + e(g.nome) + "</a>";
      }).join("") + "</div>";
      var g = PORTOES.find(function (x) { return x.id === on; });
      var explica = g ? '<dl class="flex flex-col gap-3 text-sm"><div><dt class="text-xs uppercase tracking-wider text-muted">Quando</dt><dd>' + e(g.quando) + '</dd></div><div><dt class="text-xs uppercase tracking-wider text-muted">O que mostra</dt><dd>' + e(g.mostra) + "</dd></div>" +
        '<div><dt class="text-xs uppercase tracking-wider text-muted">O que registra</dt><dd>' + e(g.registra) + '</dd></div><div><dt class="text-xs uppercase tracking-wider text-muted">Tecla</dt><dd><kbd class="kbd kbd-sm">' + e(g.tecla) + "</kbd></dd></div></dl>"
        : '<p class="text-sm">A mesma aprovação, vinda do agente com a sua citação literal (D-06). Auto-sync nunca aprova (D-10).</p>';
      return B.moldura(c, "revisao", cabPortoes() + abas + '<div class="grid gap-4 md:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)] items-start">' + explica +
        '<section class="card bg-base-100 border border-base-300 shadow-sm"><div class="card-body gap-3 p-4">' + (g ? corpoPortao(s, g.id) : corpoRelay(s)) + "</div></section></div>", { largura: "max-w-5xl" });
    },
    c: function (c) {
      var s = c.estado, on = c.query.portao || "confirmar";
      var ordem = PORTOES.slice().sort(function (x, y) { return x.rigor - y.rigor; });
      return B.moldura(c, "revisao", cabPortoes() + '<p class="text-sm text-muted mb-3">Do mais leve ao mais pesado: quanto mais o ato sai da máquina ou mexe no plano, mais o portão pede.</p><ul class="timeline timeline-vertical timeline-compact">' + ordem.map(function (g, i) {
        var aberto = g.id === on;
        return "<li>" + (i ? '<hr class="bg-base-300">' : "") + '<div class="timeline-middle"><span class="badge badge-sm ' + (aberto ? "badge-primary" : "") + '">' + g.rigor + '</span></div><div class="timeline-end mb-6 w-full"><div class="rounded-box border border-base-300 bg-base-100">' +
          '<a class="flex flex-wrap items-center gap-2 p-3 cursor-pointer" data-ir="' + e(rotaPortao(g.id)) + '"><span class="font-semibold flex-1">' + e(g.nome) + '</span><span class="text-xs text-muted">' + e(g.quando) + "</span></a>" +
          (aberto ? '<div class="border-t border-base-300 p-3 flex flex-col gap-3">' + corpoPortao(s, g.id) + "</div>" : "") + "</div></div>" + (i < ordem.length - 1 ? '<hr class="bg-base-300">' : "") + "</li>";
      }).join("") + "</ul>" + '<section class="card bg-base-200 border border-base-300"><div class="card-body gap-3 p-4"><h2 class="font-semibold">Retransmitido pelo agente</h2>' + corpoRelay(s) + "</div></section>", { largura: "max-w-3xl" });
    },
    d: function (c) {
      var s = c.estado, on = c.query.portao;
      var tabela = '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th>Portão</th><th>Quando</th><th>O que mostra</th><th>Registra</th><th>Tecla</th><th></th></tr></thead><tbody>' + PORTOES.map(function (g) {
        return '<tr><td class="font-medium">' + e(g.nome) + '<div class="text-xs text-muted font-mono">' + e(g.tec) + '</div></td><td class="text-sm">' + e(g.quando) + '</td><td class="text-sm">' + e(g.mostra) + '</td><td class="text-sm">' + e(g.registra) + '</td><td><kbd class="kbd kbd-xs">' + e(g.tecla) + "</kbd></td>" +
          '<td><a class="btn btn-sm" data-ir="' + e(rotaPortao(g.id)) + '">' + (feito(s, g.id) ? "Ver registro" : "Experimentar") + "</a></td></tr>";
      }).join("") + '<tr><td class="font-medium">Retransmitido pelo agente</td><td class="text-sm" colspan="4">A sua aprovação dita ao agente, gravada com via: mcp e a citação literal (D-06). Auto-sync nunca aprova (D-10).</td><td><a class="btn btn-sm" data-ir="' + e(rotaPortao("relay")) + '">Experimentar</a></td></tr></tbody></table></div>';
      var g = PORTOES.find(function (x) { return x.id === on; });
      var dialogo = on && (g || on === "relay") ? '<dialog class="modal" open><div class="modal-box flex flex-col gap-3"><div class="flex items-center gap-2"><h2 class="text-lg font-semibold flex-1">' + e(g ? g.nome : "Retransmitido pelo agente") + '</h2><a class="btn btn-ghost btn-sm btn-circle" data-ir="#/portoes" aria-label="Fechar">✕</a></div>' +
        (g ? '<p class="text-xs text-muted">' + e(g.quando) + "</p>" + corpoPortao(s, g.id) : corpoRelay(s)) + '<div class="modal-action"><a class="btn btn-ghost" data-ir="#/portoes">Cancelar</a></div></div><a class="modal-backdrop" data-ir="#/portoes">fechar</a></dialog>' : "";
      return B.moldura(c, "revisao", cabPortoes() + tabela + '<p class="text-xs text-muted mt-2">No app, cada portão abre como diálogo por cima da tela onde você está. Esc fecha sem gravar nada.</p>') + dialogo;
    }
  };

  Proto.tela("portoes", {
    titulo: "Os cinco portões",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Galeria em grade", porque: "Os cinco portões e a aprovação retransmitida, todos abertos ao mesmo tempo, para comparar e experimentar cada um.", render: PORT.a },
      b: { nome: "Um portão por aba", porque: "Cada aba explica quando o portão aparece, o que mostra e o que registra, com o portão de verdade ao lado.", render: PORT.b },
      c: { nome: "Escada de rigor", porque: "Do mais leve (Confirmar) ao mais pesado (Consentimento digitado), para ver por que cada ato pede mais ou menos de você.", render: PORT.c },
      d: { nome: "Tabela e diálogo", porque: "A tabela compara os cinco num olhar; “Experimentar” abre o portão como diálogo, do jeito que ele aparece no app.", render: PORT.d }
    }
  });

  Proto.acao("rv_portao", function (s, d) {
    var g = s.rv_portoes = s.rv_portoes || { digest: "4b7a0d12", feitos: {} }; g.feitos = g.feitos || {};
    var p = d.portao, txt;
    if (p === "autosync") return { aviso: "Auto-sync nunca aprova: sem você presente, o passo vira uma pergunta para depois (D-10).", tipo: "erro" };
    if (p === "confirmar") txt = d.cancelar ? "Cancelado: nada mudou." : "Registrado: Approval · via: ui · agora. TASK-0003 ganhou prazo sugerido.";
    if (p === "exato") { if (d.digest !== g.digest) { g.visto = g.digest; return { aviso: "O payload mudou depois que você abriu (digest novo " + g.digest + "). Confira de novo e aprove.", tipo: "erro" }; } txt = "Registrado: Approval presa ao digest " + g.digest + " · via: ui. O agente escreve os eventos."; }
    if (p === "estrutural") { if (!(d.motivo || "").trim()) return { aviso: "Diga o motivo: mudança no plano sempre guarda o porquê.", tipo: "erro" }; txt = "Registrado: PlanChange · PROJ-1.2 fechado · motivo: " + d.motivo.trim(); }
    if (p === "motivo") { if (!(d.motivo || "").trim()) return { aviso: "Diga o motivo do descarte; o campo não se preenche sozinho.", tipo: "erro" }; txt = "Registrado: OPP-0004 descartada · motivo: " + d.motivo.trim(); }
    if (p === "consentimento") { if ((d.texto || "").trim() !== "ok") return { aviso: "Digite ok para confirmar. Nada foi gravado.", tipo: "erro" }; txt = "Registrado: Consent digitado (“ok”) · modo desenvolvedor ligado."; }
    if (p === "relay") { if (!(d.citacao || "").trim()) return { aviso: "Sem a citação literal do dono, o agente não pode retransmitir a aprovação (D-06).", tipo: "erro" }; txt = "Registrado: Approval · via: mcp · citação: “" + d.citacao.trim() + "”"; }
    if (!txt) return {};
    g.feitos[p] = { ok: !d.cancelar, texto: txt };
    return { aviso: d.cancelar ? "Cancelado" : "Aprovação registrada" };
  });
  // Editar (você) mostra o rascunho novo na hora; "o agente refez" muda o payload por trás da tela que você está vendo.
  Proto.acao("rv_portao_editar", function (s, d) {
    var g = s.rv_portoes = s.rv_portoes || { digest: "4b7a0d12", feitos: {} };
    var visto = g.visto || g.digest;
    g.digest = proximoDigest(g.digest);
    if (d.agente) { g.visto = visto; return { aviso: "O agente refez o rascunho por trás: a tela ainda mostra o digest " + visto + ". Tente aprovar." }; }
    g.visto = g.digest;
    return { aviso: "Rascunho novo (digest " + g.digest + "): a aprovação anterior não vale mais" };
  });
  Proto.acao("rv_portao_zerar", function (s, d) {
    var g = s.rv_portoes = s.rv_portoes || { digest: "4b7a0d12", feitos: {} }; g.feitos = g.feitos || {};
    if (d.portao === "todos") g.feitos = {}; else delete g.feitos[d.portao];
    return {};
  });

  // ---------- o que o agente fez sozinho (D-03) ----------
  var SINAIS = [["Card em Concluído", "quadro da equipe ou Jira", null], ["PR mesclado ou commit", "Repositórios Git", "git_repos"],
    ["Reunião que aconteceu", "Granola ou Google Agenda, pelo agente", "google"], ["A sua palavra", "você disse, inclusive no chat do agente", null]];
  function acoesHoje(s) { return (s.sozinho || []).slice(); }
  function det(s, a) { return (s.rv_sozinho_detalhe || {})[a.id] || {}; }
  function desfazer(a) {
    return a.desfeito ? '<span class="badge badge-sm badge-ghost">Desfeito</span>' : '<button class="btn btn-sm" data-acao="desfazer_sozinho" data-id="' + e(a.id) + '">Desfazer</button>';
  }
  function evidencia(s, a) {
    var d = det(s, a), sinal = SINAIS[d.sinal || 0];
    return '<span class="flex flex-col"><span>' + e(a.evidencia) + " " + B.prov(d.prov) + '</span><span class="text-xs text-muted">sinal forte: ' + e(sinal[0]) + " · " + e(d.fonte || sinal[1]) + "</span></span>";
  }
  function fechamento(s, a) {
    var d = det(s, a); if (!d.como) return "";
    return '<dl class="grid gap-x-4 gap-y-1 sm:grid-cols-[auto_1fr] text-sm"><dt class="text-muted">Como</dt><dd>' + e(d.como) + '</dd><dt class="text-muted">Resultado</dt><dd>' + e(d.resultado) + "</dd>" +
      '<dt class="text-muted">Registro</dt><dd>' + cod(s, d.registro) + " " + e(tituloDe(s, d.registro)) + "</dd>" + (d.conquista ? '<dt class="text-muted">Conquista</dt><dd>' + cod(s, d.conquista) + " " + e(tituloDe(s, d.conquista)) + "</dd>" : "") + "</dl>";
  }
  function notaSinais(s) {
    var off = SINAIS.filter(function (x) { return x[2] && !B.ligada(x[2]); });
    if (!off.length) return "";
    return '<div class="alert alert-soft alert-info text-sm mt-4"><span>' + off.map(function (x) { return e(x[1]); }).join(", ") + " desligada: esse sinal parou de chegar, e o que ele fecharia vira proposta em Revisão.</span></div>";
  }
  function regraSozinho() { return '<p class="text-xs text-muted mt-4">O agente só age sozinho quando a mudança fica dentro do Brain, dá para desfazer e há um sinal forte (D-01). O resto vira proposta em Revisão. ' + '<span class="hidden lg:inline"><kbd class="kbd kbd-xs">j/k</kbd> navegar · <kbd class="kbd kbd-xs">⌘Z</kbd> desfazer o último</span></p>'; }
  function paginaSoz(c, corpo, largura) {
    var s = c.estado, lista = acoesHoje(s), n = lista.filter(function (a) { return !a.desfeito; }).length;
    var sub = vazio(c) || !lista.length ? "Hoje · nenhuma ação" : "Hoje · " + lista.length + (lista.length === 1 ? " ação" : " ações") + " · " + n + " em vigor · todas reversíveis";
    var cab = B.cabecalho("O que o agente fez sozinho", sub, '<a class="btn btn-ghost btn-sm" data-ir="#/atividade">Toda a atividade</a>');
    if (vazio(c) || !lista.length) return B.moldura(c, "inicio", cab + cartaoVazio("O agente ainda não agiu sozinho hoje", "Ele só age sozinho com sinal forte: card em Concluído, PR mesclado, reunião que aconteceu ou a sua palavra, e só quando a mudança fica dentro do Brain e dá para desfazer. O resto vira proposta.", '<a class="btn btn-sm" data-ir="#/revisao">Ver a Revisão</a>'), { largura: largura });
    var tudo = !n ? '<div class="alert alert-soft alert-success text-sm mb-4"><span>Você desfez tudo de hoje. Cada desfazer está em Atividade.</span></div>' : "";
    return B.moldura(c, "inicio", cab + tudo + corpo + notaSinais(s) + regraSozinho(), { largura: largura });
  }
  function riscado(a) { return a.desfeito ? " line-through text-muted" : ""; }

  var SOZ = {
    a: function (c) {
      var s = c.estado, lista = acoesHoje(s), sel = lista.find(function (a) { return a.id === c.query.item; }) || lista[0];
      var tabela = '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table"><thead><tr><th>Hora</th><th>Ação</th><th>Evidência</th><th></th></tr></thead><tbody>' + lista.map(function (a) {
        return '<tr class="' + (a === sel ? "bg-base-200" : "") + '"><td class="font-mono text-sm">' + e(a.hora) + '</td><td><a class="cursor-pointer link-hover' + riscado(a) + '" data-ir="#/sozinho?item=' + e(a.id) + '&manter_rolagem=1">' + e(a.o_que) + "</a></td><td>" + evidencia(s, a) + '</td><td class="text-right">' + desfazer(a) + "</td></tr>";
      }).join("") + "</tbody></table></div>";
      var rico = sel && det(s, sel).como ? '<section class="card bg-base-100 border border-base-300 mt-4"><div class="card-body gap-2 p-4"><h2 class="font-semibold">Fechamento rico · ' + e(det(s, sel).registro) + "</h2>" + fechamento(s, sel) + "</div></section>" : "";
      return paginaSoz(c, tabela + rico);
    },
    b: function (c) {
      var s = c.estado;
      return paginaSoz(c, '<div class="grid gap-4 md:grid-cols-2">' + acoesHoje(s).map(function (a) {
        return '<article class="card bg-base-100 border border-base-300"><div class="card-body gap-3 p-4"><div class="flex items-start gap-2"><span class="font-mono text-sm text-muted">' + e(a.hora) + '</span><h2 class="font-semibold flex-1' + riscado(a) + '">' + e(a.o_que) + "</h2></div>" +
          '<div class="text-sm">' + evidencia(s, a) + "</div>" + fechamento(s, a) + '<div class="card-actions justify-end">' + desfazer(a) + "</div></div></article>";
      }).join("") + "</div>", "max-w-5xl");
    },
    c: function (c) {
      var s = c.estado, lista = acoesHoje(s);
      return paginaSoz(c, '<ul class="timeline timeline-vertical timeline-compact">' + lista.map(function (a, i) {
        return "<li>" + (i ? '<hr class="bg-base-300">' : "") + '<div class="timeline-start font-mono text-sm text-muted">' + e(a.hora) + '</div><div class="timeline-middle"><span class="status ' + (a.desfeito ? "status-neutral" : "status-info") + '"></span></div>' +
          '<div class="timeline-end mb-6 flex flex-col gap-2 w-full"><div class="flex flex-wrap items-center gap-2"><span class="font-medium flex-1' + riscado(a) + '">' + e(a.o_que) + "</span>" + desfazer(a) + '</div><div class="text-sm">' + evidencia(s, a) + "</div>" +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Fechamento rico</summary><div class="collapse-content">' + fechamento(s, a) + "</div></details></div>" + (i < lista.length - 1 ? '<hr class="bg-base-300">' : "") + "</li>";
      }).join("") + "</ul>", "max-w-3xl");
    },
    d: function (c) {
      var s = c.estado, lista = acoesHoje(s);
      return paginaSoz(c, '<div class="flex flex-col gap-4">' + SINAIS.map(function (sinal, i) {
        var its = lista.filter(function (a) { return (det(s, a).sinal || 0) === i; });
        var off = sinal[2] && !B.ligada(sinal[2]);
        return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><div class="flex flex-wrap items-center gap-2"><h2 class="font-semibold flex-1">' + e(sinal[0]) + '</h2><span class="text-xs text-muted">' + e(sinal[1]) + (off ? " · desligada" : "") + "</span></div>" +
          (its.length ? '<ul class="flex flex-col">' + its.map(function (a) {
            return '<li class="flex flex-wrap items-center gap-3 py-2 border-t border-line-soft"><span class="font-mono text-sm text-muted">' + e(a.hora) + '</span><span class="flex-1 min-w-0' + riscado(a) + '">' + e(a.o_que) + '<span class="block text-xs text-muted">' + e(a.evidencia) + "</span></span>" + desfazer(a) + "</li>";
          }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada hoje por este sinal.</p>') + "</div></section>";
      }).join("") + "</div>", "max-w-3xl");
    }
  };

  Proto.tela("sozinho", {
    titulo: "O que o agente fez sozinho",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela do dia", porque: "Uma olhada por dia: hora, ação, evidência e Desfazer em cada linha; o fechamento rico da linha escolhida logo abaixo.", render: SOZ.a },
      b: { nome: "Cartões com fechamento rico", porque: "Cada ação já mostra como foi, o resultado e a conquista, para confiar sem abrir nada.", render: SOZ.b },
      c: { nome: "Linha do tempo", porque: "As ações na ordem em que aconteceram, como a manhã do agente; o detalhe abre quando você quer.", render: SOZ.c },
      d: { nome: "Por sinal forte", porque: "Agrupa pelo motivo de o agente ter agido sozinho (a lista fechada de sinais), e mostra o sinal que está desligado.", render: SOZ.d }
    }
  });

  // ---------- Perguntar ao Brain (/ask, O-02) ----------
  // A "busca" do protótipo: palavras-chave levam a registros e memórias reais dos dados; o resto é "Não consta".
  var BASE = [
    { chaves: ["galeria", "esquina", "ponto novo"], fonte: "DEC-0005", sintese: "Porque na galeria o ponto de equilíbrio chega no 9º mês, contra o 14º na esquina, e a reforma cabe em até 25 mil.",
      registros: [["DEC-0005", "Trocar a esquina pelo espaço da galeria: break-even no 9º mês (contra o 14º) e reforma de até 25 mil", "doc"], ["DEC-0001", "Ponto novo na loja da esquina (substituída pela DEC-0005)", "observado"]],
      memoria: [["SRC-0031", "Na reunião de números, o aluguel da galeria saiu 30% menor que o da esquina", "observado"], ["SRC-0024", "A vistoria da esquina apontou infiltração na parede dos fundos", "observado"]] },
    { chaves: ["forno", "lenha"], fonte: "DEC-0002", sintese: "O forno principal do novo ponto será a lenha: é a assinatura da casa, e o duto entra no orçamento da reforma.",
      registros: [["DEC-0002", "Forno principal do novo ponto será a lenha; duto orçado dentro da reforma", "doc"]],
      memoria: [["SRC-0027", "O forno a lenha custa 18% mais na instalação e dá a assinatura da casa", "doc"], ["SRC-0031", "Heitor-demo: o forno a lenha cabe na galeria com um duto novo", "observado"]] },
    { chaves: ["caio-demo", "orcamento", "reforma"], fonte: "TASK-0008", sintese: "O Caio-demo deve o orçamento da reforma da galeria, que venceu ontem.",
      registros: [["TASK-0008", "Revisar orçamento da reforma da galeria · Caio-demo · venceu há 1 dia", "observado"]],
      memoria: [["SRC-0031", "Você: “Caio-demo manda o orçamento até sexta”", "observado"]] },
    { chaves: ["cardapio", "receita", "marina"], fonte: "TASK-0002", sintese: "O cardápio está bloqueado: depende da Marina-demo aprovar as 8 receitas novas (TASK-0007).",
      registros: [["TASK-0002", "Montar cardápio com precificação · bloqueada por TASK-0007", "observado"], ["DEC-0003", "Estreia do cardápio: 70% clássicas, 30% novas", "observado"]],
      memoria: [["SRC-0029", "Marina-demo: “vamos estrear com 70% das clássicas, o freguês não pode se assustar”", "observado"]] }
  ];
  var SUGESTOES = ["Por que o forno vai ser a lenha?", "O que o Caio-demo me deve?", "Quanto custou a farinha em outubro?"];
  function resposta(s, c, q) {
    var n = norm(q), hit = vazio(c) ? null : BASE.find(function (b) { return b.chaves.some(function (k) { return n.indexOf(norm(k)) >= 0; }); });
    var f = function (l) { return (l || []).filter(function (r) { return existe(s, r[0]); }); };
    var reg = hit ? f(hit.registros) : [], mem = hit ? f(hit.memoria) : [];
    return { reg: reg, mem: mem, sintese: hit && existe(s, hit.fonte) ? hit.sintese : null, fonte: hit ? hit.fonte : null, nada: !reg.length && !mem.length };
  }
  function linhaFonte(s, r, num) {
    return '<li class="flex flex-wrap items-baseline gap-2 py-1">' + (num ? '<span class="text-xs text-muted font-mono">[' + num + "]</span>" : "") + cod(s, r[0]) + '<span class="flex-1 min-w-0">' + e(r[1]) + "</span>" + B.prov(r[2]) + "</li>";
  }
  function erroMemoria() {
    return '<div class="rounded-box border border-error/40 bg-base-100 p-3 flex flex-col gap-2"><p class="text-xs uppercase tracking-wider text-muted">Memória · fora do ar</p><ul class="steps steps-vertical text-sm">' +
      '<li class="step step-success" data-content="✓">Detectar o runtime de containers</li><li class="step step-error" data-content="✗">Iniciar o runtime · instalado mas parado</li></ul>' +
      '<p class="text-sm">Causa: o runtime de containers está parado. Abrimos o OrbStack (macOS) ou o Docker (Linux, WSL2) para você. A resposta acima veio só dos registros.</p>' +
      '<div class="flex flex-wrap gap-2"><a class="btn btn-sm btn-primary" data-ir="#/perguntar">Tentar de novo</a><a class="btn btn-sm btn-ghost" data-ir="#/cfg-saude">Ver em Saúde</a></div></div>';
  }
  function perna(s, titulo, nota, lista, numInicio) {
    return '<div><p class="text-xs uppercase tracking-wider text-muted">' + e(titulo) + ' <span class="normal-case tracking-normal">· ' + e(nota) + "</span></p>" +
      (lista.length ? '<ul class="flex flex-col">' + lista.map(function (r, i) { return linhaFonte(s, r, numInicio ? numInicio + i : 0); }).join("") + "</ul>" : '<p class="text-sm text-muted">Não consta nesta perna.</p>') + "</div>";
  }
  function naoConsta(c) {
    return '<div class="rounded-box border border-base-300 bg-base-100 p-3"><p class="font-semibold">Não consta.</p><p class="text-sm text-muted">' +
      (vazio(c) ? "Seu Brain ainda não tem registros: até o agente ler os primeiros documentos, toda pergunta responde assim." : "Nenhum registro, documento ou memória com fonte responde isso. O Brain não completa com suposição.") + "</p></div>";
  }
  // Cada parte da resposta com a perna e a fonte (O-02). Sem Hindsight a memória some e vira "documento" pela busca.
  function respostaHtml(s, c, q, ultima, numerar) {
    var r = resposta(s, c, q); if (r.nada) return naoConsta(c);
    var memOn = B.ligada("hindsight"), erro = ultima && c.query.memoria === "erro";
    return '<div class="flex flex-col gap-3 rounded-box border border-base-300 bg-base-100 p-3">' + (r.sintese ? "<p>" + e(r.sintese) + " " + cod(s, r.fonte) + "</p>" : "") +
      perna(s, "Registros", "sempre roda", r.reg, numerar ? 1 : 0) +
      (erro ? erroMemoria() : perna(s, memOn ? "Memória" : "Documento", memOn ? "Hindsight" : "memória: só busca", r.mem, numerar ? r.reg.length + 1 : 0)) + "</div>";
  }
  function rodape() {
    return '<p class="text-xs text-muted mt-3">registros: sempre · ' + (B.ligada("hindsight") ? 'memória: Hindsight (412 documentos) · <a class="link" data-ir="#/perguntar?memoria=erro">e se a memória cair?</a>' : "memória: só busca (Hindsight desligada)") + " · cada parte traz a fonte e a proveniência</p>";
  }
  function caixaPerguntar(c) {
    return '<form class="flex gap-2" data-acao="rv_perguntar"><input name="pergunta" class="input w-full" placeholder="Pergunte sobre o seu trabalho…" value="' + e(c.query.q || "") + '" autocomplete="off" aria-label="Pergunta"><button class="btn btn-primary">Perguntar</button></form>';
  }
  function sugestoes() {
    return '<div class="flex flex-wrap gap-1">' + SUGESTOES.map(function (q) { return '<button class="btn btn-xs btn-soft" data-acao="rv_perguntar" data-pergunta="' + e(q) + '">' + e(q) + "</button>"; }).join("") + "</div>";
  }
  function inicioConversa(c) {
    return '<div class="flex flex-col gap-2 text-sm"><p>' + (vazio(c) ? "Seu Brain ainda está vazio: por enquanto as respostas vão ser “Não consta”." : "Pergunte do seu jeito. O Brain responde só com o que tem fonte, e diz quando não sabe.") + "</p>" + sugestoes() + "</div>";
  }
  function fio(c, numerar) {
    var s = c.estado, qs = s.rv_ask || [];
    if (!qs.length) return inicioConversa(c);
    return qs.map(function (q, i) {
      return '<div class="chat chat-end"><div class="chat-bubble chat-bubble-primary">' + e(q) + '</div></div><div class="flex flex-col gap-1"><p class="text-xs text-muted">Brain</p>' + respostaHtml(s, c, q, i === qs.length - 1, numerar) + "</div>";
    }).join("");
  }
  // ---------- sessões guardadas (Perguntar ao Brain › B) ----------
  function tituloAuto(q) { q = String(q || "").trim(); return !q ? "Sessão sem título" : q.length > 48 ? q.slice(0, 47).trim() + "…" : q; }
  function tituloAtual(s) { var qs = s.rv_ask || [], t = s.rv_ask_titulo; return t && t.primeira === qs[0] ? t.texto : tituloAuto(qs[0]); }
  function sessoesDe(c) { return vazio(c) ? [] : (c.estado.rv_sessoes || []).slice().sort(function (a, b) { return b.quando - a.quando; }); }
  function nPerguntas(n) { return n + (n === 1 ? " pergunta" : " perguntas"); }
  function formRenomear(id, atual, voltar) {
    return '<form class="flex items-center gap-2" data-acao="rv_sessao_renomear" data-id="' + e(id) + '" data-voltar="' + e(voltar) + '">' +
      '<input name="titulo" class="input input-sm flex-1 min-w-0" value="' + e(atual) + '" maxlength="80" autocomplete="off" aria-label="Título da sessão" autofocus>' +
      '<button class="btn btn-sm btn-primary">Salvar</button><a class="btn btn-ghost btn-sm" data-ir="' + e(voltar) + '">Cancelar</a></form>';
  }
  // Na conversa: o título da sessão aberta, com Renomear.
  function linhaSessao(c) {
    var s = c.estado, qs = s.rv_ask || [];
    if (!qs.length) return "";
    if (c.query.renomear === "atual") return '<div class="border-b border-line-soft pb-2">' + formRenomear("atual", tituloAtual(s), "#/perguntar") + "</div>";
    return '<div class="flex items-center gap-2 border-b border-line-soft pb-2"><span class="text-xs text-muted">Sessão</span><span class="text-sm font-medium flex-1 min-w-0 truncate">' + e(tituloAtual(s)) + "</span>" +
      '<a class="btn btn-ghost btn-xs" data-ir="#/perguntar?renomear=atual">Renomear</a></div>';
  }
  // Conversa vazia: as últimas sessões, para continuar de onde parou.
  function recentes(c) {
    var l = sessoesDe(c); if ((c.estado.rv_ask || []).length || !l.length) return "";
    return '<div class="flex flex-col gap-1 pt-2"><p class="text-xs uppercase tracking-wider text-muted">Continuar de onde parou</p><ul class="flex flex-col">' + l.slice(0, 3).map(function (x) {
      return '<li><a class="flex items-baseline gap-2 rounded-box px-2 py-1.5 cursor-pointer hover:bg-base-200" data-acao="rv_sessao_abrir" data-id="' + e(x.id) + '"><span class="flex-1 min-w-0 truncate text-sm">' + e(x.titulo) + '</span><span class="text-xs text-muted shrink-0">' + e(B.relativo(x.quando)) + "</span></a></li>";
    }).join("") + '</ul><a class="link link-hover text-xs px-2" data-ir="#/perguntar?sessoes=1">Ver todas as sessões</a></div>';
  }
  function listaSessoes(c) {
    var s = c.estado, l = sessoesDe(c), qs = s.rv_ask || [], ren = c.query.renomear, volta = "#/perguntar?sessoes=1", ap = vazio(c) ? null : s.rv_sessao_apagada;
    var desfazer = ap ? '<div role="status" class="alert alert-soft text-sm py-2 flex flex-wrap items-center gap-2"><span class="flex-1 min-w-0">Sessão “' + e(ap.sessao.titulo) + "” apagada.</span>" +
      '<button class="btn btn-xs" data-acao="rv_sessao_desfazer">Desfazer</button><button class="btn btn-ghost btn-xs" data-acao="rv_sessao_esquecer" aria-label="Dispensar o aviso">✕</button></div>' : "";
    var linha = function (id, titulo, meta, abrir) {
      if (ren === id) return '<li class="py-1.5">' + formRenomear(id, titulo, volta) + "</li>";
      return '<li class="flex items-center gap-1 rounded-box px-2 py-1 hover:bg-base-200"><a class="flex-1 min-w-0 flex flex-col py-0.5 cursor-pointer"' + abrir + ' title="Abrir e continuar">' +
        '<span class="text-sm font-medium truncate">' + e(titulo) + '</span><span class="text-xs text-muted">' + meta + "</span></a>" +
        '<a class="btn btn-ghost btn-xs" data-ir="' + e(volta + "&renomear=" + encodeURIComponent(id)) + '">Renomear</a>' +
        '<button class="btn btn-ghost btn-xs" data-acao="rv_sessao_apagar" data-id="' + e(id) + '">Apagar</button></li>';
    };
    var itens = [];
    if (qs.length) itens.push(linha("atual", tituloAtual(s), '<span class="badge badge-xs badge-soft badge-primary">aberta agora</span> · ' + e(nPerguntas(qs.length)), ' data-ir="#/perguntar"'));
    l.forEach(function (x) { itens.push(linha(x.id, x.titulo, e(B.relativo(x.quando) + " · " + nPerguntas(x.perguntas.length)), ' data-acao="rv_sessao_abrir" data-id="' + e(x.id) + '"')); });
    var corpo = itens.length ? '<ul class="flex flex-col gap-0.5">' + itens.join("") + "</ul>"
      : '<div class="py-6 text-center flex flex-col gap-1"><p class="font-medium">Nenhuma sessão guardada</p><p class="text-sm text-muted">Quando você começar uma conversa nova, a anterior fica guardada aqui para você voltar nela.</p></div>';
    return '<p class="text-sm text-muted">Suas conversas com o Brain ficam guardadas aqui. Abra uma para continuar de onde parou.</p>' + desfazer + corpo;
  }

  function cabAsk() { return B.cabecalho("Perguntar ao Brain", "O Brain responde só com o que tem fonte. “Não consta” é uma resposta válida.", '<button class="btn btn-ghost btn-sm" data-acao="rv_nova_conversa">Nova conversa</button>'); }

  var ASK = {
    a: function (c) {
      return B.moldura(c, "inicio", cabAsk() + '<div class="flex flex-col gap-4">' + fio(c) + '<div class="sticky bottom-0 bg-base-200 py-3 flex flex-col gap-2">' + caixaPerguntar(c) + ((c.estado.rv_ask || []).length ? sugestoes() : "") + "</div>" + rodape() + "</div>", { largura: "max-w-3xl" });
    },
    // B (escolhida): o painel, agora com as sessões guardadas (abrir, renomear, apagar com Desfazer).
    b: function (c) {
      var lista = !!c.query.sessoes, n = sessoesDe(c).length;
      var alterna = lista ? '<a class="btn btn-ghost btn-xs" data-ir="#/perguntar">← Conversa</a>'
        : '<a class="btn btn-ghost btn-xs" data-ir="#/perguntar?sessoes=1">Sessões' + (n ? ' <span class="badge badge-xs">' + n + "</span>" : "") + "</a>";
      return fundoInicio(c) + '<dialog class="modal modal-end" open><div class="modal-box h-full max-h-none w-full max-w-lg rounded-none flex flex-col gap-3 p-0"><div class="flex items-center gap-1 px-4 pt-4"><h2 class="text-lg font-semibold flex-1">Perguntar ao Brain</h2>' +
        alterna + '<button class="btn btn-ghost btn-xs" data-acao="rv_sessao_nova">Nova conversa</button><a class="btn btn-ghost btn-sm btn-circle" data-ir="#/inicio" aria-label="Fechar">✕</a></div>' +
        '<div class="flex-1 overflow-y-auto px-4 flex flex-col gap-3">' + (lista ? listaSessoes(c) : linhaSessao(c) + fio(c) + recentes(c)) + "</div>" +
        '<div class="border-t border-base-300 p-4 flex flex-col gap-2">' + caixaPerguntar(c) + rodape() + "</div></div><a class=\"modal-backdrop\" data-ir=\"#/inicio\">fechar</a></dialog>";
    },
    c: function (c) {
      var s = c.estado, qs = s.rv_ask || [], q = qs[qs.length - 1];
      var antes = qs.slice(0, -1);
      var hist = antes.length ? '<details class="collapse collapse-arrow bg-base-100 border border-base-300 mb-4"><summary class="collapse-title text-sm">' + antes.length + (antes.length === 1 ? " pergunta anterior" : " perguntas anteriores") + '</summary><div class="collapse-content flex flex-col gap-3">' +
        antes.map(function (x) { return '<p class="font-medium">' + e(x) + "</p>" + respostaHtml(s, c, x, false); }).join("") + "</div></details>" : "";
      var r = q ? resposta(s, c, q) : null;
      var fontes = r && !r.nada ? '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><h2 class="font-semibold">Fontes</h2>' + perna(s, "Registros", "sempre roda", r.reg, 1) +
        (c.query.memoria === "erro" ? erroMemoria() : perna(s, B.ligada("hindsight") ? "Memória" : "Documento", B.ligada("hindsight") ? "Hindsight" : "memória: só busca", r.mem, r.reg.length + 1)) + "</div></section>" : "";
      var principal = q ? '<section class="flex flex-col gap-3"><p class="text-lg font-semibold">' + e(q) + "</p>" + (r.nada ? naoConsta(c) : '<p class="text-base">' + e(r.sintese || "Veja as fontes ao lado.") + " " +
        r.reg.concat(r.mem).map(function (x, i) { return '<span class="text-xs text-muted font-mono">[' + (i + 1) + "]</span>"; }).join(" ") + "</p>") + "</section>" : inicioConversa(c);
      return B.moldura(c, "inicio", cabAsk() + '<div class="mb-4">' + caixaPerguntar(c) + "</div>" + hist + '<div class="grid gap-4 lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)] items-start">' + principal + fontes + "</div>" + (q ? '<div class="mt-4">' + sugestoes() + "</div>" : "") + rodape(), { largura: "max-w-6xl" });
    },
    d: function (c) {
      var s = c.estado, qs = s.rv_ask || [], q = qs[qs.length - 1], r = q ? resposta(s, c, q) : null, memOn = B.ligada("hindsight");
      var col = function (titulo, nota, lista, extra) {
        return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><h2 class="font-semibold">' + e(titulo) + '</h2><p class="text-xs text-muted">' + e(nota) + "</p>" + (extra || "") +
          (lista.length ? '<ul class="flex flex-col">' + lista.map(function (x) { return linhaFonte(s, x); }).join("") + "</ul>" : '<p class="text-sm text-muted">Não consta.</p>') + "</div></section>";
      };
      var pernas = !q ? inicioConversa(c) : r.nada ? naoConsta(c) : (r.sintese ? '<p class="mb-3">' + e(r.sintese) + " " + cod(s, r.fonte) + "</p>" : "") + '<div class="grid gap-4 md:grid-cols-2">' + col("Registros", "Core · sempre roda: códigos, prazos e estados do banco", r.reg) +
        (c.query.memoria === "erro" ? erroMemoria() : col(memOn ? "Memória" : "Documento", memOn ? "Hindsight · memory.recall" : "memória: só busca (sem provedor)", r.mem)) + "</div>";
      var antes = qs.slice(0, -1).reverse();
      return B.moldura(c, "inicio", cabAsk() + '<div class="mb-4">' + caixaPerguntar(c) + "</div>" + (q ? '<p class="text-lg font-semibold mb-3">' + e(q) + "</p>" : "") + pernas +
        (antes.length ? '<p class="text-xs uppercase tracking-wider text-muted mt-6 mb-1">Antes nesta conversa</p><ul class="flex flex-col">' + antes.map(function (x) { return '<li class="py-1 border-t border-line-soft text-sm">' + e(x) + "</li>"; }).join("") + "</ul>" : "") + rodape(), { largura: "max-w-5xl" });
    },
    e: function (c) {
      var s = c.estado, qs = s.rv_ask || [], n = c.query.n != null && qs[Number(c.query.n) - 1] != null ? Number(c.query.n) - 1 : qs.length - 1;
      var lado = '<aside class="flex flex-col gap-1"><p class="text-xs uppercase tracking-wider text-muted mb-1">Nesta conversa</p>' + (qs.length ? '<ul class="menu w-full bg-base-100 border border-base-300 rounded-box p-1">' + qs.map(function (q, i) {
        return '<li><a class="' + (i === n ? "menu-active" : "") + '" data-ir="#/perguntar?n=' + (i + 1) + '">' + e(q) + "</a></li>";
      }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma pergunta ainda.</p>') + '<button class="btn btn-ghost btn-sm mt-2" data-acao="rv_nova_conversa">Nova conversa</button></aside>';
      var q = qs[n];
      var corpo = q ? '<section class="flex flex-col gap-3"><p class="text-lg font-semibold">' + e(q) + "</p>" + respostaHtml(s, c, q, n === qs.length - 1) + "</section>" : inicioConversa(c);
      return B.moldura(c, "inicio", B.cabecalho("Perguntar ao Brain", "O Brain responde só com o que tem fonte. “Não consta” é uma resposta válida.") + '<div class="mb-4">' + caixaPerguntar(c) + "</div>" +
        '<div class="grid gap-4 md:grid-cols-[minmax(0,1fr)_minmax(0,2.5fr)] items-start">' + lado + "<div>" + corpo + (q ? '<div class="mt-3">' + sugestoes() + "</div>" : "") + "</div></div>" + rodape(), { largura: "max-w-6xl" });
    }
  };

  Proto.tela("perguntar", {
    titulo: "Perguntar ao Brain",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Conversa em página", porque: "Uma conversa longa numa coluna, com a caixa de pergunta sempre embaixo, como um chat.", render: ASK.a },
      b: { nome: "Painel sobre a página", porque: "Abre pelo Ir para… por cima de onde você está (O-02): pergunta, confere a fonte e fecha sem perder a tela.", render: ASK.b },
      c: { nome: "Resposta e fontes lado a lado", porque: "A resposta em texto corrido com notas numeradas; as fontes, com perna e proveniência, na coluna ao lado.", render: ASK.c },
      d: { nome: "Uma coluna por perna", porque: "Registros e Memória lado a lado, para ver de onde veio cada parte e o que falta quando a memória está desligada.", render: ASK.d },
      e: { nome: "Perguntas à esquerda", porque: "As perguntas da conversa numa lista ao lado: dá para voltar a uma resposta anterior sem rolar.", render: ASK.e }
    }
  });

  Proto.acao("rv_perguntar", function (s, d) {
    var q = (d.pergunta || "").trim();
    if (!q) return { aviso: "Escreva a pergunta", tipo: "erro" };
    s.rv_ask = (s.rv_ask || []).concat([q]);
    var r = Proto.rota();
    return r.tela === "perguntar" && r.query.n === String(s.rv_ask.length) && !r.query.q ? {} : { ir: "#/perguntar?n=" + s.rv_ask.length };
  });
  Proto.acao("rv_nova_conversa", function (s) { s.rv_ask = []; return { aviso: "Conversa nova" }; });

  // Sessões guardadas (B). Abrir uma antiga guarda a aberta; apagar deixa um Desfazer na lista.
  function novoIdSessao(s) {
    var n = 0, ver = function (id) { var m = /^S-(\d+)$/.exec(id || ""); if (m) n = Math.max(n, Number(m[1])); };
    (s.rv_sessoes || []).forEach(function (x) { ver(x.id); });
    if (s.rv_sessao_apagada) ver(s.rv_sessao_apagada.sessao.id);
    return "S-" + (n + 1);
  }
  function arquivarAtual(s) {
    var qs = s.rv_ask || []; if (!qs.length) return null;
    var x = { id: novoIdSessao(s), titulo: tituloAtual(s), perguntas: qs.slice(), quando: 0 };
    s.rv_sessoes = [x].concat(s.rv_sessoes || []); s.rv_ask = []; s.rv_ask_titulo = null;
    return x;
  }
  // Ir para a conversa só se ainda não estiver nela (o mesmo hash não redesenha a tela).
  function irConversa(aviso) { var r = Proto.rotaSemAlt(Proto.rota()) === "perguntar" ? {} : { ir: "#/perguntar" }; r.aviso = aviso; return r; }
  Proto.acao("rv_sessao_nova", function (s) {
    s.rv_sessao_apagada = null;
    return irConversa(arquivarAtual(s) ? "Conversa anterior guardada em Sessões" : "Conversa nova");
  });
  Proto.acao("rv_sessao_abrir", function (s, d) {
    var l = s.rv_sessoes || [], i = l.findIndex(function (x) { return x.id === d.id; }); if (i < 0) return {};
    var x = l.splice(i, 1)[0];
    s.rv_sessao_apagada = null;
    arquivarAtual(s);
    s.rv_ask = x.perguntas.slice(); s.rv_ask_titulo = { primeira: s.rv_ask[0], texto: x.titulo };
    return irConversa("“" + x.titulo + "” aberta: continue de onde parou");
  });
  Proto.acao("rv_sessao_renomear", function (s, d) {
    var t = (d.titulo || "").trim();
    if (!t) return { aviso: "Dê um título à sessão", tipo: "erro" };
    if (d.id === "atual") { if (!(s.rv_ask || []).length) return {}; s.rv_ask_titulo = { primeira: s.rv_ask[0], texto: t }; }
    else { var x = (s.rv_sessoes || []).find(function (y) { return y.id === d.id; }); if (!x) return {}; x.titulo = t; }
    return { ir: d.voltar || "#/perguntar?sessoes=1", aviso: "Título salvo" };
  });
  Proto.acao("rv_sessao_apagar", function (s, d) {
    if (d.id === "atual") {
      var qs = s.rv_ask || []; if (!qs.length) return {};
      s.rv_sessao_apagada = { sessao: { id: novoIdSessao(s), titulo: tituloAtual(s), perguntas: qs.slice(), quando: 0 }, era_atual: true };
      s.rv_ask = []; s.rv_ask_titulo = null;
    } else {
      var l = s.rv_sessoes || [], i = l.findIndex(function (x) { return x.id === d.id; }); if (i < 0) return {};
      s.rv_sessao_apagada = { sessao: l.splice(i, 1)[0], pos: i };
    }
    return { aviso: "Sessão apagada" };
  });
  Proto.acao("rv_sessao_desfazer", function (s) {
    var a = s.rv_sessao_apagada; if (!a) return {};
    s.rv_sessao_apagada = null;
    if (a.era_atual && !(s.rv_ask || []).length) { s.rv_ask = a.sessao.perguntas.slice(); s.rv_ask_titulo = { primeira: s.rv_ask[0], texto: a.sessao.titulo }; }
    else { s.rv_sessoes = s.rv_sessoes || []; s.rv_sessoes.splice(Math.min(a.pos || 0, s.rv_sessoes.length), 0, a.sessao); }
    return { aviso: "Sessão de volta" };
  });
  Proto.acao("rv_sessao_esquecer", function (s) { s.rv_sessao_apagada = null; return {}; });

  // ---------- teclado (fora de campos; o motor fica com as letras a–e, que trocam a versão) ----------
  if (typeof document !== "undefined" && document.addEventListener) document.addEventListener("keydown", function (ev) {
    var tag = ev.target && ev.target.tagName;
    if (ev.defaultPrevented || ev.altKey || tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") return;
    var r = Proto.rota();
    if (r.tela === "sozinho" && (ev.metaKey || ev.ctrlKey) && ev.key.toLowerCase() === "z") {
      var ultimo = (Proto.estado.sozinho || []).filter(function (a) { return !a.desfeito; }).pop();
      if (ultimo) { ev.preventDefault(); Proto.fazer("desfazer_sozinho", { id: ultimo.id }); }
      return;
    }
    if (ev.metaKey || ev.ctrlKey) return;
    if (r.tela === "sozinho" && (ev.key === "j" || ev.key === "k")) {
      var l = Proto.estado.sozinho || [], i = Math.max(0, l.findIndex(function (a) { return a.id === r.query.item; }));
      var j = ev.key === "j" ? Math.min(i + 1, l.length - 1) : Math.max(i - 1, 0);
      if (l[j]) { ev.preventDefault(); Proto.ir("#/sozinho?item=" + l[j].id + "&manter_rolagem=1"); }
      return;
    }
    // Pergunta, rodadas 2 e 3: A, B… escolhem a opção (C, onde aparece, vai para a caixa de texto). Só nas versões f–n:
    // nas antigas, abertas por ?alt=, as letras a–e continuam do motor. As letras f–n continuam trocando a versão.
    if (r.tela === "pergunta") {
      var tecla = ev.key.toLowerCase();
      if (["f", "g", "h", "i", "j", "k", "l", "m", "n"].indexOf(document.documentElement.dataset.alternativa) < 0 || !/^[a-e]$/.test(tecla)) return;
      var op = document.querySelector('[data-cc-op="' + LETRAS.indexOf(tecla.toUpperCase()) + '"]');
      if (!op) return;
      ev.preventDefault();
      if (op.tagName === "LABEL") { var caixaMsg = document.getElementById("rv-cc-msg"); if (caixaMsg) caixaMsg.focus(); return; }
      var det = op.tagName === "SUMMARY" ? op.closest("details") : null;
      if (!det || !det.open) op.click();
      if (det) { var campo = det.querySelector('input[name="detalhe"]'); if (campo) setTimeout(function () { campo.focus(); }, 0); }
      return;
    }
    if (r.tela !== "revisao") return;
    var lista = fila(Proto.estado).filter(function (it) { return !r.query.tipo || it.tipo === r.query.tipo; });
    if (!lista.length) return;
    var k = Math.max(0, lista.findIndex(function (it) { return it.id === r.query.item; })), it = lista[k];
    if (ev.key === "j" || ev.key === "k") {
      ev.preventDefault();
      var alvo = lista[ev.key === "j" ? Math.min(k + 1, lista.length - 1) : Math.max(k - 1, 0)];
      Proto.ir(rotaRev(r.query, { item: alvo.id, manter_rolagem: 1 }));
    } else if (ev.key === "x") {
      var d = document.getElementById("rv-rej-" + it.id);
      if (d) { ev.preventDefault(); d.open = true; var inp = document.getElementById("rv-motivo-" + it.id); if (inp) inp.focus(); }
    } else if (ev.key === "r" && it.tipo === "pergunta") {
      ev.preventDefault(); Proto.ir("#/pergunta/" + it.id);
    } else if (ev.key === " " && it.lote) {
      var cb = document.getElementById("rv-sel-" + it.id);
      if (cb) { ev.preventDefault(); cb.checked = !cb.checked; }
    }
  });
})();
