# Auto-sync's settings, as the owner sets them on Rotina (spec/07 §5): whether the routine runs by itself, whether it
# catches up once after the machine slept, the times it runs, in the machine's zone ("HH:MM"), besides the default
# (before the day's first shift), and whether it takes the focus blocks of closed tasks out of his calendar by itself (P-11), which he
# turns off on Foco. They live in `preferences.auto_sync`, one JSON bag the settings' editor alone writes
# (Preference), so this reads one and never writes.
class AutoSync::Settings
  TIME = /\A(?:[01][0-9]|2[0-3]):[0-5][0-9]\z/
  # How many times a day the owner may set: the list is capped as every list is (review-pitfalls 3).
  TIMES_MAX = 12
  KEYS = %w[ enabled catch_up times remove_closed ].freeze

  attr_reader :enabled, :catch_up, :times, :remove_closed

  # A bag with nothing in it is the fresh install's: off, catching up once when on, no time of its own, and what P-11 rules on.
  def initialize(hash)
    hash = hash.is_a?(Hash) ? hash : {}
    @enabled = hash["enabled"] == true
    @catch_up = hash.fetch("catch_up", true) != false
    @remove_closed = hash.fetch("remove_closed", true) != false
    @times = Array(hash["times"]).select { it.is_a?(String) && TIME.match?(it) }.uniq.sort.freeze
  end

  # The owner's settings as they are now.
  def self.current
    new(Preference.current.auto_sync)
  end

  def enabled?
    enabled
  end

  def catch_up?
    catch_up
  end

  def remove_closed? = remove_closed

  # The settings with some of them changed: `nil` leaves one as it is.
  def with(enabled: nil, catch_up: nil, times: nil, remove_closed: nil)
    AutoSync::Settings.new("enabled" => enabled.nil? ? self.enabled : enabled, "catch_up" => catch_up.nil? ? self.catch_up : catch_up,
      "times" => times || self.times, "remove_closed" => remove_closed.nil? ? self.remove_closed : remove_closed)
  end

  # What the preference keeps and the event records. `remove_closed` is there only once he turned it off, so a row and an event from before
  # it existed read the same as now.
  def state
    { "enabled" => enabled, "catch_up" => catch_up, "times" => times, **({ "remove_closed" => false } unless remove_closed).to_h }
  end

  # Whether a bag is one Brain may keep: known keys only, booleans for the switches, at most TIMES_MAX valid times, each once.
  def self.valid?(hash)
    hash.is_a?(Hash) && (hash.keys - KEYS).empty? &&
      %w[ enabled catch_up remove_closed ].all? { |key| hash[key].nil? || hash[key] == true || hash[key] == false } &&
      (hash["times"].nil? || (hash["times"].is_a?(Array) && hash["times"].size <= TIMES_MAX && hash["times"].uniq == hash["times"] &&
        hash["times"].all? { |time| time.is_a?(String) && TIME.match?(time) }))
  end
end
