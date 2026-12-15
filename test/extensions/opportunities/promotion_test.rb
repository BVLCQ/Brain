require "test_helper"

# Promoting an opportunity (Brain 2's `opportunity promote`, cli_portfolio._promote): it becomes a node of the plan at
# the level the owner chooses, behind the structural gate, with the node's PlanChange; and only then is it em-andamento.
class Opportunities::PromotionTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "promotes to a new goal, with its plan change, and moves the opportunity to em-andamento" do
    opportunity = opportunities_opportunities(:encomendas)

    acting_as(:owner) { opportunity.promote(level: "goal") }

    goal = Goal.find_by_code!(opportunity.goal_code)
    assert_equal [ "Encomendas de Natal por mensagem", "as encomendas de Natal chegam por telefone e se perdem no caderno do balcão" ],
      [ goal.title, goal.why ]
    assert_equal [ "goal", "em-andamento", nil, nil ], [ opportunity.promoted_level, opportunity.status, opportunity.project_code, opportunity.deliverable_code ]
    assert_equal [ [ goal.code, "added", "#{goal.code} goal criado: Encomendas de Natal por mensagem", "promoção de OPP-0091: Encomendas de Natal por mensagem" ] ],
      PlanChange.all.map { [ it.node_code, it.kind, it.diff, it.reason ] }

    event = opportunity.events.sole
    assert_equal "opportunity_promoted", event.action
    assert_equal({ "level" => "goal", "node" => goal.code, "goal" => goal.code, "before" => "triagem", "after" => "em-andamento" }, event.particulars)
  end

  test "promotes to a project under a goal, owned by the owner" do
    opportunity = opportunities_opportunities(:encomendas)

    acting_as(:owner) { opportunity.promote(level: "project", goal: "G91", title: "Encomendas pelo site", reason: "Natal chegando", evidence: "SRC-0001") }

    project = Project.find_by_code!(opportunity.project_code)
    assert_equal [ "Encomendas pelo site", goals(:sem_sustos), people(:voce) ], [ project.title, project.goal, project.owner ]
    assert_equal [ "project", "GOAL-91" ], [ opportunity.promoted_level, opportunity.goal_code ]
    change = PlanChange.sole
    assert_equal [ project.code, "#{project.code} projeto criado sob GOAL-91: Encomendas pelo site", "Natal chegando", "SRC-0001" ],
      [ change.node_code, change.diff, change.reason, change.evidence ]
  end

  test "promotes to a deliverable under a project, which writes its plan change too" do
    opportunity = opportunities_opportunities(:levain_automatico)

    acting_as(:owner) { opportunity.promote(project: "PROJ-91") }

    assert_equal [ "deliverable", "PROJ-91.5", "PROJ-91", "GOAL-91" ],
      [ opportunity.promoted_level, opportunity.deliverable_code, opportunity.project_code, opportunity.goal_code ]
    assert_equal "Lembrete automático do levain", Deliverable.find_by_code!("PROJ-91.5").title
    assert_equal [ [ "PROJ-91.5", "added", "PROJ-91.5 entregável criado sob PROJ-91: Lembrete automático do levain" ] ],
      PlanChange.all.map { [ it.node_code, it.kind, it.diff ] }
    assert_equal %w[ deliverable_added opportunity_promoted ], Event.order(:id).pluck(:action)
  end

  test "reads the level from the target when none is given, and refuses a level that does not match its target" do
    assert_equal "project", acting_as(:owner) { opportunities_opportunities(:encomendas).promote(goal: "GOAL-92") }.promoted_level

    opportunity = opportunities_opportunities(:levain_automatico)
    [
      {}, { level: "tarefa" }, { level: "goal", goal: "GOAL-91" }, { level: "goal", project: "PROJ-91" },
      { level: "project" }, { level: "project", project: "PROJ-91" }, { level: "project", goal: "GOAL-404" },
      { level: "deliverable" }, { level: "deliverable", goal: "GOAL-91" }, { level: "deliverable", project: "PROJ-404" }
    ].each do |arguments|
      assert_raises(Brain::Error::Validation, arguments.inspect) { acting_as(:owner) { opportunity.promote(**arguments) } }
    end
    assert_equal "priorizada", opportunity.reload.status
  end

  test "promotes an opportunity once" do
    opportunity = opportunities_opportunities(:encomendas)
    acting_as(:owner) { opportunity.promote(level: "goal") }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { opportunity.promote(level: "project", goal: "GOAL-91") } }
    assert_match opportunity.goal_code, error.message
    assert_equal 1, PlanChange.count
  end

  test "promotes only in the owner's voice, and changes nothing otherwise" do
    opportunity = opportunities_opportunities(:encomendas)

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { opportunity.promote(level: "goal") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { opportunity.promote(level: "goal") } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:system) { opportunity.promote(level: "goal") } }
    assert_empty PlanChange.all
    assert_empty Event.all
    assert_equal [ "triagem", nil ], [ opportunity.reload.status, opportunity.promoted_level ]

    acting_as(:relay) { opportunity.promote(level: "deliverable", project: "PROJ-93") }
    assert_equal [ "agent", "pode registrar" ], [ PlanChange.sole.approval_presence, PlanChange.sole.approval_quote ]
  end

  test "lets a promoted opportunity come back to em-andamento after another stage" do
    opportunity = opportunities_opportunities(:encomendas)
    acting_as(:owner) { opportunity.promote(level: "goal") }

    acting_as(:owner) { opportunity.change_status("piloto") }
    acting_as(:owner) { opportunity.change_status("em-andamento") }

    assert_equal "em-andamento", opportunity.status
  end
end
