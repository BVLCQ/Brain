require "test_helper"

# Decisões (spec/04 §4, K-03; the owner's pick C of `decisoes`): the list beside the open decision, a superseded one
# struck through and pointing to what replaced it, read-only on the bakery.
class DecisionsPageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, QueryCounting

  test "asks for the owner's session before showing decisions" do
    get decisions_path

    assert_response :unauthorized
  end

  test "lists every decision, newest first, the superseded one struck through with its successor" do
    sign_in_as_owner
    get decisions_path

    assert_response :success
    assert_select "h1", count: 1, text: "Decisões"
    assert_select "header p", text: "O que foi decidido, por quem e por quê. 3 decisões · 1 substituída."
    assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], css_select("[data-decision]").map { it["data-decision"] }
    assert_select "[data-decision=DEC-0901]" do
      assert_select ".line-through", text: "Manter o forno a lenha na reforma"
      assert_select "a[href=?]", "/decisoes/DEC-0902", text: "→ DEC-0902"
    end
    assert_select "[data-decision=DEC-0902] .line-through", count: 0
    assert_no_match(/translation missing|undefined|NaN/i, response.body)
  end

  # A fresh install opens Decisões before the owner's record exists (spec/08 §4).
  test "renders the decisions before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    sign_in_as_owner

    [ decisions_path, decision_path("DEC-0901") ].each do |path|
      get path

      assert_response :success
      assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], css_select("[data-decision]").map { it["data-decision"] }
    end
  end

  test "opens the newest decision in force beside the list" do
    sign_in_as_owner
    get decisions_path

    assert_select "[data-decision=DEC-0902][aria-current=true]"
    assert_select "[data-decision-detail=DEC-0902]" do
      assert_select "h2", text: "Usar um forno misto, a lenha e a gás"
      assert_select ".badge", text: "ativa"
      assert_select "dd", text: "qui 10/12 · há 4 dias"
      assert_select "dd a[href=?]", "/pessoas/caio-demo", text: "Caio-demo"
      assert_select "dd a[href=?]", "/pessoas/voce", text: "Você (demo)"
      assert_select "dd", text: "Orçamento do Caio-demo para a reforma."
      assert_select "dd", text: "Assa o pão de fermentação natural e dá conta dos doces de Natal."
      assert_select "dd .b-code", text: "SRC-0001"
      assert_select "dd a.b-code[href=?]", "/documentos/SRC-0001", count: 0
      assert_select "dd .badge", text: "[observado]"
      assert_select "dd a[href=?]", "/decisoes/DEC-0901", text: "Manter o forno a lenha na reforma"
    end
  end

  test "opens a decision at its code, the superseded one with what replaced it and why" do
    sign_in_as_owner
    get decision_path("DEC-0901")

    assert_response :success
    assert_select "[data-decision=DEC-0901][aria-current=true]"
    assert_select "[data-decision-detail=DEC-0901]" do
      assert_select "h2.line-through", text: "Manter o forno a lenha na reforma"
      assert_select ".badge", text: "substituída"
      assert_select "dd a[href=?]", "/decisoes/DEC-0902", text: "→ DEC-0902 Usar um forno misto, a lenha e a gás"
      assert_select "dd", text: /motivo: o forno misto mantém a lenha e corta o gasto com gás/
      assert_select "dd", text: /painel/
    end
  end

  test "takes a decision's legacy code, says when it has no reason, and answers 404 for none" do
    sign_in_as_owner

    get "/decisoes/D-903"
    assert_select "[data-decision-detail=DEC-0903] dd", text: "Sem motivo registrado."

    get "/decisoes/DEC-9999"
    assert_response :not_found
  end

  test "links the source when Brain holds that original" do
    decisions(:forno_misto).update!(source: "SRC-0901")
    sign_in_as_owner
    get decisions_path

    assert_select "[data-decision-detail] dd a.b-code[href=?]", "/documentos/SRC-0901", text: "SRC-0901"
  end

  test "says there is no decision yet" do
    Decider.delete_all
    Decision.update_all(superseded_by_id: nil)
    Decision.delete_all
    sign_in_as_owner
    get decisions_path

    assert_select "[data-decisions-empty]", text: /Nenhuma decisão registrada/
    assert_select "[data-decision-detail]", count: 0
  end

  test "renders the decisions in the same number of queries however many there are" do
    sign_in_as_owner
    record = ->(titles) { acting_as(:owner) { titles.each { Decision.make(title: it, decided_by: [ "eu", "marina-demo" ], project: "PROJ-92") } } }

    record.call([ "Panetone só por encomenda" ])
    before = queries_in { get decisions_path }
    record.call([ "Rabanada todo sábado", "Pão de mel na vitrine" ])

    assert_equal before, queries_in { get decisions_path }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
