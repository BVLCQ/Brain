# frozen_string_literal: true

require "fileutils"
require "pathname"
require_relative "job"
require_relative "swap"

module Brain
  module Updater
    module Restore
      # What restores left unfinished in `<data>/restore/`, by the names only this engine makes and with the id of a job of its
      # own: a new data folder that never went live, the shell of one that did, and what a switch set aside because nobody
      # needs it (Swap#set_staging_aside!, Swap#retire!). Swept by whoever holds the switch's lock or the backup's.
      #
      # Nothing else goes, whatever it looks like. Never a kept folder, which is the owner's to let go: one with a folder
      # missing, or that is a link, may still have the only copy of something. Never a failed one, which may hold what he wrote
      # on it. And nothing at all while a switch ended refused, as its folders are his to look at.
      class Leftovers
        MADE = /\A(?:staging|discarded)-\h{12}\z/

        def initialize(directory)
          @directory = Pathname(directory)
        end

        def sweep
          return if Job.refused_ids(@directory).any?

          @directory.glob("*").select { it.basename.to_s.match?(MADE) && it.directory? && !it.symlink? }.each { FileUtils.rm_rf(it) }
        end
      end
    end
  end
end
