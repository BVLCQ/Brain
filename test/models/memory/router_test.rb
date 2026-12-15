require "test_helper"

# The namespace of a test-only memory provider whose answers each test sets.
module Fermento; end

# The provider legs of routed recall (P1-07, spec/05 §4): the one memory provider that is on answers the memory leg,
# then the knowledge leg; none on, or memory set to `none`, asks nobody; a failing leg is reported and skipped; an
# answer that breaks the contract is dropped.
class Memory::RouterTest < ActiveSupport::TestCase
  ROOT = Rails.root.join("test/fixtures/files/extensions")
  Recollection = Brain::Extensions::MemoryProvider::Recollection

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    Brain::Extensions::Loader.new(@registry).load(ROOT)
    require ROOT.join("caderno/app/models/caderno/provider.rb")
  end

  teardown do
    Brain::Extensions.registry = @official
    Fermento.send(:remove_const, :Probe) if Fermento.const_defined?(:Probe, false)
  end

  test "answers the memory leg, then the knowledge leg, from the provider that is on, each labelled" do
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)

    recollections = Memory::Router.new.recall("quando o forno foi conferido?")

    assert_equal [ [ "memory", "TASK-0901", "[observado]" ], [ "knowledge", "DOC-0003", "[doc]" ] ],
      recollections.map { [ it.bank, it.code, it.label ] }
    assert recollections.all?(Recollection)
  end

  test "answers the same from every presence, and writes nothing" do
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)

    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        assert_equal %w[ TASK-0901 DOC-0003 ], acting_as(who) { Memory::Router.new.recall("fermento").map(&:code) }, who
      end
    end
  end

  test "asks nobody when the provider is off, not installed, or memory is set to none" do
    asked = []
    provider = install_provider(enabled: false) { |bank| asked << bank; [ recollection(bank) ] }
    assert_empty Memory::Router.new.recall("fermento"), "off"

    provider.update!(enabled: true)
    MemorySetup.create!(mode: "none")
    assert_empty Memory::Router.new.recall("fermento"), "memory set to none"

    MemorySetup.delete_all
    provider.destroy!
    assert_empty Memory::Router.new.recall("fermento"), "registered, but not installed"
    assert_empty asked
  end

  test "asks the provider in every mode that keeps memory on" do
    install_provider(enabled: true) { |bank| [ recollection(bank) ] }

    %w[ embed full ].each do |mode|
      MemorySetup.create!(mode:)
      assert_equal %w[ memory knowledge ], Memory::Router.new.recall("fermento").map(&:bank), mode
      MemorySetup.delete_all
    end
  end

  test "reports a failing leg and keeps the other" do
    failing = nil
    install_provider(enabled: true) { |bank| bank == failing ? raise("caderno molhado") : [ recollection(bank) ] }

    { "knowledge" => %w[ memory ], "memory" => %w[ knowledge ] }.each do |bank, survivors|
      failing = bank
      recollections = nil
      assert_error_reported(RuntimeError) { recollections = Memory::Router.new.recall("fermento") }
      assert_equal survivors, recollections.map(&:bank), bank
    end
  end

  test "drops an answer that breaks the contract" do
    install_provider(enabled: true) do |bank|
      if bank == "memory"
        [ recollection(bank), { bank:, code: "TASK-0902" }, "forno conferido", nil, recollection("knowledge") ]
      else
        "massa descansando"
      end
    end

    assert_equal [ [ "memory", "TASK-0901" ] ], Memory::Router.new.recall("fermento").map { [ it.bank, it.code ] }
  end

  test "keeps at most the limit from each leg" do
    install_provider(enabled: true) { |bank| Array.new(3) { recollection(bank) } }

    assert_equal %w[ memory knowledge ], Memory::Router.new.recall("fermento", limit: 1).map(&:bank)
    assert_equal 6, Memory::Router.new.recall("fermento").size
  end

  test "hands back excerpts with line and paragraph separators intact" do
    excerpt = "forno\u2028conferido\u2029às 5h\u0085por heitor-demo"
    install_provider(enabled: true) { |bank| [ recollection(bank, excerpt:) ] }

    assert_equal [ excerpt, excerpt ], Memory::Router.new.recall("forno\u2028").map(&:excerpt)
  end

  test "answers nothing when no provider is registered" do
    assert_empty Memory::Router.new(registry: Brain::Extensions::Registry.new).recall("fermento")
  end

  private
    # Registers a provider, as the test-only extension `fermento`, that answers each bank with the block, and installs it.
    def install_provider(enabled:, &answer)
      probe = Object.new
      probe.define_singleton_method(:recall) { |_question, bank:, limit:| answer.call(bank) }
      Fermento.const_set(:Probe, probe)

      manifest = Brain::Extensions::Manifest.parse("name" => "fermento", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "capabilities" => [ "memory.recall" ])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).memory_provider :fermento, provider: "Fermento::Probe"
      Extension.create!(name: "fermento", version: "1.0.0", enabled:)
    end

    def recollection(bank, excerpt: "heitor-demo conferiu o forno")
      Recollection.new(bank:, code: "TASK-0901", label: "[observado]", excerpt:, score: 0.9)
    end
end
