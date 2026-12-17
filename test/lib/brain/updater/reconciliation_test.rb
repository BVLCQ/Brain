require "test_helper"

# What an update that was killed leaves, settled at Brain's next start by renames alone (spec/08 §5, rules 3 to 6). Each
# test kills the updater at one point of the journal (or between two renames inside a state), then starts Brain on the same
# boot and on another one. The end state is always either the old live files untouched or the migrated set, with `current`
# agreeing with it: never a mix, nothing copied, nothing deleted.
class Brain::Updater::ReconciliationTest < ActiveSupport::TestCase
  Killed = Class.new(Exception) # rubocop:disable Lint/InheritException

  setup do
    @installation = FakeInstallation.new
    @job = Brain::Updater::Job.new(@installation.data_dir.join("update"))
    @logged = []
  end

  teardown { @installation.remove }

  # The points the updater can be killed at, in the order they happen: [name, where, what the next start must end in,
  # how the release breaks]. `before` raises as the journal is about to be written (the renames it names are done),
  # `after` once it is written; `rename` raises before the nth rename of Durable (1 and 2 move storage/, 3 is the link;
  # on the way back 4 sets storage/ aside in failed-<id>/, 5 returns the kept storage, 6 the link, 7 sets the staging
  # folder aside), `renamed` once it is done; `finish` as the job is about to end; `stop` and `restart` in the nth stop or
  # restart of the service; `up_old` while it waits for the old version to answer.
  #
  # What it must end in: `discarded` (old pair, nothing moved, failed/none), `rolled_back` (old pair, settled back by
  # renames at this start: rolled_back/done), `ended` (old pair, the updater had already ended the job rolled_back/done
  # before it died, and this start leaves it alone) or `forward` (the new pair, closed by the app later).
  KILLS = [
    [ "stopped, copying", [ :rails, "db:prepare" ], :discarded ],
    [ "staged", [ :after, "staged" ], :discarded ],
    [ "between the two storage renames", [ :rename, 2 ], :rolled_back ],
    [ "after both renames, before storage_swapped is written", [ :before, "storage_swapped" ], :rolled_back ],
    [ "storage_swapped", [ :after, "storage_swapped" ], :rolled_back ],
    [ "after the link swap, before current_swapped is written", [ :before, "current_swapped" ], :rolled_back ],
    [ "current_swapped", [ :after, "current_swapped" ], :forward ],
    [ "started", [ :after, "started" ], :forward ],
    # The new version fails its health check, and the updater goes back.
    [ "health failed, in the stop of the new version", [ :stop, 2 ], :forward, :health ],
    [ "the new version stopped, before rolling_back is written", [ :before, "rolling_back" ], :forward, :health ],
    [ "rolling_back written, the new version stopped", [ :after, "rolling_back" ], :rolled_back, :health ],
    [ "going back, before storage/ is set aside in failed-<id>/", [ :rename, 4 ], :rolled_back, :health ],
    [ "going back, storage/ set aside, before the kept storage returns", [ :rename, 5 ], :rolled_back, :health ],
    [ "going back, the kept storage returned, before the link returns", [ :rename, 6 ], :rolled_back, :health ],
    [ "going back, the link returned, before the staging folder is set aside", [ :rename, 7 ], :rolled_back, :health ],
    [ "going back, every rename done, before the job ends", [ :renamed, 7 ], :rolled_back, :health ],
    [ "going back, as rolled_back is about to be written", [ :finish, "rolled_back" ], :rolled_back, :health ],
    [ "back, in the old version's restart", [ :restart, 2 ], :ended, :health ],
    [ "back, waiting for the old version to answer", [ :up_old ], :ended, :health ]
  ].freeze

  [ [ "the same boot", ->(boot) { boot } ], [ "another boot", ->(_boot) { "another-boot" } ] ].each do |boot_name, boot_for|
    KILLS.each do |name, where, outcome, breaks|
      test "killed #{name}, then Brain starts on #{boot_name}: one consistent pair, no copy, no delete, ends #{outcome}" do
        kill_at(where, breaks:)
        before = inodes

        result = reconcile(boot: boot_for.call("boot-1"))

        assert_consistent
        assert_equal before, inodes, "files only moved"
        state = @job.read
        case outcome
        when :forward
          assert_equal "brain-3.0.1-#{platform}", @installation.current_name
          assert_equal "primary rows|migrated-by-3.0.1", @installation.database
          assert_equal :forward, result.action
          assert_equal "running", state["status"], "the app closes it once it is the new version and sound"
        else
          assert_equal "brain-3.0.0-#{platform}", @installation.current_name
          assert_equal "primary rows", @installation.database
          expected = { discarded: [ :discarded, "failed", "none", "discarded" ], rolled_back: [ :rolled_back, "rolled_back", "done", "rolled_back" ],
                       ended: [ :none, "rolled_back", "done", "rolled_back" ] }.fetch(outcome)
          assert_equal expected, [ result.action, *state.values_at("status", "rollback", "journal") ]
          assert_not @installation.data_dir.join("update/staging-#{state["id"]}").exist?, "no staging folder left to confuse"
          assert_equal :none, reconcile(boot: boot_for.call("boot-1")).action, "settled once, never again"
          assert_nothing_raised { Brain::Updater::Job.new(@job.path.dirname).start({ "version" => "3.0.2" }) }
        end
        assert_equal [], @installation.data_dir.join("storage").children.select { it.basename.to_s.match?(/-wal\z/) }
      end
    end
  end

  test "a start killed inside its own way back goes on with it at the next start, at every rename, and ends rolled_back" do
    (1..4).each do |n|
      [ "boot-1", "another-boot" ].each do |boot|
        installation = FakeInstallation.new
        job = Brain::Updater::Job.new(installation.data_dir.join("update"))
        # The link is swapped and storage_swapped is the journal: the way back has four renames to make.
        kill_at([ :before, "current_swapped" ], installation:, job:)
        before = inodes(installation)

        assert_raises(Killed) { reconcile(installation:, job:, boot:, durable: killing_durable(n)) }
        assert_equal [ "running", "rolling_back" ], job.read.values_at("status", "journal"), "rename #{n}: written before the first rename"

        result = reconcile(installation:, job:, boot:)

        assert_equal :rolled_back, result.action, "rename #{n}, #{boot}"
        assert_equal [ "rolled_back", "done", "rolled_back" ], job.read.values_at("status", "rollback", "journal"), "rename #{n}, #{boot}"
        assert_consistent(installation:)
        assert_equal "brain-3.0.0-#{platform}", installation.current_name
        assert_equal before, inodes(installation)
      ensure
        installation&.remove
      end
    end
  end

  test "an updater that goes back never asks the old version it starts to wait: the job has ended before it starts" do
    %i[ health migration ].each do |breaks|
      installation = FakeInstallation.new
      job = Brain::Updater::Job.new(installation.data_dir.join("update"))
      release = unpack(FakeRelease.new("3.0.1", breaks:), installation:, job:)
      seen = []
      test = self
      installation.service.define_singleton_method(:restart) do
        # What a Puma of the version `current` names would decide at its start, with the updater alive and holding its lock.
        seen << [ installation.current_name, test.send(:reconcile, installation:, job:, boot: "boot-1").action ]
        super()
      end

      apply(release, installation:, job:)

      assert_equal "brain-3.0.0-#{platform}", installation.current_name, breaks
      assert_equal [ :none ], seen.select { |name, _| name == "brain-3.0.0-#{platform}" }.map(&:last).uniq, breaks
      assert installation.up?, breaks
      assert_equal({ health: "rolled_back", migration: "failed" }[breaks], job.read["status"])
    ensure
      installation&.remove
    end
  end

  test "an updater killed while the new version still serves leaves nothing that would later rename the owner's writes aside" do
    kill_at([ :stop, 2 ], breaks: :health, serving: true)
    assert @installation.service.running, "only the updater died"
    assert_equal "started", @job.read["journal"], "the way back is not journaled before the new version is stopped"

    # The new version serves and the owner writes on it, for days.
    SQLite3::Database.new(@installation.data_dir.join("storage/primary.sqlite3").to_s) { it.execute("INSERT INTO rows (v) VALUES ('written-on-3.0.1')") }
    reconciliation = Brain::Updater::Reconciliation.new(data_dir: @installation.data_dir, app_dir: @installation.app_dir, boot: -> { "boot-1" })
    reconciliation.close_untouched
    assert_equal "running", @job.read["status"]

    @installation.service.running = false
    assert_equal :forward, reconcile(boot: "another-boot").action, "the next start keeps what was written"
    assert_equal "brain-3.0.1-#{platform}", @installation.current_name
    assert_equal "primary rows|migrated-by-3.0.1|written-on-3.0.1", @installation.database
  end

  test "goes forward only when the folders are as the forward renames left them" do
    kill_at([ :after, "started" ])
    id = @job.read["id"]
    update = @installation.data_dir.join("update")
    # As a way back cut short with no journal of its own would leave them: the old storage live, the migrated one aside.
    File.rename(@installation.data_dir.join("storage"), update.join("failed-#{id}").tap(&:mkpath).join("storage"))
    File.rename(update.join("previous-#{id}/storage"), @installation.data_dir.join("storage"))

    assert_equal :refused, reconcile.action
    assert_equal "primary rows", @installation.database, "the old storage was never booted by the new code"
    assert_equal [ "failed", "incomplete" ], @job.read.values_at("status", "rollback")
  end

  test "while an updater that took the job over still copies (no journal yet), a Brain that starts waits; the app's own job does not" do
    @job.start({ "version" => "3.0.1", "name" => "x", "from" => "3.0.0" })
    @job.define_singleton_method(:boot_id) { "boot-1" }
    @job.adopt
    assert_equal :waiting, reconcile(boot: "another-boot").action, "the lock alone says it lives, whatever the boot"
    @job.release

    other = FakeInstallation.new
    job = Brain::Updater::Job.new(other.data_dir.join("update"))
    job.start({ "version" => "3.0.1", "name" => "x", "from" => "3.0.0" })
    job.update { it.merge!("pid" => Process.ppid, "boot_id" => "boot-1") }
    assert_equal :none, reconcile(installation: other, job:).action, "the app downloading touches nothing of storage/"
  ensure
    other&.remove
  end

  test "rolled back by renames: what the new storage held is in failed-<id>, the kept storage is live again" do
    kill_at([ :after, "storage_swapped" ])

    result = reconcile

    id = @job.read["id"]
    assert_equal :rolled_back, result.action
    assert_equal [ "rolled_back", "interrupted", "done", "rolled_back" ], @job.read.values_at("status", "reason", "rollback", "journal")
    update = @installation.data_dir.join("update")
    assert_equal "primary rows|migrated-by-3.0.1", @installation.database(dir: update.join("failed-#{id}/storage"))
    assert_equal "primary rows", @installation.database
    assert_not update.join("previous-#{id}/storage").exist?
    assert update.join("backup-#{id}").directory?, "the extra copy stays and nothing restores it"
  end

  test "killed before anything went live: the staging copy is set aside and the job ends failed with nothing changed" do
    kill_at([ :after, "staged" ])

    assert_equal :discarded, reconcile.action

    id = @job.read["id"]
    assert_equal [ "failed", "interrupted", "none" ], @job.read.values_at("status", "reason", "rollback")
    assert @installation.data_dir.join("update/discarded-#{id}").directory?
    assert_equal "primary rows", @installation.database
  end

  test "goes forward without moving anything once the new code and its storage agree, and leaves it to the app to close" do
    kill_at([ :after, "started" ])
    snapshot = tree

    assert_equal :forward, reconcile.action

    assert_equal snapshot, tree
    assert_equal "forward", @job.read["reconciled"]
    assert Brain::Updater::Job.new(@job.path.dirname).unsettled?, "no second update starts until the job is closed"
  end

  test "a recycled pid does not fool it: pid 1 and the starting process itself, with the updater's lock gone" do
    [ 1, Process.pid ].each do |pid|
      installation = FakeInstallation.new
      job = Brain::Updater::Job.new(installation.data_dir.join("update"))
      kill_at([ :after, "storage_swapped" ], installation:, job:)
      job.update { it["pid"] = pid }

      result = reconcile(installation:, job:)

      assert_equal :rolled_back, result.action, "pid #{pid}"
      assert_equal "primary rows", installation.database
    ensure
      installation&.remove
    end
  end

  test "an updater that is alive (its lock held, same boot) is never settled over: below the link swap Brain waits, after it Brain boots" do
    kill_at([ :after, "storage_swapped" ])
    holder = Brain::Updater::Job.new(@job.path.dirname)
    holder.hold!

    assert_equal :waiting, reconcile.action
    assert_equal "running", @job.read["status"]

    holder.release
    kill_at([ :after, "current_swapped" ], installation: (other = FakeInstallation.new), job: (other_job = Brain::Updater::Job.new(other.data_dir.join("update"))))
    holding = Brain::Updater::Job.new(other_job.path.dirname)
    holding.hold!
    assert_equal :none, reconcile(installation: other, job: other_job).action
  ensure
    other&.remove
  end

  test "refuses with a clean result, not a crash, when a folder is missing, and keeps refusing until the owner has looked" do
    kill_at([ :after, "storage_swapped" ])
    id = @job.read["id"]
    FileUtils.rm_rf(@installation.data_dir.join("update/previous-#{id}"))
    FileUtils.rm_rf(@installation.data_dir.join("storage"))

    assert_equal :refused, reconcile.action

    assert_equal [ "failed", "incomplete", "refused" ], @job.read.values_at("status", "rollback", "journal")
    assert_equal :refused, reconcile.action, "the next start refuses too"
    assert_match "cannot be settled", @logged.join
  end

  test "an update that already ended is never touched again" do
    release = unpack(FakeRelease.new("3.0.1"))
    apply(release)
    snapshot = tree

    assert_equal :none, reconcile.action

    assert_equal snapshot, tree
    assert_equal "done", @job.read["journal"]
    assert_not @job.unsettled?, "a done job blocks no later update"
  end

  test "an updater that died after started and a new version that serves: the app closes it as done, no rollback" do
    kill_at([ :after, "started" ])
    reconciliation = Brain::Updater::Reconciliation.new(data_dir: @installation.data_dir, app_dir: @installation.app_dir, boot: -> { "boot-1" })

    assert_not reconciliation.complete_forward(version: "3.0.0", healthy: -> { true }), "not the version the plan names"
    assert_not reconciliation.complete_forward(version: "3.0.1", healthy: -> { false }), "not sound"
    assert reconciliation.complete_forward(version: "3.0.1", healthy: -> { true })

    assert_equal [ "succeeded", "done" ], @job.read.values_at("status", "journal")
    assert_equal "primary rows|migrated-by-3.0.1", @installation.database
    assert_not @job.unsettled?
  end

  test "the app leaves a job alone while its updater still lives and judges the new version itself" do
    kill_at([ :after, "started" ])
    holder = Brain::Updater::Job.new(@job.path.dirname)
    holder.hold!
    reconciliation = Brain::Updater::Reconciliation.new(data_dir: @installation.data_dir, app_dir: @installation.app_dir, boot: -> { "boot-1" })

    assert_not reconciliation.complete_forward(version: "3.0.1", healthy: -> { true })
    assert_equal "running", @job.read["status"]
  end

  test "the updater stands down when the app closed the job as done while it was still judging" do
    release = unpack(FakeRelease.new("3.0.1", breaks: :health))
    job = @job
    closing = Brain::Updater::Job.new(@job.path.dirname)
    job.define_singleton_method(:journal!) do |state|
      super(state)
      closing.update { it["journal"] = "done" } if state == "started"
    end

    apply(release)

    assert_equal "brain-3.0.1-#{platform}", @installation.current_name, "no rollback over what the owner may have written"
    assert_equal "primary rows|migrated-by-3.0.1", @installation.database
  end

  test "a job cut short before it went live is closed by the app, not left blocking" do
    @job.start({ "version" => "3.0.1", "name" => "x", "from" => "3.0.0" })
    @job.update { it.merge!("pid" => 99_999_999) }
    reconciliation = Brain::Updater::Reconciliation.new(data_dir: @installation.data_dir, app_dir: @installation.app_dir)

    reconciliation.close_untouched

    assert_equal [ "failed", "interrupted", "none" ], @job.read.values_at("status", "reason", "rollback")
  end

  test "takes the updater's lock before settling a job no updater took over: an updater that comes to adopt it meanwhile writes nothing" do
    kill_at([ :rails, "db:prepare" ])
    # The job as the app left it before the updater adopted it: no updater yet, a pid that is gone.
    @job.update { it.merge!("updater" => nil, "pid" => 99_999_999) }
    adopted = nil
    durable = Brain::Updater::Durable.new
    durable.define_singleton_method(:rename) do |from, to|
      adopted = begin
        Brain::Updater::Job.new(from.dirname).adopt
      rescue Brain::Updater::Job::Busy
        :busy
      end
      super(from, to)
    end

    assert_equal :discarded, reconcile(durable:).action

    assert_equal :busy, adopted, "an updater adopting while Brain settles gets Busy"
    assert_not @job.alive?(@job.read.merge("status" => "running", "updater" => true)), "the lock is let go once settled"
  end

  test "waits, changing nothing, while another process holds the lock over a job no updater took over yet" do
    kill_at([ :rails, "db:prepare" ])
    @job.update { it.merge!("updater" => nil, "pid" => 99_999_999) }
    holder = Brain::Updater::Job.new(@job.path.dirname)
    holder.hold!
    snapshot = tree

    assert_equal :waiting, reconcile.action
    Brain::Updater::Reconciliation.new(data_dir: @installation.data_dir, app_dir: @installation.app_dir).close_untouched

    assert_equal snapshot, tree
    assert_equal "running", @job.read["status"]
  ensure
    holder&.release
  end

  test "a disk that refuses a rename now is tried again at the next start: the journal stays, nothing is refused" do
    kill_at([ :after, "storage_swapped" ])
    durable = Brain::Updater::Durable.new
    durable.define_singleton_method(:rename) { |from, _to| raise Errno::EIO, from.to_s }

    assert_equal :retry, reconcile(durable:).action

    assert_equal [ "running", "rolling_back" ], @job.read.values_at("status", "journal")
    assert_empty @job.path.dirname.glob("refused-*")
    assert_equal :rolled_back, reconcile.action, "the next start finishes the way back"
  end

  test "names the shape it could not settle, so the icon tells the owner what he will find" do
    kill_at([ :after, "storage_swapped" ])
    id = @job.read["id"]
    @installation.data_dir.join("update/failed-#{id}/storage").mkpath

    assert_equal :refused, reconcile.action

    assert_equal [ "refused", "occupied" ], @job.read.values_at("journal", "refused")
  end

  private
    def platform = Update.platform

    def unpack(release, installation: @installation, job: @job)
      job.start({ "version" => release.version, "name" => release.name, "from" => "3.0.0" })
      installation.install(release)
      installation.app_dir.join("versions", release.name)
    end

    def apply(release, installation: @installation, job: @job, durable: Brain::Updater::Durable.new, rails: installation.rails, up: -> { installation.up? })
      Brain::Updater::Applier.new(instance: installation.launcher, job:, service: installation.service, rails:,
        up:, served_version: -> { installation.served_version }, sleeper: ->(_) { }, up_timeout: 1, durable:).call
    end

    # Runs the updater up to the point and kills it there: the exception is no StandardError, so nothing rolls back, as when
    # the process is gone. Its lock goes with it.
    # `serving` leaves the service as the kill found it, as when only the updater dies and nothing reboots.
    def kill_at(where, installation: @installation, job: @job, breaks: nil, serving: false)
      release = unpack(FakeRelease.new("3.0.1", breaks:), installation:, job:)
      kind, point = where
      rails = installation.rails
      up = -> { installation.up? }
      durable = Brain::Updater::Durable.new
      case kind
      when :before then job.define_singleton_method(:journal!) { |state| raise Killed if state == point; super(state) }
      when :after then job.define_singleton_method(:journal!) { |state| super(state); raise Killed if state == point }
      when :finish then job.define_singleton_method(:finish) { |status, **options| raise Killed if status.to_s == point; super(status, **options) }
      when :rails then rails = ->(r, *args, **options) { raise Killed if args.first == point; installation.rails.call(r, *args, **options) }
      when :rename then durable = killing_durable(point)
      when :renamed then durable = killing_durable(point, after: true)
      when :stop
        count = 0
        installation.service.define_singleton_method(:stop) { |**options| raise Killed if (count += 1) == point; super(**options) }
      when :restart
        count = 0
        installation.service.define_singleton_method(:restart) { raise Killed if (count += 1) == point; super() }
      when :up_old
        old = "brain-3.0.0-#{platform}"
        up = -> { raise Killed if installation.current_name == old; installation.up? }
      end
      job.define_singleton_method(:boot_id) { "boot-1" }
      assert_raises(Killed) { apply(release, installation:, job:, durable:, rails:, up:) }
      installation.service.running = false unless serving
    end

    # A Durable whose nth rename is where the process dies: before it, or once it is done.
    def killing_durable(point, after: false)
      count = 0
      Brain::Updater::Durable.new.tap do |durable|
        durable.define_singleton_method(:rename) do |from, to|
          count += 1
          raise Killed if count == point && !after
          super(from, to)
          raise Killed if count == point && after
        end
      end
    end

    def reconcile(installation: @installation, job: @job, boot: "boot-1", durable: Brain::Updater::Durable.new)
      Brain::Updater::Reconciliation.new(data_dir: installation.data_dir, app_dir: installation.app_dir, boot: -> { boot }, durable:,
        log: ->(line) { @logged << line }).call
    end

    # Live storage and `current` agree: the old release over the old rows, or the new one over the migrated rows.
    def assert_consistent(installation: @installation)
      rows = installation.database
      if installation.current_name == "brain-3.0.0-#{platform}"
        assert_equal "primary rows", rows
      else
        assert_equal "brain-3.0.1-#{platform}", installation.current_name
        assert_equal "primary rows|migrated-by-3.0.1", rows
      end
    end

    def inodes(installation = @installation) = installation.data_dir.glob("**/*.sqlite3").map { it.stat.ino }.sort

    def tree = [ @installation.data_dir, @installation.app_dir ].flat_map { |root| root.glob("**/*", File::FNM_DOTMATCH).map { [ it.to_s, (File.readlink(it) if it.symlink?) ] } }.sort_by(&:first)
end
