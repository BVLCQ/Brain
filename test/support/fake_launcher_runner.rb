# Stands in for Brain::Launcher::Runner, as Brain 2's opener tests faked subprocess.run: nothing reaches a real browser,
# service manager or Windows. The block answers each command: a String is its output, true an empty success, nil or
# false a failure, and a Runner::Result as it is.
class FakeLauncherRunner
  Call = Data.define(:argv, :stdin, :env, :output)

  attr_reader :calls, :spawned

  def initialize(&responder)
    @responder = responder || ->(*) { nil }
    @calls = []
    @spawned = []
  end

  def run(*argv, stdin: nil, env: {}, timeout: 10, output: true)
    argv = argv.map(&:to_s)
    @calls << Call.new(argv:, stdin:, env:, output:)

    case (answer = @responder.call(argv, stdin))
    when Brain::Launcher::Runner::Result then answer
    when nil, false then Brain::Launcher::Runner::Result.failed
    when true then Brain::Launcher::Runner::Result.new(ok: true, out: "", code: 0)
    else Brain::Launcher::Runner::Result.new(ok: true, out: answer.to_s, code: 0)
    end
  end

  def spawn_detached(*argv, **options)
    @spawned << [ argv.map(&:to_s), options ]
    true
  end

  def commands(name) = calls.select { it.argv.first == name }

  # Every command line the launcher ran, to prove a secret never reached one.
  def argv_text = calls.map { it.argv.join(" ") }.join("\n") + spawned.map { it.first.join(" ") }.join("\n")
end
