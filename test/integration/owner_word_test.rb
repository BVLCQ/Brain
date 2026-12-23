require "test_helper"

# What the owner decided, an agent alone and an unattended run never change back (his ruling of 2026-12-22, D-11), over the
# JSON face: each row of apps/brain #70 that is about a task, an undo or a door. A refusal writes nothing and says what to do
# instead, and that way works: the proposal opens and waits for him in Revisão. A relay with his words is him.
class OwnerWordCommandsTest < ActionDispatch::IntegrationTest
  include TaskTestHelper

  PROVENANCE = { prov: "observado", source: "SRC-0001" }.freeze
  CALLERS = {
    agent: { client_id: "claude-code", scopes: %w[ read write ] },
    unattended: { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    relay: { client_id: "claude-code", scopes: %w[ read write relay ] }
  }.freeze
  REFUSED = { agent: "gate_required", unattended: "forbidden_presence" }.freeze
  CARD = { signal: "tracker_done", signal_original: "SRC-0904", signal_card: "OBRA-12" }.freeze
  MEETING = { signal: "meeting_happened", signal_original: "SRC-0901" }.freeze

  # `his` is what he did, `back` the call that takes it back, `instead` the proposal a refused agent opens.
  ROWS = {
    "closes again on the signal of a close he undid" => {
      his: -> { closed_by_agent.then { |event| acting_as(:owner) { event.undo } } },
      back: -> { [ :post, "/tarefas/TASK-0901/conclusao", CARD ] },
      instead: { kind: "fechar-acao", target: "TASK-0901", summary: "Fechar o forno de vez?", evidence: "o Heitor-demo mandou a foto da chaminé" }
    },
    "closes again on that signal, pulled again and written another way" => {
      his: -> { closed_by_agent.then { |event| acting_as(:owner) { event.undo } } },
      back: -> {
        again = acting_as(:agent) { Original.snapshot(key: "slack-forno-e-farinha", content: "OBRA-12 Done, às 18h", source: "slack") }
        [ :post, "/tarefas/TASK-0901/conclusao", { **CARD, signal_original: again.code, signal_card: "https://jira.example/browse/obra-12" } ]
      },
      instead: { kind: "fechar-acao", target: "TASK-0901", summary: "Fechar o forno de vez?", evidence: "o Heitor-demo mandou a foto da chaminé" }
    },
    "closes on the signal of a proposal he rejected" => {
      his: -> {
        proposal = acting_as(:agent) { Proposal.propose(kind: "fechar-acao", target: "TASK-0901", summary: "O card OBRA-12 está em Done", prov: "observado", source: "SRC-0904") }
        acting_as(:owner) { proposal.reject(reason: "falta a chaminé") }
      },
      back: -> { [ :post, "/tarefas/TASK-0901/conclusao", CARD ] },
      instead: { kind: "fechar-acao", target: "TASK-0901", summary: "Fechar o forno de vez?", evidence: "o Heitor-demo mandou a foto da chaminé" }
    },
    "takes a task off watching" => {
      his: -> { },
      back: -> { [ :patch, "/tarefas/TASK-0904", { list: "waiting", owner: "sonia-demo" } ] },
      instead: { kind: "atualizar-acao", target: "TASK-0904", summary: "Passar TASK-0904 para Aguardando", evidence: "a Sônia-demo assumiu" }
    },
    "merges two tasks he judged different" => {
      his: -> { acting_as(:owner) { tasks(:cardapio).not_duplicate(tasks(:forno_novo), reason: "são duas") } },
      back: -> { [ :post, "/tarefas/TASK-0908/unificacao", { into: "TASK-0902" } ] },
      instead: { kind: "unificar-acao", target: "TASK-0908", into: "TASK-0902", summary: "São a mesma compra", evidence: "o pedido saiu num só" }
    },
    "undoes what he did" => {
      his: -> { acting_as(:owner) { tasks(:forno).add_note("pedir lenha") } },
      back: -> { [ :post, "/eventos/#{Event.maximum(:id)}/desfazer", {} ] },
      instead: { kind: "atualizar-acao", target: "TASK-0901", summary: "Tirar a nota da lenha", evidence: "a lenha chegou" }
    },
    "redoes what he undid" => {
      his: -> {
        acting_as(:agent) { tasks(:forno).add_note("pedir lenha", **PROVENANCE) }
        acting_as(:owner) { tasks(:forno).events.last.undo }
      },
      back: -> { [ :post, "/eventos/#{Event.maximum(:id)}/desfazer", {} ] },
      instead: { kind: "atualizar-acao", target: "TASK-0901", summary: "Voltar a nota da lenha", evidence: "a lenha acabou de novo" }
    },
    "writes by itself what he undid" => {
      his: -> {
        acting_as(:agent) { tasks(:forno).add_note("pedir lenha", **PROVENANCE) }
        acting_as(:owner) { tasks(:forno).events.last.undo; tasks(:forno).involve("caio-demo"); tasks(:forno).uninvolve("caio-demo") }
      },
      back: -> { [ :patch, "/tarefas/TASK-0901", { people: [ "caio-demo" ] } ] },
      instead: { kind: "atualizar-acao", target: "TASK-0901", summary: "Incluir o Caio-demo", evidence: "ele pediu para acompanhar" }
    },
    "turns off the weekly backup he turned on" => {
      his: -> { acting_as(:owner) { DoorSetting.new(door: "backup").turn_on } },
      back: -> { [ :delete, "/configuracoes/portas/backup/chave", {} ] },
      instead: { kind: "outro", summary: "Desligar o backup semanal", evidence: "o disco está cheio" }
    },
    "undoes his turning on of the weekly backup" => {
      his: -> { acting_as(:owner) { DoorSetting.new(door: "backup").turn_on } },
      back: -> { [ :post, "/eventos/#{Event.maximum(:id)}/desfazer", {} ] },
      instead: { kind: "outro", summary: "Desligar o backup semanal", evidence: "o disco está cheio" }
    }
  }.freeze

  ROWS.each do |name, row|
    REFUSED.each do |who, code|
      test "refuses #{who} when it #{name}, and opens the proposal it is sent to make" do
        instance_exec(&row[:his])
        verb, path, body = instance_exec(&row[:back])

        assert_no_difference -> { changes.count } do
          call who, verb, path, body
          expected = path.end_with?("unificacao") ? %w[ gate_required forbidden_presence ] : [ code ]
          assert_includes expected, response.parsed_body.dig("error", "code"), response.body
          assert_match(/proposals\.propose/, response.parsed_body.dig("error", "message")) unless path.end_with?("unificacao") && who == :unattended
        end

        call who, :post, "/revisao/propostas", row[:instead]
        assert_response :created, response.body
        proposal = Proposal.pending.find_by!(code: response.parsed_body.dig("data", "code"))
        assert_equal [ row[:instead][:kind], row[:instead][:target], who.to_s ], [ proposal.kind, proposal.target&.code, proposal.events.sole.presence ]
        assert_includes ReviewQueue.new.items.map(&:code), proposal.code

        call who, :post, "/revisao/propostas", row[:instead]
        assert_response :ok
        assert_equal [ proposal.code, false ], response.parsed_body["data"].values_at("code", "newly_proposed"), "the same proposal again finds the open one"
      end
    end

    test "lets a relay of the owner's words do it: #{name}" do
      instance_exec(&row[:his])
      verb, path, body = instance_exec(&row[:back])
      call :relay, verb, path, { **body, quote: "ok" }

      assert_response :success, response.body
    end
  end

  test "closes on another signal the task whose close the owner undid" do
    REFUSED.each_key do |who|
      Task.transaction do
        closed_by_agent.then { |event| acting_as(:owner) { event.undo } }
        call who, :post, "/tarefas/TASK-0901/conclusao", MEETING

        assert_response :success, response.body
        assert_predicate tasks(:forno).reload, :closed?
        raise ActiveRecord::Rollback
      end
    end
  end

  test "undoes several events together or none, and says which is the owner's" do
    acting_as(:agent) { 2.times { tasks(:forno).add_note("nota #{it}", **PROVENANCE) } }
    acting_as(:owner) { tasks(:cardapio).add_note("nota do dono") }
    first, second, his = Event.where(action: "task_noted").order(:id).to_a

    REFUSED.each do |who, code|
      assert_no_difference -> { changes.count } do
        call who, :post, "/eventos/#{second.id}/desfazer", { together: [ first.id.to_s, his.id.to_s ] }
      end
      assert_equal code, response.parsed_body.dig("error", "code")
      assert_match "nada foi desfeito: TASK-0908 (evento #{his.id}).", response.parsed_body.dig("error", "message")
    end

    acting_as(:owner) { tasks(:centeio).add_note("outra do dono") }
    other = Event.maximum(:id)
    call :agent, :post, "/eventos/#{second.id}/desfazer", { together: [ his.id.to_s, other.to_s ] }
    assert_match "nada foi desfeito: TASK-0908 (evento #{his.id}) e TASK-0905 (evento #{other}).", response.parsed_body.dig("error", "message")

    call :agent, :post, "/eventos/#{second.id}/desfazer", { together: [ first.id.to_s ] }
    assert_response :success
    assert_equal [ true, true, false ], [ first, second, his ].map(&:undone?)
  end

  test "leaves the undo that only withdraws a consent open to anyone, but for what protects him" do
    REFUSED.each_key do |who|
      door = DoorSetting.find_or_initialize_by(door: "exports")
      acting_as(:owner) { door.turn_on }
      call who, :post, "/eventos/#{Event.maximum(:id)}/desfazer", {}

      assert_response :success, response.body
      assert_not door.reload.enabled
      back_on = Event.where(action: "door_setting_disabled").maximum(:id)
      call who, :post, "/eventos/#{back_on}/desfazer", {}
      assert_equal REFUSED[who], response.parsed_body.dig("error", "code"), "and never opens it again"
    end
    assert_equal %w[ backup ], DoorSetting.doors.select { DoorSetting.new(door: it).protects? }
  end

  test "proposes only what an agent may, each refusal saying why" do
    { { kind: "mudar-prazo", summary: "x" } => "kind", { kind: "framework", summary: "x" } => "kind", { kind: "outro" } => "summary",
      { kind: "fechar-acao", summary: "x", target: "PROJ-91" } => "target", { kind: "unificar-acao", summary: "x", target: "TASK-0901" } => "into",
      { kind: "outro", summary: "x" * 501 } => "summary" }.each do |body, field|
      call :agent, :post, "/revisao/propostas", body
      assert_equal field, response.parsed_body.dig("error", "field"), response.body
    end

    call :agent, :post, "/revisao/propostas", { kind: "outro", summary: "Trocar\u2028a\u0085lenha", prov: nil, source: nil }.compact
    assert_response :created
    call :relay, :post, "/revisao/propostas", { kind: "outro", summary: "x", quote: "propõe aí" }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code"), "the owner decides, he does not propose"
  end

  private
    # A token's own row is no change of the domain's.
    def changes = Event.where.not(eventable_type: "AccessToken")

    def closed_by_agent
      task = Task.find_by_code!("TASK-0901")
      acting_as(:agent) { task.close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
      task.events.where(action: "task_closed").last
    end

    def call(who, verb, path, body)
      body = { **PROVENANCE, **body } unless who == :relay
      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(who)) do
        process verb, "#{path}.json", params: body.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end
end
