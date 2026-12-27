require "test_helper"
require_relative "import_test_helper"

# The names of his keys in Brain 2 (P9-02, spec/09 §1): what leaves the reader is names that look like names, and counts.
class Brain2Import::KeysTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  LLM = "HINDSIGHT_API_LLM_API_KEY"
  STAMP = { stamp: nil, names: [ LLM ] }.freeze

  test "sorts the names by what each opened, with the provider its part of the memory had" do
    folder = with_keys(<<~ENV, memory: "llm_provider = \"fireworks\"\nembeddings_provider = \"cohere\"\nembeddings_model = \"embed-demo\"\nreranker_provider = \"off\"")
      # GITHUB_TOKEN=comentado-demo
      GOOGLE_REFRESH_TOKEN=segredo-demo
      #{LLM}=segredo-demo
      HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY=segredo-demo
      HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY=segredo-demo
      HINDSIGHT_API_RERANKER_ZEROENTROPY_API_KEY=segredo-demo
      HINDSIGHT_API_TOKEN=segredo-demo
      HINDSIGHT_API_REFLECT_LLM_API_KEY=segredo-demo
      CHAVE_DEMO_KEY=segredo-demo
      HINDSIGHT_API_RETAIN_LLM_MODEL=segredo-demo
    ENV
    found = keys(folder)

    assert_equal [ [ LLM, "llm", "fireworks", nil ], [ "HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY", "embeddings", "cohere", "embed-demo" ] ], found["usable"].map { it.values_at("name", "slot", "provider", "model") }
    assert_equal({ "google" => %w[ GOOGLE_REFRESH_TOKEN ], "idle" => %w[ HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY HINDSIGHT_API_RERANKER_ZEROENTROPY_API_KEY ],
      "settings" => %w[ HINDSIGHT_API_RETAIN_LLM_MODEL ], "gone" => %w[ HINDSIGHT_API_TOKEN HINDSIGHT_API_REFLECT_LLM_API_KEY ] }, found["others"])
    assert_equal [ 1, 0 ], found.values_at("hidden", "unread")
    assert_no_match(/segredo-demo|comentado-demo|CHAVE_DEMO/, found.to_json)
  end

  test "knows of no provider when Brain 2 names none, and guesses none" do
    assert_equal({ "usable" => [], "others" => { "unnamed" => [ LLM ] } }, keys(with_keys("#{LLM}=segredo-demo")).slice("usable", "others"))
  end

  test "counts a line that does not read and a name that may be a value, and shows neither" do
    lines = [ "segredo-demo-sozinho", "#{LLM}=\"segredo-demo sem fim", "CHAVE_RUIM_KEY=caf\xE9".b, "CHAVE_LONGA_KEY=#{"x" * 4_001}", "= segredo-demo" ]
    hidden = %w[ sk-segredo-demo= U0VHUkVETw== FORNODEMO1234FARINHA5678=x SK_LIVE_5A8B9C2D=x chave_minuscula=x SEGREDO=x CHAVE_DEMO.X=x SK_LIVE_DEMOFARINHA=x HINDSIGHT_API_DEMOFARINHA=x HINDSIGHT_API_DEMOFARINHA_MODEL=x ABCD_EFGH_KEY=x VAZIA_DEMO_KEY= ]
    found = keys(with_keys((lines + hidden + [ "", "   " ]).map(&:b).join("\r\n")))

    assert_equal [ lines.size, hidden.size, {}, [] ], found.values_at("unread", "hidden", "others", "usable")
    assert_no_match(/segredo|SEGREDO|FARINHA5678|5A8B|DEMOFARINHA|minuscula|ABCD/, found.except("name").to_json)
  end

  test "reads a value as Docker does, the last one of a name, and gives only the names asked" do
    { "a b" => "\"a b\" # nota", "a#b" => "a#b", "a" => "a # nota", "x=y" => "x=y", "it's" => "\"it's\"", "último" => "velho\nexport #{LLM} = último" }.each do |value, written|
      folder = with_keys("\uFEFF#{LLM}=#{written}\nCHAVE_DEMO=outro-demo\n")
      assert_equal({ LLM => value }, Brain2Import::Arrival.key_values(folder.to_s, stamp: keys(folder)["stamp"], names: [ LLM ]), written)
    end
  end

  test "gives no earlier value of a name whose last line does not read, or is blank" do
    [ "\"nova-demo", "caf\xE9".b, "x" * 4_001, "\" \"", "\u00A0", "" ].each do |last|
      folder = with_keys("#{LLM}=velha-demo\n#{LLM}=".b + last.b + "\n", memory: "llm_provider = \"openai\"")
      assert_empty keys(folder)["usable"], last
      assert_empty Brain2Import::Arrival.key_values(folder.to_s, stamp: keys(folder)["stamp"], names: [ LLM ]), last
    end
    assert_equal [ LLM ], keys(with_keys("#{LLM}=\"velha\n#{LLM}=nova-demo", memory: "llm_provider = \"openai\""))["usable"].pluck("name")
  end

  test "compares what his file says of a provider with brain.toml, and answers only whether they agree" do
    fireworks, custom = "https://api.fireworks.ai/inference/v1", "embeddings_base_url = \"https://vetores.example.com/v1\""
    {
      [ "llm", "fireworks" ] => { "PROVIDER=openai\nBASE_URL=#{fireworks}" => true, "PROVIDER=fireworks" => true, "PROVIDER=\"openai\nPROVIDER=fireworks" => true, "PROVIDER=\nBASE_URL=" => true, "BASE_URL=HTTPS://API.FIREWORKS.AI/x" => true, "PROVIDER=openai" => false,
        "PROVIDER=anthropic" => false, "PROVIDER=openai\nBASE_URL=https://api.z.ai/v4" => false, "BASE_URL=api.fireworks.ai" => false, "BASE_URL=http://[" => false, "PROVIDER=\"openai" => false, "PROVIDER openai" => false,
        "PROVIDER=openai\nBASE_URL=#{fireworks}\nBASE_URL=\"x" => false, "BASE_URL=https://api.fireworks.ai.example.com/" => false },
      [ "llm", "anthropic" ] => { "PROVIDER=anthropic" => true, "PROVIDER=Anthropic" => true, "PROVIDER=openai" => false, "BASE_URL=#{fireworks}" => false },
      [ "embeddings", "openai" ] => { "PROVIDER=openai" => true, "OPENAI_BASE_URL=https://api.openai.com/v1" => true, "COHERE_BASE_URL=https://api.cohere.com" => true, "PROVIDER=openai\nOPENAI_BASE_URL=#{fireworks}" => false, "PROVIDER=cohere" => false },
      [ "embeddings", "custom", custom ] => { "PROVIDER=openai\nOPENAI_BASE_URL=https://vetores.example.com/v1" => true, "PROVIDER=openai" => false, "OPENAI_BASE_URL=#{fireworks}" => false },
      [ "reranker", "fireworks" ] => { "PROVIDER=litellm-sdk\nLITELLM_SDK_API_BASE=#{fireworks}" => true, "PROVIDER=litellm-sdk" => false, "PROVIDER=cohere" => false, "LITELLM_SDK_API_BASE=https://api.cohere.com" => false }
    }.each do |(slot, provider, rest), cases|
      name = Brain2Import::Keys::SLOTS[slot][provider]
      cases.each do |lines, agrees|
        env = lines.lines.map { "HINDSIGHT_API_#{slot.upcase}_#{it.chomp}\n" }.join
        found = keys(with_keys("#{env}#{name}=segredo-demo", memory: "#{slot}_provider = \"#{provider}\"\n#{rest}"))
        assert_equal [ [ name, agrees ] ], found["usable"].map { it.values_at("name", "agrees") }, "#{provider}: #{lines}"
        assert_equal [ lines.match?(/PROVIDER=\S|(?<!COHERE_)(?:BASE_URL|API_BASE)=\S/) ], found["usable"].pluck("said"), "#{provider}: #{lines}" if agrees
        assert_no_match(/api\.|https/i, found.merge("usable" => found["usable"].map { it.except("base_url") }).to_json)
      end
    end
  end

  # Brain 2 and this Brain's own memory extension write the same variables to the same server.
  test "knows each provider's wire and key as Hindsight's extension writes them" do
    assert_equal Hindsight::Environment::WIRES.transform_values { it.except("local") }, Brain2Import::Keys::WIRES
    MemorySetup::Catalog::VENDORS.select { it.key && it.slot != "decider" }.each do |vendor|
      slot = Brain::Extensions::MemoryProvider::Slot.new(provider: vendor.name, base_url: vendor.base_url || "https://vetores.example.com", model: "m", local: false)
      written = Hindsight::Environment.new(Brain::Extensions::MemoryProvider::Setup.new(mode: "full", slots: { vendor.slot => slot }, models: {})).variables
      assert_includes written.keys, Brain2Import::Keys::SLOTS[vendor.slot][vendor.name], vendor.name
    end
  end

  test "hides the values from whoever prints it" do
    read = Brain2Import::Keys.new("#{LLM}=segredo-demo".b)

    assert_equal "#<Brain2Import::Keys>", read.inspect
    assert_no_match "segredo-demo", [ read ].pretty_inspect
  end

  test "gives no value of a file, or of a configuration, that is not as he saw it" do
    [ "config/.env", "config/brain.toml" ].each do |part|
      folder = with_keys("#{LLM}=segredo-demo")
      stamp = keys(folder)["stamp"]
      folder.join(part).open("a") { it.write("\n# nota\n") }

      error = assert_raises(Brain::Extensions::Refused, part) { Brain2Import::Arrival.key_values(folder.to_s, **STAMP, stamp:) }
      assert_equal :import_folder_changed, error.reason
    end
  end

  test "refuses a file that is not there, is no file, is too large, does not open or leads outside, and says nothing in it" do
    outside = Pathname(@instances).join("fora.env").tap { it.write("#{LLM}=segredo-demo") }
    spoils = { import_keys_missing: ->(at) { at.delete }, import_link_outside: ->(at) { at.delete; at.make_symlink(outside) }, import_part_unreadable: ->(at) { at.chmod(0o000) } }
      .to_a + [ ->(at) { at.delete; File.mkfifo(at) }, ->(at) { at.delete; at.mkpath }, ->(at) { at.write("segredo-demo" * 6_000) } ].map { [ :import_part_broken, it ] }

    spoils.each_with_index do |(reason, spoil), way|
      folder = with_keys("#{LLM}=segredo-demo").tap { spoil.call(it.join("config/.env")) }
      error = assert_raises(Brain::Extensions::Refused, "#{reason} #{way}") { keys(folder) }
      assert_equal [ reason, false, false ], [ error.reason, error.message.include?("segredo-demo"), error.message.include?(@instances) ], way
    end
  end

  test "leaves his folder as it was after the names and the values" do
    folder = with_keys("#{LLM}=segredo-demo")
    before = picture_of(folder)
    Brain2Import::Arrival.key_values(folder.to_s, stamp: keys(folder)["stamp"], names: [ LLM ])

    assert_equal before, picture_of(folder)
  end

  private
    def keys(folder) = Brain2Import::Arrival.keys(folder.to_s, hosts: Brain2::Import::Keys.hosts)

    def with_keys(env, memory: "")
      instance([ owner_added ], brain_toml: "#{BRAIN_TOML}[memory]\n#{memory}\n") { it.join("config/.env").binwrite(env) }
    end
end
