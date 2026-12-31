require "test_helper"

# Linha do tempo (spec/04 §4, K-03; the owner's pick D of `linha`, with his change): the last 90 days by day, the
# filters by kind, project and person in a column beside them, each listing only what still has an item under the
# filters above it, read-only on the bakery.
class TimelinePageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing the timeline" do
    get timeline_path

    assert_response :unauthorized
  end

  test "lists what happened by day, newest first" do
    sign_in_as_owner
    get timeline_path

    assert_response :success
    assert_select "h1", count: 1, text: "Linha do tempo"
    assert_select "[data-count]", text: "9 eventos"
    assert_equal [ "sáb 12/12", "qui 10/12", "qua 09/12", "ter 08/12", "sáb 05/12", "seg 30/11" ], css_select("[data-day] h2").map { it.text.squish }
    assert_select "[data-day='2026-12-10'] li[data-item=DEC-0902]" do
      assert_select "a.b-code[href=?]", "/decisoes/DEC-0902"
      assert_select "*", text: "Usar um forno misto, a lenha e a gás"
      assert_select "*", text: /Caio-demo, Você \(demo\)/
      assert_select ".badge", text: "decisão"
    end
    assert_select "li[data-item=SRC-0901]", text: /PROJ-91/
    # The page's words are his; a program is served Brain 2's (TimelineTest).
    assert_select "li[data-item=TASK-0906] .badge", text: "tarefa fechada"
    assert_select "li[data-item=WIN-0902] .badge", text: "conquista"
    assert_select "a", text: "Limpar filtros", count: 0
    assert_no_broken_text
  end

  test "offers the kinds, projects and people with items, each with its count, and hides the people with none" do
    sign_in_as_owner
    get timeline_path

    assert_equal [ "Todos 9", "Tarefas fechadas 1", "Decisões 3", "Conquistas 2", "Entregáveis feitos 2", "Reuniões 1" ], options(:kind)
    assert_equal [ "Todos 9", "PROJ-91 · Reforma da loja 2", "PROJ-92 · Cardápio de Natal 1" ], options(:project)
    assert_equal [ "Todas 9", "Você (demo) 4", "Caio-demo 2", "Heitor-demo 1", "Marina-demo 2" ], options(:person)
    assert_select "[data-facet=person] a", text: /Sônia-demo/, count: 0
    assert_select "[data-facet=kind] a.menu-active[aria-current=true]", text: /Todos/
  end

  test "filters by kind, and lists in the filters below only what is left" do
    sign_in_as_owner
    get timeline_path(tipo: "meeting")

    assert_select "[data-count]", text: "1 evento com esses filtros"
    assert_equal %w[ SRC-0901 ], css_select("[data-item]").map { it["data-item"] }
    assert_equal [ "Todas 1", "Caio-demo 1", "Marina-demo 1" ], options(:person)
    assert_select "[data-facet=kind] a.menu-active", text: /Reuniões/
    assert_select "a[href=?]", "/linha-do-tempo", text: "Limpar filtros"
  end

  test "links each option to the filters choosing it leaves" do
    sign_in_as_owner
    get timeline_path(pessoa: "heitor-demo")

    assert_select "[data-facet=kind] a[href=?]", "/linha-do-tempo?pessoa=heitor-demo&tipo=decision", text: /Decisões/
    assert_select "[data-facet=kind] a[href=?]", "/linha-do-tempo?tipo=meeting", text: /Reuniões/
    assert_select "[data-facet=person] a[href=?]", "/linha-do-tempo", text: /Todas/
  end

  test "says a filter has nothing to offer under the ones above it" do
    sign_in_as_owner
    get timeline_path(tipo: "decision", projeto: "PROJ-91", pessoa: "sonia-demo")

    assert_select "[data-facet=project]", text: /Nenhum projeto nesses eventos/
    assert_select "[data-count]", text: "3 eventos com esses filtros"
  end

  test "says there is nothing yet" do
    [ Win, Decider, Closure, PlanChange, ArtifactPerson, Artifact ].each(&:delete_all)
    Decision.update_all(superseded_by_id: nil)
    Decision.delete_all
    Deliverable.update_all(state: "nao-iniciado", done_on: nil)
    sign_in_as_owner
    get timeline_path

    assert_select "[data-timeline-empty]", text: /Nenhum evento ainda/
    assert_select "[data-facet]", count: 0
  end

  # A fresh install opens Linha do tempo before the owner's record exists (spec/08 §4): no closed task is his yet.
  test "renders the timeline before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    sign_in_as_owner
    get timeline_path

    assert_response :success
    assert_select "[data-count]", text: "8 eventos"
    assert_select "li[data-item=TASK-0906]", count: 0
    assert_select "li[data-item=DEC-0902]"
  end

  test "renders the timeline in the same number of queries however many items there are" do
    sign_in_as_owner
    record = ->(titles) do
      acting_as(:owner) do
        titles.each { Decision.make(title: it, decided_by: [ "eu", "marina-demo" ], project: "PROJ-92") }
        [ "TASK-0902", "PROJ-92.1", "PROJ-91" ].each { Win.record(title: "Feito: #{it}", ref: it) }
      end
    end

    record.call([ "Panetone só por encomenda" ])
    before = queries_in { get timeline_path(tipo: "decision") }
    record.call([ "Rabanada todo sábado", "Pão de mel na vitrine" ])

    assert_equal before, queries_in { get timeline_path(tipo: "decision") }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def options(facet)
      css_select("[data-facet=#{facet}] a").map { it.text.squish }
    end
end
