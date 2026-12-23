# frozen_string_literal: true

require "fileutils"
require "pathname"

module Brain
  module Updater
    # A consistent copy of Brain's SQLite files, made with Brain stopped (spec/08 §5 rule 1): each database goes through
    # SQLite's own `VACUUM INTO`, which reads the main file and its write-ahead log and writes one whole file with no -wal
    # beside it. The live files are opened read-only and never written. Run as a script (`ruby -rbundler/setup snapshot.rb
    # copy <from> <to>`, `settle <folder>` or `quiet <folder>`) from a release's own bundle, since the updater itself has no gems.
    module Snapshot
      Refused = Class.new(StandardError)

      MAIN = /\.sqlite3\z/
      # What the script answers when a database is still open somewhere (sysexits' "try again").
      IN_USE = 75
      SIDE = /\.sqlite3-(?:wal|shm|journal)\z/

      module_function

      def copy(from, to)
        require "sqlite3"
        from, to = Pathname(from), Pathname(to)
        to.mkpath(mode: 0o700)
        entries = from.children.sort
        entries.each { |entry| raise Refused, "#{entry.basename} is not a file" unless entry.file? }
        mains = entries.select { it.basename.to_s.match?(MAIN) }
        entries.select { it.basename.to_s.match?(SIDE) }.each do |side|
          raise Refused, "#{side.basename} has no main file" unless mains.any? { |main| side.basename.to_s.start_with?("#{main.basename}-") }
        end

        entries.each do |entry|
          target = to.join(entry.basename)
          if entry.basename.to_s.match?(MAIN)
            with(entry, readonly: true) { it.execute("VACUUM INTO ?", [ target.to_s ]) }
            check!(target)
          elsif !entry.basename.to_s.match?(SIDE)
            FileUtils.cp(entry, target)
          end
          File.chmod(0o600, target) if target.file?
        end
      end

      # After a migration: every write-ahead log folded into its main file and gone (the journal mode goes back to the
      # default for the moment; Rails sets WAL again on its first connection), every database sound.
      def settle(folder)
        require "sqlite3"
        folder = Pathname(folder)
        folder.children.select { it.basename.to_s.match?(MAIN) }.each do |file|
          with(file) do |db|
            db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
            db.journal_mode = "delete"
          end
          check!(file)
          # What a migration cut short leaves of its own shared-memory file means nothing once the log is gone.
          shm = file.sub_ext(".sqlite3-shm")
          shm.delete if shm.exist? && !file.sub_ext(".sqlite3-wal").exist?
        end
        left = folder.children.select { it.basename.to_s.match?(SIDE) }
        raise Refused, "#{left.map { it.basename }.join(", ")} left beside the migrated databases" if left.any?
      end

      # Whether nobody else has a database of the folder open, in any process: SQLite lets one out of WAL only to a connection
      # that has it alone, and then folds the log in and removes its side files itself. false when somebody does. Each goes
      # back to WAL at Rails' next connection.
      def quiet(folder)
        require "sqlite3"
        Pathname(folder).children.select { it.basename.to_s.match?(MAIN) }.each do |file|
          mode = with(file) { it.get_first_value("PRAGMA journal_mode = DELETE") }
          raise Refused, "#{file.basename} stayed in #{mode}" unless mode == "delete"
        end
        true
      rescue SQLite3::BusyException, SQLite3::LockedException
        false
      end

      def check!(file)
        answer = with(file, readonly: true) { it.get_first_value("PRAGMA quick_check") }
        raise Refused, "#{file.basename} did not pass SQLite's quick check" unless answer == "ok"
      end

      # The database opened for the block and closed after it, answering the block's value.
      def with(file, readonly: false)
        db = SQLite3::Database.new(file.to_s, readonly:)
        yield db
      ensure
        db&.close
      end

      if $PROGRAM_NAME == __FILE__
        begin
          verb, *arguments = ARGV
          case verb
          when "copy" then copy(*arguments)
          when "quiet" then quiet(*arguments) || exit(IN_USE)
          else settle(*arguments)
          end
        rescue StandardError => error
          warn "#{error.class}: #{error.message}"
          exit 1
        end
      end
    end
  end
end
