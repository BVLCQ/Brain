# frozen_string_literal: true

require "rbconfig"

module Brain
  module NativeExtensions
    # Bounds a start that loads native code (issue 288, ADR-0010's amendment): from the first `require` until the start is done
    # (`booted!`), LIMIT seconds. One that is not done by then is hung in an extension's code, and this process starts again in its own place, by `exec`: the
    # same command, folder, environment and descriptors it began with. The crash marks are on the disk already, so that start leaves the
    # extensions out and comes up on the Core alone, and HUNG in its environment has it say that they never finished.
    #
    # A thread does it, beside a `sleep`, a wait or a loop of Ruby's, however tight: a loop only makes it wait its turn for Ruby's lock at each
    # tick, so it counts the time that passed and not its ticks. Code in C that never gives the lock back stops every thread, this one too. So it
    # writes down a pipe at each tick, and a small process beside this one (deadline.rb) that hears nothing for GRACE seconds kills it. The service
    # manager then starts Brain again, as after any death, and the crash marks do the rest; in a terminal, the command ends.
    #
    # A laptop closed during a start is not a hang: whatever passed between two ticks, no more than LONGEST_TICK of it counts, and the process
    # beside counts the times it waited, not the clock.
    class Watchdog
      # Real starts took 3 s from the first `require`, 14 s with cold caches, and 68 s with cold caches and the system holding the process back on a
      # busy Mac. A hang still ends within the 120 s that `brain open` waits.
      LIMIT = 90
      GRACE = 10
      # A tick is of 1 s, and of 1.1 to 1.5 s beside a few threads that never rest.
      LONGEST_TICK = 5
      # For a start by hand and for the tests: the installed service keeps LIMIT (spec/11 §8).
      LIMIT_VARIABLE = "BRAIN_NATIVE_START_LIMIT"
      HUNG = "BRAIN_NATIVE_HUNG"
      DEADLINE = File.expand_path("deadline.rb", __dir__)

      def self.limit = ENV[LIMIT_VARIABLE].to_s[/\A[1-9]\d{0,3}\z/]&.to_i || LIMIT

      # What this process was started with is read now, before any code of an extension's can change it.
      def initialize(limit: self.class.limit, grace: GRACE)
        @limit, @grace = limit, grace
        @environment = ENV.to_h.merge(HUNG => "1")
        @command = [ RbConfig.ruby, File.expand_path($PROGRAM_NAME), "server", *ARGV ].map(&:dup)
        @folder = Dir.pwd
      end

      def start
        @thread = Thread.new { wait }
        beside, @line = IO.pipe
        @beside = Process.detach(Process.spawn({}, RbConfig.ruby, "--disable=gems", DEADLINE, Process.pid.to_s, @grace.to_s,
          unsetenv_others: true, close_others: true, pgroup: true, in: beside, out: File::NULL))
        self
      rescue SystemCallError => error
        warn "brain: a native extension that hangs in C would not be ended in this start (#{error.class})"
        self
      ensure
        beside&.close
      end

      # The start is done, or is given up: neither of the two acts any more.
      def stop
        @thread&.kill unless @thread == Thread.current
        # A word, and not the end of the line alone: a process the extension left running may hold the other end.
        @line&.write(".")
        @line&.close
        @beside&.join(1)
      rescue SystemCallError, IOError
        nil # it is gone already
      end

      private
        def wait
          awake, last = 0, clock
          while awake < @limit
            sleep 1
            now = clock
            awake += [ now - last, LONGEST_TICK ].min
            last = now
            beat
          end
          again
        end

        # Nobody at the other end is no reason to end a start.
        def beat
          @line&.write_nonblock("+", exception: false)
        rescue SystemCallError, IOError
          nil
        end

        def again
          warn "brain: the start did not finish in #{@limit} s with the native extensions; starting again on the Core alone"
          stop
          exec(@environment, *@command, chdir: @folder, unsetenv_others: true, close_others: false)
        rescue SystemCallError => error
          warn "brain: could not start again (#{error.class})"
          exit!(1)
        end

        def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
