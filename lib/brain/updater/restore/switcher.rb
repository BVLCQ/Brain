# frozen_string_literal: true

require_relative "../applier"
require_relative "job"
require_relative "leftovers"
require_relative "moves"
require_relative "swap"

module Brain
  module Updater
    module Restore
      # The switch of a restore (spec/06 §6), on a new data folder already made, migrated and proved beside the live one. It is
      # the updater's program with another cargo (Updater::Applier): the same lock for as long as it lives, the same journal,
      # and the same ways out when something does not hold.
      #
      # 1. Judge the new data folder, wait for the owner's files that are on their way into Brain or back (Moves), and stop Brain
      #    only then. A move the stop cut all the same gives the restore up: today's Brain starts again, and Saúde names the file.
      # 2. Prove that no connection is left, in any process. Puma's end is no proof: Solid Queue runs in processes of its own,
      #    forked from it, which may outlive it for a moment. SQLite is asked instead (`quiet`, Snapshot.quiet): a database
      #    leaves WAL only for whoever has it alone. It folds its log in and takes its side files away itself, so nothing here
      #    names, reads or copies one. A connection that never closes gives the restore up, with nothing moved.
      # 3. Flush, then the databases and the files change places by renames, journaled before and after each.
      # 4. Start Brain and judge it: it answers, it is this version, and its Core is sound. If not, everything goes back by
      #    renames and today's Brain starts again as it was.
      class Switcher < Updater::Applier
        QUIET_TIMEOUT = 30
        # How long a move of the owner's files into Brain is waited for: each file is read whole before it leaves its place.
        MOVES_TIMEOUT = 60

        def initialize(quiet: ->(folder) { Snapshot.quiet(folder) }, quiet_timeout: QUIET_TIMEOUT, **)
          super(**)
          @quiet, @quiet_timeout = quiet, quiet_timeout
          @update = Updater::Job.new(@instance.data_dir.join("update"))
          @moves = Moves.new(@instance.data_dir)
        end

        def call
          super
        ensure
          @update.release
        end

        private
          def swap_for(state) = Swap.for(state, data_dir: @instance.data_dir, app_dir: @instance.app_dir, durable: @durable)

          def preflight
            raise Failure.new(:not_owner, "the plan does not say the owner asked for it in person") unless Job.owner?(@job.read)

            super
            raise Failure.new(:package, "current is not #{@name}") unless @previous_target == "versions/#{@name}"

            raise Failure.new(:linked, "#{@swap.linked}/ is a link") if @swap.linked

            keep_updates_out
            judge_new_data
            wait_for_moves
          end

          def wait_for_moves
            deadline = @clock.call + MOVES_TIMEOUT
            while @moves.under_way?
              raise Failure.new(:moving, "a move is still under way after #{MOVES_TIMEOUT}s") if @clock.call >= deadline

              @sleeper.call(1)
            end
            @left = @moves.left
          end

          # One switch of live data at a time: an update under way or left to settle comes first, and none begins during this one.
          def keep_updates_out
            raise Failure.new(:updating, "an update is under way") if @update.running? || @update.unsettled?

            @update.hold!
          rescue Job::Busy
            raise Failure.new(:updating, "an updater is at work")
          end

          # Every database Brain has now is in the new folder too, or it would start on an empty one; each is sound, with no log
          # beside it.
          def judge_new_data
            missing = databases(@swap.storage) - databases(@swap.staged)
            raise Failure.new(:new_data, "the new folder has no #{missing.join(", ")}") if missing.any?

            @settle.call(@swap.staged)
          rescue Failure
            raise
          rescue StandardError => error
            raise Failure.new(:new_data, "#{error.class}: #{error.message}")
          end

          def databases(folder) = folder.children(false).map(&:to_s).grep(Snapshot::MAIN).sort

          def run
            stop
            alone
            switch
            start
            health
          end

          # Its reason is not `stop`: Brain was stopped, so giving up starts it again.
          def alone
            deadline = @clock.call + @quiet_timeout
            until @quiet.call(@swap.storage)
              raise Failure.new(:in_use, "a process still has a database open after #{@quiet_timeout}s") if @clock.call >= deadline

              @sleeper.call(1)
            end
            raise Failure.new(:moving, "stopping Brain cut a move") if (@moves.left - @left).any?

            # Until when it was the owner's Brain: nothing is written on it any more.
            @left_at = Time.now.utc.iso8601(3)
            @job.update { it["left_at"] = @left_at }
          end

          def switch
            step(:switch) do
              @durable.tree(@swap.staging_root)
              @swap.open_kept!("until" => @left_at, "core" => @job.read.dig("plan", "core"))
              @live = true
              @job.journal!("staged")
              @swap.exchange!("storage")
              @job.journal!("storage_swapped")
              @swap.exchange!("files")
              @job.journal!("current_swapped")
            end
          end

          # The copy of today's Brain made before the switch, by its name.
          def backup_name = @job.read&.dig("plan", "safety")

          def abandon(error)
            safely("close the kept folder") { @swap.close_kept! || true }
            super
          end

          def prune
            @swap.retire!
            Leftovers.new(@swap.update_dir).sweep
          rescue SystemCallError, Swap::Unresolvable => error
            @log.call("could not tidy up: #{error.message}")
          end
      end
    end
  end
end
