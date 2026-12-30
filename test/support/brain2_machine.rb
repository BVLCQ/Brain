# A computer where a Brain 2 is installed, for the switch (P9-03a): a scratch home with its routines, a crontab and a process list
# in memory, and the system's tools that change them, by the shapes docs/reference/v2 gives. Nothing here reaches this computer's:
# a command it does not know fails the test.
class FakeBrain2Machine
  PREFIX = "com.segundo-cerebro"

  attr_reader :calls, :loaded, :processes
  attr_accessor :crontab, :refuse, :deaf, :stubborn, :heir, :before, :code

  def initialize(home:, brain2:)
    @home, @brain2 = Pathname(home), Pathname(brain2)
    @calls, @loaded, @processes, @refuse, @deaf = [], Set.new, {}, [], []
    @crontab = nil
  end

  def agents = @home.join("Library/LaunchAgents")

  def install(name, text = plist(name), mode: 0o644, load: true)
    agents.mkpath
    agents.join("#{name}.plist").tap { it.write(text); it.chmod(mode) }.tap { @loaded << label_in(it) if load }
  end

  def install_all
    install "#{PREFIX}.nightly.padaria-0a1b2c3d"
    install "#{PREFIX}.idle", mode: 0o600
    install "#{PREFIX}.watchdog", load: false
    open_bridge
  end

  def plist(label, folder: @brain2)
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <plist version="1.0"><dict><key>Label</key><string>#{label}</string>
      <key>ProgramArguments</key><array><string>#{CGI.escapeHTML(folder.join("brain").to_s)}</string><string>nightly</string></array>
      <key>WorkingDirectory</key><string>#{CGI.escapeHTML(folder.to_s)}</string></dict></plist>
    XML
  end

  def line(folder = @brain2) = "0 9 * * * cd #{folder} && PATH=/usr/bin:/bin ./brain nightly >> vault/logs/cron.log 2>&1 # segundo-cerebro nightly"

  def open_bridge(pid: 4242, command: "/usr/bin/python3 #{@brain2}/brain serve --port 8787") = @processes[pid] = command

  # Whether everything of Brain 2 runs, or stands, as `install_all` left it.
  def picture = { files: agents.glob("*").to_h { [ it.basename.to_s, [ it.binread, it.stat.mode ] ] }, loaded: loaded.to_set.dup, crontab: }

  # `before` is called before each command, as a power cut would come.
  def run(*argv, stdin: nil, **)
    argv = argv.map(&:to_s)
    @calls << argv
    before&.call
    serve(argv, stdin)
  end

  private
    # The system knows a service by the Label inside its file, and not by the file's name.
    def label_in(file) = file.binread.scrub[%r{<key>Label</key><string>(.*?)</string>}, 1] || file.basename(".plist").to_s

    def serve(argv, stdin)
      return answer(false, "", code == :none ? nil : code || 1) if refuse.any? { it.match?(argv.join(" ")) }

      return answer(true) if deaf.any? { it.match?(argv.join(" ")) } # it says done, and did nothing

      case argv
      in [ "launchctl", "print", %r{\Agui/\d+/(.+)\z} ] then answer(loaded.include?($1))
      in [ "launchctl", "bootout", %r{\Agui/\d+/(.+)\z} ] then answer(loaded.delete?($1).present?)
      in [ "launchctl", "bootstrap", %r{\Agui/\d+\z}, path ] then answer(File.file?(path) && loaded.add?(label_in(Pathname(path))).present?)
      in [ "crontab", "-l" ] then crontab ? answer(true, crontab) : answer(false, "", 1)
      in [ "crontab", "-" ] then @crontab = stdin; answer(true)
      in [ "ps", "xww", "-o", "pid=,command=" ] then answer(true, processes.map { |pid, command| "#{pid.to_s.rjust(5)} #{command}\n" }.join)
      in [ "kill", "-TERM", pid ] then (heir ? processes[pid.to_i] = heir : processes.delete(pid.to_i)) unless stubborn; answer(true)
      end
    end

    def answer(ok, out = "", code = ok ? 0 : 3) = Brain::Launcher::Runner::Result.new(ok:, out:, code:)
end
