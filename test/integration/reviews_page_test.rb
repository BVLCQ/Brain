require "test_helper"

# Revisão (spec/04 §4–5, E-09; the owner's pick A of `revisao`): the one queue with one anatomy, filtered by kind, the
# item the address names open with its gate shown read-only, the others one line each, read-only on the bakery.
class ReviewsPageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, QueryCounting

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
    assert_select "header p", text: "4 itens esperam uma decisão sua. O agente só propõe e pergunta; nunca aprova."
    assert_equal %w[ PROP-0901 PROP-0902 PROP-0904 ASK-0901 ], css_select("[data-review]").map { it["data-review"] }

    assert_select "li[aria-current=true][data-review=PROP-0901] article[data-review-item=PROP-0901][data-gate=confirm]" do
      assert_select ".badge.badge-ghost", text: "proposta"
      assert_select "a.b-code[href=?]", "/revisao/PROP-0901", text: "PROP-0901"
      assert_select ".badge", text: "[observado]"
      assert_select "span", text: "há 3 dias"
      assert_select "h2", text: "Encomendar o forno novo leva 2h com a visita do fornecedor"
      assert_select "[data-why]" do
        assert_select "p", text: "Por que está aqui"
        assert_select "p", text: "Na reunião da obra de 10/12, o fornecedor pediu uma visita antes do pedido"
      end
      assert_select "p", text: /Evidência:\s+SRC-0001/
      assert_select "p", text: /Se aceitar: Atualizar TASK-0902 \(Encomendar o forno novo\)/
      assert_select "[data-gate-rule]", text: "Aceitar aplica o efeito; rejeitar pede um motivo."
      assert_select "a[href=?]", "/revisao/PROP-0901", text: "Abrir a proposta"
    end
    assert_select "article[data-review-item]", count: 1
    assert_select "li[data-review=ASK-0901]" do
      assert_select "a[href=?]", "/revisao?item=ASK-0901", text: "Quem é \"o empreiteiro\"?"
      assert_select "a[href=?][aria-label=?]", "/revisao/ASK-0901", "Abrir ASK-0901", text: "Abrir"
    end
    assert_select "li[data-review=PROP-0904]" do
      assert_select "a[href=?][aria-label=?]", "/revisao?item=PROP-0904", "Ver payload de PROP-0904", text: "Ver payload"
      assert_select "a", text: "Abrir", count: 0
    end
    assert_no_match(/translation missing|undefined|NaN/i, response.body)
  end

  test "writes nothing: no form, no accept, reject or answer control" do
    sign_in_as_owner
    get reviews_path(item: "ASK-0901")

    assert_select "main form, main button[type=submit], main input, main textarea", count: 0
  end

  test "filters by kind and keeps the whole queue's counts" do
    sign_in_as_owner
    get reviews_path(tipo: "perguntas")

    assert_equal %w[ ASK-0901 ], css_select("[data-review]").map { it["data-review"] }
    assert_select "[data-review-filters]" do
      assert_select "a[data-review-filter=all][href=?]", "/revisao", text: /Todas\s+4/
      assert_select "a[data-review-filter=proposal][href=?]", "/revisao?tipo=propostas", text: /Propostas\s+3/
      assert_select "a[data-review-filter=ask][aria-current=page]", text: /Perguntas\s+1/
      assert_select "a[data-review-filter=dupe]", count: 0
    end
    assert_select "article[data-review-item=ASK-0901][data-gate=answer]" do
      assert_equal [ "caio-demo", "outra pessoa", "não sei" ], css_select("[data-option]").map(&:text)
      assert_select "a[href=?]", "/revisao/ASK-0901", text: "Abrir a conversa"
    end
  end

  test "opens the item the address names: a door with its exact payload, a plan change with its structural gate" do
    sign_in_as_owner

    get reviews_path(item: "PROP-0904")
    assert_select "li[aria-current=true][data-review=PROP-0904] article[data-gate=exact_payload]" do
      assert_select ".badge.badge-info", text: "proposta"
      assert_select "[data-payload]", text: /Abrir issue pública: Atalho para duplicar uma tarefa/
      assert_select "[data-gate-rule]", text: /nunca em lote/
    end

    get reviews_path(tipo: "propostas", item: "PROP-0902")
    assert_select "li[aria-current=true][data-review=PROP-0902] article[data-gate=structural]"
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
      assert_select "a.btn", count: 0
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

    assert_select "header p", text: "O único lugar de decisões: propostas, perguntas e duplicatas."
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
    assert_includes response.body, "&lt;script&gt;alert(&quot;prop&quot;)&lt;/script&gt; trocar a farinha"
    assert_includes response.body, "&lt;img src=x onerror=alert(1)&gt;"

    get reviews_path(tipo: "perguntas", item: "ASK-0001")
    assert_select "main b, main i", count: 0
    assert_select "[data-option]", text: "<i>eu</i>"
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
