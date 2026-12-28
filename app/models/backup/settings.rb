# The backup's settings, as the owner sets them on Configurações › Backup (spec/06 §6): the folder the copies go to, the day
# and the time of the weekly one, and how many are kept. They live in `preferences.export_defaults["backup"]`, one bag the
# page's form alone writes (Preference#arrange_backup), so this reads one and never writes. The weekly copy's switch is the
# door's, on Portas.
class Backup::Settings
  KEY = "backup"
  KEYS = %w[ folder weekday time keep since ].freeze
  TIME = AutoSync::Settings::TIME
  # How many copies may be kept, the owner's pick's own three.
  KEEPS = [ 4, 8, 12 ].freeze
  # Brain 2's defaults: Sundays, eight copies; and the pick's hour.
  DEFAULTS = { "weekday" => 7, "time" => "03:00", "keep" => 8 }.freeze

  # `folder` is nil for the default one, which follows the data folder (Backup::Folder.default). `since` is when the day or
  # the time last changed: an hour that had already passed then is not a missed copy.
  attr_reader :folder, :weekday, :time, :keep, :since

  def initialize(hash)
    hash = hash.is_a?(Hash) ? hash : {}
    @folder = hash["folder"].presence
    @weekday = (1..7).include?(hash["weekday"]) ? hash["weekday"] : DEFAULTS["weekday"]
    @time = TIME.match?(hash["time"].to_s) ? hash["time"] : DEFAULTS["time"]
    @keep = KEEPS.include?(hash["keep"]) ? hash["keep"] : DEFAULTS["keep"]
    @since = hash["since"].presence
  end

  def self.current
    new(Preference.current.export_defaults.then { it[KEY] if it.is_a?(Hash) })
  end

  # What the preference keeps and the event records.
  def state
    { "folder" => folder, "weekday" => weekday, "time" => time, "keep" => keep }
  end

  # Of what somebody wrote elsewhere, what Backup offers here.
  def offered(others) = others.to_h.select { |key, value| self.class.valid?(state.merge(key => value)) }

  def same_schedule?(other)
    [ weekday, time ] == [ other.weekday, other.time ]
  end

  # Whether a bag is one Brain may keep: known keys only, each of its kind.
  def self.valid?(hash)
    hash.nil? || (hash.is_a?(Hash) && (hash.keys - KEYS).empty? &&
      (hash["folder"].nil? || (hash["folder"].is_a?(String) && hash["folder"].start_with?("/") && hash["folder"].length <= Backup::Folder::MAX_LENGTH)) &&
      (1..7).include?(hash["weekday"]) && hash["time"].is_a?(String) && TIME.match?(hash["time"]) && KEEPS.include?(hash["keep"]) &&
      (hash["since"].nil? || hash["since"].is_a?(String)))
  end
end
