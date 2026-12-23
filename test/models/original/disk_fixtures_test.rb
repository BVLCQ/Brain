require "test_helper"

# The hooks of DiskFixtures themselves: a teardown that fails (a locked database) used to leave its fake full disk to the
# next test, which then failed for no reason of its own.
class Original::DiskFixturesTest < ActiveSupport::TestCase
  test "clears a test's hooks even when its teardown fails" do
    failing = Class.new { def after_teardown = raise(ActiveRecord::StatementTimeout, "database is locked") }
    other = Class.new(failing) { include DiskFixtures }.new
    other.just_before(IO, :copy_stream) { |*| raise Errno::ENOSPC }

    assert_raises(ActiveRecord::StatementTimeout) { other.after_teardown }

    assert_empty DiskFixtures::Seam::HOOKS
  end
end
