# Stands in for Memory::Runtime::Machine, as FakeHealthMachine stands in for Saúde's: the memory runtime's tests read
# this instead of the machine, so no test installs, starts or stops anything on the computer that runs them, and no
# container, LM Studio or port of the owner's is touched.
#
# It keeps the same rules as the real machine, so a call the real one would refuse fails here too: a program by its
# absolute path, a deadline on every command. It records every call (argv, env, deadline, stdin, output) and answers
# each from its world:
#
# - `files`: the paths that exist and run (an installed OrbStack, `docker`, LM Studio's `lms`);
# - `busy_ports`: the loopback ports something else listens on;
# - `answers`: the program's answer per command, by a pattern on the joined argv, the latest given winning: a String is
#   its output, true an empty success, false or nil a failure, a Proc is called with the argv, a Result is returned as
#   it is. An unanswered `docker info` is a running runtime, and an unanswered `docker ps` lists the container of the
#   last `compose up`, or the one the runtime's state names; any other unanswered command succeeds with no output.
#
# `on_run` is called before each answer, so a test can look at the world (the run's journal, the env file) at the moment
# a command runs.
class FakeRuntimeMachine
  Call = Data.define(:argv, :env, :timeout, :stdin, :output) do
    def line = argv.join(" ")
  end

  Result = Memory::Runtime::Machine::Result

  attr_reader :calls, :data_dir, :home, :pauses, :signals, :stopped_pids
  attr_accessor :platform_kind, :files, :busy_ports, :answers, :on_run, :processes, :open_pids_by_path,
    :non_leaders, :stubborn_pids, :on_stop

  def initialize(platform: "apple_silicon", data_dir: Pathname(Dir.mktmpdir("brain-runtime-")), home: Pathname("/Users/voce-demo"))
    @platform_kind = platform
    @data_dir = data_dir
    @home = home
    @files = Set.new
    @busy_ports = Set.new
    @answers = []
    @calls = []
    @pauses = 0
    @processes = []
    @open_pids_by_path = {}
    @non_leaders = []
    @stubborn_pids = []
    @signals = []
    @stopped_pids = []
  end

  # An installed, running runtime with Brain's server healthy and LM Studio serving the model: the world where every
  # step finds its work done.
  def installed!
    if platform.kind.in?(%w[ apple_silicon intel_mac ])
      files.merge [ Memory::Runtime::OrbStack::APP, home.join(".orbstack/bin/docker").to_s, home.join(".orbstack/bin/orb").to_s ]
    else
      files.merge %w[ /usr/bin/docker /usr/bin/pkexec /usr/sbin/usermod /usr/bin/systemctl ]
    end
    files << home.join(".lmstudio/bin/lms").to_s
    self
  end

  # A local decider as its install leaves it (Memory::Runtime::Mlx): the venv's Python, the marker naming the lock and
  # revision in force, and Brain's key in its 0600 file. Nothing is serving until a test stubs its port.
  def decider_installed!(key: DeciderLock::KEY)
    decider = Memory::Runtime::Mlx
    folder = data_dir.join(decider::FOLDER)
    folder.mkpath
    files << folder.join("venv/bin/python").to_s << folder.join("venv/bin/hf").to_s
    folder.join(decider::MARKER).write(JSON.generate(revision: decider::REVISION, lock: decider.lock_digest, model: decider::MODEL))
    folder.join(decider::ENV_FILE).write("#{decider::KEY_VARIABLE}=#{key}\n")
    folder.join(decider::ENV_FILE).chmod(0o600)
    self
  end

  # The answer to commands matching the pattern, over any given before.
  def answer(pattern, with)
    answers.unshift [ pattern, with ]
    self
  end

  def platform = Brain::Platform.new(platform_kind)

  def user = "voce-demo"

  def exist?(path) = files.include?(path.to_s)

  def executable?(path) = files.include?(path.to_s)

  def which(name, path:) = path.split(File::PATH_SEPARATOR).map { File.join(it, name) }.find { files.include?(it) }

  def port_free?(port) = busy_ports.exclude?(port)

  def pause(_seconds) = @pauses += 1

  # A staged app copy takes its name: the path that existed is now the other.
  def rename(from, to)
    raise Errno::ENOENT, from.to_s unless files.delete?(from.to_s)

    files << to.to_s
    renamed << [ from.to_s, to.to_s ]
  end

  def remove_staged(path)
    files.delete(path.to_s)
    removed << path.to_s
  end

  def renamed = @renamed ||= []

  def removed = @removed ||= []

  def run(argv, env:, timeout:, stdin: nil, output: true)
    argv = argv.map(&:to_s)
    raise ArgumentError, "a command runs by its absolute path: #{argv.first.inspect}" unless argv.first&.start_with?("/")
    raise ArgumentError, "every command has a deadline" unless timeout.is_a?(Numeric) && timeout.positive?

    call = Call.new(argv:, env: env.dup.freeze, timeout:, stdin:, output:)
    @calls << call
    on_run&.call(call)
    result_of(answer_for(call), call)
  end

  # A server started to outlive its step (the local decider): recorded with the calls, and answered by `answers` like
  # any command (true unless a test says otherwise). Nothing starts. A spawn that works answers its child, which runs
  # on, or has already exited when the answer is `:exited` (a server that dies as it starts); one that fails, nil.
  def spawn_detached(argv, env:, log:)
    argv = argv.map(&:to_s)
    raise ArgumentError, "a command runs by its absolute path: #{argv.first.inspect}" unless argv.first&.start_with?("/")

    call = Call.new(argv:, env: env.dup.freeze, timeout: nil, stdin: nil, output: log.to_s)
    @calls << call
    on_run&.call(call)
    answer = answer_for(call)
    answer = answer.call(call.argv) if answer.is_a?(Proc)
    if answer == :exited then Child.new(alive: false)
    elsif result_of(answer, call).ok? then Child.new(alive: true)
    end
  end

  Child = Data.define(:alive) do
    def alive? = alive
  end

  # Whether a process holds the flock on the file, asked of the real file: the data folder is a temporary one, so a
  # test holds a lock as a server would (Memory::Runtime::Machine#lock_held?).
  def lock_held?(path) = Memory::Runtime::Machine.new.lock_held?(path)

  # The world a stop reads (P5-10c, ADR-0028): `processes` answers what the kernel names now (a Proc is asked at
  # each read, so a test can change the world between the two reads a stop makes); `open_pids` says who has a file
  # open; a pid in `non_leaders` does not lead its group. `stop_group!` records its signals and, unless the pid is
  # stubborn, tells `on_stop` — the test that held the lock lets it go there, as a dying server would.
  def processes
    world = @processes.is_a?(Proc) ? @processes.call : @processes
    Array(world)
  end

  def open_pids(path) = Array(@open_pids_by_path[path.to_s])

  def group_leader?(pid) = Array(@non_leaders).exclude?(pid)

  def stop_group!(pid, grace: nil)
    @signals << [ pid, "TERM" ]
    if Array(@stubborn_pids).include?(pid)
      @signals << [ pid, "KILL" ]
    else
      @stopped_pids << pid
      on_stop&.call(pid)
    end
  end

  def lines = calls.map(&:line)

  def commands_matching(pattern) = calls.select { pattern.match?(it.line) }

  private
    def answer_for(call)
      found = answers.find { |pattern, _| pattern.match?(call.line) }
      if found then found.last
      elsif call.line.match?(/ info --format /) then "29.8.2"
      elsif call.line.match?(/ context inspect /) then "unix:///var/run/docker.sock"
      elsif call.line.match?(/docker ps /) then container.join("\t")
      else true
      end
    end

    def container
      state = Memory::Runtime::State.new(data_dir)
      if (made = commands_matching(/ compose .* up /).last)
        [ made.env["BRAIN_HINDSIGHT_IMAGE"], made.env["BRAIN_HINDSIGHT_DATA_VOLUME"] || "brain3-memory_brain3-hindsight-data" ]
      elsif state.image
        [ state.image, state.volumes ? "brain3-memory-data-#{state.volumes}" : "brain3-memory_brain3-hindsight-data" ]
      else
        []
      end
    end

    def result_of(answer, call)
      case answer
      when Result then answer
      when Proc then result_of(answer.call(call.argv), call)
      when true then Result.new(ok: true, out: "", code: 0, timed_out: false)
      when nil, false then Result.new(ok: false, out: "", code: 1, timed_out: false)
      else Result.new(ok: true, out: answer.to_s, code: 0, timed_out: false)
      end
    end
