# A computer where a Brain 2 is installed, for the switch (P9-03a): a scratch home with its routines, a crontab and a process list
# in memory, and the system's tools that change them, by the shapes docs/reference/v2 gives. Nothing here reaches this computer's:
# a command it does not know fails the test.
class FakeBrain2Machine
  PREFIX = "com.segundo-cerebro"
  # The hidden draft of a file that a kill left beside it (Harness::Home): nothing reads it.
  DRAFT = %r{/\.[^/]+\.\h{12}\.tmp\z}

  attr_reader :calls, :loaded, :processes, :desktop, :windows_apps
  attr_accessor :crontab, :refuse, :deaf, :stubborn, :heir, :before, :code

  def initialize(home:, brain2:)
    @home, @brain2 = Pathname(home), Pathname(brain2)
    @calls, @loaded, @processes, @refuse, @deaf = [], Set.new, {}, [], []
    @crontab = nil
    # Under WSL2, what the Windows desktop has, each shortcut with what it says of itself, and the names of the windows that a browser installed.
    @desktop, @windows_apps = {}, []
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

  # This Brain as its installer leaves it on a Mac: its command, its icon and the window's address (P9-03c). And Brain 2's own: its icon among the system's
  # apps, and the link that its command is.
  def install_names(brain = instance)
    @home.join(".local/bin").mkpath
    brain.command_path.write("#!/bin/sh\n# brain3-command: the installed Brain\nBRAIN_DATA_DIR='#{brain.data_dir}'\n")
    brain.command_path.chmod(0o755)
    Brain::Launcher::Icon.new(brain, runner: self).install
    Brain::Launcher::StartLink.new(brain, runner: self).register
    install_icon
    brain.short_command_path.make_symlink(@brain2.join("brain"))
    @calls.clear
  end

  def instance(os = "darwin") = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => Health::Checks.machine.data_dir.to_s }, home: @home, host_os: os, kernel_release: "")
  def apps = @home.join("System/Applications")

  # A Mac icon as `brain app install` writes it, of this Brain 2 or of another folder; `id` nil for one of no Brain.
  def install_icon(name = "Brain", folder: @brain2, id: "app.segundo-cerebro.painel", into: apps)
    contents = into.join("#{name}.app/Contents").tap(&:mkpath)
    contents.join("Info.plist").write(<<~XML)
      <?xml version="1.0" encoding="UTF-8"?>
      <plist version="1.0"><dict><key>CFBundleIdentifier</key>
      <string>#{id || "com.exemplo.brain"}</string>
      <key>SegundoCerebroHome</key>
      <string>#{CGI.escapeHTML(folder.to_s)}</string></dict></plist>
    XML
    contents.join("MacOS").tap(&:mkpath).join("Brain").tap { it.write("#!/bin/sh\n"); it.chmod(0o755) }
    contents.dirname
  end

  # The window of this Brain that a browser installed: Chrome's app says its address, and Safari's only its own mark and the name.
  def install_window(browser = :chrome, name: "Brain 3")
    into = @home.join("Applications").then { browser == :chrome ? it.join("Chrome Apps.localized") : it }
    says = browser == :chrome ? { "CrAppModeShortcutURL" => "#{instance.base_url}/" } : { "CFBundleIdentifier" => "com.apple.Safari.WebApp.1234", "CFBundleName" => name }
    into.join("#{name}.app/Contents").tap(&:mkpath).join("Info.plist").write("<plist><dict>#{says.map { |key, value| "<key>#{key}</key><string>#{value}</string>" }.join}</dict></plist>")
    into.join("#{name}.app")
  end

  # What he sees of either Brain: each file of the apps and of the commands, with its mode, or where it leads.
  def names
    [ apps, @home.join("Applications"), @home.join(".local/bin") ].flat_map { |place| place.glob("**/*", File::FNM_DOTMATCH) }.reject { (it.directory? && !it.symlink?) || DRAFT.match?(it.to_s) }
      .to_h { [ it.relative_path_from(@home).to_s, it.symlink? ? it.readlink.to_s : [ it.binread, it.stat.mode ] ] }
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
  def picture = { files: agents.glob("*").to_h { [ it.basename.to_s, [ it.binread, it.stat.mode ] ] }, loaded: loaded.to_set.dup, crontab:, names: }

  # `before` is called before each command, as a power cut would come.
  def run(*argv, stdin: nil, env: {}, **)
    argv = argv.map(&:to_s)
    @env = env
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
      in [ "plutil", "-extract", key, "raw", "-o", "-", path ] then (File.read(path)[%r{<key>#{key}</key>\s*<string>(.*?)<}, 1] if File.file?(path)).then { answer(!it.nil?, it.to_s) }
      in [ "lsregister", "-f" | "-u", _ ] then answer(true)
      in [ "powershell.exe", *_ ] then powershell(stdin)
      in [ "wslpath", "-w", "/" ] then answer(true, "\\\\wsl.localhost\\Ubuntu\\\n")
      in [ "wslpath", "-u", _ ] then answer(true, @home.join("windows").to_s)
      in [ "crontab", "-l" ] then crontab ? answer(true, crontab) : answer(false, "", 1)
      in [ "crontab", "-" ] then @crontab = stdin; answer(true)
      in [ "ps", "xww", "-o", "pid=,command=" ] then answer(true, processes.map { |pid, command| "#{pid.to_s.rjust(5)} #{command}\n" }.join)
      in [ "kill", "-TERM", pid ] then (heir ? processes[pid.to_i] = heir : processes.delete(pid.to_i)) unless stubborn; answer(true)
      end
    end

    def powershell(script)
      if script.include?("BRAIN3_NAMES")
        shortcuts = @env["BRAIN3_NAMES"].split("|").filter_map { |name| desktop[name] && (desktop[name] == "Abre o #{name}" ? name : "!#{name}") }
        answer(true, [ *shortcuts, *windows_apps.map { "~#{it}" } ].join("\r\n"))
      elsif script.include?("Remove-Item") then desktop.delete(@env["BRAIN3_NAME"]) if desktop[@env["BRAIN3_NAME"]] == @env["BRAIN3_MARK"]; answer(true)
      elsif script.include?("LOCALAPPDATA") then answer(true, "C:\\D\r\nC:\\L\r\n")
      elsif script.include?("BRAIN3_LNK")
        name = @env["BRAIN3_LNK"][/([^\\]+)\.lnk\z/, 1]
        desktop[name].nil? || desktop[name] == @env["BRAIN3_MARK"] ? answer(true).tap { desktop[name] = @env["BRAIN3_MARK"] } : answer(false, "", 3)
      else answer(true)
      end
    end

    def answer(ok, out = "", code = ok ? 0 : 3) = Brain::Launcher::Runner::Result.new(ok:, out:, code:)
end
