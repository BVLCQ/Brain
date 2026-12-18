require "test_helper"

class HarnessTest < ActiveSupport::TestCase
  test "starts on the agent's default account with no skill installed" do
    harness = harnesses(:claude_code)

    assert_equal "", harness.config_dir
    assert_not harness.skill_installed
    assert_equal "", Harness.new.config_dir
    assert_not Harness.new.skill_installed
  end

  test "refuses a missing config folder or skill flag in the database" do
    harness = harnesses(:claude_code)

    assert_raises(ActiveRecord::NotNullViolation) { harness.update_column(:config_dir, nil) }
    assert_raises(ActiveRecord::NotNullViolation) { harness.update_column(:skill_installed, nil) }
  end
end
