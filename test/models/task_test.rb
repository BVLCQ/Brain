require "test_helper"

class TaskTest < ActiveSupport::TestCase
  include TaskTestHelper

  # test_brain.py::LedgerTests::test_ids_and_close_cascade (R01-40): the code comes from the sequence, never the caller.
  test "opens a task with the next code and records it" do
    task = acting_as(:owner) { Task.open(title: "Encomendar fermento") }

    assert_equal "TASK-0001", task.code
    assert_equal [ "aberta", "mine", people(:voce), "normal" ], [ task.status, task.list, task.owner, task.priority ]
    assert_equal Date.new(2026, 12, 14), task.opened_on
    assert_equal "task_opened", task.events.sole.action
    assert_equal "Encomendar fermento", task.events.sole.particulars.dig("after", "title")
  end

  # test_brain.py::LedgerTests::test_ids_and_close_cascade (R01-21): the owner declares, in the panel.
  test "keeps the provenance of the opening on the task" do
    owner_task = acting_as(:owner) { Task.open(title: "Encomendar fermento") }
    agent_task = acting_as(:agent) { Task.open(title: "Pedir lenha", prov: "doc", source: "SRC-0007") }
    relayed_task = acting_as(:relay) { Task.open(title: "Ligar para o moinho") }

    assert_equal [ "declarado", "painel" ], [ owner_task.prov, owner_task.source ]
    assert_equal [ "doc", "SRC-0007" ], [ agent_task.prov, agent_task.source ]
    assert_equal [ "declarado", "chat" ], [ relayed_task.prov, relayed_task.source ]
  end

  test "dates the opening when it happened in the world" do
    task = acting_as(:owner) { Task.open(title: "Encomendar fermento", occurred_on: Date.new(2026, 12, 10)) }

    assert_equal Date.new(2026, 12, 10), task.opened_on
    assert_equal Date.new(2026, 12, 10), task.events.sole.occurred_on
  end

  # test_brain.py::LedgerTests::test_agent_needs_source (R01-23, R01-24).
  test "refuses an agent's task without provenance or source, and keeps no code" do
    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { Task.open(title: "Pedir lenha") }
      assert_raises(Brain::Error::Validation) { Task.open(title: "Pedir lenha", prov: "observado") }
    end

    assert_not Task.exists?(title: "Pedir lenha")
    assert_equal "TASK-0001", acting_as(:owner) { Task.open(title: "Pedir lenha") }.code
  end

  test "opens a task with its people, blockers, due, effort, priority, link and origin" do
    task = acting_as(:owner) do
      Task.open(title: "Montar a vitrine de Natal", people: [ "marina-demo", people(:heitor_demo) ],
        blocked_by: [ tasks(:cardapio) ], unblocks: [ "TASK-0902" ], due_on: "2026-12-20", effort: "1h30",
        priority: "alta", link: "PROJ-1.2", origin: "reunião de segunda")
    end

    assert_equal [ people(:heitor_demo), people(:marina_demo) ], task.people.order(:slug).to_a
    assert_equal [ tasks(:cardapio) ], task.blocked_by.to_a
    assert_equal [ tasks(:forno_novo) ], task.unblocks.to_a
    assert_equal [ Date.new(2026, 12, 20), false, 90, "alta" ], [ task.due_on, task.due_suggested, task.effort_minutes, task.priority ]
    assert_equal [ "PROJ-1.2", "reunião de segunda" ], [ task.link, task.origin ]
    assert_equal({ "people" => %w[ heitor-demo marina-demo ], "blocked_by" => %w[ TASK-0908 ], "unblocks" => %w[ TASK-0902 ] },
      task.events.sole.particulars.slice("people", "blocked_by", "unblocks").transform_values(&:sort))
  end

  test "refuses a task without a title" do
    acting_as(:owner) do
      [ nil, "", "  " ].each do |title|
        assert_raises(ActiveRecord::RecordInvalid, title.inspect) { Task.open(title:) }
      end
    end
    assert_empty Event.all
  end

  test "keeps a title with unicode separators as given" do
    task = acting_as(:owner) { Task.open(title: "Forno\u2028a lenha\u0085e pedra\u2029ok") }

    assert_equal "Forno\u2028a lenha\u0085e pedra\u2029ok", task.reload.title
  end

  # test_brain.py::LedgerTests::test_reject_unknown_person (R01-26).
  test "refuses an owner or a person nobody knows" do
    acting_as(:owner) do
      assert_raises(Brain::Error::NotFound) { Task.open(title: "Ligar", owner: "ninguem-demo", list: "waiting") }
      assert_raises(Brain::Error::NotFound) { Task.open(title: "Ligar", people: [ "ninguem-demo" ]) }
      assert_raises(Brain::Error::Ambiguous) { Task.open(title: "Ligar", people: [ "Chef-demo" ]) }
    end
    assert_empty Task.where(title: "Ligar")
  end

  test "edits the title, status, priority, effort, link and origin with the before and after" do
    task = tasks(:forno)
    acting_as(:owner) do
      task.edit(title: "Conferir o forno a lenha e a chaminé", status: "fazendo", priority: "normal", effort: "2h",
        link: "PROJ-1", origin: "visita do bombeiro")
    end

    assert_equal [ "Conferir o forno a lenha e a chaminé", "fazendo", "normal", 120, "PROJ-1", "visita do bombeiro" ],
      [ task.title, task.status, task.priority, task.effort_minutes, task.link, task.origin ]
    event = task.events.sole
    assert_equal "task_updated", event.action
    assert_equal({ "title" => "Conferir o forno a lenha", "status" => "aberta", "priority" => "alta", "effort" => 90,
      "link" => nil, "origin" => nil }, event.particulars["before"])
    assert_equal "fazendo", event.particulars.dig("after", "status")
  end

  test "records nothing when an edit changes nothing" do
    acting_as(:owner) { tasks(:forno).edit(title: "Conferir o forno a lenha", priority: "alta") }

    assert_empty Event.all
  end

  # ACTION_STATUS: fechada and descartada come only from closing and dropping.
  test "sets only the open statuses, and only on an open task" do
    acting_as(:owner) do
      %w[ fechada descartada bloqueada FAZENDO ].each do |status|
        assert_raises(Brain::Error::Validation, status) { tasks(:forno).edit(status:) }
      end
      assert_raises(Brain::Error::Validation) { tasks(:farinha).edit(status: "aberta") }
    end

    assert_equal "aberta", tasks(:forno).reload.status
    assert_equal "fechada", tasks(:farinha).reload.status
  end

  test "refuses an unknown field" do
    assert_raises(ArgumentError) { acting_as(:owner) { tasks(:forno).edit(closed: true) } }
  end

  # spec/02 §4: effective status, blocked, late and age come from the model, never from input.
  test "derives the effective status" do
    assert_equal "bloqueada", tasks(:forno_novo).effective_status
    assert_equal "aguardando", tasks(:orcamento_forno).effective_status
    assert_equal "fazendo", tasks(:cardapio).effective_status
    assert_equal "fechada", tasks(:farinha).effective_status
    assert_equal "descartada", tasks(:vitrine).effective_status
  end

  test "is late when open, dated before today and not parked" do
    assert tasks(:cardapio).late?
    assert_equal 2, tasks(:cardapio).days_late

    [ :forno, :orcamento_forno, :centeio, :das ].each do |name|
      assert_not tasks(name).late?, name
      assert_equal 0, tasks(name).days_late, name
    end
  end

  test "is not late on its due date, nor once closed" do
    travel_to Time.utc(2026, 12, 18, 15) do
      assert_not tasks(:forno).late?
    end

    acting_as(:owner) { tasks(:cardapio).close }
    assert_not tasks(:cardapio).late?
  end

  test "counts the days since the last activity, or since it was opened" do
    assert_equal 13, tasks(:forno).age
    assert_nil tasks(:farinha).age

    acting_as(:owner) { tasks(:forno).add_note("Lenha seca chegou.", occurred_on: Date.new(2026, 12, 11)) }
    assert_equal 3, tasks(:forno).age
  end

  # test_issue176_todo_kpis.py: the overview cards of the board count what these scopes find.
  test "finds the owner's open tasks that are late, due within a week, blocked or parked" do
    mine = Task.active.mine

    assert_equal %w[ TASK-0901 TASK-0902 TASK-0905 TASK-0908 ], mine.order(:code).pluck(:code)
    assert_equal %w[ TASK-0908 ], mine.late.pluck(:code)
    assert_equal %w[ TASK-0901 ], mine.due_within(7).pluck(:code)
    assert_equal %w[ TASK-0902 ], mine.blocked.pluck(:code)
    assert_equal %w[ TASK-0905 ], mine.parked.pluck(:code)
  end

  # test_issue22_todo_filter.py: the board's "Feita" column holds what was closed in the last 14 days.
  test "finds the tasks closed since a day" do
    assert_equal [ tasks(:farinha) ], Task.closed_since(Date.new(2026, 11, 30)).to_a
    assert_empty Task.closed_since(Date.new(2026, 12, 10))
  end

  # E-11, D-07: every state change has its inverse, and the inverse brings the task back.
  test "undoes every change with its inverse" do
    inverses = {
      edit: [ :forno, ->(task) { task.edit(title: "Outro", priority: "baixa", list: "watching", owner: "marina-demo") },
        ->(task, event) { task.edit(**event.particulars["before"].symbolize_keys) } ],
      close: [ :forno, ->(task) { task.close(how: "feito") }, ->(task, _) { task.reopen(reason: "desfeito") } ],
      drop: [ :forno, ->(task) { task.drop(reason: "não precisa") }, ->(task, _) { task.reopen(reason: "desfeito") } ],
      reopen_closed: [ :farinha, ->(task) { task.reopen(reason: "faltou") }, ->(task, _) { task.close(how: "comprada no atacado", outcome: "10 sacos de 25 kg no estoque", occurred_on: Date.new(2026, 12, 9)) } ],
      reopen_dropped: [ :vitrine, ->(task) { task.reopen(reason: "voltou") }, ->(task, _) { task.drop(reason: "a reforma já troca a vitrine") } ],
      park: [ :forno, ->(task) { task.park }, ->(task, _) { task.unpark } ],
      unpark: [ :centeio, ->(task) { task.unpark }, ->(task, _) { task.park } ],
      set_due: [ :orcamento_forno, ->(task) { task.set_due("2026-12-20") }, ->(task, event) { task.restore_due(event) } ],
      confirm_due: [ :orcamento_forno, ->(task) { task.confirm_due }, ->(task, event) { task.restore_due(event) } ],
      clear_due: [ :orcamento_forno, ->(task) { task.clear_due }, ->(task, event) { task.restore_due(event) } ],
      add_blocker: [ :forno, ->(task) { task.add_blocker(tasks(:das)) }, ->(task, _) { task.remove_blocker(tasks(:das)) } ],
      remove_blocker: [ :forno_novo, ->(task) { task.remove_blocker(tasks(:orcamento_forno)) }, ->(task, _) { task.add_blocker(tasks(:orcamento_forno)) } ],
      involve: [ :forno, ->(task) { task.involve("heitor-demo") }, ->(task, _) { task.uninvolve("heitor-demo") } ],
      uninvolve: [ :cardapio, ->(task) { task.uninvolve("marina-demo") }, ->(task, _) { task.involve("marina-demo") } ],
      add_note: [ :forno, ->(task) { task.add_note("Pedir lenha.") }, ->(task, _) { task.remove_note(task.notes.last) } ]
    }

    acting_as(:owner) do
      inverses.each do |name, (fixture, change, inverse)|
        task = tasks(fixture).reload
        before = state_of(task)

        change.(task)
        assert_not_equal before, state_of(task.reload), "#{name} changed nothing"
        inverse.(task, task.events.order(:id).last)

        assert_equal before, state_of(task.reload), name
      end
    end
  end

  # An opening is a fact; dropping the task is its undo, and the code stays taken (C-04).
  test "undoes an opening by dropping the task" do
    task = acting_as(:owner) { Task.open(title: "Sobra") }
    acting_as(:owner) { task.drop(reason: "aberta por engano") }

    assert_not task.open?
    assert_equal %w[ task_opened task_dropped ], task.events.order(:id).pluck(:action)
    assert_equal "TASK-0002", acting_as(:owner) { Task.open(title: "Outra") }.code
  end

  private
    def state_of(task)
      task.attributes.except("updated_at").merge(
        people: task.people.pluck(:slug).sort, blocked_by: task.blocked_by.pluck(:code).sort,
        unblocks: task.unblocks.pluck(:code).sort, notes: task.notes.pluck(:body),
        closure: task.closure&.attributes&.slice("how", "outcome", "closed_on"))
    end
end
