require "test_helper"

# Due dates (G-09): a firm due, or the agent's suggestion with its reason, purple until the owner confirms it.
class Task::DueableTest < ActiveSupport::TestCase
  include TaskTestHelper, UndoVoice

  test "sets a firm due from the owner, whatever was there" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.set_due("sex") }

    assert_equal [ Date.new(2026, 12, 18), false, nil ], [ task.due_on, task.due_suggested, task.due_reason ]
    event = task.events.sole
    assert_equal "task_due_set", event.action
    assert_equal({ "due_on" => "2026-12-16", "due_suggested" => true, "due_reason" => "Caio-demo prometeu o orçamento na reunião de 10/12" },
      event.particulars["before"])
    assert_equal({ "due_on" => "2026-12-18", "due_suggested" => false, "due_reason" => nil }, event.particulars["after"])
  end

  # "Any owner due is firm": the owner's word, typed or relayed, is a declaration.
  test "makes every due the owner gives firm, at opening too" do
    { owner: "Assar o pão de queijo", relay: "Assar a broa de milho" }.each do |who, title|
      task = acting_as(who) { Task.open(title:, due_on: "amanhã") }

      assert_equal [ Date.new(2026, 12, 15), false ], [ task.due_on, task.due_suggested ], who
    end
  end

  test "lets the agent suggest a due with the reason it rests on" do
    task = tasks(:forno)
    acting_as(:agent) { task.suggest_due("2026-12-17", reason: "o bombeiro visita no dia 18", prov: "doc", source: "SRC-0003") }

    assert_equal [ Date.new(2026, 12, 17), true, "o bombeiro visita no dia 18" ], [ task.due_on, task.due_suggested, task.due_reason ]
    assert task.due_suggested?
    assert_equal "task_due_suggested", task.events.sole.action
  end

  test "lets the agent open a task with a suggested due" do
    task = acting_as(:agent) do
      Task.open(title: "Pedir lenha", due_on: "+3d", due_suggested: true, due_reason: "o estoque acaba na quinta", prov: "observado", source: "SRC-0004")
    end

    assert_equal [ Date.new(2026, 12, 17), true, "o estoque acaba na quinta" ], [ task.due_on, task.due_suggested, task.due_reason ]
  end

  # G-09: suggested only when there is context to base it on.
  test "refuses a suggestion without a reason, or a reason without a suggestion" do
    acting_as(:agent) do
      [ nil, "", "\u2029" ].each do |reason|
        assert_raises(ActiveRecord::RecordInvalid, reason.inspect) { tasks(:forno).suggest_due("2026-12-17", reason:, prov: "doc", source: "SRC-0003") }
      end
      assert_raises(ActiveRecord::RecordInvalid) do
        Task.open(title: "Pedir lenha", due_on: "2026-12-17", due_reason: "o estoque acaba", prov: "doc", source: "SRC-0003")
      end
    end
    assert_equal [ Date.new(2026, 12, 18), false ], [ tasks(:forno).reload.due_on, tasks(:forno).due_suggested ]
  end

  # schema.py: only the agent suggests a due; the owner's due is a declaration.
  test "refuses a suggestion from the owner" do
    [ :owner, :relay, :system ].each do |who|
      error = assert_raises(Brain::Error::Validation, who.inspect) { acting_as(who) { tasks(:forno).suggest_due("2026-12-17", reason: "acho") } }
      assert_equal "task_due_suggested: só o agente sugere prazo; prazo do dono é declaração, firme", error.message

      assert_raises(Brain::Error::Validation, who.inspect) do
        acting_as(who) { Task.open(title: "Pedir lenha", due_on: "2026-12-17", due_suggested: true, due_reason: "acho") }
      end
    end
  end

  test "confirms the suggested due, which turns firm and keeps its reason" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.confirm_due }

    assert_equal [ Date.new(2026, 12, 16), false, "Caio-demo prometeu o orçamento na reunião de 10/12" ],
      [ task.due_on, task.due_suggested, task.due_reason ]
    assert_equal "task_due_confirmed", task.events.sole.action
  end

  test "refuses to confirm a due that is not a pending suggestion" do
    [ :forno, :das ].each do |name|
      error = assert_raises(Brain::Error::Validation, name.inspect) { acting_as(:owner) { tasks(name).confirm_due } }

      assert_equal "task_due_confirmed: confirmar o prazo é só do dono e só vale com prazo sugerido pendente", error.message
    end
  end

  # test_brain.py::LedgerTests::test_clear_due (R01-07): a due is cleared on purpose, never by sending an empty one.
  test "clears the due and its suggestion" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) { task.clear_due }

    assert_equal [ nil, false, nil ], [ task.due_on, task.due_suggested, task.due_reason ]
    assert_equal "task_due_cleared", task.events.sole.action
  end

  test "refuses an empty due instead of clearing it" do
    acting_as(:owner) do
      [ nil, "", " " ].each { |on| assert_raises(Brain::Error::Validation, on.inspect) { tasks(:forno).set_due(on) } }
    end
    assert_equal Date.new(2026, 12, 18), tasks(:forno).reload.due_on
  end

  test "restores the due an event changed" do
    task = tasks(:orcamento_forno)
    acting_as(:owner) do
      task.confirm_due
      task.restore_due(task.events.last)
    end

    assert_equal [ Date.new(2026, 12, 16), true ], [ task.due_on, task.due_suggested ]
    assert_equal %w[ task_due_confirmed task_due_restored ], task.events.order(:id).pluck(:action)
  end

  # #55: a firm due, taken away or brought back, needs the owner's voice whichever side of the change holds it.
  {
    "his confirmation" => [ :orcamento_forno, [ ->(it) { it.confirm_due } ] ],
    "his undo of his confirmation" => [ :orcamento_forno, [ ->(it) { it.confirm_due }, ->(it) { it.events.last.undo } ] ],
    "the due he set where there was none" => [ :das, [ ->(it) { it.clear_due if it.due_on }, ->(it) { it.set_due("2026-12-20") } ] ],
    "the due he set over a suggestion" => [ :orcamento_forno, [ ->(it) { it.set_due("2026-12-20") } ] ],
    "his clearing of a firm due" => [ :forno, [ ->(it) { it.clear_due } ] ]
  }.each do |name, (fixture, acts)|
    test "refuses an agent alone and an unattended run the undo of #{name}, and lets the owner and his relay both ways" do
      task = tasks(fixture)
      acts.each { |act| acting_as(:owner) { act.call(task.reload) } }

      assert_owner_undoes_alone task,
        "task_due_restored: desfazer ou refazer a mudança de um prazo firme de #{task.code} é do dono, na sessão dele ou repassado com a fala dele"
    end
  end

  test "lets an agent alone and an unattended run undo a suggestion that replaced none, or another suggestion" do
    task = tasks(:forno)
    acting_as(:owner) { task.clear_due }
    %w[ 2026-12-17 2026-12-19 ].each { |on| acting_as(:agent) { task.suggest_due(on, reason: "o bombeiro visita", **provenance_of(:agent)) } }
    first, second = task.events.where(action: "task_due_suggested").order(:id).to_a

    acting_as(:agent) { second.undo(**provenance_of(:agent)) }
    assert_equal [ Date.new(2026, 12, 17), true ], [ task.reload.due_on, task.due_suggested ]
    acting_as(:unattended) { first.undo(**provenance_of(:unattended)) }
    assert_equal [ nil, false ], [ task.reload.due_on, task.due_suggested ]
  end

  # Taking the suggestion back would leave the due firm, with nobody confirming it.
  test "refuses an agent the undo of its own suggestion when a firm due would come back" do
    task = tasks(:forno)
    acting_as(:agent) { task.suggest_due("2026-12-17", reason: "o bombeiro visita", **provenance_of(:agent)) }

    assert_refuses_undo task, task.events.sole
    assert task.reload.due_suggested
  end

  test "restores only the due changes of the same task" do
    acting_as(:owner) do
      tasks(:forno).park
      tasks(:cardapio).set_due("2026-12-19")

      assert_raises(ArgumentError) { tasks(:forno).restore_due(tasks(:forno).events.sole) }
      assert_raises(ArgumentError) { tasks(:forno).restore_due(tasks(:cardapio).events.sole) }
    end
  end
end
