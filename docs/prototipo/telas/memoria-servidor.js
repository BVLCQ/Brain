// Configurações › Memória: usar um servidor de memória que não é o do Brain (prefixo ms; palavras do dono, 2026-12-31:
// "Quero poder usar um servidor de memória fora do computador"; muda a P-03). Rota: #/memoria-servidor/<cena>; o que se faz nela fica só na
// memória da página, e recarregar volta à cena. A chave digitada nunca é guardada nem desenhada de volta.
// As frases, as regras do endereço e os resultados do teste são os mesmos nas quatro; muda onde a escolha fica e como os dois se comparam.
(function () {
  "use strict";
  var e = Proto.esc, TELA = "memoria-servidor", I = APP.icone, LONGE = "https://memoria.forno-demo.example", PERTO = "http://padaria.local:8888";
  var S, CENA = null, SEQ = 0, SOLTO = false;
  Object.assign(window.DADOS_INICIAIS, { ms_docs: [312] });
  (window.LISTAS_ESVAZIAVEIS = window.LISTAS_ESVAZIAVEIS || []).push("ms_docs");

  // lugar, host, chave, saude: o que está salvo. aberto, end, nova, teste, passo: o que ele está fazendo. resp: o que o servidor de mentira responde.
  function preparar(cena) {
    SEQ++;
    S = { lugar: "aqui", host: "", chave: false, saude: "ok", mandados: null, aberto: false, sub: false, end: "", nova: "", teste: null, tocado: false, passo: 1, resp: "ok" };
    function salvo() { S.lugar = "fora"; S.host = S.end = LONGE; S.chave = true; S.sub = true; }
    function digitado(t) { S.aberto = S.sub = true; S.end = LONGE; S.nova = "chave"; S.teste = t; S.passo = 2; if (t !== "ok") S.resp = t; }
    if (cena === "escolher") S.aberto = S.sub = true;
    if (cena === "testado") { digitado("ok"); S.passo = 3; }
    if (cena === "recusada") digitado("chave");
    if (cena === "sem-resposta") digitado("sem");
    if (cena === "enchendo") { salvo(); S.mandados = 96; }
    if (cena === "fora") salvo();
    if (cena === "trocar") { salvo(); S.aberto = true; S.end = PERTO; S.passo = 2; }
    if (cena === "caiu") { salvo(); S.saude = "sem"; }
  }

  // ---------- o endereço: as regras de Outbound::Destination ----------
  function ler(texto) {
    var t = String(texto || "").trim(); if (!t) return { vazio: true, erro: "Escreva o endereço do servidor." };
    if (/^https?:\/\/[^/]*@/i.test(t)) return { erro: "Tire o usuário e a senha do endereço: a chave vai no campo dela." };
    var m = /^(https?):\/\/(\[[0-9a-f:.]+\]|[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?)(:\d{1,5})?(\/[^\s?#]*)?$/i.exec(t);
    if (!m) return { erro: /^https?:\/\//i.test(t) ? "Este endereço não está certo. Ele é como " + LONGE + "." : "Comece o endereço com https://." };
    var h = m[2].toLowerCase(), aqui = h === "localhost" || h === "[::1]" || /^127(\.\d{1,3}){3}$/.test(h);
    var rede = !aqui && (/\.local$/.test(h) || /^(10(\.\d{1,3}){3}|192\.168(\.\d{1,3}){2}|172\.(1[6-9]|2\d|3[01])(\.\d{1,3}){2}|169\.254(\.\d{1,3}){2}|\[f[cd][0-9a-f:]*\]|\[fe[89ab][0-9a-f:]*\])$/.test(h));
    var aberto = m[1].toLowerCase() === "http";
    if (aberto && !aqui && !rede) return { erro: "Este servidor fica fora da sua rede: o endereço precisa começar com https://." };
    return { host: h + (m[3] || ""), origem: (m[1] + "://" + m[2] + (m[3] || "")).toLowerCase(), aqui: aqui, rede: rede, aberto: aberto };
  }
  function salvo() { return ler(S.host); }
  // Mudar o endereço apaga a chave de antes (spec/05 §3): só vale a que ele colar agora.
  function mudou() { var d = ler(S.end); return !!S.host && !d.erro && d.origem !== salvo().origem; }
  function temChave() { return !!S.nova || (S.chave && !mudou() && S.lugar === "fora"); }
  function docs(c) { var x = (c || { estado: Proto.estado }).estado; return novo(x) ? 0 : (x.ms_docs || [])[0] || 0; }
  function novo(s) { return !!(s.sessao && s.sessao.pessoa_id === "primeira-vez"); }
  function nDocs(n) { return n === 1 ? "1 documento" : n + " documentos"; }

  // ---------- peças ----------
  var ESTILO = "<style>.ms-op{border-width:2px}.ms-abas{scrollbar-width:none}.ms-tab td,.ms-tab th{vertical-align:top}.ms-op p,.ms-op+.ms-op p{flex-grow:0}</style>";
  function botao(txt, clique, cl, k, extra) { return '<button type="button" class="btn btn-sm text-sm ' + (cl || "btn-plano") + '" onclick="MS.' + clique + '"' + (k ? APP.tecla(k) + ' title="' + e(txt) + " (" + (k === "Escape" ? "Esc" : k) + ')"' : "") + (extra || "") + ">" + e(txt) + "</button>"; }
  function cartao(titulo, corpo, cl, id) { return '<section class="card border border-base-300 bg-base-100 ' + (cl || "") + '"' + (id ? ' id="' + id + '"' : "") + '><div class="card-body gap-3">' + (titulo ? '<h2 class="text-lg font-semibold">' + e(titulo) + "</h2>" : "") + corpo + "</div></section>"; }
  function mudo(t) { return '<p class="text-xs text-muted">' + t + "</p>"; }
  function lista(l) { return '<ul class="flex list-disc flex-col gap-1 pl-4 text-sm">' + l.map(function (x) { return "<li>" + x + "</li>"; }).join("") + "</ul>"; }
  function selo(cor, t) { return '<span class="badge badge-soft badge-' + cor + ' badge-sm text-xs whitespace-nowrap">' + e(t) + "</span>"; }
  function mentira(rotulo, ops, atual, fn) {
    return '<div class="ms-mentira flex w-fit max-w-full flex-wrap items-center gap-1 rounded-field border border-dashed border-base-content/30 px-2 py-1 text-xs text-muted" role="group" aria-label="Só no protótipo">' + e(rotulo) + ops.map(function (o) { return '<button type="button" class="btn btn-xs text-xs ' + (o[0] === atual ? "btn-neutral" : "btn-ghost") + '" aria-pressed="' + (o[0] === atual) + '" onclick="MS.' + fn + "('" + o[0] + "')\">" + e(o[1]) + "</button>"; }).join("") + "</div>";
  }

  var LINHAS = [
    ["Onde ficam os textos", "neste computador", "no outro servidor, e quem cuida dele consegue ler"],
    ["Quem instala, atualiza e conserta", "o Brain", "você, ou quem cuida de lá"],
    ["Se ele parar", "“Reparar” conserta daqui", "o Brain avisa e espera; os registros seguem respondendo"],
    ["Modo e provedores", "você escolhe aqui", "são os de lá, e o Brain não vê para quem ele manda"],
    ["Sem internet", "funciona", "não responde, se ele ficar fora da sua rede"],
    ["Peso neste computador", "o servidor roda aqui e ocupa memória e disco", "quase nenhum"]
  ];
  function tabela(linhas) {
    return '<div class="overflow-x-auto"><table class="ms-tab table table-sm"><thead class="text-muted max-[899.98px]:hidden"><tr><th></th><th class="text-sm">Neste computador</th><th class="text-sm">Em outro servidor</th></tr></thead><tbody>' + linhas.map(function (l) {
      return '<tr class="max-[899.98px]:flex max-[899.98px]:flex-col"><th class="text-sm font-semibold">' + e(l[0]) + '</th><td class="text-sm max-[899.98px]:py-1"><span class="app-estreito text-muted">Neste computador: </span>' + e(l[1]) + '</td><td class="text-sm max-[899.98px]:py-1"><span class="app-estreito text-muted">Em outro servidor: </span>' + e(l[2]) + "</td></tr>";
    }).join("") + "</tbody></table></div>";
  }

  // O que vai para lá, dito antes de salvar.
  function oQueMuda(c) {
    var d = ler(S.end), nome = d.host ? "<b>" + e(d.host) + "</b>" : "o outro servidor", n = docs(c), fica = [];
    var saida = d.aqui ? '<p class="text-sm">Este endereço é deste computador: por ele, nada sai daqui.</p>' :
      '<p class="text-sm font-semibold">O que passa a ir para ' + (d.host ? e(d.host) : "ele") + (d.rede ? ", outro computador da sua rede" : "") + ":</p>" +
      lista(["o texto dos seus documentos, das decisões e das conquistas, com os nomes das pessoas e dos projetos;", "cada pergunta que você ou o seu agente fizer à memória, com os outros nomes das pessoas citadas nela;", "cada mensagem que você, ou o Brain, manda a um agente conectado, sobre qualquer assunto, mesmo fora do Brain: a cada uma, ele pergunta à memória;", "o nome da pessoa, do objetivo, do projeto ou da decisão, quando você ou o seu agente abre a página ou o resumo."]) +
      '<p class="text-sm">Quem cuida daquele servidor consegue ler tudo isso, e pode mandar para outros, como um modelo de IA, sem o Brain ver.</p>' +
      (d.aberto ? '<p class="text-sm">O endereço começa com http, sem o “s”: quem estiver na sua rede consegue ler o que passa, a chave também.</p>' : "");
    fica.push(n ? "A memória é enchida de novo lá, com o que o Brain guarda: " + nDocs(n) + ". O que só o servidor de antes concluiu não vai junto." : "O Brain ainda não tem documentos para mandar: eles vão conforme chegarem.");
    fica.push("O Brain não instala, não atualiza, não conserta e não desliga esse servidor: ele não é do Brain.");
    if (S.lugar === "fora" && mudou()) fica.push("O que já foi para <b>" + e(salvo().host) + "</b> continua lá, até alguém apagar.");
    fica.push(novo(c ? c.estado : Proto.estado) ? "Neste computador nada precisa ser instalado, e você pode instalar depois." : "O servidor deste computador fica como está, e você pode voltar para ele quando quiser.");
    return '<div class="flex flex-col gap-2 rounded-box border border-warning/60 bg-base-200 p-3" data-oque>' + saida + '<p class="text-sm font-semibold">E o que muda:</p>' + lista(fica) + "</div>";
  }

  // ---------- endereço, chave, teste ----------
  function notaEnd() {
    var d = ler(S.end);
    if (S.tocado && d.erro) return '<p class="text-xs text-error" role="alert">' + e(d.erro) + "</p>";
    if (d.aberto && d.rede) return mudo("Na sua rede o http é aceito. Fora dela, só https.");
    return mudo("Começa com https://. Sem o “s”, só neste computador ou na sua rede.");
  }
  function notaChave() {
    if (S.lugar === "fora" && S.chave && mudou()) return '<p class="text-xs text-warning" data-chave-apagada>O endereço mudou: ao salvar, a chave de ' + e(salvo().host) + " é apagada e não volta. Cole a do novo servidor.</p>";
    if (S.lugar === "fora" && S.chave && !S.nova) return mudo(selo("success", "definida") + " Deixe vazio para continuar com ela.");
    return mudo((S.nova ? selo("info", "digitada agora") + " " : selo("warning", "ausente") + " ") + "Ela nunca aparece aqui depois de salva. Num servidor sem chave, quem souber o endereço lê o que está lá.");
  }
  function resultado() {
    var t = S.teste, d = ler(S.end); if (!t) return mudo("O teste só pergunta se ele responde e aceita a chave. Nada seu vai junto.");
    if (t === "indo") return '<p class="flex items-center gap-2 text-sm" role="status"><span class="loading loading-spinner loading-sm"></span>Perguntando a ' + e(d.host) + "…</p>";
    if (t === "ok") return '<div class="alert alert-soft ' + (temChave() ? "alert-success" : "alert-warning") + ' py-2 text-sm" role="status">' + (temChave() ? "✓ Funciona. " + e(d.host) + " respondeu, aceitou a chave e é de uma versão que este Brain entende." : "⚠ " + e(d.host) + " respondeu sem pedir chave: quem souber o endereço lê o que você mandar.") + "</div>";
    return '<div class="alert alert-soft alert-error py-2 text-sm" role="alert">' + (t === "chave" ? e(d.host) + " respondeu, mas " + (temChave() ? "recusou a chave. Confira se ela é deste servidor e cole de novo." : "pede uma chave. Cole a dele no campo acima.") : e(d.host) + " não respondeu em 10 segundos. Confira o endereço e se aquele servidor está ligado.") + " Nada foi salvo.</div>";
  }
  function teste() {
    return '<div class="flex flex-col gap-2"><div class="flex flex-wrap items-center gap-2">' + botao("Testar", "testar()", S.teste === "ok" ? "btn-plano" : "btn-primary", "t", ' data-foco="testar"') +
      mentira("Protótipo: ao testar, ele", [["ok", "funciona"], ["chave", "recusa a chave"], ["sem", "não responde"]], S.resp, "responder") + "</div>" + resultado() + "</div>";
  }
  function usar(outro) {
    var ok = S.teste === "ok";
    return '<div class="flex flex-wrap items-center gap-2"><button type="button" class="btn btn-sm btn-primary text-sm" data-foco="usar"' + (ok ? APP.tecla("g") + ' title="Usar este servidor (g)" onclick="MS.usar()"' : " disabled") + ">Usar este servidor</button>" + (outro || botao("Cancelar", "fechar()", "btn-ghost", "Escape")) +
      '<span class="text-xs text-muted">' + (ok ? "Usar já é o seu de acordo com o envio; fica registrado em Privacidade." : "Liga depois que o teste funcionar.") + "</span></div>";
  }
  function campos() {
    return '<div class="grid gap-3 sm:grid-cols-2"><div class="flex flex-col gap-1"><label class="text-sm font-semibold" for="ms-end">Endereço do servidor</label><input id="ms-end" data-foco="end" class="input input-sm w-full text-sm" type="url" inputmode="url" autocomplete="off" spellcheck="false" maxlength="2000" placeholder="' + LONGE + '" value="' + e(S.end) + '" aria-describedby="ms-n-end" oninput="MS.digitar(this)" onchange="MS.sair()" onkeydown="MS.enter(event)"><div id="ms-n-end">' + notaEnd() + "</div></div>" +
      '<div class="flex flex-col gap-1"><label class="text-sm font-semibold" for="ms-chave">Chave dele</label><input id="ms-chave" data-foco="chave" class="input input-sm w-full text-sm" type="password" autocomplete="off" maxlength="4000" placeholder="' + (S.nova ? "digitada agora" : "cole a chave") + '" aria-describedby="ms-n-chave" oninput="MS.digitar(this)" onkeydown="MS.enter(event)"><div id="ms-n-chave">' + notaChave() + "</div></div></div>";
  }
  // O que se redesenha enquanto ele digita: os campos ficam como estão. `partes` diz o que cada versão mostra embaixo deles.
  var PARTES = {
    a: function (c) { return teste() + oQueMuda(c) + usar(); }, b: function (c) { return teste() + oQueMuda(c) + usar(); },
    c: function () { return teste() + '<div class="flex flex-wrap items-center gap-2"><button type="button" class="btn btn-sm btn-primary text-sm" data-foco="seguir"' + (S.teste === "ok" ? APP.tecla("i") + ' onclick="MS.passo(3)"' : " disabled") + ">Continuar</button>" + botao("Voltar", "passo(1)", "btn-ghost", "v") + botao("Cancelar", "fechar()", "btn-ghost", "Escape") + (S.teste === "ok" ? "" : '<span class="text-xs text-muted">Continuar liga depois que o teste funcionar.</span>') + "</div>"; }
  };
  PARTES.d = PARTES.a;
  function formulario(alt, c) { return '<div class="flex flex-col gap-4" data-form>' + campos() + '<div id="ms-depois" class="flex flex-col gap-4">' + PARTES[alt](c) + "</div></div>"; }

  // ---------- o que está em uso ----------
  function situacao() { return S.lugar === "aqui" ? "aqui" : S.saude !== "ok" ? S.saude : S.mandados != null ? "enchendo" : "ok"; }
  function enche() {
    var n = docs(); return S.mandados == null ? "" : '<div class="flex flex-col gap-1" role="status"><p class="text-sm">Enchendo a memória de lá: ' + S.mandados + " de " + nDocs(n) + '. Até acabar, as respostas vêm dos registros e do que já chegou.</p><progress class="progress progress-primary w-full" value="' + S.mandados + '" max="' + n + '"></progress></div>';
  }
  function emUso() {
    var s = situacao(), h = "<b>" + e(salvo().host || "") + "</b>";
    var selos = { ok: selo("success", "no ar"), enchendo: selo("info", "enchendo"), sem: selo("error", "não responde") };
    return '<p class="flex flex-wrap items-center gap-2 text-sm">' + h + selos[s] + '<span class="text-muted">chave ' + (S.chave ? "definida" : "ausente") + "</span></p>" + '<div data-enche>' + enche() + "</div>";
  }
  function acoesDeFora() {
    return '<div class="flex flex-wrap items-center gap-2">' + botao("Testar de novo", "retestar()", "btn-plano", "t", ' data-foco="retestar"') + botao("Trocar endereço ou chave", "abrir()", "btn-plano", "o", ' data-foco="abrir"') + botao("Voltar para o deste computador…", "voltar()", "btn-ghost", "h", ' data-foco="voltar"') + "</div>" +
      mentira("Protótipo: agora ele", [["ok", "responde"], ["sem", "não responde"]], S.saude, "cair");
  }
  function aviso(alt) {
    if (situacao() !== "sem") return "";
    return '<div class="alert alert-soft alert-error mb-4 items-start text-sm" role="alert"><div class="flex flex-col gap-2"><p><b>' + e(salvo().host) + ' não responde desde 14:02.</b> As respostas vêm só dos seus registros. 3 documentos novos esperam aqui e vão quando ele voltar. O Brain não tem como consertar esse servidor: fale com quem cuida dele.</p><div class="flex flex-wrap gap-2">' + (alt === "b" || alt === "c" ? botao("Testar de novo", "retestar()", "btn-plano", "t") + botao("Voltar para o deste computador…", "voltar()", "btn-plano", "h") : "") + "</div></div></div>";
  }
  function dialogoVolta() {
    var n = docs(), instalado = !novo(Proto.estado);
    return '<dialog id="ms-volta" class="modal" data-teclas aria-labelledby="ms-volta-t"><div class="modal-box flex flex-col gap-3"><h2 id="ms-volta-t" class="text-lg font-semibold">Voltar para o servidor deste computador?</h2>' + lista([
      instalado ? "Ele está como você deixou. O Brain manda só o que mudou desde então" + (n ? ": 14 documentos." : ".") : "A memória ainda não foi instalada neste computador: depois de voltar, o Brain oferece a instalação.",
      "O Brain para de falar com <b>" + e(salvo().host || "") + "</b> e apaga a chave dele daqui. Para usar de novo, você cola a chave outra vez.",
      "<b>O que já foi para lá continua lá.</b> Quem apaga é quem cuida daquele servidor."]) +
      '<div class="flex flex-wrap justify-end gap-2">' + botao("Ficar como está", "fecharVolta()", "btn-ghost") + botao("Voltar para este computador", "voltei()", "btn-primary", "g") + '</div></div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
  }

  // ---------- o resto da página Memória, resumido ----------
  function quadros(c, trocar) {
    var s = situacao(), n = docs(c), fora = S.lugar === "fora", sem = novo(c.estado) && !fora;
    var srv = fora ? { ok: ["no ar", "em " + salvo().host], enchendo: ["enchendo", "em " + salvo().host], sem: ["não responde", salvo().host + ", desde 14:02"] }[s] : sem ? ["não instalado", "a Configuração guiada instala"] : ["no ar", "neste computador"];
    var l = [["Modo", fora ? "ligada" : "embed", fora ? "o modo é o do outro servidor" : "acha pelo sentido, sem modelo de IA"], ["Documentos", n || "nenhum", n ? "284 na memória · 28 no conhecimento" : "o que o Brain guarda nos bancos aparece aqui"],
      ["Custo do mês", fora ? "—" : "US$ 0,00", fora ? "quem paga é quem cuida de lá" : "nada roda fora"], ["Servidor", srv[0], srv[1]]];
    return '<section class="mb-4 grid grid-cols-2 rounded-box border border-base-300 bg-base-100 xl:grid-cols-4" aria-label="Os quatro números da memória">' + l.map(function (x, i) {
      return '<div class="flex min-w-0 flex-col gap-0.5 p-4"><span class="text-xs text-muted">' + e(x[0]) + '</span><span class="text-xl font-bold' + (x[1] === "não responde" ? " text-error" : "") + '">' + e(x[1]) + '</span><span class="text-xs wrap-anywhere text-muted">' + e(x[2]) + "</span>" + (i === 3 && trocar ? '<span class="mt-1">' + trocar + "</span>" : "") + "</div>";
    }).join("") + "</section>";
  }
  function miudo() { return ' data-acao="app_so"'; }
  function resto(c, servidor) {
    var fora = S.lugar === "fora", h = e(salvo().host || ""), d = salvo(), n = docs(c);
    var modo = fora ? cartao("Modo e provedores", '<p class="text-sm">São os do outro servidor: quem cuida dele escolhe. Os que você tinha neste computador ficam guardados e voltam junto com ele.</p><div><button type="button" class="btn btn-plano btn-sm text-sm"' + miudo() + ">Desligar a memória</button></div>") :
      cartao("Modo", '<div class="grid gap-3 sm:grid-cols-3">' + [["nenhuma", "nada sai: a recuperação usa busca, documento e original"], ["embed", "nada sai: os vetores ficam nesta máquina"], ["completa", "o texto dos seus registros vai ao modelo de IA escolhido, com a sua chave"]].map(function (m) {
        return '<div class="rounded-box border-2 p-3 ' + (m[0] === "embed" ? "border-primary" : "border-base-300") + '"><p class="font-semibold">' + m[0] + (m[0] === "embed" ? ' <span class="badge badge-sm badge-primary text-xs">atual</span>' : "") + '</p><p class="text-sm text-muted">' + m[1] + "</p></div>";
      }).join("") + "</div>") + cartao("Provedores", '<p class="text-sm">Vetores: nesta máquina (LM Studio). Modelo de IA, reordenação e decisor: desligados.</p>');
    var sai = cartao("O que sai da máquina", fora && !d.aqui ? lista(["Para <b>" + h + "</b>" + (d.rede ? ", outro computador da sua rede" : "") + ": o texto dos documentos, das decisões e das conquistas, com os nomes das pessoas e dos projetos; cada pergunta feita à memória; cada mensagem que você, ou o Brain, manda a um agente conectado, sobre qualquer assunto; e o nome da pessoa, do objetivo, do projeto ou da decisão que você ou o seu agente abre.", "De lá para outros: o Brain não tem como saber. Pergunte a quem cuida dele."]) : '<p class="text-sm text-muted">Nada da memória sai desta máquina.</p>');
    var bancos = cartao("Bancos", '<p class="text-sm"><b>Memória</b> <span class="text-muted">conversas, decisões e conquistas · ' + (n ? 284 : 0) + '</span></p><p class="text-sm"><b>Conhecimento</b> <span class="text-muted">documentos de referência · ' + (n ? 28 : 0) + '</span></p><div class="flex flex-wrap gap-2"><button type="button" class="btn btn-plano btn-sm text-sm"' + miudo() + '>Sincronizar agora</button><button type="button" class="btn btn-ghost btn-sm text-sm"' + miudo() + ">Reconstruir…</button></div>", "min-w-0");
    var srv = cartao("Servidor", (servidor || "") + (fora ? mudo("“Reparar” e “Atualizar” não aparecem: esse servidor não é do Brain. O deste computador está como você deixou.") :
      '<div class="flex flex-wrap gap-2"><button type="button" class="btn btn-plano btn-sm text-sm"' + miudo() + '>Reparar</button><button type="button" class="btn btn-ghost btn-sm text-sm"' + miudo() + ">Atualizar</button></div>"), "min-w-0", "ms-servidor");
    return '<div class="flex flex-col gap-4">' + modo + sai + '<div class="grid items-start gap-4 xl:grid-cols-2">' + bancos + srv + "</div></div>";
  }

  // ---------- as quatro versões ----------
  function linhaServidor(c, abrir) {
    return S.lugar === "fora" ? emUso() + acoesDeFora() : '<div class="flex flex-wrap items-center gap-2"><p class="min-w-40 flex-1 text-sm"><b>Neste computador</b> <span class="text-muted">· ' + (novo(c.estado) ? "ainda não instalado" : "no ar, cuidado pelo Brain") + "</span></p>" + botao(abrir, "abrir()", "btn-plano", "o", ' data-foco="abrir"') + "</div>";
  }
  function a(c) {
    var fora = S.lugar === "fora";
    function op(lado, titulo, atual, pe) {
      var i = lado === "aqui" ? 1 : 2, vendo = !atual && lado === "fora" && S.aberto;
      return '<div class="ms-op flex flex-col gap-2 rounded-box p-4 ' + (atual ? "border-primary" : vendo ? "border-dashed border-primary" : "border-base-300") + '" data-lugar="' + lado + '"><p class="flex grow-0 flex-wrap items-center gap-2 font-semibold">' + titulo + (atual ? '<span class="badge badge-sm badge-primary text-xs">em uso</span>' : "") + '</p><dl class="flex flex-1 flex-col gap-1 text-sm">' + LINHAS.slice(0, 4).map(function (l) { return '<div><dt class="inline text-muted">' + e(l[0]) + ': </dt><dd class="inline">' + e(l[i]) + "</dd></div>"; }).join("") + "</dl>" + pe + "</div>";
    }
    var topo = '<section class="card mb-4 border border-base-300 bg-base-100" aria-labelledby="ms-onde"><div class="card-body gap-3"><h2 id="ms-onde" class="text-lg font-semibold">Onde a memória fica</h2><div class="grid gap-3 md:grid-cols-2">' +
      op("aqui", "Neste computador", !fora, fora ? "<div>" + botao("Voltar para este…", "voltar()", "btn-plano", "h", ' data-foco="voltar"') + "</div>" : mudo(novo(c.estado) ? "Ainda não instalado. A Configuração guiada instala." : "No ar.")) +
      op("fora", "Em outro servidor", fora, fora ? emUso() + (S.aberto ? "" : '<div class="flex flex-wrap gap-2">' + botao("Testar de novo", "retestar()", "btn-plano", "t", ' data-foco="retestar"') + botao("Trocar endereço ou chave", "abrir()", "btn-plano", "o", ' data-foco="abrir"') + "</div>") + mentira("Protótipo: agora ele", [["ok", "responde"], ["sem", "não responde"]], S.saude, "cair") : S.aberto ? mudo("Preencha abaixo. Nada muda até você usar.") : "<div>" + botao("Usar outro servidor…", "abrir()", "btn-plano", "o", ' data-foco="abrir"') + "</div>") +
      "</div>" + (S.aberto ? '<div class="border-t border-base-300 pt-4">' + formulario("a", c) + "</div>" : "") + "</div></section>";
    return aviso("a") + topo + quadros(c) + resto(c);
  }
  function b(c) {
    var j = !S.aberto ? "" : '<dialog id="ms-janela" class="modal" data-teclas aria-labelledby="ms-janela-t"><div class="modal-box flex max-w-2xl flex-col gap-4"><h2 id="ms-janela-t" class="text-lg font-semibold">' + (S.lugar === "fora" ? "Trocar endereço ou chave" : "Usar outro servidor de memória") + "</h2>" + formulario("b", c) + "</div></dialog>";
    return aviso("b") + quadros(c) + resto(c, linhaServidor(c, "Trocar…")) + j;
  }
  function c3(c) {
    var ver = '<button type="button" class="link text-xs" data-foco="abrir" onclick="MS.abrir()"' + APP.tecla("o") + ">" + (S.lugar === "fora" ? "Trocar endereço ou chave" : "Usar outro servidor…") + "</button>";
    if (!S.aberto) return aviso("c") + quadros(c, ver) + resto(c, S.lugar === "fora" ? emUso() + acoesDeFora().replace(APP.tecla("o"), "") : "<p class=\"text-sm\"><b>Neste computador</b> <span class=\"text-muted\">· " + (novo(c.estado) ? "ainda não instalado" : "no ar, cuidado pelo Brain") + "</span></p>");
    var nomes = ["O que muda", "Endereço, chave e teste", "Conferir e usar"], corpo;
    if (S.passo === 1) corpo = '<p class="text-sm">Hoje a memória fica ' + (S.lugar === "fora" ? "em <b>" + e(salvo().host) + "</b>" : "neste computador, e o Brain cuida dela") + ". Compare antes de seguir.</p>" + tabela(LINHAS) + '<div class="flex flex-wrap gap-2">' + botao("Continuar", "passo(2)", "btn-primary", "i", ' data-foco="seguir"') + botao("Cancelar", "fechar()", "btn-ghost", "Escape") + "</div>";
    else if (S.passo === 2) corpo = formulario("c", c);
    else corpo = '<dl class="grid gap-x-4 gap-y-1 text-sm sm:grid-cols-[auto_1fr]"><dt class="text-muted">Endereço</dt><dd class="font-semibold wrap-anywhere">' + e(S.end) + '</dd><dt class="text-muted">Chave</dt><dd>' + (temChave() ? "definida" : "ausente") + '</dd><dt class="text-muted">Teste</dt><dd>✓ funcionou agora</dd></dl>' + oQueMuda(c) + usar(botao("Voltar", "passo(2)", "btn-ghost", "v") + botao("Cancelar", "fechar()", "btn-ghost", "Escape"));
    return cartao("", '<ol class="flex flex-wrap items-center gap-x-4 gap-y-1 text-sm">' + nomes.map(function (n, i) { var at = i + 1 === S.passo; return '<li class="flex items-center gap-2 ' + (at ? "font-semibold" : "text-muted") + '"' + (at ? ' aria-current="step"' : "") + '><span class="flex size-6 items-center justify-center rounded-full text-xs ' + (at ? "bg-primary text-primary-content" : "bg-neutral text-neutral-content") + '">' + (i + 1 < S.passo ? "✓" : i + 1) + "</span>" + e(n) + "</li>"; }).join("") + '</ol><h2 class="text-lg font-semibold">' + e(nomes[S.passo - 1]) + "</h2>" + corpo);
  }
  function d(c) {
    if (!S.sub) return aviso("d") + '<button type="button" class="mb-4 flex w-full cursor-pointer items-center gap-3 rounded-box border border-base-300 bg-base-100 p-4 text-left hover:border-base-content/50" data-foco="pagina" onclick="MS.pagina(true)"' + APP.tecla("o") + '><span class="flex-1"><span class="block font-semibold">Servidor de memória</span><span class="block text-sm text-muted">' + (S.lugar === "fora" ? "em " + e(salvo().host) : "neste computador" + (novo(c.estado) ? ", ainda não instalado" : ", no ar")) + "</span></span>" + I("chevron-right", "size-5 text-muted") + "</button>" + quadros(c) + resto(c);
    var fora = S.lugar === "fora";
    return aviso("d") + cartao("Em uso agora", linhaServidor(c, "Usar outro servidor…").replace(S.aberto ? /<button[^>]*data-foco="abrir"[^>]*>[^<]*<\/button>/ : "\u0000", ""), "mb-4") +
      (S.aberto ? cartao(fora ? "Trocar endereço ou chave" : "O outro servidor", formulario("d", c), "mb-4") : "") + cartao("Os dois, lado a lado", tabela(LINHAS));
  }
  var CORPO = { a: a, b: b, c: c3, d: d };

  // ---------- a página ----------
  var SECOES = ["Visão geral", "Saúde", "Perfil", "Rotina", "Agentes", "Memória", "Fontes", "Repositórios", "Conexões", "Portas", "Celular", "Privacidade", "Backup", "Atualização e Novidades", "Aparência", "Atalhos", "Instância", "Extensões"];
  function secoes(cl, dentro) { return '<ul class="' + cl + '">' + SECOES.map(function (s) { var at = s === "Memória"; return '<li><a class="' + dentro + (at ? " menu-active" : "") + '"' + (at ? ' aria-current="page" href="#/' + TELA + '" data-ir="#/' + TELA + '"' : ' href="#/' + TELA + '" data-acao="app_so"') + ">" + e(s) + "</a></li>"; }).join("") + "</ul>"; }
  function pagina(alt) {
    return function (c) {
      var p = c.params[0] || "aqui"; if (!S || p !== CENA) { CENA = p; preparar(p); }
      var sub = alt === "d" && S.sub, cab = sub ? '<button type="button" class="btn btn-ghost btn-sm mb-1 -ml-3 text-sm" data-foco="subir" onclick="MS.pagina(false)"' + (S.aberto ? "" : APP.tecla("Escape")) + ">" + I("chevron-left", "size-4") + "Memória</button>" + APP.cabecalho("Servidor de memória", "Onde a memória fica: neste computador ou em outro servidor.") :
        APP.cabecalho("Memória", "Como a memória roda, o que cada parte usa e o que sai da máquina.");
      return APP.pagina(c, { tela: TELA, alt: alt, fica: "memoria-" + sub, topo: APP.barraDoCelular(sub ? "Servidor de memória" : "Memória"),
        lateral: APP.menuPrincipal("configuracoes", function (id) { return id === "configuracoes" ? "#/" + TELA : id === "documentos" ? "#/documentos-navegar" : "#/" + id; }).replace("memória sem provedor ligado", { aqui: novo(c.estado) ? "memória não instalada" : "memória no ar", ok: "memória no ar, em outro servidor", enchendo: "memória enchendo, em outro servidor", sem: "memória não responde" }[situacao()]).replace("status-warning", situacao() === "sem" ? "status-error" : novo(c.estado) && S.lugar === "aqui" ? "status-warning" : "status-success"),
        conteudo: ESTILO + (c.query.limpo ? "<style>.ms-mentira{display:none}</style>" : "") + '<div class="flex gap-6"><nav class="app-largo w-56 flex-none" aria-label="Configurações"><div class="rounded-box border border-base-300 bg-base-100">' + secoes("menu menu-sm w-full", "text-sm") + '</div></nav><div class="min-w-0 flex-1"><nav class="app-estreito ms-abas -mx-4 mb-4 overflow-x-auto px-4" aria-label="Configurações" data-abas>' + secoes("menu menu-horizontal menu-sm w-max flex-nowrap p-0", "text-sm whitespace-nowrap") + "</nav>" + cab + CORPO[alt](c) + dialogoVolta() + "</div></div>" });
    };
  }

  // ---------- o que os controles fazem ----------
  function versao() { return Proto.alternativaDe(Proto.telas[TELA], Proto.rota().query); }
  function aqui() { return Proto.rota().tela === TELA; }
  function $(id) { return document.getElementById(id); }
  function parte() { if (!$("ms-depois")) return; var f = document.activeElement && document.activeElement.dataset.foco; $("ms-n-end").innerHTML = notaEnd(); $("ms-n-chave").innerHTML = notaChave(); $("ms-depois").innerHTML = PARTES[versao()]({ estado: Proto.estado }); var x = f && !$("ms-depois").contains(document.activeElement) && $("ms-depois").querySelector('[data-foco="' + f + '"]'); if (x) x.focus(); }
  function focar(f) { var x = document.querySelector('#tela [data-foco="' + f + '"]'); if (x) x.focus(); }
  function encher() {
    var meu = ++SEQ;
    (function passo() {
      if (meu !== SEQ || S.mandados == null) return;
      if (S.saude === "ok") S.mandados = Math.min(docs(), S.mandados + 26);
      if (S.mandados >= docs() && !document.querySelector("dialog[open]") && !S.aberto) { S.mandados = null; if (aqui()) { Proto.render(); Proto.aviso("A memória está inteira no outro servidor"); } return; }
      if (aqui()) document.querySelectorAll("[data-enche]").forEach(function (x) { x.innerHTML = enche(); });
      setTimeout(passo, 450);
    })();
  }
  window.MS = {
    abrir: function () { S.aberto = true; S.sub = true; S.passo = S.lugar === "fora" ? 2 : 1; S.end = S.host; S.nova = ""; S.teste = null; S.tocado = false; Proto.render(); if (versao() === "c") window.scrollTo(0, 0); focar(versao() === "c" && S.passo === 1 ? "seguir" : "end"); },
    fechar: function () { S.aberto = false; S.nova = ""; S.teste = null; S.end = S.host; Proto.render(); focar("abrir"); },
    pagina: function (v) { S.sub = v; S.aberto = false; Proto.render(); window.scrollTo(0, 0); focar(v ? "subir" : "pagina"); },
    passo: function (n) { S.passo = n; Proto.render(); window.scrollTo(0, 0); focar(n === 2 ? "end" : n === 3 ? "usar" : "seguir"); },
    digitar: function (campo) { if (campo.id === "ms-end") { S.end = campo.value; S.tocado = false; } else S.nova = campo.value; S.teste = null; SOLTO = true; parte(); },
    sair: function () { S.tocado = !!S.end.trim(); $("ms-n-end").innerHTML = notaEnd(); },
    enter: function (ev) { if (ev.key === "Enter" && !ev.metaKey && !ev.ctrlKey && !ev.isComposing) { ev.preventDefault(); MS.testar(); } },
    responder: function (r) { S.resp = r; S.teste = null; parte(); },
    testar: function () {
      var d = ler(S.end); S.tocado = true; if (d.erro) { S.teste = null; parte(); $("ms-end").focus(); return; }
      SOLTO = false; S.teste = "indo"; parte(); var end = S.end;
      setTimeout(function () { if (SOLTO || S.teste !== "indo" || S.end !== end) return; S.teste = S.resp; if (aqui()) parte(); }, 900);
    },
    usar: function () {
      if (S.teste !== "ok") return; var outro = S.lugar !== "fora" || mudou();
      S.chave = temChave(); S.host = S.end.trim(); S.lugar = "fora"; S.saude = "ok"; S.nova = ""; S.aberto = false; S.teste = null;
      if (outro && docs()) S.mandados = 0;
      Proto.render(); window.scrollTo(0, 0); Proto.aviso(outro ? "Em uso: " + salvo().host : "Chave trocada"); if (outro && docs()) encher();
    },
    retestar: function () { if (S.saude === "ok") Proto.aviso(salvo().host + " respondeu e aceitou a chave"); else Proto.aviso(salvo().host + " continua sem responder", "erro"); },
    cair: function (v) { S.saude = v; Proto.render(); if (v === "ok") Proto.aviso("Ele voltou: os 3 documentos que esperavam foram"); },
    voltar: function () { $("ms-volta").showModal(); },
    fecharVolta: function () { $("ms-volta").close(); },
    voltei: function () { SEQ++; $("ms-volta").close(); var h = S.host; preparar("aqui"); S.host = h; S.sub = true; Proto.render(); window.scrollTo(0, 0); Proto.aviso("A memória voltou para este computador"); }
  };
  var CHEGOU = false;
  function rolarAbas() { var ab = document.querySelector("[data-abas]"), at = ab && ab.querySelector(".menu-active"); if (at) ab.scrollLeft += at.getBoundingClientRect().left - 140; }
  var desenhar = Proto.render;
  Proto.render = function () {
    desenhar.apply(Proto, arguments); if (!aqui() || !document.querySelector) return;
    var j = $("ms-janela"); if (j && !j.open) { j.showModal(); j.addEventListener("cancel", function (ev) { ev.preventDefault(); MS.fechar(); }); }
    rolarAbas(); if (!CHEGOU) { CHEGOU = true; setTimeout(rolarAbas, 700); }   // na primeira vez, o estilo ainda está chegando
  };
  // ⌘↵ usa o servidor, como em todo formulário do app.
  document.addEventListener("keydown", function (ev) { if (ev.key === "Enter" && (ev.metaKey || ev.ctrlKey) && aqui() && S && S.aberto && S.teste === "ok" && (versao() !== "c" || S.passo === 3)) { ev.preventDefault(); MS.usar(); } });

  Proto.tela(TELA, {
    titulo: "Memória · usar outro servidor",
    recomendada: "a",
    cenas: ["escolher", "testado", "recusada", "sem-resposta", "enchendo", "fora", "trocar", "caiu"],
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Dois lugares, no topo", porque: "Melhor para: ver sempre onde seus textos ficam, com os dois lugares comparados e a volta a um clique. É o mesmo jeito dos cartões de Modo. Custa: ocupa o topo de Memória todo dia, por uma escolha que se faz uma vez.", render: pagina("a") },
      b: { nome: "Uma linha, com janela", porque: "Melhor para: deixar a página como é hoje; a troca abre numa janela, a partir do cartão Servidor. Custa: fica no fim da página, difícil de achar, e a janela diz o que muda, mas não põe os dois lado a lado.", render: pagina("b") },
      c: { nome: "Passo a passo", porque: "Melhor para: fazer uma coisa de cada vez, com calma: comparar, testar, conferir. Custa: três passos até para uma troca simples, e a comparação some depois do primeiro.", render: pagina("c") },
      d: { nome: "Uma página própria", porque: "Melhor para: ter espaço: o que está em uso, a troca e a comparação inteira num lugar só. Custa: um clique a mais para chegar, e mais uma página para existir; em Memória sobra só uma linha.", render: pagina("d") }
    }
  });
})();
