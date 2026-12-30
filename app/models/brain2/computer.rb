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
  # Whether this computer has a program at all, handed by a test too: a Linux with no `crontab` is one.
  class_attribute :program, default: ->(name) { ENV["PATH"].to_s.split(File::PATH_SEPARATOR).any? { File.executable?(File.join(it, name)) } }

  def reading = { services:, crontab:, processes: }

  # Where an address leads, through every link, or nil when it leads nowhere.
  def real(path)
    File.realpath(path)
  rescue SystemCallError
    nil
  end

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

  # What the system calls the service of these bytes: the Label inside them, whatever its file's name is.
  def label(name, bytes)
    inside = bytes.dup.force_encoding(Encoding::UTF_8).scrub[%r{<key>\s*Label\s*</key>\s*<string>(.*?)</string>}m, 1]
    inside ? CGI.unescapeHTML(inside.strip) : File.basename(name, ".plist")
  end

  # A system that does not answer is not one that says no. `name` is the file's, for him to read.
  def loaded?(name, label)
    answer = runner.run("launchctl", "print", "#{domain}/#{label}")
    raise Refused.new(:service_unknown, name:) if answer.code.nil?

    answer.ok?
  end

  def unload(name, label)
    return unless loaded?(name, label)

    runner.run("launchctl", "bootout", "#{domain}/#{label}", timeout: 30)
    raise Refused.new(:service_stays, name:) unless comes_to_be? { !loaded?(name, label) }
  end

  # Whether the system has it on now, asked and not taken from the tool's exit code. One it does not take comes on at his next login, as its
  # file is in place.
  def load(name, label)
    return true if loaded?(name, label)

    runner.run("launchctl", "bootstrap", domain, path(name), timeout: 30)
    comes_to_be? { loaded?(name, label) }
  end

  # Empty when he has none, or when this computer has no such program.
  def crontab
    answer = runner.run("crontab", "-l")
    if answer.ok? then answer.out
    elsif answer.code == NO_CRONTAB || !program.("crontab") then ""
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

    answer.out.scrub.lines.filter_map { |line| plain(line.strip).match(/\A(\d+) (.+)\z/)&.then { { "pid" => it[1].to_i, "command" => it[2] } } }
  end

  # Asks a program to end, and never forces it: the one of this number and this command, looked at again, as the system gives a number that
  # is free to another program.
  def close(process)
    return if processes.exclude?(process)

    runner.run("kill", "-TERM", process["pid"])
    raise Refused.new(:screen_stays) unless comes_to_be? { processes.exclude?(process) }
  end

  private
    def macos? = Brain::Platform.current.kind.in?(%w[ apple_silicon intel_mac ])
    def folder = home.join(*(macos? ? %w[ Library LaunchAgents ] : %w[ .config systemd user ]))
    def domain = "gui/#{Process.uid}"

    # `ps` with no language of his to print in, as a service has none, spells each byte of an accent (vis(3)): `M-C`, `M^@` or `\240`.
    def plain(line)
      bytes = line.b.gsub(/M-([!-~])|M\^([@-_?])|\\240/n) { ($1 ? $1.ord | 0x80 : $2 ? ($2.ord ^ 0x40) | 0x80 : 0xA0).chr }
      bytes.force_encoding(Encoding::UTF_8).valid_encoding? ? bytes : line
    end

    def text_of(name)
      home.read(path(name))
    rescue Harness::Refused
      nil
    end


    def comes_to_be?
      LOOKS.times do
        return true if yield

        pause.call(BETWEEN)
      end
      yield
    end
end
