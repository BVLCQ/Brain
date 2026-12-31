# The server P8-20's pictures are taken from: the app of development as if script/install had put it here, on the tests' Docker that
# remembers, with a scratch home for the agents and an uninstaller that never starts. Nothing of this computer is asked or removed.
# He changed Claude Code's entry, Cursor's config does not parse, and there is a copy of the backup in the data folder. With `desligado`, Docker does
# not answer. In the checkout, after `bin/rails demo:reset`: ruby test/evidence/P8-20-server.rb 3210 [desligado]
ENV.delete("SOLID_QUEUE_IN_PUMA")
APP_PATH = File.expand_path("../../config/application", __dir__)
require_relative "../../config/boot"
require APP_PATH
require "rails/command"

module ScratchComputer
  HOME = Pathname("/tmp/brain-evidencia-p8-20")
  # Read now: Rails' server command takes ARGV for its own.
  DOCKER_OFF = ARGV[1] == "desligado"

  def self.prepare
    require_relative "../support/fake_runtime_machine"
    require_relative "../support/fake_docker"
    require_relative "../support/fake_launcher_runner"
    FileUtils.rm_rf(HOME)
    @data = HOME.join("Library/Application Support/Brain").tap(&:mkpath)
    %w[ master.key credentials.yml.enc ].each { @data.join(it).write("da padaria demo") }
    %w[ .claude .codex .cursor ].each { HOME.join(it).mkpath }
    Memory::Runtime.development = false
    @docker = FakeDocker.new(FakeRuntimeMachine.new(data_dir: @data))
    Memory::Runtime::State.new(@data).update(image: Memory::Runtime::Compose::PINNED_IMAGE, port: 8890)
    @docker.serve(@data)
    @docker.off = DOCKER_OFF
    @data.join("backups/brain-backup-2026-12-13-030000").mkpath
    HOME.join("Library/Logs/Brain").mkpath
  end

  def self.stand_in
    data, docker = @data, @docker
    Memory::Runtime.development = false
    Memory::Runtime.machine = docker.machine
    Health::Checks.machine.define_singleton_method(:data_dir) { data }
    Harness.machine = Harness::Machine.new(scratch: HOME)
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data.to_s }, home: HOME, host_os: "darwin27") }
    Uninstall.availability = -> { true }
    Uninstall.runner = -> { FakeLauncherRunner.new }
    Uninstall.spawner = ->(*, **) { }
  end

  def self.connect
    Current.set(presence: "owner", actor_kind: "owner", actor_name: "dono (demonstração)") do
      %w[ claude-code codex cursor ].each do |kind|
        harness = Harness.of(kind).tap(&:save!)
        harness.install_token(%w[ read ])
        harness.register_server(url: Harness::Connectable::REMOVAL_URL)
        harness.install_skill
        harness.install_hook(url: Harness::Connectable::REMOVAL_URL)
        harness.record_connection
      end
    end
    HOME.join(".cursor/mcp.json").write("{ cortado")
    config = HOME.join(".claude.json")
    config.write(JSON.pretty_generate(JSON.parse(config.read).tap { it["mcpServers"]["brain3"]["env"] = { "FORNO" => "2" } }))
  end
end

Rails.application.config.after_initialize do
  ScratchComputer.prepare
  Rails.application.config.to_prepare { ScratchComputer.stand_in }
  ScratchComputer.stand_in
  ScratchComputer.connect
end

Rails::Command.invoke :server, [ "-b", "127.0.0.1", "-p", ARGV.fetch(0, "3210"), "-P", "tmp/pids/evidence-p8-20.pid" ]
