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
  # How often, and how many times, the program that switches is looked for once it was started.
  LOOK, LOOKS = 0.5, 120

  # Brings a data folder to this version's schema; answers whether it did.
  class_attribute :migrator, default: ->(data_dir) {
    Brain::Launcher::Runner.new.run(RbConfig.ruby, "bin/rails", "db:prepare", chdir: Rails.root, timeout: Brain::Updater::Applier::MIGRATE_TIMEOUT,
      env: { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => data_dir.to_s, "BRAIN_CORE_ONLY" => "1", "SOLID_QUEUE_IN_PUMA" => nil }).ok?
  }
  # Starts the program that does the switch.
  class_attribute :launcher, default: -> { Update::Apply.launch("restore") }
  # How long the moves of the owner's files that were under way are waited for, and how it waits.
  class_attribute :moves_timeout, default: Brain::Updater::Restore::Moves::TIMEOUT
  class_attribute :pause, default: ->(seconds) { sleep(seconds) }

  # The file name of the owner's database, the same in every data folder.
  class_attribute :database_name, default: -> { File.basename(ActiveRecord::Base.connection_db_config.database) }
  def self.primary = database_name.call

  def initialize(job: Backup::Restore.job)
    @job = job
  end

  # What a restore says of a trouble (Backup::Trouble) in its own words (`restores.reasons`). What is not here stopped the copy
  # of today's Brain.
  REASONS = { no_room: :no_room, disk_full: :no_room, disk_failed: :disk,
    **%i[ folder_missing folder_not_one folder_moved folder_brains folder_read_only ].index_with(&:itself) }.freeze
  # What a folder that went away looks like to whoever was reading or writing in it.
  LOOKS_LIKE = %i[ copy_gone copy_damaged copy_hostile safety disk ].freeze

  # Under the job's lock from the first step to the last (Restore::Job#preparing), so it is dead only when this is.
  def perform
    @state = @job.read
    @job.preparing { prepare }
  rescue SystemCallError => error
    give_up :disk, error.class.name
  end

  private
    def prepare
      @state = @job.read
      return unless @state && @state["status"] == "running" && !@state["updater"] && @state["steps"].values.all? { it["state"] == "pending" }

      # From here on its life goes by the lock, not by the process that asked.
      @job.update { it.merge!("pid" => Process.pid, "preparing" => true) }
      raise refused(:not_owner) unless Brain::Updater::Restore::Job.owner?(@state)
      Brain::Updater::Restore::Leftovers.new(Backup::Restore.directory).sweep
      Backup::Restore::Packages.sweep
      step(:check) do
        raise refused(:linked, "#{swap.linked}/ is a link") if swap.linked
        wait_for_moves

        backups
        origin.check
        refuse_without_room
      end
      step(:safety) { keep_today }
      step(:build) { build }
      step(:migrate) { migrate }
      launcher.call or raise refused(:unexpected, "the program did not start")
      hand_over
      # Should the program give up before it stops Brain, no start comes to tell it.
      Backup::Restore.settle_later(wait: Backup::SettleRestoreJob::AGAIN)
    rescue Backup::Restore::Refused => error
      gone = error.reason.in?(LOOKS_LIKE) && Backup::Trouble.away?(Backup::Folder.current, @disk)
      give_up gone ? :folder_missing : error.reason, error.message, said: error.said
    rescue *Backup::Trouble::ERRORS => error
      trouble = Backup::Trouble.of(error, folder: Backup::Folder.current, disk: @disk)
      # A restore writes in Brain's own folder too: with the owner's still taking writes, it was not his that refused one.
      trouble = :disk_failed if trouble == :folder_read_only && !error.is_a?(Backup::Refused) && File.writable?(Backup::Folder.current.to_s)
      give_up REASONS.fetch(trouble, :safety), "#{trouble} #{error.class}"
    rescue StandardError => error
      give_up :unexpected, error.class.name
    end

    def plan = @state["plan"]
    def refused(...) = Backup::Restore::Refused.new(...)

    def origin
      @origin ||= if plan["files_from"]
        Backup::Restore::FromKept.new(Backup::Restore.directory.join(plan["files_from"]))
      elsif plan["import"]
        Backup::Restore::FromImport.new(plan["import"], by: plan["by"])
      else
        Backup::Restore::FromCopy.new(Backup::Copy.new(backups.path.join(plan.fetch("copy"))))
      end
    end

    # No move of the owner's files begins once a restore is under way (Original::MoveLock.take_to_move), so once those that were
    # have ended, however they did, what one left halfway is all there will be, and only this Brain can name it. The program
    # has no rows to ask: it gets the locks that are dead by now, and gives up on one more.
    def wait_for_moves
      moves = Brain::Updater::Restore::Moves.new(Backup::Restore.data_dir)
      raise refused(:moving, "a move is still under way") unless moves.wait(timeout: moves_timeout, sleeper: pause)
      raise refused(:move_left) if Original::MoveLeftover.all.any?

      @job.update { it["locks"] = moves.left }
    end

    # The owner's folder, judged as for a copy, and the disk it is on from here to the end.
    def backups
      @backups ||= Backup::Folder.current.prepare.tap { @disk = disk_of(it) }
    end

    def disk_of(folder) = Backup::Trouble.disk_of(folder)

    # Both are asked for before either is made: the copy of today's Brain where the owner's copies go, and the new data folder
    # beside the live one, together when they are on one disk.
    def refuse_without_room
      safety, own = Backup::Source.new.bytes + MARGIN, origin.bytes + MARGIN
      asked = backups.same_disk? ? [ [ backups.free_bytes, safety + own ] ] : [ [ backups.free_bytes, safety ], [ Health::Checks.machine.free_bytes, own ] ]
      asked.each { |free, needed| raise refused(:no_room, "#{needed} bytes asked, #{free} free") if free && free < needed }
    end

    def keep_today
      kept = Backup::Work.new(folder: backups, token: @state["id"].ljust(16, "0"), why: Backup::BEFORE_RESTORE).shelve
      # The copies newer than what goes in, this one among them: they have what its database will not (Pruning). With no date
      # to judge by, all of them are.
      newer = Backup::Shelf.new(backups).copies.select { (it.own? || it.cloud?) && (it.moment.nil? || origin.moment.nil? || it.moment > origin.moment) }.map(&:name)
      @job.update { it["plan"].merge!("safety" => kept.name, "newer" => newer) }
    end

    def swap = @swap ||= Brain::Updater::Restore::Swap.for(@state, data_dir: Backup::Restore.data_dir, app_dir: Update.app_dir)
    def staging = swap.staging_root
    def storage = staging.join("storage")

    def build
      raise refused(:unexpected, "the new folder is already there") if staging.exist?

      storage.mkpath(mode: 0o700)
      # Before what goes in: an import opens the new databases with them.
      %w[ master.key credentials.yml.enc ].each do |name|
        secret = Backup::Restore.data_dir.join(name)
        staging.join(name).make_symlink(secret) if secret.exist?
      end
      origin.write(storage:, files: staging.join("files"), primary: self.class.primary)
      origin.write_packages(Backup::Restore::Packages.waiting(@state["id"]), plan["brought"].to_a)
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

    # Until the program holds its own lock, this one stays: between the two the job would look dead. One that never comes has
    # changed nothing, and is kept from coming late.
    def hand_over
      LOOKS.times { taken? ? return : pause.call(LOOK) }
      @job.hold!
      taken? ? @job.release : raise(refused(:unexpected, "the program did not take the job over"))
    rescue Brain::Updater::Job::Busy
      nil
    end

    def taken? = @job.read.then { it.nil? || it["updater"] || it["status"] != "running" }

    # Nothing changed: the step that stopped it says so, and what was being made goes.
    def give_up(reason, detail, said: nil)
      Rails.logger.warn("restore refused (#{reason}): #{detail}")
      # First, as it may be what filled the disk the job is written on. A job that still cannot be is closed by the next look,
      # as nobody holds its lock any more (Restore::Reconciliation).
      FileUtils.rm_rf(staging) if @state["id"].to_s.match?(/\A\h+\z/)
      Backup::Restore::Packages.discard(@state["id"])
      current = @job.read&.fetch("steps")&.find { |_, step| step["state"] == "running" }&.first
      @job.step(current, :failed) if current
      @job.finish(:failed, reason:, rollback: "none", **{ said: }.compact)
      Backup::Restore.settle_later
    ensure
      @job.release
    end
end
