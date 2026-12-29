require "test_helper"

# ADR-0003's policy as a table: the command's class × who speaks × the evidence gives allowed, or the refusal code.
# Written out here, cell by cell, so a change to Autonomy::Policy::TABLE shows up as a diff against the ruling.
class Autonomy::PolicyTest < ActiveSupport::TestCase
  VOICES = %w[ owner relay agent unattended system extension phone ].freeze

  # nil is allowed; :hard_signal is allowed on a hard signal and `gate_required` on anything else (D-01); :verdict is
  # allowed only with a decider's yes attached, for the verbs that declare it (G-08, P5-08), and `gate_required` without
  # one. An extension acting for itself (P1-17, R7) never gets more than an agent alone: it never approves and never
  # lowers a gate. The owner at his phone does only what the command running says a phone may (:declared), and never opens a door nor
  # approves (ADR-0035 item 9).
  EXPECTED = {
    #                 owner relay agent                  unattended             system                 extension       phone
    "fact" => [ nil, nil, nil, nil, nil, nil, :declared ],
    "autonomous" => [ nil, nil, :hard_signal, :hard_signal, nil, :hard_signal, :declared ],
    "owner_act" => [ nil, nil, :verdict, "forbidden_presence", nil, "gate_required", :declared ],
    "door" => [ nil, nil, "gate_required", "forbidden_presence", "forbidden_presence", "gate_required", "forbidden_presence" ],
    "approval" => [ nil, nil, "gate_required", "forbidden_presence", "forbidden_presence", "gate_required", "forbidden_presence" ]
  }.freeze

  HARD_SIGNALS = %w[ tracker_done pr_merged meeting_happened owner_said ].freeze
  # No evidence, and the guesses that never count as one (ADR-0003: "anything else is a guess").
  GUESSES = [ nil, "", "palpite", "agent_inference", "Tracker_Done", "pr_opened" ].freeze

  EXPECTED.each do |kind, row|
    VOICES.zip(row).each do |voice, cell|
      test "answers #{kind} from #{voice}" do
        (HARD_SIGNALS + GUESSES).each do |evidence|
          expected = case cell
          when :hard_signal then "gate_required" unless HARD_SIGNALS.include?(evidence)
          when :verdict then "gate_required"
          when :declared then "forbidden_presence"
          else cell
          end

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

  test "opens a fact and an act of his to his phone inside a command that says so, and a door or a yes never" do
    allowed = Autonomy::Policy::TABLE.keys.select { Autonomy::Policy.refusal(it, voice: "phone", declared: true).nil? }

    assert_equal %w[ fact autonomous owner_act ], allowed
    assert_equal "forbidden_presence", Autonomy::Policy.refusal("fact", voice: "phone", declared: "true")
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

  test "lets an agent alone make an owner act only with a decider's yes attached, and nobody else" do
    assert_nil Autonomy::Policy.refusal("owner_act", voice: "agent", verdict: true)
    assert_equal "gate_required", Autonomy::Policy.refusal("owner_act", voice: "agent", verdict: false)
    assert_equal "gate_required", Autonomy::Policy.refusal("owner_act", voice: "extension", verdict: true)
    assert_equal "forbidden_presence", Autonomy::Policy.refusal("owner_act", voice: "unattended", verdict: true)

    { "fact" => nil, "autonomous" => "gate_required", "door" => "gate_required", "approval" => "gate_required" }.each do |kind, refusal|
      assert_equal [ refusal ], [ Autonomy::Policy.refusal(kind, voice: "agent", verdict: true) ], kind
    end
  end

  test "honours a verdict only on the verbs that declare it" do
    decided = Task.declared_acts.select { |_verb, act| act.decided }.keys

    assert_equal %w[ dropped merged ], decided.sort
    verdict = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: nil, provider: "hindsight", model: "hs-decide-1-flash")

    acting_as(:agent) do
      error = assert_raises(ArgumentError) { tasks(:forno).track_event(:closed, prov: "doc", source: "SRC-0904", verdict:) }
      assert_match "declares it", error.message
      error = assert_raises(ArgumentError) { tasks(:forno).track_event(:merged, prov: "doc", verdict: { answer: "yes" }) }
      assert_match "Verdict", error.message
    end
    assert_empty Event.all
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

  test "lets nobody but a run with nobody present do a door's declared action by itself, and that run no other" do
    setting = Struct.new(:door) { def unattended?(action) = action == :remove_closed }.new("focus")
    assert_nil acting_as(:unattended) { Autonomy::Policy.authorize_unattended(setting, :remove_closed) }

    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Autonomy::Policy.authorize_unattended(setting, :create) } }
    assert_match(/\Afocus\.create: /, error.message)
    %i[ owner relay agent system ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { Autonomy::Policy.authorize_unattended(setting, :remove_closed) } }
    end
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
