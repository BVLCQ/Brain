require "test_helper"

# A task as Brain 2's model.action (Task::Row): every field, the effective status, the lateness and the age, the source's
# label, the history from its events and the documents linked to it, in Brain 2's keys; a list of rows loads every
# association once.
class Task::RowTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  KEYS = %i[ id title owner owner_name list status kanban open mine due due_in due_suggested due_reason overdue_days aging_days effort_min priority
    parked project project_title goal deliverable blocked_by blocked_by_all unblocks people link origin source source_label prov opened closed how
    outcome history files ].freeze

  test "answers each task as Brain 2's action dict" do
    rows = Task::Row.of(Task.all.order(:code))
    assert_equal %w[ TASK-0901 TASK-0902 TASK-0903 TASK-0904 TASK-0905 TASK-0906 TASK-0907 TASK-0908 ], rows.map { it[:id] }
    assert_equal KEYS, rows.first.keys

    forno_novo = rows.find { it[:id] == "TASK-0902" }
    assert_equal({ status: "bloqueada", kanban: "bloqueada", open: true, mine: true, blocked_by: [ "TASK-0903" ], blocked_by_all: [ "TASK-0903" ], unblocks: [],
      project: "PROJ-91", project_title: "Reforma da loja", goal: "GOAL-91", deliverable: "PROJ-91.3", source_label: "painel", files: [], closed: nil },
      forno_novo.slice(:status, :kanban, :open, :mine, :blocked_by, :blocked_by_all, :unblocks, :project, :project_title, :goal, :deliverable, :source_label, :files, :closed))

    orcamento = rows.find { it[:id] == "TASK-0903" }
    assert_equal({ owner_name: "Caio-demo", due: Date.new(2026, 12, 16), due_in: 2, due_suggested: true, overdue_days: 0, aging_days: 4, list: "waiting", mine: false,
      source: "SRC-0001", source_label: "SRC-0001", prov: "observado", opened: Date.new(2026, 12, 10) }, orcamento.slice(:owner_name, :due, :due_in, :due_suggested, :overdue_days,
      :aging_days, :list, :mine, :source, :source_label, :prov, :opened))

    assert_equal({ status: "descartada", kanban: "descartada", open: false, mine: true, parked: false, due_in: nil, aging_days: nil, overdue_days: 0 },
      rows.find { it[:id] == "TASK-0907" }.slice(:status, :kanban, :open, :mine, :parked, :due_in, :aging_days, :overdue_days))
    assert_equal({ parked: true, due_in: -13, overdue_days: 0 }, rows.find { it[:id] == "TASK-0905" }.slice(:parked, :due_in, :overdue_days), "put off: dated, never late")
  end

  test "reads the history from Brain's own events and from a Brain 2 envelope, in Brain 2's line" do
    task = acting_as(:owner) { Task.open(title: "Encomendar as caixas de Natal", source: "SRC-0901", prov: "declarado") }
    acting_as(:agent) { task.add_note("Caio-demo confirmou para sexta.", prov: "observado", source: "SRC-0901") }
    acting_as(:owner) { task.drop(reason: "O fornecedor fechou.") }
    Event.create!(action: "v2_action_updated", eventable: task, code: task.code, occurred_on: Date.new(2026, 12, 13), presence: "owner", actor_kind: "import",
      particulars: { "v2" => { "seq" => 9, "ts" => "2026-12-13T10:00:00-03:00", "type" => "action.updated", "id" => task.code, "date" => "2026-12-13", "by" => "owner",
        "prov" => "declarado", "source" => "chat", "data" => { "priority" => "alta" } } })

    history = Task::Row.of(Task.where(id: task.id)).first[:history]
    assert_equal %i[ date ts type by note ], Task::Row::HistoryLine.members
    assert_equal [ "opened", "noted", "dropped", "updated" ], history.map { it.type }
    assert_equal [ "owner", "agent", "owner", "owner" ], history.map { it.by }
    assert_equal [ "Encomendar as caixas de Natal", "Caio-demo confirmou para sexta.", "O fornecedor fechou.", "priority=alta" ], history.map { it.note }
    assert_equal "2026-12-13", history.last.date
    assert_equal "2026-12-13T10:00:00-03:00", history.last.ts, "a Brain 2 event keeps its own timestamp"
    assert_equal "2026-12-14", history.first.date
    assert history.first.ts.start_with?("2026-12-14T"), history.first.ts

    closed = Task::Row.of(Task.where(id: task.id)).first
    assert_equal Date.new(2026, 12, 14), closed[:closed], "a dropped task's day is its drop's"
    assert_equal "Reunião da obra (10/12)", closed[:source_label]
    assert_equal [ "SRC-0901" ], closed[:files].map { it[:id] }
    assert_equal %i[ id name kind date filename ext deliverable projects tabs ], closed[:files].first.to_h.keys
  end

  test "names an unattended run an agent and the system itself, as Brain 2 named whoever made an event" do
    task = acting_as(:unattended) { Task.open(title: "Separar as encomendas da semana", prov: "observado", source: "SRC-0901") }
    acting_as(:system) { task.track_event(:noted, particulars: { note: "Rodada das seis." }) }

    history = Task::Row.of(Task.where(id: task.id)).first[:history]
    assert_equal [ "agent", "system" ], history.map { it.by }
  end

  test "loads a list of rows in one query per association, however many tasks" do
    acting_as(:owner) { Task.open(title: "Regar o jardim", source: "SRC-0901", prov: "declarado") }
    Task::Row.of(Task.all)
    queries = queries_in { Task::Row.of(Task.all) }
    assert_equal 9, Task::Row.of(Task.all).size
    acting_as(:owner) { %w[ Afiar\ as\ facas Lavar\ as\ janelas Varrer\ o\ pátio Podar\ a\ roseira ].each { |title| Task.open(title:, source: "SRC-0901", prov: "declarado") } }
    acting_as(:owner) { tasks(:forno_novo).add_blocker(tasks(:cardapio), prov: "declarado") }
    Task::Row.of(Task.all)
    assert_equal 13, Task::Row.of(Task.all).size
    assert_operator queries_in { Task::Row.of(Task.all) }, :<=, queries, "four more tasks and another block: no query per row"
  end
end
