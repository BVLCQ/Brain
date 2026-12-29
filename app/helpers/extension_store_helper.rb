# What an extension of the catalog asks for, in Brain's words (R3): each name in it is of the catalog's file, so it is marked as somebody
# else's, but for the areas of the Core and the extensions that are here.
module ExtensionStoreHelper
  # One line for a card.
  def store_asks(card)
    parts = [ t("configurations.extension_stores.asks.reads", what: store_reads(card.of("reads"))),
      t("configurations.extension_stores.asks.hosts", what: store_words(card.of("hosts")) || t("configurations.extension_stores.asks.none")),
      t("configurations.extension_stores.asks.routines", count: card.of("routines").size) ]
    parts << t("configurations.extension_stores.asks.skills", count: card.of("skills").size) if card.of("skills").any?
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
    lines.compact
  end

  # What becomes of his records of a type that another version changed or has no more. The words for it and its fields are the package's.
  def update_records(type)
    label, words = Gate::Line.theirs(type.label), ->(names) { Gate::Line.sentence(names.map { Gate::Line.theirs(it) }) }
    return gate_line(Gate::Line.say("configurations.extension_offers.update.type_gone", label:, count: type.count)) if type.change == "gone"

    parts = [ Gate::Line.say("configurations.extension_offers.update.type_changed", label:, count: type.count) ]
    parts << Gate::Line.say("configurations.extension_offers.update.fields_gone", names: words[type.gone]) if type.gone.any?
    parts << Gate::Line.say("configurations.extension_offers.update.fields_other", names: words[type.other]) if type.other.any?
    parts << Gate::Line.say("configurations.extension_offers.update.states_gone", names: words[type.states]) if type.states.any?
    parts << Gate::Line.say("configurations.extension_offers.update.type_older") if type.older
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
