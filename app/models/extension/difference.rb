# What another version of an extension changes for him (P7-06c, ADR-0030 item 61), from what the two say of themselves (Offer.facts_of): what it asks
# for that the one he has does not, what agents may do without him from now on, what it asks no more, and what becomes of the records he has in it. It is all in the fingerprint
# his press has back (`shown`).
class Extension::Difference
  ASKS = %w[ reads hosts credential routines requires requires_capability pages ].freeze

  # A type of record, by the package's word for it, with how many of them he has. `change` is `new`, `gone` or `other`, and of an `other`:
  # the fields it shows no more, the `cut` ones, which it may show in part, and the states it has no more, those that are of another form or came to be required, by their words, whether it goes back to an older version of them, and the letters of its codes before and after, when they are others.
  # `stateless` is whether it has no states at all now, `pageless` whether the page it had is gone, and `hidden` how many of his records have something written that nothing will show whole.
  Type = Data.define(:name, :label, :change, :count, :hidden, :gone, :cut, :pageless, :states, :stateless, :other, :older, :prefix) do
    def initialize(hidden: 0, gone: [], cut: [], pageless: false, states: [], stateless: false, other: [], older: false, prefix: nil, **) = super
  end

  # What agents may do with the records of a type that no agent could before: make one, read them, write in `fields`, and take one from a state to another,
  # each a pair of their words, whose first is nil for where a new one begins. `his` are the ways only he had.
  Freed = Data.define(:name, :label, :create, :read, :fields, :his, :ways)
  NOTHING = { "his" => [], "fields" => {}, "agents" => { "create" => [], "revise" => [], "read" => false, "ways" => [], "back" => [] } }.freeze

  # What of a package's records the difference is made from, kept with the offer.
  def self.forms_of(package)
    package.types.to_h do |type|
      fields = type.fields.to_h { |name, field| [ name, { "label" => type.texts.dig("fields", name), "required" => field.required, "form" => Digest::SHA256.hexdigest([ field.type, field.required, field.property, field.to ].to_json) } ] }
      [ type.name, { "label" => type.label, "version" => type.schema_version, "prefix" => type.prefix, "fields" => fields, "draws" => (package.screens.draws if package.screens&.type == type).to_a, "states" => type.moves&.states.to_a.to_h { [ it, type.state_label(it) ] },
        "his" => ways_of(type.moves&.all.to_a.select(&:his?)), "agents" => agents_of(type, package.commands.select { it.type == type }) } ]
    end
  end

  # What the package's commands let an agent do with no yes of his: every one but a move that is his (Declarative::Command). `back` are the ways an undo goes, which is his
  # when the package keeps that way for him (ExtensionRecord#go_back).
  def self.agents_of(type, commands)
    acts = commands.group_by(&:act)
    makes = acts.values_at("create", "generate").compact.flatten
    ways = ways_of(acts["move"].to_a.map(&:move).reject(&:his?))
    start = [ nil, type.moves.start ] if type.moves && makes.any?
    { "create" => makes.flat_map(&:fields).uniq, "revise" => acts["revise"].to_a.flat_map(&:fields).uniq, "read" => acts.key?("show") || acts.key?("list"),
      "ways" => [ start, *ways ].compact, "back" => ways.map(&:reverse) - ways_of(type.moves&.all.to_a.select(&:his?)) }
  end

  def self.ways_of(moves) = moves.flat_map { it.from.product([ it.to ]) }
  private_class_method :agents_of, :ways_of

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
    @types ||= if known? then (@before["types"].keys | @after["types"].keys).filter_map { type_of(it, @before["types"][it], @after["types"][it]) }
    else Extension.uncached { records.distinct.pluck(:record_type) }.sort.filter_map { type_left(it, @after["types"][it]) }
    end
  end

  # Whether his records are offered for export first (P7-06g, ADR-0030 item 76): the new version hides something written in them, or nobody can say that it does not.
  def hides? = known? ? types.any? { it.hidden.positive? } : Extension.uncached { records.exists? }

  # By type, what agents may do from now on; with nothing to compare with, all of it, when he has records of the type.
  def freed
    @freed ||= @after["types"].filter_map { |name, is| freed_of(name, @before&.dig("types", name), is) }
  end

  def asks_more? = !known? || more.any? || skills.any? || freed.any? || types.any? { it.change == "new" }

  def shown = [ @extension.content_digest, @extension.enabled, known?, network_ends?, key_going, types.map(&:to_h), freed.map(&:to_h) ]

  private
    # An offer may have been read by a Brain that did not know of one of them yet.
    def apart(one, other) = ASKS.to_h { [ it, one["asks"][it].to_a - other["asks"][it].to_a ] }.compact_blank

    def type_of(name, was, is)
      return Type.new(name:, label: is["label"], change: "new", count: count_of(name)) if was.nil?
      return gone_type(name, was["label"]) if is.nil?

      dropped = was["fields"].keys - is["fields"].keys
      # A field its page draws less of than it did hides something, wherever else it still is; an offer read by a Brain before this one says nothing of its page.
      less = is["draws"] ? was["draws"].each_with_index.flat_map { |drawn, place| drawn - is["draws"][place].to_a }.uniq - dropped : []
      cut, unseen = less.partition { is["draws"].last.to_a.include?(it) }
      pageless = was["draws"].any? && is["draws"] == []
      other = is["fields"].reject { |field, now| was["fields"][field] ? was["fields"][field]["form"] == now["form"] : !now["required"] }.values.pluck("label")
      states = was["states"].except(*is["states"].keys).values
      older = is["version"] < was["version"]
      prefix = [ was["prefix"], is["prefix"] ] if was["prefix"] != is["prefix"]
      gone, cut = [ dropped + (pageless ? [] : unseen), cut ].map { |names| was["fields"].slice(*names).values.pluck("label") }
      changed_type(name, is, hides: dropped + less, gone:, cut:, pageless:, states:, other:, older:, prefix:)
    end

    # With nothing to compare with, what the records themselves say: what is written in them that the new version does not have, by the names it was written with.
    def type_left(name, is)
      return gone_type(name, name) if is.nil?

      own = records.where(record_type: name)
      fields, states, version = Extension.uncached { [ own.joins(", json_each(extension_records.document)").distinct.pluck(Arel.sql("json_each.key")), own.distinct.pluck(:state).compact, own.maximum(:schema_version) ] }
      gone = fields.sort - is["fields"].keys - [ ExtensionRecord::READ ]
      changed_type(name, is, hides: gone, gone:, states: states.sort - is["states"].keys, older: is["version"] < version)
    end

    def gone_type(name, label) = count_of(name).then { |count| Type.new(name:, label:, change: "gone", count:, hidden: count) }

    # `hides` are the fields by name, and `gone` and `cut` what those are called.
    def changed_type(name, is, hides:, gone:, states:, older:, cut: [], pageless: false, other: [], prefix: nil)
      return unless older || prefix || [ hides, other, states ].any?(&:any?)

      stateless = states.any? && is["states"].empty?
      Type.new(name:, label: is["label"], change: "other", count: count_of(name), hidden: hidden_in(name, hides, stateless), gone:, cut:, pageless:, states:, stateless:, other:, older:, prefix:)
    end

    def hidden_in(name, fields, stateless)
      own = records.where(record_type: name)
      written = fields.map { own.where("json_extract(document, ?) IS NOT NULL", %($."#{it}")) }
      written << own.where.not(state: nil) if stateless
      written.any? ? Extension.uncached { written.reduce(:or).count } : 0
    end

    # A field that is new has nothing of his in it, and is said by nobody. A way that was his is so whatever the move is called, and one that begins a new record in
    # a state only he took one to is a way there too.
    def freed_of(name, was, is)
      return if was.nil? && count_of(name).zero?

      had, may = (was || NOTHING)["agents"], is["agents"]
      fields = (may["create"] - had["create"]) | (may["revise"] - had["revise"])
      fields &= was["fields"].keys if was
      ways, kept = may["ways"] - had["ways"], (was || NOTHING)["his"]
      his = ways.select { |from, to| kept.include?([ from, to ]) || (from.nil? && kept.any? { |_, his_state| his_state == to }) } | ((may["back"] - had["back"]) & kept)
      ways = ways.reject { |from, _| from.nil? } | his if had["create"].empty?
      create, read = may["create"].any? && had["create"].empty?, may["read"] && !had["read"]
      return unless create || read || [ fields, his, ways ].any?(&:any?)

      states = { **was.to_h["states"].to_h, **is["states"] }
      Freed.new(name:, label: is["label"], create:, read:, fields: is["fields"].slice(*fields).values.pluck("label"), his: his.map { |way| states.values_at(*way) }, ways: (ways - his).map { |way| states.values_at(*way) })
    end

    def count_of(name) = Extension.uncached { records.where(record_type: name).count }
    def records = ExtensionRecord.where(extension: @extension.name)
end
