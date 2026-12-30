# frozen_string_literal: true

require "fileutils"
require "pathname"
require_relative "native_extensions/state"
require_relative "native_extensions/folder"
require_relative "native_extensions/check"
require_relative "native_extensions/watchdog"

module Brain
  # Native local extensions, in developer mode (N-06, spec/11 §8): Rails engines the owner writes for himself, loaded only
  # from `<data>/extensions-dev/<name>/`, never from a URL, a zip or the store. They run in Brain's process with full
  # access and outside the hard rules, which is why Privacidade and Saúde say the guarantees are suspended while one is
  # loaded.
  #
  # Native code loads only at a start of the server, before Rails initializes, so Rails sets each engine up as it does an
  # official one (config/environment.rb): which ones comes from State, and each is judged by Folder first. A failure
  # (a refused folder, an error at `require`, at registration, or the process dying or hanging there) leaves that extension out and
  # Brain starts without it (safe mode), saying why on Saúde and on the Modo desenvolvedor screen. Turning one on or back
  # on is checked in a throwaway process first (Check) and loads at the next start, which Brain asks for itself
  # (`restart`). Plain Ruby: the boot reads it before Rails starts, so Zeitwerk leaves it alone (config/application.rb).
  module NativeExtensions
    FOLDER = "extensions-dev"
    # An extension's name, as Brain::Extensions::Manifest::NAME (test/lib/brain/native_extensions_test.rb holds them equal).
    NAME = /\A[a-z][a-z0-9_]{1,39}\z/
    MAX_DETAIL = Check::MAX_DETAIL

    # What an error has in place of a text it looked up as natives registered, before Rails had the locale and the texts:
    # Ruby's own locale, `en`. A text missed in Brain's is an extension's own mistake, and stays for its author to read.
    MISSING = /Translation missing: en\.([\w.]*\w)/
    # The one failure recorded with such an error. A check registers once Rails has the texts, so its words stay too.
    REGISTER_FAILED = "register_failed"

    # Another move is checking that extension now (`exclusively`).
    Busy = Class.new(StandardError)
    # Beside the boot file, one lock per extension's name: never in the extension's own folder, which Folder judges.
    LOCKS = "extensions-dev.locks"

    class << self
      attr_writer :data_dir, :restarter
      # Set once what was turned back on waits for the start this process was asked for: its code is not here to be judged.
      attr_accessor :leaving

      # The data folder: the installed Brain's, or a checkout's own storage/ (spec/01 §3).
      def data_dir
        @data_dir || Pathname(ENV["BRAIN_DATA_DIR"].to_s.empty? ? File.expand_path("../../storage", __dir__) : ENV["BRAIN_DATA_DIR"])
      end

      def root = data_dir.join(FOLDER)

      def state = State.new(data_dir)

      def folder = Folder.new(root)

      # The extensions whose code this process required at its start, and of those, the ones registered: their pages,
      # commands and subscribers are live.
      def required = (@required ||= [])

      def loaded = (@loaded ||= [])

      # The ones whose require failed after their Engine class was defined: Rails still sets that Railtie up and runs its
      # initializers, so their code runs in this process although they failed. Never registered.
      def stray = (@stray ||= [])

      # Every extension whose code runs in this process: while any does, the guarantees are suspended.
      def running = required | stray

      # Whether this process may load native code: a server's start, never a task, a check, a test or a Core-only run
      # (the updater's migration and health check, BRAIN_CORE_ONLY).
      def boot?
        !!defined?(::Rails::Server) && !::Rails.env.test? && ENV["BRAIN_CORE_ONLY"] != "1"
      end

      # Requires the code of the extensions State has on, before Rails initializes. A start that finds a crash mark
      # leaves out the extension it names first. `booting` stays set until the start is done (`booted!`), so one that
      # dies inside Rails' own initialization is left out too.
      #
      # It writes only when there is something to recover or to load, and a disk that refuses the file (ENOSPC, EIO,
      # EACCES) never stops the start (a non-zero exit would have the service manager start Brain again and again): it
      # comes up on the Core alone, and requires no code whose crash mark could not be written.
      #
      # `bound` is what ends one that hangs, from the first `require` until the start is done (Watchdog): the server's start gives it, and
      # begins again on its own; this then finds the crash marks, and HUNG says what they are of.
      def boot(bound: nil)
        hung = !ENV.delete(Watchdog::HUNG).nil?
        current = state.read
        current = state.update { recover(it, hung:) } if crash_mark?(current)
        return unless current["developer_mode"] && current["on"].any?

        state.update { it["booting"] = current["on"] }
        @bound = bound&.start
        current["on"].each { require_one(it) }
      rescue SystemCallError => error
        warn "brain: native extensions left out of this start: the data folder refused #{State::FILE} (#{error.class})"
      end

      # Registers what was required into the registry the Core just built (config/initializers/extensions.rb), one at a
      # time: one that breaks a rule, or raises, is taken out again, and the others stay. Why is told by `tell_refused`.
      def register(registry)
        @loaded = []
        required.each do |name|
          held = registry.manifest(name)
          Extensions::Loader.new(registry).load_native(root.join(name))
          loaded << name
        rescue ScriptError, StandardError, SystemExit => error
          registry.forget(name) unless held
          refused[name] = error
        end
      end

      # Records why `register` took each one out, once Rails has set the locale and read the texts, which an error's
      # sentence is worded from (#375). A start that dies before leaves them out all the same: `booting` names them.
      def tell_refused
        refused.each { |name, error| refuse(name, REGISTER_FAILED, retold(describe(error))) }
        refused.clear
      end

      # The start is done: the crash marks are cleared. One the disk refuses to clear stays, and the next start leaves
      # those extensions out, which is the safe way.
      def booted!
        @bound&.stop
        @bound = nil
        state.update { it["booting"] = [] } if state.read["booting"].any?
      rescue SystemCallError => error
        warn "brain: the native extensions' crash marks were not cleared (#{error.class}); the next start leaves them out"
      end

      # Asks Puma to start again (its tmp_restart plugin), so the next start loads what State says now. The file is the release's:
      # the demo runs the owner's release, and would restart his Brain.
      def restart
        return if ENV["BRAIN_DEMO"] == "1"

        (@restarter || -> { ::Rails.root.join("tmp").tap(&:mkpath).join("restart.txt").then { FileUtils.touch(it) } }).call
      end

      # Runs the block while this process alone checks `name` (turning it on, turning it back on after an update), so its
      # migrations never run twice at once; the system drops the lock if the process dies. Raises Busy while another
      # holds it, or waits for it with `wait`.
      def exclusively(name, wait: false)
        raise ArgumentError, "not an extension's name: #{name.inspect}" unless name.is_a?(String) && NAME.match?(name)

        locks = data_dir.join(LOCKS).tap { it.mkpath(mode: 0o700) }
        File.open(locks.join("#{name}.lock"), File::RDWR | File::CREAT, 0o600) do |lock|
          raise Busy, name unless lock.flock(wait ? File::LOCK_EX : File::LOCK_EX | File::LOCK_NB)

          yield
        end
      end

      # A check of the running release (`enable`) or of another one, unpacked beside it (`load`).
      def check(mode, name, release: ::Rails.root, timeout: Check::TIMEOUT)
        Check.new(release:, root:, data_dir:, timeout:, env: { "RAILS_ENV" => ::Rails.env.to_s }).call(mode, name)
      end

      # Requires one extension's engine, which Folder judged sound; raises what the code raised. The check script calls
      # it too, so it loads exactly as a start does.
      def require_engine(found)
        before = Gem.loaded_specs.keys
        require found.dir.join("lib", found.name, "engine.rb").to_s
        # Ruby's own default gems are part of the runtime Brain ships, not new gems.
        added = (Gem.loaded_specs.keys - before).reject { Gem.loaded_specs[it].default_gem? }
        raise LoadError, "new gems: #{added.join(", ")}" if added.any?
      end

      # The railties and engines Rails sets up as it initializes (Rails::Engine::Railties). One that a failed require left
      # behind is still set up, its initializers run and its app/ loaded.
      def engines = ::Rails::Railtie.subclasses + ::Rails::Engine.subclasses

      # An error in a few words: its class and message, and the first line of the extension's own code it came from,
      # named from the extension's folder. No folder of this machine, no control character.
      def describe(error)
        error = error.cause while error.cause # a migration's own error, under ActiveRecord's "all later migrations canceled"
        own = error.backtrace.to_a.find { it.start_with?(root.to_s) }
        clip([ "#{error.class}: #{error.message.to_s.lines.first.to_s.strip}", own ].compact.join(" (") + (own ? ")" : ""))
      end

      # The words of a registration that failed at a start, with each text it missed looked up again, now that Rails has them
      # (#375): one a native's own code asked for as it registered, or one an earlier start wrote. A sentence whose values nobody kept says how to see it.
      def retold(words)
        words.gsub(MISSING) do
          sentence = I18n.t($1, default: "")
          sentence.is_a?(String) && sentence.present? && sentence.exclude?("%{") ? sentence : I18n.t("native_extensions.reasons.untold")
        end
      end

      def clip(text, root: self.root)
        return nil if text.nil?

        text.to_s.gsub("#{root}/", "").gsub(root.to_s, FOLDER).gsub(%r{(?<![\w.-])(?:/[\w.@-]+){2,}/([\w.-]+)}, '\1')
          .gsub(/[\u0000-\u0008\u000B-\u001F\u007F\u2028\u2029\u0085]/, " ").strip[0, MAX_DETAIL]
      end

      private
        # The error of each one `register` took out, until it is told.
        def refused = (@refused ||= {})

        def crash_mark?(state) = !state["loading"].nil? || state["booting"].any?

        def recover(state, hung:)
          loading, booting = hung ? %w[ hung_loading hung_booting ] : %w[ crashed_loading crashed_booting ]
          crashed = [ state["loading"], *state["booting"] ].compact.uniq
          crashed.each do |name|
            state["failed"][name] = { "reason" => name == state["loading"] ? loading : booting }
          end
          state["on"] -= crashed
          state["loading"] = nil
          state["booting"] = []
        end

        # The crash mark is written before the code is required, or the code is not required at all: a disk that refuses
        # it raises out of here, and the boot stops requiring.
        def require_one(name)
          found = folder.find(name)
          return refuse(name, found ? found.problem : "missing") unless found&.ok?

          state.update { it["loading"] = name }
          begin
            engines_before = engines
            require_engine(found)
            required << name
          rescue ScriptError, StandardError, SystemExit => error
            half = (engines - engines_before).any?
            stray << name if half
            refuse(name, "load_failed", describe(error), stray: half)
          ensure
            state.update { it["loading"] = nil }
          end
        end

        # Leaves one out, saying why. A disk that refuses to record it changes nothing on disk: the next start tries it
        # again, and fails the same way, without ever stopping a start. `stray` asks the job after the start to start
        # Brain again once, so the half-defined engine leaves memory.
        def refuse(name, reason, detail = nil, stray: false)
          state.update do |current|
            current["failed"][name] = { "reason" => reason, "detail" => detail, "stray" => (true if stray) }.compact
            current["on"] -= [ name ]
          end
        rescue SystemCallError => error
          warn "brain: native extension #{name} left out (#{reason}), and the data folder refused to record it (#{error.class})"
        end
    end
  end
end
