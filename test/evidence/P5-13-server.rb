# The server P5-13's pictures are taken from: the app of development on the fake Hindsight and the fake machine of the tests, inside this
# process, so nothing here reaches a memory server, a container or LM Studio (WebMock refuses every call the fakes do not answer). It
# starts the demo's memory over in embed, with every document sent. In the checkout, after `bin/rails demo:reset`:
# ruby test/evidence/P5-13-server.rb 3212
ENV.delete("SOLID_QUEUE_IN_PUMA")
APP_PATH = File.expand_path("../../config/application", __dir__)
require_relative "../../config/boot"
require APP_PATH
require "rails/command"
require "webmock"
require "tmpdir"

module FakeMemory
  def self.machine = @machine ||= FakeRuntimeMachine.new.installed!

  def self.serve
    require_relative "../support/fake_hindsight"
    require_relative "../support/fake_runtime_machine"
    WebMock.enable!
    WebMock.disable_net_connect!
    WebMock.stub_request(:any, FakeHindsight::ROOT).to_rack(@hindsight ||= FakeHindsight.new)
    # What an LLM answers of the keys: a fact one decision's text has, in other words, and one it made up of another.
    WebMock.stub_request(:post, %r{/memories/recall\z}).with(body: /chaves/).to_return do
      told = Decision.order(:id).first(2).zip([ nil, "Marina prometeu entregar as chaves novas na sexta." ]).map do |decision, invented|
        { id: SecureRandom.uuid, text: invented || "Ficou decidido: #{decision.title}", type: "world", document_id: decision.code, tags: [], scores: { semantic: 0.9 } }
      end
      { status: 200, headers: { "content-type" => "application/json" }, body: { results: told }.to_json }
    end
  end

  def self.start_over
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

Rails.application.config.after_initialize do
  ActiveJob::Base.queue_adapter = :async
  FakeMemory.serve
  Rails.application.config.to_prepare { Memory::Runtime.machine = FakeMemory.machine }
  Memory::Runtime.machine = FakeMemory.machine
  FakeMemory.start_over
end

Rails::Command.invoke :server, [ "-p", ARGV.fetch(0, "3212"), "-P", "tmp/pids/evidence-p5-13.pid" ]
