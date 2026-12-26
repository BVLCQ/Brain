require "test_helper"

# Descrever and Subir um arquivo on the owner's page (spec/08 §4, P8-04i): what he gives is kept and drafted from, the draft is
# shown whole and as text, and accepting it only fills his editor, after what he typed there.
class Setup::PlanDraftPageTest < ActionDispatch::IntegrationTest
  include ConnectedAgent, DiskFixtures

  PATH = "/configuracao/planejamento"
  DRAFT = "#{PATH}/rascunho"
  TURBO = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze
  PLAN = [ "Goal.count", "Project.count", "Deliverable.count", "PlanChange.count", "Approval.count" ].freeze

  setup do
    @harness_machine.install_program("claude-code")
    connect_agent
    get dev_session_path
  end

  test "offers the three ways, each with the legend, and none picked for him" do
    get PATH
    assert_equal [ "Descrever", "Subir um arquivo", "Fazer à mão" ], css_select("[data-way] [id$=-title]").map { it.text.squish }
    assert_select "[data-way] [data-legend]", count: 3, text: /Goal · objetivo grande.*Projeto · como chegar lá.*Entregável · o que sai pronto/m
    assert_select "#setup-ways input[checked]", count: 0
    assert_select "#way-descrever[aria-label=Descrever][aria-describedby=way-descrever-text]"
    assert_select "#way-descrever[aria-keyshortcuts=d], #way-arquivo[aria-keyshortcuts=s], #way-mao[aria-keyshortcuts=f]", count: 3
  end

  test "keeps what he described and asks his agent, then shows the draft as text, with nothing of it in the plan" do
    assert_no_difference(PLAN) { describe "Abrir o segundo ponto" }
    assert_redirected_to PATH
    code = Setup::PlanDraft.originals.sole.code
    assert_equal "#{code} está guardado em Documentos, e o agente está lendo.", flash[:notice]
    get PATH
    assert_select "#run_#{last_run.id}"
    assert_select "[data-kept=#{code}] button", count: 0

    assert_no_difference PLAN do
      finish goals: [ { title: "Abrir o segundo ponto", projects: [ { title: "<script>alert(1)</script>", deliverables: [] } ] } ]
    end
    get PATH
    assert_no_match "<script>alert(1)", response.body
    assert_select "[data-plan-draft=waiting] [data-draft-line=projects]", text: /<script>alert\(1\)<\/script>\s+palavras do agente/
    assert_select "[data-draft-line=goals] > p [data-mark]", count: 0
    assert_select "[data-draft-line=goals]", text: /sem por quê · sem prazo/
    assert_select "[data-draft-line=goals] > p bdi.b-theirs", text: "Abrir o segundo ponto"
    assert_select "[data-rewording]", count: 1, text: /“palavras do agente”/
    assert_select "button[form=tree][formaction='#{DRAFT}/aceite'][aria-keyshortcuts=a]", text: "Aceitar e ajustar à mão"
    assert_select "#setup-tree [data-field=title][value='Abrir o segundo ponto']", count: 0
  end

  test "keeps a file and says what became of it, whatever stops the ask" do
    send_file "plano.md", "Abrir o segundo ponto"
    original = Setup::PlanDraft.originals.sole
    assert_equal [ "configuração: planejamento", "plano.md" ], [ Event.find_by!(eventable: original, action: "original_captured").source, original.file.filename.to_s ]

    send_file "outro.md", "Reformar a galeria"
    kept = Setup::PlanDraft.originals.first
    assert_equal "O agente ainda está no pedido anterior: espere ele terminar. O que você deu está guardado em Documentos: #{kept.code}.", flash[:alert]
    assert_equal 1, Run.where(kind: "setup_draft").count
  end

  test "refuses what the agent cannot read, keeps none of it, and gives back what he typed" do
    assert_no_difference [ -> { Original.count }, -> { Run.count } ] do
      { "plano.docx" => [ "x", /O Brain não lê o texto de “plano.docx”, e nada foi guardado/ ], "a.pdf" => [ "", /“a.pdf” está vazio/ ], "<b>.exe" => [ "x", /“<b>.exe”/ ] }.each do |name, (content, words)|
        send_file name, content
        assert_response :unprocessable_entity
        assert_select "#plan_request_arquivo_error", text: words
        assert_select "#way-arquivo[checked]"
      end
      describe "</textarea><script>x</script>#{"a" * 7_000}"
      assert_response :unprocessable_entity
      assert_select "#plan_request_description[aria-invalid=true]", text: /\A\s*<\/textarea><script>/
      assert_select "#plan_request_descrever_error", text: /tem 7\.029 caracteres, e o agente lê até 7\.000/
      describe " \u2028 "
      assert_select "[role=alert]", text: "Escreva o que você quer alcançar primeiro"
      post DRAFT, params: { plan_request: { way: "arquivo", file: "x" } }
      assert_select "[role=alert]", text: "Escolha um arquivo primeiro"
      post DRAFT, params: { plan_request: { way: "outro", description: "Abrir" } }
      assert_response :unprocessable_entity
      [ {}, { plan_request: "x" } ].each { |params| post(DRAFT, params:) && assert_response(:bad_request) }
    end
  end

  test "keeps what he gives with no agent, leaves him the editor, and asks from it once there is one" do
    Harness.update_all(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    get PATH
    assert_select "[data-no-agent]", text: /nenhum agente conectado/
    assert_select "[data-command=plan-draft-ask]", text: "Guardar"
    assert_select "#way-mao"
    describe "Abrir o segundo ponto"
    code = Setup::PlanDraft.originals.sole.code
    assert_equal "#{code} está guardado em Documentos.", flash[:notice]
    assert_nil last_run

    connect_agent
    get PATH
    assert_select "[data-kept=#{code}] button", text: "Pedir o rascunho deste"
    post DRAFT, params: { original: code }
    assert_redirected_to PATH
    assert_equal [ code ], last_run.arguments["originals"]
  end

  test "joins the draft to what he typed by hand, however wrong, and only his yes at the gate makes it" do
    draft = drafted
    typed = { "0" => { title: "Meu objetivo", horizon: "31/02/2027", why: "", projects: {} } }

    [ TURBO, {} ].each do |headers|
      assert_no_difference(PLAN) { post "#{DRAFT}/aceite", params: { draft: draft.run.id, tree: { goals: typed } }, headers: }
      assert_response :success
      assert_equal [ "Meu objetivo", "Abrir o segundo ponto" ], css_select("#setup-tree [data-line=goals] [data-field=title]").filter_map { it["value"].presence }
      assert_select "#setup-tree [data-field=horizon][value='31/02/2027']"
      assert_select "#way-mao[checked]"
      assert_select "[data-draft-joined]"
      assert_select "[data-plan-draft=taken]", text: /Você levou o último rascunho para o editor/
    end

    goals = { "0" => { title: "Abrir o segundo ponto" } }
    assert_no_difference(PLAN) { post PATH, params: { tree: { goals: } }, headers: TURBO }
    fields = css_select("dialog input[type=hidden]").to_h { [ it["name"], it["value"].to_s ] }.except("_method", "authenticity_token")
    assert_difference("Goal.count") { post PATH, params: fields.merge("tree[reason]" => "o plano do ano"), headers: TURBO }
    get PATH
    assert_select "[data-plan-draft]", count: 0
    post "#{DRAFT}/aceite", params: { draft: draft.run.id }, headers: { "Referer" => "http://127.0.0.1#{PATH}" }
    assert_redirected_to PATH
    assert_equal "Este rascunho não está mais aqui. Peça outro, ou monte à mão.", flash[:alert]
  end

  test "names, beside his lines, the titles he should look at, and draws what cannot be seen" do
    draft = drafted("Não quero abrir outra loja", goals: [ { title: "Abrir outra loja", projects: [ { title: "Achar o ponto" } ] } ])
    get PATH
    assert_select "[data-mark=denied]", text: "depois de um “não”"
    assert_select "[data-rewording]", count: 2
    post "#{DRAFT}/aceite", params: { draft: draft.run.id }, headers: TURBO
    assert_select "[data-draft-joined] [data-joined=reworded] li", text: "Achar o ponto"
    assert_select "[data-draft-joined] [data-joined=denied] li", text: "Abrir outra loja"

    hidden = "a\u202Eb"
    goal = { "title" => hidden, "mark" => "reworded", "why" => hidden, "horizon" => "", "projects" => [] }
    draft.run.reload.record_draft({ "standing" => "waiting", "goals" => [ goal ] })
    get PATH
    assert_not_includes css_select("[data-plan-draft]").text, "\u202E"
    post "#{DRAFT}/aceite", params: { draft: draft.run.id }, headers: TURBO
    assert_not_includes css_select("[data-draft-joined]").text, "\u202E"
    draft.run.steps.sole.update!(state: Run::Step::STATES[:warned], message: hidden)
    get PATH
    assert_not_includes css_select("[data-draft-ended]").sole.text, "\u202E"
  end

  test "discards the draft, brings it back, and says how an ask ended without taking away the draft there was" do
    draft = drafted
    delete DRAFT, params: { draft: draft.run.id }
    get PATH
    assert_select "[data-plan-draft=discarded] button", text: "Ver o rascunho de novo"
    patch DRAFT, params: { draft: draft.run.id }
    get PATH
    assert_select "[data-plan-draft=waiting] button", text: "Pedir de novo"

    post DRAFT, params: { original: draft.original }
    finish({ goals: [] })
    get PATH
    assert_select "[data-draft-ended]", text: /não achou nenhum objetivo/
    assert_select "[data-plan-draft=waiting]"
    post DRAFT, params: { original: draft.original }
    acting_as(:owner) { last_run.cancel }
    get PATH
    assert_select "[data-draft-ended]", text: "Você cancelou o último pedido: nenhum rascunho veio dele."
    assert_select "[data-plan-draft=waiting]"
  end

  test "has one control for each key in every state of the ask" do
    drafted
    post DRAFT, params: { original: Setup::PlanDraft.originals.first.code }
    states = { "queued" => {}, "interrupted" => { status: "rodando" }, "failed" => { status: "falhou" }, "canceled" => { status: "cancelado" } }
    states.each do |state, change|
      last_run.steps.sole.update!(state: { "interrupted" => "rodando", "failed" => "falhou" }.fetch(state, "a-fazer"))
      last_run.update!(change)
      get PATH
      keys = css_select("[aria-keyshortcuts], [data-row-key]").map { it["aria-keyshortcuts"] || it["data-row-key"] }
      assert_equal keys.uniq, keys, state
    end
  end

  test "answers no agent's token, whatever it may do" do
    draft = drafted
    Brain::BearerAuth.with_tokens("a-token" => { scopes: %w[ read write relay ] }, "b-token" => { scopes: %w[ read write ], presence: "unattended" }) do
      %w[ a-token b-token ].each do |token|
        assert_no_difference [ -> { Original.count }, -> { Run.count }, -> { Event.count } ] do
          [ [ :post, DRAFT ], [ :patch, DRAFT ], [ :delete, DRAFT ], [ :post, "#{DRAFT}/aceite" ] ].each do |verb, path|
            public_send verb, path, params: { draft: draft.run.id, plan_request: { way: "descrever", description: "a" }, quote: "pode" }, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" }, as: :json
            assert_response :forbidden, "#{token} #{verb} #{path}"
          end
        end
      end
    end
    assert_equal "waiting", Setup::PlanDraft.current.standing
  end

  test "keeps what he gives, and the name of his file, out of the log" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal({ "plan_request" => "[FILTERED]", "original" => "SRC-1" }, filter.filter("plan_request" => { "description" => "segredo-demo" }, "original" => "SRC-1"))
  end

  private
    def describe(description)
      post DRAFT, params: { plan_request: { way: "descrever", description:, file: "" } }
    end

    def send_file(name, content)
      post DRAFT, params: { plan_request: { way: "arquivo", description: "não enviado", file: Rack::Test::UploadedFile.new(StringIO.new(content), "application/octet-stream", original_filename: name) } }
    end

    def drafted(text = "Abrir o segundo ponto", goals: [ { title: "Abrir o segundo ponto" } ])
      describe text
      finish({ goals: })
      Setup::PlanDraft.current
    end

    def finish(answer)
      out = JSON.generate(type: "result", is_error: false, result: JSON.generate(answer), permission_denials: [])
      @harness_machine.answer = ->(_call) { FakeHarnessMachine::Result.new(ok: true, out:, code: 0, timed_out: false) }
      last_run.execute_now
    end

    def last_run = Run.where(kind: "setup_draft").last
end
