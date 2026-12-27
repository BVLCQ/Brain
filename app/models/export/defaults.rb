# The exports' general folder, in `preferences.export_defaults["exports"]`: the one the owner chose, or none for Brain's own.
# This reads it; Preference writes it. Where each record last went is read from its own exports (Export.last_asked). `kinds` is
# where that was kept before, for a kind and not for a record: it is let stand, and nothing reads it.
class Export::Defaults
  KEY = "exports"
  KEYS = %w[ folder kinds ].freeze

  attr_reader :folder

  def initialize(bag)
    bag = {} unless bag.is_a?(Hash)
    @bag, @folder = bag, bag["folder"].presence
  end

  def self.current
    new(Preference.current.export_defaults.then { it[KEY] if it.is_a?(Hash) })
  end

  def with(folder:) = @bag.merge("folder" => folder).compact

  def self.valid?(bag)
    bag.nil? || (bag.is_a?(Hash) && (bag.keys - KEYS).empty? &&
      (bag["folder"].nil? || (bag["folder"].is_a?(String) && bag["folder"].start_with?("/") && bag["folder"].length <= LocalFolder::MAX_LENGTH)) &&
      (bag["kinds"].nil? || (bag["kinds"].is_a?(Hash) && bag["kinds"].values.all? { |goes| goes.is_a?(Hash) && goes.except("drive").values.all? { it.in?([ true, false ]) } && (goes["drive"].nil? || Doors::Attempt::DOC_ID.match?(goes["drive"].to_s)) })))
  end
end
