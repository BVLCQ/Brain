require "test_helper"

# His yes is to one field (D-11, #70): before proposing and again at accept, the change is worked out in a save that is
# rolled back; one that would move any field besides the one he read is refused, and the refusal says which. A change
# whose record no longer loads is out of use where it is, and nothing of the queue stops.
class AcceptWholeChangeTest < ActionDispatch::IntegrationTest
  include TaskTestHelper
  CALLERS = { agent: { client_id: "claude-code", scopes: %w[ read write ] } }.freeze
  PROVENANCE = { prov: "observado", source: "SRC-0001" }.freeze
  URLS = %w[ https://a.example/1 https://a.example/2 ].freeze

  # What he decided × the change that puts it back × the fields besides its own that the change would move.
  CELLS = {
    "the title" => [ -> { task.edit(title: "Forno novo") }, "title", -> { @was[:title] }, [] ],
    "the priority" => [ -> { task.edit(priority: "baixa") }, "priority", -> { @was[:priority] }, [] ],
    "the effort" => [ -> { task.edit(effort: task.effort_minutes == 45 ? 60 : 45) }, "effort", -> { @was[:effort] }, [] ],
    "the link" => [ -> { task.edit(link: URLS.last) }, "link", -> { @was[:link] }, [] ],
    "the list, on his own task" => [ -> { task.edit(list: "waiting") }, "list", "mine", [] ],
    "the list, of one caio-demo owns" => [ -> { task.edit(list: "waiting", owner: "caio-demo") }, "list", "mine", %w[owner] ],
    "the project, with nothing hanging on it" => [ -> { task.edit(project: @was[:project] == "PROJ-92" ? "PROJ-91" : "PROJ-92") }, "project", -> { @was[:project] }, [] ],
    "the project, with the deliverable he chose" => [ -> {
        was = @was[:project]
        target = was == "PROJ-92" ? "PROJ-91" : "PROJ-92"
        task.edit(project: target, deliverable: (target == "PROJ-92" ? "PROJ-92.2" : "PROJ-91.2"))
      }, "project", -> { @was[:project] }, %w[deliverable] ],
    "the deliverable, of the same project" => [ -> {
        old = task.deliverable&.code
        task.edit(deliverable: old == "PROJ-91.2" ? "PROJ-91.3" : "PROJ-91.2")
        @was[:deliverable] = old.to_s
      }, "deliverable", -> { @was[:deliverable] }, [] ],
    "a person involved" => [ -> { task.involve("marina-demo").then { task.uninvolve("marina-demo") } }, "person", "marina-demo", [] ],
    "a blocker" => [ -> { task.add_blocker(Task.find_by_code!("TASK-0902")).then { task.remove_blocker(Task.find_by_code!("TASK-0902")) } }, "blocked_by", "TASK-0902", [] ],
    "a note" => [ -> { task.add_note("conferir o alvará").then { task.remove_note(task.notes.order(:id).last) } }, "note", "conferir o alvará", [] ],
    "the deliverable's state" => [ -> { deliverable.mark("feito", on: "2026-11-01").then { deliverable.mark("em-andamento") } }, "state", "feito", %w[done_on] ],
    "the win's result" => [ -> { win.revise(result: "Contrato assinado cedo") }, "result", -> { @was[:result] }, [] ],
    "the win's impact" => [ -> { win.revise(impact: "Menos retrabalho") }, "impact", -> { @was[:impact] }, [] ],
    "the win's ref" => [ -> {
        old = win.ref&.code
        win.revise(ref: old == "TASK-0902" ? "TASK-0901" : "TASK-0902")
        @was[:ref] = old.to_s
      }, "ref", -> { @was[:ref] }, [] ],
    "a person's role" => [ -> { painter.revise(role: "padeiro") }, "role", -> { @was[:role] }, [] ],
    "a person's e-mail" => [ -> { painter.revise(email: "contato@example.com") }, "email", -> { @was[:email] }, [] ],
    "a person's other names" => [ -> {
        acting_as(:system) { painter.revise(aliases: %w[Pintor Rolo]) } unless painter.aliases.exists?
        @was[:alias] = painter.aliases.order(:id).limit(1).pick(:name).to_s
        painter.revise(aliases: [])
      }, "aliases", -> { @was[:alias] }, [] ],
    "a process's area" => [ -> { bakery_process.revise(area: "atendimento") }, "area", -> { @was[:area] }, [] ],
    "a process's duration" => [ -> { bakery_process.revise(duration: 60) }, "duration_minutes", -> { @was[:duration] }, [] ],
    "the opportunity's gain" => [ -> { opportunity.revise(gain: "Uma fornada a menos") }, "gain", -> { @was[:gain] }, [] ],
    "the opportunity's problem" => [ -> { opportunity.revise(problem: "O forno atrasa tudo") }, "problem", -> { @was[:problem] }, [] ]
  }.freeze

  setup do
    @was = {
      title: task.title, priority: task.priority, effort: task.effort_minutes, link: task.link, project: task.project&.code.to_s,
      result: win.result, impact: win.impact, role: painter.role, email: painter.email,
      area: bakery_process.area_slug, duration: bakery_process.duration_minutes, gain: opportunity.gain, problem: opportunity.problem
    }
  end

  test "moves the one field he read, for every field of every type the accept can reach" do
    CELLS.each do |name, (his, field, back, drags)|
      apart do
        acting_as(:owner) { instance_exec(&his) }
        his_word = Event.where.not(eventable_type: %w[AccessToken Proposal]).order(:id).select(&:by_owner?).last
        raise Minitest::Assertion, "#{name}: no word of his was recorded" unless his_word
        back = instance_exec(&back) if back.is_a?(Proc)
        change = Proposal::Change.asked(event: his_word.id, field:, value: back.to_s)

        assert change, "#{name}: his word stands against putting it back"
        assert_equal drags.sort, change.extras.sort, name
      end
    end
  end

  test "his yes refused, saying which fields, when the record grew a hanger while the proposal waited" do
    before = task.project&.code.to_s
    target = before == "PROJ-92" ? "PROJ-91" : "PROJ-92"
    hanging = target == "PROJ-92" ? "PROJ-92.2" : "PROJ-91.2"
    acting_as(:owner) { task.edit(project: target) }
    proposal = proposed_at_open("project", before)
    acting_as(:owner) { task.reload.edit(deliverable: hanging) }

    error = assert_raises(Brain::Error::Validation) { accept(proposal) }
    assert_match(/o entregável/, error.message)
    assert_equal target, task.reload.project&.code
    assert_equal hanging, task.reload.deliverable&.code
    assert_predicate proposal.reload, :pending?
  end

  test "one batch makes every change he read, each on its own field, on the same event of his" do
    was = { title: task.title, priority: task.priority }
    acting_as(:owner) { task.edit(title: "Forno novo", priority: "baixa") }
    first = proposed([ :patch, "/tarefas/TASK-0901", { title: was[:title] } ])
    second = proposed([ :patch, "/tarefas/TASK-0901", { priority: was[:priority] } ])
    assert first.change.event.id == second.change.event.id

    result = acting_as(:owner) { Proposal.accept_batch([ first.code, second.code ]) }
    assert_equal %w[aceita aceita], [ first.reload, second.reload ].map(&:status)
    assert_equal was[:title], task.reload.title
    assert_equal was[:priority], task.reload.priority
  end

  test "says a list's value in the owner's words" do
    acting_as(:owner) { task.edit(list: "waiting") }
    proposal = proposed([ :patch, "/tarefas/TASK-0901", { list: "mine" } ])

    assert_match(/Aguardando de outros/, proposal.reload.summary_line.to_s)
    assert_match(/Minhas/, proposal.summary_line.to_s)
    assert_no_match(/“waiting”|“mine”/, proposal.summary_line.to_s)
  end

  test "a change whose record no longer loads is out of use, said so, and can be rejected where it is" do
    proposal = nil
    acting_as(:owner) do
      gone = Event.create!(action: "task_updated", eventable_type: "ZzGone", eventable_id: task.id, occurred_on: Current.today,
        presence: "owner", actor_kind: "owner", prov: "declarado", source: "painel",
        particulars: { "after" => { "title" => "Forno novo" } })
      proposal = Proposal.new(kind: "mudar-decisao", code: "PROP-9001", summary: "Mudança no que saiu", proposed_on: Current.today)
      Proposal.transaction do
        proposal.save or raise Minitest::Assertion, "proposal: #{proposal.errors.full_messages.inspect}"
        proposal.track_event :opened, particulars: { after: { change: { "event" => gone.id, "verb" => "updated", "field" => "title", "value" => @was[:title] } } }
      end
    end

    get dev_session_path
    [ "/", "/tarefas", "/revisao" ].each { |page| get page; assert_response :ok, page }
    get reviews_path(item: proposal.code)
    assert_response :ok
    assert_match(/Fora de uso/, response.body)
    assert_match(/o registro não se lê mais/, response.body)

    error = assert_raises(Brain::Error::Validation) { accept(proposal) }
    assert_match(/não se lê mais/, error.message)
    acting_as(:owner) { proposal.reload.reject(reason: "o tipo saiu") }
    assert_equal "rejeitada", proposal.reload.status
  end

  private
    def task = Task.find_by_code!("TASK-0901")

    def deliverable = deliverables(:precos)

    def win = wins(:farinha)

    def painter = people(:caio_demo)

    def bakery_process = processes_processes(:levain)

    def opportunity = opportunities_opportunities(:encomendas)

    def accept(proposal) = acting_as(:owner) { proposal.reload.accept }

    # What the refusal offers, proposed; or the change built by hand when the open says why it cannot.
    def proposed(try)
      apart { call(*try) }
      params = response.parsed_body.dig("error", "propose")
      raise Minitest::Assertion, "the change is not offered: #{response.parsed_body.dig('error', 'message')}" unless params

      call :post, "/revisao/propostas", { **params.symbolize_keys, evidence: "ele pediu" }
      assert response.parsed_body["ok"], response.body
      Proposal.find_by!(code: response.parsed_body.dig("data", "code"))
    end

    def proposed_at_open(field, value)
      event = task.events.order(:id).select(&:by_owner?).last
      call :post, "/revisao/propostas", { kind: "mudar-decisao", event: event.id, field:, value:, evidence: "ele pediu" }
      assert response.parsed_body["ok"], response.body
      Proposal.find_by!(code: response.parsed_body.dig("data", "code"))
    end

    def call(verb, path, params = {})
      Brain::BearerAuth.with_tokens("t" => CALLERS.fetch(:agent)) do
        process verb, "#{path}.json", params: { **PROVENANCE, **params }.to_json,
          headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end

    def apart(&) = Event.transaction(requires_new: true, joinable: false) { yield; raise ActiveRecord::Rollback }
end
