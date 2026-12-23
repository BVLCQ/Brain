# frozen_string_literal: true

require "pathname"

module Brain
  module Updater
    module Restore
      # The moves of the owner's files into Brain, and their undoes, as the program sees them from outside: each holds a lock, a
      # file in the originals' own corner, from before it touches his file until it has ended (Original::MoveLock). One that
      # Brain's stop cuts leaves his file under a private name that only today's Brain can explain to him, so none is cut for a
      # restore, and no other begins while there is one (Original::MoveLock.take_to_move). A lock is only looked at here, never taken: whoever wants it next finds it free.
      class Moves
        LOCKS = "files/.entrada/travas"
        # How long they are waited for: each file is read whole before it leaves its place.
        TIMEOUT = 60

        def initialize(data_dir)
          @folder = Pathname(data_dir).join(LOCKS)
        end

        def under_way? = locks.any? { held?(it) }

        # Whether they all ended in time.
        def wait(timeout: TIMEOUT, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, sleeper: ->(seconds) { sleep(seconds) })
          deadline = clock.call + timeout
          while under_way?
            return false if clock.call >= deadline

            sleeper.call(1)
          end
          true
        end

        # The locks nobody holds, by their names and times: each is of a move that died. One more than there was is a move that
        # died since.
        def left
          locks.reject { held?(it) }.filter_map do |file|
            stat = file.stat
            [ file.basename.to_s, stat.mtime.to_i * 1_000_000_000 + stat.mtime.nsec ]
          rescue Errno::ENOENT
            nil
          end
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
