require "test_helper"
require "open3"
require "digest"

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
  REAL_TOOLS = %w[sh cat mkdir rm mv cp ln chmod touch tar gzip sed grep tr date head tail cut sleep mktemp dirname nohup env sha256sum shasum].freeze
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
    assert_equal "Brain instalado. Abra pelo ícone Brain.", result.stdout.lines.last.strip

    app = @home.join(".local/share/brain-app")
    data = @home.join(".local/share/brain")
    release = "brain-#{VERSION}-linux-x86_64"
    assert_equal "versions/#{release}", app.join("current").readlink.to_s
    assert app.join("current/bin/rails").exist?

    assert_includes calls("mise"), "install ruby@#{RUBY_PIN}|false|#{app.realpath}"
    assert_equal 0o700, data.stat.mode & 0o777
    assert_equal 0o600, data.join("master.key").stat.mode & 0o777
    rails = calls("rails")
    assert_equal [ "brain:install:credentials", "db:prepare" ], rails.map { it.split("|").first }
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

  # Brain 2: the INÍCIO/FIM markers and last-install.txt of test_install_log.py.
  test "logs every step with its start, end, command and exit code, and records the run's status" do
    result = install(:linux)
    assert result.ok?, result.output

    log = only_log(@home.join(".local/state/brain"))
    steps = [ "Conferir o sistema", "Instalar o mise", "Baixar o Brain", "Instalar o Ruby", "Preparar a pasta de dados", "Criar as chaves",
              "Parar o Brain em execução", "Preparar o banco de dados", "Escolher a porta", "Ativar a versão", "Registrar o serviço de login", "Esperar o Brain responder" ]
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

  test "registers a launchd agent on an Apple Silicon Mac and opens the browser on a one-time session link" do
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
    if (plutil = tool("plutil"))
      assert system(plutil, "-lint", "-s", @home.join("Library/LaunchAgents/#{LABEL}.plist").to_s), "the plist is not a valid property list"
    end
    assert_equal [ "print gui/#{Process.uid}", "print gui/#{Process.uid}/#{LABEL}", "bootstrap gui/#{Process.uid} #{@home}/Library/LaunchAgents/#{LABEL}.plist" ],
      calls("launchctl")

    opened = calls("opened")
    assert_equal 1, opened.size
    code = opened.first[%r{\Ahttp://127\.0\.0\.1:8790/session/new\?code=([A-Za-z0-9]{43})\z}, 1]
    assert code, opened.first
    assert_equal code, data.join("launch-code").read
    assert_equal 0o600, data.join("launch-code").stat.mode & 0o777
    log = only_log(@home.join("Library/Logs/Brain"))
    refute_includes log, code, "the one-time code reached the log"
    refute_includes result.output, code, "the one-time code reached the terminal"
  end

  test "takes an Apple Silicon Mac whose shell runs under Rosetta as arm64" do
    result = install(:rosetta)

    assert result.ok?, result.output
    assert_equal "versions/brain-#{VERSION}-macos-arm64", @home.join(".local/share/brain-app/current").readlink.to_s
  end

  test "refuses an Intel Mac in plain words, before downloading or compiling anything" do
    result = install(:intel_mac)

    refute result.ok?
    assert_includes result.stdout, "«Conferir o sistema»"
    assert_includes result.stdout, "Este Mac tem processador Intel, e o Brain 3 ainda não instala em Macs Intel."
    assert_empty calls("curl")
    assert_empty calls("mise")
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

  test "under WSL2 without systemd, starts Brain now, says how to turn systemd on and opens the Windows browser" do
    result = install(:wsl2, "FAKE_NO_SYSTEMD" => "1", "BRAIN_INSTALL_NO_OPEN" => nil)

    assert result.ok?, result.output
    assert_includes result.stdout, "⚠ o systemd não está ligado neste WSL"
    assert_includes result.stdout, "[boot] systemd=true"
    assert_equal [ "--user show-environment" ], calls("systemctl")
    assert_includes calls("rails").map { it.split("|").first }, "server"
    assert_match %r{\Ahttp://127\.0\.0\.1:8790/session/new\?code=}, calls("wslview").first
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

  test "keeps the one-time code out of the log when the browser does not open, and voids it" do
    stub @bin.join("open"), %(printf '%s\\n' "$1" >>"$FAKE_STATE/opened.log"; echo "LSOpenURLsWithRole() failed for $1" >&2; exit 1)

    result = install(:mac, "BRAIN_INSTALL_NO_OPEN" => nil)

    assert result.ok?, result.output
    code = calls("opened").first[/code=([A-Za-z0-9]{43})/, 1]
    assert code
    assert_includes result.stdout, "⚠ não consegui abrir o navegador; abra http://127.0.0.1:8790 nele."
    refute_includes only_log(@home.join("Library/Logs/Brain")), code
    refute_includes result.output, code
    assert_not @home.join("Library/Application Support/Brain/launch-code").exist?, "a code no browser received stays redeemable"
  end

  test "starts the detached Brain with the service's environment only" do
    result = install(:linux, "FAKE_NO_SYSTEMD" => "1", "BRAIN_PREVIEW" => "1", "BRAIN_PREVIEW_HOSTS" => "evil.example.test", "LEAK_PROBE" => "1")

    assert result.ok?, result.output
    servers = calls("rails").select { it.start_with?("server|") }
    assert_equal 1, servers.size
    assert_equal [ "server", "production", @home.join(".local/share/brain").to_s, @home.join(".local/share/brain/tmp/cache").to_s, "", "", "" ],
      servers.first.split("|", -1)
    assert calls("rails").all? { it.split("|", -1)[4].empty? }, "BRAIN_PREVIEW reached the installed Brain"
    # The installer's own steps see the shell's LEAK_PROBE; only `env -i` keeps it from the server.
    assert_includes calls("rails").find { it.start_with?("db:prepare|") }, "|1"
  end

  test "sets the preview's switch and hosts empty in the service, so a session's BRAIN_PREVIEW never reaches it" do
    assert install(:linux).ok?
    unit = @home.join(".config/systemd/user/#{LABEL}.service").read
    assert_includes unit, %(Environment="BRAIN_PREVIEW="\n)
    assert_includes unit, %(Environment="BRAIN_PREVIEW_HOSTS="\n)

    assert install(:mac).ok?
    plist = @home.join("Library/LaunchAgents/#{LABEL}.plist").read
    assert_includes plist, "<key>BRAIN_PREVIEW</key>\n    <string></string>"
    assert_includes plist, "<key>BRAIN_PREVIEW_HOSTS</key>\n    <string></string>"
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
    unit = @home.join(".config/systemd/user/#{LABEL}.service").read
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

    def install(machine, shell: "sh", **env)
      base = {
        "PATH" => @bin.to_s, "HOME" => @home.to_s, "TMPDIR" => @tmpdir.to_s, "USER" => "marina-demo",
        "FAKE_STATE" => @state.to_s, "FAKE_RUBY" => @ruby.to_s, "BRAIN_RELEASE_URL" => "file://#{@releases}",
        "BRAIN_INSTALL_NO_OPEN" => "1", "BRAIN_INSTALL_UP_TIMEOUT" => "5"
      }
      stdout, stderr, status = Open3.capture3(base.merge(MACHINES.fetch(machine)).merge(env).compact, shell, SCRIPT,
        unsetenv_others: true, chdir: @root.to_s)
      Result.new(stdout, stderr, status)
    end

    def calls(name)
      file = @state.join("#{name}.log")
      file.exist? ? file.readlines(chomp: true) : []
    end

    def only_log(dir)
      logs = dir.glob("install-*.log")
      assert_equal 1, logs.size, "expected one install log in #{dir}"
      logs.first.read.tap { refute_match(/command not found|not found$/, it, "a tool the installer or a stub needs is missing") }
    end

    def status_file(dir)
      dir.join("last-install.txt").readlines(chomp: true).to_h { it.split("=", 2) }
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
      stub @ruby.join("bin/ruby"), 'exec /bin/sh "$@"'
      stub @bin.join("launchctl"), <<~'SH'
        printf '%s\n' "$*" >>"$FAKE_STATE/launchctl.log"
        case "$1" in
          print) case "$2" in gui/*/*) [ -f "$FAKE_STATE/launchd-loaded" ] ;; *) true ;; esac ;;
          bootout) rm -f "$FAKE_STATE/launchd-loaded" "$FAKE_STATE/up" ;;
          bootstrap)
            if [ -f "$FAKE_STATE/launchd-loaded" ]; then echo "Bootstrap failed: 5: Input/output error" >&2; exit 5; fi
            touch "$FAKE_STATE/launchd-loaded"
            port=$(grep -A1 '<key>PORT</key>' "$3" | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p')
            [ -n "$FAKE_NEVER_UP" ] || printf '%s' "$port" >"$FAKE_STATE/up" ;;
        esac
      SH
      stub @bin.join("systemctl"), <<~'SH'
        printf '%s\n' "$*" >>"$FAKE_STATE/systemctl.log"
        [ "$1" = --user ] || exit 1
        case "$2" in
          show-environment) [ -z "$FAKE_NO_SYSTEMD" ] ;;
          daemon-reload | enable) ;;
          stop) rm -f "$FAKE_STATE/up" ;;
          restart)
            port=$(sed -n 's/^Environment="PORT=\(.*\)"$/\1/p' "$HOME/.config/systemd/user/$3")
            [ -n "$FAKE_NEVER_UP" ] || printf '%s' "$port" >"$FAKE_STATE/up" ;;
          *) exit 1 ;;
        esac
      SH
      %w[open xdg-open wslview].each { stub @bin.join(it), %(printf '%s\\n' "$1" >>"$FAKE_STATE/#{it == 'open' ? 'opened' : it}.log") }
      stub @bin.join("sudo"), %(printf '%s\\n' "$*" >>"$FAKE_STATE/sudo.log"; exit 1)
    end

    # One tarball per platform, each a fake app whose bin/rails records how it was called and plays its part.
    def build_release
      stage = @root.join("stage")
      sums = %w[macos-arm64 linux-x86_64 linux-arm64].map do |platform|
        name = "brain-#{VERSION}-#{platform}"
        dir = stage.join(name).tap(&:mkpath)
        dir.join("mise.toml").write(%([tools]\nruby = "#{RUBY_PIN}"\n))
        # The detached server starts with `env -i`, so the fake app finds its state by path, not by FAKE_STATE.
        stub dir.join("bin/rails"), <<~SH.gsub("$FAKE_STATE", @state.to_s)
          printf '%s|%s|%s|%s|%s|%s|%s\\n' "$*" "$RAILS_ENV" "$BRAIN_DATA_DIR" "$BOOTSNAP_CACHE_DIR" "$BRAIN_PREVIEW" "$BRAIN_PREVIEW_HOSTS" "$LEAK_PROBE" >>"$FAKE_STATE/rails.log"
          case "$1" in
            brain:install:credentials)
              if [ -f "$BRAIN_DATA_DIR/master.key" ]; then echo kept; exit 0; fi
              (umask 077; printf 'key-%s' "$$" >"$BRAIN_DATA_DIR/master.key"; printf 'enc' >"$BRAIN_DATA_DIR/credentials.yml.enc")
              echo created ;;
            db:prepare)
              if [ -n "$FAKE_DB_FAIL" ]; then
                echo "ActiveRecord::StatementInvalid: SQLite3::CantOpenException: unable to open database file at $HOME/$(id -un)-files" >&2
                exit 1
              fi
              : >"$BRAIN_DATA_DIR/production.sqlite3" ;;
            server) [ -f "$FAKE_STATE/never-up" ] || printf '%s' "$PORT" >"$FAKE_STATE/up" ;;
          esac
        SH
        tarball = @releases.join("#{name}.tar.gz")
        system({ "COPYFILE_DISABLE" => "1" }, "tar", "-czf", tarball.to_s, "-C", stage.to_s, name, exception: true)
        "#{Digest::SHA256.file(tarball).hexdigest}  #{tarball.basename}\n"
      end
      @releases.join("SHA256SUMS").write(sums.join)
    end
end
