# frozen_string_literal: true

require "fileutils"
require "pathname"
require_relative "job"
require_relative "swap"

module Brain
  module Updater
    module Restore
      # What finished restores leave in `<data>/restore/` that nobody needs: the shell of a new data folder that went live, one
      # that never did, and a kept folder whose files already went back to being live. Swept only once a switch has ended well,
      # by whoever holds its lock. Never a whole kept folder, which is the owner's to let go, never a failed one, which may
      # hold what he wrote on it, and nothing at all while a switch ended refused, as its folders are his to look at.
      class Leftovers
        def initialize(directory)
          @directory = Pathname(directory)
        end

        def sweep
          return if Job.refused_ids(@directory).any?

          (folders("staging") + folders("discarded") + folders("kept").reject { whole?(it) }).each { FileUtils.rm_rf(it) }
        end

        private
          def folders(kind) = @directory.glob("#{kind}-*").select { it.directory? && !it.symlink? }

          def whole?(folder) = Swap::PLACES.all? { folder.join(it).directory? }
      end
    end
  end
end
