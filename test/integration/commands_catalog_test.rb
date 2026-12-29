require "test_helper"

# `GET /commands.json` (spec/03 §1, ADR-0002): the catalog the CLI, the MCP server and the agent skill read. The contract
# snapshot is the catalog as a file, so any change to a command (its path, params, presence, gate, inverse, summary or
# example) shows up in the diff of the change that made it.
class CommandsCatalogTest < ActionDispatch::IntegrationTest
  include TestExtension

  READ = "token-leitura"

  test "leaves out a controller with no name, which is nobody's page" do
    unnamed = Class.new(TasksController)

    assert_nil unnamed.name
    assert_includes Brain::Commands::Catalog.declarations.map(&:name), "actions.open"
  end

  test "matches the contract snapshot" do
    expected = Rails.root.join(Brain::Commands::Catalog::SNAPSHOT).read
    actual = "#{JSON.pretty_generate(Brain::Commands::Catalog.snapshot)}\n"

    assert_equal expected, actual, "the catalog changed: run `bin/rails commands:snapshot` and commit the snapshot with the change"
  end

  test "keeps the snapshot to the Core's commands, whichever extension is on, and lists the extension's on the catalog itself" do
    snapshot = "#{JSON.pretty_generate(Brain::Commands::Catalog.snapshot)}\n"
    turn_on_test_extension

    assert_equal snapshot, "#{JSON.pretty_generate(Brain::Commands::Catalog.snapshot)}\n"
    assert_equal %w[ core ], Brain::Commands::Catalog.snapshot["commands"].pluck("owner").uniq
    assert_includes Brain::Commands::Catalog.as_json["commands"].pluck("owner"), "batches"
  end

  test "lists every command to an agent's read token, in the envelope" do
    Brain::BearerAuth.with_tokens(READ => { scopes: %w[ read ] }) do
      get commands_path(format: :json), headers: { "Authorization" => "Bearer #{READ}" }
    end

    assert_response :success
    assert_equal %w[ ok data summary ], response.parsed_body.keys
    assert_equal Brain::Commands::Catalog.as_json.merge("skills" => Extension::Skills.official.keys), response.parsed_body["data"]
    assert_equal I18n.t("commands.index.summary", count: Brain::Commands::Catalog.entries.size), response.parsed_body["summary"]
    assert_includes response.parsed_body.dig("data", "commands").map { it["name"] }, "commands.list"
  end

  test "lists them to the owner by Accept as well, and gives a token with no scope nothing" do
    get dev_session_path
    get commands_path, headers: { "Accept" => "application/json" }
    assert_response :success

    reset!
    Brain::BearerAuth.with_tokens(READ => { scopes: [] }) do
      get commands_path(format: :json), headers: { "Authorization" => "Bearer #{READ}" }
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    end
  end

  test "has no page: the owner sees commands only through the agents that use them" do
    get dev_session_path

    get commands_path

    assert_response :not_acceptable
  end

  test "gives every command a method, a path, a summary and a valid JSON Schema its example satisfies" do
    commands = Brain::Commands::Catalog.as_json.fetch("commands")

    assert_not_empty commands
    commands.each do |command|
      assert_match %r{\A/}, command["path"], command["name"]
      assert_includes %w[ GET POST PATCH PUT DELETE ], command["method"], command["name"]
      assert command["summary"].present? && !command["summary"].include?("translation missing"), command["name"]
      assert JSONSchemer.valid_schema?(command["schema"]), command["name"]
      assert JSONSchemer.schema(command["schema"]).valid?(command["example"]), "#{command["name"]}'s example breaks its schema"
      assert_equal Brain::Commands::VOICES, command["presence"].keys, command["name"]
    end
  end

  test "states who may call a command from the autonomy policy, the one place that rule lives" do
    entry = ->(kind, **options) { Brain::Commands::Declaration.build("x.y", controller_path: "x", action: :y, kind:, example: {}, ui: true, **(kind == "read" ? {} : { irreversible: true }), **options) }

    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "allowed", "unattended" => "allowed", "phone" => "forbidden_presence" }, entry.("read").presence)
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "hard_signal", "unattended" => "hard_signal", "phone" => "forbidden_presence" }, entry.("autonomous").presence)
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "gate_required", "unattended" => "forbidden_presence", "phone" => "forbidden_presence" }, entry.("owner_act").presence)
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "verdict", "unattended" => "forbidden_presence", "phone" => "forbidden_presence" }, entry.("owner_act", decided: true).presence)
    %w[ read fact autonomous door ].each { |kind| assert_raises(ArgumentError, kind) { entry.(kind, decided: true) } }
    assert_equal({ "owner" => "allowed", "relay" => "allowed", "agent" => "gate_required", "unattended" => "forbidden_presence", "phone" => "forbidden_presence" }, entry.("door").presence)
    %w[ read fact owner_act ].each { |kind| assert_equal "allowed", entry.(kind, phone: true).presence["phone"], kind }
    assert_equal "forbidden_presence", entry.("door", phone: true).presence["phone"]
  end
end
