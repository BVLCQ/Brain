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
