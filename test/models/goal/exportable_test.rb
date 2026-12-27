require "test_helper"

# The folder of one goal (P6-04, C-09; ADR-0029 items 26 to 31): his choice in person, with the general one while he chose none,
# and never a file of his, or of another goal, written over in it.
class Goal::ExportableTest < ActiveSupport::TestCase
  include DiskFixtures, GoalFolderFixtures

  test "writes brain-goal.md and brain-goal.html in the goal's folder, and the others' in the general one" do
    choose(his)
    export = write

    assert_equal %w[ brain-goal.html brain-goal.md ], names(his)
    assert_equal [ his.to_s, "brain-goal.md" ], [ export.folder.to_s, export.file_name("md") ]
    write(goal: other_goal)
    assert_equal %w[ brain-goal-92.html brain-goal-92.md ], names(folder)

    goal.update_columns(title: "Dois")
    second = write
    assert_equal [ export, %w[ md html ] ], [ second.previous, second.replaced ]
    assert_match "# Dois", his.join("brain-goal.md").read
    undo(exported(second))
    assert_no_match "# Dois", his.join("brain-goal.md").read
  end

  test "is chosen by him in person alone, with its undo, and says no folder in the activity" do
    %i[ agent relay unattended system ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { choose(his, as: who) }
    end
    2.times { choose(his) }
    event = goal.events.where(action: "goal_export_folder_changed").sole
    assert_no_match chosen_folder.to_s, ApplicationController.helpers.activity_fields(event).to_json

    assert_raises(Brain::Error::ForbiddenPresence) { undo(event, as: :relay) }
    undo(event)
    assert_nil goal.reload.export_folder
    acting_as(:owner) { goal.revise(title: "Outro título") }
    choose(his)
    undo(goal.events.find_by!(action: "goal_revised"))
    assert_equal his.to_s, goal.reload.export_folder, "a change of the goal and one of its folder do not stand in each other's way"
    choose("")
    assert_nil goal.reload.export_folder
  end

  test "keeps the folder out of what an agent revises, and of a removal's details" do
    assert_raises(ArgumentError) { acting_as(:owner) { goal.revise(export_folder: his.to_s) } }
    fresh = acting_as(:owner) { Goal.add(title: "Feira de rua") }
    choose(his, goal: fresh)
    acting_as(:owner) { fresh.remove(reason: "engano") }
    removal = Event.find_by!(action: "goal_removed", code: fresh.code)
    assert_no_match chosen_folder.to_s, ApplicationController.helpers.activity_fields(removal).to_json
    undo(removal)
    assert_equal his.to_s, Goal.find_by!(code: fresh.code).export_folder
  end

  test "uses the general folder for its own address, and refuses another's, Brain's and one that is none" do
    acting_as(:owner) { Preference.current.change_export_folder(his("geral").to_s) }
    choose(his)
    choose(his("geral"))
    assert_nil goal.reload.export_folder

    choose(his)
    error = assert_refused(:folder_taken) { choose(his, goal: other_goal) }
    assert_match "GOAL-91", error.message
    his.join("nota.md").write("dele")
    chosen_folder.join("atalho").make_symlink(his)
    assert_refused(:folder_taken) { choose(chosen_folder.join("atalho"), goal: other_goal) }
    { Export::Folder.default_path => :folder_brains, Health::Checks.machine.data_dir => :folder_brains, his.join("nota.md") => :folder_not_one,
      chosen_folder.join("nada") => :folder_missing, "notas" => :folder_relative }.each do |path, reason|
      assert_refused(reason) { choose(path, goal: other_goal) }
    end
    assert_nil other_goal.reload.export_folder
  end

  test "refuses the folders where Brain keeps versions and drafts, in whichever folder and case" do
    write
    write(goal: other_goal)
    [ ".previous", ".entrada", ".previous/notas" ].each do |name|
      inside = his.join(name).tap(&:mkpath)
      assert_equal :folder_brains, assert_raises(Export::Refused) { choose(inside) }.reason, name
    end
    assert_nil goal.reload.export_folder
  end

  test "never writes over a file of his, one he changed, or another goal's" do
    choose(his)
    his.join("brain-goal.md").write("dele")
    before = texts(his)
    assert_match "brain-goal.md", assert_refused(:not_ours) { write }.message
    assert_equal before, texts(his)

    his.join("brain-goal.md").delete
    write
    his.join("brain-goal.html").open("a") { it.write("anotação dele") }
    before = texts(his)
    goal.update_columns(title: "Dois")
    assert_refused(:not_ours) { write }
    assert_equal before, texts(his)

    choose("")
    choose(his, goal: other_goal)
    assert_match "GOAL-91", assert_refused(:other_goals) { write(goal: other_goal) }.message
    assert_equal before, texts(his)
    his.children.select(&:file?).each(&:delete)
    assert_equal "feito", write(goal: other_goal).status
  end

  test "refuses an undo of a choice that another goal's folder has taken since" do
    choose(his)
    choose("")
    away = goal.events.where(action: "goal_export_folder_changed").last
    choose(his, goal: other_goal)

    assert_raises(Brain::Error) { undo(away) }
    assert_nil goal.reload.export_folder
  end

  test "comes back from a removal to the general folder when another goal took its own meanwhile" do
    fresh = acting_as(:owner) { Goal.add(title: "Feira de domingo") }
    choose(his, goal: fresh)
    acting_as(:owner) { fresh.remove(reason: "engano") }
    choose(his, goal: other_goal)

    undo(Event.find_by!(action: "goal_removed", code: fresh.code))
    assert_nil Goal.find_by!(code: fresh.code).export_folder
    assert_equal his.to_s, other_goal.reload.export_folder
  end

  test "refuses a folder that went away, turned into a link or takes no file, and goes on once it is back" do
    choose(his)
    write
    away = chosen_folder.join("fora")
    his.rename(away)
    assert_refused(:folder_missing) { write }
    chosen_folder.join("contadora").make_symlink(away)
    assert_refused(:folder_moved) { write }
    chosen_folder.join("contadora").delete
    away.rename(chosen_folder.join("contadora"))
    his.chmod(0o500)
    assert_refused(:folder_read_only) { write }
    his.chmod(0o000)
    assert_refused(:folder_read_only) { write }
    his.chmod(0o700)
    assert_equal "feito", write.status
  ensure
    his.chmod(0o700)
  end

  test "undoes and redoes an export in the folder it went to, though the goal's changed since" do
    general = write
    choose(his)
    own = write
    assert_nil own.previous, "in another folder it replaces nothing"
    choose(his("outra"))

    back = undo(exported(own))
    assert_equal [ [], %w[ brain-goal-91.html brain-goal-91.md ] ], [ names(his), names(folder) ]
    undo(back)
    assert_equal %w[ brain-goal.html brain-goal.md ], names(his)
    undo(exported(general))
    assert_empty names(folder)
    assert_empty names(his("outra"))
  end

  test "keeps apart the versions of a folder that was the goal's and is now the general one" do
    choose(his)
    own = write
    choose("")
    acting_as(:owner) { Preference.current.change_export_folder(his.to_s) }

    assert_nil write.previous
    assert_equal %w[ brain-goal-91.html brain-goal-91.md brain-goal.html brain-goal.md ], names(his)
    undo(exported(own))
    assert_equal %w[ brain-goal-91.html brain-goal-91.md ], names(his)
  end

  test "remembers Drive for each goal, and lets an agent send to no folder he did not give that goal" do
    open_the_drive
    write(drive: FakeDocs::LINK)
    assert_equal [ true, false ], [ write.drive.asked?, write(goal: other_goal).drive.asked? ]
    assert_equal true, write(as: :relay, drive: FakeDocs::LINK).drive.asked?

    [ [ goal, "https://drive.google.com/drive/folders/1OutraPasta_demo" ], [ other_goal, FakeDocs::LINK ] ].each do |subject, link|
      assert_no_difference(-> { Export.count }) { assert_raises(Brain::Error::ForbiddenPresence) { write(goal: subject, as: :relay, drive: link) } }
    end
    assert_not write(as: :relay, drive: "").drive.asked?
    assert_not write.drive.asked?
    assert_equal FakeDocs::FOLDER_ID, Export.last_folder("goal", goal.code)
  end

  test "sends to Drive the Markdown alone, never the page" do
    open_the_drive
    choose(his)
    export = write(drive: FakeDocs::LINK)
    send_it(export)

    assert_equal his.join("brain-goal.md").read.chomp + "\n\n", doc[:text]
    assert_no_match(/<!DOCTYPE/i, fresh(export).payload.to_json)
  end
end
