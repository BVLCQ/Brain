# frozen_string_literal: true

require "json"
require "pathname"
require "securerandom"
require_relative "../updater/durable"

module Brain
  module NativeExtensions
    # What Brain loads of `<data>/extensions-dev/` at its next start (N-06, spec/11 §8), kept as `<data>/extensions-dev.json`
    # beside the databases and not as rows: Brain reads it before any database opens, and an update swaps the databases
    # while this file stays. The rows (`extensions`, kind `native_local`) keep what the owner sees; this file is what the
    # boot does, and after each boot the rows are brought in line with what really loaded (Extension::Natives.sync_now).
    #
    # - `developer_mode`: nothing native loads while it is off;
    # - `on`: the extensions to load, in order;
    # - `restore`: an update saved the extensions that were on (`names`) and set `on` empty, so the next start, whichever
    #   version it is, comes up on the Core alone; once the Core is sound they are checked one by one, each leaving
    #   `names`, and those that pass wait in `passed` until the last is checked;
    # - `loading` and `booting`: the crash marks. `loading` names the extension whose code is being required, `booting`
    #   the ones a boot loaded until it finished. A start that finds either set knows the last one died there, and starts
    #   without them (safe mode), so a native that kills Brain never loops it;
    # - `failed`: what a start refused or could not load, with why, until the rows have it.
    #
    # Every change is read, changed and written under `<data>/extensions-dev.lock`, written whole to a draft that is
    # flushed, renamed over the file and its folder flushed (Updater::Durable), so a power loss leaves the old file or
    # the new one, never half of one. Plain Ruby: the boot reads it before Rails starts.
    class State
      FILE = "extensions-dev.json"
      LOCK = "extensions-dev.lock"
      EMPTY = { "developer_mode" => false, "on" => [], "restore" => nil, "loading" => nil, "booting" => [], "failed" => {} }.freeze
      # A file larger than this is not Brain's own, and is read as empty.
      MAX_BYTES = 256 * 1024

      attr_reader :path

      def initialize(data_dir, durable: Updater::Durable.new)
        @path = Pathname(data_dir).join(FILE)
        @durable = durable
      end

      # The state as written, its fields always there; a file that is missing, too large or not Brain's JSON reads as
      # empty, which loads nothing.
      def read
        document = path.size <= MAX_BYTES ? JSON.parse(path.read) : {}
        normalize(document)
      rescue SystemCallError, JSON::ParserError
        normalize({})
      end

      # Reads, yields a copy to change, and writes it, all under the lock. Returns what was written.
      def update
        locked do
          state = read
          yield state
          write(normalize(state))
        end
      end

      def developer_mode? = read["developer_mode"]

      def on = read["on"]

      def restore = read["restore"]

      def failed = read["failed"]

      private
        def normalize(document)
          document = {} unless document.is_a?(Hash)
          state = EMPTY.merge(document.slice(*EMPTY.keys))
          state["developer_mode"] = state["developer_mode"] == true
          state["on"] = names(state["on"])
          state["booting"] = names(state["booting"])
          state["loading"] = names([ state["loading"] ]).first
          state["restore"] = (restore_of(state["restore"]) if state["restore"])
          state["failed"] = state["failed"].is_a?(Hash) ? state["failed"].select { |name, why| name?(name) && why.is_a?(Hash) } : {}
          state
        end

        def restore_of(value)
          { "id" => value["id"].to_s, "names" => names(value["names"]), "passed" => names(value["passed"]) } if value.is_a?(Hash)
        end

        def names(list)
          Array(list).select { name?(it) }.uniq
        end

        def name?(value) = value.is_a?(String) && NAME.match?(value)

        def locked
          path.dirname.mkpath
          File.open(path.dirname.join(LOCK), File::RDWR | File::CREAT, 0o600) do |lock|
            lock.flock(File::LOCK_EX)
            yield
          end
        end

        def write(state)
          draft = path.sub_ext(".#{SecureRandom.hex(4)}.partial")
          File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
            file.write(JSON.generate(state))
            file.flush
            @durable.sync(file)
          end
          File.rename(draft, path)
          @durable.dir(path.dirname)
          state
        ensure
          File.unlink(draft) if draft && File.exist?(draft)
        end
    end
  end
end
