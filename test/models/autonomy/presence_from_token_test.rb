require "test_helper"

# Brain 2's test_nightly_flag.py, adapted to presence from the token (D-10, L-02). Brain 2 read BRAIN_NIGHTLY and
# BRAIN_AGENT from the environment; Brain 3 reads who acts from Current, which authentication sets from the session or
# the token. So no value of those variables changes anything: the owner's session approves with any of them set, and
# an unattended token is refused with all of them unset. test/static/no_presence_from_env_test.rb keeps code from
# reading them (Brain 2's SingleReaderGuardTest).
class Autonomy::PresenceFromTokenTest < ActiveSupport::TestCase
  include TaskTestHelper

  FLAGS = %w[ BRAIN_NIGHTLY BRAIN_AGENT ].freeze
  # Brain 2's truthy values and the ones it failed closed on (#232), then its falsy ones.
  TRUTHY = [ "1", "true", "TRUE", "True", "yes", "on", " yes ", "1 ", "y", "enabled", "2", "não", "ligado" ].freeze
  FALSY = [ nil, "", "0", "false", "FALSE", "no", "off", " off " ].freeze

  # test_ledger_accepts_owner_event_when_flag_is_falsy, turned around: the owner's token wins over any flag.
  test "lets the owner approve and act whatever the environment says" do
    TRUTHY.each do |value|
      with_flags(value) do
        acting_as(:owner) do
          Approval.grant(tasks(:forno), via: "ui")
          tasks(:forno).track_event :checked
        end
      end
    end

    assert_equal [ TRUTHY.size, TRUTHY.size ], [ Approval.count, tasks(:forno).events.where(action: "task_checked", actor_kind: "owner").count ]
  end

  # test_ledger_refuses_owner_event, EveryGateHonoursTruthyValuesTest: nobody's presence comes from the token alone.
  test "refuses an unattended run its approvals, owner events and owner acts whatever the environment says" do
    FALSY.each do |value|
      with_flags(value) do
        acting_as(:unattended) do
          assert_raises(Brain::Error::ForbiddenPresence) { Approval.grant(tasks(:forno), via: "cli") }
          assert_raises(Brain::Error::ForbiddenPresence) { Current.set(actor_kind: "owner") { tasks(:forno).track_event(:checked, prov: "doc") } }
          assert_raises(Brain::Error::ForbiddenPresence) { tasks(:forno).reload.drop(reason: "não precisa", prov: "doc") }
          assert_raises(Brain::Error::GateRequired) { tasks(:forno).reload.close(prov: "doc", source: "SRC-0904") }
        end
      end
    end

    assert tasks(:forno).reload.open?
    assert_empty Approval.all
    assert_empty Event.all
  end

  # The owner acts and doors of every Core model refuse an unattended run (Brain 2's 14 NIGHT_FORBIDDEN types).
  test "refuses an unattended run every owner act and door the Core declares" do
    acts = core_models.flat_map { |model| model.declared_acts.filter_map { |verb, act| [ model, verb ] if act.kind.in?(%w[ owner_act door ]) } }

    assert_includes acts, [ Task, "dropped" ]
    acts.each do |model, verb|
      assert_includes model.owner_act_verbs, verb, "#{model}##{verb}"
      assert_equal "forbidden_presence", Autonomy::Policy.refusal(model.declared_acts[verb].kind, voice: "unattended")
    end
  end

  test "lets an agent alone approve nothing whatever the environment says" do
    TRUTHY.first(2).each do |value|
      with_flags(value) { assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Approval.grant(tasks(:forno), via: "mcp") } } }
    end
  end

  private
    def core_models
      Rails.root.glob("app/models/*.rb").filter_map { File.basename(it, ".rb").camelize.safe_constantize }.select { it.is_a?(Class) && it < Eventable }
    end

    def with_flags(value)
      saved = FLAGS.index_with { ENV[it] }
      FLAGS.each { ENV[it] = value }
      yield
    ensure
      saved.each { |flag, old| ENV[flag] = old }
    end
end
