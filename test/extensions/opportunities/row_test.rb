require "test_helper"

# One opportunity as Brain 2's model.opportunity (`Opportunities::Row`, P4-04b): the ficha the read tools answer, with
# the ICE and its quadrant, the promotion into the plan, and the status history, the notes and the dates read from its
# events — Brain's own and those the import kept from Brain 2 (`v2_opportunity_*`). The documents arrive mapped by the
# caller (DocLink is the Core's), so does the promoted project's progress.
class Opportunities::RowTest < ActiveSupport::TestCase
  test "answers Brain 2's ficha for a recorded opportunity: the ICE, its quadrant, the plan it was promoted into" do
    acting_as(:owner) do
      @opportunity = Opportunities::Opportunity.add(title: "Fornada registrada no quadro", area: "producao", kind: "melhoria-de-processo",
        problem: "o quadro apaga", suggestion: "um caderno de fornadas", prov: "declarado", source: "painel")
      @opportunity.rate(impact: 4, confidence: 3, ease: 3)
      @opportunity.revise(goal: "GOAL-91")
      @opportunity.update!(promoted_level: "project", goal_code: "GOAL-91", project_code: "PROJ-91")
      @opportunity.change_status("em-andamento", reason: "promovida")
    end

    row = Opportunities::Row.new(@opportunity, events: @opportunity.events.order(:id).to_a, progress: projects(:reforma).progress).to_h

    assert_equal %i[ added area by confidence deliverable deliverable_title docs ease evidence evidence_count gain goal goal_title
      hours_saved ice_reason ice_suggested id impact kind kind_label last_activity notes people people_names problem process
      project project_progress project_title promoted prov quadrant score source status status_history suggestion title ],
      row.keys.sort
    assert_equal({ id: "OPP-0001", area: "producao", kind: "melhoria-de-processo", kind_label: "Melhoria de processo", status: "em-andamento",
      impact: 4, confidence: 3, ease: 3, score: 36, ice_suggested: false, quadrant: "ganho rápido", goal: "GOAL-91",
      goal_title: "Primeiro ponto sem sustos", project: "PROJ-91", project_title: "Reforma da loja", promoted: "project",
      process: nil, people: [], evidence: [], evidence_count: 0, notes: [], docs: [], prov: "declarado", source: "painel",
      by: "owner", added: Current.today.iso8601, last_activity: Current.today.iso8601 },
      row.slice(:id, :area, :kind, :kind_label, :status, :impact, :confidence, :ease, :score, :ice_suggested, :quadrant, :goal,
        :goal_title, :project, :project_title, :promoted, :process, :people, :evidence, :evidence_count, :notes, :docs,
        :prov, :source, :by, :added, :last_activity))
    assert_equal [ { date: Current.today.iso8601, from: "ideia", to: "em-andamento", reason: "promovida" } ],
      row[:status_history].map { it.slice(:date, :from, :to, :reason) }, "the promotion's own move, from where it stood"
    assert_equal projects(:reforma).progress, row[:project_progress], "the caller hands the promoted project's progress in"
    assert_equal({ "done" => 1, "total" => 3, "weight_done" => 2, "weight_total" => 8, "pct" => 25 }, row[:project_progress].as_json)
  end

  test "reads the status history, the notes and who added it from the events the import kept" do
    acting_as(:owner) do
      @opportunity = Opportunities::Opportunity.add(title: "Balcão sem fila", area: "atendimento", kind: "novo-processo",
        prov: "declarado", source: "painel")
    end
    Event.create!(action: "v2_opportunity_added", eventable: @opportunity, occurred_on: Date.new(2026, 11, 20),
      particulars: { "v2" => { "type" => "opportunity.added", "by" => "agent", "date" => "2026-11-20",
        "data" => { "title" => "Balcão sem fila", "note" => "anotada na reunião de sexta" } } },
      presence: "owner", actor_kind: "import")
    Event.create!(action: "v2_opportunity_status", eventable: @opportunity, occurred_on: Date.new(2026, 11, 24),
      particulars: { "v2" => { "type" => "opportunity.status", "by" => "owner", "date" => "2026-11-24",
        "data" => { "status" => "triagem", "reason" => "a dona pediu para estudar" } } },
      presence: "owner", actor_kind: "import")

    row = Opportunities::Row.new(@opportunity, events: @opportunity.events.order(:id).to_a).to_h

    assert_equal "agent", row[:by], "Brain 2's by, from the envelope"
    assert_equal [ "anotada na reunião de sexta" ], row[:notes], "Brain 2's notes live in the import's events"
    assert_equal [ { date: "2026-11-24", from: "ideia", to: "triagem", reason: "a dona pediu para estudar" } ],
      row[:status_history].map { it.slice(:date, :from, :to, :reason) }
    assert_equal "2026-11-20", row[:added]
    assert_equal "2026-11-24", row[:last_activity], "the day of its last kept event, not the latest one"
  end

  test "names the process only while processes is on" do
    acting_as(:owner) { extensions(:processes).turn_on }

    assert_equal "PROC-0091", Opportunities::Row.new(opportunities_opportunities(:levain_automatico)).to_h[:process]

    acting_as(:owner) { extensions(:processes).turn_off }
    assert_nil Opportunities::Row.new(opportunities_opportunities(:levain_automatico)).to_h[:process],
      "the link is kept, and shows again when it comes back"
  end

  test "reads the same ficha for every presence" do
    reads = PRESENCE_CASES.keys.map do |who|
      acting_as(who) { Opportunities::Row.new(opportunities_opportunities(:levain_automatico)).to_h }
    end

    assert_equal 1, reads.uniq.size
  end
end
