// Documentos e Pessoas: a caixa de entrada dos originais (D03), o leitor Original · Resumo (D04), a lista de pessoas
// (D05) e o dossiê de uma pessoa (D06).
// Regras: C-02 e ADR-0006 (originais SRC-#### imutáveis, guardados como arquivos), C-05 (proveniência em cada fato),
// E-16 (soltar arquivos ou pastas, copiar ou mover, duplicata conferida), E-17 (leitor com Original e Resumo),
// E-12 (o processamento roda em etapas na página, nunca num modal), G-01 (identidade ambígua vira pergunta, nunca
// palpite), G-02 (snapshot antes do uso), G-11/N-11 (o agente transcreve áudio e vídeo com as ferramentas dele),
// H-01 (memória pela extensão hindsight), O-08 ("Mostrar na pasta" em todo sistema), U13 (códigos no texto do agente
// viram chips a partir dos dados). Relatório da pessoa só com a extensão reports.
// Fora: Mensagens (J-02), área Time (I-01), carrossel de faces (E-06), login Google (Q-01).
(function () {
  "use strict";
  var e = Proto.esc;

  Object.assign(window.DADOS_INICIAIS, {
    // Originais que chegaram e ainda não viraram artefato (esperam o agente).
    dc_pendentes: [
      { id: "SRC-0032", tipo: "documento", titulo: "orcamento-exaustao-fornecedor-b.pdf", data: 0, pessoas: ["caio-demo"], projetos: ["PROJ-1"], origem: "enviado por você (copiado)", estado: "texto extraído · esperando o agente",
        original: "Orçamento nº 118 — Exaustão industrial\nCoifa inox de 2,4 m, duto até a cobertura e laudo de vazão.\nTotal: R$ 18.400,00 · validade de 15 dias.",
        resumo_previsto: "Segundo orçamento de exaustão para a galeria: R$ 18.400,00 com coifa, duto e laudo. Vale 15 dias." },
      { id: "SRC-0033", tipo: "áudio", titulo: "recado-heitor-fermentacao.m4a", data: 0, pessoas: ["heitor-demo"], projetos: ["PROJ-3"], origem: "enviado por você (movido)", estado: "esperando a transcrição do agente", original: null },
      { id: "SRC-0034", tipo: "conector", titulo: "#expansao-demo · 14 mensagens", data: -1, pessoas: ["marina-demo", "caio-demo"], projetos: ["PROJ-1"], origem: "snapshot do Slack, pelo agente", estado: "snapshot guardado · esperando o agente",
        original: "Marina-demo: o orçamento da reforma chegou?\nCaio-demo: sai até sexta, falta só o laudo da exaustão.",
        resumo_previsto: "Caio-demo confirmou o orçamento da reforma para sexta; falta o laudo da exaustão." }
    ],
    // O que saiu de cada original (as tarefas vêm do campo fonte de cada uma).
    dc_extraidos: {
      "SRC-0031": [{ cod: "DEC-0005", prov: "doc" }, { cod: "DEC-0004", prov: "observado" }, { cod: "TASK-0008", prov: "observado" }],
      "SRC-0029": [{ cod: "DEC-0003", prov: "observado" }],
      "SRC-0027": [{ cod: "DEC-0002", prov: "doc" }],
      "SRC-0024": [{ cod: "ASK-0001", prov: "observado" }]
    },
    dc_aliases: { "marina-demo": ["a sócia", "a chef"], "heitor-demo": ["o padeiro-chefe"], "sonia-demo": ["a contadora"], "caio-demo": ["o empreiteiro"] },
    // Identidades em dúvida: viram pergunta (ASK-####), nunca palpite.
    dc_duvidas: [{ alias: "o empreiteiro", pergunta: "ASK-0001", candidato: "caio-demo", fonte: "SRC-0024" }],
    // Trechos da memória (extensão hindsight) com a tag pessoa:<id>.
    dc_memoria: {
      "marina-demo": [{ src: "SRC-0029", texto: "Prefere decidir o cardápio com teste no balcão antes de fixar preço.", prov: "observado" }, { src: "SRC-0031", texto: "Acompanha de perto o custo do aluguel da galeria.", prov: "observado" }],
      "caio-demo": [{ src: "SRC-0024", texto: "Costuma pedir prazo extra para laudos técnicos.", prov: "observado" }],
      "heitor-demo": [{ src: "SRC-0031", texto: "Defende o forno a lenha como assinatura da casa.", prov: "observado" }]
    },
    dc_job: null,
    dc_duplicata: null,
    dc_desfazer: [],
    dc_relatorio: {}
  });

  var TIPOS = ["reunião", "documento", "conector", "áudio", "vídeo", "imagem"];

  // ---------- utilidades ----------
  function vazio(c) { return c.estado.sessao && c.estado.sessao.pessoa_id === "primeira-vez"; }
  function norm(x) { return String(x == null ? "" : x).toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").trim(); }
  function docs(s) { return s.documentos || []; }
  function pendentes(s) { return s.dc_pendentes || []; }
  function todos(s) { return pendentes(s).concat(docs(s)); }
  function doc(s, id) { return todos(s).find(function (d) { return d.id === id; }); }
  function pendente(s, d) { return pendentes(s).indexOf(d) >= 0; }
  function pessoa(s, id) { return (s.contatos || []).find(function (p) { return p.id === id; }); }
  function rota(c, base, mud) {
    var q = Object.assign({}, c.query, mud || {}); delete q.alt; delete q.solo;
    var ks = Object.keys(q).filter(function (k) { return q[k] != null && q[k] !== ""; });
    return "#/" + base + (ks.length ? "?" + ks.map(function (k) { return encodeURIComponent(k) + "=" + encodeURIComponent(q[k]); }).join("&") : "");
  }
  function proxSrc(s) { var n = 0; todos(s).forEach(function (d) { var m = String(d.id).match(/^SRC-(\d+)$/); if (m) n = Math.max(n, Number(m[1])); }); return "SRC-" + String(n + 1).padStart(4, "0"); }
  function tipoDoArquivo(nome) {
    var x = norm(nome).split(".").pop();
    if (["m4a", "mp3", "wav", "ogg", "aac"].indexOf(x) >= 0) return "áudio";
    if (["mp4", "mov", "webm", "mkv"].indexOf(x) >= 0) return "vídeo";
    if (["jpg", "jpeg", "png", "heic", "gif", "webp"].indexOf(x) >= 0) return "imagem";
    return "documento";
  }
  function atividade(s, o_que, detalhe) { (s.atividade = s.atividade || []).push({ hora: "agora", quem: "você", o_que: o_que, detalhe: detalhe || "" }); }
  function chipTipo(t) { return '<span class="badge badge-sm badge-soft ' + (t === "reunião" ? "badge-info" : t === "conector" ? "badge-neutral" : t === "áudio" || t === "vídeo" ? "badge-warning" : "badge-ghost") + '">' + e(t) + "</span>"; }
  function seloNovo(d) { return d.novo ? '<span class="badge badge-sm badge-primary">novo</span>' : ""; }
  // U13: o texto do agente é escapado; um código só vira chip se existir nos dados.
  function existe(s, cod) {
    var p = cod.split("-")[0];
    if (p === "TASK") return (s.tarefas || []).some(function (t) { return t.id === cod; });
    if (p === "DEC") return (s.decisoes || []).some(function (t) { return t.id === cod; });
    if (p === "SRC") return !!doc(s, cod);
    if (p === "ASK" || p === "PROP") return (s.revisao || []).some(function (t) { return t.id === cod; });
    if (p === "GOAL") return (s.objetivos || []).some(function (t) { return t.id === cod; });
    if (p === "PROJ") return (s.projetos || []).some(function (t) { return cod.indexOf(t.id) === 0; });
    return false;
  }
  function textoAgente(s, txt) {
    return e(txt).replace(/\b(TASK|DEC|SRC|ASK|PROP|GOAL|PROJ)-\d+(?:\.\d+)?\b/g, function (m) { return existe(s, m) ? B.chip(m) : m; });
  }
  function fatos(s, id) {
    var l = ((s.dc_extraidos || {})[id] || []).map(function (x) {
      var p = x.cod.split("-")[0], reg;
      if (p === "DEC") { reg = (s.decisoes || []).find(function (d) { return d.id === x.cod; }); return reg ? { cod: x.cod, tipo: "decisão", titulo: reg.titulo, prov: x.prov } : null; }
      if (p === "TASK") { reg = (s.tarefas || []).find(function (d) { return d.id === x.cod; }); return reg ? { cod: x.cod, tipo: "tarefa", titulo: reg.titulo, prov: x.prov } : null; }
      if (p === "ASK") { reg = (s.revisao || []).find(function (d) { return d.id === x.cod; }); return reg ? { cod: x.cod, tipo: "pergunta", titulo: reg.titulo, prov: x.prov, ir: "#/pergunta/" + x.cod } : null; }
      return null;
    }).filter(Boolean);
    (s.tarefas || []).forEach(function (t) { if (t.fonte === id && !l.some(function (f) { return f.cod === t.id; })) l.push({ cod: t.id, tipo: "tarefa", titulo: t.titulo, prov: t.prov }); });
    return l;
  }
  function linhaFato(f) {
    return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(f.cod) + '<span class="badge badge-sm badge-ghost">' + e(f.tipo) + "</span>" +
      '<span class="flex-1 min-w-40">' + (f.ir ? '<a class="link link-hover cursor-pointer" data-ir="' + e(f.ir) + '">' + e(f.titulo) + "</a>" : e(f.titulo)) + "</span>" + B.prov(f.prov) + "</li>";
  }
  function pessoasLinks(s, ids) {
    return (ids || []).map(function (id) { return id === "voce" ? '<span class="badge badge-sm badge-ghost">Você</span>' : '<a class="badge badge-sm badge-ghost cursor-pointer" data-ir="#/pessoa/' + e(id) + '">' + e(B.pessoa(id)) + "</a>"; }).join(" ");
  }
  function iniciais(nome) { return e(B.iniciais(nome || "?")); }
  function avatar(nome, tam) { return '<span class="avatar avatar-placeholder"><span class="' + (tam || "w-8") + ' rounded-full bg-neutral text-neutral-content text-xs">' + iniciais(nome) + "</span></span>"; }

  // ---------- Desfazer (E-11) ----------
  function guardar(s, item) { s.dc_desfazer = (s.dc_desfazer || []).concat([item]).slice(-10); }
  function barraDesfazer(s) {
    var u = (s.dc_desfazer || []).slice(-1)[0]; if (!u) return "";
    return '<div role="status" aria-live="polite" class="alert alert-soft alert-success mb-4 py-2 flex flex-wrap"><span class="flex-1 min-w-0">✓ ' + e(u.texto) + '</span><button class="btn btn-sm" data-acao="dc_desfazer">Desfazer</button><button class="btn btn-ghost btn-sm btn-square" data-acao="dc_ok" aria-label="Fechar o aviso">✕</button></div>';
  }

  // ---------- Documentos ----------
  // O arrastar e soltar do sistema: cada arquivo vira um envio (pastas entram com o que têm dentro; links simbólicos ficam de fora).
  window.DC = {
    soltar: function (ev) {
      ev.preventDefault();
      var modo = (document.querySelector('input[name="dc_modo"]:checked') || {}).value || "copiar";
      Array.prototype.forEach.call((ev.dataTransfer && ev.dataTransfer.files) || [], function (f) { Proto.fazer("dc_enviar", { arquivo: { nome: f.name, tamanho: f.size }, modo: modo }); });
    }
  };
  function zonaSoltar(compacta) {
    return '<form class="rounded-box border-2 border-dashed border-base-300 bg-base-100 ' + (compacta ? "p-3" : "p-5") + ' flex flex-col gap-2 items-center text-center mb-4" data-acao="dc_enviar" ondragover="event.preventDefault()" ondrop="DC.soltar(event)">' +
      '<p class="' + (compacta ? "text-sm" : "") + '">Solte arquivos ou pastas aqui</p>' +
      '<div class="flex flex-wrap gap-3 justify-center text-sm"><label class="label"><input type="radio" class="radio radio-sm" name="dc_modo" value="copiar" checked> Copiar (o original fica onde está)</label><label class="label"><input type="radio" class="radio radio-sm" name="dc_modo" value="mover"> Mover para o Brain</label></div>' +
      '<div class="flex flex-wrap gap-2 justify-center items-center"><input type="file" name="arquivo" class="file-input file-input-sm w-64" aria-label="Escolher arquivo"><button class="btn btn-primary btn-sm">Enviar ' + B.kbd("n") + "</button></div>" +
      '<p class="text-xs text-muted">Links simbólicos são ignorados. Nada é apagado sem confirmação. O Brain confere se o original já existe.</p></form>';
  }
  function avisoDuplicata(s) {
    var d = s.dc_duplicata; if (!d) return "";
    var ex = doc(s, d.existente);
    return '<div role="alert" class="alert alert-soft alert-warning mb-4 flex flex-col items-stretch gap-2"><p class="font-semibold">Este original já está no Brain</p>' +
      '<p class="text-sm">“' + e(d.nome) + "” tem o mesmo conteúdo de " + B.chip(d.existente) + (ex ? " · " + e(ex.titulo) : "") + ".</p>" +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-sm btn-primary" data-acao="dc_dup_ligar">Ligar ao existente</button><button class="btn btn-sm" data-acao="dc_dup_manter">Guardar mesmo assim</button><button class="btn btn-ghost btn-sm" data-acao="dc_dup_cancelar">Cancelar o envio</button></div></div>';
  }
  function jobHtml(s) {
    var j = s.dc_job; if (!j) return "";
    var rodando = j.etapas.some(function (x) { return x.s === "rodando"; });
    return '<section class="card bg-base-100 border border-base-300 mb-4" aria-live="polite"><div class="card-body gap-2"><div class="flex items-center"><h2 class="font-semibold flex-1">' + (rodando ? "O agente está processando a caixa de entrada" : "Processamento da caixa de entrada") + "</h2>" +
      (rodando ? '<span class="loading loading-spinner loading-sm"></span>' : '<button class="btn btn-ghost btn-xs" data-acao="dc_job_fechar">Fechar</button>') + '</div><ul class="steps steps-vertical text-sm">' +
      j.etapas.map(function (x) {
        var cls = x.s === "ok" ? "step-success" : x.s === "erro" ? "step-error" : x.s === "rodando" ? "step-primary" : "";
        return '<li class="step ' + cls + '" data-content="' + (x.s === "ok" ? "✓" : x.s === "erro" ? "✕" : "…") + '"><div class="text-left py-1"><p>' + e(x.t) + "</p>" + (x.det ? '<p class="text-xs text-muted">' + e(x.det) + "</p>" : "") +
          (x.s === "erro" && x.id ? '<div class="flex gap-2 mt-1"><button class="btn btn-xs" data-acao="dc_processar">Tentar de novo</button><a class="btn btn-ghost btn-xs" data-ir="#/leitor/' + e(x.id) + '?descartar=1">Descartar com motivo</a></div>' : "") + "</div></li>";
      }).join("") + "</ul>" + (rodando ? '<div class="flex flex-wrap items-center gap-2"><span class="text-xs text-muted flex-1">Você pode sair desta tela; o resultado aparece aqui e na Atividade.</span><button class="btn btn-sm" data-acao="dc_job_avancar">Atualizar</button></div>' : "") + "</div></section>";
  }
  function linhaCaixa(s, d) {
    return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + chipTipo(d.tipo) + B.chip(d.id) + '<a class="flex-1 min-w-40 link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + "</a>" +
      '<span class="text-xs text-muted">' + e(d.estado || "esperando o agente") + "</span>" + '<span class="badge badge-sm badge-ghost">' + e(d.origem || "") + '</span><span class="text-xs text-muted">' + e(B.relativo(d.data)) + "</span></li>";
  }
  function caixa(s, opts) {
    opts = opts || {};
    var l = pendentes(s);
    return '<section class="card bg-base-100 border border-base-300 mb-4"><div class="card-body gap-1"><div class="flex flex-wrap items-center gap-2"><h2 class="text-lg font-semibold flex-1">Caixa de entrada <span class="badge badge-sm badge-ghost align-middle">' + l.length + "</span></h2>" +
      (l.length && !(s.dc_job && s.dc_job.etapas.some(function (x) { return x.s === "rodando"; })) ? '<button class="btn btn-sm' + (opts.primaria ? " btn-primary" : "") + '" data-acao="dc_processar">Pedir ao agente agora</button>' : "") + "</div>" +
      '<p class="text-xs text-muted">Originais que chegaram e ainda não viraram resumo. O Auto-sync processa sozinho; o botão adianta.</p>' +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (d) { return linhaCaixa(s, d); }).join("") + "</ul>" : '<p class="text-sm text-success">✓ Caixa vazia: tudo o que chegou já foi lido pelo agente.</p>') + "</div></section>";
  }
  function filtroTipos(c) {
    var s = c.estado, t = c.query.tipo || "", presentes = TIPOS.filter(function (k) { return todos(s).some(function (d) { return d.tipo === k; }); });
    return '<div class="flex flex-wrap gap-1 mb-2" role="group" aria-label="Filtrar por tipo"><a class="btn btn-xs ' + (!t ? "btn-active" : "btn-ghost") + '" data-ir="' + e(rota(c, "documentos", { tipo: "" })) + '">Todos</a>' + presentes.map(function (k) {
      return '<a class="btn btn-xs ' + (t === k ? "btn-active" : "btn-ghost") + '" data-ir="' + e(rota(c, "documentos", { tipo: t === k ? "" : k })) + '">' + e(k) + "</a>";
    }).join("") + "</div>";
  }
  function originaisFiltrados(c) { var t = c.query.tipo; return docs(c.estado).filter(function (d) { return !t || d.tipo === t; }).slice().sort(function (a, b) { return b.data - a.data; }); }
  function acoesDoc(d) { return '<button class="btn btn-ghost btn-xs" data-acao="dc_mostrar" data-id="' + e(d.id) + '">Mostrar na pasta</button>'; }
  function tabelaOriginais(c) {
    var s = c.estado, l = originaisFiltrados(c);
    if (!l.length) return '<p class="text-sm text-muted p-4">Nenhum original deste tipo.</p>';
    return '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Tipo</th><th>Original</th><th>Data</th><th>Pessoas</th><th>Projetos</th><th>Fatos</th><th></th></tr></thead><tbody>' + l.map(function (d) {
      return '<tr class="hover:bg-base-200"><td>' + chipTipo(d.tipo) + '</td><td class="min-w-56">' + B.chip(d.id) + ' <a class="link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + "</a> " + seloNovo(d) + "</td>" +
        '<td class="whitespace-nowrap text-sm">' + e(B.data(d.data)) + '</td><td class="text-sm">' + (d.pessoas || []).length + "</td><td>" + (d.projetos || []).map(B.chip).join(" ") + '</td><td class="text-sm">' + fatos(s, d.id).length + "</td><td>" + acoesDoc(d) + "</td></tr>";
    }).join("") + "</tbody></table></div>";
  }
  function cabDocs(s) {
    var n = pendentes(s).length, novos = docs(s).filter(function (d) { return d.novo; }).length;
    return B.cabecalho("Documentos", n + " na caixa de entrada · " + docs(s).length + " originais" + (novos ? " · " + novos + " novos" : "") + ". Cada original tem um código SRC e abre no leitor.",
      (novos ? '<button class="btn btn-ghost btn-sm" data-acao="dc_todos_vistos">Marcar todos como vistos</button>' : ""));
  }
  function docsVazio(c) {
    var primeira = vazio(c);
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">' + (primeira ? "Nenhum documento ainda" : "Nenhum original") + "</h2>" +
      "<p>Solte aqui reuniões, PDFs ou pastas inteiras. O agente lê cada original, escreve o resumo e extrai tarefas e decisões com a fonte.</p>" +
      (primeira ? '<div class="flex flex-wrap gap-2"><a class="btn" data-ir="#/wz-inicio">Conectar o agente</a><a class="btn" data-ir="#/imp-origem">Importar do Brain 2</a></div>' : "") + "</div></section>";
  }
  function midia() { return '<p class="text-xs text-muted mt-3">Áudio e vídeo: o agente transcreve com as ferramentas dele e devolve o texto; o Brain guarda o original e o texto.</p>'; }
  function semDocs(c) { return vazio(c) || (!docs(c.estado).length && !pendentes(c.estado).length); }
  function paginaDocs(c, corpo, opts) {
    opts = opts || {};
    var s = c.estado;
    // semZona: a versão põe a zona de soltar, o aviso de duplicata e o cartão do agente no lugar dela (uma vez só).
    var topo = vazio(c) || opts.semZona ? "" : zonaSoltar(opts.zonaCompacta) + avisoDuplicata(s) + jobHtml(s);
    return B.moldura(c, "documentos", cabDocs(vazio(c) ? { documentos: [], dc_pendentes: [] } : s) + barraDesfazer(s) + topo + (semDocs(c) ? docsVazio(c) : corpo) + midia(), { largura: opts.largura || "max-w-6xl" });
  }
  function grupoDia(n) { return n === 0 ? "Hoje" : n === -1 ? "Ontem" : n >= -7 ? "Esta semana" : n >= -31 ? "Este mês" : "Antes"; }

  // ---------- Leitor ----------
  function naoEncontrado(c, id) {
    return B.moldura(c, "documentos", B.cabecalho("Original não encontrado", "") + '<section class="card bg-base-100 border border-base-300 max-w-xl"><div class="card-body gap-3"><p>Não há original com o código ' + e(id || "") + " nesta instância.</p><div><a class=\"btn btn-primary btn-sm\" data-ir=\"#/documentos\">Ver os documentos</a></div></div></section>");
  }
  function abaAtual(c, d, pend) { var a = c.query.aba; if (a === "original" || a === "resumo") return a; return pend ? "original" : "resumo"; }
  function abas(c, d, aba, classe) {
    return '<div role="tablist" class="tabs ' + (classe || "tabs-border") + '">' + [["original", "Original"], ["resumo", "Resumo"]].map(function (a) {
      return '<a role="tab" class="tab' + (a[0] === aba ? " tab-active" : "") + '" aria-selected="' + (a[0] === aba) + '" data-ir="' + e(rota(c, "leitor/" + d.id, { aba: a[0] })) + '">' + e(a[1]) + "</a>";
    }).join("") + "</div>";
  }
  function conteudoOriginal(s, d) {
    if (d.original == null) return '<div class="rounded-box bg-base-200 p-4 flex flex-col gap-2"><p>' + e(d.tipo === "áudio" || d.tipo === "vídeo" ? "O Brain guardou o arquivo de " + d.tipo + ". O texto chega quando o agente transcrever com as ferramentas dele." : "Este original não tem texto extraído.") + '</p><div><button class="btn btn-sm" data-acao="dc_mostrar" data-id="' + e(d.id) + '">Mostrar na pasta</button></div></div>';
    return '<pre class="whitespace-pre-wrap font-sans leading-relaxed">' + e(d.original) + "</pre>";
  }
  function conteudoResumo(s, d) {
    if (d.resumo == null) return '<div class="rounded-box bg-base-200 p-4 flex flex-col gap-2"><p>Ainda sem resumo. O agente escreve o resumo e os fatos na próxima rodada do Auto-sync, ou agora se você pedir.</p><div><button class="btn btn-sm" data-acao="dc_processar">Pedir ao agente agora</button></div></div>';
    return '<p class="text-xs text-muted mb-2">Escrito pelo agente · tratado como texto não confiável</p><p class="leading-relaxed">' + textoAgente(s, d.resumo) + "</p>";
  }
  function caixaFatos(s, d, titulo) {
    var l = fatos(s, d.id);
    return '<section class="flex flex-col"><h2 class="text-xs uppercase tracking-wider text-muted mb-1">' + e(titulo || "Fatos extraídos") + " · " + l.length + "</h2>" +
      (l.length ? '<ul class="flex flex-col">' + l.map(linhaFato).join("") + '</ul><p class="text-xs text-muted mt-1">Cada fato aponta para este original: é a proveniência que o resto do Brain mostra.</p>' : '<p class="text-sm text-muted">' + (d.resumo == null ? "Nada extraído ainda." : "Nenhum fato saiu deste original.") + "</p>") + "</section>";
  }
  function ligacoes(s, d) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Ligações</h2>' +
      '<p class="text-sm flex flex-wrap gap-1 items-center"><span class="text-muted w-16">Pessoas</span>' + (pessoasLinks(s, d.pessoas) || '<span class="text-muted">não consta</span>') + "</p>" +
      '<p class="text-sm flex flex-wrap gap-1 items-center"><span class="text-muted w-16">Projetos</span>' + ((d.projetos || []).map(B.chip).join(" ") || '<span class="text-muted">não consta</span>') + "</p></div></section>";
  }
  function memoria(s, d) {
    if (!B.ligada("hindsight")) return "";
    var pend = pendente(s, d);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-xs uppercase tracking-wider text-muted">Memória</h2><p class="text-sm flex items-center gap-2"><span class="status ' + (pend ? "status-warning" : "status-success") + '"></span>' +
      (pend ? "ainda não está no banco de memória" : "no banco de memória · sincronizado") + "</p></div></section>";
  }
  function acoesLeitor(c, d, pend) {
    return '<button class="btn btn-sm" data-acao="dc_mostrar" data-id="' + e(d.id) + '">Mostrar na pasta</button><button class="btn btn-ghost btn-sm" data-acao="dc_baixar" data-id="' + e(d.id) + '">Baixar</button>' +
      (d.novo ? '<button class="btn btn-ghost btn-sm" data-acao="dc_visto" data-id="' + e(d.id) + '">Marcar como visto</button>' : "") +
      (pend ? '<a class="btn btn-ghost btn-sm text-error" data-ir="' + e(rota(c, "leitor/" + d.id, { descartar: "1" })) + '">Descartar com motivo</a>' : "");
  }
  function subLeitor(s, d) { return [d.tipo, B.data(d.data), (d.pessoas || []).length + " pessoa" + ((d.pessoas || []).length === 1 ? "" : "s"), d.origem || ""].filter(Boolean).join(" · "); }
  function formDescartarSrc(c, d) {
    if (c.query.descartar !== "1" || !pendente(c.estado, d)) return "";
    return '<form class="card bg-base-100 border border-error/50 mb-4" data-acao="dc_descartar" data-id="' + e(d.id) + '"><div class="card-body gap-2"><p class="font-semibold">Descartar ' + e(d.id) + " da caixa de entrada?</p>" +
      '<p class="text-sm text-muted">O agente não vai processar este original. O motivo fica registrado e você pode desfazer.</p>' +
      ["Não tem nada de trabalho", "Já está em outro original", "Enviei por engano"].map(function (m) { return '<label class="label text-sm"><input type="radio" class="radio radio-sm" name="motivo" value="' + e(m) + '"> ' + e(m) + "</label>"; }).join("") +
      '<div class="flex gap-2 justify-end"><a class="btn btn-ghost btn-sm" data-ir="' + e(rota(c, "leitor/" + d.id, { descartar: "" })) + '">Cancelar</a><button class="btn btn-error btn-sm">Descartar</button></div></div></form>';
  }
  function paginaLeitor(c, montar) {
    var s = c.estado, id = (c.params || [])[0], d = doc(s, id);
    if (vazio(c) || !d) return naoEncontrado(c, id);
    var pend = pendente(s, d), aba = abaAtual(c, d, pend);
    return B.moldura(c, "documentos", '<a class="link text-sm text-muted" data-ir="#/documentos">← Documentos</a>' + montar(s, d, pend, aba) , { largura: "max-w-6xl" });
  }
  function cabLeitor(c, s, d, pend) { return B.cabecalho(d.id + " · " + d.titulo, subLeitor(s, d), acoesLeitor(c, d, pend)) + barraDesfazer(s) + formDescartarSrc(c, d) + jobHtml(s); }
  function leitura(s, d, aba) { return aba === "original" ? conteudoOriginal(s, d) : conteudoResumo(s, d); }

  // ---------- Pessoas ----------
  function meDeve(s, id) { return (s.tarefas || []).filter(function (t) { return t.lista === "aguardando" && t.quem === id && t.coluna !== "feita"; }); }
  function euDevo(s, p) { var n = norm(p.nome); return (s.tarefas || []).filter(function (t) { return t.lista === "minhas" && t.coluna !== "feita" && norm(t.titulo).indexOf(n) >= 0; }); }
  function decisoesCom(s, id) { return (s.decisoes || []).filter(function (d) { return (d.por || []).indexOf(id) >= 0; }); }
  function docsCom(s, id) { return docs(s).filter(function (d) { return (d.pessoas || []).indexOf(id) >= 0; }).sort(function (a, b) { return b.data - a.data; }); }
  function projetosDe(s, id) { return (s.projetos || []).filter(function (p) { return p.dono === id; }); }
  function aliases(s, id) { return (s.dc_aliases || {})[id] || []; }
  function ultima(p) { return p.ultimo != null ? B.relativo(p.ultimo) : "não consta"; }
  function duvidasAbertas(s) { return (s.dc_duvidas || []).filter(function (x) { return (s.revisao || []).some(function (r) { return r.id === x.pergunta; }); }); }
  function avisoDuvidas(s) {
    var l = duvidasAbertas(s); if (!l.length) return "";
    return '<div class="alert alert-soft alert-info mb-4 flex flex-wrap">' + l.map(function (x) {
      return '<span class="flex-1 min-w-0">“' + e(x.alias) + "” aparece em " + B.chip(x.fonte) + " e ainda não tem dono. O Brain perguntou em vez de chutar.</span>" + '<a class="btn btn-sm" data-ir="#/pergunta/' + e(x.pergunta) + '">Responder ' + e(x.pergunta) + "</a>";
    }).join("") + "</div>";
  }
  function formNovaPessoa(c, voltar) {
    return '<form class="flex flex-col gap-1" data-acao="dc_nova_pessoa">' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Nome</legend><input class="input w-full" name="nome" placeholder="Ex.: Joana-demo" autofocus></fieldset>' +
      '<div class="grid sm:grid-cols-2 gap-x-3"><fieldset class="fieldset"><legend class="fieldset-legend">Papel</legend><input class="input w-full" name="papel" placeholder="Ex.: Fornecedora de laticínios"></fieldset>' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Relação</legend><select class="select w-full" name="relacao">' + ["sócia", "par", "equipe", "fornecedor", "fornecedora", "cliente", "outra"].map(function (r) { return "<option>" + r + "</option>"; }).join("") + "</select></fieldset></div>" +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Apelidos (separados por vírgula)</legend><input class="input w-full" name="aliases" placeholder="Ex.: Joana, a do queijo"></fieldset>' +
      '<div class="flex gap-2 justify-end mt-2"><a class="btn btn-ghost btn-sm" data-ir="' + e(voltar) + '">Cancelar</a><button class="btn btn-primary btn-sm">Criar pessoa ' + B.kbd("⌘↵") + "</button></div></form>";
  }
  function cabPessoas(c) {
    var s = c.estado, n = vazio(c) ? 0 : (s.contatos || []).length;
    return B.cabecalho("Pessoas", (n ? (n + 1) + " pessoas, contando você." : "Só você por enquanto.") + " O agente usa esta lista para saber de quem cada reunião fala.", '<a class="btn btn-primary btn-sm" data-ir="#/pessoas?nova=1">Nova pessoa ' + B.kbd("n") + "</a>");
  }
  function pessoasVazio(c) {
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">Só você por enquanto</h2><p>O agente cria pessoas quando lê reuniões e documentos. Se alguém aparecer com nome ambíguo, ele pergunta antes de ligar. Você também pode criar uma pessoa agora.</p>' +
      '<div><a class="btn btn-primary" data-ir="#/pessoas?nova=1">Nova pessoa</a></div></div></section>';
  }
  function semPessoas(c) { return vazio(c) || !(c.estado.contatos || []).length; }
  function linhaVoce(s) { var d = s.dono || {}; return { nome: d.nome || "Você (demo)", papel: d.papel || "", relacao: "dono do Brain" }; }
  function paginaPessoas(c, corpo, opts) {
    opts = opts || {};
    var s = c.estado, nova = c.query.nova === "1";
    var form = nova ? (opts.dialogo ? '<dialog class="modal" open><div class="modal-box max-w-lg"><div class="flex items-center mb-2"><h2 class="text-lg font-semibold flex-1">Nova pessoa</h2><a class="btn btn-ghost btn-sm btn-circle" data-ir="#/pessoas" aria-label="Fechar">✕</a></div>' + formNovaPessoa(c, "#/pessoas") + '</div><a class="modal-backdrop" data-ir="#/pessoas">fechar</a></dialog>' :
      '<section class="card bg-base-100 border border-primary mb-4"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Nova pessoa</h2>' + formNovaPessoa(c, "#/pessoas") + "</div></section>") : "";
    return B.moldura(c, "pessoas", cabPessoas(c) + (opts.dialogo ? "" : form) + (vazio(c) ? "" : avisoDuvidas(s)) + (semPessoas(c) ? pessoasVazio(c) : corpo) + (opts.dialogo ? form : ""), { largura: opts.largura || "max-w-6xl" });
  }
  function contagem(n, cls) { return n ? '<span class="badge badge-sm ' + (cls || "badge-ghost") + '">' + n + "</span>" : '<span class="text-muted">0</span>'; }

  // ---------- Pessoa (dossiê) ----------
  function pessoaNaoEncontrada(c, id) {
    return B.moldura(c, "pessoas", B.cabecalho("Pessoa não encontrada", "") + '<section class="card bg-base-100 border border-base-300 max-w-xl"><div class="card-body gap-3"><p>Não há pessoa com o identificador ' + e(id || "") + ".</p><div><a class=\"btn btn-primary btn-sm\" data-ir=\"#/pessoas\">Ver as pessoas</a></div></div></section>");
  }
  function ondeEstamos(s, p) {
    var md = meDeve(s, p.id), ed = euDevo(s, p), dc = decisoesCom(s, p.id), pj = projetosDe(s, p.id), dd = docsCom(s, p.id);
    var partes = [];
    partes.push(md.length ? "Te deve " + md.length + " (" + md.map(function (t) { return t.id + ", " + (t.prazo == null ? "sem prazo" : (t.prazo < 0 ? "venceu " : "vence ") + B.relativo(t.prazo)); }).join("; ") + ")." : "Não te deve nada.");
    partes.push(ed.length ? "Você deve " + ed.length + "." : "Você não deve nada.");
    if (dc.length) partes.push(dc.length + (dc.length > 1 ? " decisões" : " decisão") + " juntos, a última " + B.relativo(dc[0].data) + ".");
    if (pj.length) partes.push("Responsável por " + pj.map(function (x) { return x.id + " (" + x.pct + "%)"; }).join(", ") + ".");
    if (dd.length) partes.push("Última conversa registrada: " + dd[0].titulo + ", " + B.relativo(dd[0].data) + ".");
    return partes.join(" ");
  }
  function caixaLista(titulo, itens, vazioTxt) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-lg font-semibold">' + e(titulo) + ' <span class="badge badge-sm badge-ghost align-middle">' + itens.length + "</span></h2>" +
      (itens.length ? '<ul class="flex flex-col">' + itens.join("") + "</ul>" : '<p class="text-sm text-muted">' + e(vazioTxt) + "</p>") + "</div></section>";
  }
  function liTarefa(t) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(t.id) + '<a class="flex-1 min-w-40 link link-hover cursor-pointer" data-ir="#/tarefa/' + e(t.id) + '">' + e(t.titulo) + '</a><span class="text-xs ' + (t.prazo != null && t.prazo < 0 ? "text-error" : "text-muted") + '">' + (t.prazo != null && t.prazo < 0 ? "venceu " + e(B.relativo(t.prazo)) : e(B.data(t.prazo))) + "</span></li>"; }
  function liDecisao(d) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(d.id) + '<span class="flex-1 min-w-40 ' + (d.situacao === "substituída" ? "text-muted" : "") + '">' + e(d.titulo) + (d.situacao === "substituída" ? " (substituída)" : "") + "</span>" + B.prov(d.prov) + '<span class="text-xs text-muted">' + e(B.data(d.data)) + "</span></li>"; }
  function liDoc(d) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + chipTipo(d.tipo) + B.chip(d.id) + '<a class="flex-1 min-w-40 link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + '</a><span class="text-xs text-muted">' + e(B.relativo(d.data)) + "</span></li>"; }
  function liProjeto(p) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(p.id) + '<span class="flex-1">' + e(p.titulo) + '</span><span class="text-xs text-muted">' + (Number(p.pct) || 0) + "%</span></li>"; }
  function blocoMeDeve(s, p) { return caixaLista("Me deve", meDeve(s, p.id).map(liTarefa), "Não te deve nada agora."); }
  function blocoEuDevo(s, p) { return caixaLista("Eu devo", euDevo(s, p).map(liTarefa), "Você não deve nada a esta pessoa."); }
  function blocoDecisoes(s, p) { return caixaLista("Decisões juntos", decisoesCom(s, p.id).map(liDecisao), "Nenhuma decisão registrada com esta pessoa."); }
  function blocoDocs(s, p) { return caixaLista("Documentos recentes", docsCom(s, p.id).slice(0, 5).map(liDoc), "Nenhum original cita esta pessoa."); }
  function blocoProjetos(s, p) { var l = projetosDe(s, p.id); return l.length ? caixaLista("Projetos que lidera", l.map(liProjeto), "") : ""; }
  function blocoDossie(s, p) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Onde estamos com ' + e(p.nome) + "</h2><p>" + e(ondeEstamos(s, p)) + '</p><p class="text-xs text-muted">Montado dos registros' + (B.ligada("hindsight") ? " e da memória" : "") + ".</p></div></section>";
  }
  function blocoMemoria(s, p) {
    if (!B.ligada("hindsight")) return "";
    var l = (s.dc_memoria || {})[p.id] || [];
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-lg font-semibold">Da memória</h2><p class="text-xs text-muted">Trechos com a etiqueta pessoa:' + e(p.id) + "</p>" +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (m) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft"><span class="flex-1 min-w-40">' + e(m.texto) + "</span>" + B.chip(m.src) + B.prov(m.prov) + "</li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">Não consta nada na memória sobre esta pessoa.</p>') + "</div></section>";
  }
  function blocoRelatorio(s, p) {
    if (!B.ligada("reports")) return "";
    var r = (s.dc_relatorio || {})[p.id];
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Relatório da pessoa</h2><p class="text-sm text-muted">Markdown e HTML para preparar o 1:1.</p>' +
      (r ? '<ul class="steps steps-vertical text-sm" aria-live="polite">' + r.etapas.map(function (x) { return '<li class="step step-success" data-content="✓"><span class="text-left">' + e(x) + "</span></li>"; }).join("") + '</ul><a class="link text-sm" data-ir="#/relatorios">Abrir em Relatórios</a>' :
        '<div><button class="btn btn-sm" data-acao="dc_relatorio" data-id="' + e(p.id) + '">Gerar relatório</button></div>') + "</div></section>";
  }
  function blocoApelidos(s, p) {
    var l = aliases(s, p.id);
    return '<p class="text-sm"><span class="text-muted">Apelidos:</span> ' + (l.length ? l.map(function (a) { return '<span class="badge badge-sm badge-ghost">' + e(a) + "</span>"; }).join(" ") : '<span class="text-muted">nenhum</span>') + "</p>";
  }
  function formEditarPessoa(c, p, voltar) {
    return '<form class="flex flex-col gap-1" data-acao="dc_editar_pessoa" data-id="' + e(p.id) + '"><div class="grid sm:grid-cols-2 gap-x-3">' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Papel</legend><input class="input w-full" name="papel" value="' + e(p.papel) + '"></fieldset>' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Relação</legend><input class="input w-full" name="relacao" value="' + e(p.relacao) + '"></fieldset></div>' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Apelidos (separados por vírgula)</legend><input class="input w-full" name="aliases" value="' + e(aliases(c.estado, p.id).join(", ")) + '"></fieldset>' +
      '<p class="text-xs text-muted">Um apelido em dúvida (como “o empreiteiro”) se resolve respondendo a pergunta do agente, não aqui.</p>' +
      '<div class="flex gap-2 justify-end mt-2"><a class="btn btn-ghost btn-sm" data-ir="' + e(voltar) + '">Cancelar</a><button class="btn btn-primary btn-sm">Salvar ' + B.kbd("⌘↵") + "</button></div></form>";
  }
  function editarInline(c, p) {
    if (c.query.editar !== "1") return "";
    return '<section class="card bg-base-100 border border-primary mb-4"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Editar ' + e(p.nome) + "</h2>" + formEditarPessoa(c, p, "#/pessoa/" + p.id) + "</div></section>";
  }
  function acoesPessoa(c, p) { return '<a class="btn btn-sm" data-ir="' + e(rota(c, "pessoa/" + p.id, { editar: "1" })) + '">Editar ' + B.kbd("e") + "</a>"; }
  function paginaPessoa(c, montar, largura) {
    var s = c.estado, id = (c.params || [])[0], p = pessoa(s, id);
    if (vazio(c) || !p) return pessoaNaoEncontrada(c, id);
    return B.moldura(c, "pessoas", '<a class="link text-sm text-muted" data-ir="#/pessoas">← Pessoas</a>' + montar(s, p), { largura: largura || "max-w-6xl" });
  }
  function cabPessoa(c, s, p) { return B.cabecalho(p.nome, p.papel + " · " + p.relacao + " · última interação " + ultima(p), acoesPessoa(c, p)) + editarInline(c, p); }

  // ---------- ações ----------
  Proto.acao("dc_enviar", function (s, d) {
    var a = d.arquivo; if (!a || !a.nome) return { aviso: "Escolha um arquivo ou solte uma pasta", tipo: "erro" };
    var igual = todos(s).find(function (x) { return norm(x.titulo) === norm(a.nome); });
    if (igual) { s.dc_duplicata = { nome: a.nome, modo: d.modo || d.dc_modo || "copiar", existente: igual.id }; return { aviso: "Este original já existe: " + igual.id + ". Ligue ao existente ou guarde mesmo assim.", tipo: "erro" }; }
    return Proto.acoes.dc_guardar(s, { nome: a.nome, modo: d.modo || d.dc_modo || "copiar" });
  });
  Proto.acao("dc_guardar", function (s, d) {
    var id = proxSrc(s), tipo = tipoDoArquivo(d.nome);
    s.dc_pendentes = s.dc_pendentes || [];
    s.dc_pendentes.unshift({ id: id, tipo: tipo, titulo: d.nome, data: 0, pessoas: [], projetos: [], origem: "enviado por você (" + (d.modo === "mover" ? "movido" : "copiado") + ")",
      estado: tipo === "áudio" || tipo === "vídeo" ? "esperando a transcrição do agente" : "esperando o agente", original: tipo === "documento" ? "Texto extraído de " + d.nome + "." : null });
    s.dc_desfazer = (s.dc_desfazer || []).concat([{ tipo: "enviado", id: id, texto: id + " na caixa de entrada" }]).slice(-10);
    atividade(s, "Enviou " + id, d.nome + (d.modo === "mover" ? " · movido" : " · copiado"));
    return { aviso: id + " na caixa de entrada" };
  });
  Proto.acao("dc_dup_ligar", function (s) { var d = s.dc_duplicata; s.dc_duplicata = null; if (!d) return {}; atividade(s, "Ligou o envio a " + d.existente, d.nome + " · nada duplicado"); return { aviso: "Nada duplicado: o envio aponta para " + d.existente }; });
  Proto.acao("dc_dup_manter", function (s) { var d = s.dc_duplicata; s.dc_duplicata = null; if (!d) return {}; return Proto.acoes.dc_guardar(s, { nome: d.nome, modo: d.modo }); });
  Proto.acao("dc_dup_cancelar", function (s) { s.dc_duplicata = null; return { aviso: "Envio cancelado" }; });
  Proto.acao("dc_processar", function (s) {
    if (!pendentes(s).length) return { aviso: "A caixa de entrada está vazia", tipo: "erro" };
    s.dc_job = { etapas: [{ t: "Arquivar os originais", s: "ok", det: pendentes(s).length + " na caixa" }, { t: "Classificar e extrair o texto", s: "ok" },
      { t: "O agente escreve os resumos e extrai os fatos", s: "rodando", det: "pelo MCP, com as ferramentas dele" }] };
    atividade(s, "Pediu ao agente para processar a caixa", pendentes(s).length + " originais");
    return { aviso: "O agente começou; você pode sair desta tela" };
  });
  Proto.acao("dc_job_avancar", function (s) {
    var j = s.dc_job; if (!j) return {};
    j.etapas = j.etapas.filter(function (x) { return x.s !== "rodando"; });
    var feitos = [], falhas = [];
    pendentes(s).slice().forEach(function (d) {
      if (d.original == null) { falhas.push(d); return; }
      s.dc_pendentes = pendentes(s).filter(function (x) { return x.id !== d.id; });
      (s.documentos = s.documentos || []).unshift({ id: d.id, tipo: d.tipo, titulo: d.titulo, data: d.data, pessoas: d.pessoas, projetos: d.projetos, novo: true, origem: d.origem, original: d.original, resumo: d.resumo_previsto || "O agente leu o original e não encontrou fatos novos." });
      feitos.push(d.id);
    });
    // Um envio já lido pelo agente não está mais na caixa: o "Desfazer" do envio deixa de valer.
    s.dc_desfazer = (s.dc_desfazer || []).filter(function (u) { return !(u.tipo === "enviado" && feitos.indexOf(u.id) >= 0); });
    if (feitos.length) j.etapas.push({ t: "Resumos escritos", s: "ok", det: feitos.join(", ") + " · agora no leitor" });
    falhas.forEach(function (d) { j.etapas.push({ t: d.id + ": a transcrição não veio", s: "erro", det: "O agente não conseguiu transcrever " + d.titulo + ". Tente de novo ou descarte com motivo.", id: d.id }); });
    atividade(s, "Auto-sync processou a caixa", feitos.length + " resumos" + (falhas.length ? " · " + falhas.length + " com erro" : ""));
    return { aviso: feitos.length + " original(is) processado(s)" + (falhas.length ? ", " + falhas.length + " com erro" : ""), tipo: falhas.length && !feitos.length ? "erro" : null };
  });
  Proto.acao("dc_job_fechar", function (s) { s.dc_job = null; return {}; });
  Proto.acao("dc_descartar", function (s, d) {
    if (!d.motivo) return { aviso: "Diga por que descartar: o motivo fica registrado.", tipo: "erro" };
    var i = pendentes(s).findIndex(function (x) { return x.id === d.id; }); if (i < 0) return { aviso: "Só originais na caixa de entrada podem ser descartados", tipo: "erro" };
    var item = s.dc_pendentes.splice(i, 1)[0];
    s.dc_desfazer = (s.dc_desfazer || []).concat([{ tipo: "descartado", id: item.id, item: item, indice: i, texto: item.id + " descartado (" + d.motivo + ")" }]).slice(-10);
    if (s.dc_job) s.dc_job.etapas = s.dc_job.etapas.filter(function (x) { return x.id !== item.id; });
    atividade(s, "Descartou " + item.id, d.motivo);
    return { aviso: item.id + " descartado", ir: "#/documentos" };
  });
  Proto.acao("dc_desfazer", function (s) {
    var u = (s.dc_desfazer || []).pop(); if (!u) return { aviso: "Nada para desfazer", tipo: "erro" };
    if (u.tipo === "enviado") s.dc_pendentes = pendentes(s).filter(function (x) { return x.id !== u.id; });
    if (u.tipo === "descartado") s.dc_pendentes.splice(Math.min(u.indice, pendentes(s).length), 0, u.item);
    if (u.tipo === "pessoa") { var p = pessoa(s, u.id); if (p) Object.assign(p, u.antes.p); s.dc_aliases = s.dc_aliases || {}; s.dc_aliases[u.id] = u.antes.aliases; }
    if (u.tipo === "pessoa_nova") s.contatos = (s.contatos || []).filter(function (x) { return x.id !== u.id; });
    atividade(s, "Desfez: " + u.texto, "voltou ao estado anterior");
    return { aviso: "Desfeito: " + u.texto, ir: u.tipo === "pessoa_nova" ? "#/pessoas" : null };
  });
  Proto.acao("dc_ok", function (s) { s.dc_desfazer = []; return {}; });
  Proto.acao("dc_mostrar", function (s, d) { return { aviso: "A pasta do sistema abriu com " + d.id + " selecionado. O Brain só revela o arquivo; nunca o abre nem o executa." }; });
  Proto.acao("dc_baixar", function (s, d) { return { aviso: "Baixando uma cópia de " + d.id + "; o original fica intacto." }; });
  Proto.acao("dc_visto", function (s, d) { var x = docs(s).find(function (k) { return k.id === d.id; }); if (x) x.novo = false; return { aviso: d.id + " marcado como visto" }; });
  Proto.acao("dc_todos_vistos", function (s) { var n = 0; docs(s).forEach(function (x) { if (x.novo) { x.novo = false; n++; } }); return { aviso: n + " marcados como vistos" }; });

  function apelidosDe(txt) { return String(txt || "").split(",").map(function (a) { return a.trim(); }).filter(Boolean); }
  function conflitoApelido(s, lista, id) {
    var msg = null;
    lista.forEach(function (a) {
      if (msg) return;
      var dv = duvidasAbertas(s).find(function (x) { return norm(x.alias) === norm(a); });
      if (dv) { msg = "“" + a + "” é uma identidade em dúvida (" + dv.pergunta + "): responda a pergunta em vez de chutar."; return; }
      (s.contatos || []).forEach(function (p) { if (!msg && p.id !== id && (norm(p.nome) === norm(a) || aliases(s, p.id).some(function (x) { return norm(x) === norm(a); }))) msg = "“" + a + "” já é de " + p.nome + "."; });
    });
    return msg;
  }
  Proto.acao("dc_nova_pessoa", function (s, d) {
    var nome = (d.nome || "").trim(); if (!nome) return { aviso: "Dê um nome à pessoa", tipo: "erro" };
    var igual = (s.contatos || []).find(function (p) { return norm(p.nome) === norm(nome) || aliases(s, p.id).some(function (a) { return norm(a) === norm(nome); }); });
    if (igual) return { aviso: "Já existe: " + igual.nome + ". Abra o dossiê ou use outro nome.", tipo: "erro" };
    var al = apelidosDe(d.aliases), conf = conflitoApelido(s, al, null); if (conf) return { aviso: conf, tipo: "erro" };
    var base = norm(nome).replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "pessoa", id = base, n = 2;
    while (pessoa(s, id)) id = base + "-" + n++;
    (s.contatos = s.contatos || []).push({ id: id, nome: nome, papel: (d.papel || "").trim() || "papel não informado", relacao: d.relacao || "outra", ultimo: null });
    s.dc_aliases = s.dc_aliases || {}; s.dc_aliases[id] = al;
    s.dc_desfazer = (s.dc_desfazer || []).concat([{ tipo: "pessoa_nova", id: id, texto: "Pessoa criada: " + nome }]).slice(-10);
    atividade(s, "Criou a pessoa " + nome, d.papel || "");
    return { aviso: "Pessoa criada: " + nome, ir: "#/pessoa/" + id };
  });
  Proto.acao("dc_editar_pessoa", function (s, d) {
    var p = pessoa(s, d.id); if (!p) return { aviso: "Pessoa não encontrada", tipo: "erro" };
    var al = apelidosDe(d.aliases), conf = conflitoApelido(s, al, p.id); if (conf) return { aviso: conf, tipo: "erro" };
    var mud = [];
    if ((d.papel || "").trim() && d.papel.trim() !== p.papel) mud.push("papel");
    if ((d.relacao || "").trim() && d.relacao.trim() !== p.relacao) mud.push("relação");
    if (al.join("|") !== aliases(s, p.id).join("|")) mud.push("apelidos");
    if (!mud.length) return { aviso: "Nada mudou", ir: "#/pessoa/" + p.id };
    s.dc_desfazer = (s.dc_desfazer || []).concat([{ tipo: "pessoa", id: p.id, antes: { p: { papel: p.papel, relacao: p.relacao }, aliases: aliases(s, p.id).slice() }, texto: p.nome + ": " + mud.join(", ") + " alterado" + (mud.length > 1 ? "s" : "") }]).slice(-10);
    p.papel = d.papel.trim() || p.papel; p.relacao = (d.relacao || "").trim() || p.relacao; s.dc_aliases = s.dc_aliases || {}; s.dc_aliases[p.id] = al;
    atividade(s, "Editou " + p.nome, mud.join(", "));
    return { aviso: "Salvo: " + mud.join(", "), ir: "#/pessoa/" + p.id };
  });
  Proto.acao("dc_relatorio", function (s, d) {
    if (!B.ligada("reports")) return { aviso: "A extensão Relatórios está desligada", tipo: "erro" };
    var p = pessoa(s, d.id); if (!p) return {};
    s.dc_relatorio = s.dc_relatorio || {};
    s.dc_relatorio[p.id] = { etapas: ["Juntar registros e memória", "Escrever relatorio-" + p.id + ".md e .html"] };
    atividade(s, "Gerou o relatório de " + p.nome, "em Relatórios");
    return { aviso: "Relatório de " + p.nome + " pronto em Relatórios" };
  });

  // ---------- telas ----------
  Proto.tela("documentos", {
    titulo: "Documentos",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Soltar, caixa e tabela", porque: "Na ordem em que o trabalho chega: a zona de soltar no topo, a caixa de entrada do que espera o agente e a tabela de todos os originais.", render: function (c) {
        var s = c.estado;
        return paginaDocs(c, caixa(s) + '<h2 class="text-lg font-semibold mb-2">Todos os originais</h2>' + filtroTipos(c) + tabelaOriginais(c));
      } },
      b: { nome: "Abas: Caixa de entrada · Todos", porque: "Abre na caixa de entrada, onde está o que é novo; todos os originais ficam na outra aba, com filtro por tipo.", render: function (c) {
        var s = c.estado, aba = c.query.aba === "todos" ? "todos" : "caixa", novos = docs(s).filter(function (d) { return d.novo; });
        var tabs = '<div role="tablist" class="tabs tabs-border mb-4"><a role="tab" class="tab gap-2' + (aba === "caixa" ? " tab-active" : "") + '" aria-selected="' + (aba === "caixa") + '" data-ir="' + e(rota(c, "documentos", { aba: "", tipo: "" })) + '">Caixa de entrada <span class="badge badge-sm badge-ghost">' + pendentes(s).length + "</span></a>" +
          '<a role="tab" class="tab gap-2' + (aba === "todos" ? " tab-active" : "") + '" aria-selected="' + (aba === "todos") + '" data-ir="' + e(rota(c, "documentos", { aba: "todos" })) + '">Todos os originais <span class="badge badge-sm badge-ghost">' + docs(s).length + "</span></a></div>";
        var corpo = aba === "caixa" ? zonaSoltar(true) + avisoDuplicata(s) + jobHtml(s) + caixa(s, { primaria: true }) +
          (novos.length ? '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-lg font-semibold">Novos, ainda não vistos</h2><ul>' + novos.map(liDoc).join("") + "</ul></div></section>" : "") :
          avisoDuplicata(s) + jobHtml(s) + filtroTipos(c) + tabelaOriginais(c);
        return paginaDocs(c, tabs + corpo, { semZona: true });
      } },
      c: { nome: "Agrupado por tipo", porque: "Reuniões, documentos, conectores e áudios em seções próprias, com o que espera o agente marcado dentro de cada uma; enviar fica num botão do topo.", render: function (c) {
        var s = c.estado, enviar = c.query.enviar === "1";
        var grupos = TIPOS.map(function (t) { return { t: t, l: todos(s).filter(function (d) { return d.tipo === t; }) }; }).filter(function (g) { return g.l.length; });
        var corpo = '<div class="flex flex-wrap items-center gap-2 mb-4"><a class="btn btn-sm ' + (enviar ? "btn-active" : "btn-primary") + '" data-ir="' + e(rota(c, "documentos", { enviar: enviar ? "" : "1" })) + '">' + (enviar ? "Fechar o envio" : "Enviar arquivos") + "</a>" +
          (pendentes(s).length ? '<button class="btn btn-sm" data-acao="dc_processar">Pedir ao agente agora (' + pendentes(s).length + ")</button>" : "") + "</div>" + (enviar ? zonaSoltar() : "") + avisoDuplicata(s) + jobHtml(s) +
          '<div class="grid md:grid-cols-2 gap-4 items-start">' + grupos.map(function (g) {
            return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-xs uppercase tracking-wider text-muted">' + e(g.t) + " · " + g.l.length + "</h2><ul>" + g.l.map(function (d) {
              var pend = pendente(s, d);
              return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(d.id) + '<a class="flex-1 min-w-40 link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + "</a>" + (pend ? '<span class="badge badge-sm badge-soft badge-warning">esperando o agente</span>' : seloNovo(d)) + '<span class="text-xs text-muted">' + e(B.curta(d.data)) + "</span></li>";
            }).join("") + "</ul></div></section>";
          }).join("") + "</div>";
        return paginaDocs(c, corpo, { semZona: true });
      } },
      d: { nome: "Linha do tempo por dia", porque: "Tudo o que chegou, na ordem em que chegou: hoje, ontem, esta semana. A situação de cada original (esperando, novo, lido) aparece na própria linha.", render: function (c) {
        var s = c.estado, l = todos(s).slice().sort(function (a, b) { return b.data - a.data; }), grupos = [];
        l.forEach(function (d) { var g = grupoDia(d.data), x = grupos.find(function (k) { return k.g === g; }); if (!x) grupos.push(x = { g: g, l: [] }); x.l.push(d); });
        var corpo = '<div class="flex justify-end mb-2">' + (pendentes(s).length ? '<button class="btn btn-sm" data-acao="dc_processar">Pedir ao agente agora</button>' : "") + "</div>" + grupos.map(function (g) {
          return '<section class="mb-4"><h2 class="text-xs uppercase tracking-wider text-muted mb-1">' + e(g.g) + '</h2><ul class="timeline timeline-vertical timeline-compact">' + g.l.map(function (d, i) {
            var pend = pendente(s, d);
            return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-middle ' + (pend ? "text-warning" : "text-muted") + '">●</div><div class="timeline-end timeline-box w-full flex flex-wrap items-center gap-2">' + chipTipo(d.tipo) + B.chip(d.id) +
              '<a class="flex-1 min-w-40 link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + "</a>" + (pend ? '<span class="text-xs text-warning">' + e(d.estado || "esperando o agente") + "</span>" : seloNovo(d) + '<span class="text-xs text-muted">' + fatos(s, d.id).length + " fatos</span>") +
              '<span class="text-xs text-muted">' + e(B.data(d.data)) + "</span>" + acoesDoc(d) + "</div>" + (i < g.l.length - 1 ? "<hr>" : "") + "</li>";
          }).join("") + "</ul></section>";
        }).join("");
        return paginaDocs(c, corpo, { zonaCompacta: true, largura: "max-w-4xl" });
      } },
      e: { nome: "Cartões com o que saiu de cada um", porque: "Cada original é um cartão que já diz quem estava, de que projeto é e quantos fatos rendeu; a caixa de entrada fica numa faixa no topo.", render: function (c) {
        var s = c.estado;
        var faixa = pendentes(s).length ? '<section class="mb-4"><div class="flex items-center mb-2"><h2 class="text-lg font-semibold flex-1">Esperando o agente · ' + pendentes(s).length + '</h2><button class="btn btn-sm" data-acao="dc_processar">Pedir ao agente agora</button></div><div class="flex gap-3 overflow-x-auto pb-2">' + pendentes(s).map(function (d) {
          return '<a class="card card-sm bg-base-100 border border-warning/50 w-64 shrink-0 cursor-pointer" data-ir="#/leitor/' + e(d.id) + '"><div class="card-body gap-1"><div class="flex gap-1">' + chipTipo(d.tipo) + '<span class="badge badge-sm badge-ghost font-mono">' + e(d.id) + '</span></div><p class="font-medium truncate">' + e(d.titulo) + '</p><p class="text-xs text-muted">' + e(d.estado || "") + "</p></div></a>";
        }).join("") + "</div></section>" : '<p class="text-sm text-success mb-4">✓ Caixa vazia: tudo o que chegou já foi lido pelo agente.</p>';
        var cards = '<div class="grid sm:grid-cols-2 xl:grid-cols-3 gap-3">' + originaisFiltrados(c).map(function (d) {
          var f = fatos(s, d.id);
          return '<article class="card bg-base-100 border border-base-300"><div class="card-body gap-2 p-4"><div class="flex flex-wrap items-center gap-1">' + chipTipo(d.tipo) + B.chip(d.id) + seloNovo(d) + '<span class="flex-1"></span><span class="text-xs text-muted">' + e(B.data(d.data)) + "</span></div>" +
            '<a class="font-semibold link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + "</a>" + '<p class="text-sm text-muted line-clamp-2">' + e(d.resumo || "") + "</p>" +
            '<div class="flex items-center gap-1">' + (d.pessoas || []).map(function (id) { return '<span title="' + e(B.pessoa(id)) + '">' + avatar(B.pessoa(id), "w-6") + "</span>"; }).join("") + '<span class="flex-1"></span>' + (d.projetos || []).map(B.chip).join(" ") + "</div>" +
            '<div class="flex items-center gap-2 border-t border-line-soft pt-2"><span class="text-xs flex-1">' + f.length + " fato" + (f.length === 1 ? "" : "s") + " extraído" + (f.length === 1 ? "" : "s") + "</span>" + acoesDoc(d) + "</div></div></article>";
        }).join("") + "</div>";
        return paginaDocs(c, faixa + filtroTipos(c) + (originaisFiltrados(c).length ? cards : '<p class="text-sm text-muted">Nenhum original deste tipo.</p>'), { zonaCompacta: true, largura: "max-w-7xl" });
      } }
    }
  });

  Proto.tela("leitor", {
    titulo: "Leitor",
    rota_exemplo: "leitor/SRC-0031",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Abas com coluna de ligações", porque: "Original e Resumo em abas à esquerda, com os fatos logo abaixo do texto; pessoas, projetos e memória ficam numa coluna à direita.", render: function (c) {
        return paginaLeitor(c, function (s, d, pend, aba) {
          return cabLeitor(c, s, d, pend) + '<div class="grid lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4 items-start"><section class="card bg-base-100 border border-base-300"><div class="card-body gap-4">' + abas(c, d, aba) + leitura(s, d, aba) + caixaFatos(s, d) + "</div></section>" +
            '<div class="flex flex-col gap-4">' + ligacoes(s, d) + memoria(s, d) + "</div></div>";
        });
      } },
      b: { nome: "Leitura larga, fatos no rodapé", porque: "Uma coluna estreita só para ler, como um artigo; quem estava e de que projeto é vira uma linha no topo, e os fatos vêm no fim como notas.", render: function (c) {
        return paginaLeitor(c, function (s, d, pend, aba) {
          var topo = '<div class="flex flex-wrap gap-1 items-center mb-4 text-sm">' + pessoasLinks(s, d.pessoas) + " " + (d.projetos || []).map(B.chip).join(" ") + (B.ligada("hindsight") ? '<span class="text-xs text-muted ml-2">' + (pend ? "fora da memória ainda" : "na memória") + "</span>" : "") + "</div>";
          return cabLeitor(c, s, d, pend) + '<article class="max-w-prose mx-auto">' + topo + abas(c, d, aba) + '<div class="py-4 text-base">' + leitura(s, d, aba) + "</div>" +
            '<footer class="border-t border-base-300 pt-4">' + caixaFatos(s, d, "Notas: o que saiu deste original") + "</footer></article>";
        });
      } },
      c: { nome: "O que saiu daqui, primeiro", porque: "Você abre o leitor para conferir de onde veio um fato: a lista de fatos fica à esquerda e o texto à direita, para bater um com o outro.", render: function (c) {
        return paginaLeitor(c, function (s, d, pend, aba) {
          var l = fatos(s, d.id), grupos = ["decisão", "tarefa", "pergunta"].map(function (k) { return { k: k, l: l.filter(function (f) { return f.tipo === k; }) }; }).filter(function (g) { return g.l.length; });
          var esquerda = '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><h2 class="text-lg font-semibold">O que saiu daqui</h2>' +
            (grupos.length ? grupos.map(function (g) { return '<div><p class="text-xs uppercase tracking-wider text-muted">' + e(g.k === "decisão" ? "Decisões" : g.k === "tarefa" ? "Tarefas" : "Perguntas") + '</p><ul>' + g.l.map(linhaFato).join("") + "</ul></div>"; }).join("") + '<p class="text-xs text-muted">Cada um aponta para ' + e(d.id) + ".</p>" :
              '<p class="text-sm text-muted">' + (d.resumo == null ? "Nada extraído ainda: o agente ainda não leu este original." : "Nenhum fato saiu deste original.") + "</p>") + "</div></section>" + ligacoes(s, d) + memoria(s, d);
          return cabLeitor(c, s, d, pend) + '<div class="grid lg:grid-cols-[minmax(0,1fr)_minmax(0,1.5fr)] gap-4 items-start"><div class="flex flex-col gap-4">' + esquerda + "</div>" +
            '<section class="card bg-base-100 border border-base-300 lg:sticky lg:top-4"><div class="card-body gap-4">' + abas(c, d, aba) + leitura(s, d, aba) + "</div></section></div>";
        });
      } },
      d: { nome: "Abas na lateral", porque: "Original, Resumo, Fatos e Ligações como um índice vertical à esquerda; a área de leitura ocupa o resto e mostra uma coisa por vez.", render: function (c) {
        return paginaLeitor(c, function (s, d, pend, aba0) {
          var aba = ["original", "resumo", "fatos", "ligacoes"].indexOf(c.query.aba) >= 0 ? c.query.aba : aba0, n = fatos(s, d.id).length;
          var menu = '<ul class="menu bg-base-100 border border-base-300 rounded-box w-full" role="tablist">' + [["original", "Original"], ["resumo", "Resumo"], ["fatos", "Fatos · " + n], ["ligacoes", "Ligações"]].map(function (a) {
            return '<li><a role="tab" aria-selected="' + (a[0] === aba) + '" class="' + (a[0] === aba ? "menu-active" : "") + '" data-ir="' + e(rota(c, "leitor/" + d.id, { aba: a[0] })) + '">' + e(a[1]) + "</a></li>";
          }).join("") + "</ul>";
          var corpo = aba === "fatos" ? caixaFatos(s, d) : aba === "ligacoes" ? ligacoes(s, d) + '<div class="mt-4">' + memoria(s, d) + "</div>" : leitura(s, d, aba);
          return cabLeitor(c, s, d, pend) + '<div class="grid md:grid-cols-[12rem_minmax(0,1fr)] gap-4 items-start"><div class="md:sticky md:top-4">' + menu + "</div>" +
            '<section class="card bg-base-100 border border-base-300"><div class="card-body">' + corpo + "</div></section></div>";
        });
      } }
    }
  });

  Proto.tela("pessoas", {
    titulo: "Pessoas",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela", porque: "Papel, relação, última interação e o que se deve de cada lado em colunas: dá para comparar todo mundo numa olhada.", render: function (c) {
        var s = c.estado, v = linhaVoce(s);
        var linhas = '<tr><td><span class="font-semibold">' + e(v.nome) + "</span></td><td>" + e(v.papel) + "</td><td>" + e(v.relacao) + '</td><td class="text-muted">—</td><td class="text-muted">—</td><td class="text-muted">—</td><td></td></tr>' +
          (s.contatos || []).map(function (p) {
            return '<tr class="hover:bg-base-200"><td><a class="font-semibold link link-hover cursor-pointer" data-ir="#/pessoa/' + e(p.id) + '">' + e(p.nome) + "</a></td><td>" + e(p.papel) + "</td><td>" + e(p.relacao) + '</td><td class="text-sm">' + e(ultima(p)) + "</td><td>" + contagem(euDevo(s, p).length) + "</td><td>" + contagem(meDeve(s, p.id).length, "badge-soft badge-info") + '</td><td class="text-xs text-muted">' + e(aliases(s, p.id).join(", ")) + "</td></tr>";
          }).join("");
        return paginaPessoas(c, '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Pessoa</th><th>Papel</th><th>Relação</th><th>Última interação</th><th>Eu devo</th><th>Me devem</th><th>Apelidos</th></tr></thead><tbody>' + linhas + "</tbody></table></div>", { dialogo: true });
      } },
      b: { nome: "Cartões com iniciais", porque: "Um cartão por pessoa com o que está pendente com ela em destaque; bom no celular e para achar alguém pelo rosto do nome.", render: function (c) {
        var s = c.estado;
        return paginaPessoas(c, '<div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-3">' + (s.contatos || []).map(function (p) {
          var md = meDeve(s, p.id).length, ed = euDevo(s, p).length;
          return '<a class="card bg-base-100 border border-base-300 cursor-pointer hover:bg-base-200" data-ir="#/pessoa/' + e(p.id) + '"><div class="card-body gap-2 p-4"><div class="flex items-center gap-3">' + avatar(p.nome, "w-10") + '<div class="min-w-0"><p class="font-semibold">' + e(p.nome) + '</p><p class="text-xs text-muted truncate">' + e(p.papel) + "</p></div></div>" +
            '<div class="flex flex-wrap gap-1 text-xs"><span class="badge badge-sm badge-ghost">' + e(p.relacao) + "</span>" + (md ? '<span class="badge badge-sm badge-soft badge-info">me deve ' + md + "</span>" : "") + (ed ? '<span class="badge badge-sm badge-soft badge-warning">eu devo ' + ed + "</span>" : "") + "</div>" +
            '<p class="text-xs text-muted">última interação ' + e(ultima(p)) + "</p></div></a>";
        }).join("") + "</div>", { largura: "max-w-5xl" });
      } },
      c: { nome: "Agrupado por relação", porque: "Sócios, pares e fornecedores separados, porque a conversa com cada grupo é diferente; quem te deve algo aparece primeiro em cada grupo.", render: function (c) {
        var s = c.estado, grupos = {};
        (s.contatos || []).forEach(function (p) { var g = /fornecedor/.test(p.relacao) ? "Fornecedores" : /sóci/.test(p.relacao) ? "Sócios" : p.relacao === "par" || p.relacao === "equipe" ? "Equipe" : "Outros"; (grupos[g] = grupos[g] || []).push(p); });
        var ordem = ["Sócios", "Equipe", "Fornecedores", "Outros"].filter(function (g) { return grupos[g]; });
        return paginaPessoas(c, ordem.map(function (g) {
          var l = grupos[g].slice().sort(function (a, b) { return meDeve(s, b.id).length - meDeve(s, a.id).length; });
          return '<section class="mb-4"><h2 class="text-xs uppercase tracking-wider text-muted mb-1">' + e(g) + " · " + l.length + '</h2><ul class="bg-base-100 border border-base-300 rounded-box px-3">' + l.map(function (p) {
            var md = meDeve(s, p.id);
            return '<li class="flex flex-wrap items-center gap-3 py-2 border-t border-line-soft first:border-t-0">' + avatar(p.nome) + '<a class="font-semibold link link-hover cursor-pointer" data-ir="#/pessoa/' + e(p.id) + '">' + e(p.nome) + '</a><span class="text-sm text-muted flex-1 min-w-32">' + e(p.papel) + "</span>" +
              md.map(function (t) { return B.chip(t.id); }).join(" ") + '<span class="text-xs text-muted">' + e(ultima(p)) + "</span></li>";
          }).join("") + "</ul></section>";
        }).join(""), { largura: "max-w-4xl" });
      } },
      d: { nome: "Lista com prévia ao lado", porque: "Você abre Pessoas antes de uma conversa: escolhe o nome à esquerda e o resumo de onde vocês estão aparece ao lado, sem sair da lista.", render: function (c) {
        var s = c.estado, l = s.contatos || [], sel = pessoa(s, c.query.p) || l[0];
        var lista = '<ul class="menu bg-base-100 border border-base-300 rounded-box w-full">' + l.map(function (p) {
          var md = meDeve(s, p.id).length;
          return '<li><a class="' + (sel && p.id === sel.id ? "menu-active" : "") + '" data-ir="' + e(rota(c, "pessoas", { p: p.id })) + '">' + avatar(p.nome) + '<span class="flex-1 min-w-0"><span class="block">' + e(p.nome) + '</span><span class="text-xs text-muted block truncate">' + e(p.papel) + "</span></span>" + (md ? '<span class="badge badge-sm badge-soft badge-info">' + md + "</span>" : "") + "</a></li>";
        }).join("") + "</ul>";
        var previa = sel ? '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><div class="flex items-center gap-3">' + avatar(sel.nome, "w-12") + '<div class="flex-1 min-w-0"><h2 class="text-lg font-semibold">' + e(sel.nome) + '</h2><p class="text-sm text-muted">' + e(sel.papel + " · " + sel.relacao + " · última interação " + ultima(sel)) + "</p></div>" +
          '<a class="btn btn-sm" data-ir="#/pessoa/' + e(sel.id) + '">Abrir dossiê</a></div>' + "<p>" + e(ondeEstamos(s, sel)) + "</p>" + blocoApelidos(s, sel) +
          (meDeve(s, sel.id).length ? '<div><p class="text-xs uppercase tracking-wider text-muted">Me deve</p><ul>' + meDeve(s, sel.id).map(liTarefa).join("") + "</ul></div>" : "") +
          (decisoesCom(s, sel.id).length ? '<div><p class="text-xs uppercase tracking-wider text-muted">Decisões juntos</p><ul>' + decisoesCom(s, sel.id).slice(0, 3).map(liDecisao).join("") + "</ul></div>" : "") + "</div></section>" : "";
        return paginaPessoas(c, '<div class="grid md:grid-cols-[17rem_minmax(0,1fr)] gap-4 items-start"><div>' + lista + '<p class="text-xs text-muted mt-2 px-2">Você (demo) · ' + e(linhaVoce(s).papel) + " · dono do Brain</p></div>" + previa + "</div>");
      } }
    }
  });

  Proto.tela("pessoa", {
    titulo: "Pessoa",
    rota_exemplo: "pessoa/marina-demo",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Duas colunas: pendências e dossiê", porque: "À esquerda o que está pendente entre vocês e as decisões; à direita o dossiê, a memória e o relatório para preparar a conversa.", render: function (c) {
        return paginaPessoa(c, function (s, p) {
          return cabPessoa(c, s, p) + barraDesfazer(s) + '<div class="grid lg:grid-cols-2 gap-4 items-start"><div class="flex flex-col gap-4">' + blocoMeDeve(s, p) + blocoEuDevo(s, p) + blocoDecisoes(s, p) + blocoDocs(s, p) + "</div>" +
            '<div class="flex flex-col gap-4">' + blocoDossie(s, p).replace("</h2>", "</h2>" + blocoApelidos(s, p)) + blocoProjetos(s, p) + blocoMemoria(s, p) + blocoRelatorio(s, p) + "</div></div>";
        });
      } },
      b: { nome: "Onde estamos, depois a história", porque: "Antes de uma conversa você lê um parágrafo e já sabe o que cobrar e o que deve; embaixo, a história com a pessoa por data.", render: function (c) {
        return paginaPessoa(c, function (s, p) {
          var ev = [];
          meDeve(s, p.id).forEach(function (t) { ev.push({ dia: t.prazo == null ? 0 : t.prazo, html: '<span class="badge badge-sm badge-soft badge-info">me deve</span> ' + B.chip(t.id) + " " + e(t.titulo) }); });
          euDevo(s, p).forEach(function (t) { ev.push({ dia: t.prazo == null ? 0 : t.prazo, html: '<span class="badge badge-sm badge-soft badge-warning">eu devo</span> ' + B.chip(t.id) + " " + e(t.titulo) }); });
          decisoesCom(s, p.id).forEach(function (d) { ev.push({ dia: d.data, html: '<span class="badge badge-sm badge-ghost">decisão</span> ' + B.chip(d.id) + " " + e(d.titulo) }); });
          docsCom(s, p.id).forEach(function (d) { ev.push({ dia: d.data, html: chipTipo(d.tipo) + " " + B.chip(d.id) + ' <a class="link link-hover cursor-pointer" data-ir="#/leitor/' + e(d.id) + '">' + e(d.titulo) + "</a>" }); });
          ev.sort(function (a, b) { return b.dia - a.dia; });
          var linha = ev.length ? '<ul class="timeline timeline-vertical timeline-compact">' + ev.map(function (x, i) {
            return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-start text-xs text-muted w-20 text-right">' + e(B.data(x.dia)) + '</div><div class="timeline-middle text-muted">●</div><div class="timeline-end py-2 text-sm flex flex-wrap items-center gap-1">' + x.html + "</div>" + (i < ev.length - 1 ? "<hr>" : "") + "</li>";
          }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada registrado com esta pessoa ainda.</p>';
          return cabPessoa(c, s, p) + barraDesfazer(s) + '<section class="card bg-base-100 border border-primary/40 mb-4"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Onde estamos</h2><p class="text-base">' + e(ondeEstamos(s, p)) + "</p>" + blocoApelidos(s, p) + "</div></section>" +
            '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start"><section class="card bg-base-100 border border-base-300"><div class="card-body"><h2 class="text-xs uppercase tracking-wider text-muted">História com ' + e(p.nome) + "</h2>" + linha + "</div></section>" +
            '<div class="flex flex-col gap-4">' + blocoProjetos(s, p) + blocoMemoria(s, p) + blocoRelatorio(s, p) + "</div></div>";
        });
      } },
      c: { nome: "Abas: Pendências · Decisões · Documentos · Memória", porque: "Cada assunto na sua aba, com o número no título; a página abre nas pendências, que é o que se cobra numa conversa.", render: function (c) {
        return paginaPessoa(c, function (s, p) {
          var aba = c.query.aba || "pendencias", nPend = meDeve(s, p.id).length + euDevo(s, p).length;
          var lista = [["pendencias", "Pendências", nPend], ["decisoes", "Decisões", decisoesCom(s, p.id).length], ["documentos", "Documentos", docsCom(s, p.id).length]].concat(B.ligada("hindsight") ? [["memoria", "Memória", ((s.dc_memoria || {})[p.id] || []).length]] : []);
          var tabs = '<div role="tablist" class="tabs tabs-border mb-4">' + lista.map(function (a) { return '<a role="tab" class="tab gap-2' + (a[0] === aba ? " tab-active" : "") + '" aria-selected="' + (a[0] === aba) + '" data-ir="' + e(rota(c, "pessoa/" + p.id, { aba: a[0], editar: "" })) + '">' + e(a[1]) + ' <span class="badge badge-sm badge-ghost">' + a[2] + "</span></a>"; }).join("") + "</div>";
          var corpo = aba === "decisoes" ? blocoDecisoes(s, p) : aba === "documentos" ? blocoDocs(s, p) : aba === "memoria" ? blocoMemoria(s, p) : '<div class="grid md:grid-cols-2 gap-4 items-start">' + blocoMeDeve(s, p) + blocoEuDevo(s, p) + "</div>";
          return cabPessoa(c, s, p) + barraDesfazer(s) + '<p class="mb-4 text-sm">' + e(ondeEstamos(s, p)) + "</p>" + tabs + corpo + (blocoRelatorio(s, p) ? '<div class="mt-4 max-w-md">' + blocoRelatorio(s, p) + "</div>" : "");
        }, "max-w-5xl");
      } },
      d: { nome: "Ficha fixa e o resto ao lado", porque: "A ficha da pessoa (papel, relação, apelidos, relatório) fica parada à esquerda enquanto você rola pendências, decisões e documentos à direita.", render: function (c) {
        return paginaPessoa(c, function (s, p) {
          var ficha = '<section class="card bg-base-100 border border-base-300 lg:sticky lg:top-4"><div class="card-body gap-3 items-start">' + avatar(p.nome, "w-14") + '<div><h1 class="text-xl font-bold">' + e(p.nome) + '</h1><p class="text-sm text-muted">' + e(p.papel) + "</p></div>" +
            '<dl class="text-sm grid grid-cols-[auto_1fr] gap-x-3 gap-y-1"><dt class="text-muted">Relação</dt><dd>' + e(p.relacao) + '</dd><dt class="text-muted">Última</dt><dd>' + e(ultima(p)) + "</dd></dl>" + blocoApelidos(s, p) +
            '<div class="flex flex-wrap gap-2">' + acoesPessoa(c, p) + (B.ligada("reports") ? '<button class="btn btn-sm" data-acao="dc_relatorio" data-id="' + e(p.id) + '">Relatório da pessoa</button>' : "") + "</div>" +
            ((s.dc_relatorio || {})[p.id] ? '<a class="link text-sm" data-ir="#/relatorios">Relatório pronto · abrir em Relatórios</a>' : "") + "</div></section>";
          return barraDesfazer(s) + editarInline(c, p) + '<div class="grid lg:grid-cols-[18rem_minmax(0,1fr)] gap-4 items-start mt-2"><div>' + ficha + "</div>" +
            '<div class="flex flex-col gap-4">' + blocoDossie(s, p) + '<div class="grid md:grid-cols-2 gap-4 items-start">' + blocoMeDeve(s, p) + blocoEuDevo(s, p) + "</div>" + blocoDecisoes(s, p) + blocoProjetos(s, p) + blocoDocs(s, p) + blocoMemoria(s, p) + "</div></div>";
        });
      } }
    }
  });
})();
