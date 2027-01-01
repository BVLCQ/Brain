require "test_helper"
require_relative "../import/import_test_helper"

# What the owner did to a record × how an agent alone gives its title again (D-11, #70; Autonomy::TitleWord). Each
# cell says what happens: `o` opens (or renames), `p` is put to him as a proposal, `r` is refused, and `d` is the
# check for duplicates, which is about a task still open or closed this month, or an opportunity still open, and not
# about his word. An opportunity's `d` is followed by what it gets once its candidates are named as others (P4-19): `dr`
# is refused still, by his word. Only `o` writes a record. The `o` cells hold ordinary work open, `p` and `r` hold his word. The
# agent alone and the unattended run answer alike, on the JSON face; a relay with his words opens wherever the record
# is a new one or takes the title.
module TitleEndedMatrix
  extend ActiveSupport::Concern
  include OwnerWordMatrix, TaskTestHelper

  WAYS = %i[ same new_pull other_title loose_source open_then_rename rename_the_ended after_his_yes a_month_later ].freeze
  TITLE = "Comprar o toldo"
  AGAIN = "comprar o TOLDO."
  OTHER = "Zebra provisória"

  # How each type opens a record under a title, and how one takes another.
  KINDS = {
    task: { open: "actions.open", rename: "actions.update", key: :id, more: {} },
    opportunity: { open: "opportunities.add", rename: "opportunities.rename", key: :code, more: { area: "producao" } },
    process: { open: "processes.add", rename: "processes.update", key: :code, more: { area: "producao" } },
    deliverable: { open: "plan.add_deliverable", rename: "plan.revise_deliverable", key: :id, more: { project_id: "PROJ-91" } },
    decision: { open: "decisions.add", rename: nil, key: nil, more: { decided_by: [ "eu" ] } },
    win: { open: "deliveries.record", rename: "deliveries.revise", key: :id, more: {} }
  }.freeze

  class_methods do
    def holds_titles(kind, rows)
      rows.each do |name, (cells, his)|
        test "#{kind}, #{name}: #{cells}" do
          # `-` is a way the type does not have. Nobody adds or edits a deliverable while the owner is away.
          ways, voices = WAYS.zip(cells.split).reject { |_, cell| cell == "-" }.to_h, (kind == :deliverable ? %i[ agent ] : %i[ agent unattended ])
          assert_equal ways.transform_values { |cell| voices.index_with { cell } }, ways.to_h { |way, _| [ way, voices.index_with { |who| cell(kind, his, way, who) } ] }
          (%i[ same open_then_rename ] & ways.keys).each { |way| assert_includes %w[ o d do ], cell(kind, his, way, :relay), "a relay, #{way}" }
        end
      end
    end
  end

  private
    def cell(kind, his, way, who)
      apart do
        @kind, @who, @said = KINDS.fetch(kind), who, nil
        @source = pull("dia 1")
        @ended = instance_exec(&his)
        answer = try(way)
        answer == "d" && @kind == KINDS[:opportunity] ? "d#{named_as_others}" : answer
      end
    ensure
      travel_back
    end

    def try(way)
      case way
      in :same then open_as AGAIN
      in :new_pull then open_as AGAIN, source: pull("dia 2")
      in :other_title then open_as OTHER
      in :loose_source then open_as AGAIN, source: "conversa"
      in :open_then_rename
        open_as OTHER
        rename @kind[:key] => newest.code, title: AGAIN
      in :rename_the_ended then rename @kind[:key] => @ended.code, title: OTHER
      in :after_his_yes
        first = open_as(AGAIN)
        asked = proposal_of(first) unless first == "o"
        return first unless asked

        acting_as(:owner) { asked.accept }
        open_as AGAIN
      in :a_month_later
        travel 40.days
        open_as AGAIN, source: pull("dia 40")
      end
    end

    def open_as(title, source: @source, **judged)
      outcome @kind[:open], { **@kind[:more], title:, prov: "observado", source:, **judged }
    end

    # The same opportunity again, with every candidate of its refusal named as another idea.
    def named_as_others
      outcome @kind[:open], @asked.merge(not_duplicate_of: @said.dig("error", "candidates").pluck("code"))
    end

    def rename(params) = outcome(@kind[:rename], params)

    # What the command did, and that it wrote no record unless it opened one.
    def outcome(command, params)
      before, @asked = [ model.count, model.pluck(:title).sort ], params
      call @who, command, (@who == :relay ? { **params.except(:prov, :source), quote: "ok" } : params)
      @said = response.parsed_body
      return "o" if @said["ok"] && !@said.dig("data", "proposal")

      assert_equal before, [ model.count, model.pluck(:title).sort ], command
      @said["ok"] ? "p" : { "gate_required" => "r", "forbidden_presence" => "r", "validation" => "r", "duplicate_suspected" => "d" }.fetch(@said.dig("error", "code")) { @said.to_s }
    end

    # The proposal the command made, or the one its refusal tells the agent to make, word for word; nil once he refused it.
    def proposal_of(outcome)
      return Proposal.find_by!(code: @said.dig("data", "proposal")) if outcome == "p"

      summary = @said.dig("error", "message")[/summary "(.*?)"/, 1] or return
      call :agent, "proposals.propose", { kind: "outro", summary: }
      Proposal.find_by(code: response.parsed_body.dig("data", "proposal", "code") || response.parsed_body.dig("data", "code"))
    end

    def model
      { "actions.open" => Task, "opportunities.add" => Opportunities::Opportunity, "processes.add" => Processes::Process, "plan.add_deliverable" => Deliverable,
        "decisions.add" => Decision, "deliveries.record" => Win }.fetch(@kind[:open])
    end

    def newest = model.order(:id).last

    def pull(text) = by_agent { Original.snapshot(key: "slack-obra", content: text, source: "slack") }.code

    def made(title = TITLE, source: @source, by: :agent)
      acting_as(by) do
        provenance = by == :agent ? { prov: "observado", source: } : {}
        case model.name
        when "Task" then Task.open(title:, not_duplicate_of: Task.all.to_a, **provenance)
        when "Deliverable" then projects(:reforma).add_deliverable(title:, **provenance)
        when "Decision" then Decision.make(title:, decided_by: [ "eu" ], **provenance)
        when "Win" then Win.record(title:, **provenance)
        else model.add(title:, area: "producao", **provenance)
        end
      end
    end

    # Two of one title, and he ended the second.
    def twice(&) = Array.new(2) { made }.last.tap { own(it, &) }
    def sibling(record) = model.where(title: TITLE).where.not(id: record.id).sole

    # Each dropped as a duplicate of the next, and the last of the first.
    def ring(*tasks)
      tasks.each_with_index { |task, index| own(task) { it.drop(reason: "igual", duplicate_of: tasks[(index + 1) % tasks.size]) } }.first
    end

    def own(record = made, &) = record.tap { acting_as(:owner) { yield record } }

    # He ended it, an agent asked for it again, and he answered.
    def asked(record, &)
      who, @who = @who, :agent
      proposal_of(open_as(AGAIN)).then { |proposal| acting_as(:owner) { yield proposal } }
      @who = who
      record
    end
