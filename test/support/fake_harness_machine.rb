# Stands in for Harness::Machine, as FakeHealthMachine stands in for Saúde's: Configurações › Agentes' tests read and
# write a home of their own, a fresh folder per test, so no test touches this computer's agents or the owner's home.
#
# It keeps the real machine's rules where they matter: the home is a real folder Harness::Home works in, a program runs
# by its absolute path under a deadline. What it does not do is start a process: Testar agora's server answers from
# `answer`, a Proc called with the Call (argv, env, stdin), which by default answers as Brain's `brain3 mcp` does when
# brain_overview succeeds (test/cli/harness_probe_test.rb holds the real one to the same lines).
class FakeHarnessMachine
  Call = Data.define(:argv, :env, :timeout, :stdin, :chdir, :lock)
  Result = Memory::Runtime::Machine::Result
  URL = "http://127.0.0.1:3000".freeze

  attr_reader :root, :calls
  attr_accessor :path, :on_path, :answer

  def self.answer(call_answer)
    lines = [ { jsonrpc: "2.0", id: 1, result: { protocolVersion: "2025-03-26", serverInfo: { name: Brain::Constants::MCP_SERVER_NAME } } }, call_answer ]
    Result.new(ok: true, out: lines.map { "#{JSON.generate(it)}\n" }.join, code: 0, timed_out: false)
  end

  ANSWERED = answer(jsonrpc: "2.0", id: 2, result: { content: [ { type: "text", text: JSON.generate(today: "2026-12-21", counts: { "mine_open" => 0 }) } ] })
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
    File.write(command, "#!/bin/sh\n") unless File.exist?(command)
    File.chmod(0o755, command)
    self
  end

  # The agent's own folder in the home, as an installed agent leaves it: detection then highlights it.
  def install(kind)
    FileUtils.mkdir_p(File.join(root, Harness::Agent.fetch(kind).folder))
    self
  end

  # The agent's program, on a PATH of the home's own: a restricted run (Harness::Restriction) starts it by this path,
  # and never runs it (the answer stands in). Answers the program's path.
  def install_program(kind)
    name = Harness::Agent.fetch(kind).binary
    FileUtils.mkdir_p(File.join(root, "bin"))
    program = File.join(root, "bin", name)
    File.write(program, "#!/bin/sh\n")
    File.chmod(0o755, program)
    self.path = File.join(root, "bin")
    program
  end

  def executable?(path) = File.file?(path) && File.executable?(path)

  def on_path?(_program) = on_path

  def data_dir = Health::Checks.machine.data_dir

  def base_url = URL

  def work_dir
    folder = File.join(work_root, "agents-work", SecureRandom.hex(8))
    FileUtils.mkdir_p(folder)
    Pathname(folder)
  end

  # Removes a working folder `work_dir` made, and nothing else: only a path of that name is ever removed.
  def remove_work_dir(path)
    unless path.to_s.match?(%r{\A#{Regexp.escape(work_root.to_s)}/agents-work/\h{16}\z})
      raise ArgumentError, "not a working folder Brain made: #{path.inspect}"
    end

    FileUtils.rm_rf(path)
  end

  # The working folders Brain made (work_dir), for the boot sweep to judge (Run.remove_finished_work_dirs): only
  # folders of the name Brain gives them, whatever else may sit beside them.
  def work_dirs
    folder = File.join(work_root, "agents-work")
    Dir.children(folder).grep(/\A\h{16}\z/).sort.map { File.join(folder, it) }
  rescue SystemCallError
    []
  end

  def work_root = root

  def environment = { "HOME" => root, "PATH" => "/usr/bin:/bin", "LANG" => "C.UTF-8", "LC_ALL" => "C.UTF-8" }

  def run(argv, env:, timeout:, stdin: nil, chdir: nil, lock: nil)
    argv = argv.map(&:to_s)
    raise ArgumentError, "a command runs by its absolute path: #{argv.first.inspect}" unless argv.first&.start_with?("/")
    raise ArgumentError, "every command has a deadline" unless timeout.is_a?(Numeric) && timeout.positive?
    raise ArgumentError, "an agent runs in a folder of Brain's" if chdir && !chdir.to_s.start_with?(root)

    Call.new(argv:, env: env.dup.freeze, timeout:, stdin:, chdir: chdir&.to_s, lock:).then do |call|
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

# A finished check of the connector: the agent `by` answered with these tools, as its run records it.
module ProbedConnector
  def probed(tools, by: Doors::AgentRun.agent, status: "ok", message: nil)
    tools = tools.map { it.is_a?(Hash) ? it : { "name" => it, "inputs" => [] } }
    Run.create!(kind: "connection_probe", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "connection" => "google", "harness" => by&.id }.compact)
    Connections::Probe.create!(connection: "google", status:, tools:, message:)
  end
end

# An agent connected for real in the test's home: Conectar's live job, run to its end, with the skills its page offers. The fixtures' Claude Code holds
# Conectar's flags alone, with nothing of Brain's on disk, so Saúde reads it as drifted (Harness::Drifting) until a test
# that wants Saúde in order connects it.
module ConnectedAgent
  include ProbedConnector
  include ActiveJob::TestHelper

  URL = "http://127.0.0.1:3000".freeze

  def connect_agent(kind = "claude-code", url: URL)
    @harness_machine.install_cli.install(kind)
    harness = Harness.of(kind)
    acting_as(:owner) { harness.connect(scopes: %w[ read ], url:, skills: Extension::Skills.offered.map(&:token)) }
    perform_enqueued_jobs
    harness.reload.tap { assert it.connected?, "#{kind} did not connect" }
  end
end
