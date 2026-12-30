require "test_helper"
require "open3"
require_relative "../../../support/login_service"

# Desinstalar (spec/08 §9): only what the owner ticked leaves, only what carries Brain 3's mark, and the data folder
# stays unless he asked to delete it and typed its name. Every case runs on a temporary home with stub tools; the
# folders the uninstaller must never delete are only ever handed to its check, never to a removal.
class Brain::Launcher::UninstallerTest < ActiveSupport::TestCase
  setup do
    @home = Pathname(Dir.mktmpdir("brain-uninstall-"))
    @data = @home.join(".local/share/brain").tap(&:mkpath)
    @data.join("storage").mkpath
    @data.join("master.key").write("chave-da-padaria-demo")
    @data.join("credentials.yml.enc").write("credenciais")
    @data.join("storage/production.sqlite3").write("as tarefas da padaria")
    @app = @home.join(".local/share/brain-app")
    @app.join("versions/brain-3.0.0-linux-x86_64/bin").mkpath
    File.symlink("versions/brain-3.0.0-linux-x86_64", @app.join("current"))
    @bin = @home.join(".local/bin").tap(&:mkpath)
    @bin.join("brain3").write(LoginService.command(@data))
    @bin.join("mise").write("#!/bin/sh\n")
    @unit = @home.join(".config/systemd/user/app.brain3.default.service").tap { it.dirname.mkpath }
    @unit.write(LoginService.file(@data, macos: false))
    @desktop = @home.join(".local/share/applications/brain3.desktop").tap { it.dirname.mkpath }
    @desktop.write("[Desktop Entry]\nX-Brain3-Launcher=true\n")
    @runner = FakeLauncherRunner.new { true }
  end

  teardown { FileUtils.rm_rf(@home) }

  test "removes the service, the icon, the commands and the versions on Linux, and keeps the data folder" do
    @bin.join("brain").write(LoginService.command(@data))

    removed = uninstaller.call(items: %w[ service icon command versions ])

    assert_equal %w[ service icon command versions ], removed
    [ @unit, @desktop, @bin.join("brain3"), @bin.join("brain"), @app ].each { assert_not it.exist?, it.to_s }
    assert_equal "as tarefas da padaria", @data.join("storage/production.sqlite3").read
    assert @bin.join("mise").exist?
    assert_equal [ "disable", "daemon-reload", "stop" ], @runner.commands("systemctl").map { it.argv[2] }
  end

  # The window's address starts Brain (StartLink): a press while the removal runs must find nothing to start.
  test "takes the window's address back before the service goes, and lets no start in until it is done" do
    link = Brain::Launcher::StartLink.new(instance, runner: FakeLauncherRunner.new { |argv| argv[1] == "query" ? "#{link.desktop_entry.basename}\n" : true })
    link.register
    assert link.address
    test = self
    unit = @unit
    home = @home
    seen = []
    runner = FakeLauncherRunner.new do |argv|
      if argv[0] == "systemctl"
        pressed = FakeLauncherRunner.new { true }
        other = Brain::Launcher::Instance.new(env: {}, home:, host_os: "linux-gnu", kernel_release: "6.8")
        Brain::Launcher::Service.new(other, runner: pressed, up: -> { false }).alone { |mine| seen << [ argv[2], link.address, mine ] }
        test.assert_empty pressed.calls
      end
      true
    end

    uninstaller(runner).call(items: %w[ service ])

    assert_equal [ [ "disable", nil, false ], [ "daemon-reload", nil, false ], [ "stop", nil, false ] ], seen
    assert_not unit.exist?
    assert_not link.root.exist?
    assert_not link.desktop_entry.exist?
  end

  test "waits a few seconds for a start that is on its way" do
    lock = File.open(@data.join("tmp").tap(&:mkpath).join("start.lock"), File::RDWR | File::CREAT)
    lock.flock(File::LOCK_EX)
    held = true
    ending = Thread.new { sleep 0.5; held = false; lock.close }
    seen = []

    uninstaller(FakeLauncherRunner.new { seen << held }).call(items: %w[ service ])

    ending.join
    assert_not_empty seen
    assert_not_includes seen, true, "it began to remove while Brain was starting"
  end

  test "removes the service where the folder of the window's entry takes no change" do
    link = Brain::Launcher::StartLink.new(instance, runner: FakeLauncherRunner.new { |argv| argv[1] == "query" ? "#{link.desktop_entry.basename}\n" : true })
    link.register
    link.desktop_entry.dirname.chmod(0o500)

    assert_equal %w[ service ], uninstaller.call(items: %w[ service ])
    assert_not @unit.exist?
    assert_not link.root.exist?, "what the entry runs is gone, so what is left of it starts nothing"
  ensure
    link&.desktop_entry&.dirname&.chmod(0o700)
  end

  test "leaves the window's address while the service stays" do
    link = Brain::Launcher::StartLink.new(instance, runner: FakeLauncherRunner.new { |argv| argv[1] == "query" ? "#{link.desktop_entry.basename}\n" : true })
    link.register

    uninstaller.call(items: %w[ icon ])

    assert link.address
  end

  test "leaves a brain command and an icon that are not Brain 3's" do
    @bin.join("brain").write("#!/bin/sh\nexec ~/Brain2/brain \"$@\"\n")
    @desktop.write("[Desktop Entry]\nName=Brain\n")

    uninstaller.call(items: %w[ icon command ])

    assert @bin.join("brain").exist?, "Brain 2's command went"
    assert @desktop.exist?, "an icon without Brain 3's mark went"
    assert_not @bin.join("brain3").exist?
  end

  test "removes only what was ticked" do
    assert_equal %w[ icon ], uninstaller.call(items: %w[ icon ])

    assert @unit.exist?
    assert @app.exist?
    assert @bin.join("brain3").exist?
  end

  # What Desinstalar removes, in every meeting of whose the service is, whose the command is, and what else says that another
  # Brain runs from the app folder. The versions go only when all three allow it; whatever may be another Brain's stays. While the
  # service's file cannot be read nothing goes at all: that system may start this Brain again.
  %w[ darwin24 linux-gnu ].each do |os|
    test "keeps what is another data folder's Brain's, or may be, on #{os}" do
      LoginService::SERVICES.product(LoginService::SERVICES, %i[ alone marked standard ]).each_with_index do |(service, command, sharing), at|
        cell = [ os, service, command, sharing ].join(" · ")
        fake = LoginService.new(@home.join("celula-#{at}"), os:, service:, data_dir: ("minha" if sharing == :standard))
        instance = fake.instance
        lay_out(fake, command:, sharing:)
        service_file = instance.macos? ? instance.launchd_plist : instance.systemd_unit
        if service == :unreadable
          assert_refused_whole fake, service_file, cell
          next
        end
        staying = Brain::Launcher::Uninstaller.staying(instance)

        removed = Brain::Launcher::Uninstaller.new(instance, runner: fake.runner).call(items: %w[ service icon command versions ])

        foreign = %i[ other unreadable ]
        kept = [ *("service" if foreign.include?(service)), *(%w[ icon command ] if foreign.include?(command)),
          *("versions" if foreign.include?(service) || foreign.include?(command) || sharing != :alone) ]
        assert_equal kept, staying.keys, "#{cell}: what the page says stays"
        assert_empty removed & kept, cell
        assert_equal kept.include?("versions"), instance.app_dir.join("versions/brain-3.0.0/bin").exist?, "#{cell}: the versions"
        assert_equal foreign.include?(service), service_file.exist?, "#{cell}: the service's file"
        assert_equal foreign.include?(command), instance.command_path.exist?, "#{cell}: the command"
        assert_equal foreign.include?(command), Brain::Launcher::Icon.new(instance, runner: fake.runner).desktop_entry.exist?, "#{cell}: the icon" unless instance.macos?
        assert_empty fake.acts, "#{cell}: another's service was touched" if foreign.include?(service)
      end
    end
  end

  test "still stops this Brain, and deletes its data when asked, with the service of another data folder left alone" do
    @unit.write(LoginService.file(@home.join("outra"), macos: false))
    puma = Process.spawn("sleep", "30")
    @data.join("tmp").mkpath
    @data.join("tmp/server.pid").write(puma.to_s)
    runner = with_real_state { |argv| argv.include?("command=") ? "puma 7.0 (tcp://127.0.0.1:8790) [brain]" : true }

    assert_equal %w[ icon command data ], uninstaller(runner).call(items: %w[ service icon command versions ], confirmation: "brain")
    assert_equal [ false, true, true ], [ @data, @unit, @app ].map(&:exist?)
    assert_not_nil exit_of(puma), "this Brain still runs"
  ensure
    reap(puma)
  end

  test "unregisters the launchd agent on macOS and removes Brain 3.app only when it is Brain 3's" do
    plist = @home.join("Library/LaunchAgents/app.brain3.default.plist").tap { it.dirname.mkpath }
    plist.write(LoginService.file(@home.join("Library/Application Support/Brain"), macos: true))
    bundle = @home.join("Applications/Brain 3.app/Contents").tap(&:mkpath).dirname
    @bin.join("brain3").write(LoginService.command(@home.join("Library/Application Support/Brain")))
    runner = FakeLauncherRunner.new { |argv| argv[0] == "plutil" ? "app.brain3.launcher\n" : true }

    removed = uninstaller(runner, os: "darwin24").call(items: %w[ service icon ])

    assert_equal %w[ service icon ], removed
    assert_not plist.exist?
    assert_not bundle.exist?
    assert_equal [ "bootout", "gui/#{Process.uid}/app.brain3.default" ], runner.commands("launchctl").last.argv.drop(1)

    renamed = @home.join("Applications/Brain.app").tap { it.join("Contents").mkpath }
    assert_equal %w[ icon ], uninstaller(runner, os: "darwin24").call(items: %w[ icon ])
    assert_not renamed.exist?, "the name it has after the switch from Brain 2"

    bundle.join("Contents").mkpath
    other = FakeLauncherRunner.new { |argv| argv[0] == "plutil" ? "com.example.brain\n" : true }
    assert_empty uninstaller(other, os: "darwin24").call(items: %w[ icon ])
    assert bundle.exist?
  end

  test "deletes the data folder when its name is typed, spaces around it aside, and the service goes too" do
    uninstaller.call(items: %w[ service ], confirmation: "  brain  ")

    assert_not @data.exist?
  end

  test "never deletes a folder that has no master.key and credentials of Brain's, even when its name is typed" do
    documents = @home.join("Documentos").tap(&:mkpath)
    documents.join("contrato.txt").write("o contrato da padaria")
    [ [], [ "master.key" ], [ "credentials.yml.enc" ] ].each do |files|
      FileUtils.rm_rf(documents.children)
      files.each { documents.join(it).write("x") }
      instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => documents.to_s }, home: @home, host_os: "linux-gnu", kernel_release: "6.8")
      error = assert_raises(Brain::Launcher::Uninstaller::Error) { Brain::Launcher::Uninstaller.new(instance, runner: @runner).call(items: %w[ service ], confirmation: "Documentos") }
      assert_includes error.message, "master.key"
    end

    assert documents.exist?
    assert @unit.exist?, "a refused uninstall removed the service"
  end

  test "never removes an app folder that is the home folder, one above it or one right under the root" do
    [ @home, @home.dirname, Pathname("/tmp") ].each do |dir|
      instance = Brain::Launcher::Instance.new(env: { "BRAIN_APP_DIR" => dir.to_s }, home: @home, host_os: "linux-gnu", kernel_release: "6.8")
      check = Brain::Launcher::Uninstaller.new(instance, runner: @runner)

      error = assert_raises(Brain::Launcher::Uninstaller::Error, dir.to_s) { check.check!(%w[ service versions ], false, nil) }
      assert_includes error.message, "versões"
    end
    assert @app.exist?
  end

  test "keeps the data folder for any other answer" do
    [ "", "Brain", "BRAIN", "brai", "brain ", "brain ", "brain\u0085", "../brain", "brain/", "brain-app" ].each do |typed|
      error = assert_raises(Brain::Launcher::Uninstaller::Error, typed.inspect) { uninstaller.call(items: %w[ service ], confirmation: typed) }
      assert_equal "o nome digitado não é o da pasta de dados", error.message
    end

    assert @data.join("storage/production.sqlite3").exist?
    assert @unit.exist?, "a refused uninstall removed something"
  end

  test "refuses to remove the versions or delete the data while the service stays" do
    [ { items: %w[ versions ] }, { items: %w[ icon ], confirmation: "brain" } ].each do |choice|
      assert_raises(Brain::Launcher::Uninstaller::Error) { uninstaller.call(**choice) }
    end

    assert @app.exist?
    assert @data.exist?
  end

  # Only the check sees these folders: a removal is never handed one.
  test "refuses a data folder that is the home folder, one above it, or one right under the root" do
    [ @home, @home.dirname, Pathname("/tmp"), Pathname("/") ].each do |dir|
      instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => dir.to_s }, home: @home, host_os: "linux-gnu", kernel_release: "6.8")
      check = Brain::Launcher::Uninstaller.new(instance, runner: @runner)

      assert_raises(Brain::Launcher::Uninstaller::Error, dir.to_s) { check.check!(%w[ service ], true, dir.basename.to_s) }
    end
  end

  test "refuses an uninstall with nothing to remove" do
    assert_raises(Brain::Launcher::Uninstaller::Error) { uninstaller.call(items: %w[ agents ]) }
  end

  # The ticket Instância's page writes is the only way in: no CLI verb, and no run without it.
  test "runs as its own program only from a fresh ticket of the owner's, which it reads once" do
    _out, err, status = run_program
    assert_not status.success?
    assert_includes err, "nenhum pedido de desinstalação vindo da tela Instância"
    assert @bin.join("brain3").exist?

    Brain::Launcher::Uninstaller.write_ticket(instance, items: %w[ command ], confirmation: nil)
    assert_equal 0o600, @data.join("tmp/uninstall-ticket.json").stat.mode & 0o777
    out, err, status = run_program
    assert status.success?, err
    assert_equal "removido: command", out.strip
    assert_not @bin.join("brain3").exist?
    assert_not @data.join("tmp/uninstall-ticket.json").exist?
    assert_equal "as tarefas da padaria", @data.join("storage/production.sqlite3").read

    _out, _err, status = run_program
    assert_not status.success?, "a ticket ran twice"
  end

  test "refuses a stale ticket, or one others can read, and deletes it" do
    Brain::Launcher::Uninstaller.write_ticket(instance, items: %w[ icon ], confirmation: nil, now: Time.now - 300)
    assert_raises(Brain::Launcher::Uninstaller::Error) { uninstaller.take_ticket }
    assert_not @data.join("tmp/uninstall-ticket.json").exist?

    Brain::Launcher::Uninstaller.write_ticket(instance, items: %w[ icon ], confirmation: nil)
    @data.join("tmp/uninstall-ticket.json").chmod(0o644)
    assert_raises(Brain::Launcher::Uninstaller::Error) { uninstaller.take_ticket }
    assert @desktop.exist?
  end

  # With a token and a catalog to read, `uninstall` is no command: the CLI refuses it as usage, having asked only for
  # the catalog.
  test "has no uninstall verb in the CLI" do
    with_fake_catalog do |url, requests|
      env = { "HOME" => @home.to_s, "BRAIN_URL" => url, "BRAIN_TOKEN" => "tok-de-teste-da-padaria" }
      out, err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", Rails.root.join("bin/brain").to_s, "uninstall", "service", unsetenv_others: true)

      assert_equal 1, status.exitstatus, out + err
      assert_equal "usage", JSON.parse(out).dig("error", "code"), err
      assert_equal [ "GET /commands.json" ], requests
    end
    assert @unit.exist?
    assert_no_match(/uninstall|delete-data/, Rails.root.join("bin/brain").read)
  end

  # #286: a Brain started without a service manager is stopped through its pid file, as Service#stop does: only a pid
  # that is Brain's Puma is signalled (a stale file may name another program now), and the stop waits for it. The process
  # state comes from the real system; only the command line is faked.
  test "never signals a pid that is not Brain's Puma" do
    other = Process.spawn("sleep", "30")
    @data.join("tmp").mkpath
    @data.join("tmp/server.pid").write(other.to_s)
    runner = with_real_state { |argv| argv.include?("command=") ? "sleep 30" : true }

    assert_equal %w[ service ], uninstaller(runner).call(items: %w[ service ])

    assert_nil exit_of(other), "another program was signalled"
  ensure
    reap(other)
  end

  test "stops Brain's own Puma by its pid file, and waits until it has stopped" do
    puma = Process.spawn("sleep", "30")
    @data.join("tmp").mkpath
    @data.join("tmp/server.pid").write(puma.to_s)
    runner = with_real_state { |argv| argv.include?("command=") ? "puma 7.0 (tcp://127.0.0.1:8790) [brain]" : true }

    uninstaller(runner).call(items: %w[ service ])

    status = exit_of(puma)
    assert_equal Signal.list["TERM"], status&.termsig, "stopped, and waited for: it is gone, or waits as a zombie"
  ensure
    reap(puma)
  end

  private
    # Refused with the way out, whatever is asked, the data with their name typed included; every file stays, and nothing is stopped.
    def assert_refused_whole(fake, service_file, cell)
      data = fake.instance.data_dir.tap(&:mkpath)
      %w[ master.key credentials.yml.enc ].each { data.join(it).write("x") }
      files = -> { fake.instance.home.glob("**/*", File::FNM_DOTMATCH).map(&:to_s).sort }
      before = files.call
      [ [ %w[ service icon command versions ], data.basename.to_s ], [ %w[ service ], nil ], [ %w[ icon ], nil ] ].each do |items, confirmation|
        error = assert_raises(Brain::Launcher::Uninstaller::Error, cell) { Brain::Launcher::Uninstaller.new(fake.instance, runner: fake.runner).call(items:, confirmation:) }
        assert_includes error.message, "instale o Brain de novo"
      end
      assert_equal before, files.call, cell
      assert service_file.exist?, cell
      assert_empty fake.acts, cell
    end

    # An installed Brain's command, icon and versions in the fake's home, and what says that another uses the app folder.
    def lay_out(fake, command:, sharing:)
      instance = fake.instance
      [ instance.command_path.dirname, instance.app_dir.join("versions/brain-3.0.0/bin"), instance.home.join(".local/share/applications") ].each(&:mkpath)
      instance.home.join(".local/share/applications/brain3.desktop").write("[Desktop Entry]\nX-Brain3-Launcher=true\n")
      case command
      when :ours then instance.command_path.write(LoginService.command(instance.data_dir))
      when :other then instance.command_path.write(LoginService.command(instance.home.join("outra")))
      when :unreadable then instance.command_path.mkpath
      end
      instance.app_dir.join("shared").write("") if sharing == :marked
      return unless sharing == :standard

      standard = Brain::Launcher::Instance.new(env: {}, home: instance.home, host_os: instance.macos? ? "darwin24" : "linux-gnu", kernel_release: "6.8.0")
      standard.data_dir.mkpath
      standard.service_env_path.write("PORT=8792\n")
    end

    # A Brain that serves only a catalog of one read, and records each request's line.
    def with_fake_catalog
      requests = []
      body = JSON.generate({ ok: true, data: { commands: [ { name: "probes.list", method: "GET", path: "/probes", kind: "read", gate: "none",
        requires: "read", schema: { type: "object", properties: {} } } ] }, summary: "1 comando." })
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new do
        loop do
          client = server.accept
          line = client.gets.to_s
          requests << line.split[0, 2].join(" ").sub(/\?.*\z/, "")
          nil while (header = client.gets) && header != "\r\n"
          client.write "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
          client.close
        end
      rescue IOError
      end
      yield "http://127.0.0.1:#{server.addr[1]}", requests
    ensure
      server&.close
      thread&.join(1)
    end

    def with_real_state(&answer)
      real = Brain::Launcher::Runner.new
      FakeLauncherRunner.new { |argv| argv.first == "ps" && argv.include?("stat=") ? real.run(*argv, timeout: 3) : answer.call(argv) }
    end

    # How the process ended, or nil while it still runs; it is given a moment, since TERM arrives on its own time.
    def exit_of(pid)
      20.times do
        _, status = Process.wait2(pid, Process::WNOHANG)
        return status if status

        sleep 0.05
      end
      nil
    end

    def reap(pid)
      return unless pid

      Process.kill("KILL", pid) rescue Errno::ESRCH
      Process.wait(pid) rescue Errno::ECHILD
    end

    def uninstaller(runner = @runner, os: "linux-gnu")
      Brain::Launcher::Uninstaller.new(instance(os:), runner:)
    end

    def instance(os: "linux-gnu")
      Brain::Launcher::Instance.new(env: {}, home: @home, host_os: os, kernel_release: "6.8")
    end

    # The program Uninstall starts, on the temporary home, waiting no second. Only `command` and the ticket are ever
    # asked of it here: no service of this machine's is ever named.
    def run_program
      env = { "HOME" => @home.to_s, "PATH" => "/usr/bin:/bin", "BRAIN_DATA_DIR" => @data.to_s, "BRAIN_APP_DIR" => @app.to_s }
      Open3.capture3(env, RbConfig.ruby, "--disable-gems",
        Rails.root.join("lib/brain/launcher/uninstaller.rb").to_s, "0", unsetenv_others: true)
    end
end
