require "test_helper"

# The version of the memory server (spec/05 §1, #392): only Atualizar moves it, since only Atualizar keeps a copy first. Every other
# job that touches the server, whatever it found there, starts the version that was running.
class Memory::Runtime::VersionTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, SetupMemory

  OLDER = SweepMemoryRuns::OLDER_IMAGE
  STOPPED = %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"exited","Health":""})

  # Another Brain's version, older or newer than this one's.
  setup { Memory::Runtime.new.state.update(port: 8890, image: OLDER) }

  # His changes, as Memória saves them before the job that applies them: the mode, a remote provider, a key.
  CHANGES = {
    "the full mode" => { mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0392" } } }, # secret-scan: allow
    "a remote provider" => { mode: "embed", slots: { "embeddings" => { "provider" => "openai", "key" => "chave-demo-0392" } } }, # secret-scan: allow
    "the embed mode" => { mode: "embed" }
  }.freeze

  CHANGES.each do |what, change|
    { "up" => HEALTHY, "stopped" => STOPPED, "gone" => "" }.each do |found, listed|
      test "applies #{what} on the version that was here, with the server #{found}" do
        @memory_machine.answer(/ compose .* ps /, listed)
        acting_as(:owner) { MemorySetup.current.configure(**change) }
        run = acting_as(:owner) { Memory::SetupJobs.apply }

        run.execute_now

        assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
        assert_equal [ OLDER ], images
        assert_equal [ OLDER, nil ], state.then { [ it.image, it.previous_image ] }
      end
    end
  end

  test "keeps it in the install, in every repair, and in the start the watch makes by itself" do
    kinds = %w[ memory_install memory_repair_start_server memory_repair_pull memory_repair_recreate ]
    kinds.each do |kind|
      acting_as(kind == "memory_repair_start_server" ? :system : :owner) { Run.start(kind) }.execute_now
      assert Run.last.succeeded?, kind
    end
    Memory::Runtime.new.repair("port")
    assert_equal kinds.size + 3, @memory_machine.commands_matching(/ compose .* (pull|up) /).size
    assert_equal [ OLDER ], images
  end

  # Without memory-runtime.json, or with one that names no version of Hindsight's, the container is what knows.
  LOST = { "is lost" => nil, "names no version of Hindsight's" => "ghcr.io/vectorize-io/hindsight:latest" }.freeze

  LOST.each do |how, image|
    test "keeps the version of the container that is here when the state file #{how}" do
      [ HEALTHY, STOPPED ].each do |listed|
        lose_state(image)
        @memory_machine.answer(/ compose .* ps /, "time=\"2026-12-26\" level=warning msg=\"demo\"\n#{listed_as(OLDER, listed)}\n")

        acting_as(:owner) { Run.start(:memory_install) }.execute_now

        assert Run.last.succeeded?, Run.last.steps.map { [ it.key, it.message ] }.inspect
        assert_equal [ [ OLDER ], OLDER ], [ images, state.image ]
      end
    end

    test "starts the version Brain pins when the state file #{how} and no container is here" do
      lose_state(image)
      @memory_machine.answer(/ compose .* ps /, "")

      Memory::Runtime.new.pull_image
      Memory::Runtime.new.start_server

      assert_equal [ [ IMAGE ], IMAGE ], [ images, state.image ]
    end
  end

  test "starts nothing over a container whose version it cannot read" do
    lose_state
    [ listed_as("ghcr.io/vectorize-io/hindsight:latest"), listed_as("sha256:#{"c" * 64}"), listed_as(nil), HEALTHY.first(40) ].each do |listed|
      @memory_machine.answer(/ compose .* ps /, listed)
      refusal = assert_raises(Run::Failure, listed) { Memory::Runtime.new.start_server(recreate: true) }
      assert_equal I18n.t("memory.runtime.failures.unknown_version"), refusal.message
    end
    @memory_machine.answer(/ compose .* ps /, false)
    assert_raises(Run::Failure) { Memory::Runtime.new.start_server(recreate: true) }

    assert_empty images
  end

  # Its container is taken out before the new one is made: cut between the two, only the file knows.
  test "writes down the version it read before it touches the container" do
    lose_state
    @memory_machine.answer(/ compose .* ps /, listed_as(OLDER))
    @memory_machine.on_run = ->(call) { raise Interrupt if call.line.match?(/ compose .* up /) }

    assert_raises(Interrupt) { Memory::Runtime.new.start_server(recreate: true) }

    assert_equal OLDER, state.image
  end

  # An update cut while the new version starts has already shown it the database: nothing goes back to the one before by itself.
  test "stays on the version an update was starting when it was cut" do
    @memory_machine.on_run = ->(call) { raise Interrupt if call.line.match?(/ compose .* up /) }
    assert_raises(Interrupt) { Memory::Runtime.new.start_server(recreate: true, image: IMAGE) }
    @memory_machine.on_run = nil

    Memory::Runtime.new.repair("recreate")

    assert_equal [ IMAGE ], images
    assert_equal [ IMAGE, OLDER ], state.then { [ it.image, it.previous_image ] }, "and the way back is still known"
  end

  test "notes no version for a first start that failed" do
    lose_state
    @memory_machine.answer(/ compose .* ps /, "").answer(/ compose .* up /, false)
    assert_raises(Run::Failure) { Memory::Runtime.new.start_server }
    assert_nil state.image
  end

  private
    def state = Memory::Runtime.new.state

    def lose_state(image = nil) = state.update(image:, port: nil)

    # Compose's line of the server's container, with the image it was made from.
    def listed_as(image, listed = HEALTHY) = JSON.parse(listed).merge("Image" => image).to_json

    def images = @memory_machine.commands_matching(/ compose .* (pull|up) /).map { it.env["BRAIN_HINDSIGHT_IMAGE"] }.uniq
end
