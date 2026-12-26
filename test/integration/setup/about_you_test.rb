require "test_helper"

# Sobre você on the owner's pages (spec/08 §4, P8-04b): Continuar, Pular, Pedir a proposta and Aplicar, each back where he
# was; "Configuração guiada" on Visão geral, and Início's banner.
class Setup::AboutYouTest < ActionDispatch::IntegrationTest
  include ConnectedAgent, DiskFixtures

  PATH = "/configuracao/sobre"

  setup { get dev_session_path }

  test "keeps what he wrote and the document he sent, then goes on" do
    post PATH, params: { answers: { work: "Cuido da padaria", people: "", now: "", files: [ "", Rack::Test::UploadedFile.new(StringIO.new("Sócio-padeiro"), "text/markdown", original_filename: "cargo.md") ] } }
    assert_redirected_to onward
    assert_equal "Guardado em Documentos.", flash[:notice]
    assert_equal %w[ original_captured original_captured setup_given ], Event.find(flash[:undo]).map(&:action).sort

    get PATH
    assert_equal Setup::Answers.originals.pluck(:code), css_select("[data-kept]").map { it["data-kept"] }
    assert_select "#answers_work", text: ""

    acting_as(:owner) { Event.undo_together(Event.where(action: %w[ original_captured setup_given ]).to_a) }
    assert_empty Setup::Answers.originals
    assert_not Setup.new.settled?(Setup::Answers.step)
  end

  test "says what the save did: kept, already had, a task closed, or nothing" do
    said = ->(work) { get(root_path) && post(PATH, params: { answers: { work:, people: "", now: "" } }) && flash[:notice] }

    assert_equal "Guardado em Documentos.", said.call("Cuido da padaria")
    assert_equal "O Brain já tinha o que você enviou, e este passo conta com isso.", said.call("Cuido da padaria")
    post "#{PATH}/pular"
    task = Task.find_by!(link: PATH)
    assert_equal "A tarefa #{task.code} foi fechada.", said.call("")
    assert_nil said.call("")
  end

  test "opens the step from its task, and leaves any other link as text" do
    post "#{PATH}/pular"
    get task_path(Task.find_by!(link: PATH))
    assert_select "main a[href='#{PATH}']", text: "Sobre você"

    [ "/configuracao/nada", "#{PATH}?x=1", "javascript:alert(1)", "https://example.com", "/configuracao/sobre\n<b>" ].each_with_index do |link, index|
      task = acting_as(:agent) { Task.open(title: "Conferir a fornada #{index} de #{%w[ pão bolo torta café leite ][index]}", link:, prov: "doc", source: "SRC-0901") }
      get task_path(task)
      assert_response :success
      assert_select "main a[href*='configuracao']", count: 0
      assert_select "main a[href^='javascript']", count: 0
      assert_select "span.break-all", text: link.squish
    end
  end

  test "gives back what he typed when it is refused, as text" do
    post PATH, params: { answers: { work: "</textarea><script>alert(1)</script>", people: "a" * 3_001, now: "", files: [] } }

    assert_response :unprocessable_entity
    assert_no_match "<script>alert(1)", response.body
    assert_select "#answers_work", text: "</textarea><script>alert(1)</script>"
    assert_select "#answers_people[aria-invalid=true][aria-describedby=answers_people_error]"
    post PATH, params: { answers: { work: "", people: "", now: "", files: [ "" ] } }
    assert_select "[role=alert]", text: "Escreva sobre você ou envie um documento, ou pule este passo"
    [ {}, { answers: "x" }, { answers: { other: "x" } } ].each do |params|
      post PATH, params: params
      assert_response :bad_request
    end
  end

  test "skips the step once, says so on it, and closes the task when he answers" do
    get PATH
    assert_select "form[action='#{PATH}/pular'] button[aria-keyshortcuts=u]", text: "Pular · vira a tarefa “Completar seu perfil”"
    assert_difference(-> { Task.count } => 1) { 2.times { post "#{PATH}/pular" } }
    assert_redirected_to onward
    task = Task.find_by!(link: PATH)
    assert_equal "O passo ficou para depois: é a tarefa #{task.code}, “Completar seu perfil”.", flash[:notice]

    get PATH
    assert_select "[data-skipped] a[href='/tarefas/#{task.code}']"
    post PATH, params: { answers: { work: "Cuido da padaria", people: "", now: "" } }
    assert_equal "fechada", task.reload.status
    get PATH
    assert_select "[data-skipped]", count: 0
  end

  test "has Desfazer for the skip, which takes the task back" do
    post "#{PATH}/pular"
    post event_undo_path(flash[:undo].sole)

    assert_equal "descartada", Task.find_by!(link: PATH).status
    get PATH
    assert_select "[data-skipped]", count: 0
  end

  test "skips no step that has nothing to leave, and none before he said who he is" do
    assert_no_difference -> { Task.count } do
      %w[ voce inicio memoria ].each do |step|
        post "/configuracao/#{step}/pular"
        assert_response :see_other, step
      end
      Person.where(owner: true).update_all(owner: false)
      post "#{PATH}/pular", headers: { "Referer" => "http://127.0.0.1#{PATH}" }
    end
    assert_redirected_to PATH
    assert_equal "Primeiro diga quem é você: a tarefa precisa de um dono.", flash[:alert]
  end

  test "answers no agent's token, whatever it may do" do
    Brain::BearerAuth.with_tokens("a-token" => { scopes: %w[ read write relay ] }, "b-token" => { scopes: %w[ read write ], presence: "unattended" }) do
      %w[ a-token b-token ].each do |token|
        assert_no_difference [ -> { Task.count }, -> { Original.count }, -> { Run.count }, -> { Event.count } ] do
          [ PATH, "#{PATH}/pular" ].each do |path|
            post path, params: { answers: { work: "a" }, ask: "1", quote: "pode registrar" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }, as: :json
            assert_response :forbidden, "#{token} #{path}"
          end
        end
      end
    end
  end

  test "asks the agent with what he just wrote, and shows one thing at a time" do
    introduce
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false)
    get PATH
    assert_select "[data-setup-draft]", text: /nenhum agente conectado/
    assert_select "[data-command=setup-draft]", count: 0

    @harness_machine.install_program("claude-code")
    connect_agent
    get PATH
    assert_select "button[form=answers][name=ask][aria-keyshortcuts=p]", text: "Pedir a proposta"
    post PATH, params: { ask: "1", answers: { work: "Cuido da padaria", people: "", now: "" } }
    assert_redirected_to PATH
    run = Run.find_by!(kind: "setup_draft")
    assert_equal Setup::Answers.originals.pluck(:code), run.arguments["originals"]
    get PATH
    assert_select "#run_#{run.id}"
    assert_select "[data-command=setup-draft]", count: 0

    run.steps.sole.warn_with("O agente leu\e[31m <b>e</b> não propôs")
    run.update!(status: Run::STATUSES[:succeeded], finished_at: Time.current)
    get PATH
    assert_select "#run_#{run.id}", { count: 0 }, "its Atividade button opens a drawer the wizard does not have"
    assert_select "[data-draft-ended]", text: /<b>e<\/b> não propôs/
    assert_select "[data-command=setup-draft]", text: "Pedir de novo"
  end

  test "shows the proposal as text, and comes back to the step when he applies or discards it" do
    introduce
    { "post" => settings_profile_proposal_application_path, "delete" => settings_profile_proposal_path }.each do |verb, path|
      acting_as(:agent) { Profile.current.propose(about: "<script>alert(1)</script> #{verb}", prov: "doc", source: "SRC-0901") }
      get PATH
      assert_no_match "<script>alert(1)", response.body
      assert_select "[data-proposed=about]", text: /<script>alert\(1\)<\/script> #{verb}/
      assert_select "form[action='#{path}'] input[name=return_to][value='#{PATH}']"
      assert_select "[data-command=setup-draft]", count: 0

      public_send verb, path, params: { return_to: PATH }
      assert_redirected_to PATH
    end
    assert_equal "<script>alert(1)</script> post", Profile.current.about

    acting_as(:agent) { Profile.current.propose(role: "padeiro", prov: "doc", source: "SRC-0901") }
    get settings_profile_path
    assert_select "[data-profile-proposal] input[name=return_to]", count: 0
    post settings_profile_proposal_application_path, params: { return_to: "https://evil.example.com" }
    assert_redirected_to settings_profile_path
  end

  test "keeps what he writes and the names of his documents out of the log" do
    filtered = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter("answers" => { "work" => "segredo-demo" }, "ask" => "1")
    assert_equal({ "answers" => "[FILTERED]", "ask" => "1" }, filtered)
  end

  test "lists every step on Visão geral, with where it stands and the way to it" do
    introduce
    shown = -> { get(settings_path) && css_select("[data-setup-step]").map { [ it["data-setup-step"], it["data-standing"], it.at_css("a")["href"] ] } }
    assert_equal [ [ "inicio", "nothing", "/configuracao/inicio" ], [ "voce", "settled", "/configuracao/voce" ], [ "sobre", "missing", PATH ],
      [ "agente", "settled", "/configuracao/agente" ], [ "extensoes", "nothing", "/configuracao/extensoes" ],
      [ "conectores", "nothing", "/configuracao/conectores" ], [ "maquina", "nothing", "/configuracao/maquina" ], [ "app", "nothing", "/configuracao/app" ], [ "planejamento", "settled", "/configuracao/planejamento" ],
      [ "pronto", "summary", "/configuracao/pronto" ] ], shown.call

    post "#{PATH}/pular"
    assert_equal [ "sobre", "skipped", PATH ], shown.call.third
    assert_select "[data-setup-step=sobre]", text: /pulado, é a tarefa #{Task.find_by!(link: PATH).code}/
  end

  test "leaves Visão geral whole when the setup's state cannot be read" do
    just_before(Setup::Skip, :tasks) { raise ActiveRecord::StatementInvalid, "database disk image is malformed" }
    get settings_path

    assert_response :success
    assert_select "[data-settings-setup]", count: 0
    assert_select "[data-settings-in-order]"
  end

  test "says on Início that the setup did not end, only while there is no owner" do
    get root_path
    assert_select "[data-setup-banner]", count: 0

    Person.where(owner: true).update_all(owner: false)
    get root_path
    assert_select "#banner [data-setup-banner] a[href='/configuracao']", text: "Continuar"
    get tasks_path
    assert_select "[data-setup-banner]", count: 0
  end

  private
    # The step that follows, whichever is built.
    def onward = Setup.new.then { it.after(it.find("sobre")) }.path

    def introduce
      acting_as(:owner) { Setup::Introduction.new(name: "Você (demo)", called: Person.owner.name).save }
    end
end
