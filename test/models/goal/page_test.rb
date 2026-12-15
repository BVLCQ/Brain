require "test_helper"

# A goal's page as Brain 2's model builds it: its health and the project it comes from, its projects and the history
# of its plan.
class Goal::PageTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "shows the goal's health, the project it comes from, and its projects" do
    page = Goal::Page.new("G91")

    assert_equal [ "em-risco", "em risco", "PROJ-92", "PROJ-92.2 venceu há 1d (Cardápio e precificação)" ],
      page.to_h.values_at(:health, :health_label, :health_from, :health_reason)
    assert_equal [ [ "PROJ-91", 25, "atencao" ], [ "PROJ-92", 40, "em-risco" ] ], page.projects.map { [ it.id, it.progress.pct, it.health.level ] }
    assert_equal [ 31, 35, Date.new(2026, 12, 10) ], [ page.progress.pct, page.declared[:pct], page.last_activity ]
  end

  test "lists the plan changes of the goal and of its projects, oldest first" do
    acting_as(:owner) do
      goals(:sem_sustos).revise(why: "a loja não para", reason: "conversa com a Marina-demo")
      projects(:cardapio_natal).revise(title: "Cardápio de Natal e Ano Novo")
      goals(:produtores).revise(why: "queijo da serra")
    end

    assert_equal [ "GOAL-91", "PROJ-92" ], Goal::Page.new("GOAL-91").plan_history.map(&:node_code)
  end

  test "is on track with no projects" do
    goal = acting_as(:owner) { Goal.add(title: "Curso de confeitaria para a equipe") }

    assert_equal [ "em-dia", nil, "", [], nil ], Goal::Page.new(goal.code).to_h.values_at(:health, :health_from, :health_reason, :projects, :last_activity)
  end
end
