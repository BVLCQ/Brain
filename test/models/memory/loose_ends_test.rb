require "test_helper"

# The namespace of a test-only memory provider whose answer this file's ceiling test sets.
module Fermento; end

# The three loose ends Brain 2 fixed on its memory screen (L-14, decisions.md; spec/05 §7 lines 477–481), as test
# cases of the Memória port, each written to go red if its fix were undone:
#
# 1. the key is per provider: switching a slot's provider clears the key that belonged to the previous one, so no
#    provider is ever offered or sent another's key, and a provider you come back to finds no key kept for someone
#    else (`MemorySetupTest` holds the clearing itself; this is the owner's path across two switches);
# 2. the recall ceiling is preserved: a change of mode or of provider never alters the router's cap or ceiling;
# 3. the Base URL is preserved: a custom provider's endpoint survives saving the mode and the other slots.
class Memory::LooseEndsTest < ActiveSupport::TestCase
  LLM_KEY = "chave-anthropic-demo-0001"
  OTHER_KEY = "chave-openai-demo-0002"
  CONTEXT = "quando o forno a lenha foi conferido pela equipe?"
  Recollection = Brain::Extensions::MemoryProvider::Recollection

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
  end

  teardown do
    Brain::Extensions.registry = @official
    Fermento.send(:remove_const, :Probe) if Fermento.const_defined?(:Probe, false)
  end

  test "keeps every key with its own provider: none is offered or sent as another's, and coming back finds none" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { llm: { provider: "anthropic", key: LLM_KEY } }) }
    assert_equal LLM_KEY, Credential.find_by(key: "memory.llm").value

    # To OpenAI: the switch clears Anthropic's key, and the only key the slot can ever reach is OpenAI's own.
    acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "openai", key: OTHER_KEY } }) }
    assert_equal OTHER_KEY, Credential.find_by(key: "memory.llm").value
    assert_not_includes Credential.where("key LIKE 'memory.%'").pluck(:value), LLM_KEY

    # Back to Anthropic, in embed mode where no key is needed: the slot finds no key at all, and never the one that
    # belonged to OpenAI.
    acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "anthropic" } }) }
    assert_nil Credential.find_by(key: "memory.llm")
    assert_empty Credential.where("key LIKE 'memory.%'").where.not(key: "memory.llm")
    assert_equal({ "llm" => "anthropic" }, MemorySetup.current.providers.compact_blank)
  end

  test "preserves the recall ceiling across a change of mode and of provider" do
    answer_with do |bank|
      (1..10).map { |n| Recollection.new(bank:, code: "SRC-0901", label: "[doc]", excerpt: "resposta #{bank} número #{n} do forno", score: 0.9) }
    end

    before = Memory::Router.new.recall(CONTEXT)
    assert_equal 5, before.parts.size, "the ceiling is Brain 2's five"
    assert_equal 5, Memory::Router::LIMIT
    assert_equal 3, before.parts.count { it.leg == "memory" }, "each leg keeps its own cap"

    # The owner changes the mode and two providers in one act: nothing of it reaches the router.
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => LLM_KEY },
        "embeddings" => { "provider" => "cohere", "key" => OTHER_KEY } })
    end

    after = Memory::Router.new.recall(CONTEXT)
    assert_equal 5, after.parts.size, "a change of mode or provider never alters the ceiling"
    assert_equal before.parts.map(&:leg), after.parts.map(&:leg)
    assert_equal 3, after.parts.count { it.leg == "memory" }
    assert_equal 5, Memory::Router::LIMIT
  end

  test "preserves a custom provider's Base URL across saving the mode and the other slots" do
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "embed", slots: { embeddings: { provider: "custom", base_url: "https://vetores.forno-demo.com/v1", model: "bge-m3" } })
    end
    setup = MemorySetup.current
    assert_equal "https://vetores.forno-demo.com/v1", setup.base_url_of("embeddings")
    assert_equal [ "vetores.forno-demo.com" ], setup.hosts_of("embeddings")

    # Saving the mode alone, and the other slots with it: the endpoint and its model survive, whole.
    acting_as(:owner) do
      setup.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => LLM_KEY } })
      setup.configure(slots: { reranker: { provider: "cohere", key: OTHER_KEY } })
      setup.configure(mode: "embed")
    end

    # The preservation arm itself: the provider or the model chosen again, with no endpoint in the choice — what
    # `choose` keeps whole. A mutant that drops the kept URL makes this configure a refusal, not a silent loss.
    acting_as(:owner) do
      setup.configure(slots: { embeddings: { provider: "custom" } })
      setup.configure(slots: { embeddings: { model: "bge-m3" } })
    end

    setup.reload
    assert_equal "https://vetores.forno-demo.com/v1", setup.base_url_of("embeddings")
    assert_equal "bge-m3", setup.model_of("embeddings")
    assert_equal [ "vetores.forno-demo.com" ], setup.hosts_of("embeddings")
    assert_equal "embed", setup.mode
  end

  private
    # Registers a test-only provider (`fermento`, as RouterTest's), answering each bank with the block's recollections.
    def answer_with(&block)
      probe = Object.new
      probe.define_singleton_method(:recall) { |question, bank:, limit:| block.call(bank, question) }
      Fermento.const_set(:Probe, probe)

      manifest = Brain::Extensions::Manifest.parse("name" => "fermento", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "capabilities" => [ "memory.recall" ])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).memory_provider :fermento, provider: "Fermento::Probe"
      Extension.create!(name: "fermento", version: "1.0.0", enabled: true)
    end
end
