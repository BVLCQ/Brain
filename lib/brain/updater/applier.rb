# frozen_string_literal: true

require "fileutils"
require "pathname"
require "securerandom"
require "time"
require_relative "durable"
require_relative "job"
require_relative "service_files"
require_relative "snapshot"
require_relative "swap"

module Brain
  module Updater
    # The switch of an update (spec/08 §5), from a release already downloaded, checked and unpacked beside the current
    # one. Live data is never migrated and never copied over:
    #
    # 1. stop Brain; make a consistent copy of each SQLite file of `<data>/storage/` in `update/staging-<id>/storage/`, and
    #    a second whole copy as `update/backup-<id>/`, which nothing restores by itself;
    # 2. migrate the staging copy with the new release (its `BRAIN_DATA_DIR` is the staging folder, so the live path is not
    #    even named to it); when that fails, only the staging folder is removed and the old Brain starts again on data that
    #    were never touched;
    # 3. flush every staged file and folder, then go live by renames, journaled and flushed in order: `staged`,
    #    `storage_swapped` (storage/ becomes `update/previous-<id>/storage`, the staging copy becomes storage/),
    #    `current_swapped` (the relative link, renamed over the old one), `started`, `done`. The files that start Brain go in after
    #    `current`, and come back before it (ServiceFiles): the new version's text of them was asked for before Brain was stopped;
    # 4. when the new version does not come up healthy, it is stopped and `rolling_back` is journaled, then back by renames (storage/ to
    #    `update/failed-<id>/storage`, the kept storage and `current` back), the job ends `rolled_back`, and the old version
    #    starts. What the new one wrote stays in failed-<id>/.
    #
    # It runs as its own program, detached from the Brain it stops, in plain Ruby with no Rails: it judges the new version
    # on the Core alone (`/up` and `brain:update:health`, which never read an extension), so a local extension that fails
    # never switches the update back (spec/11 §8). If it is killed, the next start of Brain settles by renames
    # (Reconciliation), judged by the journal and the boot, not by a guess.
    class Applier
      Failure = Class.new(StandardError) do
        attr_reader :reason

        def initialize(reason, detail = reason.to_s)
          @reason = reason.to_sym
          super(detail)
        end
      end

      UP_TIMEOUT = 180
      MIGRATE_TIMEOUT = 900
      # Per kind, the folders of earlier updates kept after a later success (the newest stay, this update's among them).
      KEEP = 2
      KEPT = %w[ backup previous staging service ].freeze

      # `rails` runs `bin/rails <args>` of a release folder for the instance and answers a Launcher::Runner::Result;
      # `up` answers whether /up responds; `log` takes one line; `served_version` answers the version the Brain that answers
      # /up says it is, or nil. `snapshot` and `settle` make the staging copy and close the migrated one (Snapshot, run
      # through a release's own bundle by bin/brain-updater). `service_plan` says what a release changes in the files that start Brain
      # (ServicePlan), given its folder.
      def initialize(instance:, job:, service:, rails:, up:, served_version: -> { nil }, log: ->(_line) { }, clock: -> { Time.now },
                     sleeper: ->(seconds) { sleep(seconds) }, up_timeout: UP_TIMEOUT, durable: Durable.new,
                     snapshot: ->(from, to) { Snapshot.copy(from, to) }, settle: ->(folder) { Snapshot.settle(folder) },
                     service_plan: ->(_release) { {} })
        @instance = instance
        @job = job
        @service = service
        @rails = rails
        @up = up
        @served_version = served_version
        @log = log
        @clock = clock
        @sleeper = sleeper
        @up_timeout = up_timeout
        @durable = durable
        @snapshot = snapshot
        @settle = settle
        @service_plan = service_plan
      end

      def call
        begin
          @job.adopt
        rescue Job::Busy => error
          # Another updater has it, or it is not a job waiting for one: nothing here is this program's to write.
          @log.call("not applying: #{error.message}")
          return
        end
        state = @job.read
        plan = state.fetch("plan")
        @version, @name, @from = plan.values_at("version", "name", "from")
        @versions = @instance.app_dir.join("versions")
        @release = @versions.join(@name)
        @swap = swap_for(state)
        @service_files = ServiceFiles.new(job: @job, update_dir: @swap.update_dir, id: @swap.id, durable: @durable, log: @log)
        @previous_target = File.readlink(current)
        @job.update { it["previous_target"] = @previous_target }
        @stopping = @live = false

        preflight
        run
        @job.complete
        prune
      rescue Failure => error
        @log.call("failed: #{error.reason}: #{error.message}")
        give_up(error)
      rescue StandardError => error
        @log.call("failed: #{error.class}: #{error.message}")
        give_up(Failure.new(:unexpected, error.message))
      ensure
        @job.release
      end

      private
        def current = @instance.app_dir.join("current")

        def swap_for(state) = Swap.new(data_dir: @instance.data_dir, app_dir: @instance.app_dir, id: state.fetch("id"), durable: @durable)

        # From stopping Brain to judging the one that came up. A restore's switch has its own (Restore::Switcher).
        def run
          prepare_service_files
          stop
          stage
          migrate
          switch
          start
          health
        end

        def step(name)
          @job.step(name, :running)
          yield
          @job.step(name, :done)
        rescue StandardError
          @job.step(name, :failed)
          raise
        end

        # Nothing has changed until the service stops: a release that is not what the job says refuses here.
        def preflight
          raise Failure.new(:package, "#{@release} is not a release") unless @release.join("bin/rails").file?
          raise Failure.new(:package, "current is not a link into versions/") unless File.symlink?(current)

          named = release_version
          raise Failure.new(:package, "the release says it is #{named.inspect}, not #{@version}") unless named == @version
          raise Failure.new(:service_unreadable, "the login service's file cannot be read, so the service cannot be stopped") if @service.unreadable?
        end

        # What the unpacked release says it is, read from its own file: this program loads none of the release's code.
        def release_version
          @release.join("lib/brain/constants.rb").read[/VERSION\s*=\s*"([^"]+)"/, 1]
        rescue SystemCallError
          nil
        end

        # Brain still runs: a version that cannot leave its file here is refused with nothing stopped.
        def prepare_service_files
          @service_files.prepare(@service_plan.call(@release))
        rescue SystemCallError => error
          raise Failure.new(:service_file, "#{error.class}: #{error.message}")
        end

        def stop
          step(:stop) do
            @stopping = true
            raise Failure.new(:stop, "the service did not stop") unless @service.stop
          end
        end

        # Brain is stopped, so its files are still: a consistent copy to migrate, and a whole one to keep.
        def stage
          step(:backup) do
            raise Failure.new(:backup, "#{@swap.staging_root} is already there") if @swap.staging_root.exist? || @swap.backup.exist?

            @swap.staging_root.mkpath(mode: 0o700)
            @snapshot.call(@swap.storage, @swap.staged)
            link_secrets
            @swap.backup.mkpath(mode: 0o700)
            @swap.staged.children.each { FileUtils.cp(it, @swap.backup.join(it.basename)) }
            @durable.tree(@swap.backup)
            @job.update { it["backup"] = @swap.backup.basename.to_s }
          end
        end

        # `db:prepare` of a production release reads the instance's key and credentials beside its databases.
        def link_secrets
          %w[ master.key credentials.yml.enc ].each do |name|
            source = @instance.data_dir.join(name)
            File.symlink(source, @swap.staging_root.join(name)) if source.exist?
          end
        end

        # The new release migrates the copy: its data folder is the staging folder, so its `storage/` is the copy's.
        def migrate
          step(:migrate) do
            result = @rails.call(@release, "db:prepare", timeout: MIGRATE_TIMEOUT, env: { "BRAIN_DATA_DIR" => @swap.staging_root.to_s })
            raise Failure.new(:migration, "db:prepare of #{@version} failed (#{result.code.inspect})") unless result.ok?

            # The migration and the settle may each take long: the job says it is still heard from in between.
            @job.touch
            @settle.call(@swap.staged)
          end
        end

        # Flushed first, then renames: the staging copy is the live storage, then `current` follows it.
        def switch
          step(:switch) do
            @durable.tree(@swap.staging_root)
            @durable.dir(@swap.update_dir)
            @live = true
            @job.journal!("staged")
            @swap.forward_storage!
            @job.journal!("storage_swapped")
            @swap.point_current("versions/#{@name}")
            @job.journal!("current_swapped")
            bring_service_files
          end
        end

        # After `current`: a kill in between leaves the new version under the old file, which every version starts from (spec/08 §5).
        def bring_service_files
          @service_files.bring
        rescue SystemCallError => error
          raise Failure.new(:service_file, "#{error.class}: #{error.message}")
        end

        def start
          step(:start) do
            raise Failure.new(:service, "the service did not start") unless @service.restart

            @job.journal!("started")
          end
        end

        def health
          step(:health) do
            # One that never answered was not judged: it did not start.
            raise Failure.new(:service, "/up did not answer in #{@up_timeout}s") unless wait_up(@up_timeout)

            # An old Brain that stayed up answers /up too, over the new schema.
            serving = @served_version.call
            raise Failure.new(:health, "/up is answered by version #{serving.inspect}, not #{@version}") unless serving == @version

            result = @rails.call(@release, "brain:update:health", timeout: 120, env: { "BRAIN_UPDATE_EXPECT_VERSION" => @version })
            raise Failure.new(:health, "the Core's health check failed (#{result.code.inspect})") unless result.ok?
          end
        end

        def wait_up(timeout)
          deadline = @clock.call + timeout
          until @up.call
            return false if @clock.call >= deadline

            @sleeper.call(1)
          end
          true
        end

        def give_up(error)
          # Nothing of Brain's has been touched until it began to stop; and a service that would not stop is still the old one.
          unless @stopping && error.reason != :stop
            tidy_service_files
            return @job.finish(:failed, reason: error.reason)
          end

          @live ? roll_back(error) : abandon(error)
        end

        # The copy failed before anything went live: only our staging folder goes; live storage and `current` were never touched.
        # The job ends before the old version starts: a Brain that starts while this updater still holds its job would wait.
        def abandon(error)
          safely("remove the staging copy") { FileUtils.rm_rf(@swap.staging_root) }
          tidy_service_files
          @job.finish(:failed, reason: error.reason, rollback: "none", backup: backup_name)
          start_old
        end

        # They have not changed yet: only what waited beside them goes.
        def tidy_service_files = safely("tidy up beside the login service's file") { @service_files.settle("old") }

        # Went live and did not hold: by renames, the old version and its data back, what the new one wrote kept in failed-<id>/.
        # Once the new version is stopped, `rolling_back` is journaled before the first rename, so a kill anywhere in the
        # renames is settled going back. Not before the stop: a version still serving may take the owner's writes, and
        # those are never renamed aside later (a kill before the stop leaves `started`, which goes forward). The job ends
        # `rolled_back` once the renames are done, before the old version starts, which then boots on a job that has ended.
        #
        # A stop that times out, or a disk that refuses a write or a rename now, is not a shape renames cannot settle: the
        # journal stays as it stands (`started`, or `rolling_back`) and Reconciliation settles it when this updater is gone
        # (#270). Only a shape that truly cannot be settled (Swap::Unresolvable) ends the job refused.
        def roll_back(error)
          # The app may have found the new version serving and closed the job while this one was still judging it.
          return if @job.read&.fetch("journal", nil) == "done"

          return leave_open(error) unless safely("stop the new version") { @service.stop }
          # The new version is stopped and the way back could not be journaled: Brain starts again once the lock is gone, and
          # its Reconciliation reads `started` and goes forward, rather than leave Brain down until the icon is clicked.
          return leave_open(error, restart: true) unless safely("journal the way back") { @job.journal!(Job::ROLLING_BACK) }

          safely("put the login service's file back") { @service_files.settle("old") }
          begin
            @swap.back!(@previous_target)
          rescue Swap::Unresolvable => unresolvable
            @log.call("could not put the old version back by renames: #{unresolvable.message}")
            return @job.finish(:failed, reason: error.reason, rollback: "incomplete", journal: "refused", refused: unresolvable.shape, backup: backup_name)
          rescue StandardError => transient
            @log.call("could not put the old version back by renames now: #{transient.class}: #{transient.message}")
            return leave_open(error, restart: true)
          end

          @job.finish(:rolled_back, reason: error.reason, rollback: "done", journal: "rolled_back", backup: backup_name)
          start_old
        end

        # The job stays open for Reconciliation, with this updater's judgement on it (`failure`), so the running app never
        # closes it as a success. With `restart`, the service is started once the lock is let go: a Brain that starts while
        # this updater still holds it would wait for it, and its Reconciliation finishes the way back by renames.
        def leave_open(error, restart: false)
          safely("record why the update is left to settle") { @job.update { it["failure"] = error.reason.to_s } }
          return unless restart

          @job.release
          safely("start Brain to settle the way back") { @service.restart }
        end

        # The old version, started on a job that has ended. One that never answers is recorded in a key of its own, and the
        # outcome stays what it was (the renames are done): the page and Saúde say the old version did not start by itself.
        def start_old
          started = safely("start the old version") { @service.restart && wait_up(@up_timeout) }
          safely("record the failed start") { @job.update { it["start_failed"] = true } } unless started
          started
        end

        def backup_name = @swap.backup.basename.to_s

        def safely(what)
          result = yield
          @log.call("could not #{what}") unless result
          result
        rescue StandardError => error
          @log.call("could not #{what}: #{error.class}: #{error.message}")
          false
        end

        # After a success `versions/` keeps the version now current and the one it replaced; any other release folder Brain's
        # own installer or updater made (it carries `.brain-sha256`) and the leftovers of an unpack go. Of the update's
        # own folders, the newest two of each kind stay (this one's among them); failed-<id> and discarded-<id> never go,
        # and neither does any folder of an update that ended refused (`refused-<id>`): what it holds was never settled.
        def prune
          keep = [ @name, File.basename(@previous_target) ]
          @versions.children.each do |folder|
            name = folder.basename.to_s
            next if keep.include?(name) || !folder.directory? || folder.symlink?
            next unless name.match?(/\Abrain-3\.\d+\.\d+-[a-z0-9_-]+\z/) && folder.join(".brain-sha256").file?

            FileUtils.rm_rf(folder)
            @log.call("pruned #{name}")
          end
          @versions.children.each { FileUtils.rm_rf(it) if it.basename.to_s.match?(/\A\.(unpack|replaced)\./) }
          prune_folders
        rescue SystemCallError => error
          @log.call("could not prune: #{error.message}")
        end

        def prune_folders
          refused = Job.refused_ids(@swap.update_dir)
          KEPT.each do |kind|
            folders = @swap.update_dir.glob("#{kind}-*").select(&:directory?).reject { refused.include?(it.basename.to_s.delete_prefix("#{kind}-")) }
            folders = folders.sort_by { [ it.mtime, it.basename.to_s ] }
            folders.reverse.drop(KEEP).each do |folder|
              FileUtils.rm_rf(folder)
              @log.call("pruned #{folder.basename}")
            end
          end
        end
    end
  end
end
