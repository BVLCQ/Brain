# An extension's row, written when he installs it (P7-06, R2): the version, the commit and the fingerprint it was admitted with, which each
# start holds its folder to. `source` is where it came from: the `catalog`, or a `folder` or a `git` address of his own (P7-06b), which the
# event of the install has whole.
module Extension::Installable
  extend ActiveSupport::Concern

  CATALOG = { "from" => "catalog" }.freeze
  LOCAL = %w[ folder git ].freeze
  INSTALLS = %w[ extension_installed extension_reinstalled extension_updated ].freeze

  # Where the last install among `events`, newest first, was from; nil with none.
  def self.place_in(events) = events.where(action: INSTALLS).pick(:particulars)&.slice("from", "path", "url")

  included do
    acts :installed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { remove(prov:, source:) }
    acts :reinstalled, as: :owner_act, irreversible: "he had it already, and what it takes the place of did not work: undoing would take away what he had set"
    acts :updated, as: :owner_act, irreversible: "the version before is not kept, and what the new one wrote may be of a form it does not know"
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

  # Whether the package of this `digest` that is at `place` comes back as what he has: the very files he installed from there, whose folder went away or is
  # not as it was admitted. Others are another version, broken as his may be, and that is an update. One of anywhere else would have his switch, his key and his yes by its name alone.
  def reinstallable?(digest, place: CATALOG)
    kind == "declarative" && content_digest.present? && content_digest == digest && self.place == place && Extension::Shelf.digest_of(name) != content_digest
  end

  # Whether the package of this `digest` that is at `place` is another version of what he has, from where he has it, loaded or not (P7-06c, ADR-0030 item 60).
  def updatable?(digest, place:)
    kind == "declarative" && content_digest.present? && content_digest != digest && self.place == place
  end

  # The version the catalog had at the last reading, when it is newer than his; nil with none, or when his came from elsewhere.
  def newer_listed
    entry = Extension::Catalog.entry(name) if source == CATALOG["from"]
    entry["version"] if entry && entry["digest"] != content_digest && newer?(entry["version"])
  end

  def newer?(other) = Gem::Version.new(other) > Gem::Version.new(version)

  # The package is `package`, as it was judged. What he had set stays, when he had it already: only by the very files he has, since what he
  # accepted was of them, and another version settles it (`update_to`). The block has the event.
  def install(package, commit:, place: CATALOG, prov: nil, source: nil)
    again = persisted?
    raise Brain::Extensions::Refused.new(:install_already, extension: name) if again && content_digest != package.digest

    transaction do
      update!(kind: "declarative", source: place["from"], version: package.manifest.version, pinned_commit: commit, content_digest: package.digest, last_error: nil)
      particulars = { extension: name, version:, commit:, digest: content_digest, **place }.compact
      event = again ? track_event(:reinstalled, prov:, source:, particulars:) : track_event(:installed, prov:, source:, particulars:)
      yield event if block_given?
    end
  end

  # Another version takes the place of the one he has. His switch and his key stay, and of what he had accepted, what the new one still asks for.
  # The block has the event, puts the package in its place and has it loaded.
  def update_to(package, commit:, place:, prov: nil, source: nil)
    transaction do
      lock!
      skills = Extension::Skills.token(package).then { it if self.class.accepted_skills([ name ])[name] == it }
      before = { from_version: version, from_commit: pinned_commit, from_digest: content_digest }
      stands = { reads: accepted_reads.to_a & package.manifest.reads, skills: }
      update!(version: package.manifest.version, pinned_commit: commit, content_digest: package.digest, last_error: nil)
      yield track_event(:updated, prov:, source:, particulars: { extension: name, version:, commit:, digest: content_digest, **before, **place }.compact.merge(stands))
      settle_network(prov:, source:)
    end
  end
end
