# Stands in for Harness::Machine, as FakeHealthMachine stands in for Saúde's: Configurações › Agentes' tests read and
# write a home of their own, a fresh folder per test, so no test touches this computer's agents or the owner's home.
#
# It keeps the real machine's rules where they matter: the home is a real folder Harness::Home works in, a program runs
# by its absolute path under a deadline. What it does not do is start a process: Testar agora's server answers from
# `answer`, a Proc called with the Call (argv, env, stdin), which by default answers as Brain's `brain3 mcp` does when
# brain_health succeeds (test/cli/harness_probe_test.rb holds the real one to the same lines).
class FakeHarnessMachine
  Call = Data.define(:argv, :env, :timeout, :stdin)
  Result = Memory::Runtime::Machine::Result

  attr_reader :root, :calls
  attr_accessor :path, :on_path, :answer

  def self.answer(call_answer)
    lines = [ { jsonrpc: "2.0", id: 1, result: { protocolVersion: "2025-03-26", serverInfo: { name: Brain::Constants::MCP_SERVER_NAME } } }, call_answer ]
    Result.new(ok: true, out: lines.map { "#{JSON.generate(it)}\n" }.join, code: 0, timed_out: false)
  end

  ANSWERED = answer(jsonrpc: "2.0", id: 2, result: { content: [ { type: "text", text: JSON.generate(ok: true, data: { checks: [] }) } ] })
  UNAUTHORIZED = answer(jsonrpc: "2.0", id: 2, error: { code: -32000, message: "Não autorizado", data: { status: 401 } })
  SILENT = Result.new(ok: false, out: "", code: nil, timed_out: true)

  def initialize
    @root = File.realpath(Dir.mktmpdir("brain-agents-home-"))
    File.chmod(0o755, @root)
    @path = ""
    @on_path = false
    @calls = []
    @answer = ->(_call) { ANSWERED }
  end

  def home = Harness::Home.new(root)

  def own_home? = false

  def command = File.join(root, ".local/bin", Brain::Launcher::Instance::COMMAND)

  # The installer's wrapper, there and executable.
  def install_cli
    FileUtils.mkdir_p(File.dirname(command))
    File.write(command, "#!/bin/sh\n")
    File.chmod(0o755, command)
    self
  end

  # The agent's own folder in the home, as an installed agent leaves it: detection then highlights it.
  def install(kind)
    FileUtils.mkdir_p(File.join(root, Harness::Agent.fetch(kind).folder))
    self
  end

  def executable?(path) = File.file?(path) && File.executable?(path)

  def on_path?(_program) = on_path

  def data_dir = Health::Checks.machine.data_dir

  def environment = { "HOME" => root, "PATH" => "/usr/bin:/bin", "LANG" => "C.UTF-8", "LC_ALL" => "C.UTF-8" }

  def run(argv, env:, timeout:, stdin: nil)
    argv = argv.map(&:to_s)
    raise ArgumentError, "a command runs by its absolute path: #{argv.first.inspect}" unless argv.first&.start_with?("/")
    raise ArgumentError, "every command has a deadline" unless timeout.is_a?(Numeric) && timeout.positive?

    Call.new(argv:, env: env.dup.freeze, timeout:, stdin:).then do |call|
      calls << call
      answer.call(call)
    end
  end

  # Every file and folder under the home, with its bytes and mode: what a test compares before and after.
  def tree
    Dir.glob("**/*", File::FNM_DOTMATCH, base: root).reject { File.basename(it) == "." }.sort.to_h do |relative|
      path = File.join(root, relative)
      [ relative, File.directory?(path) ? :folder : [ File.binread(path), File.stat(path).mode & 0o777 ] ]
    end
  end

  def remove = FileUtils.rm_rf(root)
end

# An agent connected for real in the test's home: Conectar's live job, run to its end. The fixtures' Claude Code holds
# Conectar's flags alone, with nothing of Brain's on disk, so Saúde reads it as drifted (Harness::Drifting) until a test
# that wants Saúde in order connects it.
module ConnectedAgent
  include ActiveJob::TestHelper

  URL = "http://127.0.0.1:3000".freeze

  def connect_agent(kind = "claude-code", url: URL)
    @harness_machine.install_cli.install(kind)
    harness = Harness.of(kind)
    acting_as(:owner) { harness.connect(scopes: %w[ read ], url:) }
    perform_enqueued_jobs
    harness.reload.tap { assert it.connected?, "#{kind} did not connect" }
  end
end
