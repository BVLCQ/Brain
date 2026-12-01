require "test_helper"
require "open3"

class DocsPinsTest < ActiveSupport::TestCase
  test "passes script/check_agents_docs" do
    stdout, stderr, status = Open3.capture3(Rails.root.join("script/check_agents_docs").to_s)

    assert status.success?, "check_agents_docs failed:\n#{stdout}\n#{stderr}"
    assert_includes stdout, "Agent docs check passed"
  end
end
