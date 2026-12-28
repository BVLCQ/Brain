require "test_helper"

# config/bundler-audit.yml lists an advisory only with its reason beside it and an open issue that removes it.
# The audit tool reads the list as plain identifiers, matched exactly, so an entry nobody argues for would hide a
# gem's known flaw from every run. One advisory may carry two identifiers (a CVE and a GHSA) and one issue.
class BundlerAuditIgnoreTest < ActiveSupport::TestCase
  PATH = Rails.root.join("config/bundler-audit.yml")
  ENTRY = /\A\s*-\s*(\S+)\s*\z/
  IDENTIFIER = /\A(?:CVE-\d{4}-\d+|GHSA-[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4})\z/

  test "names every ignored identifier in a comment that also names an issue" do
    lines = PATH.readlines
    ids = lines.filter_map { |line| line[ENTRY, 1] }
    blocks = lines.chunk_while { |a, b| a.match?(/\A\s*#/) && b.match?(/\A\s*#/) }
                 .select { |block| block.first.match?(/\A\s*#/) }

    assert_equal YAML.load_file(PATH.to_s)["ignore"], ids, "an entry is not on a line of its own, where this test reads it"
    ids.each do |id|
      block = blocks.find { |candidate| candidate.join.include?(id) }

      assert block, "#{id} is on the gem audit's ignore list with no reason beside it"
      assert_match(/issue #\d+/, block.join, "#{id} names no issue that removes it")
    end
  end

  test "holds identifiers only, never a placeholder" do
    list = YAML.load_file(PATH.to_s)["ignore"]

    assert_kind_of Array, list
    assert(list.all? { |id| id.match?(IDENTIFIER) }, list.inspect)
  end
end
