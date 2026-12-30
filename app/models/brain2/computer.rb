# This computer, as the switch from Brain 2 reads and changes it (P9-03a, spec/09 §4): the services that start by themselves in the
# owner's home, his crontab and his processes. The home is the harness's (Harness.machine), the owner's own only in an installed Brain, and
# every tool goes through one runner, so a test hands both and proves that nothing else was asked. Which of it is Brain 2's, the extension says.
class Brain2::Computer
  # What the system did not let Brain read or do, by a key of `brain2_switch.failures`.
  class Refused < StandardError
    attr_reader :reason, :name

    def initialize(reason, name: nil)
      @reason, @name = reason, name
      super([ reason, name ].compact.join(": "))
    end
  end

  # How many times a program or a service is looked at while it ends or comes on, and how long between.
  LOOKS, BETWEEN = 25, 0.2
  # `crontab -l` answers this when he has none, and says why only in words.
  NO_CRONTAB = 1

  class_attribute :runner, default: Brain::Launcher::Runner.new
  class_attribute :pause, default: ->(seconds) { sleep seconds }

  def reading = { services:, crontab:, processes: }

  # Every service of his, by name, with its text; none for a link or a file that does not read.
  def services
    names = Dir.children(folder).select { it.match?(macos? ? /\.plist\z/ : /\.(?:service|timer)\z/) }.sort
    names.map { |name| { "name" => name, "text" => text_of(name) } }
  rescue Errno::ENOENT
    []
  rescue SystemCallError
    raise Refused.new(:services_unread)
  end

  def path(name) = File.join(folder, File.basename(name))
  def home = @home ||= Harness.machine.home

  # A system that does not answer is not one that says no.
  def loaded?(name)
    answer = runner.run("launchctl", "print", "#{domain}/#{label(name)}")
    raise Refused.new(:service_unknown, name:) if answer.code.nil?

    answer.ok?
  end

  def unload(name)
    return unless loaded?(name)

    runner.run("launchctl", "bootout", "#{domain}/#{label(name)}", timeout: 30)
    raise Refused.new(:service_stays, name:) unless comes_to_be? { !loaded?(name) }
  end

  # Whether the system has it on now, asked and not taken from the tool's exit code. One it does not take comes on at his next login, as its
  # file is in place.
  def load(name)
    return true if loaded?(name)

    runner.run("launchctl", "bootstrap", domain, path(name), timeout: 30)
    comes_to_be? { loaded?(name) }
  end

  # Empty when he has none, or when this computer has no such program.
  def crontab
    answer = runner.run("crontab", "-l")
    if answer.ok? then answer.out
    elsif answer.code == NO_CRONTAB || !program?("crontab") then ""
    else raise Refused.new(:crontab_unread)
    end
  end

  # Written whole, while it is still what was read, and read back.
  def write_crontab(text, was:)
    raise Refused.new(:crontab_changed) unless crontab == was

    runner.run("crontab", "-", stdin: text, timeout: 60)
    raise Refused.new(:crontab_stays) unless crontab == text
  end

  # His own, the ones no terminal holds among them.
  def processes
    answer = runner.run("ps", "xww", "-o", "pid=,command=")
    raise Refused.new(:processes_unread) unless answer.ok?

    answer.out.scrub.lines.filter_map { |line| line.strip.match(/\A(\d+) (.+)\z/)&.then { { "pid" => it[1].to_i, "command" => it[2] } } }
  end

  # Asks a program to end, and never forces it.
  def close(process)
    runner.run("kill", "-TERM", process["pid"])
    raise Refused.new(:screen_stays) unless comes_to_be? { processes.exclude?(process) }
  end

  private
    def macos? = Brain::Platform.current.kind.in?(%w[ apple_silicon intel_mac ])
    def folder = home.join(*(macos? ? %w[ Library LaunchAgents ] : %w[ .config systemd user ]))
    def label(name) = File.basename(name, ".plist")
    def domain = "gui/#{Process.uid}"

    def text_of(name)
      home.read(path(name))
    rescue Harness::Refused
      nil
    end

    def program?(name) = ENV["PATH"].to_s.split(File::PATH_SEPARATOR).any? { File.executable?(File.join(it, name)) }

    def comes_to_be?
      LOOKS.times do
        return true if yield

        pause.call(BETWEEN)
      end
      yield
    end
end
