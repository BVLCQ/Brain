require "test_helper"

# Objetivos e projetos on the owner's page (spec/08 §4, P8-04h): the tree he types goes behind one structural gate that shows and
# binds every line, is written whole with one Desfazer, and comes back as he typed it when it is refused.
class Setup::PlanTreeTest < ActionDispatch::IntegrationTest
  include DiskFixtures

  PATH = "/configuracao/planejamento"
  TURBO = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze
  FESTAS = { "0" => { title: "Encomendas para festas", horizon: "30/06/2027", why: "enche a semana fraca",
    projects: { "0" => { title: "Cardápio de festas", deliverables: { "0" => { title: "Tabela de preços", due: "10/02/2027" }, "1" => { title: "", due: "" } } } } } }.freeze
  COUNTS = [ "Goal.count", "Project.count", "Deliverable.count", "PlanChange.count", "Approval.count", "Event.count" ].freeze

  setup { get dev_session_path }

  test "opens one gate with every line of the tree, which writes nothing, and writes it all with his yes and his reason" do
    assert_no_difference(COUNTS) { send_tree }
    assert_response :unprocessable_entity
    assert_select "turbo-stream[action=update][target=gate] [data-gate-act]", text: "Criar tudo o que está abaixo no seu plano, de uma vez"
    assert_equal [ "1 objetivo, 1 projeto, 1 entregável", "novo objetivo: “Encomendas para festas”", "horizonte: 30/06/2027", "por quê: “enche a semana fraca”",
      "projeto: “Cardápio de festas”", "entregável de “Cardápio de festas”: “Tabela de preços” · prazo: 10/02/2027" ], preview

    assert_difference [ "Goal.count", "Project.count", "Deliverable.count", "Approval.count" ], 1 do
      answer reason: "o plano do ano"
    end
    assert_redirected_to PATH
    assert_equal "No seu plano: 1 objetivo, 1 projeto e 1 entregável.", flash[:notice]
    assert_equal [ "o plano do ano" ], PlanChange.last(2).map(&:reason).uniq
    assert_equal Event.find_by!(action: "goal_added", eventable: Goal.last), Approval.last.approvable

    get PATH
    assert_select "[data-standing-plan] li", text: /#{Goal.last.code}\s+“Encomendas para festas”/
    assert_select "[data-field=title]", count: 6 do |fields|
      assert_empty fields.filter_map { it["value"].presence }, "the editor starts again"
    end
  end

  test "goes to the next step from Continuar, once the tree is made" do
    send_tree onward: "1"
    answer
    assert_redirected_to onward
    assert_equal "Encomendas para festas", Goal.last.title
  end

  test "has one Desfazer for the whole tree and the task it closed" do
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    send_tree
    answer
    assert_equal "No seu plano: 1 objetivo, 1 projeto e 1 entregável. A tarefa #{task.code} foi fechada.", flash[:notice]

    assert_difference [ "Goal.count", "Project.count", "Deliverable.count" ], -1 do
      acting_as(:owner) { Event.undo_together(Event.find(flash[:undo])) }
    end
    assert_equal "aberta", task.reload.status
  end

  test "asks again when what it showed is not what comes back" do
    send_tree
    changed = dialog_fields.merge("tree[goals][0][projects][0][title]" => "Outro projeto")

    assert_no_difference(COUNTS) { post PATH, params: changed, headers: TURBO }
    assert_response :unprocessable_entity
    assert_includes preview, "projeto: “Outro projeto”"
    assert_select "[role=alert]", text: /mudou/
  end

  test "takes each yes once, though the tree it made was taken back" do
    send_tree
    fields = dialog_fields.merge("tree[reason]" => "abrir o ano")
    post PATH, params: fields, headers: TURBO
    assert_response :see_other
    acting_as(:owner) { Event.undo_together(Event.find(flash[:undo])) }

    assert_no_difference(COUNTS) { post PATH, params: fields, headers: TURBO }
    assert_response :unprocessable_entity
    assert_select "dialog [role=alert]", text: /já foi usada/
  end

  test "refuses at his yes a title another tab gave the plan while the dialog was open, and closes the dialog" do
    send_tree
    fields = dialog_fields
    other = acting_as(:owner) { Goal.add(title: "Encomendas para festas") }

    assert_no_difference(COUNTS) { post PATH, params: fields, headers: TURBO }
    assert_response :unprocessable_entity
    assert_select "turbo-stream[action=update][target=gate] dialog", count: 0
    assert_select "turbo-stream[action=replace][target=setup-tree] [role=alert]", text: /O objetivo #{other.code} já tem este título/
  end

  test "gives back what he typed, as text, with what is wrong beside its line" do
    script = "\"><script>alert(1)</script>"
    goals = { "3" => { title: "", why: script, projects: { "n7" => { title: "Fotos", deliverables: { "0" => { title: "Bolos", due: "31/02/2027" } } } } } }

    [ TURBO, {} ].each do |headers|
      assert_no_difference(COUNTS) { send_tree goals:, headers: }
      assert_response :unprocessable_entity
      assert_no_match "<script>alert(1)", response.body
      assert_select "[data-field=why][value=?]", script
      assert_select "[data-field=due][value='31/02/2027'][aria-invalid=true]"
      assert_select "[data-field=title][aria-invalid=true][aria-describedby=tree_goals_0_error]"
      assert_select "#tree_goals_0_error", text: "Dê um título a este objetivo ou tire o que há nele"
    end
    assert_select "h1", text: "Objetivos e projetos"
  end

  test "asks for a goal, and Continuar with nothing typed goes on when the plan has one" do
    assert_no_difference(COUNTS) { post PATH, params: { tree: { onward: "1" } } }
    assert_redirected_to onward
    assert_nil flash[:notice]
    post PATH
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: "Adicione pelo menos um objetivo com título, ou pule este passo"

    empty_the_plan
    send_tree goals: { "0" => { title: " ", projects: {} } }, onward: "1"
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: "Adicione pelo menos um objetivo com título, ou pule este passo"
    get PATH
    assert_select "[data-standing-plan]", count: 0
  end

  test "closes the skip's task when he goes on with a goal made elsewhere" do
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    post PATH, params: { tree: { onward: "1" } }
    assert_equal "A tarefa #{task.code} foi fechada.", flash[:notice]
    assert_equal "fechada", task.reload.status
  end

  test "opens the dialog over the step for a browser without Turbo, with what he typed under it" do
    send_tree headers: {}

    assert_response :unprocessable_entity
    assert_select "dialog#gate-dialog"
    assert_select "#setup-tree [data-field=title][value='Encomendas para festas']"
    assert_select "h1", text: "Objetivos e projetos"
    assert_select "dialog a[aria-keyshortcuts=Escape][href=?]", PATH
  end

  test "keeps what he typed when the disk is full, and writes none of it" do
    send_tree
    fields = dialog_fields.merge("tree[reason]" => "abrir o ano")
    just_before(Deliverable, :planned_title) { raise SQLite3::FullException, "database or disk is full" }

    assert_no_difference(COUNTS) { post PATH, params: fields, headers: TURBO }
    assert_response :unprocessable_entity
    assert_select "#setup-tree[data-tree-editor-refused-value=true] [role=alert]", text: /disco/i
    assert_select "#setup-tree [data-field=title][value='Encomendas para festas']"
  end

  test "takes no field but his own, and no agent" do
    [ { goals: { "0" => { title: "Festas", progress: "80" } } }, { goals: { "0" => { title: { "a" => "b" } } } }, { goals: "Festas" }, { other: "x" }, { reason: "a" * 1_001, goals: FESTAS } ].each do |tree|
      assert_no_difference(COUNTS) { post PATH, params: { tree: }, headers: TURBO }
      assert_response :bad_request, tree.inspect.first(80)
    end
    post PATH, params: { tree: "x" }
    assert_response :bad_request

    Brain::BearerAuth.with_tokens("setup-agent-token" => { scopes: %w[ read write relay ] }) do
      assert_no_difference COUNTS do
        post PATH, params: { tree: { goals: FESTAS }, quote: "pode criar" }, as: :json, headers: { "Authorization" => "Bearer setup-agent-token" }
      end
      assert_response :forbidden
    end
  end

  test "keeps what he types out of the log" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal({ "tree" => "[FILTERED]", "street" => "x" }, filter.filter("tree" => { "goals" => FESTAS }, "street" => "x"))
  end

  private
    # The step that follows, whichever is built, or Início.
    def onward = Setup.new.then { it.after(it.find("planejamento")) }.path

    def send_tree(goals: FESTAS, headers: TURBO, **more)
      post PATH, params: { tree: { goals:, **more } }, headers:
    end

    def preview = css_select("[data-gate-preview] li, [data-gate-preview] p").map { it.text.squish }.reject(&:empty?).uniq

    def dialog_fields = css_select("dialog input[type=hidden]").to_h { [ it["name"], it["value"].to_s ] }.except("_method", "authenticity_token")

    def answer(reason: "abrir o ano")
      post PATH, params: dialog_fields.merge("tree[reason]" => reason), headers: TURBO
    end

    def empty_the_plan
      Task.update_all(project_id: nil, deliverable_id: nil)
      Decision.update_all(project_id: nil)
      [ Deliverable, Project, Goal ].each(&:delete_all)
    end
end
