require "test_helper"

# The tree of Objetivos e projetos (P8-04h; B-13, D-04, D-06): what it leaves out, what it refuses and where it says so, the
# lines its gate shows, and its creation, whole or not at all, by the owner's voice alone.
class Setup::TreeTest < ActiveSupport::TestCase
  include DiskFixtures

  GOAL = { title: "Encomendas para festas", horizon: "30/06/2027", why: "enche a semana fraca",
    projects: [ { title: "Cardápio de festas", deliverables: [ { title: "Tabela de preços", due: "2027-02-10" }, { title: "Fotos dos bolos" } ] },
      { title: "Entrega própria" } ] }.freeze

  test "creates every line of it, each goal and project with its change, this reason and his yes" do
    tree = tree_of(GOAL, { title: "Padaria aberta aos domingos" })

    goals = nil
    assert_difference -> { Goal.count } => 2, -> { Project.count } => 2, -> { Deliverable.count } => 2, -> { PlanChange.count } => 4 do
      goals = acting_as(:owner) { tree.create(reason: "o plano do ano") }
    end

    festas = goals.first.reload
    assert_equal [ "Encomendas para festas", Date.new(2027, 6, 30), "enche a semana fraca" ], [ festas.title, festas.horizon_on, festas.why ]
    assert_equal [ [ "Cardápio de festas", [ [ "Tabela de preços", Date.new(2027, 2, 10) ], [ "Fotos dos bolos", nil ] ] ], [ "Entrega própria", [] ] ],
      festas.projects_in_order.map { |project| [ project.title, project.deliverables.sort_by(&:id).map { [ it.title, it.due_on ] } ] }
    assert_equal [ [ "o plano do ano", "owner" ] ], PlanChange.last(4).map { [ it.reason, it.approval_presence ] }.uniq
  end

  test "keeps the owner's words on each change when an agent relays them, and lets nobody else through" do
    acting_as(:relay) { tree_of(GOAL).create }
    assert_equal [ [ "agent", "pode registrar", "claude-code" ] ],
      PlanChange.last(3).map { [ it.approval_presence, it.approval_quote, it.approval_actor ] }.uniq

    { agent: Brain::Error::GateRequired, system: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_no_difference [ "Goal.count", "Event.count" ] do
        [ "Outro objetivo", goals(:sem_sustos).title ].each do |title|
          assert_raises(refusal, "#{who} is refused for who it is, before a word on the plan") { acting_as(who) { tree_of(title:).create } }
        end
      end
    end
  end

  test "creates nothing when one of its lines cannot be made" do
    just_before(Deliverable, :planned_title) do
      assert_equal [ "Encomendas para festas", "Cardápio de festas" ], [ Goal.last.title, Project.last.title ], "made before the line that fails"
      raise IOError, "disk full"
    end

    assert_no_difference [ "Goal.count", "Project.count", "Deliverable.count", "PlanChange.count", "Event.count" ] do
      assert_raises(IOError) { acting_as(:owner) { tree_of(GOAL).create } }
    end
  end

  test "reads the plan again as it writes, past what was cached, and creates nothing when a title was taken" do
    ActiveRecord::Base.cache do
      tree = tree_of(GOAL)
      assert_predicate tree, :valid?
      # Past Active Record, as another process writes: this request's cache hears nothing of it.
      ActiveRecord::Base.lease_connection.raw_connection.execute("UPDATE goals SET title = 'encomendas para FESTAS' WHERE code = 'GOAL-92'")

      assert_no_difference "Project.count" do
        refusal = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tree.create } }
        assert_match "O objetivo GOAL-92 já tem este título", refusal.message
      end
    end
  end

  test "closes the task the skip had left, in the same act" do
    task = acting_as(:owner) { Setup::Skip.new(Setup::Tree.step).open }
    assert_equal "Cadastrar seus objetivos e projetos", task.title

    tree = tree_of(GOAL)
    acting_as(:owner) { tree.create }
    assert_equal [ task ], tree.closed
    assert_equal "fechada", task.reload.status
    assert Setup.new.settled?(Setup::Tree.step)
  end

  test "leaves out the blank lines, and never one with something in it or under it" do
    blank = { title: " \u00A0", horizon: "", why: "\n", projects: [ { title: "", deliverables: [ { title: "", due: "" } ] } ] }
    assert_predicate tree_of(blank), :blank?
    assert_predicate Setup::Tree.new, :blank?
    assert_equal({ nothing: "Adicione pelo menos um objetivo com título, ou pule este passo" }, refused(blank).errors)
    assert_equal [ "Encomendas para festas" ], tree_of(blank, GOAL, blank).kept.map(&:title)

    assert_equal "Dê um título a este objetivo ou tire o que há nele", refused(why: "sem nome").goals.sole.errors[:title]
    assert_equal "Dê um título a este objetivo ou tire o que há nele", refused(projects: [ { title: "Só o projeto" } ]).goals.sole.errors[:title]
    project = refused(title: "Festas", projects: [ { deliverables: [ { title: "Só o entregável" } ] } ]).goals.sole.children.sole
    assert_equal "Dê um título a este projeto ou tire os entregáveis dele", project.errors[:title]
    line = refused(title: "Festas", projects: [ { title: "Cardápio", deliverables: [ { due: "30/06/2027" } ] } ]).goals.sole.children.sole.children.sole
    assert_equal "Dê um título a este entregável ou tire o prazo dele", line.errors[:title]
  end

  test "refuses a title that the plan or its own siblings have, whatever its case, and takes a finished goal's" do
    assert_equal "O objetivo GOAL-91 já tem este título. Use outro, ou tire este daqui e abra o GOAL-91.",
      refused(title: "PRIMEIRO ponto sem sustos").goals.sole.errors[:title]
    assert_equal "Outro objetivo daqui já tem este título", refused(GOAL, { title: "encomendas para festas" }).goals.last.errors[:title]
    twice = [ { title: "Cardápio", deliverables: [ { title: "Fotos" }, { title: "fotos" } ] }, { title: "cardapio" } ]
    projects = refused(title: "Festas", projects: twice).goals.sole.children
    assert_equal "Outro projeto deste objetivo já tem este título", projects.last.errors[:title]
    assert_equal "Outro entregável deste projeto já tem este título", projects.first.children.last.errors[:title]

    assert_predicate tree_of({ title: "Festas", projects: [ { title: "Fotos" } ] }, { title: "Domingos", projects: [ { title: "Fotos" } ] }), :valid?
    acting_as(:owner) { goals(:sem_sustos).revise(status: "finalizado", reason: "acabou") }
    assert_predicate tree_of(title: "Primeiro ponto sem sustos"), :valid?
  end

  test "takes each text and each list at its limit, and says so one past it" do
    { title: 300, why: 2_000 }.each do |field, max|
      assert_predicate tree_of({ title: "Festas" }.merge(field => "ã" * max)), :valid?
      assert_equal "Use até #{max} caracteres", refused({ title: "Festas" }.merge(field => "ã" * (max + 1))).goals.sole.errors[field]
    end
    assert_equal "Use até 100 caracteres", refused(title: "Festas", horizon: "9" * 101).goals.sole.errors[:horizon]

    lines = ->(count) { Array.new(count) { { title: "Linha #{it}" } } }
    assert_predicate tree_of(*lines.(20)), :valid?
    assert_equal "Cabem 20 objetivos por vez. Crie uma parte agora e o resto depois.", refused(*lines.(21)).errors[:goals]
    assert_predicate tree_of(title: "Festas", projects: lines.(20)), :valid?
    assert_equal "Cabem 20 projetos por objetivo aqui", refused(title: "Festas", projects: lines.(21)).goals.sole.errors[:children]
    assert_predicate tree_of(title: "Festas", projects: [ { title: "Fotos", deliverables: lines.(50) } ]), :valid?
    assert_equal "Cabem 50 entregáveis por projeto aqui",
      refused(title: "Festas", projects: [ { title: "Fotos", deliverables: lines.(51) } ]).goals.sole.children.sole.errors[:children]

    full = ->(last) { { title: "Festas", projects: [ 49, 49, 49, last ].each_with_index.map { |count, index| { title: "Projeto #{index}", deliverables: lines.(count) } } } }
    assert_predicate tree_of(full.(48)), :valid?
    assert_equal "A árvore tem 201 linhas, e cabem 200 por vez. Crie uma parte agora e o resto depois.", refused(full.(49)).errors[:lines]
  end

  test "refuses a title of more than one line, and a day it cannot read, beside each" do
    [ "\n", "\u2028", "\u2029", "\u0085", "\v", "\f" ].each do |break_|
      assert_equal "Use uma linha só no título", refused(title: "Festas#{break_}de junho").goals.sole.errors[:title], break_.inspect
    end

    tree = refused(title: "Festas", horizon: "31/02/2027", projects: [ { title: "Fotos", deliverables: [ { title: "Bolos", due: "um dia" } ] } ])
    assert_predicate tree.goals.sole.errors[:horizon], :present?
    assert_predicate tree.goals.sole.children.sole.children.sole.errors[:due], :present?
    assert_equal "31/02/2027", tree.goals.sole[:horizon], "what he typed stays as he typed it"
  end

  test "says that a title nobody can see is missing, whatever invisible is in it" do
    untitled = "Dê um título a este objetivo ou tire o que há nele"
    [ "\u200B", "\u2060\u2028\uFEFF" ].each { assert_equal untitled, refused(title: it, why: "Porque sim").goals.sole.errors[:title], it.inspect }
  end

  test "takes nothing the model computes, and nothing that is not a line" do
    [ [ { title: "Festas", progress: "80" } ], [ { title: "Festas", code: "GOAL-1" } ], [ { title: "Festas", projects: [ { title: "Fotos", health: "ok" } ] } ],
      [ "Festas" ], "Festas", [ { title: [ "Festas" ] } ], [ { title: "Festas", projects: "Fotos" } ] ].each do |goals|
      assert_raises(ArgumentError, goals.inspect) { Setup::Tree.new(goals:) }
    end
  end

  test "shows each line it will write, with its dates as they were read" do
    assert_equal [ "1 objetivo, 2 projetos, 2 entregáveis",
      "novo objetivo: “Encomendas para festas”", "  horizonte: 30/06/2027", "  por quê: “enche a semana fraca”",
      "  projeto: “Cardápio de festas”", "  entregável de “Cardápio de festas”: “Tabela de preços” · prazo: 10/02/2027",
      "  entregável de “Cardápio de festas”: “Fotos dos bolos”", "  projeto: “Entrega própria”" ], tree_of(GOAL).plan.lines.map(&:to_s)
  end

  test "comes back the same from what a dialog carries" do
    tree = tree_of({ title: "" }, GOAL)
    carried = tree.to_params

    assert_equal "2027-06-30", carried.dig("goals", "0", "horizon")
    assert_equal tree.plan, Setup::Tree.new(goals: carried["goals"]).plan
  end

  test "goes back whole, with the task it closed, and not at all once something in it was used" do
    task = acting_as(:owner) { Setup::Skip.new(Setup::Tree.step).open }
    events = -> { Event.where("id > ?", @before).where.not(action: %w[ project_added deliverable_added ]).to_a }

    @before = Event.maximum(:id)
    acting_as(:owner) { tree_of(GOAL, { title: "Domingos" }).create }
    assert_difference -> { Goal.count } => -2, -> { Project.count } => -2, -> { Deliverable.count } => -2 do
      acting_as(:owner) { Event.undo_together(events.call) }
    end
    assert_equal "aberta", task.reload.status

    @before = Event.maximum(:id)
    goals = acting_as(:owner) { tree_of(GOAL, { title: "Domingos" }).create }
    acting_as(:owner) { goals.first.projects_in_order.first.deliverables.first.mark("feito") }
    used = events.call.reject { it.action == "deliverable_marked" }
    assert_no_difference "Goal.count" do
      assert_raises(Brain::Error) { acting_as(:owner) { Event.undo_together(used) } }
    end
  end

  private
    def tree_of(*goals) = Setup::Tree.new(goals:)

    def refused(*goals)
      tree_of(*goals).tap { assert_not it.valid? }
    end
end
