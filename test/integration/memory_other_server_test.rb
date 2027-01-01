require "test_helper"
require "support/other_memory_server"

# Memória's two places (P5-14, the pick A of `memoria-servidor`): what the page says before the press, the test drawn beside what he typed,
# the way there and back, and that neither an agent, relaying him or not, nor a phone, has a way to any of it.
class MemoryOtherServerPageTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, OtherMemoryServer, McpCalls

  STREAM = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze

  test "shows both places, always, and the form only when asked for" do
    sign_in_as_owner
    get settings_memory_path

    assert_select "[data-memory-where=here] [data-memory-place]", 2
    assert_select "[data-memory-place=here]", text: /em uso/
    assert_select "[data-memory-place=there]", text: /no outro servidor, e quem cuida dele consegue ler/
    assert_select "[data-memory-server-form]", 0

    get settings_memory_path(servidor: "outro")
    assert_select "[data-memory-server-form]" do
      assert_select "button[disabled]", text: "Usar este servidor"
      assert_select "[data-memory-server-consent]", text: /Quem cuida daquele servidor consegue ler tudo isso.*não faz cópia de segurança/m
    end
  end

  test "tests, says what goes there before the press, and uses it" do
    sign_in_as_owner
    try_it

    assert_response :success
    assert_select "#other_server_result[data-memory-server-answer=ready]" do
      assert_select "[role=status]", text: /memoria.forno-demo.example respondeu, aceitou a chave/
      assert_select "[data-memory-server-consent]", text: /O que passa a ir para memoria.forno-demo.example:.*nomes das pessoas.*Cada pergunta.*Cada mensagem.*sobre qualquer assunto.*O nome da pessoa.*enchida de novo lá.*: #{Memory::Corpus.new.documents.size} documentos/m
      assert_select "button[formaction='#{settings_memory_other_server_path}']:not([disabled])"
    end
    assert_not MemorySetup.current.elsewhere?

    post settings_memory_other_server_path, params: typed(proof:), headers: STREAM
    assert_equal "[FILTERED]", request.filtered_parameters["memory_server"], "what a log line would have of it"
    assert_redirected_to settings_memory_path
    assert_match "memoria.forno-demo.example", flash[:notice]

    get settings_memory_path
    assert_no_match KEY, response.body
    assert_select "[data-memory-where=there] [data-memory-other-state=filling]", text: /memoria.forno-demo.example.*definida/m
    assert_select "[data-memory-mode], [data-command=memory-repair], [data-command=memory-update]", 0
    assert_equal %w[ decider ], css_select("[data-slot]").map { it["data-slot"] }
    assert_select "#memory-egress ~ ul", text: /Para memoria.forno-demo.example: o texto dos seus documentos.*sobre qualquer assunto/
  end

  test "keeps every card of the page true while it is there: what waits, what it costs, and the server's" do
    move_there
    sign_in_as_owner

    [ settings_memory_banks_path, settings_memory_cost_path, settings_memory_status_path, settings_memory_server_path ].each do |path|
      get path
      assert_response :success, path
      assert_no_match(/translation.missing/i, response.body, path)
    end
    get settings_memory_banks_path
    assert_select "[data-memory-bank=memory]", text: /#{Memory::Sync.new.missing["memory"]} pendentes/
    get settings_memory_cost_path
    assert_select "[data-cost-state=elsewhere]", text: /O que a memória gasta no outro servidor é de quem cuida dele/
    assert_no_match(/Sem teto/, response.body, "nothing of his is spent beyond the decider, which is off")
    assert_nil Memory::CostMeter.new.total, "nothing known is no zero"

    Memory::Usage.create!(day: Current.today, source: "decider", kind: "decider", operation: "same_task", model: "gpt-6-luna", calls: 2,
      input_tokens: 1_000_000, output_tokens: 0, recorded: "tokens", price_input: 1, price_output: 6)
    assert_equal [ 1, 2 ], Memory::CostMeter.new.then { [ it.total, it.calls ] }, "the decider is still paid by him"
  end

  test "says a refused address, a wrong key and an old test where he pressed, and saves nothing" do
    sign_in_as_owner

    try_it(address: "http://memoria.forno-demo.example")
    assert_response :unprocessable_content
    assert_select "#other_server_result [role=alert]", text: /precisa começar com https/
    try_it(secret: "outra-chave-demo") # secret-scan: allow
    assert_select "#other_server_result [role=alert]", text: /recusou a chave.*Nada foi salvo/m
    assert_no_match "outra-chave-demo", response.body
    post settings_memory_other_server_path, params: typed(proof: "nada"), headers: STREAM
    assert_response :unprocessable_content
    assert_select "#other_server_result [role=alert]", text: /Teste de novo/
    assert_not MemorySetup.current.elsewhere?
  end

  test "warns of an address with no lock on his network, and says what one of this computer's is" do
    sign_in_as_owner
    stub_request(:any, %r{\Ahttp://#{Regexp.escape(LAN)}:8899/}).to_rack(@there)

    try_it(address: "http://#{LAN}:8899")
    assert_select "[data-memory-server-plain]", text: /quem estiver na sua rede consegue ler o que passa, a chave também/
    assert_select "[data-memory-server-consent]", text: /outro computador da sua rede/

    stub_request(:any, %r{\Ahttp://127\.0\.0\.1:8899/}).to_rack(@there)
    try_it(address: "http://127.0.0.1:8899")
    assert_select "[data-memory-server-consent]", text: /a um programa que roda aqui/
    assert_select "[data-memory-server-plain]", 0
  end

  test "asks before going back, and goes" do
    move_there
    sign_in_as_owner
    get settings_memory_path(servidor: "voltar")
    assert_select "dialog#memory-server-back", text: /O que já foi para lá continua lá.*#{MemorySetup.current.server_bank}/m

    delete settings_memory_other_server_path
    assert_redirected_to settings_memory_path
    assert_match "continua lá", flash[:notice]
    assert_not MemorySetup.current.elsewhere?
  end

  # A sync at work holds the lock until the request ends, as another process does.
  test "never refuses to stop: back, off and another address, with a sync at work, and says what was on its way" do
    sign_in_as_owner
    another = FakeHindsight.new
    stub_request(:any, %r{\Ahttps://forno-demo\.example/}).to_rack(another)

    { "back" => -> { delete settings_memory_other_server_path }, "off" => -> { patch settings_memory_mode_path, params: { mode: "none" } },
      "another address" => -> { post settings_memory_other_server_path, params: typed(address: "https://forno-demo.example", proof: @proof) } }.each do |way, press|
      move_there
      try_it(address: "https://forno-demo.example").then { @proof = proof } if way == "another address"
      run = in_person { Memory::SetupJobs.sync_now }
      get settings_memory_path(servidor: "voltar")
      assert_select "dialog#memory-server-back", text: /na hora.*Só um envio que já saiu, de até 25 documentos, ainda pode chegar lá/m

      Memory::Sync.taking_turns { press.() }
      assert_redirected_to settings_memory_path, way
      assert_match "Um envio para memoria.forno-demo.example já tinha saído quando você apertou e pode ter chegado: foi o último.", flash[:notice], way
      assert_nil flash[:alert]
      assert run.reload.canceled?, way
      assert_not MemorySetup.current.server_at?(THERE)

      in_person { Memory::OtherServer.leave }
    end

    move_there
    delete settings_memory_other_server_path
    assert_no_match "já tinha saído", flash[:notice], "nothing was going"
  end

  test "says of canceling what it does: it stops at once, and the rest goes by itself later" do
    move_there
    sign_in_as_owner
    run = in_person { Memory::SetupJobs.sync_now }

    told = I18n.t("runs.gate.cancel_sending", title: "“#{run.title}”")
    assert_match "O que falta vai na próxima sincronização, que o Brain faz sozinho: para não mandar mais nada, desligue a memória", told
    assert_includes gate_words(run), told
    assert_includes gate_words(runs(:queued_demo)), I18n.t("runs.gate.cancel", title: "“#{runs(:queued_demo).title}”")
  end

  test "tells a server that is away on top, with nothing to repair it by, and looks again when asked" do
    move_there
    sign_in_as_owner
    down = stub_request(:any, %r{\A#{THERE}/}).to_timeout
    post settings_memory_other_server_test_path, params: { again: 1 }
    assert_match "não responde", flash[:alert]

    get settings_memory_path
    assert_select "[data-memory-other-down][role=alert]", text: /não responde.*documentos esperam aqui.*não tem como consertar/m
    get settings_health_path
    assert_select "body", text: /memoria.forno-demo.example não responde/

    remove_request_stub(down)
    post settings_memory_other_server_test_path, params: { again: 1 }
    assert_match "respondeu", flash[:notice]
  end

  test "turning memory off leaves that server too, by a relay as well, and refuses its mode meanwhile" do
    move_there
    sign_in_as_owner
    patch settings_memory_mode_path, params: { mode: "full", provider: "openai", secret: "chave-solta-demo-0111" } # secret-scan: allow
    assert_match "fica como você deixou", flash[:alert]
    assert MemorySetup.current.elsewhere?

    patch settings_memory_mode_path, params: { mode: "none" }
    assert_match "O que já foi para memoria.forno-demo.example continua lá", flash[:notice]
    assert_equal [ false, "none", nil ], [ MemorySetup.current.elsewhere?, MemorySetup.current.mode, MemorySetup.server_key ]
  end

  test "has no way in for an agent, whoever it speaks for" do
    agent = mcp_token(:relay)
    [ [ :post, settings_memory_other_server_test_path, typed ], [ :post, settings_memory_other_server_path, typed(proof: "x") ], [ :delete, settings_memory_other_server_path, {} ] ].each do |verb, path, params|
      public_send(verb, "#{path}.json", params: params.merge(quote: "pode usar").to_json, headers: { "Authorization" => "Bearer #{agent}", "Content-Type" => "application/json" })
      assert_includes 400..499, response.status, path
    end
    assert_empty @there.heard
    assert_not MemorySetup.current.elsewhere?
    assert_empty Brain::Commands::Catalog.entries.map(&:name).grep(/other_server/)
  end

  private
    def sign_in_as_owner = get(dev_session_path)

    # What the dialog says before he cancels the job.
    def gate_words(run)
      post run_cancellation_path(run)
      css_select("#gate-dialog").text.squish
    end

    def typed(address: THERE, secret: KEY, proof: nil) = { memory_server: { address:, secret:, proof: }.compact }
    def try_it(**given) = post(settings_memory_other_server_test_path, params: typed(**given), headers: STREAM)
    def proof = css_select("input[name='memory_server[proof]']").first["value"]
end
