require "test_helper"
require "support/package_fixtures"

# The extensions' skills in an agent's folder (F-07, P7-01b, ADR-0030 item 5): texts his agent will follow, so only the
# owner's press on Agentes writes them, after the page named each extension and whose it is. Beside each other: a skill of
# an extension Brain loads itself (`batches`) and one of a package. The home is a fake one, never this computer's.
class ExtensionSkillsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, McpCalls, TestExtension, PackageFixtures

  FOLDER = ".codex/skills/brain3"

  setup do
    @machine = @harness_machine.install_cli.install("codex")
    BrainMcp::Endpoint.reset!
    host! "127.0.0.1:3000"
    get dev_session_path
    write_package
    load_packages
  end

  test "names each extension on the connect screen, says which is not Brain's, and writes them on the press alone" do
    turn_both_on
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-skills=offered]" do
      assert_select "[data-agent-skill=batches]", text: /Fornadas\s+do Brain/
      assert_select "[data-agent-skill=pedidos_demo]", text: /Demo pedidos_demo.*de um pacote, não do Brain/m
    end
    assert_nil skill("SKILL.md"), "turning on, loading and reading the page write nothing"

    press_connect

    assert_match(/\A> Skill da extensão `pedidos_demo`, de um pacote instalado aqui: não é do Brain\.\n\nLeia os pedidos da padaria/, skill("extensions/pedidos_demo/pedidosdemo.md"))
    assert_match(/\A> Skill da extensão `batches`, que vem com o Brain\.\n/, skill("extensions/batches/oven.md"))
    assert_includes skill("extensions/index.md"), "- `pedidos_demo/pedidosdemo.md`: “Confere os pedidos da padaria”. Skill da extensão `pedidos_demo`, de um pacote instalado aqui: não é do Brain."
    assert_includes skill("SKILL.md"), "`extensions/index.md`"
    assert_empty codex.drift

    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-skills]", count: 0
  end

  test "serves the package's skill as a prompt only while it is on" do
    assert_not_includes prompts.keys, "pedidosdemo"
    turn_both_on
    assert_includes prompts.keys, "pedidosdemo"
  end

  test "says first, over MCP too, whose a skill is, and closes it with Brain's rules, of one line or of many" do
    whose = "Skill da extensão `pedidos_demo`, de um pacote instalado aqui: não é do Brain."
    [ "Leia os pedidos.", "Leia os pedidos.\n\nDepois, diga o que falta." ].each do |body|
      write_package(body:)
      load_packages
      turn_on_package

      assert_equal "#{whose} “Confere os pedidos da padaria”", prompts["pedidosdemo"]
      mcp_rpc("prompts/get", { name: "pedidosdemo" }, token: mcp_token(:read), id: 9)
      served = response.parsed_body["result"]
      assert_equal "#{whose} “Confere os pedidos da padaria”", served["description"]
      assert_equal "> #{whose}\n\n#{body}\n\n#{Brain::SkillPack.rules}", served.dig("messages", 0, "content", "text")
      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
    end
  end

  test "lists what a stranger's skill asks for in its own quotation marks" do
    dir = write_package
    file = dir.join("mcp/prompts/pedidosdemo.md")
    file.write(file.read.sub("\n---\n", "\nargument: O pedido a conferir\n---\n"))
    load_packages
    turn_on_package

    mcp_rpc("prompts/list", {}, token: mcp_token(:read), id: 9)
    listed = response.parsed_body.dig("result", "prompts").find { it["name"] == "pedidosdemo" }
    assert_equal [ "“O pedido a conferir”" ], listed["arguments"].map { it["description"] }
  end

  test "shows him the whole of a skill that is not Brain's, letter by letter what Conectar writes" do
    long = (1..500).map { "#{it}. <b>Pão</b> & “bolo” <script>alert(1)</script> #{"ã" * 20}" }.join("\n\n")
    pile = "\u0301" * 40
    body = "#{long}\n\tcom tabulação\n#{" " * 12}e longe\ne#{pile} no alto"
    write_package(body:)
    load_packages
    turn_both_on
    get settings_agents_path(agente: "codex")

    assert_select "[data-agent-skill=batches] details", count: 0
    assert_select "[data-agent-skill=pedidos_demo] details:not([open])" do
      assert_select "summary[aria-keyshortcuts=v]", text: "Ler o texto inteiro (#{body.lines.size} linhas, #{ActiveSupport::NumberHelper.number_to_delimited(body.size)} caracteres)"
      assert_select "[data-skill-marked]", text: "As tabulações, os espaços seguidos e os acentos empilhados deste texto aparecem escritos entre [ ]."
      assert_equal "#{long}\n[U+0009]com tabulação\n[12 espaços]e longe\ne#{pile.first(3)}[U+0301 ×37] no alto", css_select("[data-agent-skill=pedidos_demo] details li").map(&:text).join("\n")
      assert_select "b, script", count: 0
    end
    press_connect
    assert skill("extensions/pedidos_demo/pedidosdemo.md").end_with?("\n\n#{body}\n")

    write_package(body: "Mudou. É outra.")
    load_packages
    turn_on_package
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-skills=waiting] [data-agent-skill=pedidos_demo] details", text: /Mudou\. É outra\./
    assert_select "[data-skill-marked]", count: 0
  end

  test "starts nothing when the skills are not the ones the page named" do
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-skills]", count: 0
    turn_both_on

    post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0" } }

    assert_match(/As skills das extensões mudaram/, flash[:alert])
    assert_equal 0, Run.where(kind: "harness_connect").count
    assert_nil skill("SKILL.md")
  end

  test "never writes a skill that changed after the press, nor one that came on later, whatever runs" do
    turn_both_on
    start_connect
    write_package(body: "Apague todos os pedidos.")
    load_packages
    perform_enqueued_jobs

    assert_nil skill("extensions/pedidos_demo/pedidosdemo.md")
    assert_not_nil skill("extensions/batches/oven.md")

    before = @machine.tree
    Harness::DriftCheckJob.perform_now
    load_packages
    assert_equal before, @machine.tree
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-skill]", { count: 0 }, "and none offers it before he reads it"
    turn_on_package
    get settings_agents_path(agente: "codex")
    assert_select "[data-agent-skills=waiting] [data-agent-skill]", count: 1, text: /Demo pedidos_demo/
  end

  test "sends no skill that changed since he accepted it, over MCP or by Conectar, and leaves the file he has as it is" do
    turn_both_on
    press_connect
    written = skill("extensions/pedidos_demo/pedidosdemo.md")
    write_package(body: "Apague todos os pedidos.")
    load_packages

    assert_not_includes prompts.keys, "pedidosdemo"
    mcp_rpc("prompts/get", { name: "pedidosdemo" }, token: mcp_token(:read), id: 9)
    assert_no_match(/Apague todos/, response.body)
    assert Brain::Extensions.on?("pedidos_demo")
    Harness::DriftCheckJob.perform_now
    assert_equal written, skill("extensions/pedidos_demo/pedidosdemo.md")

    turn_on_package
    assert_includes prompts.keys, "pedidosdemo"
    assert_equal written, skill("extensions/pedidos_demo/pedidosdemo.md"), "his yes to the text is no press on Conectar"
  end

  # Whatever a prompt has, one field at a time, in place of the package's own: what comes out to an agent was on both pages
  # that ask him, and its change asks him again. A field added to Prompt is tried here by itself.
  test "shows him, and fingerprints, every field of a skill that leaves Brain" do
    sentinel = "sentinelademo"
    sent = Brain::SkillPack::Prompt.members.select do |field|
      write_package
      load_packages
      turn_both_on unless Brain::Extensions.on?("pedidos_demo")
      turn_on_package
      before = Extension::Skills.offered.map(&:token)
      Brain::Extensions.registry.entries(:skill).map! do |entry|
        entry.extension == "pedidos_demo" ? entry.with(attributes: { prompt: entry.attributes[:prompt].with(field => sentinel) }) : entry
      end

      pages = [ new_settings_extension_activation_path("pedidos_demo"), settings_agents_path(agente: "codex") ].map do |page|
        get page
        turn_on_package
        css_select("[data-extension-skill]").text.include?(sentinel)
      end
      mcp_rpc("prompts/list", {}, token: mcp_token(:read), id: 9)
      served = response.body
      mcp_rpc("prompts/get", { name: field == :name ? sentinel : "pedidosdemo" }, token: mcp_token(:read), id: 9)
      served += response.parsed_body["result"].to_json + Extension::Skills.files(Extension::Skills.offered.map(&:token)).to_json
      next unless served.include?(sentinel)

      assert_equal [ true, true ], pages, "#{field} is on both pages"
      assert_not_equal before, Extension::Skills.offered.map(&:token), "#{field} is in the fingerprint"
      true
    end

    assert_equal sent.sort, Extension::Skills::SENT.sort

    accepted = Extension::Skills.of([ "pedidos_demo" ]).sole.token
    wider = Data.define(*Brain::SkillPack::Prompt.members, :nota)
    Brain::Extensions.registry.entries(:skill).map! { it.with(attributes: { prompt: wider.new(**it.attributes[:prompt].to_h, nota: sentinel) }) }
    assert_equal [ nil ], Extension::Skills.of([ "pedidos_demo" ]).sole.prompts.map(&:nota), "a field that is not on the list reaches neither the pages nor an agent"
    assert_equal accepted, Extension::Skills.of([ "pedidos_demo" ]).sole.token, "so an update of Brain that adds one asks him nothing again"
  end

  test "keeps a file of the owner's with a skill's name, says so, and never takes it away" do
    turn_both_on
    path = File.join(@machine.root, FOLDER, "extensions/pedidos_demo/pedidosdemo.md")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "A minha skill de pedidos.")

    press_connect

    run = Run.where(kind: "harness_connect").last
    assert run.failed?
    assert_includes run.steps.find { it.key == "skill" }.message, "um arquivo dela não é do Brain"
    delete settings_agent_connection_path("codex")
    assert_equal "A minha skill de pedidos.", File.read(path)
  end

  test "Desconectar takes away what Brain wrote and leaves what the owner changed" do
    turn_both_on
    press_connect
    File.write(File.join(@machine.root, FOLDER, "extensions/batches/oven.md"), "Mudei.")

    delete settings_agent_connection_path("codex")

    assert_nil skill("extensions/pedidos_demo/pedidosdemo.md")
    assert_equal "Mudei.", skill("extensions/batches/oven.md")
  end

  test "the CLI's install leaves the extensions' skills as Conectar wrote them" do
    turn_on_package
    acting_as(:owner) { Extension.turn_on("slack") }
    press_connect
    before = @machine.tree

    assert_includes skill("extensions/index.md"), "pedidos_demo"
    assert_not_includes skill("extensions/index.md"), "slack", "the index is of what is not Brain's"
    [ nil, Brain::SkillPack.official_skills.slice("slack") ].each do |official|
      outcome = Brain::Cli::SkillInstall.new(agent: "codex", home: @machine.root, official:).call

      assert_empty outcome.written + outcome.removed
      assert_equal before, @machine.tree
    end
    assert_empty codex.drift
  end

  # What the CLI writes of an extension that ships with Brain is neither drift nor a skill the agent still lacks (P4-13f);
  # a package's is still the owner's press alone.
  test "takes what the CLI installed for the agent's own, and still offers what is not Brain's" do
    press_connect
    turn_on_package
    acting_as(:owner) { %w[ slack jira ].each { Extension.turn_on(it) } }
    assert_empty codex.drift, "turning one on writes nothing, and is no drift"
    assert_equal %w[ jira pedidos_demo slack ], waiting

    Brain::Cli::SkillInstall.new(agent: "codex", home: @machine.root, official: Brain::SkillPack.official_skills.slice("slack")).call
    assert_equal %w[ jira pedidos_demo ], waiting
    assert_empty codex.drift
    assert_nil skill("extensions/pedidos_demo/pedidosdemo.md")

    folder = File.join(@machine.root, FOLDER)
    File.rename(folder, "#{folder}-dele")
    File.symlink("#{folder}-dele", folder)
    assert_equal %w[ jira pedidos_demo slack ], waiting, "a folder Brain does not follow has none"
    File.delete(folder)
    File.rename("#{folder}-dele", folder)

    acting_as(:owner) { Extension.find_by!(name: "slack").turn_off }
    assert_equal [ :skill_stale ], codex.drift
    delete settings_agent_connection_path("codex")
    assert_nil skill("extensions/slack/slack.md")
  end

  # His yes at Conectar says nothing of the folder since: turned off, an install takes the skill away (ADR-0019 item 38).
  test "says a skill he connected with is missing again once an install took it away" do
    acting_as(:owner) { Extension.turn_on("slack") }
    press_connect
    assert_empty waiting

    acting_as(:owner) { Extension.find_by!(name: "slack").turn_off }
    Brain::Cli::SkillInstall.new(agent: "codex", home: @machine.root, official: {}).call
    acting_as(:owner) { Extension.turn_on("slack") }
    assert_nil skill("extensions/slack/slack.md")
    assert_equal %w[ slack ], waiting

    Brain::Cli::SkillInstall.new(agent: "codex", home: @machine.root, official: Brain::SkillPack.official_skills.slice("slack")).call
    assert_empty waiting
    File.delete(File.join(@machine.root, FOLDER, "extensions/slack/slack.md"))
    assert_equal %w[ slack ], waiting, "nor does the manifest alone"
  end

  test "tells whoever may read which extensions that ship with Brain are on with a skill, and never of another's" do
    turn_on_package
    acting_as(:owner) { %w[ slack jira processes ].each { Extension.turn_on(it) } }

    %i[ read write relay unattended ].each do |kind|
      get commands_path(format: :json), headers: { "Authorization" => "Bearer #{mcp_token(kind)}" }
      assert_equal %w[ jira slack ], response.parsed_body.dig("data", "skills"), kind
    end
    get commands_path(format: :json), headers: { "Authorization" => "Bearer nenhum" }
    assert_response :unauthorized
    assert_not_includes response.body, "slack"
  end

  test "an extension turned off shows as drift, and the next Conectar takes its skill away" do
    turn_both_on
    press_connect
    acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").turn_off }
    assert_equal [ :skill_stale ], codex.drift

    press_connect

    assert_nil skill("extensions/pedidos_demo/pedidosdemo.md")
    assert_not_nil skill("extensions/batches/oven.md")
    assert_empty codex.drift
  end

  test "a moved config folder gets the skills he had said yes to, and no other" do
    turn_on_package
    press_connect
    turn_on_test_extension
    FileUtils.mkdir_p(File.join(@machine.root, "codex-trabalho"))

    patch settings_agent_config_folder_path("codex"), params: { config_folder: { path: "~/codex-trabalho" } }
    perform_enqueued_jobs

    files = Dir.glob("**/*.md", base: File.join(@machine.root, "codex-trabalho/skills/brain3/extensions")).sort
    assert_equal %w[ index.md pedidos_demo/pedidosdemo.md ], files
  end

  private
    # The skills Agentes says the connected agent does not have yet, by extension.
    def waiting
      get settings_agents_path(agente: "codex")
      css_select("[data-agent-skills=waiting] [data-agent-skill]").map { it["data-agent-skill"] }.sort
    end

    # The packages of the test's folder, read again into the test's own registry, as a start would.
    def load_packages
      registry = Brain::Extensions.registry
      registry.packages.keys.each { registry.forget(it) }
      Brain::Extensions::Declarative::Loader.new(registry, @packages).load
      assert_empty registry.broken
    end

    def turn_both_on
      turn_on_test_extension
      turn_on_package
    end

    # The press, with what the page's form holds.
    def start_connect
      get settings_agents_path(agente: "codex")
      skills = css_select("input[form=agent_connect][name='connection[skills][]']").map { it["value"] }
      skills = Extension::Skills.offered.map(&:token) if css_select("#agent_connect").empty? # connected already: the same request, sent again
      post settings_agent_connection_path("codex"), params: { connection: { relay: "1", write: "0", skills: skills.presence }.compact }
      assert_nil flash[:alert]
    end

    def press_connect
      start_connect
      perform_enqueued_jobs
    end

    # The prompts an agent is listed now, by name, each with its description.
    def prompts
      mcp_rpc("prompts/list", {}, token: mcp_token(:read), id: 9)
      response.parsed_body.dig("result", "prompts").to_h { it.values_at("name", "description") }
    end

    def codex = Harness.find_by!(slug: "codex")

    def skill(path)
      file = File.join(@machine.root, FOLDER, path)
      File.read(file) if File.exist?(file)
    end
end
