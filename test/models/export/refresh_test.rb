require "test_helper"

# Auto-sync's refresh of the goals' exports (P6-04, C-09, D-10): the local files alone, with its undo, and nothing of his taken.
class Export::RefreshTest < ActiveSupport::TestCase
  include DiskFixtures, GoalFolderFixtures

  teardown { @put_back&.call }

  test "refreshes only what changed since, in the goal's folder and in the general one, and says which" do
    choose(his)
    write
    write(goal: other_goal)
    assert_equal I18n.t("auto_sync.steps.exports.same"), refresh.message

    goal.update_columns(title: "Título novo")
    assert_equal "Atualizadas: GOAL-91.", refresh.message
    assert_match "# Título novo", his.join("brain-goal.md").read
    assert_equal I18n.t("auto_sync.steps.exports.same"), refresh.message

    event = Event.where(action: "export_refreshed").sole
    assert_equal [ "system", "sistema" ], [ event.presence, event.prov ]
    assert_equal "Atualizou a exportação de GOAL-91", ApplicationController.helpers.activity_summary(event)
    assert_no_match chosen_folder.to_s, ApplicationController.helpers.activity_fields(event).to_json
  end

  test "is undone by him, stays undone until the goal changes again, and is redone" do
    write
    before = placed
    goal.update_columns(title: "Título novo")
    refresh
    after = placed
    event = Event.where(action: "export_refreshed").sole
    assert_raises(Brain::Error) { undo(event, as: :unattended) }

    back = undo(event)
    assert_equal before, placed
    assert_equal I18n.t("auto_sync.steps.exports.same"), refresh.message
    assert_equal before, placed
    undo(back)
    assert_equal after, placed
    undo(Export.last.events.last)
    goal.update_columns(title: "Outro ainda")
    refresh
    assert_match "# Outro ainda", place.read
  end

  test "makes none he did not make: never exported, undone, or in a folder he left" do
    assert_nil refresh.message
    undo(exported(write))
    goal.update_columns(title: "Título novo")
    write(goal: other_goal)
    choose(his, goal: other_goal)
    other_goal.update_columns(title: "Outro título")

    assert_no_difference(-> { Export.count }) { refresh }
    assert_empty names(his)
  end

  test "leaves the folder of now empty where he undid the export, though one still stands in the folder of before" do
    write
    choose(his)
    undo(exported(write))
    goal.update_columns(title: "Título novo")

    assert_no_difference(-> { Export.count }) { refresh }
    assert_empty names(his)
  end

  test "leaves a file of his and a folder that is away as they are, says so by the goal, and does the others" do
    choose(his)
    write
    write(goal: other_goal)
    [ goal, other_goal ].each { it.reload.update_columns(title: "Título novo") }
    his.join("brain-goal.md").write("dele")

    message = refresh.message
    assert_match(/\AAtualizadas: GOAL-92\. Não atualizadas: GOAL-91 \(O arquivo “brain-goal\.md”/, message)
    assert_equal "dele", his.join("brain-goal.md").read
    his.rename(chosen_folder.join("fora"))
    assert_match(/GOAL-91 \(A pasta de exportação não está neste computador agora/, refresh.message)
    assert_no_match chosen_folder.to_s, refresh.message
  end

  test "puts back no file he removed, says so once, and goes on after his own press" do
    choose(his)
    write
    his.children.select(&:file?).each(&:delete)
    goal.update_columns(title: "Título novo")

    assert_no_difference(-> { Export.count }) do
      assert_match(/\ANão atualizadas: GOAL-91 \(Os arquivos exportados não estão mais na pasta/, refresh.message)
      2.times { assert_equal I18n.t("auto_sync.steps.exports.same"), refresh.message }
    end
    assert_empty names(his)

    write
    assert_equal %w[ brain-goal.html brain-goal.md ], names(his)
    goal.update_columns(title: "Outro título")
    assert_equal "Atualizadas: GOAL-91.", refresh.message
  end

  test "writes nothing in an empty folder standing where his was, and goes on when the disk is back" do
    choose(his)
    write
    away = chosen_folder.join("disco")
    2.times do |time|
      goal.update_columns(title: "Título #{time}")
      his.rename(away)
      his.mkpath
      assert_match "Os arquivos exportados não estão mais na pasta", refresh.message
      assert_empty his.children

      his.rmdir
      away.rename(his)
      assert_equal "Atualizadas: GOAL-91.", refresh.message
      assert_match "# Título #{time}", his.join("brain-goal.md").read
    end
  end

  { "md" => "html", "html" => "md" }.each do |removed, left|
    test "refreshes the #{left} alone when he removed the #{removed}, until his own press writes both" do
      choose(his)
      write
      before = his.join("brain-goal.#{left}").binread
      his.join("brain-goal.#{removed}").delete
      goal.update_columns(title: "Título novo")

      assert_equal "Atualizadas: GOAL-91.", refresh.message
      assert_equal [ "brain-goal.#{left}" ], names(his)
      assert_match "Título novo", his.join("brain-goal.#{left}").read
      assert_empty his.join(".previous").glob("*.#{removed}"), "nor a copy of it"
      assert_equal I18n.t("auto_sync.steps.exports.same"), refresh.message

      back = undo(Event.where(action: "export_refreshed").sole)
      assert_equal({ "brain-goal.#{left}" => before }, texts(his))
      undo(back)
      assert_equal [ "brain-goal.#{left}" ], names(his)

      goal.update_columns(title: "Mais um")
      refresh
      assert_equal [ "brain-goal.#{left}" ], names(his)
      write
      assert_equal %w[ brain-goal.html brain-goal.md ], names(his)
    end
  end

  test "keeps what waited for Drive, held with the reason, when he removed the Markdown it would send" do
    open_the_drive
    write(drive: FakeDocs::LINK)
    place.delete
    goal.update_columns(title: "Título novo")
    refresh

    assert_equal "held", fresh(Export.last).standing
    assert_equal I18n.t("exports.refusals.drive_file_gone"), fresh(Export.last).trouble
  end

  test "never sends to Drive: what waited there still waits, now with the new text, and what was sent asks for nothing" do
    open_the_drive
    first = write(drive: FakeDocs::LINK)
    goal.update_columns(title: "Título novo")
    refresh
    second = Export.last

    assert_equal [ "not_standing", "waiting" ], [ first, second ].map { fresh(it).standing }
    assert_match "# Título novo", fresh(second).payload["content"]
    assert_equal 0, runs_of_the_agent
    undo(second.events.find_by!(action: "export_refreshed"))
    assert_equal "waiting", fresh(first).standing

    send_it(first)
    goal.update_columns(title: "Mais um")
    refresh
    assert_equal [ 1, "not_asked" ], [ runs_of_the_agent, fresh(Export.last).standing ]
    assert write.drive.asked?, "his own last choice is what is remembered"
  end

  test "waits while a send of that export is under way" do
    open_the_drive
    export = write(drive: FakeDocs::LINK)
    approve(export)
    goal.update_columns(title: "Título novo")

    assert_no_difference(-> { Export.count }) { assert_match "Um envio ao Drive está em andamento", refresh.message }
  end

  test "goes on past a goal whose document fails, which it reports, and one that is gone" do
    [ goal, other_goal, goals(:segundo_ponto) ].each do
      write(goal: it)
      it.update_columns(title: "Título novo")
    end
    Export.where(subject_code: "GOAL-93").update_all(subject_code: "GOAL-99")
    fail_the_document_of("GOAL-91")

    reported = assert_error_reported(IOError) do
      assert_equal "Atualizadas: GOAL-92. Não atualizadas: GOAL-91 (a exportação falhou ao ser montada)", refresh.message
    end
    assert reported.handled?
  end

  private
    def fail_the_document_of(code)
      whole = Goal.instance_method(:export_document)
      Goal.define_method(:export_document) { self.code == code ? raise(IOError, "o forno apagou") : whole.bind_call(self) }
      @put_back = -> { whole.owner == Goal ? Goal.define_method(:export_document, whole) : Goal.remove_method(:export_document) }
    end
end
