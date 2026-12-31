# frozen_string_literal: true

require "pathname"
require_relative "job"
require_relative "service_files"
require_relative "swap"

module Brain
  module Updater
    # What an update that was cut short leaves to settle (spec/08 §5). It only ever renames: it never copies a database,
    # never deletes one, and never puts a backup back. The journal says how far the switch got, the folders say what
    # really moved, and both are read before anything is done.
    #
    # Brain settles it at its next start, in Puma's config before any database is opened (as the #218 relocation does),
    # when the updater is gone: it no longer holds `updater.lock` (the system drops it when the process dies, and a reboot
    # with it). Before an updater took the job over, gone means another boot, or a pid that is gone or is this very process
    # (a recycled one).
    #
    # - cut short before `staged`, or at `staged` before anything moved: live storage was never touched; the staging folder
    #   is set aside and the job ends `failed` (interrupted, nothing changed);
    # - `staged` or `storage_swapped`, with something moved: back by renames (storage/ aside in failed-<id>/, the kept
    #   storage back, `current` back), and the job ends `rolled_back`. `rolling_back` is written before the first of those
    #   renames, so a start cut short inside them goes on with the way back;
    # - `rolling_back` (the updater, or this, was going back): back by the same renames, which see from the folders what is
    #   left to do, and the job ends `rolled_back`;
    # - `current_swapped` or `started`, with the folders as the forward renames left them: the new code and the migrated
    #   storage agree, so it goes forward: nothing moves, and the running app closes the job as done when it is that
    #   version and sound (`complete_forward`);
    # - when the folders do not allow any of this (one is missing): nothing is changed further, the job ends `failed` with
    #   rollback `incomplete` and Brain does not start until the owner has looked. That is a clean exit, not a crash, so
    #   the service manager does not start it again and again.
    #
    # The files that start Brain go the same way as the version (ServiceFiles), and one the disk still owes from an update that ended is
    # tried again at each start. The service manager reads them at the next time it loads the service, not in the middle of this start.
    #
    # While the updater is alive and has stopped Brain to copy, swap or go back (no journal yet, `staged`,
    # `storage_swapped`, `rolling_back`), a Brain that starts opens nothing and waits. The updater ends those states before
    # it starts a Brain itself. Plain Ruby, no Rails.
    class Reconciliation
      Result = Data.define(:action) do
        # What was done, or why nothing: :none, :waiting, :discarded, :rolled_back, :forward, :refused, or :retry (the disk
        # refused a rename or a write now; the next start tries again).
        def changed? = %i[ discarded rolled_back forward ].include?(action)
      end

      # The states in which an updater that lives has Brain stopped and its storage in hand (it journals `rolling_back` only
      # once the new version is stopped).
      WAITING = [ nil, "staged", "storage_swapped", Job::ROLLING_BACK ].freeze

      # What settling judged a job by, read again under the lock: a job that moved in between is not settled.
      JUDGED = %w[ id status journal updater ].freeze

      def initialize(data_dir:, app_dir:, log: ->(_line) { }, durable: Durable.new, boot: -> { Boot.id })
        @data_dir = Pathname(data_dir)
        @app_dir = Pathname(app_dir)
        @log = log
        @durable = durable
        @job = open_job(boot)
      end

      attr_reader :job

      # Settles what is left of an update at a Brain's start.
      def call
        state = @job.read
        return Result.new(:none) unless state
        return Result.new(:refused) if refused?(state)
        return pay_service_files(state) unless state["status"] == "running"

        if @job.alive?(state, from_boot: true)
          # Before the updater takes the job over, the app downloads and unpacks: nothing of storage/ is in hand.
          return Result.new(state["updater"] && WAITING.include?(state["journal"]) ? :waiting : :none)
        end

        settling(state) { settle(it) }
      end

      # A refusal stands until the owner has looked at the folders and set the job's file aside.
      def refused?(state = @job.read)
        !!state && state["status"] == "failed" && state["rollback"] == "incomplete" && !state["settled"]
      end

      # The app's side: an update cut short before it went live changes nothing in the data, so a Brain that is running
      # can close it, under the updater's lock like any settling.
      def close_untouched
        state = @job.read
        return unless state && state["status"] == "running" && state["journal"].nil? && !@job.alive?(state)

        settling(state) { discard(it, swap_for(it)) if it["journal"].nil? }
      end

      # The app's side of rule 5: the updater is gone, the new version is the one serving (`version` is its own) and
      # sound, so the job is done. Writes made on the new version are never rolled back. A job the updater judged failed
      # and left open (`failure`: the new version would not stop) closes the same way once this Brain is sound, and keeps
      # the updater's judgement, which Atualização tells beside the outcome (#270); while it is not sound, Saúde says so.
      def complete_forward(version:, healthy:)
        state = @job.read
        return false unless state && state["status"] == "running" && %w[ current_swapped started ].include?(state["journal"])
        return false unless state.dig("plan", "version") == version && !@job.alive?(state) && healthy.call
        return false unless swap_for(state).forward_consistent?(state.dig("plan", "name"))

        @job.complete
        true
      end

      private
        def open_job(boot) = Job.new(@data_dir.join("update"), boot:, durable: @durable)

        def service_files(state)
          ServiceFiles.new(job: @job, update_dir: @job.path.dirname, id: state.fetch("id"), durable: @durable, log: @log)
        end

        # Never in the way of the start, whatever comes of it: the updater may still hold the lock as it starts the old version.
        # The text goes in only under the version it belongs to: another may have been installed by hand since.
        def pay_service_files(state)
          if (owed = state.dig("service_files", "owed"))
            whose = owed == "new" ? "versions/#{state.dig("plan", "name")}" : state["previous_target"]
            settling(state) { |job| service_files(job).settle(swap_for(job).current_target == whose ? owed : nil) }
          end
          Result.new(:none)
        rescue SystemCallError => error
          @log.call("could not note what became of the login service's file: #{error.message}")
          Result.new(:none)
        end

        def swap_for(state) = Swap.new(data_dir: @data_dir, app_dir: @app_dir, id: state.fetch("id"), durable: @durable)

        # Settling holds `updater.lock`, taken without waiting, as the updater holds it for its whole life (#270): an updater
        # that comes to adopt the job meanwhile gets Busy and writes nothing, and one that holds it already makes this wait.
        # It is taken only once the job was judged abandoned, since alive? probes the same lock from another descriptor and
        # would see this one; the job is read again under it, and a job that moved since is not this one's to settle. The
        # lock is let go before Puma goes on, or every later job would look alive.
        def settling(judged)
          @job.hold!
          current = @job.read
          return Result.new(:waiting) unless current && current.values_at(*JUDGED) == judged.values_at(*JUDGED)

          yield current
        rescue Job::Busy
          Result.new(:waiting)
        ensure
          @job.release
        end

        def settle(state)
          swap = swap_for(state)
          case state["journal"]
          when nil then discard(state, swap)
          when "staged", "storage_swapped" then swap.touched?(state["previous_target"]) ? roll_back(state, swap) : discard(state, swap)
          when Job::ROLLING_BACK then roll_back(state, swap)
          when "current_swapped", "started" then go_forward(state, swap)
          else Result.new(:none)
          end
        rescue Swap::Unresolvable => error
          @log.call("interrupted update cannot be settled by renames: #{error.message}")
          @job.finish(:failed, reason: :interrupted, rollback: "incomplete", journal: "refused", refused: error.shape)
          Result.new(:refused)
        rescue SystemCallError => error
          # A disk that refuses a rename or a write now may take it at the next start: nothing is refused for it, and the
          # journal stays as it stands (#270).
          @log.call("could not settle the interrupted update now: #{error.class}: #{error.message}")
          Result.new(:retry)
        end

        def discard(state, swap)
          # Brain would open an empty database in place of a missing storage: that is not something to start on.
          raise Swap::Unresolvable.new(:no_storage, "#{swap.storage} is not there") unless swap.storage.directory?

          service_files(state).settle("old")
          swap.set_staging_aside!
          @job.finish(:failed, reason: :interrupted, rollback: "none", journal: "discarded")
          Result.new(:discarded)
        end

        # `rolling_back` is written and flushed before the first rename, so a start cut short in the middle goes on with
        # the way back (back! sees from the folders what is left).
        def roll_back(state, swap)
          @job.journal!(Job::ROLLING_BACK) unless state["journal"] == Job::ROLLING_BACK
          service_files(state).settle("old")
          swap.back!(state.fetch("previous_target"))
          @job.finish(:rolled_back, reason: state["failure"] || :interrupted, rollback: "done", journal: "rolled_back", backup: backup_name(state))
          Result.new(:rolled_back)
        end

        def go_forward(state, swap)
          raise Swap::Unresolvable.new(:mismatch, "the new version and its storage do not agree") unless swap.forward_consistent?(state.dig("plan", "name"))

          service_files(state).settle("new")
          @job.update { it["reconciled"] = "forward" }
          Result.new(:forward)
        end

        def backup_name(state) = "backup-#{state["id"]}"
    end
  end
end
