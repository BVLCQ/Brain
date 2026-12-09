require "test_helper"
require "json"
require "open3"

class Brain2OracleTest < ActiveSupport::TestCase
  ORACLE_DIR = Rails.root.join("test/import/oracle")
  COMMIT_FILE = ORACLE_DIR.join("BRAIN2_COMMIT")

  test "pins Brain 2 at a full 40-char commit SHA and ships oracle scripts" do
    sha = COMMIT_FILE.read.strip
    assert_match(/\A[0-9a-f]{40}\z/, sha)
    assert ORACLE_DIR.join("dump_state.py").exist?
    assert ORACLE_DIR.join("generate.py").exist?
    assert ORACLE_DIR.join("verify.py").exist?
  end

  test "emits all 67 Brain 2 event types deterministically when Brain 2 checkout is available" do
    brain2_dir = ENV["BRAIN2_DIR"] || File.expand_path("~/Github/oss/brain2")
    skip "Brain 2 checkout not present in this environment (verified in import.yml CI)" unless File.file?(File.join(brain2_dir, "brainlib/core.py"))
    head, = Open3.capture2("git", "-C", brain2_dir, "rev-parse", "HEAD")
    skip "Brain 2 checkout is not at the pinned commit (import.yml checks out the pin)" unless head.strip == COMMIT_FILE.read.strip

    out, err, status = Open3.capture3(
      "python3", "-I", "-B", ORACLE_DIR.join("verify.py").to_s,
      "--brain2", brain2_dir,
      "--seeds", "2",
      "--events", "110"
    )
    assert status.success?, "Oracle verification failed: #{err}\n#{out}"

    manifest = JSON.parse(out)
    assert_equal 67, manifest["expected_event_types"]
    assert_equal 2, manifest["seeds"].size
    manifest["seeds"].each do |entry|
      assert_equal 67, entry["distinct_event_types"]
      assert_operator entry["total_events"], :>=, 110
    end
  end
end
