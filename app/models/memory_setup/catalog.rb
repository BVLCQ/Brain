# Brain 2's curated providers per memory slot (providers.py, `PROVIDERS` and `_CLOUD_HOSTS`), plus `custom`: an
# endpoint the owner names, with its model. Each vendor says where it is reached (its endpoint, or the hosts its own
# SDK calls), the model Brain starts it on, whether it runs on this machine, and whether it takes a key.
#
# Local embeddings are LM Studio's `bge-m3` on the host's loopback, seen from the container (Q-03, P0-05); the reranker
# is off by default, which is Hindsight's RRF fusion, and nothing leaves. Brain 2's subscription LLMs (claude-code,
# xai-oauth, chatgpt…) sign in inside the container, which is the runtime's job (P5-01), so they are not offered yet.
#
# The decider (P5-08, H-07, N-11) is Brain 2's `decision` slot: off by default; `local`, Hindsight's `hs-decide-1-flash`
# on MLX, on a Mac with Apple Silicon, installed by Brain (Memory::Runtime::Mlx); or hosted, at Hindsight's inference cloud, OpenAI or
# Typesafe, whose endpoints Brain calls itself (Memory::Decider). The hosted ones keep the owner's typed consent
# (spec/05 §3: P-10 does not lift it), and none takes a custom endpoint.
module MemorySetup::Catalog
  CUSTOM = "custom"

  # The container reaches the host's loopback by this name.
  HOST_LOOPBACK = "host.docker.internal"

  Vendor = Data.define(:slot, :name, :base_url, :hosts, :model, :local, :key) do
    def initialize(slot:, name:, base_url: nil, hosts: [], model: nil, local: false, key: true)
      hosts = (hosts + [ base_url && URI(base_url).host ]).compact.uniq.freeze
      super(slot:, name:, base_url:, hosts:, model:, local:, key:)
    end

    def custom?
      name == CUSTOM
    end
  end

  VENDORS = [
    Vendor.new(slot: "llm", name: "anthropic", hosts: %w[ api.anthropic.com ], model: "claude-haiku-5-5"),
    Vendor.new(slot: "llm", name: "openai", hosts: %w[ api.openai.com ], model: "gpt-6-luna"),
    Vendor.new(slot: "llm", name: "fireworks", base_url: "https://api.fireworks.ai/inference/v1",
      model: "accounts/fireworks/models/deepseek-v4p1-flash"),
    Vendor.new(slot: "llm", name: "zai", base_url: "https://api.z.ai/api/coding/paas/v4", model: "glm-5.3-flash"),
    Vendor.new(slot: "llm", name: "gemini", hosts: %w[ generativelanguage.googleapis.com ], model: "gemini-3.1-flash-lite"),
    Vendor.new(slot: "llm", name: "minimax", hosts: %w[ api.minimax.io api.minimaxi.com ], model: "MiniMax-M3.1-Flash"),
    Vendor.new(slot: "llm", name: CUSTOM),

    Vendor.new(slot: "embeddings", name: "local", base_url: "http://#{HOST_LOOPBACK}:1234/v1", model: "text-embedding-bge-m3",
      local: true, key: false),
    Vendor.new(slot: "embeddings", name: "fireworks", base_url: "https://api.fireworks.ai/inference/v1",
      model: "fireworks/qwen3-embedding-8b"),
    Vendor.new(slot: "embeddings", name: "openai", hosts: %w[ api.openai.com ], model: "text-embedding-3-small"),
    Vendor.new(slot: "embeddings", name: "cohere", hosts: %w[ api.cohere.ai api.cohere.com ], model: "embed-multilingual-v3.0"),
    Vendor.new(slot: "embeddings", name: CUSTOM),

    Vendor.new(slot: "reranker", name: "off", local: true, key: false),
    Vendor.new(slot: "reranker", name: "fireworks", base_url: "https://api.fireworks.ai/inference/v1",
      model: "fireworks_ai/fireworks/qwen3-reranker-8b"),
    Vendor.new(slot: "reranker", name: "cohere", hosts: %w[ api.cohere.ai api.cohere.com ], model: "rerank-v3.5"),
    Vendor.new(slot: "reranker", name: "zeroentropy", hosts: %w[ api.zeroentropy.dev ], model: "zerank-2"),
    Vendor.new(slot: "reranker", name: "openrouter", hosts: %w[ openrouter.ai ], model: "cohere/rerank-v3.5"),
    Vendor.new(slot: "reranker", name: CUSTOM),

    Vendor.new(slot: "decider", name: "off", local: true, key: false),
    Vendor.new(slot: "decider", name: "local", model: "hs-decide-1-flash", local: true, key: false),
    Vendor.new(slot: "decider", name: "hindsight", base_url: "https://inference.hindsight.vectorize.io", model: "hs-decide-1-flash"),
    Vendor.new(slot: "decider", name: "openai", base_url: "https://api.openai.com/v1", model: "gpt-6-luna"),
    Vendor.new(slot: "decider", name: "typesafe", base_url: "https://api.typesafe.ai", model: "jev-latest")
  ].freeze

  # What a slot runs on until the owner chooses: local embeddings, no reranker and no decider. The LLM has none, as only
  # full mode runs it, and full mode asks for one.
  DEFAULTS = { "embeddings" => "local", "reranker" => "off", "decider" => "off" }.freeze

  class << self
    def slots
      VENDORS.map(&:slot).uniq
    end

    def vendors(slot)
      VENDORS.select { it.slot == slot.to_s }
    end

    def vendor(slot, name)
      VENDORS.find { it.slot == slot.to_s && it.name == name.to_s }
    end
  end
end
