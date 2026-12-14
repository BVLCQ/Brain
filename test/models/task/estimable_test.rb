require "test_helper"

class Task::EstimableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "takes alta, normal or baixa as the priority, normal by default" do
    assert_equal "normal", Task.new.priority

    %w[ alta normal baixa ].each { |priority| assert Task.new(tasks(:forno).attributes.except("id", "code").merge("priority" => priority)).valid?, priority }
    [ "urgente", "Alta", nil ].each do |priority|
      assert_raises(ActiveRecord::RecordInvalid, priority.inspect) { acting_as(:owner) { tasks(:forno).edit(priority:) } }
    end
  end

  test "reads the effort as a duration" do
    task = tasks(:forno)
    acting_as(:owner) { task.edit(effort: "1d") }
    assert_equal 480, task.effort_minutes

    acting_as(:owner) { task.edit(effort: 45) }
    assert_equal 45, task.effort_minutes
  end

  test "refuses an effort that is not a duration" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:forno).edit(effort: "meia hora") } }

    assert_equal "duração inválida: 'meia hora' (ex.: 90m, 2h, 1h30, 1d)", error.message
    assert_equal "effort", error.details[:field]
    assert_raises(ActiveRecord::RecordInvalid) { acting_as(:owner) { tasks(:forno).edit(effort: 0) } }
  end

  test "clears the effort" do
    task = tasks(:forno)
    acting_as(:owner) { task.edit(effort: nil) }

    assert_nil task.effort_minutes
  end
end
