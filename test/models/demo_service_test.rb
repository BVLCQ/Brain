require "test_helper"
require_relative "../support/demo_fixtures"
require_relative "../support/login_service"

# Every Brain of a computer has one name for its login service (Brain::Launcher::Instance::LABEL), so a demo that reached launchd,
# systemd or the Windows scheduler would start, stop or restart the owner's Brain. These go through every way a page or a job of a
# demo could get there. The PATH holds stand-ins for the programs that would do it, each of which writes its name down: any call
# fails the test, and none reaches this computer's own.
class DemoServiceTest < ActiveSupport::TestCase
  include DemoFixtures

  PROGRAMS = %w[ launchctl systemctl systemd-run loginctl schtasks schtasks.exe powershell.exe osascript open xdg-open explorer.exe wslview wslpath ].freeze

  class ServiceReached < StandardError; end

  # Starts a program as Ruby itself does, for these tests alone and only while the stand-ins come first in the PATH, so what is
  # started is one of them: the suite may refuse such a program by its name, stand-in or not (test/support/real_service_manager.rb).
  module OverStandIns
    mattr_accessor :folder

    def spawn(...)
      return super unless OverStandIns.folder && ENV["PATH"].to_s.start_with?("#{OverStandIns.folder}:")

      own = method(:spawn)
      own = own.super_method until own.owner == Process.singleton_class
      own.call(...)
    end
  end
  Process.singleton_class.prepend OverStandIns

  setup do
    traps, @reached = @base.join("traps").tap(&:mkdir), @base.join("reached")
    PROGRAMS.each { |name| traps.join(name).tap { it.write("#!/bin/sh\necho \"#{name} $*\" >> #{@reached}\n") }.chmod(0o755) }
    OverStandIns.folder = traps
    @before = ENV.to_h.slice("PATH", "BRAIN_DEMO")
    ENV.update("PATH" => "#{traps}:/usr/bin:/bin", "BRAIN_DEMO" => "1")
    Rails.configuration.x.demo = true
  end

  teardown do
    OverStandIns.folder = nil
    Rails.configuration.x.demo = false
    ENV.delete("BRAIN_DEMO")
    ENV.update(@before)
    raise ServiceReached, @reached.read if @reached.exist?
  end

  test "the launcher starts, restarts and stops no service, on any system, though the files of one are there" do
    { "darwin24" => "launchctl", "linux-gnu" => "systemctl" }.each do |os, program|
      instance = installed_beside(os)
      service = Brain::Launcher::Service.new(instance, runner: Brain::Launcher::Runner.new, up: -> { false }, sleeper: ->(_) { })

      assert_equal [ false, false, false ], [ service.start, service.restart, service.ensure_running(timeout: 0) ]
      service.stop(timeout: 0)
      assert_not instance.data_dir.join("started").exist?

      as_the_owners_brain { service.start }
      assert_match(/\A#{program} /, @reached.read, "outside the demo the same call does reach it")
      @reached.delete
    end
  end

  test "Atualização, a restore's switch and Desinstalar start no program" do
    refused = I18n.t("demo.refusals.inside")
    acting_as(:owner) do
      [ -> { Update::Apply.launch }, Backup::Restore::Preparation.launcher, -> { Uninstall.spawner.call([ "launchctl" ], env: {}) } ].each do |start|
        assert_equal refused, assert_raises(Brain::Error::Validation, &start).message
      end
    end
    assert_not Update::Apply.systemd.call, "Linux's service manager is not even asked"
    assert_not Update::Apply.available?
    assert_not Uninstall.available?
  end

  test "Saúde has no login service to look at or to turn on" do
    machine = Health::Machine.new

    assert_equal :checkout, machine.service
    assert_not machine.enable_service
  end

  test "a native extension's restart leaves the release's file alone, which the owner's Brain follows" do
    file = Rails.root.join("tmp/restart.txt")
    before = (file.mtime if file.exist?)
    Brain::NativeExtensions.restarter = nil

    Brain::NativeExtensions.restart
    assert_equal before.inspect, (file.mtime if file.exist?).inspect
  end

  test "the openers open nothing: a browser, the icon's window or a file's folder" do
    instance = installed_beside("darwin24")
    Brain::Launcher::MacBrowsers.new(runner: Brain::Launcher::Runner.new, home: instance.home).send(:osascript, "1")
    assert_not Brain::Launcher::Runner.new.run("open", instance.home).ok?
    assert_refused { Original::InFolder.new(originals(:reuniao_obra)).reveal }
  end

  test "no scheduled job reaches one, though a demo runs none of them" do
    Memory::Runtime.machine = FakeRuntimeMachine.new
    jobs = YAML.load_file(Rails.root.join("config/recurring.yml"))["production"].values.filter_map { it["class"] }
    assert_operator jobs.size, :>=, 8

    jobs.each { it.constantize.perform_now }
  end

  private
    def assert_refused(&) = assert_equal(I18n.t("demo.refusals.inside"), assert_raises(Brain::Error::Validation, &).message)

    def as_the_owners_brain
      ENV.delete("BRAIN_DEMO")
      yield
    ensure
      ENV["BRAIN_DEMO"] = "1"
    end

    # An instance with all a start needs: the service's file, and, for one with no service manager, the recorded environment and a
    # release whose server writes that it started.
    def installed_beside(os)
      home = @base.join(os).tap(&:mkdir)
      data, app = home.join("data").tap(&:mkdir), home.join("app").tap(&:mkdir)
      instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data.to_s, "BRAIN_APP_DIR" => app.to_s }, home:, host_os: os, kernel_release: "6.8.0")
      (instance.macos? ? instance.launchd_plist : instance.systemd_unit).tap { it.dirname.mkpath }.write(LoginService.file(data, macos: instance.macos?))
      instance.log_file.dirname.mkpath
      instance.service_env_path.write("RAILS_ENV=production\n", perm: 0o600)
      instance.current_dir.join("bin").tap(&:mkpath).join("rails").write("File.write(#{data.join("started").to_s.inspect}, '')")
      instance
    end
end
