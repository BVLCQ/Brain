module Brain
  module Extensions
    # The extension matrix (spec/11 §11, P4-14, N-07): each official extension's suite runs with every official
    # extension on, with each of its hard dependencies off (it stays off with it, and nothing breaks), and with
    # each `enhances` on and off. The plan is judged from the manifests alone, so it is the same on every
    # machine; the runner (`script/extension-matrix`) executes it as one child `bin/rails test` per
    # configuration, serially, and a red configuration fails the whole run and names its suite (#104: nothing
    # is retried, hidden or continued).
    class Matrix
      # One configuration of the switches: `off` names the official extensions held OFF while the suite runs
      # (empty for every one on), `labels` is how the line names it, its aliases included.
      Configuration = Data.define(:extension, :off, :labels)

      # One line of the run: the extension, the configuration, the suite (`nil` while the extension has none
      # yet), the outcome and its wall time.
      Outcome = Data.define(:extension, :configuration, :suite, :status, :seconds, :excerpt)

      # One thing to run: a configuration of a suite.
      Entry = Data.define(:extension, :configuration, :suite)

      # A change to any of these can touch any configuration, so `touched` answers `full`.
      OWN = %r{\A(?:script/extension-matrix|lib/brain/extensions/matrix\.rb|test/lib/brain/extensions/matrix_test\.rb|
        test/support/extension_matrix\.rb|test/test_helper\.rb)\z}x

      class << self
        # The configurations of one extension's suite, deduplicated by the switches they hold off: its
        # `enhances` on is the same run as "all on", and the line says so; with a hard dependency held off,
        # the extension is held off with it, as turning a dependency off turns its dependents off
        # (spec/11 §5.6). Each configuration runs the suite once.
        def configurations(manifest)
          labels = Hash.new { |hash, key| hash[key] = [] }
          labels[[]] << "all on"
          manifest.enhances.each_key do |name|
            labels[[]] << "enhances #{name} on"
            labels[[ name ]] << "enhances #{name} off"
          end
          manifest.requires.each_key do |name|
            labels[[ name, manifest.name ].sort] << "requires #{name} off (#{manifest.name} off with it)"
          end

          labels.sort_by(&:first).map { |off, names| Configuration.new(manifest.name, off.freeze, names.freeze) }
        end

        # What a change can touch (N-07): the extensions whose folder or suite changed, each with everyone
        # that requires, enhances it or needs a capability it provides, and — for a changed contract
        # snapshot — the users' suites, named even when the change touched nothing else. A change to the
        # matrix's own files can touch anything, so the answer is the whole matrix. `files` are changed
        # paths with `/` separators; names are matched exactly, as a manifest's name is lowercase by rule
        # (Manifest::NAME), so a path that spells one differently touches nothing.
        def touched(files, manifests, resolver:)
          return { mode: :full, extensions: manifests.map(&:name).sort, notes: [] } if files.any? { OWN.match?(it) }

          selected = []
          notes = []
          names = manifests.map(&:name)

          files.sort.each do |file|
            owner = file[/\Aextensions\/([a-z][a-z0-9_]*)\//, 1] || file[/\Atest\/extensions\/([a-z][a-z0-9_]*)\//, 1]
            add selected, owner, users_of(owner, resolver) if owner && names.include?(owner)

            next unless (snapshotted = file[/\Atest\/snapshots\/extension_contracts\/([a-z][a-z0-9_]*)\.yml\z/, 1])
            next unless names.include?(snapshotted)

            users = users_of(snapshotted, resolver)
            notes << if users.empty?
              "#{snapshotted}'s contract snapshot changed; nobody depends on it"
            else
              "#{snapshotted}'s contract snapshot changed; running the suites that use it: #{users.join(", ")}"
            end
            add selected, snapshotted, users
          end

          { mode: :touched, extensions: selected.uniq.sort, notes: }
        end

        private
          def users_of(name, resolver)
            resolver.contract_users(name)
          end

          # The extension itself beside its users, each once.
          def add(selected, name, users)
            selected << name
            selected.concat(users)
          end
      end

      # Runs the entries, one `bin/rails test` per configuration, serially (one heavy suite at a time on
      # every machine), and prints one line per configuration plus the summary — the transcript a PR
      # carries. `command` answers `[ success, seconds, output ]` for `[ env, *argv ]` (an array spawn, so
      # the same call runs on macOS, Linux and Windows), which the tests hand a fake; `prepare` runs once,
      # before the first suite, so the runner works by hand as it works in CI.
      class Run
        # `mode` is the plan's: `:full`, the whole matrix, or `:auto`, what a change touched. A plan with nothing to
        # run is honest in `:auto` (nothing changed that the matrix covers), and is a fault in `:full`: every official
        # extension gone is never a green gate.
        def initialize(entries, notes: [], mode:, out: $stdout, command:, prepare:)
          @entries = entries
          @notes = notes
          @mode = mode
          @out = out
          @command = command
          @prepare = prepare
        end

        # True when nothing is red.
        def call
          @out.puts "== extension matrix: #{@entries.size} #{@entries.size == 1 ? "run" : "runs"} =="
          @notes.each { |note| @out.puts "note: #{note}" }
          return nothing_to_run if @entries.empty?

          ok, seconds, output = prepare
          unless ok
            @out.puts "the test schema could not be prepared; the matrix did not run"
            @out.puts tail(output)
            return false
          end

          results = @entries.map { measure(it) }
          summarize(results, seconds + results.sum(&:seconds))
          results.count { it.status == "fail" }.zero?
        end

        private
          def nothing_to_run
            @out.puts "nothing to run"
            if @mode == :full
              @out.puts "the whole matrix has no extension to run: the registry is empty, or the suites moved"
              @out.puts "== 0 green, 0 red, 0 skipped, 0.0s =="
              return false
            end

            @out.puts "== 0 green, 0 red, 0 skipped, 0.0s =="
            true
          end

          def prepare
            @prepare.call({ "RAILS_ENV" => "test" }, RbConfig.ruby, "bin/rails", "db:test:prepare")
          end

          def measure(entry)
            unless entry.suite
              line entry, "test/extensions/#{entry.extension}", "skipped", 0.0
              @out.puts "  #{entry.extension} has no suite yet (test/extensions/#{entry.extension}/ does not exist)"
              return Outcome.new(entry.extension, entry.configuration, nil, "skipped", 0.0, nil)
            end

            ok, seconds, output = @command.call(switches_for(entry), RbConfig.ruby, "bin/rails", "test", entry.suite)
            line entry, entry.suite, ok ? "pass" : "fail", seconds
            @out.puts tail(output) unless ok
            Outcome.new(entry.extension, entry.configuration, entry.suite, ok ? "pass" : "fail", seconds, ok ? nil : tail(output))
          end

          # The configuration the child holds: the extensions not held off, enabled by the run's own hook.
          def switches_for(entry)
            { "RAILS_ENV" => "test", "BRAIN_MATRIX_OFF" => entry.configuration.off.join(",") }
          end

          def line(entry, suite, status, seconds)
            @out.puts "#{entry.extension}  #{entry.configuration.labels.join(", ")}  #{suite}  #{status}  #{format("%.1fs", seconds)}"
          end

          def summarize(results, total)
            green = results.count { it.status == "pass" }
            red = results.select { it.status == "fail" }
            skipped = results.count { it.status == "skipped" }
            @out.puts "== #{green} green, #{red.size} red, #{skipped} skipped, #{format("%.1fs", total)} =="

            red.each do |failed|
              @out.puts "the extension matrix failed: #{failed.suite} (#{failed.configuration.labels.join(", ")})"
            end
          end

          # The run's own failures, never its whole log: the tail carries the failure blocks and the counts.
          def tail(output)
            output.to_s.lines.last(25).join
          end
      end

      # The child a suite runs in: spawned as an array in the repository, no shell in between, its output
      # read whole so a failure can be quoted.
      class Child
        def initialize(root)
          @root = root
        end

        def call(env, *argv)
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          text = Dir.chdir(@root) { IO.popen([ env, *argv ], err: %i[child out], close_others: true, &:read) }
          [ $?.success?, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, text ]
        end
      end
    end
  end
end
