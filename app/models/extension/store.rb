# What the store shows (P7-06; the owner's pick A of `ext-loja`, "Cartões com capacidades"): the catalog's index as it was last read, then
# the extensions that ship with Brain, by his search and one category. Looking asks nothing of anybody: only his press reads the
# catalog (Extension::Catalog.read_now).
class Extension::Store
  # One entry of the catalog. `installed` is whether he has one of that name, wherever it came from; the very same files with no row are what
  # an install that died left, and are still to install.
  Card = Data.define(:name, :title, :summary, :version, :author, :category, :repo, :sha, :digest, :asks, :requires_brain, :installed) do
    # What it asks for, by kind, as the catalog wrote it from its manifest.
    def of(kind) = Array(asks[kind])

    # Of what it reads, what he wrote or said to somebody, which is said apart (R6); and the rest.
    def sensitive = of("reads").select { Extension::Permissions.sensitive?(it) }
    def reads = of("reads") - sensitive

    # The extensions it needs that are not here to be turned on.
    def missing = of("requires").reject { Brain::Extensions.registry.manifest(it) }

    def fits_brain?
      Gem::Requirement.new(*requires_brain.split).satisfied_by?(Gem::Version.new(Brain::Constants::VERSION))
    rescue Gem::Requirement::BadRequirementError
      false
    end

    # Whether its own page of asks is all there is to answer, so that one press installs it and turns it on: with a skill, he reads the text first.
    def at_once? = of("skills").none? && of("requires_capability").none? && missing.none? && (of("requires") - Extension.on.pluck(:name)).none?

    def installable? = !installed && missing.none? && fits_brain?
  end

  class << self
    def card(name) = cards.find { it.name == name }

    # An entry by the name of an extension that is no package is no card: beside it, "Instalada" would be said of a stranger's.
    def cards
      rows, registry = Extension.pluck(:name, :kind).to_h, Brain::Extensions.registry
      taken = registry.manifests.map(&:name) - registry.packages.keys + rows.reject { |_, kind| kind == "declarative" }.keys
      Extension::Catalog.entries.reject { taken.include?(it["name"]) }.map do |entry|
        card_of(entry, rows.key?(entry["name"]) || ![ nil, entry["digest"] ].include?(registry.packages[entry["name"]]&.digest))
      end
    end

    private
      def card_of(entry, installed)
        Card.new(**entry.slice("name", "title", "summary", "version", "category", "repo", "sha", "digest", "asks", "requires_brain").symbolize_keys,
          author: entry["repo"].split("/")[3], installed:)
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
