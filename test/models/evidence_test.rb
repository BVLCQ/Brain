require "test_helper"

# The hard signals of D-01 and G-07 (ADR-0003): a closed list, each grounded in what it was read from.
class EvidenceTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "records a tracker card in Done and a meeting that happened from their originals" do
    card = acting_as(:agent) { Evidence.record(kind: "tracker_done", original: "SRC-0904", details: { card: "OBRA-12" }, prov: "doc") }
    meeting = acting_as(:unattended) { Evidence.record(kind: "meeting_happened", original: originals(:reuniao_obra), prov: "doc") }

    assert_equal [ originals(:slack_forno), { "card" => "OBRA-12" } ], [ card.original, card.reload.details ]
    assert_equal({ "kind" => "tracker_done", "original" => "SRC-0904", "details" => { "card" => "OBRA-12" } }, card.events.sole.particulars)
    assert_equal [ "evidence_recorded", "SRC-0904", "agent" ], [ card.events.sole.action, card.events.sole.source, card.events.sole.presence ]
    assert_equal "SRC-0901", meeting.events.sole.source
  end

  test "records a merged PR from an original, or from local git named in the details" do
    acting_as(:agent) do
      assert Evidence.record(kind: "pr_merged", original: originals(:planta_reforma), prov: "doc").persisted?
      assert Evidence.record(kind: "pr_merged", details: { "commit" => "4f1c2a9", "repository" => "forno-app" }, prov: "observado", source: "git").persisted?
      assert Evidence.record(kind: "pr_merged", details: { pr: "forno-app#12" }, prov: "observado", source: "git").persisted?
    end
  end

  test "refuses a signal outside the closed list, which is a guess" do
    [ "palpite", "agent_inference", "", nil, "Tracker_Done" ].each do |kind|
      error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { Evidence.record(kind:, original: originals(:slack_forno), prov: "doc") } }

      assert_equal "kind", error.details[:field], kind.inspect
    end
    assert_empty Evidence.where.not(id: [ evidences(:reuniao_obra), evidences(:forno_conferido), evidences(:dono_disse) ])
  end

  test "refuses a signal with nothing it was read from" do
    acting_as(:agent) do
      %w[ tracker_done meeting_happened ].each do |kind|
        error = assert_raises(Brain::Error::Validation) { Evidence.record(kind:, details: { "commit" => "4f1c2a9" }, prov: "doc") }
        assert_equal "evidence_recorded: o sinal precisa do original de onde foi lido (snapshot, transcrição ou notas)", error.message
      end

      [ {}, { "commit" => "" }, { "repository" => "forno-app" } ].each do |details|
        assert_raises(Brain::Error::Validation, details.inspect) { Evidence.record(kind: "pr_merged", details:, prov: "doc") }
      end
      assert_raises(Brain::Error::Validation) { Evidence.record(kind: "pr_merged", details: "4f1c2a9", prov: "doc") }
      assert_raises(ActiveRecord::RecordNotFound) { Evidence.record(kind: "tracker_done", original: "SRC-0999", prov: "doc") }
    end
    assert_empty Event.all
  end

  test "takes the owner's statement from the owner, typed or relayed with his words" do
    typed = acting_as(:owner) { Evidence.record(kind: "owner_said", quote: "o forno novo chegou") }
    relayed = acting_as(:relay) { Evidence.record(kind: "owner_said") }

    assert_equal [ "o forno novo chegou", "pode registrar" ], [ typed.quote, relayed.quote ]
    assert_equal [ "declarado", "chat", "pode registrar" ], relayed.events.sole.values_at(:prov, :source, :quote)
  end

  test "never takes the owner's statement from an agent alone, nobody, or empty words" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Evidence.record(kind: "owner_said", quote: "o dono disse que sim", prov: "declarado") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Evidence.record(kind: "owner_said", quote: "o dono disse", prov: "declarado") } }
    [ nil, "", "  ", "\u2028\u2029\u0085" ].each do |quote|
      assert_raises(Brain::Error::Validation, quote.inspect) { acting_as(:owner) { Evidence.record(kind: "owner_said", quote:) } }
    end

    assert_empty Event.all
  end

  test "keeps the owner's words as written, unicode separators included" do
    quote = "o forno\u2028chegou\u2029inteiro\u0085hoje"

    assert_equal quote, acting_as(:owner) { Evidence.record(kind: "owner_said", quote:) }.reload.quote
  end

  test "needs an agent's provenance, like every agent event" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { Evidence.record(kind: "tracker_done", original: originals(:slack_forno)) } }
  end

  test "never changes a recorded signal" do
    evidence = evidences(:forno_conferido)

    assert_raises(ActiveRecord::ReadonlyAttributeError) { evidence.kind = "pr_merged" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { evidence.quote = "outra coisa" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { evidence.details = {} }
  end

  test "is a fact with no inverse: the change it allowed is what gets undone" do
    event = acting_as(:owner) { Evidence.record(kind: "owner_said", quote: "o forno chegou") }.events.sole

    assert_equal "fact", Evidence.act_of(event.action).kind
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { event.undo } }
  end
end
