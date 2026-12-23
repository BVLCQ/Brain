# frozen_string_literal: true

require "pathname"

module Brain
  module Updater
    module Restore
      # The moves of the owner's files into Brain, and their undoes, as the program sees them from outside: each holds a lock, a
      # file in the originals' own corner, from before it touches his file until it has ended (Original::MoveLock). One that
      # Brain's stop cuts leaves his file under a private name that only today's Brain can explain to him, so none is cut for a
      # restore. A lock is only looked at here, never taken: whoever wants it next finds it free.
      class Moves
        LOCKS = "files/.entrada/travas"

        def initialize(data_dir)
          @folder = Pathname(data_dir).join(LOCKS)
        end

        def under_way? = locks.any? { held?(it) }

        # The locks nobody holds: a dead one's, by its name and time. One more than before, once Brain is stopped, is a move the
        # stop cut.
        def left
          locks.reject { held?(it) }.filter_map { |file| [ file.basename.to_s, file.mtime ] if file.file? }
        rescue Errno::ENOENT
          []
        end

        private
          def locks = @folder.glob("*")

          def held?(file)
            File.open(file, File::RDONLY) { !it.flock(File::LOCK_SH | File::LOCK_NB) }
          rescue Errno::ENOENT
            false
          end
      end
    end
  end
end
