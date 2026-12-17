require "test_helper"

# Dispatch parity (F-01, ADR-0002, spec/03 §5 and §7, P4-03): a tool call is an internal request to the command's own
# controller action, with the caller's token, so every command answers MCP what it answers the JSON face: the same
# envelope, the same refusals, the same events, told apart only by how the call came in (`via: mcp`, never `cli`). No
# tool reaches the domain any other way: a code that tries another path, an action the token may not call and a param
# the schema refuses all stop where the JSON face stops them.
class McpDispatchParityTest < ActionDispatch::IntegrationTest
  include McpCalls

  # The owner's literal yes: a relayed owner act whose gate takes the owner's answer needs one (P3-04).
  QUOTE = "ok"

  # A path's record, for the commands whose route names one: the params, or a call that makes the record (an agent's
  # fact, which an agent may undo).
  SAMPLES = {
    "actions.update" => { "id" => "TASK-0902" },
    "plan.add_deliverable" => { "project_id" => "PROJ-91" },
    "runs.show" => { "id" => 9102 }, "runs.retry" => { "run_id" => 9101 }, "runs.resume" => { "run_id" => 9103 }, "runs.cancel" => { "run_id" => 9104 },
    "events.undo" => -> { acting_as(:agent) { tasks(:forno).add_note("Pedir lenha.", prov: "observado", source: "SRC-0001") }.then { { "event_id" => Event.order(:id).last.id } } }
  }.freeze

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  test "answers every Core command's example the same by MCP as by the JSON face, events included" do
    token = mcp_token(:write)
    freeze_time # the answers carry the time they were made (Saúde's checked_at)

    each_core_entry do |entry, group, action|
      params = example_of(entry)
      json = by_json_face(entry, params, token)
      mcp = by_mcp(group, action, params, token)

      assert_equal json[:body]["ok"], mcp[:body]["ok"], "#{entry.name}: #{json[:body]} vs #{mcp[:body]}"
      assert_equal without_via(json[:body]), without_via(mcp[:body]), entry.name
      assert_equal json[:events], mcp[:events], "#{entry.name}: #{json[:events]} vs #{mcp[:events]}"
      assert_equal json[:body]["ok"] != true, mcp[:error], entry.name
    end
  end

  test "succeeds by MCP on every Core command's example for a relay token quoting the owner, owner acts included" do
    token = mcp_token(:relay)

    each_core_entry do |entry, group, action|
      arguments = { action:, params: example_of(entry) }
      arguments[:quote] = QUOTE unless entry.declaration.read?
      last = Event.maximum(:id).to_i
      body, error = mcp_call(group, arguments, token:)
      CommandProbeStore.reset!

      assert_equal true, body["ok"], "#{entry.name}: #{body}"
      assert_not error, entry.name
      relayed = Event.where("id > ?", last).select { it.presence == "agent" && it.quote.present? }
      assert relayed.all? { it.quote == QUOTE && it.particulars["via"] == "mcp" }, entry.name
      assert relayed.any?, "#{entry.name} recorded no relayed event" if entry.kind == "owner_act"
    end
  end

  test "refuses by MCP exactly as the JSON face refuses" do
    read, write = mcp_token(:read), mcp_token(:write)
    long = "a" * (Brain::Commands::Declaration::MAX_LENGTH + 1)

    [
      [ "people.add", { "name" => "Fulana", "source" => "conversa" }, read, "forbidden_presence" ],
      [ "actions.open", { "title" => "Ligar", "progress" => 1 }, write, "usage" ],
      [ "actions.open", { "title" => long }, write, "usage" ],
      [ "actions.open", { "title" => "Ligar", "prov" => "palpite" }, write, "usage" ],
      [ "probes.list", { "limit" => 2 }, write, "usage" ],
      [ "probes.create", { "title" => "   " }, write, "validation" ],
      [ "actions.update", { "id" => "TASK-9999", "due" => "sex" }, write, "not_found" ],
      [ "forms.preview", { "kind" => "due", "text" => "sex", "quote" => QUOTE }, write, "usage" ]
    ].each do |name, params, token, code|
      entry = Brain::Commands::Catalog.find(name)
      group, action = group_of(entry)
      json = by_json_face(entry, params, token)
      mcp = by_mcp(group, action, params, token)

      assert_equal code, json[:body].dig("error", "code"), "#{name}: #{json[:body]}"
      assert_equal json[:body], mcp[:body], name
      assert mcp[:error], name
      assert_empty mcp[:events], name
    end
  end

  test "records a relayed act with the owner's words and via mcp, and drops the quote of a token that may not relay" do
    relay, write = mcp_token(:relay), mcp_token(:write)

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Ligar para a farinheira", prov: "declarado", source: "conversa" }, quote: QUOTE }, token: relay)
    assert body["ok"], body.inspect
    relayed = Event.order(:id).last
    assert_equal [ QUOTE, "mcp", "claude-code" ], [ relayed.quote, relayed.particulars["via"], relayed.actor_name ]

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Conferir o forno", prov: "declarado", source: "conversa", quote: QUOTE } }, token: relay)
    assert body["ok"], body.inspect
    assert_equal [ QUOTE, "mcp" ], Event.order(:id).last.then { [ it.quote, it.particulars["via"] ] }

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Encomendar fermento", prov: "declarado", source: "conversa" }, quote: QUOTE }, token: write)
    assert body["ok"], body.inspect
    assert_equal [ nil, nil, "agent" ], Event.order(:id).last.then { [ it.quote, it.particulars["via"], it.presence ] }

    body, error = mcp_call("brain_tasks", { action: "open", params: { title: "Separar o sal", quote: "outra" }, quote: QUOTE }, token: relay)
    assert error
    assert_equal [ "usage", "quote" ], body["error"].values_at("code", "field")
  end

  test "refuses a code that tries to reach another path, and dispatches nothing" do
    token = mcp_token(:write)
    before = tasks(:forno).reload.updated_at

    [ "../pessoas", "TASK-0902/../TASK-0901", "TASK-0902?due=sex", "TASK-0902#x", "TASK-0902%2F", "", ".", "..", "TASK-0902..json",
      "TASK 0902", "TASK-0902 ", 12.5, nil, [ "TASK-0902" ], { "id" => "TASK-0902" } ].each do |id|
      body, error = mcp_call("brain_tasks", { action: "update", params: { id:, due: "sex" } }, token:)

      assert error, id.inspect
      assert_includes %w[ usage not_found ], body.dig("error", "code"), id.inspect
    end
    body, = mcp_call("brain_tasks", { action: "update", params: { id: "PROJ-91", due: "sex" } }, token:)
    assert_equal "not_found", body.dig("error", "code")
    body, = mcp_call("brain_tasks", { action: "update", params: { due: "sex" } }, token:)
    assert_equal [ "usage", "id" ], body["error"].values_at("code", "field")

    assert_equal before, tasks(:forno).reload.updated_at
  end

  test "refuses a call whose path would reach another controller action than its command's" do
    entry = Brain::Commands::Catalog.find("probes.create")
    astray = entry.with(declaration: entry.declaration.with(action: "index"))
    access = BrainMcp::Access.new(token: mcp_token(:write), scopes: %w[ read write ], presence: "agent")

    response = BrainMcp::Group.new("brain_probes", [ astray ]).call(access, { action: "create", params: { title: "Desviado" } })

    assert response.error?
    assert_equal "not_found", JSON.parse(response.content.first[:text]).dig("error", "code")
    assert CommandProbeStore.list.none? { it[:title] == "Desviado" }
  end

  test "refuses a call that is not an action and its params" do
    token = mcp_token(:write)

    [
      [ { action: "close", params: {} }, "not_found" ],
      [ { action: "open; drop", params: {} }, "not_found" ],
      [ { action: 1 }, "usage" ],
      [ { params: {} }, "usage" ],
      [ { action: "list", params: [ 1 ] }, "usage" ],
      [ { action: "list", params: "x" }, "usage" ],
      [ { action: "list", extra: 1 }, "usage" ]
    ].each do |arguments, code|
      body, error = mcp_call("brain_probes", arguments, token:)

      assert error, arguments.inspect
      assert_equal code, body.dig("error", "code"), arguments.inspect
    end

    mcp_rpc "tools/call", { name: "brain_nada", arguments: { action: "describe" } }, token:, id: 9
    assert response.parsed_body["error"], response.body
  end

  test "dispatches an action a token cannot see to the command layer, which refuses it" do
    body, error = mcp_call("brain_people", { action: "add", params: { name: "Fulana", source: "conversa" } }, token: mcp_token(:read))

    assert error
    assert_equal "forbidden_presence", body.dig("error", "code")
    assert_equal I18n.t("brain.errors.scope_required", needed: "write"), body.dig("error", "message")
  end

  test "carries agent text whole, escaped so no control character reaches a terminal" do
    token = mcp_token(:write)
    note = "\e[31mvermelho\e[0m linha parágrafo\u0085nel\u009b2J\u007f"

    body, = mcp_call("brain_probes", { action: "create", params: { title: "Forno \e]0;título\a", note: } }, token:)
    assert body["ok"], body.inspect

    mcp_rpc "tools/call", { name: "brain_probes", arguments: { action: "list" } }, token:, id: 4
    raw = response.body
    [ "\e", "\a", " ", " ", "\u0085", "\u009b", "\u007f" ].each { assert_not_includes raw, it }
    text = response.parsed_body.dig("result", "content", 0, "text")
    [ "\e", " ", "\u0085", "\u009b", "\u007f" ].each { assert_not_includes text, it }
    listed = JSON.parse(text).dig("data", "items").last
    assert_equal note, listed["note"]
    assert_equal "Forno \e]0;título\a", listed["title"]
  end

  test "answers each call with a fresh Current, so one call's voice and quote never reach the next" do
    token = mcp_token(:relay)
    Current.presence, Current.quote = "owner", "não repasse"

    result = BrainMcp::InternalDispatch.call(method: :post, path: "/tarefas.json", token:,
      params: { title: "Assar a broa", prov: "declarado", source: "conversa" })

    assert_equal 201, result[:status], result[:body].inspect
    assert_equal [ "agent", nil ], Event.order(:id).last.then { [ it.presence, it.quote ] }
    assert_equal [ "owner", "não repasse" ], [ Current.presence, Current.quote ]
  ensure
    Current.reset
  end

  private
    def each_core_entry
      BrainMcp::Group.all.each do |group|
        group.actions.each { |action, entry| yield entry, group.name, action }
      end
    end

    def group_of(entry)
      group = BrainMcp::Group.all.find { it.actions.value?(entry) }
      [ group.name, group.actions.key(entry) ]
    end

    # The command's own example, with the record its path names and the provenance an agent's fact states (C-05).
    def example_of(entry)
      params = entry.example.dup
      params["prov"] = "observado" if entry.schema["properties"].key?("prov")
      params["source"] ||= "SRC-0001" if entry.schema["properties"].key?("source")
      params.merge(sample(entry))
    end

    def sample(entry)
      return {} unless entry.path.include?(":")

      made = SAMPLES.fetch(entry.name) { flunk "#{entry.name}'s path names a record: add a sample to SAMPLES" }
      (@samples ||= {})[entry.name] ||= made.respond_to?(:call) ? instance_exec(&made) : made
    end

    # The JSON face's answer, and the events it recorded, rolled back after, so MCP meets the same state.
    def by_json_face(entry, params, token)
      names = entry.path.scan(/:(\w+)/).flatten
      path = entry.path.gsub(/:(\w+)/) { params[$1].to_s } + ".json"
      rest = params.except(*names)
      headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }

      recorded(rollback: true) do
        if entry.verb == "GET"
          get path, params: rest, headers: headers.except("Content-Type")
        else
          process entry.verb.downcase.to_sym, path, params: rest.to_json, headers:
        end
        response.parsed_body
      end
    end

    def by_mcp(group, action, params, token)
      error = nil
      recorded(rollback: true) do
        body, error = mcp_call(group, { action:, params: }, token:)
        body
      end.merge(error:)
    end

    def recorded(rollback:)
      last = Event.maximum(:id).to_i
      outcome = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        body = yield
        events = Event.where("id > ?", last).order(:id).map { { "action" => it.action, "presence" => it.presence, "actor" => it.actor_name, "via" => it.particulars["via"], "quote" => it.quote } }
        outcome = { body:, events: }
        raise ActiveRecord::Rollback if rollback
      end
      CommandProbeStore.reset!
      outcome
    end

    def without_via(body)
      body.deep_dup.tap { it["data"]&.delete("via") if it["data"].is_a?(Hash) }
    end
end
