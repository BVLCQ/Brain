require "test_helper"

# Turning extensions on and off (P1-06, N-07, R14, spec/11 §5.6) over the fake graph installed by the extensions
# fixtures: on with the chain, off with the dependents first, data kept, and the missed events caught up on.
class Extension::SwitchableTest < ActiveSupport::TestCase
  include TaskTestHelper

  GRAPH = YAML.load_file(Rails.root.join("test/fixtures/files/extension_graph.yml")).freeze
  BATCHES = Rails.root.join("test/fixtures/files/extensions")

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    GRAPH.each do |name, fields|
      @registry.add(Brain::Extensions::Manifest.parse({ "name" => name, "requires_brain" => ">=3.0 <4" }.merge(fields)))
    end
    # The graph's one declarative extension, loaded.
    @registry.packages["recall_lite"] = Struct.new(:manifest).new(@registry.manifest("recall_lite"))
  end

  teardown do
    Brain::Extensions.registry = @official
  end

  test "turns opportunity_drive on with its chain, dependencies first, one event each" do
    turned_on = acting_as(:owner) { extensions(:opportunity_drive).turn_on }

    assert_equal %w[ google opportunities opportunity_drive ], turned_on
    assert_equal %w[ google opportunities opportunity_drive ], Extension.on.order(:name).pluck(:name)
    assert_equal [ [ "google", "opportunity_drive" ], [ "opportunities", "opportunity_drive" ], [ "opportunity_drive", nil ] ],
      switch_events("extension_enabled").map { [ it.particulars["extension"], it.particulars["required_by"] ] }
    assert_not extensions(:processes).reload.enabled, "an enhanced extension stays as it was"
  end

  test "turns on only what is still off, and nothing when the chain is on" do
    acting_as(:owner) { extensions(:google).turn_on }

    assert_equal %w[ opportunities opportunity_drive ], acting_as(:owner) { extensions(:opportunity_drive).turn_on }
    assert_no_difference -> { Event.count } do
      assert_equal [], acting_as(:owner) { extensions(:opportunity_drive).turn_on }
    end
  end

  test "turns nothing on when the chain cannot be met" do
    extensions(:google).destroy!

    assert_refused(:dependency_missing) { acting_as(:owner) { extensions(:opportunity_drive).turn_on } }
    assert_empty Extension.on
    assert_empty switch_events("extension_enabled")
  end

  test "refuses to turn on an extension whose manifest is not loaded" do
    extension = Extension.create!(name: "loaves", version: "1.0.0")

    assert_refused(:not_loaded) { acting_as(:owner) { extension.turn_on } }
    assert_not extension.reload.enabled
  end

  test "turns the dependents off first, and leaves the rest of the chain on" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_on }

    turned_off = acting_as(:owner) { extensions(:opportunities).turn_off }

    assert_equal %w[ opportunity_drive opportunities ], turned_off
    assert_equal %w[ google ], Extension.on.pluck(:name)
    assert_equal [ [ "opportunity_drive", "opportunities" ], [ "opportunities", nil ] ],
      switch_events("extension_disabled").map { [ it.particulars["extension"], it.particulars["dependency"] ] }
  end

  test "keeps every row, setting and event when turned off" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_on }
    saved_state = extensions(:opportunities).saved_state

    assert_no_difference -> { Extension.count } do
      acting_as(:owner) { extensions(:google).turn_off }
    end
    acting_as(:owner) { extensions(:opportunities).turn_off }
    assert_not extensions(:opportunities).reload.enabled
    assert_equal [ true, saved_state ], [ saved_state.present?, extensions(:opportunities).saved_state ]
    assert_equal 3, switch_events("extension_enabled").size
  end

  test "keeps a dependent off when its dependency comes back on" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_on }
    acting_as(:owner) { extensions(:opportunities).turn_off }

    assert_equal %w[ opportunities ], acting_as(:owner) { extensions(:opportunities).turn_on }
    assert_not extensions(:opportunity_drive).reload.enabled
  end

  test "turns off from every presence, and on only with someone present" do
    PRESENCE_CASES.each_key do |who|
      extensions(:google).update!(enabled: true)

      assert_equal %w[ google ], acting_as(who) { extensions(:google).reload.turn_off(**provenance_of(who)) }, who
    end

    %i[ owner agent relay system ].each do |who|
      extensions(:google).update!(enabled: false)

      assert_equal %w[ google ], acting_as(who) { extensions(:google).reload.turn_on(**provenance_of(who)) }, who
    end
    extensions(:google).update!(enabled: false)
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { extensions(:google).reload.turn_on(**provenance_of(:unattended)) } }
    assert_raises(Brain::Error::Validation, "an agent states its provenance") { acting_as(:agent) { extensions(:google).reload.turn_on } }
    assert_not extensions(:google).reload.enabled
  end

  test "turns the active memory provider off when another turns on, in one transaction, and keeps its dependents on" do
    acting_as(:owner) { extensions(:hindsight).turn_on }
    acting_as(:owner) { extensions(:reports).turn_on }

    assert_equal %w[ recall_lite ], acting_as(:owner) { extensions(:recall_lite).turn_on }
    assert_equal %w[ recall_lite reports ], Extension.on.order(:name).pluck(:name)
    assert_equal [ [ "extension_disabled", "hindsight", "recall_lite" ], [ "extension_enabled", "recall_lite", nil ] ],
      switch_events(%w[ extension_disabled extension_enabled ]).last(2).map { [ it.action, it.particulars["extension"], it.particulars["replaced_by"] ] }
    assert_equal 1, switch_events(%w[ extension_disabled ]).size, "reports stays on: recall_lite meets memory.recall"
  end

  test "swaps the memory provider from every presence that can turn one on, and from nobody's absence" do
    %i[ owner agent relay system ].each do |who|
      extensions(:hindsight).update!(enabled: true)
      extensions(:recall_lite).update!(enabled: false)

      assert_equal %w[ recall_lite ], acting_as(who) { extensions(:recall_lite).reload.turn_on(**provenance_of(who)) }, who
      assert_not extensions(:hindsight).reload.enabled, who
    end

    extensions(:hindsight).update!(enabled: true)
    extensions(:recall_lite).update!(enabled: false)
    assert_no_difference -> { Event.count } do
      assert_raises(Brain::Error::ForbiddenPresence) do
        acting_as(:unattended) { extensions(:recall_lite).reload.turn_on(**provenance_of(:unattended)) }
      end
    end
    assert extensions(:hindsight).reload.enabled, "the swap rolls back with the refused switch-on"
    assert_not extensions(:recall_lite).reload.enabled
  end

  test "turns nothing off when what turns on is not a memory provider" do
    acting_as(:owner) { extensions(:hindsight).turn_on }

    assert_equal %w[ reports ], acting_as(:owner) { extensions(:reports).turn_on }
    assert_equal %w[ hindsight reports ], Extension.on.order(:name).pluck(:name)
    assert_empty switch_events(%w[ extension_disabled ])
  end

  test "turns the dependents off with the last memory provider" do
    acting_as(:owner) { extensions(:hindsight).turn_on }
    acting_as(:owner) { extensions(:reports).turn_on }

    assert_equal %w[ reports hindsight ], acting_as(:owner) { extensions(:hindsight).turn_off }
    assert_empty Extension.on
    assert_equal [ [ "reports", "hindsight" ], [ "hindsight", nil ] ],
      switch_events(%w[ extension_disabled ]).map { [ it.particulars["extension"], it.particulars["dependency"] ] }
  end

  test "lists the routines of what is on, in dependency order" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_on }

    assert_equal [ %w[ google read_calendar ], %w[ opportunities score ], %w[ opportunity_drive sync_resumo ] ],
      Extension.routines.map { [ it[0], it[1]["name"] ] }
  end

  test "keeps its records while off, and catches up on the events it missed when back on" do
    Brain::Extensions::Loader.new(@registry).load(BATCHES)
    require BATCHES.join("batches/app/models/batches/closed_task_watcher.rb")
    batches = Extension.create!(name: "batches", version: "1.0.0", enabled: true)
    Batches::ClosedTaskWatcher.heard.clear

    acting_as(:owner) { batches.turn_off }
    acting_as(:owner) { tasks(:forno).close(how: "forno conferido") }
    assert_empty Batches::ClosedTaskWatcher.heard, "an extension that is off hears nothing"

    acting_as(:owner) { batches.turn_on }
    assert_equal [ "TASK-0901" ], Batches::ClosedTaskWatcher.heard

    acting_as(:owner) { tasks(:forno).reopen(reason: "o forno esfriou") }
    acting_as(:owner) { tasks(:forno).close(how: "forno conferido de novo") }
    assert_equal [ "TASK-0901", "TASK-0901" ], Batches::ClosedTaskWatcher.heard

    acting_as(:owner) { batches.turn_off }
    acting_as(:owner) { batches.turn_on }
    assert_equal 2, Batches::ClosedTaskWatcher.heard.size, "nothing is heard twice"
  end

  test "catches up on nothing the first time it is turned on" do
    Brain::Extensions::Loader.new(@registry).load(BATCHES)
    require BATCHES.join("batches/app/models/batches/closed_task_watcher.rb")
    batches = Extension.create!(name: "batches", version: "1.0.0")
    Batches::ClosedTaskWatcher.heard.clear

    acting_as(:owner) { tasks(:forno).close(how: "forno conferido") }
    acting_as(:owner) { batches.turn_on }

    assert_empty Batches::ClosedTaskWatcher.heard
  end

  private
    def switch_events(action)
      Event.where(action:, eventable_type: "Extension").order(:id)
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
