// O registro das escolhas do dono, dentro do protótipo (pedido do dono, 2026-12-15).
// - Em cada tela, dentro do painel "Protótipo" (pedido do dono), logo abaixo das letras: "Escolher a versão X".
// - A página escolhas.html lista todas as telas e as decisões que não são visuais, diz o que falta e copia as respostas
//   em texto, para o dono colar na conversa; o builder registra cada uma em escolhas.js, no README e nas issues.
// As escolhas ficam só neste navegador (localStorage), à parte dos dados de exemplo: "Dados de exemplo" não as apaga.
// Não mexe no motor (_proto.js): só embrulha Proto.render para pôr o bloco no painel depois de cada tela.
(function () {
  "use strict";
  var CHAVE = "prototipo:brain:escolhas-do-dono";

  // As decisões que não são telas, em palavras simples. A primeira opção é a recomendada.
  var DECISOES = [
    { id: "memoria", titulo: "Memória: o que pode sair do computador", ref: "Q-28, Q-32",
      pergunta: "O Brain só conversa com o servidor de memória que roda no seu computador, nunca com um de fora. Cada extensão só alcança os endereços que declara, e nenhum quando está desligada.",
      opcoes: ["Confirmo", "Quero poder usar um servidor de memória fora do computador"] },
    { id: "autonomia", titulo: "O que o agente faz sozinho", ref: "ADR-0003",
      pergunta: "O agente fecha uma tarefa sozinho só com prova concreta (card movido para Feito, PR aprovado, reunião que aconteceu ou você mesmo dizendo), e tudo se desfaz num clique. Metas, projetos, exclusões e o que sai do computador esperam você.",
      opcoes: ["Aceito", "Tudo vira proposta: o agente nunca fecha nada sozinho"] },
    { id: "agenda", titulo: "Blocos de foco de tarefas fechadas", ref: "spec/06 §3",
      pergunta: "Quando uma tarefa fecha, o bloco de foco dela continua na sua agenda. O que acontece com ele?",
      opcoes: ["O Brain lista os blocos e eu confirmo a remoção", "O Brain remove sozinho, mesmo quando eu não estou"] },
    { id: "arquivos", titulo: "Onde ficam os arquivos originais", ref: "ADR-0006",
      pergunta: "Reuniões, documentos e transcrições ficam guardados com nomes internos. Você abre e baixa pelo Brain (\"Mostrar na pasta\", \"Baixar\"), mas a pasta deles não é para navegar no Finder.",
      opcoes: ["Aceito", "Quero uma pasta navegável por ano e mês, como no Brain 2"] },
    { id: "teclas", titulo: "Teclas de número das extensões", ref: "keyboard.md",
      pergunta: "As páginas do Brain usam as teclas 1 a 7. Uma página de extensão ganha a próxima tecla livre (8, 9, 0), na ordem em que você liga as extensões, e você pode trocar qualquer tecla em Configurações.",
      opcoes: ["Aceito", "Extensões nunca ganham número, só pelo Ir para… (⌘K)"] }
  ];

  var E = (window.Escolhas = {
    DECISOES: DECISOES,
    ler: function () { try { return JSON.parse(localStorage.getItem(CHAVE) || "{}") || {}; } catch (e) { return {}; } },
    gravar: function (t) { try { localStorage.setItem(CHAVE, JSON.stringify(t)); } catch (e) {} },
    hoje: function () { var d = new Date(); return String(d.getDate()).padStart(2, "0") + "/" + String(d.getMonth() + 1).padStart(2, "0") + "/" + d.getFullYear(); },
    // A rodada da tela (def.rodada; 1 quando não diz). Uma escolha vale só para a rodada em que foi feita: quando o
    // builder abre uma rodada nova, a tela volta a "falta escolher" e a escolha antiga aparece como "antes".
    rodadaDe: function (tela) { var d = Proto.telas[tela]; return (d && d.rodada) || 1; },
    // O registro desta tela na rodada atual; o de uma rodada anterior vira "anterior" (a escolha e o pedido de mudança).
    registro: function (t, tela) {
      t.telas = t.telas || {}; var v = t.telas[tela];
      if (v && (v.rodada || 1) !== E.rodadaDe(tela)) v = t.telas[tela] = { rodada: E.rodadaDe(tela), anterior: v.alt ? { alt: v.alt, nota: v.nota || "" } : v.anterior };
      return (t.telas[tela] = Object.assign({ rodada: E.rodadaDe(tela) }, v));
    },
    escolherTela: function (tela, alt) { var t = E.ler(); Object.assign(E.registro(t, tela), { alt: alt, quando: E.hoje() }); E.gravar(t); },
    limparTela: function (tela) { var t = E.ler(), v = E.registro(t, tela); delete v.alt; delete v.quando; E.gravar(t); },
    notaTela: function (tela, nota) { var t = E.ler(); E.registro(t, tela).nota = nota; E.gravar(t); },
    responder: function (id, resposta, nota) { var t = E.ler(); t.decisoes = t.decisoes || {}; t.decisoes[id] = { resposta: resposta, nota: nota || "", quando: E.hoje() }; E.gravar(t); },
    // A resposta que vale para uma decisão: a do dono neste navegador, senão a já registrada (escolhas.js).
    daDecisao: function (id) {
      var r = (window.DECISOES_REGISTRADAS || {})[id], v = (E.ler().decisoes || {})[id];
      return v && !(r && v.resposta === r.resposta) ? Object.assign({ fonte: "voce" }, v) : r ? Object.assign({ fonte: "registrada" }, r) : null;
    },
    // A escolha que vale para uma tela: a do dono neste navegador, senão a já registrada pelo builder (escolhas.js).
    daTela: function (tela) {
      var d = Proto.telas[tela], chaves = d ? Proto.chavesDaRodada(d) : [];
      var t = (E.ler().telas || {})[tela], daRodada = t && (t.rodada || 1) === E.rodadaDe(tela);
      if (daRodada && t.alt && chaves.indexOf(t.alt) >= 0) return { alt: t.alt, nota: t.nota || "", fonte: "voce" };
      var r = (window.ESCOLHAS || {})[tela];
      return r && chaves.indexOf(r) >= 0 ? { alt: r, nota: daRodada ? t.nota || "" : "", fonte: "registrada" } : null;
    },
    // A nota desta rodada (mesmo sem escolha ainda) e a escolha de uma rodada anterior, que aparece como "antes".
    notaDe: function (tela) { var t = (E.ler().telas || {})[tela]; return t && (t.rodada || 1) === E.rodadaDe(tela) ? t.nota || "" : ""; },
    antes: function (tela) { var t = (E.ler().telas || {})[tela]; if (!t) return null; return (t.rodada || 1) !== E.rodadaDe(tela) ? (t.alt ? { alt: t.alt, nota: t.nota || "" } : t.anterior || null) : t.anterior || null; },
    telas: function () { return Object.keys(Proto.telas).map(function (k) { return Proto.telas[k]; }).filter(function (d) { return (d.rodada_atual || Object.keys(d.alternativas)).length > 1; }); },
    contar: function () { var ts = E.telas(); return { feitas: ts.filter(function (d) { return E.daTela(d.nome); }).length, total: ts.length }; }
  });

  // ---------- dentro do painel "Protótipo" de cada tela ----------
  // O painel é do motor; depois de cada desenho, este bloco entra logo abaixo das letras das versões.
  function noPainel() {
    var painel = document.querySelector("#proto-painel .card-body"), r = Proto.rota(), def = Proto.telas[r.tela];
    if (!painel || !def || r.query.solo) return;
    var chaves = Proto.chavesDaRodada(def); if (chaves.length < 2) return;
    var velho = document.getElementById("escolher-bloco"); if (velho) velho.remove();
    var alt = Proto.alternativaDe(def, r.query), atual = E.daTela(def.nome), c = E.contar(), esc = Proto.esc;
    var escolhida = atual && atual.alt === alt;
    var bloco = document.createElement("div");
    bloco.id = "escolher-bloco";
    bloco.className = "flex flex-col gap-1 border-y border-base-300 py-2";
    bloco.innerHTML = (escolhida
        ? '<div class="flex items-center gap-2"><span class="badge badge-success badge-soft">✓ Você escolheu a ' + esc(alt.toUpperCase()) + '</span><button type="button" class="btn btn-ghost btn-xs" id="escolher-desfazer">Desfazer</button></div>'
        : '<button type="button" class="btn btn-primary btn-sm w-full" id="escolher-esta">' + (atual ? "Trocar minha escolha para a " : "Escolher a versão ") + esc(alt.toUpperCase()) + "</button>" +
          (atual ? '<span class="text-xs text-muted">Sua escolha nesta tela: ' + esc(atual.alt.toUpperCase()) + "</span>" : "")) +
      '<span class="text-xs text-muted">Espaço escolhe a versão aberta · Tab vai para minhas escolhas (Tab de novo volta).</span>' +
      '<a class="btn btn-ghost btn-xs w-full" href="escolhas.html">Ir para minhas escolhas · ' + c.feitas + " de " + c.total + "</a>";
    var letras = painel.querySelector(".join");
    var depois = letras && letras.nextElementSibling && /—/.test(letras.nextElementSibling.textContent) ? letras.nextElementSibling : letras;
    if (depois) depois.after(bloco); else painel.prepend(bloco);
    var resumo = document.querySelector("#proto-painel summary");
    if (resumo && atual) resumo.textContent = "Protótipo · " + alt.toUpperCase() + (escolhida ? " ✓" : " (escolhida: " + atual.alt.toUpperCase() + ")");
    var b = document.getElementById("escolher-esta");
    if (b) b.onclick = function () { E.escolherTela(def.nome, alt); Proto.aviso("Escolhida: " + (def.titulo || def.nome) + " · versão " + alt.toUpperCase()); noPainel(); };
    var d = document.getElementById("escolher-desfazer");
    if (d) d.onclick = function () { E.limparTela(def.nome); noPainel(); };
  }
  // Espaço escolhe a versão aberta (pedido do dono), como as letras trocam a versão. Vale fora de campos e botões,
  // sem ⌘/Ctrl/Alt, e nunca nas molduras ?solo=1. Vem antes dos atalhos das telas (fase de captura): no protótipo o
  // Espaço é sempre "escolher"; no app ele volta a ser o atalho da tela (ex.: marcar em lote na Revisão).
  document.addEventListener("keydown", function (ev) {
    if (!document.getElementById("tela")) return;   // só no protótipo (index.html), não em escolhas.html nem na vitrine
    if (ev.metaKey || ev.ctrlKey || ev.altKey || ev.isComposing) return;
    var alvo = ev.target, tag = alvo && alvo.tagName;
    if (/^(INPUT|TEXTAREA|SELECT)$/.test(tag || "") || (alvo && alvo.isContentEditable)) return;
    if (document.querySelector("dialog[open]")) return;
    // Tab vai para "Minhas escolhas", lembrando a tela; lá, Tab de novo volta (pedido do dono). Shift+Tab fica livre.
    if (ev.key === "Tab" && !ev.shiftKey && !Proto.rota().query.solo) {
      ev.preventDefault(); ev.stopImmediatePropagation();
      try { localStorage.setItem("prototipo:brain:voltar", location.href); } catch (x) {}
      location.href = "escolhas.html"; return;
    }
    if (ev.key !== " " || /^(BUTTON|A|SUMMARY)$/.test(tag || "")) return;
    var r = Proto.rota(), def = Proto.telas[r.tela];
    if (!def || r.query.solo || Proto.chavesDaRodada(def).length < 2) return;
    ev.preventDefault(); ev.stopImmediatePropagation();
    var alt = Proto.alternativaDe(def, r.query), atual = E.daTela(def.nome);
    if (atual && atual.alt === alt && atual.fonte === "voce") { Proto.avisoVersao("A versão " + alt.toUpperCase() + " já é a sua escolha"); return; }
    E.escolherTela(def.nome, alt);
    Proto.aviso("Escolhida: " + (def.titulo || def.nome) + " · versão " + alt.toUpperCase());
    noPainel();
  }, true);

  var renderOriginal = Proto.render;
  Proto.render = function () { renderOriginal.apply(Proto, arguments); try { noPainel(); } catch (e) {} };
})();
