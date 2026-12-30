# frozen_string_literal: true

require "json"
require "pathname"
require "rbconfig"
require "tmpdir"

module Brain
  module NativeExtensions
    # Runs a release's `bin/brain-native-check` on one native extension in a throwaway process of its own (spec/11 §8):
    #
    # - `load` (the pre-check of an update, step 2): the new release loads the extension, with no database of the owner's
    #   (its data folder is an empty one made for the check, and removed after) and Ruby's own sockets closed (Offline, loaded first);
    # - `enable` (turning one on, and turning them back on after an update, step 4): the running release loads it on the
    #   owner's data, runs its migrations in one transaction (rolled back whole when one fails) and its smoke check.
    #
    # The process shares nothing with Brain: a process group of its own (so the deadline kills it whole), stdin from
    # /dev/null, its output to a file (never a pipe a grandchild could hold open), no descriptor but those three, and
    # only the environment named here, with the RAILS_ENV of the Brain that runs it. It is no sandbox: the code runs as the owner, and reaches his
    # files by their paths and the network by another program. It answers in a result file. One that outlives `timeout` is killed with its whole group, and so is whatever it
    # left running when it exits, so a check never hangs Brain and never leaves a process behind,
    # not even when whoever ran it is interrupted (`ensure`) or killed (leash.rb). Plain Ruby.
    class Check
      MODES = %w[ load enable ].freeze
      TIMEOUT = 180
      MAX_RESULT_BYTES = 64 * 1024
      MAX_DETAIL = 500
      LEASH = File.expand_path("leash.rb", __dir__)
      # What bin/brain-native-check answers when an extension fails it; anything else reads as `crashed`.
      REASONS = %w[ refused load_failed migration_failed smoke_failed usage ].freeze
      # What of Brain's own environment the check keeps, besides what it names: where the release's gems are, the boot
      # cache and the zone. Nothing else of the parent reaches it.
      PASSED = %w[ GEM_HOME GEM_PATH BUNDLE_PATH BUNDLE_DEPLOYMENT BUNDLE_WITHOUT BUNDLE_FROZEN BOOTSNAP_CACHE_DIR TZ ].freeze

      # `ok`, and when not, the key of `native_extensions.reasons` and a detail in the developer's own words (no folder
      # of this machine in it).
      Result = Struct.new(:ok, :reason, :detail, keyword_init: true) do
        def ok? = ok == true

        def to_h = { "ok" => ok?, "reason" => reason, "detail" => detail }.compact
      end

      def initialize(release:, root:, data_dir:, env: {}, timeout: TIMEOUT, script: nil, ruby: RbConfig.ruby)
        @release = Pathname(release)
        @root = Pathname(root)
        @data_dir = Pathname(data_dir)
        @env = env
        @timeout = timeout
        @script = script || @release.join("bin/brain-native-check")
        @ruby = ruby
      end

      def call(mode, name)
        raise ArgumentError, "unknown mode #{mode}" unless MODES.include?(mode.to_s)
        raise ArgumentError, "not an extension's name: #{name.inspect}" unless name.is_a?(String) && NAME.match?(name)

        Dir.mktmpdir("brain-native-check-") do |scratch|
          scratch = Pathname(scratch)
          data = mode.to_s == "load" ? scratch.join("data").tap { it.mkpath(mode: 0o700) } : @data_dir
          result = scratch.join("result.json")
          status = run(mode.to_s, name, data, result, scratch.join("check.log"))
          read(result, status)
        end
      end

      private
        def run(mode, name, data, result, log)
          leash = hold
          pid = Process.spawn(environment(mode, data), @ruby, "-r", Pathname(__dir__).join("offline.rb").to_s, @script.to_s,
            mode, @root.to_s, name, result.to_s,
            chdir: @release.to_s, unsetenv_others: true, pgroup: true, close_others: true,
            in: File::NULL, out: [ log.to_s, File::WRONLY | File::CREAT | File::TRUNC, 0o600 ], err: [ :child, :out ])
          leash.puts(pid)
          wait(pid, clock + @timeout) || :timeout
        rescue SystemCallError => error
          [ :spawn, error.message ]
        ensure
          if pid
            kill_group(pid)
            reap(pid)
          end
          release(leash) if leash
        end

        # The end of the pipe this process holds, and nobody else: a group of its own keeps the leash from what interrupts this one.
        def hold
          beside, line = IO.pipe
          Process.detach(Process.spawn({}, @ruby, "--disable=gems", LEASH, unsetenv_others: true, close_others: true, pgroup: true, in: beside, out: File::NULL, err: File::NULL))
          line
        ensure
          beside&.close
        end

        def release(leash)
          leash.write(".")
        rescue SystemCallError
          nil # the leash is gone, and so is what it held
        ensure
          leash.close
        end

        # The child's status, or nil when the deadline passed first.
        def wait(pid, deadline)
          loop do
            _, status = Process.wait2(pid, Process::WNOHANG)
            return status if status
            return nil if clock >= deadline

            sleep 0.05
          end
        end

        def reap(pid)
          Process.wait2(pid)
        rescue Errno::ECHILD
          nil
        end

        def kill_group(pid)
          Process.kill("KILL", -pid)
        rescue Errno::ESRCH, Errno::EPERM
          nil
        end

        def environment(mode, data)
          env = { "PATH" => ENV.fetch("PATH", "/usr/bin:/bin"), "LANG" => ENV.fetch("LANG", "C.UTF-8"), "HOME" => ENV.fetch("HOME", Dir.tmpdir),
            "RAILS_ENV" => ENV.fetch("RAILS_ENV", "production"), "BRAIN_DATA_DIR" => data.to_s, "BRAIN_CORE_ONLY" => "1",
            "BUNDLE_GEMFILE" => @release.join("Gemfile").to_s }
          env["SECRET_KEY_BASE_DUMMY"] = "1" unless data.join("master.key").file?
          env.merge(ENV.to_h.slice(*PASSED)).merge(@env)
        end

        def read(result, status)
          case status
          when :timeout then return Result.new(ok: false, reason: "timeout")
          when Array then return Result.new(ok: false, reason: "crashed", detail: clip(status.last))
          end

          answer = result.size <= MAX_RESULT_BYTES ? JSON.parse(result.read) : {}
          if answer["ok"] == true && status&.success?
            Result.new(ok: true)
          else
            Result.new(ok: false, reason: REASONS.include?(answer["reason"]) ? answer["reason"] : "crashed", detail: clip(answer["detail"]))
          end
        rescue SystemCallError, JSON::ParserError
          Result.new(ok: false, reason: "crashed")
        end

        # A detail never names a folder of this machine (NativeExtensions.clip).
        def clip(text) = NativeExtensions.clip(text, root: @root)

        def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
