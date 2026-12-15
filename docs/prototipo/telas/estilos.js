// /styleguide (P2-01, issue #34): a página de estilos, só para quem desenvolve. As quatro versões são as quatro
// variações que o pipeline postou na #34 (A–D), agora clicáveis: abas trocam, diálogos abrem, avisos aparecem.
// Os componentes e as cores são as regras (E-14, E-19, U1, U2, U15); a escolha é só o jeito da página.
(function () {
  var e = Proto.esc;
  var SECOES = ["Cores", "Tipografia", "Botões", "Chips", "Campos", "Tabela", "Lista", "Abas", "Diálogo", "Alertas", "Cartões", "Números", "Progresso", "Teclas", "Ícones", "Avisos", "Vazio"];
  var PARES = [["base-content", "base-100", "Texto no cartão"], ["base-content", "base-200", "Texto na página"], ["muted", "base-100", "Texto secundário"],
    ["primary-content", "primary", "Botão principal"], ["primary", "base-100", "Link"], ["success-content", "success", "Sucesso"],
    ["warning-content", "warning", "Atenção"], ["error-content", "error", "Erro"], ["info-content", "info", "Informação"], ["neutral-content", "neutral", "Chip neutro"]];

  function secao(nome, uid) {
    var id = uid + "-" + nome.toLowerCase().replace(/[^a-z]/g, "");
    switch (nome) {
      case "Cores": return '<div class="flex flex-wrap gap-2">' + ["primary", "success", "warning", "error", "info", "neutral", "base-100", "base-200", "base-300"].map(function (c) {
        return '<div class="flex flex-col items-center gap-1"><span class="w-12 h-12 rounded-box border border-base-300 bg-' + c + '"></span><span class="text-2xs text-muted">' + c + "</span></div>";
      }).join("") + '<div class="flex flex-col items-center gap-1"><span class="w-12 h-12 rounded-box border border-base-300 bg-sug-date"></span><span class="text-2xs text-muted">sug-date</span></div>' +
        '<div class="flex flex-col items-center gap-1"><span class="w-12 h-12 rounded-box border border-base-300 bg-sug-score"></span><span class="text-2xs text-muted">sug-score</span></div></div>';
      case "Tipografia": return '<div class="flex flex-col gap-1"><p class="text-2xl font-bold">26 · Números grandes</p><p class="text-xl font-bold">20 · Título da página</p><p class="text-lg font-semibold">16 · Título de seção</p><p class="text-base">14 · Texto do corpo, como este.</p><p class="text-sm text-muted">12,5 · Texto secundário</p><p class="text-xs uppercase tracking-wider text-muted">11,5 · Rótulo de seção</p><p class="text-2xs text-muted">10,5 · Rótulo do menu</p><p class="font-mono text-sm">TASK-0146 · código</p></div>';
      case "Botões": return '<div class="flex flex-wrap gap-2"><button class="btn btn-primary">Fechar tarefa</button><button class="btn">Neutro</button><button class="btn btn-soft">Suave</button><button class="btn btn-ghost">Fantasma</button><button class="btn btn-error btn-soft">Descartar</button><button class="btn btn-sm">Pequeno</button><button class="btn" disabled>Desligado</button></div>';
      case "Chips": return '<div class="flex flex-wrap gap-2"><span class="badge badge-error badge-soft">Atrasada</span><span class="badge badge-info badge-soft">Fazendo</span><span class="badge badge-success badge-soft">Feita</span><span class="badge badge-warning badge-soft">Em risco</span><span class="badge badge-ghost">substituída</span><span class="badge badge-outline text-sug-date">prazo sugerido</span><span class="badge badge-outline text-sug-score">ICE sugerido</span><span class="badge badge-ghost font-mono">DEC-0012</span></div>';
      case "Campos": return '<div class="grid sm:grid-cols-2 gap-3"><label class="flex flex-col gap-1"><span class="text-sm">Título</span><input class="input w-full" value="Conferir o forno"></label><label class="flex flex-col gap-1"><span class="text-sm">Projeto</span><select class="select w-full"><option>PROJ-1 Reforma do novo ponto</option><option>PROJ-2 Cardápio do novo ponto</option></select></label><label class="flex flex-col gap-1 sm:col-span-2"><span class="text-sm">Nota</span><textarea class="textarea w-full">Chamar a assistência antes de sexta.</textarea></label><label class="label"><input type="checkbox" class="toggle toggle-primary" checked> Auto-sync ligado</label></div>';
      case "Tabela": return '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th>Código</th><th>Decisão</th><th>Quem</th><th>Quando</th></tr></thead><tbody>' +
        '<tr><td class="font-mono">DEC-0012</td><td>Trocar o fornecedor de farinha</td><td>marina-demo</td><td>seg 01/12</td></tr><tr><td class="font-mono">DEC-0011</td><td>Abrir aos domingos no verão</td><td>você</td><td>qui 27/11</td></tr><tr><td class="font-mono">DEC-0009</td><td><s class="text-muted">Manter o forno antigo até março</s> <span class="badge badge-ghost badge-sm">substituída</span></td><td>heitor-demo</td><td>ter 04/11</td></tr></tbody></table></div>';
      case "Lista": return '<ul class="list bg-base-100 rounded-box border border-base-300">' + [["MD", "Confirmar o pedido de farinha com marina-demo", "Revisão · há 2 horas"], ["SD", "Enviar o balanço do mês para sonia-demo", "Aguardando · há 3 dias"], ["CD", "Reunião com caio-demo processada", "Atividade · ontem"]].map(function (r) {
        return '<li class="list-row items-center"><span class="avatar avatar-placeholder"><span class="w-8 rounded-full bg-neutral text-neutral-content text-xs">' + r[0] + '</span></span><div><p class="font-semibold">' + e(r[1]) + '</p><p class="text-xs text-muted">' + e(r[2]) + '</p></div><button class="btn btn-ghost btn-sm">Abrir</button></li>';
      }).join("") + "</ul>";
      case "Abas": return '<div class="tabs tabs-border"><input type="radio" name="' + id + '" class="tab" aria-label="Original" checked><div class="tab-content bg-base-100 border-base-300 rounded-box p-4">Reunião de segunda com marina-demo e heitor-demo sobre a farinha e a escala do fim de semana.</div>' +
        '<input type="radio" name="' + id + '" class="tab" aria-label="Resumo"><div class="tab-content bg-base-100 border-base-300 rounded-box p-4">Trocar o fornecedor de farinha; Heitor-demo fecha a escala até quinta.</div></div><p class="text-xs text-muted mt-1">Clique em Resumo.</p>';
      case "Diálogo": return '<button class="btn" onclick="document.getElementById(\'' + id + '\').showModal()">Abrir diálogo</button><dialog id="' + id + '" class="modal"><div class="modal-box"><h3 class="text-lg font-semibold">Fechar a tarefa?</h3><p class="py-3">TASK-0146 · Conferir o forno passa para Feita. Dá para desfazer depois.</p><div class="modal-action"><form method="dialog" class="flex gap-2"><button class="btn">Cancelar</button><button class="btn btn-primary">Fechar tarefa</button></form></div></div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
      case "Alertas": return '<div class="flex flex-col gap-2"><div role="alert" class="alert alert-info alert-soft">A importação terminou: 12 originais novos.</div><div role="alert" class="alert alert-success alert-soft">✓ Tudo em dia. Nenhuma tarefa atrasada.</div><div role="alert" class="alert alert-warning alert-soft">⚠ A fonte Slack #expansao falhou duas vezes. <button class="btn btn-sm">Reconectar</button></div><div role="alert" class="alert alert-error alert-soft">Não foi possível salvar. Tente de novo.</div></div>';
      case "Cartões": return '<div class="grid sm:grid-cols-2 gap-3"><div class="card bg-base-100 border border-base-300"><div class="card-body"><h3 class="card-title text-base">Conferir o forno</h3><p>A temperatura do forno 2 oscilou na fornada das 5h. Chamar a assistência antes de sexta.</p><div class="flex gap-2 items-center"><span class="badge badge-error badge-soft">Atrasada</span><span class="text-xs text-muted">heitor-demo · sex 05/12</span></div></div></div>' +
        '<div class="card bg-base-100 border border-base-300"><div class="card-body"><h3 class="card-title text-base">Reforma da cozinha</h3><p>Orçamento aprovado; falta a data de início com caio-demo.</p><div class="flex gap-2 items-center"><span class="badge badge-info badge-soft">Fazendo</span><span class="text-xs text-muted">caio-demo · 3 entregas</span></div></div></div></div>';
      case "Números": return '<div class="stats stats-vertical sm:stats-horizontal bg-base-100 border border-base-300 w-full"><div class="stat"><div class="stat-title">Abertas</div><div class="stat-value text-2xl">12</div><div class="stat-desc">4 vencem esta semana</div></div><div class="stat"><div class="stat-title">Atrasadas</div><div class="stat-value text-2xl text-error">3</div><div class="stat-desc">há 3 dias, a mais antiga</div></div><div class="stat"><div class="stat-title">Feitas na semana</div><div class="stat-value text-2xl text-success">9</div><div class="stat-desc">2 a mais que a anterior</div></div></div>';
      case "Progresso": return '<div class="flex flex-col gap-3"><ul class="steps w-full text-xs"><li class="step step-primary">Origem</li><li class="step step-primary">Conferência</li><li class="step">A troca</li><li class="step">Pronto</li></ul><progress class="progress progress-primary w-full" value="31" max="100"></progress><div class="flex items-center gap-3"><div class="radial-progress text-primary text-xs" style="--value:31;--size:3rem" role="progressbar">31%</div><span class="text-sm">GOAL-1 · em risco</span></div></div>';
      case "Teclas": return '<div class="flex flex-wrap gap-3 items-center text-sm"><span><kbd class="kbd kbd-sm">⌘</kbd> <kbd class="kbd kbd-sm">K</kbd> Ir para…</span><span><kbd class="kbd kbd-sm">n</kbd> nova</span><span><kbd class="kbd kbd-sm">?</kbd> cola</span><span><kbd class="kbd kbd-sm">`</kbd> atividade</span></div>';
      case "Ícones": return '<div class="flex flex-wrap gap-4 text-muted"><svg class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.5" viewBox="0 0 24 24"><path d="m2.25 12 8.954-8.955a1.126 1.126 0 0 1 1.591 0L21.75 12M4.5 9.75v10.125c0 .621.504 1.125 1.125 1.125H9.75v-4.875c0-.621.504-1.125 1.125-1.125h2.25c.621 0 1.125.504 1.125 1.125V21h4.125c.621 0 1.125-.504 1.125-1.125V9.75"/></svg><svg class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.5" viewBox="0 0 24 24"><path d="M9 12.75 11.25 15 15 9.75M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z"/></svg><svg class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.5" viewBox="0 0 24 24"><path d="m21 21-5.197-5.197m0 0A7.5 7.5 0 1 0 5.196 5.196a7.5 7.5 0 0 0 10.607 10.607Z"/></svg><svg class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="1.5" viewBox="0 0 24 24"><path d="M12 6v6h4.5m4.5 0a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z"/></svg><span class="text-xs self-center">Heroicons (contorno)</span></div>';
      case "Avisos": return '<button class="btn" onclick="Proto.aviso(\'TASK-0146 feita · Desfazer\')">Mostrar aviso de sucesso</button> <button class="btn btn-soft btn-error" onclick="Proto.aviso(\'Não foi possível salvar\', \'erro\')">Mostrar aviso de erro</button>';
      case "Vazio": return '<div class="card bg-base-100 border border-dashed border-base-300"><div class="card-body items-center text-center"><p class="font-medium">Nenhuma decisão ainda</p><p class="text-sm text-muted">Quando o agente ler uma reunião, as decisões dela aparecem aqui.</p><button class="btn btn-primary btn-sm">Registrar uma decisão</button></div></div>';
    }
    return "";
  }
  function bloco(nome, uid) { return '<section id="' + uid + "-s-" + nome.toLowerCase().replace(/[^a-z]/g, "") + '" class="scroll-mt-4"><h2 class="text-lg font-semibold mb-2">' + e(nome) + "</h2>" + secao(nome, uid) + "</section>"; }
  function topo(sub) { return '<header class="mb-6"><a class="link text-sm" data-ir="#/inicio">← voltar ao Brain</a><h1 class="text-xl font-bold mt-2">Estilos</h1><p class="text-sm text-muted">' + e(sub) + "</p></header>"; }
  function painel(tema, rotulo, uid) {
    return '<div data-theme="' + tema + '" class="bg-base-200 text-base-content rounded-box border border-base-300 p-4 flex flex-col gap-6"><p class="text-xs uppercase tracking-wider text-muted">' + rotulo + "</p>" +
      SECOES.map(function (s) { return bloco(s, uid); }).join("") + "</div>";
  }

  // Contraste WCAG calculado das cores reais da página (versão D).
  function lum(hex) { var m = String(hex).trim().match(/^#?([0-9a-f]{6})$/i); if (!m) return null; var n = parseInt(m[1], 16), c = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map(function (v) { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }); return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]; }
  window.B_contrastes = function () {
    document.querySelectorAll("[data-contraste]").forEach(function (td) {
      var tema = td.closest("[data-theme]"), cs = getComputedStyle(tema), par = td.dataset.contraste.split("|");
      function cor(n) { return cs.getPropertyValue(n === "muted" ? "--b-muted" : "--color-" + n).trim(); }
      var a = lum(cor(par[0])), b = lum(cor(par[1])); if (a == null || b == null) { td.textContent = "?"; return; }
      var r = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
      td.innerHTML = r.toFixed(1) + ':1 <span class="badge badge-sm ' + (r >= 4.5 ? "badge-success" : "badge-error") + ' badge-soft">' + (r >= 4.5 ? "AA" : "abaixo de AA") + "</span>";
      td.previousElementSibling.innerHTML = '<span class="font-mono text-2xs">' + e(cor(par[0])) + " / " + e(cor(par[1])) + "</span>";
    });
  };

  Proto.tela("estilos", {
    titulo: "Estilos (só para desenvolvimento)",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Claro e escuro lado a lado", porque: "Cada componente aparece nos dois temas ao mesmo tempo: uma olhada (e uma captura) prova os dois.", render: function () {
        return '<main class="mx-auto max-w-7xl p-4 lg:p-6">' + topo("Todos os componentes do Brain, claro à esquerda e escuro à direita (no celular, um embaixo do outro).") +
          '<div class="grid lg:grid-cols-2 gap-4">' + painel("brain", "Claro", "a1") + painel("brain-escuro", "Escuro", "a2") + "</div></main>";
      } },
      b: { nome: "Uma coluna com seletor de tema", porque: "É como a página é usada de verdade; o escuro está a um clique.", render: function () {
        return '<main class="mx-auto max-w-4xl p-4 lg:p-6" id="estilos-b" data-theme="brain">' +
          '<div class="flex flex-wrap items-start gap-3">' + '<div class="flex-1">' + topo("Todos os componentes do Brain, num tema por vez.") + "</div>" +
          '<div class="join"><button class="btn btn-sm join-item btn-active" onclick="B_temaB(this,\'brain\')">Claro</button><button class="btn btn-sm join-item" onclick="B_temaB(this,\'brain-escuro\')">Escuro</button><button class="btn btn-sm join-item" onclick="B_temaB(this,\'sistema\')">Sistema</button></div></div>' +
          '<div class="flex flex-col gap-6 bg-base-200 text-base-content">' + SECOES.map(function (s) { return bloco(s, "b"); }).join("") + "</div></main>";
      } },
      c: { nome: "Catálogo com índice", porque: "Fácil de navegar: um índice à esquerda leva direto a cada componente.", render: function () {
        return '<main class="mx-auto max-w-6xl p-4 lg:p-6">' + topo("Escolha um componente no índice.") + '<div class="flex gap-6">' +
          '<nav class="hidden md:block w-44 shrink-0"><ul class="menu menu-sm bg-base-100 rounded-box border border-base-300 sticky top-4">' + SECOES.map(function (s) {
            return '<li><a onclick="document.getElementById(\'c-s-' + s.toLowerCase().replace(/[^a-z]/g, "") + '\').scrollIntoView({behavior:\'smooth\'})">' + e(s) + "</a></li>";
          }).join("") + "</ul></nav>" +
          '<div class="flex-1 min-w-0 flex flex-col gap-4">' + SECOES.map(function (s) { return '<div class="card bg-base-100 border border-base-300"><div class="card-body">' + bloco(s, "c") + "</div></div>"; }).join("") + "</div></div></main>";
      } },
      d: { nome: "Cores e contraste primeiro", porque: "A página prova o contraste AA de cada par de cor nos dois temas, antes dos componentes.", render: function () {
        setTimeout(window.B_contrastes, 50);
        function tabela(tema, rotulo) {
          return '<div data-theme="' + tema + '" class="overflow-x-auto rounded-box border border-base-300 bg-base-100 text-base-content"><table class="table table-sm"><thead><tr><th colspan="4">' + rotulo + "</th></tr><tr><th>Uso</th><th>Amostra</th><th>Cores</th><th>Contraste</th></tr></thead><tbody>" +
            PARES.map(function (p) { return '<tr><td>' + e(p[2]) + '</td><td><span class="px-2 py-1 rounded-field ' + (p[0] === "muted" ? "text-muted" : "text-" + p[0]) + " bg-" + p[1] + '">Aa</span></td><td></td><td data-contraste="' + p[0] + "|" + p[1] + '"></td></tr>'; }).join("") + "</tbody></table></div>";
        }
        return '<main class="mx-auto max-w-5xl p-4 lg:p-6">' + topo("Primeiro os pares de cor com o contraste medido; depois os componentes.") +
          '<div class="grid lg:grid-cols-2 gap-4 mb-8">' + tabela("brain", "Claro") + tabela("brain-escuro", "Escuro") + "</div>" +
          '<div class="flex flex-col gap-6">' + SECOES.filter(function (s) { return s !== "Cores"; }).map(function (s) { return bloco(s, "d"); }).join("") + "</div></main>";
      } }
    }
  });

  window.B_temaB = function (btn, tema) {
    var alvo = document.getElementById("estilos-b"); if (!alvo) return;
    if (tema === "sistema") tema = matchMedia("(prefers-color-scheme: dark)").matches ? "brain-escuro" : "brain";
    alvo.dataset.theme = tema;
    btn.parentNode.querySelectorAll(".btn").forEach(function (b) { b.classList.toggle("btn-active", b === btn); });
  };
})();
