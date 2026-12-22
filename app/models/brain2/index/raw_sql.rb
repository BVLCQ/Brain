# frozen_string_literal: true

module Brain2
  module Index
    # The raw `sql` face's own read-only SQLite connection, opened through Fiddle (P4-04a's fix round). Brain 2 capped
    # what one statement can answer with SQLITE_LIMIT_LENGTH (brainlib/index.py:593): the sqlite3 gem (2.10) exposes
    # no limit face, its bundled build keeps the sqlite3 symbols local to dlsym, and Ruby's object ids are no longer
    # the object address — so the cap cannot reach the gem's handle. Instead this opens a connection of its own on
    # the one library it then drives: the same instance opens the file, sets the cap, reads the rows and answers the
    # deadline, so a set limit is that instance's to honour. A value past Brain 2's 8 MB dies inside SQLite
    # (SQLITE_TOOBIG, before a byte is allocated — `randomblob(1000000000)` answers in 0.0 s), a runaway
    # recursive SELECT is cut at the deadline by a progress handler, Brain 2's own mechanism, and the fetch itself
    # stops the moment the answer's running total passes Brain2::Index::TOTAL_LIMIT (his row and value caps multiply;
    # without a total bound, 100 × randomblob(8 MiB) answered 800 MB and one row of 200 blob columns 1.6 GB). Where
    # no usable library answers — a Ruby without Fiddle included — `run` returns nil and Brain2::Index falls back to
    # the gem connection, whose fetch loop stops at the same total and trims too-large values.
    module RawSql
      # sqlite3.h: sqlite3_limit's LIMIT_LENGTH is the first category, and the codes this face maps.
      LIMIT_LENGTH = 0
      SQLITE_ROW = 100
      SQLITE_DONE = 101
      SQLITE_INTERRUPT = 9
      SQLITE_NOMEM = 7
      SQLITE_TOOBIG = 18
      OPEN_READONLY = 1
      TYPE_INTEGER = 1
      TYPE_FLOAT = 2
      TYPE_TEXT = 3
      TYPE_BLOB = 4

      # Brain 2's SQL_PROGRESS_EVERY: one deadline beat per this many VM instructions.
      PROGRESS_STEPS = 1_000

      # Nothing the face uses is younger than 3.35 (2021); the floor refuses an alien library rather than trust it.
      VERSION_FLOOR = 3_035_000

      # Where a sqlite3 may be: Homebrew's first, then the system's. Which one wins matters not — the face drives
      # only the library it opened.
      LIBRARIES = [
        "/opt/homebrew/opt/sqlite/lib/libsqlite3.dylib",
        "/usr/local/opt/sqlite/lib/libsqlite3.dylib",
        "libsqlite3.dylib",
        "libsqlite3.so",
        "libsqlite3.so.0",
        "sqlite3.dll"
      ].freeze

      # One library's bindings, each resolved once.
      Library = Data.define(:open_v2, :busy_timeout, :prepare_v2, :step, :column_count, :column_name, :column_type,
        :column_int64, :column_double, :column_text, :column_blob, :column_bytes, :finalize, :close_v2, :errmsg,
        :limit, :progress_handler) do
        def self.of(native)
          fn = ->(name, params, result) { Fiddle::Function.new(native[name], params, result) }
          int = Fiddle::TYPE_INT
          ptr = Fiddle::TYPE_VOIDP

          new(
            open_v2: fn.("sqlite3_open_v2", [ ptr, ptr, int, ptr ], int),
            busy_timeout: fn.("sqlite3_busy_timeout", [ ptr, int ], int),
            prepare_v2: fn.("sqlite3_prepare_v2", [ ptr, ptr, int, ptr, ptr ], int),
            step: fn.("sqlite3_step", [ ptr ], int),
            column_count: fn.("sqlite3_column_count", [ ptr ], int),
            column_name: fn.("sqlite3_column_name", [ ptr, int ], ptr),
            column_type: fn.("sqlite3_column_type", [ ptr, int ], int),
            column_int64: fn.("sqlite3_column_int64", [ ptr, int ], Fiddle::TYPE_INT64_T),
            column_double: fn.("sqlite3_column_double", [ ptr, int ], Fiddle::TYPE_DOUBLE),
            column_text: fn.("sqlite3_column_text", [ ptr, int ], ptr),
            column_blob: fn.("sqlite3_column_blob", [ ptr, int ], ptr),
            column_bytes: fn.("sqlite3_column_bytes", [ ptr, int ], int),
            finalize: fn.("sqlite3_finalize", [ ptr ], int),
            close_v2: fn.("sqlite3_close_v2", [ ptr ], int),
            errmsg: fn.("sqlite3_errmsg", [ ptr ], ptr),
            limit: fn.("sqlite3_limit", [ ptr, int, int ], int),
            progress_handler: fn.("sqlite3_progress_handler", [ ptr, int, ptr, ptr ], Fiddle::TYPE_VOID)
          )
        end
      end

      class << self
        # One statement's answer: `[:ok, rows]` (hashes by column name, at the caller's wrapper LIMIT), `[:heavy]`
        # (a value past the cap, the answer's bytes past the total, the deadline's cut, or memory out),
        # `[:failed, message]` (sqlite refused the statement itself), or nil when no sqlite3 library can serve the
        # connection.
        def run(path, stmt)
          sqlite = library or return nil
          handle = open(sqlite, path) or return nil
          beat = deadline
          begin
            sqlite.busy_timeout.(handle, BUSY_TIMEOUT_MS)
            return nil unless query_only?(sqlite, handle)
            return nil unless capped?(sqlite, handle)

            sqlite.progress_handler.(handle, PROGRESS_STEPS, beat, nil)
            select(sqlite, handle, stmt)
          ensure
            sqlite.close_v2.(handle)
          end
        end

        # One sqlite3 for the whole face — the same library opens the connection, sets the cap and reads the rows —
        # so a set limit is the same instance's to honour. Resolved once per process, the nil kept: a Ruby without
        # Fiddle neither resolves again nor announces the fallback on every statement.
        def library
          return @library if defined?(@library)

          @library = resolve_library
        end

        private
          def resolve_library
            return nil unless load_fiddle

            LIBRARIES.each do |name|
              native = Fiddle.dlopen(name)
              version = Fiddle::Function.new(native["sqlite3_libversion_number"], [], Fiddle::TYPE_INT).call
              return Library.of(native) if version >= VERSION_FLOOR
            rescue Fiddle::DLError
              next
            end
            Rails.logger.warn("Brain2::Index::RawSql: no sqlite3 library answers the version floor — brain_query's sql answers on the gem connection's fetch loop")
            nil
          end

          # Fiddle drives this face and nothing else, so it carries no Gemfile entry: it is a bundled gem since
          # Ruby 4.0 (out of the default gems, bundled_gems.rb), and an entry would have every `bundle install`
          # materialize it into vendor/bundle, compiling it from source — which the release build's containers
          # cannot (no libffi; PR #26's install job died there), while the Ruby itself ships its copy compiled
          # and complete. The plain require answers outside Bundler; under Bundler.setup the copy is off the load
          # path, and this face then loads it straight from the Ruby's own gem dir. A Ruby with neither answers
          # false once per process and Brain2::Index's gem connection runs instead — the announcement honest and
          # without any statement (review-pitfalls 55).
          def load_fiddle
            without_bundled_gem_warning { require "fiddle" }
            true
          rescue LoadError
            unless (paths = bundled_fiddle_paths)
              Rails.logger.warn("Brain2::Index::RawSql: Fiddle is unavailable on this Ruby — brain_query's sql answers on the gem connection's fetch loop")
              return false
            end

            $LOAD_PATH.unshift(*paths)
            begin
              without_bundled_gem_warning { require "fiddle" }
            rescue LoadError
              # A rescue body's own raise is not caught by a further clause of the same method (the probe:
              # the LoadError escaped), so this second attempt carries its own.
              Rails.logger.warn("Brain2::Index::RawSql: Fiddle is unavailable on this Ruby — brain_query's sql answers on the gem connection's fetch loop")
              return false
            end
            true
          end

          # The Ruby's own Fiddle install, as its build left it — never a fetch, never a compile: the newest
          # version in the gem dir whose native build is complete (the .so its build made), as [lib, extension].
          def bundled_fiddle_paths
            Dir.glob(File.join(Gem.dir, "gems", "fiddle-*")).filter_map do |gem_dir|
              version = gem_dir.rpartition(File::SEPARATOR).last.delete_prefix("fiddle-")
              next unless Gem::Version.correct?(version)

              # The native build's suffix is the platform's own — bundle on Darwin, so on Linux — and this face
              # loads on both, so both spellings are looked for.
              extension = Dir.glob([
                File.join(Gem.dir, "extensions", "**", "fiddle-#{version}", "fiddle.#{RbConfig::CONFIG["DLEXT"]}"),
                File.join(Gem.dir, "extensions", "**", "fiddle-#{version}", "fiddle.so")
              ]).first
              next unless extension

              [ Gem::Version.new(version), [ File.join(gem_dir, "lib"), extension.rpartition(File::SEPARATOR).first ] ]
            end.max_by(&:first)&.last
          end

          # bundled_gems.rb warns once per process that Fiddle left the default gems, and its advice — the
          # Gemfile entry — is exactly what the release build cannot take. The load IS the fix, so the warning
          # stays off the CLI's stderr; the key is the one bundled_gems.rb itself reads, and a Ruby that no
          # longer knows it only loses the silence, never the load.
          def without_bundled_gem_warning
            key = :__bundled_gems_warning_suppression
            previous = Thread.current[key]
            Thread.current[key] = [ "fiddle" ]
            yield
          ensure
            Thread.current[key] = previous
          end

          def open(sqlite, path)
            holder = Fiddle::Pointer.malloc(Fiddle::SIZEOF_VOIDP)
            return holder.ptr.to_i if sqlite.open_v2.(path, holder, OPEN_READONLY, nil).zero?

            # sqlite3_open_v2 may hand back a handle even when it fails; the C API says such a handle is still
            # closed, lest every failed open leak one (the second review's nit).
            stray = holder.ptr.to_i
            sqlite.close_v2.(stray) unless stray.zero?
            nil
          end

          def query_only?(sqlite, handle)
            step_all(sqlite, handle, "PRAGMA query_only=ON") == SQLITE_DONE
          end

          # Brain 2's SQLITE_LIMIT_LENGTH, set on this face's own connection, and proven engaged: a value one byte
          # past the cap must die inside SQLite before a byte is allocated. A library that does not honour the set
          # gets nil, and the caller's trim fallback takes over.
          def capped?(sqlite, handle)
            sqlite.limit.(handle, LIMIT_LENGTH, VALUE_LIMIT)
            step_all(sqlite, handle, "SELECT randomblob(#{VALUE_LIMIT + 1})") == SQLITE_TOOBIG
          end
          # Brain 2's deadline: one beat per PROGRESS_STEPS VM instructions, 1 once it has passed.
          def deadline
            started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
            Fiddle::Closure::BlockCaller.new(Fiddle::TYPE_INT, [ Fiddle::TYPE_VOIDP ]) do
              Process.clock_gettime(Process::CLOCK_MONOTONIC) - started > DEADLINE_MS / 1000.0 ? 1 : 0
            end
          end

          def select(sqlite, handle, stmt)
            reader = compile(sqlite, handle, stmt)
            return [ :failed, message_of(sqlite, handle) ] unless reader

            rows = []
            total = 0
            loop do
              case sqlite.step.(reader)
              when SQLITE_ROW
                answer, total = row(sqlite, reader, total)
                # The step stops here: no further row is fetched once the answer's bytes are past the total, and the
                # reader is finalized in the ensure below.
                return [ :heavy ] unless answer

                rows << answer
              when SQLITE_DONE then return [ :ok, rows ]
              when SQLITE_INTERRUPT, SQLITE_TOOBIG, SQLITE_NOMEM then return [ :heavy ]
              else return [ :failed, message_of(sqlite, handle) ]
              end
            end
          ensure
            sqlite.finalize.(reader) if reader
          end

          def step_all(sqlite, handle, sql)
            reader = compile(sqlite, handle, sql)
            return nil unless reader

            rc = sqlite.step.(reader)
            rc = sqlite.step.(reader) while rc == SQLITE_ROW
            rc
          ensure
            sqlite.finalize.(reader) if reader
          end

          def compile(sqlite, handle, sql)
            holder = Fiddle::Pointer.malloc(Fiddle::SIZEOF_VOIDP)
            return holder.ptr.to_i if sqlite.prepare_v2.(handle, sql, -1, holder, nil).zero?

            nil
          end

          # One row's cells, with the answer's running total carried through: the check sits between the cells, so a
          # row of two hundred blobs stops at the third (the expansion of the rest is never asked for) and the loop
          # stops before another row — the row and value caps cannot multiply in Ruby (the second review's blocker).
          # Only the strings' bytes count: the integers, floats and nils are fixed-width.
          def row(sqlite, reader, total)
            cells = {}
            (0...sqlite.column_count.(reader)).each do |i|
              value = value_of(sqlite, reader, i)
              total += value.is_a?(String) ? value.bytesize : 0
              return [ nil, total ] if total > TOTAL_LIMIT

              cells[name_of(sqlite, reader, i)] = value
            end
            [ cells, total ]
          end

          def name_of(sqlite, reader, i)
            # A C string sqlite NUL-terminates.
            pointer = sqlite.column_name.(reader, i)
            pointer.null? ? "" : Fiddle::Pointer.new(pointer).to_s.force_encoding(Encoding::UTF_8)
          end

          def value_of(sqlite, reader, i)
            case sqlite.column_type.(reader, i)
            when TYPE_INTEGER then sqlite.column_int64.(reader, i)
            when TYPE_FLOAT then sqlite.column_double.(reader, i)
            when TYPE_TEXT then bytes_of(sqlite.column_text.(reader, i), sqlite.column_bytes.(reader, i)).force_encoding(Encoding::UTF_8)
            when TYPE_BLOB then bytes_of(sqlite.column_blob.(reader, i), sqlite.column_bytes.(reader, i))
            end
          end

          # The `length` bytes sqlite hands over for a value — column_bytes counts them exactly, a NULL pointer or
          # an empty value reads "".
          def bytes_of(pointer, length)
            pointer.null? || length.zero? ? "" : Fiddle::Pointer.new(pointer, length).to_str(length)
          end

          def message_of(sqlite, handle)
            pointer = sqlite.errmsg.(handle)
            pointer.null? ? "" : Fiddle::Pointer.new(pointer).to_s.force_encoding(Encoding::UTF_8)
          end
      end
    end
  end
end
