require "test_helper"

# What each event of the owner's decided about a task, whatever verb it was written under (Task::Decisions; D-11, #70).
class Task::DecisionsTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reads his Brain 2 edits by what they changed" do
    keep.update_columns(title: "Forno novo", link: nil)
    keep.blocker_links.create!(blocker: third)
    imported "v2_action_opened", "agent", title: "Forno velho", link: "https://dona.example/forno", blocked_by: [ "A-904" ]
    imported "v2_action_updated", "agent", priority: "alta"
    imported "v2_action_updated", "owner", title: "Forno novo", clear: [ "effort_min" ], blocked_by: [ third.code ], people_add: [ "caio-demo" ]
    keep.involvements.create!(person: people(:caio_demo))

    [ -> { keep.revise({ title: "Forno velho" }, **provenance_of(:agent)) }, -> { keep.uninvolve("caio-demo", **provenance_of(:agent)) },
      -> { keep.remove_blocker(third, **provenance_of(:agent)) }, -> { keep.add_blocker("TASK-0904", **provenance_of(:agent)) } ].each do |back|
      assert_raises(Brain::Error::GateRequired) { acting_as(:agent, &back) }
    end
    acting_as(:agent) { keep.revise({ priority: "normal", title: "Outro forno" }, **provenance_of(:agent)) }
  end

  test "reads a word on a person as one on who they were merged into" do
    acting_as(:owner) { keep.involve("caio-demo") }
    people(:caio_demo).update_columns(merged_into_id: people(:sonia_demo).id)
    keep.involvements.find_by!(person: people(:caio_demo)).then { |seat| seat.update_columns(person_id: people(:sonia_demo).id) }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { keep.uninvolve("sonia-demo", **provenance_of(:agent)) } }
  end

  # The table is the answer for every event that writes a task's fields: a new one says what it decides, or why it does not.
  test "has an answer for every event that writes a task's fields" do
    core = Task.declared_acts.keys.map { "task_#{it}" }
    brain2 = Rails.root.join("app/models/brain2/fold.rb").read.scan(/"action\.(\w+)"/).flatten.uniq.map { "v2_action_#{it}" }
    people = %w[ person_merged person_unmerged ]

    assert_equal (core + brain2 + people).sort, Task::Decisions::DECIDES.keys.sort
    assert_operator brain2.size, :>=, 5
    Task::Decisions::DECIDES.each { |action, answer| assert answer.is_a?(Symbol) ? Task::Decisions.new(keep).respond_to?(answer, true) : answer.present?, action }
  end

  # The people's merge and the import are the only writers outside the task's own files, and both are in the table. It reads
  # the source, so it sees `Task.` queries, the rows' own names and a variable named for a task (`task`, `duplicate`, `target`…);
  # it misses a task held under any other name. A field a merge writes is the matrix's to hold (owner_matrix_test.rb).
  test "has no other file that writes a task's columns or its rows" do
    held = "(?:task|duplicate|dup|keep|blocker|blocked|target|into)"
    writes = /\bTask\.(?:where|find)[^\n]*\.update|\bTask\.create|TaskBlock\.\w*create|\binvolvements\.create|\bblocker_links\.create|\b#{held}\.(?:update|update!|update_columns?|update_attribute|save!?|toggle!)\b/
    writers = Dir[Rails.root.join("{app,lib,extensions}/**/*.rb")].select { File.read(it).match?(writes) }.map { it.delete_prefix("#{Rails.root}/") }

    assert_equal %w[ app/models/brain2/writer.rb app/models/person/mergeable.rb ], writers.reject { it.start_with?("app/models/task.rb", "app/models/task/") }.sort
    [ "task.update!(title:)", "target.update_columns(link:)", "Task.where(id:).update_all(status:)" ].each { assert_match writes, it }
  end

  private
    def keep = Task.find_by_code!("TASK-0901")
    def third = Task.find_by_code!("TASK-0902")

    def imported(action, by, **data)
      Event.create!(action:, eventable: keep, code: keep.code, presence: "owner", actor_kind: "import", occurred_on: Date.current,
        particulars: { "v2" => { "type" => action.delete_prefix("v2_").sub("_", "."), "by" => by, "data" => data.deep_stringify_keys } })
    end
end
