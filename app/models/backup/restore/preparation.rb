# The first half of a restore, beside the Brain that goes on working (Backup::RestoreJob): nothing of today's Brain is
# replaced, moved or stopped here, and whatever does not hold ends the job with nothing changed.
#
# 1. check: what is to be put in place, read whole and judged, and the room for both what follows;
# 2. safety: a copy of today's Brain in the owner's folder, read back like any other (Backup::Work). None is pruned for it, so
#    the copy the restore comes from stays;
# 3. build: a new data folder, `<data>/restore/staging-<id>/`;
# 4. migrate: that folder brought to this version by this version's own `db:prepare`, in a process of its own, which also makes
#    the queue, the cache and the cable empty: no job waiting since that day runs. Then the database is judged once more.
#
# Then the detached program takes the job over. All of it takes minutes, so none of it runs in a request or a transaction.
class Backup::Restore::Preparation
  MARGIN = Backup::Work::MARGIN
  # A long copy says it is still heard from this often (Updater::Job::STALE_AFTER).
  BEAT = 60

  # Brings a data folder to this version's schema; answers whether it did.
  class_attribute :migrator, default: ->(data_dir) {
    Brain::Launcher::Runner.new.run(RbConfig.ruby, "bin/rails", "db:prepare", chdir: Rails.root, timeout: Brain::Updater::Applier::MIGRATE_TIMEOUT,
      env: { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => data_dir.to_s, "BRAIN_CORE_ONLY" => "1", "SOLID_QUEUE_IN_PUMA" => nil }).ok?
  }
  # Starts the program that does the switch.
  class_attribute :launcher, default: -> { Update::Apply.launch("restore") }

  # The file name of the owner's database, the same in every data folder.
  class_attribute :database_name, default: -> { File.basename(ActiveRecord::Base.connection_db_config.database) }
  def self.primary = database_name.call

  def initialize(job: Backup::Restore.job)
    @job = job
  end

  def perform
    @state = @job.read
    return unless @state && @state["status"] == "running" && !@state["updater"] && @state["steps"].values.all? { it["state"] == "pending" }

    # The process that does it is the one whose end means it was cut (Updater::Job#alive?), not the page's that asked.
    @job.update { it["pid"] = Process.pid }
    raise refused(:not_owner) unless Brain::Updater::Restore::Job.owner?(@state)
    Brain::Updater::Restore::Leftovers.new(Backup::Restore.directory).sweep
    step(:check) do
      origin.check
      refuse_without_room
    end
    step(:safety) { keep_today }
    step(:build) { build }
    step(:migrate) { migrate }
    launcher.call or raise refused(:unexpected, "the program did not start")
  rescue Backup::Restore::Refused => error
    give_up error.reason, error.message
  rescue Errno::ENOSPC, Errno::EDQUOT, SQLite3::FullException => error
    give_up :no_room, error.class.name
  rescue SystemCallError, IOError, SQLite3::Exception => error
    give_up :disk, error.class.name
  rescue StandardError => error
    give_up :unexpected, error.class.name
  end

  private
    def plan = @state["plan"]
    def refused(...) = Backup::Restore::Refused.new(...)

    def origin
      @origin ||= if plan["files_from"]
        Backup::Restore::FromKept.new(Backup::Restore.directory.join(plan["files_from"]))
      else
        Backup::Restore::FromCopy.new(Backup::Copy.new(backups.path.join(plan.fetch("copy"))))
      end
    end

    def backups = @backups ||= Backup::Folder.current.prepare

    # Both are asked for before either is made: the copy of today's Brain where the owner's copies go, and the new data folder
    # beside the live one, together when they are on one disk.
    def refuse_without_room
      safety, own = Backup::Source.new.bytes + MARGIN, origin.bytes + MARGIN
      asked = backups.same_disk? ? [ [ backups.free_bytes, safety + own ] ] : [ [ backups.free_bytes, safety ], [ Health::Checks.machine.free_bytes, own ] ]
      asked.each { |free, needed| raise refused(:no_room, "#{needed} bytes asked, #{free} free") if free && free < needed }
    end

    def keep_today
      kept = Backup::Work.new(folder: backups, token: @state["id"].ljust(16, "0"), why: Backup::BEFORE_RESTORE).shelve
      # The copies newer than what goes in, this one among them: they have what its database will not (Pruning).
      newer = Backup::Shelf.new(backups).copies.select { (it.own? || it.cloud?) && (it.moment.nil? || it.moment > origin.moment) }.map(&:name)
      @job.update { it["plan"].merge!("safety" => kept.name, "newer" => newer) }
    rescue Backup::Refused => error
      raise refused(error.reason.in?(%i[ no_room disk_full ]) ? :no_room : :safety, error.reason.to_s)
    end

    def staging = Brain::Updater::Restore::Swap.for(@state, data_dir: Backup::Restore.data_dir, app_dir: Update.app_dir).staging_root
    def storage = staging.join("storage")

    def build
      raise refused(:unexpected, "the new folder is already there") if staging.exist?

      storage.mkpath(mode: 0o700)
      origin.write(storage:, files: staging.join("files"), primary: self.class.primary) { beat }
      %w[ master.key credentials.yml.enc ].each do |name|
        secret = Backup::Restore.data_dir.join(name)
        staging.join(name).make_symlink(secret) if secret.exist?
      end
    end

    def migrate
      raise refused(:migration) unless migrator.call(staging)

      Brain::Updater::Snapshot.settle(storage)
      raise refused(:migration, "not this version's schema, or less history") unless origin.arrived?(storage.join(self.class.primary))
    rescue Brain::Updater::Snapshot::Refused, Backup::Refused => error
      raise refused(:migration, error.class.name)
    end

    def step(name)
      @job.step(name, :running)
      yield
      @job.step(name, :done)
    end

    def beat
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return if @beaten && now - @beaten < BEAT

      @beaten = now
      @job.touch
    end

    # Nothing changed: the step that stopped it says so, and what was being made goes.
    def give_up(reason, detail)
      Rails.logger.warn("restore refused (#{reason}): #{detail}")
      current = @job.read&.fetch("steps")&.find { |_, step| step["state"] == "running" }&.first
      @job.step(current, :failed) if current
      FileUtils.rm_rf(staging) if @state["id"].to_s.match?(/\A\h+\z/)
      @job.finish(:failed, reason:, rollback: "none")
    end
end
