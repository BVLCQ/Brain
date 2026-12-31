require "test_helper"

# A project's page as Brain 2's model builds it: deliverables, decisions, tasks by list, people with their roles,
# documents, the timeline, the last activity, the health and the next deliverable due.
class Project::PageTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "answers with Brain 2's keys" do
    assert_equal %i[ id title goal goal_title status owner progress declared deliverables decisions actions people artifacts timeline
      last_activity health next_due ], Project::Page.new("PROJ-91").to_h.keys
  end

  test "lists the tasks by list, open ones in code order" do
    acting_as(:owner) { Task.open(title: "Medir a parede do forno", list: "watching", project: "PROJ-91") }

    assert_equal({ mine: %w[ TASK-0902 ], waiting: %w[ TASK-0903 ], watching: %w[ TASK-0001 ], closed: [] }, Project::Page.new("PROJ-91").actions)
  end

  test "keeps the last 15 closed or dropped tasks, the latest first" do
    acting_as(:owner) do
      17.times do |n|
        task = Task.open(title: %w[ Broa Sonho Bolo Pudim Torta Quindim Cocada Brigadeiro Pastel Coxinha Esfiha Empada Rosca Bolacha Pamonha Curau Canjica ][n],
          project: "PROJ-92")
        n.even? ? task.close(occurred_on: Date.new(2026, 12, 1) + n) : task.drop(reason: "fora do cardápio", occurred_on: Date.new(2026, 12, 1) + n)
      end
    end
    closed = Project::Page.new("PROJ-92").actions[:closed]

    assert_equal 15, closed.size
    assert_equal %w[ TASK-0017 TASK-0016 TASK-0015 ], closed.first(3)
    assert_not_includes closed, "TASK-0001"
  end

  test "names the people of the project with their roles, the busiest first" do
    people = Project::Page.new("PROJ-91").people

    assert_equal [ [ "voce", [ "dono de tarefa", "dono do projeto" ], 2 ], [ "caio-demo", [ "dono de tarefa", "citado" ], 2 ], [ "marina-demo", [ "citado" ], 1 ] ],
      people.map { it.to_h.values_at(:id, :roles, :count) }
  end

  test "lists its documents, the newest first, and its decisions" do
    acting_as(:owner) { Decision.make(title: "Forno instalado num sábado", decided_by: "eu", project: "PROJ-91") }
    page = Project::Page.new("PROJ-91")

    assert_equal %w[ SRC-0901 SRC-0902 ], page.artifacts
    assert_equal %w[ DEC-0001 ], page.decisions
  end

  test "tells its story newest first: meetings, decisions, wins, deliverables done and tasks opened and closed" do
    acting_as(:owner) { Win.record(title: "Forno antigo vendido", ref: "TASK-0902", occurred_on: Date.new(2026, 12, 11)) }

    assert_equal [ [ "2026-12-11", "conquista", "WIN-0001", nil ], [ "2026-12-10", "tarefa aberta", "TASK-0903", "Caio-demo" ],
      [ "2026-12-10", "reunião", "SRC-0901", nil ], [ "2026-12-05", "entregável", "PROJ-91.1", nil ], [ "2026-12-02", "tarefa aberta", "TASK-0902", "Você (demo)" ] ],
      Project::Page.new("PROJ-91").timeline.map { [ it.date.iso8601, it.kind, it.id, it.who ] }
  end

  test "dates a task the import dropped by its Brain 2 event, on the closed list and the timeline" do
    task = acting_as(:owner) do
      Task.open(title: "Trocar o piso da sala", list: "mine", project: "PROJ-91").tap do |dropped|
        dropped.update!(status: "descartada", drop_reason: "o piso ficou")
        Event.create!(action: "v2_action_dropped", eventable: dropped, code: dropped.code, occurred_on: Date.new(2026, 12, 11),
          presence: "owner", actor_kind: "import", prov: "declarado",
          particulars: { "v2" => { "seq" => 9, "ts" => "2026-12-11T10:00:00-03:00", "type" => "action.dropped", "id" => dropped.code,
            "date" => "2026-12-11", "by" => "owner", "prov" => "declarado", "source" => "chat", "data" => { "reason" => "o piso ficou" } } })
      end
    end
    page = Project::Page.new("PROJ-91")

    assert_includes page.actions[:closed], task.code
    dropped = page.timeline.find { it.id == task.code && it.kind == "tarefa descartada" }
    assert_equal [ Date.new(2026, 12, 11), task.code ], [ dropped.date, dropped.id ],
      "the imported drop's day dates the task, as Brain 2's own drop would"
  end

  test "computes its last activity, health and next deliverable due" do
    page = Project::Page.new("PROJ-91")

    assert_equal [ Date.new(2026, 12, 10), "atencao", "PROJ-91.3 vence em 4d" ], [ page.last_activity, page.health.level, page.health.reason ]
    assert_equal [ "PROJ-91.3", "Forno misto instalado", Date.new(2026, 12, 18) ], page.next_due.to_h.values_at(:id, :title, :date)
    assert_equal [ "GOAL-91", "Primeiro ponto sem sustos", 25 ], [ page.goal, page.goal_title, page.progress.pct ]
  end

  test "reads the same page for every presence" do
    pages = PRESENCE_CASES.keys.map { |who| acting_as(who) { Project::Page.new("PROJ-91").to_h } }

    assert_equal 1, pages.uniq.size
  end
end
