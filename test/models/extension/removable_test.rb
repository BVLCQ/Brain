require "test_helper"

# Removing an extension (P1-06, N-07, spec/11 §5.6): refused while installed extensions depend on it, unless they go
# too ("remover os dois"), dependents first.
class Extension::RemovableTest < ActiveSupport::TestCase
  include TaskTestHelper

  GRAPH = YAML.load_file(Rails.root.join("test/fixtures/files/extension_graph.yml")).freeze
  BATCHES = Rails.root.join("test/fixtures/files/extensions")

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    GRAPH.each do |name, fields|
      @registry.add(Brain::Extensions::Manifest.parse({ "name" => name, "requires_brain" => ">=3.0 <4" }.merge(fields)))
    end
  end

  teardown do
    Brain::Extensions.registry = @official
  end

  test "refuses to remove opportunities while opportunity_drive is installed" do
    error = assert_refused(:removal_blocked) { acting_as(:owner) { extensions(:opportunities).remove } }

    assert_match "opportunity_drive", error.message
    assert Extension.exists?(name: "opportunities")
    assert_empty removals
  end

  test "removes a dependency with its dependents, dependents first" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_on }

    removed = acting_as(:owner) { extensions(:opportunities).remove(with_dependents: true) }

    assert_equal %w[ opportunity_drive opportunities ], removed
    assert_equal [ [ "opportunity_drive", "opportunities" ], [ "opportunities", nil ] ],
      removals.map { [ it.particulars["extension"], it.particulars["dependency"] ] }
    assert_not Extension.exists?(name: %w[ opportunities opportunity_drive ])
    assert Extension.find_by!(name: "google").enabled
  end

  test "removes an extension nothing depends on, and what only enhanced it stays" do
    assert_equal %w[ processes ], acting_as(:owner) { extensions(:processes).remove }
    assert Extension.exists?(name: "opportunities")
    assert_equal %w[ opportunity_drive ], acting_as(:owner) { extensions(:opportunity_drive).remove }
  end

  test "removes one provider of a capability while another is installed" do
    assert_equal %w[ hindsight ], acting_as(:owner) { extensions(:hindsight).remove }

    assert_refused(:removal_blocked) { acting_as(:owner) { extensions(:recall_lite).remove } }
  end

  test "a removed extension hears nothing, whether it was on or off" do
    Brain::Extensions::Loader.new(@registry).load(BATCHES)
    require BATCHES.join("batches/app/models/batches/closed_task_watcher.rb")

    [ true, false ].each do |enabled|
      batches = Extension.create!(name: "batches", version: "1.0.0", enabled:)
      Batches::ClosedTaskWatcher.heard.clear

      assert_equal %w[ batches ], acting_as(:owner) { batches.remove }
      acting_as(:owner) { tasks(:forno).close(how: "forno conferido") }
      acting_as(:owner) { tasks(:forno).reopen(reason: "o forno esfriou") }

      assert_empty Batches::ClosedTaskWatcher.heard, "removed while #{enabled ? "on" : "off"}"
    end
  end

  # A delete is the owner's (D-04, ADR-0003 class 3): in person or relayed, never an agent alone or nobody.
  test "removes only with the owner's voice" do
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { extensions(:processes).remove(**provenance_of(:unattended)) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { extensions(:processes).remove(**provenance_of(:agent)) } }
    assert Extension.exists?(name: "processes")

    assert_equal %w[ processes ], acting_as(:relay) { extensions(:processes).remove }
  end

  private
    def removals
      Event.where(action: "extension_removed").order(:id)
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
