require "test_helper"

# Taking a goal or a project back, and bringing it back (issue 386; ADR-0014, items 13 to 16): the undo of an addition takes only
# what that addition made, and the undo of a removal brings back all that went with it, as it was.
class PlanNode::UndoTest < ActiveSupport::TestCase
  include DiskFixtures

  PLAN = [ Goal, Project, Deliverable, PlanChange, Event ].freeze
  FESTAS = { title: "Encomendas para festas", horizon: "30/06/2027", why: "enche a semana fraca", projects: [
    { title: "Cardápio de festas", deliverables: [ { title: "Tabela de preços", due: "10/02/2027" }, { title: "Fotos dos bolos" } ] },
    { title: "Entrega própria" } ] }.freeze

  # Half A.
  test "brings a goal back with everything that went with it, on its own rows and codes, in one event" do
    goal = festas
    was = tree_now(goal)
    acting_as(:owner) { goal.remove }

    recorded = acting_as(:owner) { undo("goal_removed") }

    assert_equal was, tree_now(Goal.find(goal.id))
    assert_equal [ [ "goal_added", goal.code ] ], recorded.map { [ it.action, it.code ] }
    assert_equal %w[ PROJ-1 PROJ-2 PROJ-1.1 PROJ-1.2 ], recorded.sole.particulars["restored"]
    assert_equal "GOAL-1 objetivo de volta ao plano: Encomendas para festas (com 4 itens dentro: PROJ-1, PROJ-2, PROJ-1.1, PROJ-1.2)",
      PlanChange.chronologically.last.diff
  end

  test "brings a project back with its deliverables, under its goal" do
    goal = festas
    was = tree_now(goal)
    acting_as(:owner) { goal.projects_in_order.first.remove }
    acting_as(:owner) { undo("project_removed") }

    assert_equal was, tree_now(Goal.find(goal.id))
  end

  test "keeps every field, odd ones too: an owner, a status, a weight, a state, a title in any script" do
    goal = acting_as(:owner) { Goal.add(title: "Feira “de rua” <b>&", horizon: nil) }
    goal.update_columns(export_folder: "/demo/feira/2027")
    acting_as(:owner) do
      project = goal.add_project(title: "Größe 手작り", owner: "marina-demo").tap { it.revise(status: "congelado") }
      project.add_deliverable(title: "a" * 300, weight: 1000)
      goal.revise(status: "depois")
    end
    # A state no event tells of, as an import leaves one.
    Deliverable.last.update_columns(state: "feito", done_on: Date.new(2026, 12, 1))
    was = tree_now(goal)

    acting_as(:owner) { goal.reload.remove }
    acting_as(:owner) { undo("goal_removed") }
    assert_equal was, tree_now(Goal.find(goal.id))
  end

  test "goes on numbering after what came back, and never gives a code to another" do
    goal = festas
    acting_as(:owner) { goal.remove }
    other = acting_as(:owner) { Goal.add(title: "Domingos").tap { it.add_project(title: "Café da manhã") } }
    assert_equal [ "GOAL-2", "PROJ-3" ], [ other.code, other.projects.sole.code ]

    acting_as(:owner) { undo("goal_removed") }
    project = Project.find_by!(code: "PROJ-1")
    added = acting_as(:owner) { [ project.goal.add_project(title: "Embalagens"), project.add_deliverable(title: "Degustação") ] }
    assert_equal [ "PROJ-4", "PROJ-1.3" ], added.map(&:code)
  end

  test "gives the project to who the owner became, when the owner was merged into another meanwhile" do
    goal = acting_as(:owner) { Goal.add(title: "Feira").tap { it.add_project(title: "Barraca", owner: "marina-demo").add_deliverable(title: "Toldo") } }
    acting_as(:owner) { goal.remove }
    people(:marina_demo).update_columns(merged_into_id: people(:heitor_demo).id)

    acting_as(:owner) { undo("goal_removed") }
    assert_equal people(:heitor_demo), Project.find_by!(title: "Barraca").owner
  end

  test "goes back and forth, an undo of an undo of an undo, always whole" do
    goal = festas
    was = tree_now(goal)
    added = goal.events.find_by!(action: "goal_added")

    last = acting_as(:owner) { added.undo.sole }
    3.times do
      assert_not Goal.exists?(goal.id)
      assert_empty Project.where(code: %w[ PROJ-1 PROJ-2 ])
      last = acting_as(:owner) { last.undo.sole }
      assert_equal was, tree_now(Goal.find(goal.id))
      last = acting_as(:owner) { last.undo.sole }
    end

    acting_as(:owner) { last.undo }
    assert_equal :undoable, added.reload.undo_state, "what was added stands again, and is taken back once more"
    acting_as(:owner) { Event.find(added.id).undo }
    assert_not Goal.exists?(goal.id)
  end

  test "leaves everything as it was when a removal, or its undo, fails halfway" do
    goal = festas
    was = tree_now(goal)
    just_before(PlanChange, :record) { raise ActiveRecord::StatementInvalid, "disk is full" }
    assert_no_difference(counts) { assert_raises(ActiveRecord::StatementInvalid) { acting_as(:owner) { undo("goal_added") } } }
    assert_equal was, tree_now(Goal.find(goal.id))

    acting_as(:owner) { goal.reload.remove }
    just_before(PlanChange, :record) { raise ActiveRecord::StatementInvalid, "disk is full" }
    assert_no_difference(counts) { assert_raises(ActiveRecord::StatementInvalid) { acting_as(:owner) { undo("goal_removed") } } }
    acting_as(:owner) { undo("goal_removed") }
    assert_equal was, tree_now(Goal.find(goal.id))
  end

  # A removal of an older version names the codes that went, and holds nothing else of them.
  test "brings back alone, under its own code, the goal of a removal that did not keep what was inside, and says so before" do
    goal = festas
    removed = older_removal(goal)

    assert_equal %w[ PROJ-1 PROJ-2 PROJ-1.1 PROJ-1.2 ], removed.undo_leaves_out
    acting_as(:owner) { removed.undo }

    assert_equal [ goal.id, "GOAL-1", [] ], Goal.find_by!(title: FESTAS[:title]).then { [ it.id, it.code, it.projects.to_a ] }
    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { Event.find_by!(code: "PROJ-1", action: "project_added").undo } }
    assert_equal [ :gone, "PROJ-1" ], [ error.key, error.record ]
  end

  test "has nothing to leave out in a removal that kept what was inside, or had nothing inside" do
    goal = festas
    acting_as(:owner) { goal.projects_in_order.last.remove }
    acting_as(:owner) { goal.reload.remove }

    assert_equal [ [], [] ], Event.where(action: %w[ goal_removed project_removed ]).map(&:undo_leaves_out)
  end

  # Half B.
  test "refuses to take a goal back once something inside it is not what the addition made, and names it" do
    { "PROJ-3" => [ "project_added", -> { it.add_project(title: "Vitrine") } ],
      "PROJ-1" => [ "project_revised", -> { it.projects_in_order.first.revise(title: "Cardápio de aniversários") } ],
      "PROJ-2.1" => [ "deliverable_added", -> { it.projects_in_order.last.add_deliverable(title: "Bicicleta") } ],
      "PROJ-1.1" => [ "deliverable_revised", -> { it.projects_in_order.first.plan_deliverables.first.revise(title: "Preços") } ],
      "PROJ-2" => [ "project_removed", -> { it.projects_in_order.last.remove } ]
    }.each do |code, (action, change)|
      start_over do
        goal = festas
        acting_as(:relay) { instance_exec(goal, &change) }

        error = nil
        assert_no_difference(counts, code) { error = assert_raises(Event::Undoable::Refused, code) { acting_as(:owner) { undo("goal_added") } } }
        assert_equal [ :changed_inside, [ [ action, code ] ] ], [ error.key, error.changes.map { [ it.action, it.code ] } ]
        assert_match(/\Agoal_added: GOAL-1 .*#{code} \(#{action}, evento \d+\)/, error.message)
      end
    end
  end

  test "names what an agent alone added inside it, and takes the goal back once that was undone" do
    goal = festas
    acting_as(:agent) { goal.projects_in_order.last.add_deliverable(title: "Bicicleta", prov: "observado", source: "conversa") }

    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { undo("goal_added") } }
    assert_equal [ "PROJ-2.1" ], error.changes.map(&:code)

    renamed = acting_as(:owner) { goal.projects_in_order.first.then { it.revise(title: "Outro"); it.events.last } }
    acting_as(:owner) { renamed.undo }
    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { undo("goal_added") } }
    assert_equal [ "PROJ-2.1" ], error.changes.map(&:code), "a change that was undone is no change"

    acting_as(:owner) { error.changes.sole.undo }
    acting_as(:owner) { undo("goal_added") }
    assert_not Goal.exists?(goal.id)
  end

  # What a refusal says to do is followed to its end: every kind of later change, by each of the two ways it names.
  LATER = {
    "a project added" => -> { it.add_project(title: "Vitrine").add_deliverable(title: "Vidro") },
    "a project renamed twice, with another owner and status" => -> {
      it.projects_in_order.first.tap { |project| project.revise(title: "Um"); project.revise(title: "Dois", owner: "marina-demo", status: "congelado") }
    },
    "a project removed" => -> { it.projects_in_order.first.remove },
    "a deliverable added" => -> { it.projects_in_order.last.add_deliverable(title: "Bicicleta") },
    "a deliverable added and edited" => -> { it.projects_in_order.last.add_deliverable(title: "Bicicleta").revise(title: "Triciclo", weight: 3) },
    "a deliverable added, undone and redone" => -> { it.projects_in_order.last.add_deliverable(title: "Bicicleta").events.sole.undo.sole.undo },
    "the goal closed" => -> { it.revise(status: "finalizado", title: "Festas") }
  }.freeze

  test "lets the goal go once he undid each change its refusal named" do
    LATER.each do |name, change|
      start_over do
        goal = festas
        acting_as(:relay) { instance_exec(goal, &change) }
        assert_equal :changed_inside, refusal_of("goal_added").key, name

        follow_to_the_end(name) { Event.find_by!(action: "goal_added").undo }
        assert_not Goal.exists?(goal.id), name
      end
    end
  end

  test "lets the goal go by Remover, the other way its refusal names, and brings it back as it was" do
    LATER.each do |name, change|
      start_over do
        goal = festas
        acting_as(:relay) { instance_exec(goal, &change) }
        was = tree_now(goal)

        acting_as(:owner) { Goal.find(goal.id).remove }
        assert_not Goal.exists?(goal.id), name
        acting_as(:owner) { undo("goal_removed") }
        assert_equal was, tree_now(Goal.find(goal.id)), name
      end
    end
  end

  test "lets the goal go by both ways once an added deliverable was undone, whoever added it and undid it, and redid it" do
    [ [ :owner, 1 ], [ :agent, 1 ], [ :relay, 1 ], [ :owner, 3 ], [ :agent, 3 ] ].each do |who, undos|
      [ -> { undo("goal_added") }, -> { Goal.find_by!(code: "GOAL-1").remove } ].each_with_index do |way, index|
        start_over do
          goal = festas
          added = acting_as(who) { goal.projects_in_order.last.add_deliverable(title: "Bicicleta", **provenance_of(who)) }
          event = added.events.sole
          undos.times { event = acting_as(who) { event.undo(**provenance_of(who)).sole } }
          assert_predicate added.reload, :cancelled?

          acting_as(:owner, &way)
          assert_not Goal.exists?(goal.id), [ who, undos, index ].inspect

          # The cancelled one goes and comes back with the rest, cancelled still, and its undo is undone as before.
          acting_as(:owner) { undo("goal_removed") }
          assert_predicate Deliverable.find(added.id), :cancelled?
          acting_as(:owner) { Event.find(event.id).undo }
          assert_equal "nao-iniciado", Deliverable.find(added.id).state
          assert_equal [ "PROJ-2.1" ], refusal_of("goal_added", last: true).changes.map(&:code)
        end
      end
    end
  end

  test "keeps a deliverable's own mark as history, undone or not, and the status it names puts the goal out of sight" do
    [ ->(marked) { marked }, ->(marked) { marked.undo } ].each do |after|
      start_over do
        goal = festas
        acting_as(:owner) { Deliverable.find_by!(code: "PROJ-1.1").mark("feito") }
        acting_as(:owner) { after.(Event.find_by!(action: "deliverable_marked")) }

        assert_equal :used_inside, refusal_of("goal_added").key
        assert_raises(Brain::Error::Validation) { acting_as(:owner) { Goal.find(goal.id).remove } }
        acting_as(:owner) { Goal.find(goal.id).revise(status: "finalizado") }
        assert_equal "finalizado", goal.reload.status
      end
    end
  end

  test "does not send him to Remover when Remover is refused, though no event tells of what rests there" do
    goal = festas
    task = acting_as(:owner) { Task.open(title: "Pesar a manteiga francesa") }
    task.update_columns(project_id: Project.find_by!(code: "PROJ-2").id)
    acting_as(:owner) { goal.projects_in_order.last.revise(title: "Entregas") }

    assert_equal :used_inside, refusal_of("goal_added").key
  end

  test "finds a code wherever an event names it whole, and nowhere else" do
    project = festas.projects_in_order.first
    { { "project" => "PROJ-1" } => true, { "after" => { "codes" => [ "TASK-1", "PROJ-1.1" ] } } => true, { "moved" => { "PROJ-1" => 3 } } => true,
      { "project" => "PROJ-10" } => false, { "project" => "PROJ-2" } => false, { "note" => "fala da PROJ-1 e do \"PROJ-1\"" } => false, {} => false
    }.each do |particulars, history|
      start_over do
        acting_as(:owner) { tasks(:forno).track_event(:noted, particulars:) }
        assert_equal history, Project.find(project.id).history?, particulars.inspect
      end
    end
  end

  test "asks nothing of a project removed from another goal" do
    goal = festas
    acting_as(:owner) { Goal.add(title: "Domingos").add_project(title: "Café da manhã").remove }

    acting_as(:owner) { Event.find_by!(code: "GOAL-1", action: "goal_added").undo }
    assert_not Goal.exists?(goal.id)
  end

  test "counts the undo of something older than what brought the goal back" do
    goal = festas
    added = acting_as(:owner) { goal.projects_in_order.last.add_deliverable(title: "Bicicleta") }.events.sole
    acting_as(:owner) { goal.reload.remove }
    acting_as(:owner) { undo("goal_removed") }
    acting_as(:owner) { Event.find(added.id).undo }

    assert_equal [ [ "deliverable_marked", "PROJ-2.1" ] ], refusal_of("goal_added", last: true).changes.map { [ it.action, it.code ] }
    follow_to_the_end("the older undo") { Event.where(action: "goal_added").last.undo }
    assert_not Goal.exists?(goal.id)
  end

  test "names the goal's own change, whoever presses, and not only what is inside it" do
    goal = festas
    acting_as(:owner) { goal.revise(why: "os casamentos de maio") }

    error = refusal_of("goal_added")
    assert_equal [ :changed_inside, "GOAL-1", [ "goal_revised" ] ], [ error.key, error.record, error.changes.map(&:action) ]
  end

  test "keeps the reason he gave for bringing it back" do
    goal = festas
    acting_as(:owner) { goal.remove }
    acting_as(:owner) { Event.find_by!(action: "goal_removed").undo(reason: "a Marina-demo pediu de volta") }

    assert_equal "a Marina-demo pediu de volta", PlanChange.chronologically.last.reason
  end

  test "refuses a project the same way: its later deliverable is named, and the ones it was made with are not" do
    goal = festas
    project = goal.projects_in_order.first
    acting_as(:owner) { project.add_deliverable(title: "Degustação") }

    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { project.events.first.undo } }
    assert_equal [ :changed_inside, [ "PROJ-1.3" ] ], [ error.key, error.changes.map(&:code) ]
    acting_as(:owner) { goal.projects_in_order.last.events.first.undo }
    assert_not Project.exists?(code: "PROJ-2")
  end

  test "names what rests on it, when what came later is its history" do
    goal = festas
    acting_as(:owner) { Task.open(title: "Pesar a manteiga francesa", project: "PROJ-2") }
    acting_as(:owner) { Deliverable.find_by!(code: "PROJ-1.1").mark("feito") }

    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { undo("goal_added") } }
    assert_equal :used_inside, error.key
    assert_equal %w[ PROJ-1.1 TASK-0001 ], error.changes.map(&:code).sort
    assert Goal.exists?(goal.id)
  end

  test "names a few of many later changes, the newest first, and counts the rest" do
    goal = festas
    acting_as(:owner) { 8.times { |n| goal.add_project(title: "Projeto #{n}") } }

    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { undo("goal_added") } }
    assert_equal [ %w[ PROJ-10 PROJ-9 PROJ-8 PROJ-7 PROJ-6 ], 3 ], [ error.changes.map(&:code), error.more ]
  end

  test "judges again once nobody else can write, past what the request had read" do
    goal = festas
    added = goal.events.sole
    columns = (Event.column_names - %w[ id code eventable_id particulars ]).join(", ")

    Event.cache do
      # A project another process added, which this connection's cache cannot know of, just after this request looked.
      just_before(Event, :transaction) do
        Event.connection.raw_connection.execute_batch(<<~SQL)
          INSERT INTO projects (code, goal_id, title, status, created_at, updated_at)
            SELECT 'PROJ-3', goal_id, 'De outra aba', status, created_at, updated_at FROM projects WHERE code = 'PROJ-2';
          INSERT INTO events (#{columns}, code, eventable_id, particulars)
            SELECT #{columns}, 'PROJ-3', last_insert_rowid(), '{}' FROM events WHERE code = 'PROJ-2';
        SQL
      end
      error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { Event.undo_together([ added ]) } }
      assert_equal [ "PROJ-3" ], error.changes.map(&:code)
    end
  end

  test "asks for the goal back first, when a project it was under, or what is inside it, is to be undone" do
    goal = festas
    acting_as(:owner) { goal.projects_in_order.last.remove }
    acting_as(:owner) { goal.reload.remove }

    [ [ "PROJ-2", "project_removed" ], [ "PROJ-1", "project_added" ], [ "PROJ-1.1", "deliverable_added" ] ].each do |code, action|
      error = assert_raises(Event::Undoable::Refused, code) { acting_as(:owner) { Event.find_by!(code:, action:).undo } }
      assert_equal [ :out_of_plan, "GOAL-1" ], [ error.key, error.record ], code
    end

    acting_as(:owner) { undo("goal_removed") }
    acting_as(:owner) { undo("project_removed") }
    assert_equal %w[ PROJ-1 PROJ-2 ], Goal.find(goal.id).projects_in_order.map(&:code)
    acting_as(:owner) { [ "PROJ-1.1", "PROJ-2" ].each { |code| Event.where(code:).order(:id).first.undo } }
    assert_equal [ true, false ], [ Deliverable.find_by!(code: "PROJ-1.1").cancelled?, Project.exists?(code: "PROJ-2") ]
  end

  test "is the owner's, in person or relayed: neither an agent alone nor an unattended run takes a goal back or brings it back" do
    goal = festas
    alone = { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }

    alone.each { |presence, refusal| assert_no_difference(counts) { assert_raises(refusal) { acting_as(presence) { undo("goal_added") } } } }
    acting_as(:relay) { undo("goal_added") }
    alone.each { |presence, refusal| assert_no_difference(counts) { assert_raises(refusal) { acting_as(presence) { undo("goal_removed") } } } }
    acting_as(:relay) { undo("goal_removed") }

    assert_equal 2, Goal.find(goal.id).projects.count
    assert_equal "agent", PlanChange.chronologically.last.approval_presence
  end

  test "takes the most lines a tree has back in one press, and brings all of them back" do
    # All of it under one goal, the longest list of codes a goal is judged by.
    goals = [ { title: "Objetivo", projects: [ 49, 49, 49, 48 ].map.with_index { |n, p| { title: "Projeto #{p}", deliverables: Array.new(n) { |d| { title: "Entregável #{d}" } } } } } ]
    planted = acting_as(:owner) { Setup::Tree.new(goals:).tap { assert_equal Setup::Tree::LINES_MAX, it.counts.values.sum }.create }
    added = Event.where(action: "goal_added", eventable: planted).to_a

    removed = acting_as(:owner) { Event.undo_together(added) }
    assert_not Goal.exists?(id: planted.map(&:id))
    acting_as(:owner) { Event.undo_together(removed) }
    assert_equal [ 1, 4, 195 ], [ Goal.where(id: planted), Project.where(goal: planted), Deliverable.joins(:project).where(projects: { goal_id: planted }) ].map(&:count)
  end

  private
    def festas
      acting_as(:owner) { Setup::Tree.new(goals: [ FESTAS ]).create }.sole
    end

    # Each case from the same plan, and the same codes.
    def start_over
      ApplicationRecord.transaction do
        yield
        raise ActiveRecord::Rollback
      end
    end

    def refusal_of(action, last: false)
      event = Event.where(action:).order(:id).then { last ? it.last : it.first }
      assert_raises(Event::Undoable::Refused) { acting_as(:owner) { event.undo } }
    end

    # Undoes the newest change each refusal names, until the undo goes through.
    def follow_to_the_end(name, &press)
      10.times do
        return acting_as(:owner, &press)
      rescue Event::Undoable::Refused => refusal
        assert_equal :changed_inside, refusal.key, "#{name}: #{refusal.message}"
        acting_as(:owner) { refusal.changes.first.undo }
      end
      flunk "#{name}: what the refusals name never ends"
    end

    def undo(action) = Event.where(action:).order(:id).last.undo
    def counts = PLAN.map { |model| "#{model}.count" }

    # Every column of every row but the moment it was written.
    def tree_now(goal)
      rows = [ Goal.where(id: goal.id), Project.where(goal_id: goal.id), Deliverable.where(project: Project.where(goal_id: goal.id)) ]
      rows.map { |scope| scope.order(:id).map { it.attributes.except("created_at", "updated_at") } }
    end

    # The removal as a version before this one recorded it: the codes of what was inside, and nothing else of it.
    def older_removal(goal)
      goal.define_singleton_method(:inside) { nil }
      acting_as(:owner) { goal.remove }
      Event.find_by!(action: "goal_removed").tap { assert_equal %w[ before removed ], it.particulars.keys & %w[ before removed inside ] }
    end
end
