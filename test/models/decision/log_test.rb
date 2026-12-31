require "test_helper"

# Decisões (Brain 2's model.decisions): newest first, a superseded decision staying in the log with its successor.
class Decision::LogTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "lists the decisions by date and code, newest first" do
    acting_as(:owner) { Decision.make(title: "Abrir no feriado de Natal", decided_by: "eu", occurred_on: Date.new(2026, 12, 10)) }

    assert_equal %w[ DEC-0902 DEC-0001 DEC-0903 DEC-0901 ], Decision::Log.new.rows.map(&:id)
  end

  test "keeps a superseded decision, naming what replaced it" do
    lenha, misto = Decision::Log.new.rows.values_at(2, 0)

    assert_equal [ "substituida", "DEC-0902", [] ], lenha.to_h.values_at(:status, :superseded_by, :supersedes)
    assert_equal [ "ativa", nil, %w[ DEC-0901 ] ], misto.to_h.values_at(:status, :superseded_by, :supersedes)
    assert_equal %w[ caio-demo voce ], misto.decided_by.sort
    assert_equal [ "Caio-demo", "Você (demo)" ], misto.decided_by_names.sort
  end

  test "says why a superseded decision stopped being in force" do
    lenha, misto = Decision::Log.new.rows.values_at(2, 0)

    assert_equal "o forno misto mantém a lenha e corta o gasto com gás", lenha.supersede_reason
    assert_nil misto.supersede_reason
  end

  test "reads only the decisions it is given" do
    acting_as(:owner) { Decision.make(title: "Forno instalado num sábado", decided_by: "eu", project: "PROJ-91") }

    assert_equal %w[ DEC-0001 ], Decision::Log.new(Decision.where(project: projects(:reforma))).rows.map(&:id)
  end

  test "names a decision's project and goal" do
    acting_as(:owner) { Decision.make(title: "Forno instalado num sábado", decided_by: "eu", project: "PROJ-91") }

    assert_equal [ "PROJ-91", "Reforma da loja", "GOAL-91" ], Decision::Log.new.rows.first.to_h.values_at(:project, :project_title, :goal)
  end
end
