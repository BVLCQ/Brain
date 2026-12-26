require "test_helper"

# Revisão (spec/04 §4–5, E-09; the owner's pick A of `revisao`): the one queue with one anatomy, filtered by kind, the
# item the address names open with its decision (P3-08), the others one line each with their primary action.
class ReviewsPageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing the queue" do
    get reviews_path

    assert_response :unauthorized
    assert_select "[data-review]", count: 0
  end

  test "lists the whole queue, the first item open with its gate and the others one line each" do
    sign_in_as_owner
    get reviews_path

    assert_response :success
    assert_select "h1", count: 1, text: "Revisão"
    assert_select "header p", text: "5 itens esperam uma decisão sua. O agente só propõe e pergunta; nunca aprova."
    assert_equal %w[ PROP-0901 PROP-0902 PROP-0904 ASK-0901 ASK-0904 ], css_select("[data-review]").map { it["data-review"] }

    assert_select "li[aria-current=true][data-review=PROP-0901] article[data-review-item=PROP-0901][data-gate=confirm]" do
      assert_select ".badge.badge-ghost", text: "proposta"
      assert_select "a.b-code[href=?]", "/revisao/PROP-0901", text: "PROP-0901"
      assert_select ".badge", text: "[observado]"
      assert_select "span", text: "há 3 dias"
      assert_select "h2", text: "“Encomendar o forno novo leva 2h com a visita do fornecedor”"
      assert_select "[data-why]" do
        assert_select "p", text: "Por que está aqui"
        assert_select "p", text: "“Na reunião da obra de 10/12, o fornecedor pediu uma visita antes do pedido”"
      end
      assert_select "p", text: /Evidência:\s+SRC-0001/
      assert_select "p", text: /Se aceitar: Atualizar TASK-0902 \(“Encomendar o forno novo”\)/
      assert_select "[data-gate-rule]", text: "Aceitar aplica o efeito; rejeitar pede um motivo."
      assert_select "a[href=?]", "/revisao/PROP-0901", text: "Abrir a proposta"
    end
    assert_select "article[data-review-item]", count: 1
    assert_select "li[data-review=ASK-0901]" do
      assert_select "a[href=?]", "/revisao?item=ASK-0901", text: "Quem é \"o empreiteiro\"?"
      assert_select "a[href=?][aria-label=?]", "/revisao/ASK-0901", "Responder ASK-0901", text: "Responder"
      assert_select "input[type=checkbox]", count: 0
    end
    assert_select "li[data-review=PROP-0904]" do
      assert_select "a[href=?][aria-label=?]", "/revisao?item=PROP-0904", "Ver payload de PROP-0904", text: "Ver payload"
      assert_select "form, input[type=checkbox]", count: 0
    end
    assert_select "li[data-review=PROP-0902]" do
      assert_select "form[action=?][method=post] button[aria-label=?]", "/revisao/PROP-0902/aceite", "Aceitar PROP-0902", text: "Aceitar"
      assert_select "form[action=?] input[name='gate[ticket]']", "/revisao/PROP-0902/aceite", count: 0
      assert_select "input[type=checkbox][name='codes[]'][value=PROP-0902][form=review-batch]"
    end
    assert_no_broken_text
  end

  test "opens a question with its options to pick and Responder (r), which the gate's dialog confirms" do
    sign_in_as_owner
    get reviews_path(item: "ASK-0901")

    assert_select "article[data-review-item=ASK-0901] form[action=?][method=post]", "/revisao/ASK-0901/resposta" do
      assert_equal [ "caio-demo", "outra pessoa", "não sei" ], css_select("input[type=radio][name=answer]").map { it["value"] }
      assert_select "input[type=radio][checked]", count: 1
      assert_select "button[type=submit][data-command=review-answer][aria-keyshortcuts=r]", text: "Responder"
      assert_select "input[name='gate[ticket]']", count: 0
    end
    assert_select "article[data-review-item=ASK-0901] a[href=?]", "/revisao/ASK-0901", text: "Abrir a conversa"
  end

  test "opens a proposal with Aceitar (a), carrying the gate's ticket inline, and Rejeitar (x)" do
    sign_in_as_owner
    get reviews_path(item: "PROP-0902")

    assert_select "article[data-review-item=PROP-0902] [data-review-actions]" do
      assert_select "form[action=?] button[data-command=review-accept][aria-keyshortcuts=a]", "/revisao/PROP-0902/aceite", text: "Aceitar"
      assert_select "form[action=?] input[name='gate[ticket]']", "/revisao/PROP-0902/aceite", count: 1
      assert_select "form[action=?] button[data-command=review-reject][aria-keyshortcuts=x]", "/revisao/PROP-0902/rejeicao", text: "Rejeitar"
    end
  end

  test "asks the new effort with a reestimate's Aceitar, which then goes through the dialog" do
    sign_in_as_owner
    get reviews_path(item: "PROP-0901")

    assert_select "form[data-review-accept=PROP-0901][action=?]", "/revisao/PROP-0901/aceite" do
      assert_select "input[name=effort][required][placeholder=?]", "90m · 2h · 1h30"
      assert_select "input[name='gate[ticket]']", count: 0
    end
  end

  test "offers a door no Aceitar, only its exact text and Rejeitar" do
    sign_in_as_owner
    get reviews_path(item: "PROP-0904")

    assert_select "article[data-review-item=PROP-0904]" do
      assert_select "[data-door-note]", text: /não se aceita com um clique/
      assert_select "form[action=?]", "/revisao/PROP-0904/aceite", count: 0
      assert_select "form[action=?] button", "/revisao/PROP-0904/rejeicao", text: "Rejeitar"
    end
    assert_select "input[type=checkbox][value=PROP-0904]", count: 0
  end

  test "shows the batch bar for proposals only: Aceitar selecionadas (s) and Aceitar todas (t)" do
    sign_in_as_owner
    get reviews_path

    assert_select "[data-review-batch]" do
      assert_select "form#review-batch[action=?] button[data-command=review-batch-selected][aria-keyshortcuts=s]", "/revisao/aceite-em-lote", text: "Aceitar selecionadas"
      assert_select "form[action=?] button[data-command=review-batch-all][aria-keyshortcuts=t]", "/revisao/aceite-em-lote", text: "Aceitar a proposta (1)"
      assert_equal %w[ PROP-0902 ], css_select("input[name='codes[]'][type=hidden]").map { it["value"] }
    end
    assert_equal %w[ PROP-0902 ], css_select("input[type=checkbox][name='codes[]']").map { it["value"] }
    assert_select "li[data-review=PROP-0901] input[type=checkbox]", count: 0, message: "a reestimate takes its effort alone"

    get reviews_path(tipo: "perguntas")
    assert_select "[data-review-batch]", count: 0
  end

  test "filters by kind and keeps the whole queue's counts" do
    sign_in_as_owner
    get reviews_path(tipo: "perguntas")

    assert_equal %w[ ASK-0901 ASK-0904 ], css_select("[data-review]").map { it["data-review"] }
    assert_select "[data-review-filters]" do
      assert_select "a[data-review-filter=all][href=?]", "/revisao", text: /Todas\s+5/
      assert_select "a[data-review-filter=proposal][href=?]", "/revisao?tipo=propostas", text: /Propostas\s+3/
      assert_select "a[data-review-filter=ask][aria-current=page]", text: /Perguntas\s+2/
      assert_select "a[data-review-filter=dupe]", count: 0
    end
    assert_select "article[data-review-item=ASK-0901][data-gate=answer]" do
      assert_equal [ "“caio-demo”", "“outra pessoa”", "“não sei”" ], css_select("[data-answer-option]").map { it.text.squish }
      assert_select "a[href=?]", "/revisao/ASK-0901", text: "Abrir a conversa"
    end
  end

  test "opens the item the address names: a door with its exact payload, a plan change with its structural gate" do
    sign_in_as_owner

    get reviews_path(item: "PROP-0904")
    assert_select "li[aria-current=true][data-review=PROP-0904] article[data-gate=exact_payload]" do
      assert_select ".badge.badge-info", text: "proposta"
      assert_select "[data-payload]", text: /Abrir issue pública: Atalho para duplicar uma tarefa/
      assert_select "[data-gate-rule]", text: /nunca é aceita com um clique nem em lote/
    end

    get reviews_path(tipo: "propostas", item: "PROP-0902")
    assert_select "li[aria-current=true][data-review=PROP-0902] article[data-gate=structural] [data-gate-rule]",
      text: "Mudança no plano: aceitar só registra o seu sim; o plano não muda por aqui."
    assert_select "li[data-review=PROP-0901] a[href=?]", "/revisao?item=PROP-0901&tipo=propostas"
  end

  test "opens the item the address names in any accepted form of its code" do
    sign_in_as_owner

    %w[ prop-904 PROP-904 R-904 ].each do |code|
      get reviews_path(item: code)
      assert_select "li[aria-current=true][data-review=PROP-0904]", 1, "?item=#{code}"
    end
  end

  test "opens a duplicate pair in place, with no page of its own" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    sign_in_as_owner
    get reviews_path(tipo: "duplicadas")

    assert_select "li[aria-current=true][data-review='DUPE:TASK-0001:TASK-0901'] article[data-gate=merge]" do
      assert_select ".badge", text: "duplicata"
      assert_select ".b-code", count: 0
      assert_select "p", text: "título: forno, lenha"
      assert_select "[data-gate-rule]", text: "Unificar as duas tarefas, ou manter as duas com um motivo."
      assert_select "[data-merge-effect]", text: /TASK-0901 entra em TASK-0001/
      assert_select "form[action=?] input[name=into][value=TASK-0001]", "/tarefas/TASK-0901/unificacao"
      assert_select "form[action=?] input[name='gate[ticket]']", "/tarefas/TASK-0901/unificacao"
      assert_select "form[action=?] button[aria-keyshortcuts=a]", "/tarefas/TASK-0901/unificacao", text: "Unir"
      assert_select "form[action=?] input[name=other][value=TASK-0001]", "/tarefas/TASK-0901/nao-duplicada"
      assert_select "form[action=?] button[aria-keyshortcuts=x]", "/tarefas/TASK-0901/nao-duplicada", text: "Manter as duas"
    end
    assert_select "a[data-review-filter=dupe][aria-current=page]", text: /Duplicadas\s+1/
  end

  test "says when a kind has no item, and answers 404 for a kind it does not know" do
    sign_in_as_owner

    get reviews_path(tipo: "duplicadas")
    assert_select "[data-reviews-none]", text: /Nenhum item deste tipo/
    assert_select "[data-reviews-none] a[href=?]", "/revisao", text: "Ver todas"
    assert_select "a[data-review-filter=dupe][aria-current=page]", text: /Duplicadas\s+0/

    get reviews_path(tipo: "portas")
    assert_response :not_found
  end

  test "says nothing waits for the owner when the queue is empty" do
    Proposal.update_all(status: "obsoleta")
    Question.update_all(status: "descartada")
    sign_in_as_owner
    get reviews_path

    assert_select "header p", text: "O único lugar de decisões: propostas, perguntas, duplicatas e envios."
    assert_select "[data-reviews-empty] h2", text: "Nada esperando você"
    assert_select "[data-reviews-empty] a[href=?]", Nav::DONE_ALONE_PATH
    assert_select "[data-review-filters], [data-review]", count: 0
  end

  test "escapes what an agent wrote in a proposal and a question" do
    acting_as(:agent) do
      Proposal.propose(kind: "outro", summary: "<script>alert(\"prop\")</script> trocar a farinha", evidence: "<img src=x onerror=alert(1)>",
        **provenance_of(:agent))
      Question.ask(text: "<b>Quem</b> assina?", options: [ "<i>eu</i>" ], **provenance_of(:agent))
    end
    sign_in_as_owner

    get reviews_path(tipo: "propostas", item: "PROP-0001")
    assert_select "main script, main img, main b, main i", count: 0
    assert_select "[data-item-title]", text: /\A“<script>alert\(\["\]prop\["\]\)<\/script> trocar a farinha”/
    assert_includes response.body, "&lt;img src=x onerror=alert(1)&gt;"

    get reviews_path(tipo: "perguntas", item: "ASK-0001")
    assert_select "main b, main i", count: 0
    assert_select "[data-answer-option]", text: "“<i>eu</i>”"
    assert_select "input[type=radio][value=?]", "<i>eu</i>"
  end

  test "renders the queue in the same number of queries however many items wait" do
    sign_in_as_owner
    ask = ->(texts) { acting_as(:agent) { texts.each { Question.ask(text: it, context: [ "TASK-0902" ], **provenance_of(:agent)) } } }
    propose = ->(summaries) { acting_as(:agent) { summaries.each { Proposal.propose(kind: "fechar-acao", target: "TASK-0906", summary: it, **provenance_of(:agent)) } } }

    ask.call([ "Qual farinha para o panetone?" ])
    propose.call([ "Fechar a compra da farinha" ])
    before = queries_in { get reviews_path }
    ask.call([ "Quem entrega a lenha?", "Abrimos no feriado?" ])
    propose.call([ "A farinha chegou", "A farinha foi conferida" ])

    assert_equal before, queries_in { get reviews_path }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
