require "test_helper"

# extension.yml (spec/11 §4): read strictly, so a manifest cannot claim less than the extension does.
class Brain::Extensions::ManifestTest < ActiveSupport::TestCase
  BATCHES = Rails.root.join("test/fixtures/files/extensions/batches/extension.yml")
  MINIMAL = { "name" => "batches", "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }

  test "reads every field of the test extension's manifest" do
    manifest = Brain::Extensions::Manifest.load(BATCHES)

    assert_equal "batches", manifest.name
    assert_equal "1.0.0", manifest.version
    assert_equal ">=3.0 <4", manifest.requires_brain
    assert_equal "Fornadas", manifest.title
    assert_equal "operations", manifest.category
    assert_equal({}, manifest.requires)
    assert_equal({}, manifest.enhances)
    assert_equal %w[ batches.bake ], manifest.capabilities
    assert_equal({ "records" => { "batch" => %w[ code title ] }, "events" => %w[ batch_baked ] }, manifest.exports)
    assert_equal %w[ tasks ], manifest.reads
    assert_equal %w[ batch ], manifest.records
    assert_equal({ "batch_board" => { "via" => "local", "approval" => { "post" => "per_item_exact_payload" } } }, manifest.doors)
    assert_equal [ { "name" => "count_batches", "in" => "auto_sync" } ], manifest.routines
    assert_equal [], manifest.egress
    assert_equal [], manifest.outbound
  end

  test "defaults every optional field to empty" do
    manifest = parse(MINIMAL)

    assert_nil manifest.title
    assert_equal "other", manifest.category
    assert_equal({}, manifest.requires)
    assert_equal [], manifest.requires_capability
    assert_equal [], manifest.records
    assert_equal [], manifest.routines
    assert_equal [], manifest.egress
    assert_equal [], manifest.outbound
  end

  test "keeps dependencies and their version ranges" do
    manifest = parse(MINIMAL.merge("requires" => { "opportunities" => ">=1.0 <2" }, "enhances" => { "processes" => ">=1.0" },
      "requires_capability" => [ "memory.recall" ]))

    assert_equal({ "opportunities" => ">=1.0 <2" }, manifest.requires)
    assert_equal({ "processes" => ">=1.0" }, manifest.enhances)
    assert_equal %w[ memory.recall ], manifest.requires_capability
  end

  test "refuses a missing or malformed required field" do
    {
      "name" => [ nil, "", "Batches", "batch-es", "1batches", "batches\u2028", "b" ],
      "version" => [ nil, 1.0, "1.0", "v1.0.0", "1.0.0\u0085" ],
      "requires_brain" => [ nil, "", "três", ">=3.0 <<4" ]
    }.each do |field, values|
      values.each { |value| assert_refused(field) { parse(MINIMAL.merge(field => value)) } }
    end
  end

  test "refuses a key the manifest does not know" do
    assert_refused("permissions") { parse(MINIMAL.merge("permissions" => [ "all" ])) }
  end

  test "refuses malformed optional fields" do
    {
      "title" => [ 3 ],
      "category" => [ nil, "", "Fontes", "padaria", [ "sources" ], "sources\u2028" ],
      "requires" => [ [ "opportunities" ], { "opportunities" => "qualquer" }, { "Opportunities" => ">=1.0" } ],
      "enhances" => [ "processes" ],
      "requires_capability" => [ "memory.recall", [ "memory" ] ],
      "capabilities" => [ [ "Bake" ] ],
      "exports" => [ [ "batch" ] ],
      "records" => [ "batch", [ "Batch" ], %w[ batch batch ] ],
      "doors" => [ [ "batch_drive" ] ],
      "routines" => [ [ "count_batches" ], [ { "in" => "auto_sync" } ] ],
      "egress" => [ "api.example.com", [ "http://api.example.com" ], [ "https://api.example.com" ], [ "api.example.com/v1" ] ],
      "outbound" => [ "memory.server", [ "memory.vault" ], [ "door.google" ], [ "extension.Caderno" ], %w[ memory.server memory.server ], [ 3 ], [ nil ] ]
    }.each do |field, values|
      values.each { |value| assert_refused(field) { parse(MINIMAL.merge(field => value)) } }
    end
  end

  test "refuses a door approved any other way than item by item, on the exact payload (O-07, R7)" do
    [
      { "batch_board" => { "via" => "local" } },
      { "batch_board" => { "via" => "local", "approval" => {} } },
      { "batch_board" => { "via" => "local", "approval" => "per_item_exact_payload" } },
      { "batch_board" => { "via" => "local", "approval" => { "post" => "on_enable" } } },
      { "batch_board" => { "via" => "local", "approval" => { "post" => "per_item_exact_payload", "delete" => "batch" } } },
      { "batch_board" => { "via" => "local", "approval" => { "post" => nil } } },
      { "batch_board" => "per_item_exact_payload" },
      { "batch_board" => nil }
    ].each { |doors| assert_refused("doors") { parse(MINIMAL.merge("doors" => doors)) } }

    doors = { "batch_board" => { "via" => "local", "approval" => { "post" => "per_item_exact_payload", "delete" => "per_item_exact_payload" } } }
    assert_equal doors, parse(MINIMAL.merge("doors" => doors)).doors
  end

  test "lets only the door a ruling names keep a standing approval, as J-05 does for the Drive folders' sync" do
    doors = { "opportunity_drive" => { "via" => "agent", "approval" => { "sync" => "on_enable", "close" => "per_item_exact_payload" } } }
    assert_equal doors, parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => doors), true).doors

    assert_refused("doors") { parse(MINIMAL.merge("doors" => doors), true) }
    assert_refused("doors") do
      parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => { "opportunity_drive" => { "approval" => { "close" => "on_enable" } } }), true)
    end
  end

  test "grants no standing approval to a manifest that is not an official extension's, whatever its name (R7)" do
    doors = { "opportunity_drive" => { "via" => "agent", "approval" => { "sync" => "on_enable" } } }

    assert_refused("doors") { parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => doors)) }
    assert_refused("doors") { parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => doors), false) }
  end

  test "fails closed on anything that is not true, even a keyword the positional argument swallows" do
    doors = { "opportunity_drive" => { "via" => "agent", "approval" => { "sync" => "on_enable" } } }
    document = MINIMAL.merge("name" => "opportunity_drive", "doors" => doors)

    assert_refused("doors") { Brain::Extensions::Manifest.parse(document, official: false) }
    assert_refused("doors") { Brain::Extensions::Manifest.parse(document, {}) }
    assert_refused("doors") { Brain::Extensions::Manifest.parse(document, "yes") }
    assert_equal doors, Brain::Extensions::Manifest.parse(document, true).doors
  end

  test "files the extension in one of the closed categories" do
    Brain::Extensions::Manifest::CATEGORIES.each { |category| assert_equal category, parse(MINIMAL.merge("category" => category)).category }
  end

  test "keeps the Outbound purposes the extension declares" do
    assert_equal %w[ memory.server extension.batches ], parse(MINIMAL.merge("outbound" => %w[ memory.server extension.batches ])).outbound
  end

  test "accepts https hosts as bare names" do
    assert_equal %w[ api.example.com ], parse(MINIMAL.merge("egress" => [ "api.example.com" ])).egress
  end

  test "refuses a manifest that is not a mapping, or that YAML cannot read safely" do
    [ "- batches\n", "name: [unclosed\n", "base: &base\n  name: batches\nother: *base\n", "name: !ruby/object:Object {}\n" ].each do |text|
      assert_raises(Brain::Error::Validation, text) { Brain::Extensions::Manifest.parse_yaml(text) }
    end
  end

  private
    def parse(hash, official = false)
      Brain::Extensions::Manifest.parse(hash, official)
    end

    def assert_refused(field, &)
      error = assert_raises(Brain::Error::Validation, "#{field} should be refused", &)
      assert_equal field, error.details[:field]
    end
end
