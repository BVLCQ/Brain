require "test_helper"

# The hindsight extension's variable map (P5-04, spec/05 §3, spec/11 R8): Brain 2's `slot_env` for each slot that
# runs, with a Secret wherever a key goes. The extension never holds a key.
class Hindsight::EnvironmentTest < ActiveSupport::TestCase
  Setup = Brain::Extensions::MemoryProvider::Setup
  Slot = Brain::Extensions::MemoryProvider::Slot
  Secret = Brain::Extensions::MemoryProvider::Secret

  LOCAL_EMBEDDINGS = Slot.new(provider: "local", base_url: "http://host.docker.internal:1234/v1", model: "text-embedding-bge-m3", local: true)
  NO_RERANKER = Slot.new(provider: "off", base_url: nil, model: nil, local: true)

  test "sets up embed mode on local embeddings and RRF fusion, with no LLM and no key" do
    variables = Hindsight::Provider.environment(Setup.new(mode: "embed", slots: { "embeddings" => LOCAL_EMBEDDINGS, "reranker" => NO_RERANKER }, models: {}))

    assert_equal({
      "HINDSIGHT_API_EMBEDDINGS_PROVIDER" => "openai",
      "HINDSIGHT_API_EMBEDDINGS_OPENAI_MODEL" => "text-embedding-bge-m3",
      "HINDSIGHT_API_EMBEDDINGS_OPENAI_BASE_URL" => "http://host.docker.internal:1234/v1",
      "HINDSIGHT_API_RERANKER_PROVIDER" => "rrf"
    }, variables)
  end

  test "sets up full mode with the owner's LLM, its model per operation and where its key goes" do
    llm = Slot.new(provider: "fireworks", base_url: "https://api.fireworks.ai/inference/v1", model: "accounts/fireworks/models/deepseek-v4p1-flash", local: false)
    variables = Hindsight::Provider.environment(Setup.new(mode: "full", slots: { "llm" => llm, "embeddings" => LOCAL_EMBEDDINGS, "reranker" => NO_RERANKER },
      models: { "reflect" => "accounts/fireworks/models/kimi-k3" }))

    assert_equal "openai", variables["HINDSIGHT_API_LLM_PROVIDER"]
    assert_equal "https://api.fireworks.ai/inference/v1", variables["HINDSIGHT_API_LLM_BASE_URL"]
    assert_equal "accounts/fireworks/models/deepseek-v4p1-flash", variables["HINDSIGHT_API_LLM_MODEL"]
    assert_equal "accounts/fireworks/models/kimi-k3", variables["HINDSIGHT_API_REFLECT_LLM_MODEL"]
    assert_not variables.key?("HINDSIGHT_API_RETAIN_LLM_MODEL")
    assert_equal Secret.new(slot: "llm"), variables["HINDSIGHT_API_LLM_API_KEY"]
  end

  test "speaks to a vendor's own SDK under its name, with no endpoint" do
    llm = Slot.new(provider: "anthropic", base_url: nil, model: "claude-haiku-5-5", local: false)
    variables = Hindsight::Provider.environment(Setup.new(mode: "full", slots: { "llm" => llm }, models: {}))

    assert_equal({ "HINDSIGHT_API_LLM_PROVIDER" => "anthropic", "HINDSIGHT_API_LLM_MODEL" => "claude-haiku-5-5",
      "HINDSIGHT_API_LLM_API_KEY" => Secret.new(slot: "llm") }, variables)
  end

  test "sends cloud embeddings and a cloud reranker their key through a Secret" do
    embeddings = Slot.new(provider: "fireworks", base_url: "https://api.fireworks.ai/inference/v1", model: "fireworks/qwen3-embedding-8b", local: false)
    reranker = Slot.new(provider: "fireworks", base_url: "https://api.fireworks.ai/inference/v1", model: "fireworks_ai/fireworks/qwen3-reranker-8b", local: false)
    variables = Hindsight::Provider.environment(Setup.new(mode: "embed", slots: { "embeddings" => embeddings, "reranker" => reranker }, models: {}))

    assert_equal "1536", variables["HINDSIGHT_API_EMBEDDINGS_OPENAI_DIMENSIONS"]
    assert_equal Secret.new(slot: "embeddings"), variables["HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY"]
    assert_equal "litellm-sdk", variables["HINDSIGHT_API_RERANKER_PROVIDER"]
    assert_equal "https://api.fireworks.ai/inference/v1", variables["HINDSIGHT_API_RERANKER_LITELLM_SDK_API_BASE"]
    assert_equal "50", variables["HINDSIGHT_API_RERANKER_MAX_CANDIDATES"]
    assert_equal Secret.new(slot: "reranker"), variables["HINDSIGHT_API_RERANKER_LITELLM_SDK_API_KEY"]
  end

  test "names only HINDSIGHT_API_ variables, and no key, for every provider in the catalog" do
    MemorySetup::Catalog::VENDORS.each do |vendor|
      slot = Slot.new(provider: vendor.name, base_url: vendor.base_url || (vendor.custom? ? "https://api.forno-demo.com/v1" : nil),
        model: vendor.model || "modelo-demo", local: vendor.local)
      variables = Hindsight::Provider.environment(Setup.new(mode: "full", slots: { vendor.slot => slot }, models: {}))

      assert variables.keys.all? { it.start_with?("HINDSIGHT_API_") }, "#{vendor.slot} #{vendor.name}"
      assert variables.values.all? { it.is_a?(String) || it == Secret.new(slot: vendor.slot) }, "#{vendor.slot} #{vendor.name}"
    end
  end
end
