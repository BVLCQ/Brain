// Configurações: o menu das seções no lugar do menu principal (prefixo cm; issue 441, palavras do dono: "Quando acessar a
// página de Configurações, o menu de configs precisa substituir o menu principal, com um botão de "<" / voltar ali do lado de
// "Configurações""). Rotas: #/cfg-menu (Visão geral), #/cfg-menu/<seção>, #/cfg-menu/ir-<área> (fora de Configurações, com o
// menu principal) e, na D, #/cfg-menu/lista (no celular, a lista das seções). As seções são as de Nav::SETTINGS, na ordem e
// nos grupos dele; o miolo de cada uma é um resumo do que a padaria mostra hoje e não faz parte da escolha.
(function () {
  "use strict";
  var e = Proto.esc, TELA = "cfg-menu", I = APP.icone;
  var GRUPOS = [["voce", "Você e o Brain"], ["usa", "O que o Brain usa"], ["sai", "O que sai da máquina"], ["inst", "A instância"], ["ext", "Extensões"]];
  // id, nome, grupo, título, propósito, linhas [nome, valor], outras palavras que a procura entende
  var SECOES = [
    ["visao", "Visão geral", "", "Configurações", "O que está ligado, o que falta e onde fica cada ajuste.", [], "resumo configuração guiada"],
    ["saude", "Saúde", "voce", "Saúde", "2 checagens precisam de você. Cada uma tem o botão que conserta.", [["Agentes", "nenhum agente conectado: o Brain ainda não lê nada"], ["Porta do celular", "nenhum celular entra"], ["Em ordem", "15 checagens"]], "erro problema conserto suporte"],
    ["perfil", "Perfil", "voce", "Perfil", "Quem é você no trabalho. O agente lê isto para entender você; ele propõe mudanças e você aplica.", [["Nome", "Você (demo)"], ["Papel", "sócio-padeiro"], ["E-mail", "—"], ["Sobre você", "Sócio-padeiro de uma padaria artesanal de bairro que abre o segundo ponto."]], "nome áreas papel"],
    ["rotina", "Rotina", "voce", "Rotina e Auto-sync", "Seus turnos e os horários do Auto-sync, a rotina que roda sem ninguém olhando.", [["Turnos", "segunda a sexta, 04:00–11:00"], ["Auto-sync", "ligado"], ["Fuso", "sempre o desta máquina"]], "turnos horário auto-sync"],
    ["agentes", "Agentes", "usa", "Agentes", "O Brain encontra os agentes desta máquina e destaca; quem conecta é você.", [["Claude Code", "encontrado, falta conectar"], ["Codex", "encontrado, falta conectar"], ["Cursor", "não instalado"]], "claude codex conectar"],
    ["memoria", "Memória", "usa", "Memória", "Como a memória roda, o que cada parte usa e o que sai da máquina.", [["Modo", "acha pelo sentido, sem modelo de IA"], ["Documentos", "nenhum"], ["Provedor", "nenhum ligado"]], "chave provedor modelo"],
    ["fontes", "Fontes", "usa", "Fontes", "Só as fontes desta lista são lidas, e os repositórios que você acompanha em Repositórios.", [["Fontes", "nenhuma ainda: o agente não lê nada até você listar uma"]], "slack gmail reuniões ler"],
    ["repos", "Repositórios", "usa", "Repositórios", "Os repositórios desta máquina que o Brain acompanha como evidência de trabalho.", [["Acompanhados", "nenhum ainda"]], "git código"],
    ["conexoes", "Conexões", "usa", "Conexões", "As conexões com fora: o Google, pelo seu agente.", [["Google, pelo seu agente", "extensão desligada"]], "google agenda drive"],
    ["portas", "Portas", "sai", "Portas", "O que o Brain pode levar para fora ou copiar, porta por porta. Nenhuma funciona antes de você ligar.", [["Backup", "desligada"], ["Exportações", "ficam neste computador"]], "enviar exportar"],
    ["celular", "Celular", "sai", "Celular", "O Brain no seu celular, de onde você estiver, enquanto este computador estiver ligado.", [["Celulares autorizados", "nenhum"]], "telefone iphone android"],
    ["privacidade", "Privacidade", "sai", "Privacidade", "O que sai da máquina: para quê, para onde, quando e que tipo de dado.", [["Últimos 30 dias", "1 envio do Brain para fora"], ["Exportações", "na pasta de dados do Brain"]], "dados envio"],
    ["backup", "Backup", "inst", "Backup", "As cópias do Brain, toda semana e quando você pede, na pasta que você escolher.", [["Último backup", "nenhum ainda"], ["Toda semana", "desligado em Portas"], ["Cópias guardadas", "0 de 8"]], "cópia restaurar"],
    ["atualizacao", "Atualização e Novidades", "inst", "Atualização e Novidades", "", [["Instalada", "3.0.0"], ["Disponível", "nada novo"]], "versão"],
    ["aparencia", "Aparência", "inst", "Aparência", "Tema, teclas de número e o app.", [["Tema", "claro, em uso"], ["Teclas", "uma por página"], ["App", "abre no navegador"]], "tema escuro claro"],
    ["atalhos", "Atalhos", "inst", "Atalhos", "A tecla de número de cada página. O Brain dá uma a cada página e você muda qualquer uma.", [["1 a 7", "Início a Pessoas"], ["8", "“Encomendas”"], ["9", "livre"], ["0", "Configurações"]], "teclado tecla número"],
    ["instancia", "Instância", "inst", "Instância", "Onde o Brain roda e como sair dele.", [["Versão", "Brain 3.0.0"], ["Sistema", "macOS"], ["Processo", "um processo só"]], "desinstalar sistema"],
    ["extensoes", "Extensões", "ext", "Extensões", "Ligue só o que você usa. Ligar e desligar nunca apaga dados.", [["Ligadas", "3 de 14"], ["“Encomendas”", "ligada, feita com o seu agente"], ["Google", "desligada"], ["Slack", "desligada"]], "google slack jira loja instalar"]];
  var ATENCAO = [["saude", "2 checagens pedem atenção · 17 ao todo"], ["agentes", "nenhum agente conectado"], ["memoria", "nenhum provedor de memória ligado"], ["fontes", "nenhuma fonte: o agente ainda não lê nada"], ["repos", "nenhum repositório acompanhado"], ["backup", "nenhum backup ainda"]];

  // A página de onde ele entrou em Configurações. O protótipo abre como se ele viesse de Tarefas.
  var DE_ONDE = "tarefas";

  function secao(id) { return SECOES.find(function (s) { return s[0] === id; }); }
  function doGrupo(g) { return SECOES.filter(function (s) { return s[2] === g; }); }
  function rotaSecao(id) { return "#/" + TELA + (id === "visao" ? "" : "/" + id); }
  function entrada(alt) { return "#/" + TELA + (alt === "d" ? "/lista" : ""); }
  function rotaArea(alt) { return function (id) { return id === "configuracoes" ? entrada(alt) : "#/" + TELA + "/ir-" + id; }; }
  function destino(alt) { return alt === "d" ? "inicio" : DE_ONDE; }
  function nomeArea(id) { return APP.area(id)[1].replace(/[“”]/g, ""); }

  // ---------- as peças do menu ----------
  function voltar(alt, cl, texto, alvo, rotulo) {
    var r = alvo || rotaArea(alt)(destino(alt)), t = rotulo || "Voltar para " + nomeArea(destino(alt));
    return '<a href="' + e(r) + '" data-ir="' + e(r) + '" data-foco="voltar" class="btn btn-ghost btn-sm ' + cl + '" aria-label="' + e(t) + '" title="' + e(t) + ' (Esc)" aria-keyshortcuts="Escape">' + I("chevron-left") + (texto || "") + "</a>";
  }
  function titulo(alt, linha) {
    return '<div class="flex items-center gap-1 px-2 pt-1 pb-1">' + voltar(alt, "btn-square") + '<div class="min-w-0"><h2 class="text-lg font-bold">Configurações</h2>' + (linha ? '<p class="text-xs text-muted">' + e(linha) + "</p>" : "") + "</div></div>";
  }
  function item(s, ativo, cl) {
    return '<li data-texto="' + e((s[1] + " " + s[6]).toLowerCase()) + '"><a href="' + rotaSecao(s[0]) + '" data-ir="' + rotaSecao(s[0]) + '" data-foco="secao-' + s[0] + '" class="' + (cl || "py-1 font-medium") + (s[0] === ativo ? " menu-active" : "") + '"' + (s[0] === ativo ? ' aria-current="page"' : "") + ">" + e(s[1]) + "</a></li>";
  }
  function rotuloGrupo(t) { return '<li class="menu-title px-3 pt-2 pb-0.5 text-2xs uppercase tracking-wider text-muted">' + e(t) + "</li>"; }
  function nav(html, junto) { return '<nav aria-label="Seções de Configurações"><ul class="menu w-full pt-1 ' + (junto ? "gap-0" : "gap-0.5") + '">' + html + APP.irPara() + "</ul></nav>"; }

  var LATERAL = {
    // A: os dezoito nomes, na ordem de hoje, no lugar do menu principal.
    a: function (at) { return APP.lateral(APP.marca() + titulo("a") + nav(SECOES.map(function (s) { return item(s, at); }).join("")) + APP.pe()); },
    // B: os grupos que Visão geral já usa, com o nome em cima, e a procura.
    b: function (at) {
      return APP.lateral(APP.marca() + titulo("b", "volta para " + nomeArea(DE_ONDE)) +
        '<div class="px-3 pt-1"><label class="input input-sm w-full text-sm">' + I("busca", "size-4 text-muted") + '<input id="cm-busca" type="search" placeholder="Procurar um ajuste" aria-label="Procurar um ajuste" title="Procurar (/)" aria-keyshortcuts="/" autocomplete="off" oninput="CM.procurar(this)" onkeydown="CM.abrirPrimeira(event)"></label></div>' +
        nav(item(secao("visao"), at, "py-0.5 font-medium") + GRUPOS.map(function (g) { return rotuloGrupo(g[1]) + doGrupo(g[0]).map(function (s) { return item(s, at, "py-0.5 font-medium"); }).join(""); }).join("") + '<li id="cm-nada" hidden class="px-3 py-2 text-sm text-muted" role="status"></li>', true) + APP.pe());
    },
    // C: o menu principal encolhe numa faixa de ícones, e as seções ficam ao lado, na mesma largura de hoje (236 px).
    c: function (at) {
      function ic(a) {
        var r = rotaArea("c")(a[0]), nome = a[1].replace(/[“”]/g, "");
        return '<a href="' + r + '" data-ir="' + r + '" data-foco="area-' + a[0] + '" class="btn btn-ghost btn-sm btn-square relative" aria-label="' + e(nome) + '" title="' + e(nome + (a[2] ? " (" + a[2] + ")" : "")) + '"' + APP.tecla(a[2]) + ">" + I(a[0]) + (a[0] === "revisao" ? '<span class="absolute -top-0.5 -right-1 rounded-full bg-primary px-1 text-2xs font-bold text-primary-content">4</span>' : "") + "</a>";
      }
      return '<div class="flex h-full bg-base-100"><nav aria-label="Áreas" class="flex w-12 flex-none flex-col items-center gap-1 overflow-y-auto border-r border-base-300 bg-base-200 py-4"><span class="mb-2 size-6 flex-none rounded-field bg-base-content" aria-hidden="true"></span>' + APP.AREAS.map(ic).join("") + '<span class="my-1 w-6 border-t border-base-300"></span>' + APP.MAIS.map(ic).join("") +
        '<button type="button" class="btn btn-ghost btn-sm btn-square mt-1" aria-label="Ir para…" title="Ir para… (⌘K)" aria-keyshortcuts="Meta+K" onclick="B.irPara()">' + I("busca") + "</button></nav>" +
        '<aside class="flex min-w-0 flex-1 flex-col overflow-y-auto border-r border-base-300" data-rola><div class="app-estreito flex justify-end px-2 pt-2"><button type="button" class="btn btn-ghost btn-sm btn-circle" aria-label="Fechar o menu" data-foco="fechar" onclick="APP.gaveta(false)">' + I("x-mark") + '</button></div><div class="pt-2">' + titulo("c") + '</div><nav aria-label="Seções de Configurações"><ul class="menu w-full gap-0.5 pt-1">' + SECOES.map(function (s) { return item(s, at, "px-2 py-1 text-sm font-medium"); }).join("") + "</ul></nav>" + APP.pe() + "</aside></div>";
    },
    // D: um grupo aberto por vez; o "<" sai sempre para Início.
    d: function (at) {
      var g = secao(at)[2];
      return APP.lateral(APP.marca() + titulo("d") + nav(item(secao("visao"), at) + GRUPOS.map(function (x) {
        var l = doGrupo(x[0]); if (l.length === 1) return item(l[0], at);
        return '<li><details name="cm-grupo"' + (x[0] === g ? " open" : "") + '><summary class="py-1 font-medium">' + e(x[1]) + "</summary><ul>" + l.map(function (s) { return item(s, at); }).join("") + "</ul></details></li>";
      }).join("")) + APP.pe());
    }
  };

  // ---------- o miolo ----------
  function cartao(html) { return '<section class="card card-border border-base-300 bg-base-100"><div class="card-body gap-3">' + html + "</div></section>"; }
  function visao() {
    var emOrdem = GRUPOS.map(function (g) {
      var l = doGrupo(g[0]).filter(function (s) { return !ATENCAO.some(function (a) { return a[0] === s[0]; }); });
      return '<div><h3 class="mb-1 text-xs uppercase tracking-wider text-muted">' + e(g[1]) + '</h3><ul class="flex flex-col gap-1">' + l.map(function (s) { return '<li class="flex items-center gap-2 text-sm"><span class="status status-success" aria-hidden="true"></span><a class="link link-hover font-medium" href="' + rotaSecao(s[0]) + '" data-ir="' + rotaSecao(s[0]) + '">' + e(s[1]) + "</a></li>"; }).join("") + "</ul></div>";
    }).join("");
    return cartao('<div class="flex items-center"><h2 class="flex-1 text-lg font-semibold">Pede atenção</h2><span class="badge badge-soft badge-warning">6</span></div><ul class="flex flex-col gap-2">' + ATENCAO.map(function (a) {
      return '<li class="flex items-center gap-3 rounded-box border border-base-300 bg-base-200 px-3 py-2"><span class="status status-warning" aria-hidden="true"></span><div class="min-w-0 flex-1"><p class="font-semibold">' + e(secao(a[0])[1]) + '</p><p class="text-sm text-muted">' + e(a[1]) + '</p></div><a class="btn btn-primary btn-sm text-sm" href="' + rotaSecao(a[0]) + '" data-ir="' + rotaSecao(a[0]) + '" aria-label="Abrir ' + e(secao(a[0])[1]) + '">Abrir</a></li>';
    }).join("") + "</ul>") + cartao('<h2 class="text-lg font-semibold">Em ordem</h2><div class="grid gap-4 sm:grid-cols-2">' + emOrdem + "</div>");
  }
  function miolo(id) {
    var s = secao(id);
    return APP.cabecalho(s[3], s[4]) + '<div class="flex flex-col gap-4">' + (id === "visao" ? visao() : cartao('<dl class="flex flex-col">' + s[5].map(function (l) {
      return '<div class="flex flex-col gap-x-4 border-t border-line-soft py-2 first:border-0 sm:flex-row"><dt class="shrink-0 text-sm text-muted sm:w-52">' + e(l[0]) + '</dt><dd class="text-sm">' + e(l[1]) + "</dd></div>";
    }).join("") + '</dl><p class="text-xs text-muted">Só no protótipo: um resumo da seção. A escolha aqui é o menu.</p>')) + "</div>";
  }
  // D, no celular: a lista das seções é uma página.
  function lista() {
    function linha(s) { return '<li class="border-t border-line-soft first:border-0"><a class="flex min-h-11 items-center gap-3 px-4 py-2 font-medium" href="' + rotaSecao(s[0]) + '" data-ir="' + rotaSecao(s[0]) + '"><span class="flex-1">' + e(s[1]) + "</span>" + (ATENCAO.some(function (a) { return a[0] === s[0]; }) ? '<span class="text-xs text-warning">pede atenção</span>' : "") + I("chevron-right", "size-4 text-muted") + "</a></li>"; }
    function caixa(l) { return '<ul class="rounded-box border border-base-300 bg-base-100">' + l.map(linha).join("") + "</ul>"; }
    return '<h1 class="mb-4 text-xl font-bold">Configurações</h1><div class="flex flex-col gap-4">' + caixa([secao("visao")]) + GRUPOS.map(function (g) { return '<section><h2 class="mb-1 px-1 text-xs uppercase tracking-wider text-muted">' + e(g[1]) + "</h2>" + caixa(doGrupo(g[0])) + "</section>"; }).join("") + "</div>";
  }
  function fora(id, alt) {
    if (id === "tarefas") return TQ.paginaDeHoje();
    var a = APP.area(id), r = entrada(alt);
    return APP.cabecalho(nomeArea(id), a[3]) + '<section class="flex max-w-2xl flex-col items-start gap-3 rounded-box border border-dashed border-base-content/30 p-6"><p>Só no protótipo: aqui fica ' + e(nomeArea(id)) + ", como é hoje. O menu principal voltou inteiro.</p><p class=\"text-sm text-muted\">Entre em Configurações de novo e use o “&lt;”: " + (alt === "d" ? "nesta versão ele leva sempre para Início." : "ele traz você de volta para cá.") + '</p><a class="btn btn-plano btn-sm text-sm" href="' + r + '" data-ir="' + r + '">Abrir Configurações</a></section>';
  }

  function pagina(alt) {
    return function (c) {
      var p = c.params[0] || "visao", area = /^ir-/.test(p) && APP.area(p.slice(3)) ? p.slice(3) : null, html;
      if (area) {
        DE_ONDE = area;
        html = APP.pagina(c, { tela: TELA, alt: alt, fica: p, lateral: APP.menuPrincipal(area, rotaArea(alt)), topo: APP.barraDoCelular(nomeArea(area)), conteudo: fora(area, alt) });
      } else {
        var naLista = alt === "d" && p === "lista", id = secao(p) ? p : "visao", s = secao(id), topo;
        if (alt === "b") topo = APP.barraDoCelular(s[1], { depois: voltar("b", "text-sm", nomeArea(DE_ONDE)) });
        else if (alt === "d") topo = APP.barraDoCelular(naLista ? "Início" : "Configurações", { antes: naLista ? voltar("d", "btn-square") : voltar("d", "btn-square", "", "#/" + TELA + "/lista", "Voltar para Configurações") });
        else topo = APP.barraDoCelular(s[3]);
        html = APP.pagina(c, { tela: TELA, alt: alt, fica: "cfg-" + p, lateral: LATERAL[alt](id), topo: topo, conteudo: naLista ? '<div class="app-estreito">' + lista() + '</div><div class="app-largo">' + miolo("visao") + "</div>" : miolo(id) });
      }
      // O Ir para… leva às páginas deste conjunto, e não às telas antigas do protótipo.
      return html.replace(/data-ir="#\/(inicio|tarefas|revisao|planejamento|portfolio|documentos|pessoas|decisoes|conquistas|linha|encomendas)"/g, 'data-ir="#/' + TELA + '/ir-$1"');
    };
  }

  window.CM = {
    procurar: function (campo) {
      var q = campo.value.trim().toLowerCase(), ul = campo.closest("aside").querySelector("nav ul"), n = 0;
      ul.querySelectorAll("li[data-texto]").forEach(function (li) { var ok = !q || (" " + li.dataset.texto).indexOf(" " + q) >= 0;   // pelo começo da palavra: “tema” não acha “sistema”
        li.hidden = !ok; if (ok) n++; });
      ul.querySelectorAll(".menu-title").forEach(function (li) { li.hidden = !!q; });
      var nada = document.getElementById("cm-nada"); nada.hidden = n > 0; nada.textContent = n ? "" : "Nada com “" + campo.value.trim() + "”.";
    },
    abrirPrimeira: function (ev) {
      if (ev.key !== "Enter") return; ev.preventDefault();
      var li = ev.target.value.trim() && ev.target.closest("aside").querySelector("li[data-texto]:not([hidden]) a"); if (li) li.click();
    }
  };

  Proto.tela(TELA, {
    titulo: "Configurações · o menu no lugar do principal",
    recomendada: "a",
    cenas: SECOES.map(function (s) { return s[0]; }).concat(["lista"], APP.AREAS.concat(APP.MAIS).map(function (a) { return "ir-" + a[0]; })),
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Troca o menu inteiro", porque: "Melhor para: fazer exatamente o que você pediu; um menu só na tela, e o “<” volta para a página em que você estava. Custa: dezoito nomes seguidos, sem divisão; no celular, voltar são dois toques.", render: pagina("a") },
      b: { nome: "Por assunto, com procura", porque: "Melhor para: achar um ajuste sem saber em que seção ele mora (“tema”, “chave”); o “<” diz para onde volta, e no celular é um toque. Custa: menu mais cheio, que rola em tela baixa, e uma tecla nova (/).", render: pagina("b") },
      c: { nome: "Faixa de ícones ao lado", porque: "Melhor para: pular de Configurações para qualquer página com um clique, com os números 1 a 7 valendo. Custa: o menu principal não some de todo, os ícones são para decorar, e cada extensão precisa de um.", render: pagina("c") },
      d: { nome: "Um assunto aberto por vez", porque: "Melhor para: um menu curto e, no celular, uma lista em página inteira, como nos ajustes do telefone. Custa: um clique a mais para trocar de assunto, e o “<” vai sempre para Início, não para onde você estava.", render: pagina("d") }
    }
  });
})();
