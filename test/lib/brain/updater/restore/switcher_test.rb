require "test_helper"

# The switch of a restore (spec/06 §6): a new data folder takes the live one's place, databases and files together, with
# every connection closed, and today's Brain is kept whole. Whatever does not hold leaves today's Brain as it was.
class Brain::Updater::Restore::SwitcherTest < ActiveSupport::TestCase
  setup { @rig = RestoreRig.new }
  teardown { @rig.remove }

  test "puts the new data folder in place, databases and files, and keeps the whole Brain that was live" do
    @rig.prepare

    state = @rig.switch

    assert_equal [ "succeeded", "done" ], state.values_at("status", "journal"), @rig.logged.inspect
    assert_equal %w[ done ] * 8, state["steps"].values.pluck("state")
    assert_equal @rig.whole("copy"), @rig.brain
    assert_equal @rig.whole("today"), @rig.brain(@rig.kept)
    assert @rig.installation.service.running
    assert_not @rig.staging.exist?, "the empty shell of the new folder is swept"
    assert_equal "brain-3.0.0-#{Update.platform}", @rig.installation.current_name, "the version is not a restore's to move"
  end

  test "comes up with no native extension's code, on either Brain, and leaves written which were on" do
    { "succeeded" => {}, "failed" => { quiet: ->(_) { false } } }.each do |status, options|
      rig = RestoreRig.new
      boot = Brain::NativeExtensions::State.new(rig.data)
      boot.update { it.merge!("developer_mode" => true, "on" => %w[ forno_painel ], "restore" => { "id" => "u", "names" => %w[ forno_migra ], "passed" => [] }) }
      seen = nil
      rig.installation.service.define_singleton_method(:restart) { seen = boot.on; super() }
      assert_equal status, rig.prepare.switch(**options)["status"], rig.logged.inspect
      assert_equal [ [], { "id" => rig.id, "names" => %w[ forno_painel forno_migra ], "passed" => [] } ], [ seen, boot.restore ] if status == "succeeded"
      assert_equal [ %w[ forno_painel ], "u" ], [ seen, boot.restore["id"] ] if status == "failed" # nothing was switched yet
    ensure
      rig&.remove
    end
  end

  test "goes back to exactly what was there, files included, and keeps the restored Brain whole in its turn" do
    @rig.prepare.switch
    first = @rig.kept
    @rig.prepare("today", files_from: first.basename.to_s)

    state = @rig.switch

    assert_equal "succeeded", state["status"], @rig.logged.inspect
    assert_equal @rig.whole("today"), @rig.brain
    assert_equal @rig.whole("copy"), @rig.brain(@rig.kept)
    assert_not first.exist?, "its files are live again and its databases were copied: nothing of it is left to keep"
  end

  test "a way back that does not hold leaves the kept Brain whole, still there to go back to" do
    @rig.prepare.switch
    first = @rig.kept
    @rig.prepare("today", files_from: first.basename.to_s)
    @rig.installation.service.define_singleton_method(:restart) { installation.log << :restart; self.running = installation.log.count(:restart) > 1 }

    state = @rig.switch

    assert_equal [ "rolled_back", "service", "done" ], state.values_at("status", "reason", "rollback"), @rig.logged.inspect
    assert_equal @rig.whole("copy"), @rig.brain
    assert_equal @rig.whole("today"), @rig.brain(first)
  end

  test "puts today's Brain back when the restored one does not come up or is not sound, and keeps what was written on it" do
    { boot: "service", health: "health" }.each do |mark, reason|
      rig = RestoreRig.new
      rig.prepare
      marks = rig.installation.app_dir.join("current/.marks")
      # Only the restored Brain is unwell: today's answers again once it is back.
      rig.installation.service.define_singleton_method(:restart) do
        marks.write(rig.brain == rig.whole("copy") ? mark.to_s : "")
        SQLite3::Database.new(rig.data.join("storage/primary.sqlite3").to_s) { it.execute("INSERT INTO rows VALUES ('written after')") } if rig.brain == rig.whole("copy")
        super()
      end

      state = rig.switch

      assert_equal [ "rolled_back", reason, "done", "rolled_back", "brain-backup-x" ], state.values_at("status", "reason", "rollback", "journal", "backup"), rig.logged.inspect
      assert_nil state["start_failed"]
      assert_equal rig.whole("today"), rig.brain
      assert_equal "copy|written after", rig.installation.database(dir: rig.restore.join("failed-#{rig.id}/storage"))
      assert_not rig.kept.exist?
    ensure
      rig&.remove
    end
  end

  test "gives up with nothing moved while any process still has a database open, and starts today's Brain again" do
    @rig.prepare
    before = inodes
    pid, input = holding(@rig.data.join("storage/queue.sqlite3"))

    state = @rig.switch

    assert_equal [ "failed", "in_use", "none" ], state.values_at("status", "reason", "rollback"), @rig.logged.inspect
    assert_nil state["journal"]
    assert_equal before, inodes, "no live file was replaced"
    assert @rig.installation.service.running
  ensure
    input&.close
    Process.wait(pid) if pid
    assert_equal "today|written by the last one", @rig.installation.database("queue.sqlite3"), "what it wrote is in today's Brain"
  end

  test "waits for the last connection to close, whose rows are then in the Brain it keeps" do
    @rig.prepare
    pid, input = holding(@rig.data.join("storage/queue.sqlite3"))
    asked = 0
    quiet = lambda do |folder|
      (asked += 1) == 2 && (input.close; Process.wait(pid))
      Brain::Updater::Snapshot.quiet(folder)
    end

    state = @rig.switch(quiet:)

    assert_equal "succeeded", state["status"], @rig.logged.inspect
    assert_equal 2, asked
    assert_equal "today|written by the last one", @rig.installation.database("queue.sqlite3", dir: @rig.kept.join("storage"))
    assert_equal %w[ primary.sqlite3 queue.sqlite3 ], @rig.kept.join("storage").children.map { it.basename.to_s }.sort, "SQLite took its own side files away"
  end

  test "refuses a new folder that is not a whole Brain before it stops anything" do
    {
      "a database missing" => -> { @rig.staged.join("queue.sqlite3").delete },
      "one that is no database" => -> { @rig.staged.join("queue.sqlite3").binwrite("x" * 5000) },
      "no databases at all" => -> { FileUtils.rm_rf(@rig.staged) }
    }.each do |what, harm|
      @rig = RestoreRig.new.prepare
      harm.call

      state = @rig.switch

      assert_equal [ "failed", "new_data" ], state.values_at("status", "reason"), what
      assert_empty @rig.installation.log, "#{what}: Brain was never stopped"
      assert_equal @rig.whole("today"), @rig.brain, what
    ensure
      @rig.remove
    end
  end

  test "moves nothing when the new files folder is missing, a link, or the kept folder's place is taken" do
    {
      "missing" => -> { FileUtils.rm_rf(@rig.staging.join("files")) },
      "a link" => -> { FileUtils.mv(@rig.staging.join("files"), @rig.data.join("elsewhere")); File.symlink(@rig.data.join("elsewhere"), @rig.staging.join("files")) },
      "taken" => -> { @rig.kept.mkpath }
    }.each do |what, harm|
      @rig = RestoreRig.new.prepare
      harm.call
      before = inodes

      state = @rig.switch

      assert_equal [ "failed", "none" ], state.values_at("status", "rollback"), what
      assert_equal before, inodes, what
      assert @rig.installation.service.running, what
    ensure
      @rig.remove
    end
  end

  test "flushes the new folder whole before it moves anything, and the journal between the databases and the files" do
    @rig.prepare
    disk = RestoreRig::CountingDisk.new
    job = @rig.open_job(durable: disk)
    job.define_singleton_method(:journal!) { |state| super(state).tap { disk.done << [ :journal, state ] } }

    @rig.switch(job:, durable: disk)

    moves = disk.done.filter_map do |name, *args|
      case name
      when :tree then "flush #{File.basename(args.first)}"
      when :journal then args.first
      when :rename then "#{File.basename(File.dirname(args.first))}/#{File.basename(args.first)} -> #{File.basename(File.dirname(args.last))}"
      end
    end
    assert_equal [ "flush staging-#{@rig.id}", "staged", "data/storage -> kept-#{@rig.id}", "staging-#{@rig.id}/storage -> data", "storage_swapped",
      "data/files -> kept-#{@rig.id}", "staging-#{@rig.id}/files -> data", "current_swapped", "started", "done" ], moves + (@rig.job.read["journal"] == "done" ? [ "done" ] : [])
  end

  test "names no kept folder that leads anywhere else" do
    [ "../storage", "kept-x/../..", "/tmp", "kept-", "", "kept-a\n" ].each do |name|
      assert_raises(Brain::Updater::Swap::Unresolvable, name.inspect) do
        Brain::Updater::Restore::Swap.new(data_dir: @rig.data, app_dir: @rig.data, id: "1", files_from: name)
      end
    end
  end

  test "leaves an update alone: one under way, one left to settle, and an updater at work each come first" do
    update = Brain::Updater::Job.new(@rig.data.join("update"))
    {
      "under way" => -> { update.start({ "version" => "3.0.1" }) },
      "left to settle" => -> { update.update { it.merge!("journal" => "started", "updater" => true) } },
      "at work" => -> { update.finish(:succeeded, journal: "done"); update.hold! }
    }.each do |what, state|
      state.call
      @rig.prepare

      assert_equal [ "failed", "updating" ], @rig.switch.values_at("status", "reason"), what
      assert_empty @rig.installation.log, what
      FileUtils.rm_rf(@rig.staging)
    end
    update.release
    @rig.prepare

    assert_equal "succeeded", @rig.switch["status"]
    assert_nothing_raised { update.hold! }
  ensure
    update&.release
  end

  test "keeps an updater out for as long as it switches" do
    @rig.prepare
    update = Brain::Updater::Job.new(@rig.data.join("update"))
    held = nil
    quiet = ->(folder) { held = assert_raises(Brain::Updater::Job::Busy) { update.hold! }; Brain::Updater::Snapshot.quiet(folder) }

    assert_equal "succeeded", @rig.switch(quiet:)["status"]
    assert held
  end

  test "refuses a Brain whose folder is a link before it stops anything, and moves nothing" do
    %w[ files storage ].each do |place|
      rig = RestoreRig.new.prepare
      File.rename(rig.data.join(place), rig.data.join("elsewhere"))
      File.symlink(rig.data.join("elsewhere"), rig.data.join(place))

      assert_equal [ "failed", "linked" ], rig.switch.values_at("status", "reason"), place
      assert_empty rig.installation.log
      assert rig.data.join(place).symlink?
      assert_equal rig.whole("today"), rig.brain
      assert_not rig.kept.exist?
      # And again where the renames begin, should one become a link meanwhile.
      swap = Brain::Updater::Restore::Swap.new(data_dir: rig.data, app_dir: rig.data, id: rig.id)
      assert_raises(Brain::Updater::Swap::Unresolvable) { swap.open_kept! }
    ensure
      rig&.remove
    end
  end

  # A move of the owner's file into Brain, or its undo, holds a lock in the originals' own corner (Original::MoveLock). Cut in the
  # middle, his file keeps a name only today's Brain can explain to him, and the restored one could not.
  test "waits for a move of the owner's file under way, and stops nothing when it does not end" do
    @rig.prepare
    pid, input = holding_a_move
    asked, second = 0, nil
    state = @rig.switch(sleeper: ->(_) { (asked += 1) == 2 && (input.close; Process.wait(pid)) })
    assert_equal "succeeded", state["status"], @rig.logged.inspect
    assert_operator asked, :>=, 2

    rig = RestoreRig.new.prepare
    second = holding_a_move(rig)
    assert_equal [ "failed", "moving" ], rig.switch.values_at("status", "reason")
    assert_empty rig.installation.log
    assert_equal "today", rig.installation.database
    assert_not rig.kept.exist?
  ensure
    second&.then { |other, its_input| its_input.close; Process.wait(other) }
    rig&.remove
  end

  test "starts today's Brain again when stopping it cut a move, and lets no lock of a dead one from before get in the way" do
    @rig.prepare
    locks(@rig).join("from-before").write("saindo")
    cut = true
    @rig.installation.service.define_singleton_method(:stop) { |*, **| super().tap { cut && installation.data_dir.join("files/.entrada/travas/cut-now").write("saindo") } }

    assert_equal [ "failed", "moving", "none" ], @rig.switch.values_at("status", "reason", "rollback"), @rig.logged.inspect
    assert @rig.installation.service.running
    assert_not @rig.kept.exist?
    assert_equal "today", @rig.installation.database

    cut = false
    @rig.prepare
    assert_equal "succeeded", @rig.switch["status"], "both are of dead ones now"
    assert @rig.kept.join("files/.entrada/travas/cut-now").file?, "and go with the Brain they are of"
  end

  test "gives up, with nothing stopped, when a move it waited for died, or one did since the preparation looked" do
    @rig.prepare
    pid, input = holding_a_move
    state = @rig.switch(sleeper: ->(_) { Process.kill(:KILL, pid) && Process.wait(pid) if pid; pid = nil })
    assert_equal [ "failed", "moving" ], state.values_at("status", "reason")
    assert locks(@rig).join("0123456789abcdef").file?, "left, and free"
    assert_empty @rig.installation.log

    @rig.prepare
    @rig.job.update { it["locks"] = [] }
    assert_equal [ "failed", "moving" ], @rig.switch.values_at("status", "reason")
    assert_empty @rig.installation.log

    @rig.prepare
    @rig.job.update { it["locks"] = Brain::Updater::Restore::Moves.new(@rig.data).left }
    assert_equal "succeeded", @rig.switch["status"], @rig.logged.inspect
  ensure
    input&.close
  end

  test "looks for the locks where a move puts them" do
    service = ActiveStorage::Blob.service
    root = service.root
    service.instance_variable_set(:@root, @rig.data.join("files").to_s)
    moves = Brain::Updater::Restore::Moves.new(@rig.data)
    assert_not moves.under_way?

    lock = Original::MoveLock.take("0123456789abcdef", leaving: true)
    assert moves.under_way?
    lock.release
    assert_not moves.under_way?
    assert_empty moves.left
  ensure
    service.instance_variable_set(:@root, root)
  end

  test "writes until when the kept Brain was the owner's, in the job and beside it, before anything moves; a switch that went back leaves no such folder" do
    @rig.prepare
    @rig.job.update { it["plan"]["core"] = [ 1, 2 ] }
    travel_to(Time.utc(2026, 12, 8, 10)) { @rig.switch }
    note = JSON.parse(@rig.kept.join("brain.json").read)
    assert_equal({ "until" => "2026-12-08T10:00:00.000Z", "core" => [ 1, 2 ] }, note)
    assert_equal note["until"], @rig.job.read["left_at"]
  end

  test "refuses a job whose plan does not say the owner asked for it in person, with nothing stopped" do
    [ nil, "owner", { "presence" => "agent", "via" => "ui" }, { "presence" => "owner", "via" => "cli" } ].each do |by|
      @rig.prepare
      @rig.job.update { it["plan"]["by"] = by }

      assert_equal [ "failed", "not_owner" ], @rig.switch.values_at("status", "reason"), by.inspect
      assert_empty @rig.installation.log
      assert_equal @rig.whole("today"), @rig.brain
    end
  end

  test "refuses a job made for another version than the one that runs, and one another program took" do
    @rig.prepare
    @rig.job.update { it["plan"]["name"] = "brain-3.0.9-#{Update.platform}" }
    assert_equal [ "failed", "package" ], @rig.switch.values_at("status", "reason"), "one that is not here"

    # One that is here, as an update leaves it, and does not run.
    other = FakeRelease.new("3.0.9")
    @rig.installation.install(other)
    @rig.prepare
    @rig.job.update { it["plan"].merge!("version" => "3.0.9", "name" => other.name) }
    assert_equal [ "failed", "package" ], @rig.switch.values_at("status", "reason"), "one that does not run"
    assert_empty @rig.installation.log

    rig = RestoreRig.new.prepare
    rig.job.update { it["updater"] = true }
    before = rig.job.read
    assert_equal before, rig.switch
    assert_empty rig.installation.log
  ensure
    rig&.remove
  end

  test "sweeps only what it made and left unfinished: never a kept Brain whatever its shape, a failed one, a link or another's folder, and nothing after a refusal" do
    keep = %w[ kept-whole/storage kept-whole/files kept-0123456789ab/storage kept-half/files kept-empty failed-0123456789ab/storage staging-minha discarded-0123 outra ]
    go = %w[ staging-0123456789ab discarded-0123456789cd/storage ]
    (keep + go).each { @rig.restore.join(it).mkpath }
    outside = @rig.data.join("outside").tap(&:mkpath)
    File.symlink(outside, @rig.restore.join("staging-ffffffffffff"))
    leftovers = Brain::Updater::Restore::Leftovers.new(@rig.restore)

    refused = @rig.restore.join("refused-0123456789ab").tap { it.write("") }
    leftovers.sweep
    (keep + go).each { assert @rig.restore.join(it).directory?, it }

    refused.delete
    leftovers.sweep
    keep.each { assert @rig.restore.join(it).directory?, it }
    go.each { assert_not @rig.restore.join(it.split("/").first).exist?, it }
    assert outside.directory?
    assert @rig.restore.join("staging-ffffffffffff").symlink?
  end

  private
    def locks(rig) = rig.data.join("files/.entrada/travas").tap(&:mkpath)

    # Another process halfway through a move, until its input closes.
    def holding_a_move(rig = @rig)
      ready, says = IO.pipe
      waits, input = IO.pipe
      script = "f = File.open(ARGV[0], File::RDWR | File::CREAT); f.flock(File::LOCK_EX); f.write('saindo'); f.flush; puts 'held'; $stdout.flush; $stdin.read; File.delete(ARGV[0])"
      pid = Process.spawn(RbConfig.ruby, "-e", script, locks(rig).join("0123456789abcdef").to_s, in: waits, out: says)
      [ waits, says ].each(&:close)
      ready.gets
      [ pid, input ]
    end

    def inodes = %w[ storage files ].flat_map { @rig.data.join(it).glob("**/*") }.select { it.file? && it.extname != ".sqlite3-shm" && it.extname != ".sqlite3-wal" }.sort.to_h { [ it.to_s, it.stat.ino ] }

    # Another process with a database open, which has just written on it: Solid Queue's, a moment after Puma ended.
    def holding(file)
      ready, says = IO.pipe
      waits, input = IO.pipe
      script = "require 'sqlite3'; db = SQLite3::Database.new(ARGV[0]); db.execute(%q(INSERT INTO rows VALUES ('written by the last one'))); puts 'open'; $stdout.flush; $stdin.read; db.close"
      pid = Process.spawn(RbConfig.ruby, "-e", script, file.to_s, in: waits, out: says)
      [ waits, says ].each(&:close)
      ready.gets
      [ pid, input ]
    end
end
