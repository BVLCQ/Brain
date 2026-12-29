// Configurações › Celular, e o que o celular vê (prefixo cel; N-14, resposta do dono de 2026-12-29: "Já na 3.0: Entra no
// plano agora; mostro o desenho das telas antes de construir"). ADR-0035 (proposta) · P8-16, P8-17, P8-18.
// Uma tela só, com CENAS (#/celular/<cena>), para uma escolha decidir o computador e o celular juntos: as duas pontas de
// uma autorização não se escolhem em separado. A barra "Cena" no topo é do protótipo, não do app (?limpo=1 a esconde).
// Regras: B-01 (o Brain só escuta neste computador), N-01 (quem entra é do Core), N-02 (o caminho é da extensão), L-07
// (nenhum comando na tela), E-01/E-02 (tecla = controle visível), E-21 (o menu do celular é a gaveta, já escolhida).
// O que o celular pode fazer aqui é o padrão sugerido da Q-144, que ainda é do dono.
(function () {
  "use strict";
  var e = Proto.esc, TELA = "celular", ENDERECO = "padaria-demo.exemplo.ts.net:8444", NOME_PC = "padaria-demo";
  var CODIGO = "K7PM 2QXD", NUMERO = "47";

  Object.assign(window.DADOS_INICIAIS, {
    cel_ligado: true,
    cel_aparelhos: [
      { id: "cel-1", nome: "Meu iPhone", tipo: "iPhone", desde: -12, visto: "hoje, 10:42", passe: 3, visto_d: "hoje, 10:42", acaba: "sai sozinho depois de 30 dias sem uso" },
      { id: "cel-2", nome: "Android da bancada", tipo: "Android", desde: -61, visto: "há 26 dias", passe: 1, visto_d: "há 5 dias", acaba: "sai sozinho em 4 dias, se não for usado" }],
    cel_historia: [["10:42", "Concluiu “Conferir a entrega de farinha”", "Meu iPhone"], ["10:40", "Criou “Ligar para o moinho”", "Meu iPhone"], ["ontem, 19:05", "Respondeu a uma pergunta do agente", "Meu iPhone"]],
    cel_feitas: []
  });
  window.LISTAS_ESVAZIAVEIS = (window.LISTAS_ESVAZIAVEIS || []).concat(["cel_aparelhos", "cel_historia"]);

  var CENAS = [
    ["desligada", "Desligado", "pc"], ["falta", "Falta o Tailscale", "pc"], ["deslogado", "Tailscale sem conta", "pc"], ["https", "Endereço seguro", "pc"],
    ["funnel", "Aberto para a internet", "pc"], ["pronto", "Pronto, sem celular", "pc"], ["parear", "Autorizar: o código", "pc"], ["confirmar", "Autorizar: o número", "pc"],
    ["vencido", "O código venceu", "pc"], ["aparelhos", "Aparelhos", "pc"], ["tirar", "Tirar o acesso", "pc"],
    ["tel-parear", "Entrar pela primeira vez", "tel"], ["tel-numero", "Conferir o número", "tel"], ["tel-inicio", "A primeira página", "tel"], ["tel-nao", "O que não pode daqui", "tel"],
    ["tel-fora", "Computador desligado", "tel"], ["tel-tirado", "Acesso retirado", "tel"], ["tel-iphone", "Ícone no iPhone", "tel"], ["tel-android", "Ícone no Android", "tel"]];

  // ---------- as falhas do caminho (da extensão), com as mesmas palavras nas quatro versões ----------
  var FALHAS = {
    falta: { curto: "O Tailscale não está neste computador", t: "Instale o Tailscale neste computador",
      p: "É o programa que liga o seu celular a este computador por um caminho só seu, sem passar pela internet aberta. Ele é de outra empresa, e a conta é sua.",
      dica: "Instale também no celular, com a mesma conta. O celular usa uma VPN por vez: a da empresa desliga esta. Confira nos preços deles se o plano grátis serve para trabalho.",
      acao: "Abrir a página do Tailscale", fora: true, feito: "deslogado", ver: "Já instalei" },
    deslogado: { curto: "O Tailscale está sem conta aberta", t: "Entre na sua conta do Tailscale",
      p: "O programa já está aqui, mas ninguém entrou nele. Abra o Tailscale e entre. No celular, use a mesma conta.",
      dica: "O Tailscale pede para entrar de novo de tempos em tempos. Quando faltar pouco, o Brain avisa em Saúde.",
      acao: "Abrir o Tailscale", feito: "https", ver: "Já entrei" },
    https: { curto: "Falta o endereço seguro", t: "Ligue o endereço seguro",
      p: "O celular só abre o Brain por um endereço com cadeado. Você liga isso uma vez, no site do Tailscale, em “HTTPS”.",
      dica: "", acao: "Abrir o site do Tailscale", fora: true, feito: "pronto", ver: "Já liguei" },
    funnel: { curto: "O endereço está aberto para a internet", t: "O Brain fechou a entrada dos celulares",
      p: "Alguém ligou o Funnel do Tailscale neste endereço, e ele abre o endereço para qualquer pessoa da internet. O Brain não funciona assim: nenhum celular entra até você desligar o Funnel.",
      dica: "Os seus celulares continuam autorizados e voltam a entrar sozinhos.", acao: "Ver como desligar o Funnel", fora: true, feito: "aparelhos", ver: "Já desliguei" }
  };
  var PODE = ["Ler todas as suas páginas", "Criar, mudar e concluir tarefas", "Responder às perguntas do agente"];
  var NAO_PODE = ["Enviar ou publicar qualquer coisa", "Mudar objetivos e projetos", "Mudar configurações, chaves e extensões"];

  // ---------- peças comuns ----------
  function lista(s, k) { return s[k] || []; }
  function link(c, cena) {
    var q = []; ["alt", "solo", "limpo", "modo"].forEach(function (k) { if (c.query[k]) q.push(k + "=" + encodeURIComponent(c.query[k])); });
    return "#/celular/" + cena + (q.length ? "?" + q.join("&") : "");
  }
  function tecla(k) { return k ? ' data-tecla="' + k + '" aria-keyshortcuts="' + k + '" title="tecla ' + k.toUpperCase() + '"' : ""; }
  // Um controle que leva a outra cena; um que age (acao); um que abre um site de fora (no protótipo, só avisa).
  function ir(c, texto, cena, classe, k) { return '<a class="btn ' + (classe || "") + '" role="button" href="' + e(link(c, cena)) + '" data-ir="' + e(link(c, cena)) + '"' + tecla(k) + ">" + e(texto) + "</a>"; }
  function age(c, texto, acao, cena, classe, k, id) { return '<button type="button" class="btn ' + (classe || "") + '" data-acao="' + acao + '"' + (id ? ' data-id="' + e(id) + '"' : "") + ' data-volta="' + e(link(c, cena)) + '"' + tecla(k) + ">" + e(texto) + "</button>"; }
  // No app a página anda sozinha quando o outro aparelho responde; aqui, este botão tracejado faz o papel dele.
  function demo(c, texto, cena, classe) { return c.query.limpo ? "" : ir(c, "Protótipo: " + texto, cena, "btn-dash " + (classe || "btn-sm")); }
  function sair(f, classe) { return '<button type="button" class="btn ' + (classe || "") + '" data-acao="cel_fora"' + tecla("o") + ">" + e(f.acao) + (f.fora ? " ↗" : "") + "</button>"; }
  function cartao(html, extra) { return '<section class="card bg-base-100 border border-base-300 ' + (extra || "") + '"><div class="card-body gap-3">' + html + "</div></section>"; }
  function h2(t) { return '<h2 class="text-lg font-semibold">' + e(t) + "</h2>"; }
  function p(t, cl) { return '<p class="' + (cl || "") + '">' + e(t) + "</p>"; }
  function peq(t) { return p(t, "text-sm text-muted"); }
  function endereco() { return '<span class="font-mono text-sm break-all">' + e(ENDERECO) + "</span>"; }
  function numero(cl) { return '<span class="font-mono font-bold text-2xl rounded-box border-2 border-primary px-6 py-3 inline-block ' + (cl || "") + '" aria-label="número ' + NUMERO + '">' + NUMERO + "</span>"; }

  // Um desenho de QR (não é um código de verdade). Fica sempre no tema claro: a câmera precisa do escuro sobre o claro.
  function qr(cl) {
    var n = 25, r = "", semente = 7;
    function canto(x, y) { return (x < 8 && y < 8) || (x > 16 && y < 8) || (x < 8 && y > 16); }
    for (var y = 0; y < n; y++) for (var x = 0; x < n; x++) { semente = (semente * 73 + 41 + x * y) % 997; if (!canto(x, y) && semente % 2) r += '<rect x="' + x + '" y="' + y + '" width="1.03" height="1.03"/>'; }
    [[0, 0], [18, 0], [0, 18]].forEach(function (o) { r += '<path fill-rule="evenodd" d="M' + o[0] + " " + o[1] + "h7v7h-7zm1 1v5h5v-5z" + '"/><rect x="' + (o[0] + 2) + '" y="' + (o[1] + 2) + '" width="3" height="3"/>'; });
    return '<div data-theme="brain" class="bg-base-100 text-base-content rounded-box border border-base-300 p-4 shrink-0 ' + (cl || "w-56") + '"><svg viewBox="0 0 25 25" class="w-full h-auto fill-current" role="img" aria-label="Código QR para o celular">' + r + "</svg></div>";
  }
  function avisoNome(c, k) {
    return '<div class="rounded-box border border-warning/50 bg-base-200 p-4 flex flex-col gap-2"><p class="font-semibold">O nome deste computador vira público, para sempre</p>' +
      p("Todo endereço com cadeado entra numa lista que qualquer pessoa pode ler. Vai só o nome, nada do que está no Brain.", "text-sm") +
      '<p class="text-sm">O nome que vai: <span class="font-mono font-semibold">' + NOME_PC + "</span>. Se ele diz demais, troque antes no Tailscale.</p>" +
      '<label class="label text-base-content whitespace-normal"><input type="checkbox" class="checkbox checkbox-sm" id="cel-nome"' + tecla(k) + "> Tudo bem, este nome pode ser público</label></div>";
  }
  function podeNao(col) {
    function ul(t, l, marca, cl) { return '<div class="flex-1 min-w-0"><p class="font-medium mb-1">' + e(t) + '</p><ul class="flex flex-col gap-1 text-sm">' + l.map(function (x) { return '<li class="flex gap-2"><span class="' + cl + '" aria-hidden="true">' + marca + "</span><span>" + e(x) + "</span></li>"; }).join("") + "</ul></div>"; }
    return '<div class="flex ' + (col ? "flex-col" : "flex-col sm:flex-row") + ' gap-4">' + ul("Do celular você pode", PODE, "✓", "text-success") + ul("Só neste computador", NAO_PODE, "–", "text-muted") + "</div>";
  }
  function historia(s) {
    var h = lista(s, "cel_historia");
    return h.length ? '<ul class="flex flex-col">' + h.slice(0, 4).map(function (x) { return '<li class="py-2 border-t border-line-soft first:border-0"><p class="text-sm">' + e(x[1]) + '</p><p class="text-xs text-muted">' + e(x[0] + " · você, pelo " + x[2]) + "</p></li>"; }).join("") + '</ul><a class="link text-sm" data-ir="#/linha">Ver na Linha do tempo</a>' : peq("O que você fizer pelo celular aparece aqui e na Linha do tempo, com o nome do aparelho.");
  }
  function vazio(c, texto) { return '<div class="rounded-box border border-dashed border-base-300 p-6 flex flex-col items-start gap-3"><p>' + e(texto) + "</p>" + ir(c, "Autorizar um celular", "parear", "btn-primary", "n") + "</div>"; }

  // ---------- a moldura do computador ----------
  var SECOES = [["cfg-visao", "Visão geral"], ["cfg-saude", "Saúde"], ["cfg-perfil", "Perfil"], ["cfg-rotina", "Rotina e Auto-sync"],
    ["cfg-agentes", "Agentes"], ["cfg-memoria", "Memória", "hindsight"], ["cfg-fontes", "Fontes"], ["cfg-repos", "Repositórios", "git_repos"],
    ["cfg-conexoes", "Conexões"], ["cfg-portas", "Portas"], [TELA, "Celular"], ["cfg-privacidade", "Privacidade"], ["cfg-backup", "Backup e restaurar"],
    ["cfg-atualizacao", "Atualização e Novidades"], ["cfg-aparencia", "Aparência"], ["cfg-instancia", "Instância"], ["ext-instaladas", "Extensões"]];
  function submenu() {
    var vis = SECOES.filter(function (x) { return B.ligada(x[2]); });
    function a(x, cl) { var on = x[0] === TELA; return '<a class="' + cl + (on ? (cl ? " tab-active" : "menu-active") : "") + '" href="#/' + x[0] + '" data-ir="#/' + x[0] + '">' + e(x[1]) + "</a>"; }
    return '<nav aria-label="Seções de Configurações" class="lg:w-56 shrink-0"><div class="lg:hidden overflow-x-auto -mx-4 px-4"><div class="tabs tabs-border tabs-sm flex-nowrap w-max">' + vis.map(function (x) { return a(x, "tab whitespace-nowrap"); }).join("") + "</div></div>" +
      '<ul class="menu menu-sm hidden lg:flex w-full bg-base-100 border border-base-300 rounded-box lg:sticky lg:top-4"><li class="menu-title text-2xs uppercase tracking-wider">Configurações</li>' + vis.map(function (x) { return "<li>" + a(x, "") + "</li>"; }).join("") + "</ul></nav>";
  }
  var SUB = "O Brain no seu celular, de onde você estiver, enquanto este computador estiver ligado.";
  function pagina(c, corpo, acoes, camada) {
    return B.moldura(c, "cfg-visao", barra(c) + '<div class="flex flex-col lg:flex-row gap-4 lg:gap-6">' + submenu() + '<div class="flex-1 min-w-0">' + B.cabecalho("Celular", SUB, acoes) + corpo + "</div></div>", { largura: "max-w-7xl" }) + (camada || "");
  }
  function dialogo(c, titulo, html, volta) {
    return '<div class="modal modal-open" role="dialog" aria-modal="true" aria-label="' + e(titulo) + '" data-escopo><div class="modal-box max-w-xl flex flex-col gap-4"><div class="flex items-start gap-3"><h2 class="text-lg font-semibold flex-1">' + e(titulo) + "</h2>" +
      '<a class="btn btn-ghost btn-sm btn-circle" role="button" aria-label="Fechar" data-ir="' + e(link(c, volta)) + '" data-tecla="Escape" aria-keyshortcuts="Escape">✕</a></div>' + html + "</div></div>";
  }

  // ---------- a moldura do celular: em tela larga, um aparelho desenhado; em tela estreita, a página inteira ----------
  function aparelho(c, corpo, op) {
    op = op || {};
    var navegador = op.navegador ? '<div class="bg-base-300 px-3 py-2 flex justify-center"><span class="rounded-full bg-base-100 px-3 py-1 text-xs font-mono max-w-full truncate">' + e(ENDERECO) + "</span></div>" : "";
    return '<div class="min-h-dvh bg-base-200 flex flex-col lg:p-6">' + (c.query.limpo ? "" : '<div class="p-2 lg:p-0 lg:w-full lg:max-w-5xl lg:mx-auto">' + barra(c) + "</div>") +
      '<div class="flex-1 flex flex-col lg:flex-row lg:justify-center lg:items-center gap-10"><div class="flex-1 lg:flex-none flex flex-col bg-base-200 lg:w-[406px] lg:h-[800px] lg:border-8 lg:border-base-content/80 lg:rounded-[2.5rem] relative overflow-hidden">' + navegador +
      '<div class="flex-1 min-h-0 overflow-y-auto flex flex-col">' + corpo + "</div>" + (op.folha ? '<div class="fixed lg:absolute inset-0 bg-backdrop flex flex-col justify-end z-20" data-escopo><div class="bg-base-100 rounded-t-box p-6 flex flex-col gap-4">' + op.folha + "</div></div>" : "") + "</div>" + (op.legenda ? '<div class="hidden lg:flex flex-col gap-3 w-80">' + op.legenda + "</div>" : "") + "</div></div>";
  }
  function centro(html) { return '<div class="flex-1 flex flex-col justify-center gap-5 p-6">' + html + "</div>"; }
  function marca(sub) { return '<div class="flex items-center gap-2"><span class="w-7 h-7 rounded-md bg-base-content"></span><span class="text-lg font-bold">Brain</span>' + (sub ? '<span class="text-sm text-muted">' + e(sub) + "</span>" : "") + "</div>"; }
  function h1(t) { return '<h1 class="text-xl font-bold">' + e(t) + "</h1>"; }
  function legenda(t, d) { return '<p class="text-xs uppercase tracking-wider text-muted">O que o celular mostra</p><p class="text-lg font-semibold">' + e(t) + "</p>" + peq(d); }
  // A barra do protótipo para trocar de cena.
  function cenaDe(c) { var k = c.params[0]; if (CENAS.some(function (x) { return x[0] === k; })) return k; return !c.estado.cel_ligado ? "desligada" : primeira(c.estado) ? "falta" : lista(c.estado, "cel_aparelhos").length ? "aparelhos" : "pronto"; }
  function primeira(s) { return s.sessao && s.sessao.pessoa_id === "primeira-vez"; }
  function barra(c) {
    if (c.query.limpo) return "";
    var atual = cenaDe(c), i = CENAS.findIndex(function (x) { return x[0] === atual; });
    function op(t) { return CENAS.filter(function (x) { return x[2] === t; }).map(function (x) { return '<option value="' + e(link(c, x[0])) + '"' + (x[0] === atual ? " selected" : "") + ">" + e(x[1]) + "</option>"; }).join(""); }
    function passo(d, t) { var x = CENAS[(i + d + CENAS.length) % CENAS.length]; return '<a class="btn btn-xs btn-ghost" role="button" aria-label="' + t + '" data-ir="' + e(link(c, x[0])) + '">' + (d < 0 ? "‹" : "›") + "</a>"; }
    return '<div class="flex items-center gap-2 rounded-box border border-dashed border-base-300 bg-base-100 px-3 py-2 mb-4 text-xs text-muted"><span class="hidden sm:inline">Só no protótipo ·</span><label for="cel-cena">Cena</label>' + passo(-1, "Cena anterior") +
      '<select id="cel-cena" class="select select-xs flex-1 max-w-72" onchange="location.hash=this.value"><optgroup label="No computador">' + op("pc") + '</optgroup><optgroup label="No celular">' + op("tel") + "</optgroup></select>" + passo(1, "Próxima cena") + "</div>";
  }

  // ---------- ações ----------
  function contar(s, oque, quem) { s.cel_historia = [["agora", oque, quem || "Meu iPhone"]].concat(lista(s, "cel_historia")); }
  function atividade(s, oque, det) { s.atividade = (s.atividade || []).concat([{ hora: "agora", quem: "você", o_que: oque, detalhe: det }]); }
  Proto.acao("cel_fora", function () { return { aviso: "No app, isto abre fora do Brain. Aqui nada sai." }; });
  Proto.acao("cel_ver", function (s, d) {
    var nome = document.getElementById("cel-nome");
    if (nome && !nome.checked) return { aviso: "Antes, diga se o nome pode ser público", tipo: "erro" };
    return { aviso: "Conferido", ir: d.volta };
  });
  Proto.acao("cel_ligar", function (s, d) { s.cel_ligado = true; atividade(s, "Ligou o acesso pelo celular", "Celular pelo Tailscale"); return { aviso: "Ligado: os seus celulares voltam a entrar", ir: d.volta }; });
  Proto.acao("cel_desligar", function (s, d) { s.cel_ligado = false; atividade(s, "Desligou o acesso pelo celular", "nenhum aparelho entra"); return { aviso: "Desligado: nenhum celular entra", ir: d.volta }; });
  Proto.acao("cel_autorizar", function (s, d) {
    if (!lista(s, "cel_aparelhos").some(function (x) { return x.id === "cel-3"; }))
      s.cel_aparelhos = [{ id: "cel-3", nome: "iPhone novo", tipo: "iPhone", desde: 0, visto: "agora", passe: 7, visto_d: "agora", acaba: "sai sozinho depois de 30 dias sem uso" }].concat(lista(s, "cel_aparelhos"));
    s.cel_ligado = true; atividade(s, "Autorizou um celular", "iPhone novo"); return { aviso: "iPhone novo autorizado", ir: d.volta };
  });
  Proto.acao("cel_recusar", function (s, d) { atividade(s, "Recusou um celular", "o número não era o mesmo"); return { aviso: "Recusado: ele não entrou, e o código não vale mais", ir: d.volta }; });
  Proto.acao("cel_numero", function (s, d) { return d.id === NUMERO ? Proto.acoes.cel_autorizar(s, d) : { aviso: "Não é o número do celular. O pedido foi recusado.", tipo: "erro", ir: d.volta }; });
  Proto.acao("cel_tirar", function (s, d) {
    var x = lista(s, "cel_aparelhos").find(function (y) { return y.id === d.id; });
    s.cel_aparelhos = lista(s, "cel_aparelhos").filter(function (y) { return y.id !== d.id; });
    if (x) atividade(s, "Tirou o acesso de um celular", x.nome);
    return { aviso: x ? x.nome + " não entra mais" : "Já estava sem acesso", ir: d.volta };
  });
  Proto.acao("cel_tirar_todos", function (s, d) { s.cel_aparelhos = []; atividade(s, "Tirou o acesso de todos os celulares", ""); return { aviso: "Nenhum celular entra", ir: d.volta }; });
  Proto.acao("cel_renovar", function (s, d) { var x = lista(s, "cel_aparelhos").find(function (y) { return y.id === d.id; }); if (x) x.passe = 7; return { aviso: "Vale por mais 7 dias" }; });
  Proto.acao("cel_feita", function (s, d) {
    var l = lista(s, "cel_feitas"), tinha = l.indexOf(d.id) >= 0; s.cel_feitas = tinha ? l.filter(function (x) { return x !== d.id; }) : l.concat([d.id]);
    if (!tinha) contar(s, "Concluiu " + d.id); return { aviso: tinha ? "Reaberta" : "Concluída" };
  });
  Proto.acao("cel_nova", function (s, d) { var t = String(d.titulo || "").trim(); if (!t) return { aviso: "Escreva a tarefa", tipo: "erro" }; contar(s, "Criou “" + t + "”"); s.cel_novas = [t].concat(lista(s, "cel_novas")); return { aviso: "Tarefa criada" }; });
  Proto.acao("cel_deixar", function (s) { s.cel_deixado = true; contar(s, "Deixou FOCUS-0001 para aprovar no computador"); return { aviso: "Vai estar no topo de Início, no computador" }; });
  Proto.acao("cel_responder", function (s) { s.cel_respondida = true; contar(s, "Respondeu ASK-0001"); return { aviso: "Resposta enviada ao agente" }; });

  // Cada tecla aperta o controle visível que a declara; com um diálogo aberto, só os dele. Nunca a–d, 1–9, setas, Espaço
  // nem Tab, que no protótipo trocam e escolhem a versão.
  document.addEventListener("keydown", function (ev) {
    if (ev.defaultPrevented || ev.metaKey || ev.ctrlKey || ev.altKey || Proto.rota().tela !== TELA) return;
    var tag = ev.target && ev.target.tagName; if (/^(INPUT|TEXTAREA|SELECT)$/.test(tag || "") && ev.target.type !== "checkbox") return;
    if (document.querySelector("dialog[open]")) return;
    var raiz = document.querySelector("#tela [data-escopo]") || document.getElementById("tela"); if (!raiz) return;
    var k = ev.key.length === 1 ? ev.key.toLowerCase() : ev.key, linhas = Array.prototype.slice.call(raiz.querySelectorAll("[data-linha]"));
    if ((k === "j" || k === "k") && linhas.length) { var i = linhas.indexOf(document.activeElement); linhas[k === "j" ? Math.min(i + 1, linhas.length - 1) : Math.max(i - 1, 0)].focus(); ev.preventDefault(); return; }
    var dentro = document.activeElement && document.activeElement.closest ? document.activeElement.closest("[data-linha]") : null;
    var alvo = Array.prototype.find.call((dentro || raiz).querySelectorAll("[data-tecla]"), function (x) { return x.dataset.tecla === k && x.offsetParent !== null; }) || Array.prototype.find.call(raiz.querySelectorAll("[data-tecla]"), function (x) { return x.dataset.tecla === k && x.offsetParent !== null; });
    if (alvo) { ev.preventDefault(); alvo.click(); }
  });

  // Uma linha de aparelho; `acoes(x)` é o que cada versão põe à direita, `meio(x)` a segunda linha de texto.
  function linha(x, meio, acoes, abaixo) {
    return '<li class="border-t border-line-soft first:border-0 py-3 rounded-field focus:outline-2 focus:outline-primary" tabindex="0" data-linha="' + e(x.id) + '"><div class="flex flex-wrap items-center gap-3"><div class="flex-1 min-w-48"><p class="font-medium">' + e(x.nome) + ' <span class="text-xs text-muted font-normal">' + e(x.tipo) + "</span></p>" +
      '<p class="text-sm text-muted">' + e(meio) + "</p></div>" + acoes + "</div>" + (abaixo || "") + "</li>";
  }
  function visto(x) { return "Usado " + (x.visto === "agora" ? "agora" : x.visto) + " · autorizado " + B.relativo(x.desde); }
  function alvoTirar(c) { var l = lista(c.estado, "cel_aparelhos"); return l.find(function (x) { return x.id === c.params[1]; }) || l[l.length - 1] || null; }
  function primeirasTarefas(s, n) { return lista(s, "tarefas").filter(function (t) { return t.lista === "minhas" && t.coluna !== "feita"; }).slice(0, n); }
  function prazo(t) { return t.prazo == null ? "sem prazo" : t.prazo < 0 ? "atrasada" : B.relativo(t.prazo); }
  function tarefaTel(s, t) {
    var f = lista(s, "cel_feitas").indexOf(t.id) >= 0;
    return '<li class="flex items-center gap-3 border-t border-line-soft first:border-0 min-h-12"><label class="flex items-center gap-3 flex-1 py-2"><input type="checkbox" class="checkbox" data-acao="cel_feita" data-id="' + e(t.id) + '"' + (f ? " checked" : "") + '><span class="flex-1 ' + (f ? "line-through text-muted" : "") + '">' + e(t.titulo) + '</span></label><span class="text-xs text-muted">' + e(f ? "feita" : prazo(t)) + "</span></li>";
  }
  function novasTel(s) { return lista(s, "cel_novas").map(function (t) { return '<li class="flex items-center gap-3 border-t border-line-soft first:border-0 min-h-12 py-2"><span class="badge badge-sm badge-soft badge-primary">nova</span><span class="flex-1">' + e(t) + "</span></li>"; }).join(""); }
  function criarTel() { return '<form class="flex gap-2" data-acao="cel_nova"><input class="input flex-1 text-lg h-11" name="titulo" placeholder="Nova tarefa…" aria-label="Nova tarefa" autocomplete="off"><button class="btn btn-primary h-11">Criar</button></form>'; }
  function perguntaTel(s) {
    if (!lista(s, "revisao").length) return peq("Nada esperando você.");
    if (s.cel_respondida) return '<p class="text-success">✓ Você respondeu: é o Caio-demo.</p>';
    return '<p class="font-medium">Quem é “o empreiteiro”?</p>' + peq("A transcrição da vistoria cita “o empreiteiro” duas vezes.") + '<div class="flex flex-col gap-2"><button class="btn h-11" data-acao="cel_responder">É o Caio-demo</button><a class="btn btn-ghost h-11" data-ir="#/pergunta/ASK-0001">É outra pessoa</a></div>';
  }
  function topoTel(c, extra) {
    return '<div class="navbar bg-base-100 border-b border-base-300 px-2 shrink-0"><details class="dropdown"><summary class="btn btn-ghost btn-square" aria-label="Abrir o menu">☰</summary><ul class="menu dropdown-content bg-base-100 border border-base-300 rounded-box shadow z-10 w-56">' +
      [["Início", "inicio"], ["Tarefas", "tarefas"], ["Revisão", "revisao"], ["Planejamento", "planejamento"], ["Documentos", "documentos"], ["Pessoas", "pessoas"]].map(function (x) { return '<li><a class="py-3" data-ir="#/' + x[1] + '">' + x[0] + "</a></li>"; }).join("") + '</ul></details><span class="font-bold flex-1 px-2">Brain</span>' + (extra || "") + "</div>";
  }
  function voltarTel(c, t) { return '<a class="link link-hover text-sm py-2" data-ir="' + e(link(c, "tel-inicio")) + '">‹ ' + e(t || "Início") + "</a>"; }
  var PLANO = ["ter 09:00 · Pedir três orçamentos de exaustão · 1h30", "qua 14:00 · Agendar degustação com os produtores · 45 min", "qui 09:00 · Comprar bancada fria · 1h"];
  function planoTel() { return '<ul class="flex flex-col gap-2 text-sm">' + PLANO.map(function (x) { return '<li class="rounded-field bg-base-100 border border-base-300 px-3 py-2">' + e(x) + "</li>"; }).join("") + "</ul>"; }
  var ICONE = {
    iphone: ["Abra o Brain no Safari, já autorizado", "Toque em Compartilhar, o quadrado com a seta para cima", "Escolha “Adicionar à Tela de Início”", "Toque em “Adicionar”"],
    android: ["Abra o Brain no Chrome, já autorizado", "Toque nos três pontos, no alto à direita", "Escolha “Adicionar à tela inicial”", "Toque em “Instalar”"]
  };
  function passosIcone(q) { return '<ol class="flex flex-col gap-4">' + ICONE[q].map(function (t, i) { return '<li class="flex gap-3 items-start"><span class="badge badge-primary badge-soft font-semibold shrink-0 w-7">' + (i + 1) + "</span><span>" + e(t) + "</span></li>"; }).join("") + "</ol>"; }

  // =====================================================================================================
  // A · Uma página que acompanha
  // =====================================================================================================
  function passosA(c, cena) {
    var ativo = { falta: 0, deslogado: 0, https: 1 }[cena], f = FALHAS[cena];
    if (ativo == null) ativo = 2;
    var titulos = ["Tailscale neste computador", "Endereço seguro", "Autorizar o seu celular"], prontos = ["ligado, com a sua conta", ENDERECO, ""];
    return '<ol class="flex flex-col gap-3">' + titulos.map(function (t, i) {
      var feito = i < ativo, agora = i === ativo;
      var corpo = !agora ? "" : i === 2 ? autorizarA(c, cena) : '<div class="flex flex-col gap-3 mt-3"><p class="font-semibold">' + e(f.t) + "</p>" + p(f.p) + (cena === "https" ? avisoNome(c, "t") : "") + (f.dica ? peq(f.dica) : "") +
        '<div class="flex flex-wrap gap-2">' + sair(f, "btn-primary") + age(c, f.ver, "cel_ver", f.feito, "", "v") + "</div></div>";
      return '<li class="card bg-base-100 border ' + (agora ? "border-primary" : "border-base-300") + '"><div class="card-body gap-0"><div class="flex items-center gap-3"><span class="badge ' + (feito ? "badge-success badge-soft" : agora ? "badge-primary" : "badge-ghost") + '">' + (feito ? "✓" : i + 1) + '</span><h2 class="text-lg font-semibold flex-1 ' + (feito || agora ? "" : "text-muted") + '">' + e(t) + "</h2>" +
        (feito ? '<span class="text-sm text-muted break-all">' + e(prontos[i]) + "</span>" : "") + "</div>" + corpo + "</div></li>";
    }).join("") + "</ol>";
  }
  function autorizarA(c, cena) {
    var volta = lista(c.estado, "cel_aparelhos").length ? "aparelhos" : "pronto";
    if (cena === "pronto") return '<div class="flex flex-col items-start gap-3 mt-3">' + p("Tudo pronto deste lado. Falta dizer qual celular é o seu: estar na sua rede do Tailscale não basta para entrar.") + ir(c, "Autorizar um celular", "parear", "btn-primary", "n") + "</div>";
    if (cena === "vencido") return '<div class="flex flex-col items-start gap-3 mt-3"><p class="font-semibold">Este código venceu</p>' + p("Ele vale por 2 minutos e para um celular só. Nenhum aparelho entrou.") + '<div class="flex gap-2">' + ir(c, "Mostrar outro código", "parear", "btn-primary", "n") + ir(c, "Agora não", volta, "btn-ghost", "Escape") + "</div></div>";
    if (cena === "confirmar") return '<div class="flex flex-col sm:flex-row gap-6 items-start mt-3">' + numero("text-center") + '<div class="flex flex-col gap-3 flex-1"><p class="font-semibold">Um iPhone quer entrar. O número na tela dele é este?</p>' + p("Se for outro, não é o seu celular: recuse.") +
      '<label class="flex flex-col gap-1 text-sm">Nome deste aparelho<input class="input max-w-xs" value="iPhone novo"></label><div class="flex flex-wrap gap-2">' + age(c, "É este, autorizar", "cel_autorizar", "aparelhos", "btn-primary", "s") + age(c, "Não é o meu", "cel_recusar", volta, "", "x") + "</div></div></div>";
    return '<div class="flex flex-col sm:flex-row gap-6 items-start mt-3">' + qr("w-56") + '<div class="flex flex-col gap-3 flex-1"><p class="font-semibold">Aponte a câmera do celular para o código</p>' +
      '<ol class="list-decimal pl-5 flex flex-col gap-1"><li>O Tailscale precisa estar ligado no celular.</li><li>Abra o endereço que a câmera mostrar.</li><li>Volte aqui e confira o número.</li></ol>' +
      '<p class="text-sm">Sem câmera? Abra ' + endereco() + ' e digite <span class="font-mono font-semibold">' + CODIGO + '</span></p><p class="text-sm text-muted">Vale por mais <span class="font-mono">1:42</span>, para um celular só.</p>' +
      '<div class="flex flex-wrap gap-2">' + demo(c, "o celular leu o código", "confirmar") + ir(c, "Cancelar", volta, "btn-ghost btn-sm", "Escape") + "</div></div></div>";
  }
  function ligadoA(c, ruim) {
    return cartao('<div class="flex flex-wrap items-center gap-3"><span class="status ' + (ruim ? "status-error" : "status-success") + ' status-lg"></span><div class="flex-1 min-w-48"><p class="font-semibold">' + (ruim ? "Fechado: nenhum celular entra" : "Ligado: os seus celulares entram") + "</p>" + (ruim ? "" : '<p class="text-sm text-muted">pelo Tailscale, em ' + endereco() + "</p>") + "</div>" +
      '<label class="label text-base-content">Acesso pelo celular<input type="checkbox" class="toggle toggle-primary" checked data-acao="cel_desligar" data-volta="' + e(link(c, "desligada")) + '"' + tecla("l") + "></label></div>");
  }
  function aparelhosA(c, tirando, parado) {
    var l = lista(c.estado, "cel_aparelhos"), alvo = tirando ? alvoTirar(c) : null;
    return cartao('<div class="flex flex-wrap items-center gap-2"><div class="flex-1">' + h2("Celulares autorizados") + "</div>" + (l.length && !parado ? ir(c, "Autorizar um celular", "parear", "btn-primary btn-sm", "n") : "") + "</div>" +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (x) {
        var aberto = alvo && alvo.id === x.id;
        return linha(x, visto(x) + " · " + x.acaba, aberto ? "" : ir(c, "Tirar o acesso", "tirar/" + x.id, "btn-sm", "r"), aberto ? '<div class="rounded-box bg-base-200 p-4 mt-3 flex flex-col gap-3"><p class="font-semibold">Tirar o acesso de ' + e(x.nome) + "?</p>" +
          p("Ele para de abrir o Brain na hora. O que já foi lido nele não volta atrás, e o que foi feito por ele continua feito. Para ele entrar de novo, você autoriza outra vez.", "text-sm") + '<div class="flex flex-wrap gap-2">' + age(c, "Tirar o acesso", "cel_tirar", "aparelhos", "btn-error btn-sm", "s", x.id) + ir(c, "Deixar como está", "aparelhos", "btn-ghost btn-sm", "Escape") + "</div></div>" : "");
      }).join("") + "</ul>" + '<div><button class="btn btn-ghost btn-sm" data-acao="cel_tirar_todos" data-volta="' + e(link(c, "pronto")) + '"' + tecla("z") + ">Tirar o acesso de todos</button></div>" : vazio(c, "Nenhum celular autorizado ainda.")));
  }
  var A = {
    pc: function (c, cena) {
      if (cena === "desligada") return pagina(c, '<div class="flex flex-col gap-4">' + cartao('<div class="flex flex-wrap items-center gap-3"><span class="status status-lg"></span><div class="flex-1 min-w-48"><p class="font-semibold">Desligado: nenhum celular entra</p>' + peq("Os celulares autorizados ficam na lista e voltam a entrar quando você ligar.") + '</div><label class="label text-base-content">Acesso pelo celular<input type="checkbox" class="toggle" data-acao="cel_ligar" data-volta="' + e(link(c, "aparelhos")) + '"' + tecla("l") + "></label></div>") + cartao(podeNao()) + "</div>");
      if (cena === "funnel") return pagina(c, '<div class="flex flex-col gap-4">' + ligadoA(c, true) + '<div role="alert" class="card bg-base-100 border-2 border-error"><div class="card-body gap-3">' + h2(FALHAS.funnel.t) + p(FALHAS.funnel.p) + peq(FALHAS.funnel.dica) + '<div class="flex flex-wrap gap-2">' + sair(FALHAS.funnel, "btn-primary") + age(c, FALHAS.funnel.ver, "cel_ver", "aparelhos", "", "v") + "</div></div></div>" + aparelhosA(c, false, true) + "</div>");
      if (cena === "aparelhos" || cena === "tirar") return pagina(c, '<div class="flex flex-col gap-4">' + ligadoA(c) + aparelhosA(c, cena === "tirar") + '<div class="grid lg:grid-cols-2 gap-4 items-start">' + cartao(podeNao(true)) + cartao(h2("Feito pelo celular") + historia(c.estado)) + "</div></div>");
      return pagina(c, '<div class="flex flex-col gap-4">' + passosA(c, cena) + (/falta|deslogado|https/.test(cena) ? cartao(podeNao()) : cena !== "pronto" && lista(c.estado, "cel_aparelhos").length ? aparelhosA(c, false, true) : "") + "</div>");
    },
    tel: function (c, cena) {
      var s = c.estado;
      if (cena === "tel-parear") return aparelho(c, centro(marca() + h1("Este celular ainda não entrou no Brain") + p("No computador, abra Configurações › Celular e aperte “Autorizar um celular”. Depois, aponte a câmera para o código.") + '<div class="divider text-xs text-muted">ou digite o código</div><form class="flex flex-col gap-3" data-acao="cel_ver" data-volta="' + e(link(c, "tel-numero")) + '"><input class="input w-full h-12 font-mono text-xl text-center uppercase" placeholder="K7PM 2QXD" aria-label="Código do computador" autocomplete="off"><button class="btn btn-primary h-12">Continuar</button></form>'), { navegador: true, legenda: legenda("Abriu o endereço sem o código", "Quem está na sua rede chega só até aqui: nada do Brain aparece.") });
      if (cena === "tel-numero") return aparelho(c, centro(marca() + h1("Confira o número") + '<div class="text-center py-4">' + numero() + "</div>" + p("No computador tem que aparecer este mesmo número. Aperte “É este, autorizar” lá.") + peq("Esta página abre sozinha quando você autorizar.") + demo(c, "autorizado", "tel-inicio", "h-12")), { navegador: true, legenda: legenda("Depois de ler o código", "O celular não entra sozinho: espera você apertar no computador.") });
      if (cena === "tel-inicio") return aparelho(c, topoTel(c) + '<div class="p-4 flex flex-col gap-4">' + (s.cel_icone ? "" : '<div class="rounded-box border border-base-300 bg-base-100 p-3 flex items-center gap-3"><span class="flex-1 text-sm">Ponha o Brain na tela de início, como um app.</span><a class="btn btn-sm h-11" data-ir="' + e(link(c, "tel-iphone")) + '">Mostrar como</a></div>') +
        cartao(h2("Hoje") + criarTel() + '<ul class="flex flex-col">' + novasTel(s) + primeirasTarefas(s, 4).map(function (t) { return tarefaTel(s, t); }).join("") + "</ul>") + cartao(h2("Precisa de você") + perguntaTel(s) +
          (lista(s, "revisao").length ? '<a class="border-t border-line-soft pt-3 flex items-center gap-2 min-h-11" data-ir="' + e(link(c, "tel-nao")) + '"><span class="flex-1">Plano de foco da semana</span><span class="badge badge-sm">no computador</span></a>' : "")) + "</div>", { legenda: legenda("O mesmo Início, em uma coluna", "O que só se faz no computador já vem escrito, antes de você tocar.") });
      if (cena === "tel-nao") return aparelho(c, topoTel(c) + '<div class="p-4 flex flex-col gap-4">' + voltarTel(c) + h1("Plano de foco da semana") + p("Três blocos, 3h15, só em horários livres.") + planoTel() + '<div class="rounded-box border-2 border-base-300 bg-base-100 p-4 flex flex-col gap-2"><p class="font-semibold">Faça no computador</p>' + p("Aprovar este plano escreve na sua agenda, e o que sai do Brain só sai pelo computador.") + peq("Lá, ele está em Revisão, esperando você.") + "</div></div>", { legenda: legenda("Dá para ler tudo", "No lugar do botão Aprovar fica o motivo e onde fazer.") });
      if (cena === "tel-fora") return aparelho(c, centro(marca() + h1("O seu computador não respondeu") + '<ol class="flex flex-col gap-3 list-decimal pl-5"><li>O computador está ligado e acordado?</li><li>Você entrou na sua conta dele, depois de ligar?</li><li>O Tailscale está ligado neste celular?</li></ol>' + p("O Brain mora no computador. Sem ele, não há nada para mostrar aqui.") + ir(c, "Tentar de novo", "tel-inicio", "btn-primary h-12") + peq("Também tento sozinho, a cada poucos segundos.")), { legenda: legenda("Computador desligado ou dormindo", "Nada seu fica guardado no celular para ler sem o computador.") });
      if (cena === "tel-tirado") return aparelho(c, centro(marca() + h1("Este celular não entra mais") + p("O acesso dele foi retirado no computador. Nada do Brain ficou guardado aqui.") + p("Para voltar, autorize de novo em Configurações › Celular, no computador.") + ir(c, "Tenho um código", "tel-parear", "h-12")), { legenda: legenda("Acesso retirado", "Vale para o celular perdido e para o que ficou 30 dias sem uso.") });
      var q = cena === "tel-iphone" ? "iphone" : "android";
      return aparelho(c, topoTel(c) + '<div class="p-4 flex flex-col gap-5">' + voltarTel(c) + h1("O Brain na tela de início") + '<div class="tabs tabs-box"><a class="tab flex-1 h-11' + (q === "iphone" ? " tab-active" : "") + '" data-ir="' + e(link(c, "tel-iphone")) + '">iPhone</a><a class="tab flex-1 h-11' + (q === "android" ? " tab-active" : "") + '" data-ir="' + e(link(c, "tel-android")) + '">Android</a></div>' + passosIcone(q) + peq("O ícone abre o Brain numa janela só dele. Se ela pedir um código, mostre outro no computador e digite.") + "</div>", { navegador: true, legenda: legenda("O ícone vem depois", "Primeiro o celular entra; depois, o ícone já abre autorizado.") });
    }
  };

  // =====================================================================================================
  // B · O celular pede, o computador responde
  // =====================================================================================================
  function abasB(c, ativa) {
    return '<div role="tablist" class="tabs tabs-border mb-4">' + [["aparelhos", "Aparelhos", "g"], ["https", "O caminho", "o"]].map(function (x, i) { var on = ativa === i; return '<a role="tab" aria-selected="' + on + '" class="tab' + (on ? " tab-active" : "") + '" data-ir="' + e(link(c, i ? "caminho" : "aparelhos").replace("caminho", "pronto")) + '">' + x[1] + "</a>"; }).join("") + "</div>";
  }
  function caminhoB(c, cena) {
    var ordem = [["falta", "Tailscale instalado"], ["deslogado", "Conta aberta no Tailscale"], ["https", "Endereço seguro ligado"], ["funnel", "Fechado para a internet"]], ruim = ordem.findIndex(function (x) { return x[0] === cena; });
    var f = FALHAS[cena];
    return cartao('<div class="flex items-center gap-2"><div class="flex-1">' + h2("O caminho até este computador") + '</div><span class="badge ' + (f ? "badge-soft badge-error" : "badge-soft badge-success") + '">' + (f ? "parado" : "funcionando") + "</span></div>" + peq("É da extensão “Celular pelo Tailscale”. O Brain confere sozinho a cada minuto.") + '<ul class="flex flex-col">' + ordem.map(function (x, i) {
      var agora = i === ruim, depois = ruim >= 0 && i > ruim && cena !== "funnel";
      return '<li class="border-t border-line-soft py-3"><div class="flex items-center gap-3"><span class="w-5 text-center ' + (agora ? "text-error" : depois ? "text-muted" : "text-success") + '" aria-hidden="true">' + (agora ? "✕" : depois ? "·" : "✓") + '</span><span class="flex-1 ' + (depois ? "text-muted" : agora ? "font-semibold" : "") + '">' + e(agora ? f.curto : x[1]) + '</span><span class="text-xs text-muted">' + (agora ? "" : depois ? "depois" : "certo") + "</span></div>" +
        (agora ? '<div class="pl-8 pt-3 flex flex-col gap-3">' + p(f.p) + (cena === "https" ? avisoNome(c, "t") : "") + (f.dica ? peq(f.dica) : "") + '<div class="flex flex-wrap gap-2">' + sair(f, "btn-primary btn-sm") + age(c, f.ver, "cel_ver", f.feito, "btn-sm", "v") + "</div></div>" : "") + "</li>";
    }).join("") + "</ul>" + (f ? "" : '<div class="border-t border-line-soft pt-3 flex flex-wrap items-center gap-2"><span class="flex-1">' + endereco() + "</span>" + age(c, "Desligar o caminho", "cel_desligar", "desligada", "btn-sm btn-ghost", "l") + "</div>"));
  }
  function pedidoB(c, cena) {
    if (cena === "parear") return '<section class="card bg-base-100 border border-primary mb-4"><div class="card-body gap-4"><div class="flex flex-col sm:flex-row gap-6 items-start">' + qr("w-40") + '<div class="flex flex-col gap-3 flex-1"><h2 class="text-lg font-semibold">Aceitando pedidos por 10 minutos</h2>' + p("No celular, abra este endereço e toque em “Quero entrar”. O pedido aparece aqui.") + "<p>" + endereco() + '</p><p class="text-sm text-muted">O QR é só o endereço, sem segredo: serve para qualquer celular, sempre. Fecha em <span class="font-mono">8:20</span>.</p><div class="flex flex-wrap gap-2">' + demo(c, "chegou um pedido", "confirmar") + ir(c, "Parar de aceitar", "aparelhos", "btn-sm", "Escape") + "</div></div></div></div></section>";
    if (cena === "confirmar") return '<section class="card bg-base-100 border-2 border-primary mb-4"><div class="card-body gap-4"><h2 class="text-lg font-semibold">Um iPhone pede para entrar</h2>' + p("Que número está na tela dele? Aperte o mesmo.") + '<div class="flex gap-3">' + ["12", NUMERO, "83"].map(function (n, i) { return '<button type="button" class="btn btn-lg btn-outline font-mono text-2xl w-20 sm:w-24 h-16" data-acao="cel_numero" data-id="' + n + '" data-volta="' + e(link(c, "aparelhos")) + '"' + tecla(["h", "i", "m"][i]) + ">" + n + "</button>"; }).join("") + '</div><div class="flex flex-wrap items-center gap-3">' + age(c, "Não fui eu que pedi", "cel_recusar", "aparelhos", "btn-sm", "x") + '<span class="text-sm text-muted">Um número errado recusa o pedido.</span></div></div></section>';
    if (cena === "vencido") return '<section class="card bg-base-100 border border-base-300 mb-4"><div class="card-body gap-3"><h2 class="text-lg font-semibold">O tempo de aceitar pedidos acabou</h2>' + p("Um iPhone pediu às 10:51 e ninguém respondeu. Ele não entrou.") + '<div class="flex gap-2">' + ir(c, "Aceitar pedidos de novo", "parear", "btn-primary btn-sm", "n") + ir(c, "Agora não", "aparelhos", "btn-ghost btn-sm", "Escape") + "</div></div></section>";
    return "";
  }
  function aparelhosB(c) {
    var l = lista(c.estado, "cel_aparelhos");
    return cartao('<div class="flex flex-wrap items-center gap-2"><div class="flex-1">' + h2("Quem entra") + "</div>" + (l.length ? ir(c, "Aceitar um celular", "parear", "btn-primary btn-sm", "n") : "") + "</div>" + (l.length ? '<div class="overflow-x-auto"><table class="table"><thead><tr><th class="px-0 sm:px-4">Aparelho</th><th>Último uso</th><th class="hidden sm:table-cell">Autorizado</th><th></th></tr></thead><tbody>' + l.map(function (x) {
      return '<tr tabindex="0" data-linha="' + e(x.id) + '" class="focus:outline-2 focus:outline-primary"><td class="font-medium px-0 sm:px-4">' + e(x.nome) + '<span class="block text-xs text-muted font-normal">' + e(x.tipo) + "</span></td><td>" + e(x.visto) + '</td><td class="hidden sm:table-cell">' + e(B.relativo(x.desde)) + '</td><td class="text-right px-0 sm:px-4">' + ir(c, "Tirar", "tirar/" + x.id, "btn-sm", "r") + "</td></tr>";
    }).join("") + "</tbody></table></div>" : vazio(c, "Ninguém entra pelo celular ainda.")));
  }
  function filaB(c) {
    var s = c.estado, tem = lista(s, "revisao").length && lista(s, "cel_aparelhos").length;
    return cartao(h2("Deixado pelo celular para fazer aqui") + (tem ? '<div class="flex flex-wrap items-center gap-3"><div class="flex-1 min-w-48"><p class="font-medium">Plano de foco da semana</p><p class="text-sm text-muted">deixado às 10:44, pelo Meu iPhone</p></div><a class="btn btn-sm" data-ir="#/revisao">Abrir em Revisão</a></div>' : peq("O que você não puder fazer pelo celular pode ficar separado aqui, para quando voltar.")));
  }
  var Bv = {
    pc: function (c, cena) {
      if (cena === "desligada") return pagina(c, abasB(c, 1) + cartao(h2("O caminho está desligado") + p("Nenhum celular chega a este computador. A lista de aparelhos continua guardada.") + "<div>" + age(c, "Ligar o caminho", "cel_ligar", "pronto", "btn-primary", "l") + "</div>"));
      if (FALHAS[cena] || cena === "pronto") return pagina(c, abasB(c, 1) + '<div class="flex flex-col gap-4">' + (cena === "funnel" ? '<div role="alert" class="alert alert-soft alert-error">' + e(FALHAS.funnel.t) + ". Nenhum celular entra agora.</div>" : "") + caminhoB(c, cena) + (cena === "pronto" ? '<div role="status" class="alert alert-soft alert-success flex flex-wrap"><span class="flex-1">O caminho está pronto. Falta aceitar o seu celular.</span>' + ir(c, "Aceitar um celular", "parear", "btn-sm", "n") + "</div>" : "") + "</div>");
      var x = cena === "tirar" ? alvoTirar(c) : null;
      return pagina(c, abasB(c, 0) + pedidoB(c, cena) + '<div class="flex flex-col gap-4">' + aparelhosB(c) + '<div class="grid lg:grid-cols-2 gap-4 items-start">' + filaB(c) + cartao(h2("Feito pelo celular") + historia(c.estado)) + "</div></div>", "", !x ? "" : dialogo(c, "Tirar o acesso de " + x.nome + "?",
        '<ul class="list-disc pl-5 flex flex-col gap-1"><li>Ele para de abrir o Brain na hora.</li><li>O que já foi lido nele não volta atrás.</li><li>O que foi feito por ele continua feito.</li></ul>' + peq("Não tem Desfazer: para voltar, o celular pede de novo e você aceita.") + '<div class="flex flex-wrap justify-end gap-2">' + ir(c, "Deixar como está", "aparelhos", "btn-ghost") + (lista(c.estado, "cel_aparelhos").length > 1 ? age(c, "Tirar de todos", "cel_tirar_todos", "aparelhos", "", "z") : "") + age(c, "Tirar o acesso", "cel_tirar", "aparelhos", "btn-error", "s", x.id) + "</div>", "aparelhos"));
    },
    tel: function (c, cena) {
      var s = c.estado;
      if (cena === "tel-parear") return aparelho(c, centro(marca() + h1("Quer usar o Brain neste celular?") + p("O pedido vai para o computador, e é lá que você aceita. No computador, deixe aberto Configurações › Celular › Aceitar um celular.") + '<label class="flex flex-col gap-1 text-sm">Como chamar este celular<input class="input w-full h-12 text-lg" value="iPhone novo"></label>' + ir(c, "Quero entrar", "tel-numero", "btn-primary h-12")), { navegador: true, legenda: legenda("O celular é que pede", "Sem código para ler nem digitar: só o endereço.") });
      if (cena === "tel-numero") return aparelho(c, centro(marca() + h1("Pedido enviado") + '<div class="text-center py-4">' + numero() + "</div>" + p("No computador aparecem três números. Aperte o " + NUMERO + ".") + '<p class="flex items-center gap-2 text-sm text-muted"><span class="loading loading-dots loading-sm"></span>esperando a resposta</p>' + demo(c, "aceito", "tel-inicio", "h-12") + ir(c, "Cancelar o pedido", "tel-parear", "btn-ghost h-12")), { navegador: true, legenda: legenda("Esperando o computador", "Quem não vê esta tela não acerta o número.") });
      if (cena === "tel-inicio") return aparelho(c, topoTel(c) + '<div class="p-4 flex flex-col gap-5"><section class="flex flex-col gap-3"><h2 class="text-lg font-semibold">Dá para fazer agora</h2>' + cartao(criarTel() + '<ul class="flex flex-col">' + novasTel(s) + primeirasTarefas(s, 3).map(function (t) { return tarefaTel(s, t); }).join("") + "</ul>") + cartao(perguntaTel(s)) + '</section><section class="flex flex-col gap-3"><h2 class="text-lg font-semibold">Espera o computador</h2>' +
        cartao(!lista(s, "revisao").length ? peq("Nada esperando.") : [["Plano de foco da semana", "escreve na sua agenda"], ["Fechar a pasta “Cardápio digital no balcão”", "mexe no seu Drive"]].map(function (x) { return '<a class="flex items-center gap-2 min-h-12 border-t border-line-soft first:border-0" data-ir="' + e(link(c, "tel-nao")) + '"><span class="flex-1"><span class="block">' + e(x[0]) + '</span><span class="block text-xs text-muted">' + e(x[1]) + "</span></span><span aria-hidden=\"true\">›</span></a>"; }).join("")) + "</section></div>", { legenda: legenda("Dividido pelo que dá para fazer", "Em cima, o que se resolve ali. Embaixo, o que espera você voltar.") });
      if (cena === "tel-nao") return aparelho(c, topoTel(c) + '<div class="p-4 flex flex-col gap-4 flex-1">' + voltarTel(c) + h1("Plano de foco da semana") + planoTel() + '<div class="mt-auto rounded-box bg-base-100 border border-base-300 p-4 flex flex-col gap-3"><p class="font-semibold">Faça no computador</p>' + p("Este plano escreve na sua agenda.") + (s.cel_deixado ? '<p class="text-success">✓ Vai estar no topo de Início, no computador.</p>' : '<button class="btn btn-primary h-12" data-acao="cel_deixar">Deixar separado para o computador</button>') + peq("Separar não aprova nada: é só um lembrete.") + "</div></div>", { legenda: legenda("Não pode, mas não se perde", "O que ficou separado aparece no computador, no topo de Início.") });
      if (cena === "tel-fora") return aparelho(c, centro(marca() + h1("Sem resposta do computador") + '<ul class="flex flex-col gap-2">' + [["Computador", "ligado, acordado e com a sua conta aberta"], ["Tailscale no celular", "ligado; outra VPN desliga ele"], ["Tailscale no computador", "ligado, com a mesma conta"]].map(function (x) { return '<li class="rounded-box bg-base-100 border border-base-300 p-3"><p class="font-medium">' + x[0] + '</p><p class="text-sm text-muted">' + x[1] + "</p></li>"; }).join("") + "</ul>" + ir(c, "Tentar de novo", "tel-inicio", "btn-primary h-12")), { legenda: legenda("Três lugares para olhar", "O celular não sabe qual deles falhou, e diz isso.") });
      if (cena === "tel-tirado") return aparelho(c, centro(marca() + h1("Você não está mais na lista") + p("O acesso deste celular foi retirado no computador. Nada do Brain ficou guardado aqui.") + ir(c, "Pedir para entrar de novo", "tel-parear", "btn-primary h-12") + peq("O pedido só chega se o computador estiver aceitando.")), { legenda: legenda("Acesso retirado", "Pedir de novo é o mesmo caminho da primeira vez.") });
      function sis(q, nome) { return '<details class="collapse collapse-arrow bg-base-100 border border-base-300"' + (cena === "tel-" + q ? " open" : "") + '><summary class="collapse-title font-medium">' + nome + '</summary><div class="collapse-content">' + passosIcone(q) + "</div></details>"; }
      return aparelho(c, topoTel(c) + '<div class="p-4 flex flex-col gap-4">' + voltarTel(c) + h1("Abrir como um app") + p("O ícone fica na tela de início, e o Brain abre numa janela só dele.") + sis("iphone", "Num iPhone") + sis("android", "Num Android") + peq("Se o ícone abrir pedindo para entrar, toque em “Quero entrar” e aceite no computador.") + "</div>", { navegador: true, legenda: legenda("O ícone vem depois", "Os dois aparelhos na mesma página.") });
    }
  };

  // =====================================================================================================
  // C · Os dois lado a lado
  // =====================================================================================================
  var PASSOS_C = [["falta", "Tailscale"], ["https", "Endereço"], ["pronto", "Ícone"], ["parear", "Código"], ["confirmar", "Número"]];
  function miniC(html, titulo) {
    return '<aside class="w-full max-w-72 mx-auto lg:mx-0 shrink-0 flex flex-col gap-2"><p class="text-xs uppercase tracking-wider text-muted text-center">' + e(titulo || "No seu celular, agora") + '</p><div class="rounded-[2rem] border-8 border-base-content/80 bg-base-200 h-[460px] p-4 flex flex-col justify-center gap-3 text-center overflow-hidden" aria-label="Como o celular deve estar">' + html + "</div></aside>";
  }
  var ESPELHO = {
    falta: function () { return '<p class="font-semibold">Instale o Tailscale</p>' + peq("pela loja de aplicativos do celular"); },
    deslogado: function () { return '<p class="font-semibold">Entre no Tailscale</p>' + peq("com a mesma conta do computador, e deixe ligado"); },
    https: function () { return '<p class="font-semibold">Nada a fazer aqui</p>' + peq("pode deixar o celular de lado neste passo"); },
    funnel: function () { return '<p class="font-semibold">Sem resposta do computador</p>' + peq("é o que o celular mostra enquanto a entrada está fechada"); },
    pronto: function () { return '<div class="text-left flex flex-col gap-3 text-sm">' + passosIcone("iphone").replace("Abra o Brain no Safari, já autorizado", "Aponte a câmera para o QR e abra no Safari") + "</div>"; },
    parear: function () { return '<p class="font-semibold">Digite o código</p><p class="font-mono text-lg tracking-widest rounded-field border border-base-300 bg-base-100 py-2">_ _ _ _ &nbsp;_ _ _ _</p>'; },
    confirmar: function () { return '<p class="font-semibold">Confira o número</p><div>' + numero() + "</div>"; },
    vencido: function () { return '<p class="font-semibold">Este código não vale mais</p>' + peq("digite o novo"); }
  };
  function assistenteC(c, cena) {
    var chave = { deslogado: "falta", vencido: "parear" }[cena] || cena, i = PASSOS_C.findIndex(function (x) { return x[0] === chave; }), f = FALHAS[cena], corpo, antes = ["", "deslogado", "https", "pronto", "parear"][i];
    if (f) corpo = '<h1 class="text-2xl font-bold">' + e(f.t) + "</h1>" + p(f.p) + (cena === "https" ? avisoNome(c, "t") : "") + (f.dica ? peq(f.dica) : "") + '<div class="flex flex-wrap gap-2">' + sair(f, "") + age(c, f.ver + ", continuar", "cel_ver", f.feito, "btn-primary", "v") + "</div>";
    else if (cena === "pronto") corpo = '<h1 class="text-2xl font-bold">Ponha o ícone no celular</h1>' + p("Primeiro o ícone, depois o código: assim o Brain já entra na janela que você vai usar todo dia.") + '<div class="flex flex-col sm:flex-row gap-5 items-start">' + qr("w-40") + '<div class="flex flex-col gap-2">' + p("Aponte a câmera para abrir o endereço e siga os passos ao lado.") + endereco() + '<div class="join mt-2"><button class="btn btn-sm join-item btn-active">iPhone</button><button class="btn btn-sm join-item" data-acao="cel_fora">Android</button></div></div></div><div>' + ir(c, "Já tenho o ícone, continuar", "parear", "btn-primary", "n") + "</div>";
    else if (cena === "parear") corpo = '<h1 class="text-2xl font-bold">Abra o ícone e digite este código</h1><p class="font-mono font-bold text-2xl tracking-widest rounded-box border-2 border-primary text-center py-6">' + CODIGO + "</p>" + peq("Vale por mais 1:42, para um celular só. Com 5 erros, ele deixa de valer.") + '<div class="flex flex-wrap gap-2">' + demo(c, "o celular mandou o código", "confirmar") + "</div>";
    else if (cena === "vencido") corpo = '<h1 class="text-2xl font-bold">O código venceu</h1>' + p("Passaram 2 minutos. Nenhum aparelho entrou.") + "<div>" + ir(c, "Mostrar outro código", "parear", "btn-primary", "n") + "</div>";
    else corpo = '<h1 class="text-2xl font-bold">O celular mostra este número?</h1><div class="text-center">' + numero() + "</div>" + p("Se não mostra, ou mostra outro, alguém mais está tentando entrar.") + '<div class="flex flex-wrap gap-2">' + age(c, "Sim, é o mesmo", "cel_autorizar", "aparelhos", "btn-primary", "s") + age(c, "Não é", "cel_recusar", "aparelhos", "", "x") + "</div>";
    return B.moldura(c, "cfg-visao", barra(c) + '<div class="flex items-center gap-3 mb-6"><a class="link link-hover text-sm" role="button" data-ir="' + e(link(c, "aparelhos")) + '"' + tecla("Escape") + '>✕ Sair</a><ul class="steps steps-horizontal flex-1 text-xs">' + PASSOS_C.map(function (x, j) { return '<li class="step' + (j <= i ? " step-primary" : "") + '">' + x[1] + "</li>"; }).join("") + "</ul></div>" +
      '<div class="flex flex-col lg:flex-row gap-8 lg:gap-16 lg:justify-center lg:items-center"><section class="flex-1 max-w-xl flex flex-col gap-4">' + corpo + (antes ? '<a class="link link-hover text-sm text-muted" data-ir="' + e(link(c, antes)) + '">‹ Voltar um passo</a>' : "") + "</section>" + miniC(ESPELHO[cena]()) + "</div>", { largura: "max-w-6xl" });
  }
  var C = {
    pc: function (c, cena) {
      if (!/desligada|funnel|aparelhos|tirar/.test(cena)) return assistenteC(c, cena);
      var l = lista(c.estado, "cel_aparelhos"), sel = cena === "tirar" ? alvoTirar(c) : l[0];
      if (cena === "desligada") return pagina(c, '<div class="flex flex-col lg:flex-row gap-8 items-start">' + cartao(h2("O celular está desligado do Brain") + p("Nenhum aparelho entra. Ligue para eles voltarem, ou comece do zero com outro celular.") + '<div class="flex flex-wrap gap-2">' + age(c, "Ligar de novo", "cel_ligar", "aparelhos", "btn-primary", "l") + ir(c, "Começar com um celular", "falta", "", "n") + "</div>", "flex-1") + miniC('<p class="font-semibold">Sem resposta do computador</p>' + peq("é o que qualquer celular mostra")) + "</div>");
      var esquerda = cena === "funnel" ? '<div role="alert" class="card bg-base-100 border-2 border-error"><div class="card-body gap-3">' + h2(FALHAS.funnel.t) + p(FALHAS.funnel.p) + peq(FALHAS.funnel.dica) + '<div class="flex flex-wrap gap-2">' + sair(FALHAS.funnel, "btn-primary btn-sm") + age(c, FALHAS.funnel.ver, "cel_ver", "aparelhos", "btn-sm", "v") + "</div></div></div>" : "";
      esquerda += l.length ? '<ul class="flex flex-col gap-3">' + l.map(function (x) {
        var on = sel && x.id === sel.id;
        return '<li tabindex="0" data-linha="' + e(x.id) + '" class="card bg-base-100 border ' + (on ? "border-primary" : "border-base-300") + ' focus:outline-2 focus:outline-primary"><div class="card-body gap-3"><div class="flex flex-wrap items-center gap-3"><div class="flex-1 min-w-48"><p class="font-semibold">' + e(x.nome) + '</p><p class="text-sm text-muted">' + e(visto(x)) + "</p></div>" + (on && cena === "tirar" ? "" : ir(c, "Tirar o acesso", "tirar/" + x.id, "btn-sm", "r")) + "</div>" +
          (on && cena === "tirar" ? '<p>Na hora, este celular passa a mostrar a tela do desenho. O que já foi lido nele não volta atrás.</p><div class="flex flex-wrap gap-2">' + age(c, "Tirar o acesso", "cel_tirar", "aparelhos", "btn-error btn-sm", "s", x.id) + ir(c, "Deixar como está", "aparelhos", "btn-ghost btn-sm", "Escape") + "</div>" : "") + "</div></li>";
      }).join("") + "</ul>" : vazio(c, "Nenhum celular ainda. O assistente vai com você passo a passo.");
      var espelho = cena === "tirar" && sel ? miniC('<p class="font-semibold">Este celular não entra mais</p>' + peq("Autorize de novo no computador."), sel.nome + ", depois de tirar") : cena === "funnel" ? miniC(ESPELHO.funnel()) : sel ? miniC('<div class="text-left flex flex-col gap-3"><p class="font-semibold">Hoje</p>' + primeirasTarefas(c.estado, 3).map(function (t) { return '<p class="text-sm rounded-field bg-base-100 border border-base-300 px-3 py-2">' + e(t.titulo) + "</p>"; }).join("") + "</div>", "O que o " + sel.nome + " mostra") : "";
      return pagina(c, '<div class="flex flex-col lg:flex-row gap-8 items-start"><div class="flex-1 min-w-0 w-full flex flex-col gap-4">' + esquerda + '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">O que foi feito pelo celular</summary><div class="collapse-content">' + historia(c.estado) + '</div></details><div class="flex flex-wrap items-center gap-2 text-sm text-muted"><span class="flex-1">' + endereco() + "</span>" + (l.length ? '<button class="btn btn-ghost btn-sm" data-acao="cel_tirar_todos" data-volta="' + e(link(c, "aparelhos")) + '"' + tecla("z") + ">Tirar todos</button>" : "") + age(c, "Desligar", "cel_desligar", "desligada", "btn-ghost btn-sm", "l") + "</div></div>" + espelho + "</div>", l.length && cena === "aparelhos" ? ir(c, "Novo celular", "pronto", "btn-primary btn-sm", "n") : "");
    },
    tel: function (c, cena) {
      var s = c.estado;
      function topo() { return '<div class="flex items-center gap-2 px-5 pt-5">' + marca() + "</div>"; }
      if (cena === "tel-parear") return aparelho(c, centro(marca() + h1("Digite o código do computador") + '<form class="flex flex-col gap-4" data-acao="cel_ver" data-volta="' + e(link(c, "tel-numero")) + '"><input class="input w-full h-16 font-mono text-2xl text-center uppercase tracking-widest" placeholder="____ ____" maxlength="9" aria-label="Código do computador" autocomplete="off" autocapitalize="characters"><button class="btn btn-primary h-12">Entrar</button></form>' + peq("São 8 letras e números. Ele aparece em Configurações › Celular › Novo celular.")), { legenda: legenda("Já dentro do ícone", "O código entra na janela do dia a dia, sem depender do navegador.") });
      if (cena === "tel-numero") return aparelho(c, centro(marca() + h1("O computador mostra este número?") + '<div class="text-center py-4">' + numero() + "</div>" + p("Se mostra, aperte “Sim, é o mesmo” no computador.") + demo(c, "autorizado", "tel-inicio", "h-12")), { legenda: legenda("A última conferida", "Sempre no computador, nunca só no celular.") });
      if (cena === "tel-inicio") return aparelho(c, topo() + '<div class="p-5 flex flex-col gap-5"><section class="flex flex-col gap-3">' + h1("Hoje") + criarTel() + '<ul class="flex flex-col rounded-box bg-base-100 border border-base-300 px-4">' + novasTel(s) + primeirasTarefas(s, 4).map(function (t) { return tarefaTel(s, t); }).join("") + "</ul></section>" + (lista(s, "revisao").length ? '<section class="rounded-box bg-base-100 border border-base-300 p-4 flex flex-col gap-3">' + perguntaTel(s) + "</section>" : "") + '<a class="btn btn-ghost h-12" data-ir="#/inicio">Ler o Brain inteiro</a></div>', { legenda: legenda("Uma página feita para o celular", "Só o que se resolve com o polegar. O resto se lê em “Ler o Brain inteiro”.") });
      if (cena === "tel-nao") return aparelho(c, topo() + centro(h1("Isto se faz no computador") + p("Você abriu o plano de foco da semana. Ele escreve na sua agenda, e o que sai do Brain sai só pelo computador.") + '<div class="rounded-box bg-base-100 border border-base-300 p-4 flex flex-col gap-1"><p class="font-medium">Onde está</p><p>Revisão › Plano de foco da semana</p></div>' + ir(c, "Voltar para Hoje", "tel-inicio", "btn-primary h-12")), { legenda: legenda("Quase nunca aparece", "Hoje não mostra o que o celular não pode. Só um link antigo traz até aqui.") });
      if (cena === "tel-fora") return aparelho(c, centro(marca() + h1("O computador está ligado?") + p("O Brain não teve resposta dele.") + '<div class="flex flex-col gap-3"><details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Está desligado, ou dormindo</summary><div class="collapse-content text-sm">Só ele mesmo resolve: ligue ou acorde o computador e entre na sua conta. O celular não consegue fazer isso.</div></details><details class="collapse collapse-arrow bg-base-100 border border-base-300" open><summary class="collapse-title font-medium">Está ligado</summary><div class="collapse-content text-sm">Abra o Tailscale neste celular e veja se está ligado. Outra VPN, como a da empresa, desliga ele.</div></details></div>' + ir(c, "Tentar de novo", "tel-inicio", "btn-primary h-12")), { legenda: legenda("Uma pergunta por vez", "Cada resposta leva a uma coisa só para fazer.") });
      if (cena === "tel-tirado") return aparelho(c, centro(marca() + h1("Este celular não entra mais") + p("O acesso foi retirado no computador. Nada do Brain ficou guardado aqui.") + ir(c, "Digitar um código novo", "tel-parear", "btn-primary h-12")), { legenda: legenda("Acesso retirado", "O ícone continua, e aceita outro código.") });
      var q = cena === "tel-iphone" ? "iphone" : "android";
      return aparelho(c, centro(marca() + h1("Primeiro, ponha o ícone") + passosIcone(q).replace(", já autorizado", "") + '<div class="rounded-box border border-primary bg-base-100 p-4"><p class="font-semibold">Depois, feche esta página</p><p class="text-sm">Abra o Brain pelo ícone novo. É nele que você digita o código.</p></div><a class="link text-sm" data-ir="' + e(link(c, q === "iphone" ? "tel-android" : "tel-iphone")) + '">' + (q === "iphone" ? "O meu é Android" : "O meu é iPhone") + "</a>"), { navegador: true, legenda: legenda("O ícone vem primeiro", "O navegador serve só para criar o ícone.") });
    }
  };

  // =====================================================================================================
  // D · Aberto por um tempo
  // =====================================================================================================
  function portaD(c, estado) {
    var aberto = estado === "aberto";
    return '<section class="card bg-base-100 border-2 ' + (aberto ? "border-success" : estado === "erro" ? "border-error" : "border-base-300") + '"><div class="card-body gap-4"><p class="text-xs uppercase tracking-wider text-muted">Entrada dos celulares</p><p class="text-2xl font-bold">' + (aberto ? "Aberta até 18:00" : "Fechada") + "</p>" +
      (aberto ? '<progress class="progress progress-success w-full" value="62" max="100" aria-label="Tempo que falta"></progress>' + p("Faltam 4h20. Depois ela fecha sozinha, e nenhum celular entra até você abrir de novo.", "text-sm") + '<div class="flex flex-wrap gap-2">' + age(c, "Fechar agora", "cel_desligar", "desligada", "btn-primary", "l") + '<button class="btn" data-acao="cel_fora"' + tecla("m") + ">Mais 2 horas</button></div>"
        : p(estado === "erro" || estado === "espera" ? "Falta resolver uma coisa para poder abrir." : "Nenhum celular entra. Vai sair? Abra antes.", "text-sm") + '<fieldset class="flex flex-col gap-2"' + (estado !== "fechado" ? " disabled" : "") + '><legend class="font-medium mb-2">Abrir por quanto tempo</legend>' + ["2 horas", "Até o fim do dia, 18:00", "3 dias, para uma viagem"].map(function (t, i) { return '<label class="label text-base-content"><input type="radio" class="radio radio-sm" name="cel-tempo"' + (i === 1 ? " checked" : "") + "> " + t + "</label>"; }).join("") + "</fieldset><div>" +
          (estado !== "fechado" ? '<button class="btn" disabled>Abrir</button>' : age(c, "Abrir", "cel_ligar", "aparelhos", "btn-primary", "l")) + "</div>") + "</div></section>";
  }
  function aparelhosD(c, tirando) {
    var l = lista(c.estado, "cel_aparelhos"), alvo = tirando ? alvoTirar(c) : null;
    return cartao('<div class="flex flex-wrap items-center gap-2"><div class="flex-1">' + h2("Celulares com passe") + "</div>" + (l.length ? ir(c, "Dar um passe", "parear", "btn-sm", "n") : "") + "</div>" + peq("Cada passe vale 7 dias. Sem renovar, ele acaba.") + (l.length ? '<ul class="flex flex-col">' + l.map(function (x) {
      var on = alvo && alvo.id === x.id;
      return linha(x, "vale até " + (x.passe === 1 ? "amanhã" : B.data(x.passe)) + " · usado " + x.visto_d, on ? "" : '<button class="btn btn-sm" data-acao="cel_renovar" data-id="' + e(x.id) + '"' + tecla("e") + ">Renovar</button>" + ir(c, "Encerrar", "tirar/" + x.id, "btn-sm btn-ghost", "r"), on ? '<div class="rounded-box bg-base-200 p-4 mt-3 flex flex-wrap items-center gap-3"><p class="flex-1 min-w-56">Encerrar agora? Ele sai na hora; o que já leu, já leu.</p>' + age(c, "Encerrar", "cel_tirar", "aparelhos", "btn-error btn-sm", "s", x.id) + ir(c, "Não", "aparelhos", "btn-ghost btn-sm", "Escape") + "</div>" : "");
    }).join("") + "</ul>" : vazio(c, "Nenhum passe dado.").replace("Autorizar um celular", "Dar um passe")));
  }
  var D = {
    pc: function (c, cena) {
      var f = FALHAS[cena], direita, camada = "", l = lista(c.estado, "cel_aparelhos"), volta = l.length ? "aparelhos" : "pronto";
      if (f) {
        var itens = [["falta", "Tailscale"], ["deslogado", "Conta"], ["https", "Endereço seguro"], ["funnel", "Fechado para a internet"]], i = itens.findIndex(function (x) { return x[0] === cena; });
        direita = cartao(h2("Antes de abrir") + '<div class="flex flex-wrap gap-2">' + itens.map(function (x, j) { return '<span class="badge badge-soft ' + (j === i ? "badge-error" : j < i ? "badge-success" : "") + '">' + (j === i ? "✕ " : j < i ? "✓ " : "") + x[1] + "</span>"; }).join("") + '</div><p class="font-semibold pt-2">' + e(f.t) + "</p>" + p(f.p) + (cena === "https" ? avisoNome(c, "t") : "") + (f.dica ? peq(f.dica) : "") + '<div class="flex flex-wrap gap-2">' + sair(f, "btn-primary") + age(c, f.ver, "cel_ver", f.feito, "", "v") + "</div>");
      } else direita = (cena === "pronto" ? cartao(h2("Celulares com passe") + vazio(c, "Tudo pronto para abrir. Dê um passe ao seu celular.").replace("Autorizar um celular", "Dar um passe")) : aparelhosD(c, cena === "tirar")) + cartao(h2("Vezes em que ficou aberta") + '<ul class="flex flex-col text-sm">' + (l.length && cena !== "pronto" ? [["hoje", "13:40 até 18:00", "4 coisas feitas"], ["ontem", "17:30 até 21:00", "1 coisa feita"], ["há 5 dias", "3 dias, viagem", "9 coisas feitas"]] : [["", "Nenhuma vez ainda", ""]]).map(function (x) { return '<li class="flex gap-3 py-2 border-t border-line-soft first:border-0"><span class="w-20 text-muted">' + x[0] + '</span><span class="flex-1">' + x[1] + '</span><span class="text-muted">' + x[2] + "</span></li>"; }).join("") + "</ul>");
      if (cena === "parear") camada = dialogo(c, "Passe para um celular", '<div class="flex flex-col items-center gap-3 text-center">' + qr("w-64") + p("Aponte a câmera do celular.") + '<p class="text-sm">ou abra ' + endereco() + ' e digite <span class="font-mono font-semibold">' + CODIGO + '</span></p><p class="text-sm text-muted">Vale por mais 1:42.</p>' + demo(c, "o celular leu o código", "confirmar") + "</div>", volta);
      if (cena === "confirmar") camada = dialogo(c, "É o seu celular?", '<div class="flex flex-col items-center gap-3 text-center">' + numero() + p("O número tem que ser o mesmo na tela do celular.") + '<label class="flex items-center gap-2">O passe vale<select class="select select-sm w-auto"><option>7 dias</option><option>só hoje</option><option>30 dias</option></select></label><div class="flex flex-wrap justify-center gap-2">' + age(c, "Dar o passe", "cel_autorizar", "aparelhos", "btn-primary", "s") + age(c, "Não é o meu", "cel_recusar", volta, "", "x") + "</div></div>", volta);
      if (cena === "vencido") camada = dialogo(c, "O código venceu", p("Passaram 2 minutos, e nenhum celular entrou.") + "<div>" + ir(c, "Mostrar outro", "parear", "btn-primary", "n") + "</div>", volta);
      return pagina(c, '<div class="grid lg:grid-cols-5 gap-4 items-start"><div class="lg:col-span-2">' + portaD(c, cena === "funnel" ? "erro" : f ? "espera" : cena === "desligada" || cena === "pronto" ? "fechado" : "aberto") + '</div><div class="lg:col-span-3 flex flex-col gap-4">' + direita + "</div></div>", "", camada);
    },
    tel: function (c, cena) {
      var s = c.estado, faixa = '<div class="bg-base-300 text-xs text-center py-1 shrink-0">Aberto até 18:00</div>';
      function fila() {
        return faixa + topoTel(c) + '<div class="p-4 flex flex-col gap-4">' + cartao(h2("Seu dia") + '<ul class="flex flex-col">' + novasTel(s) + primeirasTarefas(s, 4).map(function (t) { return tarefaTel(s, t); }).join("") + "</ul>") +
          cartao(h2("Precisa de você") + (lista(s, "revisao").length ? '<div class="flex flex-col gap-3"><p class="font-medium">Plano de foco da semana</p>' + peq("3 blocos, 3h15, na sua agenda") + '<div class="flex gap-2"><a class="btn btn-primary h-11 flex-1" data-ir="' + e(link(c, "tel-nao")) + '">Aprovar</a><a class="btn h-11 flex-1" data-ir="#/revisao">Ver</a></div><div class="border-t border-line-soft pt-3 flex flex-col gap-3">' + perguntaTel(s) + "</div></div>" : peq("Nada esperando você."))) + "</div>";
      }
      if (cena === "tel-parear") return aparelho(c, centro(marca() + h1("Você precisa de um passe") + p("No computador: Configurações › Celular › Dar um passe. Aponte a câmera para o código, ou digite:") + '<form class="flex gap-2" data-acao="cel_ver" data-volta="' + e(link(c, "tel-numero")) + '"><input class="input flex-1 min-w-0 h-12 font-mono text-lg uppercase" placeholder="K7PM 2QXD" aria-label="Código do computador" autocomplete="off"><button class="btn btn-primary h-12">Usar</button></form>'), { navegador: true, legenda: legenda("Sem passe, não entra", "Mesmo com a entrada aberta.") });
      if (cena === "tel-numero") return aparelho(c, centro(marca() + h1("Confira o número") + '<div class="text-center py-4">' + numero() + "</div>" + p("Se for o mesmo no computador, aperte “Dar o passe” lá. Ele vale por 7 dias.") + demo(c, "passe dado", "tel-inicio", "h-12")), { navegador: true, legenda: legenda("O passe tem prazo", "Você escolhe no computador: só hoje, 7 ou 30 dias.") });
      if (cena === "tel-inicio") return aparelho(c, fila(), { legenda: legenda("Igual ao computador", "Todos os botões estão lá. O que não pode daqui responde quando você toca.") });
      if (cena === "tel-nao") return aparelho(c, fila(), { folha: '<h2 class="text-xl font-bold">Faça no computador</h2>' + p("Aprovar o plano escreve na sua agenda. Do celular, nada sai do Brain.") + peq("Ele continua em Revisão, do jeito que está.") + ir(c, "Entendi", "tel-inicio", "btn-primary h-12", "Escape"), legenda: legenda("Só avisa quando você toca", "O botão Aprovar aparece, e a resposta sobe de baixo.") });
      if (cena === "tel-fora") return aparelho(c, centro(marca() + h1("Não deu para chegar ao Brain") + p("Pode ser uma destas coisas, e daqui não dá para saber qual:") + '<ul class="list-disc pl-5 flex flex-col gap-2"><li>a entrada dos celulares já fechou</li><li>o computador está desligado ou dormindo</li><li>o Tailscale está desligado neste celular</li></ul>' + p("As duas primeiras só se resolvem no computador.") + ir(c, "Tentar de novo", "tel-inicio", "btn-primary h-12")), { legenda: legenda("Fechado, desligado ou sem rede", "Os três são iguais vistos do celular.") });
      if (cena === "tel-tirado") return aparelho(c, centro(marca() + h1("O passe deste celular acabou") + p("Ele venceu, ou você o encerrou no computador. Nada do Brain ficou guardado aqui.") + ir(c, "Usar outro passe", "tel-parear", "btn-primary h-12")), { legenda: legenda("Sem passe", "Acontece toda semana, se você não renovar.") });
      var q = cena === "tel-iphone" ? "iphone" : "android";
      return aparelho(c, fila(), { folha: '<h2 class="text-xl font-bold">Brain na tela de início</h2>' + passosIcone(q) + '<div class="flex gap-2">' + ir(c, "Fechar", "tel-inicio", "btn-primary h-12 flex-1", "Escape") + ir(c, q === "iphone" ? "É um Android" : "É um iPhone", q === "iphone" ? "tel-android" : "tel-iphone", "h-12 flex-1") + "</div>", navegador: true, legenda: legenda("Uma folha que sobe", "Aparece uma vez, depois do primeiro acesso.") });
    }
  };

  function versao(v) { return function (c) { var cena = cenaDe(c); return /^tel-/.test(cena) ? v.tel(c, cena) : v.pc(c, cena); }; }
  Proto.tela(TELA, {
    titulo: "Celular · no computador e no aparelho",
    recomendada: "a",
    cenas: CENAS.map(function (x) { return x[0]; }),
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Uma página que acompanha", porque: "Três passos que se fecham sozinhos, o QR ali mesmo e os aparelhos embaixo. Fica ligado até você desligar, e o celular já diz o que só se faz no computador.", render: versao(A) },
      b: { nome: "O celular pede, o computador responde", porque: "Nada para ler com a câmera nem digitar: o celular pede para entrar e você aperta no computador o número que está nele. O que não dá para fazer na rua fica separado para a volta.", render: versao(Bv) },
      c: { nome: "Os dois lado a lado", porque: "Um assistente com uma coisa por vez e, ao lado, como o celular deve estar. O ícone vem primeiro, e o celular ganha uma página Hoje só dele.", render: versao(C) },
      d: { nome: "Aberto por um tempo", porque: "Você abre antes de sair e ela fecha sozinha; cada celular tem um passe com prazo. O mais fechado dos quatro, e o que mais pede de você.", render: versao(D) }
    }
  });
})();
