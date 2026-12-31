require "test_helper"

# The switch of an update (spec/08 §5, B-08), with fake releases on a fake installation: the good one lands, and the
# broken ones are switched back with the live data as they were. Live data are never migrated (a copy is), the way live is
# reached is renames flushed in order, and a failure puts things back by renames. Everything runs under a scratch folder.
class Brain::Updater::ApplierTest < ActiveSupport::TestCase
  setup do
    @installation = FakeInstallation.new
    @job = Brain::Updater::Job.new(@installation.data_dir.join("update"))
    @logged = []
    @clock = Time.utc(2026, 12, 16, 9, 30)
  end

  teardown { @installation.remove }

  test "migrates a copy and goes live by renames: the old storage stays beside, the backup is whole" do
    release = unpack(FakeRelease.new("3.0.1"))
    original = @installation.live_bytes

    apply(release)

    state = @job.read
    assert_equal [ "succeeded", "done" ], state.values_at("status", "journal")
    assert_equal "brain-3.0.1-#{platform}", @installation.current_name
    assert_equal %w[ done ] * 6, state["steps"].values_at(*%w[ stop backup migrate switch start health ]).map { it["state"] }
    assert_equal "primary rows|migrated-by-3.0.1", @installation.database
    update = @installation.data_dir.join("update")
    assert_equal "primary rows", @installation.database(dir: update.join("previous-#{state["id"]}/storage"))
    assert_equal original, update.join("previous-#{state["id"]}/storage").children.sort.to_h { [ it.basename.to_s, it.binread ] }, "the old files moved, byte for byte"
    assert_equal "primary rows", @installation.database(dir: update.join("backup-#{state["id"]}"))
    assert_equal "backup-#{state["id"]}", state["backup"]
    assert_equal [ [ :stop, "brain-3.0.0-#{platform}" ], [ :start, "brain-3.0.1-#{platform}" ] ], @installation.log
    assert @installation.app_dir.join("versions/brain-3.0.0-#{platform}").directory?, "the version it replaced stays"
    assert_empty @installation.data_dir.join("storage").children.select { it.basename.to_s.match?(/-wal\z|-shm\z/) }, "no -wal is left behind"
  end

  test "the migration never reaches the live files: it is given the staging folder, and live bytes stay what they were" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :migration))
    original = @installation.live_bytes
    calls = []
    live = @installation.data_dir.join("storage")
    # Any write to the live files or their folder would raise.
    live.children.each { it.chmod(0o444) }
    live.chmod(0o555)

    apply(release, rails: spy_rails(calls))

    db_prepare = calls.find { |args, _| args.first == "db:prepare" }
    staging = @installation.data_dir.join("update/staging-#{@job.read["id"]}")
    assert_equal staging.to_s, db_prepare.last["BRAIN_DATA_DIR"]
    assert_no_match(/#{Regexp.escape(@installation.data_dir.join("storage").to_s)}/, db_prepare.last.values.join(" "))
    live.chmod(0o755)
    live.children.each { it.chmod(0o644) }
    assert_equal original, @installation.live_bytes
    assert_equal "primary rows", @installation.database
  end

  test "the real database config puts every production database under the data folder it is given" do
    config = ERB.new(Rails.root.join("config/database.yml").read).result
    paths = nil
    ENV["BRAIN_DATA_DIR"], previous = "/staging/root", ENV["BRAIN_DATA_DIR"]
    paths = YAML.safe_load(ERB.new(Rails.root.join("config/database.yml").read).result, aliases: true).fetch("production").values.pluck("database")
    assert_equal 4, paths.size
    assert paths.all? { it.start_with?("/staging/root/storage/") }, paths.inspect
    assert config
  ensure
    previous ? ENV["BRAIN_DATA_DIR"] = previous : ENV.delete("BRAIN_DATA_DIR")
  end

  test "a failed migration removes only the staging copy and starts the old Brain: nothing live was touched, nothing to recover" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :migration))
    original = @installation.live_bytes

    apply(release)

    state = @job.read
    assert_equal [ "failed", "migration", "none" ], state.values_at("status", "reason", "rollback")
    assert_nil state["journal"]
    assert_equal original, @installation.live_bytes
    assert_equal "brain-3.0.0-#{platform}", @installation.current_name
    assert_equal %w[ done failed pending pending pending ], state["steps"].values_at(*%w[ backup migrate switch start health ]).map { it["state"] }
    assert_not @installation.data_dir.join("update/staging-#{state["id"]}").exist?
    assert @installation.data_dir.join("update/backup-#{state["id"]}").directory?, "the extra copy stays"
    assert_equal [ [ :stop, "brain-3.0.0-#{platform}" ], [ :start, "brain-3.0.0-#{platform}" ] ], @installation.log
    assert @installation.service.running
  end

  test "switches back by renames when the new version never answers /up, and when its Core is not sound: what it wrote is kept" do
    { "boot" => "service", "health" => "health" }.each do |mark, reason|
      installation = FakeInstallation.new
      job = Brain::Updater::Job.new(installation.data_dir.join("update"))
      release = unpack(FakeRelease.new("3.0.1", breaks: mark), installation:, job:)

      apply(release, installation:, job:, up_timeout: 2, tick: true)

      state = job.read
      id = state["id"]
      assert_equal [ "rolled_back", reason, "done", "rolled_back" ], state.values_at("status", "reason", "rollback", "journal"), mark
      assert_equal "brain-3.0.0-#{platform}", installation.current_name, mark
      assert_equal "primary rows", installation.database, mark
      update = installation.data_dir.join("update")
      assert_equal "primary rows|migrated-by-3.0.1", installation.database(dir: update.join("failed-#{id}/storage")), mark
      assert_not update.join("previous-#{id}").join("storage").exist?, mark
      assert_equal "failed", state.dig("steps", "health", "state"), mark
      assert installation.up?, mark
    ensure
      installation&.remove
    end
  end

  test "keeps what the new version wrote in the seconds it ran: it is in failed-<id>, not deleted" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    installation = @installation
    # The new version takes a write on the live (migrated) storage before the health check fails.
    wrote = false
    installation.service.define_singleton_method(:restart) do
      self.running = false
      start
      unless wrote
        wrote = true
        SQLite3::Database.new(installation.data_dir.join("storage/primary.sqlite3").to_s) { it.execute("INSERT INTO rows (v) VALUES ('written-on-3.0.1')") }
      end
      true
    end

    apply(release)

    id = @job.read["id"]
    assert_equal "primary rows|migrated-by-3.0.1|written-on-3.0.1", installation.database(dir: installation.data_dir.join("update/failed-#{id}/storage"))
    assert_equal "primary rows", installation.database
  end

  test "switches back when the service does not start with the new version" do
    release = unpack(FakeRelease.new("3.0.1"))
    installation, starts = @installation, 0
    @installation.service.define_singleton_method(:start) do
      starts += 1
      installation.log << [ :start, installation.current_name ]
      self.running = starts > 1
      starts > 1
    end

    apply(release)

    assert_equal [ "rolled_back", "service" ], @job.read.values_at("status", "reason")
    assert_equal "brain-3.0.0-#{platform}", @installation.current_name
    assert_equal "primary rows", @installation.database
  end

  test "switches back when an old Brain that stayed up answers /up over the new schema, instead of calling it a success" do
    release = unpack(FakeRelease.new("3.0.1"))
    installation = @installation
    @installation.service.define_singleton_method(:restart) do
      installation.log << [ :restart, installation.current_name ]
      self.running = true
    end

    apply(release)

    assert_equal [ "rolled_back", "health" ], @job.read.values_at("status", "reason")
    assert_equal "brain-3.0.0-#{platform}", @installation.current_name
    assert_equal "primary rows", @installation.database
    assert_match "answered by version", @logged.join("\n")
  end

  test "judges the Core with the version it installed, so a stale answer cannot pass" do
    release = unpack(FakeRelease.new("3.0.1"))
    calls = []

    apply(release, rails: spy_rails(calls))

    health = calls.find { |args, _| args.first == "brain:update:health" }
    assert_equal({ "BRAIN_UPDATE_EXPECT_VERSION" => "3.0.1" }, health.last)
  end

  test "journals the previous link and each state, in order, flushed" do
    release = unpack(FakeRelease.new("3.0.1"))
    states = []
    job = @job
    job.define_singleton_method(:journal!) { |state| states << state; super(state) }

    apply(release)

    assert_equal %w[ staged storage_swapped current_swapped started ], states
    assert_equal "versions/brain-3.0.0-#{platform}", @job.read["previous_target"]
  end

  test "flushes every staged file and the staging folders before the first rename that goes live" do
    release = unpack(FakeRelease.new("3.0.1"))
    durable = Class.new(Brain::Updater::Durable) do
      attr_reader :events

      def initialize = (@events = [])
      def file(path) = (@events << [ :file, path.to_s ]; super)
      def dir(path) = (@events << [ :dir, path.to_s ]; super)
      def rename(from, to) = (@events << [ :rename, from.to_s, to.to_s ]; super)
    end.new

    apply(release, durable:)

    id = @job.read["id"]
    staging = @installation.data_dir.join("update/staging-#{id}")
    first_live = durable.events.index { |kind, from| kind == :rename && from == @installation.data_dir.join("storage").to_s }
    before = durable.events.first(first_live)
    %w[ primary.sqlite3 queue.sqlite3 ].each { assert_includes before, [ :file, staging.join("storage", it).to_s ] }
    assert_includes before, [ :dir, staging.join("storage").to_s ]
    assert_includes before, [ :dir, staging.to_s ]
    assert_includes before, [ :dir, @installation.data_dir.join("update").to_s ]
    live = durable.events.select { |kind, _| kind == :rename }.map { it.last }
    assert_equal [ staging.join("storage").to_s.then { @installation.data_dir.join("update/previous-#{id}/storage").to_s }, @installation.data_dir.join("storage").to_s ], live.first(2)
    assert_includes durable.events, [ :dir, @installation.app_dir.to_s ], "the link's folder is flushed after the swap"
  end

  test "changes nothing when the service will not stop" do
    release = unpack(FakeRelease.new("3.0.1"))
    @installation.service.stops = false

    apply(release)

    assert_equal [ "failed", "stop" ], @job.read.values_at("status", "reason")
    assert_equal "brain-3.0.0-#{platform}", @installation.current_name
    assert_equal "primary rows", @installation.database
    assert_empty @installation.data_dir.join("update").children.select { it.basename.to_s.match?(/\A(staging|backup|previous)-/) }
    assert_equal [ [ :stop, "brain-3.0.0-#{platform}" ] ], @installation.log
  end

  test "refuses before stopping anything when the login service's file cannot be read, and says that" do
    release = unpack(FakeRelease.new("3.0.1"))
    @installation.service.unreadable = true

    apply(release)

    assert_equal [ "failed", "service_unreadable", nil ], @job.read.values_at("status", "reason", "start_failed")
    assert_empty @installation.log
    %w[ update restores ].each { assert_match(/não conseguiu ler o arquivo do serviço de login/, I18n.t("#{it}.reasons.service_unreadable")) }
  end

  test "changes nothing when the release folder is not there, and does not stop Brain" do
    release = unpack(FakeRelease.new("3.0.1"))
    FileUtils.rm_rf(release)

    apply(release)

    assert_equal [ "failed", "package" ], @job.read.values_at("status", "reason")
    assert_empty @installation.log
  end

  test "refuses a release that says another version than the plan, before stopping anything" do
    release = unpack(FakeRelease.new("3.0.1"))
    release.join("lib/brain/constants.rb").write("module Brain\n  module Constants\n    VERSION = \"3.0.9\"\n  end\nend\n")

    apply(release)

    assert_equal [ "failed", "package" ], @job.read.values_at("status", "reason")
    assert_empty @installation.log
    assert_match "3.0.9", @logged.join("\n")
  end

  test "holds the updater's lock while it runs and lets it go after, even when killed" do
    release = unpack(FakeRelease.new("3.0.1"))
    seen = nil
    job = @job
    job.define_singleton_method(:journal!) { |state| seen = alive?(read) if state == "staged"; super(state) }

    apply(release)

    assert seen, "alive while it runs"
    assert_not @job.alive?(@job.read.merge("status" => "running", "updater" => true)), "the lock is gone with the program"
  end

  test "keeps the newest two copies and kept storages of earlier updates, and never a failed one" do
    update = @installation.data_dir.join("update")
    %w[ backup previous service ].each do |kind|
      3.times { |index| update.join("#{kind}-old#{index}").tap(&:mkpath).utime(Time.utc(2026, 1, 1 + index), Time.utc(2026, 1, 1 + index)) }
    end
    update.join("failed-oldx/storage").mkpath
    release = unpack(FakeRelease.new("3.0.1"))

    apply(release)

    id = @job.read["id"]
    assert_equal %W[ backup-#{id} backup-old2 ], update.glob("backup-*").map { it.basename.to_s }.sort.sort_by { it == "backup-#{id}" ? 0 : 1 }
    assert_equal %W[ previous-#{id} previous-old2 ].sort, update.glob("previous-*").map { it.basename.to_s }.sort
    assert_equal %w[ service-old1 service-old2 ], update.glob("service-*").map { it.basename.to_s }.sort
    assert update.join("failed-oldx").directory?
  end

  test "never prunes a folder of an update that ended refused, even once its job's file is set aside" do
    update = @installation.data_dir.join("update")
    refused = Brain::Updater::Job.new(update)
    refused.start({ "version" => "3.0.1", "name" => "x", "from" => "3.0.0" })
    refused.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused")
    refused_id = refused.read["id"]
    assert update.join("refused-#{refused_id}").file?, "the mark outlives the job's file"
    # The owner looked, and set the job's file aside; the refused update's folders are the oldest there.
    File.rename(refused.path, update.join("job.refused.json"))
    %W[ #{refused_id} old0 old1 old2 ].each_with_index do |id, index|
      %w[ backup previous staging ].each do |kind|
        update.join("#{kind}-#{id}/storage").tap(&:mkpath)
        update.join("#{kind}-#{id}").utime(Time.utc(2026, 1, 1 + index), Time.utc(2026, 1, 1 + index))
      end
    end
    release = unpack(FakeRelease.new("3.0.1"))

    apply(release)

    assert_equal "succeeded", @job.read["status"]
    %w[ backup previous staging ].each do |kind|
      assert update.join("#{kind}-#{refused_id}/storage").directory?, "#{kind}-<refused> stays"
      assert_not update.join("#{kind}-old0").exist?, "an older #{kind} of an update that did not refuse goes"
    end
  end

  test "prunes only older releases of its own making, and leaves the previous one" do
    @installation.remove
    @installation = FakeInstallation.new(current: FakeRelease.new("3.0.1"))
    @job = Brain::Updater::Job.new(@installation.data_dir.join("update"))
    versions = @installation.app_dir.join("versions")
    @installation.install(FakeRelease.new("3.0.0"))
    release = unpack(FakeRelease.new("3.0.2"), job: @job)
    versions.join("brain-notes").mkpath
    versions.join(".unpack.abc").mkpath

    apply(release)

    assert_equal "succeeded", @job.read["status"]
    assert_equal [ "brain-3.0.1-#{platform}", "brain-3.0.2-#{platform}", "brain-notes" ], versions.children.map { it.basename.to_s }.sort
  end

  test "an updater that is not the job's own writes nothing: another holds the lock, or the job is not waiting for one" do
    release = unpack(FakeRelease.new("3.0.1"))
    holder = Brain::Updater::Job.new(@job.path.dirname)
    holder.hold!
    before = @job.path.binread

    apply(release)

    assert_equal before, @job.path.binread, "another updater's live job is left as it is"
    assert_empty @installation.log
    assert_match "not applying", @logged.join
    holder.release

    [ { "status" => "succeeded" }, { "updater" => true }, { "journal" => "staged" } ].each do |shape|
      @job.update { it.merge!("status" => "running", "updater" => nil, "journal" => nil).merge!(shape) }
      before = @job.path.binread

      apply(release)

      assert_equal before, @job.path.binread, shape.inspect
      assert_empty @installation.log, shape.inspect
      assert_not @job.alive?(@job.read.merge("status" => "running", "updater" => true)), "the lock is let go"
    end
  end

  test "says it is still heard from between the migration and its settle, which may each take long" do
    release = unpack(FakeRelease.new("3.0.1"))
    events = []
    job = @job
    job.define_singleton_method(:touch) { events << :touch; super() }
    rails = lambda do |folder, *args, **options|
      events << args.first.to_sym
      @installation.rails.call(folder, *args, **options)
    end

    Brain::Updater::Applier.new(instance: @installation.launcher, job:, service: @installation.service, rails:, up: -> { @installation.up? },
      served_version: -> { @installation.served_version }, sleeper: ->(_) { }, up_timeout: 1,
      settle: ->(folder) { events << :settle; Brain::Updater::Snapshot.settle(folder) }).call

    assert_equal [ :"db:prepare", :touch, :settle ], events.first(3)
    assert_equal "succeeded", @job.read["status"]
  end

  test "journals rolling_back once the new version is stopped and before the first rename, and ends the job before the old version starts" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    events = []
    job = @job
    installation = @installation
    job.define_singleton_method(:journal!) do |state|
      events << [ :journal, state ]
      raise "rolling_back while the new version still runs" if state == "rolling_back" && installation.service.running

      super(state)
    end
    job.define_singleton_method(:finish) { |status, **options| events << [ :finish, status.to_s ]; super(status, **options) }
    durable = Brain::Updater::Durable.new
    durable.define_singleton_method(:rename) { |from, to| events << [ :rename, File.basename(to.to_s) ]; super(from, to) }
    installation.service.define_singleton_method(:stop) { |**| events << [ :stop ]; super() }
    installation.service.define_singleton_method(:restart) { events << [ :restart, installation.current_name ]; super() }

    apply(release, durable:)

    way_back = events.drop_while { it != [ :journal, "rolling_back" ] }
    assert_equal [ :journal, "rolling_back" ], way_back.first
    assert_equal [ :stop ], events[events.index(way_back.first) - 1], "written once the new version is stopped"
    assert_equal :rename, way_back[1].first, "and before the first rename"
    restart = way_back.index([ :restart, "brain-3.0.0-#{platform}" ])
    assert_equal [ :finish, "rolled_back" ], way_back[restart - 1], "ended before the old version starts"
    assert way_back.first(restart).count { it.first == :rename } >= 3
    assert_equal [ "rolled_back", "done", "rolled_back" ], @job.read.values_at("status", "rollback", "journal")
  end

  test "an old version that never answers after the way back keeps the outcome and records the failed start in a key of its own" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    installation = @installation
    restarts = 0
    installation.service.define_singleton_method(:restart) { (restarts += 1) == 1 ? super() : false }

    apply(release)

    state = @job.read
    assert_equal [ "rolled_back", "health", "done", "rolled_back", true ], state.values_at("status", "reason", "rollback", "journal", "start_failed")
    assert_equal "brain-3.0.0-#{platform}", @installation.current_name
    assert_equal "primary rows", @installation.database
  end

  test "a failed migration whose old Brain will not start again says so in the same key, the outcome unchanged" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :migration))
    @installation.service.define_singleton_method(:restart) { false }

    apply(release)

    assert_equal [ "failed", "migration", "none", true ], @job.read.values_at("status", "reason", "rollback", "start_failed")
  end

  # Kill-point row (#270): a stop that times out during the way back is not a shape renames cannot settle.
  test "a new version that will not stop leaves the journal at started, with the updater's judgement, for Reconciliation" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    installation = @installation
    stops = 0
    installation.service.define_singleton_method(:stop) { |**| installation.log << [ :stop, installation.current_name ]; (stops += 1) == 1 ? (self.running = false; true) : false }

    apply(release)

    state = @job.read
    assert_equal [ "running", "started", "health", nil ], state.values_at("status", "journal", "failure", "refused")
    assert_empty @job.path.dirname.glob("refused-*"), "nothing is marked refused"
    assert_not @job.alive?(state), "the lock is let go, so the next start settles it"

    result = Brain::Updater::Reconciliation.new(data_dir: installation.data_dir, app_dir: installation.app_dir).call
    assert_equal :forward, result.action, "the new version still serves: it goes forward, nothing is renamed"
    reconciliation = Brain::Updater::Reconciliation.new(data_dir: installation.data_dir, app_dir: installation.app_dir)
    assert_not reconciliation.complete_forward(version: "3.0.1", healthy: -> { false }), "not while it is not sound"
    assert @job.unsettled?

    assert reconciliation.complete_forward(version: "3.0.1", healthy: -> { true }), "sound now: closed, waiting for no one"
    assert_equal [ "succeeded", "done", "health" ], @job.read.values_at("status", "journal", "failure"), "the updater's judgement is kept"
    assert @job.start({ "version" => "3.0.2", "name" => "x", "from" => "3.0.1" }), "a later update may start"
  end

  # Kill-point row (#270): the new version stopped, and the way back could not be journaled.
  test "a journal that cannot be written after the stop lets the lock go and starts Brain, whose Reconciliation goes forward" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    installation, job = @installation, @job
    job.define_singleton_method(:journal!) { |state| state == "rolling_back" ? raise(Errno::ENOSPC, "job.json") : super(state) }
    lock_free_at_restart = nil
    restarts = 0
    installation.service.define_singleton_method(:restart) do
      restarts += 1
      lock_free_at_restart = !job.alive?(job.read)
      self.running = false
      start
    end

    apply(release)

    assert_equal [ "running", "started", "health" ], @job.read.values_at("status", "journal", "failure")
    assert_equal 2, restarts, "the new version's start, then the one after the failed journal"
    assert lock_free_at_restart
    assert installation.service.running, "Brain is not left down"
    assert_equal :forward, Brain::Updater::Reconciliation.new(data_dir: installation.data_dir, app_dir: installation.app_dir).call.action
  end

  # Kill-point row (#270): a disk that refuses a rename in the middle of the way back.
  test "a rename the disk refuses on the way back leaves rolling_back, lets the lock go and starts Brain, whose Reconciliation finishes it" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    installation, job = @installation, @job
    durable = Brain::Updater::Durable.new
    refused = false
    durable.define_singleton_method(:rename) do |from, to|
      if !refused && to.to_s.include?("failed-")
        refused = true
        raise Errno::EIO, to.to_s
      end
      super(from, to)
    end
    lock_free_at_restart = nil
    installation.service.define_singleton_method(:restart) { lock_free_at_restart = !job.alive?(job.read); self.running = false; start }

    apply(release, durable:)

    state = @job.read
    assert_equal [ "running", "rolling_back", "health" ], state.values_at("status", "journal", "failure")
    assert lock_free_at_restart, "the lock is let go before Brain starts, or that Brain would wait for it"
    assert_empty @job.path.dirname.glob("refused-*")

    result = Brain::Updater::Reconciliation.new(data_dir: installation.data_dir, app_dir: installation.app_dir).call
    assert_equal :rolled_back, result.action
    assert_equal [ "rolled_back", "health", "done" ], @job.read.values_at("status", "reason", "rollback"), "the updater's reason is kept"
    assert_equal "brain-3.0.0-#{platform}", installation.current_name
    assert_equal "primary rows", installation.database
  end

  test "refuses only a shape renames cannot settle, and names it" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    id = @job.read["id"]
    # A folder already where the way back would set the failed storage aside.
    @installation.data_dir.join("update/failed-#{id}/storage").mkpath

    apply(release)

    assert_equal [ "failed", "incomplete", "refused", "occupied" ], @job.read.values_at("status", "rollback", "journal", "refused")
    assert @job.path.dirname.join("refused-#{id}").file?
  end

  private
    def platform = Update.platform

    def unpack(release, installation: @installation, job: @job)
      job.start({ "version" => release.version, "name" => release.name, "from" => "3.0.0" })
      installation.install(release)
      installation.app_dir.join("versions", release.name)
    end

    # The real rails stand-in, every call written down with the environment it was given.
    def spy_rails(calls)
      real = @installation.rails
      lambda do |release, *args, **options|
        calls << [ args, options.fetch(:env, {}) ]
        real.call(release, *args, **options)
      end
    end

    # The clock stands still, so names a test can name; `tick` moves it a second a look.
    def apply(release, installation: @installation, job: @job, up_timeout: 5, tick: false, durable: Brain::Updater::Durable.new, rails: installation.rails)
      now = @clock
      Brain::Updater::Applier.new(instance: installation.launcher, job:, service: installation.service, rails:,
        up: -> { installation.up? }, served_version: -> { installation.served_version }, log: ->(line) { @logged << line }, clock: -> { tick ? now += 1 : now },
        sleeper: ->(_) { }, up_timeout:, durable:).call
    end
end
