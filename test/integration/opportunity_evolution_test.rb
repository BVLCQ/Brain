require "test_helper"

# What the Resumo of a one-pager says of the opportunity's history, and the way from one one-pager to another (P6-06g, J-05, spec/06 §7): it goes to his Drive like any other line of
# it, with his yes to that very text. The agent, the Drive and its Docs are fake.
class OpportunityEvolutionTest < ActionDispatch::IntegrationTest
  include FakeOnePagers

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE, OTHER = "OPP-0091", "OPP-0092"
  LEVAIN = "OPP-0092: Lembrete automático do levain"

  setup { open_the_drive }

  test "says what happened to the opportunity in a row of its own, which he reads before his yes" do
    make CODE
    assert_equal "não consta", row("evolucao")

    his { change_status("priorizada") && rename("Caderno de encomendas") }
    ask "page_sync", CODE
    today = Current.today.strftime("%d/%m/%Y")
    told = [ "#{today} · Triagem → priorizada", "#{today} · Reformulada: “Caderno de encomendas”" ]
    assert_includes css_select("[data-gate-payload] li").map(&:text), "Depois: #{told.join(" / ")}"

    accept
    assert_equal told.join("\n"), row("evolucao")
    assert_equal [ "Sugestão", "Evolução da solução", "Ganho esperado" ], body(CODE).bold.then { |labels| labels[labels.index("Sugestão"), 3] }
    assert_nil shown(CODE)["sync"]["does"].grep(/Depois/).first, "the two agree again"
  end

  test "once somebody wrote in the row it is his, and what he is told to do does not ask him to correct the history" do
    make CODE
    body(CODE).type_in "brain:evolucao", "MEU "
    his { change_status("priorizada") }
    ask "page_sync", CODE
    accept
    assert_equal "falhou", Run.order(:id).last.status
    assert_match "MEU", row("evolucao")
    way = shown(CODE)["apart"].sole["way"]
    assert_match "com o histórico da oportunidade", way
    assert_no_match(/corrija/, way)
  end

  test "says that the Detalhamento is of before, once the plan took the opportunity" do
    make CODE
    his { promote(goal: "GOAL-91", occurred_on: Current.today + 1) }
    sync
    assert_match(/\ADesde .+, resolvida pelo projeto PROJ-\d+: .+\. O Detalhamento abaixo é a ideia de #{Current.today.strftime("%d/%m/%Y")}, de antes dessa análise\.\n/, row("evolucao"))
  end

  test "takes the day of the document that is there, and not of one before it" do
    make CODE
    ask "page_remove", CODE
    accept
    his { promote(goal: "GOAL-91", occurred_on: Current.today + 1) }
    travel 3.days
    make CODE
    assert_equal 1, docs.values.count { it["name"].include?(CODE) }
    assert_no_match "Detalhamento", row("evolucao")
    assert_empty OpportunityDrive::Entry.find!(CODE).one_pager.syncing.changes
  end

  test "goes in no other voice: an agent alone, a run with nobody there and a round leave the document as it is" do
    make CODE
    his { change_status("priorizada") }
    turns.clear
    left, seen = body(CODE).text, shown(CODE)["sync"]["digest"]

    %w[ page_sync page_make ].each do |act|
      assert_equal %w[ gate_required forbidden_presence ], [ :agent, :unattended ].map { call_as(it, act).dig("error", "code") }, act
      assert_equal "forbidden_presence", call_as(:unattended, act, digest: seen, quote: "aprovo").dig("error", "code"), act
    end
    round
    assert_empty turns.filter_map { it[:turn] }
    assert_equal left, body(CODE).text

    Run.find(call_as(:agent, "page_sync", digest: seen, quote: "aprovo").dig("data", "run")).execute_now
    assert_match "Triagem → priorizada", row("evolucao")
  end

  test "leads to the one-pager of another opportunity it names, from the Resumo and from the Detalhamento, while that one has one" do
    his { revise(problem: "igual a #{OTHER}") }
    make CODE, detail: "Junta com #{OTHER}."
    assert_equal "igual a #{LEVAIN}", row("problema")

    make OTHER
    address = "https://docs.google.com/document/d/#{docs.key(doc(OTHER))}/edit"
    assert_equal [ "Problema" ], OpportunityDrive::Entry.find!(CODE).one_pager.syncing.changes.map(&:first)
    ask "page_sync", CODE
    assert_includes css_select("[data-gate-payload] li").map(&:text), "Depois: igual a #{LEVAIN} (#{address})"
    accept
    assert_equal "igual a #{LEVAIN} (#{address})", row("problema")
    assert_match "Junta com #{LEVAIN}.", body(CODE).text, "the Detalhamento is his"

    # Its folder, closed, took it to the trash along: what is inside is read first, and then it goes.
    acting_as(:owner) { Opportunities::Opportunity.find_by!(code: OTHER).change_status("descartada", reason: "sem padeiro à noite") }
    2.times { ask("close", OTHER) and accept }
    assert drive.values.find { it["name"].start_with?(OTHER) }["trashed"]
    sync
    assert_equal "igual a #{LEVAIN}", row("problema")
  end

  test "writes the way in the Detalhamento of one that is made after the other, and to the one he linked himself" do
    make OTHER
    acting_as(:owner) { DocLink.link(target: OTHER, ref: "https://docs.google.com/document/d/documento-do-dono-demo/edit", kind: "one-pager") }
    make CODE, detail: "Junta com #{OTHER}, e não com #{CODE}."
    assert_match "Junta com #{LEVAIN} (https://drive.google.com/open?id=documento-do-dono-demo), e não com OPP-0091: Encomendas de Natal por mensagem.", body(CODE).text
  end

  test "leads to Brain's own one-pager when he linked that same one, and to none that is empty" do
    make OTHER
    id = docs.key(doc(OTHER))
    acting_as(:owner) { DocLink.link(target: OTHER, ref: "https://docs.google.com/document/d/#{id}/edit", kind: "one-pager") }
    his { revise(problem: "igual a #{OTHER}") }
    make CODE
    assert_equal "igual a #{LEVAIN} (https://docs.google.com/document/d/#{id}/edit)", row("problema")

    DocLink.where(target_code: OTHER).destroy_all
    doc(OTHER)["body"] = FakeDocBody.new
    ask "page_make", OTHER, detail: nil
    accept
    assert_equal "empty", shown(OTHER)["state"]
    sync
    assert_equal "igual a #{LEVAIN}", row("problema")
  end

  test "leaves a document made before the row as it is, and keeps its other lines in step" do
    without_the_row { make CODE }
    his { change_status("priorizada") }
    sync
    assert_equal [ "Priorizada", false ], [ row("status"), body(CODE).ranges.include?("brain:evolucao") ]
    assert_no_match "Evolução da solução", body(CODE).text
  end

  private
    def his(&) = acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).instance_eval(&) }
    def doc(code) = docs.values.find { it["name"].include?(code) }
    def body(code) = doc(code)["body"]
    def row(key) = body(CODE).in_range("brain:#{key}")
    def shown(code) = OpportunityDrive::ShowFolders.call("code" => code)["folders"].sole["one_pager"]

    # As a Brain from before the row lays a Resumo out.
    def without_the_row
      body = OpportunityDrive::Summary.instance_method(:body)
      OpportunityDrive::Summary.define_method(:body) { body.bind_call(self).reject { it[0] == "evolucao" } }
      yield
    ensure
      OpportunityDrive::Summary.define_method(:body, body)
    end

    def ask(act, code, **more)
      get dev_session_path
      post "/opportunity_drive/#{@act = act}", params: (@asked = { code:, **more }).dup, headers: PAGE
    end

    def accept
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.order(:id).last.execute_now
    end

    def make(code, detail: "Um caderno no balcão.")
      ask "make", code
      accept
      ask "page_make", code, detail: detail
      accept
      assert_equal "concluido", Run.order(:id).last.status, Run.order(:id).last.steps.sole.message
    end

    def sync
      ask "page_sync", CODE
      accept
      assert_equal "concluido", Run.order(:id).last.status, Run.order(:id).last.steps.sole.message
    end

    def call_as(presence, act, **params)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/#{act}.json", params: { code: CODE, **({ detail: "Outro" } if act == "page_make"), **params }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
