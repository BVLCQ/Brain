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
#   it is. An unanswered `docker info` is a running runtime; any other unanswered command succeeds with no output.
#
# `on_run` is called before each answer, so a test can look at the world (the run's journal, the env file) at the moment
# a command runs.
class FakeRuntimeMachine
  Call = Data.define(:argv, :env, :timeout, :stdin, :output) do
    def line = argv.join(" ")
  end

  Result = Memory::Runtime::Machine::Result

  attr_reader :calls, :data_dir, :home, :pauses
  attr_accessor :platform_kind, :files, :busy_ports, :answers, :on_run

  def initialize(platform: "apple_silicon", data_dir: Pathname(Dir.mktmpdir("brain-runtime-")), home: Pathname("/Users/voce-demo"))
    @platform_kind = platform
    @data_dir = data_dir
    @home = home
    @files = Set.new
    @busy_ports = Set.new
    @answers = []
    @calls = []
    @pauses = 0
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

  def lines = calls.map(&:line)

  def commands_matching(pattern) = calls.select { pattern.match?(it.line) }

  private
    def answer_for(call)
      found = answers.find { |pattern, _| pattern.match?(call.line) }
      if found then found.last
      elsif call.line.match?(/ info --format /) then "29.8.2"
      elsif call.line.match?(/ context inspect /) then "unix:///var/run/docker.sock"
      else true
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

# The machine every test starts with (test_helper): the test env runs the installed profile's names (`brain3-memory`,
# 8890), so a test that reaches the runtime without its own fake must never run a command, bind a port or look at this
# computer. It answers the data folder from Saúde's fake, so reading the runtime's state file works, and refuses the
# rest.
class RefusingRuntimeMachine
  class Touched < StandardError; end

  def platform = Brain::Platform.current

  def data_dir = Health::Checks.machine.data_dir

  def home = data_dir.join("home")

  %i[ user exist? executable? which port_free? pause run rename remove_staged ].each do |name|
    define_method(name) { |*, **| raise Touched, "a test reached Memory::Runtime##{name} without a FakeRuntimeMachine" }
  end
end
