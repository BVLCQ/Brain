require "test_helper"

# The exports' record, its files and its undo (P6-03 part c; J-03, ADR-0029): what the database says and what is on the disk are
# the same after every act, and no file of the owner's is written over, moved or deleted.
class ExportTest < ActiveSupport::TestCase
  include DiskFixtures, ExportFixtures, UndoVoice

  test "writes both formats in Brain's own folder, records them by their digests, and remembers where they went" do
    export = export("O forno novo")

    assert_match "# O forno novo", place.read
    assert_match "<!DOCTYPE html>", place("html").read
    assert_equal [ "PUB-0001", "goal", GOAL, "feito", nil ], [ export.code, export.kind, export.subject_code, export.status, export.previous ]
    EXTENSIONS.each { assert_equal Digest::SHA256.file(place(it)).hexdigest, export.digests[it] }
    assert_equal({ "kind" => "goal", "subject" => GOAL }, exported(export).particulars)
    assert_equal({ "goal" => { "local" => true } }, Export::Defaults.current.kinds)
    assert_empty kept
    assert_equal 0o600, place.stat.mode & 0o777
  end

  test "exports twice, undoes and redoes, each file with its bytes as written at each step, by the owner and by his relay" do
    first, one = export("Um"), placed
    second, two = export("Dois"), placed
    assert_not_equal one, two
    assert_equal [ first, "PUB-0001" ], [ second.previous, exported(second).particulars["replaced"] ]

    %i[ owner relay ].each do |who|
      undone = undo(second.events.last, as: who)
      assert_equal [ one, "desfeito", "export_undone" ], [ placed, second.reload.status, undone.action ]
      redone = undo(undone, as: who)
      assert_equal [ two, "feito", "export_redone" ], [ placed, second.reload.status, redone.action ]
    end

    undo(second.events.last)
    undo(first.events.last)
    assert_equal({ "md" => nil, "html" => nil }, placed)
    assert_equal 4, kept.size
    undo(first.events.last)
    assert_equal one, placed
    assert_refused_undo(:other_stands, exported(first), code: export("Três").code)
  end

  test "keeps an undo right when nothing changed between two exports" do
    export("Um")
    same = placed
    second = export
    undo(exported(second))

    assert_equal same, placed
    export("Dois")
    undo(Export.last.events.last)
    assert_equal same, placed
  end

  test "is undone by the owner and his relay alone" do
    export("Um")
    assert_owner_undoes_alone export("Dois")
  end

  test "is his act: an agent alone is sent to his gate and an unattended run refused, with nothing written" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_no_difference(-> { Event.count }) { assert_raises(refusal) { export(as: who) } }
    end
    assert_not folder.exist?
    assert_equal "relay", export(as: :relay).events.sole.then { Event.find(it.id).quote ? "relay" : "" }
  end

  test "never touches what is not its own in the place: a file, a folder, a link, or another name's case" do
    export("Um").tap { undo(exported(it)) }
    just_before(File, :rename) { flunk "moved, if only for an instant" }
    {
      "a file of his" => ->(path) { path.write("do dono") },
      "a folder" => ->(path) { path.mkdir && path.join("nota.md").write("do dono") },
      "a link to a file of his" => ->(path) { chosen_folder.join("alvo.md").write("do dono") && path.make_symlink(chosen_folder.join("alvo.md")) },
      "a link to nothing" => ->(path) { path.make_symlink("/nada-demo") },
      "a pipe" => ->(path) { File.mkfifo(path) }
    }.each do |what, make|
      EXTENSIONS.each do |extension|
        make.(place(extension))
        before = everything
        assert_no_difference([ -> { Export.count }, -> { Event.count } ], "#{what} #{extension}") do
          assert_match place(extension).basename.to_s, assert_refused(:not_ours) { export("Dois") }.message
          assert_refused_undo(:not_ours, Export.last.events.last)
        end
        assert_equal before, everything, "#{what} #{extension}"
        place(extension).then { it.directory? && !it.symlink? ? it.rmtree : it.delete }
      end
    end
  end

  test "does not take its own file under a name he changed the case of" do
    export("Um")
    File.rename(place, folder.join("Brain-Goal-91.md"))
    before = everything

    if place.exist?
      assert_refused(:not_ours) { export("Dois") }
      assert_equal before, everything
    else
      export("Dois")
      assert_equal before.fetch(folder.join("Brain-Goal-91.md").to_s), folder.join("Brain-Goal-91.md").binread
    end
  end

  test "leaves a file he edited as it is, whether he exports again or undoes" do
    export("Um")
    second = export("Dois")
    place("html").write("minha versão")
    before = everything

    assert_refused(:not_ours) { export("Três") }
    assert_refused_undo :not_ours, exported(second)
    assert_equal [ before, "feito" ], [ everything, second.reload.status ]
  end

  test "undoes and exports past a file he moved or deleted, bringing back only what the export replaced" do
    export("Um")
    one = placed
    File.rename(place, folder.join("guardei.md"))
    second = export("Dois")
    place("html").delete

    undo(exported(second))
    assert_equal({ "md" => nil, "html" => one["html"] }, placed, "the Markdown was not there before the second export either")
    assert_equal one["md"], folder.join("guardei.md").binread
    assert_refused_undo :previous_gone, second.events.last
  end

  test "says so when the version before is no longer kept, and changes nothing" do
    export("Um")
    second = export("Dois")
    kept.first.write("mexido")
    before = everything

    assert_refused_undo :previous_gone, exported(second)
    assert_equal [ before, "feito", 1 ], [ everything, second.reload.status, second.events.count ]
  end

  test "gives back a file he saved between the look and the move" do
    export("Um")
    just_before(File, :rename) { |from, *| Pathname(from).write("salvo agora") }
    assert_refused(:not_ours) { export("Dois") }

    assert_equal "salvo agora", place.read
    assert_equal %w[ feito falhou ], Export.order(:id).pluck(:status)
    assert_equal "export_failed", Event.last.action
    assert_equal "system", Event.last.presence
  end

  test "never writes over a file that takes the name in between, and puts the version before back" do
    export("Um")
    one = placed
    just_after(File, :rename) { place.write("chegou agora") }
    assert_refused(:not_ours) { export("Dois") }
    assert_equal "chegou agora", place.read

    place.delete
    acting_as(:system) { Export.finish_owed }
    assert_equal one, placed
  end

  test "follows no link out of the folder in .previous" do
    folder.mkpath
    folder.join(".previous").make_symlink(chosen_folder)
    assert_refused(:previous_not_folder) { export }
    assert_empty chosen_folder.children

    folder.join(".previous").delete
    folder.join(".previous").write("do dono")
    assert_refused(:previous_not_folder) { export }
    assert_equal [ ".previous" ], folder.children(false).map(&:to_s)
  end

  # Each call that changes the folder, in order: the probe, the two drafts, the two that leave, the two that arrive.
  STEPS = [ *6.downto(0).map { [ :link, it ] }, [ :rename, 1 ], [ :rename, 0 ] ].freeze

  test "ends a full, read-only or failing disk in its own words at every step, with the version before in its place" do
    export("Um")
    one = placed
    errors = { Errno::ENOSPC => :disk_full, Errno::EROFS => :folder_read_only, Errno::EIO => :disk_failed }.cycle

    STEPS.each do |method, turn|
      error, reason = errors.next
      failing(method, turn, error) { assert_refused(reason) { export("Dois") } }
      assert_equal one, placed, "#{error} at #{method} #{turn}"
      assert_empty folder.glob("{,.previous/}*", File::FNM_DOTMATCH).select(&:file?).map(&:to_s) - EXTENSIONS.map { place(it).to_s }
    end
    assert_equal "Dois", export.then { place.read[/\A# (.+)/, 1] }
  end

  test "an undo the disk stops leaves the export standing, its files in their place" do
    export("Um")
    second, two = export("Dois"), placed

    [ [ :link, 0 ], [ :link, 1 ], [ :link, 4 ], [ :rename, 0 ], [ :rename, 1 ] ].each do |method, turn|
      failing(method, turn, Errno::EIO) { assert_refused_undo :disk_failed, exported(second) }
      assert_equal two, placed, "#{method} #{turn}"
    end
    undo(exported(second))
    assert_match "# Um", place.read
  end

  test "says a file still in the cloud is being synchronised" do
    export("Um")
    just_before(Original::Shelf, :sha256_of) { raise Errno::EDEADLK }
    assert_refused(:syncing) { export("Dois") }

    File.rename(place, folder.join(".brain-goal-91.md.icloud"))
    assert_refused(:syncing) { export("Dois") }
    assert_equal 1, Export.count
  end

  test "says the folder went away, and ends the export when it is back" do
    away = chosen_folder.sub_ext(".fora")
    acting_as(:owner) { Preference.current.change_export_folder(chosen_folder.to_s) }
    @folder = chosen_folder
    export("Um")
    one = placed

    just_before(File, :rename) { |*| chosen_folder.rename(away) }
    assert_refused(:folder_missing) { export("Dois") }
    assert_equal "falhou", Export.last.status
    assert_not_equal :undoable, exported(Export.last).undo_state
    assert_refused(:folder_missing) { export("Dois") }

    Export::FinishJob.perform_now
    away.rename(chosen_folder)
    Export::FinishJob.perform_now
    assert_equal one, placed
    export("Três")
    assert_match "# Três", place.read
  end

  test "deletes no version it does not know: he renames the folder, chooses it again, and does what the refusal says" do
    choose(chosen_folder)
    versions = %w[ Um Dois Três ].map { export(it) && placed }
    renamed = chosen_folder.sub_ext(".nova")
    chosen_folder.rename(renamed)
    choose(@chosen = renamed)

    kept_before = everything.select { |path, _| path.include?(".previous") }
    assert_equal 4, kept_before.size
    assert_refused(:not_ours) { export("Quatro") }
    EXTENSIONS.each { File.rename(place(it), folder.join("guardei.#{it}")) }
    fourth = export("Quatro")
    Export::FinishJob.perform_now
    assert_equal kept_before, everything.slice(*kept_before.keys)
    assert_equal versions.last["md"], folder.join("guardei.md").binread

    undo(exported(fourth))
    assert_equal kept_before, everything.slice(*kept_before.keys)
  end

  test "deletes and moves nothing of later versions once an older copy of the database is back" do
    export("Um")
    %w[ Dois Três Quatro ].each { export(it) }
    Event.connection.execute("DROP TRIGGER events_refuse_delete")
    later = Export.order(id: :desc).limit(3).to_a
    Event.where(eventable: later).delete_all
    later.each(&:delete)
    before = everything
    assert_equal 8, before.size

    Export::FinishJob.perform_now
    assert_refused(:not_ours) { export("Cinco") }
    assert_equal before, everything

    EXTENSIONS.each { File.rename(place(it), folder.join("guardei.#{it}")) }
    undo(exported(export("Cinco")))
    assert_empty before.values - everything.values, "every version is still there"
  end

  test "leaves a version he put back himself: after an undo, and over the one that stands" do
    first, one = export("Um"), placed
    undo(exported(first))
    place.binwrite(one["md"])
    before = everything
    Export::FinishJob.perform_now
    assert_refused_undo :not_ours, first.events.last
    assert_equal before, everything
    place.delete

    undo(first.events.last)
    export("Dois")
    place.binwrite(one["md"])
    before = everything
    just_before(Goal::Report, :new) { raise "bug" }
    assert_refused(:build_failed) { export("Três") }
    assert_refused(:not_ours) { export("Três") }
    assert_equal before, everything

    File.rename(place, folder.join("a-que-quero.md"))
    undo(exported(export("Três")))
    assert_match "Dois", place("html").read
    assert_equal one["md"], folder.join("a-que-quero.md").binread
  end

  test "keeps apart the exports of two folders" do
    choose(chosen_folder)
    first, here = export("Um"), placed
    choose("")
    @folder = Export::Folder.default.path
    export("Dois")
    there = placed

    undo(exported(first))
    assert_equal there, placed
    @folder = chosen_folder
    assert_equal({ "md" => nil, "html" => nil }, placed)
    undo(first.events.last)
    choose(chosen_folder)
    assert_equal [ here, first ], [ placed, export("Três").previous ]
  end

  test "redoes in turn, and says which comes first" do
    first, one = export("Um"), placed
    second, two = export("Dois"), placed
    undo(exported(second))
    third = export("Três")
    assert_refused_undo :other_stands, second.events.last, code: third.code

    [ third, first ].each { undo(exported(it)) }
    assert_refused_undo :previous_undone, second.events.last, code: first.code
    undo(first.events.last)
    assert_equal one, placed
    undo(second.events.last)
    assert_equal two, placed
  end

  test "names a kept file he changed, and goes on once he takes it away" do
    export("Um")
    export("Dois")
    changed = kept.find { it.extname == ".md" }
    changed.write("mexido")

    2.times { assert_equal I18n.t("exports.refusals.kept_changed", name: changed.basename.to_s), assert_refused(:kept_changed) { export("Um") }.message }
    assert_equal [ "mexido", 2 ], [ changed.read, Export.count ]
    changed.rename(folder.join("mexido.md"))
    assert_equal "feito", export("Um").status
  end

  test "moves nothing while a file of his stands where the one that leaves has to go" do
    export("Um")
    standing = Export.last.digests["md"].first(16)
    [ "brain-goal-91-#{Backup.mark.first(8)}.md.saindo", "brain-goal-91-#{Backup.mark.first(8)}-#{standing}.md" ].each do |name|
      his = folder.join(".previous", name).tap { |file| file.dirname.mkpath && file.write("do dono") }
      before = placed
      assert_match name, assert_refused(:kept_changed) { export("Dois") }.message
      assert_equal [ before, "do dono" ], [ placed, his.read ]

      his.rename(folder.join("guardei.md"))
      Export::FinishJob.perform_now
      assert_equal before, placed
      undo(exported(export("Dois")))
      assert_equal before, placed
    end
  end

  test "takes back only what the failed export made, as it made it" do
    export("Um")
    just_before(File, :rename) do
      kept.find { it.extname == ".md" }.write("mexido")
      raise Errno::EIO
    end
    assert_refused(:disk_failed) { export("Dois") }
    assert_equal [ "mexido" ], kept.map(&:read)
  end

  test "reads a new file back before it counts" do
    export("Um")
    one = placed
    torn = Class.new(UncommittedDisk) { def sync(io) = super.tap { File.truncate(io.path, 10) if io.path.end_with?(".novo") } }
    with_durable(torn.new) { assert_refused(:disk_failed) { export("Dois") } }
    assert_equal [ one, [], 1 ], [ placed, kept, Export.count ]
  end

  test "gives up an export cut before its files moved when they are gone, and puts the one before back" do
    export("Um")
    one = placed
    second = export("Dois")
    second.update!(status: "aguardando")
    second.move!
    EXTENSIONS.each { place(it).delete }

    Export::FinishJob.perform_now
    assert_equal [ one, "falhou", "export_failed" ], [ placed, second.reload.status, Event.last.action ]
    assert_empty Export.moving
  end

  test "ends a cut between the two names once he takes away the kept file he changed" do
    second = export("Dois")
    second.move!
    two, mark = placed, Backup.mark.first(8)
    File.rename(place, folder.join(".previous/brain-goal-91-#{mark}.md.saindo"))
    his = folder.join(".previous/brain-goal-91-#{mark}-#{second.digests["md"].first(16)}.md").tap { it.write("mexido") }
    before = everything
    Export::FinishJob.perform_now
    assert_equal before, everything
    assert_refused(:kept_changed) { export("Três") }

    his.rename(folder.join("mexido.md"))
    Export::FinishJob.perform_now
    assert_equal [ two, "mexido", [] ], [ placed, folder.join("mexido.md").read, Export.moving.to_a ]
  end

  test "says once why a cut waits, and again when the reason changes" do
    choose(chosen_folder)
    export("Um").move!
    away = chosen_folder.sub_ext(".fora")
    said = -> { capture_warnings { 2.times { Export::FinishJob.perform_now } } }

    chosen_folder.rename(away)
    assert_equal [ "folder_missing" ], said.call
    chosen_folder.write("")
    assert_equal [ "folder_not_one" ], said.call
    chosen_folder.delete
    away.rename(chosen_folder)
    assert_empty said.call
    assert_empty Export.moving

    Export.last.move!
    chosen_folder.rename(away)
    chosen_folder.write("")
    assert_equal [ "folder_not_one" ], said.call, "a new cut says it again"
    chosen_folder.delete
    away.rename(chosen_folder)
  end

  test "brings back no file he had removed, though a copy of it is kept" do
    first = export("Um")
    twin(first, "html")
    place("html").delete
    second = export("Dois")
    assert_equal [ "md" ], second.replaced

    undo(exported(second))
    assert_match "Um", place.read
    assert_not place("html").exist?
  end

  test "deletes no separate copy of the version that stands" do
    first, one = export("Um"), placed
    twin = twin(first, "md")
    first.move!
    Export::FinishJob.perform_now
    assert_equal [ one["md"], one, [] ], [ twin.binread, placed, Export.moving.to_a ]
  end

  test "goes on to the others when one cannot be looked at" do
    exports = [ export("Um"), acting_as(:owner) { Export.write(kind: "goal", subject: "GOAL-92") } ]
    exports.each(&:move!)
    just_before(Original::MoveLock, :take) { raise IOError }
    Export::FinishJob.perform_now
    assert_equal [ exports.first ], Export.moving.to_a
  end

  test "looks every 5 minutes, and touches nothing it does not owe" do
    entry = YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).dig("production", "export_finish")
    assert_equal({ "class" => "Export::FinishJob", "schedule" => "every 5 minutes" }, entry)

    export("Um")
    place.write("minha versão")
    place("html").delete
    before = everything
    assert_no_difference(-> { Event.count }) { Export::FinishJob.perform_now }
    assert_equal before, everything

    # Not even the folder's own check, which would make it again.
    folder.rmtree
    Export::FinishJob.perform_now
    assert_not folder.exist?
  end

  test "one at a time, and none while a restore is under way" do
    export("Um")
    lock = Original::MoveLock.take(Export::Writer::LOCK)
    assert_refused(:busy) { export("Dois") }
    assert_refused_undo :busy, Export.last.events.last
    lock.release

    just_before(Backup::Restore, :unsettled?) { raise Original::MoveLock::Restoring }
    assert_refused(:restoring) { export("Dois") }
    assert_equal 2, export("Dois").code_number
  end

  test "lets the lock go whatever stopped the export" do
    just_before(File, :link) { raise "bug" }
    assert_raises(RuntimeError) { export }
    assert_equal "feito", export.status
  end

  test "flushes the new files before their row is committed, and the commit before a file moves" do
    export("Um")
    spy = DurableSpy.new
    spy.before_commit = -> { assert_equal [ 4, "aguardando", "Um" ], [ kept.size + 2, Export.last.status, place.read[/\A# (.+)/, 1] ] }
    with_durable(spy) { export("Dois") }

    commit = spy.log.index([ :commit, nil ])
    assert_includes spy.log.first(commit), [ :dir, folder.join(".previous").to_s ]
    assert_includes spy.log.drop(commit), [ :dir, folder.to_s ]
  end

  test "refuses what it cannot export, before anything is written" do
    { { kind: "bolo" } => :kind_unknown, { subject: nil } => :subject_missing, { subject: "GOAL-7" } => :subject_unknown,
      { subject: "TASK-0901" } => :subject_unknown, { subject: "\u2028" } => :subject_missing, { local: false } => :no_destination }.each do |given, reason|
      assert_refused(reason) { acting_as(:owner) { Export.write(kind: "goal", subject: GOAL, **given) } }
    end
    just_before(Goal::Report, :new) { raise "bug" }
    assert_refused(:build_failed) { export }
    assert_equal [ 0, [] ], [ Export.count, folder.glob("**/*").select(&:file?) ]
  end

  private
    # A copy he made under the name a kept version has.
    def twin(export, extension)
      folder.join(".previous/brain-goal-91-#{Backup.mark.first(8)}-#{export.digests[extension].first(16)}.#{extension}").tap { FileUtils.cp(place(extension), it) }
    end

    # The reasons in the log's lines about exports that wait.
    def capture_warnings
      before, Export.logger = Export.logger, Logger.new(log = StringIO.new)
      yield
      log.string.scan(/files wait .*\((\w+)\)/).flatten
    ensure
      Export.logger = before
    end

    def choose(path) = acting_as(:owner) { Preference.current.change_export_folder(path.to_s) }.then { @folder = Pathname(path) if path.present? }

    # The disk refuses the call of `method` that comes after `turn` others.
    def failing(method, turn, error, &)
      reached = false
      count = ->(*) { (turn -= 1) >= 0 ? just_before(File, method, &count) : (reached = true) && raise(error) }
      just_before(File, method, &count)
      yield
      assert reached, "#{method} was not called that often"
    end

    def assert_refused_undo(reason, event, **values)
      before = [ Event.count, event.eventable.reload.status ]
      error = assert_raises(Event::Undoable::Refused, reason.to_s) { undo(event) }
      assert_equal [ :export, before ], [ error.key, [ Event.count, event.eventable.reload.status ] ]
      assert_equal I18n.t(reason, scope: "exports.refusals", name: error.why.scan(/“(.+?)”/).flatten.last, **values), error.why
    end
end
