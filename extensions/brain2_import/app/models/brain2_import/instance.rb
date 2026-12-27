module Brain2Import
  # A Brain 2 instance on disk (spec/09 §1), read and never written (Folder): the ledger, the plan and its log, the profile, the
  # RAW files and the config. Everything is read before anything is written, so a part that cannot be read stops the
  # import before it starts. What Brain 2 derives (the dashboard, the search index) and its memory bank are not
  # read (its screens in FRESH/ only for his own marks, Marks), and neither is the file of its keys and passwords. What is read and becomes nothing is in `left`, by name.
  class Instance
    MAX_FILE_BYTES = Folder::MAX_FILE_BYTES

    # RAW/<year>/<month>/<type>/…: the type folder gives the original's kind, the year and month its capture date.
    DATED = %r{\A(?<year>\d{4})/(?<month>\d{2})/(?<type>[^/]+)/}

    attr_reader :folder, :ledger, :goals, :settings, :originals, :skipped_files, :fingerprint, :profile, :plan_log

    def initialize(root)
      @folder = Folder.new(root)
      entries = folder.entries
      @fingerprint = folder.fingerprint(entries)
      @ledger = folder.part(:ledger).then { it ? Ledger.read(it) : Ledger.new("") }.tap(&:refuse_unnamed)
      @goals = GoalsFile.new(folder.text(:plan))
      @settings = Settings.read(brain: folder.text(:brain), watch: folder.text(:watch))
      @profile = folder.profile
      @plan_log, @log_left = read_log(folder.text(:plan_log))
      left, coming = entries.partition(&:left_out)
      @skipped_files = left.map { { "path" => it.path, "reason" => it.left_out, **({ "bytes" => it.stat.size } if it.left_out == "too_large").to_h } }
      @originals = coming.map { original(it) }
    end

    def root = folder.root

    # What Brain 2's screens, the plan, its log, the config and the ledger say that no record of Brain takes, each
    # `{ "record", "rule" }`, for the gate and the report.
    def left
      @left ||= [ *Marks.new(folder, ledger).left, *goals.left, *@log_left, *settings.left, *owner_name_left, *ledger.left ]
    end

    def to_h
      { plan: goals.to_h, plan_log:, profile:, settings: settings.to_h, originals:, left: }
    end

    private
      # The name he has in the history is the one that comes.
      def owner_name_left
        name = ledger.name_of_person(settings.owner["id"])
        name && settings.owner_name && settings.owner_name != name ? [ { "record" => "brain.toml: owner.name", "rule" => "config_left" } ] : []
      end

      # PLANNING/log.md: one change a line (`AAAA-MM-DD · …`), under its heading, and the lines that are none.
      def read_log(text)
        lines = text.split("\n").map(&:strip)
        others = lines.each_index.reject { lines[it].match?(/\A(?:\d{4}-\d{2}-\d{2}\b|#+\s|\z)/) }
        [ lines.grep(/\A\d{4}-\d{2}-\d{2}\b/), GoalsFile.lines_left("log.md", others.map(&:succ)) ]
      end

      def original(entry)
        dated = DATED.match(entry.path.delete_prefix("RAW/"))
        captured_on = Date.new(dated[:year].to_i, dated[:month].to_i, 1).iso8601 if dated && dated[:month].to_i.between?(1, 12)

        { "path" => entry.path, "file" => entry.file, "filename" => File.basename(entry.file), "type" => dated&.[](:type), "captured_on" => captured_on }
      end
  end
end
