require "test_helper"

# Memória in the setup (spec/08 §4, B-04, P-09, P8-04e): Configurações › Memória's own cards that come back here, the install he may
# leave, what the page says at each end of it, and the key in none of the places Brain writes. No test touches this computer.
class Setup::MemoryTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, SetupMemory

  KEY = "chave-do-dono-demo-0042".freeze # secret-scan: allow

  setup do
    host! "127.0.0.1:3000"
    get dev_session_path
    @onward = Setup.new.then { it.after(it.find("memoria")).path }
  end

  test "asks for a mode first, saying none is his yet, and refuses to go on without one" do
    get PATH
    assert_select "[data-memory-unchosen]"
    assert_select "[data-memory-mode] .badge", count: 0
    assert_select "[data-memory-mode] input[name=return_to][value='#{PATH}']", count: 3
    assert_select "[data-memory-tiles], [data-memory-install], #memory-slots", count: 0
    assert_no_broken_text

    post PATH
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: "Escolha um modo, ou pule este passo"
  end

  test "keeps the mode with no job while there is no server, and comes back here" do
    assert_no_difference(-> { Run.count }) { patch settings_memory_mode_path, params: { mode: "embed", return_to: PATH } }
    assert_redirected_to PATH
    assert_equal "Memória no modo embed: nada sai desta máquina. Escolher não instala nada: instalar é à parte, neste passo.", flash[:notice]

    get PATH
    assert_select "[data-memory-mode=embed] .badge", text: "atual"
    assert_select "[data-memory-standing=waiting]", text: /não instalada/
    assert_select "[data-memory-install=waiting] button[aria-keyshortcuts=i]", text: "Instalar a memória"
    assert_select "[data-command=memory-slot-test], #memory_status_tiles", count: 0
    assert_select "[data-memory-provider-form] input[name=return_to][value='#{PATH}']", count: 4
    assert_no_broken_text
    ids = css_select("[id]").map { it["id"] }
    assert_equal ids.uniq, ids

    patch settings_memory_mode_path, params: { mode: "embed" }
    assert_redirected_to settings_memory_path
    assert_equal "memory_apply", Run.last.kind, "Configurações applies it as before"
  end

  test "goes on with no memory, closing the task the skip left" do
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    assert_equal "Configurar a memória", task.title
    patch settings_memory_mode_path, params: { mode: "none", return_to: PATH }
    get PATH
    assert_select "[data-memory-install=off]", text: /Nada a instalar/
    assert_select "#memory-slots, [data-command=setup-memory-install]", count: 0

    post PATH
    assert_redirected_to @onward
    assert_equal "fechada", task.reload.status
  end

  test "installs as a live job he may leave, and says it is ready only once it answers" do
    choose "embed"
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    post "#{PATH}/instalacao"
    assert_redirected_to PATH
    get PATH
    assert_select "[data-memory-install=under_way] [data-run-state=na-fila]"
    assert_select "[data-command=setup-memory-install]", count: 0

    post PATH
    assert_redirected_to @onward
    assert_match(/segue enquanto você avança.*#{task.code} continua aberta/, flash[:notice])
    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: KEY, return_to: PATH }
    assert_match(/já está rodando/, flash[:alert])
    assert_equal [ "embed", false ], [ MemorySetup.current.mode, Credential.exists?(key: "memory.llm") ], "a refusal saves nothing"

    perform_enqueued_jobs
    assert_predicate Run.last, :succeeded?
    get PATH
    assert_select "[data-memory-install=working] [role=status]", text: /A memória está pronta/
    assert_select "[data-run-state], [data-activity-target]", count: 0
    @hindsight_up = false
    get PATH
    assert_select "[data-memory-install=down] button[aria-keyshortcuts=p]", text: "Reparar"
    post PATH
    assert_match(/não respondeu agora/, flash[:notice])
    assert_equal "aberta", task.reload.status

    @hindsight_up = true
    post PATH
    assert_redirected_to @onward
    assert_equal "fechada", task.reload.status
    patch settings_memory_mode_path, params: { mode: "none", return_to: PATH }
    patch settings_memory_mode_path, params: { mode: "embed", return_to: PATH }
    assert_equal "memory_apply", Run.last.kind, "a server that is here gets the change"
  end

  test "says what failed, what to do and what was kept, with a diagnosis, and goes on from that step" do
    choose "embed"
    @memory_machine.answer(/ compose .* pull /, FakeRuntimeMachine::Result.new(ok: false, out: "no space left on device #{Dir.home}", code: 1, timed_out: false))
    post "#{PATH}/instalacao"
    perform_enqueued_jobs
    get PATH
    assert_select "[data-setup-failure=memory_install]" do
      assert_select "dd", text: /Parou no passo 6 de 12: Baixar o Hindsight/
      assert_select "[data-step-message]", text: /Falta espaço em disco/
      assert_select "button[aria-keyshortcuts=t]", text: "Tentar de novo"
      assert_select "button[aria-keyshortcuts=d]", text: "Copiar diagnóstico"
      assert_select "textarea[readonly]", text: /Baixar o Hindsight.*falhou.*Falta espaço em disco/
    end
    assert_select "[data-memory-standing=failed]"
    assert_not_includes response.body, Dir.home
    assert_no_broken_text
    post PATH
    assert_redirected_to @onward, "his pick lets him go on"
    assert_equal "A memória ainda não está pronta: este passo continua por fazer, aqui e em Configurações › Visão geral.", flash[:notice]
    assert_equal :missing, Setup.new.lines.find { it.step.key == "memoria" }.standing

    @memory_machine.answer(/ compose .* pull /, true)
    post run_retry_path(Run.last), headers: { "Referer" => "http://127.0.0.1:3000#{PATH}" }
    assert_redirected_to PATH
    perform_enqueued_jobs
    get PATH
    assert_select "[data-memory-install=working]"
  end

  # His key was wrong: the server never came up, and a new install writes the right one; or it is up, the check that needs the key
  # failed, and the job the key starts puts it there (#393).
  test "puts a corrected key on the server, by a new install where it never came up and by itself where it did" do
    @memory_env = []
    @memory_machine.on_run = ->(call) { @memory_env << @memory_machine.data_dir.join(Memory::EnvFile::FILE_NAME).read if call.line.match?(/ compose .* up /) }
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { "embeddings" => { "provider" => "openai", "key" => "chave-errada-demo" } }) } # secret-scan: allow
    @memory_machine.answer(/ compose .* up /, false)
    post "#{PATH}/instalacao"
    perform_enqueued_jobs
    get PATH
    assert_buttons "Tentar de novo", "Instalar do começo"

    patch settings_memory_key_path("embeddings"), params: { credential: { secret: KEY }, return_to: PATH }
    get PATH
    assert_buttons "Instalar a memória"
    assert_select "[data-failure-advice]", text: /Você mudou a escolha depois desta falha/
    @memory_machine.answer(/ compose .* up /, true)
    @hindsight_up = false
    post "#{PATH}/instalacao"
    perform_enqueued_jobs
    assert_predicate Run.last, :failed?
    assert_equal [ false, true ], [ @memory_env.first.include?(KEY), @memory_env.last.include?(KEY) ]

    patch settings_memory_key_path("embeddings"), params: { credential: { secret: "#{KEY}-2" }, return_to: PATH }
    assert_redirected_to PATH
    get PATH
    assert_select "[data-memory-install=under_way]"
    assert_buttons
    @hindsight_up = true
    perform_enqueued_jobs
    assert_equal [ "memory_apply", true ], [ Run.last.kind, Run.last.succeeded? ]
    assert_includes @memory_env.last, "#{KEY}-2"
  end

  test "installs LM Studio when he goes to local embeddings after a failure" do
    without_lm_studio
    acting_as(:owner) { MemorySetup.current.configure(mode: "embed", slots: { "embeddings" => { "provider" => "openai", "key" => "chave-errada-demo" } }) } # secret-scan: allow
    @memory_machine.answer(/ compose .* up /, false)
    post "#{PATH}/instalacao"
    perform_enqueued_jobs
    assert_empty lm_studio_installs, "nothing local was needed"

    patch settings_memory_provider_path, params: { slot: "embeddings", provider: "local", return_to: PATH }
    assert_match(/instalar é à parte, neste passo\./, flash[:notice])
    get PATH
    assert_buttons "Instalar a memória"
    @memory_machine.answer(/ compose .* up /, true)
    post "#{PATH}/instalacao"
    perform_enqueued_jobs
    assert_predicate Run.last, :succeeded?
    assert_equal 1, lm_studio_installs.size
  ensure
    Memory::Runtime::Installer.pins = Memory::Runtime::Installer::PINS
  end

  # Each advice against what its button does: one that names Instalar is beside Instalar alone, and any other beside Tentar de novo.
  test "has an advice for each failure of memory's that names only a button that is there" do
    known = I18n.t("setup.failure.advice")
    assert_empty known.keys - I18n.t("memory.runtime.failures").keys - %i[ other changed outdated server_unhealthy_embed ]
    choose "embed"
    run = memory_run(:failed)
    [ *I18n.t("memory.runtime.failures").values, "<b>outra coisa</b>" ].each do |message|
      run.steps.first.fail_with(message)
      get PATH
      cause = I18n.t("memory.runtime.failures").key(message)
      advice = cause == :server_unhealthy ? known[:server_unhealthy_embed] : known[cause] || known[:other]
      assert_select "[data-failure-advice]", text: advice
      assert_select "[data-step-message]", text: message
      if Setup::MemoryChoice::EARLIER.include?(cause)
        assert_buttons "Instalar a memória"
        assert_match "“Instalar a memória”", advice
      else
        assert_buttons "Tentar de novo", "Instalar do começo"
        assert_match(/tente de novo|Tentar de novo/i, advice)
      end
    end

    run.steps.first.fail_with(I18n.t("memory.runtime.failures.server_unhealthy"))
    MemorySetup.current.update_columns(mode: "full")
    assert_equal :server_unhealthy, Setup.new.memory.tap { |memory| memory.define_singleton_method(:changed?) { false } }.advice
    assert_no_match(/chave/, known[:server_unhealthy_embed])
  end

  test "sends him to Atualizar, and installs nothing, when the server here is of another version" do
    choose "embed"
    memory_run(:canceled)
    Memory::Runtime.new.state.update(port: 8890, image: SweepMemoryRuns::OLDER_IMAGE)
    get PATH
    assert_buttons
    assert_select "[data-memory-outdated] a[href=?]", settings_memory_path
    assert_no_difference(-> { Run.count }) { post "#{PATH}/instalacao" }
    assert_match(/de outra versão/, flash[:alert])
  end

  test "shows the job that keeps his change waiting, and lets him choose none meanwhile" do
    choose "embed"
    memory_run(:succeeded)
    server_started
    sync = memory_run(:queued, kind: :memory_sync)
    get PATH
    assert_select "[data-memory-install=working]"
    assert_select "[data-memory-busy] a[href=?]", run_path(sync), text: sync.title
    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: KEY, return_to: PATH }
    assert_redirected_to PATH, "with no Referer, the step he came from"
    assert_match(/já está rodando/, flash[:alert])
    assert_equal "embed", MemorySetup.current.mode

    assert_no_difference(-> { Run.count }) { patch settings_memory_mode_path, params: { mode: "none", return_to: PATH } }
    assert_equal "none", MemorySetup.current.mode
  end

  test "writes out what hides in the failed step's words" do
    choose "embed"
    memory_run(:failed, message: "Parou\u202Eaqui")
    get PATH
    assert_select "[data-step-message]", text: Gate::Line::Marks.visible("Parou\u202Eaqui")
    assert_not_includes response.body, "\u202E"
  end

  test "tells an interrupted job and a canceled one apart" do
    choose "embed"
    run = memory_run(:running)
    get PATH
    assert_select "[data-memory-install=interrupted] [data-command=run-resume]"
    run.update_columns(status: Run::STATUSES[:canceled])
    get PATH
    assert_select "[data-memory-install=canceled] [data-command=setup-memory-install]"
    assert_select "[data-run-state]", count: 0
    post PATH
    assert_redirected_to @onward
  end

  # Each way a key comes in from this step, kept and refused, then everything Brain wrote meanwhile is searched for it.
  test "leaves the key nowhere it writes, kept or refused" do
    first = Event.maximum(:id)
    seen = []
    log = capture_log do
      [ [ :patch, settings_memory_mode_path, { mode: "full", provider: "anthropic", secret: KEY } ],
        [ :patch, settings_memory_mode_path, { mode: "full", provider: "nenhum-desses", secret: KEY } ],
        [ :patch, settings_memory_mode_path, { mode: "full", provider: "anthropic", secret: "#{KEY}\u0007" } ],
        [ :patch, settings_memory_mode_path, { mode: "full", provider: "anthropic", secret: KEY * 400 } ],
        [ :patch, settings_memory_provider_path, { slot: "llm", provider: "openai", secret: KEY } ],
        [ :patch, settings_memory_provider_path, { slot: "embeddings", provider: "local", secret: KEY } ],
        [ :patch, settings_memory_key_path("llm"), { credential: { secret: KEY } } ],
        [ :patch, settings_memory_key_path("embeddings"), { credential: { secret: KEY } } ],
        [ :post, "#{PATH}/instalacao", {} ],
        [ :patch, settings_memory_key_path("llm"), { credential: { secret: "#{KEY}\nX" } } ] ].each do |verb, path, sent|
        send(verb, path, params: { **sent, return_to: PATH }, headers: { "Referer" => "http://127.0.0.1:3000#{PATH}" })
        assert_redirected_to PATH, "#{path} #{sent.keys}"
        seen << response.location << flash.to_h.to_s
        get PATH
        seen << response.body
      end
      perform_enqueued_jobs
      get PATH
      seen << response.body
    end

    assert_equal KEY, Credential.find_by!(key: "memory.llm").value
    assert_equal "openai", MemorySetup.current.provider_of("llm")
    seen << log << Event.where("id > ?", first).map(&:attributes).to_s << Run.all.map(&:attributes).to_s << Run::Step.all.map(&:attributes).to_s
    seen << @memory_machine.calls.map { [ it.argv, it.env, it.stdin ] }.to_s << enqueued_jobs.to_s << performed_jobs.to_s
    seen.each { assert_not_includes it.b, KEY }
  end

  test "is the owner's page alone, and is not there with the extension off" do
    choose "embed"
    extensions(:hindsight).update!(enabled: false)
    get PATH
    assert_redirected_to "/configuracao"
    post PATH
    assert_redirected_to "/configuracao"
    assert_no_difference(-> { Run.count }) { post "#{PATH}/instalacao" }

    extensions(:hindsight).update!(enabled: true)
    reset!
    host! "127.0.0.1:3000"
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token
    assert_no_difference(-> { Run.count }) do
      post "#{PATH}/instalacao", headers: { "Authorization" => "Bearer #{token}" }, as: :json
      assert_response :forbidden
    end
  end

  private
    # The install's own buttons on the page, and no other.
    def assert_buttons(*labels)
      assert_equal labels, css_select("[data-memory-install] [data-command=run-retry], [data-memory-install] [data-command=setup-memory-install]").map { it.text.strip }
    end

    def lm_studio_installs = @memory_machine.commands_matching(%r{/bin/bash -s -- --no-modify-path})

    # The fake machine with no LM Studio until its installer, a fake one too, runs.
    def without_lm_studio
      model, lms, script, serving = Memory::Runtime::LmStudio::MODEL, @memory_machine.home.join(".lmstudio/bin/lms").to_s, "#!/bin/bash\n", false
      @memory_machine.files.delete(lms)
      stub_request(:get, "https://lmstudio.ai/install.sh").to_return(body: script)
      stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { serving ? { status: 200, body: { data: [ { id: model } ] }.to_json } : { status: 503 } }
      Memory::Runtime::Installer.pins = { "lm_studio" => Memory::Runtime::Installer::Pin.new(name: "lm_studio", url: "https://lmstudio.ai/install.sh", sha256: Digest::SHA256.hexdigest(script)) }
      @memory_machine.answer(%r{/bin/bash -s -- --no-modify-path}, ->(_) { @memory_machine.files << lms; true })
      @memory_machine.answer(/lms ls/, "")
      @memory_machine.answer(/lms server start/, ->(_) { serving = true })
    end

    def capture_log
      written = StringIO.new
      sink = ActiveSupport::Logger.new(written, level: :debug)
      Rails.logger.broadcast_to(sink)
      ActiveRecord::Base.logger.then { it.broadcast_to(sink) if it.respond_to?(:broadcast_to) && !it.equal?(Rails.logger) }
      yield
      written.string.tap { assert_includes it, "FILTERED" }
    ensure
      Rails.logger.stop_broadcasting_to(sink)
    end
end
