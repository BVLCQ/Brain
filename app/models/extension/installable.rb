# An extension's row, written when he installs it (P7-06, R2): the version, the commit and the fingerprint it was admitted with, which each
# start holds its folder to.
module Extension::Installable
  extend ActiveSupport::Concern

  FROM = "catalog"

  included do
    acts :installed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { remove(prov:, source:) }
    acts :reinstalled, as: :owner_act, irreversible: "he had it already, and what it takes the place of did not work: undoing would take away what he had set"
  end

  # Whether the catalog's package of this `digest` may take the place of what he has: one he installed from it, whose folder went away or is
  # not as it was admitted. While what was admitted is loaded all the same, only those very files come back: others are an update.
  def reinstallable?(digest)
    kind == "declarative" && source == FROM && content_digest.present? && [ nil, digest ].include?(Brain::Extensions.registry.packages[name]&.digest) &&
      Extension::Shelf.digest_of(name) != content_digest
  end

  # The package is `package`, as it was judged. What he had set stays, when he had it already. The block has the event.
  def install(package, commit:, prov: nil, source: nil)
    again = persisted?
    transaction do
      update!(kind: "declarative", source: FROM, version: package.manifest.version, pinned_commit: commit, content_digest: package.digest, last_error: nil)
      particulars = { extension: name, version:, commit:, digest: content_digest, from: FROM }.compact
      event = again ? track_event(:reinstalled, prov:, source:, particulars:) : track_event(:installed, prov:, source:, particulars:)
      yield event if block_given?
    end
  end
end
