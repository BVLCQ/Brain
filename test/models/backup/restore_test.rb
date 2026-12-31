require "test_helper"

# A restore whole (C-11, spec/06 §6): the preparation beside the Brain that works, the program that switches, and the way
# back, on an installation in a scratch folder.
class Backup::RestoreTest < ActiveSupport::TestCase
  include Restoring

  test "puts the copy in place, documents and all, with no job of before waiting, and keeps today's Brain whole; then goes back to it" do
    copy = other_copy
    today, copied = brain, picture
    state = restore(copy)

    assert_equal [ "succeeded", nil ], state.values_at("status", "reason")
    assert_equal %w[ done ], state["steps"].values.pluck("state").uniq
    title, stored, waiting = brain
    assert_equal [ "cópia", 0 ], [ title, waiting ]
    assert_equal [ "com chave de antes", "da cópia" ], files.find.select(&:file?).map(&:read).sort
    assert_equal %w[ 2026/11 ch/av ], stored.keys.map { File.dirname(it) }.sort, "each where Brain looks for it"
    kept = Backup::Restore.kept.sole
    assert_equal today, brain(kept.folder), "the drafts of a drop with it"
    assert_equal copied, picture.slice(*copied.keys), "the copy it came from is as it was"
    assert_equal %w[ antes-de-restaurar sob-demanda ], shelf.copies.map(&:why).sort
    shelf.copies.each(&:verify)
    assert_empty restores.children.map { it.basename.to_s }.grep_v(/\A(?:kept-\h+|job\.json|(?:restorer|preparation)\.lock)\z/)

    mark_as "escrito na cópia"
    after = brain
    assert_equal "succeeded", go_back["status"]
    assert_equal today.first(2), brain.first(2), "exactly what was there"
    assert_equal 0, brain.last, "but for the jobs that waited"
    assert_equal after, brain(Backup::Restore.kept.sole.folder), "and what was written meanwhile is kept in its turn"
    assert_equal 2, shelf.copies.count { it.why == Backup::BEFORE_RESTORE }
  end

  test "brings the search index of the copy's own moment, whole and in step with its rows, and back again" do
    copy = other_copy
    in_copy, in_today = index_of(copy.path.join(Backup::Copy::DATABASE)), index_of(data.join("storage", primary))
    assert_not_equal in_copy, in_today
    restore(copy)
    assert_equal in_copy, index_of(data.join("storage", primary))
    assert_includes in_copy.last, [ "TASK-CÓPIA", "cópia" ]
    go_back
    assert_equal in_today, index_of(data.join("storage", primary))
  end

  # The memory server is not switched, and may hold what the restored Brain has not: its first start takes the account of what
  # the server holds from the Brain that was there, and asks for the sync itself, by the way a write asks.
  test "a restore with no write after it asks for one memory sync, on the account of the Brain that was there; so does the way back" do
    turn_memory_on
    copy = other_copy
    memory(data.join("storage", primary), "SRC-0001" => "de hoje", "SRC-0003" => "novo")
    restore(copy)
    memory_here "SRC-0001" => "de antes", "SRC-0002" => "saiu depois"

    assert_enqueued_jobs(1, only: Search::RebuildJob) { assert_enqueued_jobs(1, only: Memory::SyncJob) { 3.times { first_start } } }
    assert_equal({ "SRC-0001" => "de hoje", "SRC-0003" => "novo" }, memory_here)
    assert_equal [ "aviso", "memory_behind" ], health
    assert_match(/O que estava aqui antes continua guardado inteiro.*memória/, Health::Checks.restore.cause)

    in_step
    assert_equal [ "ok", "done" ], health
    first_start
    travel(3.months) { Memory::Sync.store.clear; assert_equal [ "ok", "done" ], health }

    clear_enqueued_jobs
    go_back
    assert_enqueued_jobs(1, only: Search::RebuildJob) { assert_enqueued_jobs(1, only: Memory::SyncJob) { 2.times { first_start } } }
    assert_equal [ "aviso", "memory_behind" ], health
  end

  # On the copy of before an import he may say yes to little, and then put the later copy back.
  { "all it has" => true, "a document the cost had not" => false }.each do |what, stands|
    test "his yes to the LLM goes along in a restore that brings #{what}: #{stands}" do
      turn_memory_on
      MemorySetup.current.update!(mode: "full", providers: { "llm" => "anthropic" })
      read = Memory::Corpus.new.documents.select { it.bank == "memory" }.to_h { [ it.id, Memory::Reading.sign(it.signature, "full") ] }
      read = read.drop(1).to_h unless stands
      kept = restores.join("kept-#{restore(other_copy)["id"]}", "storage", primary)
      write_rows kept, %w[ events ]
      memory kept, read.merge("!" => JSON.generate("terms" => Memory::Agreement.terms, "jobs" => [ 7 ]))
      Backup::Source.open(kept, readonly: false) { |db| db.execute("UPDATE memory_documents SET stored_at = '2026-12-01 10:00:00'") }
      first_start
      assert_equal [ read, stands, stands ], [ memory_here, Memory::Agreement.current.present?, Memory::Reading.new.current == "full" ]
      assert Memory::Agreement.last, "the row stays, to say which jobs have had theirs"
    end
  end

  test "its gate says, while such a yes stands, when that one ends" do
    MemorySetup.current.update!(mode: "full", providers: { "llm" => "anthropic" })
    copy = other_copy
    says = -> { in_person { Backup::Restore::Plan.of(copy: copy.name) }.lines.map(&:to_s).include?(I18n.t("restores.gate.memory_yes")) }
    assert_not says.call
    Memory::Agreement.give(run: 7)
    assert says.call
    MemorySetup.current.update!(mode: "embed")
    assert_not says.call
  end

  test "asks for no memory sync while memory is off, on either side, or where it would send further than it did" do
    turn_memory_on
    copy = other_copy
    off = -> { extensions(:hindsight).update!(enabled: false) }
    on = -> { extensions(:hindsight).update!(enabled: true) }
    further = -> { MemorySetup.create!(mode: "full", providers: { "llm" => "openai" }, consents: { "llm" => { "provider" => "openai", "at" => Time.current.iso8601 } }) }
    { "off in the restored one" => [ on, off ], "off in the one that was there" => [ off, on ], "a cloud the one that was there did not use" => [ on, further ] }.each do |what, (before, after)|
      before.call
      assert_equal "succeeded", restore(copy)["status"], what
      after.call
      assert_no_enqueued_jobs(only: Memory::SyncJob) { first_start }
      assert_equal [ "ok", "done" ], health, what
      assert_equal "restore_applied", Event.order(:id).last.action, what
    end
  end

  test "asks for no memory sync after one that did not go live, and asks the server nothing without the account of the kept Brain" do
    turn_memory_on
    copy = other_copy
    @installation.app_dir.join("current/.marks").write("health")
    assert_equal "rolled_back", restore(copy)["status"]
    assert_no_enqueued_jobs(only: [ Memory::SyncJob, Search::RebuildJob ]) { first_start }

    @installation.app_dir.join("current/.marks").write("")
    memory_here "SRC-0001" => "da cópia"
    assert_equal "succeeded", restore(copy)["status"]
    Backup::Restore::Closing.settle
    FileUtils.rm_rf(Backup::Restore.kept.first.folder)
    assert_enqueued_jobs(1, only: Memory::SyncJob) { first_start }
    assert_equal({ "SRC-0001" => "da cópia" }, memory_here)
    extensions(:hindsight).update!(enabled: true)
    assert_equal "untold", Memory.silence
  end

  test "the first start tells it, and looks again while the program still judges the Brain it started" do
    assert_no_enqueued_jobs { Backup::Restore.settle_later }
    copy = other_copy
    restore(copy)
    assert_enqueued_jobs(1, only: Backup::SettleRestoreJob) { Backup::Restore.settle_later }

    job = Backup::Restore.job
    job.update { it.merge!("status" => "running", "journal" => "started", "updater" => true) }
    job.hold!
    assert_enqueued_jobs(1, only: Backup::SettleRestoreJob) { Backup::SettleRestoreJob.perform_now }
    assert_not Event.exists?(action: "restore_applied")

    job.complete
    job.release
    assert_no_enqueued_jobs(only: Backup::SettleRestoreJob) { Backup::SettleRestoreJob.perform_now }
    assert Event.exists?(action: "restore_applied")
    assert_no_enqueued_jobs { Backup::Restore.settle_later }
  end

  # The restored database is older than the copies made after it, so the rows of what is only in them are not in it, and the
  # pruning's rule alone would let them go one by one (Backup::Pruning).
  test "the copies newer than the restored one stay, whatever is made after it, until he deletes them; and so after the way back" do
    source
    add_file("um")
    chosen = make_copy(at: 30.days.ago)
    writing { it.execute("INSERT INTO active_storage_blobs (key, filename, service_name, byte_size, checksum, created_at, metadata) SELECT 'dois', 'dois', 'test', 4, 'x', created_at, '{}' FROM active_storage_blobs LIMIT 1") }
    older = make_copy(at: 40.days.ago)
    newer = [ 20, 10 ].map { |days| make_copy(at: days.days.ago) }
    assert_equal "succeeded", restore(chosen)["status"]
    safety = Backup::Restore.job.read.dig("plan", "safety")
    first_start
    held = [ *newer.map(&:name), safety ]
    assert_equal held.sort, Backup::Restore.newer_copies.keys.sort

    writing { it.execute("DELETE FROM active_storage_blobs WHERE key = 'dois'") }
    6.times { |week| travel_to((week + 1).weeks.from_now) { shelf.prune(keep: 4, latest: make_copy(at: Time.current)) } }
    names = shelf.copies.map(&:name)
    assert_empty held - names
    assert_equal 4 + held.size, names.size, "and the older ones go as always: #{[ chosen, older ].map(&:name)}"

    FileUtils.rm_rf(newer.first.path)
    travel_to(8.weeks.from_now) { shelf.prune(keep: 4, latest: make_copy(at: Time.current)) }
    assert_equal 4 + held.size - 1, shelf.copies.size
  end

  test "is the owner's in person: no other voice, way in or second use, and never without him as an argument" do
    copy = other_copy
    voices = PRESENCE_CASES.except(:owner).values.map { { via: "ui", **it } } + [ { presence: "owner", via: "cli" }, { presence: "owner", via: "mcp" }, { presence: "owner" },
      { presence: "owner", via: "ui", undoing: Event.first }, { presence: "owner", via: "ui", actor_kind: "extension", actor_name: "focus" }, {} ]
    voices.each do |voice|
      Current.set(presence: nil, **voice) { assert_raises(Brain::Error::GateRequired, Brain::Error::ForbiddenPresence, voice.inspect) { Backup::InPerson.now } }
    end

    him = in_person { Backup::InPerson.now }
    voices.each do |voice|
      Current.set(presence: nil, **voice) { assert_raises(Brain::Error::GateRequired, Brain::Error::ForbiddenPresence) { Backup::Restore.from_copy(copy.name, by: him) } }
    end
    in_person do
      [ nil, "owner", true, Current ].each { |by| assert_raises(ArgumentError, by.inspect) { Backup::Restore.from_copy(copy.name, by:) } }
      assert_raises(ArgumentError) { Backup::Restore.from_copy(copy.name) }
      assert_raises(NoMethodError) { Backup::InPerson.new }
      assert_not restores.join("job.json").exist?

      Backup::Restore.from_copy(copy.name, by: him)
      Backup::Restore.job.finish(:failed, reason: :disk)
      assert_raises(Brain::Error::GateRequired) { Backup::Restore.from_copy(copy.name, by: him) }
    end
    event = Event.where(action: "restore_started").sole
    assert_equal "owner", event.presence
    assert_not event.undoable?
  end

  test "does nothing with a job whose plan does not say the owner asked" do
    copy = other_copy
    [ nil, { "presence" => "agent", "via" => "ui" }, { "presence" => "owner", "via" => "mcp" }, "owner" ].each do |by|
      in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
      Backup::Restore.job.update { it["plan"]["by"] = by }
      Backup::RestoreJob.perform_now

      assert_equal %w[ failed not_owner ], Backup::Restore.job.read.values_at("status", "reason")
      assert_equal 1, shelf.copies.size
    end
  end

  test "restores a copy made after he deleted a note's version before, which its list names" do
    source
    add_file("nota-antes.md", nil)
    add_file("nota-agora.md")
    add_edit("nota-antes.md", "nota-agora.md")
    copy = other_copy
    assert_equal 0, copy.incomplete

    assert_equal %w[ nota-antes.md ], JSON.parse(copy.path.join("manifest.json").read)["let_go"]
    assert_equal "succeeded", restore(copy)["status"]
  end

  test "refuses a copy whose rows or list lead outside it, or do not agree, before anything is made" do
    secret = @workspace.join("segredo.txt").tap { it.write("do dono") }
    lost = ->(name) { ->(db, list) { db.execute("INSERT INTO active_storage_blobs (key, filename, service_name, byte_size, created_at) SELECT ?, 'x', service_name, 1, created_at FROM active_storage_blobs LIMIT 1", [ name ]); list["missing"] << name } }
    key = ->(name) { ->(db, _) { db.execute("UPDATE active_storage_blobs SET key = ? WHERE key = 'chave-antiga'", [ name ]) } }
    {
      "a parent folder" => key.("../../segredo.txt"), "one inside a path" => key.("2026/../../../segredo.txt"), "an absolute name" => key.(secret.to_s),
      "a key with no slash that folds out of the folder" => key.("..segredo"), "Brain's own corner" => key.(".entrada/x"), "an empty part" => key.("2026//x"),
      "another store" => ->(db, _) { db.execute("UPDATE active_storage_blobs SET service_name = 'outro'") },
      "a row with no file" => ->(db, _) { db.execute("INSERT INTO active_storage_blobs (key, filename, service_name, byte_size, created_at) SELECT '2026/11/nada.md', 'x', service_name, 1, created_at FROM active_storage_blobs LIMIT 1") },
      "a parent folder, which the list says was already lost" => lost.("../../segredo.txt"), "one that folds out, said to be lost" => lost.("..segredo"),
      "Brain's own corner, said to be lost" => lost.(".entrada/x"),
      "a file with no row" => ->(db, _) { db.execute("DELETE FROM active_storage_blobs WHERE key = 'chave-antiga'") }
    }.each do |what, change|
      copy = forge(other_copy, &change)
      copy.verify
      assert_refused :copy_hostile, copy, what
    end

    {
      "a list that leaves the copy" => ->(copy) { list(copy) { it["entries"].last["path"] = "arquivos/../../segredo.txt" } },
      "an absolute path in the list" => ->(copy) { list(copy) { it["entries"].last["path"] = secret.to_s } },
      "a link for a file" => ->(copy) { stored(copy).tap(&:delete).make_symlink(secret) },
      "a link for a folder" => ->(copy) { stored(copy).dirname.tap { |it| FileUtils.rm_rf(it) }.make_symlink(@workspace) },
      "a byte changed" => ->(copy) { stored(copy).binwrite("X" * stored(copy).size) },
      "a database that is none" => ->(copy) { copy.path.join("brain.sqlite3").binwrite("x" * 9000) }
    }.each do |what, harm|
      copy = other_copy
      harm.call(copy)
      if Backup::Copy.new(copy.path).ok?
        assert_refused :copy_damaged, copy, what
      else
        assert_raises(Brain::Error::Validation, what) { restore(copy) }
        forget copy
      end
    end
    assert_equal "do dono", secret.read
  end

  test "refuses a copy that changes between its check and the new folder, and never reads through a link, even to the same bytes" do
    copy = other_copy
    file = stored(copy)
    twin = @workspace.join("gemeo").tap { it.binwrite(file.binread) }
    { "other bytes" => -> { file.binwrite("X" * file.size) }, "a link to the same bytes" => -> { file.delete; file.make_symlink(twin) }, "gone" => -> { file.delete } }.each do |what, harm|
      file.delete if file.symlink? || file.exist?
      file.binwrite(twin.binread)
      origin = Backup::Restore::FromCopy.new(Backup::Copy.new(copy.path))
      origin.check
      harm.call
      target = @workspace.join("nova-#{SecureRandom.hex(4)}").tap { it.join("storage").mkpath }

      error = assert_raises(Backup::Restore::Refused, what) { origin.write(storage: target.join("storage"), files: target.join("files"), primary:) }
      assert_equal :copy_damaged, error.reason, what
    end
  end

  test "takes a copy that says which originals Brain had already lost" do
    source
    add_file("2026/11/perdido.md", nil)
    copy = make_copy
    assert_equal 1, copy.incomplete

    assert_equal "succeeded", restore(copy)["status"]
  end

  test "refuses one written by a newer Brain, in plain words, and one that did not reach this version" do
    newer = forge(other_copy) { |db, list| db.execute("INSERT INTO schema_migrations (version) VALUES ('20990101000000')"); list["core"] << 20990101000000 }
    assert_refused :newer, newer
    assert_match "versão mais nova", Health::Checks.restore.cause

    older = forge(other_copy) { |db, _| db.execute("DELETE FROM schema_migrations WHERE version = (SELECT MAX(version) FROM schema_migrations)") }
    { "no migration" => ->(_) { true }, "a failed one" => ->(data) { up_to_date(data); queue_of(data); false },
      "one that lost history" => ->(data) { up_to_date(data); Backup::Source.open(data.join("storage", primary), readonly: false) { |db| drop_history(db) }; true } }.each do |what, migrator|
      Backup::Restore::Preparation.migrator = migrator
      assert_equal %w[ failed migration ], restore(older).values_at("status", "reason"), what
      assert_empty @installation.log, what
      assert_not restores.glob("staging-*").any?, what
    end

    Backup::Restore::Preparation.migrator = ->(data) { up_to_date(data); queue_of(data); true }
    assert_equal "succeeded", restore(older)["status"]
    assert_not_includes Backup::Restore::Origin.schema_of(older.path.join("brain.sqlite3")), Backup::Restore::Origin.known_schema.max, "the copy itself was not migrated"
  end

  test "asks for room for both before it makes either, on one disk or two" do
    copy = other_copy
    own = Backup::Restore::FromCopy.new(copy).tap(&:check).bytes + Backup::Work::MARGIN
    safety = Backup::Source.new.bytes + Backup::Work::MARGIN
    # [ same disk, free where the copies go, free where Brain is, enough? ]
    [ [ true, safety + own - 1, 1.terabyte, false ], [ true, safety + own, 0, true ], [ false, safety - 1, own, false ], [ false, safety, own - 1, false ],
      [ false, safety, own, true ], [ false, own, own, own >= safety ], [ true, nil, nil, true ] ].each do |same, there, here, enough|
      @health_machine.free_bytes = here
      folder = Backup::Folder.current
      folder.define_singleton_method(:same_disk?) { same }
      folder.define_singleton_method(:free_bytes) { there }
      in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
      Backup::Restore::Preparation.launcher = -> { Backup::Restore.job.finish(:failed, reason: :disk) }
      preparation = Backup::Restore::Preparation.new
      preparation.define_singleton_method(:backups) { folder }
      preparation.perform

      made = shelf.copies.count { it.why == Backup::BEFORE_RESTORE }
      assert_equal enough ? [ "disk", 1 ] : [ "no_room", 0 ], [ Backup::Restore.job.read["reason"], made ], [ same, there, here ].inspect
      shelf.copies.each { |it| FileUtils.rm_rf(it.path) if it.why == Backup::BEFORE_RESTORE }
      FileUtils.rm_rf(restores)
    end
  end

  test "stops with nothing changed when today's copy cannot be made or the disk fails, and a new try can start" do
    copy = other_copy
    today = brain
    { safety: [ Backup::Work, :shelve, Backup::Refused.new(:database_damaged) ], no_room: [ Backup::Work, :shelve, Errno::ENOSPC ], disk: [ Backup::Restore::FromCopy, :write, Errno::EIO ] }.each do |reason, (owner, method, error)|
      original = owner.instance_method(method)
      owner.define_method(method) { |*, **| raise error }
      state = restore(copy)
      owner.define_method(method, original)

      assert_equal [ "failed", reason.to_s, "none" ], state.values_at("status", "reason", "rollback")
      assert_includes state["steps"].values.pluck("state"), "failed"
      assert_equal today, brain
      assert_empty restores.glob("staging-*")
      assert_empty @installation.log
    ensure
      owner.define_method(method, original)
    end
    assert_equal "succeeded", restore(copy)["status"]
  end

  # The disk refuses the job's last word too, so the job goes on saying "running" in a process that lives.
  test "on a full disk the half-made folder goes first, and the next look closes the job" do
    copy, today = other_copy, brain
    jobs, write = Brain::Updater::Restore::Job, Backup::Restore::FromCopy.instance_method(:write)
    Backup::Restore::FromCopy.define_method(:write) do |storage:, **|
      storage.join("half").write("x")
      jobs.define_method(:write) { |_| raise Errno::ENOSPC }
      raise Errno::ENOSPC
    end
    assert_raises(Errno::ENOSPC) { restore(copy) }
    jobs.remove_method(:write)

    assert_empty restores.glob("staging-*")
    assert_equal "running", Backup::Restore.job.read["status"]
    assert_raises(Original::MoveLock::Restoring) { Original::MoveLock.refuse_a_restore }
    Backup::Schedule.tick
    assert_equal [ "failed", "interrupted", true ], Backup::Restore.job.read.values_at("status", "reason", "settled")
    assert_nothing_raised { Original::MoveLock.refuse_a_restore }
    assert_equal today, brain
  ensure
    Backup::Restore::FromCopy.define_method(:write, write)
    jobs.remove_method(:write) if jobs.private_method_defined?(:write, false) || jobs.method_defined?(:write, false)
  end

  # As long as the disk needs, or a laptop slept in the middle: each step holds the job's lock, and the look finds it held.
  test "a step that takes hours is never taken for a dead one, whatever the clock says" do
    copy = other_copy
    steps = [ [ Backup::Restore::FromCopy, :check ], [ Backup::Work, :shelve ], [ Backup::Restore::FromCopy, :write ], [ Backup::Restore::FromCopy, :arrived? ] ]
    originals = steps.map { |owner, method| owner.instance_method(method) }
    seen, test = [], self
    steps.zip(originals) do |(owner, method), original|
      owner.define_method(method) do |*args, **options|
        original.bind_call(self, *args, **options).tap do
          test.travel 9.hours
          Backup::Schedule.tick
          seen << [ method, Backup::Restore.under_way?, Backup::Restore.job.read["status"] ]
        end
      end
    end
    assert_equal "succeeded", restore(copy)["status"]
    assert_equal steps.map { |_, method| [ method, true, "running" ] }, seen.uniq
  ensure
    steps.zip(originals) { |(owner, method), original| owner.define_method(method, original) }
  end

  test "one whose process was killed is closed at the next look, and not before" do
    Backup::Restore.job.start({ "at" => "01/12/2026 09:00" })
    program = <<~RUBY
      require "#{Rails.root.join("lib/brain/updater/restore/job.rb")}"
      job = Brain::Updater::Restore::Job.new(ARGV.first)
      job.preparing { job.update { it["preparing"] = true }; puts "at work"; $stdout.flush; sleep }
    RUBY
    IO.popen([ RbConfig.ruby, "-e", program, restores.to_s ], close_others: true) do |other|
      assert_equal "at work\n", other.gets
      travel 9.hours
      Backup::Schedule.tick
      assert_equal "running", Backup::Restore.job.read["status"]
      Process.kill(:KILL, other.pid)
    end
    Backup::Schedule.tick
    assert_equal %w[ failed interrupted ], Backup::Restore.job.read.values_at("status", "reason")

    # Asked for by a process that is gone, and only now begun: the look sees the old name, and still finds the lock held.
    Backup::Restore.job.start({ "at" => "01/12/2026 09:00" })
    Backup::Restore.job.update { it["pid"] = 999_999 }
    Backup::Restore.job.preparing { Backup::Schedule.tick }
    assert_equal "running", Backup::Restore.job.read["status"]
  end

  test "keeps its lock until the program has the job, and one that never comes is told and cannot come late" do
    copy, pause = other_copy, Backup::Restore::Preparation.pause
    Backup::Restore::Preparation.launcher = -> { true }
    looks = 0
    Backup::Restore::Preparation.pause = lambda do |_|
      Backup::Schedule.tick
      assert Backup::Restore.under_way?
      switch if (looks += 1) == 3
    end
    assert_equal [ "succeeded", 3 ], [ restore(copy)["status"], looks ]
    first_start

    Backup::Restore::Preparation.pause = ->(_) { looks += 1 }
    assert_equal %w[ failed unexpected ], restore(copy).values_at("status", "reason")
    assert_empty restores.glob("staging-*")
    assert_raises(Brain::Updater::Job::Busy) { Backup::Restore.job.adopt }
  ensure
    Backup::Restore::Preparation.pause = pause
  end

  test "never runs beside a backup, an update or another restore, and none of them beside it" do
    copy = other_copy
    begin_it = -> { in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) } }
    run = in_person { Backup.start_now }
    assert_match "backup está em andamento", assert_raises(Brain::Error::Validation) { begin_it.call }.message
    in_person { run.cancel }
    Update.job.start({ "version" => "3.0.1" })
    assert_match "atualização", assert_raises(Brain::Error::Validation) { begin_it.call }.message
    Update.job.finish(:failed)

    begin_it.call
    assert_match "restauração", assert_raises(Brain::Error::Validation) { begin_it.call }.message
    assert_match "restauração", assert_raises(Brain::Error::Validation) { in_person { Backup.start_now } }.message
    half = folder.path.join("#{Backup::Work::PARTIAL}-#{Backup.mark.first(8)}-aa11").tap(&:mkpath)
    Backup::TickJob.perform_now
    assert_predicate half, :directory?, "the copy it may be making is not swept from under it"
  end

  test "is closed by the next look when its worker died before the switch, and told once" do
    died = Class.new(Exception)
    copy = other_copy
    in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) }
    # Asked for in another process, as the page's is.
    Backup::Restore.job.update { it["pid"] = Process.ppid }
    migrator, Backup::Restore::Preparation.migrator = Backup::Restore::Preparation.migrator, ->(_) { raise died }
    assert_raises(died) { Backup::Restore::Preparation.new.perform }
    assert_equal Process.pid, Backup::Restore.job.read["pid"]
    gone = Process.spawn("true").tap { Process.wait(it) }
    Backup::Restore.job.update { it["pid"] = gone }
    Backup::Restore::Preparation.migrator = migrator
    today = brain

    2.times { Backup::TickJob.perform_now }

    assert_equal %w[ failed interrupted ], Backup::Restore.job.read.values_at("status", "reason")
    assert_equal({ "restore" => Backup::Restore.job.read["id"], "at" => Backup::Restore::FromCopy.new(copy).plan["at"], "safety" => shelf.copies.find { it.why == Backup::BEFORE_RESTORE }.name, "reason" => "interrupted", "rollback" => "none" },
      Event.where(action: "restore_failed").sole.particulars)
    assert_equal today, brain
    assert_equal "succeeded", restore(copy)["status"]
    assert_empty restores.glob("discarded-*"), "and what it had made goes"
  end

  test "does not go back to a Brain that is not whole" do
    restore(other_copy)
    kept = Backup::Restore.kept.sole
    kept.folder.join("storage", primary).binwrite("x" * 9000)
    assert_equal %w[ failed kept_damaged ], go_back(kept.name).values_at("status", "reason")

    File.symlink(kept.folder, restores.join("kept-ab"))
    assert_equal [ kept.name ], Backup::Restore.kept.map(&:name), "a link is none"
    FileUtils.rm_rf(kept.folder.join("files"))
    [ kept.name, "../storage", "kept-", nil ].each { |name| assert_raises(Brain::Error::Validation, name.inspect) { go_back(name) } }
    assert_empty Backup::Restore.kept
  end

  test "takes the drafts, the cut files and the strays the originals' own store left with today's Brain, and brings them all back" do
    service = ActiveStorage::Blob.services.fetch("test")
    root = service.root
    service.instance_variable_set(:@root, files.to_s)
    whole = in_person { Original.capture(io: StringIO.new("inteiro"), filename: "inteiro é.md") }
    cut = in_person { Original.capture(io: StringIO.new("cortado no meio"), filename: "cortado.md") }
    File.write(service.path_for(cut.file.key), "cortado")
    assert_equal [ true, false ], [ whole.file_whole?, cut.file_whole? ]
    [ Original::Shelf.workroom.join("ab" * 16), Original::Shelf.workroom.join("cd" * 16, "1"), files.join("2026/12/do dono.txt"),
      Original::Shelf.workroom.join(Original::MoveLock::FOLDER, "ef" * 8), Original::Shelf.workroom.join(Original::Drop::Report::FOLDER, "aa.json") ].each { |left| left.dirname.mkpath; left.write("meio") }
    before = picture(files)

    assert_equal "succeeded", restore(other_copy)["status"]
    assert_empty files.glob(".entrada/**/*", File::FNM_DOTMATCH), "no draft in the restored Brain"
    assert_equal "succeeded", go_back["status"]
    assert_equal before, picture(files)
    assert whole.file_whole?
    in_person { Original.capture(io: StringIO.new("cortado no meio"), filename: "cortado.md") }
    assert cut.file_whole?, "and the store mends the cut one there"
  ensure
    service&.instance_variable_set(:@root, root) if root
  end

  test "gives the new folder the way to today's keys, never a copy of them, and nobody else a look at it" do
    seen = nil
    Backup::Restore::Preparation.migrator = ->(data) { seen = [ data.join("master.key").readlink, data.stat.mode & 0o777, data.join("storage", primary).stat.mode & 0o777 ]; queue_of(data); true }
    restore(other_copy)

    assert_equal [ data.join("master.key"), 0o700, 0o600 ], seen
    assert_equal "k" * 32, data.join("master.key").read
  end

  test "tells how it went in Atividade and in Saúde, once and in plain words" do
    assert_nil Health::Checks.restore
    copy = other_copy
    restore(copy)
    2.times { Backup::TickJob.perform_now }
    assert_equal %w[ restore_kept_closed restore_applied ], Event.where("action LIKE 'restore_%'").where.not(action: "restore_started").order(:id).pluck(:action)
    assert_equal [ "ok", "done" ], health
    travel(1.month) { assert_equal [ "ok", "done" ], health }

    @installation.app_dir.join("current/.marks").write("health")
    assert_equal "rolled_back", restore(copy)["status"]
    Backup::TickJob.perform_now
    assert_equal "health", Event.where(action: "restore_rolled_back").sole.particulars["reason"]
    assert_equal [ "aviso", "rolled_back" ], health
    assert_match "não passou na checagem de saúde", Health::Checks.restore.cause
    travel(8.days) { assert_nil Health::Checks.restore }

    job = Backup::Restore.job
    { { "start_failed" => true } => %w[ erro start_failed ], { "status" => "failed", "rollback" => "incomplete" } => %w[ erro incomplete ],
      { "status" => "running", "journal" => "started", "updater" => true, "rollback" => nil, "start_failed" => nil } => %w[ ok running ],
      { "plan" => { "version" => "2.9", "at" => "x" } } => %w[ erro stuck ] }.each do |change, expected|
      job.update { it.merge!(change) }
      assert_equal expected, health, change
    end
  end

  test "says in words every reason one may stop for" do
    sources = [ *Dir[Rails.root.join("app/models/backup/restore/*.rb")], Rails.root.join("lib/brain/updater/restore/switcher.rb"), Rails.root.join("lib/brain/updater/applier.rb") ]
    reasons = sources.flat_map { File.read(it).scan(/(?:refuse|refused|give_up|Failure\.new)[ (]\(?:(\w+)/).flatten }.uniq
    assert_operator reasons.size, :>, 15
    # `service_file` is an update's alone: a restore changes no version, and never touches the file that starts Brain.
    (reasons - %w[ backup service_file ] + %w[ interrupted ]).each { assert I18n.exists?("restores.reasons.#{it}"), it }
  end

  private
    def health = Health::Checks.restore.then { [ it.level, it.reason ] }

    def assert_refused(reason, copy, what = reason)
      today, there = brain, folder.path.children.sort
      state = restore(copy)

      assert_equal [ "failed", reason.to_s, "none" ], state.values_at("status", "reason", "rollback"), what
      assert_equal [ there, today ], [ folder.path.children.sort, brain ], "#{what}: no copy of today was made yet, and nothing changed"
      assert_empty restores.glob("staging-*"), what
      assert_empty @installation.log, "#{what}: Brain was never stopped"
      forget copy
    end

    def forget(copy)
      FileUtils.rm_rf([ copy.path, @workspace.join("vivo") ])
      @source = nil
    end

    def list(copy)
      file = copy.path.join("manifest.json")
      file.write(JSON.generate(JSON.parse(file.read).tap { yield it }))
    end

    def stored(copy) = copy.path.join("arquivos/2026/11/ata \u00E9.md")

    def up_to_date(data)
      Backup::Source.open(data.join("storage", primary), readonly: false) { it.execute("INSERT OR IGNORE INTO schema_migrations (version) VALUES (?)", [ Backup::Restore::Origin.known_schema.max.to_s ]) }
    end

    def drop_history(db)
      db.execute("DROP TRIGGER events_refuse_delete")
      db.execute("DELETE FROM events WHERE id = (SELECT MAX(id) FROM events)")
    end
end
