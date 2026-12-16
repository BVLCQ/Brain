# frozen_string_literal: true

require "rbconfig"

module Brain
  module Launcher
    # The installed Brain's login service, as the icon sees it (spec/08 §3 step 1): started when it is not answering,
    # through the service manager the installer registered it with, or detached where there is none (a container, WSL2
    # without systemd), with the environment the installer recorded and nothing of the caller's (ADR-0008 P8-02
    # Amendment, items 4 and 7).
    class Service
      # `up` answers whether /up responds on the instance's port; the CLI passes it in, since the library opens no
      # connection of its own (spec/01 §7).
      def initialize(instance, runner:, up:, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, sleeper: ->(seconds) { sleep(seconds) })
        @instance = instance
        @runner = runner
        @up = up
        @clock = clock
        @sleeper = sleeper
      end

      def up? = @up.call

      # true once /up answers, starting the service first when it does not; false when it never answers in `timeout`.
      def ensure_running(timeout:)
        up? || (start && wait_up(timeout))
      end

      def start
        case manager
        when :launchd then start_launchd
        when :systemd then start_systemd
        else start_detached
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
