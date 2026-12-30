require "test_helper"
require "open3"
require_relative "../../../support/login_service"

# The address by which the installed window starts a stopped Brain (B-19, P8-03b; spec/08 §3). Each system's own tools are a
# fake here: the clean-install jobs press the real address (script/evidence/install-wizard).
class Brain::Launcher::StartLinkTest < ActiveSupport::TestCase
  NAME = /\Abrain-[a-p]{12}\z/

  setup do
    @home = Pathname(Dir.mktmpdir("brain-start-link-")).realpath
    @data = @home.join("dados da padaria").tap(&:mkpath)
  end

  teardown { FileUtils.rm_rf(@home) }

  test "on macOS, gives Launch Services an app of its own for the address, with no Dock icon, and never the icon's" do
    runner = FakeLauncherRunner.new { true }
    link = link(:macos, runner)

    assert link.register

    assert_match NAME, link.address
    app = @data.join("start-link/Brain 3.app")
    plist = app.join("Contents/Info.plist").read
    assert_includes plist, "<key>CFBundleURLSchemes</key>"
    assert_includes plist, "<string>#{link.address}</string>"
    assert_match(%r{<key>LSUIElement</key>\s*<true/>}, plist)
    assert_match(%r{<string>app\.brain3\.start\.[a-p]{12}</string>}, plist)
    assert app.join("Contents/MacOS/start").executable?
    assert_equal [ 0o700, 0o600 ], [ link.root, link.record ].map { it.stat.mode & 0o777 }
    call = runner.commands("lsregister").sole
    assert_equal [ "-f", app.to_s ], call.argv.drop(1)
    assert call.env["PATH"].end_with?("LaunchServices.framework/Support")
    assert_not @home.join("Applications").exist?
    if File.executable?("/usr/bin/plutil")
      out, status = Open3.capture2e("/usr/bin/plutil", "-lint", app.join("Contents/Info.plist").to_s)
      assert status.success?, out
    end
  end

  test "takes the name of now with the same address, one app at a time, and works between the two" do
    refuse = false
    runner = FakeLauncherRunner.new { !refuse }
    link = link(:macos, runner).tap(&:register)
    address, apps = link.address, -> { @data.join("start-link").glob("*.app").map { it.basename.to_s } }
    journal = @data.join("brain2-switch/0001").tap(&:mkpath).join("journal.json").tap { it.write(%({"names_at":"x"})) }
    assert_equal [ address, [ "Brain 3.app" ] ], [ link.address, apps.call ], "before the next register the one that is there answers"

    refuse = true
    assert_not link.register
    assert_equal [ address, [ "Brain 3.app" ] ], [ link.address, apps.call ], "the one the system knows stays"

    refuse = false
    assert link.register
    assert_equal [ address, [ "Brain.app" ] ], [ link.address, apps.call ]
    assert_equal [ "-u", @data.join("start-link/Brain 3.app").to_s ], runner.commands("lsregister").last.argv.drop(1)
    assert_match(/<key>CFBundleName<\/key>\s*<string>Brain<\/string>/, link.bundle.join("Contents/Info.plist").read)

    journal.delete
    link.unregister
    assert_equal [ "-u", @data.join("start-link/Brain.app").to_s ], runner.commands("lsregister").last.argv.drop(1), "by whichever name it is there"
  end

  test "on Linux, a hidden entry takes the address, and it counts only when the system says so" do
    entry = nil
    runner = FakeLauncherRunner.new { |argv| argv[1] == "query" ? "#{entry}\n" : true }
    link = link(:linux, runner)
    entry = link.desktop_entry.basename.to_s

    assert link.register

    text = link.desktop_entry.read
    assert_equal @home.join(".local/share/applications/#{link.address}.desktop"), link.desktop_entry
    [ "NoDisplay=true", "MimeType=x-scheme-handler/#{link.address};", "X-Brain3-Launcher=true", %(Exec="#{@data}/start-link/start" %u) ].each { assert_includes text.lines(chomp: true), it }
    assert_equal [ "default", entry, "x-scheme-handler/#{link.address}" ], runner.commands("xdg-mime").first.argv.drop(1)

    @data.join("start-link/address").delete
    assert_not link(:linux, FakeLauncherRunner.new { |argv| argv[1] == "query" ? "outro.desktop\n" : true }).register
    assert_not link(:linux, FakeLauncherRunner.new).register, "no xdg-mime here"
    assert_nil link.address, "the page would offer a dead press"
  end

  # xdg-open with no desktop around it reads the first word of Exec as it is, quotes included.
  test "writes a plain path bare in the entry" do
    plain = @home.join("padaria").tap(&:mkpath)
    link = link(:linux, FakeLauncherRunner.new, data: plain)
    link.register

    assert_includes link.desktop_entry.read, "\nExec=#{plain}/start-link/start %u\n"
  end

  test "under WSL2, a key of the Windows user runs this distribution's program, with no place for the address in it" do
    runner = FakeLauncherRunner.new { true }
    link = link(:wsl, runner, env: { "WSL_DISTRO_NAME" => "Ubuntu-24.04" })

    assert link.register

    call = runner.commands("powershell.exe").sole
    assert_equal %(-d Ubuntu-24.04 -e "#{@data}/start-link/start"), call.env["BRAIN3_ARGS"]
    assert_equal link.address, call.env["BRAIN3_ADDRESS"]
    assert_equal 1, call.stdin.strip.lines.size, "PowerShell reads its stdin a line at a time"
    assert_includes call.stdin, "'HKCU:\\Software\\Classes\\' + $env:BRAIN3_ADDRESS"
    assert_includes call.stdin, "'URL Protocol'"
    guard = "if ((Test-Path -LiteralPath $key) -and (Get-Item -LiteralPath $key).GetValue('Brain3') -ne $env:BRAIN3_MARK) { exit 3 }"
    assert_operator call.stdin.index(guard), :<, call.stdin.index("New-Item"), "another program's key is left before anything is written"
    assert_not_includes call.stdin + call.env["BRAIN3_ARGS"], "%1"
    assert_not_includes call.stdin, "Ubuntu"
  end

  test "under WSL2, finds the distribution from the service, and gives each one its own address" do
    from_service = ->(name) { FakeLauncherRunner.new { |argv| argv[0] == "wslpath" ? "\\\\wsl.localhost\\#{name}\\\r\n" : true } }
    addresses = %w[ Ubuntu Debian ].map { |name| link(:wsl, from_service.(name)).tap(&:register).address }

    assert_equal 2, addresses.uniq.size
    assert_equal addresses.first, link(:wsl, FakeLauncherRunner.new { true }, env: { "WSL_DISTRO_NAME" => "Ubuntu" }).tap(&:register).address
    assert_raises(Brain::Launcher::StartLink::Error) { link(:wsl, FakeLauncherRunner.new).register }
  end

  test "two data folders have two addresses, the same ones at every register" do
    other = @home.join("outra").tap(&:mkpath)
    first, second = [ @data, other ].map { |data| link(:macos, FakeLauncherRunner.new { true }, data:).tap(&:register) }

    assert_not_equal first.address, second.address
    assert_equal first.address, link(:macos, FakeLauncherRunner.new { true }).tap(&:register).address
    assert_not_equal first.bundle, second.bundle
  end

  test "offers no address when none was taken, when the folder moved, when the program is gone, or when the record is not one" do
    link = link(:macos, FakeLauncherRunner.new { true })
    assert_nil link.address

    link.register
    moved = @home.join("mudou")
    FileUtils.cp_r(@data, moved)
    assert_nil link(:macos, FakeLauncherRunner.new, data: moved).address, "the system knows the old place"

    good = link.record.read
    [ "", "javascript:alert(1)\n#{@data}", good.sub("brain-", "brain-\"") ].each do |text|
      link.record.write(text)
      assert_nil link.address, text
    end
    link.record.write(good)
    link.program.delete
    assert_nil link.address
  end

  test "a system that refuses later leaves the address that is there" do
    link(:macos, FakeLauncherRunner.new { true }).register

    assert_not link(:macos, FakeLauncherRunner.new).register
    assert_match NAME, link(:macos, FakeLauncherRunner.new).address
  end

  test "what it runs starts this Brain, whatever it is called with, and repeats none of it" do
    link = link(:linux, FakeLauncherRunner.new)
    link.register
    said = @home.join("said")
    ruby = @home.join("ruby").tap { it.write("#!/bin/sh\nprintf '%s\\n' \"$#\" \"$@\" \"$BRAIN_DATA_DIR\" \"$RUBYOPT\" >'#{said}'\necho feito\n") }
    ruby.chmod(0o755)
    link.program.write(link.program.read.sub("'#{RbConfig.ruby}'", "'#{ruby}'"))
    @data.join("log").mkpath
    hostile = "brain-abc:$(touch #{@home}/pwned)`id`;--url=http://example.test"

    out, status = Open3.capture2e({ "RUBYOPT" => "-W0" }, link.program.to_s, hostile, "open", "--help")

    assert status.success?, out
    assert_equal "", out
    assert_equal [ "2", @home.join(".local/share/brain-app/current/bin/brain").to_s, "start", @data.to_s, "" ], said.read.lines(chomp: true)
    assert_equal "feito\n", @data.join("log/launcher.log").read
    assert_not @home.join("pwned").exist?
  end

  test "takes back only its own: the entry, its line in the owner's list, the key, the app and the folder" do
    linux = link(:linux, FakeLauncherRunner.new)
    linux.register
    # xdg-mime writes the second where the desktop is an old one.
    lists = [ ".config/mimeapps.list", ".local/share/applications/mimeapps.list" ].map { @home.join(it).tap { |list| list.dirname.mkpath } }
    lists.each { it.write("[Default Applications]\nx-scheme-handler/mailto=correio.desktop\nx-scheme-handler/#{linux.desktop_entry.basename(".desktop")}=#{linux.desktop_entry.basename}\n") }
    neighbour = linux.desktop_entry.dirname.join("brain-aaaaaaaaaaaa.desktop").tap { it.write("X-Brain3-Launcher=true\n") }
    linux.unregister
    lists.each { assert_equal "[Default Applications]\nx-scheme-handler/mailto=correio.desktop\n", it.read }
    assert_equal [ neighbour ], linux.desktop_entry.dirname.glob("brain-*")
    assert_not linux.root.exist?

    runner = FakeLauncherRunner.new { true }
    mac = link(:macos, runner).tap(&:register)
    mac.unregister
    assert_equal [ "-u", mac.bundle.to_s ], runner.commands("lsregister").last.argv.drop(1)
    assert_not mac.root.exist?

    runner = FakeLauncherRunner.new { true }
    windows = link(:wsl, runner, env: { "WSL_DISTRO_NAME" => "Ubuntu" }).tap(&:register)
    name = windows.address
    windows.unregister
    removal = runner.commands("powershell.exe").last
    assert_equal name, removal.env["BRAIN3_ADDRESS"]
    assert_includes removal.stdin, "GetValue('Brain3') -eq $env:BRAIN3_MARK) { Remove-Item"
    assert_not windows.root.exist?
  end

  test "leaves an entry of that name that is not Brain 3's" do
    link = link(:linux, FakeLauncherRunner.new { true })
    link.desktop_entry.tap { it.dirname.mkpath }.write("[Desktop Entry]\nName=Outro\n")

    assert_not link.register
    link.unregister
    assert_equal "[Desktop Entry]\nName=Outro\n", link.desktop_entry.read
  end

  private
    def link(os, runner, env: {}, data: @data)
      host_os, kernel = { macos: [ "darwin24", "" ], linux: [ "linux-gnu", "6.8.0" ], wsl: [ "linux-gnu", "6.6.87-microsoft-standard-WSL2" ] }.fetch(os)
      Brain::Launcher::StartLink.new(Brain::Launcher::Instance.new(env: env.merge("BRAIN_DATA_DIR" => data.to_s), home: @home, host_os:, kernel_release: kernel), runner:)
    end
end
