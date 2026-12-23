require "test_helper"

# What the owner decided in Brain 2 is his word here too (D-11, #70): each type answers for each of its events there, as a verb of
# its own that says the same, or says why the event holds no word of his.
class Brain2WordsTest < ActiveSupport::TestCase
  # Whose events each family of Brain 2's ledger are (Brain2::History#eventable_of).
  FAMILIES = { "person" => "Person", "action" => "Task", "decision" => "Decision", "delivery" => "Win", "deliverable" => "Deliverable", "artifact" => "Artifact",
    "proposal" => "Proposal", "question" => "Question", "area" => "Area", "doc" => "DocLink", "process" => "Processes::Process", "opportunity" => "Opportunities::Opportunity" }.freeze
  NO_RECORD = { "progress" => "declared on a goal or a project, whose every change is an owner act", "plan" => "as progress", "onboarding" => "no record", "message" => "history",
    "share" => "history", "focus" => "history", "connector" => "history", "run" => "history", "feedback" => "history", "ids" => "no record" }.freeze

  test "answers for every event of Brain 2 on the type it is about" do
    actions = Brain2Import::Ledger::TYPES.keys.group_by { it.split(".").first }
    assert_equal actions.keys.sort, (FAMILIES.keys + NO_RECORD.keys).sort

    FAMILIES.each do |family, type|
      assert_equal actions[family].map { "v2_#{it.tr(".", "_")}" }.sort, type.constantize.brain2_reading.to_h[:actions].to_h.keys.sort, "#{type}: say in its `brain2_words` what each decides"
    end
  end

  test "has an answer from every type whose acts, or titles, the owner's word holds" do
    held = eventables.select { it.title_ending || it.declared_acts.values.any?(&:opposite) }

    assert_empty held.reject(&:brain2_reading).map(&:name), "declare its `brain2_words`, or `none:` and why"
    assert_operator held.size, :>=, 11
  end

  test "names verbs that the owner's word is about, or a reason" do
    (eventables.select(&:brain2_reading) - [ Task ]).each do |type| # a task's reader is its own (Task::Decisions)
      reading, opposed = type.brain2_reading, type.declared_acts.flat_map { |verb, act| [ verb, *act.opposite ] if act.opposite }.compact
      verbs, reasons = reading[:actions].values.partition { it.is_a?(Symbol) }

      assert_empty verbs.map(&:to_s) - opposed, type.name
      assert reasons.all?(&:present?) && (reading[:actions].any? || reading[:none].present?), type.name
    end
  end

  private
    def eventables
      Rails.application.eager_load!
      ApplicationRecord.descendants.select { it.respond_to?(:brain2_reading) && !it.abstract_class? && it.declared_acts.any? }
    end
end
