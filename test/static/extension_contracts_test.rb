require "test_helper"

# Every official extension's `exports` matches its contract snapshot (spec/11 §11). A change to an extension's
# contract updates its snapshot in the same change, and names the extensions whose suites must run with it.
class ExtensionContractsTest < ActiveSupport::TestCase
  SNAPSHOTS = Rails.root.join(Brain::Extensions::Contract::SNAPSHOTS)

  test "keeps each official extension's exports equal to its snapshot" do
    changes = Brain::Extensions::Contract.new(Brain::Extensions.registry.manifests, SNAPSHOTS).changes

    assert_empty changes, changes.map { |name, dependents|
      "#{name}'s exports changed; check #{dependents.presence&.join(", ") || "nobody"} and run `bin/rails extensions:contracts`"
    }.join("\n")
  end
end
