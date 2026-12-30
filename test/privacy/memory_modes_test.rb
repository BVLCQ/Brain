require "test_helper"

# The privacy suite per memory mode (P5-04, spec/05 §3, P-10): for none, embed and full, what may leave the machine and
# to where. The setup says it (MemorySetup#egress, what the screen shows), Outbound lets only that through and lists
# every call, and the memory container's file carries only the keys of the slots that leave in that mode.
class MemoryModesTest < ActiveSupport::TestCase
  include FakeDocs

  LLM_KEY = "chave-llm-demo-0001"
  EMBEDDINGS_KEY = "chave-vetores-demo-0002"
  DECIDER_KEY = "chave-decisor-demo-0003"

  CALLS = {
    "memory.llm" => %w[ https://api.anthropic.com/v1/messages https://api.openai.com/v1/chat/completions ],
    "memory.embeddings" => %w[ https://api.cohere.com/v2/embed https://api.openai.com/v1/embeddings ],
    "memory.reranker" => %w[ https://api.cohere.com/v2/rerank https://api.zeroentropy.dev/v1/rerank ],
    "memory.decider" => %w[ https://api.openai.com/v1/chat/completions https://inference.hindsight.vectorize.io/v1/systemone ]
  }.freeze

  setup do
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, /.*/)
    @dir = Pathname(Dir.mktmpdir("memory-modes"))
  end

  teardown do
    FileUtils.rm_rf(@dir)
  end

  test "none sends nothing out, whatever the providers chosen" do
    configure(mode: "full", llm: { provider: "anthropic", key: LLM_KEY }, embeddings: { provider: "cohere", key: EMBEDDINGS_KEY })
    configure(mode: "none")

    assert_empty memory_setup.egress
    assert_empty sent
    assert_not_requested :any, /.*/
    assert_equal "", env_text
  end

  test "embed on local embeddings sends nothing out" do
    configure(mode: "embed")

    assert_equal [ "local", "off" ], [ memory_setup.provider_of("embeddings"), memory_setup.provider_of("reranker") ]
    assert_empty memory_setup.egress
    assert_empty sent
    assert_not_requested :any, /.*/
    assert_no_match(/API_KEY/, env_text)
  end

  test "embed sends the vault's text only to the embeddings provider chosen, and never to the LLM" do
    configure(mode: "embed", llm: { provider: "anthropic", key: LLM_KEY }, embeddings: { provider: "cohere", key: EMBEDDINGS_KEY })

    assert_equal [ [ "embeddings", "cohere", %w[ api.cohere.ai api.cohere.com ] ] ], memory_setup.egress.map { [ it.slot, it.provider, it.hosts ] }
    assert_match "texto dos seus documentos", memory_setup.egress.sole.what
    assert_equal [ [ "memory.embeddings", "api.cohere.com" ] ], sent
    assert_requested :post, "https://api.cohere.com/v2/embed", times: 1
    assert_not_requested :post, "https://api.anthropic.com/v1/messages"

    text = env_text
    assert_includes text, "HINDSIGHT_API_EMBEDDINGS_COHERE_API_KEY=#{EMBEDDINGS_KEY}"
    assert_not_includes text, LLM_KEY
  end

  test "full sends the vault's text to the LLM provider chosen, and keeps local embeddings on the machine" do
    configure(mode: "full", llm: { provider: "anthropic", key: LLM_KEY })

    assert_equal [ [ "llm", "anthropic", %w[ api.anthropic.com ] ] ], memory_setup.egress.map { [ it.slot, it.provider, it.hosts ] }
    assert_equal [ [ "memory.llm", "api.anthropic.com" ] ], sent
    assert_not_requested :post, "https://api.openai.com/v1/chat/completions"

    text = env_text
    assert_includes text, "HINDSIGHT_API_LLM_API_KEY=#{LLM_KEY}"
    assert_includes text, "HINDSIGHT_API_EMBEDDINGS_OPENAI_BASE_URL=http://host.docker.internal:1234/v1"
    assert_no_match(/EMBEDDINGS_\w*API_KEY/, text)
  end

  test "full with every slot in the cloud sends each one's part to its own provider only" do
    configure(mode: "full", llm: { provider: "anthropic", key: LLM_KEY }, embeddings: { provider: "cohere", key: EMBEDDINGS_KEY },
      reranker: { provider: "zeroentropy", key: "chave-rerank-demo" })

    assert_equal %w[ llm embeddings reranker ], memory_setup.egress.map(&:slot)
    assert_equal [ [ "memory.llm", "api.anthropic.com" ], [ "memory.embeddings", "api.cohere.com" ], [ "memory.reranker", "api.zeroentropy.dev" ] ], sent
    assert_equal 3, EgressEntry.allowed.remote.count
    assert_equal CALLS.values.flatten.size - 3, EgressEntry.refused.remote.count
  end

  # P5-08: the hosted decider sends two tasks' codes, titles and people to its own provider, in embed and full, once the
  # owner typed "ok"; with memory none it sends nothing, and its key never reaches the memory container.
  test "the hosted decider sends only to its own provider, and nothing with memory none" do
    configure(mode: "embed", consent: "ok", decider: { provider: "hindsight", key: DECIDER_KEY })

    assert_equal [ [ "decider", "hindsight", %w[ inference.hindsight.vectorize.io ] ] ], memory_setup.egress.map { [ it.slot, it.provider, it.hosts ] }
    assert_match "título", memory_setup.egress.sole.what
    assert_equal [ [ "memory.decider", "inference.hindsight.vectorize.io" ] ], sent
    assert_not_requested :post, "https://api.openai.com/v1/chat/completions"
    assert_not_includes env_text, DECIDER_KEY

    configure(mode: "full", llm: { provider: "anthropic", key: LLM_KEY })
    assert_equal %w[ llm decider ], memory_setup.egress.map(&:slot)
    assert_equal 2, sent.count { it.first == "memory.decider" }

    configure(mode: "none")
    assert_empty memory_setup.egress
    assert_equal 2, sent.count { it.first == "memory.decider" }, "nothing more left with memory none"
  end

  test "the decider off sends nothing, in every mode" do
    %w[ embed full ].each do |mode|
      configure(mode:, llm: { provider: "anthropic", key: LLM_KEY })
      assert_not_includes memory_setup.egress.map(&:slot), "decider", mode
    end

    assert_empty sent.select { it.first == "memory.decider" }
  end

  # P5-07: reflect and the mental models ask the memory server's LLM, so they run in full mode only; in none and embed
  # nothing is sent, not even to the local server.
  test "reflect and the mental models send nothing outside full mode" do
    %w[ none embed ].each do |mode|
      configure(mode:)

      assert_raises(Brain::Error::Validation, mode) { Memory::Reflection.new("o forno a lenha foi conferido?") }
      assert_raises(Brain::Error::Validation, mode) { Memory::MentalModels.new.all }
      assert_raises(Brain::Error::Validation, mode) { acting_as(:owner) { Memory::MentalModels.new.sync } }
    end

    assert_equal 0, EgressEntry.count
    assert_not_requested :any, /.*/
  end

  # Each door state × each memory mode (P6-10): what goes by a door leaves by the agent, so an open one, used, opens no connection of Brain's own
  # and widens nothing of what the memory may send.
  test "a door that is open, and used, sends nothing by Brain itself in any memory mode, and changes nothing of what the memory sends" do
    open_the_drive
    door = DoorSetting.find_by!(door: "docs")
    { none: { mode: "none" }, embed_here: { mode: "embed" }, embed_outside: { mode: "embed", embeddings: { provider: "cohere", key: EMBEDDINGS_KEY } },
      full: { mode: "full", llm: { provider: "anthropic", key: LLM_KEY } } }.each_with_index do |(name, given), index|
      configure(**given)
      leaves = [ true, false ].to_h do |open|
        door.reload.then { |it| acting_as(:owner) { open ? it.turn_on : it.turn_off } }
        assert_equal open, door.reload.open?, name
        [ open, memory_setup.egress.map(&:to_h) ]
      end
      assert_equal leaves[false], leaves[true], name

      acting_as(:owner) { door.reload.turn_on }
      calls = EgressEntry.calls.count
      send_it(to_drive("Pão de fermentação natural #{index}"))
      assert_equal [ index + 1, calls ], [ runs_of_the_agent, EgressEntry.calls.count ], "#{name}: the agent took it, and Brain called nobody"
      assert_equal [ "door.docs", nil, "drive_doc" ], EgressEntry.door_runs.last.then { [ it.purpose, it.host, it.kind ] }, name
      assert_raises(ArgumentError, name.to_s) { Outbound.request("door.docs", "https://docs.googleapis.com/v1/documents", payload_class: "owner_text") }
    end
    assert_not_requested :any, /.*/
  end

  private
    def configure(mode:, consent: nil, **slots)
      acting_as(:owner) { MemorySetup.current.configure(mode:, slots:, consent:) }
    end

    def memory_setup
      MemorySetup.current
    end

    # The calls that went out, as [purpose, host], after trying every slot's providers.
    def sent
      CALLS.each do |purpose, urls|
        urls.each do |url|
          Outbound.request(purpose, url, method: :post, body: "fermento natural", payload_class: "owner_text")
        rescue Outbound::Refused
        end
      end

      EgressEntry.allowed.remote.order(:id).pluck(:purpose, :host)
    end

    def env_text
      Memory::EnvFile.new(path: @dir.join("memory.env")).write.read
    end
end
