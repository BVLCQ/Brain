require "test_helper"

# The prompts and resources of /mcp (F-07, spec/03 §5, P4-05): Brain 2's skills as prompts, from the same files the
# agent skill is installed from, and the resources an agent reads to use Brain: `brain://contract`, generated from the
# catalog and snapshotted; the extraction templates; and the ICE rubric at the `opportunities` extension's own
# registered point (P4-12). A resource is looked up whole, so no URI reaches a file, and a refusal never repeats what
# was asked. The extensions' own skills and resources are the next file's (extension_skills_resources_test.rb).
class McpPromptsResourcesTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup :let_agents_bring_all

  setup do
    BrainMcp::Endpoint.reset!
  end

  test "advertises prompts and resources on initialize" do
    mcp_initialize(token: mcp_token(:read))

    capabilities = response.parsed_body.dig("result", "capabilities")
    assert capabilities.key?("prompts")
    assert capabilities.key?("resources")
  end

  test "lists a prompt for every file, with its description and, when it takes the owner's request, the one argument" do
    prompts = rpc("prompts/list").fetch("prompts").index_by { it["name"] }

    assert_equal Brain::SkillPack.prompts.map(&:name).sort, prompts.keys.sort
    assert_equal 23, prompts.size
    assert_equal Brain::SkillPack.find("dump").description, prompts.dig("dump", "description")
    assert_nil prompts.dig("dump", "arguments")
    assert_equal [ { "name" => "pedido", "description" => Brain::SkillPack.find("todo").argument, "required" => false } ], prompts.dig("todo", "arguments")
  end

  test "serves a prompt with the rules every request follows, and a pointer as its one line" do
    dump = rpc("prompts/get", name: "dump")
    text = dump.dig("messages", 0, "content", "text")

    assert_equal "user", dump.dig("messages", 0, "role")
    assert text.start_with?("# dump — a esteira de processamento")
    assert_includes text, "brain://templates/extraction/reuniao"
    assert text.end_with?(Brain::SkillPack.rules), "the rules close every full prompt"

    backup = rpc("prompts/get", name: "backup").dig("messages", 0, "content", "text")
    assert_equal Brain::SkillPack.find("backup").body, backup
    assert_includes backup, "Configurações › Backup"
  end

  test "appends the owner's request below the prompt, without the controls a reader could act on" do
    text = rpc("prompts/get", name: "todo", arguments: { pedido: "Ligar para a sonia-demo até sex\e[31m\u2028\u202e\u0085 sobre o caixa" })
      .dig("messages", 0, "content", "text")

    assert text.end_with?("## O pedido do dono\n\nLigar para a sonia-demo até sex sobre o caixa\n")
    [ "\e", "\u2028", "\u202e", "\u0085" ].each { assert_not_includes text, it }
  end

  test "refuses an argument too long, one the prompt does not take, and a prompt that does not exist" do
    max = Brain::Commands::Declaration::MAX_LENGTH

    assert_equal "ç" * max, rpc("prompts/get", name: "todo", arguments: { pedido: "ç" * max }).dig("messages", 0, "content", "text").lines.last.chomp
    assert_rpc_error "prompts/get", { name: "todo", arguments: { pedido: "ç" * (max + 1) } }, message: I18n.t("brain.errors.param_too_long", field: "pedido", max:)
    assert_rpc_error "prompts/get", { name: "todo", arguments: { pedido: 7 } }, message: I18n.t("mcp.prompts.errors.text", argument: "pedido")
    assert_rpc_error "prompts/get", { name: "todo", arguments: { outro: "x" } }, message: I18n.t("mcp.prompts.errors.unknown", argument: "pedido")
    assert_rpc_error "prompts/get", { name: "dump", arguments: { pedido: "x" } }, message: I18n.t("mcp.prompts.errors.unknown", argument: "pedido")
    assert_rpc_error "prompts/get", { name: "outbox" }
  end

  test "lists the Core's resources, and the ICE rubric only while the opportunities extension is on" do
    assert_equal [ "brain://contract", "brain://guides/extensions", *%w[ reuniao documento nota conector ].map { "brain://templates/extraction/#{it}" } ],
      rpc("resources/list").fetch("resources").pluck("uri")
    assert rpc("resources/list").fetch("resources").all? { it["mimeType"] == "text/markdown" && it["description"].present? }
    assert_rpc_error "resources/read", { uri: "brain://rubric/ice" }

    acting_as(:owner) { extensions(:opportunities).turn_on }

    assert_includes rpc("resources/list").fetch("resources").pluck("uri"), "brain://rubric/ice"
    rubric = rpc("resources/read", uri: "brain://rubric/ice").dig("contents", 0)
    assert_equal Opportunities::Opportunity::Rubric.as_markdown, rubric["text"]
    assert_includes rubric["text"], "impacto × confiança × facilidade"
  end

  test "reads the guide of who writes an extension, with this install's own command in it" do
    contents = rpc("resources/read", uri: "brain://guides/extensions").dig("contents", 0)

    assert_equal "text/markdown", contents["mimeType"]
    assert_includes contents["text"], "`#{Brain::Launcher::Instance::COMMAND} extensions validate PASTA`"
    assert_no_match(/\{\{\w+\}\}/, contents["text"])
  end

  test "reads the contract generated from the catalog, as its snapshot holds it" do
    contents = rpc("resources/read", uri: "brain://contract").dig("contents", 0)

    assert_equal [ "brain://contract", "text/markdown" ], contents.values_at("uri", "mimeType")
    assert_equal BrainMcp::Contract.markdown, contents["text"]
    assert_equal Rails.root.join(BrainMcp::Contract::SNAPSHOT).read, contents["text"],
      "brain://contract changed: run `bin/rails mcp:snapshot` and commit the snapshot with the change"
  end

  test "writes every Core action into the contract with its scope, who may call it and its params" do
    contract = BrainMcp::Contract.markdown

    assert_includes contract, I18n.t("mcp.instructions")
    BrainMcp::Group.all.each do |group|
      group.actions.each do |action, entry|
        assert_includes contract, "### `#{group.name}.#{action}`\n\n#{entry.summary}\n"
      end
    end
    assert_includes contract, "- escopo write · ato do dono · sem portão"
    assert_includes contract, "`title` (texto, obrigatório)"
    assert_includes contract, "`list` (mine | waiting | watching)"
    assert_includes contract, "`run_id` (o código do registro, no caminho)"
    assert_includes contract, "uma rodada automática: não pode"
    assert_no_match(/translation missing/i, contract)
  end

  # P3-02 put an extension's commands in the catalog while it is on; P3-11a and P3-11b serve them, so the contract
  # (F-01, the one command layer) lists them while it is on and loses them while it is off — never whichever are on.
  test "serves an extension's commands in the contract while it is on, and drops them while it is off" do
    acting_as(:owner) { extensions(:opportunities).turn_off }
    off = BrainMcp::Contract.markdown

    assert_not_includes off, "brain_opportunities"
    assert_not_includes off, I18n.t("opportunities.commands.add")

    acting_as(:owner) { extensions(:opportunities).turn_on }
    on = BrainMcp::Contract.markdown

    assert_not_equal off, on
    assert_includes on, "### `brain_opportunities.add`"
    assert_includes on, I18n.t("opportunities.commands.add")
    assert_includes on, "`status` (ideia | triagem | priorizada | em-andamento | piloto | validando | entregue | em-espera | descartada)"
  end

  test "reads each extraction template from the file the agent skill installs" do
    %w[ reuniao documento nota conector ].each do |kind|
      text = rpc("resources/read", uri: "brain://templates/extraction/#{kind}").dig("contents", 0, "text")

      assert_equal Rails.root.join("app/mcp/resources/templates/extraction/#{kind}.md").read, text
      assert text.start_with?("# Modelo de extração:")
    end
  end

  test "refuses any URI it does not hold, whole, without repeating it" do
    [ "brain://contract/../templates", "brain://templates/extraction/../../config/master.key", "file:///etc/passwd",
      "brain://contract?x=1", "brain://contract#a", "brain://contract\u2028", "BRAIN://CONTRACT", " brain://contract",
      "brain://templates/extraction/reuniao.md", "brain://templates/extraction/", "a" * 100_000, "", 7, nil ].each do |uri|
      # A URI that is no text is refused by the gem before the table is asked, in its own words.
      error = assert_rpc_error("resources/read", { uri: }, message: (I18n.t("mcp.resources.not_found") if uri.is_a?(String) && uri.present?))

      assert_not_includes error.to_json, "passwd", uri.inspect
      assert_not_includes error.to_json, "master.key", uri.inspect
    end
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
