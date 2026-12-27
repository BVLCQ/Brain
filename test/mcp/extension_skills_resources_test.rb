require "test_helper"

# The skills and resources the extensions that are on serve at /mcp (P4-12, spec/03 §5, spec/11 §3): each extension's
# skill from its one file, each resource at its own registered address, listed and served only while the extension is
# on (O-05), and the text whole, separators included.
class McpExtensionSkillsResourcesTest < ActionDispatch::IntegrationTest
  include McpCalls, TestExtension

  setup do
    BrainMcp::Endpoint.reset!
  end

  test "serves the extension's skill as a prompt only while it is on, from its one file (F-07, O-05)" do
    file = Rails.root.join("test/fixtures/files/extensions/batches/mcp/prompts/oven.md")
    prompt = Brain::SkillPack.prompt(file)

    assert_empty rpc("prompts/list").fetch("prompts").select { it["name"] == "oven" }, "nothing of a turned-off extension"
    turn_on_test_extension

    oven = rpc("prompts/list").fetch("prompts").find { it["name"] == "oven" }
    whose = "Skill da extensão `batches`, que vem com o Brain."
    assert_equal "#{whose} #{prompt.description}", oven["description"]
    assert_equal [ { "name" => "pedido", "description" => prompt.argument, "required" => false } ], oven["arguments"]

    text = rpc("prompts/get", name: "oven").dig("messages", 0, "content", "text")
    assert_equal "> #{whose}\n\n#{prompt.body.rstrip}\n\n#{Brain::SkillPack.rules}", text, "one source: the same file the install reads, after whose it is, closed by the rules"
    assert_includes text, "`brain_batches` com a ação `list`"

    acting_as(:owner) { @test_extension.reload.turn_off }
    assert_empty rpc("prompts/list").fetch("prompts").select { it["name"] == "oven" }
  end

  test "serves each source's skill only while the extension that reads it is on (P4-13f)" do
    names = { "slack" => %w[ slack ], "jira" => %w[ jira ], "granola" => %w[ granola ], "google" => %w[ calendar drive gmail ] }
    served = -> { rpc("prompts/list").fetch("prompts").pluck("name") & names.values.flatten }
    assert_empty served.call

    names.each do |extension, skills|
      acting_as(:owner) { Extension.turn_on(extension, consent: Brain::Extensions.registry.manifest(extension).doors.keys) }
      assert_equal skills, served.call.sort
      text = rpc("prompts/get", name: skills.first).dig("messages", 0, "content", "text")
      assert text.start_with?("> Skill da extensão `#{extension}`, que vem com o Brain.\n\n# #{skills.first} — ")
      assert text.end_with?(Brain::SkillPack.rules)

      acting_as(:owner) { Extension.find_by!(name: extension).turn_off }
      assert_empty served.call
      assert_rpc_error "prompts/get", { name: skills.first }
    end
  end

  test "serves the extension's resource from its own registered point, whole, only while it is on" do
    assert_rpc_error "resources/read", { uri: "brain://batches/notas" }, message: I18n.t("mcp.resources.not_found")
    turn_on_test_extension

    listed = rpc("resources/list").fetch("resources").find { it["uri"] == "brain://batches/notas" }
    assert_equal [ "notas", I18n.t("batches.resources.notas") ], listed.values_at("name", "description")

    contents = rpc("resources/read", uri: "brain://batches/notas").dig("contents", 0)
    assert_equal [ "brain://batches/notas", "text/markdown" ], contents.values_at("uri", "mimeType")
    assert_equal Batches::Notes::TEXT, contents["text"], "what the extension wrote is what the agent reads, separators included"
    [ "\u2028", "\u2029", "\u0085" ].each { |separator| assert_includes contents["text"], separator }

    acting_as(:owner) { @test_extension.reload.turn_off }
    assert_rpc_error "resources/read", { uri: "brain://batches/notas" }, message: I18n.t("mcp.resources.not_found")
  end

  private
    def rpc(method, **params)
      mcp_rpc method, params, token: mcp_token(:read), id: 9
      assert_response :success
      response.parsed_body.fetch("result") { flunk "#{method}: #{response.body.truncate(500)}" }
    end

    def assert_rpc_error(method, params, message: nil)
      mcp_rpc method, params, token: mcp_token(:read), id: 9
      error = response.parsed_body["error"]

      assert error, "#{method} #{params.inspect.truncate(120)} answered #{response.body.truncate(200)}"
      assert_nil response.parsed_body["result"]
      assert_equal message, error["message"] if message
      error
    end
end
