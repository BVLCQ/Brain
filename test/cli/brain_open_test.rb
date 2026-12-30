require "test_helper"
require "open3"
require "socket"
require_relative "../support/fake_launcher_runner"

# `bin/brain open` run for real, as the icon runs it, against a fake machine: a temporary HOME, a PATH of stubs only (no
# real browser, service manager or osascript is reachable), and a Brain stand-in on an ephemeral loopback port, recorded
# in <data>/port as the installer records it. The host's own platform path runs: macOS here, Linux on CI.
class BrainOpenTest < ActiveSupport::TestCase
  CLI = Rails.root.join("bin/brain").to_s

  setup do
    @root = Pathname(Dir.mktmpdir("brain-open-"))
    @home = @root.join("home").tap(&:mkpath)
    @data = @root.join("data").tap(&:mkpath)
    @app = @root.join("app").tap(&:mkpath)
    @bin = @root.join("bin").tap(&:mkpath)
    @state = @root.join("state").tap(&:mkpath)
    write_stubs
    @server = TCPServer.new("127.0.0.1", 0)
    @data.join("port").write("#{@server.addr[1]}\n")
    @requests = Queue.new
    @listener = Thread.new { loop { answer(@server.accept) } rescue IOError }
  end

  teardown do
    @server.close
    @listener.join
    FileUtils.rm_rf(@root)
  end

  test "opens a one-time session link on the recorded port, with the code on no command line, and voids it unredeemed" do
    stdout, stderr, status = brain_open({ "BRAIN_OPEN_CODE_WAIT" => "1" })

    assert status.success?, stderr
    assert_equal "Abri o Brain no navegador.\n", stdout
    code = handed_code
    assert_match(/\A[A-Za-z0-9]{43}\z/, code)
    assert_includes handed_link, "http://127.0.0.1:#{@server.addr[1]}/session/new?code=#{code}"
    # On macOS the link travels on osascript's stdin; on Linux it is xdg-open's argument (a snap browser cannot read a
    # page in the data folder, spec/08 §3), and nowhere else.
    argv = @state.glob("*.argv").reject { RUBY_PLATFORM.include?("linux") && it.basename.to_s == "xdg-open.argv" }.map(&:read).join
    assert_not_includes argv, code, "the one-time code reached a command line"
    assert_not_includes stdout + stderr, code
    assert_equal "-rw-------", @state.join("code-perms").read.strip, "the code was not the owner's alone while the browser held it"

    wait_until { @data.children.none? { it.basename.to_s.start_with?("launch") } }
    assert_empty @data.children.select { it.basename.to_s.start_with?("launch") }, "an unredeemed code outlived its wait"
  end

  test "returns at once and leaves the release's update check running in the background" do
    current = @app.join("current").tap { it.join("bin").mkpath }
    current.join("lib/tasks").mkpath
    current.join("lib/tasks/update.rake").write("")
    current.join("bin/rails").write("sleep 20\nexit 1\n")
    @data.join("service.env").tap { it.write("PATH=/usr/bin:/bin\n") }.chmod(0o600)
    @data.join("log").mkpath

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    _stdout, stderr, status = brain_open({}, update_check: true)
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

    assert status.success?, stderr
    assert_operator elapsed, :<, 12, "brain open waited for the update check, which takes 20 s"
  end

  # What the installed window's address runs (B-19, P8-03b): Brain, and no browser and no code.
  test "brain start starts a stopped Brain, opens nothing and mints no code, and is quiet when it runs" do
    @server.close
    port = @data.join("port").read.strip
    current = @app.join("current").tap { it.join("bin").mkpath }
    current.join("bin/rails").write(<<~RUBY)
      require "socket"
      File.open("#{@state}/started", "a") { it.puts Process.pid }
      server = TCPServer.new("127.0.0.1", Integer(ENV.fetch("PORT")))
      loop { client = server.accept; client.gets; client.write("HTTP/1.1 200 OK\\r\\nContent-Length: 0\\r\\nConnection: close\\r\\n\\r\\n"); client.close }
    RUBY
    @data.join("service.env").tap { it.write("PATH=/usr/bin:/bin\nPORT=#{port}\n") }.chmod(0o600)
    @data.join("log").mkpath

    _out, err, status = brain_start
    assert_equal 1, status.exitstatus, "with no address registered there is nobody to start it for"
    assert_match(/a janela pediu o Brain e ele não foi ligado/, err)
    assert_not @state.join("started").exist?

    register_address
    3.times do
      out, err, status = brain_start
      assert status.success?, err
      assert_equal [ "", "" ], [ out, err ]
    end

    assert_equal 1, @state.join("started").readlines.size, "one Brain, however often it is asked"
    assert_not @data.join("launch-code").exist?
    assert_empty @state.glob("{osascript,xdg-open,wslview}.argv")
    assert_equal 1, brain_start("brain-abc:").last.exitstatus, "it takes no argument"
  ensure
    @state.join("started").then { |file| file.exist? && file.readlines.each { |pid| Process.kill("KILL", Integer(pid)) } }
  end

  test "talks to the Brain on the port the installer recorded when no address is given" do
    _stdout, _stderr, _status = Open3.capture3({ "PATH" => @bin.to_s, "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_TOKEN" => "um-token" },
      RbConfig.ruby, CLI, "probe", "list", unsetenv_others: true, chdir: @root.to_s)

    assert_includes Array.new(@requests.size) { @requests.pop }, "GET /commands.json"
  end

  test "icon install registers the window's address, says so, and is no failure where the system takes none" do
    @app.join("current/public").mkpath
    stub "lsregister", %(printf '%s\\n' "$*" >>"$FAKE_STATE/lsregister.argv"; [ ! -e "$FAKE_STATE/refuses" ])
    stub "xdg-mime", %([ ! -e "$FAKE_STATE/refuses" ] || exit 1; [ "$1" = default ] && printf '%s\\n' "$2" >"$FAKE_STATE/default"; [ "$1" = query ] && cat "$FAKE_STATE/default"; exit 0)
    stub "update-desktop-database", "exit 0"

    out, err, status = icon_install
    assert status.success?, err
    assert_match(/^endereço da janela: brain-[a-p]{12}$/, out)
    assert_includes out, address_file.readlines(chomp: true).first

    FileUtils.rm_rf(@data.join("start-link"))
    @state.join("refuses").write("")
    out, err, status = icon_install
    assert status.success?, err
    assert_match(/^endereço da janela: o sistema não o aceitou/, out)
    assert_not address_file.exist?
  end

  test "icon install in a folder that is closed to it leaves the icon as it is, says so, and is no failure" do
    stub "plutil", "echo #{Brain::Launcher::Icon::BUNDLE_ID}"
    assert icon_install.last.success?
    entry = [ @home.join("Applications/Brain 3.app"), @home.join(".local/share/applications/brain3.desktop") ].find(&:exist?)
    entry.dirname.chmod(0o555)
    _out, err, status = icon_install
    assert status.success?, err
    assert_includes err, "o sistema não deixou mudar o ícone #{entry.basename}, que ficou como estava e continua abrindo o Brain."
  ensure
    entry&.dirname&.chmod(0o755)
  end

  test "under WSL2 the icon gives Windows the window's address when it has none, and asks nothing of it again" do
    @data.join("service.env").tap { it.write("PORT=1\n") }.chmod(0o600)

    2.times { in_wsl("open", "--no-update-check") }

    assert_equal [ address_file.readlines(chomp: true).first ], @state.join("key").readlines(chomp: true)
  end

  test "under WSL2 the icon settles its shortcut's name after the switch from Brain 2, and nothing is asked before one" do
    @data.join("service.env").tap { it.write("PORT=1\n") }.chmod(0o600)
    in_wsl("open", "--no-update-check")
    assert_not @state.join("names").exist?

    @data.join("brain2-switch/0001").tap(&:mkpath).join("journal.json").write(%({"names_at":"x"}))
    in_wsl("open", "--no-update-check")
    assert_equal "Brain 3|Brain\n", @state.join("names").read
  end

  test "icon name answers the name to look for, of the icon that is there or of now" do
    assert_equal [ "Brain 3\n", true ], icon("name").then { |out, _, status| [ out, status.success? ] }
    @data.join("brain2-switch/0001").tap(&:mkpath).join("journal.json").write(%({"names_at":"x"}))
    assert_equal "Brain\n", icon("name").first
    assert_equal 1, icon("outra").last.exitstatus
  end

  private
    def icon_install = icon("install")

    def icon(verb)
      env = { "PATH" => @bin.to_s, "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @app.to_s, "FAKE_STATE" => @state.to_s, "LANG" => "en_US.UTF-8" }
      Open3.capture3(env, RbConfig.ruby, CLI, "icon", verb, unsetenv_others: true, chdir: @root.to_s)
    end

    def brain_open(env = {}, update_check: false)
      env = { "PATH" => @bin.to_s, "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @app.to_s,
              "FAKE_STATE" => @state.to_s, "DISPLAY" => ":0", "LANG" => "en_US.UTF-8" }.merge(env)
      args = update_check ? [ "open" ] : [ "open", "--no-update-check" ]
      Open3.capture3(env, RbConfig.ruby, CLI, *args, unsetenv_others: true, chdir: @root.to_s)
    end

    # As under WSL2, whatever computer this is: Windows takes what PowerShell is given, and says nothing.
    def in_wsl(*args)
      stub "powershell.exe", %(cat >/dev/null; [ -z "$BRAIN3_NAMES" ] || printf '%s\\n' "$BRAIN3_NAMES" >>"$FAKE_STATE/names"; [ -z "$BRAIN3_ADDRESS" ] || printf '%s\\n' "$BRAIN3_ADDRESS" >>"$FAKE_STATE/key")
      stub "wslpath", %(for path; do :; done; printf '%s\\n' "$path")
      env = { "PATH" => @bin.to_s, "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @app.to_s, "FAKE_STATE" => @state.to_s,
              "WSL_DISTRO_NAME" => "Ubuntu", "LANG" => "en_US.UTF-8", "BRAIN_OPEN_CODE_WAIT" => "1" }
      Open3.capture3(env, RbConfig.ruby, "-e", 'RbConfig::CONFIG["host_os"] = "linux-gnu"; load ARGV.shift; exit BrainCli.run(ARGV)', CLI, *args,
        unsetenv_others: true, chdir: @root.to_s)
    end

    def address_file = @data.join("start-link/address")

    def brain_start(*args)
      env = { "PATH" => @bin.to_s, "HOME" => @home.to_s, "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @app.to_s, "FAKE_STATE" => @state.to_s,
              "DISPLAY" => ":0", "LANG" => "en_US.UTF-8", "BRAIN_OPEN_UP_TIMEOUT" => "20" }
      Open3.capture3(env, RbConfig.ruby, CLI, "start", *args, unsetenv_others: true, chdir: @root.to_s)
    end

    def register_address
      instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @app.to_s }, home: @home)
      link = Brain::Launcher::StartLink.new(instance, runner: FakeLauncherRunner.new { |argv| argv[1] == "query" ? "#{link.desktop_entry.basename}\n" : true })
      assert link.register
    end

    # A Brain that answers /up and nothing else.
    def answer(client)
      request = client.gets.to_s
      @requests << request.split.first(2).join(" ")
      client.write(request.start_with?("GET /up ") ? "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" : "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
    ensure
      client.close
    end

    # Each stub writes its argv to <name>.argv and its stdin to <name>.stdin. osascript finds no tab and opens the URL;
    # xdg-open records the owner-only mode of the code; pgrep finds no browser running.
    def write_stubs
      stub "osascript", <<~'SH'
        printf '%s\n' "$*" >>"$FAKE_STATE/osascript.argv"
        script=$(cat); printf '%s\n' "$script" >>"$FAKE_STATE/osascript.stdin"
        case "$script" in *NSWorkspace.sharedWorkspace.openURL*)
          ls -l "$BRAIN_DATA_DIR/launch-code" | cut -c1-10 >"$FAKE_STATE/code-perms"
          echo ok ;;
        esac
      SH
      stub "xdg-open", <<~'SH'
        printf '%s\n' "$*" >>"$FAKE_STATE/xdg-open.argv"
        ls -l "$BRAIN_DATA_DIR/launch-code" | cut -c1-10 >"$FAKE_STATE/code-perms"
        exit 0
      SH
      %w[ sh cat cp sed ls cut sleep ].each do |name|
        real = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { File.join(it, name) }.find { File.executable?(it) }
        File.symlink(real, @bin.join(name)) if real
      end
      %w[ pgrep ps plutil launchctl systemctl wslview ].each { stub it, %(printf '%s\\n' "$*" >>"$FAKE_STATE/#{it}.argv"; exit 1) }
    end

    def stub(name, body)
      @bin.join(name).tap { it.write("#!/bin/sh\n#{body}") }.chmod(0o755)
    end

    def handed_link
      @state.join("osascript.stdin").exist? ? @state.join("osascript.stdin").read : @state.join("xdg-open.argv").read
    end

    def handed_code = handed_link[/code=([A-Za-z0-9]{43})/, 1]

    def wait_until(seconds: 10)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      sleep 0.1 until yield || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    end
end
