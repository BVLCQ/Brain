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
    assert_no_difference -> { Evidence.count } do
      [ "palpite", "agent_inference", "", nil, "Tracker_Done" ].each do |kind|
        error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { Evidence.record(kind:, original: originals(:slack_forno), prov: "doc") } }

        assert_equal "kind", error.details[:field], kind.inspect
      end
    end
  end

  # P4-09: a command names its signal in its own params (Evidence::PARAMS).
  test "reads the signal a command's params name, and refuses what only a signal says, given with no kind" do
    assert_nil Evidence.signal_in({})
    assert_nil Evidence.signal_in("how" => "conferido", "signal_card" => "  ")
    assert_equal({ kind: "tracker_done", original: "SRC-0904", quote: nil, details: { "card" => "OBRA-12" } },
      Evidence.signal_in("signal" => "tracker_done", "signal_original" => "SRC-0904", "signal_card" => " OBRA-12 "))
    assert_equal({ kind: "pr_merged", original: nil, quote: nil, details: { "pr" => "receitas-demo#7", "commit" => "9b2e4d1" } },
      Evidence.signal_in(signal: "pr_merged", signal_pr: "receitas-demo#7", signal_commit: "9b2e4d1"))

    [ { "signal_original" => "SRC-0904" }, { "signal_pr" => "receitas-demo#7" }, { "signal_quote" => "pode fechar" } ].each do |params|
      error = assert_raises(Brain::Error::Validation, params.inspect) { Evidence.signal_in(params) }
      assert_equal "signal", error.details[:field]
    end
  end

  # G-02, G-04: a PR or a commit by its number alone is local git Brain reads itself; an agent names the snapshot it saved.
  test "takes a PR or commit by its number alone from the owner's voice only, never from an agent alone or an Auto-sync run" do
    by_number = { "signal" => "pr_merged", "signal_commit" => "9b2e4d1" }

    %i[ owner relay ].each { |who| assert_equal "pr_merged", acting_as(who) { Evidence.signal_in(by_number) }[:kind], who.to_s }
    %i[ agent unattended ].each do |who|
      error = assert_raises(Brain::Error::Validation, who.to_s) { acting_as(who) { Evidence.signal_in(by_number) } }
      assert_equal "signal_original", error.details[:field]
      assert_equal "SRC-0902", acting_as(who) { Evidence.signal_in(by_number.merge("signal_original" => "SRC-0902")) }[:original]
    end
  end

  test "says where a signal is, as a record cites it: its original, or the PR, commit or card it names" do
    assert_equal [ "SRC-0904", "SRC-0901", "receitas-demo#7", "9b2e4d1", nil ],
      evidences(:forno_conferido, :reuniao_obra, :pr_receitas, :commit_cardapio, :dono_disse).map(&:reference)
  end

  test "records the signal with the change it allows, and neither when either is refused" do
    acting_as(:agent) do
      Evidence.recording({ kind: "pr_merged", details: { "pr" => "receitas-demo#7" } }, prov: "observado", source: "git") do |evidence|
        tasks(:cardapio).close(evidence:, prov: "observado", source: "git")
      end
    end
    assert tasks(:cardapio).reload.closed?
    assert_equal Evidence.order(:id).last.id, tasks(:cardapio).events.find_by!(action: "task_closed").particulars["evidence_id"]

    assert_no_difference %w[ Evidence.count Event.count ] do
      assert_raises(Brain::Error::Validation) do
        acting_as(:agent) { Evidence.recording({ kind: "tracker_done", original: "SRC-0904" }, prov: "doc") { tasks(:vitrine).close(evidence: it, prov: "doc", source: "SRC-0904") } }
      end
      assert_raises(Brain::Error::Validation) do
        acting_as(:agent) { Evidence.recording({ kind: "tracker_done" }, prov: "doc") { tasks(:forno).close(evidence: it, prov: "doc", source: "SRC-0904") } }
      end
    end
    assert tasks(:forno).reload.open?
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
