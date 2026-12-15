require "test_helper"

# The resolver (P1-06, N-07, spec/11 §5), table by table over the fake graph in test/fixtures/files/extension_graph.yml:
# `opportunity_drive` requires `opportunities` and `google`, `opportunities` enhances `processes`, and `reports`
# requires the `memory.recall` capability that `hindsight` and `recall_lite` both provide.
class Brain::Extensions::ResolverTest < ActiveSupport::TestCase
  GRAPH = YAML.load_file(Rails.root.join("test/fixtures/files/extension_graph.yml")).freeze

  test "accepts the fake graph" do
    assert_nothing_raised { resolver.check }
  end

  test "orders every extension after what it depends on, ties by name" do
    assert_equal %w[ google hindsight processes opportunities opportunity_drive recall_lite reports ], resolver.order
    assert_equal %w[ google opportunities opportunity_drive ], resolver.order(%w[ opportunity_drive opportunities google ])
  end

  test "runs routines in dependency order, only for the extensions that are on" do
    assert_equal [ %w[ google read_calendar ], %w[ opportunities score ], %w[ opportunity_drive sync_resumo ] ],
      resolver.routines(on: %w[ opportunity_drive google opportunities reports hindsight ]).map { [ it[0], it[1]["name"] ] }
    assert_equal [ %w[ processes hours ], %w[ opportunities score ] ],
      resolver.routines(on: %w[ opportunities processes ]).map { [ it[0], it[1]["name"] ] }
    assert_empty resolver.routines(on: [])
  end

  # [ extension to turn on, what is on, what turns on, in order ]
  CHAINS = [
    [ "opportunity_drive", [], %w[ google opportunities opportunity_drive ] ],
    [ "opportunity_drive", %w[ google ], %w[ opportunities opportunity_drive ] ],
    [ "opportunity_drive", %w[ google opportunities ], %w[ opportunity_drive ] ],
    [ "opportunity_drive", %w[ google opportunities opportunity_drive ], [] ],
    [ "opportunities", [], %w[ opportunities ] ],
    [ "opportunities", %w[ processes ], %w[ opportunities ] ],
    [ "reports", %w[ hindsight ], %w[ reports ] ],
    [ "reports", %w[ recall_lite ], %w[ reports ] ],
    [ "google", [], %w[ google ] ]
  ].freeze

  test "turns on the chain an extension needs, dependencies first, and never what it only enhances" do
    CHAINS.each do |name, on, chain|
      assert_equal chain, resolver.chain(name, on:), "#{name} with #{on.inspect} on"
    end
  end

  test "turns on the one installed provider of a required capability" do
    assert_equal %w[ hindsight reports ], resolver(GRAPH.except("recall_lite")).chain("reports", on: [])
  end

  test "refuses to pick between providers of a capability for the owner" do
    error = assert_refused(:capability_choice) { resolver.chain("reports", on: []) }
    assert_match "hindsight", error.message
    assert_match "recall_lite", error.message
  end

  # [ extension to turn off, what is on, what turns off, in order ]
  SHUTDOWNS = [
    [ "opportunities", %w[ google opportunities opportunity_drive ], %w[ opportunity_drive opportunities ] ],
    [ "google", %w[ google opportunities opportunity_drive ], %w[ opportunity_drive google ] ],
    [ "opportunity_drive", %w[ google opportunities opportunity_drive ], %w[ opportunity_drive ] ],
    [ "processes", %w[ processes opportunities ], %w[ processes ] ],
    [ "hindsight", %w[ hindsight reports ], %w[ reports hindsight ] ],
    [ "hindsight", %w[ hindsight recall_lite reports ], %w[ hindsight ] ],
    [ "opportunities", %w[ google ], [] ]
  ].freeze

  test "turns dependents off first, and leaves on what only enhanced it or has another provider" do
    SHUTDOWNS.each do |name, on, shutdown|
      assert_equal shutdown, resolver.shutdown(name, on:), "#{name} with #{on.inspect} on"
    end
  end

  # [ extension to remove, the installed graph, what blocks its removal ]
  DEPENDENTS = [
    [ "opportunities", GRAPH, %w[ opportunity_drive ] ],
    [ "google", GRAPH, %w[ opportunity_drive ] ],
    [ "opportunity_drive", GRAPH, [] ],
    [ "processes", GRAPH, [] ],
    [ "hindsight", GRAPH, [] ],
    [ "hindsight", GRAPH.except("recall_lite"), %w[ reports ] ],
    [ "opportunities", GRAPH.except("opportunity_drive"), [] ]
  ].freeze

  test "names the installed extensions that depend on one, which block its removal" do
    DEPENDENTS.each do |name, graph, dependents|
      assert_equal dependents, resolver(graph).dependents(name), "#{name} in #{graph.keys.inspect}"
    end
  end

  test "names whoever uses an extension's contract, including what only enhances it" do
    assert_equal %w[ opportunity_drive ], resolver.contract_users("opportunities")
    assert_equal %w[ opportunities ], resolver.contract_users("processes")
    assert_equal %w[ reports ], resolver.contract_users("hindsight")
    assert_empty resolver.contract_users("reports")
  end

  # [ what changes in the fake graph, the refusal, a word its message names ]
  REFUSALS = [
    [ { "opportunities" => { "version" => "1.0.0", "requires" => { "opportunity_drive" => ">=1.0" } } }, :dependency_cycle, "opportunity_drive" ],
    [ { "processes" => { "version" => "1.1.0", "enhances" => { "opportunities" => ">=1.0" } } }, :dependency_cycle, "processes" ],
    [ { "google" => { "version" => "1.2.0", "requires" => { "google" => ">=1.0" } } }, :dependency_cycle, "google" ],
    [ { "google" => nil }, :dependency_missing, "google" ],
    [ { "opportunities" => { "version" => "2.0.0" } }, :dependency_version, "2.0.0" ],
    [ { "google" => { "version" => "0.9.0" } }, :dependency_version, "0.9.0" ],
    [ { "processes" => { "version" => "2.1.0" } }, :dependency_version, "processes" ],
    [ { "reports" => { "version" => "1.0.0", "requires_brain" => ">=4.0" } }, :brain_version, ">=4.0" ],
    [ { "hindsight" => nil, "recall_lite" => nil }, :capability_missing, "memory.recall" ]
  ].freeze

  test "refuses cycles, missing dependencies and version ranges that cannot be met" do
    REFUSALS.each do |change, reason, word|
      graph = GRAPH.merge(change).compact
      error = assert_refused(reason) { resolver(graph).check }
      assert_match word, error.message, change.inspect
    end
  end

  test "refuses a chain that cannot be met, whatever the rest of the graph" do
    graph = GRAPH.merge("opportunities" => { "version" => "2.0.0" })

    assert_refused(:dependency_version) { resolver(graph).chain("opportunity_drive", on: []) }
    assert_equal %w[ google ], resolver(graph).chain("google", on: [])
    assert_refused(:dependency_missing) { resolver(GRAPH.except("google")).chain("opportunity_drive", on: []) }
  end

  test "judges requires_brain against the running Brain" do
    graph = { "google" => { "version" => "1.0.0", "requires_brain" => ">=3.1" } }

    assert_refused(:brain_version) { resolver(graph).check }
    assert_nothing_raised { resolver(graph, brain_version: "3.1.0").check }
  end

  test "resolves an empty graph" do
    empty = resolver({})

    assert_equal [], empty.order
    assert_nothing_raised { empty.check }
  end

  private
    def resolver(graph = GRAPH, **options)
      Brain::Extensions::Resolver.new(manifests(graph), **options)
    end

    def manifests(graph)
      graph.map { |name, fields| Brain::Extensions::Manifest.parse({ "name" => name, "requires_brain" => ">=3.0 <4" }.merge(fields)) }
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
