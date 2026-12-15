require "test_helper"

# The supersede chain (Brain 2's `decision supersede`, decision.superseded): a decision is replaced by another, or
# retired with a reason. The chain never loops back on itself.
class Decision::SupersedableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reads the chain from both sides" do
    assert_equal decisions(:forno_misto), decisions(:forno_lenha).superseded_by
    assert_equal [ decisions(:forno_lenha) ], decisions(:forno_misto).supersedes.to_a
    assert_equal [ decisions(:forno_misto) ], decisions(:forno_lenha).successors
    assert_equal decisions(:forno_misto), decisions(:forno_lenha).in_force
    assert_equal [ "substituida", "ativa" ], [ decisions(:forno_lenha).status, decisions(:forno_misto).status ]
    assert_equal [ decisions(:forno_misto), decisions(:vespera_natal) ], Decision.active.order(:code).to_a
    assert_equal [ decisions(:forno_lenha) ], Decision.superseded.to_a
  end

  test "supersedes a decision by another, with a reason" do
    acting_as(:owner) { decisions(:forno_misto).supersede(by: "DEC-0903", reason: "outra conversa") }

    decision = decisions(:forno_misto).reload
    assert_equal [ decisions(:vespera_natal), Date.new(2026, 12, 14), "outra conversa" ], [ decision.superseded_by, decision.superseded_on, decision.supersede_reason ]
    assert_equal [ decisions(:forno_misto), decisions(:vespera_natal) ], decisions(:forno_lenha).successors
    assert_equal decisions(:vespera_natal), decisions(:forno_lenha).in_force

    event = decision.events.sole
    assert_equal [ "decision_superseded", { "by" => "DEC-0903", "reason" => "outra conversa" } ], [ event.action, event.particulars ]
  end

  test "retires a decision with a reason and no successor" do
    acting_as(:owner) { decisions(:vespera_natal).supersede(reason: "a loja abre o dia todo") }

    decision = decisions(:vespera_natal).reload
    assert_equal [ "substituida", nil ], [ decision.status, decision.superseded_by ]
    assert_equal decision, decision.in_force
    assert_equal({ "reason" => "a loja abre o dia todo" }, decision.events.sole.particulars)
  end

  test "refuses to supersede without a reason, by itself, or twice" do
    acting_as(:owner) { decisions(:forno_misto).supersede(reason: "sem forno novo") }

    acting_as(:owner) do
      error = assert_raises(Brain::Error::Validation) { decisions(:vespera_natal).supersede(by: decisions(:forno_misto), reason: " ") }
      assert_equal [ "decision_superseded: motivo obrigatório", "reason" ], [ error.message, error.details[:field] ]

      error = assert_raises(Brain::Error::Validation) { decisions(:vespera_natal).supersede(by: "DEC-0903", reason: "mudou") }
      assert_equal "decision_superseded: DEC-0903 não pode substituir a si mesma", error.message

      error = assert_raises(Brain::Error::Validation) { decisions(:forno_lenha).supersede(by: decisions(:vespera_natal), reason: "mudou") }
      assert_equal "decision_superseded: DEC-0901 já foi substituída (por DEC-0902)", error.message

      error = assert_raises(Brain::Error::Validation) { decisions(:forno_misto).supersede(reason: "de novo") }
      assert_equal "decision_superseded: DEC-0902 já foi substituída", error.message
    end

    assert_equal "ativa", decisions(:vespera_natal).reload.status
    assert_equal 1, Event.count
  end

  test "refuses a cycle of two" do
    # DEC-0901 → DEC-0902; DEC-0902 → DEC-0901 would loop.
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { decisions(:forno_misto).supersede(by: decisions(:forno_lenha), reason: "voltamos atrás") }
    end

    assert_equal "decision_superseded: DEC-0901 já leva a DEC-0902 na cadeia de substituições — seria um ciclo", error.message
    assert_nil decisions(:forno_misto).reload.superseded_by
    assert_empty Event.all
  end

  test "refuses a longer cycle" do
    acting_as(:owner) { decisions(:forno_misto).supersede(by: decisions(:vespera_natal), reason: "outra conversa") }

    # DEC-0901 → DEC-0902 → DEC-0903; DEC-0903 → DEC-0901 would loop.
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { decisions(:vespera_natal).supersede(by: "DEC-0901", reason: "voltamos atrás") }
    end

    assert_equal "decision_superseded: DEC-0901 já leva a DEC-0903 na cadeia de substituições — seria um ciclo", error.message
    assert_equal "ativa", decisions(:vespera_natal).reload.status
    assert_equal 1, Event.count
  end

  test "keeps a cycle out even past the domain method" do
    decision = decisions(:forno_misto)
    decision.superseded_by = decisions(:forno_lenha)
    decision.superseded_on = Date.new(2026, 12, 14)

    assert_not decision.valid?
    assert decision.errors.added?(:superseded_by, :cycle)
  end

  test "keeps a decision superseding itself out of the database too" do
    assert_raises(ActiveRecord::StatementInvalid) do
      decision = decisions(:vespera_natal)
      decision.assign_attributes(superseded_by_id: decision.id, superseded_on: Date.new(2026, 12, 14))
      decision.save(validate: false)
    end
  end

  test "reinstates a superseded decision, and supersedes it again" do
    acting_as(:owner) { decisions(:forno_lenha).reinstate(reason: "o forno misto não coube") }

    decision = decisions(:forno_lenha).reload
    assert_equal [ "ativa", nil, nil, nil ], [ decision.status, decision.superseded_by, decision.superseded_on, decision.supersede_reason ]
    assert_equal decision, decision.in_force

    event = decision.events.sole
    assert_equal "decision_reinstated", event.action
    assert_equal({ "reason" => "o forno misto não coube",
      "before" => { "by" => "DEC-0902", "on" => "2026-12-10", "reason" => "o forno misto mantém a lenha e corta o gasto com gás" } }, event.particulars)

    acting_as(:owner) { decision.supersede(by: decisions(:forno_misto), reason: event.particulars.dig("before", "reason")) }
    assert_equal decisions(:forno_misto), decision.reload.superseded_by
  end

  test "refuses to reinstate a decision in force" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { decisions(:vespera_natal).reinstate(reason: "mudou") } }

    assert_equal "decision_reinstated: DEC-0903 não foi substituída", error.message
    assert_empty Event.all
  end
end
