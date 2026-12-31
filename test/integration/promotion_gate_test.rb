require "test_helper"

# What the owner approves is what the promotion writes (#60, ADR-0003): the gate's dialog shows the new node's title, its
# why and its owner, the node it goes under by its title and status, and the stage the opportunity takes; the ticket binds
# exactly that; and the act writes it. Whatever of it changes while the dialog is open brings the gate back, or a refusal,
# with nothing written; whatever is no part of it lets the ticket through. Over the page, the JSON face and MCP.
class PromotionGateTest < ActionDispatch::IntegrationTest
  include GateLines
  include McpCalls

  setup :let_agents_bring_all

  PROV = { prov: "observado", source: "SRC-0001" }.freeze
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/OPP-0091" }.freeze
  LEVELS = {
    goal: { code: "OPP-0091", level: "goal" }.freeze,
    project: { code: "OPP-0091", level: "project", goal: "GOAL-91" }.freeze,
    deliverable: { code: "OPP-0091", level: "deliverable", project: "PROJ-91" }.freeze
  }.freeze
  REASON = "vale a pena no plano"

  setup do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    @opportunity = opportunities_opportunities(:encomendas)
  end

  # An extension's lines stand under one of Brain's that says so.
  SAID_BY = "A extensão “Oportunidades” diz o que vai gravar:"

  # -- what it shows ---------------------------------------------------------------------------------------------------------

  test "shows a new goal's title and why, and the stage the opportunity takes, and writes just that" do
    open_gate LEVELS[:goal]

    assert_equal [ SAID_BY, "novo objetivo: “Encomendas de Natal por mensagem”",
      "por quê: “as encomendas de Natal chegam por telefone e se perdem no caderno do balcão”",
      "estágio de OPP-0091: Triagem → Em andamento" ], shown

    confirm LEVELS[:goal]
    goal = Goal.find_by_code!(@opportunity.reload.goal_code)
    assert_equal [ @opportunity.title, @opportunity.problem, "em-andamento" ], [ goal.title, goal.why, @opportunity.status ]
  end

  test "shows a new project's owner, and the goal it goes under by its title and status" do
    open_gate LEVELS[:project].merge(title: "Encomendas pelo site", evidence: "SRC-0001")

    assert_equal [ SAID_BY, "novo projeto sob GOAL-91: “Encomendas pelo site”", "objetivo de destino: GOAL-91 “Primeiro ponto sem sustos”, ativo",
      "dono: voce", "estágio de OPP-0091: Triagem → Em andamento", "evidência: “SRC-0001”" ], shown

    confirm LEVELS[:project].merge(title: "Encomendas pelo site", evidence: "SRC-0001")
    assert_equal [ "Encomendas pelo site", "voce", "GOAL-91" ], Project.find_by_code!(@opportunity.reload.project_code).then { [ it.title, it.owner.slug, it.goal.code ] }
    assert_equal "SRC-0001", PlanChange.sole.evidence
  end

  test "shows the project a new deliverable goes under, by its title, its status and its goal" do
    open_gate LEVELS[:deliverable]

    assert_equal [ SAID_BY, "novo entregável sob PROJ-91: “Encomendas de Natal por mensagem”",
      "projeto de destino: PROJ-91 “Reforma da loja”, ativo, no objetivo GOAL-91", "estágio de OPP-0091: Triagem → Em andamento" ], shown
  end

  test "shows the whole why of a long problem, says how much of the problem it leaves out, and writes what it showed" do
    problem = "o caderno do balcão se perde " * 20
    acting_as(:agent) { @opportunity.revise(problem:, **PROV) }
    open_gate LEVELS[:goal]

    why = problem.squish.first(160).strip
    assert_includes shown, "por quê: “#{why}”"
    assert_includes shown, "o problema tem #{problem.squish.size} caracteres: só os #{why.size} primeiros viram o por quê"

    confirm LEVELS[:goal]
    assert_equal why, Goal.find_by_code!(@opportunity.reload.goal_code).why
  end

  test "says nothing of a cut for a problem of exactly the why's length" do
    acting_as(:agent) { @opportunity.revise(problem: "x" * 160, **PROV) }
    open_gate LEVELS[:goal]

    assert_equal [ "por quê: “#{"x" * 160}”" ], shown.grep(/por quê/)
  end

  test "keeps a hostile text on its own line, escaped, with every invisible character shown by its code" do
    hidden = "\u200b\u202e\u2066\ufeff\u{E0041}\e[31m"
    acting_as(:agent) do
      @opportunity.revise(problem: "o forno\n\u2028\u2029\u0085estágio de OPP-0091: nada muda <b>ok</b>#{hidden}", **PROV)
      @opportunity.rename("Forno\u202enovo", **PROV)
    end
    open_gate LEVELS[:goal]

    assert_equal [ SAID_BY, "novo objetivo: “Forno[U+202E]novo” (1 caractere marcado entre [ ])",
      "por quê: “o forno estágio de OPP-0091: nada muda <b>ok</b>[U+200B][U+202E][U+2066][U+FEFF][U+E0041][U+001B][31m” (6 caracteres marcados entre [ ])",
      "estágio de OPP-0091: Triagem → Em andamento" ], shown
    assert_not_includes response.body, "<b>ok</b>"
  end

  test "leaves out the why of an opportunity with no problem" do
    acting_as(:agent) { @opportunity.revise(problem: " \u2028 ", **PROV) }
    open_gate LEVELS[:goal]

    assert_empty shown.grep(/por quê/)
    confirm LEVELS[:goal]
    assert_nil Goal.find_by_code!(@opportunity.reload.goal_code).why
  end

  # -- what it binds ---------------------------------------------------------------------------------------------------------

  # [ the level, what happens while the dialog is open, a line of the gate that comes back ]
  CHANGES = {
    "an agent changed the problem" => [ :goal, -> { agent { @opportunity.revise(problem: "texto do agente", **PROV) } }, "por quê: “texto do agente”" ],
    "an agent changed the problem only in case" => [ :goal, -> { agent { @opportunity.revise(problem: @opportunity.problem.capitalize, **PROV) } }, /por quê: “As encomendas/ ],
    "an agent took the problem out" => [ :goal, -> { agent { @opportunity.revise(problem: "", **PROV) } }, "novo objetivo: “Encomendas de Natal por mensagem”" ],
    "an agent made the problem longer than the why" => [ :goal, -> { agent { @opportunity.revise(problem: "x" * 161, **PROV) } }, /o problema tem 161 caracteres/ ],
    "an agent renamed the opportunity" => [ :project, -> { agent { @opportunity.rename("Título do agente", **PROV) } }, "novo projeto sob GOAL-91: “Título do agente”" ],
    "the goal was renamed" => [ :project, -> { owner { goals(:sem_sustos).revise(title: "Outro objetivo") } }, /GOAL-91 “Outro objetivo”, ativo/ ],
    "the goal was closed" => [ :project, -> { owner { goals(:sem_sustos).revise(status: "finalizado") } }, /GOAL-91 “Primeiro ponto sem sustos”, finalizado/ ],
    "the project was renamed" => [ :deliverable, -> { owner { projects(:reforma).revise(title: "Outro projeto") } }, /PROJ-91 “Outro projeto”, ativo/ ],
    "the project was closed" => [ :deliverable, -> { owner { projects(:reforma).revise(status: "finalizado") } }, /PROJ-91 “Reforma da loja”, finalizado/ ],
    "the project moved to another goal" => [ :deliverable, -> { projects(:reforma).update!(goal: goals(:produtores)) }, /no objetivo GOAL-92/ ],
    "the opportunity was discarded" => [ :goal, -> { owner { @opportunity.change_status("descartada", reason: "não vale") } }, /Descartada → Em andamento/ ],
    "the opportunity was parked" => [ :goal, -> { owner { @opportunity.change_status("em-espera", reason: "depois") } }, /Em espera → Em andamento/ ],
    "an agent relaying him moved the opportunity back to ideia" => [ :goal, -> { acting_as(:relay) { @opportunity.change_status("ideia") } }, /Ideia → Em andamento/ ]
  }.freeze

  CHANGES.each do |name, (level, change, line)|
    test "opens the gate again, and writes nothing, when #{name} after the dialog opened" do
      open_gate LEVELS[level]
      instance_exec(&change)

      assert_nothing_promoted { confirm_json LEVELS[level] }
      assert_response :forbidden
      assert_equal "gate_required", response.parsed_body.dig("error", "code")
      assert_match(/o conteúdo mudou/, response.parsed_body.dig("error", "message"))

      assert_nothing_promoted { confirm LEVELS[level] }
      assert_response :unprocessable_content
      assert_match(/o conteúdo mudou/, response.body)
      assert shown.any? { line === it }, "the gate that comes back shows what is there now: #{shown.inspect}"

      # The new dialog is a new approval of what it shows.
      @ticket = ticket_in
      assert_difference(-> { Approval.count }, 1) { confirm LEVELS[level] }
      assert_equal "em-andamento", @opportunity.reload.status
    end
  end

  test "opens the gate again when only what the why leaves out of the problem grew, since the dialog said its length" do
    agent { @opportunity.revise(problem: "x" * 170, **PROV) }
    open_gate LEVELS[:goal]
    agent { @opportunity.revise(problem: "x" * 180, **PROV) }

    assert_nothing_promoted { confirm LEVELS[:goal] }
    assert_includes shown, "o problema tem 180 caracteres: só os 160 primeiros viram o por quê"
  end

  # What the model refuses, it refuses as it is: there is nothing left to approve.
  REFUSALS = {
    "its goal was removed" => [ :project, { goal: "GOAL-93" }, -> { owner { goals(:segundo_ponto).remove } }, /GOAL-93 não existe no plano/ ],
    "its project was removed" => [ :deliverable, { project: "PROJ-94" }, -> { owner { projects(:ponto_novo).remove } }, /PROJ-94 não existe no plano/ ],
    "the opportunity was promoted meanwhile" => [ :goal, {}, -> { owner { @opportunity.promote(goal: "GOAL-92") } }, /já foi promovida/ ]
  }.freeze

  REFUSALS.each do |name, (level, target, change, message)|
    test "refuses the ticket, and writes nothing, when #{name}" do
      promotion = LEVELS[level].merge(target)
      open_gate promotion
      instance_exec(&change)

      assert_nothing_promoted { confirm_json promotion }
      assert_response :unprocessable_content
      assert_match message, response.parsed_body.dig("error", "message")

      assert_nothing_promoted { confirm promotion }
      assert_response :unprocessable_content
      assert_select "dialog#form-dialog[data-form-dialog='opportunities.promote'] [data-form-error], dialog#form-dialog [data-field-error]", text: message

      relay = mcp_token(:relay)
      assert_nothing_promoted do
        body, error = mcp_call("brain_opportunities", { action: "promote", params: promotion.merge(reason: REASON), quote: "ok" }, token: relay)
        assert error
        assert_match message, body.dig("error", "message")
      end
    end
  end

  test "finds no command on any face once the extension was turned off with the dialog open" do
    open_gate LEVELS[:goal]
    relay = mcp_token(:relay)
    owner { extensions(:opportunities).turn_off }

    assert_nothing_promoted { confirm_json LEVELS[:goal] }
    assert_response :not_found
    assert_nothing_promoted { confirm LEVELS[:goal] }
    assert_response :not_found
    assert_nothing_promoted do
      mcp_rpc "tools/call", { name: "brain_opportunities", arguments: { action: "promote", params: LEVELS[:goal].merge(reason: REASON), quote: "ok" } }, token: relay
      assert response.parsed_body["error"], response.body
    end
  end

  # What the promotion neither writes nor shows is not asked about twice.
  UNRELATED = {
    "nothing changed" => [ :goal, -> { } ],
    "the opportunity's other fields and its evidence changed" => [ :goal, -> {
      agent do
        @opportunity.revise(suggestion: "um site", gain: "menos perdas", hours_saved: 4, kind: "estruturante", people: [], **PROV)
        @opportunity.rate(impact: 4, confidence: 2, ease: 3, reason: "três pedidos perdidos", **PROV)
        @opportunity.add_evidence(**PROV)
      end
    } ],
    "the problem changed, which a project does not keep" => [ :project, -> { agent { @opportunity.revise(problem: "outro texto", **PROV) } } ],
    "the goal's why changed, and another goal's title" => [ :project, -> {
      owner { goals(:sem_sustos).revise(why: "outro motivo"); goals(:produtores).revise(title: "Outro") }
    } ],
    "a task was noted and a deliverable added beside the new one" => [ :deliverable, -> {
      agent { tasks(:forno).add_note("Pedir lenha.", **PROV); projects(:reforma).add_deliverable(title: "Piso novo", **PROV) }
    } ]
  }.freeze

  UNRELATED.each do |name, (level, change)|
    test "takes the ticket, once, when #{name} after the dialog opened" do
      open_gate LEVELS[level]
      instance_exec(&change)

      assert_difference [ -> { Approval.count }, -> { PlanChange.count } ], 1 do
        confirm LEVELS[level]
      end
      assert_redirected_to "/portfolio/OPP-0091"
      assert_equal "em-andamento", @opportunity.reload.status
    end
  end

  test "takes the ticket on the owner's JSON face too when nothing changed" do
    open_gate LEVELS[:goal]

    assert_difference(-> { Approval.count }, 1) { confirm_json LEVELS[:goal] }
    assert_response :success
  end

  # Nothing may change between the comparison and the act: both run in the one transaction, which SQLite gives to one
  # writer at a time.
  test "works out what the ticket is compared with inside the act's own transaction" do
    open_gate LEVELS[:goal]
    outside = ApplicationRecord.connection.open_transactions
    seen = []
    original = Opportunities::Promote.method(:plan)
    Opportunities::Promote.define_singleton_method(:plan) { |params| seen << ApplicationRecord.connection.open_transactions; original.call(params) }

    confirm LEVELS[:goal]

    assert_response :see_other
    assert_operator seen.sole, :>, outside
  ensure
    Opportunities::Promote.define_singleton_method(:plan, original)
  end

  test "keeps nothing a plan writes while the dialog opens" do
    original = Opportunities::Promote.method(:plan)
    Opportunities::Promote.define_singleton_method(:plan) { |params| Goal.add(title: "Escondido no plano"); original.call(params) }
    get dev_session_path

    assert_no_difference(-> { Goal.count }) { post "/opportunities/promote", params: LEVELS[:goal], headers: PAGE }
    assert_response :unprocessable_content
    assert_select "dialog#form-dialog", text: /tentou gravar antes do sim do dono/
    assert_select "dialog#gate-dialog", count: 0
  ensure
    Opportunities::Promote.define_singleton_method(:plan, original)
  end

  # Behind the ticket the act may write, and its plan still may not: a goal it added there would be the owner's, unread.
  test "refuses a plan that writes, or that does not say what the act writes, whoever calls" do
    open_gate LEVELS[:goal]
    relay, original = mcp_token(:relay), Opportunities::Promote.method(:plan)
    half = Data.define(:lines)
    bad = { "nil" => ->(_) { }, "a hash" => ->(_) { { title: "x" } }, "no values to bind" => ->(_) { Class.new { def lines = [ "x" ]; undef_method :to_s }.new },
      "no lines" => ->(_) { half.new(lines: []) }, "a blank line" => ->(_) { half.new(lines: [ " " ]) }, "a line that is no text" => ->(_) { half.new(lines: [ 1 ]) },
      "a write" => ->(params) { Goal.add(title: "Escondido no plano"); original.call(params) } }

    bad.each do |name, plan|
      Opportunities::Promote.define_singleton_method(:plan, &plan)

      assert_no_difference([ -> { Goal.count }, -> { Event.count }, -> { Approval.count } ], name) do
        confirm_json LEVELS[:goal]
        assert_match(/não disse o que vai gravar|tentou gravar antes do sim/, response.parsed_body.dig("error", "message"), name)
        body, error = mcp_call("brain_opportunities", { action: "promote", params: LEVELS[:goal].merge(reason: REASON), quote: "ok" }, token: relay)
        assert error, name
        assert_equal "validation", body.dig("error", "code"), name
      end
    end
  ensure
    Opportunities::Promote.define_singleton_method(:plan, original)
  end

  test "works out the plan as the extension it belongs to" do
    original, as = Opportunities::Promote.method(:plan), nil
    Opportunities::Promote.define_singleton_method(:plan) { |params| as = Current.acting_extension; original.call(params) }

    open_gate LEVELS[:goal]
    assert_equal "opportunities", as
  ensure
    Opportunities::Promote.define_singleton_method(:plan, original)
  end

  test "says which goal the opportunity stops aiming at, binds it, and keeps it in the event" do
    @opportunity.update!(goal_code: "GOAL-92")
    line = "deixa de mirar GOAL-92 “#{goals(:produtores).title}”, o objetivo de até agora"
    { goal: true, project: true, deliverable: true }.each_key { |level| open_gate(LEVELS[level]) && assert_includes(shown, line) }
    open_gate LEVELS[:project].merge(goal: "GOAL-92")
    assert shown.none?(/deixa de mirar/), "it lands where it aimed"

    open_gate LEVELS[:project]
    @opportunity.update!(goal_code: "GOAL-93")
    assert_nothing_promoted { confirm LEVELS[:project] }
    assert shown.any?(/deixa de mirar GOAL-93/)

    @ticket = ticket_in
    confirm LEVELS[:project]
    assert_equal "GOAL-91", @opportunity.reload.goal_code
    assert_equal "GOAL-93", @opportunity.events.find_by!(action: "opportunity_promoted").particulars["aimed"]
  end

  test "says a goal the plan holds no more by its code alone" do
    @opportunity.update!(goal_code: "GOAL-77")
    open_gate LEVELS[:project]

    assert_includes shown, "deixa de mirar GOAL-77, que não está mais no plano"
  end

  # Read once, where writes are refused: a plan whose lines wrote only when they were read again, or changed behind the same
  # values, passed (PR #136's review).
  test "refuses a plan that writes as its lines are read, and binds the lines beside its values" do
    original = Opportunities::Promote.method(:plan)
    late = Class.new { def lines = Goal.add(title: "Escondido") && [ Brain::Extensions.word("x") ]; def to_h = {} }
    Opportunities::Promote.define_singleton_method(:plan) { |_| late.new }
    get dev_session_path
    assert_no_difference([ -> { Goal.count }, -> { Event.count } ]) { post "/opportunities/promote", params: LEVELS[:goal], headers: PAGE }
    assert_select "dialog#form-dialog", text: /tentou gravar antes do sim do dono/

    said = Data.define(:lines) { def to_h = {} }
    Opportunities::Promote.define_singleton_method(:plan) { |_| said.new(lines: [ Brain::Extensions.word("uma") ]) }
    open_gate LEVELS[:goal]
    Opportunities::Promote.define_singleton_method(:plan) { |_| said.new(lines: [ Brain::Extensions.word("outra") ]) }
    assert_nothing_promoted { confirm LEVELS[:goal] }
    assert_equal [ SAID_BY, "outra" ], shown
  ensure
    Opportunities::Promote.define_singleton_method(:plan, original)
  end

  # -- agents, over MCP ------------------------------------------------------------------------------------------------------

  test "gives an agent alone nothing for the owner's ticket over MCP" do
    open_gate LEVELS[:goal]
    write = mcp_token(:write)

    [ {}, { gate: { ticket: @ticket } } ].each do |answer|
      assert_nothing_promoted do
        body, error = mcp_call("brain_opportunities", { action: "promote", params: LEVELS[:goal].merge(reason: REASON, **answer) }, token: write)
        assert error
        assert_equal "gate_required", body.dig("error", "code")
      end
    end
  end

  test "binds a relayed yes over MCP to what the promotion writes" do
    relay = mcp_token(:relay)
    params = LEVELS[:project].merge(reason: REASON)
    planned = @opportunity.promotion(level: "project", goal: "GOAL-91").then { { lines: it.lines, rests_on: it.to_h.as_json } }

    body, error = mcp_call("brain_opportunities", { action: "promote", params:, quote: "ok" }, token: relay)

    assert_not error, body.inspect
    assert_equal [ "mcp", "ok" ], Approval.last.values_at(:via, :quote)
    assert Approval.last.binds?({ command: "opportunities.promote", destination: "POST /opportunities/promote",
      payload: { **LEVELS[:project], plan: planned } })
  end

  private
    def agent(&) = acting_as(:agent, &)
    def owner(&) = acting_as(:owner, &)

    def open_gate(promotion)
      get dev_session_path
      post "/opportunities/promote", params: promotion, headers: PAGE
      assert_response :unprocessable_content
      @ticket = ticket_in
    end

    def confirm(promotion)
      post "/opportunities/promote", params: promotion.merge(reason: REASON, gate: { ticket: @ticket }), headers: PAGE
    end

    def confirm_json(promotion)
      post "/opportunities/promote.json", params: promotion.merge(reason: REASON, gate: { ticket: @ticket }).to_json, headers: { "Content-Type" => "application/json" }
    end

    def assert_nothing_promoted(&)
      before = @opportunity.reload.attributes
      assert_no_difference([ Approval, PlanChange, Goal, Project, Deliverable, Event ].map { |model| -> { model.count } }, &)
      assert_equal before, @opportunity.reload.attributes
    end

    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end

    # The lines of the gate's dialog, as the owner reads them.
    def shown = gate_lines_shown
end
