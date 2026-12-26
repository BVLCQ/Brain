require "test_helper"

# Seu agente (spec/08 §4, F-09, U4, P8-04c): detection highlights and never picks, Conectar and Testar agora are Agentes' own and
# come back here, and Continuar closes the task a skip left. The home is a fake one (FakeHarnessMachine), never this computer's.
class Setup::AgentTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  PATH = "/configuracao/agente"
  SCOPES = { relay: "1", write: "0" }.freeze

  setup do
    AccessToken.delete_all
    Harness.delete_all
    @machine = @harness_machine.install_cli.install("codex")
    host! "127.0.0.1:3000"
    get dev_session_path
  end

  test "highlights the one found and picks none, not even the only one" do
    get PATH

    assert_select "details[data-agent-stage][open]", count: 1
    assert_select "details[data-agent-stage=search]", text: /1 de 4 encontrados/
    assert_select "details[data-agent-stage=choose][open]" do
      assert_select "[data-agent-card=codex][data-found=true] a[aria-keyshortcuts=a][href='#{PATH}?agente=codex']", text: "Escolher"
      assert_select "[data-agent-card=cursor][data-found=false]", text: /não instalado neste computador/
      assert_select "[data-agent-card=cursor] a", count: 0
      assert_select "a[aria-current]", count: 0
    end
    assert_select "[data-agent-detail]", count: 0
    assert_no_broken_text
    post PATH
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: "Escolha um agente e conecte, ou pule este passo"
  end

  test "opens on the search when there is none here, and still takes one of another kind" do
    FileUtils.rm_rf(File.join(@machine.root, ".codex"))
    get PATH
    assert_select "details[data-agent-stage=search][open]", text: /Nenhum deles está neste computador/
    get PATH, params: { agente: "outro" }
    assert_select "details[data-agent-stage=connect][open] [data-mcp-address][value='http://127.0.0.1:3000/mcp']"
    assert_select "main", text: /lista de tokens abaixo/, count: 0
    assert_select "meta[name=turbo-cache-control]", count: 1
    get PATH, params: { agente: "../codex" }
    assert_select "details[data-agent-stage=search][open]"
  end

  test "connects the one he picks and comes back here, then closes the task the skip left" do
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    assert_equal "Conectar seu agente", task.title

    get PATH, params: { agente: "codex" }
    assert_select "form#agent_connect[action=?] input[name=return_to][value='#{PATH}']", settings_agent_connection_path("codex")
    assert_select "[data-connect-scopes] input[name='connection[write]'][type=checkbox]:not([checked])"
    connect
    assert_redirected_to "#{PATH}?agente=codex"

    post PATH, params: { agente: "codex" }
    assert_redirected_to "/configuracao/extensoes", "he may go on while it runs"
    assert_match(/#{task.code} continua aberta/, flash[:notice])
    assert_equal "aberta", task.reload.status

    perform_enqueued_jobs
    get PATH
    assert_select "[data-agent-answered]", text: "A conexão do Codex passou no teste."
    assert_select "[data-run-note]", count: 0
    assert_select "details[data-agent-stage=connect]", text: /conectado/
    post PATH
    assert_redirected_to "/configuracao/extensoes"
    assert_equal "A tarefa #{task.code} foi fechada.", flash[:notice]
    assert_equal "fechada", task.reload.status

    post settings_agent_probe_path("codex"), params: { return_to: PATH }
    assert_redirected_to "#{PATH}?agente=codex"
  end

  test "comes back here with a refusal too, and to nowhere else a form names" do
    host! "127.0.0.1"
    connect
    assert_redirected_to "#{PATH}?agente=codex"
    assert_equal I18n.t("harnesses.refusals.server"), flash[:alert]
    [ "//evil.example.com#{PATH}", "#{PATH}?x=1", "/tarefas", "" ].each do |other|
      connect(return_to: other)
      assert_redirected_to settings_agents_path(agente: "codex"), other
    end
  end

  test "says why it did not connect, beside Tentar de novo, and is not settled" do
    FileUtils.rm_rf(File.join(@machine.root, ".local"))
    connect
    perform_enqueued_jobs
    assert_predicate Run.last, :failed?

    get PATH
    assert_select "[data-agent-detail=codex][data-state=failed] [data-command=run-retry]"
    assert_not Setup.new.settled?(Setup.new.find("agente"))
    post PATH, params: { agente: "codex" }
    assert_select "[role=alert]", text: /O Codex não terminou de conectar/
  end

  # The step's state (the list, Visão geral, the resume) is one question, the pick's (the stage, Continuar, the task) another.
  # Each pick with each token: what the last stage says, whether Continuar goes on, and whether the step is settled.
  PICKS = { nothing: nil, connected: "codex", another: "cursor", failed: "codex", other: "outro" }.freeze
  TOKENS = %i[ none terminal card here conectar revoked run ].freeze

  PICKS.each do |pick, kind|
    TOKENS.each do |token|
      test "with #{pick} picked and the token #{token}, each place reads its own state" do
        settle_the_steps_before
        send :"pick_#{pick}"
        send :"token_#{token}"
        settled = pick == :connected || token == :here
        done = pick == :connected || (token == :here && pick.in?(%i[ nothing other ]))
        words = if pick == :connected then "conectado"
        elsif done then "token criado"
        elsif pick == :other then "falta criar o token"
        elsif pick == :another || pick == :failed then "falta conectar"
        else "—"
        end

        assert_equal settled ? "settled" : "missing", standing
        assert_equal settled, Setup.new.resume.key != "agente", "nothing before it is missing"
        post "#{PATH}/pular"
        task = Task.find_by!(link: PATH)
        assert_equal "skipped", standing

        get PATH, params: { agente: kind }.compact
        assert_select "[data-agent-stage=connect] summary", text: "#{done ? "✓" : 3} Conectar e testar #{words}"
        post PATH, params: { agente: kind }.compact
        assert_response done ? :see_other : :unprocessable_entity
        assert_equal done ? "fechada" : "aberta", task.reload.status
        assert_select "[role=alert]", text: settled ? /, ou volte ao que já está conectado\z/ : /, ou pule este passo\z/ unless done
        assert_equal done ? "settled" : "skipped", standing
      end
    end
  end

  test "speaks of the one he picked while another is connected" do
    pick_connected
    get PATH, params: { agente: "cursor" }
    assert_select "[data-agent-stage=connect] summary", text: "3 Conectar e testar falta conectar"
    post PATH, params: { agente: "cursor" }
    assert_select "[role=alert]", text: "O Cursor não está neste computador: escolha outro, ou volte ao que já está conectado"
    get PATH, params: { agente: "outro" }
    assert_select "[data-agent-stage=connect] summary", text: "3 Conectar e testar falta criar o token"
    get PATH
    assert_select "[data-agent-detail=codex]"
  end

  test "goes on with a connected one whose last job failed, and says so instead of the tick" do
    pick_connected
    File.delete(File.join(@machine.root, ".config/brain/agents/codex.token"))
    post settings_agent_probe_path("codex")
    perform_enqueued_jobs
    assert_predicate Run.last, :failed?

    get PATH
    assert_select "[data-agent-stage=connect] summary", text: "3 Conectar e testar conectado · parou num erro"
    post PATH, params: { agente: "codex" }
    assert_response :see_other
  end

  test "never touches this computer's own agents" do
    assert_not_equal File.realpath(Dir.home), File.realpath(Harness.machine.home.root.to_s)
    assert Harness.machine.root.start_with?(File.realpath(Dir.tmpdir)), Harness.machine.root
  end

  private
    def standing = get(settings_path) && css_select("[data-setup-step=agente]").first["data-standing"]

    def settle_the_steps_before
      acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }
      Profile.first.update_columns(about: "Cuida da padaria")
    end

    def pick_nothing = nil
    def pick_another = nil
    def pick_other = nil

    def pick_connected
      connect
      perform_enqueued_jobs
      assert_predicate Run.last, :succeeded?
      AccessToken.delete_all
    end

    def pick_failed
      FileUtils.rm_rf(File.join(@machine.root, ".local"))
      connect
      perform_enqueued_jobs
      assert_predicate Run.last, :failed?
      AccessToken.delete_all
    end

    def token_none = nil
    def token_run = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync run-1", expires_at: 1.hour.from_now) }

    def token_terminal
      token = SecureRandom.base58(40)
      acting_as(:owner) { AccessToken.issue(digest: AccessToken.digest(token), name: "Terminal", scopes: %w[ read ]) }
    end

    def token_card
      post settings_agents_access_tokens_path, params: { access_token: { name: "Terminal", relay: "0", write: "0" } }, as: :turbo_stream
    end

    def token_here
      post settings_agents_access_tokens_path, params: { other: "1", access_token: { name: "Agente do notebook", relay: "0", write: "0" } }, as: :turbo_stream
      assert_response :success
    end

    def token_revoked
      token_here
      acting_as(:owner) { AccessToken.last.revoke }
    end

    def token_conectar
      harness = Harness.find_or_create_by!(slug: "codex") { it.assign_attributes(name: "Codex", agent_kind: "codex") }
      acting_as(:owner) { AccessToken.issue(harness:, scopes: %w[ read ]) }
    end

    def connect(return_to: PATH)
      post settings_agent_connection_path("codex"), params: { connection: SCOPES, return_to: }
    end
end
