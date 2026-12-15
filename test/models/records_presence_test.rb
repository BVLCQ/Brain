require "test_helper"

# Every domain method of decisions, wins and narratives × every presence (AGENTS.md, Testing), and Brain 2's
# source-required types (core.FACT_TYPES): an agent's fact without a source is refused (C-05, spec/02 §2).
class RecordsPresenceTest < ActiveSupport::TestCase
  include TaskTestHelper

  ALL = %i[ owner agent relay unattended system ].freeze

  # method => the call
  METHODS = {
    make_decision: ->(p) { Decision.make(title: "Abrir aos domingos", decided_by: "eu", **p) },
    supersede: ->(p) { decisions(:vespera_natal).supersede(by: "DEC-0902", reason: "mudou", **p) },
    reinstate: ->(p) { decisions(:forno_lenha).reinstate(reason: "voltou", **p) },
    record_win: ->(p) { Win.record(title: "Forno conferido", ref: "TASK-0901", **p) },
    revise_win: ->(p) { wins(:vitrine_natal).revise(impact: "Vende da calçada", **p) },
    write_narrative: ->(p) { Narrative.write(kind: "brief", body: "Sem novidades", **p) }
  }.freeze

  METHODS.each do |method, call|
    ALL.each do |who|
      test "lets #{who} #{method}" do
        acting_as(who) { instance_exec(provenance_of(who), &call) }
        event = Event.order(:id).last

        assert_includes %w[ Decision Win Narrative ], event.eventable_type
        assert_equal [ PRESENCE_CASES[who][:presence], PRESENCE_CASES[who][:quote] ], [ event.presence, event.quote ]
        assert_equal (provenance_of(who)[:prov] || (who == :system ? "sistema" : "declarado")), event.prov
      end
    end
  end

  test "declares Brain 2's fact types as the verbs whose agent event needs a source" do
    assert_equal [ %w[ made ], %w[ recorded ], [] ], [ Decision.fact_verbs, Win.fact_verbs, Narrative.fact_verbs ]
  end

  test "refuses an agent's fact without a source, and takes its other changes with a provenance alone" do
    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { instance_exec({ prov: "observado" }, &METHODS[:make_decision]) }
      assert_raises(Brain::Error::Validation) { instance_exec({ prov: "observado" }, &METHODS[:record_win]) }
      assert_raises(Brain::Error::Validation) { instance_exec({ source: "SRC-0001" }, &METHODS[:supersede]) }
      decisions(:vespera_natal).reload

      %i[ supersede revise_win write_narrative ].each do |method|
        instance_exec({ prov: "observado" }, &METHODS[method])
      end
    end

    assert_equal %w[ decision_superseded win_revised narrative_written ], Event.order(:id).pluck(:action)
  end

  test "refuses an unattended fact without a source too" do
    assert_raises(Brain::Error::Validation) { acting_as(:unattended) { instance_exec({ prov: "observado" }, &METHODS[:make_decision]) } }
    assert_empty Event.all
  end
end
