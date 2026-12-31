# frozen_string_literal: true

require "rbconfig"
require_relative "../updater/job"
require_relative "../updater/restore/job"

module Brain
  module Launcher
    # The installed Brain's login service, as the icon sees it (spec/08 §3 step 1): started when it is not answering,
    # through the service manager the installer registered it with, or detached where there is none (a container, WSL2
    # without systemd), with the environment the installer recorded and nothing of the caller's (ADR-0008 P8-02
    # Amendment, items 4 and 7).
    #
    # A service the owner keeps from opening at login (LoginStart) still starts here, for this session, and his choice stays:
    # systemd starts a disabled unit as any other; launchd loads none that is disabled, so it is enabled for the start alone.
    #
    # Each data folder has a service name of its own, but one installed before #383 has the name every folder had
    # (Instance#label). Nothing here touches a service whose file names another data folder, or cannot be read, nor one of that
    # shared name that is loaded with its file gone: this Brain then starts and stops as one with no service.
    class Service
      # Seconds: a page holds the database while it asks, and other writers wait five.
      LOGIN_TIMEOUT = 3
      # Longer than the agent's own time to stop (ExitTimeOut, ServiceFiles).
      UNLOAD_TIMEOUT = 30

      # `up` answers whether /up responds on the instance's port; the CLI passes it in, since the library opens no
      # connection of its own (spec/01 §7).
      def initialize(instance, runner:, up:, job: nil, restore: nil, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, sleeper: ->(seconds) { sleep(seconds) })
        @instance = instance
        @jobs = { update: job || Updater::Job.new(instance.data_dir.join("update")),
          restore: restore || Updater::Restore::Job.new(instance.data_dir.join(Updater::Restore::Job::DIRECTORY)) }
        @runner = runner
        @up = up
        @clock = clock
        @sleeper = sleeper
      end

      def up? = @up.call

      # What is switching Brain's folders right now, `:update` or `:restore`, or nil: it stops and starts the service itself,
      # so nobody else may.
      def switching = @jobs.find { |_, job| job.running? }&.first
      def updating? = !switching.nil?

      # One that still holds its lock but has been quiet for long (#270): Brain stays closed until it ends.
      def wedged = @jobs.find { |_, job| job.wedged? }&.first
      def wedged_update? = !wedged.nil?

      # The switch that stopped Brain from opening, `[ :update or :restore, its job ]`, or nil: it ended with folders that
      # renames could not settle (spec/08 §5), and Brain stays closed until the owner has looked at them.
      def refusal
        @jobs.each do |what, held|
          job = held.read
          return [ what, job ] if job && job["status"] == "failed" && job["rollback"] == "incomplete" && !job["settled"]
        end
        nil
      end

      # true once /up answers, starting the service first when it does not; false when it never answers in `timeout`, and
      # while an update or a restore runs: a Brain started then would open the databases it is switching (spec/08 §5). One that
      # is starting already, by the window's address or another click, is waited for and not started twice.
      def ensure_running(timeout:)
        up? || (!updating? && alone { |mine| (!mine || start) && wait_up(timeout) })
      end

      # What the window's address does (StartLink): starts Brain and returns, once /up answers where nothing but this process
      # keeps a second start from being a second Brain. The block says, with the lock held, whether the address still stands:
      # Desinstalar takes it back first. true when Brain runs or is starting.
      def start_once(timeout:)
        up? || alone { |mine| !mine || (!updating? && yield && start && (!@detached || wait_up(timeout))) }
      end

      # One start at a time, and none while Desinstalar or script/install works (its hold_starts takes this lock too): yields
      # whether the lock is ours, waiting for it `wait` seconds at most. It goes with the process that holds it; where the disk
      # refuses the file or has no locks, nothing is held back.
      def alone(wait: 0)
        lock = start_lock
        deadline = @clock.call + wait
        until (mine = lock.nil? || take(lock)) || @clock.call >= deadline
          @sleeper.call(0.2)
        end
        yield mine ? true : false
      ensure
        lock&.close
      end

      # Stops the service as script/install's stop_brain does: through the service manager, then a Brain that runs without
      # one, by the pid it recorded (a stale file naming another program is left alone). true once nothing of it is
      # left, or when nothing was running; false when it still runs after `timeout` seconds, or when whose the service is
      # cannot be told: if it is this Brain's, launchd or systemd would bring back one stopped by its pid.
      def stop(timeout: 20)
        return false if unreadable?

        case own_manager
        when :launchd then @runner.run("launchctl", "bootout", service, timeout: 30) if @runner.run("launchctl", "print", service).ok?
        when :systemd then @runner.run("systemctl", "--user", "stop", service, timeout: 30) if @instance.systemd_unit.file?
        end
        stop_recorded(timeout:)
      end

      # Stops the Brain the pid file names, Puma's own (PIDFILE in service.env): one running with no service manager, or
      # one still shutting down. Only a pid that is Brain's Puma or Rails is signalled (a stale file may name another
      # program now), and the stop waits until it has stopped, a zombie counting as stopped (Updater::Liveness). true once
      # nothing of it is left, or when nothing was running; false when it still runs after `timeout` seconds.
      def stop_recorded(timeout: 20)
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

      def start
        case own_manager
        when :launchd then holding_login_choice { start_launchd }
        when :systemd then start_systemd
        else start_detached
        end
      end

      # Starts the service so that what runs is the one `current` names now, whatever was running: the updater's way to
      # start the new version. A plain start leaves a Puma that is already up, and that one is the old code.
      def restart
        return false if unreadable?

        case own_manager
        when :launchd then holding_login_choice { restart_launchd }
        when :systemd then restart_systemd
        else stop_recorded && start_detached
        end
      end

      # Whether a service manager is there and whose service it has cannot be told: nothing stops or restarts it.
      def unreadable? = (@instance.login_service == :unreadable && !manager.nil?) || untold?

      # Whether the service of the shared name is loaded with its file gone, for a folder installed before it had a name of its own:
      # it may be this Brain's or another's. Installing again gives this folder its name.
      def untold?
        return false unless nameless? && @instance.service_env_path.exist?

        if @instance.macos?
          @runner.run("launchctl", "print", service).ok?
        else
          @runner.run("systemctl", "--user", "is-active", "--quiet", service).ok?
        end
      end

      # Whether the system opens this Brain's service at the next login; nil when it does not say, or the service is not ours.
      def opens_at_login?
        return unless ours?

        case manager
        when :launchd
          listed = @runner.run("launchctl", "print-disabled", domain, timeout: LOGIN_TIMEOUT)
          !listed.out.match?(/"#{Regexp.escape(@instance.label)}" => (disabled|true)\b/) if listed.ok?
        when :systemd
          state = @runner.run("systemctl", "--user", "is-enabled", service, timeout: LOGIN_TIMEOUT).out.strip
          state == "enabled" unless state.empty?
        end
      end

      # The one place that writes a login state, and only our own service's: true once the system took it. A command that
      # failed or did not answer in time may have done it all the same, so the system is asked before saying it did not.
      def open_at_login(on)
        return false unless ours?

        verb = on ? "enable" : "disable"
        taken = case manager
        when :launchd then @runner.run("launchctl", verb, service, timeout: LOGIN_TIMEOUT)
        when :systemd then @runner.run("systemctl", "--user", verb, service, timeout: LOGIN_TIMEOUT)
        end
        !taken.nil? && (taken.ok? || opens_at_login? == on)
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

        def service = @instance.macos? ? "#{domain}/#{@instance.label}" : "#{@instance.label}.service"

        def ours? = @instance.login_service == :ours

        # No file, and no name but the one every folder had: nothing there is known to be this Brain's.
        def nameless? = @instance.login_service == :none && @instance.shared_label?

        # The manager, unless the service of that name is another folder's or whose it is cannot be told. One of this folder's own
        # name with no file at all is started or stopped if it is loaded, and its login state never written.
        def own_manager
          manager unless %i[ other unreadable ].include?(@instance.login_service) || nameless?
        end

        # Enabled before every start, whatever the file says: a change cut in the middle may have left it off. Off again after
        # it when that is his choice, or, when the choice cannot be read, when that is how it was. With neither to go by, the
        # login is left as it is.
        def holding_login_choice
          return yield unless ours?

          choice = @instance.login_choice
          opens = choice ? choice == :on : opens_at_login?
          return yield if opens.nil?

          open_at_login(true)
          begin
            yield
          ensure
            note_refused_off if !opens && !open_at_login(false)
          end
        end

        def note_refused_off
          File.open(@instance.log_file, "a", 0o600) { it.puts "#{Time.now.utc.strftime("%Y-%m-%dT%H:%M:%SZ")} brain: the system refused to keep Brain from opening at login" }
        rescue SystemCallError
          nil
        end

        # Loaded but stopped (it exited, or it was killed): kickstart. Not loaded (booted out): bootstrap the agent.
        def start_launchd
          if @runner.run("launchctl", "print", service).ok?
            @runner.run("launchctl", "kickstart", service).ok?
          elsif @instance.launchd_plist.file?
            @runner.run("launchctl", "bootstrap", domain, @instance.launchd_plist).ok?
          else
            start_detached
          end
        end

        # launchd goes on with the definition it read when it loaded the agent: `kickstart -k` ends what runs and starts that same one,
        # whatever the file says by now. So the agent is taken out and loaded again, which reads the file. One with no file left, or
        # that launchd does not let go of, is at least started again.
        def restart_launchd
          if !loaded? || (@instance.launchd_plist.file? && unload)
            start_launchd
          else
            @runner.run("launchctl", "kickstart", "-k", service).ok?
          end
        end

        def loaded? = @runner.run("launchctl", "print", service).ok?

        # `bootout` may answer before the agent is gone, and one still there is not loaded again.
        def unload
          @runner.run("launchctl", "bootout", service, timeout: UNLOAD_TIMEOUT)
          deadline = @clock.call + UNLOAD_TIMEOUT
          while loaded?
            return false if @clock.call >= deadline

            @sleeper.call(0.5)
          end
          true
        end

        def restart_systemd
          if @instance.systemd_unit.file?
            reread_units
            @runner.run("systemctl", "--user", "restart", service, timeout: 30).ok?
          else
            stop_recorded && start_detached
          end
        end

        def start_systemd
          if @instance.systemd_unit.file?
            reread_units
            @runner.run("systemctl", "--user", "start", service, timeout: 30).ok?
          else
            start_detached
          end
        end

        # systemd too keeps the unit as it last read it, until it is told to read its files again.
        def reread_units = @runner.run("systemctl", "--user", "daemon-reload", timeout: 30)

        def take(lock)
          lock.flock(File::LOCK_EX | File::LOCK_NB)
        rescue SystemCallError
          true
        end

        def start_lock
          return unless @instance.data_dir.directory?

          @instance.data_dir.join("tmp").mkpath
          File.open(@instance.data_dir.join("tmp/start.lock"), File::RDWR | File::CREAT, 0o600)
        rescue SystemCallError
          nil
        end

        # As script/install's start_detached: `env -i` in effect, the recorded environment and HOME only.
        def start_detached
          @detached = true
          if (environment = self.environment) && @instance.current_dir.join("bin/rails").file?
            @runner.spawn_detached(RbConfig.ruby, "bin/rails", "server", env: environment.merge("HOME" => @instance.home.to_s),
              unsetenv_others: true, chdir: @instance.current_dir, log: @instance.log_file)
          else
            false
          end
        end

        def recorded_pid
          pid = Integer(@instance.data_dir.join("tmp/server.pid").read.strip, 10)
          pid if pid.positive? && alive?(pid) && brain_process?(pid)
        rescue SystemCallError, ArgumentError
          nil
        end

        # Signalable and not a zombie, as script/install's process_running (issue #277): a zombie has stopped.
        def alive?(pid) = Updater::Liveness.alive?(pid, ps: ->(id) { @runner.run("ps", "-o", "stat=", "-p", id.to_s, timeout: 3).out })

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
