require "test_helper"
require "rake"

# The Core's health after an update (spec/08 §5): the task also checks it is the version the update installed.
class UpdateHealthTaskTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("brain:update:health")
    Rake::Task["brain:update:health"].reenable
    @expected = ENV.delete("BRAIN_UPDATE_EXPECT_VERSION")
  end

  teardown { @expected ? ENV["BRAIN_UPDATE_EXPECT_VERSION"] = @expected : ENV.delete("BRAIN_UPDATE_EXPECT_VERSION") }

  test "refuses when the code that runs is not the version the update installed" do
    ENV["BRAIN_UPDATE_EXPECT_VERSION"] = "99.0.0"

    error = assert_raises(SystemExit) { capture_io { Rake::Task["brain:update:health"].invoke } }

    assert_equal 1, error.status
  end
end
