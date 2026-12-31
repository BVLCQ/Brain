# The server P8-22b's pictures are taken from: the app of development as if script/install had put it here, with a version waiting that writes
# another file for the service. The home and the data folder are scratch ones, no service manager is asked, and the updater never starts.
# `?caso=` says how the machine is: `muda` (as Brain wrote it), `minha` (changed by hand) or `feita` (the update has ended). In the checkout,
# after `bin/rails demo:reset`: ruby test/evidence/P8-22b-server.rb 3222
ENV.delete("SOLID_QUEUE_IN_PUMA")
APP_PATH = File.expand_path("../../config/application", __dir__)
require_relative "../../config/boot"
require APP_PATH
require "rails/command"

module ScratchUpdate
  HOME = Pathname("/tmp/brain-evidencia-p8-22b")
  DATA = HOME.join("Library/Application Support/Brain")

  def self.prepare
    require_relative "../support/fake_launcher_runner"
    FileUtils.rm_rf(HOME)
    DATA.mkpath
    @instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => DATA.to_s }, home: HOME, host_os: "darwin27")
    @files = Brain::Launcher::ServiceFiles.from([ "system=macos", "label=app.brain3.default", "data_dir=#{DATA}", "app_dir=#{@instance.app_dir}", "port=8791", "ruby=/r/bin/ruby" ])
    @instance.launchd_plist.dirname.mkpath
    File.write(@instance.service_env_path, @files.text("environment"), perm: 0o600)
  end

  def self.stand_in
    instance = @instance
    Health::Checks.machine.define_singleton_method(:data_dir) { DATA }
    Uninstall.launcher = -> { instance }
    Uninstall.runner = -> { FakeLauncherRunner.new }
    Update::Apply.availability = -> { true }
    Update::Apply.spawner = ->(*, **) { }
  end

  def self.show(how)
    @instance.launchd_plist.write(@files.text("service") + ("<!-- meu -->\n" if how == "minha").to_s)
    FileUtils.rm_f(Update.job.path)
    waiting = { "version" => "3.0.1", "tag" => "v3.0.1", "service_files" => { "macos" => { "service" => "0" * 64 } } }
    Update.state.write("checked_at" => Time.current.utc.iso8601, "available" => (waiting unless how == "feita"))
    return unless how == "feita"

    Update.job.start({ "version" => Brain::Constants::VERSION, "from" => "3.0.0" })
    Brain::Updater::Job::STEPS.each { Update.job.step(it, :done) }
    Update.job.update { it["service_files"] = { "starts" => "service", "left" => {}, "changed" => { "service" => {}, "environment" => {} } } }
    Update.job.complete
  end

  # Puts the machine as the picture asks, before the page reads it.
  class Case
    def initialize(app) = @app = app

    def call(env)
      env["QUERY_STRING"][/\bcaso=(\w+)/, 1]&.then { ScratchUpdate.show(it) }
      @app.call(env)
    end
  end
end

Rails.application.config.middleware.use ScratchUpdate::Case
Rails.application.config.after_initialize do
  ScratchUpdate.prepare
  Rails.application.config.to_prepare { ScratchUpdate.stand_in }
  ScratchUpdate.stand_in
end

Rails::Command.invoke :server, [ "-b", "127.0.0.1", "-p", ARGV.fetch(0, "3222"), "-P", "tmp/pids/evidence-p8-22b.pid" ]
