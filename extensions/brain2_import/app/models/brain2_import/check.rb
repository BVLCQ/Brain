require "tmpdir"

module Brain2Import
  # The check report (C-07, spec/09 §3, §5): imports a Brain 2 instance into a fresh database of its own, with its own
  # file store, both in a folder outside the repository, and reports what the owner can recognise — events by type
  # (Brain 2's count beside the imported one), open items, goals with progress and health, the highest code of each
  # sequence and the legacy forms found, and the files copied, skipped and missing. The report goes to the terminal and
  # to a file beside that database; it never leaves the machine and never enters the repository. The database this
  # checkout serves is never touched.
  class Check
    DIR_VARIABLE = "BRAIN_IMPORT_CHECK_DIR"
    REPORT = "relatorio.md"
    DATABASE = "brain3.sqlite3"

    attr_reader :folder, :run_dir, :report, :result, :numbers, :error

    def initialize(folder, dir: ENV[DIR_VARIABLE].presence || File.join(Dir.tmpdir, "brain-import-check"))
      @folder = File.expand_path(folder.to_s)
      @run_dir = File.join(File.expand_path(dir), Time.now.utc.strftime("%Y%m%dT%H%M%S%6NZ"))
      refuse_inside_repository
    end

    def run
      FileUtils.mkdir_p(run_dir)
      in_fresh_database do
        Brain::Extensions::CoreImport.at_the_terminal do
          @import = Import::V2.new(folder)
          @result = @import.run.result
          @numbers = Brain::Extensions::CoreImport.numbers
        end
      end
    # Whatever stopped the import is the report's answer: nothing was imported, and it says why.
    rescue StandardError => error
      @error = error
    ensure
      write_report if File.directory?(run_dir)
    end

    def ok?
      error.nil?
    end

    def report_path
      File.join(run_dir, REPORT)
    end

    private
      # Inside this checkout, the report or the database could be committed by mistake: refused (spec/09 §5).
      def refuse_inside_repository
        root = File.expand_path(Rails.root.to_s)
        if run_dir == root || run_dir.start_with?("#{root}/")
          raise Brain::Extensions::Refused.new(:import_check_inside_repository, field: "dir", variable: DIR_VARIABLE)
        end
      end

      def in_fresh_database
        connected, service = ActiveRecord::Base.connection_db_config, ActiveStorage::Blob.service
        ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: File.join(run_dir, DATABASE))
        ActiveRecord::Tasks::DatabaseTasks.load_schema(ActiveRecord::Base.connection_db_config)
        ActiveStorage::Blob.service = ActiveStorage::Service::DiskService.new(root: File.join(run_dir, "files")).tap { it.name = service.name }
        yield
      ensure
        ActiveStorage::Blob.service = service
        ActiveRecord::Base.establish_connection(connected)
      end

      def write_report
        @report = Report.new(self).to_s
        File.write(report_path, report)
      end
  end
end
