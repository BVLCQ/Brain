require "test_helper"
require_relative "../../../support/fake_launcher_runner"

# The app icon (spec/08 §3; B-03, B-05), which runs `brain3 open`: Brain 3.app on macOS, a .desktop entry on Linux and a
# Windows shortcut under WSL2. Named Brain 3 until the switch and Brain after it (B-10), and never written over an icon that is not its own.
# Brain 2's launcher cases (tests/test_launcher.py) rewritten for the v3 icon; Windows is faked, as nothing here has it.
class Brain::Launcher::IconTest < ActiveSupport::TestCase
  setup { @home = Pathname(Dir.mktmpdir("brain-icon-")) }
  teardown { FileUtils.rm_rf(@home) }

  test "makes ~/Applications/Brain 3.app with Brain 2's icon, running brain3 open and showing a dialog when it fails" do
    outcome = icon(:macos).install

    app = @home.join("Applications/Brain 3.app")
    assert outcome.installed?
    assert_equal app, outcome.path
    plist = app.join("Contents/Info.plist").read
    { "CFBundleIdentifier" => "app.brain3.launcher", "CFBundleName" => "Brain 3", "CFBundleExecutable" => "brain3",
      "CFBundleIconFile" => "brain3", "CFBundlePackageType" => "APPL", "CFBundleShortVersionString" => Brain::Constants::VERSION }.each do |key, value|
      assert_includes plist, "<key>#{key}</key>\n  <string>#{value}</string>", key
    end
    icns = app.join("Contents/Resources/brain3.icns").binread
    png = Rails.root.join("public/icon.png").binread
    assert_equal [ "icns", 16 + png.bytesize, "ic09", 8 + png.bytesize ], icns.unpack("a4Na4N")
    assert_equal png, icns.byteslice(16..)
    launcher = app.join("Contents/MacOS/brain3")
    assert launcher.executable?
    assert_includes launcher.read, "'#{@home}/.local/bin/brain3' open >>\"$LOG\" 2>\"$WHY_FILE\""
    assert_includes launcher.read, %(display dialog "Não consegui abrir o Brain 3." & why)
    _out, err, status = Open3.capture3("sh", "-n", launcher.to_s)
    assert status.success?, err
    if (plutil = tool("plutil"))
      out, _err, status = Open3.capture3(plutil, "-lint", app.join("Contents/Info.plist").to_s)
      assert status.success?, out
    end
  end

  test "the app's dialog says why Brain did not open, from the last line brain3 open wrote, and logs it all" do
    icon(:macos).install
    launcher = @home.join("Applications/Brain 3.app/Contents/MacOS/brain3")
    log = @home.join("Library/Application Support/Brain/log").tap(&:mkpath).join("launcher.log")
    bin = @home.join("fake-bin").tap(&:mkpath)
    temp = @home.join("tmp").tap(&:mkpath)
    why = "O Brain não abriu porque a última atualização foi interrompida; nada foi apagado. \"$(touch #{@home}/pwned)\" & `id`"
    brain3 = @home.join(".local/bin").tap(&:mkpath).join("brain3")
    brain3.write("#!/bin/sh\necho opening\necho 'a first line' >&2\nprintf '%s\\n' \"$WHY\" >&2\nexit \"$CODE\"\n")
    brain3.chmod(0o755)
    bin.join("osascript").write("#!/bin/sh\nfor a in \"$@\"; do printf '%s\\n' \"$a\" >>\"$STATE/osascript.argv\"; done\ncat >\"$STATE/osascript.stdin\"\n")
    bin.join("osascript").chmod(0o755)
    env = { "PATH" => "#{bin}:/usr/bin:/bin", "STATE" => @home.to_s, "TMPDIR" => temp.to_s, "WHY" => why }

    _out, _err, status = Open3.capture3(env.merge("CODE" => "1"), "sh", launcher.to_s)

    assert_equal 1, status.exitstatus
    assert_equal [ "-", log.to_s, why ], @home.join("osascript.argv").readlines(chomp: true), "the reason reaches osascript as an argument"
    script = @home.join("osascript.stdin").read
    assert_includes script, "set why to item 2 of argv"
    assert_not_includes script, "atualização", "never inside the script"
    assert_not @home.join("pwned").exist?
    assert_equal "opening\na first line\n#{why}\n", log.read
    assert_empty temp.children, "the file that held stderr is gone"

    @home.join("osascript.argv").delete
    _out, _err, status = Open3.capture3(env.merge("CODE" => "0"), "sh", launcher.to_s)
    assert_equal 0, status.exitstatus
    assert_not @home.join("osascript.argv").exist?, "no dialog when it opened"
    assert_empty temp.children
  end

  test "rewrites its own app on a second run, and leaves an app of the same name that is not its own" do
    ours = FakeLauncherRunner.new { |argv| argv.first == "plutil" && "app.brain3.launcher" }
    icon(:macos, ours).install
    @home.join("Applications/Brain 3.app/Contents/stale").write("")
    assert icon(:macos, ours).install.installed?
    assert_not @home.join("Applications/Brain 3.app/Contents/stale").exist?

    theirs = FakeLauncherRunner.new { |argv| argv.first == "plutil" && "com.apple.Safari.WebApp.1234" }
    @home.join("Applications/Brain 3.app/Contents/marca").write("do Safari")
    assert_not icon(:macos, theirs).install.installed?
    assert_equal "do Safari", @home.join("Applications/Brain 3.app/Contents/marca").read
    assert_empty @home.join("Applications").children.reject { it.basename.to_s == "Brain 3.app" }, "a draft was left behind"
  end

  test "quotes a home with a quote in it in the app's script" do
    @home = Pathname(Dir.mktmpdir("brain-icon-d'Ana-"))

    icon(:macos).install

    launcher = @home.join("Applications/Brain 3.app/Contents/MacOS/brain3")
    assert_includes launcher.read, "'#{@home.to_s.gsub("'", %q('\\\\''))}/.local/bin/brain3' open"
    _out, err, status = Open3.capture3("sh", "-n", launcher.to_s)
    assert status.success?, err
  end

  test "adds brain3.desktop to the Linux applications menu, with Brain 2's icon from the running release" do
    outcome = icon(:linux, env: { "XDG_DATA_HOME" => @home.join("xdg").to_s }).install

    entry = @home.join("xdg/applications/brain3.desktop")
    assert outcome.installed?
    assert_equal 0o644, entry.stat.mode & 0o777
    lines = entry.readlines(chomp: true)
    assert_equal "[Desktop Entry]", lines.first
    [ "Type=Application", "Name=Brain 3", "Comment=Abre o Brain 3", %(Exec="#{@home}/.local/bin/brain3" open),
      "Icon=#{@home}/xdg/brain-app/current/public/icon.png", "Terminal=false", "Categories=Office;",
      "X-Brain3-Launcher=true" ].each { assert_includes lines, it }
    if (validate = tool("desktop-file-validate"))
      out, _err, status = Open3.capture3(validate, entry.to_s)
      assert status.success?, out
    end
  end

  test "escapes the Desktop Entry's reserved characters in Exec and leaves a .desktop that is not its own" do
    @home = Pathname(Dir.mktmpdir("brain-icon-")).join(%(a "b" $c `d` 100% e\\f)).tap(&:mkpath)

    icon(:linux).install

    exec = @home.join(".local/share/applications/brain3.desktop").readlines(chomp: true).find { it.start_with?("Exec=") }
    assert_equal %(Exec="#{@home.to_s.gsub("\\", "\\\\\\\\\\\\\\\\").gsub('"', '\\\\\\\\"').gsub("$", "\\\\\\\\$").gsub("`", "\\\\\\\\`").gsub("%", "%%")}/.local/bin/brain3" open), exec

    entry = @home.join(".local/share/applications/brain3.desktop").tap { it.write("[Desktop Entry]\nName=Outro\n") }
    assert_not icon(:linux).install.installed?
    assert_equal "[Desktop Entry]\nName=Outro\n", entry.read
  end

  test "under WSL2, puts a Brain 3 shortcut on the Windows desktop that runs brain3 open in this distribution, with Brain 2's icon" do
    windows = @home.join("mnt/c/Users/demo/AppData/Local").tap(&:mkpath)
    runner = FakeLauncherRunner.new do |argv, stdin|
      case argv.first
      when "powershell.exe" then stdin.include?("GetFolderPath") ? "C:\\Users\\demo\\Desktop\r\nC:\\Users\\demo\\AppData\\Local\r\n" : true
      when "wslpath" then argv == [ "wslpath", "-u", "C:\\Users\\demo\\AppData\\Local" ] && "#{windows}\n"
      end
    end

    outcome = icon(:wsl, runner, env: { "WSL_DISTRO_NAME" => "Ubuntu", "WSLENV" => "WT_SESSION" }).install

    assert outcome.installed?
    assert_equal "C:\\Users\\demo\\Desktop\\Brain 3.lnk", outcome.path
    assert_equal Rails.root.join("lib/brain/launcher/icons/brain3.ico").binread, windows.join("Brain 3/brain3.ico").binread
    shortcut = runner.commands("powershell.exe").find { it.env.key?("BRAIN3_LNK") }
    assert_equal %w[ powershell.exe -NoProfile -NonInteractive -Command - ], shortcut.argv
    assert_equal({ "BRAIN3_LNK" => "C:\\Users\\demo\\Desktop\\Brain 3.lnk", "BRAIN3_ICON" => "C:\\Users\\demo\\AppData\\Local\\Brain 3\\brain3.ico",
      "BRAIN3_MARK" => "Abre o Brain 3", "BRAIN3_ARGS" => "-d Ubuntu -e #{@home}/.local/bin/brain3 open",
      "WSLENV" => "WT_SESSION:BRAIN3_LNK:BRAIN3_ICON:BRAIN3_MARK:BRAIN3_ARGS",
      "PATH" => Brain::Launcher::DesktopTools::WINDOWS_TOOLS }, shortcut.env)
    assert_includes shortcut.stdin, "Join-Path $env:SystemRoot 'System32\\wsl.exe'"
    assert_includes shortcut.stdin, "$link.WindowStyle = 7"
    assert_not_includes shortcut.stdin, "Ubuntu", "a value reached the script instead of the environment"
  end

  test "leaves a Windows shortcut of that name that is not its own, and reports a shortcut Windows refused" do
    windows = @home.join("local").tap(&:mkpath)
    answer = ->(code) do
      FakeLauncherRunner.new do |argv, stdin|
        case argv.first
        when "powershell.exe" then stdin.include?("GetFolderPath") ? "C:\\D\nC:\\L\n" : Brain::Launcher::Runner::Result.new(ok: code.zero?, out: "", code:)
        when "wslpath" then windows.to_s
        end
      end
    end

    assert_not icon(:wsl, answer.call(3), env: { "WSL_DISTRO_NAME" => "Ubuntu" }).install.installed?
    error = assert_raises(Brain::Launcher::Icon::Error) { icon(:wsl, answer.call(1), env: { "WSL_DISTRO_NAME" => "Ubuntu" }).install }
    assert_equal "o Windows recusou o atalho C:\\D\\Brain 3.lnk", error.message
  end

  test "after the switch goes by Brain, with this Brain's icon of the other name gone, and back again" do
    runner = FakeLauncherRunner.new { |argv| argv.first == "plutil" && File.read(argv.last)[/app\.brain3\.launcher/].to_s }
    apps = -> { @home.join("Applications").children.map { it.basename.to_s }.sort }
    icon(:macos, runner).install
    assert_predicate icon(:macos, runner), :settled?

    switched do
      assert_not_predicate icon(:macos, runner), :settled?
      assert_equal [ @home.join("Applications/Brain.app"), nil ], icon(:macos, runner).follow.then { [ it.path, it.occupied ] }
      assert_equal [ [ "Brain.app" ], %w[ Brain ], nil ], [ apps.call, icon(:macos, runner).there, icon(:macos, runner).follow ]
      assert_includes @home.join("Applications/Brain.app/Contents/Info.plist").read, "<key>CFBundleDisplayName</key>\n  <string>Brain</string>"
      assert_includes @home.join("Applications/Brain.app/Contents/MacOS/brain3").read, "abrir o Brain."
    end
    icon(:macos, runner).install
    assert_equal [ "Brain 3.app" ], apps.call

    assert icon(:macos, runner).remove
    assert_not icon(:macos, runner).remove
    switched { assert_nil icon(:macos, runner).follow, "one he took away is not made again" }
    assert_empty apps.call
  end

  test "after the switch, with somebody else's Brain.app in the place, still leaves one that opens" do
    @home.join("Applications/Brain.app/Contents").mkpath
    @home.join("Applications/Brain.app/Contents/Info.plist").write("com.exemplo.brain")
    runner = FakeLauncherRunner.new { |argv| argv.first == "plutil" && File.read(argv.last)[/app\.brain3\.launcher/].to_s }

    switched do
      outcome = icon(:macos, runner).install
      assert_equal [ true, "Brain 3.app", "Brain.app" ], [ outcome.installed?, outcome.path.basename.to_s, outcome.occupied.basename.to_s ]
      icon(:macos, runner).remove
    end
    assert_equal [ "Brain.app" ], @home.join("Applications").children.map { it.basename.to_s }
  end

  test "an install writes the icon where he dragged it, and leaves it as it is when that folder is closed" do
    runner = FakeLauncherRunner.new { |argv| argv.first == "plutil" && File.read(argv.last)[/app\.brain3\.launcher/].to_s }
    icon(:macos, runner).install
    system = @home.join("System/Applications").tap(&:mkpath)
    @home.join("Applications/Brain 3.app").rename(system.join("Brain 3.app"))

    switched do
      assert_equal [ true, system.join("Brain.app") ], icon(:macos, runner).install.then { [ it.installed?, it.path ] }
      assert_equal [ [], [ "Brain.app" ] ], [ @home.join("Applications"), system ].map { |folder| folder.children.map { it.basename.to_s } }
    end
    system.chmod(0o555)
    outcome = icon(:macos, runner).install
    assert_equal [ false, system.join("Brain.app"), nil ], [ outcome.installed?, outcome.path, outcome.occupied ]
    assert_equal [ [ system.join("Brain.app"), :closed ] ], icon(:macos, runner).stuck("Brain 3")
    assert_not icon(:macos, runner).remove
    system.chmod(0o755)
    assert icon(:macos, runner).remove
    assert_empty system.children
  end

  test "what a kill left halfway is taken out, and an app whose new one never came is back" do
    runner = FakeLauncherRunner.new { |argv| argv.first == "plutil" && File.read(argv.last)[/app\.brain3\.launcher/].to_s }
    icon(:macos, runner).install
    apps = @home.join("Applications")
    whole = apps.join("Brain 3.app").glob("**/*").count
    { ".Brain 3.app.0a1b2c3d" => "draft", ".Brain.app.0a1b2c3d.gone" => "half", ".Brain 3.app.0a1b2c3e.old" => "old" }.each_key { apps.join(it, "Contents").mkpath }
    [ ".Outro.app.0a1b2c3d.gone", ".Brain 3.app.copia" ].each { apps.join(it).mkpath }
    icon(:macos, runner).follow
    assert_equal [ ".Brain 3.app.copia", ".Outro.app.0a1b2c3d.gone", "Brain 3.app" ], apps.children.map { it.basename.to_s }.sort

    apps.join("Brain 3.app").rename(apps.join(".Brain 3.app.0a1b2c3d.old"))
    icon(:macos, runner).follow
    assert_equal whole, apps.join("Brain 3.app").glob("**/*").count
  end

  test "a link in the place is nobody's of ours" do
    place = @home.join("Applications/Brain 3.app").tap { it.dirname.mkpath }
    [ "/lugar/nenhum", @home.join("fora").tap(&:mkpath) ].each do |target|
      place.make_symlink(target)
      ours = icon(:macos, FakeLauncherRunner.new { "app.brain3.launcher" })
      assert_equal [ false, [], false ], [ ours.install.installed?, ours.there, ours.remove ], target.to_s
      assert_predicate place, :symlink?
      place.delete
    end
  end

  test "after the switch, the Linux entry is the same file with the other name" do
    icon(:linux).install
    switched { icon(:linux).follow }
    entry = @home.join(".local/share/applications/brain3.desktop")
    assert_equal [ entry ], entry.dirname.children
    assert_match(/^Name=Brain\nComment=Abre o Brain$/, entry.read)
  end

  test "under WSL2, after the switch, one shortcut takes the place of the other, each known by its own description" do
    windows, desktop = @home.join("local").tap(&:mkpath), { "Brain 3" => "Abre o Brain 3" }
    runner = FakeLauncherRunner.new do |argv, stdin|
      env = runner.calls.last.env
      if argv.first == "wslpath" then windows.to_s
      elsif stdin.include?("BRAIN3_NAMES") then env["BRAIN3_NAMES"].split("|").select { desktop[it] == "Abre o #{it}" }.join("\r\n").presence || true
      elsif stdin.include?("Remove-Item") then desktop.delete(env["BRAIN3_NAME"]) if desktop[env["BRAIN3_NAME"]] == env["BRAIN3_MARK"]; true
      elsif stdin.include?("LOCALAPPDATA") then "C:\\D\nC:\\L\n"
      else desktop[env["BRAIN3_LNK"][/([^\\]+)\.lnk/, 1]] = env["BRAIN3_MARK"]
      end
    end
    wsl = -> { icon(:wsl, runner, env: { "WSL_DISTRO_NAME" => "Ubuntu" }) }

    switched { wsl.call.follow }
    assert_equal({ "Brain" => "Abre o Brain" }, desktop)
    wsl.call.follow
    assert_equal({ "Brain 3" => "Abre o Brain 3" }, desktop)
    listing = runner.commands("powershell.exe").map(&:stdin).find { it.include?("BRAIN3_NAMES") }
    assert_equal 1, listing.strip.lines.size, "PowerShell reads its stdin a line at a time"
    runner.commands("powershell.exe").each { assert it.stdin.end_with?("\n\n"), "a last block of several lines would not run: #{it.stdin}" }
    assert_includes listing, ".Description -eq ('Abre o ' + $name)"
    assert_raises(Brain::Launcher::Icon::Error) { icon(:wsl).there }
  end

  private
    # The data folder as the switch from Brain 2 left it (Brain::AppName), on either system.
    def switched
      journals = [ "Library/Application Support/Brain", ".local/share/brain" ].map { @home.join(it, "brain2-switch/0001").tap(&:mkpath).join("journal.json") }
      journals.each { it.write(%({"names_at":"x"})) }
      yield
    ensure
      journals.each(&:delete)
    end

    def icon(os, runner = FakeLauncherRunner.new, env: {})
      host_os, kernel = { macos: [ "darwin24", "" ], linux: [ "linux-gnu", "6.8.0" ], wsl: [ "linux-gnu", "6.6.87-microsoft-standard-WSL2" ] }.fetch(os)
      Brain::Launcher::Icon.new(Brain::Launcher::Instance.new(env:, home: @home, host_os:, kernel_release: kernel), runner:)
    end

    def tool(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { File.join(it, name) }.find { File.executable?(it) }
    end
end
