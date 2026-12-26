# What the exports remember (J-03), in `preferences.export_defaults["exports"]`: the folder the owner chose, or none for
# Brain's own, and where each kind last went. This reads it; Preference writes it.
class Export::Defaults
  KEY = "exports"
  KEYS = %w[ folder kinds ].freeze

  attr_reader :folder, :kinds

  def initialize(bag)
    bag = {} unless bag.is_a?(Hash)
    @folder, @kinds = bag["folder"].presence, bag["kinds"].is_a?(Hash) ? bag["kinds"] : {}
  end

  def self.current
    new(Preference.current.export_defaults.then { it[KEY] if it.is_a?(Hash) })
  end

  # A kind never exported goes to the folder: the only destination that asks nobody.
  def local?(kind) = kinds.dig(kind, "local") != false

  # The id of the Drive folder a kind is to go to as it last did; nil when it did not go to Drive.
  def drive(kind) = (drive_folder(kind) if kinds.dig(kind, "asked") != false)

  # The last folder it went to there, remembered though the exports since stayed here (J-03).
  def drive_folder(kind) = kinds.dig(kind, "drive")

  # The kinds with one that went to the folder, and to this one of Drive, or to none.
  def gone(kind, drive:)
    folder = drive || drive_folder(kind)
    kinds.merge(kind => { "local" => true, "drive" => folder, "asked" => (false if folder && drive.nil?) }.compact)
  end

  def with(folder: @folder, kinds: @kinds) = { "folder" => folder, "kinds" => kinds }.compact

  def self.valid?(bag)
    bag.nil? || (bag.is_a?(Hash) && (bag.keys - KEYS).empty? &&
      (bag["folder"].nil? || (bag["folder"].is_a?(String) && bag["folder"].start_with?("/") && bag["folder"].length <= LocalFolder::MAX_LENGTH)) &&
      (bag["kinds"].nil? || (bag["kinds"].is_a?(Hash) && bag["kinds"].values.all? { |goes| goes.is_a?(Hash) && goes.except("drive").values.all? { it.in?([ true, false ]) } && (goes["drive"].nil? || Doors::Attempt::DOC_ID.match?(goes["drive"].to_s)) })))
  end
end
