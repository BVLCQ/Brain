require "test_helper"

# Every page that says whether something leaves this computer because of memory says it as it is (#407): Memória's cards, the
# form before his yes, the notice after it, Privacidade, the cost, and the setup's step. The words are
# MemorySetup::Leaving's (leaving_test has each part and each address); here, that each page asks it.
class MemoryLeavingTest < ActionDispatch::IntegrationTest
  include SetupMemory

  OUT = "Sai texto desta máquina para openai."
  PART = "o texto dos seus documentos e das perguntas, para gerar os vetores da busca"

  setup do
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  test "says on Memória what leaves in the local mode with vectors made outside, on every card" do
    vectors_outside
    get settings_memory_path

    assert_select "[data-memory-mode=embed] p", text: "sem modelo de IA, mas sai texto desta máquina: para api.openai.com, #{PART}"
    assert_select "[data-memory-mode=none] p", text: /\Anada sai/
    assert_select "[data-memory-mode=full] p", text: /e sai também: para api\.openai\.com, #{PART}/
    assert_select "section[aria-labelledby=memory-egress] li", text: "vetores: #{PART}, para api.openai.com"
    assert_select "tr[data-slot=embeddings] .badge", text: "nuvem"
    assert_no_match(/Nada sai|\(local\)|Nada da memória/, response.body)
  end

  test "says before his yes, in every mode, what a part sends to a provider outside" do
    %w[ none embed full ].each do |mode|
      MemorySetup.delete_all
      MemorySetup.create!(mode:, providers: { "llm" => "anthropic" })
      get settings_memory_path

      MemorySetup::SLOTS.each do |slot|
        assert_select "form[data-memory-provider-form=#{slot}] p",
          text: /Com um provedor fora desta máquina, sai para ele #{Regexp.escape(I18n.t(slot, scope: "memory_setup.sends"))}\./
        runs = MemorySetup::SLOT_MODES[slot].include?(mode)
        assert_select "form[data-memory-provider-form=#{slot}] p", text: /Esta parte não roda no modo/, count: runs ? 0 : 1
      end
    end
    assert_select "form[data-memory-provider-form=decider] p", text: /Escolher é o seu de acordo/, count: 0
    assert_select "form[data-memory-provider-form=embeddings] p", text: /Escolher é o seu de acordo/, count: 1
  end

  test "says before the yes of the full mode what the LLM gets, and what the other parts send with it" do
    vectors_outside
    get settings_memory_path

    assert_select "[data-memory-full-form] p", text: /sai para ele o texto dos seus documentos, para extrair fatos, consolidar e refletir, com a sua chave\./
    assert_select "[data-memory-full-form] p", text: "Neste modo sai também: para api.openai.com, #{PART}."
  end

  test "says in the notice of each change what leaves from then on" do
    server_started
    patch settings_memory_provider_path, params: { slot: "embeddings", provider: "openai", secret: "chave-demo-0407" } # secret-scan: allow
    assert_equal "vetores: provedor openai. #{OUT} O servidor está sendo aplicado no trabalho ao lado.", flash[:notice]

    Run.update_all(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    patch settings_memory_mode_path, params: { mode: "embed" }
    assert_equal "Memória no modo embed. #{OUT} O servidor está sendo aplicado no trabalho ao lado.", flash[:notice]

    Run.update_all(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "chave-demo-0408" } # secret-scan: allow
    assert_match "Modo completo ligado com anthropic. Sai texto desta máquina para anthropic e openai.", flash[:notice]

    Run.update_all(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    patch settings_memory_mode_path, params: { mode: "full", provider: "custom", base_url: "http://localhost:1234/v1", model: "modelo-demo", secret: "chave-demo-0409" } # secret-scan: allow
    assert_match "Modo completo ligado com endereço próprio. #{OUT}", flash[:notice]
  end

  test "calls an address on his network neither this machine nor the cloud" do
    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "custom" }, base_urls: { "embeddings" => "http://nas-demo.local:1234/v1" },
      slot_models: { "embeddings" => "modelo-demo" })
    get settings_memory_path

    assert_select "tr[data-slot=embeddings] .badge", text: "sua rede"
    assert_select "tr[data-slot=embeddings] td", text: /\AOnde roda: em outro computador da sua rede\z/
    assert_select "section[aria-labelledby=memory-egress] li", text: /para nas-demo\.local \(outro computador da sua rede\)\z/
  end

  test "names the program that runs the local decider, never LM Studio" do
    MemorySetup.create!(mode: "embed", providers: { "decider" => "local" })
    get settings_memory_path

    assert_select "tr[data-slot=decider] td", text: /\AProvedor: nesta máquina \(MLX\)\z/
    assert_select "tr[data-slot=embeddings] td", text: /\AProvedor: nesta máquina \(LM Studio\)\z/
  end

  test "says on Privacidade and on Memória that nothing leaves while the extension is off, and what would" do
    vectors_outside
    extensions(:hindsight).update!(enabled: false)

    [ settings_privacy_path, settings_memory_path ].each do |path|
      get path
      assert_select "section p", text: "Nada sai agora: a extensão de memória está desligada. Com ela ligada, sai texto desta máquina para openai."
      assert_select "section li", text: "vetores: #{PART}, para api.openai.com"
    end
    get settings_memory_cost_path
    assert_select "p", text: /\A\s*Nada sai agora: a extensão de memória está desligada\./
  end

  test "says on Privacidade what leaves, and that nothing does with every part here" do
    get settings_privacy_path
    assert_select "section[aria-labelledby=privacy-memory] p", text: "Nada da memória sai desta máquina."

    vectors_outside
    get settings_privacy_path
    assert_select "section[aria-labelledby=privacy-memory] li", text: "vetores: #{PART}, para api.openai.com"
    assert_select "section[aria-labelledby=privacy-memory] p", text: /Nada/, count: 0
  end

  # P-18: the register has Brain's own calls alone, so a page with none of them still says who sends the text.
  test "says on Privacidade that the memory server's own sends are not in the register, and claims nothing for it" do
    get settings_privacy_path
    assert_select "[data-privacy-by-server]", count: 0

    vectors_outside
    get settings_privacy_path
    assert_select "[data-privacy-summary]", text: "O Brain não mandou nada para fora desta máquina nos últimos 30 dias."
    assert_select "[data-privacy-by-server]", text: /\AQuem manda esse texto para openai é o próprio servidor de memória/
    assert_no_match "Nada saiu desta máquina", response.body

    MemorySetup.delete_all
    MemorySetup.create!(mode: "embed", providers: { "decider" => "typesafe" })
    get settings_privacy_path
    assert_select "section[aria-labelledby=privacy-memory] li", text: /para api\.typesafe\.ai\z/
    assert_select "[data-privacy-by-server]", count: 0
  end

  test "says in the setup's step who gets the text, with no word of a key he has not given" do
    vectors_outside
    get SetupMemory::PATH

    assert_select "[data-memory-tile=egress]", text: /texto\s+para openai; o que o provedor cobrar é pelo uso, sem teto/
    assert_select "[data-memory-mode=embed] p", text: /\Asem modelo de IA, mas sai texto desta máquina/
  end

  # Proven in review: with Docker off he goes back to this machine, and the server created with openai's vectors goes on.
  test "says on every page that the server still sends to openai, and what to press, until it is created again" do
    server_of_openai
    @memory_machine.answer(/ context inspect /, false)
    patch settings_memory_provider_path, params: { slot: "embeddings", provider: "local" }
    assert_equal "vetores: provedor local. #{until_recreated} O servidor está sendo aplicado no trabalho ao lado.", flash[:notice]
    Run.last.execute_now
    assert Run.last.failed?

    get settings_memory_path
    assert_select "[data-memory-mode=embed] p", text: until_recreated
    assert_select "[data-memory-mode=none] p", text: /continua configurado para mandar texto para openai/
    assert_select "section[aria-labelledby=memory-egress] [data-memory-server-setup]", text: until_recreated
    [ settings_memory_server_path, settings_memory_cost_path ].each { get it; assert_select "p", text: /#{Regexp.escape(until_recreated)}/ }
    get SetupMemory::PATH
    assert_select "[data-memory-tile=egress]", text: /texto\s+#{Regexp.escape(until_recreated)}/
    get settings_privacy_path
    assert_select "[data-memory-server-setup]", text: until_recreated
    assert_select "[data-privacy-by-server]", text: /\AO que o próprio servidor de memória manda para fora/
    assert_no_match(/nada (da memória )?sai/i, response.body)

    @memory_machine.answer(/ context inspect /, "unix:///var/run/docker.sock")
    post settings_memory_repairs_path
    Run.last.execute_now
    assert_match "o servidor foi recriado com a configuração atual", Run.last.steps.first.message
    get settings_memory_path
    assert_select "[data-memory-server-setup]", count: 0
    assert_select "[data-memory-mode=embed] p", text: /\Anada sai/
  end

  test "says in the notice of the mode none, and of the extension turned off, what the server still running can send" do
    server_of_openai
    patch settings_memory_mode_path, params: { mode: "none" }
    assert_match(/os originais\. O servidor de memória deste computador continua configurado para mandar texto para openai\./, flash[:notice])
    assert_match(/\AA memória está desligada, .* O servidor de memória deste computador continua configurado/, Health::Checks.memory.cause)

    MemorySetup.current.update!(mode: "embed")
    post settings_extension_deactivation_path("hindsight")
    assert_match(/desligada\. .*continua configurado para mandar texto para openai\./, flash[:notice])
  end

  test "keeps saying on Privacidade that the server's own sends are not in the register, once one was started here" do
    server_started
    get settings_privacy_path

    assert_select "section[aria-labelledby=privacy-memory] p", text: "Nada da memória sai desta máquina."
    assert_select "[data-privacy-by-server]", text: /\AO que o próprio servidor de memória manda para fora desta máquina não passa pelo Brain/
  end

  test "says in the answer to a question that such a server was not asked" do
    server_of_openai
    MemorySetup.current.update!(providers: {})
    post conversations_path, params: { question: "quando o forno a lenha foi conferido pela equipe?" }
    follow_redirect!

    assert_match "Não consultada: o servidor de memória ainda está configurado com um provedor que você não escolhe mais.", response.body
  end

  # A sentence of its own is how the page came to say what is not so: only the words of MemorySetup::Leaving, and those shown
  # when it found nothing, may say that nothing leaves.
  test "leaves no other sentence of the catalog saying that nothing of memory leaves" do
    asked = %w[ memory_setup.leaving configurations.memory.show.egress_none settings.memory.cost.nothing_leaves ]
    said = sentences(I18n.t(".")).select do |key, text|
      text.match?(/memória local|embed \(local\)/i) || (key.match?(/memor/) && text.match?(/nada (da memória )?sai\b/i))
    end.keys

    assert_empty said.reject { |key| asked.any? { key.start_with?(it) } }
  end

  private
    def vectors_outside
      MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai" })
    end

    def server_of_openai
      vectors_outside
      server_started
    end

    def until_recreated
      I18n.t("memory_setup.leaving.server.until", names: "openai")
    end

    def sentences(node, key = nil)
      case node
      when Hash then node.reduce({}) { |all, (name, child)| all.merge(sentences(child, [ key, name ].compact.join("."))) }
      when String then { key => node }
      else {}
      end
    end
end
