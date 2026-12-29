# What the store shows (P7-06; the owner's pick A of `ext-loja`, "Cartões com capacidades"): the catalog's index as it was last read, then
# the extensions that ship with Brain, by his search and one category. Looking asks nothing of anybody: only his press reads the
# catalog (Extension::Catalog.read_now).
class Extension::Store
  # One entry of the catalog. `installed` is whether he has one of that name, wherever it came from; the very same files with no row are what
  # an install that died left, and are still to install. `again` is one he has whose folder went away or changed (Extension::Installable).
  # `newer` is whether the entry is a newer version of one that he has from the catalog.
  # `shown` is the fingerprint of all the entry says, which his press has back.
  Card = Data.define(:name, :title, :summary, :version, :author, :category, :repo, :sha, :digest, :asks, :requires_brain, :shown, :installed, :again, :newer) do
    # What it asks for, by kind, as the catalog wrote it from its manifest.
    def of(kind) = Array(asks[kind])

    # Of what it reads, what he wrote or said to somebody, which is said apart (R6); and the rest.
    def sensitive = of("reads").select { Extension::Permissions.sensitive?(it) }
    def reads = of("reads") - sensitive
    # The pages of the Core's it puts a button on, of those there are.
    def pages = of("pages") & Brain::Extensions::Declarative::Screens::PAGES

    # The extensions it needs that are not here to be turned on.
    def missing = of("requires").reject { Brain::Extensions.registry.manifest(it) }

    def fits_brain?
      Gem::Requirement.new(*requires_brain.split).satisfied_by?(Gem::Version.new(Brain::Constants::VERSION))
    rescue Gem::Requirement::BadRequirementError
      false
    end

    # Whether its own page of asks is all there is to answer, so that one press installs it and turns it on: with a skill, he reads the text first.
    # One installed again keeps its switch as he left it.
    def at_once? = !again && of("skills").none? && of("requires_capability").none? && missing.none? && (of("requires") - Extension.on.pluck(:name)).none?

    def installable? = !installed && missing.none? && fits_brain?
  end

  class << self
    def card(name) = cards.find { it.name == name }

    # An entry by the name of an extension that is no package is no card: beside it, "Instalada" would be said of a stranger's.
    def cards
      rows, registry = Extension.all.index_by(&:name), Brain::Extensions.registry
      taken = registry.manifests.map(&:name) - registry.packages.keys + rows.values.reject { it.kind == "declarative" }.map(&:name)
      Extension::Catalog.entries.reject { taken.include?(it["name"]) }.map do |entry|
        row = rows[entry["name"]]
        again = row&.reinstallable?(entry["digest"]) || false
        card_of(entry, again:, newer: (!again && row&.newer_listed).present?, installed: !again && (row.present? || ![ nil, entry["digest"] ].include?(registry.packages[entry["name"]]&.digest)))
      end
    end

    private
      def card_of(entry, **state)
        Card.new(**entry.slice("name", "title", "summary", "version", "category", "repo", "sha", "digest", "asks", "requires_brain").symbolize_keys,
          author: entry["repo"].split("/")[3], shown: Extension::Catalog::Index.fingerprint(entry), **state)
      end
  end

  attr_reader :query, :category

  def initialize(officials, query: nil, category: nil)
    @officials, @query, @category = officials, query.to_s.strip.first(80), category.to_s.presence_in(Brain::Extensions::Manifest::CATEGORIES)
  end

  def community = @community ||= found(self.class.cards).sort_by { [ Folding.fold(it.title), it.name ] }
  def officials = found(@officials)

  # The categories something is filed under, in their order.
  def categories = Brain::Extensions::Manifest::CATEGORIES & (self.class.cards + @officials).map(&:category)

  def filtered? = query.present? || category.present?
  def nothing? = community.none? && officials.none?

  # When the catalog was last read whole; nil when it never was.
  def read_at = Extension::Catalog.index_read_at
  def error = Extension::Catalog.error
  def empty? = Extension::Catalog.entries.none?

  private
    def found(cards)
      words = Folding.fold(query).split
      cards.select { |card| (category.nil? || card.category == category) && words.all? { text_of(card).include?(it) } }
    end

    def text_of(card)
      Folding.fold([ card.title, card.name, card.summary, card.try(:author), I18n.t(card.category, scope: "extensions.categories") ].compact.join(" "))
    end
end
