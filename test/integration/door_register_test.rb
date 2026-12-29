require "test_helper"

# What left by each door, under its facts on Portas (P6-08b, Doors::Register): that door's runs alone, each as it is recorded, with the way to where
# it is undone (spec/06 §2). The doors here answer in one turn, so a row is all there is; those whose yes goes in turns are read through the real sends,
# in DoorRegisterDriveTest and DoorRegisterCalendarTest.
class DoorRegisterTest < ActionDispatch::IntegrationTest
  include McpCalls, QueryCounting, DiskFixtures, ExportFixtures

  setup do
    @agent = Harness.of("claude-code")
    acting_as(:owner) { %w[ google focus ].each { Extension.turn_on(it) } }
    get dev_session_path
  end

  test "lists a door's own runs alone, the newest first, each with how it ended as it is recorded" do
    leave "drive", "drive_file", "outra porta", status: "ok"
    leave "docs", "drive_doc", "nunca respondeu"
    leave "docs", "drive_doc", "recusado", status: "falhou", message: "A resposta não bateu.", report: { "message" => "o Drive recusou" }, denials: [ { "tool" => "Bash" } ]
    leave "docs", "drive_doc", "certo", status: "ok"

    open_door "docs"
    assert_equal %w[ done failed unanswered ], states
    assert_select "[data-door-run=unanswered]", text: /sem resposta.*O agente começou e nunca respondeu: não se sabe o que ele fez/m
    assert_select "[data-door-run=failed]", text: /A resposta não bateu\..*O agente disse:.*o Drive recusou.*1 vez algo que esta porta não libera/m
    assert_select "[data-door-run=done]", text: /pedido por você · levado pelo agente Claude Code · com o seu sim de \d\d\/\d\d\/\d{4} \d\d:\d\d · digest #{Approval.digest("certo").first(12)}…/
    assert_select "[data-door-register] button, [data-door-register] form", count: 0

    open_door "drive"
    assert_equal %w[ done ], states
    open_door "focus"
    assert_equal [], states
    assert_select "[data-register-empty]", text: /Nada saiu por esta porta ainda/
  end

  test "says one is at work only while an agent holds its payload, and only of the last run of it" do
    2.times { leave "docs", "drive_doc", "o mesmo" }
    Run::Lock.hold_kind(Doors::AgentRun.claim_on("docs", Approval.digest("o mesmo"))) { open_door "docs" }
    assert_equal %w[ under_way unanswered ], states
    open_door "docs"
    assert_equal %w[ unanswered unanswered ], states
  end

  test "says that a yes of his came by an agent, and that a run was tried again, however many times" do
    relayed = Current.set(presence: "agent", actor_name: "claude-code", quote: "ok") { Approval.grant(DoorSetting.find_or_create_by!(door: "docs"), via: "mcp", payload: "repassado") }
    leave "docs", "drive_doc", "repassado", as: :relay, approval: relayed, status: "ok"
    3.times { |n| leave "docs", "drive_doc", "vez #{n}", status: "falhou", retry_of: (Doors::Attempt.last if n.positive?) }

    open_door "docs"
    said = css_select("[data-door-run]").map { it.text.squish }
    assert_match(/pedido por você, pelo agente \S.* · com o seu sim de .*, repassado por um agente/, said.last)
    assert_equal [ true, true, false ], said.first(3).map { it.include?("· nova tentativa ·") }
    assert_no_match(/segunda/, response.body)
  end

  test "says that it is not known where nothing tells: the agent, the yes, who asked, the kind and where it is undone" do
    entry = leave("drive", "drive_file", "sem rastro")
    EgressEntry.where(id: entry.id).update_all(harness_id: nil, approval_id: nil, presence: "agent", kind: "de_outra_versao")

    open_door "drive"
    assert_select "[data-door-run]", text: /Algo que este Brain não conhece mais.*por um agente que não se sabe qual · não se sabe qual agente levou · não se sabe com que aprovação/m
    assert_select "[data-no-way]", text: /Não se sabe onde isto se desfaz/
    assert_select "[data-door-register] a", count: 0
  end

  test "shows what the agent said as text, set apart, with nothing of it as markup" do
    leave "docs", "drive_doc", "x", status: "falhou", message: "Não deu.", report: { "message" => "<b>pronto</b>\u2028<script>1</script>" }
    open_door "docs"
    assert_select "[data-agent-said]", text: /<b>pronto<\/b>/
    assert_select "[data-agent-said] b, [data-agent-said] script", count: 0
  end

  test "keeps an address the agent wrote without what may carry a key, in whatever way it is written" do
    said = "veja https://docs.google.com/d/abc?token=segredo1&x=1#h=segredo2 e drive.google.com/f/xyz#segredo3\u2028http://127.0.0.1:9/a?segredo4). Deu certo? Não sei."
    leave "docs", "drive_doc", "x", status: "falhou", message: "Não deu.", report: { "message" => said }
    open_door "docs"
    assert_no_match(/segredo/, response.body)
    assert_select "[data-agent-said]", text: %r{https://docs\.google\.com/d/abc… e drive\.google\.com/f/xyz….*http://127\.0\.0\.1:9/a… Deu certo\? Não sei\.}m
  end

  test "leads each run to the page where it is undone: the export's own" do
    export = self.export
    payload = { "kind" => "drive_doc", "title" => "Fornadas" }
    entry = leave("docs", "drive_doc", payload, status: "ok")
    sent Export::Drive::RUN, "export" => export.id, "approval" => entry.approval_id, "digest" => "x"
    open_door "docs"
    assert_select "[data-door-run] a[href='#{export_path(export.code)}']", text: "Abrir #{export.code}"
  end

  test "goes back by pages of twenty, to the last one, and takes nothing else for an address" do
    entries = 45.times.map { leave "docs", "drive_doc", "n#{it}" }.map(&:id).reverse
    open_door "docs"
    seen = [ shown ]
    while (older = css_select("[data-register-older]").first)
      assert_match(/#door-register\z/, older["href"], "it opens where he was reading")
      get older["href"]
      assert_select "[data-register-newest][href='#{settings_doors_path(porta: "docs", anchor: "door-register")}']"
      seen << shown
    end
    assert_equal [ 20, 20, 5 ], seen.map(&:size)
    assert_equal entries, seen.flatten

    [ "", "0", "-1", "1 OR 1=1", "9" * 40, "x" ].each do |antes|
      open_door "docs", antes: antes
      assert_equal entries.first(20), shown, antes
    end
    get settings_doors_path, params: { porta: "docs", antes: { a: 1 } }
    assert_response :success
    open_door "docs", antes: entries.last
    assert_select "[data-register-empty]", text: /Não há nada mais antigo/
  end

  test "asks as many queries for twenty runs as for two" do
    make = ->(n) { n.times { |i| leave("docs", "drive_doc", "a#{n}#{i}", status: "ok") && leave("docs", "drive_doc", "s#{n}#{i}") } }
    make.(1)
    open_door "docs"
    few = queries_in { open_door "docs" }
    make.(9)
    assert_equal few, queries_in { open_door "docs" }
  end

  test "keeps what left by a door of an extension that is off, or gone, one link away, with no switch" do
    leave "docs", "drive_doc", "semana", status: "ok"
    %w[ padaria_antiga <b>outra</b> ].each { leave it, "drive_file", "velho" }
    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }

    get settings_doors_path
    assert_select "li[data-door=docs]", count: 0
    names = css_select("[data-doors-past] a").to_h { [ it["data-past-door"], it.text.squish ] }
    assert_equal %w[ <b>outra</b> docs padaria_antiga ], names.keys
    assert_equal names.size, names.values.uniq.size, "two that are gone are told apart"
    assert_match(/“padaria_antiga”/, names["padaria_antiga"])
    assert_select "[data-doors-past] a b", count: 0

    { "docs" => /A extensão desta porta está desligada/, "padaria_antiga" => /não está mais aqui/ }.each do |door, said|
      open_door door
      assert_select "[data-door-past]", text: said
      assert_select "#door-detail", text: (door == "docs" ? names[door] : /“padaria_antiga”/)
      assert_select "[data-door-run]", count: 1
      assert_select "[data-command]", count: 0
      assert_no_match(/translation.missing/i, response.body)
    end
    get settings_doors_path(porta: "nunca_existiu")
    assert_select "[data-door-detail=#{DoorSetting::DOORS.first}]"
  end

  test "sends who asks for the backup's copies to its own page" do
    open_door "backup"
    assert_select "[data-backup-register] a[href='#{settings_backup_path}']"
  end

  test "tells an agent nothing of the register by the page: it reads what it already may" do
    leave "docs", "drive_doc", "segredo", status: "falhou", report: { "message" => "palavras do agente" }
    %i[ read write relay unattended ].each do |kind|
      get settings_doors_path(porta: "docs"), headers: mcp_headers(mcp_token(kind)).merge("Accept" => "application/json")
      assert_not_equal 200, response.status, kind.to_s
      assert_no_match(/palavras do agente|#{Approval.digest("segredo").first(12)}/, response.body)
    end
  end

  private
    # A run of the door by the agent, as Doors::AgentRun leaves it: its row, and what it answered when it did.
    def leave(door, kind, payload, as: :owner, approval: :his, status: nil, message: nil, report: {}, denials: [], retry_of: nil)
      setting = DoorSetting.find_by(door:) || DoorSetting.new(door:).tap { it.save!(validate: false) }
      approval = acting_as(:owner) { Approval.grant(setting, via: "ui", payload:) } if approval == :his
      acting_as(as) do
        entry = EgressEntry.record_door_run(door:, kind:, payload_digest: Approval.digest(payload), harness: @agent, tools: [], approval:)
        if status
          Doors::Attempt.create!(door:, kind:, payload_digest: entry.payload_digest, presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, status:, message:,
            harness: @agent, approval:, egress_entry: entry, tools: [], report:, denials:, read_back: {}, retry_of:)
        end
        entry
      end
    end

    def sent(kind, arguments) = Run.create!(kind:, status: "concluido", presence: "owner", actor_kind: "owner", arguments:, created_at: 1.minute.ago)

    def open_door(door, **params)
      get settings_doors_path(porta: door, **params)
      assert_response :success
      assert_select "[data-door-detail=#{door}]"
    end

    def states = css_select("[data-door-run]").map { it["data-door-run"] }
    def shown = css_select("[data-door-run]").map { it["id"][/\d+\z/].to_i }
end
