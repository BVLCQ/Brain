# The server P5-14's pictures are taken from: the app of development on two fakes of the tests, this computer's Hindsight and "the other" one
# at memoria.forno-demo.example, and on the fake machine, all inside this process: nothing here reaches a memory server, a container or LM
# Studio (WebMock refuses every call the fakes do not answer). It starts the demo's memory over in embed, on this computer, with every document
# sent. `/faz-de-conta/fora` and `/faz-de-conta/de-volta` take the other one off the air and back, and are this script's, not Brain's.
# In the checkout, after `bin/rails demo:reset`: ruby test/evidence/P5-14-server.rb 3281
ENV.delete("SOLID_QUEUE_IN_PUMA")
APP_PATH = File.expand_path("../../config/application", __dir__)
require_relative "../../config/boot"
require APP_PATH
require "rails/command"
require "webmock"
require "tmpdir"

module FakeMemory
  THERE = "https://memoria.forno-demo.example"
  KEY = "chave-demo-0002" # secret-scan: allow

  class Switch
    def initialize(app) = @app = app

    def call(env)
      case env["PATH_INFO"]
      when "/faz-de-conta/fora" then FakeMemory.off = true
      when "/faz-de-conta/de-volta" then FakeMemory.off = false
      else return @app.call(env)
      end
      Rails.application.executor.wrap { Current.set(presence: "system") { Memory::OtherServer.watch if Memory.elsewhere? } }
      [ 303, { "location" => "/configuracoes/memoria" }, [] ]
    end
  end

  class << self
    attr_accessor :off

    def machine = @machine ||= FakeRuntimeMachine.new.installed!

    def serve
      require_relative "../support/fake_hindsight"
      require_relative "../support/fake_runtime_machine"
      WebMock.enable!
      WebMock.disable_net_connect!
      WebMock.stub_request(:any, FakeHindsight::ROOT).to_rack(@here ||= FakeHindsight.new)
      there = @there ||= FakeHindsight.new.tap { it.key = KEY }
      WebMock.stub_request(:any, %r{\A#{THERE}(:443)?/}).to_rack(lambda { |env|
        raise Errno::ECONNREFUSED if FakeMemory.off
        # Slow enough for the picture of a memory being filled.
        sleep 4 if env["REQUEST_METHOD"] == "POST" && env["PATH_INFO"].end_with?("/memories")
        there.call(env)
      })
      WebMock.stub_request(:any, %r{\Ahttps://desligado\.forno-demo\.example}).to_timeout
    end

    def start_over
      Current.set(presence: "owner", actor_kind: "owner", actor_name: "dono (demonstração)") do
        Extension.turn_on("hindsight") unless Extension.on.exists?(name: "hindsight")
        Run.where("kind LIKE 'memory%'").find_each { it.cancel unless it.finished? }
      end
      Memory::Document.delete_all
      MemorySetup.destroy_all
      Credential.where("key LIKE 'memory.%'").destroy_all
      setup = MemorySetup.create!(mode: "embed")
      Memory::Runtime.new.state.update(image: Memory::Runtime::Compose::PINNED_IMAGE, port: 18890, made_with: [ Memory::ServerSetup.record(setup) ])
      3.times { Memory::Sync.new.run }
    end
  end
end

Rails.application.config.middleware.insert_before 0, FakeMemory::Switch
Rails.application.config.after_initialize do
  ActiveJob::Base.queue_adapter = :async
  FakeMemory.serve
  Rails.application.config.to_prepare { Memory::Runtime.machine = FakeMemory.machine }
  Memory::Runtime.machine = FakeMemory.machine
  FakeMemory.start_over
end

Rails::Command.invoke :server, [ "-b", "127.0.0.1", "-p", ARGV.fetch(0, "3281"), "-P", "tmp/pids/evidence-p5-14.pid" ]
