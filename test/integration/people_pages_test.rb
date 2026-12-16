require "test_helper"

# Pessoas and a person's page (spec/04 §4, K-03; the owner's picks C of `pessoas` and D of `pessoa`), read-only on the
# bakery: everyone by relation, whoever owes the owner first; a person's card beside what they owe, what the owner owes
# them and the decisions made together.
class PeoplePagesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, QueryCounting

  test "asks for the owner's session before showing anyone" do
    get people_path
    assert_response :unauthorized

    get person_path("marina-demo")
    assert_response :unauthorized
  end

  test "lists everyone but the owner by relation, with what they owe and when they last met" do
    sign_in_as_owner
    get people_path

    assert_response :success
    assert_select "h1", count: 1, text: "Pessoas"
    assert_select "header p", text: "5 pessoas, contando você. O agente usa esta lista para saber de quem cada reunião fala."
    assert_equal [ "Sócios · 1", "Equipe · 1", "Outros · 2" ], css_select("main h2").map { it.text.squish }
    assert_equal %w[ marina-demo heitor-demo caio-demo sonia-demo ], css_select("[data-person]").map { it["data-person"] }
    assert_select "[data-person=caio-demo]" do
      assert_select "a[href=?]", "/pessoas/caio-demo", text: "Caio-demo"
      assert_select "*", text: "empreiteiro da reforma"
      assert_select "a.b-code[href=?]", "/tarefas/TASK-0903", text: "TASK-0903"
      assert_select "[data-last]", text: "há 4 dias"
    end
    assert_select "[data-person=sonia-demo] [data-last]", text: "não consta"
    assert_select "[data-person=voce]", count: 0
    assert_no_match(/translation missing|undefined|NaN/i, response.body)
  end

  # A fresh install opens Pessoas before the owner's record exists (spec/08 §4).
  test "renders everyone and a person's page before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    sign_in_as_owner

    get people_path
    assert_response :success
    assert_select "[data-person=marina-demo]"

    get person_path("marina-demo")
    assert_response :success
    assert_select "h1", text: "Marina-demo"
  end

  test "says only the owner is there when nobody else is" do
    Person.where(owner: false).find_each { it.update!(merged_into: people(:voce)) }
    sign_in_as_owner
    get people_path

    assert_select "header p", text: /Só você por enquanto/
    assert_select "[data-people-empty]", text: /O agente cria pessoas quando lê reuniões e documentos/
    assert_select "[data-person]", count: 0
  end

  test "shows a person's card beside what is owed each way and the decisions made together" do
    sign_in_as_owner
    get person_path("marina-demo")

    assert_response :success
    assert_select "h1", count: 1, text: "Marina-demo"
    assert_select "a[href=?]", "/pessoas", text: "← Pessoas"
    assert_select "[data-profile]" do
      assert_select "dd", text: "sócia"
      assert_select "dd", text: "há 4 dias"
      assert_select "dd", text: "marina-demo@example.com"
      assert_select ".badge", text: "Mari-demo"
      assert_select ".badge", text: "Chef-demo"
    end
    assert_select "[data-where]", text: /Não te deve nada\. Você deve 1\. 1 decisão juntos, a última em 30\/11\. Última conversa registrada: Reunião da obra, há 4 dias\./
    assert_select "[data-owes-me]", text: /Não te deve nada agora/
    assert_select "[data-i-owe] li[data-task=TASK-0908]" do
      assert_select "a.b-code[href=?]", "/tarefas/TASK-0908"
      assert_select ".text-error", text: "venceu há 2 dias"
    end
    assert_select "[data-decisions] li[data-decision=DEC-0901]", text: /Manter o forno a lenha na reforma.*\(substituída\)/m do
      assert_select ".badge", text: "[declarado]"
    end
    assert_equal %w[ PROJ-91 PROJ-92 ], css_select("[data-projects] li").map { it["data-project"] }
    assert_equal %w[ SRC-0901 SRC-0903 ], css_select("[data-documents] li").map { it["data-document"] }
    assert_select "[data-documents] a[href=?]", "/documentos/SRC-0901", text: "Reunião da obra"
    assert_no_match(/translation missing|undefined|NaN/i, response.body)
  end

  test "shows what someone owes the owner, with its due date" do
    sign_in_as_owner
    get person_path("caio-demo")

    assert_select "[data-owes-me] li[data-task=TASK-0903]", text: /Receber o orçamento do forno novo.*qua 16\/12/m
    assert_select "[data-where]", text: /Te deve 1 \(TASK-0903, vence qua 16\/12\)\./
    assert_select "[data-i-owe]", text: /Você não deve nada a esta pessoa/
  end

  test "keeps the owner's own page to his decisions, projects and documents" do
    sign_in_as_owner
    get person_path("voce")

    assert_select "h1", text: "Você (demo)"
    assert_select "[data-owes-me], [data-i-owe], [data-where]", count: 0
    assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], css_select("[data-decisions] li").map { it["data-decision"] }
  end

  test "opens the page of the person a merged one now lives in, and answers 404 for nobody" do
    people(:sonia_demo).update!(merged_into: people(:marina_demo))
    sign_in_as_owner

    get person_path("sonia-demo")
    assert_redirected_to person_path("marina-demo")

    get person_path("ninguem-demo")
    assert_response :not_found
  end

  test "renders the people and a person's page in the same number of queries however much there is" do
    sign_in_as_owner
    record = ->(titles) do
      acting_as(:owner) do
        Task.open(title: titles.first, people: [ "marina-demo" ], project: "PROJ-92")
        Task.open(title: titles.second, owner: "marina-demo", list: "waiting", due_on: "2026-12-20")
        Decision.make(title: titles.third, decided_by: [ "eu", "marina-demo" ], project: "PROJ-92")
      end
    end
    read = -> { [ queries_in { get people_path }, queries_in { get person_path("marina-demo") } ] }

    record.call([ "Provar o panetone", "Mandar as fotos do bolo", "Panetone só por encomenda" ])
    before = read.call
    record.call([ "Lavar as formas de pudim", "Trazer o laudo da balança", "Rabanada todo sábado" ])

    assert_equal before, read.call
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
