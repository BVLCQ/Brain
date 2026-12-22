require "test_helper"

module Batches
  # A block, a Revisão kind and a health check that fail, for the Core's guard (P2-12).
  module Broken
    def self.call(*)
      raise "o forno quebrou"
    end
  end
end

# What the extensions that are on registered at the interface's points (Brain::Extensions.slots, P2-12): nothing while
# an extension is off, in the order they were turned on, and a failing block, kind or check never breaks the Core's
# page.
class Brain::Extensions::SlotsTest < ActiveSupport::TestCase
  include TestExtension, QueryCounting

  test "lists nothing of an extension that is off, and everything it registered while it is on" do
    assert_empty Brain::Extensions.slots(:wizard_step)

    turn_on_test_extension
    assert_equal [ %w[ batches batches ] ], Brain::Extensions.slots(:wizard_step).map { [ it.extension, it.key ] }

    turn_off_test_extension
    assert_empty Brain::Extensions.slots(:wizard_step)
  end

  test "asks nothing of the database for a point no loaded extension registers" do
    # `resource` has a registrant while the `opportunities` extension is loaded (P4-12); without one, the slots ask no
    # query at all.
    Brain::Extensions.registry.forget("opportunities")
    Brain::Extensions.registry.forget("batches")

    assert_equal 0, queries_in { Brain::Extensions.slots(:resource) }
  end

  test "lists the extensions in the order they were last turned on" do
    turn_on_test_extension
    rolls = register_rolls

    assert_equal %w[ batches rolls ], Brain::Extensions.slots(:jump_action).map(&:extension)

    Current.set(presence: "owner") { @test_extension.turn_off }
    Current.set(presence: "owner") { @test_extension.turn_on }
    assert_equal %w[ rolls batches ], Brain::Extensions.slots(:jump_action).map(&:extension)
    assert_equal %w[ rolls batches ], Extension.turned_on & %w[ rolls batches ]
    assert_equal [ [ "batches", true ], [ "rolls", true ], [ "batches", false ], [ "batches", true ] ],
      Extension.switches.select { it.first.in?(%w[ batches rolls ]) }
    assert rolls.enabled?
  end

  test "numbers the extensions' pages from the switches, and keeps a page's key while another goes off (O-09)" do
    turn_on_test_extension
    rolls = register_rolls(nav: true)

    assert_equal({ "batches" => "8", "rolls" => "9" }, numbers)

    Current.set(presence: "owner") { @test_extension.turn_off }
    assert_equal({ "rolls" => "9" }, numbers)

    Current.set(presence: "owner") { @test_extension.turn_on }
    assert_equal({ "rolls" => "9", "batches" => "8" }, numbers)
    assert_equal %w[ 1 2 3 4 6 7 ], Nav.entries.select { it.extension.nil? }.filter_map(&:number)
    assert rolls.enabled?
  end

  test "leaves out a block that fails, keeps Revisão without a kind that fails, and shows a failing check as an error" do
    turn_on_test_extension
    points = Brain::Extensions::Points.new(Brain::Extensions.registry, Brain::Extensions.registry.manifest("batches"))
    points.home_block :broken, label: "batches.home.label", template: "batches/home/oven", with: "Batches::Broken"
    points.review_item_kind :broken, label: "batches.review.label", filter: "quebradas", items: "Batches::Broken"
    points.health_check :broken, label: "batches.health.label", with: "Batches::Broken"

    assert_equal [ "oven" ], Cockpit.new.blocks.map(&:key)
    assert_equal [ "BATCH-0003" ], ReviewQueue.new.items.select { it.record.nil? }.map(&:code)
    assert_equal({ "batches.oven" => "ok", "batches.broken" => "erro" },
      Health::Checks.extensions.to_h { [ it.check, it.level ] })
  end

  private
    # A second test-only extension with one action and, if asked, a page in the nav, turned on after `batches`.
    def register_rolls(nav: false)
      manifest = Brain::Extensions::Manifest.parse("name" => "rolls", "version" => "1.0.0", "requires_brain" => ">=3.0 <4")
      registry = Brain::Extensions.registry
      Brain::Extensions::Points.new(registry, registry.add(manifest)).tap do |points|
        points.jump_action :roll, label: "batches.jump.today", path: "/paes"
        points.nav_item :rolls, label: "batches.nav.label", path: "/paes" if nav
      end

      Extension.create!(name: "rolls", version: "1.0.0").tap { |rolls| Current.set(presence: "owner") { rolls.turn_on } }
    end

    def numbers
      Nav.entries.select(&:extension).to_h { [ it.key, it.number ] }
    end
end
