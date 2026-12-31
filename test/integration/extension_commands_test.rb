require "test_helper"

# The commands an extension registers (spec/11 §3, P3-02) go through the Core's one command layer: the same scope, voice
# and params checks as a Core command's (Commandable), and none of it while the extension is off, when the command is no
# command (O-05). The test-only `batches` serves `batches.bake` (a fact), `batches.discard` (an owner act) and
# `batches.list` (a read).
class ExtensionCommandsTest < ActionDispatch::IntegrationTest
  include TestExtension

  WRITE = { "Authorization" => "Bearer escrita", "Content-Type" => "application/json" }.freeze
  READ = { "Authorization" => "Bearer leitura" }.freeze
  TOKENS = { "relay" => { scopes: %w[ read write relay ] }, "escrita" => { scopes: %w[ read write ] }, "leitura" => { scopes: %w[ read ] }, "sync" => { scopes: %w[ read write ], presence: "unattended" } }.freeze

  # Stands a handler of the test extension in for one of its own, until the test ends.
  def with_handler(handler, &body)
    (@restore ||= []) << [ handler, handler.method(:call) ]
    handler.define_singleton_method(:call, &body)
  end

  teardown { @restore&.each { |handler, original| handler.define_singleton_method(:call, original) } }

  # The environment's tokens for the whole test.
  def run(...)
    Brain::BearerAuth.with_tokens(TOKENS) { super }
  end

  test "answers a token's call to an extension command that is on, in the one envelope, and writes the extension's record" do
    turn_on_test_extension

    assert_difference -> { Batches::Batch.count }, 1 do
      post "/batches/bake.json", params: { title: "Broa de fubá", prov: "observado", source: "balcão" }.to_json, headers: WRITE
    end

    assert_response :success
    assert_equal %w[ ok data summary ], response.parsed_body.keys
    assert_equal({ "code" => Batches::Batch.order(:id).last.code, "title" => "Broa de fubá" }, response.parsed_body["data"])
    assert_equal I18n.t("batches.commands.bake"), response.parsed_body["summary"]
    assert_equal [ "extension", "batches", "agent" ], Event.order(:id).last.values_at(:actor_kind, :actor_name, :presence)
  end

  # A served handler acts as its extension (spec/11 §5.4, N-07, R7), whoever called.
  test "judges a handler as its extension: another extension's records are not its to write" do
    turn_on_test_extension
    seen = nil
    with_handler(Batches::Bake) do |_params|
      Brain::Extensions.authorize_write(Processes::Process)
    rescue Brain::Extensions::Refused => error
      seen = error.reason
      raise
    end

    post "/batches/bake.json", params: { title: "x", prov: "declarado", source: "s" }.to_json, headers: WRITE

    assert_equal :record_not_owned, seen
    assert_response :unprocessable_content
  end

  test "judges a handler's call to another extension's command by what that one exports" do
    turn_on_test_extension
    seen = nil
    with_handler(Batches::Bake) do |_params|
      Brain::Extensions.run("processes.retire") { }
    rescue Brain::Extensions::Refused => error
      seen = error.reason
      raise
    end

    post "/batches/bake.json", params: { title: "x", prov: "declarado", source: "s" }.to_json, headers: WRITE

    assert_equal :command_not_exported, seen
  end

  test "never lets a handler do the owner's acts in a relayed voice: a Core task stays open" do
    turn_on_test_extension
    let_agents_bring_all
    task = tasks(:forno)
    with_handler(Batches::Bake) { |_params| task.reload.close(how: "feito", prov: "declarado", source: "s") && {} }

    post "/batches/bake.json", params: { title: "x", prov: "declarado", source: "s", quote: "pode fechar" }.to_json,
      headers: WRITE.merge("Authorization" => "Bearer relay")

    assert_response :forbidden
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    assert task.reload.open?
  end

  test "never lets a handler do the owner's acts in the owner's voice either, on the owner's session" do
    turn_on_test_extension
    task = tasks(:forno)
    with_handler(Batches::Bake) { |_params| task.reload.close(how: "feito") && {} }
    get dev_session_path

    post "/batches/bake.json", params: { title: "x" }.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :unprocessable_content
    assert task.reload.open?
  end

  test "lends the caller's voice and words to the command's own records only" do
    turn_on_test_extension
    let_agents_bring_all

    post "/batches/discard.json", params: { code: "BATCH-0002", prov: "declarado", quote: "pode descartar" }.to_json,
      headers: WRITE.merge("Authorization" => "Bearer relay")

    assert_response :success
    event = Event.find_by!(action: "batch_discarded")
    assert_equal [ "extension", "batches", "pode descartar" ], event.values_at(:actor_kind, :actor_name, :quote)
  end

  test "refuses a read command's handler that writes, with nothing written" do
    turn_on_test_extension
    with_handler(Batches::Listing) { |_params| Batches::Batch.create!(title: "escrito") && {} }

    assert_no_difference -> { Batches::Batch.count } do
      get "/batches/list.json", headers: READ
    end

    assert_response :forbidden
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    assert_equal I18n.t("brain.errors.read_command_wrote", command: "batches.list"), response.parsed_body.dig("error", "message")
  end

  test "refuses a command that calls out, a write, a read or a plan, before anything is sent, listed or written" do
    turn_on_test_extension
    extensions(:hindsight).update!(enabled: true)
    sent = stub_request(:any, /.*/)
    calls_out = ->(_params) { Batches::Batch.count && Brain::Extensions.request("hindsight", "memory.server", "http://127.0.0.1:8890/health", payload_class: "none") && {} }
    refusal = ->(command) { I18n.t("extensions.refusals.outbound_in_command", extension: "hindsight", command:) }
    with_handler(Batches::Bake, &calls_out)
    with_handler(Batches::Listing, &calls_out)

    assert_no_difference([ -> { Batches::Batch.count }, -> { EgressEntry.count }, -> { Event.count } ]) do
      post "/batches/bake.json", params: { title: "x", prov: "declarado", source: "s" }.to_json, headers: WRITE
      assert_equal [ "validation", refusal.("batches.bake") ], response.parsed_body["error"].values_at("code", "message")
      get "/batches/list.json", headers: READ
      assert_equal refusal.("batches.list"), response.parsed_body.dig("error", "message")

      Batches::Discard.define_singleton_method(:plan, &calls_out)
      error = assert_raises(Brain::Extensions::Refused) { ExtensionCommand.served.find { it.name == "batches.discard" }.plan({}) }
      assert_equal refusal.("batches.discard"), error.message
    end
    assert_not_requested sent
  ensure
    Batches::Discard.singleton_class.remove_method(:plan)
  end

  test "undoes what a handler wrote when it fails, and refuses a result that is not a Hash" do
    turn_on_test_extension
    with_handler(Batches::Bake) { |_params| Batches::Batch.bake(title: "meio", prov: "declarado", source: "s") && "feito" }

    assert_no_difference -> { Batches::Batch.count } do
      post "/batches/bake.json", params: { title: "x", prov: "declarado", source: "s" }.to_json, headers: WRITE
    end

    assert_response :unprocessable_content
    assert_includes response.parsed_body.dig("error", "message"), "batches.bake"
  end

  test "leaves the model's own judgement to the model: an agent's fact still needs its provenance" do
    turn_on_test_extension

    assert_no_difference -> { Batches::Batch.count } do
      post "/batches/bake.json", params: { title: "x" }.to_json, headers: WRITE
    end

    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_equal "prov", response.parsed_body.dig("error", "field")
  end

  test "reads a GET command's params from the query, as the type the schema says" do
    turn_on_test_extension

    get "/batches/list.json?limit=1", headers: READ
    assert_response :success
    assert_equal [ "BATCH-0001" ], response.parsed_body.dig("data", "batches").pluck("code")

    get "/batches/list", headers: READ.merge("Accept" => "application/json")
    assert_response :success
    assert_equal 2, response.parsed_body.dig("data", "batches").size

    get "/batches/list.json?limit=uma", headers: READ
    assert_response :bad_request
    assert_equal "limit", response.parsed_body.dig("error", "field")
  end

  test "judges its params by the schema of the same type map: an unknown one, a missing one, a long one and a second place" do
    turn_on_test_extension

    [ [ { title: "x", progress: 3 }, "progress", "" ], [ {}, "title", "" ], [ { title: "x" * 81 }, "title", "" ], [ { title: "x" }, "title", "?title=y" ] ].each do |body, field, query|
      assert_no_difference -> { Batches::Batch.count } do
        post "/batches/bake.json#{query}", params: body.to_json, headers: WRITE
      end

      assert_response :bad_request, body.inspect
      assert_equal "usage", response.parsed_body.dig("error", "code")
      assert_equal field, response.parsed_body.dig("error", "field")
    end
  end

  test "asks of an extension command the token's scope and the voice's refusals, as of a Core command" do
    turn_on_test_extension

    assert_no_difference -> { Batches::Batch.count } do
      post "/batches/bake.json", params: { title: "x" }.to_json, headers: WRITE.merge("Authorization" => "Bearer leitura")
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

      post "/batches/discard.json", params: { code: "BATCH-0001" }.to_json, headers: WRITE.merge("Authorization" => "Bearer sync")
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    end
    assert Batches::Batch.exists?(code: "BATCH-0001")
  end

  test "lets the owner call it on the session, and an owner act too" do
    turn_on_test_extension
    get dev_session_path

    post "/batches/discard.json", params: { code: "BATCH-0001" }.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :success
    assert_not Batches::Batch.exists?(code: "BATCH-0001")
  end

  test "has no such command while the extension is off: not found for a token of any scope and for the owner, and nothing runs" do
    [ [ :post, "/batches/bake.json", { title: "x" } ], [ :get, "/batches/list.json", {} ], [ :post, "/batches/discard.json", { code: "BATCH-0001" } ] ].each do |verb, path, body|
      %w[ escrita leitura sync ].each do |token|
        assert_no_difference -> { Batches::Batch.count } do
          process verb, path, params: (body.to_json unless verb == :get), headers: WRITE.merge("Authorization" => "Bearer #{token}")
        end

        assert_response :not_found, "#{path} with #{token}"
        assert_equal "not_found", response.parsed_body.dig("error", "code")
      end
    end

    get dev_session_path
    post "/batches/bake.json", params: { title: "x" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :not_found
    assert_equal 0, Batches::Batch.count - Batches::Shelf::LOAVES.size
  end

  test "answers again when the extension is turned back on, and refuses again when it is off" do
    turn_on_test_extension
    get "/batches/list.json", headers: READ
    assert_response :success

    turn_off_test_extension
    get "/batches/list.json", headers: READ
    assert_response :not_found

    turn_on_test_extension
    get "/batches/list.json", headers: READ
    assert_response :success
  end

  test "asks for a token or the owner's session before anything, off or on" do
    post "/batches/bake.json", params: { title: "x" }.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :unauthorized
  end

  test "leaves a path or verb that no extension command names to the pages, and answers no HTML" do
    turn_on_test_extension

    get "/batches/bake.json", headers: READ
    assert_response :not_found
    get "/batches/nada.json", headers: READ
    assert_response :not_found

    get dev_session_path
    get "/batches/list"
    assert_response :not_acceptable
  end

  test "judges a write by an agent against the forgery check by its token, as for a Core command" do
    turn_on_test_extension
    allowed = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    post "/batches/bake.json", params: { title: "x", prov: "declarado" }.to_json, headers: WRITE
    assert_response :success
  ensure
    ActionController::Base.allow_forgery_protection = allowed
  end
end
