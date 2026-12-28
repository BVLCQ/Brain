require "test_helper"
require_relative "import_test_helper"
require_relative "../support/brain2_program"

# The real Brain 2, at the pin, run as an import runs it (P9-01d): on the temporary copy, isolated and guarded, it gives the numbers
# the oracle gives, so the copy lacks nothing they need and the guard refuses nothing they do.
class OwnGoalsOracleTest < ActiveSupport::TestCase
  include ImportTestHelper, Brain2Program

  test "gives each goal the numbers the oracle gives, from the copy" do
    checkout = brain2_checkout
    hand_python
    acting_as(:owner) { Extension.turn_on("brain2_import") }

    %w[ 1 2 3 ].each do |seed|
      folder = File.join(@instances, seed)
      oracle "generate.py", "--seed", seed, "--events", "110", "--out", folder, "--brain2", checkout
      FileUtils.cp_r File.join(checkout, "brainlib"), folder
      theirs = JSON.parse(oracle("dump_state.py", folder, "--brain2", checkout, "--now", ORACLE_NOW)).dig("planning", "goals")

      told = nil
      Brain2::Import::Comparison.new(Brain2::Import::Copy.make, folder:, fingerprint: look(folder)["fingerprint"], day: ORACLE_NOW.first(10)).call { told = it }
      assert_equal theirs.map { [ it["id"], it.dig("progress", "pct"), it["health"] ] }.sort_by(&:first),
        told.fetch("goals") { flunk told.inspect }.map { it.values_at("code", "progress", "health") }.sort_by(&:first), "seed #{seed}"
      assert_not_empty theirs
    end
  end
end
