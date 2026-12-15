require "find"

module Brain2Import
  # A Brain 2 instance on disk (spec/09 §1), read and never written: the ledger, the plan and its log, the profile, the
  # RAW files and the config. Everything is read before anything is written, so a part that cannot be read stops the
  # import before it starts. What Brain 2 derives (FRESH/, the dashboard, the search index) and its memory bank are not
  # read.
  class Instance
    RAW = "vault/RAW"
    PROFILE = "vault/PROFILE"
    PLAN_LOG = "vault/PLANNING/log.md"

    # Larger RAW files are not copied; the check report lists them with the limit (spec/09 §3).
    MAX_FILE_BYTES = 100 * 1024 * 1024

    # RAW/<year>/<month>/<type>/…: the type folder gives the original's kind, the year and month its capture date.
    DATED = %r{\A(?<year>\d{4})/(?<month>\d{2})/(?<type>[^/]+)/}

    attr_reader :root, :ledger, :goals, :settings, :originals, :skipped_files

    def initialize(root)
      @root = Pathname(root).expand_path
      raise Brain::Extensions::Refused.new(:import_folder_missing, field: "folder", folder: @root.basename.to_s) unless @root.join("vault").directory?

      @ledger = Ledger.read(@root.join(Ledger::PATH)) if @root.join(Ledger::PATH).file?
      @ledger ||= Ledger.new("")
      @goals = GoalsFile.read(@root.join(GoalsFile::PATH))
      @settings = Settings.read(@root)
      @skipped_files = []
      @originals = read_originals
    end

    # PLANNING/log.md, one change a line (`AAAA-MM-DD · …`), without the heading.
    def plan_log
      path = root.join(PLAN_LOG)
      path.file? ? path.read(encoding: "UTF-8").split("\n").map(&:strip).grep(/\A\d{4}-\d{2}-\d{2}\b/) : []
    end

    # The curated profile text, PROFILE/*.md in name order.
    def profile
      root.join(PROFILE).glob("*.md").reject(&:symlink?).sort.map { it.read(encoding: "UTF-8").strip }.compact_blank.join("\n\n")
    end

    def to_h
      { plan: goals.to_h, plan_log:, profile:, settings: settings.to_h, originals: }
    end

    private
      # Every regular file under RAW/**, never following a symlink: a link (to a file or a folder) is skipped and listed,
      # so a link can never pull a file from outside the instance into Brain (spec/09 §1).
      def read_originals
        raw = root.join(RAW)
        return [] unless raw.exist? || raw.symlink?
        return skip(RAW, "symlink") && [] if raw.symlink?

        files = []
        Find.find(raw.to_s) do |path|
          relative = Pathname(path).relative_path_from(root.join("vault")).to_s
          stat = File.lstat(path)

          if stat.symlink?
            skip(relative, "symlink")
            Find.prune
          elsif stat.directory?
            Find.prune if File.basename(path).start_with?(".") && path != raw.to_s
          elsif stat.file? && !File.basename(path).start_with?(".")
            stat.size > MAX_FILE_BYTES ? skip(relative, "too_large", bytes: stat.size) : files << original(path, relative)
          end
        end
        files.sort_by { it["path"] }
      end

      def original(path, relative)
        dated = DATED.match(relative.delete_prefix("RAW/"))
        captured_on = Date.new(dated[:year].to_i, dated[:month].to_i, 1).iso8601 if dated && dated[:month].to_i.between?(1, 12)

        { "path" => relative, "file" => path, "filename" => File.basename(path), "type" => dated&.[](:type), "captured_on" => captured_on }
      end

      def skip(path, reason, **details)
        @skipped_files << { "path" => path, "reason" => reason, **details.transform_keys(&:to_s) }
      end
  end
end
