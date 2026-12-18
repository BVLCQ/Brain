require "test_helper"

# The server Brain registers (spec/07 §6): the wrapper by its absolute path, this Brain's loopback address and the token
# file, all of which go into an agent's config as text, so each is judged first.
class Harness::ServerTest < ActiveSupport::TestCase
  test "runs the CLI's MCP bridge with this Brain's address and the token file, never the token" do
    server = build

    assert_equal [ "mcp", "--url", "http://127.0.0.1:8790", "--token-file", "/home/voce/.config/brain/agents/hermes.token" ], server.args
    assert_equal({ "type" => "stdio", "command" => "/home/voce/.local/bin/brain3", "args" => server.args }, server.entry)
    assert_equal({ "command" => "/home/voce/.local/bin/brain3", "args" => server.args }, server.entry(type: false))
  end

  test "takes a loopback address only, plain HTTP, with a port and nothing else" do
    [ "http://localhost:3000", "http://[::1]:3000", "http://127.0.0.1:3000/" ].each { assert build(url: it) }

    [
      "https://127.0.0.1:8790", "http://0.0.0.0:8790", "http://exemplo.com.br:8790", "http://voce@127.0.0.1:8790",
      "http://127.0.0.1:8790/mcp", "http://127.0.0.1:8790?x=1", "ftp://127.0.0.1:8790", "127.0.0.1:8790", "", "http://127.0.0.1:8790 x", "http://127.0.0.1", "http://localhost/"
    ].each do |url|
      assert_equal :server, assert_raises(Harness::Refused, url) { build(url:) }.reason, url
    end
  end

  test "takes absolute paths with no control characters, separators or bidirectional marks" do
    assert build(command: "/home/você/.local/bin/brain3")

    [ "brain3", "./brain3", "", "/x/brain3\n", "/x/ brain3", "/x/\u0085brain3", "/x/‮brain3", "/x/#{"a" * 1024}" ].each do |command|
      assert_raises(Harness::Refused, command.inspect) { build(command:) }
      assert_raises(Harness::Refused, command.inspect) { build(token_file: command) }
    end
  end

  test "knows its own entry by the token file it reads, even after it changed" do
    server = build

    assert server.ours?(server.entry.merge("args" => [ "mcp", "--url", "http://127.0.0.1:1", "--token-file", server.token_file ]))
    assert_not server.ours?({ "command" => "/opt/brain2/brain", "args" => [ "mcp" ] })
    assert_not server.ours?({ "url" => "http://127.0.0.1:8790/mcp" })
    assert_not server.ours?("brain3")
    assert_not server.ours?({ "args" => [ "--token-file", server.token_file ] }), "it runs the bridge"
  end

  private
    def build(command: "/home/voce/.local/bin/brain3", url: "http://127.0.0.1:8790", token_file: "/home/voce/.config/brain/agents/hermes.token")
      Harness::Registration::Server.new(command:, url:, token_file:)
    end
end