end

class TitleEndedMatrixTest < ActionDispatch::IntegrationTest
  include McpCalls, TitleEndedMatrix

  setup :let_agents_bring_all

  setup do
    acting_as(:owner) { %w[ processes opportunities ].each { Extension.turn_on(it) } }
    @kind = KINDS[:task]
  end

  DROP = ->(record) { record.drop(reason: "não") }
  DISCARD = ->(record) { record.change_status("descartada", reason: "não") }
  RETIRE = ->(record) { record.retire(reason: "não") }
  FINISH = ->(record) { record.close }
  CANCEL = ->(record) { record.mark("cancelado") }
  SUPERSEDE = ->(record) { record.supersede(reason: "mudou") }
  SAME = Struct.new(:verdict) { def available? = true; def same_task?(*) = verdict }.new(
    Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "x", model: "m", input_tokens: nil, output_tokens: nil))

  #                                        same pull other loose rename ended yes month
  holds_titles :task,
    "he dropped it" =>                     [ "p p o p r r o p", -> { own(&DROP) } ],
    "he dropped it as a duplicate" =>      [ "p p o p r r o p", -> { own { it.drop(reason: "igual", duplicate_of: "TASK-0904") } } ],
    "he dropped two, each as the other" => [ "p p o p r r o p", -> { ring(made, made("Lona nova")) } ],
    "he dropped three in a ring" =>        [ "p p o p r r o p", -> { ring(made, made("Lona nova"), made("Mastro da feira")) } ],
    "he merged it into an open one" =>     [ "p p o p r r o p", -> { own { it.merge(into: "TASK-0904") } } ],
    "he merged it into one now done" =>    [ "o o o o o r o o", -> { own { it.merge(into: "TASK-0904"); Task.find_by!(code: "TASK-0904").close } } ],
    "he closed it as done" =>              [ "p d o d o o o o", -> { own(&FINISH) } ],
    "he accepted, then closed the new" =>  [ "p d o d o o o o", -> { asked(own(&FINISH)) { it.accept }.then { own(made, &FINISH) } } ],
    "he closed it, from a loose source" => [ "d d o d o o d o", -> { own(made(source: "conversa"), &FINISH) } ],
    "he dropped two of that title" =>      [ "p p o p r r o p", -> { Array.new(2) { made }.each { own(it, &DROP) }.last } ],
    "he refused the proposal" =>           [ "r r o r r r r r", -> { asked(own(&DROP)) { it.reject(reason: "não") } } ],
    "he accepted the proposal" =>          [ "o o o o o r o o", -> { asked(own(&DROP)) { it.accept } } ],
    "he accepted, then dropped it again" => [ "p p o p r r o p", -> { asked(own(&DROP)) { it.accept }.then { own(made, &DROP) } } ],
    "an agent merged it, not he" =>        [ "o o o o o o o o", -> { made.tap { |task| by_agent { task.merge_or_propose(into: "TASK-0903", decider: SAME, **PROVENANCE.symbolize_keys) } } } ],
    "an agent dropped it as a duplicate" => [ "o o o o o o o o", -> { made.tap { |task| by_agent { task.drop(reason: "igual", duplicate_of: "TASK-0904", verdict: SAME.verdict, **PROVENANCE.symbolize_keys) } } } ],
    "he opened it again himself" =>        [ "d d o d o r d d", -> { own(&DROP).tap { made(by: :owner) } } ],
    "a relay of his opened it again" =>    [ "d d o d o r d d", -> { own(&DROP).tap { made(by: :relay) } } ],
    "he dropped one of two that lived" =>  [ "d d o d o r d d", -> { twice(&DROP) } ],
    "the other one was done since" =>      [ "d d o d o r d o", -> { twice(&DROP).tap { |it| by_agent { sibling(it).close(evidence: evidences(:forno_conferido), **PROVENANCE.symbolize_keys) } } } ],
    "the other one was done before" =>     [ "p p o p r r o p", -> { twice { |it| acting_as(:system) { sibling(it).close }; DROP.(it) } } ],
    "he brought it back" =>                [ "d d o d o o d d", -> { own { DROP.(it); it.reopen(reason: "sim") } } ],
    "he opened it again and dropped it" => [ "p p o p r r o p", -> { own(&DROP).tap { own(made(by: :owner), &DROP) } } ],
    "nobody's word of his dropped it" =>   [ "o o o o o o o o", -> { made.tap { |task| acting_as(:system) { DROP.(task) } } } ]

  holds_titles :opportunity,
    "he discarded it" =>                   [ "r r o r r r o r", -> { own(&DISCARD) } ],
    "one of another area has it" =>        [ "dr dr o dr r r dr dr", -> { acting_as(:owner) { Opportunities::Opportunity.add(title: TITLE, area: "atendimento") }.then { own(&DISCARD) } } ],
    "he added one for another area" =>     [ "dr dr o dr r r dr dr", -> { own(&DISCARD).tap { acting_as(:owner) { Opportunities::Opportunity.add(title: TITLE, area: "atendimento") } } } ],
    "he discarded the one of another area" => [ "o o o o o r o o", -> { own(acting_as(:owner) { Opportunities::Opportunity.add(title: TITLE, area: "atendimento") }, &DISCARD) } ],
    "he recorded it as discarded" =>       [ "r r o r r r o r", -> { acting_as(:owner) { model.add(title: TITLE, area: "producao", status: "descartada", reason: "não") } } ],
    "he delivered it" =>                   [ "o o o o o o o o", -> { own { it.change_status("entregue") } } ],
    "he discarded two of that title" =>    [ "r r o r r r o r", -> { Array.new(2) { made }.each { own(it, &DISCARD) }.last } ],
    "he refused the proposal" =>           [ "r r o r r r r r", -> { asked(own(&DISCARD)) { it.reject(reason: "não") } } ],
    "he accepted the proposal" =>          [ "o o o o o r o o", -> { asked(own(&DISCARD)) { it.accept } } ],
    "he accepted, then discarded it again" => [ "r r o r r r o r", -> { asked(own(&DISCARD)) { it.accept }.then { own(made, &DISCARD) } } ],
    "he added it again himself" =>         [ "do do o do o r do do", -> { own(&DISCARD).tap { made(by: :owner) } } ],
    "he discarded one of two that lived" => [ "do do o do o r do do", -> { twice(&DISCARD) } ],
    "he had delivered the other before" => [ "r r o r r r o r", -> { twice { |it| sibling(it).change_status("entregue"); DISCARD.(it) } } ],
    "he brought it back" =>                [ "do do o do o o do do", -> { own { DISCARD.(it); it.change_status("ideia") } } ]

  holds_titles :process,
    "he retired it" =>                     [ "r r o r r r o r", -> { own(&RETIRE) } ],
    "one of another area runs it" =>       [ "r r o r r r o r", -> { acting_as(:owner) { Processes::Process.add(title: TITLE, area: "atendimento") }.then { own(&RETIRE) } } ],
    "he added one for another area" =>     [ "r r o r r r o r", -> { own(&RETIRE).tap { acting_as(:owner) { Processes::Process.add(title: TITLE, area: "atendimento") } } } ],
    "he retired the one of another area" => [ "o o o o o r o o", -> { own(acting_as(:owner) { Processes::Process.add(title: TITLE, area: "atendimento") }, &RETIRE) } ],
    "he refused the proposal" =>           [ "r r o r r r r r", -> { asked(own(&RETIRE)) { it.reject(reason: "não") } } ],
    "he accepted the proposal" =>          [ "o o o o o r o o", -> { asked(own(&RETIRE)) { it.accept } } ],
    "he accepted, then retired it again" => [ "r r o r r r o r", -> { asked(own(&RETIRE)) { it.accept }.then { own(made, &RETIRE) } } ],
    "he added it again himself" =>         [ "o o o o o r o o", -> { own(&RETIRE).tap { made(by: :owner) } } ],
    "he retired one of two that lived" =>  [ "o o o o o r o o", -> { twice(&RETIRE) } ],
    "he brought it back" =>                [ "o o o o o o o o", -> { own { RETIRE.(it); it.reinstate } } ]

  holds_titles :deliverable,
    "he cancelled it" =>                   [ "r r o r r r o r", -> { own(&CANCEL) } ],
    "he cancelled one of another project" => [ "o o o o o - o o", -> { own(acting_as(:owner) { projects(:cardapio_natal).add_deliverable(title: TITLE) }, &CANCEL) } ],
    "he cancelled one of two that lived" => [ "o o o o o r o o", -> { twice(&CANCEL) } ],
    "he marked it done" =>                 [ "o o o o o o o o", -> { own { it.mark("feito") } } ],
    "he refused the proposal" =>           [ "r r o r r r r r", -> { asked(own(&CANCEL)) { it.reject(reason: "não") } } ],
    "he accepted the proposal" =>          [ "o o o o o r o o", -> { asked(own(&CANCEL)) { it.accept } } ],
    "he added it again himself" =>         [ "o o o o o r o o", -> { own(&CANCEL).tap { made(by: :owner) } } ],
    "an agent cancelled it" =>             [ "o o o o o o o o", -> { made.tap { |it| by_agent { it.mark("cancelado", **PROVENANCE.symbolize_keys) } } } ]

  holds_titles :decision,
    "he took it out of force" =>           [ "r r o r - - o r", -> { own(&SUPERSEDE) } ],
    "one of a project stands beside it" => [ "r r o r - - o r", -> { acting_as(:owner) { Decision.make(title: TITLE, decided_by: [ "eu" ], project: "PROJ-91") }.then { own(&SUPERSEDE) } } ],
    "he refused the proposal" =>           [ "r r o r - - r r", -> { asked(own(&SUPERSEDE)) { it.reject(reason: "não") } } ],
    "he accepted the proposal" =>          [ "o o o o - - o o", -> { asked(own(&SUPERSEDE)) { it.accept } } ],
    "he made it again himself" =>          [ "o o o o - - o o", -> { own(&SUPERSEDE).tap { made(by: :owner) } } ],
    "he took out one of two in force" =>   [ "o o o o - - o o", -> { twice(&SUPERSEDE) } ],
    "he took out one of a project" =>      [ "o o o o - - o o", -> { own(acting_as(:owner) { Decision.make(title: TITLE, decided_by: [ "eu" ], project: "PROJ-91") }, &SUPERSEDE) } ],
    "an agent took it out of force" =>     [ "o o o o - - o o", -> { made.tap { |it| by_agent { it.supersede(reason: "mudou", **PROVENANCE.symbolize_keys) } } } ]

  holds_titles :win,
    "he took it out" =>                    [ "r r o r r - o r", -> { own(&:withdraw) } ],
    "he refused the proposal" =>           [ "r r o r r - r r", -> { asked(own(&:withdraw)) { it.reject(reason: "não") } } ],
    "he accepted the proposal" =>          [ "o o o o o - o o", -> { asked(own(&:withdraw)) { it.accept } } ],
    "he recorded it again himself" =>      [ "o o o o o - o o", -> { own(&:withdraw).tap { made(by: :owner) } } ],
    "he took out one of two" =>            [ "o o o o o - o o", -> { twice(&:withdraw) } ],
    "he accepted, then took it out again" => [ "r r o r r - o r", -> { asked(own(&:withdraw)) { it.accept }.then { own(made, &:withdraw) } } ],
    "one of another ref lives" =>          [ "r r o r r - o r", -> { acting_as(:owner) { Win.record(title: TITLE, ref: projects(:cardapio_natal)) }.then { own(&:withdraw) } } ],
    "he recorded one for another ref" =>   [ "r r o r r - o r", -> { own(&:withdraw).tap { acting_as(:owner) { Win.record(title: TITLE, ref: projects(:cardapio_natal)) } } } ],
    "he took out the one of a ref" =>      [ "o o o o o - o o", -> { own(acting_as(:owner) { Win.record(title: TITLE, ref: projects(:cardapio_natal)) }, &:withdraw) } ]

  test "takes his yes to a title for one record, and asks again for the next" do
    { opportunity: DISCARD, process: RETIRE, decision: SUPERSEDE, win: ->(record) { record.withdraw } }.each do |kind, stop|
      @kind, @who, @source = KINDS.fetch(kind), :agent, pull("dia 1")
      asked(own(&stop)) { it.accept }

      assert_equal "o", open_as(AGAIN)
      # His yes was for one: whoever comes second asks him again, while the one it let through still holds the title. An
      # opportunity's twin is asked about first (P4-19), and to say that it is another idea is no yes of his.
      assert_equal "d", open_as(AGAIN) if kind == :opportunity
      judged = kind == :opportunity ? { not_duplicate_of: [ newest.code ] } : {}
      assert_equal "r", open_as(AGAIN, **judged), kind
      assert_equal "r", open_as(AGAIN, **judged), kind

      if kind.in?(%i[ opportunity process ])
        acting_as(:system) { newest.update_columns(status: kind == :process ? "aposentado" : "descartada") }
        assert_equal "r", open_as(AGAIN), kind
      end
    end
  end

  test "opens the other tasks of the same meeting, and names the one he dropped" do
    dropped = own(made(source: "SRC-0901"), &DROP)
    made("Comprar o toldo verde", source: "SRC-0901").then { |task| acting_as(:system) { DROP.(task) } } # nobody's word of his
    [ [ "Marcar o dentista", "SRC-0901" ], [ "Comprar o toldo azul", "SRC-0902" ] ].each do |title, source|
      call :agent, "actions.open", { title:, source: }
      assert_match(/descartou #{dropped.code}/, response.parsed_body["warnings"].sole)
    end
    call :agent, "actions.open", { title: "Trocar a lâmpada", source: "SRC-0902" }
    assert_nil response.parsed_body["warnings"]
  end

  test "asks him one thing, whatever the source, and tells the agent, by MCP too" do
    dropped = own(made(source: "SRC-0901"), &DROP)
    answers = %w[ SRC-0901 SRC-0902 ].map { |source| mcp_call("brain_tasks", { action: "open", params: { title: AGAIN, prov: "observado", source: } }, token: mcp_token(:write)).first }

    assert_equal [ dropped.code ], answers.map { it.dig("data", "dropped") }.uniq
    proposal = Proposal.find_by!(code: answers.map { it.dig("data", "proposal") }.uniq.sole)
    assert_equal [ dropped, "Trazer de volta o que você encerrou em #{dropped.code}: #{AGAIN}", nil ], [ proposal.target, proposal.summary, proposal.evidence ]
  end

  test "keeps the title from a merge and from the undo of an agent's own rename" do
    other = made(OTHER, source: "SRC-0902").tap { |task| by_agent { task.edit(title: TITLE, **PROVENANCE.symbolize_keys); task.edit(title: "Lona", **PROVENANCE.symbolize_keys) } }
    own(made(source: "SRC-0901"), &DROP)

    assert_raises(Brain::Error::GateRequired) { by_agent { other.events.order(:id).last.undo(**PROVENANCE.symbolize_keys) } }
    merge = -> { by_agent { other.merge_or_propose(into: "TASK-0903", title: AGAIN, decider: SAME, **PROVENANCE.symbolize_keys) } }
    asked = assert_raises(Brain::Error::GateRequired) { apart { merge.() } }.message[/summary "(.*?)"/, 1]
    by_agent { Proposal.propose(kind: "outro", summary: asked, **PROVENANCE.symbolize_keys) }.then { |proposal| acting_as(:owner) { proposal.accept } }
    merge.()
    assert_equal AGAIN, Task.find_by!(code: "TASK-0903").title
  end

  test "takes the very scores he said yes to, once, in the place of the ones he confirmed" do
    opportunity = opportunities_opportunities(:encomendas).tap { |it| acting_as(:owner) { it.rate(impact: 2, confidence: 2, ease: 2) } }
    score = ->(ease) { call :agent, "opportunities.score", { code: "OPP-0091", impact: 5, confidence: 4, ease:, reason: "pediram" }; @said = response.parsed_body }
    score.(3)
    acting_as(:owner) { proposal_of("r").accept }

    assert_equal "gate_required", score.(5).dig("error", "code")
    assert score.(3)["ok"], @said
    acting_as(:owner) { opportunity.reload.rate(impact: 2, confidence: 2, ease: 2) }
    assert_equal "gate_required", score.(3).dig("error", "code")
  end
end

# The same, for what he had ended in Brain 2, through a real import.
class TitleEndedInBrain2Test < ActionDispatch::IntegrationTest
  include ImportTestHelper
  include TitleEndedMatrix

  setup :let_agents_bring_all

  setup do
    data = { "title" => TitleEndedMatrix::TITLE, "area" => "producao" }
    import instance([ owner_added(1), event(2, "area.added", id: "producao", data: { "name" => "Produção" }),
      event(3, "action.opened", id: "TASK-0001", by: "agent", data: { "title" => TitleEndedMatrix::TITLE, "owner" => "voce" }), event(4, "action.dropped", id: "TASK-0001", data: { "reason" => "não" }),
      event(5, "process.added", id: "PROC-0001", by: "agent", data:), event(6, "process.retired", id: "PROC-0001", data: { "reason" => "fim" }),
      event(7, "opportunity.added", id: "OPP-0001", by: "agent", data:), event(8, "opportunity.status", id: "OPP-0001", data: { "status" => "descartada", "reason" => "não" }),
      event(9, "decision.made", id: "DEC-0001", by: "agent", data: { "title" => TitleEndedMatrix::TITLE, "decided_by" => [ "voce" ] }),
      event(10, "decision.made", id: "DEC-0002", data: { "title" => "Conferir a farinha", "decided_by" => [ "voce" ], "supersedes" => "DEC-0001" }),
      event(11, "person.added", id: "marina-demo", data: { "name" => "Marina (demo)" }),
      event(12, "person.added", id: "sonia-demo", by: "agent", data: { "name" => "Sonia (demo)", "role" => "padeira", "aliases" => [ "So" ] }),
      event(13, "person.merged", id: "sonia-demo", data: { "into" => "marina-demo" }),
      event(14, "opportunity.added", id: "OPP-0002", data: { "title" => "Vender o bolo inteiro", "area" => "producao" }),
      event(15, "opportunity.promoted", id: "OPP-0002", data: { "level" => "goal", "goal" => "GOAL-1" }) ])
    acting_as(:owner) { %w[ processes opportunities ].each { |name| Extension.turn_on(name) unless Extension.find_by(name:)&.enabled? } }
  end

  holds_titles :task, "he dropped it in Brain 2" => [ "p p o p r r o p", -> { Task.find_by!(code: "TASK-0001") } ]
  holds_titles :opportunity, "he discarded it in Brain 2" => [ "r r o r r r o r", -> { Opportunities::Opportunity.find_by!(code: "OPP-0001") } ]
  holds_titles :process, "he retired it in Brain 2" => [ "r r o r r r o r", -> { Processes::Process.find_by!(code: "PROC-0001") } ]
  holds_titles :decision, "he replaced it in Brain 2" => [ "r r o r - - o r", -> { Decision.find_by!(code: "DEC-0001") } ]

  # A Brain 2 event that changed a second record, read on the record it changed (D-11, #70): what he decided by the
  # decision that replaced one, by a merge on the one who went, and by a promotion's aim, nobody else takes back.
  test "the supersede Brain 2 wrote on the new decision holds the old one, for agent and unattended" do
    old = Decision.find_by!(code: "DEC-0001")

    assert old.superseded?, "the import keeps the chain"
    assert_equal "DEC-0002", old.superseded_by.code

    [ :agent, :unattended ].each do |who|
      assert_raises(Brain::Error) { acting_as(who) { old.reinstate(reason: "de volta", **PROVENANCE.symbolize_keys) } }
      assert old.reload.superseded?
    end
    acting_as(:owner) { old.superseded_by.reload }
    assert old.reload.superseded?
  end

  test "the names and the role Brain 2's merge brought hold on the survivor, for agent and unattended" do
    marina = Person.find_by!(slug: "marina-demo")
    names = [ "So", "Sonia (demo)", "sonia-demo" ]

    assert_equal names, marina.aliases.order(:name).pluck(:name)
    assert_equal "padeira", marina.role

    [ :agent, :unattended ].each do |who|
      error = assert_raises(Brain::Error) { acting_as(who) { marina.revise(role: "", **PROVENANCE.symbolize_keys) } }
      assert_match(/Marina \(demo\)/, error.message)
      assert_equal "padeira", marina.reload.role

      error = assert_raises(Brain::Error) { acting_as(who) { marina.revise(aliases: [ "Sonia (demo)", "sonia-demo" ], **PROVENANCE.symbolize_keys) } }
      assert_match(/So/, error.message)
    end
    assert_equal names, marina.aliases.reload.order(:name).pluck(:name)
    acting_as(:owner) { marina.revise(role: "") }
    assert_nil marina.reload.role
  end

  test "the aim Brain 2's promotion gave the opportunity holds, for agent and unattended" do
    opportunity = Opportunities::Opportunity.find_by!(code: "OPP-0002")

    assert_equal "GOAL-1", opportunity.goal_code
    [ :agent, :unattended ].each do |who|
      assert_raises(Brain::Error) { acting_as(who) { opportunity.revise(goal: "", **PROVENANCE.symbolize_keys) } }
      assert_equal "GOAL-1", opportunity.reload.goal_code
    end
    acting_as(:owner) { opportunity.revise(goal: "") }
    assert_nil opportunity.reload.goal_code
  end
end
