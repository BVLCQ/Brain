require "test_helper"
require_relative "../support/brain2_folder"

# A memory key pasted alone (#393): the server that holds the one before it is recreated with the new one, by the job a change of
# provider starts, or the page says why not. On a fake machine (FakeRuntimeMachine).
class MemoryKeyApplyTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, SetupMemory, SweepMemoryRuns, DiskFixtures

  setup :let_agents_bring_all

  OLD, NEW = "chave-vazada-demo-0393", "chave-nova-demo-0393" # secret-scan: allow
  STOPPED = %({"Service":"hindsight","State":"exited","Health":""})
  APPLYING = "O servidor está sendo aplicado no trabalho ao lado."
  WAITING = "Ela ainda não está em uso: a extensão Hindsight está desligada, e o servidor de memória continua com a chave de antes. Ligue a extensão, e o Brain leva a nova para ele."
  CHOICE_WAITS = "A extensão de memória está desligada: a escolha ficou guardada e passa a valer quando você ligar a extensão."
  INSTALL_WAITS = "A extensão de memória está desligada: a escolha ficou guardada, e passa a valer depois que você ligar a extensão e instalar a memória."
  CAUGHT_UP = "o que mudou da memória enquanto ela estava desligada vai agora para o servidor, num trabalho em Memória"

  setup do
    @env = []
    @memory_machine.on_run = ->(call) { @env << @memory_machine.data_dir.join(Memory::EnvFile::FILE_NAME).read if call.line.match?(/ compose .* up /) }
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  # Each part whose key the server holds, in a mode that runs it.
  { "llm" => [ "full", "anthropic" ], "embeddings" => [ "embed", "openai" ], "reranker" => [ "embed", "cohere" ] }.each do |slot, (mode, provider)|
    { "up" => HEALTHY, "stopped" => STOPPED, "gone" => "" }.each do |found, listed|
      test "puts a new key of #{slot} on the server, found #{found}, and takes the old one off it" do
        with_key(slot, mode:, provider:)
        server_started
        @memory_machine.answer(/ compose .* ps /, listed)

        paste slot, NEW

        assert_equal "Chave #{I18n.t(slot, scope: "memory_setup.slots_of")} definida. #{APPLYING}", flash[:notice]
        assert_equal [ "memory_apply", {} ], Run.last&.then { [ it.kind, it.arguments ] }
        perform_enqueued_jobs
        assert_predicate Run.last, :succeeded?
        assert_equal [ true, false ], [ @env.sole.include?(NEW), @env.sole.include?(OLD) ]
      end
    end
  end

  test "keeps the new key when the job cannot reach the server, and the same job puts it there later" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started
    @memory_machine.answer(/ compose .* up /, false)
    paste "embeddings", NEW
    perform_enqueued_jobs
    assert_predicate Run.last, :failed?
    assert_equal NEW, kept("embeddings")

    @memory_machine.answer(/ compose .* up /, true)
    post run_retry_path(Run.last)
    perform_enqueued_jobs
    assert_predicate Run.last, :succeeded?
    assert_includes @env.last, NEW
  end

  # P9-02: the key of his Brain 2, whose provider he chose here and which the server was made without.
  test "puts a key brought from Brain 2 on the server that was waiting for it, and stores none while a job is at work" do
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    choose_provider = { "embeddings" => { "provider" => "openai" } }
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: choose_provider) }
    server_started
    Dir.mktmpdir do |folders|
      folder = Brain2Folder.write_bakery(File.join(folders, "padaria")).tap { Brain2Folder.add_keys(it) }
      folder.join("config/.env").write("HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY=#{NEW}\n")
      page = { "Referer" => "http://127.0.0.1:3000/configuracoes/instancia/importar", "Accept" => "text/vnd.turbo-stream.html, text/html" }
      bring = -> do
        post "/configuracoes/instancia/importar/chaves", params: { brain2_folder: folder.to_s }, headers: page
        ticket = Nokogiri::HTML(response.body).at_css("input[name='gate[ticket]']")["value"]
        post "/configuracoes/instancia/importar/chaves", params: { brain2_folder: folder.to_s, gate: { ticket: } }, headers: page
      end

      job = memory_run(:queued)
      bring.call
      assert_response :unprocessable_entity
      assert_not Credential.exists?(key: "memory.embeddings")
      job.update_columns(status: "cancelado", finished_at: Time.current)

      just_before(Memory::SetupJobs, :apply) { job.update_columns(status: "na-fila", finished_at: nil) }
      bring.call
      assert_equal "Chave dos vetores guardada, criptografada. #{I18n.t("configurations.memory_setup_jobs.busy")}", flash[:notice]
      job.update_columns(status: "cancelado", finished_at: Time.current)
      Credential.delete_all

      bring.call
      assert_equal "Chave dos vetores guardada, criptografada. #{APPLYING}", flash[:notice]
      assert_equal [ "memory_apply", {} ], Run.last.then { [ it.kind, it.arguments ] }
      perform_enqueued_jobs
      assert_includes @env.last, NEW
    end
  end

  # What is at work may have read the old key already, so nothing is saved that would not get there.
  test "saves nothing while a memory job is at work, the first install included, and says so" do
    with_key "embeddings", mode: "embed", provider: "openai"
    job = memory_run(:queued)
    paste "embeddings", NEW
    assert_match(/já está rodando/, flash[:alert])
    assert_equal OLD, kept("embeddings")

    acting_as(:owner) { job.cancel }
    server_started
    acting_as(:owner) { Memory::SetupJobs.update } if an_update_to_make
    paste "embeddings", NEW
    assert_match(/já está rodando/, flash[:alert])
    assert_equal [ OLD, 0 ], [ kept("embeddings"), Run.where(kind: "memory_apply").count ]
  end

  # Before the first install, with memory off, for a part that does not run, and for the decider, whose key Brain sends itself.
  test "starts nothing, and says only that the key is set, where no server holds it" do
    with_key "embeddings", mode: "embed", provider: "openai"
    assert_only_set "embeddings"

    server_started
    with_key "llm", mode: "full", provider: "anthropic"
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed") }
    memory_run(:queued, kind: :memory_sync)
    assert_only_set "llm"
    acting_as(:owner) { MemorySetup.current.configure(slots: { "decider" => { "provider" => "openai", "key" => OLD } }, consent: "ok") }
    assert_only_set "decider"
    acting_as(:owner) { MemorySetup.current.configure(mode: "none") }
    assert_only_set "embeddings"
  end

  # The server goes on by itself with the extension off, on the key it was made with.
  test "says a key pasted with the extension off is not in use yet, and puts it on the server as the extension comes back" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started
    switch "ligar", of: "processes"
    switch "desligar", of: "processes"
    switch "desligar"

    assert_no_difference(-> { Run.count }) { paste "embeddings", NEW }
    assert_equal "Chave dos vetores definida. #{WAITING}", flash[:notice]

    assert_no_difference(-> { Run.count }, "another extension is not its server's") { switch "ligar", of: "processes" }
    switch "ligar"
    assert_equal "Hindsight ligada · #{CAUGHT_UP}", flash[:notice]
    assert_equal [ "memory_apply", "system" ], Run.last.then { [ it.kind, it.presence ] }
    perform_enqueued_jobs
    assert_predicate Run.last, :succeeded?
    assert_equal [ true, false ], [ @env.sole.include?(NEW), @env.sole.include?(OLD) ]

    switch "desligar"
    assert_no_difference(-> { Run.count }) { switch "ligar" }
    assert_equal "Hindsight ligada", flash[:notice], "nothing changed while it was off"
  end

  # The job creates the server again through its extension, so with that off it could only fail.
  { "a mode" => [ "modo", { mode: "full", provider: "anthropic", secret: NEW } ],
    "a provider" => [ "provedor", { slot: "embeddings", provider: "cohere", secret: NEW } ] }.each do |what, (path, params)|
    test "keeps #{what} chosen with the extension off, starts no job, and applies it as the extension comes back" do
      with_key "embeddings", mode: "embed", provider: "openai"
      server_started
      switch "desligar"

      assert_no_difference(-> { Run.count }) { patch "/configuracoes/memoria/#{path}", params: }
      assert_match(/#{CHOICE_WAITS}\z/, flash[:notice])
      assert_no_match APPLYING, flash[:notice]

      older = memory_run(:succeeded, kind: :memory_repair)
      patch("/configuracoes/memoria/#{path}.json", params:)
      assert_response :success
      assert_equal older, Memory::SetupJobs.visible.last
      assert_nil response.parsed_body.dig("data", "job"), "no job of this choice"

      switch "ligar"
      assert_equal "Hindsight ligada · #{CAUGHT_UP}", flash[:notice]
      perform_enqueued_jobs
      assert_equal [ "memory_apply", true ], Run.last.then { [ it.kind, it.succeeded? ] }
      assert_includes @env.sole, NEW
    end
  end

  test "names the install still to do, of a choice made with the extension off and no server ever started here" do
    with_key "embeddings", mode: "embed", provider: "openai"
    switch "desligar"

    patch "/configuracoes/memoria/provedor", params: { slot: "embeddings", provider: "cohere", secret: NEW }
    assert_match(/#{INSTALL_WAITS}\z/, flash[:notice])
    patch "/configuracoes/memoria/modo", params: { mode: "full", provider: "anthropic", secret: NEW }
    assert_match(/#{INSTALL_WAITS}\z/, flash[:notice])
  end

  test "says it in the setup's step too, when the extension comes back from there" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started
    switch "desligar"
    paste "embeddings", NEW

    post "/configuracao/extensoes", params: { choices: { extensions: [ "", "hindsight" ] } }

    assert_equal "Ligada: Hindsight · #{CAUGHT_UP}", flash[:notice]
    assert_equal "memory_apply", Run.last.kind
  end

  test "says nothing of a wait for a key that no server would hold with the extension on" do
    with_key "embeddings", mode: "embed", provider: "openai"
    switch "desligar"
    assert_only_set "embeddings"
    assert_no_difference(-> { Run.count }) { switch "ligar" }

    server_started
    with_key "llm", mode: "full", provider: "anthropic"
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed") }
    switch "desligar"
    assert_only_set "llm"
    acting_as(:owner) { MemorySetup.current.configure(mode: "none") }
    assert_only_set "embeddings"
    assert_no_difference(-> { Run.count }) { switch "ligar" }
  end

  # The key was his act; the switch is any present voice's, the undo of turning it off among them.
  test "puts the key there whoever turns the extension back on" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started

    { agent: ->(it) { it.turn_on(prov: "sem-fonte") }, owner: ->(it) { it.events.where(action: "extension_disabled").last.undo } }.each do |voice, back_on|
      acting_as(voice) { extensions(:hindsight).reload.turn_off(prov: "sem-fonte") }
      paste "embeddings", NEW
      assert_difference(-> { Run.where(kind: "memory_apply").count }) { acting_as(voice) { back_on.call(extensions(:hindsight).reload) } }
      perform_enqueued_jobs
      assert_predicate Run.last, :succeeded?
    end
  end

  test "leaves the extension off while a memory job is at work, says so, and puts the key there once it can" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started
    switch "desligar"
    paste "embeddings", NEW
    job = memory_run(:queued, kind: :memory_verify)

    switch "ligar"
    assert_match(/já está rodando/, flash[:alert])
    assert_not extensions(:hindsight).reload.enabled

    acting_as(:owner) { job.cancel }
    assert_difference(-> { Run.where(kind: "memory_apply").count }) { switch "ligar" }
  end

  test "takes the switch and the job it started back with one undo" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started
    switch "desligar"
    paste "embeddings", NEW
    switch "ligar"

    follow_redirect!
    form = css_select("#toasts form").find { it.text.include?("Desfazer") }
    post form["action"], params: css_select(form, "input[name]").to_h { [ it["name"], it["value"] ] }

    assert_not extensions(:hindsight).reload.enabled
    assert_predicate Run.last, :canceled?
  end

  test "answers the job to an agent that relays the owner, whose key is in nothing the job keeps" do
    with_key "embeddings", mode: "embed", provider: "openai"
    server_started
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    reset!
    host! "127.0.0.1:3000"
    patch settings_memory_key_path("embeddings", format: :json), params: { secret: NEW, quote: "a chave é #{NEW}" }, headers: { "Authorization" => "Bearer #{token}" }, as: :json

    assert_response :success
    assert_equal({ "slot" => "embeddings", "key" => "definida", "job" => Run.last.id }, response.parsed_body["data"])
    assert_not_includes Run.last.attributes.to_s, NEW
  end

  private
    def with_key(slot, mode:, provider:)
      acting_as(:owner) { MemorySetup.current.configure(mode:, slots: { slot => { "provider" => provider, "key" => OLD } }) }
    end

    def paste(slot, secret) = patch(settings_memory_key_path(slot), params: { credential: { secret: } })

    def switch(way, of: "hindsight") = post("/configuracoes/extensoes/#{of}/#{way}")

    def kept(slot) = Credential.find_by!(key: MemorySetup.credential_key(slot)).value

    def assert_only_set(slot)
      assert_no_difference(-> { Run.count }) { paste slot, NEW }
      assert_equal "Chave #{I18n.t(slot, scope: "memory_setup.slots_of")} definida.", flash[:notice]
      assert_equal NEW, kept(slot)
    end
end
