require "test_helper"

# Brain's MCP server in an agent's config (spec/07 §6): what Brain refuses to write, and how it reads a registration
# back. Every refusal leaves the file byte for byte as it was. Always in a fake home.
class Harness::RegistrationTest < ActiveSupport::TestCase
  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-registration-home"))
    @outside = File.realpath(Dir.mktmpdir("brain-registration-outside"))
    @home = Harness::Home.new(@dir)
  end

  teardown { FileUtils.rm_rf([ @dir, @outside ]) }

  test "refuses a brain3 server that is not Brain's, in every format, and writes nothing" do
    {
      "claude-code" => [ ".claude.json", JSON.generate("mcpServers" => { "brain3" => { "command" => "/outro/brain3", "args" => [ "mcp" ] } }) ],
      "cursor" => [ ".cursor/mcp.json", JSON.generate("mcpServers" => { "brain3" => { "url" => "http://127.0.0.1:9/mcp" } }) ],
      "codex" => [ ".codex/config.toml", "[mcp_servers]\nbrain3 = { command = \"/outro/brain3\" }\n" ],
      "hermes" => [ ".hermes/config.yaml", "mcp_servers:\n  brain3:\n    command: /outro/brain3\n" ]
    }.each do |kind, (relative, content)|
      path = seed(relative, content)

      assert_equal :foreign, registration(kind).state(server(kind)), kind
      assert_refused(:foreign, kind) { registration(kind).register(server(kind)) }
      assert_equal :foreign, registration(kind).unregister(server(kind)), kind
      assert_equal content, File.read(path), kind
    end
  end

  test "finds a foreign brain3 table in TOML however it is spelled" do
    [
      "[mcp_servers.brain3]\ncommand = \"x\"\n", "[ mcp_servers . \"brain3\" ]\ncommand = \"x\"\n",
      "[mcp_servers.'brain3'.env]\nA = \"1\"\n", "[mcp_servers]\n\"brain3\".command = \"x\"\n",
      "[mcp_servers]\nforno = { command = \"y\" }\nbrain3 = { command = \"x\" }\n"
    ].each do |content|
      seed(".codex/config.toml", content)
      assert_equal :foreign, registration("codex").state(server("codex")), content
    end

    [ "[mcp_servers.brain3x]\ncommand = \"x\"\n", "[outro]\nbrain3 = 1\n", "notes = \"\"\"\n[mcp_servers.brain3]\n\"\"\"\n" ].each do |content|
      seed(".codex/config.toml", content)
      assert_equal :missing, registration("codex").state(server("codex")), content
    end
  end

  test "leaves alone the shapes it does not edit: a root mcp_servers value in TOML, a flow mapping or a list in YAML" do
    {
      "codex" => [ ".codex/config.toml", [ "mcp_servers = { forno = { command = \"y\" } }\n", "mcp_servers.forno.command = \"y\"\n" ] ],
      "hermes" => [ ".hermes/config.yaml", [ "mcp_servers: {}\n", "mcp_servers: { forno: { command: y } }\n", "mcp_servers:\n  - forno\n", "- lista\n" ] ],
      "cursor" => [ ".cursor/mcp.json", [ "[]", JSON.generate("mcpServers" => [ "forno" ]) ] ]
    }.each do |kind, (relative, contents)|
      contents.each do |content|
        path = seed(relative, content)
        assert_refused(:unsupported, kind) { registration(kind).register(server(kind)) }
        assert_equal content, File.read(path)
      end
    end
  end

  test "refuses a file that does not parse, or is not UTF-8" do
    {
      ".claude.json" => [ "claude-code", "{ \"mcpServers\": " ], ".hermes/config.yaml" => [ "hermes", "mcp_servers: [\n  : :\n" ],
      ".cursor/mcp.json" => [ "cursor", "{\"a\": \"\xFF\"}".b ]
    }.each do |relative, (kind, content)|
      path = seed(relative, content)
      assert_refused(:unparseable, kind) { registration(kind).register(server(kind)) }
      assert_equal content.b, File.binread(path)
    end
  end

  test "refuses YAML with aliases or tags it does not read" do
    [ "base: &b\n  a: 1\nmcp_servers:\n  forno: *b\n", "mcp_servers:\n  forno: !ruby/object:Object {}\n" ].each do |content|
      path = seed(".hermes/config.yaml", content)
      assert_refused(:unparseable, "hermes") { registration("hermes").register(server("hermes")) }
      assert_equal content, File.read(path)
    end
  end

  test "refuses a block someone cut in half or doubled, and never guesses where it ends" do
    open, close = Harness::Registration::Block::OPEN, Harness::Registration::Block::CLOSE
    [ "#{open}\n[mcp_servers.brain3]\n", "#{close}\n#{open}\n", "#{open}\n#{close}\n#{open}\n#{close}\n" ].each do |content|
      path = seed(".codex/config.toml", content)
      assert_refused(:damaged, "codex") { registration("codex").register(server("codex")) }
      assert_refused(:damaged, "codex") { registration("codex").unregister(server("codex")) }
      assert_equal content, File.read(path)
    end
  end

  test "reads Brain's own server, edited since or pointing elsewhere, as changed, and Conectar writes it again" do
    registration("hermes").register(server("hermes"))
    path = registration("hermes").path
    File.write(path, File.read(path).sub("127.0.0.1:3000", "127.0.0.1:3999"))
    assert_equal :changed, registration("hermes").state(server("hermes"))

    assert_equal :written, registration("hermes").register(server("hermes"))
    assert_equal :present, registration("hermes").state(server("hermes"))
    assert_equal 1, File.read(path).scan(Harness::Registration::Block::OPEN).size

    registration("claude-code").register(server("claude-code"))
    data = JSON.parse(File.read(registration("claude-code").path))
    data["mcpServers"]["brain3"]["args"][2] = "http://127.0.0.1:3999"
    File.write(registration("claude-code").path, JSON.generate(data))
    assert_equal :changed, registration("claude-code").state(server("claude-code"))
    assert_equal :removed, registration("claude-code").unregister(server("claude-code"))
    assert_equal({ "mcpServers" => {} }, JSON.parse(File.read(registration("claude-code").path)), "a config file is never deleted (pitfall 19)")
  end

  test "adds the YAML block with its own mcp_servers when the file has none, and takes it away whole" do
    content = "model: qwen3-8b # o modelo\n"
    path = seed(".hermes/config.yaml", content)

    registration("hermes").register(server("hermes"))
    text = File.read(path)
    assert text.start_with?(content)
    assert_equal "qwen3-8b", Psych.safe_load(text)["model"]
    assert_equal :present, registration("hermes").state(server("hermes"))

    registration("hermes").unregister(server("hermes"))
    assert_equal content, File.read(path)
  end

  test "puts the YAML block under an empty mcp_servers, and leaves it empty again" do
    content = "mcp_servers:\nmodel: qwen3-8b\n"
    path = seed(".hermes/config.yaml", content)

    registration("hermes").register(server("hermes"))
    assert_equal %w[ brain3 ], Psych.safe_load(File.read(path))["mcp_servers"].keys
    assert_equal "qwen3-8b", Psych.safe_load(File.read(path))["model"]

    registration("hermes").unregister(server("hermes"))
    assert_equal content, File.read(path)
  end

  test "refuses to take its YAML block away when the owner put servers of his own under its mcp_servers" do
    registration("hermes").register(server("hermes"))
    path = registration("hermes").path
    File.write(path, File.read(path) + "  forno:\n    command: forno-mcp\n")
    before = File.read(path)

    assert_refused(:unsupported, "hermes") { registration("hermes").unregister(server("hermes")) }
    assert_equal before, File.read(path)
  end

  test "refuses to write a changed YAML registration again when that would move a server of the owner's out of mcp_servers" do
    registration("hermes").register(server("hermes"))
    path = registration("hermes").path
    content = "display:\n  theme: escuro\n" + File.read(path).sub("127.0.0.1:3000", "127.0.0.1:3999") + "  forno:\n    command: forno-mcp\n"
    File.write(path, content)
    assert_equal %w[ brain3 forno ], Psych.safe_load(content)["mcp_servers"].keys.sort

    assert_refused(:unsupported, "hermes") { registration("hermes").register(server("hermes")) }
    assert_equal content, File.read(path)
  end

  test "refuses a YAML file whose second root mcp_servers would hide Brain's server" do
    content = "mcp_servers:\n  forno:\n    command: y\nmodel: x\nmcp_servers:\n  outro:\n    command: z\n"
    path = seed(".hermes/config.yaml", content)

    assert_refused(:unsupported, "hermes") { registration("hermes").register(server("hermes")) }
    assert_equal content, File.read(path)
  end

  test "refuses a TOML block that holds a table or key of the owner's, and never removes it" do
    registration("codex").register(server("codex"))
    path = registration("codex").path
    block = File.read(path)
    [
      block.sub(Harness::Registration::Block::CLOSE, "[projects.\"/forno\"]\ntrust_level = \"trusted\"\n#{Harness::Registration::Block::CLOSE}"),
      block.sub("[mcp_servers.brain3]\n", "model = \"o4\"\n[mcp_servers.brain3]\n"),
      block + "model = \"o4\"\n"
    ].each do |content|
      File.write(path, content)

      assert_refused(:damaged, "codex") { registration("codex").register(server("codex")) }
      assert_refused(:damaged, "codex") { registration("codex").unregister(server("codex")) }
      assert_equal content, File.read(path)
    end
  end

  test "reads another harness's block in the same TOML or YAML file as foreign, and neither re-points nor removes it" do
    { "codex" => "codex-trabalho", "hermes" => "hermes-trabalho" }.each do |kind, other|
      other_server = Harness::Registration::Server.new(command: File.join(@dir, ".local/bin/brain3"), url: "http://127.0.0.1:3000",
        token_file: Harness::TokenFile.new(slug: other, home: @home).path)
      registration(kind).register(other_server)
      content = File.read(registration(kind).path)

      assert_equal :foreign, registration(kind).state(server(kind)), kind
      assert_refused(:foreign, kind) { registration(kind).register(server(kind)) }
      assert_equal :foreign, registration(kind).unregister(server(kind)), kind
      assert_equal content, File.read(registration(kind).path), kind
    end
  end

  test "keeps an owner's empty mcpServers and the file itself after Conectar and Desconectar" do
    content = JSON.pretty_generate("mcpServers" => {}) + "\n"
    path = seed(".cursor/mcp.json", content)

    registration("cursor").register(server("cursor"))
    assert_equal :removed, registration("cursor").unregister(server("cursor"))
    assert_equal content, File.read(path)
  end

  test "refuses JSON it cannot write back, such as a number past a float's range" do
    content = "{\"limite\": 1e400}"
    path = seed(".claude.json", content)

    assert_refused(:unsupported, "claude-code") { registration("claude-code").register(server("claude-code")) }
    assert_equal content, File.read(path)
  end

  test "ends a TOML file that had no last newline before the block" do
    path = seed(".codex/config.toml", "model = \"o4-mini\"")

    registration("codex").register(server("codex"))
    assert File.read(path).start_with?("model = \"o4-mini\"\n#{Harness::Registration::Block::OPEN}\n[mcp_servers.brain3]\n")
  end

  test "writes nothing when the agent rewrote its config while Brain was writing it" do
    path = seed(".claude.json", JSON.generate("numStartups" => 1))
    home = Harness::Home.new(@dir)
    home.define_singleton_method(:read) { |file| super(file).tap { File.write(path, JSON.generate("numStartups" => 2)) if file == path } }

    assert_refused(:changed_meanwhile, "claude-code") { Harness::Agent.fetch("claude-code").registration(home:).register(server("claude-code")) }
    assert_equal JSON.generate("numStartups" => 2), File.read(path), "the agent's own write stands"
    assert_empty Dir.glob("#{@dir}/.*.tmp", File::FNM_DOTMATCH)
  end

  test "refuses a config that is a link, or under a folder that leads out of the home, and writes nothing there" do
    File.write(File.join(@outside, "mcp.json"), "{}")
    FileUtils.mkdir_p(File.join(@dir, ".cursor"))
    File.symlink(File.join(@outside, "mcp.json"), File.join(@dir, ".cursor/mcp.json"))
    assert_refused(:link, "cursor") { registration("cursor").register(server("cursor")) }
    assert_equal "{}", File.read(File.join(@outside, "mcp.json"))

    File.symlink(@outside, File.join(@dir, ".codex"))
    assert_refused(:outside_home, "codex") { registration("codex").register(server("codex")) }
    assert_equal [ "mcp.json" ], Dir.children(@outside)
  end

  private
    def registration(kind)
      Harness::Agent.fetch(kind).registration(home: @home)
    end

    def server(kind)
      Harness::Registration::Server.new(command: File.join(@dir, ".local/bin/brain3"), url: "http://127.0.0.1:3000",
        token_file: Harness::TokenFile.new(slug: kind, home: @home).path)
    end

    def seed(relative, content)
      File.join(@dir, relative).tap do |path|
        FileUtils.mkdir_p(File.dirname(path))
        File.binwrite(path, content)
      end
    end

    def assert_refused(reason, message = nil, &block)
      refused = assert_raises(Harness::Refused, message, &block)
      assert_equal reason, refused.reason, message
      assert refused.path.present?, "a refusal names the file"
    end
end
