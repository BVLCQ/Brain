require "test_helper"

# The measured prices of `hindsight` (P5-09, spec/05 §2): each model Brain's catalog offers that has a price on its
# provider's own page is priced from it, with that page and the day it was read; a model the table does not hold has
# none, and the meter says "custo não estimado" instead of guessing. The Core computes a cost from tokens and a Price,
# as Brain 2's decimal case did (`US$ 1,25`, 12.500 tokens in and 3.400 out at 0.10 and 0.50).
class Hindsight::PricesTest < ActiveSupport::TestCase
  MemoryProvider = Brain::Extensions::MemoryProvider
  Price = MemoryProvider::Price

  # The models of the catalog with a price on their provider's page, read on the day the table says.
  MEASURED = %w[
    claude-haiku-5-5 gpt-6-luna accounts/fireworks/models/deepseek-v4p1-flash glm-5.3-flash gemini-3.1-flash-lite
    MiniMax-M3.1-Flash text-embedding-3-small fireworks/qwen3-embedding-8b cohere/rerank-v3.5 hs-decide-1-flash jev-latest
  ].freeze

  test "prices the models of the catalog from their provider's page, read on the day measured" do
    models = MemorySetup::Catalog::VENDORS.map(&:model).compact + %w[ gpt-6-luna ]

    assert_equal MEASURED.sort, Hindsight::Prices::TABLE.keys.sort
    MEASURED.each do |model|
      price = Hindsight::Provider.price(model)
      assert_equal Hindsight::Prices::MEASURED_ON, price.measured_on, model
      assert_match %r{\Ahttps://}, price.source, model
      assert_operator [ price.input, price.output, price.request ].compact.sum, :>, 0, model
      assert_includes models, model, "a price for a model the catalog offers"
    end
  end

  test "prices every vendor's default model that has a page, and none for the ones without" do
    unknown = MemorySetup::Catalog::VENDORS.map(&:model).compact - MEASURED

    assert_equal %w[embed-multilingual-v3.0 fireworks_ai/fireworks/qwen3-reranker-8b rerank-v3.5 text-embedding-bge-m3 zerank-2],
      unknown.sort, "the local embeddings and the providers whose page could not be read stay unpriced"
    unknown.each { |model| assert_nil Hindsight::Provider.price(model), model }
    [ nil, "", "modelo-proprio", "openai/gpt-6-luna" ].each { |model| assert_nil Hindsight::Provider.price(model), model.inspect }
  end

  test "prices the decider's hosted models on input alone, and the reranker by the call" do
    hindsight = Hindsight::Provider.price("hs-decide-1-flash")
    assert_equal [ BigDecimal("0.02"), BigDecimal(0), nil ], [ hindsight.input, hindsight.output, hindsight.request ]

    typesafe = Hindsight::Provider.price("jev-latest")
    assert_equal [ BigDecimal("0.042"), BigDecimal(0), nil ], [ typesafe.input, typesafe.output, typesafe.request ]

    rerank = Hindsight::Provider.price("cohere/rerank-v3.5")
    assert_equal [ nil, nil, BigDecimal("0.002") ], [ rerank.input, rerank.output, rerank.request ]

    embeddings = Hindsight::Provider.price("text-embedding-3-small")
    assert_equal [ BigDecimal("0.02"), nil, nil ], [ embeddings.input, embeddings.output, embeddings.request ]
  end

  test "computes a cost from tokens and a price, per million, and from calls at a price per request" do
    price = Hindsight::Provider.price("gpt-6-luna")

    assert_equal BigDecimal("0.00295"), price.cost(12_500, 3_400, 3)
    assert_equal BigDecimal("1.25"), price.cost(12_500_000, 0, 0)
    assert_equal BigDecimal("0.006"), Hindsight::Provider.price("cohere/rerank-v3.5").cost(900_000, 0, 3), "tokens are free on a per-call price"
  end

  test "prices a local model at nothing, whatever it recorded" do
    local = Price.local

    assert local.local?
    assert_equal BigDecimal(0), local.cost(500_000, 1_000, 9)
    assert_equal false, Hindsight::Provider.price("gpt-6-luna").local?
  end

  test "computes a usage's cost from its own tokens, and never estimates one recorded by calls alone" do
    priced = MemoryProvider::Usage.new(kind: "llm", operation: "retain", model: "gpt-6-luna", requests: 3,
      input_tokens: 12_500, output_tokens: 3_400, price: Hindsight::Provider.price("gpt-6-luna"))
    assert_equal BigDecimal("0.00295"), priced.cost

    calls_only = priced.with(recorded: "calls", price: Hindsight::Provider.price("hs-decide-1-flash"), input_tokens: 0, output_tokens: 0)
    assert_nil calls_only.cost, "no token was recorded, so no price per token applies"

    local_calls = calls_only.with(price: Price.local)
    assert_equal BigDecimal(0), local_calls.cost
    assert_nil priced.with(price: nil).cost
  end

  test "refuses a usage recorded any other way" do
    assert_raises(ArgumentError) do
      MemoryProvider::Usage.new(kind: "llm", operation: "retain", model: "gpt-6-luna", requests: 1, input_tokens: 1, output_tokens: 1, price: nil, recorded: "guess")
    end
  end

  test "merges two lines of one call into one, and tells a local line from an unpriced one" do
    one = MemoryProvider::Usage.new(kind: "llm", operation: "retain", model: "gpt-6-luna", requests: 1, input_tokens: 10, output_tokens: 2,
      price: Hindsight::Provider.price("gpt-6-luna"))
    merged = one.merge(one.with(requests: 2, input_tokens: 20, output_tokens: 4))

    assert_equal [ 3, 30, 6 ], [ merged.requests, merged.input_tokens, merged.output_tokens ]
    assert_not_equal one.with(price: Price.local).key, one.with(price: nil).key
    assert_not_equal one.key, one.with(operation: "reflect").key
  end
end
