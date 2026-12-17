# frozen_string_literal: true

require "rbconfig"
require_relative "../updater/job"

module Brain
  module Launcher
    # The installed Brain's login service, as the icon sees it (spec/08 §3 step 1): started when it is not answering,
    # through the service manager the installer registered it with, or detached where there is none (a container, WSL2
    # without systemd), with the environment the installer recorded and nothing of the caller's (ADR-0008 P8-02
    # Amendment, items 4 and 7).
    class Service
      # `up` answers whether /up responds on the instance's port; the CLI passes it in, since the library opens no
      # connection of its own (spec/01 §7).
      def initialize(instance, runner:, up:, job: nil, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, sleeper: ->(seconds) { sleep(seconds) })
        @instance = instance
        @job = job || Updater::Job.new(instance.data_dir.join("update"))
        @runner = runner
        @up = up
        @clock = clock
        @sleeper = sleeper
      end

      def up? = @up.call

      # An update is switching Brain's versions right now: it stops and starts the service itself, so nobody else may.
      def updating? = @job.running?

      # An updater that still holds its lock but has been quiet for long (#270): Brain stays closed until it ends.
      def wedged_update? = @job.wedged?

      # The update that stopped Brain from opening, as its job says, or nil: it ended with a switch that renames could not
      # settle (spec/08 §5), and Brain stays closed until the owner has looked at the folders.
      def refusal
        job = @job.read
        job if job && job["status"] == "failed" && job["rollback"] == "incomplete" && !job["settled"]
      end

      # true once /up answers, starting the service first when it does not; false when it never answers in `timeout`, and
      # while an update runs: a Brain started then would open the databases the update is migrating (spec/08 §5).
      def ensure_running(timeout:)
        up? || (!updating? && start && wait_up(timeout))
      end

      # Stops the service as script/install's stop_brain does: through the service manager, then a Brain that runs without
      # one, by the pid it recorded (a stale file naming another program is left alone). true once nothing of it is
      # left, or when nothing was running; false when it still runs after `timeout` seconds.
      def stop(timeout: 20)
        case manager
        when :launchd then @runner.run("launchctl", "bootout", "#{domain}/#{Instance::LABEL}", timeout: 30) if @runner.run("launchctl", "print", "#{domain}/#{Instance::LABEL}").ok?
        when :systemd then @runner.run("systemctl", "--user", "stop", "#{Instance::LABEL}.service", timeout: 30) if @instance.systemd_unit.file?
        end
        stop_pid(timeout)
      end

      def start
        case manager
        when :launchd then start_launchd
        when :systemd then start_systemd
        else start_detached
        end
      end

      # Starts the service so that what runs is the one `current` names now, whatever was running: the updater's way to
      # start the new version. A plain start leaves a Puma that is already up, and that one is the old code.
      def restart
        case manager
        when :launchd then restart_launchd
        when :systemd then restart_systemd
        else stop_pid(20) && start_detached
        end
      end

      def manager
        if @instance.macos?
          :launchd if @runner.run("launchctl", "print", domain).ok?
        else
          :systemd if @runner.run("systemctl", "--user", "show-environment").ok?
        end
      end

      # The service's own environment, as the installer recorded it; nil when there is none to trust.
      def environment
        path = @instance.service_env_path
        if path.file? && path.stat.mode.nobits?(0o077)
          path.readlines(chomp: true).filter_map { |line| line.split("=", 2) if line.match?(/\A[A-Z_][A-Z0-9_]*=/) }.to_h
        end
      rescue SystemCallError
        nil
      end

      private
        def domain = "gui/#{Process.uid}"

        # Loaded but stopped (it exited, or it was killed): kickstart. Not loaded (booted out): bootstrap the agent.
        def start_launchd
          if @runner.run("launchctl", "print", "#{domain}/#{Instance::LABEL}").ok?
            @runner.run("launchctl", "kickstart", "#{domain}/#{Instance::LABEL}").ok?
          elsif @instance.launchd_plist.file?
            @runner.run("launchctl", "bootstrap", domain, @instance.launchd_plist).ok?
          else
            start_detached
          end
        end

        # `kickstart -k` kills the running instance first; a service that is not loaded is bootstrapped.
        def restart_launchd
          if @runner.run("launchctl", "print", "#{domain}/#{Instance::LABEL}").ok?
            @runner.run("launchctl", "kickstart", "-k", "#{domain}/#{Instance::LABEL}").ok?
          else
            start_launchd
          end
        end

        def restart_systemd
          if @instance.systemd_unit.file?
            @runner.run("systemctl", "--user", "restart", "#{Instance::LABEL}.service", timeout: 30).ok?
          else
            stop_pid(20) && start_detached
          end
        end

        def start_systemd
          if @instance.systemd_unit.file?
            @runner.run("systemctl", "--user", "start", "#{Instance::LABEL}.service", timeout: 30).ok?
          else
            start_detached
          end
        end

        # As script/install's start_detached: `env -i` in effect, the recorded environment and HOME only.
        def start_detached
          if (environment = self.environment) && @instance.current_dir.join("bin/rails").file?
            @runner.spawn_detached(RbConfig.ruby, "bin/rails", "server", env: environment.merge("HOME" => @instance.home.to_s),
              unsetenv_others: true, chdir: @instance.current_dir, log: @instance.log_file)
          else
            false
          end
        end

        # The pid Puma wrote (PIDFILE in service.env): a Brain running with no service manager, or one still shutting down.
        def stop_pid(timeout)
          pid = recorded_pid or return true
          Process.kill("TERM", pid)
          deadline = @clock.call + timeout
          while alive?(pid)
            return false if @clock.call >= deadline

            @sleeper.call(0.5)
          end
          true
        rescue Errno::ESRCH
          true
        end

        def recorded_pid
          pid = Integer(@instance.data_dir.join("tmp/server.pid").read.strip, 10)
          pid if pid.positive? && alive?(pid) && brain_process?(pid)
        rescue SystemCallError, ArgumentError
          nil
        end

        # Signalable and not a zombie, as script/install's process_running. kill(0) also answers for a process that exited
        # and that its parent has not reaped: a Brain started detached where nothing reaps it (a container with no init,
        # issue #277) stays a zombie after TERM. A zombie holds no file, lock or port, so it has stopped.
        def alive?(pid)
          Process.kill(0, pid)
          !zombie?(pid)
        rescue Errno::ESRCH
          false
        rescue Errno::EPERM
          true
        end

        # /proc first, read as a file; else ps, as an argument list through the runner, bounded by its deadline.
        def zombie?(pid)
          status = "/proc/#{pid}/status"
          state = File.readable?(status) ? File.read(status)[/^State:\s*(\S)/, 1] : @runner.run("ps", "-o", "stat=", "-p", pid.to_s, timeout: 3).out.strip[0]
          state == "Z"
        rescue SystemCallError
          false
        end

        # Only a Puma or Rails process is Brain's: a stale pid file may name another program now.
        def brain_process?(pid)
          @runner.run("ps", "-p", pid.to_s, "-o", "command=").out.match?(/puma|rails/)
        end

        def wait_up(timeout)
          deadline = @clock.call + timeout
          until up?
            return false if @clock.call >= deadline

            @sleeper.call(1)
          end
          true
        end
    end
  end
end
