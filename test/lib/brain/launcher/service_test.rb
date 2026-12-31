require "test_helper"
require_relative "../../../support/login_service"

# `brain open` starts the service when it is not answering (spec/08 §3 step 1), through the manager the installer
# registered it with, or detached with the recorded environment and nothing of the caller's.
class Brain::Launcher::ServiceTest < ActiveSupport::TestCase
  setup do
    @home = Pathname(Dir.mktmpdir("brain-service-"))
    @data = @home.join(".local/share/brain").tap(&:mkpath)
    @current = @home.join(".local/share/brain-app/current/bin").tap(&:mkpath).dirname
    @current.join("bin/rails").write("")
  end

  teardown { FileUtils.rm_rf(@home) }

  test "does nothing when Brain already answers" do
    runner = FakeLauncherRunner.new { flunk "it started a running Brain" }

    assert service(runner, up: true).ensure_running(timeout: 5)
  end

  test "kickstarts the launchd agent when it is loaded, and bootstraps it when it was booted out" do
    loaded = FakeLauncherRunner.new { |argv| argv[0] == "launchctl" }
    up = [ false, true ]
    assert service(loaded, up: -> { up.shift }, os: "darwin24").ensure_running(timeout: 5)
    assert_equal [ "print", "print", "kickstart" ], loaded.commands("launchctl").map { it.argv[1] }
    assert_equal "gui/#{Process.uid}/app.brain3.default", loaded.commands("launchctl").last.argv.last

    @home.join("Library/LaunchAgents").mkpath
    @home.join("Library/LaunchAgents/app.brain3.default.plist").write(LoginService.file(@home.join("Library/Application Support/Brain"), macos: true))
    booted_out = FakeLauncherRunner.new { |argv| argv[0] == "launchctl" && argv[2] !~ /app\.brain3/ }
    up = [ false, true ]
    assert service(booted_out, up: -> { up.shift }, os: "darwin24").ensure_running(timeout: 5)
    assert_equal [ "bootstrap", "gui/#{Process.uid}", @home.join("Library/LaunchAgents/app.brain3.default.plist").to_s ],
      booted_out.commands("launchctl").last.argv.drop(1)
  end

  test "starts the systemd user unit when there is one" do
    @home.join(".config/systemd/user").mkpath
    @home.join(".config/systemd/user/app.brain3.default.service").write(LoginService.file(@data, macos: false))
    runner = FakeLauncherRunner.new { |argv| argv[0] == "systemctl" }
    up = [ false, false, true ]

    assert service(runner, up: -> { up.shift }).ensure_running(timeout: 5)
    assert_equal [ "--user", "start", "app.brain3.default.service" ], runner.commands("systemctl").last.argv.drop(1)
  end

  test "with no service manager, starts Brain detached with the recorded environment only, as the installer does" do
    write_service_env("RAILS_ENV=production\nPORT=8792\nBRAIN_PREVIEW=\n# not a variable\n")
    runner = FakeLauncherRunner.new
    up = [ false, true ]

    assert service(runner, up: -> { up.shift }).ensure_running(timeout: 5)
    argv, options = runner.spawned.sole
    assert_equal [ RbConfig.ruby, "bin/rails", "server" ], argv
    assert_equal({ "RAILS_ENV" => "production", "PORT" => "8792", "BRAIN_PREVIEW" => "", "HOME" => @home.to_s }, options[:env])
    assert options[:unsetenv_others], "the caller's environment reached the server"
    assert_equal [ @current, @data.join("log/brain.log") ], options.values_at(:chdir, :log)
  end

  test "starts nothing while an update is switching versions, and starts again once it ended or its process is gone" do
    write_service_env("PORT=8790\n")
    job = Brain::Updater::Job.new(@data.join("update"))
    job.start({ "version" => "3.0.1" })
    runner = FakeLauncherRunner.new

    assert_not service(runner, up: false).ensure_running(timeout: 0)
    assert service(runner, up: true).ensure_running(timeout: 0), "a Brain that answers is left alone"
    assert_empty runner.spawned
    assert_empty runner.calls

    job.finish(:succeeded)
    up = [ false, true ]
    assert service(runner, up: -> { up.shift }).ensure_running(timeout: 5)
    assert_equal 1, runner.spawned.size
  end

  test "restarts the service for real, on the file as it is now: the agent taken out and loaded again, the units read again first" do
    fake = LoginService.new(@home)
    fake.loaded = true
    assert fake.service.restart
    assert_equal [ "enable", "bootout", "bootstrap" ], fake.acts
    assert_equal [ "launchctl", "bootstrap", "gui/#{Process.uid}", fake.instance.launchd_plist.to_s ], fake.runner.commands("launchctl").last.argv

    @home.join(".config/systemd/user").mkpath
    @home.join(".config/systemd/user/app.brain3.default.service").write(LoginService.file(@data, macos: false))
    units = FakeLauncherRunner.new { |argv| argv[0] == "systemctl" }
    assert service(units, up: true).restart
    assert_equal [ [ "--user", "daemon-reload" ], [ "--user", "restart", "app.brain3.default.service" ] ], units.commands("systemctl").last(2).map { it.argv.drop(1) }
  end

  # launchctl may answer a bootout before the agent is gone, and would refuse to load one that is still there.
  test "loads the agent again only once launchd let it go, and starts the one it has when it never does" do
    { 3 => %w[ bootout bootstrap ], 1000 => [ "bootout", "kickstart -k" ] }.each do |looks, acts|
      fake = LoginService.new(@home.join(looks.to_s))
      fake.loaded = true
      fake.lingers = looks
      now = 0
      service = Brain::Launcher::Service.new(fake.instance, runner: fake.runner, up: -> { true }, clock: -> { now }, sleeper: ->(seconds) { now += seconds })
      assert service.restart
      assert_equal acts, fake.acts - %w[ enable ]
    end
  end

  # "Iniciar o Brain com o sistema" off (Q-64): the icon, an update and a restore start Brain all the same, and leave the
  # choice as it is. launchd loads no disabled service, so the fake refuses one, as the real one does.
  test "starts and restarts a Brain the owner keeps from opening at login, which stays kept from it" do
    @home.join("Library/LaunchAgents").mkpath
    @home.join("Library/LaunchAgents/app.brain3.default.plist").write(LoginService.file(@home.join("Library/Application Support/Brain"), macos: true))
    @home.join("Library/Application Support/Brain").mkpath
    @home.join("Library/Application Support/Brain/login-start").write("off\n")

    { "the icon" => :start, "an update" => :restart }.each do |who, verb|
      [ false, true ].each do |loads|
        disabled, loaded = true, false
        runner = FakeLauncherRunner.new do |argv|
          case argv[1]
          when "print" then argv[2] !~ /app\.brain3/
          when "enable" then disabled = false; true
          when "disable" then disabled = true
          when "bootstrap" then loaded = loads && !disabled
          end
        end

        assert_equal loads, service(runner, up: true, os: "darwin24").public_send(verb), who
        assert_equal [ loads, true ], [ loaded, disabled ], "#{who}: the start changed his choice"
      end
    end
  end

  test "refuses a service environment others can read or write, and starts nothing" do
    write_service_env("PORT=8790\n", mode: 0o644)
    runner = FakeLauncherRunner.new

    assert_not service(runner, up: false).ensure_running(timeout: 0)
    assert_empty runner.spawned
  end

  test "gives up when Brain never answers in the time it has" do
    write_service_env("PORT=8790\n")
    clock = [ 0, 0, 1, 2, 3 ]
    runner = FakeLauncherRunner.new

    assert_not service(runner, up: false, clock: -> { clock.shift || 99 }).ensure_running(timeout: 2)
  end

  test "stops the launchd agent, the systemd unit, and a Brain with no manager by the pid it recorded" do
    loaded = FakeLauncherRunner.new { |argv| argv[0] == "launchctl" }
    assert service(loaded, up: true, os: "darwin24").stop
    assert_equal "bootout", loaded.commands("launchctl").last.argv[1]
    assert_equal "gui/#{Process.uid}/app.brain3.default", loaded.commands("launchctl").last.argv.last

    @home.join(".config/systemd/user").mkpath
    @home.join(".config/systemd/user/app.brain3.default.service").write(LoginService.file(@data, macos: false))
    units = FakeLauncherRunner.new { |argv| argv[0] == "systemctl" }
    assert service(units, up: true).stop
    assert_equal [ "--user", "stop", "app.brain3.default.service" ], units.commands("systemctl").last.argv.drop(1)

    # No manager: the pid file names a Puma, so it is told to stop; one naming another program is left alone.
    child = Process.spawn("sleep", "30")
    @data.join("tmp").mkpath
    @data.join("tmp/server.pid").write(child.to_s)
    runner = FakeLauncherRunner.new { |argv| argv[0] == "ps" ? "puma 7.0 (tcp://127.0.0.1:8790) [brain]" : nil }
    waiter = Process.detach(child)
    assert service(runner, up: true).stop
    assert waiter.join(5), "the recorded Brain was not told to stop"

    other = Process.spawn("sleep", "30")
    @data.join("tmp/server.pid").write(other.to_s)
    assert service(FakeLauncherRunner.new { |argv| argv[0] == "ps" ? "vim notes.md" : nil }, up: true).stop
    assert Process.kill(0, other), "a program that is not Brain's was stopped"
  ensure
    Process.kill("KILL", other) if other
    Process.wait(other) if other
  end

  # Issue #277: with no service manager, the Brain started detached outlives its starter, and where nothing reaps it (a
  # container with no init) it stays a zombie once TERM stops it, which kill(0) still answers for. Here the test process
  # is that parent: it spawns the Brain and does not reap it until the restart is over. The process state comes from the
  # real system (/proc, or the real ps through the real runner); only the command line is faked as Puma's.
  test "restarts with no manager once the recorded Brain exits, even while it waits as a zombie for a parent that never reaps it" do
    write_service_env("PORT=8790\n")
    child = Process.spawn("sleep", "30")
    @data.join("tmp").mkpath
    @data.join("tmp/server.pid").write(child.to_s)
    real = Brain::Launcher::Runner.new
    runner = FakeLauncherRunner.new do |argv|
      if argv.first == "ps"
        argv.include?("stat=") ? real.run(*argv, timeout: 3) : "puma 7.0 (tcp://127.0.0.1:8790) [brain]"
      end
    end
    instance = Brain::Launcher::Instance.new(env: {}, home: @home, host_os: "linux-gnu", kernel_release: "6.8.0")
    service = Brain::Launcher::Service.new(instance, runner:, up: -> { true })

    assert service.restart, "the restart took the stopped Brain for a running one"
    assert_equal 1, runner.spawned.size
  ensure
    if child
      Process.kill("KILL", child) rescue Errno::ESRCH
      Process.wait(child)
    end
  end

  # What the window's address presses (B-19): any site may call it, as many times as it likes.
  test "starts Brain once for the window, and does nothing for one that runs, that is starting, or whose address is gone" do
    write_service_env("PORT=8790\n")
    runner = FakeLauncherRunner.new

    assert service(runner, up: true).start_once(timeout: 5) { flunk "it asked about a Brain that runs" }
    assert_not service(runner, up: false, clock: ticking).start_once(timeout: 5) { nil }
    assert_empty runner.spawned

    up = [ false, true ]
    assert service(runner, up: -> { up.shift }).start_once(timeout: 5) { "brain-abc" }
    assert_empty up, "the lock is all that keeps a second Brain away, so it is held until this one answers"
    assert_equal 1, runner.spawned.size

    service(runner, up: false).alone do |mine|
      assert mine
      assert service(runner, up: false, clock: ticking).start_once(timeout: 5) { "brain-abc" }, "another start is on its way"
      up = [ false, true ]
      assert service(runner, up: -> { up.shift }).ensure_running(timeout: 5), "the icon waits for it"
    end
    assert_equal 1, runner.spawned.size, "a second Brain was started beside the first"
  end

  # A home on a network disk may have no locks at all (ENOLCK).
  test "starts Brain for the icon and the window where the disk has no locks" do
    write_service_env("PORT=8790\n")
    without_locks = Module.new { def flock(_) = raise(Errno::ENOLCK) }
    [ ->(service) { service.ensure_running(timeout: 5) }, ->(service) { service.start_once(timeout: 5) { "brain-abc" } } ].each do |press|
      runner = FakeLauncherRunner.new
      up = [ false, true ]
      service = service(runner, up: -> { up.shift })
      open_lock = service.method(:start_lock)
      service.define_singleton_method(:start_lock) { open_lock.call.extend(without_locks) }

      assert press.call(service)
      assert_equal 1, runner.spawned.size
    end
  end

  test "starts nothing for the window while an update or a restore holds Brain closed" do
    write_service_env("PORT=8790\n")
    runner = FakeLauncherRunner.new
    { Brain::Updater::Job => "update", Brain::Updater::Restore::Job => Brain::Updater::Restore::Job::DIRECTORY }.each do |kind, folder|
      job = kind.new(@data.join(folder))
      job.start({ "version" => "3.0.1" })

      assert_not service(runner, up: false, clock: ticking).start_once(timeout: 0) { "brain-abc" }, folder
      assert_empty runner.spawned, folder
      job.finish(:succeeded)
    end
  end

  test "returns as soon as the service manager took the start, which it never doubles" do
    unit = @home.join(".config/systemd/user/app.brain3.default.service").tap { it.dirname.mkpath }
    unit.write(LoginService.file(@data, macos: false))
    runner = FakeLauncherRunner.new { |argv| argv[0] == "systemctl" }

    assert service(runner, up: false, clock: ticking).start_once(timeout: 5) { "brain-abc" }
    assert_equal [ "--user", "start", "app.brain3.default.service" ], runner.commands("systemctl").last.argv.drop(1)
  end

  private
    # A second goes by at each look, so a wait that should not be there ends, and fails.
    def ticking = (-1..).each.then { |seconds| -> { seconds.next } }

    def service(runner, up:, os: "linux-gnu", clock: -> { 0 })
      probe = up.respond_to?(:call) ? up : -> { up }
      instance = Brain::Launcher::Instance.new(env: {}, home: @home, host_os: os, kernel_release: "6.8.0")
      Brain::Launcher::Service.new(instance, runner:, up: probe, clock:, sleeper: ->(_) { })
    end

    def write_service_env(text, mode: 0o600)
      @data.join("service.env").tap { it.write(text) }.chmod(mode)
    end
end
