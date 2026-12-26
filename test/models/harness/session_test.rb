require "test_helper"

# A restricted run of a connected agent Brain starts (spec/07 §4–5, P4-10): it runs in a folder of Brain's that goes once
# it is over, with Brain's config in it, under a deadline, with no shell; what comes back is read for the session and the
# denials; a run that fails or times out fails in plain words. In a fake home (FakeHarnessMachine), whose answer stands in
# for the agent.
class Harness::SessionTest < ActiveSupport::TestCase
  URL = FakeHarnessMachine::URL
  RESULT = {
    "type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d", "is_error" => false,
    "permission_denials" => [
      { "tool_name" => "mcp__github__get_issue", "tool_input" => { "repo" => "forno", "number" => 12 } },
      { "tool_name" => "Bash", "tool_input" => { "command" => "git status --short" } },
      { "tool_name" => "mcp__github__get_issue", "tool_input" => { "repo" => "forno", "number" => 13 } }
    ]
  }.freeze

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
    @harness = harnesses(:claude_code)
  end

  test "runs the agent restricted in a folder of Brain's, with Brain's config there, and reads its session and denials" do
    servers = nil
    @machine.answer = ->(call) do
      config = File.read(File.join(call.chdir, "brain-mcp.json"))
      servers = JSON.parse(config)["mcpServers"].keys
      FakeHarnessMachine::Result.new(ok: true, out: JSON.pretty_generate(RESULT), code: 0, timed_out: false)
    end

    result = Harness::Session.run(@harness, prompt: "Id desta rodada: run-9107.", url: URL, session: RESULT["session_id"])

    assert result.ok
    assert_equal RESULT["session_id"], result.session
    assert_equal [ "mcp__github__get_issue", "Bash" ], result.denials.map(&:tool)
    assert_equal [ nil, "git status --short" ], result.denials.map(&:detail), "the same denial twice is once"
    assert_equal [ "brain3" ], servers, "Brain's server alone in the config of the working folder"
    call = @machine.calls.sole
    assert_equal [ "--resume", RESULT["session_id"] ], call.argv.last(2)
    assert call.argv.first.start_with?("/"), "the program by its absolute path"
    assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_equal Harness::Session::TIMEOUT, call.timeout
    assert call.chdir.start_with?(@machine.root.to_s), "a folder of Brain's"
    assert_not File.exist?(call.chdir), "the working folder goes once the run is over"
    assert_equal @machine.environment, call.env
  end

  test "reads a document printed as one line among others, and nothing from an output that is not the document" do
    lines = [ { type: "system", subtype: "init" }, RESULT ].map { "#{JSON.generate(it)}\n" }.join
    assert_equal RESULT["session_id"], Harness::Session::Output.read(result_with(lines)).session

    [ "", "ok", "{\"type\": \"result\", \"session_id\": 12}", "{\"type\": \"assistant\", \"message\": {}}", "\xff\xfe" ].each do |out|
      parsed = Harness::Session::Output.read(result_with(out))
      assert parsed.ok
      assert_nil parsed.session
      assert_equal [], parsed.denials
    end
    odd = result_with(JSON.generate(RESULT.merge("permission_denials" => [ nil, { "tool_name" => "" }, { "tool_name" => "Bash", "tool_input" => "x" },
      { "tool_name" => "x" * 400 }, { "tool_name" => "Bash", "tool_input" => { "command" => [ "not", "a", "string" ] } } ])))
    assert_equal [ "Bash" ], Harness::Session::Output.read(odd).denials.map(&:tool)
    assert_nil Harness::Session::Output.read(odd).denials.first.detail
    many = result_with(JSON.generate(RESULT.merge("permission_denials" => Array.new(80) { |i| { "tool_name" => "T#{i}" } })))
    assert_equal 50, Harness::Session::Output.read(many).denials.size
  end

  test "carries the agent's answer text whole for the run that asked a question (P6-01a), and nothing for one that didn't" do
    answer = %({"tools": [{"name": "mcp__claude_ai_Google_Drive__create_file", "inputs": ["title"]}]})
    answered = RESULT.merge("result" => answer)
    parsed = Harness::Session::Output.read(result_with(JSON.generate(answered)))

    assert_equal answered["result"], parsed.text
    assert_equal "", Harness::Session::Output.read(result_with(JSON.generate(RESULT))).text, "no answer, no text"
    assert_equal "", Harness::Session::Output.read(result_with("partial output", ok: false, timed_out: true)).text, "a failed run keeps nothing it printed"
  end

  test "fails in plain words when the agent times out or does not exit cleanly, keeping nothing it printed" do
    timed_out = result_with("partial output", ok: false, timed_out: true)
    parsed = Harness::Session::Output.read(timed_out)
    assert_not parsed.ok
    assert parsed.timed_out
    assert_nil parsed.session

    failed = Harness::Session::Output.read(result_with(JSON.generate(RESULT), ok: false, code: 1))
    assert_not failed.ok
    assert_equal 1, failed.exit_code
    assert_equal [], failed.denials, "a failed run grants nothing, whatever it printed"
  end

  test "tells an agent nobody is signed in to, and one over its limit, only from an answer marked as an error" do
    { "Not logged in · Please run /login" => :signed_out, "Claude AI usage limit reached|1766700000" => :over_limit, "You've hit your limit · resets 3pm" => :over_limit,
      "You've hit your weekly limit" => :over_limit, "5-hour limit reached ∙ resets 3pm" => :over_limit, "API Error: 429 rate_limit_error" => :over_limit, "Prompt is too long" => nil }.each do |words, stopped|
      [ true, false ].each do |error|
        out = JSON.generate(type: "result", is_error: error, result: words)
        read = Harness::Session::Output.read(FakeHarnessMachine::Result.new(ok: true, out:, code: 0, timed_out: false))
        assert_equal [ (stopped if error) ], [ read.stopped ], "#{words} #{error}"
      end
    end
  end

  test "refuses before anything runs when the agent is not on this machine or cannot be restricted" do
    @machine.path = ""
    assert_raises(Harness::Refused) { Harness::Session.run(@harness, prompt: "x", url: URL) }
    assert_empty @machine.calls
    assert_empty Dir.glob(File.join(@machine.root, "agents-work", "*")), "the folder goes even when nothing ran"

    cursor = Harness.of("cursor").tap { it.mcp_registered = true }
    @machine.install_program("cursor")
    refused = assert_raises(Harness::Refused) { Harness::Session.run(cursor, prompt: "x", url: URL) }
    assert_equal :cannot_restrict, refused.reason
    assert_empty @machine.calls
  end

  test "the machine removes only a working folder it made" do
    inside = @machine.work_dir
    @machine.remove_work_dir(inside)
    assert_not File.exist?(inside)

    decoy = File.join(@machine.root, "agents-work", "not-made-by-brain")
    FileUtils.mkdir_p(decoy)
    [ @machine.root, File.join(@machine.root, "agents-work"), decoy, File.join(@machine.root, "agents-work", "..", "x" * 16) ].each do |path|
      assert_raises(ArgumentError, path) { @machine.remove_work_dir(path) }
    end
    assert File.directory?(decoy), "nothing else is touched"
    assert File.directory?(@machine.root)
  end

  private
    def result_with(out, ok: true, code: 0, timed_out: false)
      Memory::Runtime::Machine::Result.new(ok:, out:, code:, timed_out:)
    end
end
