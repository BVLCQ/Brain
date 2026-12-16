require "test_helper"

# What turning an extension off does, shown first (spec/11 §5.6; pick B of `ext-desligar`): what turns off with it,
# dependents first; what stays on with less; and its pending Revisão items, counted (O-06).
class Extension::DeactivationTest < ActiveSupport::TestCase
  GRAPH = YAML.load_file(Rails.root.join("test/fixtures/files/extension_graph.yml")).freeze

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

  test "turns the dependents off first, and keeps on with less what only enhanced what goes" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_on }
    acting_as(:owner) { extensions(:processes).turn_on }

    deactivation = Extension::Deactivation.new("opportunities")
    assert_equal %w[ opportunity_drive opportunities ], deactivation.turning_off
    assert_equal %w[ opportunity_drive ], deactivation.dependents
    assert_not deactivation.immediate?

    lesser = Extension::Deactivation.new("processes").with_less.sole
    assert_equal [ "opportunities", [ "processes" ] ], [ lesser.name, lesser.without ]
  end

  test "turns a lone extension with nothing waiting off at once, and an extension that is off not at all" do
    acting_as(:owner) { extensions(:processes).turn_on }

    assert Extension::Deactivation.new("processes").immediate?
    assert_empty Extension::Deactivation.new("google").turning_off
    assert_not Extension::Deactivation.new("google").immediate?
  end
end

# Its pending Revisão items (O-06), with the test-only extension's kind.
class Extension::DeactivationWaitingTest < ActiveSupport::TestCase
  include TestExtension

  test "counts the items that wait for it, which leave the queue when it is off and come back with it" do
    turn_on_test_extension
    deactivation = Extension::Deactivation.new("batches")

    assert_equal [ "BATCH-0003" ], deactivation.waiting.map(&:code)
    assert_not deactivation.immediate?, "items waiting open the dialog"

    turn_off_test_extension
    assert_empty ReviewQueue.new.items_of(%w[ batches ])
    assert_not_includes ReviewQueue.new.items.map(&:code), "BATCH-0003"

    turn_on_test_extension
    assert_includes ReviewQueue.new.items.map(&:code), "BATCH-0003"
  end

  test "names the doors whose consent waits for it" do
    acting_as(:owner) { Extension.turn_on("batches", consent: [ "batch_board" ]) }

    assert_equal %w[ batch_board ], Extension::Deactivation.new("batches").kept_doors.map(&:door)
  end
end
