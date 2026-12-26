module Brain2Import
  # Brain 2's config, mapped to Brain's settings (spec/09 §1): `config/brain.toml` names the owner and the work hours,
  # which become shifts (B-14: several a day, no lunch, so a lunch break splits the day in two); `config/watch.toml`
  # lists the sources, which become Source rows. Brain 2's defaults (config.DEFAULTS) fill what the file leaves out.
  class Settings
    BRAIN = "config/brain.toml"
    WATCH = "config/watch.toml"

    OWNER = { "id" => "eu", "name" => "Dono do cérebro" }.freeze
    WORK = { "days" => [ 1, 2, 3, 4, 5 ], "start" => "09:00", "end" => "18:00", "lunch" => "12:00-13:00" }.freeze
    TIME = /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/

    # watch.is_enabled: a source with no `enabled` is on; a TOML boolean is what it says; a string is on only when it is
    # one of these, and anything else — `no`, `off`, `disabled`, a typo — turns it off (#247), as do numbers but 1.
    ENABLED_ON = %w[ true 1 sim yes on y ativa ativo ].freeze

    attr_reader :owner, :shifts, :sources, :skipped_sources

    def self.read(root)
      new(brain: toml(File.join(root, BRAIN)), watch: toml(File.join(root, WATCH)))
    end

    def self.toml(path)
      File.file?(path) ? Toml.parse(File.read(path, encoding: "UTF-8")) : {}
    rescue Toml::Unreadable => error
      raise Brain::Extensions::Refused.new(:import_config_unreadable, field: "config", file: File.basename(path), reason: error.message)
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
      @owner = OWNER.merge(brain["owner"].is_a?(Hash) ? brain["owner"].slice("id", "name").transform_values(&:to_s) : {})
      @shifts = shifts_of(WORK.merge(brain["work"].is_a?(Hash) ? brain["work"] : {}))
      @sources, @skipped_sources = sources_of(Array(watch["source"]).grep(Hash))
    end

    def to_h
      JSON.parse({ owner:, shifts:, sources:, skipped_sources: }.to_json, freeze: true)
    end

    private
      def shifts_of(work)
        start, finish = work["start"].to_s, work["end"].to_s
        return [] unless TIME.match?(start) && TIME.match?(finish) && start != finish

        pieces = split_by_lunch(start, finish, work["lunch"].to_s)
        Array(work["days"]).grep(Integer).select { it.between?(1, 7) }.uniq.sort.flat_map do |weekday|
          pieces.map { |from, to| { "weekday" => weekday, "start_time" => from, "end_time" => to } }
        end
      end

      def split_by_lunch(start, finish, lunch)
        from, to = lunch.split("-", 2).map(&:strip)
        if TIME.match?(from.to_s) && TIME.match?(to.to_s) && start < from && from < to && to < finish
          [ [ start, from ], [ to, finish ] ]
        else
          [ [ start, finish ] ]
        end
      end

      def sources_of(rows)
        rows.partition { it["key"].present? && it["kind"].present? }.then do |kept, skipped|
          [ kept.map { source_of(it) }, skipped.map { it.slice("key", "kind").transform_values(&:to_s) } ]
        end
      end

      # `fields` is all else he wrote of it, which says what is read there (Brain2::SourceWords).
      def source_of(row)
        { "key" => row["key"].to_s, "kind" => row["kind"].to_s, "window" => row["window"]&.to_s, "enabled" => self.class.enabled?(row), "fields" => row.except("key", "kind", "window", "enabled") }
      end
  end
end
