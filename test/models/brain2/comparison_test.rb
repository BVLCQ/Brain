require "test_helper"
require_relative "../../support/brain2_folder"
require_relative "../../support/brain2_program"
require_relative "../../support/empty_brain"

# The goals' numbers as Brain 2's own program works them out (P9-01d, Q-111 A; spec/09 §3): what it runs on, what it may do, what is
# said when it gives none, and what becomes of the copy.
class Brain2::ComparisonTest < ActiveSupport::TestCase
  include Brain2Folder, Brain2Program, EmptyBrain, DiskFixtures, ActiveJob::TestHelper

  # What the program sees where it runs, left in the copy for the test to read.
  LOOK_AROUND = <<~PYTHON
    seen = {"cwd": os.getcwd(), "environment": dict(os.environ), "isolated": sys.flags.isolated, "bytecode": sys.dont_write_bytecode,
            "given": str(self.brain.inst), "pid": os.getpid()}
    with open("visto.json", "w") as out:
        json.dump(seen, out)
  PYTHON

  setup do
    empty_the_brain
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    @folders = Pathname(Dir.mktmpdir("brain2-folder-"))
    @folder = write_program(write_bakery(@folders.join("padaria")))
    hand_python
  end

  teardown do
    FileUtils.rm_rf(@folders)
    Brain2::Import::Comparison.timeout = 120
  end

  test "says the goals are equal, and the copy is gone, when the import matches" do
    before = picture_of(@folder)
    run = import

    assert_equal [ "concluido", %w[ feito ] * 3 ], [ run.status, run.steps.map(&:state) ], run.steps.map(&:message).inspect
    assert_equal({ "GOAL-1" => [ [ 0, "em-risco" ], [ 0, "em-risco" ] ] }, report.goals_compared)
    assert_equal [ "left", 0, nil, nil ], [ report.verdict, report.goals_that_differ, report.uncompared, report.copy ]
    assert_empty copies
    assert_equal before, picture_of(@folder), "his folder is only read"
  end

  test "asks the extension for the goals, and how his folder is, as itself" do
    voices = []
    just_before(Brain2::Import.importer, :goals) { voices << [ Current.voice, ActiveRecord::Base.current_preventing_writes ] }
    just_before(Brain2::Import.importer, :state) { voices << [ Current.voice, ActiveRecord::Base.current_preventing_writes ] }
    import

    assert_equal [ [ "extension", true ] ] * 2, voices
  end

  test "is given the lock on its copy, so it stays held while the program runs, though Brain died" do
    write_program(@folder, goals: {}, body: <<~PYTHON)
      lock = next(name for name in os.listdir("..") if name.endswith(".lock"))
      with open("visto.json", "w") as out:
          json.dump(os.path.samestat(os.fstat(3), os.stat("../" + lock)), out)
    PYTHON
    import

    assert_equal "true", Brain2::Import::Copy.kept.path.join("visto.json").read
  end

  test "marks the goals that differ, or are on one side alone, and keeps the copy, private, until he deletes it" do
    write_program(@folder, goals: { "GOAL-1" => [ 40, "atencao" ], "GOAL-7" => [ nil, "em-dia" ] })
    import

    assert_equal({ "GOAL-1" => [ [ 40, "atencao" ], [ 0, "em-risco" ] ], "GOAL-7" => [ [ nil, "em-dia" ], nil ] }, report.goals_compared)
    assert_equal [ "differs", 2, true ], [ report.verdict, report.goals_that_differ, report.match? ]
    kept = Brain2::Import::Copy.kept
    assert_equal [ kept.path ], copies
    assert kept.path.to_s.start_with?("#{@health_machine.data_dir}/tmp/")
    assert_equal "~/Brain/tmp/x", Brain2::Import::Copy.new(Pathname(Dir.home).join("Brain/tmp/x")).address
    assert_equal kept.path.to_s, kept.address, "out of his home it is whole"
    assert_equal [ 0o700 ], [ kept.path.dirname, kept.path, *kept.path.glob("**/*").select(&:directory?) ].map { it.stat.mode & 0o777 }.uniq
    assert_equal [ 0o600 ], kept.path.glob("**/*").select(&:file?).map { it.stat.mode & 0o777 }.uniq

    Brain2::Import.sweep
    Backup::TickJob.perform_now
    assert_equal [ kept.path ], copies, "no look takes what the report keeps"
    at = report.at
    assert_equal 0, kept.delete
    assert_empty copies
    assert_nil Brain2::Import::Copy.kept
    assert_equal at, report.at, "the import ended when it ended"
  end

  test "runs on the history, the plan and the configuration alone, in the copy, isolated, with nothing of Brain's around it" do
    ENV["CHAVE_DEMO"] = "segredo-demo"
    write_program(@folder, body: LOOK_AROUND, goals: {})
    import

    copy = Brain2::Import::Copy.kept.path
    seen = JSON.parse(copy.join("visto.json").read)
    files = copy.glob("**/*").select(&:file?).map { it.relative_path_from(copy).to_s }.sort
    assert_equal %w[ instance/config/brain.toml instance/vault/PLANNING/goals.md instance/vault/PROCESSED/_ledger/events.jsonl
      program/brainlib/__init__.py program/brainlib/config.py program/brainlib/core.py program/brainlib/model.py visto.json ], files
    real = copy.realpath.to_s
    assert_equal [ real, "#{real}/instance", 1, true ], seen.values_at("cwd", "given", "isolated", "bytecode")
    assert_equal({ "PATH" => "/usr/bin:/bin", "LANG" => "C.UTF-8", "HOME" => copy.to_s, "TMPDIR" => copy.to_s, "BRAIN_NOW" => "#{Current.today}T12:00:00" },
      seen["environment"].except("LC_CTYPE", "__CF_USER_TEXT_ENCODING"))
  ensure
    ENV.delete("CHAVE_DEMO")
  end

  test "keeps the program from changing anything outside its copy, reaching the network or starting another program" do
    server = TCPServer.new("127.0.0.1", 0)
    outside = write_outside(@folders.join("fora"))
    write_program(@folder, goals: {}, body: <<~PYTHON)
      from brainlib import breakouts
      try:
          open(#{outside.join("novo.txt").to_s.to_json}, "w")
      except PermissionError as refusal:
          said = str(refusal)
      with open("feito.json", "w") as out:
          json.dump({"first to refuse": said, "stand-in": breakouts.tried(#{outside.to_s.to_json}, #{server.addr[1]}, past_python=True, replaced=True),
                     "his folder": breakouts.tried(#{@folder.to_s.to_json}, #{server.addr[1]})}, out)
    PYTHON
    FileUtils.cp Rails.root.join("test/support/brain2_breakouts.py"), @folder.join("brainlib/breakouts.py")
    before, his = picture_of(outside), picture_of(@folder)
    import

    assert_equal({ "first to refuse" => "outside the copy", "stand-in" => [], "his folder" => [] }, JSON.parse(Brain2::Import::Copy.kept.path.join("feito.json").read))
    assert_equal [ before, his ], [ picture_of(outside), picture_of(@folder) ]
    assert_equal [ outside, @folder ].sort, @folders.children.sort
    assert_nil server.accept_nonblock(exception: false).then { it unless it == :wait_readable }, "nobody called"
  ensure
    server&.close
  end

  # Every record matches, so with no numbers of Brain 2 there is nothing for him to look at in the copy.
  test "says why there are no numbers, imports all the same, and leaves no copy" do
    { "failed" => "raise RuntimeError('segredo-demo')", "unreadable" => "os._exit(0)" }.each do |why, body|
      write_program(@folder, body:)
      assert_uncompared why
    end
    { "an impossible percentage" => { "GOAL-1" => [ 140, "em-dia" ] }, "half a percentage" => { "GOAL-1" => [ 1.5, "em-dia" ] }, "a health nobody knows" => { "GOAL-1" => [ 0, "segredo-demo" ] },
      "a code that is none" => { "segredo-demo" => [ 0, "em-dia" ] }, "more than Brain reads" => (1..20_000).to_h { [ "GOAL-#{it}", [ 0, "em-dia" ] ] } }.each do |what, goals|
      write_program(@folder, goals:)
      assert_uncompared "unreadable", what
    end
    write_program(@folder, body: "for number in range(3, 40):\n    try:\n        os.write(number, b'lixo')\n    except OSError:\n        pass")
    assert_uncompared "unreadable", "garbage around the answer"
  end

  test "stops a program that never ends, and whatever it is still doing" do
    Brain2::Import::Comparison.timeout = 2
    place = @health_machine.data_dir.join("tmp")
    pid = nil
    write_program(@folder, body: "#{LOOK_AROUND}\ntime.sleep(60)")
    watcher = Thread.new { sleep 0.02 until (pid = place.glob("brain2-copies/*/visto.json").first&.then { JSON.parse(it.read)["pid"] rescue nil }) }

    assert_uncompared "slow"
    watcher.join(1)
    assert_raises(Errno::ESRCH) { Process.kill(0, pid) }
  ensure
    watcher&.kill
  end

  test "says so when there is no Python, no program, a changed folder or no room, and runs nothing" do
    Brain2::Import::Comparison.pythons, here = [ "/nao/ha/python3.14" ], Brain2::Import::Comparison.pythons
    assert_uncompared "no_python"
    Brain2::Import::Comparison.pythons = here

    assert_uncompared("changed") { just_before(Brain2::Import::Copy, :make) { @folder.join("vault/RAW/nova.md").write("nova") } }
    @folder.join("vault/RAW/nova.md").delete
    assert_uncompared("changed", "gone") { just_before(Brain2::Import::Copy, :make) { FileUtils.mv(@folder, "#{@folder}-fora") } }
    FileUtils.mv("#{@folder}-fora", @folder)
    assert_uncompared("disk") { while_it_copies { raise Errno::ENOSPC } }
    place.chmod(0o500)
    assert_uncompared "disk", "not even the copy's own folder"
    place.chmod(0o700)

    @folder.join("brainlib").children.each { it.delete unless it.basename.to_s == "__init__.py" }
    assert_uncompared "no_program"
    @folder.join("brainlib").rmtree
    @folder.join("brainlib").make_symlink(write_program(@folders.join("outra").tap(&:mkpath)).join("brainlib"))
    assert_uncompared "no_program", "a link is never followed"
  end

  test "keeps the copy when the records are what does not match, whatever the program said" do
    @folder.join("vault/PROCESSED/_ledger/events.jsonl").open("a") { it.puts event(10, "action.opened", id: "TASK-0001", data: { "title" => "De novo", "owner" => "voce" }).to_json }
    write_program(@folder, body: "raise RuntimeError")
    import

    assert_equal [ "differs", "failed" ], [ report.verdict, report.uncompared ]
    assert_equal [ Brain2::Import::Copy.kept.path ], copies
  end

  test "keeps no copy that nothing ran on, though the records do not match" do
    @folder.join("vault/PROCESSED/_ledger/events.jsonl").open("a") { it.puts event(10, "action.opened", id: "TASK-0001", data: { "title" => "De novo", "owner" => "voce" }).to_json }
    @folder.join("brainlib/model.py").delete
    import

    assert_equal [ "differs", "no_program", [] ], [ report.verdict, report.uncompared, copies ]
    assert_not_predicate report, :untouched?, "nothing ran, so nothing is said of it"
  end

  # The lock, tried by the script itself: with nothing holding it, none of Brain 2 is loaded.
  test "runs nothing of Brain 2 where the system cannot hold it, and says why" do
    ran = @folders.join("rodou.txt")
    @folder.join("brainlib/__init__.py").write("open(#{ran.to_s.to_json}, 'w').close()\n")
    was = Brain2::Import::Cage.method(:around)
    { "none of the kind" => nil, "one that does not hold" => [], "one that does not start" => [ "/usr/bin/env", "-S", "sh -c 'exit 71'" ] }.each do |what, cage|
      next if cage == [] && was.call(Brain2::Import::Comparison.pythons.first, @folders) == []

      Brain2::Import::Cage.define_singleton_method(:around) { |*| cage }
      assert_uncompared "no_lock", what
      assert_not_predicate ran, :exist?, what
    end
  ensure
    Brain2::Import::Cage.define_singleton_method(:around, was)
  end

  test "says that his folder changed while the program ran, before anything else, and keeps the copy" do
    { "a document" => -> { @folder.join("vault/RAW").glob("**/*.*").first.write("outro") }, "a document that is gone" => -> { @folder.join("vault/RAW").rmtree },
      "the file of his keys" => -> { @folder.join("config/.env").write("DEMO=1") }, "the program" => -> { @folder.join("brainlib/config.py").open("a") { it.puts } },
      "a mode" => -> { @folder.join("config/brain.toml").chmod(0o604) }, "the folder itself" => -> { FileUtils.mv(@folder, "#{@folder}-fora") } }.each do |what, change|
      FileUtils.rm_rf([ @folder, "#{@folder}-fora" ])
      write_program(write_bakery(@folder))
      in_a_brain_of_its_own do
        import { just_after(Brain2::Import::Comparison.machine, :run) { change.call } }
        assert_equal [ "altered", true, false, "left" ], [ report.verdict, report.altered?, report.untouched?, report.outcome ], what
        assert_equal [ Brain2::Import::Copy.kept.path ], copies, what
      end
    end
  end

  test "takes what Brain 2 writes for itself, and what the system does, for no change of his folder" do
    logs = @folder.join("vault/logs").tap(&:mkpath)
    just_after(Brain2::Import::Comparison.machine, :run) do
      logs.join("serve.log").write("linha")
      @folder.join("vault/.DS_Store").write("x")
      @folder.join("brainlib/__pycache__").mkpath
    end
    import

    assert_equal [ false, true, "left" ], [ report.altered?, report.untouched?, report.verdict ]
    assert_empty copies
  end

  test "a cut while it compares leaves what came, a copy the next look takes, and a job that only compares again" do
    run = start
    just_before(Brain2::Import::Comparison.machine, :run) { raise RunKinds::Crash }
    assert_raises(RunKinds::Crash) { perform run }
    assert_equal [ 1, true, 2 ], [ copies.size, report.comparing?, Task.count ]

    Backup::TickJob.perform_now
    assert_empty copies
    acting_as(:owner) { assert run.reload.resume }
    perform run
    assert_equal [ "concluido", false, 0, 2 ], [ run.reload.status, report.comparing?, report.goals_that_differ, Task.count ]
    assert_empty copies
  end

  test "no look takes a copy in use, nor anything while a restore is under way, nor what is not a copy" do
    stranger = place.join("do-dono").tap(&:mkpath)
    link = place.join("#{database}-#{"a" * 12}").tap { it.make_symlink(@folder) }
    copy = Brain2::Import::Copy.make
    copy.hold do
      Brain2::Import.sweep
      assert_predicate copy, :there?
    end
    of_a_restore(:under_way?) do
      Brain2::Import.sweep
      assert_predicate copy, :there?
    end
    of_a_restore(:unsettled?) do
      Brain2::Import.sweep
      assert_predicate copy, :there?, "a restore nobody was told of"
    end

    Brain2::Import.sweep
    assert_not_predicate copy, :there?
    assert_equal [ link, stranger ].map(&:to_s).sort, place.children.map(&:to_s).sort
    assert_predicate @folder.join("vault"), :directory?
  end

  test "the look of a Brain that is being made beside takes none of this one's" do
    copy = Brain2::Import::Copy.make.tap { it.path.mkpath }
    @health_machine.data_dir.join("restore/staging-#{"a" * 12}").mkpath
    machine, inside = Health::Checks.machine, @health_machine.data_dir.join("restore/staging-#{"a" * 12}")
    machine.define_singleton_method(:data_dir) { inside }
    Brain2::Import.sweep

    assert_predicate copy, :there?
  end

  test "keeps nothing for a name in the report that is no copy's" do
    write_program(@folder, goals: {})
    run = import
    [ "../../da-pessoa", "da-pessoa", "..", "", nil ].each do |name|
      theirs = place.join(name.to_s).tap(&:mkpath)
      run.reload.record_import(run.arguments["report"].merge("copy" => name))

      assert_nil Brain2::Import::Copy.kept, name.inspect
      assert_equal 0, Brain2::Import.delete_copy
      assert_predicate theirs, :directory?
    end
  end

  test "never works through a link in place of the folder of the copies, or of the one it is in" do
    write_program(@folder, goals: {})
    import
    kept = Brain2::Import::Copy.kept
    theirs = @folders.join("da-pessoa")

    [ place, place.dirname ].each do |linked|
      FileUtils.mv(linked, theirs)
      linked.make_symlink(theirs)
      assert_nil Brain2::Import::Copy.kept
      theirs.join(*(linked == place ? [] : [ place.basename ]), "#{database}-#{"b" * 12}").mkpath
      before = theirs.glob("**/*").sort
      Brain2::Import.sweep
      assert_raises(SystemCallError) { Brain2::Import::Copy.make.hold { flunk } }
      assert_equal before, theirs.glob("**/*").sort
      linked.delete
      FileUtils.mv(theirs, linked)
    end
    assert_predicate kept, :there?
  end

  test "keeps the lock of a program that outlived its time, and takes the copy and the lock once it ended" do
    copy, pid = Brain2::Import::Copy.make, nil
    copy.hold { |lock| pid = Process.spawn("/bin/sleep", "60", 3 => lock, close_others: true) }
    lock = Pathname("#{copy.path}.lock")
    Brain2::Import.sweep
    assert_equal [ true, true ], [ copy.there?, lock.exist? ]

    Process.kill("KILL", pid)
    Process.wait(pid)
    Brain2::Import.sweep
    assert_equal [ false, false ], [ copy.there?, lock.exist? ]
  ensure
    Process.kill("KILL", pid) rescue nil
  end

  test "takes a lock with no folder that a crash left, and never one that may be being taken" do
    old, fresh, held = %w[ a b c ].map { place.join("#{database}-#{it * 12}.lock") }
    place.mkpath
    [ old, fresh, held ].each { it.write("") }
    other = place.join("de-outra-pessoa.lock").tap { it.write("") }
    [ old, held, other ].each { File.utime(2.hours.ago.to_time, 2.hours.ago.to_time, it) }
    held.open do |file|
      file.flock(File::LOCK_EX)
      Brain2::Import.sweep
    end

    assert_equal [ fresh, held, other ].sort, place.children.sort
  end

  test "lets the kept copy go once no importer is on, since no page offers it any more" do
    write_program(@folder, goals: {})
    import
    acting_as(:owner) { Extension.find_by!(name: "brain2_import").turn_off }
    Brain2::Import.sweep

    assert_empty copies
  end

  test "records that he deleted the copy, once, as an act of his with no way back, and names no folder" do
    write_program(@folder, goals: {})
    run = import
    2.times { acting_as(:owner) { assert_equal 0, Brain2::Import.delete_copy } }

    event = run.events.where(action: "run_import_copy_deleted").sole
    assert_equal [ "owner", {} ], [ event.presence, event.particulars ]
    assert_raises(Brain::Error) { acting_as(:owner) { event.undo } }
    assert_empty copies
  end

  test "deletes nothing for anyone but him" do
    write_program(@folder, goals: {})
    import

    %i[ agent unattended ].each { |who| assert_raises(Brain::Error) { acting_as(who) { Brain2::Import.delete_copy } } }
    assert_predicate Brain2::Import::Copy.kept, :present?
  end

  test "says how many files of the copy the disk did not let go, and still shows it" do
    write_program(@folder, goals: {})
    import
    held = Brain2::Import::Copy.kept.path.join("instance/config").tap { it.chmod(0o500) }

    assert_equal 1, Brain2::Import::Copy.kept.delete
    assert_predicate Brain2::Import::Copy.kept, :present?
  ensure
    held&.chmod(0o700)
  end

  test "writes no address, title or word of the program in the log, the events or the job" do
    write_program(@folder, body: "raise RuntimeError('segredo-demo')")
    log = StringIO.new
    Rails.logger.broadcast_to(logger = ActiveSupport::Logger.new(log).tap { it.level = :info })
    assert_uncompared("failed", "in Brain's own hands") { while_it_copies { raise "segredo-demo #{@folder}" } }
    assert_match(/import comparison: RuntimeError/, log.string)
    run = import

    told = [ log.string, run.steps.map(&:message).join, Event.where("created_at >= ?", run.created_at).map { it.attributes.to_json }.grep(/brain2-copies/).join ].join
    [ "segredo-demo", @folders.basename.to_s, "brain2-copies", "Título de" ].each { assert_not_includes told, it }
  ensure
    Rails.logger.stop_broadcasting_to(logger)
  end

  private
    # While the block runs, a restore answers yes to that question. What goes back is the method of its own: `method` alone may hand over the
    # hook another test put over it (DiskFixtures::Seam), which then calls a `super` that is not there, in every test after this one.
    def of_a_restore(question)
      own = Backup::Restore.method(question)
      own = own.super_method until own.owner == Backup::Restore.singleton_class
      Backup::Restore.define_singleton_method(question) { true }
      yield
    ensure
      Backup::Restore.define_singleton_method(question, own)
    end

    def start
      looked = acting_as(:owner) { Brain2::Import.look(@folder.to_s).symbolize_keys }
      acting_as(:owner) { Brain2::Import.start(**looked) }
    end

    def perform(run) = Run.find(run.id).execute_now
    def import = start.tap { yield if block_given?; perform it }.reload
    def report = Brain2::Import.report
    def database = File.basename(ActiveRecord::Base.connection_db_config.database.to_s)
    def place = @health_machine.data_dir.join(Brain2::Import::Copy::PLACE)
    def copies = place.exist? ? place.children : []

    # The import copies his documents before: this is the copy the program runs on.
    def while_it_copies(&trouble) = just_before(Brain2::Import::Copy, :make) { just_before(IO, :copy_stream, &trouble) }

    # An import of its own, undone at the end: events are never deleted, and one enters only an empty Brain.
    def assert_uncompared(why, what = why, &)
      in_a_brain_of_its_own do
        run = import(&)
        assert_equal [ "concluido", why, "left", 0, 2 ], [ run.status, report.uncompared, report.verdict, copies.size, Task.count ], what
      end
    end

    def in_a_brain_of_its_own
      ApplicationRecord.transaction(requires_new: true) do
        yield
        raise ActiveRecord::Rollback
      end
    end
end
