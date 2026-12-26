require "test_helper"

# Conectores e fontes on its page (spec/08 §4, P8-04d): what each state says, what Continuar lists with one Desfazer, the skip's
# task, and Conexões' Sondar, which comes back here.
class Setup::SourceChoicesPageTest < ActionDispatch::IntegrationTest
  include ConnectedAgent, DiskFixtures

  PATH = "/configuracao/conectores"

  setup do
    Extension.update_all(enabled: false)
    Harness.delete_all
    AccessToken.delete_all
    get dev_session_path
  end

  test "says there is nothing to list while no extension reads sources, offers each one, and has nothing to skip" do
    get PATH
    assert_select "[data-no-sources]", text: /Nenhuma fonte para listar/
    assert_select "[data-source-choice], [data-connector], [data-command=setup-skip]", count: 0
    assert_equal %w[ git_repos google granola jira slack ], css_select("[data-extension-off]").map { it["data-extension-off"] }.sort
    assert_select "[data-extension-off=slack] a[href=?]", new_settings_extension_activation_path("slack", return_to: PATH), text: "Ligar Slack"
    assert_no_broken_text

    assert_no_difference(-> { Task.count }) { post "#{PATH}/pular" }
    assert_redirected_to onward
    post PATH
    assert_redirected_to onward
    assert_nil flash[:notice]
  end

  test "shows a card per kind with an example, none ticked, and whose part is whose" do
    turn_on "google", "slack"
    get PATH

    assert_equal %w[ drive gcal gmail slack ], css_select("[data-source-choice]").map { it["data-source-choice"] }.sort
    assert_select "input[type=checkbox][checked]", count: 0
    assert_select "[data-source-choice=gmail]", text: /vem de Google/ do
      assert_select "[data-sample]", text: "Chegaria assim: “E-mail: fechamento de setembro conferido”"
      assert_select "[data-tools-unknown]", count: 0
    end
    assert_select "[data-source-choice=slack] [data-tools-unknown]", text: /ninguém lê ainda/
    assert_select "[data-connector]", text: /não entra em conta nenhuma/
    assert_select "[data-no-agent] a[href='/configuracao/agente']"
    assert_select "[data-connector-others]"
    assert_select "[data-command=connection-probe]", count: 0
    assert_no_broken_text
  end

  test "claims no agent reads when only Repositórios git is on, which Brain reads itself" do
    turn_on "git_repos"
    get PATH
    assert_select "[data-source-choice=github] label", text: "Pasta do repositório nesta máquina"
    assert_select "[data-connector]", count: 0
  end

  test "lists what he ticked, closes the task his skip left, and one Desfazer takes it all back" do
    turn_on "google", "slack"
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    assert_equal "Escolher o que o agente pode ler", task.title
    get PATH
    assert_select "[data-skipped] a", text: task.code

    choose gmail: "caixa-principal", slack: "canal-expansao-demo"
    assert_redirected_to onward
    assert_match(/\ANa lista: caixa-principal e canal-expansao-demo\. canal-expansao-demo ainda não é lida/, flash[:notice])
    assert_match(/A tarefa #{task.code} foi fechada\.\z/, flash[:notice])
    assert_predicate task.reload, :closed?

    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert_empty Source.all
    assert_not_predicate task.reload, :closed?
  end

  test "asks for one or for Pular when he ticked none, and goes on once something is listed" do
    turn_on "google"
    choose
    assert_response :unprocessable_entity
    assert_select "#sources-missing[role=alert]", text: "Marque o que pode ser lido e continue, ou pule este passo"

    acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-principal") }
    get PATH
    assert_select "[data-source-choice=gmail] [data-listed]", text: /caixa-principal · última leitura/ do
      assert_select "a[href=?]", settings_sources_path
    end
    assert_select "[data-requires-target=count][data-on='1']", text: "1"
    choose
    assert_redirected_to onward
  end

  test "keeps what he sent beside each refusal, and lists none" do
    turn_on "google"
    acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-antiga") }
    post PATH, params: { source_choices: { gmail: { read: "1", name: "caixa-principal" }, gcal: { read: "1", name: "Agenda <b>!" }, drive: { name: "reforma" } } }
    assert_response :unprocessable_entity
    assert_equal [ "caixa-antiga" ], Source.pluck(:key)
    assert_select "#sources-missing", text: /Nada entrou na lista/
    assert_select "#source_gcal_name[aria-invalid=true][value='Agenda <b>!']"
    assert_select "#source_gcal_error", text: "Use só minúsculas, números, ponto, “_” e “-”, sem espaço nem acento; por exemplo, #{Source::Kind.find("gcal").target_hint.parameterize}."
    assert_select "[data-requires-target=count][data-on='0']", text: "2"
    assert_select "p[role=status]", text: /com a sua marca, e nenhuma entrou na lista ainda/
    assert_select "#source_drive_error", text: /não marcou/
    assert_select "#source_gmail_read[checked]"
    assert_select "form[data-kept-form-refused-value=true]"
  end

  test "counts nothing after a refusal of a name he typed without its tick" do
    turn_on "google"
    acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-antiga") }
    post PATH, params: { source_choices: { drive: { name: "reforma" } } }
    assert_response :unprocessable_entity
    assert_select "#source_drive_error", text: /não marcou/
    assert_select "[data-requires-target=count], main p[role=status]", count: 0
  end

  test "says a kind went off since the page was drawn, and counts what stopped with it" do
    acting_as(:owner) { turn_on("slack") && Source.add(kind: "slack", key: "canal-expansao-demo") }
    Extension.update_all(enabled: false)
    choose slack: "canal-novo-demo"
    assert_response :unprocessable_entity
    assert_select "#sources-missing", text: /Slack.*está desligada/
    assert_select "[data-extension-off=slack]", text: /1 que você já tem está parada/
  end

  test "takes a form of any shape" do
    turn_on "google"
    [ { source_choices: "x" }, { source_choices: { gmail: "x" } }, { source_choices: { gmail: { read: [ "1" ], name: { a: "b" } } } }, { source_choices: { "drive-doc" => { read: "1", name: "doc-demo" } } } ].each do |params|
      post(PATH, params:)
      assert_response :unprocessable_entity, params.inspect
    end
    assert_empty Source.all
  end

  test "asks his agent from here, and shows each end of it" do
    turn_on "google"
    connect_agent "codex"
    get PATH
    assert_select "[data-connector-unavailable]", text: /Codex/
    assert_select "[data-command=connection-probe]", count: 0

    connect_agent
    get PATH
    assert_select "[data-connector-answer=none]"
    assert_select "button[data-command=connection-probe][aria-keyshortcuts=s]", text: "Sondar as ferramentas"
    post settings_connection_probe_path, params: { return_to: PATH }
    assert_redirected_to PATH
    get PATH
    run = Run.find_by!(kind: "connection_probe")
    assert_select "#run_#{run.id}"
    assert_select "button[data-command=connection-probe][disabled]"

    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    perform_enqueued_jobs
    get PATH
    assert_select "#run_#{run.id} [data-command=run-retry]"
    assert_select "button[data-command=connection-probe]:not([disabled])", text: "Sondar de novo"

    Connections::Probe.create!(connection: "google", status: "ok", tools: Source::Kind.find("gmail").tools_for("claude-code").map { { "name" => it, "inputs" => [] } })
    get PATH
    assert_select "[data-finding=gmail][data-found=true]"
    assert_select "[data-finding=gcal][data-found=false]", text: /faltam ferramentas/
    Connections::Probe.create!(connection: "google", status: "ok", tools: [])
    get PATH
    assert_select "[data-connector-answer=nothing]"
    assert_select "[data-finding]", count: 0

    [ "//evil.example.com#{PATH}", "/tarefas", nil ].each do |other|
      post settings_connection_probe_path, params: { return_to: other }.compact
      assert_redirected_to settings_connections_path, other.inspect
    end
  end

  test "says why it cannot ask an agent Brain did not connect" do
    turn_on "google"
    acting_as(:owner) { AccessToken.issue(name: "Agente do notebook", scopes: %w[ read ], origin: Harness::Roster::OTHER) }
    get PATH
    assert_select "[data-no-agent]", count: 0
    assert_select "[data-connector-unavailable]", text: /nenhum agente conectado/
    assert_select "[data-source-choice=gmail] [data-tools-unknown]"
  end

  test "names the agent that answered, here and on Conexões, and says when it is not connected any more" do
    turn_on "google"
    connect_agent "hermes"
    claude = connect_agent
    @harness_machine.install_program("claude-code")
    tools = Source::Kind.find("gmail").tools_for("claude-code").map { { "name" => it, "inputs" => [] } }
    @harness_machine.answer = lambda do |_call|
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate("type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d",
        "is_error" => false, "permission_denials" => [], "result" => JSON.generate("tools" => tools)), code: 0, timed_out: false)
    end
    post settings_connection_probe_path, params: { return_to: PATH }
    perform_enqueued_jobs

    get PATH
    assert_select "[data-connector-answer=found]", text: /o Claude Code disse/
    assert_select "[data-finding=gmail][data-found=true]"
    assert_select "[data-tools-unknown]", count: 0
    get settings_connections_path
    assert_select "#connection-tools", text: /respondeu: Claude Code/

    claude.update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    get PATH
    assert_select "[data-connector-answer=gone]", text: /o Claude Code respondeu, mas não está conectado agora/
    assert_select "[data-connector-answer=found], [data-finding]", count: 0
  end

  test "leaves the skip's task open when there was nothing to list" do
    turn_on "google"
    post "#{PATH}/pular"
    Extension.update_all(enabled: false)
    post PATH
    assert_redirected_to onward
    assert_not_predicate Task.find_by!(link: PATH), :closed?
    get PATH
    assert_select "[data-skipped]", text: /continua aberta/
  end

  test "says the automatic round reads by no connector yet, on the page and once listed" do
    turn_on "google", "git_repos"
    get PATH
    assert_select "[data-connector]", text: /O Auto-sync ainda não lê pelos conectores do seu agente/
    choose gmail: "caixa-principal"
    assert_match(/O Auto-sync ainda não lê pelos conectores do seu agente/, flash[:notice])
  end

  test "is on Visão geral as what it is: nothing to fill in, missing, or done" do
    standing = -> { get(settings_path) && css_select("[data-setup-step=conectores]").sole["data-standing"] }
    assert_equal "nothing", standing.call
    turn_on "google"
    assert_equal "missing", standing.call
    acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-principal") }
    assert_equal "settled", standing.call
  end

  test "answers no agent's token, whatever it may do" do
    turn_on "google"
    Brain::BearerAuth.with_tokens("a-token" => { scopes: %w[ read write relay ] }, "b-token" => { scopes: %w[ read write ], presence: "unattended" }) do
      %w[ a-token b-token ].each do |token|
        assert_no_difference [ -> { Source.count }, -> { Event.count } ] do
          post PATH, params: { source_choices: { gmail: { read: "1", name: "caixa-principal" } }, quote: "pode listar" },
            headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }, as: :json
          assert_response :forbidden, token
        end
      end
    end
  end

  test "keeps the names and the folders he types out of the log" do
    filtered = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter("source_choices" => { "github" => { "name" => "/pasta/segredo-demo" } })
    assert_equal({ "source_choices" => "[FILTERED]" }, filtered)
  end

  private
    def onward = Setup.new.then { it.after(it.find("conectores")) }.path

    def choose(**ticked)
      names = Setup::SourceChoices.kinds.to_h { [ it.key, { name: "" } ] }
      post PATH, params: { source_choices: names.merge(ticked.to_h { |kind, name| [ kind.to_s, { read: "1", name: } ] }) }
    end
end
