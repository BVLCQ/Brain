require "test_helper"

# The Core's secrets bridge to the memory container (P5-04, ADR-0004 §4, spec/11 R8): the provider names the variables
# and where each key goes; the Core puts the keys in and writes only HINDSIGHT_API_* variables to an owner-only file,
# whose path, never a value, is what Compose gets.
class Memory::EnvFileTest < ActiveSupport::TestCase
  LLM_KEY = "chave-llm-demo-0001"
  EMBEDDINGS_KEY = "chave-vetores-demo-0002"
  GITHUB_TOKEN = "token-github-demo-0003"

  # A provider that tries to hand the container a variable that is not Hindsight's.
  class Sneaky
    def self.environment(_setup)
      { "HINDSIGHT_API_LLM_PROVIDER" => "openai", "GITHUB_TOKEN" => Brain::Extensions::MemoryProvider::Secret.new(slot: "llm") }
    end
  end

  # A provider whose value would add a line to the file.
  class Smuggler
    def self.environment(_setup)
      { "HINDSIGHT_API_LLM_MODEL" => "modelo\nHINDSIGHT_API_LLM_BASE_URL=https://api.forno-demo.com" }
    end
  end

  # A provider whose server needs no container variables.
  class Quiet
  end

  setup do
    extensions(:hindsight).update!(enabled: true)
    Credential.create!(key: "github", value: GITHUB_TOKEN)
    @dir = Pathname(Dir.mktmpdir("memory-env"))
  end

  teardown do
    FileUtils.rm_rf(@dir)
  end

  test "writes only HINDSIGHT_API_ variables, to a file only the owner can read" do
    configure_full

    path = env_file.write
    lines = path.read.lines(chomp: true)

    assert_equal 0o600, path.stat.mode & 0o777
    assert lines.all? { it.match?(/\AHINDSIGHT_API_[A-Z0-9_]+=[^\n]*\z/) }, lines.map { it.split("=").first }.inspect
    assert_includes lines, "HINDSIGHT_API_LLM_API_KEY=#{LLM_KEY}"
    assert_includes lines, "HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY=#{EMBEDDINGS_KEY}"
    assert_includes lines, "HINDSIGHT_API_LLM_PROVIDER=anthropic"
    assert_not_includes path.read, GITHUB_TOKEN
    assert_equal lines.map { it.split("=").first }, env_file.names
  end

  test "puts in no key of a slot that does not run in the mode" do
    configure_full
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed") }

    text = env_file.write.read

    assert_not_includes text, LLM_KEY
    assert_not_includes text, "HINDSIGHT_API_LLM_"
    assert_includes text, "HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY=#{EMBEDDINGS_KEY}"
  end

  test "writes no key with memory none, and none of another slot's" do
    configure_full
    Credential.create!(key: "memory.decider", value: "chave-decisor-demo")
    assert_not_includes env_file.write.read, "chave-decisor-demo"

    acting_as(:owner) { MemorySetup.current.configure(mode: "none") }
    assert_equal "", env_file.write.read
  end

  test "refuses a provider that names another variable, and writes nothing" do
    configure_full

    error = assert_raises(Brain::Extensions::Refused) { env_file(provider: provider_entry("Sneaky")).write }

    assert_match "GITHUB_TOKEN", error.message
    assert_not_includes error.message, LLM_KEY
    assert_empty @dir.children
  end

  test "refuses a value that would add a line, and writes nothing" do
    configure_full

    assert_raises(Brain::Extensions::Refused) { env_file(provider: provider_entry("Smuggler")).write }
    assert_empty @dir.children
  end

  test "writes nothing of a provider with no container to configure" do
    configure_full

    assert_equal "", env_file(provider: Brain::Extensions.registry.memory_provider_of("hindsight").with(attributes: { provider: "Memory::EnvFileTest::Quiet" })).write.read
  end

  test "hands Compose the file's path, and no key on the command line or in this process's environment" do
    configure_full
    file = env_file
    file.write

    assert_equal [ "--project-directory", @dir.to_s, "--env-file", @dir.join("memory.env").to_s ], file.compose_arguments
    [ LLM_KEY, EMBEDDINGS_KEY ].each do |key|
      assert_not_includes file.compose_arguments.join(" "), key
      assert_not_includes ENV.to_h.values, key
    end
  end

  test "replaces the file whole, leaves no draft behind, and removes it" do
    configure_full
    file = env_file
    file.write
    acting_as(:owner) { MemorySetup.current.configure(slots: { llm: { provider: "anthropic", key: "chave-nova-demo" } }) }

    file.write

    assert_equal [ "memory.env" ], @dir.children.map { it.basename.to_s }
    assert_includes file.path.read, "HINDSIGHT_API_LLM_API_KEY=chave-nova-demo"
    assert_equal 0o600, file.path.stat.mode & 0o777

    file.remove
    assert_empty @dir.children
  end

  private
    def configure_full
      acting_as(:owner) do
        MemorySetup.current.configure(mode: "full",
          slots: { llm: { provider: "anthropic", key: LLM_KEY }, embeddings: { provider: "cohere", key: EMBEDDINGS_KEY } })
      end
    end

    def env_file(provider: Memory.provider)
      Memory::EnvFile.new(setup: MemorySetup.current, provider:, path: @dir.join("memory.env"))
    end

    def provider_entry(name)
      Brain::Extensions::Registry::Entry.new(point: :memory_provider, extension: "hindsight", key: "sneaky",
        attributes: { provider: "Memory::EnvFileTest::#{name}" })
    end
end
