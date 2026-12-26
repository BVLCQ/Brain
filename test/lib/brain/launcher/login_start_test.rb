require "test_helper"
require "open3"
require_relative "../../../support/login_service"

# "Iniciar o Brain com o sistema" (spec/08 §2 step 5, P8-04f): what the switch asks of launchd or systemd, the file it leaves
# for the installer and the launcher, and the machines and folders where it changes nothing. Every path is under a scratch
# home and no command runs: this computer may have a real Brain, with the same service name.
class Brain::Launcher::LoginStartTest < ActiveSupport::TestCase
  LABEL = "app.brain3.default"
  DOMAIN = "gui/#{Process.uid}"
  SYSTEMS = %w[ darwin24 linux-gnu ].freeze

  setup { @home = Pathname(Dir.mktmpdir("brain-login-")) }
  teardown { FileUtils.rm_rf(@home) }

  test "turns it off and on again, on each system, and writes the choice down" do
    { "darwin24" => [ "launchctl disable #{DOMAIN}/#{LABEL}", "launchctl enable #{DOMAIN}/#{LABEL}" ],
      "linux-gnu" => [ "systemctl --user disable #{LABEL}.service", "systemctl --user enable #{LABEL}.service" ] }.each do |os, lines|
      service = LoginService.new(@home, os:)
      login, choice = service.login_start, service.instance.login_start_path
      assert login.on?, "with no choice of his, Brain opens at login"

      assert login.change(false)
      assert_equal [ false, "off\n", 0o600 ], [ login.on?, choice.read, choice.stat.mode & 0o777 ]
      assert login.change(true)
      assert_equal [ true, "on\n" ], [ login.on?, choice.read ]
      assert_equal lines, service.runner.calls.map { it.argv.join(" ") }.grep(/ (enable|disable) /)
      assert_empty choice.dirname.glob("*.partial")
      assert choice.to_s.start_with?(@home.to_s)
    end
  end

  test "changes nothing when the system refuses, or the choice cannot be written" do
    service = LoginService.new(@home)
    choice = service.instance.login_start_path
    service.refuses = true
    assert_not service.login_start.change(false)
    assert service.login_start.on?

    service.refuses = false
    assert service.login_start.change(false)
    service.refuses = true
    assert_not service.login_start.change(true)
    assert_not service.login_start.on?

    service.refuses = false
    choice.delete
    choice.mkpath
    assert_not service.login_start.change(true)
    assert_not service.opens_at_login, "launchd was left with what the file does not say"
    service.runner.calls.clear
    assert_not service.login_start.change(false)
    assert_empty service.changes
    assert_empty choice.dirname.glob("*.partial")
  end

  # Killed between its two steps, neither way may leave a service launchd refuses to load with no word of it in the file.
  test "never has the service off while the file does not say so" do
    service = LoginService.new(@home)
    seen = []
    watched = FakeLauncherRunner.new do |argv|
      seen << [ argv[1], service.instance.login_choice ] if %w[ enable disable ].include?(argv[1])
      true
    end
    login = Brain::Launcher::LoginStart.new(service.instance, runner: watched)

    assert login.change(false)
    assert login.change(true)
    assert_equal [ [ "disable", :off ], [ "enable", :off ] ], seen
  end

  # The same name is every Brain's of this machine: a demo or a second data folder has it too.
  test "never touches the service of another data folder, nor one that is not there" do
    SYSTEMS.each do |os|
      LoginService.new(@home, os:)
      asked = FakeLauncherRunner.new { flunk "it asked the system for: #{it.join(" ")}" }
      other = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => @home.join("outra").to_s }, home: @home, host_os: os, kernel_release: "6.8.0")
      assert_not Brain::Launcher::LoginStart.new(other, runner: asked).changeable?, os
      assert_not Brain::Launcher::LoginStart.new(other, runner: asked).change(false), os
      assert_not @home.join("outra").exist?

      bare = Brain::Launcher::Instance.new(env: {}, home: @home.join("vazia"), host_os: os, kernel_release: "6.8.0")
      assert_not Brain::Launcher::LoginStart.new(bare, runner: asked).change(false), os
      assert_not bare.login_start_path.exist?
    end
  end

  test "changes nothing where no service manager answers" do
    SYSTEMS.each do |os|
      instance = LoginService.new(@home, os:).instance
      login = Brain::Launcher::LoginStart.new(instance, runner: FakeLauncherRunner.new)
      assert_not login.changeable?, os
      assert_not login.change(false), os
      assert_not instance.login_start_path.exist?
    end
  end

  test "reads anything but off as on" do
    instance = LoginService.new(@home).instance
    { "off" => :off, "off\n" => :off, " off \r\n" => :off, "" => :on, "on" => :on, "OFF" => :on, "offf" => :on, "\xFF\u2028off".b => :on }.each do |text, choice|
      instance.login_start_path.binwrite(text)
      assert_equal choice, instance.login_choice, text.inspect
    end
  end

  # test_helper's guard, under every test here. The programs named are in no folder, so nothing would run were the guard gone.
  test "cannot ask this computer's services for anything, whatever starts the program and whatever it is wrapped in" do
    runner = Brain::Launcher::Runner.new
    %w[ /nowhere/launchctl /nowhere/systemctl ].each do |program|
      { "run" => -> { runner.run(program, "help") }, "env" => -> { runner.run("env", "A=1", program, "help") },
        "a shell" => -> { runner.run("sh", "-c", "true && #{program} help") }, "detached" => -> { runner.spawn_detached(program, "help") },
        "spawn" => -> { Process.spawn(program, "help") }, "argv0" => -> { Process.spawn({}, [ program, "x" ], "help") },
        "system" => -> { system(program, "help") }, "Open3" => -> { Open3.capture2e(program, "help") },
        "popen" => -> { IO.popen([ program, "help" ]) }, "backticks" => -> { `#{program} help` },
        "exec" => -> { exec(program, "help") }, "Process.exec" => -> { Process.exec("env", program, "help") }, "a terminal" => -> { PTY.spawn(program, "help") },
        "a fork" => -> { forked { exec(program, "help") } } }.each do |way, ask|
        assert_raises(RealServiceManager, "#{way}: #{program}", &ask)
      end
    end
    [ "launchctl", [ "env", "systemctl" ], "true;launchctl help", [ { "A" => "1" }, [ "systemctl", "x" ] ] ].each do |words|
      assert_raises(RealServiceManager, words.inspect) { RealServiceManager.refuse([ words ]) }
    end
    assert_equal "launchctl.log\n", runner.run("echo", "launchctl.log").out, "a file's name is no program"
  end

  private
    # Runs the block in a child process, and raises here what the guard raised there.
    def forked
      reading, writing = IO.pipe
      child = fork do
        yield
      rescue RealServiceManager
        writing.write("refused")
      ensure
        writing.close
        exit!
      end
      writing.close
      Process.wait(child)
      raise RealServiceManager if reading.read == "refused"
    ensure
      reading.close
    end
end
