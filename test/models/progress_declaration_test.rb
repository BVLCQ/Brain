require "test_helper"

# Brain 2's `progress <node> <pct>` (progress.declared): the owner's reading, shown beside the computed progress and
# never in its place (K-01).
class ProgressDeclarationTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "shows the declared progress beside the computed one" do
    goal = goals(:sem_sustos)

    assert_equal [ 35, "a obra adiantou", Date.new(2026, 12, 13) ], goal.declared_progress.slice(:pct, :note, :declared_on).values
    assert_equal 31, goal.progress.pct
  end

  test "declares a progress, the latest standing beside the computed one, which it never changes" do
    project = projects(:reforma)
    acting_as(:owner) { project.declare_progress("40", note: " falta o forno ") }
    acting_as(:relay) { project.declare_progress(45) }

    assert_equal [ 45, nil ], project.declared_progress.slice(:pct, :note).values
    assert_equal 25, project.progress.pct
    assert_equal [ { "pct" => 40, "note" => "falta o forno", "declared_on" => "2026-12-14", "computed" => 25 }, { "pct" => 45, "declared_on" => "2026-12-14", "computed" => 25 } ],
      project.events.order(:id).map { it.particulars.except("declaration_id") }
    assert_equal %w[ project_progress_declared project_progress_declared ], project.events.pluck(:action)
    assert_empty PlanChange.all
  end

  test "refuses a percentage that is not a whole number from 0 to 100" do
    [ -1, 101, 50.5, "50%", "", nil, true ].each do |pct|
      error = assert_raises(Brain::Error::Validation, pct.inspect) { acting_as(:owner) { projects(:reforma).declare_progress(pct) } }
      assert_equal "project_progress_declared: pct deve ser inteiro 0–100", error.message
    end
    [ 0, 100, "0" ].each { |pct| acting_as(:owner) { projects(:reforma).declare_progress(pct) } }

    assert_equal [ 0, 100, 0 ], projects(:reforma).progress_declarations.order(:id).pluck(:pct)
  end

  test "retracts the latest declaration, the one before standing again" do
    goal = goals(:sem_sustos)
    acting_as(:owner) { goal.declare_progress(50) }
    acting_as(:owner) { goal.retract_progress }

    assert_equal 35, goal.declared_progress.pct
    assert_equal({ "pct" => 50, "declared_on" => "2026-12-14" }, goal.events.order(:id).last.particulars["before"])
  end

  test "refuses to retract what was not declared on the node" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { projects(:reforma).retract_progress } }
    assert_equal "project_progress_retracted: PROJ-91 não tem esse progresso declarado", error.message

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { projects(:reforma).retract_progress(progress_declarations(:sem_sustos_obra)) } }
    assert ProgressDeclaration.exists?(progress_declarations(:sem_sustos_obra).id)
  end
end
