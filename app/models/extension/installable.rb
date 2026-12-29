# An extension's row, written when he installs it (P7-06, R2): the version, the commit and the fingerprint it was admitted with, which each
# start holds its folder to. `source` is where it came from: the `catalog`, or a `folder` or a `git` address of his own (P7-06b), which the
# event of the install has whole.
module Extension::Installable
  extend ActiveSupport::Concern

  CATALOG = { "from" => "catalog" }.freeze
  LOCAL = %w[ folder git ].freeze
  INSTALLS = %w[ extension_installed extension_reinstalled ].freeze

  # Where the last install among `events`, newest first, was from; nil with none.
  def self.place_in(events) = events.where(action: INSTALLS).pick(:particulars)&.slice("from", "path", "url")

  included do
    acts :installed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { remove(prov:, source:) }
    acts :reinstalled, as: :owner_act, irreversible: "he had it already, and what it takes the place of did not work: undoing would take away what he had set"
  end

  # Where he installed it from; nil when Brain did not install it.
  def place
    case source
    when CATALOG["from"] then CATALOG
    when *LOCAL then Extension::Installable.place_in(events.order(id: :desc))
    end
  end

  # Whether it came from a place of his own, where it can be read again.
  def his_place? = LOCAL.include?(source) && place.present?

  # Whether the package of this `digest` that is at `place` may take the place of what he has: one he installed from there, whose folder went away or is
  # not as it was admitted. One of anywhere else would have his switch, his key and his yes by its name alone. While what was admitted is loaded all the same, only those very files come back: others are an update.
  def reinstallable?(digest, place: CATALOG)
    kind == "declarative" && self.place == place && content_digest.present? && [ nil, digest ].include?(Brain::Extensions.registry.packages[name]&.digest) &&
      Extension::Shelf.digest_of(name) != content_digest
  end

  # The package is `package`, as it was judged. What he had set stays, when he had it already. The block has the event.
  def install(package, commit:, place: CATALOG, prov: nil, source: nil)
    again = persisted?
    transaction do
      update!(kind: "declarative", source: place["from"], version: package.manifest.version, pinned_commit: commit, content_digest: package.digest, last_error: nil)
      particulars = { extension: name, version:, commit:, digest: content_digest, **place }.compact
      event = again ? track_event(:reinstalled, prov:, source:, particulars:) : track_event(:installed, prov:, source:, particulars:)
      yield event if block_given?
    end
  end
end
