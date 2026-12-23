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

        # The first half, from its first step until the program has taken the job over (Backup::Restore::Preparation), under a
        # lock of its own: the system drops it when the process dies, so it says whether one is alive, however long it has been
        # quiet. Nobody else holds it for longer than a look, so it is waited for.
        def preparing(&) = with_preparation(File::LOCK_EX, &)

        # What closes an abandoned one, only while no first half is at work; nil when one is.
        def unless_preparing(&) = with_preparation(File::LOCK_EX | File::LOCK_NB, &)

        # Dead when nobody holds its lock, and never for having been quiet. One that waits for its first step holds none yet: it
        # goes by the process that asked for it.
        def alive?(job = read, from_boot: false)
          return super unless job && job["status"] == "running" && job["preparing"] && !job["updater"]

          preparing?
        end

        def running?(**) = alive?

        private
          def preparation_path = path.dirname.join("preparation.lock")

          def with_preparation(how)
            preparation_path.dirname.mkpath
            File.open(preparation_path, File::RDWR | File::CREAT, 0o600) { |file| yield if file.flock(how) }
          end

          def preparing?
            File.open(preparation_path, File::RDONLY) { !it.flock(File::LOCK_SH | File::LOCK_NB) }
          rescue SystemCallError
            false
          end
      end
    end
  end
end
