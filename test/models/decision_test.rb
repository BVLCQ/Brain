require "test_helper"

class DecisionTest < ActiveSupport::TestCase
  include TaskTestHelper

  # Brain 2's `decision add` (decision.made, R01-40): the code comes from the sequence, never the caller.
  test "makes a decision with the next code and its deciders, and records it" do
    decision = acting_as(:owner) do
      Decision.make(title: "Abrir aos domingos em janeiro", decided_by: [ "eu", "marina-demo" ],
        context: "Movimento de férias", rationale: "Os domingos de dezembro venderam o dobro")
    end

    assert_equal "DEC-0001", decision.code
    assert_equal [ people(:marina_demo), people(:voce) ], decision.decided_by.order(:slug).to_a
    assert_equal [ Date.new(2026, 12, 14), "ativa" ], [ decision.decided_on, decision.status ]
    assert_equal [ "Movimento de férias", "Os domingos de dezembro venderam o dobro" ], [ decision.context, decision.rationale ]

    event = decision.events.sole
    assert_equal "decision_made", event.action
    assert_equal "Abrir aos domingos em janeiro", event.particulars.dig("after", "title")
    assert_equal %w[ marina-demo voce ], event.particulars["decided_by"].sort
  end

  test "makes a decision in a project, given by any form of its code" do
    decision = acting_as(:owner) { Decision.make(title: "Instalar o forno antes do Natal", decided_by: "eu", project: "P91") }

    assert_equal projects(:reforma), decision.project
    assert_equal "PROJ-91", decision.events.sole.particulars.dig("after", "project")
    assert_includes projects(:reforma).decisions, decision
    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { Decision.make(title: "Outra", decided_by: "eu", project: "PROJ-9") } }
  end

  test "keeps the provenance of the decision on it" do
    owner_decision = acting_as(:owner) { Decision.make(title: "Abrir aos domingos", decided_by: "eu") }
    agent_decision = acting_as(:agent) { Decision.make(title: "Trocar o moinho", decided_by: "heitor-demo", prov: "doc", source: "SRC-0007") }
    relayed_decision = acting_as(:relay) { Decision.make(title: "Contratar um ajudante", decided_by: "eu") }

    assert_equal [ "declarado", "painel" ], [ owner_decision.prov, owner_decision.source ]
    assert_equal [ "doc", "SRC-0007" ], [ agent_decision.prov, agent_decision.source ]
    assert_equal [ "declarado", "chat" ], [ relayed_decision.prov, relayed_decision.source ]
  end

  test "dates the decision when it was made in the world" do
    decision = acting_as(:owner) { Decision.make(title: "Abrir aos domingos", decided_by: "eu", occurred_on: Date.new(2026, 12, 1)) }

    assert_equal Date.new(2026, 12, 1), decision.decided_on
    assert_equal Date.new(2026, 12, 1), decision.events.sole.occurred_on
  end

  # P4-18: a day to come is no day a decision was made on, today is, and nothing is left of what was refused.
  test "refuses a decision dated tomorrow, and takes one dated today" do
    acting_as(:owner) do
      assert_no_changes -> { [ Decision.count, Event.count ] } do
        error = assert_raises(Brain::Error::Validation) { Decision.make(title: "Abrir aos domingos", decided_by: "eu", occurred_on: Current.today + 1) }
        assert_equal [ "on", "decision_made: o dia 15/12/2026 ainda não chegou: uma decisão leva o dia em que foi tomada, até hoje" ], [ error.details[:field], error.message ]
      end

      assert_equal Current.today, Decision.make(title: "Abrir aos domingos", decided_by: "eu", occurred_on: Current.today).decided_on
    end
  end

  test "retires, on the day of the undo, a decision made on another day, which keeps its own" do
    decision = acting_as(:owner) { Decision.make(title: "Abrir aos domingos só de manhã", decided_by: "eu", occurred_on: Date.new(2026, 11, 30)) }

    retired = acting_as(:owner) { decision.events.sole.undo }.sole
    assert_equal [ Date.new(2026, 11, 30), Current.today, Current.today ], [ decision.reload.decided_on, decision.superseded_on, retired.occurred_on ]

    acting_as(:owner) { retired.undo }
    assert_equal [ "ativa", Date.new(2026, 11, 30) ], [ decision.reload.status, decision.decided_on ]
  end

  # test_brain.py::LedgerTests::test_agent_needs_source (R01-24): decision.made is one of Brain 2's fact types.
  test "refuses an agent's decision without provenance or source, and keeps no code" do
    acting_as(:agent) do
      assert_raises(Brain::Error::Validation) { Decision.make(title: "Trocar o moinho", decided_by: "heitor-demo") }
      error = assert_raises(Brain::Error::Validation) { Decision.make(title: "Trocar o moinho", decided_by: "heitor-demo", prov: "observado") }
      assert_equal "source", error.details[:field]
    end

    assert_not Decision.exists?(title: "Trocar o moinho")
    assert_equal "DEC-0001", acting_as(:owner) { Decision.make(title: "Trocar o moinho", decided_by: "eu") }.code
  end

  # decision.made requires `decided_by` (v2-dumps/events.md).
  test "refuses a decision nobody made" do
    acting_as(:owner) do
      [ nil, [], [ "" ] ].each do |decided_by|
        error = assert_raises(Brain::Error::Validation, decided_by.inspect) { Decision.make(title: "Abrir aos domingos", decided_by:) }
        assert_equal "decision_made: informe quem decidiu", error.message
      end
    end
    assert_empty Event.all
  end

  test "refuses a decider nobody knows, and a title left blank" do
    acting_as(:owner) do
      assert_raises(Brain::Error::NotFound) { Decision.make(title: "Abrir aos domingos", decided_by: "ninguem-demo") }
      [ nil, "", " \u2028" ].each do |title|
        assert_raises(ActiveRecord::RecordInvalid, title.inspect) { Decision.make(title:, decided_by: "eu") }
      end
    end
    assert_empty Event.all
  end

  test "counts a decider named twice once" do
    decision = acting_as(:owner) { Decision.make(title: "Abrir aos domingos", decided_by: [ "eu", "voce", people(:voce) ]) }

    assert_equal [ people(:voce) ], decision.decided_by.to_a
  end

  test "keeps a title with unicode separators as given" do
    decision = acting_as(:owner) { Decision.make(title: "Forno\u2028misto\u0085e lenha\u2029ok", decided_by: "eu") }

    assert_equal "Forno\u2028misto\u0085e lenha\u2029ok", decision.reload.title
  end

  # Brain 2's `decision add --supersedes`: the new decision replaces the old one in the same change.
  test "makes a decision that supersedes another, given by any form of its code" do
    decision = acting_as(:owner) { Decision.make(title: "Fechar às 12h na véspera de Natal", decided_by: "eu", supersedes: "D-903") }

    old = decisions(:vespera_natal).reload
    assert_equal [ decision, "substituida" ], [ old.superseded_by, old.status ]
    assert_equal "substituída por DEC-0001", old.supersede_reason
    assert_equal [ "DEC-0903" ], decision.events.sole.particulars["supersedes"]
    assert_equal({ "by" => "DEC-0001", "reason" => "substituída por DEC-0001" }, old.events.sole.particulars)
  end

  test "makes nothing when the decision it supersedes cannot be superseded" do
    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { Decision.make(title: "Voltar ao forno a lenha", decided_by: "eu", supersedes: decisions(:forno_lenha)) }
      assert_raises(ActiveRecord::RecordNotFound) { Decision.make(title: "Voltar ao forno a lenha", decided_by: "eu", supersedes: "DEC-0999") }
    end

    assert_not Decision.exists?(title: "Voltar ao forno a lenha")
    assert_empty Event.all
  end

  test "finds a decision by any form of its code" do
    assert_equal decisions(:forno_misto), Decision.find_by_code!("d-0902")
    assert_equal "DEC-0902", decisions(:forno_misto).to_param
  end

  # Desfazer on a decision just made: it is retired (never deleted, its code is kept), and the redo puts it back.
  test "retires a decision just made when its making is undone, and brings it back on a redo" do
    decision = acting_as(:owner) { Decision.make(title: "Abrir aos domingos só de manhã", decided_by: "eu") }

    retired = acting_as(:owner) { decision.events.sole.undo }.sole
    assert_equal [ "substituida", nil ], [ decision.reload.status, decision.superseded_by ]
    assert_match(/desfeito/, decision.supersede_reason)

    acting_as(:owner) { retired.undo }
    assert_equal "ativa", decision.reload.status
  end

  # Substituir (pick C of `decisoes`): a new decision in the old one's project, the supersede recorded first, so it is
  # the act the owner's gate approves.
  test "supersedes with a new decision written there, recording the supersede first, in the old one's project" do
    old = decisions(:vespera_natal)
    old.update!(project: projects(:reforma))

    successor = acting_as(:owner) { old.supersede_with(title: "Fechar às 13h na véspera de Natal", reason: "a equipe pediu", decided_by: [ "eu" ]) }

    assert_equal [ successor, "a equipe pediu" ], [ old.reload.superseded_by, old.supersede_reason ]
    assert_equal [ projects(:reforma), [ people(:voce) ] ], [ successor.project, successor.decided_by.to_a ]
    assert_equal %w[ decision_superseded decision_made ], Event.order(:id).map(&:action)
    assert_equal [ "DEC-0903" ], successor.events.sole.particulars["supersedes"]
  end

  test "supersedes with nothing written when the reason is blank or the decision is no longer in force" do
    acting_as(:owner) do
      [ nil, "", " " ].each { |reason| assert_raises(Brain::Error::Validation) { decisions(:vespera_natal).supersede_with(title: "x", reason:, decided_by: [ "eu" ]) } }
      assert_raises(Brain::Error::Validation) { decisions(:forno_lenha).supersede_with(title: "x", reason: "de novo", decided_by: [ "eu" ]) }
      assert_raises(Brain::Error::Validation) { decisions(:vespera_natal).supersede_with(title: "x", reason: "sem quem", decided_by: []) }
    end

    assert_empty Event.all
    assert_equal 3, Decision.count
  end
end
