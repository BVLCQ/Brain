# frozen_string_literal: true

require_relative "../job"

module Brain
  module Updater
    module Restore
      # The job of a restore's switch, or of the way back from one (spec/06 §6): the updater's own job, journal and lock
      # (Updater::Job) in `<data>/restore/`, with its own steps. The journal's names are the updater's: `storage_swapped`
      # once the databases changed places, `current_swapped` once the files did too. Between the two, a start goes back.
      #
      # The plan: `by`, the owner in person who asked for it (Backup::InPerson); `version` and `name`, the release that runs now and goes on running; `files_from`, the kept folder whose
      # files go live again (a way back); `safety`, the name of the copy made of today's Brain.
      class Job < Updater::Job
        DIRECTORY = "restore"
        # The first four run beside the Brain that works (Backup::Restore::Preparation), the others in the detached program.
        STEPS = %w[ check safety build migrate stop switch start health ].freeze

        # Whether the plan says the owner started it, in person: whoever acts on one asks.
        def self.owner?(state) = state&.dig("plan", "by").then { it.is_a?(Hash) && it["presence"] == "owner" && it["via"] == "ui" }

        def lock_path = path.dirname.join("restorer.lock")

        def steps = STEPS
      end
    end
  end
end
