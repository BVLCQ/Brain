require "test_helper"
require_relative "import_test_helper"

# A value of his Brain 2 that does not read is never another value (P9-01, spec/09 §2): it is blank, or the reading that says the
# least where a column needs one, and the report names its record and its field.
class Brain2Import::UnreadValuesTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  test "reads the effort as Brain 2 does, and leaves blank and named an effort or a due date that does not read" do
    result = bring(instance([ owner_added, task(1, effort_min: "2h", due: "2026-12-20"), task(2, effort_min: "um pouco", due: "amanhã", due_suggested: true, due_reason: "a feira"),
      task(3, effort_min: 45, due: "--12-20"), event(9, "action.updated", id: "TASK-0003", data: { "due" => "2026-12-21" }) ]))

    assert_equal [ [ 120, Date.new(2026, 12, 20) ], [ nil, nil ], [ 45, Date.new(2026, 12, 21) ] ], Task.order(:code).pluck(:effort_minutes, :due_on)
    assert_equal [ [ "TASK-0002: prazo", "TASK-0002: esforço" ] ], named(result, "value_unread")
    assert_not Task.find_by!(code: "TASK-0002").due_suggested
  end

  test "declares no progress that is not a number from 0 to 100, and says the count is short" do
    result = bring(instance([ owner_added, *[ "quase tudo", 140, 40.5, 40 ].each_with_index.map { |pct, at| event(2 + at, "progress.declared", id: "PROJ-1", data: { "pct" => pct }) } ]))

    assert_equal [ 40 ], ProgressDeclaration.pluck(:pct)
    assert_equal [ [ "PROJ-1" ] * 3 ], named(result, "progress_unread")
    assert_equal [ 4, 1 ], result[:compared]["records"]["progress"]
  end

  test "names each date that does not read, and where Brain needs one takes the day it was recorded, or this one" do
    broken = ->(seq, type, id, data, **extra) { event(seq, type, id:, date: "ontem", data:).merge(extra.transform_keys(&:to_s)) }
    result = bring(instance([ owner_added, broken[2, "decision.made", "DEC-0001", { "title" => "Forno a gás", "decided_by" => %w[ voce ] }],
      broken[3, "decision.made", "DEC-0002", { "title" => "Forno a lenha", "decided_by" => %w[ voce ] }, ts: "ontem"],
      broken[4, "decision.superseded", "DEC-0001", { "by" => "DEC-0002", "reason" => "preço" }, ts: "ontem"] ]) { it.join("vault/PLANNING/log.md").write("2026-13-40 · + PROJ-1 entrou\n") })

    assert_equal [ Date.new(2026, 11, 20), Current.today ], Decision.order(:code).pluck(:decided_on)
    assert_equal [ "DEC-0002", Current.today ], Decision.find_by!(code: "DEC-0001").then { [ it.superseded_by.code, it.superseded_on ] }
    assert_equal [ [ "2026-13-40 · + PROJ-1 entrou: data", "DEC-0001: data", "DEC-0002: data" ] ], named(result, "date_unread").map(&:sort)
  end

  # An event whose own date does not read is dated by the day it was recorded: still not what he wrote, so it is named.
  test "names a date that does not read though the day it was recorded does" do
    result = bring(instance([ owner_added, event(2, "delivery.recorded", id: "WIN-0001", date: "ontem", data: { "title" => "Forno no lugar" }) ]))

    assert_equal [ Date.new(2026, 11, 20), [ [ "WIN-0001: data" ] ] ], [ Win.sole.delivered_on, named(result, "date_unread") ]
  end

  test "takes the agent's scores for a suggestion only when Brain 2 does" do
    scored = ->(seq, id, suggested) { event(seq, "opportunity.scored", id:, by: "agent", data: { "impact" => 3, "confidence" => 3, "ease" => 3, "ice_suggested" => suggested, "reason" => "medido" }) }
    added = ->(seq, id) { event(seq, "opportunity.added", id:, data: { "title" => id, "area" => "producao" }) }
    bring(instance([ owner_added, event(2, "area.added", id: "producao", data: { "name" => "Produção" }), *[ 0, false, 1, true ].each_with_index.flat_map { |suggested, at| [ added[3 + at, "OPP-000#{at}"], scored[9 + at, "OPP-000#{at}", suggested] ] } ]))

    assert_equal [ false, false, true, true ], Opportunities::Opportunity.order(:code).pluck(:ice_suggested)
  end

  test "leaves blank and named a number of a process or an opportunity that does not read" do
    result = bring(instance([ owner_added, event(2, "area.added", id: "producao", data: { "name" => "" }),
      event(3, "process.added", id: "PROC-0001", data: { "title" => "Fornada", "area" => "producao", "owner" => "voce", "per_month" => "muitas", "duration_min" => "2h", "maturity" => "alta" }),
      event(4, "process.added", id: "PROC-0002", data: { "title" => "Entrega", "area" => "producao", "owner" => "voce", "per_month" => "umas", "duration_min" => 30, "maturity" => 3 }),
      event(5, "process.updated", id: "PROC-0002", data: { "per_month" => 2.5 }),
      event(6, "opportunity.added", id: "OPP-0001", data: { "title" => "Medir", "area" => "producao", "hours_saved" => "algumas", "impact" => "alto", "confidence" => 3, "ease" => 4 }) ]))

    assert_equal [ [ nil, 120, nil ], [ 2.5, 30, 3 ] ], Processes::Process.order(:code).pluck(:per_month, :duration_minutes, :maturity)
    assert_equal [ nil, nil, 3, 4 ], Opportunities::Opportunity.pick(:hours_saved, :impact, :confidence, :ease)
    assert_equal [ [ "producao: nome", "PROC-0001: Execuções por mês", "PROC-0001: Maturidade", "OPP-0001: Horas por mês a ganhar", "OPP-0001: Impacto" ] ], named(result, "value_unread")
  end

  test "names a plan change with no reason, or of the agent with no yes, and loses no line of the log to an empty one" do
    change = ->(seq, by, **data) { event(seq, "plan.changed", by:, data: data.transform_keys(&:to_s)) }
    result = bring(instance([ owner_added, change[2, "owner", diff: "+ PROJ-1 entrou"], change[3, "agent", diff: "- PROJ-1 saiu", reason: "parou"], change[4, "owner", diff: "", reason: "x"] ]) do
      it.join("vault/PLANNING/log.md").write("2026-11-20 · PROJ-1 mudou de nome\n")
    end)

    assert_equal [ [ "+ PROJ-1 entrou: motivo" ], [ "- PROJ-1 saiu" ] ], named(result, "value_unread", "plan_change_approval")
    assert_equal [ "+ PROJ-1 entrou", "- PROJ-1 saiu", "PROJ-1 mudou de nome" ], PlanChange.order(:id).pluck(:diff)
  end

  test "names a task moved to the project of its deliverable" do
    goals = GOALS + "\n### PROJ-2 — Vitrine\n- status: ativo\n"
    result = bring(instance([ owner_added, task(1, project: "PROJ-2", deliverable: "PROJ-1.1"), task(2, project: "PROJ-1", deliverable: "PROJ-1.1") ], goals:))

    assert_equal [ [ "TASK-0001 → PROJ-2" ], %w[ PROJ-1 PROJ-1 ] ], [ *named(result, "task_project"), Task.order(:code).map { it.project.code } ]
  end

  test "names the event of a process or an opportunity the history never created" do
    { "process.updated" => "PROC-0009", "opportunity.scored" => "OPP-0009" }.each do |type, id|
      error = assert_raises(Brain::Extensions::Refused) { bring(instance([ owner_added, event(2, type, id:, data: { "io" => "pão" }) ])) }
      assert_equal [ :import_event_broken, true ], [ error.reason, error.message.include?("evento 2 (#{type} #{id})") ]
    end
  end

  test "names a number past all counting, and a citation that is no text" do
    result = bring(instance([ owner_added, task(1, effort_min: 10**30, deliverable: { "a" => [ 1 ] }), task(2, effort_min: "9" * 400), event(4, "progress.declared", id: "PROJ-1", data: { "pct" => "9" * 400 }) ],
      goals: GOALS.sub("peso: 2", "peso: #{"9" * 30}")))

    assert_equal [ nil, nil ], Task.order(:code).pluck(:effort_minutes)
    assert_equal [ [ "TASK-0001: esforço", "TASK-0002: esforço" ], [ "PROJ-1" ] ], named(result, "value_unread", "progress_unread")
    assert_equal 1, named(result, "refs_unknown").sole.size
  end

  test "refuses in words a decision whose code is none" do
    invalid = assert_raises(ActiveRecord::RecordInvalid) { bring(instance([ owner_added, event(2, "decision.made", id: "forno", data: { "title" => "Forno a gás", "decided_by" => [ "voce" ] }) ])) }

    assert_equal [ "forno", [ :code ] ], [ invalid.record.code, invalid.record.errors.attribute_names ]
  end

  private
    def task(number, **data)
      event(number + 1, "action.opened", id: "TASK-000#{number}", data: { "title" => "Assar #{number}", "owner" => "voce", **data.transform_keys(&:to_s) })
    end
end
