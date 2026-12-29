require "test_helper"

# Memory on an Intel Mac (P5-12, spec/05 §3), where LM Studio does not run: what is refused, in the one sentence, what still works,
# what a Brain restored there may do, and that no other machine changed. The processor is always a fake one.
class MemorySetup::IntelMacTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, SetupMemory

  REASON = I18n.t("memory.runtime.problems.embeddings_unsupported")
  KEY = "chave-vetores-demo-0061".freeze # secret-scan: allow
  OTHERS = [ Brain::Platform.new("apple_silicon"), Brain::Platform.new("linux"), Brain::Platform.new("wsl2"), Brain::Platform.new("intel_mac", told: false) ].freeze

  setup { @memory_machine.platform_kind = "intel_mac" }

  test "starts with no memory there, and in the default mode anywhere else" do
    on_intel { assert_equal [ "none", "none" ], [ MemorySetup.current.mode, Memory.mode ] }
    OTHERS.each { |platform| on(platform) { assert_equal [ "embed", "embed" ], [ MemorySetup.current.mode, Memory.mode ], platform.inspect } }

    choose_by_hand
    on_intel { assert_equal [ "embed", "embed" ], [ MemorySetup.current.mode, Memory.mode ], "what is saved is what he has" }
  end

  test "refuses each way to ask for local vectors with the same sentence, and saves nothing" do
    asks = {
      "the mode" => { mode: "embed" }, "by name" => { slots: { embeddings: { provider: "local" } } },
      "by name, with none" => { mode: "none", slots: { "embeddings" => { "provider" => "local" } } },
      "with a key" => { mode: "embed", slots: { embeddings: { provider: "local", key: KEY } } },
      "full" => { mode: "full", slots: { llm: { provider: "openai", key: KEY } } }, "full with no key" => { mode: "full" }
    }
    on_intel do
      asks.each do |how, asked|
        %i[ owner relay ].each do |who|
          error = assert_raises(Brain::Error::Validation, how) { acting_as(who) { MemorySetup.current.configure(**asked) } }
          assert_equal [ REASON, "providers" ], [ error.message, error.details[:field] ], "#{how}, #{who}"
        end
        %i[ agent unattended ].each do |who|
          error = assert_raises(Brain::Error, how) { acting_as(who) { MemorySetup.current.configure(**asked) } }
          assert_not_equal REASON, error.message, "nobody present is refused as anywhere"
        end
      end
    end

    assert_not MemorySetup.exists?
    assert_not Credential.exists?(key: "memory.embeddings")
    assert_empty Event.where(action: %w[ memory_setup_changed memory_setup_consented ])
  end

  test "takes no memory, and memory with the vectors of a cloud or of an address of his own" do
    on_intel do
      {
        { mode: "none" } => "none",
        { mode: "embed", slots: { embeddings: { provider: "openai", key: KEY } } } => "embed",
        { mode: "full", slots: { llm: { provider: "openai", key: KEY }, embeddings: { provider: "cohere", key: KEY } } } => "full",
        { mode: "embed", slots: { embeddings: { provider: "custom", base_url: "https://vetores.example.com/v1", model: "m" } } } => "embed"
      }.each do |asked, mode|
        setup = acting_as(:owner) { MemorySetup.current.configure(**asked) }
        assert_equal [ mode, nil ], [ setup.reload.mode, setup.unsupported ]
      end
    end
  end

  test "changes nothing on another machine, nor on a Mac that does not say what it has" do
    OTHERS.each do |platform|
      on(platform) do
        assert_empty MemorySetup::Catalog::VENDORS.filter_map { MemorySetup.unsupported(it.slot, it.name) }
        setup = acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { embeddings: { provider: "local" } }) }
        assert_equal [ "embed", "local", nil ], [ setup.mode, setup.provider_of("embeddings"), setup.unsupported ]
        assert_equal I18n.t("memory_setup.leaving.modes.embed.here"), setup.leaving.description
        MemorySetup.delete_all
      end
    end
    on_intel do
      off = MemorySetup::Catalog::VENDORS.select { MemorySetup.unsupported(it.slot, it.name) }
      assert_equal [ %w[ embeddings local ], %w[ decider local ] ], off.map { [ it.slot, it.name ] }
    end
  end

  # His data came from a computer where they ran.
  test "keeps a restored choice of local vectors, and lets him change it, or anything beside it" do
    pasted = { "memory.llm" => "chave-llm-demo-0062" }
    leave = { "none" => { mode: "none" }, "the cloud" => { slots: { embeddings: { provider: "openai", key: KEY } } } }
    leave.each do |name, asked|
      choose_by_hand(providers: { "llm" => "openai", "decider" => "local" })
      pasted.each { |key, value| Credential.create!(key:, value:) }
      on_intel do
        assert_equal REASON, MemorySetup.current.unsupported
        acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { key: "chave-llm-demo-0063" } }) }
        assert_equal [ "embed", "local", "local" ], MemorySetup.current.then { [ it.mode, it.provider_of("embeddings"), it.provider_of("decider") ] }
        assert_equal REASON, assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(mode: "full") } }.message
        assert_match "Apple Silicon", assert_raises(Brain::Error::Validation) { acting_as(:owner) { MemorySetup.current.configure(slots: { decider: { provider: "local" } }) } }.message

        acting_as(:owner) { MemorySetup.current.configure(**asked) }
        assert_nil MemorySetup.current.unsupported, name
      end
      assert_equal "chave-llm-demo-0063", Credential.find_by!(key: "memory.llm").value, "#{name}: what he had stays"
      [ MemorySetup, Credential ].each(&:delete_all)
    end
  end

  test "starts no job of the server there, new or taken up again, and downloads nothing" do
    choose_by_hand
    failed, interrupted = memory_run(:failed), nil
    failed.update_columns(status: Run::STATUSES[:failed])
    interrupted = memory_run(:running)

    on_intel do
      Memory::Runtime::Kinds.names.each { |kind| refused(kind) { Run.start(kind) } }
      refused("Tentar de novo") { failed.retry }
      refused("Continuar") { interrupted.resume }
      refused("Instalar") { Setup::MemoryChoice.new.install }
      assert_equal [ "embeddings_unsupported", nil ], Memory::Runtime.new.diagnose.then { [ it.problem, it.repair ] }
      Services::Watch.run
      assert_equal [ "aviso", "#{REASON} #{I18n.t("configurations.memory.mode.unsupported")}", nil, "memory" ],
        Health::Checks.memory.then { [ it.level, it.cause, it.fix, it.link ] }
    end
    assert_empty @memory_machine.calls
    assert_empty EgressEntry.where(purpose: %w[ install.runtime memory.embeddings ])

    failed.update_columns(status: Run::STATUSES[:canceled])
    interrupted.update_columns(status: Run::STATUSES[:canceled])
    on(Brain::Platform.new("linux")) { assert acting_as(:owner) { Run.start(:memory_install) }.queued? }
  end

  # A job that was queued before, or whatever else calls the runtime.
  test "never downloads nor starts anything of LM Studio, whoever asks the runtime" do
    choose_by_hand
    @memory_machine.files.clear
    %i[ install_lm_studio download_model start_lm_studio ready_embeddings ].each do |step|
      assert_equal REASON, assert_raises(Run::Failure, step.to_s) { Memory::Runtime.new.public_send(step) }.message
    end
    assert_equal REASON, assert_raises(Run::Failure) { Memory::Runtime.new.download_model(again: true) }.message
    assert_equal "embeddings_unsupported", Memory::Runtime.new.embeddings_problem
    assert_empty @memory_machine.calls
    assert_empty EgressEntry.all
  end

  test "installs with a cloud's vectors, with no step of LM Studio's" do
    on_intel do
      acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { embeddings: { provider: "openai", key: KEY } }) }
      run = acting_as(:owner) { Setup::MemoryChoice.new.install }
      run.execute_now
      assert_predicate run.reload, :succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    end
    assert_empty @memory_machine.calls.select { it.line.include?("lms") }
    assert_empty EgressEntry.where(purpose: %w[ install.runtime memory.embeddings ])
  end

  test "says that nothing goes to the cloud he chose while the memory extension is off" do
    on_intel do
      setup = acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { embeddings: { provider: "openai", key: KEY } }) }
      assert_equal "Sai texto desta máquina para openai.", setup.leaving.to_s
      extensions(:hindsight).update!(enabled: false)
      assert_equal "Nada sai agora: a extensão de memória está desligada. Com ela ligada, sai texto desta máquina para openai.", MemorySetup.current.leaving.to_s
      assert_nil MemorySetup.current.unsupported
    end
  end

  test "lets him turn the memory extension on over a restored choice, with no job for it" do
    choose_by_hand
    server_started
    acting_as(:owner) { Extension.find_by!(name: "hindsight").turn_off }
    on_intel do
      acting_as(:owner) { MemorySetup.current.configure(slots: { reranker: { provider: "cohere", key: KEY } }) }
      assert_no_difference(-> { Run.where("kind LIKE 'memory_%'").count }) { acting_as(:owner) { Extension.turn_on("hindsight") } }
    end
    assert_predicate extensions(:hindsight).reload, :enabled?
  end

  test "answers Atualizar with the reason, not with ways that are refused too" do
    choose_by_hand
    on_intel do
      [ nil, SetupMemory::IMAGE, SweepMemoryRuns::OLDER_IMAGE ].each do |image|
        Memory::Runtime.new.state.update(port: 8890, image:)
        refused("Atualizar") { Memory::SetupJobs.available! }
      end
    end
  end

  # The decider does not need the vectors: its own jobs, its stop above all, are not this choice's to refuse.
  test "leaves the decider's jobs to their own rules" do
    choose_by_hand
    on_intel do
      Memory::Runtime::Kinds.decider_names.each do |kind|
        run = acting_as(:owner) { Run.start(kind) }
        assert_predicate run, :queued?, kind
        run.update_columns(status: Run::STATUSES[:canceled])
      end
    end
  end

  # `none` is where it starts there, so a provider or a key saved first is no choice of a mode.
  test "waits for his choice of a mode after he saves only a provider or a key" do
    chosen = -> { Setup::MemoryChoice.new.then { [ it.standing, it.settled? ] } }
    on_intel do
      acting_as(:owner) { MemorySetup.current.configure(slots: { embeddings: { provider: "openai", key: KEY } }) }
      assert_equal [ "none", [ :unchosen, false ] ], [ MemorySetup.current.mode, chosen.call ]
      acting_as(:owner) { MemorySetup.current.configure(slots: { embeddings: { key: "chave-vetores-demo-0062" } }) }
      assert_equal [ :unchosen, false ], chosen.call, "nor the second one"

      acting_as(:owner) { MemorySetup.current.configure(mode: "none") }
      assert_equal [ :off, true ], chosen.call
      acting_as(:owner) { MemorySetup.current.configure(slots: { reranker: { provider: "cohere", key: KEY } }) }
      assert_equal [ :off, true ], chosen.call, "what he chose stays chosen"

      acting_as(:owner) { MemorySetup.current.configure(mode: "embed") }
      acting_as(:owner) { MemorySetup.current.configure(mode: "none") }
      assert_equal [ :off, true ], chosen.call
    end
    MemorySetup.delete_all
    on(Brain::Platform.new("linux")) do
      acting_as(:owner) { MemorySetup.current.configure(slots: { reranker: { provider: "cohere", key: KEY } }) }
      assert_equal :waiting, Setup::MemoryChoice.new.standing, "as ever elsewhere"
    end
    MemorySetup.delete_all
    MemorySetup.create!(mode: "none")
    on_intel { assert_equal [ :off, true ], chosen.call, "a row with no such word is his choice, as one from before" }
  end

  test "stands apart in the setup, not done, until he chooses again" do
    choose_by_hand
    memory_run(:succeeded)
    on_intel do
      choice = Setup::MemoryChoice.new
      assert_equal [ :unsupported, false, false, false ], [ choice.standing, choice.installable?, choice.retryable?, choice.settled? ]
    end
    on(Brain::Platform.new("linux")) { assert_equal :waiting, Setup::MemoryChoice.new.standing }
  end

  test "reads a Brain that chose nothing as one with none, so a restore writes no local vectors there" do
    read = -> { Backup::Restore::Side.live.openings.dig("memory_setup", "mode") }
    MemorySetup.delete_all
    assert_equal "none", on_intel(&read)
    assert_equal "embed", on(Brain::Platform.new("linux"), &read)
  end

  private
    def on(platform)
      just = ActiveSupport::IsolatedExecutionState[:brain_platform]
      ActiveSupport::IsolatedExecutionState[:brain_platform] = platform
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[:brain_platform] = just
    end

    def on_intel(&) = on(Brain::Platform.new("intel_mac"), &)

    def choose_by_hand(**saved)
      MemorySetup.create!(mode: "embed", **saved)
    end

    def refused(name, &)
      error = assert_raises(Brain::Error::Validation, name) { acting_as(:owner, &) }
      assert_equal REASON, error.message, name
    end
end
