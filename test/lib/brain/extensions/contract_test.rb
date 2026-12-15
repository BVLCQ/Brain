require "test_helper"

# Contract snapshots of every `exports` block (P1-06, spec/11 §11): a change to one names the extensions that depend
# on it, so their suites run too.
class Brain::Extensions::ContractTest < ActiveSupport::TestCase
  GRAPH = YAML.load_file(Rails.root.join("test/fixtures/files/extension_graph.yml")).freeze

  setup do
    @dir = Pathname(Dir.mktmpdir)
  end

  teardown do
    FileUtils.rm_rf @dir
  end

  test "writes one snapshot per extension, with its exports in a stable order" do
    contract(GRAPH).write

    assert_equal GRAPH.keys.sort, @dir.glob("*.yml").map { it.basename(".yml").to_s }.sort
    snapshot = YAML.safe_load(@dir.join("opportunities.yml").read)
    assert_equal({ "events" => %w[ opportunity_renamed opportunity_status_changed ], "records" => { "opportunity" => %w[ code title stage ] } },
      snapshot)
    assert_equal %w[ events records ], snapshot.keys
    assert_equal({}, YAML.safe_load(@dir.join("google.yml").read))
  end

  test "finds no change when the exports match their snapshots" do
    contract(GRAPH).write

    assert_empty contract(GRAPH).changes
    assert_empty contract(reordered(GRAPH)).changes, "key order is not a change"
  end

  test "names the dependents of opportunities when its exports change" do
    contract(GRAPH).write
    graph = GRAPH.merge("opportunities" => GRAPH["opportunities"].merge("exports" => { "events" => %w[ opportunity_renamed ] }))

    assert_equal({ "opportunities" => %w[ opportunity_drive ] }, contract(graph).changes)
  end

  test "names an extension that has no snapshot yet" do
    contract(GRAPH.except("processes")).write

    assert_equal({ "processes" => %w[ opportunities ] }, contract(GRAPH).changes)
  end

  test "names nothing for an empty graph" do
    assert_empty contract({}).changes
  end

  private
    def contract(graph)
      manifests = graph.map { |name, fields| Brain::Extensions::Manifest.parse({ "name" => name, "requires_brain" => ">=3.0 <4" }.merge(fields)) }
      Brain::Extensions::Contract.new(manifests, @dir)
    end

    def reordered(graph)
      graph.transform_values { |fields| fields.merge("exports" => fields.fetch("exports", {}).to_a.reverse.to_h) }
    end
end
