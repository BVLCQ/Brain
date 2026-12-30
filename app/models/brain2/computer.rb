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

  # This Brain as its installer left it here, for its icon and its command: of the owner's home only in an installed Brain, as `home`.
  def instance
    kind = Brain::Platform.current.kind
    Brain::Launcher::Instance.new(env: (Harness.machine.own_home? ? ENV.to_h : {}).merge("BRAIN_DATA_DIR" => Health::Checks.machine.data_dir.to_s), home: home.root,
      host_os: macos? ? "darwin" : "linux", kernel_release: kind == "wsl2" ? "microsoft" : "linux")
  end

  # The icons of the programs he has, where Brain 2 and this Brain put theirs, each with the text that says what it opens (none for a link, or one that does not
  # read) and whether it is this Brain's own.
  def icons
    icon_folders.flat_map { |folder| children(folder).map { File.join(folder, it) } }.map do |path|
      text = icon_text(path)
      name = macos? ? File.basename(path, ".app") : text.to_s[/^Name=(.*)$/, 1].to_s.strip
      { "path" => path, "name" => name, "text" => text, "ours" => text.to_s.include?(macos? ? Brain::Launcher::Icon::BUNDLE_ID : Brain::Launcher::Icon::DESKTOP_MARK) }
    end
  end

  def there?(path) = File.symlink?(path) || File.exist?(path)

  # Moves an icon whole, with all it has, and answers whether it went: macOS may keep one program from another's app, and a disk ends where another begins.
  # Never over something.
  def move(from, to)
    return false if there?(to)

    FileUtils.mkdir_p(File.dirname(to))
    File.rename(from, to)
    [ from, to ].each { Brain2::Aside.disk.dir(File.dirname(it)) }
    true
  rescue SystemCallError
    false
  end

  # Whether another folder of his PATH has a program of that name: one in `~/.local/bin` could shadow it, as the installer says.
  def elsewhere?(path)
    folders = Harness.machine.path.split(File::PATH_SEPARATOR) - [ File.dirname(path) ]
    folders.any? { there?(File.join(it, File.basename(path))) }
  end

  def link(path) = (File.readlink(path) if File.symlink?(path))

  # A command in its place at once, while what is there is still the link that was read (`was`), or nothing.
  def put_script(path, bytes, was:)
    in_place_of(path) do |draft|
      File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o755) { it.write(bytes) }
      File.chmod(0o755, draft)
      raise Refused.new(:command_stays) unless link(path) == was && (was || !there?(path))
    end
  end

  def put_link(path, target) = in_place_of(path) { |draft| File.symlink(target, draft) }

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

    # The system's own folder of apps only for an installed Brain: anywhere else a stand-in inside the scratch home.
    def icon_folders
      if macos? then [ Harness.machine.own_home? ? "/Applications" : home.join("System", "Applications"), home.join("Applications") ]
      else [ Brain::Launcher::Icon.new(instance, runner:).desktop_entry.dirname.to_s, home.join("Desktop") ]
      end
    end

    def children(folder)
      Dir.children(folder).select { it.end_with?(macos? ? ".app" : ".desktop") }.sort
    rescue SystemCallError
      []
    end

    def icon_text(path)
      file = macos? ? File.join(path, "Contents/Info.plist") : path
      File.binread(file, 262_144).force_encoding(Encoding::UTF_8).scrub if File.file?(file) && !File.symlink?(path)
    rescue SystemCallError
      nil
    end

    def in_place_of(path)
      draft = File.join(File.dirname(path), ".#{File.basename(path)}.#{SecureRandom.hex(6)}.tmp")
      yield draft
      File.rename(draft, path)
      Brain2::Aside.disk.dir(File.dirname(path))
    rescue SystemCallError
      raise Refused.new(:command_stays)
    ensure
      File.delete(draft) if there?(draft)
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
