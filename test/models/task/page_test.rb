require "test_helper"

# A task's page (spec/04 §4; the owner's pick A of `tarefa`): every field, the blockers both ways, the notes, where it
# sits, how long it has waited and its history from the events, read up front in the same number of queries.
class Task::PageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "opens a task by any accepted form of its code, or by the task itself" do
    assert_equal "TASK-0901", Task::Page.new("task-0901").task.code
    assert_equal "TASK-0901", Task::Page.new(tasks(:forno)).task.code
    assert_raises(ActiveRecord::RecordNotFound) { Task::Page.new("TASK-0999") }
  end

  test "lists what a task waits on and what waits on it" do
    held = Task::Page.new("TASK-0902")
    blocker = Task::Page.new("TASK-0903")

    assert_equal [ [ "TASK-0903", true, "Caio-demo", Date.new(2026, 12, 16) ] ], held.blocked_by.map { [ it.id, it.open, it.owner_name, it.due ] }
    assert held.blocked?
    assert_equal %w[ TASK-0902 ], blocker.unblocks.map(&:id)
    assert_empty blocker.blocked_by
  end

  test "lists the open blockers first, and is no longer blocked once they close" do
    acting_as(:owner) do
      tasks(:forno_novo).add_blocker("TASK-0901")
      tasks(:orcamento_forno).close
    end
    page = Task::Page.new("TASK-0902")

    assert_equal [ [ "TASK-0901", true ], [ "TASK-0903", false ] ], page.blocked_by.map { [ it.id, it.open ] }
    assert page.blocked?
    acting_as(:owner) { tasks(:forno).close }
    assert_not Task::Page.new("TASK-0902").blocked?
  end

  test "says where a task sits in the board's words" do
    assert_equal %w[ depois aberta fazendo aguardando aguardando fechada descartada ],
      %w[ TASK-0905 TASK-0901 TASK-0908 TASK-0902 TASK-0903 TASK-0906 TASK-0907 ].map { Task::Page.new(it).status }
  end

  test "tells the history from the events, oldest first, and the age from the last of them" do
    acting_as(:owner) do
      task = Task.open(title: "Encomendar lenha de eucalipto", occurred_on: Date.new(2026, 12, 4))
      task.add_note("pedir 2 metros", occurred_on: Date.new(2026, 12, 10))
    end
    page = Task::Page.new("TASK-0001")

    assert_equal %w[ task_opened task_noted ], page.history.map(&:action)
    assert_equal 4, page.age
    assert_equal [ "pedir 2 metros" ], page.notes.map(&:body)
    assert_equal 13, Task::Page.new("TASK-0901").age, "no events: the age counts from the day it was opened"
    assert_nil Task::Page.new("TASK-0906").age
  end

  test "holds the source only when it is an original Brain keeps" do
    acting_as(:owner) { tasks(:forno).update_columns(source: "SRC-0901") }

    assert_equal Set["SRC-0901"], Task::Page.new("TASK-0901").held_sources
    assert_empty Task::Page.new("TASK-0903").held_sources, "SRC-0001 is not held"
    assert_empty Task::Page.new("TASK-0902").held_sources, "the panel is not a code"
  end

  test "reads a task in the same number of queries however much it holds" do
    record = ->(blockers, note, person) do
      acting_as(:owner) do
        blockers.each { Task.open(title: it, unblocks: [ "TASK-0901" ]) }
        tasks(:forno).add_note(note)
        tasks(:forno).involve(person)
      end
    end

    record.call([ "Limpar a chaminé" ], "nota um", "heitor-demo")
    before = queries_in { Task::Page.new("TASK-0901").to_h }
    record.call([ "Trocar o termômetro", "Comprar lenha seca" ], "nota dois", "marina-demo")

    assert_equal before, queries_in { Task::Page.new("TASK-0901").to_h }
  end
end
