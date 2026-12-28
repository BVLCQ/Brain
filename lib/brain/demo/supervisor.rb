# frozen_string_literal: true

require_relative "environment"
require_relative "folder"
require_relative "leash"
require_relative "../updater/liveness"

module Brain
  module Demo
    # The whole life of one demo, in a process of its own (bin/brain-demo): it makes the bakery's Brain inside the demo's folder,
    # serves it on a free loopback port, watches it, and closes it at "Fechar e apagar", when its time is up, when it stops by
    # itself or when this process is told to end. Closing stops the demo's Brain and deletes the folder. Brain only starts this
    # and reads the folder, so a restart of the owner's Brain orphans nothing.
    #
    # It signals one thing: the group of the child it started and has not reaped yet, whose number the system therefore cannot
    # have given to anyone else. Plain Ruby; `up` and `port_free` come from the program, since no code of lib/ opens a connection.
    class Supervisor
      class Failed < StandardError; end

      LIFETIME = 4 * 60 * 60
      # Each step's Rails command, and the most seconds it gets.
      STEPS = { "keys" => "brain:install:credentials", "database" => "db:prepare", "content" => "demo:reset" }.freeze
      # The one more of a preview.
      PREVIEW = { "package" => "extensions:preview" }.freeze
      STEP_TIME = 300
      START_TIME = 120
      STOP_TIME = 15
      # Far from every port the owner's services and Brain's own use, and from the ones a system hands out.
      PORTS = (20_000..32_000)
      TRIES = 3
      POLL = 0.25
      # Seconds between two looks at whether the demo's Brain is still there: each one may start `ps`.
      LOOK = 5

      def initialize(folder, up:, port_free:, program:, lifetime: LIFETIME, clock: -> { Time.now })
        @folder, @up, @port_free, @program, @lifetime, @clock = folder, up, port_free, program, lifetime, clock
      end

      # Ends with the folder deleted, or, when the demo could not be made ready, with the step that failed written in it: the next
      # demo, or the next start of Brain, deletes that one.
      def call
        %w[ TERM INT HUP ].each { |signal| trap(signal) { @ending = true } }
        if prepared?
          begin
            watch
          ensure
            clear_away
          end
        else
          give_up
        end
      ensure
        stop
      end

      private
        def prepared?
          [ @folder.data, @folder.home, @folder.scratch ].each { it.mkdir(0o700) }
          Environment.lay_out_programs(@folder)
          (@folder.previewed ? { **STEPS, **PREVIEW } : STEPS).each { |step, task| run(step, task) }
          serve
          true
        rescue Failed, SystemCallError => error
          note error
          false
        end

        # It gives its room back before it says so: on a full disk there is none to write the word in. A word that still cannot be
        # written is read from what it said last (::Demo#state).
        def give_up
          stop
          attempt { @folder.make_room(holding: Folder::LOCK) }
          attempt { @folder.say(state: "failed", step: @step) }
        end

        # A folder that will not go is a leftover, for the next look: the demo itself had opened, and nothing of it failed.
        def clear_away
          attempt { @folder.ask_to_close }
          stop
          attempt { @folder.delete(holding: Folder::LOCK) }
        end

        def attempt
          yield
        rescue SystemCallError, Folder::InUse, Folder::Unproven => error
          note error
        end

        # In its log, which a full disk refuses too.
        def note(error)
          warn "brain-demo: #{error.class}: #{error.message}"
        rescue SystemCallError
          nil
        end

        def ending? = @ending || @folder.asked_to_close?

        def begin_step(name)
          @step = name
          @folder.say(state: "preparing", step: name)
        end

        def run(step, task)
          return if ending?

          begin_step(step)
          start(task)
          wait(STEP_TIME) { exited? || ending? }
          raise Failed, step unless stop.success? || ending?
        end

        # On the first free port the demo's Brain gets: another program may take one between the look and the start.
        def serve
          return if ending?

          begin_step("server")
          TRIES.times do
            port = free_port
            start("server", port:)
            answered = false
            wait(START_TIME) { exited? || ending? || (answered = @up.call(port)) }
            break if ending?
            return announce(port) if answered && !exited?

            stop
          end
          raise Failed, @step unless ending?
        end

        def free_port
          50.times { rand(PORTS).then { |port| return port if @port_free.call(port) } }
          raise Failed, @step
        end

        def announce(port)
          @ends_at = @clock.call + @lifetime
          @folder.say(state: "ready", port:, ends_at: @ends_at.to_i)
        end

        def watch
          looked = monotonic
          until ending? || @clock.call >= @ends_at
            sleep POLL
            next if monotonic - looked < LOOK

            looked = monotonic
            break if exited?
          end
        end

        # A Rails command in a group of its own, held by the leash, with the demo's lock and no other descriptor of ours.
        def start(*command, port: nil)
          lock = @folder.lock_for_brain
          leash, @leash = IO.pipe
          @child = Process.spawn(Environment.rails(@folder, port:), *@program, *command, unsetenv_others: true, close_others: true, pgroup: true,
            in: leash, out: [ @folder.log.to_s, File::WRONLY | File::CREAT | File::APPEND, 0o600 ], err: [ :child, :out ], Leash::LOCK_FD => lock)
        ensure
          [ leash, lock ].compact.each(&:close)
        end

        # Tells the group to end, kills what is left of it, and only then reaps the child, whose number is its own until that.
        # Answers how it ended.
        def stop
          return unless @child

          signal("TERM")
          wait(STOP_TIME) { exited? }
          signal("KILL")
          _, status = Process.wait2(@child)
          @child = nil
          @leash.close
          wait(STOP_TIME) { @folder.brain_gone? }
          status
        end

        def signal(name)
          Process.kill(name, -@child)
        rescue Errno::ESRCH, Errno::EPERM
          nil
        end

        # Whether the child ended, asked without reaping it.
        def exited? = Updater::Liveness.zombie?(@child)

        def wait(seconds)
          deadline = monotonic + seconds
          sleep POLL until yield || monotonic >= deadline
        end

        def monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
