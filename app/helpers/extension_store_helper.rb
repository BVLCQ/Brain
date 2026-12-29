# What an extension of the catalog asks for, in Brain's words (R3): each name in it is of the catalog's file, so it is marked as somebody
# else's, but for the areas of the Core and the extensions that are here.
module ExtensionStoreHelper
  # One line for a card.
  def store_asks(card)
    parts = [ t("configurations.extension_stores.asks.reads", what: store_reads(card.of("reads"))),
      t("configurations.extension_stores.asks.hosts", what: store_words(card.of("hosts")) || t("configurations.extension_stores.asks.none")),
      t("configurations.extension_stores.asks.routines", count: card.of("routines").size) ]
    parts << t("configurations.extension_stores.asks.skills", count: card.of("skills").size) if card.of("skills").any?
    parts << t("configurations.extension_stores.asks.buttons", where: Extension::Permissions.places_of(card.pages)) if card.pages.any?
    parts << t("configurations.extension_stores.asks.needs", what: store_needs(card)) if store_needs(card)
    parts.join(" · ")
  end

  # An area of the Core's, or the records of an extension that is here, by its name; any other as the catalog has it, marked.
  def store_reads(scopes)
    named, others = scopes.partition { |scope| scope.split(".").first.then { I18n.exists?(it, scope: "extensions.permissions.scopes") || Brain::Extensions.registry.manifest(it) } }
    [ (Extension::Permissions.names_of(named) if named.any?), store_words(others) ].compact.to_sentence.presence || t("configurations.extension_stores.asks.nothing")
  end

  def store_words(words) = words.map { "“#{it}”" }.to_sentence.presence
  def store_needs(card) = (card.of("requires") + card.of("requires_capability")).map { Brain::Extensions.registry.manifest(it) ? Brain::Extensions.registry.shown_title(it) : "“#{it}”" }.to_sentence.presence

  # What another version of one asks for that the other does not (Extension::Difference), a line for each kind, what he wrote or said to somebody first.
  def update_asks(asks)
    sensitive, reads = asks["reads"].to_a.partition { Extension::Permissions.sensitive?(it) }
    lines = [ (t("extensions.permissions.sensitive", scopes: Extension::Permissions.names_of(sensitive)) if sensitive.any?), (t("extensions.permissions.reads", scopes: store_reads(reads)) if reads.any?) ]
    lines += %w[ hosts credential routines ].filter_map { |kind| t(kind, scope: "configurations.extension_offers.update.asks", what: store_words(asks[kind])) if asks[kind] }
    needs = asks["requires"].to_a + asks["requires_capability"].to_a
    lines << t("configurations.extension_offers.update.asks.needs", what: store_words(needs)) if needs.any?
    lines << t("configurations.extension_offers.update.asks.buttons", where: Extension::Permissions.places_of(asks["pages"])) if asks["pages"]
    lines.compact
  end

  # And what it asks no more, which waits for no yes.
  def update_drops(asks)
    lines = asks["reads"] ? [ t("configurations.extension_offers.update.drops.reads", scopes: store_reads(asks["reads"])) ] : []
    needs = asks["requires"].to_a + asks["requires_capability"].to_a
    lines += { **asks.slice("hosts", "credential", "routines"), "needs" => needs.presence }.compact.map { |kind, what| t(kind, scope: "configurations.extension_offers.update.drops", what: store_words(what)) }
    lines << t("configurations.extension_offers.update.drops.buttons", where: Extension::Permissions.places_of(asks["pages"])) if asks["pages"]
    lines
  end

  # What agents may do from now on with no yes of his (Extension::Difference::Freed), what only he did before all.
  def update_freed(freed)
    theirs = ->(names) { Gate::Line.sentence(names.map { Gate::Line.theirs(it) }) }
    ways = ->(pairs) { Gate::Line.sentence(pairs.map { |from, to| from ? Gate::Line.say("configurations.extension_offers.update.agents.way", from: Gate::Line.theirs(from), to: Gate::Line.theirs(to)) : Gate::Line.say("configurations.extension_offers.update.agents.start", to: Gate::Line.theirs(to)) }) }
    his, rest = freed.select { it.his.any? }.map { Gate::Line.say("configurations.extension_offers.update.agents.his", label: Gate::Line.theirs(it.label), ways: ways[it.his]) }, []
    freed.each do |type|
      label = Gate::Line.theirs(type.label)
      rest << Gate::Line.say("configurations.extension_offers.update.agents.read", label:) if type.read
      rest << Gate::Line.say("configurations.extension_offers.update.agents.create", label:) if type.create
      rest << Gate::Line.say("configurations.extension_offers.update.agents.fields", label:, names: theirs[type.fields]) if type.fields.any?
      rest << Gate::Line.say("configurations.extension_offers.update.agents.ways", label:, ways: ways[type.ways]) if type.ways.any?
    end
    (his + rest).map { gate_line(it) }
  end

  # What becomes of his records of a type that another version changed or has no more. The words for it and its fields are the package's.
  def update_records(type)
    label, words = Gate::Line.theirs(type.label), ->(names) { Gate::Line.sentence(names.map { Gate::Line.theirs(it) }) }
    return gate_line(Gate::Line.say("configurations.extension_offers.update.type_gone", label:, count: type.count)) if type.change == "gone"

    parts = [ Gate::Line.say("configurations.extension_offers.update.type_changed", label:, count: type.count) ]
    parts << Gate::Line.say("configurations.extension_offers.update.no_page") if type.pageless
    parts << Gate::Line.say("configurations.extension_offers.update.fields_gone", names: words[type.gone]) if type.gone.any?
    parts << Gate::Line.say("configurations.extension_offers.update.fields_cut", names: words[type.cut]) if type.cut.any?
    parts << Gate::Line.say("configurations.extension_offers.update.fields_other", names: words[type.other]) if type.other.any?
    parts << Gate::Line.say("configurations.extension_offers.update.#{type.stateless ? "states_none" : "states_gone"}", names: words[type.states]) if type.states.any?
    parts << Gate::Line.say("configurations.extension_offers.update.type_older") if type.older
    parts << Gate::Line.say("configurations.extension_offers.update.prefix", was: Gate::Line.id(type.prefix.first), is: Gate::Line.id(type.prefix.last)) if type.prefix
    gate_line(Gate::Line.join(parts, " "))
  end

  # Where the extension that kept the records came from (Extension::Kept).
  def kept_from(place)
    case place&.fetch("from", nil)
    when "catalog" then t("configurations.extension_stores.kept.from.catalog")
    when "folder" then t("configurations.extension_stores.kept.from.folder", path: Extension::Shelf.written(place["path"]))
    when "git" then t("configurations.extension_stores.kept.from.git", url: place["url"])
    else t("configurations.extension_stores.kept.from.unknown")
    end
  end
end
