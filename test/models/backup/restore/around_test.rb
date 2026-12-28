require "test_helper"

# What surrounds the switch (P6-05b, ADR-0025 items 13 to 24): which Brain is newer, the date of the one that is kept, what waited
# in the copy, the copies a restore makes and needs, what is said when a disk goes away, and what the sweep never takes.
class Backup::Restore::AroundTest < ActiveSupport::TestCase
  include Restoring, DropFixtures

  EXTENSION = 20991231000000

  test "an extension's versions make neither a copy nor the kept Brain newer, and its tables come along; a version of the Core this one lacks does" do
    Backup::Source.open(data.join("storage", primary), readonly: false) { with_extension(it) }
    assert_equal "succeeded", restore(other_copy)["status"]
    assert_equal "succeeded", go_back["status"], Backup::Restore.job.read.inspect
    assert_equal "da extensão", extension_says(data)

    forget_copies
    copy = forge(other_copy) { |db, _| with_extension(db) }
    assert_equal "succeeded", restore(copy)["status"], "of one that was removed since"
    assert_equal "da extensão", extension_says(data)

    { "a version of the Core" => ->(list) { list["core"] << EXTENSION }, "with no list of them, by a newer Brain" => ->(list) { list.delete("core"); list["brain"] = "99.0.0" } }.each do |what, change|
      forget_copies
      assert_equal %w[ failed newer ], restore(forge(other_copy) { |db, list| with_extension(db); change.call(list) }).values_at("status", "reason"), what
    end
    forget_copies
    assert_equal "succeeded", restore(forge(other_copy) { |db, list| with_extension(db); list.delete("core") })["status"], "with no list of them, by this version"
  end

  test "a copy says which of the Core's versions it has, and no other" do
    source
    writing { with_extension(it) }
    core = make_copy.manifest["core"]
    assert_equal Backup::Restore::Origin.known_schema.to_a.sort, core
  end

  test "the kept Brain's date is the switch's, whatever touches its folder, and what stays is judged by it" do
    left = Time.zone.parse("2026-12-08 10:00")
    copy = other_copy
    travel_to(left) { restore(copy) }
    first = Backup::Restore.kept.sole
    said = first.plan["at"]
    assert_equal left, first.moment
    assert_equal first.moment, Time.iso8601(Backup::Restore.job.read["left_at"])
    between = make_copy(at: left + 1.day)

    # One that did not hold renames files/ out and in; Finder leaves a file of its own.
    @installation.app_dir.join("current/.marks").write("health")
    assert_equal "rolled_back", go_back["status"]
    first.folder.join(".DS_Store").write("x")
    FileUtils.touch(first.folder)
    assert_equal [ left, said ], Backup::Restore.kept.sole.then { [ it.moment, it.plan["at"] ] }

    @installation.app_dir.join("current/.marks").write("")
    assert_equal "succeeded", go_back["status"]
    assert_equal said, Backup::Restore.job.read.dig("plan", "at")
    assert_includes Backup::Restore.job.read.dig("plan", "newer"), between.name
  end

  test "a kept Brain whose note is gone is still there to go back to, with no date made up for it, and every copy stays" do
    copy = other_copy
    restore(copy)
    Backup::Restore.kept.sole.folder.join(Brain::Updater::Restore::Swap::NOTE).delete
    assert_nil Backup::Restore.kept.sole.moment
    assert_equal I18n.t("restores.undated"), Backup::Restore.kept.sole.plan["at"]
    assert_equal "succeeded", go_back["status"]
    assert_equal shelf.copies.map(&:name).sort, Backup::Restore.job.read.dig("plan", "newer").sort
  end

  # The rows of this process's database stand for the ones the copy brought.
  test "closes what waited or ran in the copy before anything is asked for again, and nothing starts by itself" do
    copy = other_copy
    restore(copy)
    waiting, running = run_of("queued"), run_of("running")
    done = run_of("succeeded")
    clear_enqueued_jobs

    assert_no_enqueued_jobs { Run.requeue_waiting }
    2.times { Backup::Restore.arrive }
    [ waiting, running ].each { assert_equal [ "cancelado", nil ], [ it.reload.status, it.steps.find(&:running?) ] }
    assert_equal "concluido", done.reload.status
    events = Event.where(action: "run_canceled", eventable_type: "Run", eventable_id: [ waiting.id, running.id ])
    assert_equal [ [ "system", "true" ] ] * 2, events.map { [ it.presence, it.particulars["restored"].to_s ] }
    assert_match "restauração", Object.new.extend(ActivitiesHelper).tap { |helper| def helper.t(...) = I18n.t(...) }.activity_what(events.first)

    # One he started on this Brain, before the restore was told, is his, even when Brain starts a second time before that.
    his = travel(1.minute) { run_of("queued") }
    travel(90.seconds) { Backup::Restore.arrive }
    travel(2.minutes) { first_start }
    assert_equal "na-fila", his.reload.status
    assert_equal [ his ], enqueued_runs.uniq
    assert_nil Backup::Standing.new.failed_run
  end

  test "asks again for the runs that waited once a restore that changed nothing, or went back, was told, and not before" do
    copy = other_copy
    waiting = run_of("queued")
    clear_enqueued_jobs
    Backup::Restore::Preparation.migrator = ->(_) { false }
    assert_equal "failed", restore(copy)["status"]
    clear_enqueued_jobs
    Backup::Restore.arrive
    Run.requeue_waiting
    assert_empty enqueued_runs
    first_start
    assert_includes enqueued_runs, waiting
    assert_equal "na-fila", waiting.reload.status

    clear_enqueued_jobs
    Run.requeue_waiting
    assert_includes enqueued_runs, waiting, "with nothing to settle, as always"
  end

  test "the copies made before a restore count for nothing in his number, and of the tries that failed the newest alone stays" do
    source
    weekly = 4.times.map { |week| make_copy(at: (28 - week * 7).days.ago) }
    Backup::Restore::Preparation.migrator = ->(_) { false }
    tries = 4.times.map { |hour| travel_to((4 - hour).hours.ago) { restore(weekly.first); Backup::Restore.job.read.dig("plan", "safety") } }
    assert_equal [ 8, 1 ], Backup::Standing.new.then { [ it.kept, it.beyond ] }, "the next backup takes the other three"

    shelf.prune(keep: 4, latest: made = make_copy(at: 1.minute.ago))
    assert_equal [ *weekly.drop(1).map(&:name), tries.last, made.name ].sort, shelf.copies.map(&:name).sort

    # A document he still should have, whole only in an older one of them, keeps it.
    FileUtils.rm_rf(shelf.copies.map(&:path))
    add_file "só ali"
    with_it, newest = [ 3, 2 ].map { |days| stored_path("só ali").delete if days == 2; make_copy(at: days.days.ago, why: Backup::BEFORE_RESTORE) }
    shelf.prune(keep: 4, latest: latest = make_copy(at: 1.minute.ago))
    assert_equal [ with_it, newest, latest ].map(&:name).sort, shelf.copies.map(&:name).sort
  end

  test "the copy a restore comes from stays while it goes on, whoever prunes, and is a copy like any other after it" do
    source
    chosen, *others = 6.times.map { |week| make_copy(at: (60 - week * 7).days.ago) }
    in_person { Backup::Restore.from_copy(chosen.name, by: Backup::InPerson.now) }
    shelf.prune(keep: 4, latest: others.last)
    assert_equal [ chosen, *others.last(4) ].map(&:name).sort, shelf.copies.map(&:name).sort

    Backup::Restore.job.finish(:failed, reason: :disk)
    shelf.prune(keep: 4, latest: others.last)
    assert_not_includes shelf.copies.map(&:name), chosen.name
  end

  test "a prune between the switch and its telling takes none of the copies newer than the restored Brain" do
    source
    chosen, *newer = 6.times.map { |week| make_copy(at: (60 - week * 7).days.ago) }
    assert_equal "succeeded", restore(chosen)["status"]
    assert_empty Backup::Restore.newer_copies
    all = [ chosen, *newer ].map(&:name) << Backup::Restore.job.read.dig("plan", "safety")

    shelf.prune(keep: 4, latest: made = make_copy(at: 1.minute.from_now))
    assert_equal [ *all, made.name ].sort, shelf.copies.map(&:name).sort
  end

  test "no step of a backup runs beside a restore, new, tried again or weekly, and a restore starts beside none" do
    copy = other_copy
    in_person { Backup.start_now }
    broken = Backup::Work.instance_method(:shelve)
    Backup::Work.define_method(:shelve) { raise Errno::EIO }
    perform_enqueued_jobs
    Backup::Work.define_method(:shelve, broken)
    failed = Backup.last_run
    assert_predicate failed, :failed?

    in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
    waiting = enqueued_jobs.dup
    clear_enqueued_jobs
    before = shelf.copies.map(&:name)
    { "tried again" => -> { in_person { failed.retry } },
      "weekly" => -> { Current.set(presence: "system") { Backup.start(why: Backup::WEEKLY, folder:, prov: "sistema") } } }.each do |how, start|
      assert_equal I18n.t("backups.refusals.restoring"), assert_raises(Brain::Error::Validation, how, &start).message
    end
    # However one came to be at work, its own step looks again.
    failed.steps.select(&:failed?).each(&:reset)
    failed.update!(status: Run::STATUSES[:queued])
    failed.execute_now
    assert_predicate failed.reload, :failed?
    assert_equal I18n.t("backups.refusals.restoring"), failed.steps.find(&:failed?).message
    assert_equal before, shelf.copies.map(&:name)
    assert_equal 1, waiting.size

    Backup::Restore.job.finish(:failed, reason: :disk)
    in_person { failed.retry }
    assert_match "backup está em andamento", assert_raises(Brain::Error::Validation) { in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) } }.message
  end

  # The folder leaves just before each of these, as a disk pulled out does.
  LEAVES = {
    "before the check" => [ Backup::Restore::FromCopy, :check ], "while it is read back" => [ Backup::Copy, :manifest ], "while its database is read" => [ Backup::Copy, :history, true ],
    "before the room is asked" => [ Backup::Restore::FromCopy, :bytes ], "before today's copy" => [ Backup::Work, :shelve ], "while today's copy is made" => [ Backup::Export, :events, true ],
    "while the new folder is made" => [ Backup::Restore::FromCopy, :write ], "in the middle of a file of it" => [ Backup::Restore::FromCopy, :take ]
  }.freeze

  test "a folder that went away is said to be away, at every point of the preparation, never as a bad copy or something unexpected" do
    copy = other_copy
    today = brain
    away = @workspace.join("desligado")
    LEAVES.each do |point, (owner, method, of_class)|
      in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
      place = folder.path
      state = before_each_call(of_class ? owner.singleton_class : owner, method, -> { File.rename(place, away) if place.directory? }) do
        perform_enqueued_jobs
        Backup::Restore.job.read
      end

      assert_equal %w[ failed folder_missing none ], state.values_at("status", "reason", "rollback"), point
      assert_match "não está neste computador", Health::Checks.restore.cause, point
      assert_equal today, brain, point
      assert_empty restores.glob("staging-*"), point
      File.rename(away, place)
      shelf.copies.each { |it| FileUtils.rm_rf(it.path) if it.why == Backup::BEFORE_RESTORE }
    end

    in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
    File.rename(folder.path, away)
    perform_enqueued_jobs
    assert_equal "folder_missing", Backup::Restore.job.read["reason"], "before it began"
    error = assert_raises(Brain::Error::Validation) { restore(copy) }
    assert_equal I18n.t("backups.refusals.folder_missing"), error.message, "and before it was asked"
    File.rename(away, folder.path)
    assert_equal "succeeded", restore(copy)["status"]
  end

  test "another disk where the folder was is a folder that went away, and one that cannot be written says so" do
    copy = other_copy
    disks = [ 1, 2 ]
    in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
    # An empty mount point, which Linux leaves where the disk was.
    preparation = Backup::Restore::Preparation.new
    preparation.define_singleton_method(:disk_of) { |_| disks.shift || 2 }
    before_each_call(Backup::Copy, :verify, -> { FileUtils.rm_rf(copy.path) }) { preparation.perform }
    assert_equal "folder_missing", Backup::Restore.job.read["reason"]

    forget_copies
    copy = other_copy
    in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
    folder.path.chmod(0o500)
    perform_enqueued_jobs
    assert_equal "folder_read_only", Backup::Restore.job.read["reason"]
  ensure
    folder.path.chmod(0o700)
  end

  test "a backup says too that its folder went away, when that is why its copy did not read back" do
    choose folder
    run = in_person { Backup.start_now }
    before_each_call(Backup::Copy, :verify, -> { File.rename(folder.path, @workspace.join("desligado")) if folder.path.directory? }) { perform_enqueued_jobs }
    assert_equal I18n.t("backups.refusals.folder_missing"), run.reload.steps.find(&:failed?).message
  end

  test "tells a folder that is away from one that is a file, one the owner changed, and a trouble of Brain's own disk" do
    gone, file = @workspace.join("desligado"), @workspace.join("arquivo").tap { it.write("x") }
    said = ->(error, place) { Backup::Trouble.of(error, folder: place) }
    %i[ check_failed database_damaged disk_failed ].each { |reason| assert_equal :folder_missing, said.(Backup::Refused.new(reason), gone), reason }
    [ Errno::ENOENT.new, Errno::EIO.new, SQLite3::CantOpenException.new, IOError.new ].each { |error| assert_equal :folder_missing, said.(error, gone), error.class.name }
    assert_equal :folder_not_one, said.(Backup::Refused.new(:folder_not_one), file)
    assert_equal :folder_changed, said.(Backup::Refused.new(:folder_changed), gone)
    assert_equal :restoring, said.(Backup::Refused.new(:restoring), gone)

    copy = other_copy
    state = before_each_call(Backup::Restore::FromCopy, :write, -> { raise Errno::EACCES }) { restore(copy) }
    assert_equal %w[ failed disk ], state.values_at("status", "reason"), "his folder takes writes: it was not it"
  end

  test "refuses a Brain whose folder is a link, before anything is made or stopped, and says why" do
    copy = other_copy
    elsewhere = @workspace.join("outro-disco").tap(&:mkpath)
    %w[ files storage ].each do |place|
      File.rename(data.join(place), elsewhere.join(place))
      data.join(place).make_symlink(elsewhere.join(place))
      state = restore(copy)

      assert_equal %w[ failed linked none ], state.values_at("status", "reason", "rollback"), place
      assert_equal 1, shelf.copies.size, "no copy of today was made"
      assert_empty @installation.log
      assert_match "atalho", Health::Checks.restore.cause
      assert data.join(place).symlink?
      data.join(place).delete
      File.rename(elsewhere.join(place), data.join(place))
    end
    assert_equal "succeeded", restore(copy)["status"]
  end

  # What a cut move left is under a name only this Brain's history explains (Original::MoveLeftover), and Saúde settles it.
  test "waits for the owner to settle what a cut move left in his folder, which only this Brain can name" do
    copy = other_copy
    file = drop_file(drop_folder.join("nota.md"), "# Nota")
    mark = captured_event(drop(file, move: true)).particulars.dig("moved", "mark")
    aside = drop_file(file.dirname.join("saindo-para-o-brain-#{mark}"), "# Nota")

    assert_equal %w[ failed move_left none ], restore(copy).values_at("status", "reason", "rollback")
    assert_equal 1, shelf.copies.size, "nothing was made"
    assert_empty @installation.log
    assert_match "Saúde", Health::Checks.restore.cause
    assert aside.file?

    # Refused, it is told at once, by itself: Saúde's fix, which the words send him to, waits for that.
    assert_not Original::MoveLeftover.all.sole.settle
    perform_enqueued_jobs
    assert_predicate Original::MoveLeftover.all.sole, :settle
    assert_equal "# Nota", file.read
    assert_equal "succeeded", restore(copy)["status"]
  end

  test "nothing takes the owner's file from its place, nor puts one back, on a restored Brain while it is judged; and he is told why" do
    undone = captured_event(drop(drop_file(drop_folder.join("de antes.md"), "# Antes"), move: true))
    file = drop_file(drop_folder.join("de agora.md"), "# Agora")
    copy = other_copy
    2.times do |back|
      judging { try_every_way_to_move(file, undone) }
      state = back.zero? ? restore(copy) : go_back
      assert_equal %w[ rolled_back health ], state.values_at("status", "reason")
      assert_equal 1, @tried, "it was tried while the restored Brain was judged"
      assert_equal "# Agora", file.read

      # Back on today's Brain, and until that is told, the same.
      try_every_way_to_move(file, undone)
      first_start
      judging(sound: true) { try_every_way_to_move(file, undone) }
      next if back == 1

      assert_equal "succeeded", restore(copy)["status"]
      try_every_way_to_move(file, undone)
      first_start
    end

    acting_as(:owner) { undone.undo }
    assert_equal "# Antes", Pathname(undone.particulars["moved_from"]).read
    assert_empty drop(file, move: true).left_behind
    assert_not file.exist?
  end

  test "a move that asks as the restore opens is refused, since it asks once it has the lock the restore looks for" do
    file = drop_file(drop_folder.join("nota.md"), "# Nota")
    copy = other_copy
    just_before(Original::MoveLock, :take) { |*| in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) } }
    assert_match "restauração", assert_raises(Brain::Error::Validation) { drop(file, move: true) }.message
    assert_equal "# Nota", file.read
    assert_empty Original::Shelf.workroom.glob("#{Original::MoveLock::FOLDER}/*")
  end

  # What the program cannot see, since it has no rows: a move that ends with the file under the private name, its lock let go.
  test "a move under way when a restore begins is waited for, and what it leaves halfway, dying or not, gives the restore up" do
    pause, moves_timeout = Backup::Restore::Preparation.pause, Backup::Restore::Preparation.moves_timeout
    copy = other_copy
    folder = drop_folder
    ends = {
      "ends well" => [ ->(lock, _) { lock.release }, "succeeded", nil ],
      "dies before it touched the file" => [ ->(lock, _) { let_die(lock) }, "succeeded", nil ],
      "dies with the file on its way" => [ ->(lock, aside) { aside.write("# Nota"); let_die(lock) }, "failed", "move_left" ],
      "ends with the file under its other name" => [ ->(lock, aside) { aside.write("# Nota"); lock.release }, "failed", "move_left" ],
      "never ends" => [ ->(*) { }, "failed", "moving" ]
    }
    ends.each_with_index do |(what, (ending, status, reason)), at|
      event = captured_event(drop(drop_file(folder.join("nota #{at}.md"), "# Nota #{at}"), move: true))
      mark = event.particulars.dig("moved", "mark")
      aside = folder.join("saindo-para-o-brain-#{mark}")
      in_the_installation do
        lock = Original::MoveLock.take(mark, leaving: true)
        Backup::Restore::Preparation.pause = ->(_) { ending.call(lock, aside) if ending; ending = nil; sleep 0.01 }
        # Only the one that never ends is worth no wait: the others end at the first look, however long it takes to come.
        Backup::Restore::Preparation.moves_timeout = reason == "moving" ? 0.1 : 5

        assert_equal [ status, reason ], restore(copy).values_at("status", "reason"), what
      ensure
        lock.release
        aside.delete if aside.exist?
        first_start
      end
    end
  ensure
    Backup::Restore::Preparation.pause, Backup::Restore::Preparation.moves_timeout = pause, moves_timeout
  end

  test "never sweeps a kept Brain whatever its shape, nor says it left while its folder is there" do
    copy = other_copy
    restore(copy)
    kept = Backup::Restore.kept.sole.folder
    database = kept.join("storage", primary).binread
    File.rename(kept.join("files"), @workspace.join("em outro disco"))
    kept.join("files").make_symlink(@workspace.join("nowhere"))
    assert_equal [ "aviso", "kept_changed" ], health

    2.times { assert_equal "succeeded", restore(copy)["status"] }
    assert_equal database, kept.join("storage", primary).binread
    kept.join("files").delete
    restore(copy)
    assert_equal database, kept.join("storage", primary).binread, "with no files/ at all"

    FileUtils.rm_rf(restores.join("kept-#{Backup::Restore.job.read["id"]}"))
    assert_equal [ "ok", "done_alone" ], health
  end

  test "a way back that stands lets go the folder its files came from, even when the program died before it could" do
    restore(other_copy)
    first = Backup::Restore.kept.sole
    leftovers = Brain::Updater::Restore::Leftovers.instance_method(:sweep)
    retire = Brain::Updater::Restore::Swap.instance_method(:retire!)
    Brain::Updater::Restore::Swap.define_method(:retire!) { }
    go_back
    Brain::Updater::Restore::Swap.define_method(:retire!, retire)
    assert first.folder.directory?

    first_start
    assert_not first.folder.exist?
    assert_equal 1, Backup::Restore.kept.size
  ensure
    Brain::Updater::Restore::Swap.define_method(:retire!, retire) if retire
    Brain::Updater::Restore::Leftovers.define_method(:sweep, leftovers) if leftovers
  end

  test "is told once, whatever cuts it between telling and closing the job" do
    turn_memory_on
    restore(other_copy)
    died = Class.new(Exception)
    before_each_call(Search::RebuildJob.singleton_class, :perform_later, -> { raise died }) { assert_raises(died) { first_start } }
    memory_here "SRC-0009" => "depois"
    first_start
    assert_equal 1, Event.where(action: "restore_applied").count
    assert_equal({ "SRC-0009" => "depois" }, memory_here, "nor is the account of the server taken twice")
    assert_equal [ "aviso", "memory_behind" ], health
  end

  test "asks for the memory sync again at each look while the server is behind, and no more once it is in step or off" do
    turn_memory_on
    restore(other_copy)
    first_start
    clear_enqueued_jobs
    assert_no_enqueued_jobs(only: Memory::SyncJob) { 3.times { first_start } }
    2.times { assert_enqueued_jobs(1, only: Memory::SyncJob) { Backup::TickJob.perform_now } }
    extensions(:hindsight).update!(enabled: false)
    assert_no_enqueued_jobs(only: Memory::SyncJob) { Backup::TickJob.perform_now }
    extensions(:hindsight).update!(enabled: true)
    in_step
    assert_no_enqueued_jobs(only: Memory::SyncJob) { 2.times { Backup::TickJob.perform_now } }
  end

  test "refuses a copy whose database has other triggers on the Core's tables than this version's, and leaves an extension's alone" do
    {
      "one more" => ->(db) { db.execute("CREATE TRIGGER quiet AFTER INSERT ON tasks BEGIN DELETE FROM tasks; END") },
      "one more, with the table's name in capitals" => ->(db) { db.execute("CREATE TRIGGER quiet AFTER INSERT ON TASKS BEGIN DELETE FROM decisions; END") },
      "one on the search index's own tables" => ->(db) { db.execute("CREATE TRIGGER quiet AFTER INSERT ON search_records BEGIN DELETE FROM tasks; END") },
      "one less" => ->(db) { db.execute("DROP TRIGGER events_refuse_delete") },
      "one that does something else" => ->(db) { db.execute("DROP TRIGGER events_refuse_delete"); db.execute("CREATE TRIGGER events_refuse_delete BEFORE DELETE ON events BEGIN SELECT 1; END") }
    }.each do |what, change|
      forget_copies
      assert_equal %w[ failed copy_rules none ], restore(forge(other_copy) { |db, _| change.call(db) }).values_at("status", "reason", "rollback"), what
      assert_empty @installation.log
    end
    forget_copies
    copy = forge(other_copy) { |db, _| with_extension(db); db.execute("CREATE TRIGGER of_things AFTER INSERT ON things BEGIN SELECT 1; END") }
    assert_equal "succeeded", restore(copy)["status"]
  end

  private
    # Runs the block as the program judges the Brain it started; without `sound`, that Brain is then found unwell.
    def judging(sound: false, &block)
      @tried = 0
      rails, test = FakeInstallation.instance_method(:rails).bind_call(@installation), self
      @installation.define_singleton_method(:rails) do
        lambda do |release, *args, **options|
          if args.first == "brain:update:health"
            test.instance_exec { @tried += 1; block.call }
            next Brain::Launcher::Runner::Result.new(ok: false, out: "", code: 1) unless sound
          end
          rails.call(release, *args, **options)
        end
      end
    end

    def try_every_way_to_move(file, undone)
      assert_no_difference -> { Event.count } do
        [ :owner, :relay ].each do |voice|
          assert_match "restauração", assert_raises(Brain::Error::Validation) { drop(file, move: true, as: voice) }.message
          refusal = assert_raises(Event::Undoable::Refused) { acting_as(voice) { Event.undo_together([ undone ]) } }
          assert_equal :restoring, refusal.key
          assert_match "restauração", refusal.message
          assert_equal :restoring, assert_raises(Event::Undoable::Refused) { acting_as(voice) { undone.undo } }.key
        end

        mark = undone.particulars.dig("moved", "mark")
        aside = drop_file(Pathname(undone.particulars["moved_from"]).dirname.join("saindo-para-o-brain-#{mark}"), "# Antes")
        assert_match "restauração", assert_raises(Brain::Error::Validation) { acting_as(:owner) { Health::Fix["moves"].run(@health_machine) } }.message
        assert_not Original::MoveLeftover.all.sole.settle
        assert aside.file?
        aside.delete
      end
      assert file.file?
      assert_not Pathname(undone.particulars["moved_from"]).exist?
      assert_empty Original::Shelf.workroom.glob("#{Original::MoveLock::FOLDER}/*")
    end

    # As the system leaves the lock of a process that was killed: free, and its file still there.
    def let_die(lock) = lock.instance_variable_get(:@file).close

    # The originals' store where an installed Brain has it, so its locks are the ones the restore looks for.
    def in_the_installation
      service = ActiveStorage::Blob.service
      root = service.root
      service.instance_variable_set(:@root, files.to_s)
      yield
    ensure
      service.instance_variable_set(:@root, root)
    end

    def health = Health::Checks.restore.then { [ it.level, it.reason.to_s ] }

    def with_extension(db)
      db.execute("INSERT INTO schema_migrations (version) VALUES (?)", [ EXTENSION.to_s ])
      db.execute("CREATE TABLE things (name TEXT)")
      db.execute("INSERT INTO things VALUES ('da extensão')")
    end

    def extension_says(root) = Backup::Source.open(root.join("storage", primary)) { it.get_first_value("SELECT name FROM things") }

    def forget_copies
      FileUtils.rm_rf([ *shelf.copies.map(&:path), @workspace.join("vivo") ])
      @source = nil
    end

    def make_copy(at: Time.current, token: SecureRandom.hex(8), why: Backup::ASKED)
      work(token:, why:, clock: -> { at }).shelve
    end

    def run_of(status)
      Current.set(presence: "system") { Run.start(:demo) }.tap do |run|
        run.steps.first.start if status == "running"
        run.update!(status: Run::STATUSES.fetch(status.to_sym))
      end
    end

    def enqueued_runs
      enqueued_jobs.select { it["job_class"] == "Run::ExecutionJob" }.map { ActiveJob::Arguments.deserialize(it["arguments"]).first }
    end

    # Runs `first` before every call of the method while the block lasts. It puts itself in the method's place, so never on one
    # that some test hooks with `just_before`: that hook stays in front for the whole process, and each would then call the other.
    def before_each_call(owner, method, first)
      original = owner.instance_method(method)
      visibility = owner.private_method_defined?(method) ? :private : :public
      owner.define_method(method) { |*args, **options, &block| first.call; original.bind_call(self, *args, **options, &block) }
      owner.send(visibility, method)
      yield
    ensure
      owner.define_method(method, original)
      owner.send(visibility, method)
    end
end
