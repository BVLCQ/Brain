# What another version of an extension changes for him (P7-06c, ADR-0030 item 61), from what the two say of themselves (Offer.facts_of): what it asks
# for that the one he has does not, what it asks no more, and what becomes of the records he has in it. It is all in the fingerprint
# his press has back (`shown`).
class Extension::Difference
  ASKS = %w[ reads hosts credential routines requires requires_capability ].freeze

  # A type of record, by the package's word for it, with how many of them he has. `change` is `new`, `gone` or `other`, and of an `other`:
  # the fields and the states it has no more, those that are of another form or came to be required, by their words, and whether it goes back to an older version of them.
  Type = Data.define(:name, :label, :change, :count, :gone, :states, :other, :older)

  # What of a package's records the difference is made from, kept with the offer.
  def self.forms_of(package)
    package.types.to_h do |type|
      fields = type.fields.to_h { |name, field| [ name, { "label" => type.texts.dig("fields", name), "required" => field.required, "form" => Digest::SHA256.hexdigest([ field.type, field.required, field.property, field.to ].to_json) } ] }
      [ type.name, { "label" => type.label, "version" => type.schema_version, "fields" => fields, "states" => type.moves&.states.to_a.to_h { [ it, type.state_label(it) ] } } ]
    end
  end

  # `before` is nil when the version he has is not loaded, so nobody can say what it asked.
  def initialize(extension, before, after)
    @extension, @before, @after = extension, before, after
  end

  def known? = !@before.nil?

  # What each of ASKS has more, or less, by kind; the kinds with nothing are not there.
  def more = known? ? apart(@after, @before) : {}
  def less = known? ? apart(@before, @after) : {}

  # The skills whose text is new or another: no agent gets them until he reads them. And those that are gone.
  def skills = known? ? @after["skills"].reject { |name, text| @before["skills"][name] == text }.keys : []
  def skills_gone = known? ? @before["skills"].keys - @after["skills"].keys : []

  # Whether his yes to the network ends with it, and the host of a key that goes.
  def network_ends? = @extension.network_ends_with?(@after["asks"]["hosts"], @after["asks"]["credential"].first)
  def key_going = @extension.key? ? @extension.key_hosts - @after["asks"]["credential"] : []

  def types
    @types ||= known? ? (@before["types"].keys | @after["types"].keys).filter_map { type_of(it, @before["types"][it], @after["types"][it]) } : []
  end

  def asks_more? = !known? || more.any? || skills.any? || types.any? { it.change == "new" }

  def shown = [ @extension.content_digest, @extension.enabled, known?, network_ends?, key_going, types.map(&:to_h) ]

  private
    def apart(one, other) = ASKS.to_h { [ it, one["asks"][it] - other["asks"][it] ] }.compact_blank

    def type_of(name, was, is)
      return Type.new(name:, label: is["label"], change: "new", count: count_of(name), gone: [], states: [], other: [], older: false) if was.nil?
      return Type.new(name:, label: was["label"], change: "gone", count: count_of(name), gone: [], states: [], other: [], older: false) if is.nil?

      gone = was["fields"].except(*is["fields"].keys).values.pluck("label")
      other = is["fields"].reject { |field, now| was["fields"][field] ? was["fields"][field]["form"] == now["form"] : !now["required"] }.values.pluck("label")
      states = was["states"].except(*is["states"].keys).values
      older = is["version"] < was["version"]
      Type.new(name:, label: is["label"], change: "other", count: count_of(name), gone:, states:, other:, older:) if older || [ gone, other, states ].any?(&:any?)
    end

    def count_of(name) = Extension.uncached { ExtensionRecord.where(extension: @extension.name, record_type: name).count }
end
