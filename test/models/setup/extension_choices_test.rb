require "test_helper"
require "support/package_fixtures"

# O que você quer usar, answered (P8-04c): what comes ticked, the chain worked out here whatever was sent, all of it or none,
# and one undo. `encomendas` requires `batches`; `caderno` and Hindsight are both memory providers.
class Setup::ExtensionChoicesTest < ActiveSupport::TestCase
  include DiskFixtures, PackageFixtures, TestExtension

  setup { Extension.delete_all }

  test "offers the official extensions, never the import, a package or a native one" do
    load_package
    Extension.create!(name: "intruder", version: "0.1.0", kind: Extension::Native::KIND, source: "local")

    assert_equal %w[ hindsight git_repos google granola jira slack batches encomendas caderno focus opportunities opportunity_drive processes reports tailscale ].sort, choices.cards.map(&:name).sort
    assert_equal %w[ hindsight google granola jira git_repos slack ], choices.cards.first(6).map(&:name), "by category, then by title"
  end

  test "ticks the memory and the agent's sources on his first visit alone, and never one he turned on or off before" do
    assert_equal %w[ google granola hindsight jira slack ], ticked, "Brain reads the repositories itself"
    Extension.create!(name: "google", version: "1.0.0")
    assert_equal %w[ granola hindsight jira slack ], ticked, "it was here, off, before the step"

    assert save
    assert_empty ticked, "he chose nothing, and that is his answer"
    undo_last
    assert_empty ticked, "nor after he took it back"
  end

  test "shows one that is on as on, not as a tick" do
    acting_as(:owner) { Extension.turn_on("hindsight") }

    card = card("hindsight")
    assert_equal [ true, false, false ], [ card.on, card.ticked, card.tickable? ]
    assert_equal 5, choices.ticked
  end

  test "turns on what he ticked with what it requires, in one act that one undo takes back" do
    assert_equal %w[ batches ], card("encomendas").requires
    saved = save("encomendas", "processes")

    assert_equal %w[ batches encomendas processes ], Extension.on.pluck(:name).sort
    assert_equal %w[ batches encomendas processes ], saved.turned_on.sort
    events = Event.last(4)
    assert_equal %w[ setup_extensions_chosen extension_enabled extension_enabled extension_enabled ], events.map(&:action)
    assert_equal %w[ batches encomendas processes ], events.first.particulars["extensions"].sort

    acting_as(:owner) { Event.undo_together(events) }
    assert_empty Extension.on
    assert_equal "setup_extensions_taken_back", Event.last.action
  end

  test "takes back from its own event only what stands of it" do
    acting_as(:owner) { Extension.turn_on("processes") }
    save("encomendas", "git_repos")
    acting_as(:owner) do
      Extension.find_by!(name: "git_repos").turn_off
      Extension.find_by!(name: "git_repos").turn_on
    end

    undo_last
    assert_equal %w[ git_repos processes ], Extension.on.pluck(:name).sort, "one was on before, and one is his later word"
  end

  test "leaves on, when its event is undone later, what something he turned on since requires" do
    save("batches", "processes")
    acting_as(:owner) { Extension.turn_on("encomendas") }

    undo_last
    assert_equal %w[ batches encomendas ], Extension.on.pluck(:name).sort
  end

  test "turns on none when the last one refuses" do
    [ %w[ hindsight caderno ], %w[ caderno hindsight ] ].each do |both|
      assert_no_difference([ -> { Event.count }, -> { Extension.count } ]) { assert_match(/pede uma confirmação própria/, refusal("processes", *both)) }
    end
    just_after(Extension, :turn_on) { just_before(Extension, :turn_on) { raise Brain::Error::Validation.new("não agora", field: "name") } }
    assert_no_difference([ -> { Event.count }, -> { Extension.count } ]) { assert_equal "não agora", refusal("encomendas", "processes") }
  end

  test "refuses what the page never offered" do
    load_package
    [ "pedidos_demo", "brain2_import", "nenhuma", "../google" ].each do |name|
      assert_no_difference([ -> { Event.count }, -> { Extension.count } ], name) { assert_match(/não está nesta lista/, refusal("google", name)) }
    end
  end

  test "leaves to its dialog a memory provider that would take another's place" do
    acting_as(:owner) { Extension.turn_on("caderno") }

    assert_equal [ true, false, false ], [ card("hindsight").asks, card("hindsight").ticked, card("hindsight").tickable? ]
    assert_match(/Hindsight pede uma confirmação própria/, refusal("hindsight"))
    assert_equal %w[ caderno ], Extension.on.pluck(:name)
  end

  test "leaves to its dialog a chain that brings what is not Brain's" do
    Extension.create!(name: "batches", version: "1.0.0", kind: Extension::Native::KIND, source: "local")

    assert card("encomendas").asks
    assert_match(/Encomendas pede uma confirmação própria/, refusal("encomendas"))
    assert_empty Extension.on
  end

  # Both pages were read before either was sent.
  test "does nothing the second time, a tab that had read it as off included" do
    save("git_repos")
    Extension.create!(name: "processes", version: "1.0.0")
    Extension.cache do
      assert_not card("processes").on
      Extension.connection.raw_connection.execute("UPDATE extensions SET enabled = 1 WHERE name = 'processes'")
      assert_no_difference(-> { Event.count }) { assert_empty save("processes").turned_on }
    end
    assert_no_difference(-> { Event.count }) { 2.times { save("processes") } }
  end

  test "keeps his ticks when it refuses, and opens no door" do
    refused = Setup::ExtensionChoices.new(%w[ batches brain2_import ])
    acting_as(:owner) { assert_not refused.save }
    assert_equal %w[ batches ], refused.cards.select(&:ticked).map(&:name)
    assert_equal 1, card("batches").closed_doors.size

    save("batches")
    assert_not DoorSetting.exists?(door: "batch_board", enabled: true)
  end

  test "is his to answer, never an unattended run's nor an agent's of its own" do
    %i[ agent unattended ].each do |who|
      assert_no_difference([ -> { Event.count }, -> { Extension.on.count } ], who) do
        acting_as(who) { assert_not Setup::ExtensionChoices.new(%w[ processes ]).save }
      end
    end
  end

  private
    # The bakery's package, beside the official ones.
    def load_package
      write_package
      Brain::Extensions::Declarative::Loader.new(Brain::Extensions.registry, @packages).load
    end

    def choices = Setup::ExtensionChoices.new

    def card(name) = choices.cards.find { it.name == name }

    def ticked = choices.cards.select(&:ticked).map(&:name).sort

    def save(*names)
      Setup::ExtensionChoices.new(names).tap { |choices| acting_as(:owner) { assert choices.save, choices.error } }
    end

    def refusal(*names)
      Setup::ExtensionChoices.new(names).then { |choices| acting_as(:owner) { choices.save } ? flunk("it saved") : choices.error }
    end

    def undo_last
      acting_as(:owner) { Event.where(action: "setup_extensions_chosen").last.undo }
    end
end
