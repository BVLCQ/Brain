module Hindsight
  # The measured prices (P5-09, H-01, spec/05 §2): what each provider's own pricing page said it charges for a model
  # Brain's catalog offers, in US dollars per million tokens (input and output) or per request where the provider bills
  # by the call, read on MEASURED_ON. The meter and the rebuild preview compute every cost from these and from recorded
  # usage; nothing here is fetched (a provider is reached only with the owner's data behind its purpose), nothing is
  # typed by the owner, and a server's own figure is never read.
  #
  # A model the table does not hold has no price: `custom`'s, a vendor's newer one, or one whose page could not be read
  # (Cohere's embeddings and rerank, Fireworks' reranker, ZeroEntropy's). Its line says "custo não estimado" rather
  # than a guess. Rates are the standard tier, text in and out, under the provider's long-context cut; a model billed
  # per request carries `request` alone. Re-read each page before changing a line, and change MEASURED_ON with it.
  module Prices
    MEASURED_ON = Date.new(2026, 12, 21)

    Price = Brain::Extensions::MemoryProvider::Price

    TABLE = {
      # The LLM slot.
      "claude-haiku-5-5" => Price.new(input: "0.10", output: "0.50", source: "https://platform.claude.com/docs/en/about-claude/pricing",
        measured_on: MEASURED_ON), # prompts up to 100,000 tokens
      "gpt-6-luna" => Price.new(input: "0.10", output: "0.50", source: "https://developers.openai.com/api/docs/pricing", measured_on: MEASURED_ON),
      "accounts/fireworks/models/deepseek-v4p1-flash" => Price.new(input: "0.30", output: "1.20", source: "https://docs.fireworks.ai/serverless/pricing",
        measured_on: MEASURED_ON),
      "glm-5.3-flash" => Price.new(input: "0.15", output: "0.50", source: "https://docs.z.ai/guides/overview/pricing", measured_on: MEASURED_ON),
      "gemini-3.1-flash-lite" => Price.new(input: "0.25", output: "1.50", source: "https://aistudio.google.com/docs/pricing", measured_on: MEASURED_ON),
      "MiniMax-M3.1-Flash" => Price.new(input: "0.15", output: "0.60", source: "https://platform.minimax.io/docs/pricing/overview", measured_on: MEASURED_ON),

      # The embeddings slot: billed on input tokens alone.
      "text-embedding-3-small" => Price.new(input: "0.02", source: "https://developers.openai.com/api/docs/models/text-embedding-3-small",
        measured_on: MEASURED_ON),
      "fireworks/qwen3-embedding-8b" => Price.new(input: "0.10", source: "https://docs.fireworks.ai/serverless/pricing", measured_on: MEASURED_ON),

      # The reranker slot: billed by the search, not by the token.
      "cohere/rerank-v3.5" => Price.new(request: "0.002", source: "https://openrouter.ai/cohere/rerank-v3.5", measured_on: MEASURED_ON),

      # The decider slot: a hosted decision model reads and never writes, so output is free. The local decider is the same
      # model on this machine, which the provider prices local before it looks here.
      "hs-decide-1-flash" => Price.new(input: "0.02", output: "0", source: "https://hindsight.ai/pricing", measured_on: MEASURED_ON),
      "jev-latest" => Price.new(input: "0.042", output: "0", source: "https://typesafe.ai/pricing", measured_on: MEASURED_ON)
    }.freeze

    def self.for(model)
      TABLE[model.to_s]
    end
  end
end
