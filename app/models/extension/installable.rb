# An extension's row, written when he installs it (P7-06, R2): the version, the commit and the fingerprint it was admitted with, which each
# start holds its folder to.
module Extension::Installable
  extend ActiveSupport::Concern

  included do
    acts :installed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { remove(prov:, source:) }
  end

  # The package is `package`, as it was judged. What he had set stays, when its folder is what was gone.
  def install(package, commit:, from:, prov: nil, source: nil)
    transaction do
      update!(kind: "declarative", source: from, version: package.manifest.version, pinned_commit: commit, content_digest: package.digest, last_error: nil)
      track_event :installed, prov:, source:, particulars: { extension: name, version:, commit:, digest: content_digest, from: }.compact
      yield if block_given?
    end
  end
end