end

# The local decider's lock as a reviewed one would be (Memory::Runtime::Mlx.lock_file): the lock in the repository pins
# no package until the owner's real-machine run, so the tests that install or choose the local decider pin their own.
# The lock goes back to the repository's after each test.
module DeciderLock
  extend ActiveSupport::Concern

  LINES = [ "mlx-lm==0.32.2 --hash=sha256:#{"a" * 64}", "huggingface-hub==1.2.0 --hash=sha256:#{"b" * 64} --hash=sha256:#{"c" * 64}" ].freeze
  KEY = "bdk_chave-do-decisor-demo-0004"

  included do
    teardown do
      Memory::Runtime::Mlx.lock_file = Memory::Runtime::Mlx::LOCK
      FileUtils.rm_rf(@decider_lock_dir) if @decider_lock_dir
    end
  end

  def pin_decider_lock(*lines)
    @decider_lock_dir ||= Pathname(Dir.mktmpdir("brain-decider-lock-"))
    @decider_lock_dir.join("requirements.lock").tap do |lock|
      lock.write("# a reviewed lock, for the tests\n#{(lines.presence || LINES).join("\n")}\n")
      Memory::Runtime::Mlx.lock_file = lock
    end
  end
end

# The machine every test starts with (test_helper): the test env runs the installed profile's names (`brain3-memory`,
# 8890), so a test that reaches the runtime without its own fake must never run a command, bind a port or look at this
# computer. It answers the data folder from Saúde's fake, so reading the runtime's state file works, and refuses the
# rest.
class RefusingRuntimeMachine
  class Touched < StandardError; end

  def platform = Brain::Platform.current

  def data_dir = Health::Checks.machine.data_dir

  def home = data_dir.join("home")

  %i[ user exist? executable? which port_free? pause run spawn_detached lock_held? rename remove_staged ].each do |name|
    define_method(name) { |*, **| raise Touched, "a test reached Memory::Runtime##{name} without a FakeRuntimeMachine" }
  end
end

# The tests that run the watch — a round's Serviços step, a restore's closing, the watch itself, and a page's button
# that starts a round (a system test, which reaches the watch through a route and names none of it) — take this quiet
# fake: the look asks the local decider's lock even with memory off (P5-10c), and the refusing machine stops every
# test that reaches it. The fake answers the probe (a file nobody holds) and runs nothing; the refusing machine
# comes back after each test.
module QuietWatchMachine
  extend ActiveSupport::Concern

  included do
    setup { Memory::Runtime.machine = FakeRuntimeMachine.new }

    teardown do
      machine = Memory::Runtime.machine
      FileUtils.rm_rf(machine.data_dir) if machine.is_a?(FakeRuntimeMachine)
      Memory::Runtime.machine = RefusingRuntimeMachine.new
    end
  end
end
