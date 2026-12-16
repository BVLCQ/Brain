module Hindsight
  # The variables Hindsight's container reads for a memory setup (spec/05 §3), as Brain 2 wrote them
  # (providers.py `slot_env`): for each slot that runs, the wire Hindsight speaks to its provider, the endpoint, the
  # model and where the slot's key goes. The key itself is a Secret the Core fills (spec/11 R8): this map is all the
  # extension supplies, and it never reads a key.
  #
  # Embed mode runs no LLM, so the LLM's variables are left to the Compose file's local placeholder; in full mode they
  # name the owner's provider and its model per operation. The reranker off is Hindsight's RRF fusion.
  class Environment
    PREFIX = "HINDSIGHT_API_"

    Secret = Brain::Extensions::MemoryProvider::Secret

    # The wire each provider speaks, as Hindsight names it; one not listed speaks under its own name.
    WIRES = {
      "llm" => { "fireworks" => "openai", "zai" => "openai", "custom" => "openai" },
      "embeddings" => { "local" => "openai", "fireworks" => "openai", "openai" => "openai", "custom" => "openai" },
      "reranker" => { "fireworks" => "litellm-sdk", "custom" => "cohere" }
    }.freeze

    # The LLM's operations and the variable each one's model goes to.
    OPERATIONS = {
      "retain" => "RETAIN_LLM_MODEL", "consolidation" => "CONSOLIDATION_LLM_MODEL",
      "mental_models" => "MENTAL_MODEL_REFRESH_LLM_MODEL", "reflect" => "REFLECT_LLM_MODEL", "default" => "LLM_MODEL"
    }.freeze

    # Output sizes Hindsight cannot read from the model (Fireworks' Qwen3 embeddings, by MRL).
    DIMENSIONS = { "fireworks" => 1536 }.freeze

    # How many candidates a cloud reranker scores, where Brain 2 set it.
    CANDIDATES = { "fireworks" => 50 }.freeze

    def initialize(setup)
      @setup = setup
    end

    def variables
      [ llm, embeddings, reranker ].compact.reduce({}, :merge).transform_keys { "#{PREFIX}#{it}" }
    end

    private
      def llm
        if (slot = @setup.slots["llm"])
          wire = wire_of("llm", slot)
          variables = { "LLM_PROVIDER" => wire, "LLM_API_KEY" => Secret.new(slot: "llm") }
          variables["LLM_BASE_URL"] = slot.base_url if wire == "openai" && slot.base_url

          variables.merge(OPERATIONS.to_h { |operation, name| [ name, model_for(operation, slot) ] }.compact)
        end
      end

      def model_for(operation, slot)
        @setup.models[operation].presence || (slot.model if operation == "default")
      end

      def embeddings
        if (slot = @setup.slots["embeddings"])
          wire = wire_of("embeddings", slot)
          prefix = "EMBEDDINGS_#{wire.upcase}_"
          variables = { "EMBEDDINGS_PROVIDER" => wire, "#{prefix}MODEL" => slot.model }
          variables["#{prefix}BASE_URL"] = slot.base_url if wire == "openai" && slot.base_url
          variables["#{prefix}DIMENSIONS"] = DIMENSIONS[slot.provider]&.to_s
          variables["#{prefix}API_KEY"] = Secret.new(slot: "embeddings") unless slot.provider == "local"

          variables.compact
        end
      end

      def reranker
        if (slot = @setup.slots["reranker"])
          slot.provider == "off" ? { "RERANKER_PROVIDER" => "rrf" } : cloud_reranker(slot)
        end
      end

      def cloud_reranker(slot)
        wire = wire_of("reranker", slot)
        prefix = "RERANKER_#{wire.upcase.tr("-", "_")}_"
        variables = { "RERANKER_PROVIDER" => wire, "#{prefix}MODEL" => slot.model, "#{prefix}API_KEY" => Secret.new(slot: "reranker") }
        variables[wire == "litellm-sdk" ? "#{prefix}API_BASE" : "#{prefix}BASE_URL"] = slot.base_url
        variables["RERANKER_MAX_CANDIDATES"] = CANDIDATES[slot.provider]&.to_s

        variables.compact
      end

      def wire_of(slot_name, slot)
        WIRES.fetch(slot_name).fetch(slot.provider, slot.provider)
      end
  end
end
