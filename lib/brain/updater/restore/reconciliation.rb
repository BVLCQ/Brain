# frozen_string_literal: true

require_relative "../reconciliation"
require_relative "job"
require_relative "swap"

module Brain
  module Updater
    module Restore
      # What a restore's switch that was cut short leaves to settle, at Brain's next start and before any database opens
      # (spec/06 §6): the updater's own settling (Updater::Reconciliation) on the restore's folders.
      #
      # - cut before anything moved: today's Brain, untouched, and the new data folder set aside;
      # - cut between the first rename and the last: back to today's Brain, by renames;
      # - cut after the last: the restored Brain, whole. What is written on it is never moved aside afterwards.
      class Reconciliation < Updater::Reconciliation
        # And one no program took over that has been quiet for Job::STALE_AFTER, though the process it ran in lives: its last word
        # could not be written, and until it is closed no file of the owner's may move.
        def close_untouched
          state = @job.read
          return super unless state && state["status"] == "running" && !state["updater"] && !@job.running?

          settling(state) { discard(it, swap_for(it)) }
        end

        private
          def open_job(boot) = Job.new(@data_dir.join(Job::DIRECTORY), boot:, durable: @durable)

          def swap_for(state) = Swap.for(state, data_dir: @data_dir, app_dir: @app_dir, durable: @durable)

          def backup_name(state) = state.dig("plan", "safety")
      end
    end
  end
end
