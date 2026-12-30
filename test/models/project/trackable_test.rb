require "test_helper"

# Brain 2's model.project_health, rule by rule, with its reasons in PT-BR; and a goal's health, its worst project's.
class Project::TrackableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reads the bakery's projects and goals" do
    assert_health [ "atencao", "atenção", "PROJ-91.3 vence em 4d" ], projects(:reforma)
    assert_health [ "em-risco", "em risco", "PROJ-92.2 venceu há 1d (Cardápio e precificação)" ], projects(:cardapio_natal)
    assert_health [ "travado", "travado", "nenhum movimento registrado" ], projects(:acordos)
    assert_health [ "depois", "depois", "projeto depois" ], projects(:ponto_novo)

    assert_equal [ "em-risco", "PROJ-92.2 venceu há 1d (Cardápio e precificação)", "PROJ-92" ], goals(:sem_sustos).health.to_h.values
    assert_equal [ "travado", "PROJ-93" ], goals(:produtores).health.to_h.values_at(:level, :from)
    assert_equal [ "depois", "PROJ-94" ], goals(:segundo_ponto).health.to_h.values_at(:level, :from)
  end

  test "names a project that is not active by its status" do
    { "congelado" => [ "congelado", "congelado" ], "finalizado" => [ "fechado", "finalizado" ] }.each do |status, (level, label)|
      acting_as(:owner) { projects(:reforma).revise(status:) }

      assert_health [ level, label, "projeto #{status}" ], projects(:reforma)
    end
  end

  test "is complete when every deliverable counted is done" do
    acting_as(:owner) { [ deliverables(:forno_instalado), deliverables(:vitrine_nova) ].each { it.mark("feito") } }

    assert_health [ "concluido", "concluído", "todos os entregáveis feitos" ], projects(:reforma)
  end

  test "names the deliverable late the longest" do
    deliverables(:vitrine_nova).update!(due_on: Date.new(2026, 12, 4))

    assert_health [ "em-risco", "em risco", "PROJ-91.4 venceu há 10d (Vitrine nova montada)" ], projects(:reforma)
  end

  test "names the owner's task late the longest, whatever its list" do
    deliverables(:precos).update!(due_on: Date.new(2027, 1, 10))
    assert_health [ "em-risco", "em risco", "TASK-0908 atrasada 2d" ], projects(:cardapio_natal)

    acting_as(:owner) { Task.open(title: "Comprar caixas de panetone", list: "watching", due_on: "2026-12-10", project: "PROJ-92") }
    assert_health [ "em-risco", "em risco", "TASK-0001 atrasada 4d" ], projects(:cardapio_natal)
  end

  # A fresh install opens Início before the owner's record exists (spec/08 §4): no task is his yet.
  test "counts no late task of the owner's before the owner's record exists" do
    deliverables(:precos).update!(due_on: Date.new(2027, 1, 10))
    Person.where(owner: true).update_all(owner: false)

    assert_not_equal "TASK-0908 atrasada 2d", projects(:cardapio_natal).health.reason
  end

  # A task someone else owes, or one the owner put off on purpose, is never his lateness.
  test "leaves out the tasks of others and the parked ones" do
    deliverables(:precos).update!(due_on: Date.new(2027, 1, 10))
    acting_as(:owner) do
      tasks(:cardapio).park
      Task.open(title: "Mandar as fotos dos doces", owner: "marina-demo", due_on: "2026-12-01", project: "PROJ-92")
    end

    assert_equal "em-dia", projects(:cardapio_natal).health.level
  end

  test "is stuck when nothing moved for over two weeks and work is open" do
    travel_to Time.utc(2026, 12, 25, 15)
    deliverables(:forno_instalado).update!(due_on: nil)

    assert_health [ "travado", "travado", "sem movimento há 15d" ], projects(:reforma)
  end

  test "is stuck with no deliverable left to deliver, while a task of it is open" do
    project = projects(:reforma)
    project.deliverables.each { it.update!(state: "cancelado") }
    project.tasks.active.each { it.update_columns(owner_id: people(:heitor_demo).id) }
    travel_to Time.utc(2026, 12, 25, 15)
    assert_health [ "travado", "travado", "sem movimento há 15d" ], project

    project.tasks.active.each { it.update_columns(status: "descartada") }
    assert_equal "em-dia", Project.find(project.id).health.level
  end

  test "is not stuck at two weeks exactly, nor with nothing open" do
    travel_to Time.utc(2026, 12, 24, 15)
    deliverables(:forno_instalado).update!(due_on: nil)
    assert_health [ "em-dia", "em dia", "último movimento 10/12" ], projects(:reforma)

    [ deliverables(:contratos), deliverables(:visitas) ].each { it.update!(state: "cancelado") }
    assert_health [ "em-dia", "em dia", "sem prazos próximos" ], projects(:acordos)
  end

  test "counts as movement the tasks, decisions, documents, wins and deliverables marked" do
    project = projects(:acordos)
    assert_nil project.last_activity_on

    acting_as(:owner) { Decision.make(title: "Visitar um produtor por semana", decided_by: "eu", project: "PROJ-93", occurred_on: Date.new(2026, 12, 2)) }
    assert_equal Date.new(2026, 12, 2), project.last_activity_on

    acting_as(:owner) { Win.record(title: "Primeiro produtor visitado", ref: "PROJ-93.2", occurred_on: Date.new(2026, 12, 5)) }
    assert_equal Date.new(2026, 12, 5), project.last_activity_on

    acting_as(:owner) { deliverables(:visitas).mark("feito", occurred_on: Date.new(2026, 12, 8)) }
    assert_equal Date.new(2026, 12, 8), project.last_activity_on

    acting_as(:owner) { Task.open(title: "Ligar para o produtor de queijo", project: "PROJ-93") }
    assert_equal Date.new(2026, 12, 14), project.last_activity_on
    assert_equal Date.new(2026, 12, 10), projects(:reforma).last_activity_on
  end

  test "asks for attention for a deliverable due today, or within a week" do
    deliverables(:forno_instalado).update!(due_on: Date.new(2026, 12, 14))
    assert_health [ "atencao", "atenção", "PROJ-91.3 vence hoje" ], projects(:reforma)

    deliverables(:forno_instalado).update!(due_on: Date.new(2026, 12, 21))
    assert_health [ "atencao", "atenção", "PROJ-91.3 vence em 7d" ], projects(:reforma)

    deliverables(:forno_instalado).update!(due_on: Date.new(2026, 12, 22))
    assert_health [ "em-dia", "em dia", "último movimento 10/12" ], projects(:reforma)
  end

  test "is on track with no due date near and no movement yet, when nothing is open" do
    project = acting_as(:owner) { goals(:produtores).add_project(title: "Feira de produtores") }

    assert_health [ "em-dia", "em dia", "sem prazos próximos" ], project
    assert_equal [ "travado", "PROJ-93" ], goals(:produtores).health.to_h.values_at(:level, :from)
  end

  test "keeps a goal with no projects on track" do
    goal = acting_as(:owner) { Goal.add(title: "Vender para cafés") }

    assert_equal [ "em-dia", "", nil ], goal.health.to_h.values
  end

  private
    def assert_health(expected, project)
      health = project.reload.health
      assert_equal expected, [ health.level, health.label, health.reason ], project.code
    end
end
