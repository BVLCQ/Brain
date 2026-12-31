require "test_helper"

# The one place that says what leaves this computer because of memory, and to where (#407): each part alone and together, an
# address of his own on this computer, on his network and outside, another mode than the one in use, no key yet, and the
# extension off. What leaves is the setup's (MemorySetup#egress); here it is put in words.
class MemorySetup::LeavingTest < ActiveSupport::TestCase
  OUTSIDE = {
    "embeddings" => [ "openai", "api.openai.com", "o texto dos seus documentos e das perguntas, para gerar os vetores da busca" ],
    "reranker" => [ "zeroentropy", "api.zeroentropy.dev", "cada pergunta e os trechos candidatos, para reordenar as respostas" ],
    "decider" => [ "typesafe", "api.typesafe.ai", "o código, o título e as pessoas de duas tarefas, para julgar se uma é duplicada da outra" ],
    "llm" => [ "anthropic", "api.anthropic.com", "o texto dos seus documentos, para extrair fatos, consolidar e refletir" ]
  }.freeze

  setup { extensions(:hindsight).update!(enabled: true) }

  test "says nothing leaves only while every part that runs is on this machine" do
    %w[ none embed ].each { assert_equal "Nada sai desta máquina.", chosen(it).leaving.to_s, it }
    assert_equal "nada sai: a recuperação usa busca, documento e original", chosen("none").leaving.description
    assert_equal "nada sai: os vetores ficam nesta máquina (LM Studio, bge-m3)", chosen("embed").leaving.description
  end

  OUTSIDE.each do |slot, (provider, host, what)|
    test "names the provider and what goes when only the #{slot} is outside" do
      setup = chosen("full", slot => provider, "llm" => (slot == "llm" ? provider : "custom"))

      assert_equal "Sai texto desta máquina para #{provider}.", setup.leaving.to_s
      assert_match "sai texto desta máquina: para #{host}, #{what}", setup.leaving.description
      assert_no_match(/nada sai/i, setup.leaving.description)
    end
  end

  test "names every part that is outside, together, and one provider of two parts once" do
    setup = chosen("full", "llm" => "openai", "embeddings" => "openai", "reranker" => "cohere", "decider" => "typesafe")

    assert_equal "Sai texto desta máquina para openai, cohere e typesafe.", setup.leaving.to_s
    assert_equal 4, setup.leaving.description.scan("; para ").size + 1
    assert_match "para api.cohere.ai e api.cohere.com, cada pergunta", setup.leaving.description
  end

  test "says of another mode what would leave with the providers he has" do
    setup = chosen("none", "embeddings" => "openai", "llm" => "anthropic")

    assert_equal "Nada sai desta máquina.", setup.leaving.to_s
    assert_match(/\Asem modelo de IA, mas sai texto desta máquina: para api\.openai\.com/, setup.leaving(mode: "embed").description)
    assert_no_match "anthropic", setup.leaving(mode: "embed").description
    assert_match "api.anthropic.com", setup.leaving(mode: "full").description
    assert_equal "nada sai: a recuperação usa busca, documento e original", chosen("full", "llm" => "openai").leaving(mode: "none").description
  end

  test "says full mode's text goes to the LLM he will choose while he has none, and what else would leave" do
    assert_equal "o texto dos seus registros vai ao modelo de IA escolhido, com a sua chave; o custo do mês aparece em Configurações › Memória, sem teto",
      chosen("embed").leaving(mode: "full").description
    assert_match "com a sua chave; e sai também: para api.openai.com, o texto", chosen("embed", "embeddings" => "openai").leaving(mode: "full").description
  end

  test "tells an address of his own on this machine from one on his network and one outside" do
    here = %w[ http://localhost:1234/v1 http://host.docker.internal:1234/v1 http://[::1]:1234/v1 ]
    here.each do |url|
      setup = chosen("embed", { "embeddings" => "custom" }, "embeddings" => url)
      assert_equal "Nada sai desta máquina.", setup.leaving.to_s, url
      assert_equal "nada sai: os vetores ficam nesta máquina, no endereço que você deu", setup.leaving.description, url
    end

    near = chosen("embed", { "embeddings" => "custom" }, "embeddings" => "http://nas-demo.local:1234/v1")
    assert_equal "Sai texto desta máquina para nas-demo.local (outro computador da sua rede).", near.leaving.to_s
    assert_match "para nas-demo.local (outro computador da sua rede), o texto", near.leaving.description

    far = chosen("embed", { "embeddings" => "custom" }, "embeddings" => "https://api.forno-demo.com/v1")
    assert_equal "Sai texto desta máquina para api.forno-demo.com.", far.leaving.to_s
  end

  test "says full mode on an LLM of this machine sends nothing" do
    setup = chosen("full", "llm" => "custom")

    assert_equal "Nada sai desta máquina.", setup.leaving.to_s
    assert_match(/\Anada sai: o modelo de IA do endereço que você deu roda nesta máquina/, setup.leaving.description)
  end

  test "says what would leave, and that nothing does now, while the extension is off" do
    extensions(:hindsight).update!(enabled: false)

    assert_equal "Nada sai agora: a extensão de memória está desligada. Com ela ligada, sai texto desta máquina para openai.",
      chosen("embed", "embeddings" => "openai").leaving.to_s
    assert_equal "Nada sai desta máquina.", chosen("embed").leaving.to_s
  end

  test "says the same with no key yet, claiming none" do
    setup = MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai" })

    assert_not Credential.exists?(key: MemorySetup.credential_key("embeddings"))
    assert_equal "Sai texto desta máquina para openai.", setup.leaving.to_s
    assert_no_match "chave", setup.leaving.description
  end

  private
    # An LLM of his own is one on this computer, unless an address says otherwise.
    def chosen(mode, providers = {}, addresses = {})
      addresses = { "llm" => "http://localhost:1234/v1" }.merge(addresses) if providers["llm"] == "custom"
      MemorySetup.new(mode:, providers:, base_urls: addresses)
    end
end
