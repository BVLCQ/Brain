require "test_helper"
require_relative "../support/login_service"
require "open3"
require "digest"
require_relative "../support/fake_launcher_runner"

# script/install (P8-02; spec/08 §2; B-03, B-05, B-06, B-09, B-10), run for real by sh against a fake machine: a
# temporary HOME and TMPDIR, a PATH holding only stubs for the system's tools (uname, sysctl, id, curl, mise,
# launchctl, systemctl, the browser openers and sudo) and links to a few real basics, and a fake release served from a
# folder. Nothing reaches the network, a real service manager, the browser or a real port. Brain 2's install cases
# (test_install_sh.py, test_install_log.py, test_eng_install_scripts.py) are rewritten here for the v3 installer;
# test_install_entry.py tested the ZIP's "Abrir o Brain.command", which v3 does not have (one command, B-03).
class InstallerTest < ActiveSupport::TestCase
  SCRIPT = Rails.root.join("script/install").to_s
  VERSION = Brain::Constants::VERSION
  RUBY_PIN = Rails.root.join("mise.toml").read[/^ruby\s*=\s*"([^"]+)"/, 1]
  LABEL = "app.brain3.default"
  REAL_TOOLS = %w[sh cat mkdir rm mv cp ln chmod touch tar gzip sed grep tr date head tail cut sleep mktemp dirname nohup env find sha256sum shasum ps].freeze
  MACHINES = {
    linux: { "FAKE_UNAME_S" => "Linux", "FAKE_UNAME_M" => "x86_64", "FAKE_UNAME_R" => "6.8.0-49-generic" },
    linux_arm: { "FAKE_UNAME_S" => "Linux", "FAKE_UNAME_M" => "aarch64", "FAKE_UNAME_R" => "6.8.0-49-generic" },
    mac: { "FAKE_UNAME_S" => "Darwin", "FAKE_UNAME_M" => "arm64", "FAKE_UNAME_R" => "24.6.0" },
    intel_mac: { "FAKE_UNAME_S" => "Darwin", "FAKE_UNAME_M" => "x86_64", "FAKE_UNAME_R" => "24.6.0" },
    rosetta: { "FAKE_UNAME_S" => "Darwin", "FAKE_UNAME_M" => "x86_64", "FAKE_UNAME_R" => "24.6.0", "FAKE_TRANSLATED" => "1" },
    wsl2: { "FAKE_UNAME_S" => "Linux", "FAKE_UNAME_M" => "x86_64", "FAKE_UNAME_R" => "6.6.87-microsoft-standard-WSL2", "WSL_DISTRO_NAME" => "Ubuntu" },
    wsl1: { "FAKE_UNAME_S" => "Linux", "FAKE_UNAME_M" => "x86_64", "FAKE_UNAME_R" => "4.4.0-19041-Microsoft", "WSL_DISTRO_NAME" => "Ubuntu" },
    windows: { "FAKE_UNAME_S" => "MINGW64_NT-10.0-22631", "FAKE_UNAME_M" => "x86_64", "FAKE_UNAME_R" => "3.4.10" }
  }.freeze

  setup do
    @root = Pathname(Dir.mktmpdir("brain-installer-"))
    @home = @root.join("home").tap(&:mkpath)
    @tmpdir = @root.join("tmp").tap(&:mkpath)
    @state = @root.join("state").tap(&:mkpath)
    @bin = @root.join("bin").tap(&:mkpath)
    @releases = @root.join("releases").tap(&:mkpath)
    @ruby = @root.join("ruby").tap { it.join("bin").mkpath }
    link_real_tools
    write_stubs
    build_release
  end

  teardown do
    assert_not @state.join("sudo.log").exist?, "the installer called sudo: #{@state.join('sudo.log').read if @state.join('sudo.log').exist?}"
    FileUtils.rm_rf(@root)
  end

  # Brain 2: test_syntax_sh_n, test_optional_shellcheck.
  test "parses as POSIX sh and dash, and passes shellcheck when it is installed" do
    [ "sh", tool("dash") ].compact.each do |shell|
      _out, err, status = Open3.capture3(shell, "-n", SCRIPT)
      assert status.success?, "#{shell} -n: #{err}"
    end
    if (shellcheck = tool("shellcheck"))
      out, _err, status = Open3.capture3(shellcheck, "-s", "sh", SCRIPT)
      assert status.success?, out
    end
  end

  test "keeps every command inside functions, so a download cut short runs nothing" do
    lines = File.readlines(SCRIPT, chomp: true).reject { it.start_with?("#") || it.strip.empty? }
    top_level = lines.reject { it.start_with?(" ", "}") || it.match?(/\A[a-z_0-9]+\(\) \{/) || it.match?(/\A[A-Z_0-9]+=/) }

    assert_equal [ 'main "$@"' ], top_level
    assert_equal 'main "$@"', lines.last
  end

  test "never names sudo outside its comments" do
    code = File.readlines(SCRIPT).reject { it.lstrip.start_with?("#") }.join

    refute_match(/\bsudo\b/, code)
  end

  test "installs on Linux: mise's precompiled Ruby, the verified release, the keys, the databases and a systemd user unit" do
    result = install(:linux)

    assert result.ok?, result.output
    assert_equal "Brain 3 instalado. Abra pelo ícone Brain 3.", result.stdout.lines.last.strip

    app = @home.join(".local/share/brain-app")
    data = @home.join(".local/share/brain")
    release = "brain-#{VERSION}-linux-x86_64"
    assert_equal "versions/#{release}", app.join("current").readlink.to_s
    assert app.join("current/bin/rails").exist?

    assert_includes calls("mise"), "install ruby@#{RUBY_PIN}|false|#{app.realpath}"
    assert_equal 0o700, data.stat.mode & 0o777
    assert_equal 0o600, data.join("master.key").stat.mode & 0o777
    rails = calls("rails")
    assert_equal [ "brain:install:credentials", "brain:install:storage", "db:prepare" ], rails.map { it.split("|").first }
    rails.each { assert_equal [ "production", data.to_s, data.join("tmp/cache").to_s ], it.split("|").drop(1).first(3) }

    assert_equal "8790", data.join("port").read.strip
    unit = @home.join(".config/systemd/user/#{LABEL}.service").read
    assert_includes unit, %(ExecStart="#{@ruby}/bin/ruby" "#{app}/current/bin/rails" server)
    assert_includes unit, "WorkingDirectory=#{app}/current\n"
    assert_includes unit, "StandardOutput=append:#{data}/log/brain.log\n"
    [ "RAILS_ENV=production", "BRAIN_DATA_DIR=#{data}", "PORT=8790", "BINDING=127.0.0.1", "SOLID_QUEUE_IN_PUMA=1",
      "BOOTSNAP_CACHE_DIR=#{data}/tmp/cache", "PIDFILE=#{data}/tmp/server.pid", "LANG=C.UTF-8" ].each do |pair|
      assert_includes unit, %(Environment="#{pair}"), pair
    end
    assert_includes unit, "WantedBy=default.target"
    refute_match(/MASTER_KEY|SECRET_KEY_BASE/, unit)
    assert_equal [ "--user show-environment", "--user daemon-reload", "--user enable #{LABEL}.service", "--user restart #{LABEL}.service" ], calls("systemctl")
    assert_empty calls("opened"), "BRAIN_INSTALL_NO_OPEN=1 opened the browser"
  end

  # Issue #218: a database found both at the data folder's root and in storage/ stays in both, and the install goes on.
  test "warns, and still finishes, when the move task finds a database in both places" do
    result = install(:linux, "FAKE_DB_BOTH" => "1")

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ há um banco de dados antigo na pasta de dados além do que está em storage"
    assert_equal 0o700, @home.join(".local/share/brain/storage").stat.mode & 0o777
    assert_equal %w[ brain:install:storage db:prepare ], calls("rails").drop(1).map { it.split("|").first }
  end

  # The review of #248: «Preparar o banco de dados» failing after the move left `current` on the old build, which reads
  # the root: empty files. The failure gives the moved sets back first.
  test "gives the moved databases back to the data folder's root when a step after the move fails, before the failure card" do
    data = @home.join(".local/share/brain")
    data.mkpath
    data.join("production.sqlite3").write("rows")
    data.join("production.sqlite3-wal").write("committed rows")

    result = install(:linux, "FAKE_DB_MOVE" => "production", "FAKE_DB_FAIL" => "1")

    refute result.ok?
    assert_equal "rows", data.join("production.sqlite3").read
    assert_equal "committed rows", data.join("production.sqlite3-wal").read
    assert_empty data.join("storage").children, "a file stayed in storage/"
    assert_equal %w[ brain:install:credentials brain:install:storage db:prepare brain:install:storage_back ], calls("rails").map { it.split("|").first }
    assert_operator result.stdout.index("O banco de dados voltou para a pasta de dados"), :<, result.stdout.index("✗ A instalação parou no passo «Preparar o banco de dados»")
    assert_not @home.join(".local/share/brain-app/current").exist?, "current moved on a failed install"
  end

  # Issue #253: the move task failing after it renamed some sets recorded nothing, and `current` (still the old build)
  # opened empty files at the root for them. The task names each set before it moves it; the installer gives back every
  # named set, the whole one and the one cut short, even though the move step itself is what failed.
  test "gives back the sets a failed move had already renamed, the one cut short too" do
    data = @home.join(".local/share/brain")
    data.mkpath
    %w[ production production_cache ].each do |name|
      [ "", "-wal" ].each { data.join("#{name}.sqlite3#{it}").write("#{name}#{it}") }
    end

    result = install(:linux, "FAKE_DB_MOVE_CUT" => "1")

    refute result.ok?
    assert_includes result.stdout, "✗ A instalação parou no passo «Mover o banco de dados para storage»"
    assert_includes result.stdout, "O banco de dados voltou para a pasta de dados"
    %w[ production production_cache ].each do |name|
      [ "", "-wal" ].each { assert_equal "#{name}#{it}", data.join("#{name}.sqlite3#{it}").read }
    end
    assert_empty data.join("storage").children, "a file stayed in storage/"
    assert_equal %w[ brain:install:credentials brain:install:storage brain:install:storage_back ], calls("rails").map { it.split("|").first }
  end

  # The review of #259: Ctrl-C reaches the whole foreground group, so the task dies and the shell's trap runs before a
  # command substitution could assign what moved. The task's output sits in a file the exit trap reads.
  test "gives every announced set back when INT cuts the install during the move" do
    data = @home.join(".local/share/brain")
    data.mkpath
    %w[ production production_cache ].each do |name|
      [ "", "-wal" ].each { data.join("#{name}.sqlite3#{it}").write("#{name}#{it}") }
    end

    pid = Process.spawn(install_env(:linux, "FAKE_DB_MOVE_HANG" => "1"), "sh", SCRIPT, unsetenv_others: true, chdir: @root.to_s,
      pgroup: true, in: File::NULL, out: File::NULL, err: File::NULL)
    waited = 0
    until @state.join("hanging").exist?
      sleep 0.05
      flunk "the fake move task never reached its pause" if (waited += 0.05) > 120
    end
    Process.kill("INT", -pid)
    Process.wait(pid)

    %w[ production production_cache ].each do |name|
      [ "", "-wal" ].each { assert_equal "#{name}#{it}", data.join("#{name}.sqlite3#{it}").read }
    end
    assert_empty data.join("storage").children, "a file stayed in storage/"
    # The trap runs inside the step, whose output goes to the log, so the line is there and not on the terminal.
    assert_includes only_log(@home.join(".local/state/brain")), "banco de dados: devolvi à pasta de dados: production production_cache"
    assert_equal %w[ brain:install:credentials brain:install:storage brain:install:storage_back ], calls("rails").map { it.split("|").first }
    assert_not @home.join(".local/share/brain-app/current").exist?, "current moved on an interrupted install"
  ensure
    Process.kill("KILL", -pid) if pid && (Process.getpgid(pid) rescue nil)
  end

  test "chooses the port before the move and gives nothing back when no step failed" do
    data = @home.join(".local/share/brain")
    data.mkpath
    data.join("production.sqlite3").write("rows")

    result = install(:linux, "FAKE_DB_MOVE" => "production")

    assert result.ok?, result.output
    assert_equal "rows", data.join("storage/production.sqlite3").read
    assert_equal %w[ brain:install:credentials brain:install:storage db:prepare ], calls("rails").map { it.split("|").first }
    log = only_log(@home.join(".local/state/brain"))
    assert_operator log.index("INÍCIO passo=Escolher a porta"), :<, log.index("INÍCIO passo=Mover o banco de dados para storage")
  end

  test "stops before the move when a Brain is still running after the wait" do
    data = @home.join(".local/share/brain")
    data.join("tmp").mkpath
    data.join("production.sqlite3").write("rows")
    # A process that ignores TERM, named puma on its command line.
    pid = Process.spawn("sh", "-c", 'trap "" TERM; while :; do sleep 1; done', "puma", out: File::NULL, err: File::NULL)
    data.join("tmp/server.pid").write(pid.to_s)

    result = install(:linux, "BRAIN_INSTALL_STOP_WAIT" => "1")

    refute result.ok?
    assert_includes result.stdout, "✗ A instalação parou no passo «Parar o Brain em execução»."
    assert_includes result.stdout, "continua rodando"
    assert_equal "rows", data.join("production.sqlite3").read
    assert_equal %w[ brain:install:credentials ], calls("rails").map { it.split("|").first }
  ensure
    Process.kill("KILL", pid) if pid
    Process.wait(pid) if pid
  end

  # Issue #277: in a container with no init, the detached Brain the first run started is reparented to a PID 1 that
  # never reaps it, so once TERM stops it, it stays a zombie that kill -0 still answers for. Here the test process is
  # that parent: it spawns the Brain and does not reap it until the install is over.
  test "goes on once the stopped Brain exits, even while it waits as a zombie for a parent that never reaps it" do
    data = @home.join(".local/share/brain")
    data.join("tmp").mkpath
    data.join("production.sqlite3").write("rows")
    # Exits on TERM at once (the wait lets the trap run mid-sleep); the install's default 20 s wait stays well above that.
    pid = Process.spawn("sh", "-c", 'trap "exit 0" TERM; while :; do sleep 1 & wait $!; done', "puma", out: File::NULL, err: File::NULL)
    data.join("tmp/server.pid").write(pid.to_s)

    result = install(:linux, "FAKE_DB_MOVE" => "production")

    assert result.ok?, result.output
    log = only_log(@home.join(".local/state/brain"))
    assert_includes log, "parei o Brain que rodava sem serviço (pid #{pid})"
    assert_equal "rows", data.join("storage/production.sqlite3").read
    assert_equal %w[ brain:install:credentials brain:install:storage db:prepare ], calls("rails").map { it.split("|").first }
  ensure
    if pid
      Process.kill("KILL", pid) rescue Errno::ESRCH
      Process.wait(pid)
    end
  end

  # P8-03b: a press in the installed window, or a click on the icon, in the middle of a reinstall brought the old Brain back on
  # its port, or over db:prepare. Each press here is the launcher's own, with a service manager that takes any start.
  test "lets neither the icon nor the window start Brain from the stop to the answer, and both once it is done" do
    assert install(:linux).ok?
    assert_equal({ window: true, icon: true }, press)

    result = install(:linux, "FAKE_PRESS" => press_script)

    assert result.ok?, result.output
    assert_equal [ "brain:install:storage window=false icon=false", "db:prepare window=false icon=false", "icon window=false icon=false" ],
      @state.join("pressed").readlines(chomp: true).drop(1)
    assert_equal({ window: true, icon: true }, press)
  end

  test "leaves both ways to start Brain after an install that failed, and after one that was killed" do
    data = @home.join(".local/share/brain")
    assert install(:linux).ok?
    assert_not install(:linux, "FAKE_DB_FAIL" => "1").ok?
    assert_equal({ window: true, icon: true }, press)

    data.join("production.sqlite3").write("rows")
    data.join("production_cache.sqlite3-wal").write("rows")
    pid = Process.spawn(install_env(:linux, "FAKE_DB_MOVE_HANG" => "1"), "sh", SCRIPT, unsetenv_others: true, chdir: @root.to_s,
      pgroup: true, in: File::NULL, out: File::NULL, err: File::NULL)
    waited = 0
    until @state.join("hanging").exist?
      sleep 0.05
      flunk "the fake move task never reached its pause" if (waited += 0.05) > 120
    end
    assert_equal({ window: false, icon: false }, press)
    Process.kill("KILL", -pid)
    Process.wait(pid)
    pid = nil

    assert_equal({ window: true, icon: true }, press)
  ensure
    Process.kill("KILL", -pid) if pid && (Process.getpgid(pid) rescue nil)
  end

  test "waits for a start that is on its way before it stops Brain, and changes nothing when that one never ends" do
    data = @home.join(".local/share/brain")
    assert install(:linux).ok?
    @state.join("systemctl.log").delete
    File.open(data.join("tmp/start.lock"), File::RDWR | File::CREAT) do |lock|
      lock.flock(File::LOCK_EX)
      result = install(:linux, "BRAIN_INSTALL_START_WAIT" => "1")

      assert_not result.ok?
      assert_includes result.stdout, "✗ A instalação parou no passo «Parar o Brain em execução»."
      assert_includes result.stdout, "o Brain está sendo ligado ou desinstalado agora"
      assert_not_includes calls("systemctl"), "--user stop #{LABEL}.service"

      ending = Thread.new { sleep 1; lock.flock(File::LOCK_UN) }
      assert install(:linux).ok?
      ending.join
    end
  end

  # Both outlive it, and would hold the lock for as long as they run.
  test "keeps the lock to itself: neither the Brain it starts detached nor the browser it opens has any of it" do
    assert install(:linux_arm, "FAKE_NO_SYSTEMD" => "1", "BRAIN_INSTALL_NO_OPEN" => nil).ok?

    waited = 0
    sleep 0.05 until calls("rails").any? { it.start_with?("server|") } || (waited += 0.05) > 20
    assert calls("brain").any? { it.start_with?("open ") }
    assert_not @state.join("server-lock").exist?
    assert_not @state.join("open-lock").exist?
    assert_equal({ window: true, icon: true }, press)
  end

  # Brain 2: the INÍCIO/FIM markers and last-install.txt of test_install_log.py.
  test "logs every step with its start, end, command and exit code, and records the run's status" do
    result = install(:linux)
    assert result.ok?, result.output

    log = only_log(@home.join(".local/state/brain"))
    steps = [ "Conferir o sistema", "Instalar o mise", "Baixar o Brain", "Instalar o Ruby", "Preparar a pasta de dados", "Criar as chaves",
              "Parar o Brain em execução", "Escolher a porta", "Mover o banco de dados para storage", "Preparar o banco de dados", "Ativar a versão", "Registrar o serviço de login", "Instalar o ícone e o comando", "Esperar o Brain responder" ]
    steps.each do |step|
      assert_match(/INÍCIO passo=#{step} comando=\S+/, log)
      assert_match(/FIM passo=#{step} código=0 duração=\d+s/, log)
    end
    assert_equal 0o600, @home.join(".local/state/brain").glob("install-*.log").first.stat.mode & 0o777
    assert_equal 0o700, @home.join(".local/state/brain").stat.mode & 0o777
    status = status_file(@home.join(".local/state/brain"))
    assert_equal "ok", status["result"]
    assert_equal VERSION, status["version"]
    assert_equal "Linux", status["system"]
    assert_equal "x86_64", status["arch"]
    assert_equal steps, status.select { |key, _| key.start_with?("step.") }.values.map { it.split("|").first }
    assert status.select { |key, _| key.start_with?("step.") }.values.all? { it.match?(/\|ok\|\d+\z/) }
  end

  test "registers a launchd agent on an Apple Silicon Mac and opens the browser through brain3 open" do
    result = install(:mac, "BRAIN_INSTALL_NO_OPEN" => nil)
    assert result.ok?, result.output

    data = @home.join("Library/Application Support/Brain")
    plist = @home.join("Library/LaunchAgents/#{LABEL}.plist").read
    assert_includes plist, "<string>#{LABEL}</string>"
    assert_includes plist, "<string>#{@ruby}/bin/ruby</string>"
    assert_includes plist, "<key>BRAIN_DATA_DIR</key>\n    <string>#{data}</string>"
    assert_includes plist, "<key>PORT</key>\n    <string>8790</string>"
    assert_includes plist, "<key>LANG</key>\n    <string>en_US.UTF-8</string>"
    assert_includes plist, "<string>#{data}/log/brain.log</string>"
    assert_includes plist, "<key>ExitTimeOut</key>\n  <integer>25</integer>", "launchd's own limit is not written down, and this stop takes fifteen"
    if (plutil = tool("plutil"))
      assert system(plutil, "-lint", "-s", @home.join("Library/LaunchAgents/#{LABEL}.plist").to_s), "the plist is not a valid property list"
    end
    assert_equal [ "print gui/#{Process.uid}", "print gui/#{Process.uid}/#{LABEL}", "enable gui/#{Process.uid}/#{LABEL}",
      "bootstrap gui/#{Process.uid} #{@home}/Library/LaunchAgents/#{LABEL}.plist" ],
      calls("launchctl")

    # The one-time code is brain3 open's to mint and hand over (Brain::Launcher::Handoff); the installer never holds one.
    app = @home.join(".local/share/brain-app")
    assert_equal [ "icon install|#{data}|#{app}", "open --no-update-check --no-focus|#{data}|#{app}" ], calls("brain")
    assert_not data.join("launch-code").exist?
    assert_empty calls("opened")
  end

  test "takes an Apple Silicon Mac whose shell runs under Rosetta as arm64" do
    result = install(:rosetta)

    assert result.ok?, result.output
    assert_equal "versions/brain-#{VERSION}-macos-arm64", @home.join(".local/share/brain-app/current").readlink.to_s
    assert_not @home.join(".local/share/brain-app/ruby").exist?, "it took Intel's Ruby"
  end

  # An old Homebrew's, in /usr/local: under Rosetta it runs, and would look for an Intel Ruby.
  test "leaves an Intel mise on an Apple Silicon Mac alone, and fetches its own" do
    fake = @root.join("fake-mise.tar.gz").tap { it.write("not mise") }
    { "macos-arm64" => false, "macos-x64" => true }.each do |build, fetched|
      stub @home.join(".local/bin/mise"), @home.join(".local/bin/mise").read.lines.drop(1).join.sub(/2026\.10\.8 \S+/, "2026.10.8 #{build}")

      result = install(:rosetta, "FAKE_MISE_TARBALL" => fake.to_s)

      assert_equal !fetched, result.ok?, result.output
      assert_equal fetched, calls("curl").any? { it.end_with?("/mise-v2026.10.8-macos-arm64.tar.gz") }, build
    end
  end

  test "installs on an Intel Mac with the Ruby the release carries, and neither mise nor a compiler" do
    result = install(:intel_mac)

    assert result.ok?, result.output
    app = @home.join(".local/share/brain-app")
    ruby = app.join("ruby/#{RUBY_PIN}")
    assert_equal "versions/brain-#{VERSION}-macos-x86_64", app.join("current").readlink.to_s
    assert_equal [ ruby ], app.join("ruby").children, "something was left beside the Ruby"
    assert_includes @home.join("Library/LaunchAgents/#{LABEL}.plist").read, "<string>#{ruby}/bin/ruby</string>"
    assert_includes @home.join(".local/bin/brain3").read, "#{ruby}/bin/ruby"
    assert_equal "x86_64", status_file(@home.join("Library/Logs/Brain"))["arch"]
    assert_empty calls("mise")
    assert_not_includes result.stdout, "Instalar o mise"

    FileUtils.rm_rf(@home.join("Library/Logs/Brain"))
    assert install(:intel_mac).ok?
    assert_equal 1, calls("curl").count { it.end_with?("/ruby-#{RUBY_PIN}-macos-x86_64.tar.gz") }, "the Ruby in place was downloaded again"
  end

  test "refuses an Intel Ruby that does not match SHA256SUMS, or that the release does not carry, and leaves none" do
    sums = @releases.join("SHA256SUMS")
    whole = sums.read
    line = /^\h{64}(  ruby-\S+\n)/
    { whole.sub(line) { "#{"0" * 64}#{$1}" } => "não confere com o SHA-256", whole.sub(line, "") => "não traz o Ruby #{RUBY_PIN}" }.each do |list, words|
      sums.write(list)

      result = install(:intel_mac)

      refute result.ok?
      assert_includes result.stdout, "«Instalar o Ruby»"
      assert_includes result.stdout, words
      assert_empty @home.join(".local/share/brain-app").glob("ruby/*")
      assert_not @home.join(".local/share/brain-app/current").exist?
    end
  end

  test "refuses an Intel Ruby that opens with no Ruby in it, and leaves nothing of it" do
    sums = @releases.join("SHA256SUMS")
    sums.write(sums.read.lines.grep_v(/  ruby-/).push(intel_ruby(@root.join("stage"), program: "irb")).join)

    result = install(:intel_mac)

    refute result.ok?
    assert_includes result.stdout, "«Instalar o Ruby»"
    assert_includes result.stdout, "o pacote ruby-#{RUBY_PIN}-macos-x86_64.tar.gz não abriu como um Ruby"
    assert_empty @home.join(".local/share/brain-app/ruby").children
  end

  # Two installs at once: the other one ends while this one unpacks, and its Brain already runs from both folders.
  test "keeps the version and the Ruby that another install put in place while this one was unpacking" do
    app = @home.join(".local/share/brain-app")
    release = "brain-#{VERSION}-macos-x86_64"
    folders = { release => app.join("versions/#{release}"), "ruby-#{RUBY_PIN}" => app.join("ruby/#{RUBY_PIN}") }
    @root.join("stage/#{release}/.brain-sha256").write("#{Digest::SHA256.file(@releases.join("#{release}.tar.gz")).hexdigest}\n")
    tar = tool("tar")
    @bin.join("tar").delete
    stub @bin.join("tar"), <<~SH
      #{tar} "$@" || exit
      case "$2" in
        #{folders.map { |name, folder| %(*/#{name}*) + ") mkdir -p '#{folder.dirname}'; cp -R '#{@root}/stage/#{name}' '#{folder}'; touch '#{folder}/theirs' ;;" }.join("\n  ")}
      esac
    SH

    result = install(:intel_mac)

    assert result.ok?, result.output
    folders.each_value do |folder|
      assert folder.join("theirs").exist?, "#{folder} was taken from under the other install's Brain"
      assert_equal [ folder ], folder.dirname.children, "something was left beside it"
    end
  end

  test "clears what a killed install left half unpacked a day ago, and never what another one may be unpacking" do
    ruby = @home.join(".local/share/brain-app/ruby")
    left, live = %w[.unpack.left .unpack.live].map { |name| ruby.join(name).tap { it.join("ruby-#{RUBY_PIN}/bin").mkpath } }
    File.utime(2.days.ago.to_time, 2.days.ago.to_time, left)
    File.utime(1.hour.ago.to_time, 1.hour.ago.to_time, live)

    assert install(:intel_mac).ok?
    assert_equal [ live, ruby.join(RUBY_PIN) ], ruby.children.sort

    File.utime(2.days.ago.to_time, 2.days.ago.to_time, live)
    assert install(:intel_mac).ok?
    assert_equal [ ruby.join(RUBY_PIN) ], ruby.children, "a Ruby already in place skipped the clearing"
  end

  test "refuses an Intel Mac older than macOS 14 before anything downloads, and takes 14 itself" do
    result = install(:intel_mac, "FAKE_MACOS" => "13.7.8")

    refute result.ok?
    assert_includes result.stdout, "«Conferir o sistema»"
    assert_includes result.stdout, "O Brain precisa do macOS 14 ou mais novo, e este Mac tem o macOS 13.7.8."
    assert_empty calls("curl")
    assert install(:intel_mac, "FAKE_MACOS" => "14.0").ok?
  end

  test "refuses a processor it has no package for, on either system, before anything downloads" do
    { mac: "ppc64", linux: "riscv64" }.each do |machine, processor|
      result = install(machine, "FAKE_UNAME_M" => processor)

      refute result.ok?
      assert_includes result.stdout, "O Brain não instala neste processador (#{processor})"
    end
    assert_empty calls("curl")
  end

  test "refuses native Windows with the way to WSL2" do
    result = install(:windows)

    refute result.ok?
    assert_includes result.stdout, "O Brain roda no Windows pelo WSL2"
    assert_includes result.stdout, "wsl --install"
    assert_empty calls("curl")
  end

  test "refuses WSL 1, which Brain does not run on" do
    result = install(:wsl1)

    refute result.ok?
    assert_includes result.stdout, "WSL 1"
  end

  test "under WSL2 without systemd, starts Brain now, says how to turn systemd on and opens the browser" do
    result = install(:wsl2, "FAKE_NO_SYSTEMD" => "1", "BRAIN_INSTALL_NO_OPEN" => nil)

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ o systemd não está ligado neste WSL"
    assert_includes result.stdout, "[boot] systemd=true"
    assert_equal [ "--user show-environment" ], calls("systemctl")
    assert_includes calls("rails").map { it.split("|").first }, "server"
    assert_equal "open --no-update-check --no-focus", calls("brain").last.split("|").first
    assert_equal "Linux (WSL2)", status_file(@home.join(".local/state/brain"))["system"]
  end

  test "starts Brain without a service in a container with no service manager, and says so" do
    result = install(:linux_arm, "FAKE_NO_SYSTEMD" => "1")

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ não há um gerenciador de serviços"
    assert_not @home.join(".config/systemd/user/#{LABEL}.service").exist?
    assert_equal "versions/brain-#{VERSION}-linux-arm64", @home.join(".local/share/brain-app/current").readlink.to_s
  end

  test "never takes a PORT the shell exported: it still picks 8790 and checks it is free" do
    result = install(:linux, "PORT" => "3000", "BINDING" => "0.0.0.0")

    assert result.ok?, result.output
    assert_equal "8790", @home.join(".local/share/brain/port").read.strip
    unit = @home.join(".config/systemd/user/#{LABEL}.service").read
    assert_includes unit, %(Environment="PORT=8790")
    assert_includes unit, %(Environment="BINDING=127.0.0.1")
    assert_includes calls("curl"), "http://127.0.0.1:8790/"
    refute calls("curl").any? { it.include?(":3000") }
  end

  test "moves off a recorded port that another program took, with PORT exported, and says so" do
    assert install(:linux).ok?

    result = install(:linux, "PORT" => "3000", "FAKE_BUSY_PORTS" => "8790", "BRAIN_INSTALL_PORT_WAIT" => "1")

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ a porta 8790 está ocupada por outro programa; o Brain passou para a 8791."
    assert_equal "8791", @home.join(".local/share/brain/port").read.strip
    assert_includes @home.join(".config/systemd/user/#{LABEL}.service").read, %(Environment="PORT=8791")
  end

  test "says how to reach Brain when brain3 open cannot open the browser, and still finishes" do
    result = install(:mac, "BRAIN_INSTALL_NO_OPEN" => nil, "FAKE_OPEN_FAIL" => "1")

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ não consegui abrir o navegador; abra http://127.0.0.1:8790 nele."
    assert_equal "Brain 3 instalado. Abra pelo ícone Brain 3.", result.stdout.lines.last.strip
  end

  test "ends with the name that the release says, and with Brain 3 for a release from before the names" do
    { "Brain" => "Brain", "Brain 3" => "Brain 3", "" => "Brain 3", "erro: comando desconhecido" => "Brain 3" }.each do |said, name|
      assert_equal "#{name} instalado. Abra pelo ícone #{name}.", install(:linux, "FAKE_APP_NAME" => said).stdout.lines.last.strip, said
    end
  end

  test "writes brain3, and brain when no other program has that name, each running the release's CLI with the service's Ruby" do
    assert install(:linux).ok?

    data = @home.join(".local/share/brain")
    app = @home.join(".local/share/brain-app")
    command = @home.join(".local/bin/brain3")
    assert_equal 0o755, command.stat.mode & 0o777
    text = command.read
    assert_includes text, "BRAIN_DATA_DIR='#{data}'\n"
    assert_includes text, "BRAIN_APP_DIR='#{app}'\n"
    assert_includes text, "unset RUBYOPT RUBYLIB"
    assert_includes text, %(exec '#{@ruby}/bin/ruby' '#{app}/current/bin/brain' "$@"\n)
    assert_equal text, @home.join(".local/bin/brain").read
    assert_equal [ "icon install|#{data}|#{app}" ], calls("brain")
    _out, err, status = Open3.capture3(tool("sh"), "-n", command.to_s)
    assert status.success?, err
  end

  test "quotes a folder with a quote in it in the command it writes" do
    data = @root.join("dados d'Ana")

    assert install(:linux, "BRAIN_DATA_DIR" => data.to_s).ok?
    assert_equal [ "icon install|#{data}|#{@home.join(".local/share/brain-app")}" ], calls("brain")
  end

  test "finishes with a warning when the system refuses the icon, since the command still opens Brain" do
    result = install(:wsl2, "FAKE_ICON_FAIL" => "1")

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ não consegui criar o ícone deste Brain; ele abre pelo comando brain3 open"
    assert_includes only_log(@home.join(".local/state/brain")), "stderr: o Windows recusou o atalho"
  end

  test "leaves Brain 2's brain command alone and answers as brain3" do
    brain2 = @root.join("brain2/brain").tap { it.dirname.mkpath }.tap { it.write("#!/bin/sh\necho brain 2\n") }
    @home.join(".local/bin/brain").make_symlink(brain2)

    result = install(:linux)

    assert result.ok?, result.output
    assert @home.join(".local/bin/brain").symlink?
    assert_equal "#!/bin/sh\necho brain 2\n", brain2.read
    assert @home.join(".local/bin/brain3").exist?
    assert_includes only_log(@home.join(".local/state/brain")), "o comando brain é de outro programa (o Brain 2?); este Brain atende por brain3"
  end

  test "leaves the name brain to another program on PATH, which a brain in ~/.local/bin would shadow" do
    stub @bin.join("brain"), "echo outro brain"

    result = install(:linux)

    assert result.ok?, result.output
    assert_not @home.join(".local/bin/brain").exist?
    assert @home.join(".local/bin/brain3").exist?
    assert_includes only_log(@home.join(".local/state/brain")), "o comando brain é de outro programa (o Brain 2?); este Brain atende por brain3"
  end

  test "rewrites its own commands on a second run, and refuses a brain3 that is not its own" do
    assert install(:linux).ok?
    assert install(:linux).ok?
    assert_equal @home.join(".local/bin/brain3").read, @home.join(".local/bin/brain").read

    @home.join(".local/bin/brain3").write("#!/bin/sh\necho outro\n")
    result = install(:linux)

    refute result.ok?
    assert_includes result.stdout, "«Instalar o ícone e o comando»"
    assert_includes result.stdout, "que não é deste Brain"
  end

  test "records the service's environment, the owner's alone, for the icon's start without a service manager" do
    assert install(:linux).ok?

    env = @home.join(".local/share/brain/service.env")
    assert_equal 0o600, env.stat.mode & 0o777
    lines = env.readlines(chomp: true)
    assert_includes lines, "PORT=8790"
    assert_includes lines, "BINDING=127.0.0.1"
    assert_includes lines, "BRAIN_DATA_DIR=#{@home.join(".local/share/brain")}"
    assert_includes lines, "BRAIN_PREVIEW="
    assert_includes lines, "BRAIN_DEMO="
  end

  test "starts the detached Brain with the service's environment only" do
    result = install(:linux, "FAKE_NO_SYSTEMD" => "1", "BRAIN_PREVIEW" => "1", "BRAIN_PREVIEW_HOSTS" => "evil.example.test", "BRAIN_DEMO" => "1", "LEAK_PROBE" => "1")

    assert result.ok?, result.output
    servers = calls("rails").select { it.start_with?("server|") }
    assert_equal 1, servers.size
    assert_equal [ "server", "production", @home.join(".local/share/brain").to_s, @home.join(".local/share/brain/tmp/cache").to_s, "", "", "", "" ],
      servers.first.split("|", -1)
    assert calls("rails").all? { it.split("|", -1).values_at(4, 7) == [ "", "" ] }, "BRAIN_PREVIEW or BRAIN_DEMO reached the installed Brain"
    # The installer's own steps see the shell's LEAK_PROBE; only `env -i` keeps it from the server.
    assert_includes calls("rails").find { it.start_with?("db:prepare|") }, "|1"
  end

  test "sets the preview's and the demo's switches empty in the service, so a session's BRAIN_PREVIEW or BRAIN_DEMO never reaches it" do
    assert install(:linux).ok?
    unit = @home.join(".config/systemd/user/#{LABEL}.service").read
    assert_includes unit, %(Environment="BRAIN_PREVIEW="\n)
    assert_includes unit, %(Environment="BRAIN_PREVIEW_HOSTS="\n)
    assert_includes unit, %(Environment="BRAIN_DEMO="\n)

    assert install(:mac).ok?
    plist = @home.join("Library/LaunchAgents/#{LABEL}.plist").read
    assert_includes plist, "<key>BRAIN_PREVIEW</key>\n    <string></string>"
    assert_includes plist, "<key>BRAIN_PREVIEW_HOSTS</key>\n    <string></string>"
    assert_includes plist, "<key>BRAIN_DEMO</key>\n    <string></string>"
  end

  test "refuses a release folder that is neither https:// nor file://" do
    result = install(:linux, "BRAIN_RELEASE_URL" => "http://releases.example.test/brain")

    refute result.ok?
    assert_includes result.stdout, "BRAIN_RELEASE_URL precisa começar com https:// ou file://"
    assert_empty calls("curl").grep(/example\.test/)
  end

  test "writes a literal $ as $$ in ExecStart and escapes systemd's % in every path" do
    app = @root.join("meu app 100% $HOME")

    assert install(:linux, "BRAIN_APP_DIR" => app.to_s).ok?
    unit = @home.join(".config/systemd/user/#{LABEL}.service").read
    escaped = app.to_s.gsub("%", "%%")
    assert_includes unit, %(ExecStart="#{@ruby}/bin/ruby" "#{escaped.gsub("$", "$$")}/current/bin/rails" server\n)
    assert_includes unit, "WorkingDirectory=#{escaped}/current\n"
    assert_equal "versions/brain-#{VERSION}-linux-x86_64", app.join("current").readlink.to_s
  end

  test "does not use an old mise from PATH, which might compile Ruby, and fetches the pinned one instead" do
    @home.join(".local/bin/mise").delete
    stub @bin.join("mise"), %(echo "2024.1.0 linux-x64 (2024-01-01)")
    fake = @root.join("fake-mise.tar.gz").tap { it.write("not mise") }

    result = install(:linux, "FAKE_MISE_TARBALL" => fake.to_s)

    refute result.ok?
    assert_includes result.stdout, "«Instalar o mise»"
    assert calls("curl").any? { it.include?("/jdx/mise/releases/download/v2026.10.8/") }
  end

  test "refuses an old mise in ~/.local/bin too, and fetches the pinned one instead" do
    stub @home.join(".local/bin/mise"), %([ "$1" = --version ] && echo "2024.1.0 linux-x64 (2024-01-01)"; printf '%s\\n' "$*" >>"$FAKE_STATE/old-mise.log")
    fake = @root.join("fake-mise.tar.gz").tap { it.write("not mise") }

    result = install(:linux, "FAKE_MISE_TARBALL" => fake.to_s)

    refute result.ok?
    assert_includes result.stdout, "«Instalar o mise»"
    assert_includes calls("curl"), "https://github.com/jdx/mise/releases/download/v2026.10.8/mise-v2026.10.8-linux-x64.tar.gz"
    assert_equal [ "--version" ], calls("old-mise"), "the old mise was used for more than its version"
  end

  test "uses a mise from PATH that is at least the pinned version" do
    mise = @home.join(".local/bin/mise")
    stub @bin.join("mise"), <<~'SH' + mise.read.lines.drop(1).join
      [ "$1" = --version ] && { echo "2026.11.0 linux-x64 (2026-11-01)"; exit 0; }
    SH
    mise.delete

    result = install(:linux)

    assert result.ok?, result.output
    assert_empty calls("curl").grep(/jdx/)
    assert_includes only_log(@home.join(".local/state/brain")), "mise: #{@bin}/mise"
  end

  test "takes the next free port when 8790 is taken, and records it" do
    result = install(:linux, "FAKE_BUSY_PORTS" => "8790 8791")

    assert result.ok?, result.output
    assert_equal "8792", @home.join(".local/share/brain/port").read.strip
    assert_includes @home.join(".config/systemd/user/#{LABEL}.service").read, %(Environment="PORT=8792")
    assert_includes calls("curl"), "http://127.0.0.1:8792/up"
  end

  test "runs again without losing anything: the same key, port and release, and one service" do
    assert install(:mac).ok?
    data = @home.join("Library/Application Support/Brain")
    key = data.join("master.key").read
    downloads = calls("curl").grep(/\.tar\.gz\z/).size

    result = install(:mac)

    assert result.ok?, result.output
    assert_equal key, data.join("master.key").read
    assert_equal "8790", data.join("port").read.strip
    assert_equal downloads, calls("curl").grep(/\.tar\.gz\z/).size, "the second run downloaded the release again"
    assert_equal 1, @home.join("Library/LaunchAgents").children.size
    assert_includes calls("launchctl"), "bootout gui/#{Process.uid}/#{LABEL}"
    assert_equal 2, calls("launchctl").grep(/\Abootstrap /).size
  end

  # The updater of an older Brain asks the release the same way (spec/08 §5), so what is installed and what an update brings are one text.
  test "writes the service's file and service.env byte for byte as the release says, on each system, in a folder with odd characters" do
    data = @home.join("pão & 100% \"meu\" $HOME")
    each_system(data) do |machine, instance, _folder|
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?

      files = Brain::Launcher::ServiceFiles.of(instance, Brain::Launcher::Service.new(instance, runner: nil, up: nil).environment)
      assert_equal files.text("service"), file_of(instance).binread, machine
      assert_equal files.text("environment"), instance.service_env_path.binread, machine
      assert_match(/#{Regexp.escape(instance.label)}/, files.text("environment"))
      assert_equal [ 0o600, 0o600 ], [ file_of(instance), instance.service_env_path ].map { it.stat.mode & 0o777 }
    end
  end

  test "gives a version installed by hand, the earlier one or a later one, the files that version writes" do
    data = @home.join(".local/share/brain")
    each_system(data) do |machine, instance, _folder|
      build_release
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      today = [ file_of(instance), instance.service_env_path ].map(&:binread)

      build_release(service_files: ServiceFilesRig::FUTURE)
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_match(/Nice/, file_of(instance).read)
      assert_match(/BRAIN_NOVO=1/, instance.service_env_path.read)

      build_release
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_equal today, [ file_of(instance), instance.service_env_path ].map(&:binread)
    end
  end

  test "refuses a version that does not say how the system starts it, with nothing registered" do
    build_release(service_files: nil)
    result = install(:linux)

    refute result.ok?
    assert_includes result.output, "é de antes deste instalador"
    assert_not @home.join(".local/share/brain-app/current").exist?
    assert_empty services(@home.join(".config/systemd/user"))
  end

  # "Iniciar o Brain com o sistema" turned off (P8-04f, Q-64): the service manager keeps the service from login, the file
  # says why, and a run of the installer starts Brain now and leaves both as they are.
  test "keeps Brain from opening at login on a new install of the same version, on each system, once the owner turned it off" do
    { mac: "Library/Application Support/Brain", linux: ".local/share/brain", wsl2: ".local/share/brain" }.each do |machine, folder|
      @state.join("up").delete if @state.join("up").exist?
      assert install(machine).ok?
      assert_not login_disabled?, "#{machine}: a first install opens Brain at login"
      choice = @home.join(folder, "login-start")
      choice.write("off\n")
      @state.join("login-disabled").write("")

      result = install(machine)
      assert result.ok?, "#{machine}: #{result.output}"
      assert @state.join("up").exist?, "#{machine}: Brain did not start now"
      assert login_disabled?, "#{machine}: the new install turned it on again"
      assert_equal "off\n", choice.read, machine

      choice.write("on\n")
      assert install(machine).ok?
      assert_not login_disabled?, "#{machine}: on again is on again"
      FileUtils.rm_rf([ @home.join(folder), @home.join(".local/share/brain-app") ])
    end
    named = (calls("launchctl") + calls("systemctl")).flat_map { it.split(" ", 3).last.scan(%r{(?<![\w/])/\S+}) }
    assert named.any?
    assert named.all? { it.start_with?(@root.to_s) }, "a service of this machine was named: #{named}"
  end

  test "opens Brain at login on a machine where an earlier Brain, gone with its data, was kept from it" do
    @state.join("login-disabled").write("")
    result = install(:mac)

    assert result.ok?, result.output
    assert_not login_disabled?
  end

  test "says so when the system does not keep Brain from login again, and when the start itself fails still does" do
    data = @home.join("Library/Application Support/Brain").tap(&:mkpath)
    data.join("login-start").write("off")
    refused = install(:mac, "FAKE_DISABLE_FAIL" => "1")
    assert refused.ok?, refused.output
    assert_includes refused.stdout, "⚠ o Brain vai abrir sozinho quando você entrar"

    @home.join("Library/LaunchAgents/#{LABEL}.plist").delete
    failed = install(:mac, "FAKE_BOOTSTRAP_FAIL" => "1")
    assert_not failed.ok?
    assert login_disabled?, "a start that failed left Brain opening at login"
  end

  # The installer's row of the matrix (LoginMatrixTest): what the file says × what the system says × whose the service was.
  # Every install leaves a login service of its own folder's, and another folder's as it was (#383); the acts are read
  # from the stubs' logs. One Brain is installed, and each meeting is an install of the same version over it.
  { mac: [ "darwin24", "launchctl" ], linux: [ "linux-gnu", "systemctl" ] }.each do |machine, (os, manager)|
    test "leaves the login as each meeting of the file, the system and the service asks, on #{machine}" do
      assert install(machine).ok?
      instance = Brain::Launcher::Instance.new(env: {}, home: @home, host_os: os, kernel_release: "6.8.0")
      service = instance.macos? ? instance.launchd_plist : instance.systemd_unit
      ours = service.read

      login_cells.each do |file, system, whose|
        cell = [ machine, file, system, whose ].join(" · ")
        met = meet(instance.login_start_path, service, file:, system:, whose:, ours:)
        result = install(machine, **(system == :absent ? { "FAKE_NO_LAUNCHD" => "1", "FAKE_NO_SYSTEMD" => "1" } : {}))
        assert result.ok?, "#{cell}: #{result.output}"

        # A name that is new to the system opens at login: only the one this folder had says otherwise.
        off = file == :off || (file == :unreadable && system == :off && whose != :other)
        acts = calls(manager).filter_map { it[/\b(enable|disable)\b/] }
        if system == :absent
          assert_empty acts, cell
        else
          assert_equal machine == :mac ? [ "enable", *("disable" if off) ] : [ off ? "disable" : "enable" ], acts, cell
          assert_equal [ off, :ours ], [ login_disabled?(instance.label), instance.login_service ], cell
          assert_equal whose == :other, instance.label != LABEL, "#{cell}: its name"
          assert_equal [ met, system == :off ], [ service.read, login_disabled? ], "#{cell}: another's was touched" if whose == :other
          assert_not_includes result.stdout, "outra pasta de dados", cell
          assert_equal %i[ other unreadable ].include?(whose), shared_mark.exist?, "#{cell}: the mark that keeps the versions"
        end
        assert_equal file == :off, install_logs.map(&:read).join.include?("como você escolheu"), "#{cell}: his choice, in the log"
        assert_equal file == :unreadable, result.stdout.include?("não consegui ler a sua escolha"), "#{cell}: a choice it cannot read"
      end
    end
  end

  test "leaves the login as it is when neither the choice nor the system can be read, and warns of no refusal that was none" do
    { mac: "Library/Application Support/Brain", linux: ".local/share/brain" }.each do |machine, folder|
      assert install(machine).ok?
      choice = @home.join(folder, "login-start").tap(&:mkpath)
      FileUtils.rm_f([ @state.join("launchctl.log"), @state.join("systemctl.log") ])
      silent = install(machine, "FAKE_LOGIN_SILENT" => "1")
      assert silent.ok?, silent.output
      assert_empty (calls("launchctl") + calls("systemctl")).grep(/\b(enable|disable) /), machine
      assert_includes silent.stdout, "ficou como estava"

      choice.rmdir
      choice.write("off")
      lost = install(machine, "FAKE_DISABLE_LOST" => "1")
      assert lost.ok?, lost.output
      assert login_disabled?
      assert_not_includes lost.stdout, "vai abrir sozinho", machine
      FileUtils.rm_rf([ @home.join(folder), @home.join(".local/share/brain-app"), @state.join("login-disabled"), @state.join("up") ])
    end
  end

  # Desinstalar of either then keeps the versions (Brain::Launcher::UninstallerTest).
  test "says in the app folder that Brains of two data folders run from it, however the first is named" do
    app = @home.join(".local/share/brain-app")
    first = @root.join("d'água da padaria")
    2.times { assert install(:linux, "BRAIN_DATA_DIR" => first.to_s).ok? }
    instance = ->(folder) { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => folder.to_s }, home: @home, host_os: "linux-gnu", kernel_release: "6.8.0") }
    assert_equal [ :ours, false ], [ instance.(first).command_owner, app.join("shared").exist? ], "the same folder again is no second Brain"

    assert install(:linux, "BRAIN_DATA_DIR" => @root.join("segunda").to_s).ok?
    assert app.join("shared").exist?
    assert_equal %i[ other ours ], [ first, @root.join("segunda") ].map { instance.(it).command_owner }
    assert_equal({ "versions" => :other }, Brain::Launcher::Uninstaller.staying(instance.(@root.join("segunda"))))
    assert_equal({ "icon" => :other, "command" => :other, "versions" => :other }, Brain::Launcher::Uninstaller.staying(instance.(first)), "each has its own service")
  end

  # The service and the command each say it: with one of them lost, the other still does.
  test "marks the app folder when it meets the service of a Brain whose command is gone, or the command of one whose service is" do
    { mac: "darwin24", linux: "linux-gnu" }.each do |machine, os|
      first, second = %w[ primeira segunda ].map { @root.join("#{it}-#{machine}") }
      instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => second.to_s }, home: @home, host_os: os, kernel_release: "6.8.0")
      services = instance.launchd_plist.dirname.then { instance.macos? ? it : instance.systemd_unit.dirname }
      [ instance.command_path, services ].each do |lost|
        FileUtils.rm_f(shared_mark)
        assert install(machine, "BRAIN_DATA_DIR" => first.to_s).ok?
        FileUtils.rm_rf([ lost, shared_mark ])
        assert install(machine, "BRAIN_DATA_DIR" => second.to_s).ok?
        assert_equal({ "versions" => :other }, Brain::Launcher::Uninstaller.staying(instance), "#{machine}: #{lost.basename} lost")
      end
    end
  end

  test "knows its own folder however it is written, and neither marks nor warns" do
    %i[ mac linux ].each do |machine|
      data = @root.join(%(d'água "da" & 100% <\\#{machine}>))
      link = @root.join("atalho-#{machine}")
      File.symlink(data, link)
      [ data, "#{data}/", link, "#{link}/", data ].each do |written|
        result = install(machine, "BRAIN_DATA_DIR" => written.to_s)
        assert result.ok?, result.output
        assert_not shared_mark.exist?, "#{machine}: #{written}"
        assert_not_includes result.stdout, "outra pasta de dados", "#{machine}: #{written}"
      end
      FileUtils.rm_rf(@home.join(".local/bin/brain3"))
      FileUtils.rm_rf([ @home.join("Library/LaunchAgents"), @home.join(".config/systemd") ])
    end
  end

  # A name for each data folder (#383). The Brain before it gave every folder the default name; an update inside Brain runs no
  # installer, so the service it had stays, and the next install moves it.
  test "gives a folder's service its own name on the next install, on each system, and leaves no login with two" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, folder|
      before_names { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
      assert_equal [ [ LABEL ], LABEL, :ours ], [ services(folder), instance.label, instance.login_service ], machine
      data.join("login-start").write("off")
      @state.join("login-disabled").write("")
      watch_moves(folder)

      result = install(machine, "BRAIN_DATA_DIR" => data.to_s)
      assert result.ok?, result.output
      own = instance.label
      assert_match(/\Aapp\.brain3\.[0-9a-f]{12}\z/, own)
      assert_equal [ [ own ], :ours ], [ services(folder), instance.login_service ], machine
      assert_equal [ own ], loaded, "#{machine}: one Brain runs"
      assert login_disabled?(own), "#{machine}: his choice did not go with it"
      assert_equal [ "" ], calls("moves"), "#{machine}: a service's file was there when the new one came"
      assert_not shared_mark.exist?, "#{machine}: the same folder is no second Brain"
      assert_not_includes result.stdout, "⚠", machine

      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_equal [ own ], services(folder), "#{machine}: the same name again"
    end
  end

  test "asks how the login was under the name the service had, when his choice cannot be read" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, _folder|
      before_names { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
      data.join("login-start").mkpath
      @state.join("login-disabled").write("")

      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_not_equal LABEL, instance.label
      assert login_disabled?(instance.label), machine
    end
  end

  # A Mac's disk ignores case, so the same folder typed in other letters has another address, and would have another name.
  test "keeps the name a folder's service has, whatever its address would make now" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, folder|
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      file_of(instance).then { it.rename(it.sub(instance.label, "app.brain3.aaaabbbbcccc")) }
      FileUtils.rm_f([ @state.join("up"), *@state.glob("{launchd-loaded,systemd-active}*") ])

      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_equal [ [ "app.brain3.aaaabbbbcccc" ], "app.brain3.aaaabbbbcccc" ], [ services(folder), instance.label ], machine
    end
  end

  test "leaves the service of another data folder as it is, whichever came first and whichever has the default name" do
    data = @root.join("dados-da-padaria")
    { "its own names" => false, "the default name taken by the other" => true }.each do |case_name, before|
      each_system(data) do |machine, other, folder|
        cell = "#{machine}: #{case_name}"
        first = -> { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
        before ? before_names(&first) : first.call
        theirs, was = other.label, services(folder)
        text = file_of(other).read
        [ @state.join("launchctl.log"), @state.join("systemctl.log") ].each { FileUtils.rm_f(it) }

        result = install(machine)
        assert result.ok?, "#{cell}: #{result.output}"
        standard = Brain::Launcher::Instance.new(env: {}, home: @home, host_os: MACHINE_OS.fetch(machine), kernel_release: "6.8.0")
        assert_equal [ before, :ours, :ours ], [ standard.label != LABEL, standard.login_service, other.login_service ], cell
        assert_equal [ (was + [ standard.label ]).sort, text ], [ services(folder), file_of(other).read ], cell
        assert_includes loaded, theirs, "#{cell}: the other's Brain was stopped"
        assert_empty (calls("launchctl") + calls("systemctl")).grep(/#{theirs}/), cell
        assert shared_mark.exist?, "#{cell}: Desinstalar of one would take the versions of both"
        assert_not_includes result.stdout, "⚠", cell

        # The other's next install moves it off the default name, and this one's next takes that name back.
        assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
        assert install(machine).ok?
        assert_equal [ LABEL, :ours, :ours, 2 ], [ standard.label, standard.login_service, other.login_service, services(folder).size ], cell
      end
    end
  end

  test "says there is a service of a data folder that is not there now, and leaves it" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, _folder|
      before_names { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
      moved = @root.join("mudou-#{machine}").tap { data.rename(it) }
      text = file_of(instance).read

      result = install(machine, "BRAIN_DATA_DIR" => moved.to_s)
      assert result.ok?, result.output
      assert_includes result.stdout, "⚠ o serviço de login #{LABEL} é de uma pasta de dados que não está aqui agora"
      assert_equal text, file_of(instance).read, machine
    end
  end

  # A version from before the names, installed again over this one (BRAIN_VERSION): it looks for the default name alone.
  test "goes back to the default name for a version that knows no other, and takes it from nobody" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, folder|
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      before_names do
        assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
        assert_equal [ [ LABEL ], [ LABEL ], :ours ], [ services(folder), loaded, instance.login_service ], machine
        text = file_of(instance).read

        FileUtils.rm_f([ @state.join("launchctl.log"), @state.join("systemctl.log"), @state.join("up") ])
        result = install(machine)
        assert result.ok?, result.output
        assert_includes result.stdout, "O serviço ficou com o outro"
        assert_equal [ text, [ LABEL ] ], [ file_of(instance).read, loaded ], machine
        assert_empty (calls("launchctl") + calls("systemctl")).grep(/#{LABEL}/), machine
        assert_includes calls("rails").last, "server|", "#{machine}: Brain runs with no service"
      end
    end
  end

  # Its own file, left there, would open it at login after all, and that version's launcher stops the default name alone.
  test "takes this folder's own service away when a version that knows only the default name finds it another's" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, folder|
      assert install(machine).ok?
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      own = instance.label
      assert_equal [ LABEL, own ].sort, services(folder)
      theirs = folder.glob("#{LABEL}.*").sole.read

      before_names do
        result = install(machine, "BRAIN_DATA_DIR" => data.to_s)
        assert result.ok?, result.output
        assert_includes result.stdout, "O serviço ficou com o outro"
        assert_equal [ [ LABEL ], theirs, [ LABEL ] ], [ services(folder), folder.glob("#{LABEL}.*").sole.read, loaded ], machine
        assert install_logs.none? { it.read.include?("#{own} agora se chama") }, machine
      end
    end
  end

  test "stops before anything moves when a service of the default name is loaded with no file, and installs after a restart" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, folder|
      before_names { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
      file_of(instance).delete

      refused = install(machine, "BRAIN_DATA_DIR" => data.to_s)
      assert_not refused.ok?, machine
      assert_includes refused.stdout, "reinicie o computador e tente de novo"
      assert_equal [ LABEL ], loaded, "#{machine}: whosever it is, it goes on"

      FileUtils.rm_f(@state.glob("{launchd-loaded,systemd-active}*"))
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_equal [ instance.label ], services(folder), machine
    end
  end

  # A tool that saved the file again (plutil's tabs, systemctl edit's bare value) changed how it is written, not whose it is.
  test "moves a service whose file another program wrote again, which the launcher knows too" do
    data = @root.join("dados-da-padaria")
    { mac: [ ->(text) { text.gsub(/^ +/) { "\t" * (it.size / 2) } }, ->(text) { text.gsub(%r{</key>\n +}, "</key>") } ],
      linux: [ ->(text) { text.gsub(/="([A-Z_]+=.*)"$/, '=\1') }, ->(text) { text.gsub(/^Environment="(.*)"$/, ' Environment = "\1" ') } ] }.each do |machine, rewrites|
      rewrites.each_with_index do |rewrite, at|
        each_system(data, only: machine) do |_machine, instance, folder|
          before_names { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
          file = file_of(instance)
          file.write(rewrite.call(was = file.read))
          assert_not_equal was, file.read
          assert_equal :ours, instance.login_service, "#{machine} #{at}"

          result = install(machine, "BRAIN_DATA_DIR" => data.to_s)
          assert result.ok?, "#{machine} #{at}: #{result.output}"
          assert_equal [ [ instance.label ], [ instance.label ], true ], [ services(folder), loaded, instance.label != LABEL ], "#{machine} #{at}"
        end
      end
    end
  end

  test "names the file that says no data folder, whose service is loaded, and installs once it is gone and the computer restarted" do
    data = @root.join("dados-da-padaria")
    each_system(data) do |machine, instance, folder|
      before_names { assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok? }
      file = file_of(instance).tap { it.write("bplist00") }

      refused = install(machine, "BRAIN_DATA_DIR" => data.to_s)
      assert_not refused.ok?, machine
      assert_includes refused.stdout, "apague o arquivo #{file.to_s.sub(@home.to_s, "~")}, reinicie o computador e tente de novo", machine
      assert_equal [ "bplist00", [ LABEL ] ], [ file.read, loaded ], machine

      file.delete
      FileUtils.rm_f(@state.glob("{launchd-loaded,systemd-active}*"))
      assert install(machine, "BRAIN_DATA_DIR" => data.to_s).ok?
      assert_equal [ instance.label ], services(folder), machine
    end
  end

  # The launcher changes only the service that runs its own data folder (Brain::Launcher::LoginStart), and knows it by the
  # words this installer writes.
  test "writes a service the launcher knows as this data folder's, whatever its name, and no other folder's" do
    { mac: "darwin24", linux: "linux-gnu" }.each do |machine, os|
      data = @root.join(%(da"dos & 100% <\\#{machine}>))
      result = install(machine, "BRAIN_DATA_DIR" => data.to_s)
      assert result.ok?, result.output

      changeable = lambda do |folder|
        instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => folder.to_s }, home: @home, host_os: os, kernel_release: "6.8.0")
        Brain::Launcher::LoginStart.new(instance, runner: FakeLauncherRunner.new { true }).changeable?
      end
      assert changeable.(data), machine
      [ @root.join("da"), "#{data}2", @home ].each { |other| assert_not changeable.(other), "#{machine}: #{other}" }
    end
  end

  test "refuses a release whose checksum does not match SHA256SUMS, and unpacks nothing" do
    sums = @releases.join("SHA256SUMS")
    sums.write(sums.read.gsub(/^\h{64}(?=  brain-\S+-linux-x86_64\.tar\.gz$)/, "0" * 64))

    result = install(:linux)

    refute result.ok?
    assert_includes result.stdout, "«Baixar o Brain»"
    assert_includes result.stdout, "não confere com o SHA-256"
    assert_not @home.join(".local/share/brain-app/current").exist?
    assert_empty @home.join(".local/share/brain-app/versions").children
  end

  test "downloads a missing mise from its pinned release and refuses one that does not match the pinned SHA-256" do
    @home.join(".local/bin/mise").delete
    fake = @root.join("fake-mise.tar.gz").tap { it.write("not mise") }

    result = install(:linux, "FAKE_MISE_TARBALL" => fake.to_s)

    refute result.ok?
    assert_includes result.stdout, "«Instalar o mise»"
    assert_includes result.stdout, "o mise baixado não confere com o SHA-256 esperado"
    assert_includes calls("curl"), "https://github.com/jdx/mise/releases/download/v2026.10.8/mise-v2026.10.8-linux-x64.tar.gz"
    assert_not @home.join(".local/bin/mise").exist?
  end

  # Brain 2: test_a_failed_step_is_named_and_logged_outside_the_real_home, test_error_and_warning_messages.
  test "names the failing step with its last error line, the log and the command to retry, and logs the stderr tail" do
    result = install(:linux, "FAKE_MISE_FAIL" => "rede cortada")

    refute result.ok?
    assert_includes result.stdout, "✗ A instalação parou no passo «Instalar o Ruby»."
    assert_includes result.stdout, "Mensagem: rede cortada"
    assert_match(%r{Registro: ~/\.local/state/brain/install-\d{8}-\d{6}\.log}, result.stdout)
    assert_includes result.stdout, "Para tentar de novo: sh #{SCRIPT}"
    log = only_log(@home.join(".local/state/brain"))
    assert_includes log, "INÍCIO passo=Instalar o Ruby"
    assert_includes log, "FIM passo=Instalar o Ruby código=1"
    assert_includes log, "stderr: baixando ruby"
    assert_includes log, "stderr: rede cortada"
    status = status_file(@home.join(".local/state/brain"))
    assert_equal [ "failed", "Instalar o Ruby", "rede cortada" ], status.values_at("result", "step", "message")
    assert_empty calls("rails"), "a step ran after the failure"
  end

  # Brain 2: test_copied_diagnostic_hides_the_home_the_user_and_the_key.
  test "keeps the home folder, the user's name and the environment out of the status the wizard copies" do
    result = install(:linux, "FAKE_DB_FAIL" => "1", "FAKE_USER" => "marina-demo", "HINDSIGHT_API_LLM_API_KEY" => "hsk-nao-pode-sair")

    refute result.ok?
    assert_includes result.stdout, "«Preparar o banco de dados»"
    text = @home.join(".local/state/brain/last-install.txt").read
    assert_includes text, "message=ActiveRecord::StatementInvalid: SQLite3::CantOpenException: unable to open database file at ~/pessoa-files"
    refute_includes text, @home.to_s
    refute_includes text, "marina-demo"
    refute_includes text, "hsk-nao-pode-sair"
    assert_match %r{^log=~/\.local/state/brain/install-}, text
    refute_includes result.stdout, @home.to_s
    assert_includes result.stdout, "unable to open database file at ~/marina-demo-files", "the card on screen keeps the user's own words"
  end

  test "escapes systemd's specifiers and quotes only where systemd unquotes" do
    data = @root.join("dados 100%")

    assert install(:linux, "BRAIN_DATA_DIR" => data.to_s).ok?
    unit = @home.join(".config/systemd/user").glob("*.service").sole.read
    assert_includes unit, %(Environment="BRAIN_DATA_DIR=#{@root}/dados 100%%"\n)
    assert_includes unit, "StandardOutput=append:#{@root}/dados 100%%/log/brain.log\n"
  end

  # Brain 2: test_log_dir_follows_the_system.
  test "logs under XDG_STATE_HOME when it is set" do
    state = @root.join("xdg-state")

    assert install(:linux, "XDG_STATE_HOME" => state.to_s).ok?
    assert only_log(state.join("brain")).present?
    assert state.join("brain/last-install.txt").exist?
  end

  test "names the wait for /up when Brain never answers" do
    @state.join("never-up").write("")
    result = install(:linux, "FAKE_NEVER_UP" => "1", "BRAIN_INSTALL_UP_TIMEOUT" => "1")

    refute result.ok?
    assert_includes result.stdout, "«Esperar o Brain responder»"
    assert_includes result.stdout, "o Brain não respondeu em http://127.0.0.1:8790/up"
  end

  # Brain 2: test_trap_cleans_tmpscript_on_early_exit.
  test "leaves nothing in TMPDIR, after a failure or a success" do
    install(:linux, "FAKE_MISE_FAIL" => "rede cortada")
    assert_empty @tmpdir.children

    assert install(:linux).ok?
    assert_empty @tmpdir.children
  end

  test "installs the version BRAIN_VERSION names and refuses a malformed one" do
    result = install(:linux, "BRAIN_VERSION" => "3.0")

    refute result.ok?
    assert_includes result.stdout, "BRAIN_VERSION=3.0 não é uma versão"

    assert install(:linux, "BRAIN_VERSION" => VERSION).ok?
  end

  test "runs under dash, Ubuntu's sh" do
    skip "dash is not installed" unless (dash = tool("dash"))

    result = install(:linux, shell: dash)

    assert result.ok?, result.output
  end

  test "pins the same mise as the release workflow, the one the tarballs are built with" do
    release = YAML.safe_load(Rails.root.join(".github/workflows/release.yml").read)
    pinned = release.dig("jobs", "build", "steps").find { it["uses"].to_s.start_with?("jdx/mise-action@") }.dig("with", "version")

    assert_equal pinned, File.read(SCRIPT)[/^MISE_VERSION=(\S+)$/, 1]
  end

  private
    Result = Struct.new(:stdout, :stderr, :status) do
      def ok? = status.success?
      def output = "#{stdout}\n--- stderr ---\n#{stderr}"
    end

    def install_env(machine, env)
      base = {
        "PATH" => @bin.to_s, "HOME" => @home.to_s, "TMPDIR" => @tmpdir.to_s, "USER" => "marina-demo",
        "FAKE_STATE" => @state.to_s, "FAKE_RUBY" => @ruby.to_s, "BRAIN_RELEASE_URL" => "file://#{@releases}",
        "BRAIN_INSTALL_NO_OPEN" => "1", "BRAIN_INSTALL_UP_TIMEOUT" => "5"
      }
      base.merge(MACHINES.fetch(machine)).merge(env).compact
    end

    def install(machine, shell: "sh", **env)
      stdout, stderr, status = Open3.capture3(install_env(machine, env), shell, SCRIPT, unsetenv_others: true, chdir: @root.to_s)
      Result.new(stdout, stderr, status)
    end

    def calls(name)
      file = @state.join("#{name}.log")
      file.exist? ? file.readlines(chomp: true) : []
    end

    MACHINE_OS = { mac: "darwin24", linux: "linux-gnu" }.freeze

    # Each system with nothing installed, the Brain of a data folder as its launcher reads it, and where the services' files are.
    def each_system(data, only: nil)
      MACHINE_OS.slice(*(only || MACHINE_OS.keys)).each do |machine, os|
        FileUtils.rm_rf([ data, *%w[ .local/share .local/state Library .config .local/bin/brain3 .local/bin/brain ].map { @home.join(it) }, *@state.children ])
        instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data.to_s }, home: @home, host_os: os, kernel_release: "6.8.0")
        yield machine, instance, file_of(instance).dirname
      end
    end

    # With the release of a Brain from before #383, whose launcher knows the default name alone.
    def before_names
      build_release(knows_names: false)
      yield
    ensure
      build_release
    end

    def file_of(instance) = instance.macos? ? instance.launchd_plist : instance.systemd_unit

    def services(folder) = folder.glob("app.brain3.*").map { it.basename.to_s.delete_suffix(it.extname) }.sort

    def loaded = @state.glob("{launchd-loaded,systemd-active}*").map { it.basename.to_s[/-(app\..+)\z/, 1] || LABEL }.sort

    # Notes, as a service's file is put in place, which others are there.
    def watch_moves(folder)
      real = tool("mv")
      @bin.join("mv").delete
      stub @bin.join("mv"), <<~SH
        case "$3" in '#{folder}'/*)
          there=
          for file in '#{folder}'/app.brain3.*; do case "$file" in *.tmp | *'*') ;; *) there="$there${file##*/} " ;; esac; done
          printf '%s\n' "$there" >>'#{@state}/moves.log' ;;
        esac
        exec #{real} "$@"
      SH
    end

    # Each value of the three beside each value of the others at least once: an install takes seconds, and 48 of them minutes.
    def shared_mark = @home.join(".local/share/brain-app/shared")

    def login_cells
      files, systems, services = LoginService::FILES, LoginService::SYSTEMS, LoginService::SERVICES
      files.product(systems).each_with_index.map { |(file, system), at| [ file, system, services[(at + at / 4) % 4] ] } +
        files.product(services).each_with_index.map { |(file, whose), at| [ file, systems[at % 2], whose ] }
    end

    def meet(choice, service, file:, system:, whose:, ours:)
      FileUtils.rm_rf([ choice, *service.dirname.glob("app.brain3.*"), choice.dirname.join("service.env"), shared_mark, *@state.glob("{login-disabled,launchd-loaded,systemd-active}*"), @state.join("up"), @state.join("launchctl.log"), @state.join("systemctl.log"), *install_logs ])
      file == :unreadable ? choice.mkpath : (choice.write("#{file}\n") unless file == :missing)
      @state.join("login-disabled").write("") if system == :off
      case whose
      when :ours then service.write(ours)
      when :other then service.write(ours.gsub(choice.dirname.to_s, @root.join("outra").to_s))
      when :unreadable then service.write("cortado")
      end
      service.read if service.exist?
    end

    def install_logs = %w[ Library/Logs/Brain .local/state/brain ].flat_map { @home.join(it).glob("install-*.log") }

    # Whether the fake service manager keeps Brain from opening at login.
    def login_disabled?(label = LABEL) = @state.join(label == LABEL ? "login-disabled" : "login-disabled-#{label}").exist?

    def only_log(dir)
      logs = dir.glob("install-*.log")
      assert_equal 1, logs.size, "expected one install log in #{dir}"
      logs.first.read.tap { refute_match(/command not found|not found$/, it, "a tool the installer or a stub needs is missing") }
    end

    def status_file(dir)
      dir.join("last-install.txt").readlines(chomp: true).to_h { it.split("=", 2) }
    end

    # A press in the window and a click on the icon, with nothing answering /up: whether each of them started Brain.
    def press
      Open3.capture2e({ "HOME" => @home.to_s, "FAKE_STATE" => @state.to_s }, press_script, "now")
      @state.join("pressed").readlines(chomp: true).last[/window=(\w+) icon=(\w+)/]
      { window: $1 == "true", icon: $2 == "true" }
    end

    def press_script
      @root.join("press").tap do |path|
        path.write(<<~RUBY)
          #!#{RbConfig.ruby} --disable-gems
          %w[ instance runner service ].each { require "#{Rails.root.join("lib/brain/launcher")}/\#{it}" }
          instance = Brain::Launcher::Instance.new(env: {}, home: ENV.fetch("HOME"), host_os: "linux-gnu", kernel_release: "6.8.0")
          started = lambda do |&press|
            starts = []
            runner = Object.new
            runner.define_singleton_method(:run) { |*argv, **| starts << argv if argv.include?("start"); Brain::Launcher::Runner::Result.new(ok: true, out: "", code: 0) }
            runner.define_singleton_method(:spawn_detached) { |*argv, **| starts << argv; true }
            press.call(Brain::Launcher::Service.new(instance, runner:, up: -> { false }, clock: (0..).each.method(:next), sleeper: ->(_) { }))
            starts.any?
          end
          window = started.call { it.start_once(timeout: 0) { "brain-abcdefghijkl" } }
          icon = started.call { it.ensure_running(timeout: 0) }
          File.write(File.join(ENV.fetch("FAKE_STATE"), "pressed"), "\#{ARGV[0]} window=\#{window} icon=\#{icon}\n", mode: "a")
        RUBY
        path.chmod(0o755)
      end.to_s
    end

    def tool(name)
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { File.join(it, name) }.find { File.executable?(it) }
    end

    def link_real_tools
      REAL_TOOLS.each do |name|
        path = tool(name) or next
        File.symlink(path, @bin.join(name))
      end
    end

    def stub(path, body)
      path = Pathname(path)
      path.dirname.mkpath
      path.write("#!/bin/sh\n#{body}\n")
      path.chmod(0o755)
    end

    def write_stubs
      real_id = tool("id")
      stub @bin.join("uname"), <<~SH
        case "$1" in -m) echo "$FAKE_UNAME_M" ;; -r) echo "$FAKE_UNAME_R" ;; *) echo "$FAKE_UNAME_S" ;; esac
      SH
      stub @bin.join("sysctl"), <<~SH
        case "$2" in sysctl.proc_translated) echo "${FAKE_TRANSLATED:-0}" ;; hw.optional.arm64) echo "${FAKE_TRANSLATED:-0}" ;; *) exit 1 ;; esac
      SH
      stub @bin.join("sw_vers"), %(echo "${FAKE_MACOS:-15.7.3}")
      stub @bin.join("id"), <<~SH
        if [ "$1" = -un ]; then echo "${FAKE_USER:-marina-demo}"; else exec #{real_id} "$@"; fi
      SH
      # Serves file:// from disk, answers 127.0.0.1 from the fake service's state, and refuses everything else.
      stub @bin.join("curl"), <<~'SH'
        out=; prev=; url=
        for arg in "$@"; do [ "$prev" = -o ] && out=$arg; prev=$arg; url=$arg; done
        printf '%s\n' "$url" >>"$FAKE_STATE/curl.log"
        case "$url" in
          file://*) [ -f "${url#file://}" ] || exit 37; cp "${url#file://}" "$out" ;;
          http://127.0.0.1:*/up) [ -f "$FAKE_STATE/up" ] || exit 7 ;;
          http://127.0.0.1:*/)
            port=${url#http://127.0.0.1:}; port=${port%/}
            case " $FAKE_BUSY_PORTS " in *" $port "*) exit 0 ;; esac
            [ -f "$FAKE_STATE/up" ] && [ "$(cat "$FAKE_STATE/up")" = "$port" ] && exit 0
            exit 7 ;;
          https://github.com/jdx/mise/*) [ -n "$FAKE_MISE_TARBALL" ] || exit 22; cp "$FAKE_MISE_TARBALL" "$out" ;;
          *) exit 6 ;;
        esac
      SH
      stub @home.join(".local/bin/mise"), <<~'SH'
        [ "$1" = --version ] && { echo "2026.10.8 linux-x64 (2026-10-08)"; exit 0; }
        printf '%s|%s|%s\n' "$*" "$MISE_RUBY_COMPILE" "$(pwd -P)" >>"$FAKE_STATE/mise.log"
        case "$1" in
          install) if [ -n "$FAKE_MISE_FAIL" ]; then echo "baixando ruby" >&2; echo "$FAKE_MISE_FAIL" >&2; exit 1; fi ;;
          where) echo "$FAKE_RUBY" ;;
        esac
      SH
      # The release's programs are shell here; a line of Ruby the installer writes itself is Ruby.
      stub @ruby.join("bin/ruby"), %([ "$1" = --disable-gems ] && exec '#{RbConfig.ruby}' "$@"; exec /bin/sh "$@")
      # Each service by its name: a service of the default name keeps the plain file names, any other adds its own.
      stub @bin.join("launchctl"), <<~'SH'
        printf '%s\n' "$*" >>"$FAKE_STATE/launchctl.log"
        name=${2##*/}
        [ "$1" = bootstrap ] && name=${3##*/} && name=${name%.plist}
        case "$name" in app.brain3.default | [0-9]*) of= ;; *) of="-$name" ;; esac
        case "$1" in
          print) case "$2" in gui/*/*) [ -f "$FAKE_STATE/launchd-loaded$of" ] ;; *) [ -z "$FAKE_NO_LAUNCHD" ] ;; esac ;;
          print-disabled)
            [ -z "$FAKE_LOGIN_SILENT" ] || exit 1
            if [ -f "$FAKE_STATE/login-disabled" ]; then echo '    "app.brain3.default" => disabled'; else echo '    "app.brain3.default" => enabled'; fi
            for file in "$FAKE_STATE"/login-disabled-*; do [ -f "$file" ] && printf '    "%s" => disabled\n' "${file##*/login-disabled-}"; done
            exit 0 ;;
          bootout) rm -f "$FAKE_STATE/launchd-loaded$of" "$FAKE_STATE/up" ;;
          enable) rm -f "$FAKE_STATE/login-disabled$of" ;;
          disable) [ -z "$FAKE_DISABLE_FAIL" ] || exit 1; touch "$FAKE_STATE/login-disabled$of"; [ -z "$FAKE_DISABLE_LOST" ] ;;
          bootstrap)
            if [ -f "$FAKE_STATE/login-disabled$of" ]; then echo "Bootstrap failed: 119: Service is disabled" >&2; exit 119; fi
            if [ -f "$FAKE_STATE/launchd-loaded$of" ]; then echo "Bootstrap failed: 5: Input/output error" >&2; exit 5; fi
            [ -z "$FAKE_BOOTSTRAP_FAIL" ] || exit 5
            touch "$FAKE_STATE/launchd-loaded$of"
            port=$(grep -A1 '<key>PORT</key>' "$3" | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p')
            [ -n "$FAKE_NEVER_UP" ] || printf '%s' "$port" >"$FAKE_STATE/up" ;;
        esac
      SH
      stub @bin.join("systemctl"), <<~'SH'
        printf '%s\n' "$*" >>"$FAKE_STATE/systemctl.log"
        [ "$1" = --user ] || exit 1
        [ "$3" = --quiet ] && set -- "$1" "$2" "$4"
        name=${3%.service}
        case "$name" in app.brain3.default | '') of= ;; *) of="-$name" ;; esac
        case "$2" in
          show-environment) [ -z "$FAKE_NO_SYSTEMD" ] ;;
          daemon-reload) ;;
          is-enabled) [ -z "$FAKE_LOGIN_SILENT" ] || exit 1; if [ -f "$FAKE_STATE/login-disabled$of" ]; then echo disabled; exit 1; else echo enabled; fi ;;
          is-active) [ -f "$FAKE_STATE/systemd-active$of" ] ;;
          enable) rm -f "$FAKE_STATE/login-disabled$of" ;;
          disable) [ -z "$FAKE_DISABLE_FAIL" ] || exit 1; touch "$FAKE_STATE/login-disabled$of"; [ -z "$FAKE_DISABLE_LOST" ] ;;
          stop) rm -f "$FAKE_STATE/up" "$FAKE_STATE/systemd-active$of" ;;
          restart)
            port=$(sed -n 's/^Environment="PORT=\(.*\)"$/\1/p' "$HOME/.config/systemd/user/$3")
            touch "$FAKE_STATE/systemd-active$of"
            [ -n "$FAKE_NEVER_UP" ] || printf '%s' "$port" >"$FAKE_STATE/up" ;;
          *) exit 1 ;;
        esac
      SH
      %w[open xdg-open wslview].each { stub @bin.join(it), %(printf '%s\\n' "$1" >>"$FAKE_STATE/#{it == 'open' ? 'opened' : it}.log") }
      stub @bin.join("sudo"), %(printf '%s\\n' "$*" >>"$FAKE_STATE/sudo.log"; exit 1)
    end

    # One tarball per platform, each a fake app whose bin/rails records how it was called and plays its part.
    # `service_files` is the program that says what the service's file holds (nil for a release from before it); this checkout's by default.
    def build_release(knows_names: true, service_files: Rails.root.join("bin/service-files").read)
      stage = @root.join("stage")
      sums = %w[macos-arm64 macos-x86_64 linux-x86_64 linux-arm64].map do |platform|
        name = "brain-#{VERSION}-#{platform}"
        dir = stage.join(name).tap(&:mkpath)
        dir.join("mise.toml").write(%([tools]\nruby = "#{RUBY_PIN}"\n))
        dir.join("lib/brain/launcher").mkpath
        dir.join("lib/brain/launcher/instance.rb").write(knows_names ? Rails.root.join("lib/brain/launcher/instance.rb").read : "")
        dir.join("lib/brain/launcher/service_files.rb").write(Rails.root.join("lib/brain/launcher/service_files.rb").read)
        dir.join("bin").mkpath
        service_files ? dir.join("bin/service-files").write(service_files) : FileUtils.rm_f(dir.join("bin/service-files"))
        # The detached server starts with `env -i`, so the fake app finds its state by path, not by FAKE_STATE.
        stub dir.join("bin/rails"), <<~SH.gsub("$FAKE_STATE", @state.to_s)
          printf '%s|%s|%s|%s|%s|%s|%s|%s\\n' "$*" "$RAILS_ENV" "$BRAIN_DATA_DIR" "$BOOTSNAP_CACHE_DIR" "$BRAIN_PREVIEW" "$BRAIN_PREVIEW_HOSTS" "$LEAK_PROBE" "$BRAIN_DEMO" >>"$FAKE_STATE/rails.log"
          case "$1" in brain:install:storage | db:prepare) [ -z "$FAKE_PRESS" ] || "$FAKE_PRESS" "$1" ;; esac
          case "$1" in
            brain:install:credentials)
              if [ -f "$BRAIN_DATA_DIR/master.key" ]; then echo kept; exit 0; fi
              (umask 077; printf 'key-%s' "$$" >"$BRAIN_DATA_DIR/master.key"; printf 'enc' >"$BRAIN_DATA_DIR/credentials.yml.enc")
              echo created ;;
            brain:install:storage)
              if [ -n "$FAKE_DB_MOVE_CUT" ]; then
                # Two sets: the first moves whole, the second is cut short after its -wal (the main file moves last).
                mkdir -p "$BRAIN_DATA_DIR/storage"
                echo "moving: production"
                for f in "$BRAIN_DATA_DIR"/production.sqlite3*; do mv "$f" "$BRAIN_DATA_DIR/storage/"; done
                echo "moving: production_cache"
                mv "$BRAIN_DATA_DIR/production_cache.sqlite3-wal" "$BRAIN_DATA_DIR/storage/"
                echo "Operation not permitted @ rb_file_s_rename" >&2
                exit 1
              elif [ -n "$FAKE_DB_MOVE_HANG" ]; then
                # Cut by a signal after the first set moved whole and the second moved its -wal.
                mkdir -p "$BRAIN_DATA_DIR/storage"
                echo "moving: production"
                for f in "$BRAIN_DATA_DIR"/production.sqlite3*; do mv "$f" "$BRAIN_DATA_DIR/storage/"; done
                echo "moving: production_cache"
                mv "$BRAIN_DATA_DIR/production_cache.sqlite3-wal" "$BRAIN_DATA_DIR/storage/"
                : >"$FAKE_STATE/hanging"
                sleep 30
              elif [ -n "$FAKE_DB_MOVE" ]; then
                mkdir -p "$BRAIN_DATA_DIR/storage"
                for f in "$BRAIN_DATA_DIR/$FAKE_DB_MOVE".sqlite3*; do mv "$f" "$BRAIN_DATA_DIR/storage/"; done
                echo "moved: $FAKE_DB_MOVE"
              else
                [ -n "$FAKE_DB_BOTH" ] && echo "in place" && echo "both: production" || echo "in place"
              fi ;;
            brain:install:storage_back)
              for name in $BRAIN_STORAGE_SETS; do
                for f in "$BRAIN_DATA_DIR/storage/$name".sqlite3*; do [ -e "$f" ] && mv "$f" "$BRAIN_DATA_DIR/"; done
              done ;;
            db:prepare)
              if [ -n "$FAKE_DB_FAIL" ]; then
                echo "ActiveRecord::StatementInvalid: SQLite3::CantOpenException: unable to open database file at $HOME/$(id -un)-files" >&2
                exit 1
              fi
              [ -e "$BRAIN_DATA_DIR/storage/production.sqlite3" ] || : >"$BRAIN_DATA_DIR/storage/production.sqlite3" ;;
            server)
              if (: >&9) 2>/dev/null; then touch "$FAKE_STATE/server-lock"; fi
              [ -f "$FAKE_STATE/never-up" ] || printf '%s' "$PORT" >"$FAKE_STATE/up" ;;
          esac
        SH
        # The release's CLI, run by the brain3 command with the service's Ruby: it records what the installer asked of it.
        stub dir.join("bin/brain"), <<~SH.gsub("$FAKE_STATE", @state.to_s)
          [ "$*" = "icon name" ] && { printf '%s\\n' "$FAKE_APP_NAME"; exit 0; }
          printf '%s|%s|%s\\n' "$*" "$BRAIN_DATA_DIR" "$BRAIN_APP_DIR" >>"$FAKE_STATE/brain.log"
          [ "$1" = icon ] && [ -n "$FAKE_PRESS" ] && "$FAKE_PRESS" icon
          if [ "$1" = open ] && (: >&9) 2>/dev/null; then touch "$FAKE_STATE/open-lock"; fi
          [ "$1" = open ] && [ -n "$FAKE_OPEN_FAIL" ] && exit 1
          [ "$1" = icon ] && [ -n "$FAKE_ICON_FAIL" ] && { echo "o Windows recusou o atalho" >&2; exit 1; }
          exit 0
        SH
        tarball = @releases.join("#{name}.tar.gz")
        system({ "COPYFILE_DISABLE" => "1" }, "tar", "-czf", tarball.to_s, "-C", stage.to_s, name, exception: true)
        "#{Digest::SHA256.file(tarball).hexdigest}  #{tarball.basename}\n"
      end
      @releases.join("SHA256SUMS").write((sums << intel_ruby(stage)).join)
    end

    # Intel's Ruby, as script/release-ruby packs it: the same stand-in the fake mise gives the others.
    def intel_ruby(stage, program: "ruby")
      FileUtils.rm_rf(stage.join("ruby-#{RUBY_PIN}"))
      FileUtils.mkdir_p(stage.join("ruby-#{RUBY_PIN}/bin"))
      FileUtils.cp(@ruby.join("bin/ruby"), stage.join("ruby-#{RUBY_PIN}/bin/#{program}"))
      tarball = @releases.join("ruby-#{RUBY_PIN}-macos-x86_64.tar.gz")
      system({ "COPYFILE_DISABLE" => "1" }, "tar", "-czf", tarball.to_s, "-C", stage.to_s, "ruby-#{RUBY_PIN}", exception: true)
      "#{Digest::SHA256.file(tarball).hexdigest}  #{tarball.basename}\n"
    end
end
