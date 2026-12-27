module Brain2Import
  # Brain 2's config, mapped to Brain's settings (spec/09 §1): `config/brain.toml` names the owner and the work hours,
  # which become shifts (B-14: several a day, no lunch, so a lunch break splits the day in two); `config/watch.toml`
  # lists the sources, which become Source rows. The hour of the daily run, the day and the number of the copies and the
  # folder of the opportunities come too (P9-02), and none of them turns anything on. Brain 2's defaults (config.DEFAULTS)
  # fill what the file leaves out of the owner and the work hours. Every other thing the two say is in `left` by its name,
  # never its value, with what he can do about it.
  class Settings
    BRAIN = "config/brain.toml"
    WATCH = "config/watch.toml"

    OWNER = { "id" => "eu", "name" => "Dono do cérebro" }.freeze
    WORK = { "days" => [ 1, 2, 3, 4, 5 ], "start" => "09:00", "end" => "18:00", "lunch" => "12:00-13:00" }.freeze
    TIME = /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/

    # Why the keys of a table stay behind; of any other table, `config_left`.
    TABLES = { "memory" => "config_memory", "focus" => "config_doors", "publish" => "config_doors", "oppdrive" => "config_doors",
      **%w[ timezone vacations outbound feedback tui open ].index_with { "config_gone" } }.freeze
    # Brain 2's own words for no daily run.
    NO_SCHEDULE = %w[ off nao-agendar ].freeze
    MEMORY = %w[ llm_provider embeddings_provider embeddings_model embeddings_base_url reranker_provider reranker_model reranker_base_url ].freeze

    # watch.is_enabled: a source with no `enabled` is on; a TOML boolean is what it says; a string is on only when it is
    # one of these, and anything else — `no`, `off`, `disabled`, a typo — turns it off (#247), as do numbers but 1.
    ENABLED_ON = %w[ true 1 sim yes on y ativa ativo ].freeze

    # His name as the file says it, or nil when it does not.
    attr_reader :owner_name

    attr_reader :owner, :shifts, :sources, :skipped_sources, :left

    # Which provider, model and address each part of the memory had, for the keys (Keys): the import does not bring them.
    attr_reader :memory

    # The two files' texts, each empty when the instance has none.
    def self.read(brain:, watch:)
      new(brain: toml(brain, BRAIN), watch: toml(watch, WATCH))
    end

    # Refused by the line alone: the parser's own reason is in English and may repeat what he wrote.
    def self.toml(text, path)
      Toml.parse(text)
    rescue Toml::Unreadable => error
      raise Brain::Extensions::Refused.new(:import_config_unreadable, field: "config", file: File.basename(path), line: error.line)
    end

    def self.enabled?(source)
      value = source["enabled"]

      case value
      when nil then true
      when true, false then value
      when String then ENABLED_ON.include?(value.strip.downcase)
      when Integer then value == 1
      else false
      end
    end

    def initialize(brain:, watch:)
      @brain = brain
      @routine, @backup, @opportunity_folder = routine_of(table("runner")), backup_of(table("backup")), folder_of(table("oppdrive"))
      @memory = table("memory").slice(*MEMORY).select { |_, value| value.is_a?(String) && value.present? }
      @left = left_of(brain, watch)
      @owner = OWNER.merge(brain["owner"].is_a?(Hash) ? brain["owner"].slice("id", "name").transform_values(&:to_s) : {})
      @owner_name = brain["owner"]["name"].presence&.to_s if brain["owner"].is_a?(Hash)
      @shifts = shifts_of(WORK.merge(brain["work"].is_a?(Hash) ? brain["work"] : {}))
      @sources, @skipped_sources = sources_of(Array.wrap(watch["source"]))
    end

    def to_h
      JSON.parse({ owner:, shifts:, sources:, skipped_sources:, routine: @routine, backup: @backup, opportunity_folder: @opportunity_folder }.to_json, freeze: true)
    end

    private
      def table(name) = @brain[name].is_a?(Hash) ? @brain[name] : {}

      def routine_of(runner) = { "time" => runner["schedule"] }.select { |_, time| time.is_a?(String) && TIME.match?(time) }

      # As the file says them: whether Backup offers such a day or number is the Core's to say.
      def backup_of(backup) = backup.slice("weekday", "keep")

      # The address or the id of one folder of Drive, on one line.
      def folder_of(oppdrive)
        oppdrive["root"].then { it.strip if it.is_a?(String) && it.present? && it.bytesize <= 2_000 && !it.match?(/[[:cntrl:]\u2028\u2029]/) }
      end

      def left_of(brain, watch)
        keys_in(brain).map { |table, key| { "record" => "brain.toml: #{[ table, key ].compact.join(".")}", "rule" => rule_of(table, key) } } +
          watch.except("source").keys.map { { "record" => "watch.toml: #{it}", "rule" => "config_left" } }
      end

      # Every key he has there, table by table, but for what comes and what is as Brain already has it.
      def keys_in(brain)
        came = { "owner" => OWNER.keys, "work" => WORK.keys, "runner" => (%w[ schedule ] if no_schedule?), "backup" => @backup.keys + off("backup"),
          "oppdrive" => off("oppdrive") + [ ("root" if @opportunity_folder || table("oppdrive")["root"] == "") ] }
        brain.flat_map { |table, held| held.is_a?(Hash) ? (held.keys - Array(came[table])).map { [ table, it ] } : [ [ table, nil ] ] }
      end

      def off(door) = table(door)["enabled"] == false ? %w[ enabled ] : []
      def no_schedule? = table("runner")["schedule"].to_s.strip.in?([ "", *NO_SCHEDULE ])

      def rule_of(table, key)
        if [ table, key ] == %w[ runner schedule ] && @routine.any? then "auto_sync_off"
        elsif [ table, key ] == %w[ backup enabled ] then "config_doors"
        else TABLES.fetch(table, "config_left")
        end
      end

      def work_unread(field = nil)
        @left << { "record" => [ "brain.toml: work", field ].compact.join("."), "rule" => "work_unread" }
      end

      def shifts_of(work)
        start, finish = work["start"].to_s, work["end"].to_s
        return [].tap { work_unread } unless TIME.match?(start) && TIME.match?(finish) && start != finish

        pieces = split_by_lunch(start, finish, work["lunch"].to_s)
        days, others = Array.wrap(work["days"]).partition { it.is_a?(Integer) && it.between?(1, 7) }
        work_unread("days") if others.any?
        days.uniq.sort.flat_map do |weekday|
          pieces.map { |from, to| { "weekday" => weekday, "start_time" => from, "end_time" => to } }
        end
      end

      def split_by_lunch(start, finish, lunch)
        from, to = lunch.split("-", 2).map(&:strip)
        if TIME.match?(from.to_s) && TIME.match?(to.to_s) && start < from && from < to && to < finish
          [ [ start, from ], [ to, finish ] ]
        else
          work_unread("lunch") if lunch.present?
          [ [ start, finish ] ]
        end
      end

      # One without its key or its kind is known by the other, or by its place in the list.
      def sources_of(rows)
        kept, skipped = rows.each.with_index(1).partition { |row, _| row.is_a?(Hash) && row["key"].present? && row["kind"].present? }
        [ kept.map { source_of(it.first) }, skipped.map { |row, place| { "key" => (row.values_at("key", "kind").find(&:present?) if row.is_a?(Hash))&.to_s || "watch.toml: #{place}" } } ]
      end

      # `fields` is all else he wrote of it, which says what is read there (Brain2::SourceWords).
      def source_of(row)
        { "key" => row["key"].to_s, "kind" => row["kind"].to_s, "window" => row["window"]&.to_s, "enabled" => self.class.enabled?(row), "fields" => row.except("key", "kind", "window", "enabled") }
      end
  end
end
