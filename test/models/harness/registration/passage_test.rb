require "test_helper"

# What the switch from Brain 2 does to the text of an agent's config (P9-03b): takes Brain 2's entry out, puts it back where it was, and gives
# Brain's own the other name. Every shape an agent writes, and those Brain leaves alone.
class Harness::Registration::PassageTest < ActiveSupport::TestCase
  FORMATS = Harness::Registration::FORMATS.transform_values { Harness::Registration.const_get(it) }
  MARKED = "# >>> brain: servidor MCP somente-leitura (gerenciado por `brain harness`) >>>\n[mcp_servers.brain]\ncommand = \"/pao/brain\"\nargs = [\"mcp\"]\n# <<< brain <<<\n"

  # Each file has Brain 2's entry among his; Brain 3's own is added by Conectar's code.
  FILES = {
    toml: {
      "marked, in the middle" => "model = \"o4\"\n\n#{MARKED}\n[mcp_servers.forno]\ncommand = \"forno\"\n",
      "marked, last, no newline" => "model = \"o4\"\n#{MARKED.chomp}",
      "by the agent itself, with a table under it" => "[mcp_servers.brain]\ncommand = \"/pao/brain\"\nargs = [\"mcp\"]\n\n[mcp_servers.brain.env]\nBRAIN_HOME = \"/pao\"\n\n# do dono\n[mcp_servers.forno]\ncommand = \"forno\"\n"
    },
    yaml: {
      "first, as Hermes writes it" => "model: qwen # o modelo\nmcp_servers:\n  brain:\n    command: /pao/brain\n    args:\n    - mcp\n    enabled: true\n  forno:\n    command: forno\ndisplay:\n  theme: escuro\n",
      "last, with a comment under it" => "mcp_servers:\n  forno:\n    command: forno\n  brain:\n    command: \"/pao/brain\"\n    args: [mcp]\n\n# do dono\ndisplay: 1\n",
      "alone" => "mcp_servers:\n  brain:\n    command: /pao/brain\n    args: [mcp]\n"
    },
    json: {
      "in the middle" => JSON.pretty_generate("a" => 1.5, "mcpServers" => { "forno" => { "command" => "forno" }, "brain" => { "command" => "/pao/brain", "args" => [ "mcp" ], "env" => { "X" => "é" } }, "padaria" => {} }, "z" => []),
      "alone" => JSON.pretty_generate("mcpServers" => { "brain" => { "command" => "/pao/brain", "args" => [ "mcp" ] } }) + "\n"
    }
  }.freeze

  test "there and back leaves the file byte for byte, whether this Brain is in it or not" do
    each_file do |format, before, what|
      [ before, (format.with(before, server) unless what.include?("no newline")) ].compact.each do |text|
        ours = format.state(text, server) == :present

        left, kept = format.lift(text, "brain")
        assert_nil format.entry(left, "brain"), what
        assert_equal text.scan("# do dono"), left.scan("# do dono"), "#{what}: his comment is not Brain 2's"
        kept = JSON.parse(JSON.generate(kept))
        there = ours ? format.rename(left, "brain3", "brain") : left
        if ours
          assert_equal [ :present, nil ], [ format.state(there, server("brain")), format.entry(there, "brain3") ], what
          there = format.rename(there, "brain", "brain3")
        end
        assert_equal text, format.give_back(there, "brain", kept), what
      end
    end
    assert_equal FILES[:json]["in the middle"], FORMATS[:json].then { |json| json.lift(FILES[:json]["in the middle"], "brain").then { |left, kept| json.give_back(left, "brain", kept) } },
      "with no newline at its end, as Claude Code writes it"
  end

  test "reads of Brain 2's entry what says whose it is" do
    each_file do |format, before, what|
      assert_equal [ "/pao/brain", [ "mcp" ] ], format.entry(before, "brain").values_at("command", "args"), what
      assert_nil format.entry(format.lift(before, "brain").first, "brain"), what
    end
    assert_equal "/pao", FORMATS[:toml].entry(FILES[:toml].values.last, "brain").dig("env", "BRAIN_HOME")
    assert_equal "/pao", FORMATS[:toml].entry("[mcp_servers.brain]\ncommand = \"b\"\nargs = []\nenv = { A = \"1\", BRAIN_HOME = \"/pao\" }\n", "brain").dig("env", "BRAIN_HOME")
  end

  test "goes back to a file that changed meanwhile, and keeps what changed" do
    each_file do |format, before, what|
      left, kept = format.lift(before, "brain")
      more = { FORMATS[:toml] => "#{left.chomp}\n[outra]\nx = 1\n", FORMATS[:yaml] => "nova: 1\n#{left}", FORMATS[:json] => left.sub("{", "{\n\"nova\": 1,") }[format]
      back = format.give_back(more, "brain", kept)

      assert_equal format.entry(before, "brain"), format.entry(back, "brain"), what
      assert_equal more.scan(/nova|outra/), back.scan(/nova|outra/), what
      assert_equal 1, back.scan("/pao/brain").size, what
    end
    assert_equal [ "/pao/brain" ], FILES.keys.map { |key| FORMATS[key].give_back("", "brain", FORMATS[key].lift(FILES[key].values.last, "brain").last).then { |text| FORMATS[key].entry(text, "brain")["command"] } }.uniq
  end

  test "leaves alone what it cannot take whole" do
    { toml: [ "[mcp_servers]\nbrain = { command = \"/pao/brain\", args = [\"mcp\"] }\n", "[mcp_servers]\nbrain.command = \"x\"\n", "mcp_servers.brain.command = \"x\"\n",
        "[mcp_servers.brain]\ncommand = \"x\"\nargs = []\n[outra]\na = 1\n[mcp_servers.brain.env]\nA = \"1\"\n", MARKED.delete_suffix("# <<< brain <<<\n"),
        "[mcp_servers.brain]\ncommand = \"x\"\nargs = [\n  \"mcp\"\n]\n" ],
      yaml: [ "mcp_servers: { brain: { command: x } }\n", "mcp_servers:\n  ? brain\n  : command: x\n" ],
      json: [ "{", "[]", "{\"mcpServers\": []}" ] }.each do |key, texts|
      texts.each { |text| assert_raises(Harness::Refused, text) { FORMATS[key].entry(text, "brain") && FORMATS[key].lift(text, "brain") } }
    end
  end

  test "a name with nothing in it is taken, and what a server does not say is nil" do
    assert_equal [ {}, {} ], [ FORMATS[:json].entry('{"mcpServers": {"brain3": {}, "brain": null}}', "brain"), FORMATS[:yaml].entry("mcp_servers:\n  brain:\n", "brain") ]
    said = FORMATS[:toml].entry("[mcp_servers.brain]\nurl = \"http://127.0.0.1:9\"\n", "brain")
    assert_equal [ nil, nil, {} ], said.values_at("command", "args", "env")
  end

  test "takes a YAML entry out only when the file reads as the same without it" do
    twice = "mcp_servers:\n  brain:\n    command: outro\n  brain:\n    command: /pao/brain\n    args: [mcp]\n"
    assert_equal "/pao/brain", FORMATS[:yaml].entry(twice, "brain")["command"]
    assert_equal :unsupported, assert_raises(Harness::Refused) { FORMATS[:yaml].lift(twice, "brain") }.reason
  end

  test "a text inside a multi-line string is not a table" do
    text = "notas = \"\"\"\n[mcp_servers.brain]\ncommand = \"x\"\n\"\"\"\n"
    assert_nil FORMATS[:toml].entry(text, "brain")
  end

  private
    def each_file = FILES.each { |key, files| files.each { |what, text| yield FORMATS[key], text, "#{key}: #{what}" } }

    def server(name = "brain3")
      Harness::Registration::Server.new(command: "/casa/.local/bin/brain3", url: "http://127.0.0.1:3000", token_file: "/casa/.config/brain/agents/x.token", name:)
    end
end
