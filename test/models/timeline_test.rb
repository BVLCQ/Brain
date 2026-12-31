require "test_helper"

# Linha do tempo (Brain 2's model._timeline): what happened in the last 90 days, newest first, and what is due in the
# next 45, the late included.
class TimelineTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "lists what happened, newest first" do
    assert_equal [ [ "2026-12-12", "conquista", "WIN-0902" ], [ "2026-12-10", "reunião", "SRC-0901" ], [ "2026-12-10", "decisão", "DEC-0902" ],
      [ "2026-12-09", "conquista", "WIN-0901" ], [ "2026-12-09", "tarefa fechada", "TASK-0906" ], [ "2026-12-09", "entregável", "PROJ-92.1" ],
      [ "2026-12-08", "decisão", "DEC-0903" ], [ "2026-12-05", "entregável", "PROJ-91.1" ], [ "2026-11-30", "decisão", "DEC-0901" ] ],
      Timeline.new.past.map { [ it.date.iso8601, it.kind, it.id ] }
  end

  test "names the people of each item: who decided, who a meeting cites, the owner and whoever a closed task involves" do
    people = Timeline.new.past.to_h { [ it.id, it.people ] }

    assert_equal %w[ caio-demo voce ], people["DEC-0902"]
    assert_equal %w[ caio-demo marina-demo ], people["SRC-0901"]
    assert_equal %w[ voce ], people["TASK-0906"]
    assert_equal [ [], [] ], people.values_at("WIN-0901", "PROJ-92.1")

    acting_as(:owner) { Task.open(title: "Provar o panetone", people: [ "heitor-demo" ]).close(how: "provado") }
    assert_equal %w[ heitor-demo voce ], Timeline.new.past.find { it.id == "TASK-0001" }.people
  end

  test "lists what is due, the late included, oldest first" do
    assert_equal [ [ "2026-12-01", "TASK-0905", false ], [ "2026-12-12", "TASK-0908", true ], [ "2026-12-13", "PROJ-92.2", true ],
      [ "2026-12-18", "PROJ-91.3", false ], [ "2026-12-18", "TASK-0901", false ], [ "2027-01-13", "PROJ-93.1", false ], [ "2027-01-15", "PROJ-91.4", false ] ],
      Timeline.new.future.map { [ it.date.iso8601, it.id, it.overdue ] }
  end

  # A fresh install opens Linha do tempo before the owner's record exists (spec/08 §4): no task is his yet.
  test "lists no task of the owner's before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    timeline = Timeline.new

    assert_not_includes timeline.past.map(&:id), "TASK-0906"
    assert_equal %w[ PROJ-92.2 PROJ-91.3 PROJ-93.1 PROJ-91.4 ], timeline.future.map(&:id)
  end

  test "keeps 90 days back and 45 ahead, both ends included" do
    acting_as(:owner) do
      Win.record(title: "Forno antigo vendido", occurred_on: Date.new(2026, 9, 15))
      Win.record(title: "Balcão pintado", occurred_on: Date.new(2026, 9, 14))
      Task.open(title: "Renovar o alvará", due_on: "2027-01-28")
      Task.open(title: "Trocar o extintor", due_on: "2027-01-29")
    end
    timeline = Timeline.new

    assert_equal [ Date.new(2026, 9, 15), Date.new(2027, 1, 28) ], [ timeline.back, timeline.ahead ]
    assert_includes timeline.past.map(&:id), "WIN-0001"
    assert_not_includes timeline.past.map(&:id), "WIN-0002"
    assert_includes timeline.future.map(&:id), "TASK-0001"
    assert_not_includes timeline.future.map(&:id), "TASK-0002"
  end

  test "lists plan changes and says who decided" do
    acting_as(:owner) { goals(:sem_sustos).revise(why: "a loja não para") }
    timeline = Timeline.new

    assert_equal [ "plano", "GOAL-91 editado · por quê: a loja que paga as contas não pode parar durante a reforma → a loja não para" ],
      timeline.past.find { it.id.start_with?("plan-") }.to_h.values_at(:kind, :title)
    assert_equal [ "Heitor-demo", "Você (demo)" ], timeline.past.find { it.id == "DEC-0903" }.who.split(", ").sort
  end
end
