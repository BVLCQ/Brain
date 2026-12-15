require "test_helper"

class PlanChangeTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "needs the diff, the reason and the approval, and a quote when an agent relays it" do
    change = PlanChange.new(node_code: "GOAL-91", kind: "revised", diff: "GOAL-91 editado", reason: "pausa", changed_on: Date.new(2026, 12, 14),
      approval_presence: "owner")
    assert change.valid?

    change.approval_presence = "agent"
    assert_not change.valid?
    change.approval_quote = "pode congelar"
    assert change.valid?

    [ { diff: "" }, { reason: nil }, { kind: "moved" }, { approval_presence: "unattended" } ].each do |attributes|
      assert_not PlanChange.new(change.attributes.merge(attributes.stringify_keys)).valid?, attributes.inspect
    end
  end

  # The changes outlive the node they were about, held by its code (C-04).
  test "keeps the changes of a removed node" do
    acting_as(:owner) { Goal.add(title: "Criado por engano").remove }

    assert_equal [ "added", "removed" ], PlanChange.where(node_code: "GOAL-1").chronologically.pluck(:kind)
    assert_equal %w[ goal_added goal_removed ], Event.where(code: "GOAL-1").order(:id).pluck(:action)
  end
end
