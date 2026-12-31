require "test_helper"

# Conquistas (spec/04 §4, K-03; the owner's pick D of `conquistas`, "Uma semana por vez"): a week's wins with result and
# impact, the pager between weeks, and what else that week brought, read-only on the bakery.
class WinsPageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing wins" do
    get wins_path

    assert_response :unauthorized
  end

  test "opens the week of the newest win, with result and impact" do
    sign_in_as_owner
    get wins_path

    assert_response :success
    assert_select "h1", count: 1, text: "Conquistas"
    assert_select "[data-week='2026-W50']", text: "Semana passada · 07/12 a 13/12"
    assert_equal %w[ WIN-0902 WIN-0901 ], css_select("article[data-win]").map { it["data-win"] }
    assert_select "article[data-win=WIN-0901]" do
      assert_select "h2", text: "Farinha de trigo garantida para dezembro"
      assert_select "*", text: "Estoque do moinho para o mês inteiro"
      assert_select "*", text: "Nenhum dia sem pão na semana do Natal"
      assert_select "*", text: /nota fiscal do moinho/
      assert_select ".badge", text: "[declarado]"
    end
    assert_select "article[data-win=WIN-0902]", text: /Resultado\s+—/
    assert_select "[data-week-also]" do
      assert_select "li[data-code='PROJ-92.1']", text: /Receitas testadas|PROJ-92.1/
      assert_select "li[data-code=TASK-0906]", text: /Comprar farinha de trigo/
      assert_select "li[data-code=DEC-0902]"
      assert_select "li[data-code=DEC-0903]"
    end
    assert_select "[data-recent]", text: "Últimos 30 dias: 4 conquistas e entregáveis feitos · 1 tarefa fechada"
    assert_no_broken_text
  end

  test "walks to the week before and after, never past this week" do
    sign_in_as_owner
    get wins_path

    assert_select "a[href=?]", "/conquistas?semana=2026-W49", text: "‹ Anterior"
    assert_select "a[href=?]", "/conquistas?semana=2026-W51", text: "Próxima ›"

    get wins_path(semana: "2026-W51")
    assert_select "[data-week='2026-W51']", text: "Esta semana · 14/12 a 20/12"
    assert_select "a", text: "Próxima ›", count: 0
    assert_select "[aria-disabled=true]", text: "Próxima ›"
    assert_select "[data-week-empty][data-empty]", text: /\ANenhuma conquista nesta semana\. Quando uma tarefa fechar/

    get wins_path(semana: "2026-W49")
    assert_select "[data-week='2026-W49']", text: "Semana de 30/11 a 06/12"
  end

  test "opens a win's own week at its code, the win marked" do
    sign_in_as_owner
    get win_path("WIN-0901")

    assert_response :success
    assert_select "article[data-win=WIN-0901][aria-current=true]"
    assert_select "article[data-win=WIN-0902][aria-current]", count: 0

    get "/conquistas/WIN-9999"
    assert_response :not_found
  end

  test "says there is no win yet" do
    Win.delete_all
    sign_in_as_owner
    get wins_path

    assert_select "[data-wins-empty]", text: /Nenhuma conquista ainda/
  end

  # A fresh install opens Conquistas before the owner's record exists (spec/08 §4): no closed task is his yet.
  test "renders a week before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    sign_in_as_owner

    [ wins_path, win_path("WIN-0901") ].each do |path|
      get path

      assert_response :success
      assert_equal %w[ WIN-0902 WIN-0901 ], css_select("article[data-win]").map { it["data-win"] }
      assert_select "[data-week-also] li[data-code=TASK-0906]", count: 0
      assert_select "[data-week-also] li[data-code=DEC-0902]"
      assert_select "[data-recent]", text: "Últimos 30 dias: 4 conquistas e entregáveis feitos · 0 tarefas fechadas"
    end
  end

  test "renders a week in the same number of queries however many wins it has" do
    sign_in_as_owner
    record = -> { acting_as(:owner) { [ "TASK-0902", "PROJ-92.1", "PROJ-91" ].each { Win.record(title: "Feito: #{it}", ref: it, result: "pronto") } } }

    record.call
    before = queries_in { get wins_path(semana: "2026-W51") }
    record.call

    assert_equal before, queries_in { get wins_path(semana: "2026-W51") }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
