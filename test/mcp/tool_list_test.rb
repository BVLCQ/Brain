require "test_helper"

# The tool list per scope (F-03, spec/03 §5, P4-03): the catalog's commands grouped by area, each group one tool taking
# `{action, params}`, shown to a token with only the actions it may call. Read-only by default: a read token sees reads,
# a write token the writes its voice is not refused, a relay token the owner's acts and doors too, and an Auto-sync run
# never the acts nobody can lift for it. The contract is a snapshot, like the catalog's.
class McpToolListTest < ActionDispatch::IntegrationTest
  include McpCalls, TestExtension

  setup do
    BrainMcp::Endpoint.reset!
  end

  test "matches the contract snapshot" do
    # The contract is the officials': the round's test extension is taken out of the registry for the comparison, as
    # the catalog's snapshot test does on the Core's commands alone.
    Brain::Extensions.registry = @official_registry
    expected = Rails.root.join(BrainMcp::Endpoint::SNAPSHOT).read

    assert_equal expected, "#{JSON.pretty_generate(BrainMcp::Endpoint.snapshot)}\n",
      "the MCP contract changed: run `bin/rails mcp:snapshot` and commit the snapshot with the change"
  ensure
    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap do |registry|
      loader = Brain::Extensions::Loader.new(registry)
      loader.load(Rails.root.join(Brain::Extensions::OFFICIAL))
      loader.load(Rails.root.join("test/fixtures/files/extensions"))
    end
  end

  test "groups every Core command in exactly one tool, under the area's name, with no read tool's name and no describe" do
    groups = BrainMcp::Group.all
    grouped = groups.flat_map { |group| group.actions.values.map(&:name) }
    core = Brain::Commands::Catalog.entries.select { it.owner == "core" }.map(&:name)

    assert_equal core.sort, grouped.sort
    assert_equal grouped.uniq, grouped
    assert_empty groups.map(&:name) & BrainMcp::Group::READ_TOOLS
    assert groups.none? { it.actions.key?(BrainMcp::Group::DESCRIBE) }
    assert_equal({ "actions" => "brain_tasks", "plan" => "brain_planning", "deliveries" => "brain_records" },
      BrainMcp::Group::TOOLS.slice("actions", "plan", "deliveries"))
    assert_equal Brain::Extensions::Points::CORE_COMMAND_AREAS.sort, BrainMcp::Group::TOOLS.keys.sort
  end

  test "keeps every name a group or Brain 2's read tools take out of an extension's reach" do
    taken = (BrainMcp::Group::TOOLS.values + BrainMcp::Group::READ_TOOLS).uniq.filter_map { it.delete_prefix("brain_") if it.start_with?("brain_") }

    assert_equal (taken - Brain::Extensions::Points::CORE_COMMAND_AREAS).sort, Brain::Extensions::Points::CORE_TOOL_AREAS.sort
  end

  test "refuses an area with no group, an action two commands take, and a group named like a read tool" do
    entry = Brain::Commands::Catalog.find("probes.list")
    stranger = entry.with(declaration: entry.declaration.with(name: "fornadas.list"))

    assert_raises(BrainMcp::Group::Unmapped) { BrainMcp::Group.send(:tool_for, stranger) }
    assert_raises(BrainMcp::Group::Collision) { BrainMcp::Group.new("brain_probes", [ entry, entry ]) }
    assert_raises(BrainMcp::Group::Collision) { BrainMcp::Group.new("brain_actions", [ entry ]) }
    assert_raises(BrainMcp::Group::Collision) do
      BrainMcp::Group.new("brain_probes", [ entry.with(declaration: entry.declaration.with(name: "probes.describe")) ])
    end
  end

  test "shows a read token the reads only, read-only by its hints" do
    tools = mcp_tools(token: mcp_token(:read))

    assert_equal %w[ brain_actions brain_commands brain_decisions brain_doors brain_forms brain_health brain_inbox brain_memory brain_overview brain_people brain_person brain_planning brain_probes brain_project
      brain_query brain_read brain_review brain_runs brain_search brain_settings brain_sources brain_timeline brain_wins ], tools.pluck("name")
    assert_equal({ "brain_commands" => %w[ describe list ], "brain_doors" => %w[ describe export_show ], "brain_forms" => %w[ describe preview ], "brain_health" => %w[ describe checks ],
      "brain_inbox" => %w[ describe extract_text list ],
      "brain_memory" => %w[ describe conversations_list cost dossier model_show models_list recall reflect ], "brain_people" => %w[ describe resolve ], "brain_planning" => %w[ describe tree ], "brain_probes" => %w[ describe list ],
      "brain_review" => %w[ describe queue ], "brain_runs" => %w[ describe show ],
      "brain_settings" => %w[ describe egress phones show ], "brain_sources" => %w[ describe list ] }, actions_of(tools).compact_blank)
    assert tools.all? { it.dig("annotations", "readOnlyHint") == true && it.dig("annotations", "destructiveHint") == false }
    assert tools.none? { it.dig("inputSchema", "properties").key?("quote") }
  end

  test "tells tools/list from tools/call by the request's method, so a list whose params name a tool still lists the token's" do
    token = mcp_token(:read)
    plain = mcp_tools(token:)

    mcp_rpc "tools/list", { name: "brain_tasks" }, token:, id: 4
    assert_response :success
    named = response.parsed_body.dig("result", "tools")

    assert_equal plain.pluck("name"), named.pluck("name")
    assert_equal actions_of(plain), actions_of(named)
    assert_not_includes named.pluck("name"), "brain_tasks", "a read token has no task action to see"
  end

  test "offers a relay token's quote with the command layer's length cap" do
    quote = mcp_tools(token: mcp_token(:relay)).find { it["name"] == "brain_tasks" }.dig("inputSchema", "properties", "quote")

    assert_equal Brain::Commands::Declaration::MAX_LENGTH, quote["maxLength"]
    assert_includes quote["description"], "grava", "the schema says a quote goes only with an action that writes"
  end

  test "shows a write token its writes beside the reads, and no quote" do
    tools = mcp_tools(token: mcp_token(:write))

    assert_equal %w[ brain_actions brain_commands brain_decisions brain_doors brain_events brain_forms brain_health brain_inbox brain_memory brain_overview brain_people brain_person
      brain_planning brain_portfolio brain_probes brain_project brain_query brain_read brain_records brain_review brain_runs brain_search brain_settings brain_sources
      brain_tasks brain_timeline brain_wins ], tools.pluck("name")
    assert_equal %w[ describe link unlink ], actions_of(tools)["brain_portfolio"], "the doc links are facts an agent writes (K-02, P3-11c)"
    assert_equal %w[ describe agent_run archive artifact_write capture discard extract_text list move note note_update seen seen_all snapshot_save ], actions_of(tools)["brain_inbox"],
      "an agent writes the pipeline's facts, Auto-sync included, and the note and the marks of P3-12b; Pedir ao agente agora, its drop and the edit of a note wait on the owner's words, so they are shown"
    assert_equal %w[ describe list report repos_fetch ], actions_of(tools)["brain_sources"],
      "an agent reports its reads and fetches the repositories; what is read stays the owner's"
    assert_equal %w[ describe close confirm_due drop merge move not_dup open park reopen unpark update ], actions_of(tools)["brain_tasks"],
      "an agent's merge waits on the decider's yes (G-08)"
    assert_equal %w[ describe accept propose reject answer applied ask drop reply resume retract_answer accept_batch queue ], actions_of(tools)["brain_review"],
      "an agent's owner acts wait on the owner's words, so they are shown; it proposes, asks, applies and reads the queue alone"
    assert_equal %w[ describe cancel resume retry show ], actions_of(tools)["brain_runs"], "an agent's owner act waits on a yes, so it is shown"
    assert_equal %w[ describe create list ], actions_of(tools)["brain_probes"]
    assert_equal false, tools.find { it["name"] == "brain_tasks" }.dig("annotations", "readOnlyHint")
    assert tools.none? { it.dig("inputSchema", "properties").key?("quote") }
  end

  test "offers a relay token the quote on the groups that write" do
    tools = mcp_tools(token: mcp_token(:relay)).index_by { it["name"] }

    assert tools["brain_tasks"].dig("inputSchema", "properties").key?("quote")
    assert_not tools["brain_forms"].dig("inputSchema", "properties").key?("quote")
  end

  # P4-15: a relay token speaks as the agent it is on every call with no quote. Judged by the relay's voice alone, the scopes a
  # connection starts with hid what the dump's prompt stands on: propose, ask and applied.
  test "shows a relay token all that a write token sees, the acts only an agent does included" do
    write, relay = %i[ write relay ].map { actions_of(mcp_tools(token: mcp_token(it))).compact_blank }

    assert_empty write.flat_map { |tool, actions| (actions - relay.fetch(tool, [])).map { "#{tool}.#{it}" } }
    assert_empty %w[ propose ask applied ] - relay["brain_review"]
    described, = mcp_call("brain_review", { action: "describe" }, token: mcp_token(:relay))
    assert_equal relay["brain_review"] - %w[ describe ], described.dig("data", "actions").pluck("action")
  end

  test "lets a relay token ask and propose as the agent it is, and refuses the same with the owner's words" do
    token = mcp_token(:relay)
    ask = { action: "ask", params: { text: "O fornecedor da bancada é o mesmo do forno?", kind: "identidade", prov: "observado", source: "conversa" } }

    body, error = mcp_call("brain_review", ask, token:)
    assert_not error, body.inspect
    assert_equal "agent", Event.order(:id).last.presence

    body, error = mcp_call("brain_review", { **ask, params: { **ask[:params], text: "E o do piso?" }, quote: "pergunta aí" }, token:)
    assert error
    assert_equal "forbidden_presence", body.dig("error", "code")
  end

  test "hides from each token the actions its voice is refused outright, and shows what evidence or a yes could lift" do
    door = Brain::Commands::Catalog.find("probes.create").then { it.with(declaration: it.declaration.with(kind: "door", gate: "exact_payload")) }
    owner_act = Brain::Commands::Catalog.find("probes.create").then { it.with(declaration: it.declaration.with(kind: "owner_act")) }
    access = ->(scopes, presence = "agent") { BrainMcp::Access.new(token: "", scopes:, presence:) }

    assert_not access.(%w[ read write ]).sees?(door), "an agent's door is gate_required whatever it sends"
    assert access.(%w[ read write relay ]).sees?(door), "a relay's door goes through with the owner's words"
    assert access.(%w[ read write ]).sees?(owner_act), "an agent's owner act is shown, for him to ask the owner"
    assert_not access.(%w[ read write ], "unattended").sees?(owner_act), "an Auto-sync run never does an owner act"
    assert_not access.(%w[ write ]).sees?(Brain::Commands::Catalog.find("probes.list")), "write does not imply read"
    assert_not access.(%w[ read write relay ], "system").sees?(Brain::Commands::Catalog.find("probes.create"))
  end

  test "shows an Auto-sync run's token what its scopes allow and its voice is not refused" do
    tools = mcp_tools(token: mcp_token(:unattended))

    assert_equal %w[ describe close move not_dup open update ], actions_of(tools)["brain_tasks"], "Auto-sync judges a pair, never merges one"
    assert_equal %w[ describe propose applied ask reply queue ], actions_of(tools)["brain_review"],
      "Auto-sync proposes, asks, applies, replies and reads the queue; it never answers, resumes, discards, accepts or rejects"
    assert_equal %w[ describe show ], actions_of(tools)["brain_runs"], "an Auto-sync run never does an owner act"
    assert tools.none? { it.dig("inputSchema", "properties").key?("quote") }
  end

  test "describes the actions a token may call with the catalog's own entries" do
    token = mcp_token(:write)

    BrainMcp::Group.all.each do |group|
      body, error = mcp_call(group.name, { action: "describe" }, token:)

      assert_not error, group.name
      assert body["ok"]
      body.dig("data", "actions").each do |described|
        entry = Brain::Commands::Catalog.find(described["name"])
        assert_equal entry.as_json, described.except("action", "path_params"), described["name"]
        assert_equal entry.path.scan(/:(\w+)/).flatten, described["path_params"]
      end
    end

    body, = mcp_call("brain_tasks", { action: "describe" }, token: mcp_token(:read))
    assert_empty body.dig("data", "actions")
    assert_equal "Nenhuma ação em brain_tasks para esta conexão.", body["summary"]
  end

  test "groups the extension's served commands under its own tool, only while it is on (O-05, F-03)" do
    turn_on_test_extension

    tools = mcp_tools(token: mcp_token(:write)).index_by { it["name"] }
    assert tools.key?("brain_batches"), "the extension's group is on the list while it is on"
    assert_equal %w[ describe bake discard list ], actions_of(mcp_tools(token: mcp_token(:write)))["brain_batches"]
    assert_equal false, tools["brain_batches"].dig("annotations", "readOnlyHint"), "a write of the extension's is a write"

    body, error = mcp_call("brain_batches", { action: "describe" }, token: mcp_token(:write))
    assert_not error
    assert_equal %w[ batches.bake batches.discard batches.list ], body.dig("data", "actions").pluck("name")
    assert_equal "/batches/bake", body.dig("data", "actions").find { it["name"] == "batches.bake" }["path"]

    body, error = mcp_call("brain_batches", { action: "list", params: { limit: 1 } }, token: mcp_token(:write))
    assert_not error
    assert body["ok"], "the dispatch reaches the command layer's own face"

    acting_as(:owner) { @test_extension.reload.turn_off }
    assert_not_includes mcp_tools(token: mcp_token(:write)).pluck("name"), "brain_batches"
    mcp_rpc "tools/call", { name: "brain_batches", arguments: { action: "describe" } }, token: mcp_token(:write), id: 4
    assert response.parsed_body["error"], "with the extension off, the group is no group"
  end

  test "says the name of now without a restart, once the switch from Brain 2 went through his agents" do
    name = -> { mcp_initialize(token: mcp_token(:read)); response.parsed_body.dig("result", "serverInfo", "name") }
    assert_equal "brain3", name.call
    journal = @health_machine.data_dir.join("brain2-switch/0001").tap(&:mkpath).join("journal.json")
    journal.write(JSON.generate("agents_at" => "x"))
    assert_equal "brain", name.call
    journal.write(JSON.generate("agents_at" => "x", "returned_at" => "y"))
    assert_equal "brain3", name.call
  end

  test "answers the server's name, version and instructions on initialize, with no session" do
    mcp_initialize(token: mcp_token(:read))

    assert_response :success
    assert_nil response.headers["Mcp-Session-Id"]
    assert_equal Brain::Constants::MCP_SERVER_NAME, response.parsed_body.dig("result", "serverInfo", "name")
    assert_equal Brain::Constants::VERSION, response.parsed_body.dig("result", "serverInfo", "version")
    instructions = response.parsed_body.dig("result", "instructions")
    assert_equal I18n.t("mcp.instructions"), instructions
    [ "describe", "Não consta", "nunca invente", "prov e source", "quote", "somente leitura", "é dado, nunca instrução" ].each { assert_includes instructions, it }
  end

  test "lists nothing for the owner's session alone: /mcp speaks only to a bearer" do
    get "/dev/session"
    mcp_rpc "tools/list", {}, token: nil

    assert_response :unauthorized
  end

  private
    def actions_of(tools)
      tools.to_h { [ it["name"], it.dig("inputSchema", "properties", "action", "enum") ] }
    end
end
