module Focus
  # An event of his calendar as the page names it for him to find: its day, its times and its title. Of one that is not as Brain wrote it,
  # what the agent read: a whole day, no time Brain can read, or no title, since another one is his own words (Doors::Calendar).
  class Named
    attr_reader :id, :title, :from, :to

    def initialize(event, zone)
      @id, @title = event["id"], event["title"]&.gsub(/\p{C}/, " ")&.squish
      @whole_day = event["start"].to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)
      @from, @to = event.values_at("start", "end").map { zone.iso8601(it.to_s) }
    rescue ArgumentError
      @from = @to = nil
    end

    def whole_day? = @whole_day
    def begun?(now) = from.present? && from <= now
    def to_h = { "id" => id, "title" => title, "start" => from&.iso8601, "end" => to&.iso8601 }.compact
  end
end
