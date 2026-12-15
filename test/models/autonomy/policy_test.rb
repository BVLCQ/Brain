require "test_helper"

# ADR-0003's policy as a table: the command's class × who speaks × the evidence gives allowed, or the refusal code.
# Written out here, cell by cell, so a change to Autonomy::Policy::TABLE shows up as a diff against the ruling.
class Autonomy::PolicyTest < ActiveSupport::TestCase
  VOICES = %w[ owner relay agent unattended system extension ].freeze

  # nil is allowed; :hard_signal is allowed on a hard signal and `gate_required` on anything else (D-01). An extension
  # acting for itself (P1-17, R7) never gets more than an agent alone: it never approves and never lowers a gate.
  EXPECTED = {
    #                 owner relay agent                  unattended             system                 extension
    "fact" => [ nil, nil, nil, nil, nil, nil ],
    "autonomous" => [ nil, nil, :hard_signal, :hard_signal, nil, :hard_signal ],
    "owner_act" => [ nil, nil, "gate_required", "forbidden_presence", nil, "gate_required" ],
    "door" => [ nil, nil, "gate_required", "forbidden_presence", "forbidden_presence", "gate_required" ],
    "approval" => [ nil, nil, "gate_required", "forbidden_presence", "forbidden_presence", "gate_required" ]
  }.freeze

  HARD_SIGNALS = %w[ tracker_done pr_merged meeting_happened owner_said ].freeze
  # No evidence, and the guesses that never count as one (ADR-0003: "anything else is a guess").
  GUESSES = [ nil, "", "palpite", "agent_inference", "Tracker_Done", "pr_opened" ].freeze

  EXPECTED.each do |kind, row|
    VOICES.zip(row).each do |voice, cell|
      test "answers #{kind} from #{voice}" do
        (HARD_SIGNALS + GUESSES).each do |evidence|
          expected = cell == :hard_signal ? ("gate_required" unless HARD_SIGNALS.include?(evidence)) : cell

          refusal = Autonomy::Policy.refusal(kind, voice:, evidence:)

          if expected
            assert_equal expected, refusal, "#{kind} × #{voice} × #{evidence.inspect}"
          else
            assert_nil refusal, "#{kind} × #{voice} × #{evidence.inspect}"
          end
        end
      end
    end
  end

  test "covers every class and every voice, and nothing else" do
    assert_equal EXPECTED.keys, Autonomy::Policy::TABLE.keys
    assert_equal Autonomy::Policy::KINDS + [ "approval" ], Autonomy::Policy::TABLE.keys
    Autonomy::Policy::TABLE.each_value { assert_equal VOICES, it.keys }
  end

  test "takes the hard signals from Evidence, and the classes from the extension catalog" do
    assert_equal HARD_SIGNALS, Evidence::KINDS
    assert_equal Brain::Extensions::Points::KINDS - [ "read" ], Autonomy::Policy::KINDS
  end

  test "refuses a presence it does not know" do
    [ nil, "", "nightly", "dono" ].each do |voice|
      assert_equal "forbidden_presence", Autonomy::Policy.refusal("fact", voice:), voice.inspect
    end
  end

  test "reads who speaks from Current, and raises the refusal with its code" do
    assert_nil acting_as(:relay) { Autonomy::Policy.authorize("door", action: "export_published") }

    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Autonomy::Policy.authorize("door", action: "export_published") } }
    assert_equal "export_published: o que sai da máquina precisa da aprovação do dono", error.message
    assert_equal [ "gate_required", 403, 4 ], [ error.code, error.status, error.exit_code ]

    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Autonomy::Policy.authorize("approval", action: "approval_granted") } }
    assert_equal [ "forbidden_presence", 403, 4 ], [ error.code, error.status, error.exit_code ]

    assert_raises(Brain::Error::ForbiddenPresence) { Current.set(presence: nil) { Autonomy::Policy.authorize("fact", action: "task_opened") } }
  end

  test "lets an agent alone make an autonomous change on a hard signal, and only then" do
    acting_as(:agent) do
      assert_nil Autonomy::Policy.authorize("autonomous", action: "task_closed", evidence: "pr_merged")

      error = assert_raises(Brain::Error::GateRequired) { Autonomy::Policy.authorize("autonomous", action: "task_closed") }
      assert_match "o agente propõe em vez de fazer sozinho", error.message
    end
  end

  test "is enforced on every event of a declared verb, with the evidence kept on the event" do
    acting_as(:agent) do
      assert_raises(Brain::Error::GateRequired) { tasks(:forno).close(how: "conferido", prov: "doc", source: "SRC-0904") }
      assert_raises(Brain::Error::GateRequired) { tasks(:forno).reload.drop(reason: "não precisa", prov: "doc") }
      assert_raises(ArgumentError) { tasks(:forno).reload.close(evidence: "tracker_done", prov: "doc", source: "SRC-0904") }

      tasks(:forno).reload.close(how: "conferido", evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904")
    end

    closing = tasks(:forno).events.sole
    assert_equal [ "task_closed", evidences(:forno_conferido).id ], [ closing.action, closing.particulars["evidence_id"] ]
    assert_equal evidences(:forno_conferido), closing.evidence
  end
end
