require "test_helper"

class Task::NotableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "adds a note signed by who wrote it" do
    task = tasks(:forno)
    note = acting_as(:agent) { task.add_note("O bombeiro pediu a nota fiscal.", prov: "doc", source: "SRC-0005") }

    assert_equal [ "O bombeiro pediu a nota fiscal.", "agent" ], [ note.body, note.author ]
    assert_equal [ "task_noted", { "note" => "O bombeiro pediu a nota fiscal." } ],
      [ task.events.sole.action, task.events.sole.particulars ]
  end

  test "keeps a note with unicode separators as written" do
    note = acting_as(:owner) { tasks(:forno).add_note("linha\u2028outra\u0085mais\u2029fim") }

    assert_equal "linha\u2028outra\u0085mais\u2029fim", note.reload.body
  end

  test "refuses an empty note" do
    [ nil, "", " \u2028 " ].each do |body|
      assert_raises(ActiveRecord::RecordInvalid, body.inspect) { acting_as(:owner) { tasks(:forno).add_note(body) } }
    end
    assert_empty Event.all
  end

  test "removes a note and records what it said" do
    task = tasks(:forno)
    acting_as(:owner) { task.remove_note(task_notes(:forno_rachadura)) }

    assert_empty task.notes
    assert_equal [ "task_note_removed", { "note" => "Heitor-demo viu uma rachadura na base." } ],
      [ task.events.sole.action, task.events.sole.particulars ]
  end

  test "removes only its own notes" do
    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { tasks(:cardapio).remove_note(task_notes(:forno_rachadura)) } }
    assert TaskNote.exists?(task_notes(:forno_rachadura).id)
  end
end
