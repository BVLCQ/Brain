# frozen_string_literal: true

require "fileutils"
require "json"
require "pathname"
require "securerandom"
require "time"
require_relative "boot"
require_relative "durable"
require_relative "liveness"

module Brain
  module Updater
    # One update's live job (E-12), kept as a file in `<data>/update/job.json` and not as a row: the update swaps Brain's
    # databases, and a row would go with them. Brain's page (written in two processes: the app that downloads and checks,
    # the detached runner that switches) and the evidence read the same file, so the steps resolve to ✓ or ✗ in place and
    # survive the restart.
    #
    # The file also holds the journal (spec/08 §5): `journal` is the state of the switch, one of JOURNAL, written after the
    # renames it names and flushed (file and folder) before the next step goes on. The updater holds an exclusive lock on
    # `updater.lock` for as long as it lives; the system drops it when the process dies, so "is the updater alive" is
    # answered by the lock and the boot, never by a pid that may have been recycled.
    #
    # Plain Ruby, no Rails: the runner is its own program, started with nothing but the release's own Ruby.
    class Job
      # In the order they happen; a step still `pending` when the job ends was never reached.
      STEPS = %w[ download verify unpack stop backup migrate switch start health ].freeze

      # running → one of: succeeded; rolled_back (the new version failed and the old one is back, its data as they were);
      # failed (nothing changed, or the rollback itself could not finish: `reason` says which).
      STATUSES = %w[ running succeeded rolled_back failed ].freeze

      # The journal, in order. Nothing is live before `staged`; from `current_swapped` on, the new code and the migrated
      # storage are consistent with each other and settling goes forward. The way back has a state of its own, written
      # before its first rename: from `rolling_back` on, settling only goes back. The last states of a job that ended
      # without going forward are the ENDED ones.
      JOURNAL = %w[ staged storage_swapped current_swapped started done ].freeze
      ROLLING_BACK = "rolling_back"
      ENDED = %w[ rolled_back discarded refused ].freeze
      OPEN = (JOURNAL - %w[ done ] + [ ROLLING_BACK ]).freeze

      # A running job whose file has not moved in this long, in a process that lives, is stuck, and no longer counts as running.
      STALE_AFTER = 30 * 60

      Busy = Class.new(StandardError)

      attr_reader :path

      def initialize(directory, boot: -> { Boot.id }, durable: Durable.new)
        @path = Pathname(directory).join("job.json")
        @boot = boot
        @durable = durable
        @lock = nil
      end

      # A restore's switch has its own lock and steps (Restore::Job), with the same journal and the same rules.
      def lock_path = path.dirname.join("updater.lock")

      def steps = STEPS

      def read
        JSON.parse(path.read)
      rescue SystemCallError, JSON::ParserError
        nil
      end

      def boot_id = @boot.call

      # Running: not ended, its process (the updater, or the app before the updater took it over) still there, and heard
      # from lately. An updater that holds its lock runs however long it has been quiet: staleness never overrides the lock
      # (#270), since a Brain started beside it would only wait for it.
      def running?(now: Time.now)
        job = read
        return false unless job && job["status"] == "running" && alive?(job)

        !!job["updater"] || now - Time.parse(job["updated_at"]) < STALE_AFTER
      rescue ArgumentError, TypeError
        false
      end

      # Whether the update has been quiet past STALE_AFTER while its updater still holds the lock: a wedged updater, which
      # holds Brain closed until it ends or the machine restarts.
      def wedged?(now: Time.now)
        job = read
        !!job && job["status"] == "running" && !!job["updater"] && lock_held? && now - Time.parse(job["updated_at"]) >= STALE_AFTER
      rescue ArgumentError, TypeError
        false
      end

      # Whether the process that wrote the job still goes on with it. Once the updater has taken it over, its lock alone
      # answers: the system drops it when the process dies, whatever the boot. Before that, the app that started the job is
      # its pid, on the same boot only and not a zombie (a dead Puma nothing reaps, #286), and for a Puma starting up
      # (`from_boot`) its own pid can only be a recycled one.
      def alive?(job = read, from_boot: false)
        return false unless job && job["status"] == "running"
        return lock_held? if job["updater"]
        return false if job["boot_id"] && job["boot_id"] != boot_id

        pid_alive?(job["pid"]) && !(from_boot && job["pid"] == Process.pid)
      end

      # Never ended, and its process is gone: the updater was killed, the machine lost power or the owner logged out.
      def abandoned?(job = read, from_boot: false)
        !!job && job["status"] == "running" && !alive?(job, from_boot:)
      end

      # A switch that has begun going live and has no ending: no new update starts until it is settled.
      def unsettled?(job = read)
        !!job && job["status"] == "running" && OPEN.include?(job["journal"])
      end

      # Starts a job for `plan`, or raises Busy while another one is running or a switch is not settled.
      def start(plan, now: Time.now)
        raise Busy, "an update is already running" if running?(now:) || unsettled?

        write("id" => SecureRandom.hex(6), "status" => "running", "reason" => nil, "plan" => plan, "pid" => Process.pid, "boot_id" => boot_id,
          "started_at" => now.utc.iso8601, "updated_at" => now.utc.iso8601, "steps" => steps.to_h { [ it, { "state" => "pending" } ] }, "settled" => false)
      end

      def step(name, state, now: Time.now)
        update(now:) do |job|
          entry = job["steps"].fetch(name.to_s)
          entry["started_at"] ||= now.utc.iso8601 if state.to_s != "pending"
          entry["finished_at"] = now.utc.iso8601 if %w[ done failed ].include?(state.to_s)
          entry["state"] = state.to_s
        end
      end

      # The updater takes the job over: it holds the lock for the rest of its life, and the file says so. Busy, with nothing
      # written, when another updater holds the lock, or when the job is not one still waiting for its updater (it ended, or
      # an updater already took it: running a switch again from the start over a half-done one would undo the wrong things).
      def adopt(pid = Process.pid)
        hold!
        job = read
        raise Busy, "the job is not waiting for an updater" unless job && job["status"] == "running" && !job["updater"] && job["journal"].nil?

        update { it.merge!("pid" => pid, "boot_id" => boot_id, "updater" => true) }
      end

      def hold!
        return if @lock

        lock_path.dirname.mkpath
        file = File.open(lock_path, File::RDWR | File::CREAT, 0o600)
        unless file.flock(File::LOCK_EX | File::LOCK_NB)
          file.close
          raise Busy, "another updater holds the lock"
        end
        @lock = file
      end

      def release
        @lock&.close
        @lock = nil
      end

      # The journal's next state: written after the renames it names (before them, for `rolling_back`), flushed with the
      # folder before anything goes on.
      def journal!(state)
        raise ArgumentError, "unknown journal state #{state}" unless (JOURNAL + [ ROLLING_BACK ] + ENDED).include?(state.to_s)

        update { it["journal"] = state.to_s }
      end

      # The file written again as it is: a long step (a copy, a migration) says it is still heard from.
      def touch = update { }

      # The job's last word. `reason` is a key the page turns into plain words; details go to the log, never here. A job
      # that ends refused leaves `refused-<id>` beside it, which outlives the job's file: its folders are never pruned.
      def finish(status, reason: nil, now: Time.now, **extra)
        raise ArgumentError, "unknown status #{status}" unless STATUSES.include?(status.to_s)

        ended = update(now:) do |job|
          job.merge!("status" => status.to_s, "reason" => reason&.to_s, "finished_at" => now.utc.iso8601, **extra.transform_keys(&:to_s))
        end
        mark_refused(ended["id"]) if ended && ended["journal"] == "refused"
        ended
      end

      def self.refused_ids(directory) = Pathname(directory).glob("refused-*").map { it.basename.to_s.delete_prefix("refused-") }

      # The new version stands and was judged healthy: the journal is done and nothing reads it again.
      def complete(now: Time.now)
        finish(:succeeded, now:, journal: "done")
      end

      # The page that tells the owner records the outcome once (Update::Outcome).
      def settle
        update { it["settled"] = true }
      end

      def update(now: Time.now)
        job = read or return nil
        yield job
        write(job.merge("updated_at" => now.utc.iso8601))
      end

      private
        # Written, flushed to the disk, renamed over the last page of itself, and the folder flushed: the journal is
        # durable before anything it vouches for happens.
        def write(job)
          path.dirname.mkpath
          path.dirname.chmod(0o700)
          draft = path.sub_ext(".#{SecureRandom.hex(4)}.partial")
          File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
            file.write(JSON.generate(job))
            file.flush
            @durable.sync(file)
          end
          File.rename(draft, path)
          @durable.dir(path.dirname)
          job
        end

        def mark_refused(id)
          return unless id.to_s.match?(/\A[A-Za-z0-9_-]+\z/)

          marker = path.dirname.join("refused-#{id}")
          File.open(marker, File::WRONLY | File::CREAT, 0o600) { @durable.sync(it) }
          @durable.dir(path.dirname)
        end

        def lock_held?
          probe = File.open(lock_path, File::RDWR | File::CREAT, 0o600)
          held = !probe.flock(File::LOCK_EX | File::LOCK_NB)
          probe.close
          held
        rescue SystemCallError
          false
        end

        def pid_alive?(pid) = Liveness.alive?(pid)
    end
  end
end
