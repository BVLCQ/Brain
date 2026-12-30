require "test_helper"
require "open3"
require "puma"
require "shellwords"

# The recall hook end to end (P5-06, spec/05 §5, H-05; test_route.py's hook subprocess and silence cases): Conectar
# installs the script and Claude Code's entry in a fake home, and the script, run for real with the agent's stdin shape
# against the app booted on a random port, prints the framed context; with Brain down it prints nothing and exits 0 in
# well under its bound. A shim first on the PATH records curl's arguments, then runs the real curl, so the token is
# proven to be in none of them.
class RecallHookScriptTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # The fake home, with a machine that runs programs for real, as Harness::Machine does (HarnessProbeTest's).
  class RunningMachine < FakeHarnessMachine
    def command = Rails.root.join("bin/brain").to_s

    def environment = { "HOME" => root, "PATH" => ENV["PATH"].to_s, "LANG" => "C.UTF-8", "LC_ALL" => "C.UTF-8" }

    def run(argv, env:, timeout:, stdin: nil)
      super
      Memory::Runtime::Machine.new.run(argv, env:, timeout:, stdin:)
    end
  end

  setup do
    @harness_machine.remove
    Harness.machine = @harness_machine = RunningMachine.new.install("claude-code")
    BrainMcp::Endpoint.reset!
  end

  test "the hook Conectar installed answers the agent's prompt with the framed context, and the token is in no argument" do
    with_server do |url|
      harness = Harness.of("claude-code")
      run = acting_as(:owner) { harness.connect(scopes: %w[ read relay ], url:) }
      perform_enqueued_jobs

      assert run.reload.succeeded?, run.steps.map(&:message).compact.join
      assert harness.reload.hook_installed?
      entry = hook_entry(harness)
      assert_equal [ "command", Harness::Hook::TIMEOUT ], [ entry["type"], entry["timeout"] ]
      @script, @env = script_and_env(entry.fetch("command"))
      assert_equal url, @env["BRAIN_HOOK_URL"]
      assert_equal File.executable?(@script), true
      assert_equal 0o700, File.stat(@script).mode & 0o777
      assert_equal [], harness.reload.drift, "what Conectar wrote reads back as Conectar left it"

      out, err, status = run_hook(envelope("o que está atrasado com voce?"))

      assert status.success?, "stderr: #{err}"
      assert_empty err
      assert_match(/\A\[Brain · contexto lembrado · (\h{12})\] .*^\[Fim do contexto do Brain · \1\]\n\z/m, out)
      assert_includes out, "- [declarado] TASK-0908: Fechar o cardápio de Natal"
      argv = @argv_lines
      assert argv.any?, "the shim saw curl's arguments"
      assert_not_includes argv.join(" "), token_of(harness), "the token reaches curl through a pipe, never an argument"
      assert argv.any? { it.match?(%r{\A@/dev/fd/\d+\z}) }, "the bearer header comes from a pipe, as -H @<fd>"
      assert_equal %w[ -s -f -m 5 ], argv.first(4)
      assert_includes argv, "#{url}/hooks/recall"

      out, err, status = run_hook(envelope("qual a cor preferida do gato do vizinho?"))
      assert status.success?
      assert_empty out + err, "nothing to recall is silence"
    end

    # The port is closed now: Brain is down.
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    out, err, status = run_hook(envelope("o que está atrasado com voce?"))

    assert status.success?
    assert_empty out + err, "the hook never errors into the prompt"
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 6, "well under the bound the script sets itself"
  end

  test "is silent on a prompt Brain refuses, on no token file, and on a body that is not the agent's envelope" do
    with_server do |url|
      harness = Harness.of("claude-code")
      run = acting_as(:owner) { harness.connect(scopes: %w[ read relay ], url:) }
      perform_enqueued_jobs
      assert run.reload.succeeded?
      @script, @env = script_and_env(hook_entry(harness).fetch("command"))

      [ envelope("x" * (Memory::QUESTION_MAX + 1)), "{ not json", "", JSON.generate("prompt" => "") ].each do |body|
        out, err, status = run_hook(body)
        assert status.success?, body[0, 20].inspect
        assert_empty out + err, body[0, 20].inspect
      end

      out, err, status = run_hook(envelope("o que está atrasado?"), env: @env.merge("BRAIN_HOOK_TOKEN_FILE" => "/nao-existe/token"))
      assert status.success?
      assert_empty out + err

      out, err, status = run_hook(envelope("o que está atrasado?"), env: @env.except("BRAIN_HOOK_URL"))
      assert status.success?
      assert_empty out + err

      # Its own pace spent (Paced::PROMPTS): the prompt goes on without the memory, and the agent sees nothing.
      Paced::STORE.increment("rate-limit:recall:#{AccessToken.digest(token_of(harness))}", Paced::PROMPTS, expires_in: Paced::WINDOW)
      out, err, status = run_hook(envelope("o que está atrasado com voce?"))
      assert status.success?
      assert_empty out + err
      Paced::STORE.clear
      assert_includes run_hook(envelope("o que está atrasado com voce?")).first, "TASK-0908"
    end
  end

  test "Desconectar takes the entry and the script away, and the hook then has nothing to run" do
    with_server do |url|
      harness = Harness.of("claude-code")
      run = acting_as(:owner) { harness.connect(scopes: %w[ read relay ], url:) }
      perform_enqueued_jobs
      assert run.reload.succeeded?
      @script, @env = script_and_env(hook_entry(harness).fetch("command"))

      acting_as(:owner) { harness.disconnect }

      assert_not File.exist?(@script), "the script went"
      assert_not File.exist?(File.dirname(@script)), "and its folder, once empty"
      settings = JSON.parse(File.read(File.join(@harness_machine.root, ".claude/settings.json")))
      assert_nil settings["hooks"], "and the entry, with the keys it was alone in"
      assert_empty Dir.glob(".config/brain/hooks", File::FNM_DOTMATCH, base: @harness_machine.root)
    end
  end

  private
    # Claude Code's `UserPromptSubmit` envelope, as the agent hands the hook on stdin.
    def envelope(prompt)
      JSON.generate("session_id" => "9d1a-demo", "transcript_path" => "/Users/heitor-demo/.claude/projects/-pastel/9d1a.jsonl", "cwd" => "/Users/heitor-demo/pastel",
        "hook_event_name" => "UserPromptSubmit", "prompt" => prompt)
    end

    def hook_entry(harness)
      settings = JSON.parse(File.read(harness.agent.settings_path(home: @harness_machine.home)))
      settings.dig("hooks", "UserPromptSubmit").flat_map { it["hooks"] }.find { it["command"].include?(harness.slug) }
    end

    # The script the entry runs, and the environment it gives it, both out of the command as the agent reads it.
    def script_and_env(command)
      words = Shellwords.shellsplit(command)
      [ words.last, words[0...-1].to_h { it.split("=", 2) } ]
    end

    def token_of(harness)
      File.read(File.join(@harness_machine.root, ".config/brain/agents/#{harness.slug}.token")).strip
    end

    # The script run as the agent runs it: by its path, with the entry's environment, stdin the envelope. A shim first
    # on the PATH records curl's arguments and then runs the real curl.
    def run_hook(body, env: nil)
      shim = File.join(Dir.mktmpdir("brain-hook-shim"), "curl")
      real = ENV["PATH"].split(File::PATH_SEPARATOR).filter_map { |folder| candidate = File.join(folder, "curl"); candidate if File.executable?(candidate) }.first
      @argv = File.join(File.dirname(shim), "argv")
      File.write(shim, "#!/bin/sh\nprintf '%s\\n' \"$@\" > #{Shellwords.escape(@argv)}\nexec #{Shellwords.escape(real)} \"$@\"\n")
      File.chmod(0o755, shim)

      Open3.capture3({ "PATH" => "#{File.dirname(shim)}:#{ENV["PATH"]}" }.merge(env || @env), @script, stdin_data: body, unsetenv_others: false, chdir: @harness_machine.root)
    ensure
      @argv_lines = File.readlines(@argv, chomp: true) if @argv && File.exist?(@argv)
      FileUtils.rm_rf(File.dirname(shim)) if shim
    end


    def with_server
      @requests = []
      app = Rails.application
      recorder = ->(env) { @requests << env["PATH_INFO"]; app.call(env) }
      server = Puma::Server.new(recorder)
      server.add_tcp_listener("127.0.0.1", 0)
      server.run
      yield "http://127.0.0.1:#{server.connected_ports.first}"
    ensure
      server&.stop(true)
    end
end
