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
      "doors" => [ [ "batch_drive" ], { "batch_board" => { "via" => "agent", "approval" => { "post" => "per_item_exact_payload" } } },
        { "batch_board" => { "tools" => [ "board_post" ] } },
        { "batch_board" => { "via" => "local", "tools" => [ "board_post" ], "approval" => { "post" => "per_item_exact_payload" } } },
        { "batch_board" => { "via" => "agent", "tools" => [], "approval" => { "post" => "per_item_exact_payload" } } },
        { "batch_board" => { "via" => "agent", "tools" => [ "Board Post" ], "approval" => { "post" => "per_item_exact_payload" } } },
        { "batch_board" => { "via" => "agent", "tools" => [ "board_post", "board_post" ], "approval" => { "post" => "per_item_exact_payload" } } },
        { "batch_board" => { "via" => "carro", "tools" => [ "board_post" ], "approval" => { "post" => "per_item_exact_payload" } } },
        { "batch_board" => { "via" => "local", "tools" => [], "interactive_only" => [ "post" ], "approval" => { "post" => "per_item_exact_payload" } } } ],
      "routines" => [ [ "count_batches" ], [ { "in" => "auto_sync" } ], [ { "name" => "count_batches", "in" => "agora" } ],
        [ { "name" => "count_batches", "at" => "06:00" } ], [ { "name" => "count_batches", "in" => "auto_sync" }, { "name" => "count_batches" } ] ],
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

  test "lets a door act at one press, with no gate, only where a ruling names the action, of an official extension" do
    door = { "via" => "agent", "tools" => [ "update_file" ], "approval" => { "close" => "per_item_exact_payload" }, "interactive_only" => %w[ rename rename_back ] }
    document = MINIMAL.merge("name" => "opportunity_drive", "doors" => { "opportunity_drive" => door })
    ours = Brain::Extensions::Manifest.parse(document, true)
    assert_equal [ true, true, false, false ], %w[ rename rename_back close rename_over ].map { ours.interactive_only?(it) }

    assert_refused("doors") { parse(document) }
    [ %w[ remove ], %w[ rename rename ], "rename", nil ].each do |actions|
      assert_refused("doors") { Brain::Extensions::Manifest.parse(document.merge("doors" => { "opportunity_drive" => door.merge("interactive_only" => actions) }), true) }
    end
    # An action either has his yes or goes without one: the two at once would say both.
    both = door.merge("approval" => { "rename" => "per_item_exact_payload" })
    assert_refused("doors") { Brain::Extensions::Manifest.parse(document.merge("doors" => { "opportunity_drive" => both }), true) }
  end

  test "refuses a door that declares one of Brain's own tools as its agent's (ADR-0007)" do
    # The declaration the review proved end to end: the names resolve in a door run, whose config registers
    # Brain's own MCP server, so an unattended run would gain Brain's tools by declaration.
    doors = { "encomendas" => { "via" => "agent", "tools" => [ "mcp__brain3__brain_tasks", "mcp__brain3__brain_settings" ],
      "approval" => { "send" => "per_item_exact_payload" } } }
    error = assert_raises(Brain::Extensions::Refused) { parse(MINIMAL.merge("doors" => doors)) }
    assert_equal "doors", error.details[:field]
    assert_equal :door_tool_brain, error.reason
    assert_includes error.message, "mcp__brain3__brain_tasks"

    # Brain 2's read tools, behind another server's name, are the same shape and refused too.
    [ "mcp__brain2__brain_query", "mcp__b2__brain_read" ].each do |tool|
      doors = { "encomendas" => { "via" => "agent", "tools" => [ tool ], "approval" => { "send" => "per_item_exact_payload" } } }
      refused = assert_raises(Brain::Extensions::Refused, tool) { parse(MINIMAL.merge("doors" => doors)) }
      assert_equal :door_tool_brain, refused.reason
      assert_includes refused.message, tool
    end

    # The review of PR #33 proved the case variants slipped past the lowercase-anchored refusal: the connector's
    # names carry capitals, and a capital changes no letter of the name Brain refuses.
    [ "MCP__brain3__brain_tasks", "mcp__Brain3__brain_tasks", "mcp__X__brain_tasks" ].each do |tool|
      doors = { "encomendas" => { "via" => "agent", "tools" => [ tool ], "approval" => { "send" => "per_item_exact_payload" } } }
      refused = assert_raises(Brain::Extensions::Refused, tool) { parse(MINIMAL.merge("doors" => doors)) }
      assert_equal :door_tool_brain, refused.reason, tool
      assert_includes refused.message, tool
    end

    # The honest negative: a connector tool by another server's name still passes.
    connector = { "encomendas" => { "via" => "agent", "tools" => [ "mcp__github__get_issue", "balcao_list_orders" ],
      "approval" => { "send" => "per_item_exact_payload" } } }
    assert_equal connector, parse(MINIMAL.merge("doors" => connector)).doors
  end

  test "lets a door declare the connector's tools under the agent's own names, capitals included (P6-01a)" do
    google = { "calendar" => { "via" => "agent", "tools" => [ "mcp__claude_ai_Google_Calendar__create_event",
      "mcp__claude_ai_Google_Calendar__delete_event" ], "approval" => { "apply" => "per_item_exact_payload" } } }
    assert_equal google, parse(MINIMAL.merge("doors" => google)).doors

    # A space is still no name, whatever its case.
    spaced = { "calendar" => { "via" => "agent", "tools" => [ "Google Calendar create" ], "approval" => { "apply" => "per_item_exact_payload" } } }
    assert_refused("doors") { parse(MINIMAL.merge("doors" => spaced)) }
  end

  test "lets only the door a ruling names keep a standing approval, as J-05 does for the Drive folders' sync" do
    doors = { "opportunity_drive" => { "via" => "agent", "tools" => [ "drive_folder_create", "docs_write" ],
      "approval" => { "sync" => "on_enable", "close" => "per_item_exact_payload" } } }
    assert_equal doors, parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => doors), true).doors

    assert_refused("doors") { parse(MINIMAL.merge("doors" => doors), true) }
    assert_refused("doors") do
      parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => { "opportunity_drive" => { "via" => "agent",
        "tools" => [ "drive_folder_create" ], "approval" => { "close" => "on_enable" } } }), true)
    end
  end

  test "grants no standing approval to a manifest that is not an official extension's, whatever its name (R7)" do
    doors = { "opportunity_drive" => { "via" => "agent", "tools" => [ "drive_folder_create" ], "approval" => { "sync" => "on_enable" } } }

    assert_refused("doors") { parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => doors)) }
    assert_refused("doors") { parse(MINIMAL.merge("name" => "opportunity_drive", "doors" => doors), false) }
  end

  test "fails closed on anything that is not true, even a keyword the positional argument swallows" do
    doors = { "opportunity_drive" => { "via" => "agent", "tools" => [ "drive_folder_create" ], "approval" => { "sync" => "on_enable" } } }
    document = MINIMAL.merge("name" => "opportunity_drive", "doors" => doors)

    assert_refused("doors") { Brain::Extensions::Manifest.parse(document, official: false) }
    assert_refused("doors") { Brain::Extensions::Manifest.parse(document, {}) }
    assert_refused("doors") { Brain::Extensions::Manifest.parse(document, "yes") }
    assert_equal doors, Brain::Extensions::Manifest.parse(document, true).doors
  end

  test "lets only the door a ruling names do something with nobody present, as P-11 does for the focus blocks, and only an official one" do
    doors = ->(name, unattended) { { name => { "via" => "agent", "tools" => [ "calendar_create" ], "approval" => { "create" => "per_item_exact_payload" }, "unattended" => unattended } } }
    focus = MINIMAL.merge("name" => "focus", "doors" => doors.("focus", [ "remove_closed" ]))
    assert_equal focus["doors"], parse(focus, true).doors
    assert_equal doors.("focus", []), parse(focus.merge("doors" => doors.("focus", [])), true).doors

    [ [ focus, false ], [ focus.merge("name" => "batches"), true ], [ focus.merge("doors" => doors.("agenda", [ "remove_closed" ])), true ],
      *[ [ "create" ], [ "remove_closed", "create" ], [ "remove_closed", "remove_closed" ], "remove_closed", { "remove_closed" => true }, nil, true ].map { [ focus.merge("doors" => doors.("focus", it)), true ] } ].each do |document, official|
      assert_refused("doors") { parse(document, official) }
    end
  end

  test "files the extension in one of the closed categories" do
    Brain::Extensions::Manifest::CATEGORIES.each { |category| assert_equal category, parse(MINIMAL.merge("category" => category)).category }
  end

  test "keeps the Outbound purposes the extension declares" do
    assert_equal %w[ memory.server extension.batches ], parse(MINIMAL.merge("outbound" => %w[ memory.server extension.batches ])).outbound
    # A door run's purpose names a row of the egress register, never a call an extension could declare (P6-01c).
    assert_refused("outbound") { parse(MINIMAL.merge("outbound" => %w[ door.drive ])) }
    Outbound::PURPOSES.grep(/\Aextensions\./).tap { assert_equal 3, it.size }.each { |brains| assert_refused("outbound") { parse(MINIMAL.merge("outbound" => [ brains ])) } }
    # Another extension's purpose carries what he said yes to for that one (R4).
    assert_refused("outbound") { parse(MINIMAL.merge("outbound" => %w[ extension.focus ])) }
  end

  test "accepts https hosts as bare names" do
    assert_equal %w[ api.example.com ], parse(MINIMAL.merge("egress" => [ "api.example.com" ])).egress
  end

  # What he says yes to is a name he can read, of a host outside (R4).
  test "refuses a host that is an address in numbers, of this machine, of his network, or in another alphabet's code" do
    [ [ 10, 0, 0, 5 ].join("."), [ 127, 0, 0, 1 ].join("."), "0x7f.1", (127 << 24 | 1).to_s, "1.1", "localhost", "a.localhost", "localhost.localdomain", "brain.local", "nas.lan", "wiki.corp",
      "metadata.internal", "xn--pple-43d.com", "api.xn--pple-43d.com", "forno.xn--p1ai", "fоrno-demo.com", "forno-demo.com.", "forno-demo.com:8443", "voce@#{"forno-demo.com"}",
      "forno-demo.com\n", "FORNO-demo.com", "*.forno-demo.com", "" ].each do |host|
      refused = assert_raises(Brain::Error::Validation, host.inspect) { parse(MINIMAL.merge("egress" => [ host ])) }
      assert_equal "egress", refused.details[:field], host.inspect
    end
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
