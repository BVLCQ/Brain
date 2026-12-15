// _proto.js — o motor do protótipo clicável (etapa 6 da skill novo-app).
// Sem build, sem módulos (abre direto do disco com `open`), sem dependências além do daisyUI/Tailwind do CDN.
// O builder NÃO mexe aqui por app: as telas ficam em telas/*.js, os dados em dados.js, as ações em acoes.js,
// as escolhas do dono em escolhas.js. Tudo é falso e local (localStorage): nada sai do navegador.
(function () {
  "use strict";
  var raiz = document.documentElement;
  var CHAVE = "prototipo:" + (raiz.dataset.app || "app");
  // A versão que o dono está olhando em cada tela fica guardada à parte (não some com "Dados de exemplo"),
  // para ele poder ir a outra tela e voltar sem cair de novo na recomendada.
  var CHAVE_VERSOES = CHAVE + ":versoes";

  // Tema: o escolhido na etapa 5 (data-tema="verde"). A versão escura só entra com data-tem-escuro="sim"
  // (o _tokens.css tem o bloco "<tema>-escuro") e o aparelho no escuro. ?modo=claro|escuro força um dos dois.
  (function () {
    var tema = raiz.dataset.tema || "variante-a";
    var forcado = (location.search.match(/modo=(claro|escuro)/) || [])[1];
    var escuro = forcado ? forcado === "escuro" : (window.matchMedia && matchMedia("(prefers-color-scheme: dark)").matches);
    raiz.dataset.theme = tema + (escuro && raiz.dataset.temEscuro === "sim" ? "-escuro" : "");
  })();

  var P = (window.Proto = {
    telas: {},
    acoes: {},
    estado: null,
    offline: false,

    // Registra uma tela: Proto.tela("quadro", { titulo, rota_exemplo, recomendada, rodada_atual: ["a",...], alternativas: { a: { nome, render(ctx) } } })
    tela: function (nome, def) { def.nome = nome; this.telas[nome] = def; },
    // Registra uma ação: Proto.acao("mover", function (estado, dados) { ...; return { ir: "#/quadro", aviso: "Movido" } })
    acao: function (nome, fn) { this.acoes[nome] = fn; },

    esc: function (s) {
      return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
        return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
      });
    },

    // ---------- dados ----------
    // O estado salvo só vale enquanto dados.js não muda: quando o builder troca os dados de exemplo,
    // a "versao" (um resumo do DADOS_INICIAIS) muda e o protótipo recomeça dos dados novos.
    versao: function () {
      var t = JSON.stringify(window.DADOS_INICIAIS || {}), h = 0;
      for (var i = 0; i < t.length; i++) { h = ((h << 5) - h + t.charCodeAt(i)) | 0; }
      return String(h);
    },
    carregar: function () {
      var salvo = null;
      try { salvo = JSON.parse(localStorage.getItem(CHAVE) || "null"); } catch (e) {}
      this.estado = salvo && salvo.versao === this.versao() ? salvo.estado : this.copiar(window.DADOS_INICIAIS || {});
    },
    salvar: function () { try { localStorage.setItem(CHAVE, JSON.stringify({ versao: this.versao(), estado: this.estado })); } catch (e) {} },
    copiar: function (o) { return JSON.parse(JSON.stringify(o)); },
    zerar: function () { localStorage.removeItem(CHAVE); this.carregar(); this.render(); this.aviso("Dados de exemplo restaurados"); },
    esvaziar: function () {
      var vazio = this.copiar(window.DADOS_INICIAIS || {});
      (window.LISTAS_ESVAZIAVEIS || []).forEach(function (k) { vazio[k] = []; });
      this.estado = vazio; this.salvar(); this.render(); this.aviso("Tudo vazio — como na primeira vez");
    },

    // ---------- rotas ----------
    rota: function () {
      var h = (location.hash || "#/").slice(1);
      var partes = h.split("?"), caminho = partes[0].replace(/^\/+/, ""), query = {};
      (partes[1] || "").split("&").forEach(function (kv) {
        if (!kv) return; var p = kv.split("=");
        try { query[decodeURIComponent(p[0])] = decodeURIComponent(p[1] || ""); } catch (e) { /* % malformado: ignora o parâmetro */ }
      });
      var segs = caminho.split("/").filter(Boolean).map(function (s) { try { return decodeURIComponent(s); } catch (e) { return s; } });
      return { tela: segs[0] || window.TELA_INICIAL || Object.keys(this.telas)[0], params: segs.slice(1), query: query };
    },
    ir: function (destino) {
      var q = this.rota().query, extra = [];
      if (q.solo) extra.push("solo=1");
      if (q.alt && destino.indexOf("alt=") < 0 && this.rotaTela(destino) === this.rota().tela) extra.push("alt=" + q.alt);
      location.hash = destino.replace(/^#?/, "") + (extra.length ? (destino.indexOf("?") < 0 ? "?" : "&") + extra.join("&") : "");
    },
    rotaTela: function (destino) { return destino.replace(/^#?\/?/, "").split(/[/?]/)[0]; },

    // Ordem: ?alt= na rota > a versão que o dono deixou aberta nesta tela > a escolhida (escolhas.js) > a recomendada.
    alternativaDe: function (def, query) {
      var escolhas = window.ESCOLHAS || {};
      var chaves = Object.keys(def.alternativas);
      var alt = query.alt;
      if (!def.alternativas[alt]) alt = this.versaoLembrada(def);
      if (!def.alternativas[alt]) alt = escolhas[def.nome] || def.recomendada || chaves[0];
      return def.alternativas[alt] ? alt : chaves[0];
    },
    chavesDaRodada: function (def) { return def.rodada_atual || Object.keys(def.alternativas); },

    // ---------- a versão aberta em cada tela ----------
    // Guardada com a "base" da tela (a escolha registrada + a rodada atual). Quando o builder registra uma escolha
    // ou abre uma rodada nova, a base muda e a lembrança antiga deixa de valer: a tela volta para a escolhida/recomendada.
    baseDe: function (def) { return ((window.ESCOLHAS || {})[def.nome] || "") + "|" + this.chavesDaRodada(def).join(","); },
    versoes: function () { try { return JSON.parse(localStorage.getItem(CHAVE_VERSOES) || "{}") || {}; } catch (e) { return {}; } },
    versaoLembrada: function (def) {
      var v = this.versoes()[def.nome];
      return v && v.base === this.baseDe(def) && this.chavesDaRodada(def).indexOf(v.alt) >= 0 ? v.alt : null;
    },
    lembrarVersao: function (def, alt) {
      var todas = this.versoes();
      if (todas[def.nome] && todas[def.nome].alt === alt && todas[def.nome].base === this.baseDe(def)) return;
      todas[def.nome] = { alt: alt, base: this.baseDe(def) };
      try { localStorage.setItem(CHAVE_VERSOES, JSON.stringify(todas)); } catch (e) {}
    },
    esquecerVersoes: function () {
      localStorage.removeItem(CHAVE_VERSOES);
      var semAlt = "#/" + this.rotaSemAlt(this.rota());
      if (location.hash !== semAlt) location.hash = semAlt; else this.render();
      this.aviso("De volta às versões escolhidas/recomendadas");
    },
    // A rota atual sem ?alt= (mantém o resto: ?como=, ?solo=…)
    rotaSemAlt: function (r) {
      var q = Object.keys(r.query).filter(function (k) { return k !== "alt"; }).map(function (k) { return encodeURIComponent(k) + "=" + encodeURIComponent(r.query[k]); });
      return [r.tela].concat(r.params).map(encodeURIComponent).join("/") + (q.length ? "?" + q.join("&") : "");
    },
    hrefVersao: function (r, k) { var base = this.rotaSemAlt(r); return "#/" + base + (base.indexOf("?") < 0 ? "?" : "&") + "alt=" + encodeURIComponent(k); },

    // Troca a versão da tela atual (painel ou teclado) e avisa qual ficou.
    trocarVersao: function (k) {
      var r = this.rota(), def = this.telas[r.tela]; if (!def || !def.alternativas[k]) return;
      location.hash = this.hrefVersao(r, k);
      this.avisoVersao(k.toUpperCase() + " — " + (def.alternativas[k].nome || ""));
    },
    avisoVersao: function (texto) {
      var velho = document.getElementById("proto-aviso-versao"); if (velho) velho.remove();
      var t = document.createElement("div");
      t.id = "proto-aviso-versao"; t.className = "toast toast-bottom toast-center z-[70] pointer-events-none";
      t.innerHTML = '<div class="alert alert-info shadow py-2 text-sm"></div>';
      t.firstChild.textContent = texto; document.body.appendChild(t);
      clearTimeout(this._avisoVersao); this._avisoVersao = setTimeout(function () { t.remove(); }, 1400);
    },

    // Atalhos (fora de campos de texto; não valem com ?solo=1, que é o modo das molduras e das provas):
    // ← / → : versão anterior / seguinte desta tela · 1–9 : a versão nessa posição · a letra da versão (A, B, F…) : essa versão.
    teclado: function (e) {
      if (e.defaultPrevented || e.metaKey || e.ctrlKey || e.altKey || e.isComposing) return;
      var alvo = e.target, tag = alvo && alvo.tagName;
      if (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT" || (alvo && alvo.isContentEditable)) return;
      var r = this.rota(), def = this.telas[r.tela];
      if (!def || r.query.solo) return;
      var chaves = this.chavesDaRodada(def), atual = this.alternativaDe(def, r.query), i = chaves.indexOf(atual), k = null;
      if (e.key === "ArrowRight") k = chaves[(i + 1) % chaves.length];
      else if (e.key === "ArrowLeft") k = chaves[(i - 1 + chaves.length) % chaves.length];
      else if (/^[1-9]$/.test(e.key)) k = chaves[Number(e.key) - 1];
      else if (/^[a-z]$/i.test(e.key) && chaves.indexOf(e.key.toLowerCase()) >= 0) k = e.key.toLowerCase();
      else return;
      e.preventDefault();
      if (chaves.length < 2) { this.avisoVersao("Esta tela tem uma versão só"); return; }
      if (k && k !== atual) this.trocarVersao(k);
    },

    // ---------- desenho ----------
    render: function () {
      var r = this.rota(), def = this.telas[r.tela], alvo = document.getElementById("tela");
      if (!alvo) return;
      if (!def) { alvo.innerHTML = '<div class="p-6">Tela "' + this.esc(r.tela) + '" não existe neste protótipo.</div>'; return; }
      // ?como=<id da pessoa> (usado pelo passeio): abre a tela já "vendo como" essa pessoa
      if (r.query.como && (this.estado.pessoas || []).some(function (p) { return p.id === r.query.como; })) {
        this.estado.sessao = this.estado.sessao || {};
        if (this.estado.sessao.pessoa_id !== r.query.como) { this.estado.sessao.pessoa_id = r.query.como; this.salvar(); }
      }
      var alt = this.alternativaDe(def, r.query);
      // A versão aberta pelo dono fica lembrada para quando ele voltar a esta tela (as molduras ?solo=1 não contam).
      if (!r.query.solo && def.alternativas[r.query.alt]) this.lembrarVersao(def, alt);
      document.title = (def.titulo || def.nome) + " — protótipo";
      alvo.innerHTML = def.alternativas[alt].render({ estado: this.estado, params: r.params, query: r.query, esc: this.esc, P: this });
      raiz.dataset.alternativa = alt;
      this.painel(r, def, alt);
      if (!r.query.manter_rolagem) window.scrollTo(0, 0);
    },

    aviso: function (texto, tipo) {
      var t = document.getElementById("proto-avisos");
      if (!t) { t = document.createElement("div"); t.id = "proto-avisos"; t.className = "toast toast-top toast-center z-50"; document.body.appendChild(t); }
      var a = document.createElement("div");
      a.className = "alert " + (tipo === "erro" ? "alert-error" : "alert-success") + " shadow";
      a.textContent = texto; t.appendChild(a);
      setTimeout(function () { a.remove(); }, 2600);
    },

    // ---------- ações ----------
    fazer: function (nome, dados) {
      var fn = this.acoes[nome];
      if (!fn) { this.aviso('Ação "' + nome + '" ainda não existe no protótipo', "erro"); return; }
      if (this.offline) { this.aviso("Sem internet — tente de novo em instantes", "erro"); return; }
      var res = fn(this.estado, dados || {}) || {};
      this.salvar();
      if (res.aviso) this.aviso(res.aviso, res.tipo);
      if (res.ir) this.ir(res.ir); else this.render();
    },

    // ---------- painel do protótipo ----------
    painel: function (r, def, alt) {
      var velho = document.getElementById("proto-painel"); if (velho) velho.remove();
      if (r.query.solo) return;
      var self = this, chaves = this.chavesDaRodada(def);
      var pessoas = (this.estado.pessoas || []).map(function (p) {
        var sel = self.estado.sessao && self.estado.sessao.pessoa_id === p.id ? " selected" : "";
        return '<option value="' + self.esc(p.id) + '"' + sel + ">" + self.esc(p.nome) + (p.papel ? " — " + self.esc(p.papel) : "") + "</option>";
      }).join("");
      var el = document.createElement("div");
      el.id = "proto-painel";
      el.innerHTML =
        '<details class="dropdown dropdown-top dropdown-end fixed bottom-20 right-3 md:bottom-4 z-[60]">' +
        '<summary class="btn btn-xs btn-neutral opacity-80 shadow">Protótipo' + (chaves.length > 1 ? " · " + this.esc(alt.toUpperCase()) : "") + "</summary>" +
        '<div class="dropdown-content card card-sm bg-base-100 border border-base-300 shadow w-72 mb-2"><div class="card-body gap-2 text-sm">' +
        '<p class="font-semibold">Tela: ' + this.esc(def.titulo || def.nome) + "</p>" +
        '<div class="join">' + chaves.map(function (k) {
          return '<a class="join-item btn btn-xs' + (k === alt ? " btn-primary" : "") + '" href="' + self.esc(self.hrefVersao(r, k)) + '" title="' + self.esc(def.alternativas[k] ? def.alternativas[k].nome : k) + '">' + self.esc(k.toUpperCase()) + "</a>";
        }).join("") + "</div>" +
        (def.alternativas[alt] && def.alternativas[alt].nome ? '<p class="text-xs">' + this.esc(alt.toUpperCase() + " — " + def.alternativas[alt].nome) + "</p>" : "") +
        (chaves.length > 1 ? '<p class="text-xs opacity-70">Teclado: ← → trocam a versão · 1–' + chaves.length + " ou a letra vão direto. A versão que você deixar aberta continua quando voltar a esta tela.</p>" : "") +
        (chaves.length < 2 ? '<p class="text-xs opacity-70">' + ((window.ESCOLHAS || {})[def.nome] ? "Esta é a versão que você escolheu." : "Esta tela ainda tem uma versão só (provisória): as alternativas dela vêm numa próxima rodada.") + "</p>" :
          '<a class="link text-xs" href="vitrine.html?tela=' + encodeURIComponent(def.nome) + '" target="_blank">Ver as ' + chaves.length + ' alternativas lado a lado</a>') +
        (pessoas ? '<label class="text-xs">Ver como<select class="select select-sm w-full" id="proto-pessoa">' + pessoas + "</select></label>" : "") +
        '<label class="label text-xs"><input type="checkbox" class="toggle toggle-sm" id="proto-offline"' + (this.offline ? " checked" : "") + "> Simular sem internet</label>" +
        '<div class="flex flex-wrap gap-2"><button class="btn btn-xs" id="proto-vazio">Ver tudo vazio</button><button class="btn btn-xs" id="proto-zerar">Dados de exemplo</button>' +
        '<button class="btn btn-xs" id="proto-versoes" title="Todas as telas voltam para a versão escolhida (ou a recomendada)">Versões padrão</button></div>' +
        '<p class="text-xs opacity-60">Nada aqui é de verdade: tudo fica só neste navegador.</p>' +
        "</div></div></details>";
      document.body.appendChild(el);
      var sel = document.getElementById("proto-pessoa");
      if (sel) sel.onchange = function () { self.estado.sessao = self.estado.sessao || {}; self.estado.sessao.pessoa_id = sel.value; self.salvar(); self.render(); };
      document.getElementById("proto-offline").onchange = function (e) { self.offline = e.target.checked; };
      document.getElementById("proto-vazio").onclick = function () { self.esvaziar(); };
      document.getElementById("proto-zerar").onclick = function () { self.zerar(); };
      document.getElementById("proto-versoes").onclick = function () { self.esquecerVersoes(); };
    },

    iniciar: function () {
      var self = this;
      this.carregar();
      document.addEventListener("click", function (e) {
        var a = e.target.closest("[data-acao]:not(form)");
        if (a) { e.preventDefault(); self.fazer(a.dataset.acao, Object.assign({}, a.dataset)); return; }
        var ir = e.target.closest("[data-ir]");
        if (ir) { e.preventDefault(); self.ir(ir.dataset.ir); }
      });
      document.addEventListener("submit", function (e) {
        var f = e.target.closest("form[data-acao]"); if (!f) return;
        e.preventDefault();
        var dados = Object.assign({}, f.dataset), fd = new FormData(f);
        fd.forEach(function (v, k) { dados[k] = v instanceof File ? (v.name ? { nome: v.name, tamanho: v.size } : null) : v; });
        self.fazer(f.dataset.acao, dados);
      });
      document.addEventListener("keydown", function (e) { self.teclado(e); });
      window.addEventListener("hashchange", function () { self.render(); });
      this.render();
    }
  });
})();
